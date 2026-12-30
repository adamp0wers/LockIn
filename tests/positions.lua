return function(World,test,eq)
    local function fixture(n)
        local w=World.new(n or 3,"RAID")
        local c=w:add(1)
        local units,calls={},{}
        c.env.UnitPosition=function(unit)
            calls[unit]=(calls[unit] or 0)+1
            local p=units[unit]
            if p=="error" then error("unavailable") end
            if p then return unpack(p) end
        end
        local u=c:cmd("map")
        return w,c,u,units,calls
    end
    local function tap(c,x,y,key)
        c:down(x,y,key or "LeftButton")
        c:up(x,y)
    end
    local function hidden(win)
        assert(not win.positions)
        assert(not win.positionLayer or not win.positionLayer:IsVisible())
        assert(not win.mapPositions or not win.mapPositions:IsVisible())
    end
    local function reference(c,boss)
        local a=c.EC.ArenaPosition
        local center={north=3000,west=5000,z=100,instance=2981}
        a.origins={[boss]=a.calibrate(boss,center,360,200)}
    end

    local function noPositionAction(u)
        u:positionMenu(function(name) error("offered unavailable action "..name) end)
    end

    test("missing arena origins and blocked coordinates never produce manual or guessed positions",function()
        local w,c,u,units,calls=fixture()
        units.player={3000,5000,100,2981}
        units.raid2={3015,5000,100,2981}
        c.app.db.arenaOrigins={[1]={north=3000,west=5000,z=100,instance=2981,boss=1,revision=1}}
        w:advance(1.2)
        hidden(u)
        local body=c.app:storedBody()
        c:cmd("positions")
        assert(u.notice:match("No verified"))
        tap(c,133,297)
        eq(c.app:storedBody(),body)
        u.more:click()
        for _,row in ipairs(u.drop.rows) do
            if row:IsVisible() then assert(not row.caption:GetText():lower():find("positions")) end
        end
        u.drop:click()
        eq(calls.player,nil,"no coordinates should be requested without a verified origin")
        reference(c,1)
        for _,bad in ipairs({"error",{}, {3000,5000,100,1}, {0,0,0,2981}, {World.secret,5000,100,2981}}) do
            units.player=bad
            w:advance(1.3)
            hidden(u)
            noPositionAction(u)
        end
        eq(calls.raid2,nil,"the party was sampled without a usable local position")
        c.env.UnitPosition=nil
        w:advance(1.3)
        hidden(u)
        noPositionAction(u)
        eq(#w.messages,0)
    end)

    test("verified arena positions update automatically, stay local and disappear at pull",function()
        local w,c,u,units,calls=fixture()
        local body=c.app:storedBody()
        reference(c,1)
        units.player={3000,5000,100,2981}
        units.raid2={3016,5010,100,2981}
        units.raid3={3000,4900,100,2981}
        w:advance(.6)
        eq(u.positions.count,2)
        local layer=u.positionLayer
        assert(layer:IsVisible() and not layer.mouse)
        eq(layer:GetParent(),u.canvas.surface)
        local a,b=layer.pool[1],layer.pool[2]
        eq(a.name:GetText(),"You")
        eq(a.x,360)
        eq(a.y,200)
        eq(b.fullName,w.roster[2].full)
        local old=b.x
        units.raid2[2]=units.raid2[2]-40
        w:advance(.4)
        assert(b.x>old)
        units.raid2=nil
        w:advance(.45)
        eq(u.positions.count,1)
        assert(not b:IsVisible())
        w:lock(true)
        hidden(u)
        local reads=calls.player
        noPositionAction(u)
        w:advance(2.4)
        eq(calls.player,reads)
        w:lock(false)
        w:advance(1.4)
        eq(u.positions.count,1)
        c:event("PLAYER_ENTERING_WORLD")
        hidden(u)
        units.player={3000,4900,100,2981}
        w:advance(.5)
        hidden(u)
        noPositionAction(u)
        eq(c.app:storedBody(),body)
        eq(#w.messages,0)
    end)

    test("hidden overlays, closed windows and other screens stop automatic coordinate reads",function()
        local w,c,u,units,calls=fixture()
        reference(c,1)
        units.player={3000,5000,100,2981}
        units.raid2={3010,5000,100,2981}
        local function idle()
            local player,peer=calls.player,calls.raid2
            w:advance(1.6)
            hidden(u)
            eq(calls.player,player,"polling the player while hidden")
            eq(calls.raid2,peer,"polling another member while hidden")
        end
        w:advance(.5)
        eq(u.positions.count,2)
        u:togglePositions()
        idle()
        u:togglePositions()
        eq(u.positions.count,2)
        u.canvas.root:Hide()
        noPositionAction(u)
        idle()
        u.canvas.root:Show()
        w:advance(.5)
        eq(u.positions.count,2)
        c:cmd()
        noPositionAction(u)
        idle()
        c:cmd()
        w:advance(.5)
        eq(u.positions.count,2)
        local before=calls.player
        u.briefing.collapse:click()
        c:cmd("guide")
        u.briefing.tabs.notes:click()
        w:advance(.5)
        assert(calls.player>before and u.briefingFrame:IsVisible())
        eq(u.positions.count,2)
        u:navigate("generic")
        noPositionAction(u)
        idle()
        u:navigate("map",2)
        noPositionAction(u)
        idle()
        u:navigate("map",1)
        w:advance(.5)
        eq(u.positions.count,2)
        c.EC.ArenaPosition.origins=nil
        idle()
        assert(not c.app.db.arenaOrigins)
        eq(#w.messages,0)
    end)

    test("a private solo map never polls or offers group positions",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        reference(c,1)
        local calls=0
        c.env.UnitPosition=function()
            calls=calls+1
            return 3000,5000,100,2981
        end
        local u=c:cmd("map")
        w:advance(1.6)
        noPositionAction(u)
        hidden(u)
        eq(calls,0)
    end)

    test("the preview uses each boss's synthetic origin and never reuses a stale reference",function()
        local w,c,u,units=fixture()
        local a=c.EC.ArenaPosition
        local center={north=3000,west=5000,z=100,instance=2981}
        units.player={center.north,center.west,center.z,center.instance}
        a.origins={}
        a.preview=true
        for boss=1,#c.EC.Hyjal.encounters do
            local x,y=100+boss*25,130+boss*8
            a.origins[boss]=assert(a.calibrate(boss,center,x,y))
            u:navigate("map",boss)
            w:advance(.4)
            eq(u.positions.boss,boss)
            eq(u.positions.count,1)
            assert(u.positions.status:find("Simulated positions",1,true))
            local dot=u.positionLayer.pool[1]
            assert(math.abs(dot.x-x)<.001 and math.abs(dot.y-y)<.001)
        end
        a.origins[u.boss]=a.origins[1]
        w:advance(.5)
        hidden(u)
        noPositionAction(u)
        assert(not c.app.db.arenaOrigins)
        eq(#w.messages,0)
    end)

    test("position sampling drops stale roster slots and failed readings, never sends coordinates",function()
        local w,c,u,units=fixture()
        reference(c,1)
        units.player={3000,5000,100,2981}
        units.raid2={3010,5000,100,2981}
        units.raid3={3000,4900,100,2981}
        w:advance(.4)
        eq(u.positions.count,2)
        local b=u.positionLayer.pool[2]
        eq(b.fullName,"Arden Vale")
        eq(b.name:GetText(),"Arden V.")
        assert(math.abs(b.y-(200-400*10/67.5))<.01)
        c:cursor(b.x,b.y)
        w:advance(.4)
        assert(u.positions.hover:find("Arden Vale",1,true))
        w.roster[2].first="Other"
        w:advance(.4)
        eq(u.positions.count,1)
        w.roster[2].first="Arden"
        w:advance(.4)
        eq(u.positions.count,2)
        c.app.roster.byName[w.roster[2].full].online=false
        w:advance(.35)
        eq(u.positions.count,1)
        units.player="error"
        w:advance(.4)
        hidden(u)
        eq(#w.messages,0)
    end)

    test("40 ordinary positions share the map without changing markers, session or saved plans",function()
        local w,c,u,units=fixture(40)
        reference(c,1)
        for i=1,40 do
            units[i==1 and "player" or "raid"..i]={2978+math.floor((i-1)/8)*11,5046-((i-1)%8)*13,100,2981}
        end
        local body=c.app:storedBody()
        w:advance(.7)
        eq(u.positions.count,40)
        local layer=u.positionLayer
        eq(#layer.pool,40)
        for _,dot in ipairs(layer.pool) do
            assert(dot:IsVisible() and not dot.mouse and not dot.nameplate.mouse)
        end
        u:togglePositions()
        hidden(u)
        w:advance(.55)
        hidden(u)
        u:togglePositions()
        eq(u.positions.count,40)
        eq(c.app:storedBody(),body)
        eq(#w.messages,0)
        assert(not c.app.db.arenaOrigins)
        c:event("PLAYER_REGEN_DISABLED")
        hidden(u)
        w.combat=true
        w:advance(1.7)
        hidden(u)
        w.combat=false
        w:advance(1.5)
        eq(u.positions.count,40)
        u:dismiss()
        u:navigate("map",2)
        hidden(u)
        w:advance(1.1)
        hidden(u)
        eq(#w.messages,0)
    end)

    test("clustered Adds can be repeated, moved, attached to arrows, marked and right-clicked",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("live")
        w:advance(.8)
        assert(u.adds.caption:IsVisible() and u.adds.image:IsVisible())
        eq(u.adds.image.texture,l.EC.Kit.asset("UI/Adds"))
        eq(u.adds.caption:GetText(),"Adds")
        for i=1,2 do l:drag(220,-55,110+150*i,247,.3,u.adds) end
        u.tools.Arrow:click()
        l:drag(260,247,261,310,.3)
        u.markToggle:click()
        l:drag(321,-15,260,247,.3,u.markButtons[1])
        l:drag(260,247,225,196,.2)
        w:advance(1.7)
        eq(g:body(),l.app:storedBody())
        for _,c in ipairs({l,g}) do
            local canvas=c.app.window.canvas
            eq(canvas.page.arrows[1].anchor,2)
            eq(canvas.page.tokens[4].anchor,2)
            eq(canvas.page.tokens[2].x,225)
            for i=2,3 do
                local f=canvas.markers[i]
                assert(f:IsVisible() and f.icon:IsVisible() and not f.text:IsVisible())
                eq(f.icon.texture,c.EC.Kit.asset("UI/Adds"))
                eq(f.glyph:GetText(),"")
            end
        end
        l:cursor(410,247)
        g:cursor(410,247)
        w:advance(.4)
        for _,c in ipairs({l,g}) do
            assert(c.app.window.popup:IsVisible())
            eq(c.app.window.popup.text:GetText(),"Adds")
        end
        tap(l,410,247,"RightButton")
        w:advance(.9)
        eq(g:body(),l.app:storedBody())
        eq(#u.canvas.page.tokens,3)
    end)
end
