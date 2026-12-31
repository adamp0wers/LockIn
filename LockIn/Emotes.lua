-- Reactions belong to a presentation, never to a saved board or its undo history.
local _,EC=...
local UI,K=EC.UI,EC.Kit
local E={}
EC.Emotes=E

local LIFE,SIZE,LANES=3.1,40,20
local PING_LIFE,PING_LIMIT=3,64
local icons={}
for i=1,10 do icons[i]=K.asset(string.format("UI/Emote%02d",i)) end

local function dismiss(win,e)
    if win.tipOwner and win.tipOwner.emoteButton then win:hideTip() end
    e.palette:Hide()
    e.leaveAt=nil
    for _,b in ipairs(e.choices) do b.ring:Hide() end
    e.button.ring:SetShown(e.button:IsMouseOver())
end

local function cooldown(win,e)
    local left=EC.Reactions.remaining(win.app)
    local cooling=left>0
    if cooling~=e.cooling then
        e.cooling=cooling
        e.button.icon:SetAlpha(cooling and .42 or 1)
        e.progress:SetShown(cooling)
        for _,b in ipairs(e.choices) do
            b:SetEnabled(not cooling)
            b.icon:SetAlpha(cooling and .42 or 1)
        end
    end
    if cooling then e.progress:SetWidth(math.max(1,26*math.min(1,left))) end
end

local function create(win)
    -- Use the editor's units for button sizes and the shared tooltip. Anchor
    -- to the scaled canvas so the controls follow the map in every layout.
    local map=win.canvas.root
    local w,h=map:GetWidth()*map:GetScale(),map:GetHeight()*map:GetScale()
    local layer=UI.child(win.editor,0,0,w,h)
    K.place(layer,map,0,0)
    layer:SetFrameLevel(win.canvas.surface:GetFrameLevel()+6)
    layer:EnableMouse(false)
    local e={layer=layer,choices={},floats={},nextSlot=1,active=0,pings={},pingSlot=0,pingCount=0}
    win.emotes=e

    local bx,by=w-54,h-54
    local trayWidth=10*38+12
    local tray=UI.child(layer,bx-trayWidth-7,by-5,trayWidth,50)
    e.palette=tray
    tray:EnableMouse(true)
    K.fill(tray,"706149")
    UI.rect(tray,1,1,trayWidth-2,48,K.color("090b0ffb"),"BACKGROUND",1)
    tray:Hide()

    local function enter(b)
        e.leaveAt=nil
        if b==tray then return end
        b.ring:Show()
        win:hideTip()
        win.tipOwner,win.tipDue=b,GetTime()+.16
    end
    local function leave(b)
        if b~=tray and (b~=e.button or not tray:IsShown()) then b.ring:Hide() end
        if win.tipOwner==b then win:hideTip() end
        if tray:IsShown() then e.leaveAt=GetTime()+.45 end
    end
    tray:SetScript("OnEnter",enter)
    tray:SetScript("OnLeave",leave)

    local function button(parent,x,y,size,index,name)
        local b=UI.child(parent,x,y,size,size,"Button")
        b.emoteButton,b.ecName=true,name
        b.ring=K.art(b,0,0,size,size,"UI/Selection","BORDER")
        b.ring:SetVertexColor(1,.84,.55)
        b.ring:Hide()
        b.icon=b:CreateTexture(nil,"ARTWORK")
        b.icon:SetSize(28,28)
        b.icon:SetPoint("CENTER",b,"CENTER",0,0)
        b.icon:SetTexture(icons[index])
        if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
        b:SetScript("OnEnter",enter)
        b:SetScript("OnLeave",leave)
        return b
    end
    e.button=button(layer,bx,by,40,4,"Reactions")
    e.button.tipDetail="Send one reaction per second."
    e.button.base=K.art(e.button,0,0,40,40,"UI/UnitDot","BACKGROUND")
    e.button.base:SetVertexColor(.09,.10,.12)
    e.progress=UI.rect(e.button,7,41,26,2,K.color("edc47e"),"OVERLAY")
    e.button:SetScript("OnClick",function()
        if not EC.Reactions.canSend(win.app) then E.refresh(win) return end
        if tray:IsShown() then dismiss(win,e) return end
        win:menuHide()
        cooldown(win,e)
        e.button.ring:Show()
        tray:Show()
    end)
    for i,name in ipairs(EC.Reactions.names) do
        local index=i
        local b=button(tray,7+(i-1)*38,7,36,index,name)
        e.choices[i]=b
        b:SetScript("OnClick",function()
            if not EC.Reactions.canSend(win.app) then E.refresh(win) return end
            if not tray:IsShown() or EC.Reactions.remaining(win.app)>0 then return end
            if EC.Reactions.send(win.app,index) then dismiss(win,e) end
            cooldown(win,e)
        end)
    end
    return e
end

function E.close(win)
    local e=win.emotes
    if not e or not e.layer:IsShown() then return end
    dismiss(win,e)
    e.button.ring:Hide()
    e.layer:Hide()
    for _,p in ipairs(e.pings) do p.start=nil p:Hide() end
    e.pingSlot,e.pingCount=0,0
    local v=win.app.reactions
    if v and v.pending and not v.pending.index then v.pending=nil end
    for _,f in ipairs(e.floats) do f.start=nil f:Hide() end
    e.active,e.nextSlot,e.session=0,1,nil
end

function E.refresh(win)
    local audience=EC.Reactions.canSend(win.app)
    if not audience and not EC.Reactions.available(win.app) then E.close(win) return end
    local e=win.emotes or create(win)
    local session=win.app.net.out or win.app.net.remote
    local plan=session.plan or win.app.plan
    local phase=plan.phaseIds and plan.phaseIds[plan.active] or win.mapPhase
    if e.session and (e.session~=session or e.mode~=win.mode or e.boss~=win.boss
        or e.small~=win.small or e.phase~=phase) then E.close(win) end
    e.session,e.mode,e.boss,e.small,e.phase=session,win.mode,win.boss,win.small,phase
    e.layer:Show()
    -- The presenter still receives animations on this layer. Only audience
    -- members have the launcher, including assistants who can edit the map.
    if audience then
        e.button:Show()
        cooldown(win,e)
    elseif e.button:IsShown() or e.palette:IsShown() then
        dismiss(win,e)
        e.button:Hide()
        e.progress:Hide()
        e.cooling=nil
    end
    return e
end

-- Texture regions cannot take clicks. Two passes across the lower edge cap
-- the pool at one full raid even if everybody keeps reacting every second.
local function position(e,f,t)
    local x=f.x+f.sway*math.sin(4.2*t)
    local y=f.y-f.rise*t*(1.4-.4*t)
    K.place(f,e.layer,x,y)
    f:SetAlpha(math.min(1,.2+12*t,(1-t)*3.5))
end

function E.float(win,index,memberName)
    if not icons[index] then return end
    local e=E.refresh(win)
    if not e then return end
    local i=e.nextSlot
    e.nextSlot=i%(LANES*2)+1
    local f=e.floats[i]
    if not f then
        f=e.layer:CreateTexture(nil,"ARTWORK")
        f:SetSize(SIZE,SIZE)
        e.floats[i]=f
    end
    if not f.start then e.active=e.active+1 end
    f.start=GetTime()
    f:SetTexture(icons[index])
    -- Stagger a full-raid burst into two rows. Adjacent lanes drift together
    -- so icons launched in the same frame stay visually distinct as they rise.
    local lane=(i*7+6)%LANES+(i>LANES and .45 or 0)
    f.x=32+lane*(e.layer:GetWidth()-145)/(LANES-1)
    f.y=e.layer:GetHeight()-SIZE-4-(e.active>LANES and i>LANES and SIZE+2 or 0)
    f.rise=193+18*math.sin(lane*.45)
    f.sway=17*math.cos(lane*.42)
    position(e,f,0)
    f:Show()
end

-- A click gets its own pulse and fade clock. Reuse expired slots in order
-- and bound the frame pool even when the presenter keeps clicking.
local function pulse(p,now)
    local elapsed=now-p.start
    local t=elapsed%1
    local size=30+60*(1-(1-t)^2)
    p.wave:SetSize(size,size)
    p.wave:SetAlpha((1-t)^1.3)
    p:SetAlpha(math.min(1,(PING_LIFE-elapsed)*2))
end

function E.ping(win,x,y,age)
    local e=E.refresh(win)
    if not e then return end
    local w,h=e.layer:GetWidth(),e.layer:GetHeight()
    if not e.pingLayer then
        local layer=UI.child(e.layer,0,0,w,h)
        layer:EnableMouse(false)
        if layer.SetClipsChildren then layer:SetClipsChildren(true) end
        e.pingLayer=layer
    end
    e.pingSlot=e.pingSlot%PING_LIMIT+1
    local p=e.pings[e.pingSlot]
    if not p then
        p=UI.child(e.pingLayer,0,0,1,1)
        p:EnableMouse(false)
        local function art(key,size,r,g,b,sub)
            local t=p:CreateTexture(nil,"ARTWORK",nil,sub)
            t:SetTexture(K.asset("UI/"..key))
            t:SetSize(size,size)
            t:SetPoint("CENTER",p,"CENTER",0,0)
            t:SetVertexColor(r,g,b)
            return t
        end
        p.wave=art("Selection",30,1,.87,.32,0)
        art("Selection",33,.16,.08,.02,1)
        art("Selection",29,1,.95,.58,2)
        art("UnitDot",16,.16,.08,.02,3)
        art("UnitDot",13,1,.94,.57,4)
        e.pings[e.pingSlot]=p
    end
    if not p.start then e.pingCount=e.pingCount+1 end
    local now=GetTime()
    p.start=now-(age or 0)
    K.place(p,e.pingLayer,x*w/EC.Board.W-.5,y*h/EC.Board.H-.5)
    pulse(p,now)
    p:Show()
end

function E.tick(win,now)
    local e=win.emotes
    -- The first snapshot can finish between layouts. Avoid querying live
    -- group permissions at animation speed while waiting for that change.
    if now>=(win.emoteCheckAt or 0) then
        win.emoteCheckAt=now+.1
        if win.app.net.out or win.app.net.remote then e=E.refresh(win)
        elseif e then E.close(win) end
    end
    if not e or not e.layer:IsShown() then return end
    if e.palette:IsShown() and (win.gesture or win.activeInput or
        e.leaveAt and now>=e.leaveAt and not e.palette:IsMouseOver() and not e.button:IsMouseOver()) then
        dismiss(win,e)
    end
    if e.cooling then cooldown(win,e) end
    if e.pingCount>0 then
        for _,p in ipairs(e.pings) do
            if p.start then
                if now-p.start>=PING_LIFE then
                    p.start=nil
                    p:Hide()
                    e.pingCount=e.pingCount-1
                else pulse(p,now) end
            end
        end
        if e.pingCount==0 then e.pingSlot=0 end
    end
    if e.active==0 then return end
    for _,f in ipairs(e.floats) do
        if f.start then
            local t=(now-f.start)/LIFE
            if t>=1 then
                f:Hide()
                f.start=nil
                e.active=e.active-1
            else position(e,f,t) end
        end
    end
end
