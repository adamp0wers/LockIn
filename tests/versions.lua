return function(World,test,eq)
    local function summary(c) return c.EC.Versions.summary(c.app) end
    local function request(c) return c.EC.Versions.request(c.app) end
    local function known(c,id) return summary(c).versions[c.w.roster[id].full] end
    local function incoming(c,data,id,channel,prefix)
        local sender=c.w.roster[id]
        c:event("CHAT_MSG_ADDON",prefix or c.prefix,data,channel or c.w.mode,sender and sender.full or "Absent Player")
    end
    local function checkAll(w)
        for _,c in pairs(w.clients) do
            local info=assert(summary(c))
            eq(info.total,#w.roster)
            assert(info.checked and not info.checking)
            for id,other in pairs(w.clients) do eq(info.versions[w.roster[id].full],other.app.version) end
        end
    end

    test("private checks require a click, work from any member, and never open or send a draft",function()
        for _,mode in ipairs({"PARTY","RAID","INSTANCE_CHAT"}) do
            local w=World.new(4,mode)
            local l,a,b=w:add(1),w:add(2),w:add(3)
            a.app.version="0.10.1"
            b.app.version="1.0.101"
            local draft=l.app:storedBody()
            eq(l.app:status(true),"Private draft")
            eq(l.app:status(),"Leader  /  Private draft")
            eq(a.app:status(true),mode=="RAID" and "Syncing maps" or "Boss maps")
            eq(a.app:status(),mode=="RAID" and "Getting the leader’s saved maps" or "Browsing boss maps")
            for _,c in pairs(w.clients) do
                local s=summary(c)
                assert(not s.checked and not s.checking and not s.paused)
                eq(s.versions[c.app.roster.me],c.app.version)
            end
            w:advance(125,.5)
            eq(#w:withoutDiscovery(),0)
            w.messages={}
            assert(request(a) and not request(a))
            assert(summary(a).checking)
            w:advance(1.6)
            eq(#w.messages,3)
            eq(w.messages[1].from,2)
            assert(w.messages[1].data:match("^Qv%d+:0%.10%.1$"))
            for i,m in ipairs(w.messages) do
                eq(m.channel,mode)
                eq(m.prefix,l.prefix)
                if i>1 then
                    assert(m.data:match("^Rv%d+:%d+%.%d+%.%d+$"))
                    assert(m.at-w.messages[i-1].at>.1,"party replies should be staggered")
                end
            end
            for _,c in pairs(w.clients) do
                eq(c.app.window,nil)
                eq(c.app.net.out,nil)
                eq(c.app.net.remote,nil)
                assert(summary(c).checking and not request(c))
                eq(known(c,4),nil)
            end
            w:advance(7,.1)
            checkAll(w)
            eq(l.app:storedBody(),draft)
            assert(summary(l).cooldown>0 and not request(l))
            w:advance(112,.5)
            eq(#w.messages,3)
            eq(known(l,2),nil)
            assert(not summary(l).checked and not summary(l).checking)
        end
    end)

    test("a forty-person version check uses one group packet per client with staggered replies",function()
        local w=World.new(40,"RAID")
        for i=1,40 do
            local c=w:add(i)
            c.app.version="0."..i..".1"
        end
        assert(request(w.clients[6]))
        w:advance(7.5,.05)
        checkAll(w)
        local reports=w:withoutDiscovery()
        eq(#reports,40)
        local seen={}
        for i,p in ipairs(reports) do
            assert(not seen[p.from])
            seen[p.from]=true
            if i>1 then
                eq(p.data:sub(1,2),"Rv")
                assert(p.at-reports[i-1].at>.09)
            end
        end
        assert(reports[40].at>6.8)
        eq(w.overBudget,nil)
    end)

    test("concurrent requests share the same responses even across a server-second boundary",function()
        local w=World.new(4,"RAID")
        local l,a=w:add(1),w:add(2)
        w:add(3)
        w:add(4)
        w.latency=.25
        w:advance(.8)
        assert(request(l))
        w:advance(.22)
        assert(request(a))
        w:advance(3)
        eq(#w:withoutDiscovery(),4)
        assert(w.messages[1].data:sub(1,2)=="Qv" and w.messages[2].data:sub(1,2)=="Qv")
        assert(w.messages[1].data~=w.messages[2].data)
        checkAll(w)
        w:advance(13)
        assert(request(a))
        eq(known(a,1),nil)
        w:advance(3)
        checkAll(w)
        eq(#w:withoutDiscovery(),8)
    end)

    test("version requests reject spoofed, stale, malformed, duplicate, and unsolicited traffic",function()
        local w=World.new(4,"RAID")
        local l=w:add(1)
        local stamp=l.env.GetServerTime()
        local query="Qv"..stamp..":1.10.0"
        local reply="Rv"..stamp..":3.0.1"
        incoming(l,reply,3)
        incoming(l,query,9)
        incoming(l,query,2,"PARTY")
        incoming(l,query,2,"RAID","other")
        incoming(l,"Qv"..(stamp+60)..":1.0.0",2)
        incoming(l,"Qv"..(stamp-60)..":1.0.0",2)
        for _,bad in ipairs({"0.0","0.1.10000","-1.0.0","0.0.4:Arden Ash","1.1.1\n",string.rep("9",90)}) do
            incoming(l,"Qv"..stamp..":"..bad,2)
        end
        w:advance(1)
        eq(#w.messages,0)
        assert(not summary(l).checking and not summary(l).checked)
        eq(known(l,3),nil)
        for i=1,15 do incoming(l,query,2) end
        incoming(l,"Rv"..(stamp+1)..":4.0.1",3)
        incoming(l,"Rv"..stamp..":4.0.10000",3)
        eq(known(l,3),nil)
        incoming(l,reply,3)
        incoming(l,"Rv"..stamp..":2.0.1",3)
        eq(known(l,2),"1.10.0")
        eq(known(l,3),"3.0.1")
        w:advance(9,.1)
        incoming(l,reply,4)
        incoming(l,"Qv"..l.env.GetServerTime()..":1.0.0",4)
        w:advance(1)
        eq(#w.messages,1)
        eq(known(l,4),nil)
        assert(summary(l).checked)
        w:advance(6)
        assert(request(l))
        w:advance(.2)
        incoming(l,reply,3)
        eq(known(l,3),nil)
        eq(l.app.net.remote,nil)
    end)

    test("lockdown, missing chat access and solo play prevent manual traffic and delayed replay",function()
        local solo=World.new(1,"SOLO"):add(1)
        eq(summary(solo),nil)
        assert(not request(solo))
        local unavailable=World.new(3,"RAID")
        unavailable.noPrefix=true
        local c=unavailable:add(2)
        eq(summary(c),nil)
        assert(not request(c))
        local w=World.new(2,"PARTY")
        local l,a=w:add(1),w:add(2)
        assert(request(a))
        w:lock(true)
        assert(summary(l).paused and not request(l))
        incoming(l,"Qv"..l.env.GetServerTime()..":1.0.0",2)
        w:lock(false)
        w:advance(3)
        eq(#w.messages,0)
        w.forced=3
        assert(request(a))
        w:advance(2.4)
        eq(#w.messages,1)
        eq(a.app.net.throttleCount,1)
        w:lock(true)
        w:lock(false)
        w:advance(9,.15)
        eq(#w.messages,1)
        eq(w.overBudget,nil)
    end)

    test("private results discard departed or disconnected members and never trigger roster checks",function()
        local w=World.new(3,"RAID")
        local l,a,b=w:add(1),w:add(2),w:add(3)
        assert(request(l))
        w:advance(2)
        checkAll(w)
        local name=b.app.roster.me
        w.clients[3]=nil
        table.remove(w.roster)
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.5)
        eq(summary(a).versions[name],nil)
        eq(summary(l).total,2)
        l.env.UnitIsConnected=function(unit) return unit~="raid2" end
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.5)
        eq(known(l,2),nil)
        incoming(l,"Qv"..l.env.GetServerTime()..":0.0.1",2)
        w:advance(16,.2)
        eq(#w:withoutDiscovery(),3)
        w.leader=2
        w:notify("PARTY_LEADER_CHANGED")
        eq(known(a,1),nil)
        assert(not summary(a).checking and not summary(a).checked)
    end)

    test("starting live cancels queued checks and replies without changing presence or board delivery",function()
        local w=World.new(3,"RAID")
        local l,a,b=w:add(1),w:add(2),w:add(3)
        assert(request(a))
        w:advance(.15)
        assert(summary(l).checking)
        l:cmd("live")
        w:advance(2)
        for _,c in pairs(w.clients) do
            eq(summary(c),nil)
            assert(not request(c))
            eq(c.EC.Presence.summary(c.app).count,3)
        end
        eq(a:body(),l.app:storedBody())
        eq(b:body(),l.app:storedBody())
        incoming(a,"Qv"..a.env.GetServerTime()..":1.0.0",1)
        for i=2,#w.messages do assert(not w.messages[i].data:match("^[QR]v")) end
        l:cmd("stop")
        w:advance(1)
        eq(a.app:status(true),"Live ended")
        eq(a.app:status(),"Presentation ended")
        eq(known(a,1),nil)
        assert(request(l))
        l:cmd("live")
        w:advance(2)
        for i=2,#w.messages do assert(not w.messages[i].data:match("^[QR]v")) end
        eq(a:body(),l.app:storedBody())
    end)
end
