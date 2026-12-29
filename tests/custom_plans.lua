return function(World,test,eq)
    local function move(app,x)
        app:edit(function(_,page) page.tokens[1].x=x end)
    end

    local function x(app)
        return app.plan.pages[app.plan.active].tokens[1].x
    end

    test("each unedited 0.3.3 encounter becomes one opening phase with no hidden layouts",function()
        local c=World.new(1,"SOLO"):add(1)
        local app,W,B=c.app,c.EC.Wire,c.EC.Board
        local old={
            "110;1b5E27.;1.;1.;1.;", "220;1b5o1R.;1b7I2X.;1.;1.;",
            "230;1i5f2Mj6r2E.;1j5y2K.;1.;1.;", "240;1i571F.;1i4U1sj5u1_.;1.;1.;",
            "150;1i2M2Cj561o.;1.;1.;1.;", "151;1i2M2Cj3u1e.;1.;1.;1.;",
            "260;1b4H28.;1b4H28.;1.;1.;", "270;1b5B34.;1b5B34.;1.;1.;",
            "280;1b5F1U.;1b6f2c.;1.;1.;", "290;1j4H3kk6B3k.;1i5E2W.;1.;1.;",
            "1a0;1b5z2z.;1.;1.;1.;", "1b0;1i511Kj721Zk524Mn784s.;1.;1.;1.;",
            "1b1;1i5i1Ij691Ik524Mn784s.;1.;1.;1.;", "1c0;1b3p30.;1.;1.;1.;",
            "4d0;1b5E2S.;1b5E2X.;1b5E2Z.;1b5E2Y.;",
        }
        for _,body in ipairs(old) do
            local p=assert(W.decode(body),body)
            assert(app:selectBoss(p.boss,p.small))
            local opening=app:storedBody()
            app.db.hyjal[app.planKey]=body
            app:loadSlot()
            eq(app:storedBody(),opening)
            eq(#app.plan.phaseNames,1)
            eq(app.plan.phaseNames[1],"Phase 1")
            eq(app.plan.active,1)
            eq(#app.plan.pages,4)
            for i=2,4 do eq(#app.plan.pages[i].tokens,0) end
            app:phase(2)
            eq(app.plan.active,1)
            assert(app:addPhase("Second"))
            local function verify()
                local page=app.plan.pages[2]
                assert(page.custom and page.phase==2)
                eq(#page.tokens,#p.pages[1].tokens+(p.boss==9 and 1 or 0))
                for i,t in ipairs(p.pages[1].tokens) do
                    eq(page.tokens[i].x,t.x)
                    eq(page.tokens[i].y,t.y)
                    eq(B.enemyID(page,i),B.enemyID(p.pages[1],i))
                end
                if p.boss==9 then
                    local ally=page.tokens[3]
                    eq(ally.kind,"b")
                    eq(ally.enemy,4)
                    eq(ally.x,360)
                    eq(ally.y,318)
                end
            end
            verify()
            move(app,123)
            assert(app:resetPhase())
            verify()
        end
    end)

    test("legacy migration retains edits, cleared pages, active mapping and an old encounter-wide save",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local app,W=c.app,c.EC.Wire
        app:selectBoss(13)
        local key,db=app.planKey,app.db
        local old=W.decode("4d0;1b5E2S.;1b5E2X.;1.;1b5E2Y.;")
        old.pages[4].tokens[1].alias="Boss on right"
        db.hyjal[key]=assert(W.encode(old))
        db.baselines[key]="1d0;1b2Y1_.;1.;1.;1.;"
        app=w:add(1,db).app
        eq(#app.plan.phaseNames,3)
        eq(app.plan.active,3)
        eq(#app.plan.pages[2].tokens,0)
        eq(app.plan.pages[3].tokens[1].alias,"Boss on right")
        assert(not app:hasBaseline())
        app:phase(1)
        assert(app:hasBaseline() and app:loadBaseline())
        eq(x(app),188)
        eq(app.plan.pages[3].tokens[1].alias,"Boss on right")
        eq(w:add(1,db).app:storedBody(),app:storedBody())
    end)

    test("phase names are validated before edits and names, IDs and empty slots survive the eight-phase limit",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local app,W=c.app,c.EC.Wire
        app:selectBoss(1)
        assert(not app:deletePhase())
        local actions=app:layoutActions()
        assert(actions.add and actions.rename and actions.copy and not actions.delete)
        for _,bad in ipairs({"","  ","|Hitem:1|h","a\nb",string.rep("x",21),41}) do
            assert(not app:addPhase(bad) and not app:renamePhase(bad))
        end
        eq(#app.past,0)
        assert(app:renamePhase("  Phase 2  "))
        eq(app:defaultPhaseName(),"Phase 3")
        assert(app:addPhase())
        eq(app.plan.phaseNames[2],"Phase 3")
        assert(not app:renamePhase("pHaSe 2") and not app:addPhase("phase 3"))
        assert(app:renamePhase("Mêlée → 北"))
        for i=3,W.MAX_PHASES do
            assert(app:addPhase())
            eq(app.plan.active,i)
            eq(#app.plan.pages,math.max(4,i))
        end
        actions=app:layoutActions()
        assert(actions.rename and actions.delete and not actions.add and not actions.copy)
        local body=app:storedBody()
        assert(not app:addPhase() and not app:copyToNext())
        app=w:add(1,app.db).app
        eq(app:storedBody(),body)
        eq(app.plan.phaseNames[2],"Mêlée → 北")
        local ids={}
        for _,id in ipairs(app.plan.phaseIds) do
            assert(W.validPhaseID(id) and not ids[id])
            ids[id]=true
        end
        for i=W.MAX_PHASES-1,1,-1 do
            assert(app:deletePhase())
            eq(app.plan.active,i)
            eq(#app.plan.pages,math.max(4,i))
            for j=i+1,4 do eq(#app.plan.pages[j].tokens,0) end
        end
        assert(not app:deletePhase())
    end)

    test("saved layouts stay with phase IDs during rename, middle deletion, undo, redo and reload",function()
        local w=World.new(1,"SOLO")
        local app=w:add(1).app
        app:selectBoss(5,true)
        local ids={}
        for i=1,3 do
            if i>1 then assert(app:addPhase()) end
            assert(not app:hasBaseline())
            ids[i]=app.plan.phaseIds[i]
            move(app,100*i)
            assert(app:saveBaseline())
            assert(not app:layoutActions().load)
            move(app,100*i+1)
            assert(app:layoutActions().load)
        end
        app:phase(2)
        assert(app:renamePhase("Bait"))
        local before=app:storedBody()
        assert(app:deletePhase())
        eq(app.plan.phaseIds[2],ids[3])
        eq(app.plan.pages[2].phase,2)
        assert(app:hasBaseline() and app:saveBaseline())
        app:history(false)
        eq(app:storedBody(),before)
        eq(app.plan.phaseIds[2],ids[2])
        app:history(true)
        eq(app.plan.phaseIds[2],ids[3])
        app:history(false)
        assert(app:loadBaseline())
        eq(x(app),200)
        assert(app:deletePhase())
        move(app,333)
        app=w:add(1,app.db).app
        assert(app:loadBaseline())
        eq(x(app),301)
        app:phase(1)
        assert(app:loadBaseline())
        eq(x(app),100)
        assert(app:deletePhase())
        eq(app.plan.phaseIds[1],ids[3])
        assert(app:addPhase("Bait"))
        assert(not app:hasBaseline() and app.plan.phaseIds[2]~=ids[2])
        app:selectBoss(5,false)
        assert(not app:hasBaseline())
        app:selectBoss(11,true)
        assert(not app:hasBaseline())
    end)

    test("copy creates or overwrites the following phase in one edit and keeps its own save",function()
        local app=World.new(1,"SOLO"):add(1).app
        app:selectBoss(3)
        app:edit(function(_,page)
            page.tokens[3]={kind="t",num=1,x=247,y=210,alias="Main tank"}
            page.tokens[4]={kind="A",anchor=3,x=265,y=192}
            page.arrows[1]={anchor=3,x=247,y=210,tx=395,ty=296}
        end)
        local past=#app.past
        assert(app:copyToNext())
        eq(#app.past,past+1)
        eq(app.plan.active,2)
        local a,b=app.plan.pages[1],app.plan.pages[2]
        assert(a~=b and a.tokens[3]~=b.tokens[3] and a.arrows[1]~=b.arrows[1])
        eq(b.tokens[3].alias,"Main tank")
        eq(b.tokens[4].anchor,3)
        eq(b.arrows[1].tx,395)
        assert(app:renamePhase("Split"))
        local id=app.plan.phaseIds[2]
        move(app,190)
        assert(app:saveBaseline())
        app:phase(1)
        local before=app:storedBody()
        assert(app:copyToNext())
        eq(#app.plan.phaseNames,2)
        eq(app.plan.phaseIds[2],id)
        eq(app.plan.phaseNames[2],"Split")
        eq(x(app),a.tokens[1].x)
        app:history(false)
        eq(app:storedBody(),before)
        app:history(true)
        assert(app:loadBaseline())
        eq(x(app),190)
        assert(app.plan.pages[1].tokens[1].x~=190)
    end)

    test("the displayed encounter and tank choice determine the private save during shared editing",function()
        local w=World.new(3,"RAID")
        local leader=w:add(1,{autoOpen=false}).app
        local app=w:add(2,{autoOpen=false}).app
        local member=w:add(3,{autoOpen=false})
        local function synced()
            w:advance(2.5)
            eq(app:storedBody(),leader:storedBody())
            eq(member:body(),leader:storedBody())
            assert(not app.coedit.pending)
        end
        w:assistant(2,true)
        w:advance(.75)
        assert(app:editable())
        app:selectBoss(5,false)
        move(app,212)
        assert(app:saveBaseline())
        local private,key=app:storedBody(),app.planKey
        leader:selectBoss(5,true)
        move(leader,486)
        leader.net:start(234,leader:storedBody())
        synced()
        assert(app.coedit)
        eq(x(app),486)
        assert(not app:hasBaseline())
        assert(app:saveBaseline())
        eq(app.planKey,key)
        eq(app.db.hyjal[key],private)
        assert(not leader:hasBaseline() and not app.coedit.pending)
        assert(app:addPhase("Bait"))
        synced()
        move(app,404)
        synced()
        assert(app:saveBaseline())
        assert(not leader:hasBaseline() and not app.coedit.pending)
        assert(app:copyToNext())
        synced()
        assert(not app:hasBaseline())
        assert(app:renamePhase("Breath"))
        synced()
        eq(leader.plan.phaseNames[3],"Breath")
        local id=app.plan.phaseIds[2]
        assert(app:deletePhase())
        synced()
        eq(leader.plan.phaseIds[2],id)
        move(leader,505)
        synced()
        eq(x(app),505)
        assert(app:loadBaseline())
        synced()
        eq(x(leader),404)
        assert(not leader:hasBaseline())
        leader.net:stop()
        w:advance(1.5)
        assert(not app.coedit)
        eq(app:storedBody(),private)
        app=World.new(1,"SOLO"):add(1,app.db).app
        app:resetPhase()
        assert(app:loadBaseline())
        eq(x(app),212)
        app:selectBoss(5,true)
        assert(app:loadBaseline())
        eq(x(app),486)
    end)

    test("failed full-plan edits cannot create phase IDs, history entries or overwrite a layout",function()
        local c=World.new(1,"SOLO"):add(1)
        local app,W=c.app,c.EC.Wire
        app:selectBoss(1)
        assert(app:saveBaseline())
        local before=app:storedBody()
        W.LIMIT=#before
        assert(not app:addPhase() and not app:copyToNext())
        eq(app:storedBody(),before)
        eq(#app.past,0)
        eq(#app.plan.phaseIds,1)
        assert(app:hasBaseline())
    end)

    test("an extra starter actor cannot overwrite a full legacy draft or break undo",function()
        local c=World.new(1,"SOLO"):add(1)
        local app,W=c.app,c.EC.Wire
        app:selectBoss(9)
        local old="290;1j4H3kk6B3k.;1i5E2Wt5E0T1.;1.;1.;"
        local limit=W.LIMIT
        W.LIMIT=#old
        app.db.hyjal[app.planKey]=old
        app:loadSlot()
        local full=app:storedBody()
        eq(#full,#old)
        eq(#W.decode(full).phaseNames,2)
        eq(app.plan.pages[2].tokens[2].kind,"t")
        app:phase(1)
        assert(not app:resetPhase())
        eq(#app.plan.pages[1].tokens,2)
        app:history(false)
        eq(app:storedBody(),full)
        eq(app.plan.active,2)
        W.LIMIT=limit
        app:phase(1)
        assert(app:resetPhase())
        eq(app.plan.pages[1].tokens[3].enemy,4)
    end)

    test("generic boards retain four fixed phases and read-only members cannot edit encounter phases",function()
        local app=World.new(1,"SOLO"):add(1).app
        assert(not app:addPhase() and not app:renamePhase("Pull") and not app:deletePhase())
        assert(app:saveBaseline())
        for i=2,4 do
            assert(app:copyToNext())
            eq(app.plan.active,i)
            assert(app:hasBaseline())
        end
        assert(not app:copyToNext() and not app.plan.phaseNames)
        app:selectBoss(9)
        assert(app:addPhase("Away"))
        local before=app:storedBody()
        local other=World.new(2,"RAID"):add(2,app.db).app
        assert(not other:editable() and not other:layoutActions())
        assert(not other:addPhase() and not other:renamePhase("Pull") and not other:deletePhase())
        assert(not other:saveBaseline() and not other:loadBaseline() and not other:copyToNext())
        eq(other:storedBody(),before)
    end)
end
