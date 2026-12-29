-- Called from tests/run.lua for both the source tree and extracted releases.
return function(World,test,eq)
    local function move(app,x,y)
        app:edit(function(_,page)
            page.tokens[1].x,page.tokens[1].y=x,y
        end)
    end

    test("legacy custom drafts survive Hyjal, phase changes and a character reload",function()
        local w=World.new(1,"SOLO")
        -- 0.1.0 board with a moved boss, two attached arrows and phase 2 selected.
        local legacy="2;1b5a2at5E0Tm5E3oh5E4S13c4428444.53c441I2A684449A2A;1.;1.;1.;"
        local db={slot=3,slots={[3]=legacy}}
        local app=w:add(1,db).app
        eq(app.plan.boss,nil)
        eq(app.plan.active,2)
        eq(app.plan.pages[1].tokens[1].x,330)
        eq(app.plan.pages[1].arrows[2].anchor,6)
        local custom=app:storedBody()
        assert(app:selectBoss(13))
        for i=2,4 do assert(app:addPhase()) end
        move(app,521,247)
        local hyjal=app:storedBody()
        eq(db.slots[3],custom)
        local reloaded=w:add(1,db).app
        eq(reloaded:storedBody(),hyjal)
        eq(reloaded.plan.boss,13)
        eq(reloaded.plan.active,4)
        eq(reloaded.plan.pages[4].tokens[1].x,521)
        eq(#reloaded.past,0)
        assert(reloaded:selectBoss(nil))
        eq(reloaded:storedBody(),custom)
        eq(db.slot,3)
        assert(reloaded:saveBaseline())
        reloaded:slot(1)
        assert(not reloaded:hasBaseline())
        reloaded:slot(-1)
        assert(reloaded:hasBaseline())
        eq(#w.messages,0)
    end)

    test("near-limit legacy boards remain intact when added role IDs exceed the byte limit",function()
        local records,names={"1"},{}
        local symbols="0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"
        local function code(n) return symbols:sub(n+1,n+1) end
        for phase=1,4 do
            local tokens={}
            for j=1,41 do
                local i=#names+1
                names[i]="1"..string.char(65+i%26)..string.rep("a",60)..string.char(65+math.floor(i/26))
                tokens[j]="p5E2a"..code(math.floor(i/64))..code(i%64)
            end
            records[phase+1]="1"..table.concat(tokens)..string.rep("t5E0T",15).."."
        end
        records[6]=table.concat(names,",")
        local legacy=table.concat(records,";")
        local app=World.new(1,"SOLO"):add(1,{slot=1,slots={[1]=legacy}}).app
        eq(#app.plan.pages[1].tokens,56)
        eq(app:storedBody(),legacy)
        app:edit(function(_,page) table.remove(page.tokens,1) end)
        eq(#app.plan.pages[1].tokens,55)
        app:history(false)
        eq(app:storedBody(),legacy)
    end)

    test("legacy layouts keep independent checkpoints and recent undo stacks",function()
        local w=World.new(1,"SOLO")
        local app=w:add(1).app
        for _,boss in ipairs({5,11}) do
            assert(app:selectBoss(boss,false))
            local seed=app:storedBody()
            move(app,122,209)
            local changed=app:storedBody()
            assert(app:saveBaseline())
            assert(app:selectBoss(boss,true))
            assert(app.plan.small and not app:hasBaseline())
            move(app,289,180)
            local alternate=app:storedBody()
            assert(app:saveBaseline())
            app:selectBoss(boss,false)
            eq(app:storedBody(),changed)
            app:history(false)
            eq(app:storedBody(),seed)
            app:selectBoss(boss,true)
            eq(app:storedBody(),alternate)
            app:resetPhase()
            assert(app:loadBaseline())
            eq(app:storedBody(),alternate)
            app:selectBoss(boss,false)
            app:history(true)
            eq(app:storedBody(),changed)
            app:resetPhase()
            assert(app:loadBaseline())
            eq(app:storedBody(),changed)
            app:selectBoss(boss,true)
            app:selectBoss(1,true)
            assert(not app.plan.small and not app:hasBaseline())
            local restored=w:add(1,app.db).app
            restored:selectBoss(boss)
            assert(restored.plan.small)
            eq(restored:storedBody(),alternate)
            assert(restored:hasBaseline())
            app=restored
        end
    end)

    test("loading a baseline copies one phase, leaves other phases intact and supports undo",function()
        local w=World.new(1,"SOLO")
        local app=w:add(1).app
        app:selectBoss(13)
        assert(app:addPhase("Stack"))
        app:edit(function(_,page)
            page.tokens[2]={kind="t",num=1,x=425,y=118}
            page.tokens[3]={kind="A",anchor=2,x=425,y=118}
            page.tokens[4]={kind="l",text="Stack by star",x=314,y=98}
            page.arrows[1]={anchor=2,x=425,y=118,tx=501,ty=228}
        end)
        local before=#app.past
        assert(app:saveBaseline())
        eq(#app.past,before)
        assert(app:copyToNext())
        assert(not app:hasBaseline() and not app:loadBaseline())
        assert(app:saveBaseline())
        app:resetPhase()
        local original=app:storedBody()
        assert(app:loadBaseline())
        local copy=app.plan.pages[3]
        assert(copy~=app.plan.pages[2])
        eq(copy.tokens[3].anchor,2)
        eq(copy.arrows[1].tx,501)
        eq(copy.tokens[4].text,"Stack by star")
        app:history(false)
        eq(app:storedBody(),original)
        app:history(true)
        move(app,104,110)
        assert(app.plan.pages[2].tokens[1].x~=104)
        app:resetPhase()
        eq(app:storedBody(),original)
        assert(app:loadBaseline())
        eq(app.plan.pages[3].tokens[1].x,app.plan.pages[2].tokens[1].x)
    end)

    test("invalid or mismatched saved maps cannot replace another boss or tank variant",function()
        local w=World.new(1,"SOLO")
        local app=w:add(1,{boss=99,variants="bad",baselines=false,hyjal="bad"}).app
        eq(app.plan.boss,nil)
        assert(not app:selectBoss(14))
        app:selectBoss(5,false)
        local expected,key=app:storedBody(),app.planKey
        app:selectBoss(5,true)
        app.db.hyjal[key]=app:storedBody()
        app.db.baselines[key]=app:storedBody()
        app:selectBoss(5,false)
        eq(app:storedBody(),expected)
        assert(not app:hasBaseline() and not app:loadBaseline())
        app:selectBoss(1)
        app.db.hyjal[key]="bad"
        app:selectBoss(5,false)
        eq(app:storedBody(),expected)
    end)

    test("a raider cannot overwrite saved layouts or baselines while following",function()
        local solo=World.new(1,"SOLO"):add(1).app
        solo:selectBoss(13)
        assert(solo:saveBaseline())
        move(solo,101,102)
        local original=solo:storedBody()
        local base=solo.db.baselines[solo.planKey]
        local raider=World.new(2,"RAID"):add(2,solo.db).app
        assert(not raider:editable())
        local inspection=raider:starter(11,true)
        assert(inspection.boss==11 and inspection.small)
        eq(#inspection.pages[1].tokens,4)
        inspection.pages[1].tokens[1].x=97
        assert(raider:starter(11,true).pages[1].tokens[1].x~=97)
        assert(not raider:starter(1,true).small)
        assert(not raider:selectBoss(3) and not raider:selectBoss(nil))
        assert(not raider:saveBaseline() and not raider:loadBaseline() and not raider:resetPhase())
        eq(raider:storedBody(),original)
        eq(raider.db.baselines[raider.planKey],base)
    end)
end
