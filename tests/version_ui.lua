-- The manual check is usable before sharing a board. It must never start a
-- presentation, open the addon's window for a peer, or include a private draft.
return function(World,test,eq)
    local function contained(item,parent)
        local x,y,w,h=item:box()
        local left,top,width,height=parent:box()
        assert(x>=left-1 and y>=top-1 and x+w<=left+width+1 and y+h<=top+height+1,
            "version detail outside its parent")
        if item.kind=="FontString" then
            assert(item:GetUnboundedStringWidth()<=item:GetWidth()+1,"clipped text "..item:GetText())
        end
    end

    local function control(c)
        local win=c.app.window
        local button=win.versionBadge
        assert(button:IsVisible(),"missing private version check on "..win.mode)
        assert(not win.viewers:IsVisible(),"a private check must not show a live viewing count")
        eq(button.ecName,button.caption:GetText(),"accessible version label")
        assert(button.outer:IsVisible() and button.fill:IsVisible())
        contained(button,win.frame)
        contained(button.fill,button)
        contained(button.caption,button)
        local x,y,w,h=button:box()
        local encounter=win.mode=="map"
        eq(button.icon:IsVisible(),encounter)
        if encounter then
            local l,t=win.content:box()
            local scale=win.frame:GetEffectiveScale()
            assert(math.abs((x-l)/scale-(win.width-397))<.01 and math.abs((y-t)/scale-18)<.01)
            assert(math.abs(w/scale-156)<.01 and math.abs(h/scale-40)<.01)
            eq(button.icon.texture,c.EC.Kit.asset("UI/Versions"))
            contained(button.icon,button)
            local ix,_,iw=button.icon:box()
            local tx=button.caption:box()
            assert(ix+iw<=tx+.1,"version label overlaps the icon")
        end
        for _,other in ipairs(c.widgets) do
            if other~=button and other.kind=="Button" and other:IsVisible() then
                local a,b,width,height=other:box()
                local dx=math.min(x+w,a+width)-math.max(x,a)
                local dy=math.min(y+h,b+height)-math.max(y,b)
                assert(dx<.1 or dy<.1,"version check overlaps "..(other.ecName or
                    other.caption and other.caption:GetText() or "button"))
            end
        end
        return button
    end

    local function hover(c)
        local button=control(c)
        button:invoke("OnEnter")
        local panel=c.app.window.viewers.panel
        assert(panel and panel:IsVisible(),"version details did not open")
        assert(panel.heading:GetText():lower():find("version",1,true),panel.heading:GetText())
        contained(panel,c.app.window.frame)
        contained(panel.heading,panel)
        contained(panel.subtitle,panel)
        local status=false
        for _,f in ipairs(c.widgets) do
            if f.kind=="FontString" and f:IsVisible() and f.parent==panel.headers[1] then
                assert(f:GetText()~="Live map","live column left in private results")
                if f:GetText()=="Status" then status=true end
            end
        end
        assert(status,"version status header missing")
        return panel
    end

    local function leave(c)
        local win=c.app.window
        win.versionBadge:invoke("OnLeave")
        assert(not win.viewers.panel:IsVisible())
    end

    local function checkResults(c,expected,latest)
        local panel=hover(c)
        local labels,seen={},{}
        local reported,current=0,0
        for _,version in pairs(expected) do
            reported=reported+1
            if version==latest then current=current+1 end
        end
        local total=#c.w.roster
        local ui=c.app.window
        if ui.mode=="map" then
            eq(ui.versionBadge.caption:GetText(),current.." of "..total.." current")
            local bar=ui.versionBadge.progress
            assert(bar:IsVisible())
            contained(bar,ui.versionBadge)
            local fraction=bar:GetWidth()/(ui.versionBadge:GetWidth()-2)
            assert(math.abs(fraction-current/total)<.01,"outdated or missing reports counted as current")
        end
        assert(panel.heading:GetText():find(reported.." of "..total.." reported",1,true))
        assert(panel.subtitle:GetText():find(latest,1,true))
        for i,m in ipairs(c.w.roster) do labels[m.full..(i==c.id and " (you)" or "")]=i end
        eq(panel.headers[2]:IsVisible(),#c.w.roster>20)
        for i=1,#c.w.roster do
            local row=panel.rows[i]
            assert(row and row:IsVisible(),"missing private version row")
            assert(not row.answer or not row.answer:IsVisible(),"ready response shown in a private check")
            contained(row,panel)
            contained(row.name,row)
            contained(row.reason,row)
            contained(row.version,row)
            local label=row.name:GetText()
            local id=assert(labels[label],"unexpected roster name "..label)
            assert(not seen[id],"duplicate roster entry "..label)
            seen[id]=true
            local shown=row.version:GetText():gsub("%s*%*$","")
            eq(shown,expected[id] or "Unknown",label)
            local state=not expected[id] and "No reply" or expected[id]==latest and "Current" or "Update"
            eq(row.reason:GetText(),state,label)
        end
        leave(c)
    end

    local function checkTraffic(w,requester,participants)
        local reports,stamp={}
        local messages=w:withoutDiscovery()
        for _,m in ipairs(messages) do
            local op,when,version=m.data:match("^([QR]v)(%d+):(%d+%.%d+%.%d+)$")
            eq(op,m.from==requester and "Qv" or "Rv","unexpected private packet")
            stamp=stamp or when
            eq(when,stamp,"version reply did not match the request")
            eq(version,w.clients[m.from].app.version)
            assert(not reports[m.from],"repeated version response from "..m.from)
            reports[m.from]=true
        end
        eq(#messages,participants)
        for _,c in pairs(w.clients) do
            assert(reports[c.id],"missing version response")
            assert(not c.app.net.out and not c.app.net.remote,"version request created a board session")
        end
    end

    test("private version controls fit both window widths and hovering never sends a request",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1,nil,{1920,1080}),w:add(2,nil,{854,480})
        for _,c in ipairs({l,g}) do
            local win=c:cmd()
            for pass=1,2 do
                if pass==2 then win.briefing.collapse:click() end
                for _,mode in ipairs({"map","generic","map"}) do
                    c:cmd(mode)
                    local expected=c==g and "map" or mode
                    eq(win.mode,expected)
                    eq(win.briefingFrame:IsVisible(),expected=="map" and pass==1)
                    local button=control(c)
                    eq(button.ecName,"Check versions")
                    eq(button.caption:GetText(),"Check versions")
                    assert(not button.progress:IsVisible())
                    local panel=hover(c)
                    eq(panel.subtitle:GetText(),"Click to check versions")
                    assert(not panel.again:IsVisible())
                    leave(c)
                end
            end
        end
        w:advance(2)
        eq(#w.messages,0)
    end)

    test("a party member can check versions without opening other windows or exposing the leader's draft",function()
        local w=World.new(5,"PARTY")
        w.latency=.05
        local versions={"0.9.99","0.10.0","0.10.0","0.9.8","0.10.0"}
        for i,version in ipairs(versions) do
            local c=w:add(i,{autoOpen=i~=4})
            c.app.version=version
        end
        local l,g=w.clients[1],w.clients[2]
        local win=l:cmd()
        win.briefing.tabs.notes:click()
        win.briefing.editNote:click()
        win.multiInput:SetText("Private tank rotation")
        win.dialogSave:click()
        l:drag(100,-12,211,264,.2,win.labelControl)
        assert(win.input:IsVisible())
        win.input:SetText("Private stack")
        win.dialogSave:click()
        g:cmd()
        local host,member=l.app:storedBody(),g.app:storedBody()
        eq(#w.messages,0)
        local requester=control(g)
        requester:click()
        w:advance(3)
        checkTraffic(w,2,5)
        eq(l.app:storedBody(),host)
        eq(g.app:storedBody(),member)
        eq(l.app.db.notes[1],"Private tank rotation")
        eq(g.app.db.notes[1],nil)
        for i=3,5 do assert(not w.clients[i].app.window,"a private check opened a peer's UI") end
        checkResults(l,versions,"0.10.0")
        checkResults(g,versions,"0.10.0")
        local joining=w.clients[4]
        joining:cmd()
        checkResults(joining,versions,"0.10.0")
        if requester:IsEnabled() then requester:click() end
        w:advance(.8)
        checkTraffic(w,2,5)
    end)

    test("a private raid check lists 40 players exactly once even with no response from one member",function()
        local w=World.new(40,"RAID")
        w.latency=.075
        local versions={}
        for i=1,39 do
            local c=w:add(i,nil,{960,540})
            versions[i]=i%3==0 and "0.10.10" or "0.10.9"
            c.app.version=versions[i]
        end
        local l,g=w.clients[1],w.clients[39]
        l:cmd()
        g:cmd()
        control(l):click()
        w:advance(8.8,.1)
        checkTraffic(w,1,39)
        checkResults(l,versions,"0.10.10")
        g.app.window.briefing.collapse:click()
        checkResults(g,versions,"0.10.10")
        for i=2,38 do assert(not w.clients[i].app.window) end
        eq(w.overBudget,nil)
    end)

    test("opening and stopping a live map switches between a version check and viewing status",function()
        local w=World.new(3,"RAID")
        local l,g=w:add(1),w:add(2)
        w:add(3)
        local win=l:cmd()
        g:cmd()
        control(l):click()
        w:advance(.25)
        eq(#w.messages,1)
        local private=hover(l)
        l:cmd("live")
        w:advance(2)
        assert(not private:IsVisible(),"old version tooltip survived starting a presentation")
        for i=2,#w.messages do
            assert(not w.messages[i].data:match("^[QR]v"),"pending check continued into the live session")
        end
        local sent=#w.messages
        for _,c in ipairs(w.clients) do
            local ui=c.app.window
            eq(ui.viewers.caption:GetText(),"3 of 3 viewing")
            eq(ui.viewers.ecName,"3 of 3 viewing")
            assert(not ui.versionBadge:IsVisible())
            ui.viewers:invoke("OnEnter")
            local panel=ui.viewers.panel
            assert(panel:IsVisible())
            eq(panel.heading:GetText(),"Everyone has the live map open")
            ui.viewers:click()
            ui.viewers:invoke("OnLeave")
        end
        w:advance(.8)
        eq(#w.messages,sent,"version hover or click issued a redundant check during live")
        l:cmd("stop")
        w:advance(.7)
        assert(not win.viewers.panel:IsVisible())
        for _,c in ipairs(w.clients) do hover(c) leave(c) end
    end)

    test("the private badge counts current versions, offers a recheck and drops expired results",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1),w:add(2)
        l.app.version,g.app.version="0.10.0","0.9.99"
        local win=l:cmd()
        local panel=hover(l)
        local button=win.versionBadge
        button:click()
        eq(button.caption:GetText(),"1 of 2 current")
        w:advance(2)
        eq(button.caption:GetText(),"1 of 2 current")
        eq(panel.rows[1].reason:GetText(),"Update")
        assert(not panel.again:IsVisible())
        w:advance(14,.2)
        assert(panel.again:IsVisible())
        eq(panel.again:GetText(),"Click to check again")
        contained(panel.again,panel)
        g.app.version=l.app.version
        button:click()
        eq(button.caption:GetText(),"1 of 2 current")
        w:advance(2)
        eq(button.caption:GetText(),"2 of 2 current")
        eq(panel.rows[1].reason:GetText(),"Current")
        eq(panel.rows[2].reason:GetText(),"Current")
        w:advance(121,.5)
        eq(button.caption:GetText(),"Check versions")
        eq(panel.subtitle:GetText(),"Click to check versions")
        assert(not panel.again:IsVisible())
        eq(#w.messages,4)
        leave(l)
    end)

    test("early version replies are recounted when a newer build reports during the check",function()
        local w=World.new(4,"RAID")
        local versions={"0.9.99","0.9.99","0.10.0","0.10.0"}
        for i,version in ipairs(versions) do w:add(i).app.version=version end
        local l=w.clients[1]
        local win=l:cmd()
        local panel=hover(l)
        local button=win.versionBadge
        local arrivals={[2]=1.5,[3]=3,[4]=5}
        w.onSend=function(packet)
            if packet.data:match("^Rv") then packet.arrival=arrivals[packet.from] end
        end
        button:click()
        w:advance(2)
        eq(button.caption:GetText(),"2 of 4 current")
        assert(panel.heading:GetText():find("2 of 4 reported",1,true))
        w:advance(1.6)
        eq(button.caption:GetText(),"1 of 4 current")
        assert(panel.heading:GetText():find("3 of 4 reported",1,true))
        w:advance(2)
        eq(button.caption:GetText(),"2 of 4 current")
        leave(l)
        checkResults(l,versions,"0.10.0")
        checkTraffic(w,1,4)
    end)

    test("solo and encounter-locked version controls cannot send or queue a private request",function()
        local solo=World.new(1,"SOLO")
        local u=solo:add(1):cmd()
        assert(not u.versionBadge:IsVisible())
        local w=World.new(2,"PARTY")
        local l=w:add(1)
        w:add(2)
        local win=l:cmd()
        w:lock(true)
        local button=win.versionBadge
        w:advance(.35)
        eq(control(l).caption:GetText(),"Check paused")
        if button:IsVisible() and button:IsEnabled() then button:click() end
        w:advance(2)
        w:lock(false)
        w:advance(2)
        eq(#w.messages,0,"a blocked request must not be replayed")
        eq(control(l).caption:GetText(),"Check versions")
        button:click()
        w:advance(2)
        checkTraffic(w,1,2)
        eq(button.caption:GetText(),"2 of 2 current")
        w:lock(true)
        w:advance(.4)
        eq(control(l).caption:GetText(),"Check paused")
        assert(not button.progress:IsVisible())
        w:lock(false)
        w:advance(.4)
        eq(control(l).caption:GetText(),"2 of 2 current")
        checkTraffic(w,1,2)
    end)
end
