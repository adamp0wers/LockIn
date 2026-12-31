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

    local function checkIcon(c,panel)
        local path=c.EC.Kit.asset("UI/Minimap")
        assert(path:find("Media\\UI\\Minimap.tga",1,true))
        eq(c.app.launcher.button.icon.texture,path,"minimap artwork")
        eq(panel.headerIcon.texture,path,"settings artwork")
        eq(panel.headerIcon:GetWidth(),34,"settings header keeps its original size")
        eq(panel.name,"Lock In!")
        assert(not panel.iconChoices and not panel.iconValue and not panel.resetIcon)
        assert(not c.EC.Launcher.setIcon and not c.EC.Launcher.iconChoice)
        for _,f in ipairs(c.widgets) do
            if type(f.texture)=="string" then
                assert(not f.texture:find("UI\\Choice",1,true),"obsolete icon loaded")
            end
        end
    end

    local function tooltip(c)
        local tip={}
        function tip:SetOwner(owner) self.owner=owner end
        function tip:IsOwned(owner) return self.owner==owner end
        function tip:SetText(text) self.title,self.lines=text,{} end
        function tip:AddLine(text) self.lines[#self.lines+1]=text end
        function tip:Show() self.shown=true end
        function tip:Hide() self.shown=false self.owner=nil end
        c.env.GameTooltip=tip
        return tip
    end

    local function reminder(button,reason)
        eq(button.reminder,reason,"minimap reminder")
        eq(button.pulse:IsShown(),reason~=nil,"pulse visibility")
        eq(button.pulse:IsVisible(),reason~=nil,"pulse on screen")
        assert(not button.pulse.mouse and not button:GetScript("OnUpdate"))
    end

    test("copied character files load once and the current file always wins",function()
        local w=World.new(1,"SOLO")
        local old={notes={"Stand by the north gate"},minimapIcon=23,minimapAngle=82,autoOpen=false}
        local c=w:add(1,nil,nil,{db=old})
        eq(c.env.LockInDB,c.app.db)
        eq(c.app.db.notes[1],"Stand by the north gate")
        eq(c.app.db.minimapAngle,82)
        eq(c.app.db.autoOpen,false)
        addMap(c)
        eq(c.EC.Launcher.install(c.app).button.icon.texture,c.EC.Kit.asset("UI/Minimap"))
        local current=w:add(1,{notes={"Current"}},nil,{db=old})
        eq(current.app.db.notes[1],"Current")
        eq(current.app.db.minimapAngle,215)
        local wrong=w:add(1,nil,nil,{db="invalid"})
        eq(type(wrong.app.db),"table")
        local both=w:add(1,nil,nil,{db=old,enabled=true})
        eq(both.app.net,nil)
        eq(both.env.LockInDB,nil)
        eq(both.env.SlashCmdList.LOCKIN,nil)
        assert(both.log[1]:find("Disable Encounter Coordinator",1,true))
    end)

    test("settings and minimap always show the official art, including after character upgrades",function()
        local w=World.new(1,"SOLO")
        for _,id in ipairs({1,23,31,36,-1,37,1.5,math.huge,0/0,"05",false,true,{}}) do
            local c=w:add(1,{minimapIcon=id,minimapAngle=97,showMinimap=false})
            addMap(c,true)
            local state=c.EC.Launcher.install(c.app)
            c:cmd("settings")
            checkIcon(c,state.fallback)
            assert(not state.button:IsShown())
            eq(c.app.db.minimapAngle,97)
            local native=nativeSettings(c)
            c.EC.Launcher.install(c.app)
            c:cmd("settings")
            checkIcon(c,native.panel)
            native.panel.toggles.showMinimap:click()
            assert(state.button:IsShown())
            eq(state.fallback.toggles.showMinimap.mode:GetText(),"On")
            local anchor=state.button.anchors[1]
            local widgets=#c.widgets
            state.button:invoke("OnEnter")
            checkIcon(c,native.panel)
            state.button:invoke("OnLeave")
            eq(state.button.anchors[1],anchor)
            eq(#c.widgets,widgets,"hover must reuse existing controls")
            c:cmd("minimap reset")
            checkIcon(c,state.fallback)
            checkIcon(c,native.panel)
            eq(c.app.db.minimapAngle,215)
            assert(state.button:IsShown())
            native.panel:OnDefault()
            checkIcon(c,native.panel)
            reminder(state.button,nil)
        end
        eq(#w.messages,0)
    end)

    test("native and standalone settings keep labels and controls unclipped and separate",function()
        local function inside(parent,child)
            local px,py,pw,ph=parent:box()
            local x,y,w,h=child:box()
            assert(w>0 and h>0 and x>=px-.01 and y>=py-.01 and x+w<=px+pw+.01 and y+h<=py+ph+.01,
                "outside panel or control: "..child:GetText())
            if child.kind=="FontString" then
                assert(child:GetUnboundedStringWidth()<=child:GetWidth()+.01,"clipped label: "..child:GetText())
                assert(child:GetStringHeight()<=child:GetHeight()+.01,"clipped line: "..child:GetText())
            end
        end
        local c=World.new(1,"SOLO"):add(1)
        local function check(p)
            local controls={p.resetMinimap,p.resetWindow,p.status,p.smaller,p.percent,p.larger,p.headerIcon,p.close}
            local body=p.headerIcon:GetParent()
            for _,row in pairs(p.toggles) do
                controls[#controls+1]=row
                inside(row,row.mode)
                inside(row,row.caption)
                local x,_,w=row.caption:box()
                assert(x+w<=row.mode:box(),"toggle text overlaps state")
            end
            for _,f in ipairs(c.widgets) do
                if f.kind=="FontString" and f:GetParent()==body and f~=p.percent then
                    controls[#controls+1]=f
                end
            end
            for i,b in ipairs(controls) do
                inside(p,b)
                if b.caption then inside(b,b.caption) end
                local x,y,w,h=b:box()
                for j=1,i-1 do
                    local u,v,a,d=controls[j]:box()
                    assert(x+w<=u+.01 or u+a<=x+.01 or y+h<=v+.01 or v+d<=y+.01,"overlapping settings controls")
                end
            end
        end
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

    test("hover pulses and flashes the original icon without changing the click area or creating a reminder",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        addMap(c)
        local button=c.EC.Launcher.install(c.app).button
        local anchor,size=button.anchors[1],button:GetWidth()
        local f=button.hoverPulse
        local tip=tooltip(c)
        local widgets=#c.widgets
        assert(not f:IsVisible() and not f.mouse)
        eq(f.shine.texture,button.icon.texture)
        eq(f.shine.blend,"ADD")
        for i=1,3 do
            button:invoke("OnEnter")
            assert(tip.shown and f:IsVisible())
            local initial,light=button.icon:GetWidth(),f.shine.alpha
            eq(initial,28,"hover expands the icon by three units")
            eq(f.rim:GetWidth(),32)
            w:advance(.325)
            assert(button.icon:GetWidth()<initial and f.shine.alpha<light/2)
            w:advance(.325)
            assert(f.shine.alpha>light*.95 and button.icon:GetWidth()<initial)
            eq(button.anchors[1],anchor)
            eq(button:GetWidth(),size)
            reminder(button,nil)
            button:invoke("OnLeave")
            eq(button.icon:GetWidth(),size)
            eq(button.icon.alpha,.94)
            assert(not f:IsVisible() and not tip.shown)
        end
        eq(#c.widgets,widgets)
        button:invoke("OnEnter")
        button:invoke("OnDragStart")
        assert(not f:IsShown() and button:GetScript("OnUpdate"))
        button:invoke("OnEnter")
        assert(not f:IsShown())
        button:invoke("OnDragStop")
        button:invoke("OnEnter")
        c:cmd("minimap hide")
        c:cmd("minimap show")
        assert(not f:IsShown() and not button:GetScript("OnUpdate"))
        eq(button.icon:GetWidth(),size)
        eq(#w.messages,0)
    end)

    test("a closed viewer pulses across updates, settings and drags until it opens or the leader stops",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2,{autoOpen=false})
        addMap(l)
        addMap(g)
        local leader=l.EC.Launcher.install(l.app).button
        local button=g.EC.Launcher.install(g.app).button
        local tip=tooltip(g)
        reminder(button,nil)
        l:cmd("live")
        w:advance(1)
        matches(l,g)
        reminder(leader,nil)
        reminder(button,"closed")
        assert(not g.app.window)
        local pulse=button.pulse
        eq(pulse.rim:GetWidth(),31)
        eq(pulse.rim:GetHeight(),31)
        eq(pulse.rim.anchors[1][4],-3)
        eq(pulse.rim.anchors[1][5],3)
        assert(pulse.wave:GetWidth()>=31 and pulse.wave:GetWidth()<=46)
        local started,width,alpha=pulse.started,pulse.wave:GetWidth(),pulse.rim.alpha
        local widgets=#g.widgets
        w:advance(.4)
        assert(width~=pulse.wave:GetWidth() and alpha~=pulse.rim.alpha,"stationary pulse")
        l.app.window:navigate("map",3)
        w:advance(30,.1)
        matches(l,g)
        reminder(button,"closed")
        eq(pulse.started,started,"ordinary updates must not restart the animation")
        eq(#g.widgets,widgets,"a long reminder must reuse its rings")
        button:invoke("OnEnter")
        assert(tip.shown and tip.lines[1]:find(w.roster[1].full,1,true))
        w:advance(.4)
        assert(button.hoverPulse:IsVisible() and button.pulse:IsVisible())
        eq(button.hoverPulse.rim.alpha,0)
        button:invoke("OnLeave")
        eq(button.pulse.started,started)
        assert(not button.hoverPulse:IsShown())
        reminder(button,"closed")
        button:click("RightButton")
        reminder(button,"closed")
        assert(not g.app.window)
        g.app.launcher.fallback.close:click()
        g:cmd("minimap hide")
        reminder(button,nil)
        g:cmd("minimap show")
        reminder(button,"closed")
        button:invoke("OnMouseDown","LeftButton")
        button:invoke("OnDragStart")
        w:advance(.1)
        button:invoke("OnDragStop")
        button:click()
        assert(not g.app.window)
        reminder(button,"closed")
        button:click()
        local win=g.app.window
        assert(win.frame:IsVisible() and win.follow)
        eq(win.boss,3)
        reminder(button,nil)
        win.dismissMap:click()
        reminder(button,"closed")
        button:invoke("OnEnter")
        l:cmd("stop")
        w:advance(.7)
        assert(g.app.net.remote.ended and not win.frame:IsShown())
        reminder(button,nil)
        assert(not table.concat(tip.lines," "):find("sharing a live map",1,true))
    end)

    test("incomplete, paused and stale sessions cannot invite a viewer to a live map",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1),w:add(2,{autoOpen=false})
        addMap(g)
        local button=g.EC.Launcher.install(g.app).button
        l:cmd("live")
        local sid=l.app.net.out.sid
        g:event("CHAT_MSG_ADDON",g.prefix,"H"..sid..":1:","PARTY",w.roster[1].full)
        assert(g.app.net.remote and not g.app.net.remote.plan)
        reminder(button,nil)
        w:advance(1)
        matches(l,g)
        reminder(button,"closed")
        w:lock(true)
        reminder(button,nil)
        w:lock(false)
        w:advance(1)
        reminder(button,"closed")
        g.env.UnitIsConnected=function(unit) return unit~="party1" end
        g:event("GROUP_ROSTER_UPDATE")
        w:advance(.4)
        reminder(button,nil)
        g.env.UnitIsConnected=function() return true end
        g:event("GROUP_ROSTER_UPDATE")
        w:advance(.4)
        reminder(button,"closed")
        w.onSend=function(m) if m.from==1 then m.drop=2 end end
        w:advance(27,.15)
        assert(g.app.net.remote.stale and not g.app.net.remote.ended)
        reminder(button,nil)
        w.onSend=nil
        l.app.window:navigate("map",2)
        w:advance(2)
        assert(not g.app.net.remote.stale)
        matches(l,g)
        reminder(button,"closed")
        w.mode="SOLO"
        w:notify("GROUP_LEFT")
        w:advance(.3)
        reminder(button,nil)
    end)

    -- Only the game event and presenter reports can supply an answer.
    local function readyGroup(auto)
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2,{autoOpen=auto})
        addMap(l)
        addMap(g)
        local leader=l.EC.Launcher.install(l.app).button
        local button=g.EC.Launcher.install(g.app).button
        local native={calls=0,answers=0}
        local function confirm() native.answers=native.answers+1 end
        for _,c in ipairs({l,g}) do
            c.env.GetReadyCheckTimeLeft=function() return 0 end
            c.env.GetReadyCheckStatus=function() return "waiting" end
            c.env.ConfirmReadyCheck=confirm
            c.env.C_PartyInfo={
                ConfirmReadyCheck=confirm,
                DoReadyCheck=function()
                    native.calls=native.calls+1
                    w:notify("READY_CHECK",w.roster[1].full,5)
                end,
            }
        end
        l:cmd("map").action:click()
        eq(native.calls,1)
        w:advance(1)
        matches(l,g)
        reminder(leader,nil)
        reminder(button,not auto and "closed" or nil)
        return w,l,g,button,native
    end

    test("an unanswered native check pulses at timeout on an open map and acknowledges without answering",function()
        local w,l,g,button,native=readyGroup(true)
        local tip=tooltip(g)
        local win=g.app.window
        assert(win.frame:IsVisible() and win.follow)
        button:invoke("OnEnter")
        w:advance(3.8)
        reminder(button,nil)
        -- No READY_CHECK_FINISHED event. The client still reaches the deadline.
        w:advance(1)
        reminder(button,"missed")
        reminder(l.app.launcher.button,nil)
        assert(table.concat(tip.lines," "):find("Ready check missed",1,true))
        button:invoke("OnLeave")
        assert(not button.hoverPulse:IsVisible())
        reminder(button,"missed")
        button:click("RightButton")
        reminder(button,"missed")
        g.app.launcher.fallback.close:click()
        w:advance(12,.1)
        reminder(button,"missed")
        win:navigate("map",3)
        assert(win.inspect)
        button:click("LeftButton")
        assert(win.frame:IsVisible() and win.follow and not win.inspect)
        eq(win.boss,l.app.plan.boss)
        reminder(button,nil)
        w:advance(12,.1)
        reminder(button,nil)
        for _,c in ipairs({l,g}) do
            local results,active=c.EC.Ready.status(c.app)
            eq(active,false)
            eq(results[g.app.roster.me],"noanswer","opening a map cannot answer for a player")
        end
        eq(native.answers,0)
        eq(native.calls,1)
        button:click()
        reminder(button,"closed")
        button:click()
        reminder(button,nil)
        assert(win.frame:IsVisible())
    end)

    test("an early finish distinguishes explicit Ready and Not Ready, cancellation and silence",function()
        for _,outcome in ipairs({"ready","notready","cancelled","noanswer"}) do
            local w,l,g,button,native=readyGroup(true)
            if outcome=="ready" or outcome=="notready" then
                w:notify("READY_CHECK_CONFIRM","raid2",outcome=="ready")
            end
            w:notify("READY_CHECK_FINISHED",outcome=="cancelled")
            w:advance(1)
            local reason=outcome=="noanswer" and "missed" or nil
            reminder(button,reason)
            if outcome~="cancelled" then
                eq(g.EC.Ready.status(g.app)[g.app.roster.me],outcome)
            end
            w:advance(6,.1)
            reminder(button,reason)
            if reason then
                w:advance(56,.2)
                assert(g.app.window.frame:IsVisible() and l.app.net.out)
                reminder(button,nil)
            end
            g:cmd()
            reminder(button,"closed")
            eq(native.answers,0)
        end
    end)

    test("a closed viewer can acknowledge a missed check, and stale or ended checks stop pulsing",function()
        for _,outcome in ipairs({"open","stale","end"}) do
            local w,l,g,button,native=readyGroup(false)
            w:advance(5)
            reminder(button,"missed")
            assert(not g.app.window)
            if outcome=="open" then
                button:click()
                w:advance(1)
                assert(g.app.window.frame:IsShown() and g.app.window.follow)
                reminder(button,nil)
                eq(g.EC.Ready.status(g.app)[g.app.roster.me],"noanswer")
            elseif outcome=="stale" then
                w.onSend=function(m) if m.from==1 then m.drop=2 end end
                w:advance(27,.15)
                assert(g.app.net.remote.stale)
            else
                l:cmd("stop")
                w:advance(1)
                assert(g.app.net.remote.ended)
            end
            reminder(button,nil)
            eq(native.answers,0)
        end
    end)

    test("the compartment acknowledges the current check even with the minimap hidden",function()
        local w,l,g,button,native=readyGroup(true)
        local first=g.app.net.remote
        local win=g.app.window
        g:cmd("minimap hide")
        w:advance(5)
        reminder(button,nil)
        local tip=tooltip(g)
        local owner=g.env.Minimap
        g.env.LockIn_CompartmentEnter("LockIn",owner)
        assert(table.concat(tip.lines," "):find("Ready check missed",1,true))
        g.env.LockIn_CompartmentLeave("LockIn",owner)
        g.env.LockIn_Compartment("LockIn","RightButton")
        assert(not first.missedSeen)
        g.app.launcher.fallback.close:click()
        g.env.LockIn_Compartment("LockIn","LeftButton")
        assert(win.frame:IsVisible() and win.follow and first.missedSeen)
        g:cmd("minimap show")
        reminder(button,nil)
        eq(g.EC.Ready.status(g.app)[g.app.roster.me],"noanswer")

        -- Acknowledgement belongs to one presentation, not the character.
        l:cmd("stop")
        w:advance(16,.1)
        l.app.window.action:click()
        w:advance(6,.1)
        assert(g.app.net.remote~=first and win.frame:IsVisible())
        reminder(button,"missed")
        eq(native.calls,2)
        eq(native.answers,0)
    end)

    test("an automatic opening after combat does not acknowledge a missed ready check",function()
        local w,l,g,button,native=readyGroup(true)
        l:cmd("stop")
        w:advance(16,.1)
        g:cmd()
        assert(not g.app.window.frame:IsShown())
        -- The presenter is out of combat and can send a check. Only this
        -- viewer has to defer displaying the map.
        g.env.InCombatLockdown=function() return true end
        l.app.window.action:click()
        w:advance(1)
        assert(g.app.pendingOpen and not g.app.window.frame:IsShown())
        reminder(button,"closed")
        w:advance(5)
        reminder(button,"missed")
        g.env.InCombatLockdown=function() return false end
        w:advance(.5)
        assert(g.app.window.frame:IsVisible() and not g.app.pendingOpen)
        reminder(button,"missed")
        button:click()
        reminder(button,nil)
        assert(g.app.window.frame:IsVisible())
        eq(native.answers,0)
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
        -- Simulate a saved character from before the map and briefing merged.
        old.app.db.lastView,old.app.db.guideBoss="guide",2
        eq(old.app.db.boss,1)
        eq(old.app.db.guideBoss,2)
        local l,g=w:add(1,old.app.db),w:add(2)
        l:cmd("live")
        w:advance(1)
        eq(l.app.plan.boss,2)
        eq(l.app.window.mode,"map")
        assert(l.app.window.briefingFrame:IsVisible())
        matches(l,g)
    end)

    test("minimap drag uses effective scale and survives reload, hide, show and reset",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1,{minimapAngle="bad"})
        local map=addMap(c,true)
        local state=c.EC.Launcher.install(c.app)
        local button=state.button
        eq(c.app.db.minimapAngle,215)
        eq(button:GetWidth(),25)
        eq(button:GetHeight(),25)
        eq(button.icon:GetWidth(),25)
        eq(button.icon:GetHeight(),25)
        eq(button.icon.texture,c.EC.Kit.asset("UI/Minimap"))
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
        p.resetMinimap:click()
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
        local tip=tooltip(c)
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
