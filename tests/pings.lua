return function(World,test,eq)
local function live()
    local w=World.new(3,"RAID")
    local l=w:add(1,nil,{1920,1080})
    local a=w:add(2,nil,{1366,768})
    local v=w:add(3,nil,{854,480})
    w:assistant(2,true)
    w:advance(.3)
    l:cmd("live")
    w:advance(1.8)
    return w,l,a,v
end

local function tap(c,x,y,key,alt)
    c.alt=alt
    c:down(x,y,key)
    c:up(x,y)
    c.alt=false
end
local function pings(w)
    local items={}
    for _,m in ipairs(w.messages) do
        if m.data:sub(1,2)=="Pg" then items[#items+1]=m end
    end
    return items
end
local function shown(c,slot)
    local e=c.app.window and c.app.window.emotes
    local p=e and e.pings[slot or e.pingSlot]
    return p and p:IsVisible() and p
end
local function count(c)
    local e=c.app.window.emotes
    local n=0
    for _,p in ipairs(e.pings) do if p:IsVisible() then n=n+1 end end
    eq(e.pingCount,n)
    return n
end
local function spot(c,x,y,slot)
    local p=assert(shown(c,slot),"missing ping on client "..c.id)
    local left,top,width,height=c.app.window.canvas.surface:box()
    local px,py,pw,ph=p:box()
    assert(math.abs((px+pw/2-left)*720/width-x)<.01,"wrong x")
    assert(math.abs((py+ph/2-top)*400/height-y)<.01,"wrong y")
    assert(p.mouse==false and c.app.window.emotes.pingLayer.mouse==false)
    return p
end
local function inject(c,msg,from)
    c:event("CHAT_MSG_ADDON",c.prefix,msg,c.w.mode,c.w.roster[from or 1].full)
end

local function disabled(win,detail)
    local b=win.pingButton
    assert(b:IsVisible() and not b:IsEnabled() and not b.active and not win.pingArmed)
    assert(b.alpha<.6 and b.motionWhileDisabled)
    for _,image in ipairs({b.dot,b.ecGlyph}) do
        eq(image.vertex[1],image.vertex[2])
        eq(image.vertex[2],image.vertex[3])
    end
    if detail then eq(b.tipDetail,detail) end
    b:invoke("OnClick")
    assert(not win.pingArmed)
end

test("Ping stays gray in drafts and retains its toolbar position through start, pause and stop",function()
    for _,mode in ipairs({"map","generic"}) do
        local solo=World.new(1,"SOLO")
        local sw=solo:add(1):cmd(mode)
        disabled(sw,"Start live to ping the map.")
        sw.pingButton:invoke("OnEnter")
        solo:advance(.3)
        assert(sw.tip:IsVisible())
        eq(sw.tip.title:GetText(),"Ping map")
        eq(sw.tip.detail:GetText(),"Start live to ping the map.")
        sw.pingButton:invoke("OnLeave")
        eq(#solo.messages,0)
        local w=World.new(2,"PARTY")
        local l=w:add(1)
        w:add(2)
        local win=l:cmd(mode)
        local ping=win.pingButton
        local tools={win.tools.Move,win.tools.Arrow,win.tools.Erase,win.tools.Danger,ping,
            win.picks[1],win.picks[2],win.picks[3]}
        local coords={}
        for i,b in ipairs(tools) do coords[i]={b:box()} end
        local function fixed()
            for i,b in ipairs(tools) do
                assert(b:IsVisible())
                for j,value in ipairs({b:box()}) do eq(value,coords[i][j],"toolbar shifted") end
            end
        end
        disabled(win)
        l:cmd("live")
        w:advance(.5)
        fixed()
        assert(ping:IsEnabled() and ping.alpha==1 and ping.dot.vertex[1]>ping.dot.vertex[3])
        ping:click()
        assert(win.pingArmed)
        w:lock(true)
        fixed()
        disabled(win)
        w:lock(false)
        w:advance(.5)
        assert(ping:IsEnabled() and not win.pingArmed)
        ping:click()
        l:cmd("stop")
        w:advance(.4)
        fixed()
        disabled(win)
        eq(#pings(w),0)
    end
end)

test("one leader ping lands at the same position at all scales, pulses and disappears in three seconds",function()
    local w,l,a,v=live()
    local win=l.app.window
    assert(win.pingButton:IsVisible() and win.pingButton:IsEnabled())
    disabled(a.app.window,"Only the presenter can ping.")
    assert(not v.app.window.pingButton:IsVisible())
    local body,rev,history,last=l.app:storedBody(),l.app.net.out.rev,#l.app.past,l.app.net.lastSend
    win.pingButton:click()
    assert(win.pingArmed and win.pingButton.active and not win.tools.Move.active)
    tap(l,126.8,199.1)
    assert(win.pingArmed and win.pingButton.active and not win.tools.Move.active and not win.gesture)
    spot(l,127,199)
    assert(not shown(v))
    w:advance(.25)
    eq(#pings(w),1)
    eq(pings(w)[1].from,1)
    eq(l.app.net.lastSend,last)
    for _,c in ipairs({l,a,v}) do spot(c,127,199) end
    local p=shown(v)
    local size=p.wave:GetWidth()
    w:advance(.25)
    assert(p.wave:GetWidth()>size)
    eq(l.app:storedBody(),body)
    eq(l.app.net.out.rev,rev)
    eq(v:body(),body)
    eq(#l.app.past,history)
    eq(l.app.db.ping,nil)
    w:advance(2.3)
    assert(shown(v) and p.alpha<1 and p.alpha>0)
    w:advance(.32)
    assert(not shown(l) and not shown(a) and not shown(v))
    eq(#pings(w),1)
    assert(win.pingArmed and l.EC.Selection.escape(win))
    assert(not win.pingArmed and win.tools.Move.active)
end)

test("ping over a placed boss does not erase it and right click or Escape cancels the tool",function()
    local w,l,a,v=live()
    local win=l.app.window
    local page=l.app.plan.pages[1]
    local x,y=l.EC.Board.tokenPoint(page,1)
    local before=l.app:storedBody()
    win.tools.Erase:click()
    win.pingButton:click()
    tap(l,x,y,"RightButton")
    assert(not win.pingArmed and win.tools.Erase.active)
    win.pingButton:click()
    assert(l.EC.Selection.escape(win))
    assert(win.frame:IsVisible() and l.app.net.out and not win.pingArmed)
    win.pingButton:click()
    win.pingButton:click()
    assert(not win.pingArmed)
    w:advance(.2)
    eq(#pings(w),0)
    tap(l,x,y,"LeftButton",true)
    tap(l,x,y,"LeftButton",true)
    w:advance(.3)
    local p=spot(v,x,y)
    for _,c in ipairs({l,a,v}) do eq(count(c),2) end
    eq(#pings(w),1)
    eq(l.app:storedBody(),before)
    assert(win.tools.Erase.active)
    w:advance(.8)
    tap(l,712,5,"LeftButton",true)
    w:advance(.3)
    assert(spot(v,712,5)~=p and p:IsVisible())
    eq(count(v),3)
    eq(#pings(w),2)
    assert(not l.EC.Reactions.ping(l.app,-1,0))
    assert(not a.EC.Reactions.ping(a.app,50,60) and not v.EC.Reactions.ping(v.app,50,60))
end)

test("a ping cannot open a closed board or appear in private previews, other phases or copied maps",function()
    local w,l,a,v=live()
    local win=l.app.window
    v.app.window:navigate("map",5,true)
    a.app.window.frame:Hide()
    tap(l,136,105,"LeftButton",true)
    w:advance(.3)
    assert(shown(l) and not shown(v) and not shown(a) and not a.app.window.frame:IsVisible())
    local msg=pings(w)[1].data
    v.app.window:navigate("follow")
    inject(v,msg)
    assert(not shown(v))
    win.copyMap:click()
    assert(win.capturing and not win.captureView.canvas.ping)
    assert(not l.EC.Reactions.ping(l.app,13,24))
    win.captureView.done:click()
    l.app:addPhase("Center")
    w:advance(.9)
    assert(not shown(l) and not shown(v))
    tap(l,345,227,"LeftButton",true)
    w:advance(.3)
    spot(v,345,227)
    l.app:phase(1)
    w:advance(.4)
    assert(not shown(l) and not shown(v))
end)

test("pings verify the live leader, session, timestamp, phase, bounds and sequence before displaying",function()
    local w,l,a,v=live()
    local r=v.app.net.remote
    local prefix="Pg"..r.sid..":"..v.env.GetServerTime()..":2:"
    local phase=tostring(r.plan.phaseIds[1])
    local valid=prefix..phase..":14:120:50"
    inject(v,valid,2)
    inject(v,valid,3)
    for _,bad in ipairs({World.secret,valid.."x",valid..string.rep("1",64),
        valid:gsub("^Pg%d+:","Pg1:"),valid:gsub(":%d+:2:",":1:2:"),
        prefix..phase..":14:-2:0",prefix..phase..":14:721:0",prefix..phase..":14:0:401",
        prefix..phase..":14:2.5:1",prefix.."999:1:0:0"}) do inject(v,bad) end
    assert(not shown(v))
    w:advance(1.05)
    inject(v,valid)
    local p=spot(v,120,50)
    local first=p.start
    w:advance(.2)
    inject(v,valid)
    inject(v,prefix..phase..":15:25:40")
    eq(p.start,first)
    eq(count(v),2)
    assert(spot(v,25,40)~=p)
    w:advance(1.1)
    inject(v,prefix..phase..":13:25:40")
    eq(count(v),2)
    eq(p.start,first)
    w:advance(2.05)
    assert(not shown(v))
    inject(v,prefix..phase..":16:25:40")
    assert(not shown(v))
end)

test("one Ping selection places a chain and delayed clicks still expire independently",function()
    local w,l,a,v=live()
    local win,n=l.app.window,l.app.net
    local before,rev,undo=l.app:storedBody(),n.out.rev,#l.app.past
    win.tools.Danger:click()
    win.pingButton:click()
    n.after=w.now+.74
    tap(l,110,100)
    w:advance(.30)
    tap(l,310,120)
    w:advance(.30)
    tap(l,450,300)
    tap(l,500,300)
    eq(count(l),4)
    eq(count(v),0)
    assert(win.pingArmed and not win.pingHint and not win.gesture)
    tap(l,310,120,"RightButton")
    assert(not win.pingArmed and win.tools.Danger.active)
    w:advance(.5)
    local sent=pings(w)
    eq(#sent,1)
    assert(sent[1].data:find("~",1,true))
    for _,c in ipairs({l,a,v}) do
        eq(count(c),4)
        local p1=spot(c,110,100,1)
        local p2=spot(c,310,120,2)
        local p3=spot(c,450,300,3)
        spot(c,500,300,4)
        assert(p1~=p2 and p2~=p3 and p3.start-p1.start>.55)
    end
    inject(v,sent[1].data)
    eq(count(v),4)
    w:advance(2.08)
    for _,c in ipairs({l,a,v}) do
        eq(count(c),3)
        assert(not shown(c,1) and shown(c,2).alpha<shown(c,3).alpha)
    end
    w:advance(.30)
    for _,c in ipairs({l,a,v}) do eq(count(c),2) end
    w:advance(.35)
    for _,c in ipairs({l,a,v}) do eq(count(c),0) end
    eq(l.app:storedBody(),before)
    eq(n.out.rev,rev)
    eq(#l.app.past,undo)
    win.pingButton:click()
    tap(l,145,45)
    win.tools.Move:click()
    assert(not win.pingArmed and win.tools.Move.active and shown(l))
end)

test("continuous quick pings share packets and arrive in order without using edit credit",function()
    local w,l,a,v=live()
    local seen={}
    local emit=v.EC.Emotes.ping
    v.EC.Emotes.ping=function(win,x,y,age)
        seen[#seen+1]={x,y}
        return emit(win,x,y,age)
    end
    local win=l.app.window
    win.pingButton:click()
    for i=1,144 do
        tap(l,70+3*i,60+i)
        w:advance(.075)
        assert(win.pingArmed)
    end
    w:advance(1.2)
    eq(#seen,144)
    for i,p in ipairs(seen) do eq(p[1],70+3*i) eq(p[2],60+i) end
    local messages=pings(w)
    assert(#messages<24)
    for _,m in ipairs(messages) do assert(#m.data<=l.EC.Wire.PACKET) end
    eq(l.app.net.throttleCount,0)
    assert(not w.overBudget)
    w:advance(2.2)
    for _,c in ipairs({l,a,v}) do eq(count(c),0) end
end)

test("oversized bursts keep bounded recyclable graphics and use only valid packets",function()
    local w,l,a,v=live()
    local win=l.app.window
    win.pingButton:click()
    for i=1,105 do tap(l,350+i,190) end
    eq(count(l),64)
    assert(#l.app.reactions.pending<=l.EC.Wire.PING_BATCH*2)
    w:advance(1.25)
    for _,c in ipairs({l,a,v}) do eq(count(c),64) spot(c,455,190) end
    eq(#pings(w),2)
    w:advance(2.15)
    local first=win.emotes.pings[1]
    tap(l,12,310)
    eq(shown(l),first)
    eq(count(l),1)
    eq(#win.emotes.pings,64)
end)

test("invalid batches are rejected as a whole and cannot consume a valid serial",function()
    local w,l,a,v=live()
    local r,W=v.app.net.remote,l.EC.Wire
    local header="Pg"..r.sid..":"..v.env.GetServerTime()..":2:"..r.plan.phaseIds[1]..":100:"
    local data=W.packPings({{x=0,y=0,at=1},{x=720,y=400,at=1.25}},1.5)
    for _,bad in ipairs({"~","~0000",data.."!",data.."0000_",data.."__000",data.."00__0",
        data.."00!00",data.."0000W","~"..string.rep("00000",W.PING_BATCH+1)}) do
        inject(v,header..bad)
        eq(count(v),0)
    end
    inject(v,header..data,2)
    eq(count(v),0)
    inject(v,header..data)
    eq(count(v),2)
    spot(v,0,0,1)
    spot(v,720,400,2)
    local maxHeader="Pg11111111111:11111111111:99:2147483647:1111111111111:"
    assert(#maxHeader+1+5*W.PING_BATCH<=W.PACKET)
end)

test("expired or failed bursts stay local and do not block the next click or edit",function()
    local w,l,a,v=live()
    local win,n=l.app.window,l.app.net
    win.pingButton:click()
    n.after=w.now+1.7
    tap(l,90,100)
    tap(l,100,90)
    w:advance(1.8)
    eq(count(l),2)
    eq(count(v),0)
    eq(l.app.reactions.pending,nil)
    local last=n.lastSend
    w.forced="error"
    tap(l,212,290)
    tap(l,213,290)
    w:advance(.1)
    eq(count(l),4)
    eq(#pings(w),0)
    eq(l.app.reactions.pending,nil)
    eq(n.lastSend,last)
    assert(win.pingArmed)
    tap(l,510,130)
    w:advance(.2)
    eq(#pings(w),1)
    eq(count(v),1)
    spot(v,510,130)
    local rev=n.out.rev
    l:drag(220,-55,200,175,.3,win.adds)
    w:advance(.55)
    eq(n.out.rev,rev+1)
    eq(v.app.net.remote.plan.pages[1].tokens[2].kind,"a")
    eq(v:body(),l.app:storedBody())
    eq(#pings(w),1)
    assert(not win.pingArmed)
end)

test("a busy connection drops the ping before delaying an edit, with no replay after pause or stop",function()
    local w,l,a,v=live()
    local win,n=l.app.window,l.app.net
    n.credit=0
    tap(l,41,120,"LeftButton",true)
    w:advance(1.3)
    eq(#pings(w),0)
    n.credit=8
    tap(l,40,90,"LeftButton",true)
    l.app:selectBoss(3,false)
    w:advance(1.1)
    eq(#pings(w),0)
    eq(v:body(),l.app:storedBody())
    win.pingButton:click()
    w:lock(true)
    assert(not win.pingArmed and not win.pingButton:IsEnabled())
    tap(l,66,44,"LeftButton",true)
    w:lock(false)
    w:advance(1.2)
    eq(#pings(w),0)
    tap(l,255,201,"LeftButton",true)
    w:advance(.4)
    assert(shown(v))
    l:cmd("stop")
    w:advance(.3)
    assert(not shown(v) and not shown(l))
    disabled(win)
    assert(not l.EC.Reactions.ping(l.app,20,30))
    eq(#pings(w),1)
end)

test("handing over leadership clears the old ring and moves the ping control to the new leader",function()
    local w,l,a,v=live()
    tap(l,112,198,"LeftButton",true)
    w:advance(.3)
    assert(shown(v))
    w.leader=2
    w:notify("GROUP_ROSTER_UPDATE")
    w:advance(1.5)
    assert(not shown(v) and not l.app.window.pingButton:IsEnabled())
    assert(a.app.window.pingButton:IsVisible() and a.app.window.pingButton:IsEnabled())
    inject(v,pings(w)[1].data,1)
    assert(not shown(v))
    tap(a,267,210,"LeftButton",true)
    w:advance(.4)
    spot(l,267,210)
    spot(v,267,210)
end)
end
