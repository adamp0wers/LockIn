return function(World,test,eq)
    -- Keep chat, timing and roster checks real. Capture just the final UI
    -- callback so one local echo can be distinguished from a duplicate.
    local function observe(c)
        c.floats={}
        c.EC.Emotes=c.EC.Emotes or {}
        c.EC.Emotes.float=function(win,index,name)
            eq(win,c.app.window)
            assert(win.frame:IsVisible() and win.canvas.surface:IsVisible())
            c.floats[#c.floats+1]={index=index,name=name}
        end
        return c
    end
    local function live(mode,generic,closed)
        local w=World.new(3,mode or "RAID")
        local l,a,v=observe(w:add(1)),observe(w:add(2)),observe(w:add(3,{autoOpen=not closed}))
        if w.mode=="RAID" then w:assistant(2,true) end
        w:advance(.3)
        if generic then l:cmd("generic") end
        l:cmd("live")
        w:advance(1.8)
        return w,l,a,v
    end
    local function packets(w)
        local list={}
        for _,m in ipairs(w.messages) do
            if m.data:sub(1,2)=="Re" then list[#list+1]=m end
        end
        return list
    end
    local function available(c) return c.EC.Reactions.available(c.app) end
    local function canSend(c) return c.EC.Reactions.canSend(c.app) end
    local function send(c,i) return c.EC.Reactions.send(c.app,i) end
    local function inject(c,data,id)
        c:event("CHAT_MSG_ADDON",c.prefix,data,c.w.mode,c.w.roster[id or 2].full)
    end
    local function packet(c,seq,index)
        local s=c.app.net.out or c.app.net.remote
        local p=s.plan or c.app.plan
        local where=((p.boss or 0)*2+(p.small and 1 or 0))..":"..(p.phaseIds and p.phaseIds[p.active] or p.active)
        return "Re"..s.sid..":"..c.env.GetServerTime()..":"..where..":"..seq..":"..(index or 1)
    end

    test("assistants and spectators send, everyone including the leader receives once",function()
        local w,l,a,v=live()
        assert(a.app.coedit and not v.app:editable())
        local names={"Up Vote","Down Vote","Cry","Laugh","Love","Clap","Wow","Thinking","Angry","Celebrate"}
        eq(table.concat(l.EC.Reactions.names,","),table.concat(names,","))
        local body,rev,heartbeat,seen=v:body(),l.app.net.out.rev,l.app.net.lastSend,v.app.net.remote.seen
        local authors={[w.roster[2].full]=5,[w.roster[3].full]=10}
        for _,c in ipairs({l,a,v}) do
            assert(available(c))
            c.logCount=#c.log
            eq(c.EC.Reactions.remaining(c.app),0)
            if c==l then
                assert(not canSend(l) and not send(l,1))
                eq(c.EC.Reactions.remaining(c.app),0)
            else
                assert(canSend(c) and send(c,authors[w.roster[c.id].full]) and available(c))
                assert(c.EC.Reactions.remaining(c.app)>.99 and not send(c,3))
            end
        end
        w:advance(.25)
        local list=packets(w)
        eq(#list,2)
        for _,m in ipairs(list) do
            assert(m.from~=w.leader)
            eq(m.prefix,l.prefix)
            eq(m.channel,"RAID")
            local sid,stamp,seq,id=m.data:match("^Re(%d+):(%d+):2:1:(%d+):(%d+)$")
            eq(tonumber(sid),l.app.net.out.sid)
            eq(tonumber(stamp),l.env.GetServerTime())
            assert(tonumber(seq)>0)
            eq(tonumber(id),authors[m.sender])
        end
        for _,c in ipairs({l,a,v}) do
            eq(#c.floats,2)
            local byAuthor={}
            for _,f in ipairs(c.floats) do byAuthor[f.name]=f.index end
            for name,index in pairs(authors) do eq(byAuthor[name],index) end
            eq(#c.log,c.logCount)
            eq(c.app.db.reactions,nil)
        end
        eq(l.app.net.out.rev,rev)
        eq(l.app.net.lastSend,heartbeat)
        eq(v.app.net.remote.seen,seen)
        eq(v:body(),body)
        eq(a:body(),body)
    end)

    test("all ten reactions obey the local cooldown, packet budget and heartbeat",function()
        local w,l,a,v=live("PARTY",true)
        eq(v.app.window.mode,"generic")
        assert(available(l) and not canSend(l) and not send(l,1) and canSend(v))
        for i=1,10 do
            assert(send(v,i))
            w:advance(.52)
            local left=v.EC.Reactions.remaining(v.app)
            assert(left>.47 and left<.49 and not send(v,i))
            w:advance(.55)
            eq(v.EC.Reactions.remaining(v.app),0)
        end
        local list=packets(w)
        eq(#list,10)
        local prev=0
        for i,m in ipairs(list) do
            eq(m.channel,"PARTY")
            eq(m.from,v.id)
            eq(v.floats[i].index,i)
            eq(l.floats[i].index,i)
            local seq=tonumber(m.data:match(":(%d+):%d+$"))
            assert(seq>prev)
            prev=seq
            if i>1 then assert(m.at-list[i-1].at>=.99999) end
        end
        eq(#a.floats,10)
        eq(#l.floats,10)
        assert(l.app.net.lastSend>=8,"leader heartbeat was lost")
        eq(w.overBudget,nil)
    end)

    test("private, hidden, inspecting and stopped boards cannot send or show reactions",function()
        local solo=World.new(1,"SOLO"):add(1)
        solo:cmd("map")
        assert(not available(solo) and not canSend(solo) and not send(solo,1))
        local w,l,a,v=live("INSTANCE_CHAT",false,true)
        assert(not v.app.window and not available(v) and not send(v,1))
        assert(not canSend(l) and send(a,2))
        w:advance(.25)
        eq(#v.floats,0)
        eq(v.app.window,nil)
        eq(packets(w)[1].channel,"INSTANCE_CHAT")
        v:cmd()
        assert(available(v))
        inject(v,packets(w)[1].data,2)
        eq(#v.floats,0,"hidden packet replayed")
        v.app.window:navigate("map",5,true)
        assert(not available(v) and not canSend(v) and not send(v,1))
        w:advance(.85)
        assert(send(a,10))
        w:advance(.2)
        eq(#v.floats,0)
        v.app.window:navigate("follow")
        assert(available(v))
        v.env.UIParent:Hide()
        assert(not available(v) and not send(v,1))
        v.env.UIParent:Show()
        v:cmd("guide")
        v.app.window.briefing.tabs.notes:click()
        assert(available(v) and canSend(v))
        v:cmd("map")
        assert(available(v))
        local old=packets(w)[1].data
        l:cmd("stop")
        assert(not available(l) and not send(l,9))
        w:advance(.5)
        assert(not available(v) and not send(v,9))
        l:cmd("live")
        w:advance(.5)
        inject(v,old,2)
        eq(#v.floats,0)
    end)

    test("forged leader reactions are ignored by assistants and spectators",function()
        local w,l,a,v=live()
        assert(available(l) and not canSend(l) and not send(l,6))
        local forged=packet(l,77,6)
        for _,recipient in ipairs({a,v}) do
            assert(canSend(recipient))
            inject(recipient,forged,1)
            eq(#recipient.floats,0)
        end
        w:advance(.2)
        eq(#packets(w),0)
        eq(#l.floats,0)
        assert(send(a,6))
        w:advance(.2)
        for _,recipient in ipairs({l,a,v}) do
            eq(#recipient.floats,1)
            eq(recipient.floats[1].name,w.roster[2].full)
        end
    end)

    test("promotion drops an assistant's queued reaction and transfers send permission",function()
        local w,l,a,v=live()
        assert(send(a,7))
        w.leader=2
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(1.4)
        eq(#packets(w),0)
        assert(available(a) and not canSend(a) and not send(a,7))
        assert(canSend(l) and canSend(v))
        inject(v,packet(a,42,7),2)
        eq(#v.floats,0)
        assert(send(l,3))
        w:advance(.25)
        eq(#packets(w),1)
        eq(packets(w)[1].from,1)
        for _,c in ipairs({l,a,v}) do
            eq(#c.floats,1)
            eq(c.floats[1].name,w.roster[1].full)
            eq(c.floats[1].index,3)
        end
    end)

    test("reaction packets reject forged authors, malformed fields and stale timestamps",function()
        local w,l,a,v=live()
        local sid,stamp=l.app.net.out.sid,l.env.GetServerTime()
        local valid=packet(l,1,10)
        local prefix="Re"..sid..":"..stamp..":2:1:"
        local R=l.EC.Reactions
        local member=l.app.roster.byName[w.roster[2].full]
        for _,data in ipairs({
            "Re",prefix.."0:2",prefix.."01:2",prefix.."1:0",prefix.."1:01",prefix.."1:11",
            prefix.."1.1:1",prefix.."1:-7",prefix.."1:1:Extra",prefix.."1:1\n",
            prefix.."99999999999999:5",prefix.."1:2"..string.rep("x",100),
            "Re0"..sid..":"..stamp..":2:1:1:1","Re"..(sid+1)..":"..stamp..":2:1:1:1",
            "Re"..sid..":"..(stamp-6)..":2:1:1:3","Re"..sid..":"..(stamp+2)..":2:1:1:3"
        }) do inject(l,data) end
        l:event("CHAT_MSG_ADDON",l.prefix,valid,"PARTY",member.name)
        l:event("CHAT_MSG_ADDON","Wrong",valid,"RAID",member.name)
        l:event("CHAT_MSG_ADDON",l.prefix,valid,"RAID","Not A Member")
        inject(l,valid,1)
        R.receive(l.app,valid,{name=member.name})
        R.receive(l.app,World.secret,member)
        member.online=false
        inject(l,valid)
        member.online=true
        for _,bad in ipairs({-1,0,11,4.5,"5",false,World.secret}) do assert(not send(v,bad)) end
        assert(not send(v,nil))
        eq(#l.floats,0)
        inject(l,valid)
        eq(#l.floats,1)
        eq(l.floats[1].name,member.name)
        eq(l.floats[1].index,10)
        eq(#packets(w),0)
    end)

    test("per-author limits tolerate jitter without accumulating a faster send rate",function()
        local w,l=live()
        inject(l,packet(l,1))
        for i=2,50 do inject(l,packet(l,i)) end
        eq(#l.floats,1)
        inject(l,packet(l,1,3),3)
        eq(#l.floats,2)
        w:advance(.85)
        inject(l,packet(l,51))
        eq(#l.floats,3)
        w:advance(.85)
        inject(l,packet(l,52))
        eq(#l.floats,3)
        w:advance(.35)
        local previous=packet(l,53)
        inject(l,previous)
        eq(#l.floats,4)
        w:advance(1.2)
        inject(l,previous)
        inject(l,packet(l,52))
        eq(#l.floats,4)
        inject(l,packet(l,54))
        eq(#l.floats,5)
    end)

    test("only the current phase can send and a queued reaction expires on a phase switch",function()
        local w,l,a,v=live()
        assert(l.app:addPhase("Split"))
        w:advance(.6)
        local win=v.app.window
        eq(win.phaseShown,2)
        win.phaseShown=1
        assert(not available(v) and not send(v,4))
        inject(v,packet(v,1),2)
        eq(#v.floats,0)
        win.phaseShown=2
        assert(available(v))
        local id=a.app.plan.phaseIds[2]
        a.app.plan.phaseIds[2]=id+1
        assert(not available(a) and not send(a,3))
        inject(a,packet(a,1),3)
        eq(#a.floats,0)
        a.app.plan.phaseIds[2]=id
        assert(available(a))
        v.app.net.after=w.now+.5
        assert(send(v,3))
        l.app:phase(1)
        w:advance(.8)
        eq(win.phaseShown,1)
        eq(#packets(w),0)
        l:cmd("guide")
        assert(available(l) and not send(l,1))
        inject(l,packet(l,2),2)
        eq(#l.floats,1,"the presenter still sees reactions with Briefing open")
    end)

    test("in-flight reactions follow renames but cannot jump to another phase or setup",function()
        local w,l,a,v=live()
        w.onSend=function(m)
            if m.data:sub(1,2)=="Re" then m.arrival=m.at+.9 end
        end
        local function delayed(change,expected)
            local before=#packets(w)
            assert(send(v,4))
            w:advance(.2)
            eq(#packets(w),before+1)
            eq(#v.floats,before+1)
            change()
            w:advance(1.1)
            eq(v:body(),l.app.net.out.body)
            eq(a:body(),v:body())
            eq(#l.floats,expected)
            eq(#a.floats,expected)
        end
        delayed(function() assert(l.app:addPhase("Split")) end,0)
        local oldId=l.app.plan.phaseIds[2]
        delayed(function()
            assert(l.app:deletePhase())
            assert(l.app:addPhase("Replacement"))
            eq(l.app.plan.active,2)
            assert(l.app.plan.phaseIds[2]~=oldId)
        end,0)
        delayed(function()
            assert(l.app:renamePhase("Renamed"))
            l.app:edit(function(_,page) page.tokens[1].x=123 end)
        end,1)
        assert(l.app:selectBoss(5,false))
        w:advance(.6)
        delayed(function() assert(l.app:selectBoss(5,true)) end,1)
        delayed(function() assert(l.app:selectBoss(2,false)) end,1)
        delayed(function() end,2)
    end)

    test("pause, stale session, lost authority and local inspection cancel unsent reactions",function()
        local w,l,a,v=live()
        assert(send(a,1) and send(v,2))
        w:lock(true)
        assert(not available(a) and not available(l) and not send(l,1))
        inject(l,packet(l,1))
        eq(#l.floats,0)
        w:lock(false)
        w:advance(2.5)
        eq(#packets(w),0)
        assert(send(v,4))
        v.app.window:navigate("map",5,true)
        w:advance(1.1)
        eq(#packets(w),0)
        v.app.window:navigate("follow")
        v.app.net.remote.stale=true
        assert(not available(v) and not send(v,5))
        inject(v,packet(v,1))
        eq(#v.floats,0)
        v.app.net.remote.stale=nil
        w.leader=3
        assert(not available(v) and not available(a) and not available(l))
        w.leader=1
        v.phaseSecret=true
        assert(not send(v,1))
        v.phaseSecret=false
        assert(send(v,5))
        v:cmd()
        w:advance(.3)
        eq(#packets(w),0)
    end)

    test("reactions yield to board transfers, use spare credit and never retry failures",function()
        local w,l,a,v=live()
        local n=a.app.net
        n.credit=.6
        assert(send(a,1))
        a.app:edit(function(_,page) page.tokens[1].x=197 end)
        w:advance(1.4)
        eq(v:body(),l.app.net.out.body)
        eq(l.app.plan.pages[1].tokens[1].x,197)
        eq(#packets(w),0)
        eq(#l.floats,0)
        w:advance(3)
        local after,last=n.after,n.lastSend
        w.forced=9
        assert(send(a,2))
        w:advance(.2)
        eq(n.after,after)
        eq(n.lastSend,last)
        eq(n.problem,nil)
        eq(#l.floats,0)
        a.app:edit(function(_,page) page.tokens[1].x=207 end)
        w:advance(1)
        eq(v:body(),l.app.net.out.body)
        eq(l.app.plan.pages[1].tokens[1].x,207)
        w.forced=3
        assert(send(v,4))
        w:advance(.2)
        eq(v.app.net.problem,"throttle")
        w:advance(2.8)
        eq(#packets(w),0)
        eq(#a.floats,0)
        eq(w.overBudget,nil)
    end)

    test("39 simultaneous reactions reach all 40 members without a leader send or plan revision",function()
        local w=World.new(40,"RAID")
        for i=1,40 do observe(w:add(i)) end
        local leader=w.clients[1]
        leader:cmd("live")
        w:advance(1.8,.1)
        local rev=leader.app.net.out.rev
        assert(available(leader) and not canSend(leader) and not send(leader,1))
        for i=2,40 do
            local c=w.clients[i]
            assert(canSend(c))
            assert(send(c,1+i%10))
            for j=1,5 do assert(not send(c,j)) end
        end
        w:advance(.6,.05)
        eq(#packets(w),39)
        for _,m in ipairs(packets(w)) do assert(m.from~=w.leader) end
        for _,c in ipairs(w.clients) do
            eq(#c.floats,39)
            local seen={}
            for _,f in ipairs(c.floats) do
                assert(not seen[f.name])
                seen[f.name]=f.index
            end
            eq(seen[w.roster[1].full],nil)
            for i=2,40 do eq(seen[w.roster[i].full],1+i%10) end
        end
        eq(leader.app.net.out.rev,rev)
        eq(w.overBudget,nil)
    end)
end
