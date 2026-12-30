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
local function shown(c)
    local e=c.app.window and c.app.window.emotes
    return e and e.ping and e.ping:IsVisible() and e.ping
end
local function spot(c,x,y)
    local p=assert(shown(c),"missing ping on client "..c.id)
    local left,top,width,height=c.app.window.canvas.surface:box()
    local px,py,pw,ph=p.pin:box()
    assert(math.abs((px+pw/2-left)*720/width-x)<.01,"wrong x")
    assert(math.abs((py+ph/2-top)*400/height-y)<.01,"wrong y")
    assert(p.mouse==false and p.pin.mouse==false)
    return p
end
local function inject(c,msg,from)
    c:event("CHAT_MSG_ADDON",c.prefix,msg,c.w.mode,c.w.roster[from or 1].full)
end

test("one leader ping lands at the same position at all scales, pulses and disappears in three seconds",function()
    local w,l,a,v=live()
    local win=l.app.window
    assert(win.pingButton:IsVisible() and win.pingButton:IsEnabled())
    assert(not a.app.window.pingButton:IsVisible() and not v.app.window.pingButton:IsVisible())
    local body,rev,history,last=l.app:storedBody(),l.app.net.out.rev,#l.app.past,l.app.net.lastSend
    win.pingButton:click()
    assert(win.pingArmed and win.pingButton.active and not win.tools.Move.active)
    tap(l,126.8,199.1)
    assert(not win.pingArmed and win.tools.Move.active and not win.gesture)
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
    eq(#pings(w),1)
    eq(l.app:storedBody(),before)
    assert(win.tools.Erase.active)
    w:advance(.8)
    tap(l,712,5,"LeftButton",true)
    w:advance(.3)
    eq(spot(v,712,5),p)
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
    w:advance(1.1)
    inject(v,prefix..phase..":13:25:40")
    eq(p.start,first)
    w:advance(1.9)
    assert(not shown(v))
    inject(v,prefix..phase..":16:25:40")
    assert(not shown(v))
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
    assert(not shown(v) and not shown(l) and not win.pingButton:IsVisible())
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
    assert(not shown(v) and not l.app.window.pingButton:IsVisible() and a.app.window.pingButton:IsVisible())
    inject(v,pings(w)[1].data,1)
    assert(not shown(v))
    tap(a,267,210,"LeftButton",true)
    w:advance(.4)
    spot(l,267,210)
    spot(v,267,210)
end)
end
