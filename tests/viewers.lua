-- End-to-end checks for the count and version controls. Expectations come
-- from the simulated roster and the actions taken on each player's client.
return function(World,test,eq)
    local function inside(widget,parent)
        local x,y,w,h=widget:box()
        local l,t,width,height=parent:box()
        assert(w>0 and h>0 and x>=l-1 and y>=t-1 and x+w<=l+width+1 and y+h<=t+height+1,
            (widget:GetText() or "").." outside "..parent.kind)
        if widget.kind=="FontString" then
            assert(widget:GetUnboundedStringWidth()<=widget:GetWidth()+1,"clipped label "..widget:GetText())
        end
    end

    local function enter(win,control)
        assert(control:IsVisible(),"viewer control hidden")
        inside(control,win.frame)
        inside(control.caption,control)
        control:invoke("OnEnter")
        local panel=win.viewers.panel
        assert(panel and panel:IsVisible(),"hover did not reveal the roster")
        inside(panel,win.frame)
        inside(panel.heading,panel)
        inside(panel.subtitle,panel)
        return panel
    end

    local function leave(win,control)
        control:invoke("OnLeave")
        assert(not win.viewers.panel:IsVisible(),"roster left open after hover")
    end

    local function checkControls(c)
        local win=c.app.window
        for _,control in ipairs({win.viewers,win.versionBadge}) do
            if control:IsVisible() then
                local x,y,w,h=control:box()
                for _,other in ipairs(c.widgets) do
                    if other~=control and other.kind=="Button" and other:IsVisible() then
                        local a,b,width,height=other:box()
                        local dx=math.min(x+w,a+width)-math.max(x,a)
                        local dy=math.min(y+h,b+height)-math.max(y,b)
                        assert(dx<.1 or dy<.1,"viewer control overlaps "..(other.ecName or
                            other.caption and other.caption:GetText() or "button"))
                    end
                end
            end
        end
    end

    local function liveBadge(win,count,total,old)
        local b=win.viewers
        assert(b:IsVisible() and not win.versionBadge:IsVisible(),"exactly one live control")
        eq(b.ecName,count.." of "..total.." viewing","accessible viewer count")
        local encounter=win.mode=="map"
        eq(b.dot:IsVisible(),encounter and old>0,"outdated addon indicator")
        if encounter then
            local x,y,w,h=b:box()
            local left,top=win.content:box()
            local scale=win.frame:GetEffectiveScale()
            assert(math.abs((x-left)/scale-(win.width-397))<.01 and math.abs((y-top)/scale-18)<.01)
            assert(math.abs(w/scale-156)<.01 and math.abs(h/scale-40)<.01)
            eq(b.caption:GetText(),b.ecName)
            assert(b.eye:IsVisible() and b.fill:IsVisible() and b.outer:IsVisible())
            inside(b.eye,b)
            inside(b.caption,b)
            inside(b.fill,b)
            local ex,_,ew=b.eye:box()
            local tx=b.caption:box()
            assert(ex+ew<=tx+.1,"live count overlaps the eye")
            if b.dot:IsVisible() then inside(b.dot,b) end
            local color=b.eye.vertex
            if count==total then assert(color[2]>color[1],"waiting color on a complete raid")
            else assert(color[1]>color[2] and color[2]>color[3],"waiting count needs amber") end
        else
            eq(b.caption:GetText(),b.ecName)
        end
    end

    local function roster(c,versions,latest,missing)
        local win=c.app.window
        local panel=win.viewers.panel
        local players=c.w.roster
        local n=#players
        local count,old,unknown=n,0,0
        local names={}
        for i,m in ipairs(players) do
            names[m.full]=i
            if missing[i] then count=count-1 end
            if not versions[i] then unknown=unknown+1
            elseif versions[i]~=latest then old=old+1 end
        end
        liveBadge(win,count,n,old)
        eq(panel.heading:GetText(),count==n and "Everyone has the live map open"
            or n-count.." not viewing the current map and phase")
        local subtitle=panel.subtitle:GetText()
        assert(subtitle:find("Newest reported  "..latest,1,true),subtitle)
        if old>0 then assert(subtitle:find(old.." behind",1,true),subtitle) end
        if unknown>0 then assert(subtitle:find(unknown.." unknown",1,true),subtitle) end
        eq(panel.headers[2]:IsVisible(),n>20)
        local seen,positions={},{}
        for i=1,n do
            local row=panel.rows[i]
            assert(row and row:IsVisible(),"missing row "..i)
            assert(not row.answer or not row.answer:IsVisible(),"native response shown without a ready check")
            inside(row,panel)
            for _,text in ipairs({row.name,row.reason,row.version}) do inside(text,row) end
            local x,y,w,h=row:box()
            for _,prior in ipairs(positions) do
                assert(x+w<=prior.x+.1 or prior.right<=x+.1 or y+h<=prior.y+.1 or prior.bottom<=y+.1,
                    "players share one row")
            end
            positions[i]={x=x,y=y,right=x+w,bottom=y+h}
            local label=row.name:GetText()
            local full=label:gsub(" %(you%)$","")
            local id=assert(names[full],"unexpected name "..label)
            assert(not seen[id],"duplicate player "..label)
            seen[id]=true
            eq(label,full..(id==c.id and " (you)" or ""))
            eq(row.reason:GetText(),missing[id] or "Viewing",label)
            eq(not not missing[id],i<=n-count,"players not viewing should appear first")
            local v=versions[id]
            eq(row.version:GetText(),not v and "Unknown" or v==latest and v or v.."  *",label)
        end
        for i=n+1,#panel.rows do
            local row=panel.rows[i]
            assert(not row:IsVisible() and not row.name:IsVisible() and not row.version:IsVisible(),
                "a departed player's row is still visible")
        end
    end

    local function checkRoster(c,versions,latest,missing)
        local win=c.app.window
        enter(win,win.viewers)
        roster(c,versions,latest,missing)
        leave(win,win.viewers)
    end

    test("party members see numeric version ordering, missing reports and the same hover list",function()
        local w=World.new(5,"PARTY")
        local versions={"0.9.99","0.10.0","0.10.0","0.9.8"}
        for i=1,5 do
            local c=w:add(i,{autoOpen=i~=3})
            -- An incomplete version cannot be advertised as a full release.
            c.app.version=versions[i] or "0.10"
        end
        local l=w.clients[1]
        l:cmd("live")
        w:advance(2.2)
        local sent=#w.messages
        for i,c in ipairs(w.clients) do
            if i==3 then assert(not c.app.window)
            else checkRoster(c,versions,"0.10.0",{[3]="Closed"}) end
        end
        eq(#w.messages,sent,"hovering should not request new reports")
        w.clients[3]:cmd()
        w:advance(.95)
        for _,c in ipairs(w.clients) do checkRoster(c,versions,"0.10.0",{}) end
    end)

    test("40 clients report versions while closed, reopen, and fold the list when half the raid leaves",function()
        local w=World.new(40,"RAID")
        w.latency=.06
        local last=w.roster[40]
        last.first,last.last="Windwanderer","Shadowcaster"
        last.full=last.first.." "..last.last
        local closed,versions={},{}
        local releases={"0.10.0","0.9.99","0.10.9","0.10.11"}
        for i=1,40 do
            if i%8==0 then closed[i]="Closed" end
            local c=w:add(i,{autoOpen=not closed[i]},i%3==0 and {854,480} or {1366,768})
            versions[i]=releases[(i-1)%#releases+1]
            c.app.version=versions[i]
        end
        local l=w.clients[1]
        local u=l:cmd("live")
        w:advance(7.75,.1)
        -- Acknowledging receipt while the map is closed must not inflate
        -- the visible count. Even those five clients can report a version.
        local reports={}
        for _,packet in ipairs(w.messages) do
            if packet.data:sub(1,1)=="R" then
                local id=packet.from
                local version=versions[id]
                eq(packet.data:sub(-#version),version,"reported version for "..id)
                assert(not packet.data:find(packet.sender,1,true),"name included in report")
                reports[id]=true
            end
        end
        for i,c in ipairs(w.clients) do
            assert(reports[i],"no report from player "..i)
            if closed[i] then
                assert(not c.app.window)
                eq(c.EC.Presence.summary(c.app).count,35)
            else checkRoster(c,versions,"0.10.11",closed) end
        end
        for i=8,40,8 do w.clients[i]:cmd() end
        w:advance(1.2,.1)
        for i,c in ipairs(w.clients) do
            if i%2==0 then c.app.window.briefing.collapse:click() end
            checkRoster(c,versions,"0.10.11",{})
        end
        local panel=enter(u,u.viewers)
        local width=panel:GetWidth()
        for i=40,21,-1 do w.clients[i],w.roster[i]=nil,nil end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.9,.1)
        assert(panel:IsVisible() and panel:GetWidth()<width)
        roster(l,versions,"0.10.11",{})
        leave(u,u.viewers)
        eq(w.overBudget,nil)
    end)

    test("the hovered list keeps Briefing readers present and updates absent players in place",function()
        local w=World.new(8,"RAID")
        local versions={}
        for i=1,6 do
            local c=w:add(i,{autoOpen=i~=6})
            versions[i]=c.app.version
            c.env.UnitIsConnected=function(unit) return unit~="raid8" end
        end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.3)
        local l=w.clients[1]
        local win=l:cmd("live")
        w:advance(2.4)
        local panel=enter(win,win.viewers)
        roster(l,versions,l.app.version,{[6]="Closed",[7]="No report",[8]="Offline"})
        w.clients[2].app.window.briefing.collapse:click()
        w.clients[3]:cmd("guide")
        w.clients[3].app.window.briefing.tabs.notes:click()
        w.clients[4].env.UIParent:Hide()
        w.clients[5].app.window:navigate("map",5,true)
        w:advance(1)
        assert(panel:IsVisible())
        roster(l,versions,l.app.version,{[4]="UI hidden",[5]="Other map",
            [6]="Closed",[7]="No report",[8]="Offline"})
        w.clients[2].app.window.showBriefing:click()
        w.clients[3]:cmd("map")
        w.clients[4].env.UIParent:Show()
        w.clients[5]:cmd("map")
        w.clients[6]:cmd()
        w:advance(1)
        roster(l,versions,l.app.version,{[7]="No report",[8]="Offline"})
        leave(win,win.viewers)
    end)

    test("viewing controls stay clear of navigation with either Briefing width and custom boards",function()
        local w=World.new(2,"INSTANCE_CHAT")
        local l,g=w:add(1,nil,{854,480}),w:add(2,nil,{1920,1080})
        local versions={l.app.version,g.app.version}
        l:cmd("live")
        w:advance(1.8)
        local function verify(c,missing)
            local win=c.app.window
            checkControls(c)
            enter(win,win.viewers)
            roster(c,versions,l.app.version,missing)
            leave(win,win.viewers)
        end
        for _,c in ipairs({l,g}) do
            local win=c.app.window
            for pass=1,2 do
                if pass==2 then win.briefing.collapse:click() end
                verify(c,{})
                c:cmd("guide")
                assert(win.briefingFrame:IsVisible() and win.canvas.surface:IsVisible())
                win.briefing.tabs.calls:click()
                w:advance(.9)
                verify(c,{})
                c:cmd("map")
                w:advance(.9)
                verify(c,{})
            end
            eq(win.briefing.tab,"calls")
        end
        l:cmd("stop")
        w:advance(.7)
        l:cmd("generic")
        l:cmd("live")
        w:advance(1.8)
        verify(l,{})
        verify(g,{})
    end)

    test("a missed phase report and a paused encounter do not silently mark a raider as viewing",function()
        local w=World.new(3,"RAID")
        local l,a,b=w:add(1),w:add(2),w:add(3)
        local versions={l.app.version,a.app.version,b.app.version}
        local u=l:cmd()
        u:navigate("map",13)
        assert(l.app:addPhase("Phase 2"))
        l.app:phase(1)
        l:cmd("live")
        w:advance(2)
        local panel=enter(u,u.viewers)
        local lost=false
        w.onSend=function(m)
            if not lost and m.from==2 and m.data:sub(1,1)=="R" then
                m.drop=1
                lost=true
            end
        end
        l.app:phase(2)
        w:advance(1.8)
        assert(lost)
        roster(l,versions,l.app.version,{[2]="Other phase"})
        liveBadge(b.app.window,3,3,0)
        w:lock(true)
        local sent=#w.messages
        b:cmd()
        w:advance(3,.1)
        eq(#w.messages,sent)
        eq(panel.heading:GetText(),"Last reported viewing status")
        eq(u.viewers.caption:GetText(),"2 of 3 last seen")
        eq(u.viewers.ecName,"2 of 3 last seen")
        inside(u.viewers.caption,u.viewers)
        assert(panel.subtitle:GetText():find("Sharing paused",1,true))
        w:lock(false)
        w:advance(3,.1)
        roster(l,versions,l.app.version,{[3]="Closed"})
        leave(u,u.viewers)
    end)

    test("missing identities get a roster placeholder and stale rows disappear when names return",function()
        local w=World.new(3,"RAID")
        local l,a,b=w:add(1),w:add(2),w:add(3)
        local versions={l.app.version,a.app.version,b.app.version}
        local u=l:cmd("live")
        w:advance(2)
        local getName=l.env.UnitName
        l.env.UnitName=function(unit)
            if unit~="raid3" then return getName(unit) end
        end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.65)
        local panel=enter(u,u.viewers)
        liveBadge(u,2,3,0)
        eq(panel.rows[1].name:GetText(),"Unknown member")
        eq(panel.rows[1].reason:GetText(),"Roster pending")
        eq(panel.rows[1].version:GetText(),"Unknown")
        l.env.UnitName=getName
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.65)
        b:cmd()
        w:advance(.9)
        roster(l,versions,l.app.version,{[3]="Closed"})
        b:cmd()
        w:advance(.9)
        roster(l,versions,l.app.version,{})
        leave(u,u.viewers)
    end)

    test("a closed roster hover does not reappear on reopening or after the leader stops",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("live")
        w:advance(1.6)
        local v=g.app.window
        for pass=1,2 do
            if pass==2 then v.briefing.collapse:click() end
            local panel=enter(v,v.viewers)
            g:cmd()
            w:advance(.8)
            assert(not panel:IsVisible())
            liveBadge(u,1,2,0)
            g:cmd()
            w:advance(.8)
            liveBadge(u,2,2,0)
            assert(not panel:IsVisible(),"old hover reappeared on reopening the board")
        end
        enter(u,u.viewers)
        enter(v,v.viewers)
        l:cmd("stop")
        w:advance(.6)
        for _,win in ipairs({u,v}) do
            assert(not win.viewers.panel:IsVisible(),"live details stayed open after Stop")
            assert(not win.viewers:IsVisible(),"live count stayed visible after Stop")
        end
    end)

    test("a pinned roster keeps updating after mouse leave and clears on dismissal or window close",function()
        local w=World.new(3,"PARTY")
        local l,g,other=w:add(1),w:add(2),w:add(3)
        local versions={l.app.version,g.app.version,other.app.version}
        l:cmd("live")
        w:advance(2)
        local u=g.app.window
        local b=u.viewers
        local function pin()
            enter(u,b)
            b:click()
            b:invoke("OnLeave")
            assert(b.panel:IsVisible() and b.shield:IsVisible())
            inside(b.shield,u.frame)
        end
        local function dismissed()
            assert(not b.panel:IsVisible() and not b.shield:IsVisible(),"pinned roster or shield left visible")
        end
        pin()
        other:cmd()
        w:advance(.9)
        roster(g,versions,l.app.version,{[3]="Closed"})
        b.shield:click()
        dismissed()
        pin()
        b:click()
        dismissed()
        pin()
        g:cmd()
        w:advance(.75)
        g:cmd()
        w:advance(.75)
        dismissed()
        checkRoster(g,versions,l.app.version,{[3]="Closed"})
        pin()
        l:cmd("stop")
        w:advance(.75)
        dismissed()
    end)
end
