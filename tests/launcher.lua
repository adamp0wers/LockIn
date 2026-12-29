-- Minimap, AddOn Compartment, binding and Settings behavior on the Lua fixture.
return function(test,World,eq,matches)
    local function addMap(c,clusterOnly)
        local e=c.env
        local map=e.CreateFrame("Frame",nil,e.UIParent)
        map:SetSize(156,156)
        map:SetPoint("TOPRIGHT",e.UIParent,"TOPRIGHT",-30,-45)
        map:SetScale(.85)
        e.UIParent:SetScale(.81)
        map.HookScript=World.Widget.SetScript
        if clusterOnly then e.MinimapCluster={MinimapContainer={Minimap=map}}
        else e.Minimap=map end
        return map
    end

    local function nativeSettings(c)
        local s={registered=0,opened=0}
        function s.RegisterCanvasLayoutCategory(panel,name)
            eq(name,"Lock In!")
            s.panel=panel
            return {GetID=function() return 71619 end}
        end
        function s.RegisterAddOnCategory(category)
            eq(category:GetID(),71619)
            s.registered=s.registered+1
        end
        function s.OpenToCategory(id)
            eq(id,71619)
            s.opened=s.opened+1
            s.panel:SetSize(590,465)
            s.panel:Show()
        end
        c.env.Settings=s
        return s
    end

    local function checkIcon(c,panel,id)
        eq(c.app.db.minimapIcon,id)
        id=id or 31
        eq(c.EC.Launcher.iconChoice(c.app.db),id)
        local path=c.EC.Kit.asset(string.format("UI/Choice%02d",id))
        eq(c.app.launcher.button.icon.texture,path,"minimap artwork")
        eq(panel.headerIcon.texture,path,"settings artwork")
        eq(panel.iconValue:GetText(),string.format("%02d",id))
        eq(panel.name,"Lock In!")
        eq(#panel.iconChoices,36)
        for i,b in ipairs(panel.iconChoices) do
            eq(b.ecName,string.format("Minimap icon %02d",i))
            eq(b.icon.texture,c.EC.Kit.asset(string.format("UI/Choice%02d",i)))
            eq(b.active,i==id)
            eq(b.check:IsShown(),i==id)
            eq(b.checkBase:IsShown(),i==id)
            eq(b.ring:IsShown(),i==id or b.hot==true)
        end
    end

    test("copied character files load once and the current file always wins",function()
        local w=World.new(1,"SOLO")
        local old={notes={"Stand by the north gate"},minimapIcon=23,minimapAngle=82,autoOpen=false}
        local c=w:add(1,nil,nil,{db=old})
        eq(c.env.LockInDB,c.app.db)
        eq(c.app.db.notes[1],"Stand by the north gate")
        eq(c.app.db.minimapAngle,82)
        eq(c.app.db.autoOpen,false)
        eq(c.EC.Launcher.iconChoice(c.app.db),23)
        local current=w:add(1,{notes={"Current"}},nil,{db=old})
        eq(current.app.db.notes[1],"Current")
        eq(current.EC.Launcher.iconChoice(current.app.db),31)
        local wrong=w:add(1,nil,nil,{db="invalid"})
        eq(type(wrong.app.db),"table")
        local both=w:add(1,nil,nil,{db=old,enabled=true})
        eq(both.app.net,nil)
        eq(both.env.LockInDB,nil)
        eq(both.env.SlashCmdList.LOCKIN,nil)
        assert(both.log[1]:find("Disable Encounter Coordinator",1,true))
    end)

    test("all 36 native icon choices preview on hover and immediately update both icons",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1,{minimapAngle=34})
        local native=nativeSettings(c)
        addMap(c)
        local state=c.EC.Launcher.install(c.app)
        c:cmd("settings")
        local p=native.panel
        checkIcon(c,p,nil)
        local widgets=#c.widgets
        local anchor=state.button.anchors[1]
        for i,b in ipairs(p.iconChoices) do
            assert(b:IsVisible() and b:IsEnabled() and b.ring:IsVisible()==b.active)
            local normal=b.icon.alpha
            b:invoke("OnEnter")
            assert(b.ring:IsVisible() and not b.check:IsVisible() and b.icon.alpha>normal)
            eq(p.iconValue:GetText():sub(1,2),string.format("%02d",i))
            eq(c.app.db.minimapIcon,i>1 and i-1 or nil,"hover must not change the choice")
            b:click()
            b:invoke("OnLeave")
            checkIcon(c,p,i)
            eq(c.app.db.minimapAngle,34)
            eq(state.button.anchors[1],anchor)
        end
        eq(#c.widgets,widgets,"selection must reuse the controls")
        p.toggles.showMinimap:click()
        p.iconChoices[3]:click()
        checkIcon(c,p,3)
        assert(not state.button:IsShown())
        p.resetIcon:click()
        checkIcon(c,p,nil)
        assert(state.button:IsShown())
        eq(c.app.db.minimapAngle,215)
        p.iconChoices[20]:click()
        p:OnDefault()
        checkIcon(c,p,nil)
        eq(#w.messages,0)
    end)

    test("the Lock In! chevrons are the default artwork and explicit saved preferences survive an update",function()
        local w=World.new(1,"SOLO")
        for _,id in ipairs({15,23,24,30,31,36}) do
            local c=w:add(1,{minimapIcon=id,minimapAngle=97})
            addMap(c)
            local state=c.EC.Launcher.install(c.app)
            c:cmd("settings")
            checkIcon(c,state.fallback,id)
            eq(c.app.db.minimapAngle,97)
            local pick=state.fallback.iconChoices[21]
            pick:invoke("OnEnter")
            eq(state.fallback.iconValue:GetText(),"21")
            pick:invoke("OnLeave")
            checkIcon(c,state.fallback,id)
            c:cmd("minimap reset")
            checkIcon(c,state.fallback,nil)
        end
    end)

    test("minimap art persists per character and rejects invalid saved or direct choices",function()
        local w=World.new(1,"SOLO")
        local invalid={0,-1,37,1.5,math.huge,0/0,"05",false,true,{}}
        for _,value in ipairs(invalid) do
            local c=w:add(1,{minimapIcon=value})
            eq(c.app.db.minimapIcon,nil)
        end
        local initial=w:add(1,{minimapAngle=53,showMinimap=false})
        assert(initial.EC.Launcher.setIcon(initial.app,17))
        local other=w:add(1)
        eq(other.app.db.minimapIcon,nil)
        local c=w:add(1,initial.app.db)
        addMap(c,true)
        local api=c.EC.Launcher
        local state=api.install(c.app)
        c:cmd("settings")
        checkIcon(c,state.fallback,17)
        for _,value in ipairs(invalid) do
            eq(api.setIcon(c.app,value),false)
            checkIcon(c,state.fallback,17)
        end
        local native=nativeSettings(c)
        api.install(c.app)
        c:cmd("settings")
        assert(api.setIcon(c.app,1))
        checkIcon(c,native.panel,1)
        checkIcon(c,state.fallback,1)
        assert(api.setIcon(c.app,nil))
        checkIcon(c,native.panel,nil)
        checkIcon(c,state.fallback,nil)
        eq(c.app.db.minimapAngle,53)
        assert(not state.button:IsShown())
        native.panel.iconChoices[10]:click()
        c:cmd("minimap reset")
        checkIcon(c,state.fallback,nil)
        checkIcon(c,native.panel,nil)
        assert(state.button:IsShown())
        eq(#w.messages,0)
    end)

    test("three rows of twelve minimap sprites fit compact and full-size settings panels",function()
        local function inside(parent,child)
            local px,py,pw,ph=parent:box()
            local x,y,w,h=child:box()
            assert(x>=px-.01 and y>=py-.01 and x+w<=px+pw+.01 and y+h<=py+ph+.01,"outside panel")
        end
        local function check(p)
            local controls={p.resetIcon,p.resetWindow,p.status,p.smaller,p.larger,p.headerIcon,p.iconValue,p.close}
            for _,row in pairs(p.toggles) do controls[#controls+1]=row end
            for i,b in ipairs(p.iconChoices) do
                controls[#controls+1]=b
                inside(b,b.icon)
                inside(b,b.ring)
                inside(b,b.check)
                assert(b.icon:GetWidth()>=32 and b.icon:GetWidth()<=34)
                eq(b.icon:GetWidth(),b.icon:GetHeight())
                local x,y=b:box()
                local rx,ry=p.iconChoices[1+math.floor((i-1)/12)*12]:box()
                eq(y,ry,"row alignment")
                if i>12 then
                    local cx,cy=p.iconChoices[i-12]:box()
                    eq(x,cx,"column alignment")
                    assert(y>cy)
                end
            end
            for i,b in ipairs(controls) do
                inside(p,b)
                local x,y,w,h=b:box()
                for j=1,i-1 do
                    local u,v,a,d=controls[j]:box()
                    assert(x+w<=u+.01 or u+a<=x+.01 or y+h<=v+.01 or v+d<=y+.01,"overlapping settings controls")
                end
            end
        end
        local c=World.new(1,"SOLO"):add(1)
        addMap(c)
        local state=c.EC.Launcher.install(c.app)
        c:cmd("settings")
        local fallback=state.fallback
        local native=nativeSettings(c)
        c.EC.Launcher.install(c.app)
        c:cmd("settings")
        for _,size in ipairs({{320,240},{500,390},{536,452},{590,465},{854,480},{1920,1080}}) do
            native.panel:SetSize(size[1],size[2])
            native.panel:invoke("OnSizeChanged")
            check(native.panel)
            fallback:Hide()
            c.env.UIParent:SetSize(size[1],size[2])
            fallback:Show()
            inside(c.env.UIParent,fallback)
            check(fallback)
        end
    end)

    test("launcher leaves the offline client alone and bindings delegate to slash actions",function()
        local c=World.new(1,"SOLO"):add(1)
        local state,e=c.app.launcher,c.env
        assert(state and not state.button and not state.panel)
        assert(e.BINDING_HEADER_LOCKIN and e.BINDING_NAME_EC_OPEN and e.BINDING_NAME_EC_MAP)
        local count=#c.widgets
        c:cmd("settings")
        c:cmd("minimap hide")
        eq(#c.widgets,count)
        eq(c.app.db.showMinimap,false)
        eq(c.EC.Launcher.command(c.app,"map",""),false)
        eq(c.EC.Launcher.command(c.app,"",""),false)
        local calls={}
        c.app.command=function(_,s) calls[#calls+1]=s end
        e.LockIn_Toggle()
        e.LockIn_OpenMap()
        e.LockIn_Compartment("LockIn","LeftButton")
        e.LockIn_Compartment("LockIn","RightButton")
        eq(table.concat(calls,"/"),"/map//settings")
    end)

    test("minimap opens the actual briefing, binding opens the map and closing ends live",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        addMap(l)
        local button=l.EC.Launcher.install(l.app).button
        button:click("LeftButton")
        local win=l.app.window
        eq(win.mode,"map")
        assert(win.briefingFrame:IsVisible())
        assert(win.frame:IsVisible() and not l.app.net.out)
        l.env.LockIn_OpenMap()
        eq(win.mode,"map")
        win.action:click()
        w:advance(1)
        matches(l,g)
        assert(g.app.window.frame:IsVisible())
        button:click("LeftButton")
        w:advance(.6)
        assert(not win.frame:IsShown() and not l.app.net.out)
        assert(g.app.net.remote.ended)
        l.env.LockIn_Compartment("LockIn","LeftButton")
        assert(win.frame:IsVisible() and not l.app.net.out)
        eq(win.mode,"map")
    end)

    test("temporary UI hiding keeps the leader live but an explicit close stops presentation",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        l:cmd("live")
        w:advance(1)
        local session=l.app.net.out.sid
        local win=l.app.window
        -- The native client also calls OnHide on children of hidden frames.
        l.env.UIParent:Hide()
        win.frame:invoke("OnHide")
        assert(win.frame:IsShown() and not win.frame:IsVisible())
        eq(l.app.net.out.sid,session)
        l.env.UIParent:Show()
        win.frame:invoke("OnShow")
        win:navigate("map",2)
        l.app:phase(2)
        w:advance(.8)
        eq(g.app.net.remote.sid,session)
        matches(l,g)
        win.dismissMap:click()
        w:advance(.5)
        assert(not l.app.net.out and g.app.net.remote.ended)
    end)

    test("automatic opening can be disabled while the minimap still follows new plans",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1),w:add(2,{autoOpen=false})
        addMap(g)
        local button=g.EC.Launcher.install(g.app).button
        l:cmd("live")
        w:advance(1)
        matches(l,g)
        assert(not g.app.window,"auto-open preference ignored")
        button:click("LeftButton")
        local win=g.app.window
        assert(win.follow and not win.editing and win.frame:IsVisible())
        eq(win.boss,1)
        button:click("LeftButton")
        l.app.window:navigate("map",2)
        assert(l.app:addPhase("Second pull"))
        w:advance(1)
        matches(l,g)
        assert(not win.frame:IsShown())
        button:click("LeftButton")
        eq(win.mode,"map")
        eq(win.boss,2)
        eq(win.canvas.page,g.app.net.remote.plan.pages[2])
    end)

    test("/lockin and legacy /ec and /ecoord slash commands open the same window",function()
        local c=World.new(1,"SOLO"):add(1)
        eq(c.env.SLASH_LOCKIN1,"/lockin")
        eq(c.env.SLASH_LOCKIN3,"/ecoord")
        eq(c.env.SLASH_LOCKIN2,"/ec")
        c.env.SlashCmdList.LOCKIN("map")
        assert(c.app.window.frame:IsShown())
        c:cmd()
        assert(not c.app.window.frame:IsShown())
    end)

    test("presenting after reload uses the selected briefing even with an older saved boss map",function()
        local w=World.new(2,"RAID")
        local old=w:add(1)
        old:cmd("map")
        old.app.window:navigate("guide",2)
        eq(old.app.db.boss,1)
        eq(old.app.db.guideBoss,2)
        local l,g=w:add(1,old.app.db),w:add(2)
        l:cmd("live")
        w:advance(1)
        eq(l.app.plan.boss,2)
        matches(l,g)
    end)

    test("minimap drag uses effective scale and survives reload, hide, show and reset",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1,{minimapAngle="bad"})
        local map=addMap(c,true)
        local state=c.EC.Launcher.install(c.app)
        local button=state.button
        eq(c.app.db.minimapAngle,215)
        eq(button:GetWidth(),34)
        assert(button.icon.texture:find("UI\\Choice31.tga",1,true))
        local function mouse(dx,dy)
            local mx,my=map:GetCenter()
            local s=map:GetEffectiveScale()
            c.x,c.y=(mx+dx)*s,(my+dy)*s
        end
        mouse(111,0)
        button:invoke("OnMouseDown","LeftButton")
        button:invoke("OnDragStart")
        assert(math.abs(c.app.db.minimapAngle%360)<.001)
        mouse(0,120)
        w:advance(.08)
        assert(math.abs(c.app.db.minimapAngle-90)<.001)
        mouse(-125,0)
        button:invoke("OnDragStop")
        assert(not button:GetScript("OnUpdate"))
        assert(math.abs(c.app.db.minimapAngle-180)<.001)
        button:click()
        assert(not c.app.window,"releasing a drag must not toggle the board")
        map:SetSize(182,182)
        map:invoke("OnSizeChanged")
        assert(math.abs(button.anchors[1][4]+94)<.01)
        c:cmd("minimap HIDE")
        assert(not button:IsShown())
        local nextClient=w:add(1,c.app.db)
        addMap(nextClient)
        local nextButton=nextClient.EC.Launcher.install(nextClient.app).button
        assert(not nextButton:IsShown())
        nextClient:cmd("minimap show")
        assert(nextButton:IsShown())
        assert(math.abs(nextClient.app.db.minimapAngle-180)<.001)
        nextClient:cmd("minimap")
        assert(not nextButton:IsShown())
        nextClient:cmd("minimap reset")
        assert(nextButton:IsShown())
        eq(nextClient.app.db.minimapAngle,215)
        eq(#w.messages,0)
    end)

    test("right-click opens registered settings, toggles apply and status stays local",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local native=nativeSettings(c)
        addMap(c)
        local app,db=c.app,c.app.db
        local state=c.EC.Launcher.install(app)
        eq(c.EC.Launcher.install(app),state)
        eq(native.registered,1)
        state.button:click("RightButton")
        eq(native.opened,1)
        c:cmd("options")
        c:cmd("settings")
        eq(native.opened,3)
        local p=native.panel
        assert(p:IsVisible() and not state.fallback)
        p.toggles.showMinimap:click()
        assert(not state.button:IsShown())
        p.resetIcon:click()
        assert(state.button:IsShown())
        app.pendingOpen=314
        p.toggles.autoOpen:click()
        eq(db.autoOpen,false)
        eq(app.pendingOpen,nil)
        p.toggles.highlight:click()
        eq(db.highlight,false)
        p.larger:click()
        eq(db.scale,1.1)
        eq(p.percent:GetText(),"110%")
        for i=1,4 do p.larger:click() end
        eq(db.scale,1.5)
        assert(not p.larger:IsEnabled())
        for i=1,9 do p.smaller:click() end
        eq(db.scale,.6)
        assert(not p.smaller:IsEnabled())
        local logs=#c.log
        p.status:click()
        assert(#c.log>logs)
        eq(#w.messages,0)
        p:OnDefault()
        eq(db.scale,1)
        assert(db.autoOpen and db.highlight and db.showMinimap)
        local action
        app.command=function(_,s) action=s end
        p.resetWindow:click()
        eq(action,"reset")
        state.button:click("LeftButton")
        eq(action,"")
    end)

    test("compartment tooltips respect ownership and missing category API falls back",function()
        local c=World.new(1,"SOLO"):add(1)
        local e=c.env
        local map=addMap(c)
        local state=c.EC.Launcher.install(c.app)
        local tip={lines={}}
        function tip:SetOwner(owner) self.owner=owner end
        function tip:IsOwned(owner) return self.owner==owner end
        function tip:SetText(text) self.title=text end
        function tip:AddLine(text) self.lines[#self.lines+1]=text end
        function tip:Show() self.shown=true end
        function tip:Hide() self.shown=false end
        e.GameTooltip=tip
        state.button:invoke("OnEnter")
        eq(tip.owner,state.button)
        eq(tip.title,"Lock In!")
        assert(tip.shown and #tip.lines==4)
        e.LockIn_CompartmentEnter("LockIn",map)
        state.button:invoke("OnLeave")
        assert(tip.shown)
        e.LockIn_CompartmentLeave("LockIn",map)
        assert(not tip.shown)
        state.button:click("RightButton")
        assert(state.fallback and state.fallback:IsShown())
        state.fallback.close:click()
        assert(not state.fallback:IsShown())
        local native=nativeSettings(c)
        native.OpenToCategory=function() error("unavailable") end
        c.EC.Launcher.install(c.app)
        c:cmd("options")
        assert(state.fallback:IsShown())
    end)
end
