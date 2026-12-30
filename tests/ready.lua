return function(World,test,eq)
    -- Opt in to Blizzard's event stream in these tests only. Sound calls
    -- count addon requests, not the recipient cue played by Blizzard's UI.
    local function group(mode)
        local w=World.new(4,mode or "RAID")
        local l,a,b=w:add(1),w:add(2),w:add(3,{autoOpen=false})
        local native={calls=0,answers={},offline={},untilTime=0}
        function native:begin(duration)
            self.answers={[w.roster[1].full]="ready"}
            self.untilTime=w.now+(duration or 30)
            w:notify("READY_CHECK",w.roster[1].full,duration or 30)
        end
        function native:finish(preempted)
            self.untilTime=w.now
            w:notify("READY_CHECK_FINISHED",not not preempted)
            self.answers={}
        end
        local function install(c)
            local env=c.env
            local function name(unit)
                if unit=="player" then return c.app.roster.me end
                for _,m in ipairs(c.app.roster.members) do
                    if m.unit==unit then return m.name end
                end
            end
            c.sounds={}
            env.SOUNDKIT={READY_CHECK=8960}
            env.PlaySound=function(kit) c.sounds[#c.sounds+1]=kit end
            env.UnitIsConnected=function(unit) return not native.offline[name(unit)] end
            env.GetReadyCheckTimeLeft=function() return math.max(0,native.untilTime-w.now) end
            env.GetReadyCheckStatus=function(unit) return native.answers[name(unit)] end
            env.C_PartyInfo={
                DoReadyCheck=function()
                    native.calls=native.calls+1
                    native.caller=c.id
                    if native.error then error("restricted call") end
                    if not native.delay then native:begin() end
                end,
                ConfirmReadyCheck=function() native.autoResponse=true end,
            }
        end
        for _,c in pairs(w.clients) do install(c) end
        local ui=l:cmd("map")
        return w,l,a,b,native,ui
    end
    local function status(c) return c.EC.Ready.status(c.app) end
    local function check(w,running,...)
        for _,c in pairs(w.clients) do
            local answers,active=status(c)
            assert(answers,"missing check on client "..c.id)
            eq(active,running)
            for i=1,select("#",...) do
                local expected=select(i,...)
                eq(answers[w.roster[i].full],expected,"member "..i.." on client "..c.id)
            end
        end
    end

    test("a Start live click triggers one native check and a single initiator sound before the board arrives",function()
        local w,l,a,b,n,u=group()
        u.action:click()
        eq(n.calls,1)
        eq(n.caller,1)
        eq(#w.messages,0)
        eq(l.sounds[1],8960)
        eq(status(a),nil)
        w:advance(1.5)
        check(w,true,"ready","waiting","waiting","waiting")
        eq(b.app.window,nil)
        eq(l.EC.Presence.summary(l.app).count,2)
        w:notify("READY_CHECK_CONFIRM","raid2",false)
        w:notify("READY_CHECK_CONFIRM",w.roster[3].full,true)
        w:notify("READY_CHECK",w.roster[1].full,29)
        w:advance(.5)
        check(w,true,"ready","notready","ready","waiting")
        eq(l.EC.Presence.summary(l.app).count,2)
        n:finish()
        w:advance(.5)
        check(w,false,"ready","notready","ready","noanswer")
        assert(not n.autoResponse)
        eq(#l.sounds,1)
        eq(#a.sounds+#b.sounds,0)
        assert(not l.EC.Ready.start(l.app))
        assert(not a.EC.Ready.start(a.app))
        l:cmd("live")
        w:advance(.4)
        eq(n.calls,1)
        u.action:click()
        w:advance(.4)
        eq(status(l),nil)
        eq(status(a),nil)
        eq(n.calls,1)
    end)

    test("a delayed party event pairs after the board, samples native replies, and expires unanswered names",function()
        local w,l,a,b,n,u=group("PARTY")
        n.delay=true
        n.offline[w.roster[4].full]=true
        l.env.SOUNDKIT=nil
        u.action:click()
        w:advance(.8)
        eq(#l.sounds,0)
        eq(status(l),nil)
        eq(status(a),nil)
        n:begin(8)
        eq(l.sounds[1],8960)
        check(w,true,"ready","waiting","waiting","offline")
        n.answers[w.roster[2].full]="notready"
        w:advance(.7)
        check(w,true,"ready","notready","waiting","offline")
        w:advance(8,.15)
        check(w,false,"ready","notready","noanswer","offline")
        w:notify("READY_CHECK_CONFIRM",w.roster[3].full,true)
        check(w,false,"ready","notready","noanswer","offline")
        w:advance(61,.3)
        eq(status(l),nil)
        eq(status(b),nil)
    end)

    test("slash commands, ongoing native checks, combat and rapid live restarts do not start duplicate checks",function()
        local w,l,a,b,n,u=group()
        l:cmd("live")
        w:advance(.2)
        eq(n.calls,0)
        l:cmd("stop")
        w:advance(.2)
        n.untilTime=w.now+15
        u.action:click()
        w:advance(.25)
        eq(n.calls,0)
        eq(status(l),nil)
        l:cmd("stop")
        w:advance(.2)
        n.untilTime=w.now
        w.combat=true
        u.action:click()
        w:advance(.3)
        eq(n.calls,0)
        w.combat=false
        l:cmd("stop")
        w:advance(.25)
        u.action:click()
        w:advance(.25)
        n:finish()
        eq(n.calls,1)
        l:cmd("stop")
        w:advance(.2)
        u.action:click()
        w:advance(.25)
        eq(n.calls,1)
        eq(status(l),nil)
        eq(status(a),nil)
        l:cmd("stop")
        w:advance(16,.1)
        u.action:click()
        w:advance(.3)
        eq(n.calls,2)
        eq(#l.sounds,2)
        check(w,true,"ready","waiting","waiting","waiting")
    end)

    test("missing, secret and rejected ready-check APIs leave live map delivery intact",function()
        for _,mode in ipairs({"missing","secret","error","legacy"}) do
            local w,l,a,b,n,u=group()
            if mode=="missing" then l.env.C_PartyInfo=nil
            elseif mode=="secret" then l.env.GetReadyCheckTimeLeft=function() return World.secret end
            elseif mode=="error" then n.error=true
            else
                l.env.DoReadyCheck=l.env.C_PartyInfo.DoReadyCheck
                l.env.C_PartyInfo=nil
                l.env.PlaySound=nil
            end
            u.action:click()
            w:advance(.6)
            eq(a:body(),l.app:storedBody())
            eq(b:body(),l.app:storedBody())
            eq(#l.sounds,0)
            if mode=="legacy" then
                check(w,true,"ready","waiting","waiting","waiting")
            else
                eq(status(l),nil)
                eq(status(a),nil)
            end
            eq(n.calls,(mode=="error" or mode=="legacy") and 1 or 0)
        end
    end)

    test("unrelated, preempted, secret and old ready checks cannot mark a new session",function()
        local w,l,a,b,n,u=group()
        n.delay=true
        u.action:click()
        w:advance(.5)
        w:notify("READY_CHECK",World.secret,World.secret)
        w:notify("READY_CHECK",w.roster[2].full,30)
        eq(#l.sounds,0)
        eq(status(l),nil)
        eq(status(a),nil)
        l:cmd("stop")
        w:advance(16,.2)
        n.delay=false
        a.env.GetReadyCheckStatus=function() return World.secret end
        b.env.GetReadyCheckStatus=nil
        u.action:click()
        w:advance(.3)
        w:notify("READY_CHECK_CONFIRM",World.secret,true)
        w:notify("READY_CHECK_CONFIRM","raid2",World.secret)
        w:notify("READY_CHECK_CONFIRM","Outside Member",true)
        check(w,true,"ready","waiting","waiting","waiting")
        n:finish(true)
        eq(status(l),nil)
        w:advance(.5)
        eq(status(a),nil)
        l:cmd("stop")
        w:advance(1)
        n:begin()
        w:advance(7,.1)
        l:cmd("live")
        w:advance(.5)
        eq(status(a),nil)
        eq(status(b),nil)
        eq(#l.sounds,1)
    end)

    test("ready results reset on entering the world and losing leadership",function()
        local w,l,a,b,n,u=group()
        u.action:click()
        w:advance(.4)
        check(w,true,"ready","waiting","waiting","waiting")
        a:event("PLAYER_ENTERING_WORLD")
        eq(status(a),nil)
        assert(status(l))
        w.leader=2
        w:notify("PARTY_LEADER_CHANGED")
        eq(status(l),nil)
        eq(status(b),nil)
        w:notify("READY_CHECK_CONFIRM","raid3",true)
        eq(status(b),nil)
        assert(not n.autoResponse)
    end)

    test("an early native event can wait for a new board if the old end notice was lost",function()
        local w,l,a,b,n,u=group()
        l:cmd("live")
        w:advance(8)
        local previous=a.app.net.remote
        w.onSend=function(m) if m.data:sub(1,1)=="X" then m.drop=2 end end
        l:cmd("stop")
        w:advance(.4)
        assert(not previous.ended)
        u.action:click()
        eq(status(a),nil)
        w:advance(.5)
        assert(a.app.net.remote~=previous)
        check(w,true,"ready","waiting","waiting","waiting")
        eq(#l.sounds,1)
        eq(n.calls,1)
    end)

    test("only the leader needs native events, including for a late addon load and a lost result",function()
        local w,l,a,b,n,u=group()
        n.delay=true
        u.action:click()
        l:event("READY_CHECK","player",30)
        l:event("READY_CHECK_CONFIRM","raid2",true)
        l:event("READY_CHECK_CONFIRM","raid3",false)
        w:advance(2)
        check(w,true,"ready","ready","notready","waiting")
        assert(not b.app.window)
        a:event("READY_CHECK_CONFIRM","raid3",true)
        a:event("READY_CHECK_FINISHED",true)
        check(w,true,"ready","ready","notready","waiting")
        local dropped
        w.onSend=function(packet)
            if not dropped and packet.data:match("^Rr.*:F%d+:") then
                packet.drop,dropped=2,true
            end
        end
        l:event("READY_CHECK_FINISHED",false)
        w:advance(1)
        assert(dropped)
        eq(select(2,status(a)),true)
        eq(select(2,status(b)),false)
        w:advance(11,.1)
        check(w,false,"ready","ready","notready","noanswer")
        local newcomer=w:add(4,{autoOpen=false})
        w:advance(14,.1)
        check(w,false,"ready","ready","notready","noanswer")
        eq(newcomer.app.window,nil,"a readiness report must never open a window")
        eq(n.calls,1)
        assert(not n.autoResponse)
        w:advance(36,.2)
        for _,c in pairs(w.clients) do eq(status(c),nil,"a repeated result extended its lifetime") end
        eq(w.overBudget,nil)
    end)

    test("roster changes, spoofing, replay and malformed reports cannot misassign ready answers",function()
        local w,l,a,b,n,u=group()
        n.delay=true
        u.action:click()
        l:event("READY_CHECK","player",30)
        w:advance(1.7)
        local first
        for _,packet in ipairs(w.messages) do
            if packet.data:sub(1,2)=="Rr" then first=packet.data break end
        end
        assert(first)
        l:event("READY_CHECK_CONFIRM","raid2",false)
        w:advance(.6)
        check(w,true,"ready","notready","waiting","waiting")
        local serial=a.app.net.remote.readySerial
        local function inject(data,who)
            a:event("CHAT_MSG_ADDON",a.prefix,data,"RAID",w.roster[who or 1].full)
            eq(a.app.net.remote.readySerial,serial,"invalid packet advanced serial")
            eq(status(a)[w.roster[2].full],"notready")
        end
        local head,seq,stamp,tag,body=first:match("^(Rr%d+:%d+:)(%d+):(%d+):(%d+):(.+)$")
        local base=head..(serial+100)..":"..stamp..":"
        local good=base..tag..":"..body
        inject(first)
        inject(good,3)
        inject(base.."0:"..body)
        inject(base..tag..":A800:YYYY:VVVV")
        inject(base..tag..":F55:YWWW:VVVV")
        inject(base..tag..":A30:YYYO:VVVV")
        inject(base..tag..":A30:Y:V")
        inject(base..tag..":X0:YYYY:VVVV")
        inject(good:gsub("^Rr%d+","Rr1",1),1)
        inject(good.."\n")
        inject(head..(serial+1)..":"..(tonumber(stamp)-30)..":"..tag..":"..body)
        w.roster[4]=World.new(5).roster[5]
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(.15)
        serial=a.app.net.remote.readySerial
        inject(good)
        w:advance(1.5)
        check(w,true,"ready","notready","waiting","noanswer")
        l:event("READY_CHECK_FINISHED",true)
        w:advance(.7)
        for _,c in pairs(w.clients) do eq(status(c),nil) end
        a:event("CHAT_MSG_ADDON",a.prefix,first,"RAID",w.roster[1].full)
        eq(status(a),nil)
        eq(n.calls,1)
        assert(not n.autoResponse)
    end)

    test("a slot change before the roster refresh cannot move native answers between players",function()
        for _,mode in ipairs({"RAID","PARTY"}) do
            local w,l,a,b,n,u=group(mode)
            -- Only slots 1 and 2 have connected addon clients during the swap.
            w.clients[3]=nil
            u.action:click()
            w:advance(1)
            w.roster[3],w.roster[4]=w.roster[4],w.roster[3]
            w:notify("GROUP_ROSTER_UPDATE")
            local third=mode=="RAID" and "raid3" or "party2"
            local fourth=mode=="RAID" and "raid4" or "party3"
            l.env.GetReadyCheckStatus=function(unit)
                if unit==fourth then return "notready" end
            end
            -- Both the confirmation and final status sample precede the scan.
            l:event("READY_CHECK_CONFIRM",third,true)
            n:finish()
            w:advance(1)
            check(w,false,"ready","noanswer","ready","notready")
            assert(not n.autoResponse)
        end
    end)

    test("a player joining after the check gets the roster without a missed-check reminder",function()
        local w,l,a,b,n,u=group()
        u.action:click()
        w:advance(1)
        n:finish()
        w:advance(1)
        w.roster[5]=World.new(5,"RAID").roster[5]
        local newcomer=w:add(5)
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(12,.1)
        check(w,false,"ready","noanswer","noanswer","noanswer","noanswer")
        assert(newcomer.app.readyCheck.published and newcomer.app.window.frame:IsVisible())
        assert(not newcomer.EC.Ready.missed(newcomer.app))
        assert(a.EC.Ready.missed(a.app))
        assert(not n.autoResponse)
    end)

    test("a local confirmation suppresses a lost-result reminder without changing the published roster",function()
        for _,yes in ipairs({true,false}) do
            local w,l,a,b,n,u=group()
            n.delay=true
            u.action:click()
            n:begin(5)
            w:advance(1)
            assert(a.app.readyCheck.published)
            w.onSend=function(m)
                if m.from==1 and m.data:match("^Rr") then m.drop=2 end
            end
            w:notify("READY_CHECK_CONFIRM","raid2",yes)
            eq(status(a)[a.app.roster.me],"waiting")
            n:finish()
            w:advance(5,.1)
            eq(status(l)[a.app.roster.me],yes and "ready" or "notready")
            eq(status(a)[a.app.roster.me],"noanswer")
            assert(not a.EC.Ready.missed(a.app))
            assert(b.EC.Ready.missed(b.app))
            assert(not n.autoResponse)
            w.onSend=nil
            w:advance(8,.1)
            eq(status(a)[a.app.roster.me],yes and "ready" or "notready")
        end
    end)

    test("failed ready reports and a response burst leave the next draw and final board first in line",function()
        local w,l,a,b,n,u=group()
        n.delay=true
        u.action:click()
        w:advance(.75)
        l:event("READY_CHECK","player",30)
        w.forced="error"
        w:advance(.14)
        eq(l.app.net.retries,1)
        local before=#w.messages
        local token=l.app.plan.pages[1].tokens[1]
        l:drag(token.x,token.y,305,180,.45)
        w:advance(.2)
        eq(a:body(),l.app:storedBody())
        eq(b:body(),l.app:storedBody())
        local moved=false
        for i=before+1,#w.messages do
            if w.messages[i].from==1 and w.messages[i].data:sub(1,1)=="V" then moved=true end
        end
        assert(moved,"a failed report blocked a drag")
        for i=1,12 do
            l:event("READY_CHECK_CONFIRM","raid2",i%2==0)
            l.app:edit(function(_,page) page.tokens[1].x=310+i end)
            w:advance(.13)
        end
        l:event("READY_CHECK_FINISHED",false)
        w:advance(6)
        eq(a:body(),l.app:storedBody())
        eq(b:body(),l.app:storedBody())
        check(w,false,"ready","ready","noanswer","noanswer")
        eq(w.overBudget,nil)
        assert(not n.autoResponse)
    end)

    test("a leader cancellation during chat lockdown clears the pinned result when sharing resumes",function()
        local w,l,a,b,n,u=group()
        n.delay=true
        u.action:click()
        l:event("READY_CHECK","player",30)
        w:advance(2)
        a.app.window.viewers:click()
        check(w,true,"ready","waiting","waiting","waiting")
        w:lock(true)
        local sent=#w.messages
        l:event("READY_CHECK_FINISHED",true)
        w:advance(15,.2)
        eq(#w.messages,sent)
        eq(status(l),nil)
        w:lock(false)
        w:advance(3,.1)
        for _,c in pairs(w.clients) do eq(status(c),nil) end
        local panel=a.app.window.viewers.panel
        assert(panel:IsVisible() and not panel.headers[1].answer:IsVisible())
        assert(not n.autoResponse)
    end)
end
