-- Clients load the actual addon and exchange only simulated group chat.
return function(World,test,eq)
    local function summary(c)
        return c.EC.Presence.summary(c.app)
    end
    local function missing(c,id)
        for _,entry in ipairs(summary(c).missing) do
            if entry.name==c.w.roster[id].full then return entry.reason end
        end
    end
    local function check(w,count)
        for id,c in pairs(w.clients) do
            local s=assert(summary(c),"missing session for client "..id)
            eq(s.total,#w.roster)
            eq(s.count,count,"viewers at client "..id)
            eq(#s.missing,s.total-s.count)
        end
    end
    local function reports(w,from)
        local total,last=0
        for _,p in ipairs(w.messages) do
            if p.data:sub(1,1)=="R" and (not from or p.from==from) then
                total,last=total+1,p.data
            end
        end
        return total,last
    end
    local function group(mode)
        local w=World.new(3,mode or "RAID")
        local l,a,b=w:add(1),w:add(2),w:add(3)
        l:cmd("live")
        w:advance(1.7)
        check(w,3)
        return w,l,a,b
    end

    test("all clients count the presenter, distinguish joined from open and show mixed versions",function()
        local w=World.new(10,"RAID")
        for i=1,6 do w:add(i,{autoOpen=i~=6}) end
        local l=w.clients[1]
        l.app.version="0.10.1"
        w.clients[2].app.version="9999.0.11"
        eq(summary(l),nil)
        l:cmd("live")
        w:advance(.25)
        eq(summary(l).count,1)
        eq(summary(w.clients[2]).count,2)
        w:advance(2)
        check(w,5)
        eq(reports(w),6)
        for _,c in pairs(w.clients) do
            local versions=summary(c).versions
            for i=1,6 do eq(versions[w.roster[i].full],w.clients[i].app.version) end
            eq(versions[w.roster[7].full],nil)
            eq(missing(c,6),"Closed")
            eq(missing(c,7),"No report")
        end
        assert(l.app:status():find("Joined 5 of 9"))
        assert(not w.clients[6].app.window)
        w.clients[6]:cmd()
        w:advance(.8)
        check(w,6)
        w.clients[2]:cmd()
        w:advance(.8)
        check(w,5)
        assert(l.app:status():find("Joined 5 of 9"))
        for _,m in ipairs(w.messages) do
            if m.data:sub(1,1)=="R" then
                assert(not m.data:find(m.sender,1,true) and #m.data<=64)
            end
        end
    end)

    test("only the visible live map counts, with or without the briefing sidebar",function()
        local w,l,a,b=group("INSTANCE_CHAT")
        local v=a.app.window
        v.briefing.collapse:click()
        w:advance(.7)
        check(w,3)
        eq(reports(w),3)
        a:cmd("guide")
        assert(v.briefingFrame:IsVisible() and v.canvas.surface:IsVisible())
        v.briefing.tabs.notes:click()
        b:cmd()
        w:advance(.8)
        check(w,2)
        eq(missing(l,2),nil)
        eq(missing(l,3),"Closed")
        v:navigate("map",5,true)
        b:cmd("map")
        l:cmd("guide")
        w:advance(.8)
        check(w,2)
        eq(missing(b,2),"Other map")
        eq(missing(b,1),nil)
        v:navigate("follow")
        l:cmd("map")
        b.env.UIParent:Hide()
        w:advance(.8)
        check(w,2)
        eq(missing(l,3),"UI hidden")
        l.env.UIParent:Hide()
        b.env.UIParent:Show()
        w:advance(.8)
        check(w,2)
        eq(missing(b,1),"UI hidden")
        l.env.UIParent:Show()
        w:advance(.8)
        check(w,3)
    end)

    test("phase and tank changes need fresh confirmation but ordinary live edits do not",function()
        local w,l,a,b=group()
        local u=l.app.window
        local t=l.app.plan.pages[1].tokens[1]
        l:drag(t.x,t.y,350,180,1.2)
        w:advance(1)
        eq(reports(w),3)
        check(w,3)
        u:navigate("map",5,true)
        w:advance(1.6)
        check(w,3)
        local _,packet=reports(w,2)
        assert(packet:find(":V5:11:",1,true))
        a.app.window:navigate("map",5,false)
        w:advance(.7)
        check(w,2)
        eq(missing(b,2),"Other map")
        a.app.window:navigate("follow")
        u:navigate("map",13)
        assert(l.app:addPhase("Phase 2"))
        assert(l.app:addPhase("Phase 3"))
        l.app:phase(1)
        w:advance(1.6)
        check(w,3)
        w.onSend=function(m)
            if m.from==2 and m.data:sub(1,1)=="R" then m.drop=1 end
        end
        l.app:phase(3)
        w:advance(1.5)
        eq(summary(l).count,2)
        eq(summary(b).count,3)
        l.app:phase(1)
        w:advance(1.5)
        eq(summary(l).count,2,"old confirmation cannot be reused on returning to phase 1")
        w.onSend=nil
        w:advance(48,.3)
        check(w,3)
        eq(w.overBudget,nil)
    end)

    test("malformed, duplicate, reordered, untrusted and wrong-session reports are harmless",function()
        local w=World.new(3,"RAID")
        local l,a=w:add(1),w:add(2)
        l:cmd("live")
        w:advance(1.6)
        local _,old=reports(w,2)
        a:cmd()
        w:advance(.7)
        local o=l.app.net.out
        local name=w.roster[3].full
        local head="R"..o.sid..":1:"
        local function stamp(offset)
            return string.format("%.0f",l.env.GetServerTime()*100.0+(offset or 0))
        end
        local seq=stamp()
        local function incoming(data,sender,channel,prefix)
            l:event("CHAT_MSG_ADDON",prefix or l.prefix,data,channel or "RAID",sender or name)
        end
        incoming(old,w.roster[2].full)
        eq(missing(l,2),"Closed")
        local valid=seq..":V1:01:0.10.1"
        incoming(head..valid,"Not InRoster")
        incoming(head..valid,name,"PARTY")
        incoming(head..valid,name,"RAID","wrong")
        incoming("R"..(o.sid-1)..":1:"..valid)
        incoming("R"..o.sid..":2:"..valid)
        incoming(head..stamp(2000)..":V1:01")
        incoming(head..stamp(-2000)..":V1:01")
        for _,suffix in ipairs({"V1:01:10000.0.0","V1:01:0.1.12345","V1:01:1.2","V1:01:1.-2.3",
            "V1:01:1.2.3:4","V1:01:1.2.3\n","V1:01:Arden Ash","V0:11","V1:11","V1:00",
            "V1:02","V13:04","V15:01","V01:01","Z1:01",string.rep("1",80)}) do
            incoming(head..seq..":"..suffix)
        end
        eq(o.joined[name],nil)
        eq(summary(l).count,1)
        incoming(head)
        assert(o.joined[name])
        eq(summary(l).count,1,"legacy delivery is not a visibility claim")
        incoming(head..seq..":V1:01")
        eq(summary(l).count,2)
        eq(summary(l).versions[name],nil)
        incoming(head..stamp(1)..":C1:01:1.12.300")
        incoming(head..valid)
        incoming(head..stamp(1)..":V1:01:9.9.9")
        eq(summary(l).count,1)
        eq(summary(l).versions[name],"1.12.300")
        incoming(head..stamp(2)..":F1:01:0.3.1")
        eq(summary(l).count,1)
        eq(missing(l,3),"Other map")
        eq(summary(l).versions[name],"0.3.1")
        incoming(head..stamp(3)..":G1:01:0.3.1")
        eq(summary(l).count,1)
        eq(missing(l,3),"Other screen","legacy guide reports must not count as viewing")
        eq(o.rev,1)
        eq(o.body,a:body())
    end)

    test("all eight named encounter phases accept receipts and replacing the same slot needs a fresh report",function()
        local w=World.new(3,"RAID")
        local l,a,b=w:add(1),w:add(2),w:add(3)
        l:cmd("map")
        for i=2,8 do assert(l.app:addPhase("Phase "..i)) end
        eq(l.app.plan.active,8)
        l:cmd("live")
        w:advance(2.5)
        check(w,3)
        local _,last=reports(w,2)
        assert(last:find(":V1:08:",1,true))
        l.app:phase(7)
        w:advance(2.3)
        check(w,3)
        local before=reports(w,2)
        assert(l.app:renamePhase("Cleanse"))
        w:advance(1.8)
        eq(reports(w,2),before,"renaming the same phase should not invalidate a report")
        check(w,3)
        w.onSend=function(m)
            if m.from==2 and m.data:sub(1,1)=="R" then m.drop=1 end
        end
        assert(l.app:deletePhase())
        eq(l.app.plan.active,7)
        w:advance(2)
        assert(reports(w,2)>before)
        eq(missing(l,2),"Other phase")
        eq(summary(l).count,2)
        local s=l.app.net.out
        local stamp=string.format("%.0f",l.env.GetServerTime()*100.0+1)
        for _,suffix in ipairs({"V1:09","V1:010","V0:05","V0:08","V13:19"}) do
            local bad="R"..s.sid..":"..(s.rev-1)..":"..stamp..":"..suffix
            l:event("CHAT_MSG_ADDON",l.prefix,bad,"RAID",w.roster[2].full)
            eq(missing(l,2),"Other phase")
            assert(l.app.net.presence.reports[w.roster[2].full].seq<tonumber(stamp))
        end
        w.onSend=nil
        l:cmd("stop")
        w:advance(.5)
        l:cmd("generic")
        l.app:phase(4)
        l:cmd("live")
        w:advance(2.5)
        check(w,3)
        local _,report=reports(w,2)
        assert(report:find(":V0:04:",1,true))
    end)

    test("late addon loads, reconnects, offline members and roster changes converge",function()
        local w=World.new(3,"RAID")
        local l,a=w:add(1),w:add(2)
        l:cmd("live")
        w:advance(5)
        local b=w:add(3)
        w:advance(9)
        check(w,3)
        eq(summary(b).versions[w.roster[1].full],l.app.version)
        eq(summary(b).versions[w.roster[2].full],a.app.version)
        local _,old=reports(w,3)
        for _,c in pairs(w.clients) do c.env.UnitIsConnected=function(u) return u~="raid3" end end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.35)
        eq(missing(l,3),"Offline")
        eq(summary(l).versions[w.roster[3].full],nil)
        for _,c in pairs(w.clients) do c.env.UnitIsConnected=function() return true end end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.35)
        l:event("CHAT_MSG_ADDON",l.prefix,old,"RAID",w.roster[3].full)
        eq(summary(l).count,2)
        w:advance(2)
        check(w,3)
        w.roster[4]=World.new(4).roster[4]
        local d=w:add(4)
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(4)
        check(w,4)
        eq(summary(d).versions[w.roster[3].full],b.app.version)
        table.remove(w.roster)
        w.clients[4]=nil
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.35)
        check(w,3)
        eq(summary(l).versions[d.app.roster.me],nil)
    end)

    test("restricted chat freezes last reports, then resumes without a stale positive",function()
        local w,l,a,b=group()
        w:lock(true)
        local n=#w.messages
        a:cmd()
        w:advance(10,.2)
        eq(#w.messages,n)
        check(w,3)
        assert(summary(b).paused)
        w:lock(false)
        assert(not summary(l).paused)
        eq(summary(l).count,1)
        w:advance(3)
        check(w,2)
        eq(missing(b,2),"Closed")
        a:cmd()
        w:advance(1)
        check(w,3)
        eq(w.overBudget,nil)
    end)

    test("failed presence traffic retries independently and never prevents a live edit",function()
        local w=World.new(2,"PARTY")
        local l,a=w:add(1),w:add(2)
        l:cmd("live")
        w:advance(.45)
        w.forced="error"
        w:advance(.16)
        eq(l.app.net.retries,1)
        eq(reports(w,1),0)
        local t=l.app.plan.pages[1].tokens[1]
        l:drag(t.x,t.y,300,180,.4)
        w:advance(.4)
        eq(a:body(),l.app:storedBody())
        eq(summary(a).versions[w.roster[1].full],nil)
        w:advance(5)
        check(w,2)
        eq(summary(a).versions[w.roster[1].full],l.app.version)
        a.env.C_ChatInfo.InChatMessagingLockdown=function() return true end
        w:advance(4)
        assert(summary(a).paused and not summary(l).paused)
        a.env.C_ChatInfo.InChatMessagingLockdown=function() return false end
        w:advance(4)
        check(w,2)
        eq(summary(a).versions[w.roster[1].full],l.app.version)
        eq(w.overBudget,nil)
    end)

    test("dropped closes self-heal, disconnected clients expire, and stopping clears reports",function()
        local w,l,a,b=group()
        local lost=false
        w.onSend=function(m)
            if not lost and m.from==2 and m.data:sub(1,1)=="R" then m.drop=1 lost=true end
        end
        a:cmd()
        w:advance(1)
        assert(lost)
        eq(summary(l).count,3)
        eq(summary(b).count,2)
        w:advance(21,.3)
        check(w,2)
        w.clients[3]=nil
        w:advance(67,.3)
        check(w,1)
        eq(missing(l,3),"Expired")
        eq(summary(l).versions[w.roster[3].full],nil)
        local _,packet=reports(w,3)
        l:cmd("stop")
        w:advance(.5)
        eq(summary(l),nil)
        eq(summary(a),nil)
        l:cmd("live")
        w:advance(2)
        l:event("CHAT_MSG_ADDON",l.prefix,packet,"RAID",w.roster[3].full)
        eq(missing(l,3),"No report")
        eq(summary(l).versions[w.roster[3].full],nil)
    end)
end
