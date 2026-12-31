-- Run with Lua 5.1 from the project root. No game client or live traffic.
local World=dofile("tests/client.lua")
-- Board geometry tests intentionally begin at the original coordinates.
-- raid_setup.lua also boots the actual bundled book on a fresh character.
World.bareMaps=true
local total,failures=0,0
local function test(name,fn)
    total=total+1
    local ok,err=xpcall(fn,debug.traceback)
    if ok then print("PASS  "..name)
    else failures=failures+1 print("FAIL  "..name.."\n"..err) end
end
local function eq(a,b,label)
    if a~=b then error((label or "mismatch")..": "..tostring(a).." ~= "..tostring(b),2) end
end
local function matches(host,guest)
    eq(host.EC.Wire.encode(host.app.plan),guest:body(),"latest complete plan")
end
local function traffic(w)
    local actions,receipts=0,0
    for _,m in ipairs(w.messages) do
        if m.data:sub(1,1)=="R" then receipts=receipts+1
        else actions=actions+1 end
    end
    return actions,receipts
end
local function start(mode,count)
    local w=World.new(count or 3,mode)
    local host,guest=w:add(1),w:add(2)
    host:cmd("generic")
    host.app.window.action:click()
    w:advance(.35)
    matches(host,guest)
    return w,host,guest,host.app.window
end
local function menuAction(u,label)
    u.more:click()
    for _,row in ipairs(u.drop.rows) do
        if row:IsVisible() and row.caption:GetText()==label then row:click() return end
    end
    error("Missing action "..label)
end
local function big(c)
    c.app:edit(function(p)
        for i=1,4 do
            local page=c.EC.Board.empty((i-1)%3+1)
            for j,m in ipairs(c.w.roster) do
                page.tokens[j]={kind="p",name=m.full,class=m.class,
                    x=45+((j-1)%8)*90,y=41+math.floor((j-1)/8)*67}
            end
            for j=1,16 do
                local t=page.tokens[j]
                page.arrows[j]={anchor=j,x=t.x,y=t.y,tx=t.x+26,ty=t.y+40}
            end
            p.pages[i]=page
        end
    end)
end

test("solo starts with a private example and never transmits",function()
    local w=World.new(1,"SOLO")
    local c=w:add(1)
    local u=c:cmd("generic")
    eq(#c.app.plan.pages[1].tokens,6)
    assert(not u.action:IsEnabled())
    c:cmd("live")
    c:drag(360,55,610,92,.45)
    eq(c.app.plan.pages[1].tokens[2].x,610)
    w:advance(20)
    eq(#w.messages,0)
end)

for _,mode in ipairs({"PARTY","RAID","INSTANCE_CHAT"}) do
    test(mode.." live movement and growing arrows before mouse-up",function()
        local w,l,g,u=start(mode,5)
        local v=g.app.window
        assert(v.frame:IsShown() and not v.editing)
        assert(not v.toolbar:IsVisible())
        l:down(360,55)
        l:cursor(430,77)
        w:advance(.33)
        local r=g.app.net.remote
        eq(r.preview.op,"M")
        eq(r.preview.id,2)
        eq(r.preview.x,430)
        eq(r.plan.pages[1].tokens[2].x,360,"draft separated from the committed revision")
        l:cursor(512,91)
        w:advance(.23)
        eq(r.preview.x,512)
        l:up(530,104)
        w:advance(.4)
        matches(l,g)
        eq(r.plan.pages[1].tokens[2].x,530)
        eq(v.canvas.page.tokens[2].x,530)
        u.tools.Arrow:click()
        l:down(204,260)
        l:cursor(211,259)
        w:advance(.1)
        eq(r.preview,nil)
        l:cursor(290,270)
        w:advance(.34)
        eq(r.preview.op,"A")
        eq(r.preview.tx,290)
        eq(r.preview.anchor,5)
        eq(v.canvas.used,18,"two completed arrows and a preview")
        l:cursor(319,299)
        w:advance(.5)
        eq(r.preview.tx,319)
        l:up(320,310)
        w:advance(.6)
        matches(l,g)
        eq(#v.canvas.page.arrows,3)
        eq(r.preview,nil)
        for _,m in ipairs(w.messages) do eq(m.channel,mode) end
        eq(w.overBudget,nil)
    end)
end

test("viewer is read-only and closing it persists within that presentation",function()
    local w,l,g,u=start("RAID")
    local win=g.app.window
    local body=g:body()
    g:drag(204,260,325,109,.65)
    g:cmd("live")
    assert(not g.app.net.out)
    eq(g:body(),body)
    eq(#g.app.past,0)
    g:cmd()
    assert(not win.frame:IsShown())
    l:drag(360,55,493,87,.7)
    w:advance(.6)
    matches(l,g)
    assert(not win.frame:IsShown())
    g:cmd()
    eq(win.canvas.page.tokens[2].x,493)
    g:cmd()
    u.action:click()
    w:advance(.3)
    assert(g.app.net.remote.ended)
    u.action:click()
    w:advance(.5)
    assert(win.frame:IsShown())
end)

test("start once, replace private draft, stop and keep last received plan",function()
    local w=World.new(3,"PARTY")
    local l,g=w:add(1),w:add(2)
    local u=l:cmd("generic")
    l:drag(360,138,568,189,.8)
    eq(#w.messages,0)
    eq(g.app.window,nil)
    u.action:click()
    w:advance(.2)
    matches(l,g)
    local saved=g:body()
    l:cmd("stop")
    w:advance(.2)
    l:drag(568,189,410,193,.35)
    w:advance(10)
    eq(g:body(),saved)
    assert(g.app.net.remote.ended)
    l:cmd("live")
    w:advance(.4)
    matches(l,g)
    l:cmd()
    w:advance(.35)
    assert(g.app.net.remote.ended)
end)

test("palette drag and click placement, named players and personal highlights",function()
    local w,l,g,u=start("RAID",40)
    l:down(799,279,"LeftButton",u.players[2])
    l:cursor(212,128)
    w:advance(.4)
    local r=g.app.net.remote
    eq(r.preview.op,"N")
    eq(r.preview.name,"Arden Vale")
    l:up(199,112)
    w:advance(.4)
    eq(g.app.window.canvas.markers[7].text.text,"You")
    eq(g.app.window.canvas.markers[5].halo:IsVisible(),true)
    g.app.window.action:click()
    eq(g.app.window.canvas.markers[7].text.text,"Arden Vale")
    l:drag(808,278,148,113,.3,u.players[2])
    w:advance(.5)
    eq(#r.plan.pages[1].tokens,7)
    eq(r.plan.pages[1].tokens[7].x,148)
    l:down(804,63,"LeftButton",u.picks[2])
    l:up(804,63)
    assert(u.pick)
    l:down(314,240)
    l:up(314,240)
    eq(l.app.plan.pages[1].tokens[8].kind,"h")
    u:scrollPlayers(20)
    eq(u.playerPage,8)
    assert(u.players[5].token)
    u:scrollPlayers(-20)
    eq(u.playerPage,1)
    w:advance(1.5)
    matches(l,g)
end)

test("room, reusable phase, undo, redo, erase, clear confirmation, private slots",function()
    local w,l,g,u=start("RAID")
    assert(not u.nextSlot:IsEnabled())
    u.room:click()
    eq(l.app.plan.pages[1].room,2)
    menuAction(u,"Save baseline")
    u.phases[2]:click()
    menuAction(u,"Load baseline")
    eq(l.app.plan.active,2)
    assert(l.app.plan.pages[1]~=l.app.plan.pages[2])
    u.tools.Erase:click()
    l:down(204,260) l:up(204,260)
    eq(#l.app.plan.pages[2].tokens,5)
    eq(#l.app.plan.pages[2].arrows,1)
    eq(l.app.plan.pages[2].arrows[1].anchor,5)
    eq(#l.app.plan.pages[1].arrows,2)
    u.undo:click()
    eq(#l.app.plan.pages[2].arrows,2)
    u.redo:click()
    l:down(561,215,"RightButton") l:up(561,215)
    eq(#l.app.plan.pages[2].arrows,0)
    menuAction(u,"Clear map")
    w:advance(3.4)
    assert(not u.drop:IsShown())
    menuAction(u,"Clear map")
    eq(#l.app.plan.pages[2].tokens,5)
    u.drop.rows[1]:click()
    eq(#l.app.plan.pages[2].tokens,0)
    w:advance(.45)
    matches(l,g)
    u.action:click()
    u.nextSlot:click()
    eq(#l.app.plan.pages[1].tokens,0)
    u.prevSlot:click()
    eq(l.app.plan.active,2)
    eq(l.app.plan.pages[1].room,2)
end)

test("long stationary hold, drop outside and explicit cancellation",function()
    local w,l,g,u=start()
    local before=g:body()
    l:down(360,138)
    l:cursor(503,154)
    w:advance(6)
    eq(g.app.net.remote.preview.x,503)
    l:up(-90,160)
    w:advance(.7)
    eq(g.app.net.remote.preview,nil)
    eq(g:body(),before)
    u.tools.Arrow:click()
    l:down(45,181)
    l:cursor(122,242)
    w:advance(.4)
    eq(g.app.net.remote.preview.op,"A")
    u:press("RightButton")
    l:up(205,199)
    w:advance(.4)
    eq(g.app.net.remote.preview,nil)
    eq(g:body(),before)
end)

test("late join, UI reload and a saved local plan survive independently",function()
    local w,l,g,u=start("RAID",4)
    local before=g.app.db.slots[1]
    l:drag(360,138,420,148,.5)
    w:advance(.4)
    local join=w:add(4)
    w:advance(10,.08)
    matches(l,join)
    local new=w:add(2,g.app.db)
    w:advance(10,.08)
    matches(l,new)
    eq(new.app.db.slots[1],before)
    local sid=l.app.net.out.sid
    local prev=l.app.db.slots[1]
    local replacement=w:add(1,l.app.db)
    eq(replacement.app.db.slots[1],prev)
    assert(not replacement.app.net.out)
    replacement:cmd("live")
    w:advance(.5)
    assert(replacement.app.net.out.sid>sid)
    matches(replacement,new)
end)

test("encounter freezes the last complete plan then publishes only the latest",function()
    local w,l,g,u=start("RAID")
    menuAction(u,"Save baseline")
    u.phases[2]:click()
    menuAction(u,"Load baseline")
    w:advance(.4)
    l:down(360,55)
    l:cursor(470,120)
    w:advance(.5)
    assert(g.app.net.remote.preview)
    local count=#w.messages
    local before=g:body()
    w:lock(true)
    eq(g.app.net.remote.preview,nil)
    l:up(483,122)
    u.phases[3]:click()
    l:drag(834,30,120,109,.6,u.picks[1])
    w:advance(30,.1)
    eq(#w.messages,count)
    eq(g:body(),before)
    g.app.window.phases[1]:click()
    eq(g.app.review,1)
    w:lock(false)
    w:advance(.6)
    matches(l,g)
    eq(g.app.review,nil)
    eq(g.app.net.remote.plan.active,3)
    eq(#w.messages,count+1)
end)

test("native throttle, lockdown, and temporary send failures recover without replay",function()
    for _,failure in ipairs({3,8,11,9,"error"}) do
        local w,l,g,u=start()
        w.forced=failure
        u.phases[2]:click()
        w:advance(.24)
        eq(g.app.net.remote.plan.active,1)
        u.phases[3]:click()
        u.phases[4]:click()
        w:advance(6,.06)
        matches(l,g)
        eq(g.app.net.remote.plan.active,4)
        local messages,receipts=traffic(w)
        eq(messages,2)
        eq(receipts,3,"initial presenter and viewer reports plus the changed phase")
        eq(l.app.net.retries,1)
        eq(l.app.net.problem,nil)
    end
end)

test("secret inputs and unrelated chat senders cannot replace the presenter",function()
    local w,l,g=start("RAID")
    local r=g.app.net.remote
    local function feed(sender,channel,msg,prefix)
        g:event("CHAT_MSG_ADDON",prefix or g.prefix,msg or ("X"..r.sid..":1:"),channel or "RAID",sender)
    end
    for _,sender in ipairs({"Arden","Arden Nottherightname","Arden Vale","Kael Ironbloom",World.secret}) do feed(sender) end
    feed("Arden Ash","GUILD")
    feed("Arden Ash","PARTY")
    feed("Arden Ash",nil,nil,"OtherAddon")
    feed("Arden Ash",nil,World.secret)
    feed("Arden Ash",World.secret)
    feed("Arden Ash",nil,nil,World.secret)
    assert(not r.ended)
    local R=g.EC.Roster
    eq(R.sender(g.app.roster,"Arden-Ash"),g.app.roster.leader)
    eq(R.sender(g.app.roster,"Arden Ash-Hidden"),g.app.roster.leader)
    eq(R.sender(g.app.roster,"Arden-Ash-Hidden"),g.app.roster.leader)
    g.phaseSecret=true
    feed("Arden Ash")
    assert(not r.ended)
    g.phaseSecret=false
    g.combined=true
    g.app:scan()
    eq(g.app.roster.leader.name,"Arden Ash")
    feed("Arden Ash-Hidden")
    assert(r.ended)
end)

test("leader transfer, stale in-flight data and leaving a group",function()
    local w,l,g=start("RAID")
    local other=w:add(3)
    local first=w.messages[1]
    w.leader=2
    w:notify("PARTY_LEADER_CHANGED")
    w:advance(.16)
    eq(l.app.net.out,nil)
    eq(g.app.net.remote,nil)
    assert(g.app:editable())
    g:cmd("live")
    w:advance(.25)
    matches(g,l)
    matches(g,other)
    local sid=l.app.net.remote.sid
    l:event("CHAT_MSG_ADDON",first.prefix,first.data,first.channel,first.sender)
    eq(l.app.net.remote.sid,sid)
    w.mode="SOLO"
    w:notify("GROUP_LEFT")
    assert(l.app:editable())
    assert(not g.app.net.out)
    eq(l.app.net.remote,nil)
end)

test("presentation starts during combat without forcing a window open",function()
    local w=World.new(2)
    local l,g=w:add(1),w:add(2)
    w.combat=true
    l:cmd("live")
    w:advance(.6)
    matches(l,g)
    assert(not g.app.window)
    w.combat=false
    w:advance(.35)
    assert(g.app.window.frame:IsShown())
end)

test("stale and expired previews fail closed; old sessions do not reopen",function()
    local w,l,g=start()
    local net=g.app.net
    local s="V"..net.remote.sid..":1:"
    net:receive(s.."14:"..g.EC.Wire.preview({op="M",id=2,x=478,y=114}),true)
    net:receive(s.."13:"..g.EC.Wire.preview({op="M",id=2,x=508,y=98}),true)
    eq(net.remote.preview.x,478)
    w.clients[1]=nil
    w:advance(3,.1)
    eq(net.remote.preview,nil)
    w:advance(26,.1)
    assert(net.remote.stale)
    net:receive("X"..net.remote.sid..":1:",true)
    g:cmd()
    net:receive(w.messages[1].data,true)
    assert(not g.app.window.frame:IsShown())
end)

test("prefix failure disables sharing but local editing and diagnostics still work",function()
    local w=World.new(2,"PARTY")
    w.noPrefix=true
    local l=w:add(1)
    l:cmd("live")
    eq(l.app.net.out,nil)
    local u=l:cmd("generic")
    assert(not u.action:IsEnabled())
    l:cmd("status")
    assert(l.log[#l.log-1]:find("unavailable"))
    eq(#w.messages,0)
end)

test("scale changes, clamped drops and window reset preserve plan data",function()
    local w=World.new(2)
    local l=w:add(1,nil,{800,520})
    local u=l:cmd("generic")
    local _,_,a,b=u.frame:box()
    assert(a<=781 and b<=501)
    l:drag(360,55,1,399,.3)
    eq(l.app.plan.pages[1].tokens[2].x,19)
    eq(l.app.plan.pages[1].tokens[2].y,366)
    local data=l.app.db.slots[1]
    u:zoom(-.36)
    l:cmd("reset")
    eq(l.app.db.slots[1],data)
    eq(l.app.db.scale,1)
end)

test("every marker type, Unicode roster, all phases and patch round trip",function()
    local w=World.new(2)
    local c=w:add(1)
    local B,W=c.EC.Board,c.EC.Wire
    local p=B.new(false)
    local prev=W.encode(p)
    for i=1,4 do
        local page=p.pages[i]
        for key in pairs(B.kinds) do
            if key~="s" then -- Spell markers require a named encounter.
                local token={op="N",kind=key,x=42,y=311}
                if key=="l" then token.text="Stack" end
                if key=="p" then token.name="Áine 山田" token.class=8 end
                assert(B.finish(page,token))
            end
        end
        for j=1,40 do assert(B.finish(page,{op="A",anchor=1,x=42,y=311,tx=90+j,ty=230})) end
        assert(not B.finish(page,{op="A",anchor=1,x=42,y=311,tx=140,ty=230}))
    end
    local s=W.encode(p)
    assert(#s>200 and not s:find("[^ -~]"))
    eq(W.encode(W.decode(s)),s)
    eq(W.apply(prev,W.patch(prev,s)),s)
    eq(W.apply(s,W.patch(s,prev)),prev)
    eq(W.apply(s,W.patch(s,s)),s)
    eq(W.apply(s,"99999,0,anything"),nil)
    for _,bad in ipairs({"","A|B","foo\nbar",";","%aa","~ff", "\237\160\155","\192\255","\255abc"}) do
        assert(not B.validName(bad))
    end
end)

test("partial transfer with loss, reordering and duplicates is atomic",function()
    local w=World.new(40,"RAID")
    local l,g=w:add(1),w:add(2)
    l:cmd("generic")
    big(l)
    local lost=false
    w.onSend=function(p)
        if p.data:sub(1,1)=="S" and not lost then lost=true p.lost=true end
    end
    l:cmd("live")
    w:advance(1.25)
    eq(g:body(),nil)
    assert(not g.app.window)
    w:advance(24,.08)
    matches(l,g)
    local h=w:add(3)
    local first={}
    for _,p in ipairs(w.messages) do if p.data:sub(1,1)=="S" then first[#first+1]=p end end
    for i=#first,1,-1 do
        h.app.net:receive(first[i].data,true)
        h.app.net:receive(first[i].data,true)
    end
    matches(l,h)
    l:drag(45,41,111,111,1.2)
    w:advance(1.8)
    matches(l,g)
    local lastBoard
    for _,message in ipairs(w.messages) do
        local op=message.data:sub(1,1)
        if op~="R" then lastBoard=op end
    end
    eq(lastBoard,"D","large plan uses delta")
    eq(w.overBudget,nil)
end)

test("lost final state and missing delta base self-heal",function()
    local w,l,g,u=start("RAID",40)
    local lost=true
    w.onSend=function(packet)
        if lost and packet.data:sub(1,1)=="S" then lost=false packet.drop=2 end
    end
    u.room:click()
    w:advance(.4)
    assert(g:body()~=l.app.db.slots[1])
    w:advance(11,.1)
    matches(l,g)
    big(l)
    w:advance(12,.08)
    matches(l,g)
    local skip=true
    w.onSend=function(packet)
        if skip and packet.data:sub(1,1)=="D" then packet.drop=2 skip=false end
    end
    u.phases[2]:click()
    w:advance(.4)
    u.phases[3]:click()
    w:advance(20,.08)
    matches(l,g)
    eq(g.app.net.remote.plan.active,3)
end)

test("40 clients, sustained edits, jitter, packet loss and a single broadcast stream",function()
    local w=World.new(40,"RAID")
    for i=1,40 do w:add(i) end
    local l=w.clients[1]
    l:cmd("generic")
    local moves,strokes,combined=0,0,0
    local sampled={}
    local gesture
    w.onSend=function(m)
        m.arrival=m.at+(#w.messages%3)*.035
        local packed=m.data:match("!%d+:(.)")
        local op=packed or m.data:match("^V%d+:%d+:%d+:(.)")
        if op then
            if packed then combined=combined+1 end
            if op=="M" then moves=moves+1 end
            if op=="A" then strokes=strokes+1 end
            sampled[gesture]=true
        end
        if #w.messages%11==0 then m.drop=34 end
    end
    l:cmd("live")
    w:advance(.35)
    local u=l.app.window
    for i=1,8 do
        local t=l.app.plan.pages[1].tokens[1]
        gesture="move"..i
        l:drag(t.x,t.y,292+i*15,120+(i%2)*40,1.5)
        gesture="arrow"..i
        u.tools.Arrow:click()
        l:drag(87+i*8,60,192+i*8,177,.95)
        u.tools.Move:click()
    end
    w:advance(15,.08)
    for i=2,40 do matches(l,w.clients[i]) end
    assert(moves>=8 and strokes>=8 and combined>=5)
    for i=1,8 do assert(sampled["move"..i] and sampled["arrow"..i],"no sample for pair "..i) end
    eq(w.overBudget,nil)
    local messages,receipts=traffic(w)
    assert(messages<60,"broadcast traffic should not scale per recipient")
    eq(receipts,40,"every client including the leader reports the visible map")
    assert(l.app:status():find("Joined 39 of 39"))
    print("  Raid simulation: "..messages.." broadcasts/requests, "..receipts.." receipts, "..moves.." move samples, "..strokes.." arrow samples, 39 viewers converged")
end)

test("40 named players in four phases recover lost parts during live edits",function()
    local w=World.new(40,"RAID")
    for i=1,40 do w:add(i) end
    local l=w.clients[1]
    l:cmd("generic")
    big(l)
    local count,loss,seed,gestures={},0,251,{}
    local current
    local function random() seed=seed*16807%2147483647 return seed/2147483647 end
    w.onSend=function(m)
        local op=m.data:sub(1,1)
        count[op]=(count[op] or 0)+1
        if current and (op=="V" or m.data:match("!%d+:.")) then gestures[current]=true end
        m.arrival=m.at+.05+random()*.16
        if m.from==1 and (#w.messages%17==4 or #w.messages%31==3) then
            m.drop=2+math.floor(random()*39)
            loss=loss+1
        end
    end
    local u=l:cmd("live")
    local parts=math.ceil(#l.app.db.slots[1]/l.EC.Wire.CHUNK)
    w:advance(12,.075)
    for i=2,40 do matches(l,w.clients[i]) end
    eq(count.S,parts+2,"repair only two lost plan parts")
    w:advance(8,.075)
    assert(l.app:status():find("Joined 39 of 39"))
    for i=1,4 do
        u.phases[i]:click()
        for j=1,2 do
            local t=l.app.plan.pages[i].tokens[j]
            current="move"..i..j
            l:drag(t.x,t.y,t.x+47,t.y+37,1.65)
            current="arrow"..i..j
            u.tools.Arrow:click()
            l:drag(175,366,118+i*22,308,1.15)
            u.tools.Move:click()
        end
    end
    w:advance(2,.1)
    local sampled=0
    for _ in pairs(gestures) do sampled=sampled+1 end
    eq(sampled,16)
    for i=2,40 do matches(l,w.clients[i]) end
    eq(count.S,parts+2,"no extra snapshots during edits")
    assert(loss>=4 and count.D>10)
    eq(w.overBudget,nil)
    print("  Four phases: "..parts.." original parts, 2 replacements, "..loss..
        " dropped deliveries, "..sampled.." live gestures, 39 viewers matched after 2s")
end)

test("a small patch can span distant changes in multiple phases",function()
    local w=World.new(40,"RAID")
    local l=w:add(1)
    big(l)
    local W=l.EC.Wire
    local before=l.app.db.slots[1]
    l.app:edit(function(p)
        p.active=4
        p.pages[1].tokens[30].x=71
        p.pages[3].arrows[11].ty=283
        p.pages[4].tokens[9].y=290
    end)
    local after=l.app.db.slots[1]
    local patch=W.patch(before,after)
    assert(patch:sub(1,1)=="@" and #patch<100)
    eq(W.apply(before,patch),after)
    eq(W.apply(after,W.patch(after,before)),before)
    for _,bad in ipairs({"@","@0,1,2,x","@@1,0,0,","@1,0,0,@1,0,0,","@99,0,0,","@2,x,0,y"}) do
        assert(not W.apply(before,bad))
    end
end)

test("a missed large-plan final edit recovers with one delta and no snapshot",function()
    local w,l,g,u=start("RAID",40)
    big(l)
    w:advance(10,.08)
    matches(l,g)
    local lost,resent=0,0
    w.onSend=function(m)
        if m.data:sub(1,1)=="S" then resent=resent+1 end
        if m.data:sub(1,1)=="D" and lost==0 then lost=1 m.drop=2 end
    end
    u.phases[2]:click()
    w:advance(.4)
    eq(g.app.net.remote.plan.active,1)
    w:advance(10,.075)
    matches(l,g)
    eq(lost,1)
    eq(resent,0)
end)

test("the received count only accepts current roster members of the active session",function()
    local w,l,g=start("PARTY",4)
    local o=l.app.net.out
    assert(l.app:status():find("Joined 0 of 3"))
    w:advance(1.4)
    assert(l.app:status():find("Joined 1 of 3"))
    l:event("CHAT_MSG_ADDON",l.prefix,"R"..o.sid..":1:","PARTY","Unrelated Member")
    l:event("CHAT_MSG_ADDON",l.prefix,"R"..(o.sid-1)..":1:","PARTY",w.roster[3].full)
    l:event("CHAT_MSG_ADDON",l.prefix,"R"..o.sid..":1:","PARTY",w.roster[2].full)
    assert(l.app:status():find("Joined 1 of 3"))
    w:advance(15,.05)
    local _,receipts=traffic(w)
    eq(receipts,2,"initial presenter and viewer reports")
end)

test("stopping immediately after release retains the drop but excludes later private edits",function()
    local w,l,g,u=start()
    l.app.net.credit=.15
    l:drag(360,55,460,78,.12)
    local lastLive=l.app.db.slots[1]
    u.action:click()
    l:drag(460,78,560,180,.2)
    assert(l.app.db.slots[1]~=lastLive)
    w:advance(3.1)
    eq(g:body(),lastLive)
    assert(g.app.net.remote.ended)
    eq(l.app.net.finishing,nil)
end)

test("stopping during chat lockdown never sends paused changes",function()
    local w,l,g,u=start()
    local previous=g:body()
    w:lock(true)
    u.phases[3]:click()
    u.action:click()
    w:lock(false)
    w:advance(2)
    eq(g:body(),previous)
    assert(g.app.net.remote.ended)
end)

test("the end notice covers a lost last drop without reopening a hidden board",function()
    local w,l,g=start("PARTY")
    local missed=false
    g:cmd()
    w.onSend=function(m)
        if m.data:sub(1,1)=="S" then m.lost=true missed=true end
    end
    l:drag(360,55,478,104,.16)
    l:cmd("stop")
    w:advance(1)
    assert(missed and g.app.net.remote.ended)
    assert(not g.app.window.frame:IsShown())
    matches(l,g)
    local r=g.app.net.remote
    r.preview=nil
    r.closeUntil=nil
    g.app.net:receive("V"..r.sid..":"..r.rev..":70:M25E0T",true)
    eq(r.preview,nil)
end)

test("a last large-board delta can arrive after the stop notice",function()
    local w,l,g=start("RAID",40)
    big(l)
    w:advance(10,.08)
    matches(l,g)
    local delayed
    w.onSend=function(m)
        if m.data:sub(1,1)=="D" then m.arrival=m.at+.83 delayed=m end
    end
    l:drag(45,41,126,115,.25)
    l:cmd("stop")
    w:advance(.4)
    assert(delayed and g.app.net.remote.ended)
    assert(g:body()~=l.app.db.slots[1])
    w:advance(2.2)
    matches(l,g)
    assert(g.app.net.remote.ended and not g.app.net.remote.closeUntil)
    eq(g.app.net.requestAt,nil)
end)

test("private mode does not endlessly retry a failed stop",function()
    local w,l,g=start("RAID")
    local calls=0
    l.env.C_ChatInfo.SendAddonMessage=function() calls=calls+1 return 9 end
    l:cmd("stop")
    w:advance(60,.13)
    eq(calls,3)
    eq(l.app.net.stopPacket,nil)
    eq(l.app.net.finishing,nil)
    assert(g.app.net.remote.stale)
end)

test("a roster event just before the restriction event preserves the plan",function()
    local w,l,g=start("RAID")
    local old=g:body()
    w.restricted=true
    l.phaseSecret,g.phaseSecret=true,true
    w:notify("PARTY_LEADER_CHANGED")
    w:advance(.3)
    eq(g:body(),old)
    assert(l.app.net.locked and g.app.net.locked)
    l.phaseSecret,g.phaseSecret=false,false
    w.restricted=false
    w:advance(.6)
    matches(l,g)
    assert(l.app.net.out and not g.app.net.locked)
end)

test("unmoved icons and paths stay anchored while pooled elements can be reused",function()
    local w,l,g,u=start("RAID")
    local c=u.canvas
    local base=c.markers[1].anchors[1]
    local path=c.lines[1].line
    local oldX=path.x1
    l:drag(360,55,575,125,.36)
    eq(c.markers[1].anchors[1],base)
    eq(path.x1,oldX)
    eq(c.markers[2].ecX,575)
    l:drag(204,260,165,283,.32)
    assert(path.x1~=oldX)
    local newX=path.x1
    u.phases[2]:click()
    assert(not path:IsVisible() and not c.markers[1]:IsVisible())
    u.phases[1]:click()
    assert(path:IsVisible() and c.markers[1]:IsVisible())
    eq(path.x1,newX)
    w:advance(3)
    matches(l,g)
    eq(g.app.window.canvas.lines[1].line.x1,newX)
end)

test("a returning heartbeat restores the active phase after offline review",function()
    local w,l,g=start()
    local r=g.app.net.remote
    w.clients[1]=nil
    w:advance(27,.1)
    g.app.window.phases[4]:click()
    eq(g.app.review,4)
    g.app.net:receive("H"..r.sid..":"..r.rev..":",true)
    eq(g.app.review,nil)
    assert(not g.app.window.phases[4]:IsEnabled())
    eq(g.app.window.canvas.page,r.plan.pages[1])
end)

test("malformed messages are inert; bounded decoder stress",function()
    local w,l,g=start()
    local W=g.EC.Wire
    local net=g.app.net
    local sid=net.remote.sid
    local body=g:body()
    local seed=427
    local function rand(n) seed=(seed*16807)%2147483647 return seed%n+1 end
    for i=1,4000 do
        local raw={}
        for j=1,rand(220) do raw[j]=string.char(rand(255)-1) end
        local s=table.concat(raw)
        W.decode(s)
        W.readPreview(s,net.remote.plan.pages[1])
        W.apply(body,s)
        net:receive(s,false)
        net:receive("S"..sid..":2:1:1:"..s,true)
        net:receive("V"..sid..":1:1:"..s,true)
    end
    for _,m in ipairs({"1;1p0000xx.;1.;1.;1.;","1;1b----.;1.;1.;1.;",
        "1;1.100000000;1.;1.;1.;","1;1.;1.;1.;1.;1|Tbad|t","1;1.;1.;1.;1.;1~ff",
        "2;2m1234.;1.;1.;1.","1;1.;1.;1.;1.;1~c0~80"}) do
        assert(not W.decode(m),m)
    end
    eq(g:body(),body)
end)

dofile("tests/plans.lua")(World,test,eq)
dofile("tests/raid_setup.lua")(World,test,eq)
dofile("tests/leader_maps.lua")(World,test,eq)
dofile("tests/custom_plans.lua")(World,test,eq)
dofile("tests/custom_phase_wire.lua")(World,test,eq)
dofile("tests/merge.lua")(World,test,eq)
dofile("tests/collab.lua")(World,test,eq)
dofile("tests/boss_captions.lua")(World,test,eq)
dofile("tests/warnings.lua")(World,test,eq)
dofile("tests/wire_hyjal.lua")(World,test,eq)
dofile("tests/hyjal.lua")(test,World,eq,matches)
dofile("tests/launcher.lua")(test,World,eq,matches)
dofile("tests/pinned.lua")(test,World,eq,matches)
dofile("tests/gesture_erase.lua")(test,World,eq,matches)
dofile("tests/enemies.lua")(World,test,eq)
dofile("tests/presence.lua")(World,test,eq)
dofile("tests/viewers.lua")(World,test,eq)
dofile("tests/roles.lua")(World,test,eq)
dofile("tests/icon_wire.lua")(World,test,eq)
dofile("tests/icon_live.lua")(World,test,eq)
dofile("tests/icon_gestures.lua")(World,test,eq,matches)
dofile("tests/font.lua")(World,test,eq)
dofile("tests/spell_icons.lua")(World,test,eq)
dofile("tests/ability_hover.lua")(World,test,eq)
dofile("tests/ability_tokens.lua")(World,test,eq)
dofile("tests/ability_markers.lua")(World,test,eq)
dofile("tests/ability_gestures.lua")(World,test,eq)
dofile("tests/inline_name.lua")(World,test,eq)
dofile("tests/selection.lua")(World,test,eq)
dofile("tests/reactions.lua")(World,test,eq)
dofile("tests/pings.lua")(World,test,eq)
dofile("tests/emote_ui.lua")(World,test,eq)
dofile("tests/map_copy.lua")(World,test,eq)
dofile("tests/loot.lua")(World,test,eq)
dofile("tests/encounter_catalog.lua")(World,test,eq)
dofile("tests/picker.lua")(World,test,eq)
dofile("tests/raid_progress.lua")(World,test,eq)
dofile("tests/handoff.lua")(World,test,eq)
dofile("tests/marker_sizes.lua")(World,test,eq)
dofile("tests/board_tools.lua")(World,test,eq)
dofile("tests/effect_patterns.lua")(World,test,eq)
dofile("tests/arena_position.lua")(World,test,eq)
dofile("tests/positions.lua")(World,test,eq)
dofile("tests/chrome.lua")(World,test,eq)
dofile("tests/themes.lua")(World,test,eq)
dofile("tests/versions.lua")(World,test,eq)
dofile("tests/ready.lua")(World,test,eq)
dofile("tests/ready_ui.lua")(World,test,eq)
dofile("tests/version_ui.lua")(World,test,eq)

print(string.format("%d tests, %d failures",total,failures))
if failures>0 then error("Test failures: "..failures) end
