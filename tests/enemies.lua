return function(World,test,eq)
    local function modules()
        local client=World.new(1,"SOLO"):add(1)
        return client.EC.Board,client.EC.Wire
    end

    test("custom and ordinary single-boss markers keep their existing encoding",function()
        local B,W=modules()
        for _,header in ipairs({"100","110","120"}) do
            local body=header..";1b1F39.;1.;1.;1.;"
            local plan=assert(W.decode(body))
            eq(W.encode(plan),body)
            eq(B.enemyID(plan.pages[1],1),plan.boss and 1 or nil)
        end
        eq(W.encode(W.decode("1;1b1F39.;1.;1.;1.;")),"100;1b1F39.;1.;1.;1.;")
        eq(W.preview({op="N",kind="b",x=105,y=201}),"Nb1F39")
    end)

    test("older Huntresses and Boulder layouts gain the right identities in placement order",function()
        local B,W=modules()
        local old="190;1b1F39b5E39.;1b1F39.;1.;1.;"
        local plan=assert(W.decode(old))
        local page=plan.pages[1]
        eq(B.enemyID(page,1),2)
        eq(B.enemyID(page,2),3)
        eq(B.enemyID(plan.pages[2],1),1)
        local body=assert(W.encode(plan))
        eq(#body,#old)
        eq(W.apply(old,W.patch(old,body)),body)
        eq(W.encode(W.decode(body)),body)
        assert(B.erase(page,105,201))
        eq(B.enemyID(page,1),3)
        eq(B.nextEnemy(page),2)
        plan.pages[2]=B.copy(page)
        local after=assert(W.encode(plan))
        eq(plan.pages[2].phase,2)
        local restored=assert(W.decode(after))
        eq(B.enemyID(restored.pages[2],1),3)
        eq(B.nextEnemy(restored.pages[2]),1)
        local boulder=assert(W.decode("230;1.;1b1F39.;1.;1.;"))
        eq(B.enemyID(boulder.pages[2],1),2)
    end)

    test("Minderel has four actors, with the huntresses and friendly bear in the starting phase",function()
        local client=World.new(1,"SOLO"):add(1)
        local B,W=client.EC.Board,client.EC.Wire
        local plan=client.app:starter(9,false)
        eq(B.enemyCount(9),4)
        eq(#plan.phaseNames,1)
        eq(plan.active,1)
        local page=plan.pages[1]
        eq(#page.tokens,3)
        eq(B.iconDefault(page,3),"Ala'ro")
        eq(B.nextEnemy(page),1)
        assert(B.finish(page,{op="N",kind="b",x=360,y=122}))
        local restored=assert(W.decode(W.encode(plan)))
        for i,id in ipairs({2,3,4,1}) do
            eq(B.enemyID(page,i),id)
            eq(B.enemyID(restored.pages[1],i),id)
        end
        eq(B.iconDefault(restored.pages[1],4),"Elder Minderel")
    end)

    test("custom phase previews cycle through portraits independently of preset phase order",function()
        local B,W=modules()
        local page=B.empty(1,3,1)
        page.custom=true
        for i,id in ipairs({1,2,3,1,2,3}) do
            if i==4 then page.phase=2 end
            local v={op="N",kind="b",x=i*85,y=145}
            eq(B.nextEnemy(page),id)
            eq(B.enemyID(page,i,v),id)
            eq(#page.tokens,i-1)
            assert(B.finish(page,W.readPreview(W.preview(v),page)))
            eq(page.tokens[i].enemy,id)
        end
        local extra={op="N",kind="b",x=290,y=260,enemy=3}
        local wire=assert(W.preview(extra))
        eq(#wire,6)
        eq(W.readPreview(wire,B.empty()).enemy,3)
        eq(B.enemyID(page,7,extra),3)
        eq(B.hitToken(page,extra.x,extra.y,extra),7)
        eq(B.hitToken(page,extra.x,extra.y),nil)
        assert(B.finish(page,W.readPreview(wire,page)))
        local move={op="M",id=7,x=160,y=110}
        eq(B.enemyID(page,7,move),3)
        eq(B.hitToken(page,move.x,move.y,move),7)
        eq(B.hitToken(page,extra.x,extra.y,move),nil)
        eq(B.hitToken(page,extra.x,extra.y),7)
        assert(B.finish(page,W.readPreview(W.preview(move),page)))
        eq(page.tokens[7].enemy,3)
    end)

    test("portrait records outside the current encounter and invalid slot numbers are rejected",function()
        local B,W=modules()
        local page=B.empty(1,4,1)
        for _,id in ipairs({0,-1,1.5,5,"2",false}) do
            local v={op="N",kind="b",x=105,y=201,enemy=id}
            assert(not W.preview(v) and not B.validPreview(page,v))
        end
        assert(not W.preview({op="N",kind="a",x=105,y=201,enemy=1}))
        local v={op="N",kind="b",x=105,y=201,enemy=4}
        local wire=assert(W.preview(v))
        assert(not W.readPreview(wire,page))
        assert(not B.finish(page,v))
        for _,boss in ipairs({9,11}) do
            eq(W.readPreview(wire,B.empty(1,boss,1)).enemy,4)
        end
        local legacy=assert(W.decode("190;1"..wire:sub(2)..".;1.;1.;1.;"))
        eq(B.enemyID(legacy.pages[1],1),4)
        for _,header in ipairs({"1","100","110","130","140","150"}) do
            assert(not W.decode(header..";1"..wire:sub(2)..".;1.;1.;1.;"))
        end
        local plan=B.new(false)
        plan.boss=3
        plan.pages[1].tokens[1]=v
        assert(not W.encode(plan))
    end)

    test("council identities survive an erase, undo and redo for the leader and raider",function()
        local world=World.new(2,"PARTY")
        local host,guest=world:add(1),world:add(2)
        local win=host:cmd("live")
        world:advance(.6)
        local app,B=host.app,host.EC.Board
        win.bossPick:click()
        win.drop.rows[11]:click()
        eq(app.plan.boss,11)
        local function check(ids)
            world:advance(.7)
            eq(guest:body(),app:storedBody())
            for _,plan in ipairs({app.plan,guest.app.net.remote.plan}) do
                local p=plan.pages[1]
                eq(#p.tokens,#ids)
                for i,id in ipairs(ids) do eq(B.enemyID(p,i),id) end
            end
        end
        check({1,2,3,4})
        app:edit(function(_,p) assert(B.erase(p,p.tokens[2].x,p.tokens[2].y)) end)
        check({1,3,4})
        app:history(false)
        check({1,2,3,4})
        app:history(true)
        check({1,3,4})
        app:edit(function(_,p) assert(B.finish(p,{op="N",kind="b",x=280,y=300})) end)
        check({1,3,4,2})
        win.briefing.tabs.roles:click()
        win.briefing.collapse:click()
        host:cmd("guide")
        eq(win.mode,"map")
        eq(win.briefing.index,11)
        eq(win.briefing.tab,"roles")
        assert(win.canvas.surface:IsVisible() and win.briefingFrame:IsVisible())
        check({1,3,4,2})
    end)
end
