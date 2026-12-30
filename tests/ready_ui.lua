-- Native replies and the addon's live-map reports travel independently. Drive
-- both streams through the game callbacks and read the resulting controls.
return function(World,test,eq)
    local function group(n,mode,closed,offline)
        local w=World.new(n,mode)
        w.latency=.05
        local native={attempts=0,untilTime=0}
        local leader=w.roster[1].full
        local function notify(event,...)
            if native.leaderOnly then w.clients[1]:event(event,...)
            else w:notify(event,...) end
        end
        function native:begin()
            self.untilTime=w.now+30
            notify("READY_CHECK",leader,30)
        end
        function native:confirm(i,yes)
            notify("READY_CHECK_CONFIRM",w.roster[i].full,yes)
        end
        function native:finish(cancelled)
            self.untilTime=w.now
            notify("READY_CHECK_FINISHED",not not cancelled)
        end
        if n==40 then
            local last=w.roster[40]
            last.first,last.last="Windwanderer","Shadowcaster"
            last.full=last.first.." "..last.last
        end
        for i=1,n do
            if i~=offline then
                local c=w:add(i,{autoOpen=not closed[i]},i%2==0 and {854,480} or {1366,768})
                c.app.version=i%3==0 and "0.9.99" or "0.10.0"
                local e=c.env
                e.GetReadyCheckTimeLeft=function() return math.max(0,native.untilTime-w.now) end
                e.C_PartyInfo={}
                e.C_PartyInfo.DoReadyCheck=function()
                    native.attempts=native.attempts+1
                    native.caller=c.id
                    if not native.delay then native:begin() end
                end
                if offline then
                    e.UnitIsConnected=function(unit)
                        local first,last=e.UnitName(unit)
                        return first.." "..last~=w.roster[offline].full
                    end
                end
            end
        end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.25)
        local l=w.clients[1]
        return w,native,l,l:cmd()
    end

    local function fits(f,parent)
        assert(f:IsVisible(),"missing "..f.kind)
        local x,y,w,h=f:box()
        local a,b,width,height=parent:box()
        assert(w>0 and h>0 and x>=a-1 and y>=b-1 and x+w<=a+width+1 and y+h<=b+height+1,
            f.kind.." exceeds "..parent.kind)
        if f.kind=="FontString" then
            assert(f:GetUnboundedStringWidth()<=f:GetWidth()+1,"clipped text "..f:GetText())
        end
    end

    local function inspect(c,answers,missing)
        local w,u=c.w,c.app.window
        local badge=u.viewers
        local total,ready,viewing,behind=#w.roster,0,0,0
        local ids={}
        for i,m in ipairs(w.roster) do
            ids[m.full..(i==c.id and " (you)" or "")]=i
            if not missing[i] then
                viewing=viewing+1
                if answers and answers[i]=="Ready" then ready=ready+1 end
            end
            if w.clients[i] and w.clients[i].app.version=="0.9.99" then behind=behind+1 end
        end
        local positive=answers and ready or viewing
        local label=positive.." of "..total..(answers and " ready" or " viewing")
        eq(badge.caption:GetText(),label)
        eq(badge.ecName,label)
        fits(badge,u.frame)
        fits(badge.caption,badge)
        fits(badge.eye,badge)
        eq(badge.eye.texture,c.EC.Kit.asset(answers and "UI/Ready" or "UI/Eye"))
        eq(badge.dot:IsVisible(),behind>0,"mixed versions must be separate from readiness")
        assert(not u.versionBadge:IsVisible())
        eq(badge.progress:IsVisible(),positive>0)
        if positive>0 then
            fits(badge.progress,badge)
            local fraction=badge.progress:GetWidth()/(badge:GetWidth()-2)
            assert(math.abs(fraction-positive/total)<.01,"readiness bar counted the wrong members")
        end

        local panel=badge.panel
        fits(panel,u.frame)
        fits(panel.heading,panel)
        fits(panel.subtitle,panel)
        eq(panel.headers[2]:IsVisible(),total>20)
        for i=1,total>20 and 2 or 1 do
            local header=panel.headers[i]
            fits(header,panel)
            eq(header.answer:IsVisible(),answers~=nil)
            if answers then fits(header.answer,header) end
        end
        if answers then
            local heading=panel.heading:GetText()
            assert(heading:find(label,1,true) and heading:find(viewing.." viewing",1,true),heading)
        end
        local seen,boxes={},{}
        for i=1,total do
            local row=panel.rows[i]
            fits(row,panel)
            local label=row.name:GetText()
            local id=assert(ids[label],"unknown player "..label)
            assert(not seen[id],"player counted twice "..label)
            seen[id]=true
            local reason=missing[id] or "Viewing"
            eq(row.reason:GetText(),reason,label)
            local positiveRow=not missing[id] and (not answers or answers[id]=="Ready")
            eq(positiveRow,i>total-positive,"members needing attention should appear first")
            eq(row.answer:IsVisible(),answers~=nil)
            if answers then eq(row.answer:GetText(),answers[id],label) end
            local v=w.clients[id] and w.clients[id].app.version
            eq(row.version:GetText(),not v and "Unknown" or v=="0.9.99" and v.."  *" or v,label)
            local x,y,width,height=row:box()
            for _,previous in ipairs(boxes) do
                assert(x+width<=previous.x+.1 or previous.right<=x+.1 or y+height<=previous.y+.1
                    or previous.bottom<=y+.1,"ready rows overlap")
            end
            boxes[i]={x=x,y=y,right=x+width,bottom=y+height}
            local edge=x
            for _,field in ipairs({row.name,row.reason,row.answer,row.version}) do
                if field:IsVisible() then
                    fits(field,row)
                    local left,_,size=field:box()
                    assert(left>=edge-.1,"ready fields overlap for "..label)
                    edge=left+size
                end
            end
        end
        for i=total+1,#panel.rows do
            assert(not panel.rows[i]:IsVisible(),"former member visible in ready results")
        end
    end

    local function hover(c,answers,missing)
        local badge=c.app.window.viewers
        badge:invoke("OnEnter")
        inspect(c,answers,missing)
        badge:invoke("OnLeave")
        assert(not badge.panel:IsVisible())
    end

    test("a native reply counts once and only while that member views this live map",function()
        local w,n,l,u=group(5,"PARTY",{[3]=true},5)
        u.action:click()
        w:advance(2)
        eq(n.attempts,1)
        eq(n.caller,1)
        local answers={"Ready","Waiting","Waiting","Waiting","Offline"}
        local missing={[3]="Closed",[5]="Offline"}
        local badge=u.viewers
        badge:invoke("OnEnter")
        inspect(l,answers,missing)
        assert(not w.clients[3].app.window)
        local messages=#w.messages
        for _=1,2 do
            n:confirm(2,false)
            n:confirm(3,true)
            w:notify("READY_CHECK",w.roster[1].full,29)
        end
        w:advance(.7)
        eq(#w.messages,messages+1,"the leader should coalesce a burst of responses")
        eq(w.messages[#w.messages].from,1)
        eq(w.messages[#w.messages].data:sub(1,2),"Rr","ready events must not send a board or another check")
        answers[2],answers[3]="Not ready","Ready"
        inspect(l,answers,missing)
        hover(w.clients[2],answers,missing)
        n:finish()
        w:advance(.6)
        answers[4]="No reply"
        inspect(l,answers,missing)
        w.clients[3]:cmd()
        w:advance(1)
        missing[3]=nil
        inspect(l,answers,missing)
        hover(w.clients[3],answers,missing)
        w.clients[2]:cmd()
        w:advance(1)
        missing[2]="Closed"
        inspect(l,answers,missing)
        eq(n.attempts,1)
        local width=badge.panel:GetWidth()
        w:advance(61,.2)
        inspect(l,nil,missing)
        assert(badge.panel:GetWidth()<width,"expired answer column still reserves space")
        badge:invoke("OnLeave")
    end)

    test("ready replies survive phase changes but another boss or an old phase cannot count as ready",function()
        local w,n,l,u=group(3,"RAID",{})
        u:navigate("map",13)
        assert(l.app:addPhase("Phase 2"))
        l.app:phase(1)
        u.action:click()
        w:advance(2)
        n:confirm(2,true)
        n:confirm(3,true)
        local answers={"Ready","Ready","Ready"}
        w:advance(.5)
        for _,c in ipairs(w.clients) do hover(c,answers,{}) end
        local dropped=false
        w.onSend=function(m)
            if m.from==2 and not dropped and m.data:sub(1,1)=="R" then m.drop=1 dropped=true end
        end
        l.app:phase(2)
        w:advance(1.8)
        assert(dropped)
        for _,c in ipairs(w.clients) do hover(c,answers,{[2]="Other phase"}) end
        local guest=w.clients[2]
        guest.app.window:navigate("map",5,true)
        w:advance(.9)
        hover(l,answers,{[2]="Other map"})
        hover(guest,answers,{[2]="Other map"})
        guest.app.window.back:click()
        w:advance(.9)
        for _,c in ipairs(w.clients) do hover(c,answers,{}) end
        l:cmd("guide")
        u.briefing.tabs.notes:click()
        guest.app.window:navigate("map",5,true)
        w.clients[3]:cmd("guide")
        w.clients[3].app.window.briefing.tabs.roles:click()
        w:advance(1)
        hover(guest,answers,{[2]="Other map"})
        l.env.UIParent:Hide()
        w.clients[3]:cmd()
        w:advance(1)
        hover(guest,answers,{"UI hidden","Other map","Closed"})
        eq(n.attempts,1)
    end)

    test("all 40 clients agree on the roster with mixed builds and only the leader receiving native events",function()
        local closed,answers={},{}
        for i=1,40 do
            if i%8==0 then closed[i]="Closed" end
            answers[i]=i%7==0 and "Not ready" or i%10==0 and "Waiting" or "Ready"
        end
        local w,n,l,u=group(40,"RAID",closed)
        n.leaderOnly=true
        u.action:click()
        w:advance(7.8,.1)
        for i=2,40 do
            if answers[i]~="Waiting" then
                n:confirm(i,answers[i]=="Ready")
                n:confirm(i,answers[i]=="Ready")
            end
        end
        w:advance(.5)
        for i,c in ipairs(w.clients) do
            if closed[i] then assert(not c.app.window)
            else hover(c,answers,closed) end
        end
        n:finish()
        for i=10,40,10 do answers[i]="No reply" end
        for i in pairs(closed) do w.clients[i]:cmd() end
        w:advance(1.4,.1)
        for i,c in ipairs(w.clients) do
            if i%2==0 then c.app.window.briefing.collapse:click() end
            hover(c,answers,{})
        end
        eq(n.attempts,1)
        eq(w.overBudget,nil)
        local snapshots=0
        for _,m in ipairs(w.messages) do
            if m.data:sub(1,2)=="Rr" then
                snapshots=snapshots+1
                eq(m.from,1,"only the leader publishes ready results")
                assert(#m.data<=150)
                for _,person in ipairs(w.roster) do assert(not m.data:find(person.full,1,true)) end
            end
        end
        assert(snapshots>1 and snapshots<15,"response burst should be coalesced")
        local badge=u.viewers
        badge:invoke("OnEnter")
        local width=badge.panel:GetWidth()
        for i=40,21,-1 do w.clients[i],w.roster[i]=nil,nil end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.95,.1)
        inspect(l,answers,{})
        assert(badge.panel:GetWidth()<width,"second raid column stayed visible")
        badge:invoke("OnLeave")
    end)

    test("an editing assistant and follower can pin the same roster through updates and finish",function()
        local w,n,l,u=group(4,"RAID",{})
        w:assistant(2,true)
        w:advance(.2)
        n.leaderOnly=true
        u.action:click()
        w:advance(2.3)
        local assistant=w.clients[2]
        assert(assistant.app.coedit and assistant.app:editable() and not assistant.app.net.out)
        local answers={"Ready","Waiting","Waiting","Waiting"}
        for _,c in ipairs(w.clients) do
            local badge=c.app.window.viewers
            badge:invoke("OnEnter")
            badge:click()
            badge:invoke("OnLeave")
            assert(badge.pinned and badge.shield:IsVisible())
            inspect(c,answers,{})
        end
        assert(not assistant.EC.Ready.start(assistant.app))
        n:confirm(2,true)
        n:confirm(3,false)
        answers[2],answers[3]="Ready","Not ready"
        w:advance(.8)
        for _,c in ipairs(w.clients) do inspect(c,answers,{}) end
        n:finish()
        answers[4]="No reply"
        w:advance(.8)
        for _,c in ipairs(w.clients) do
            inspect(c,answers,{})
            local b=c.app.window.viewers
            b.shield:click()
            assert(not b.panel:IsVisible() and not b.shield:IsVisible())
            hover(c,answers,{})
        end
        eq(n.attempts,1)
        eq(n.caller,1)
    end)

    test("a delayed native check upgrades the open roster and clears after cancellation or Stop",function()
        local w,n,l,u=group(3,"RAID",{})
        n.delay=true
        u.action:click()
        w:advance(2)
        local b=u.viewers
        b:invoke("OnEnter")
        b:click()
        b:invoke("OnLeave")
        inspect(l,nil,{})
        n:begin()
        w:advance(.6)
        local answers={"Ready","Waiting","Waiting"}
        inspect(l,answers,{})
        n:confirm(2,false)
        answers[2]="Not ready"
        w:advance(.6)
        inspect(l,answers,{})
        n:finish(true)
        w:advance(.5)
        inspect(l,nil,{})
        assert(b.shield:IsVisible())
        b.shield:click()
        assert(not b.panel:IsVisible() and not b.shield:IsVisible())
        eq(n.attempts,1)
        l:cmd("stop")
        w:advance(16,.2)
        n.delay=false
        u.action:click()
        w:advance(2)
        eq(n.attempts,2)
        local v=w.clients[2].app.window
        v.viewers:click()
        inspect(w.clients[2],{"Ready","Waiting","Waiting"},{})
        u.action:click()
        w:advance(.7)
        assert(not v.viewers.panel:IsVisible() and not v.viewers.shield:IsVisible())
        v.versionBadge:invoke("OnEnter")
        local panel=v.viewers.panel
        assert(panel:IsVisible() and not panel.headers[1].answer:IsVisible())
        for _,row in ipairs(panel.rows) do assert(not row.answer:IsVisible()) end
        v.versionBadge:invoke("OnLeave")
    end)
end
