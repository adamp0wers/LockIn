local _,EC=...
local K,UI=EC.Kit,EC.UI
local Launcher={}
EC.Launcher=Launcher

local TITLE="Lock In!"
local DEFAULT_ANGLE=215
-- This artwork fills the texture right to its edge. Match the visible
-- diameter of the neighboring gold-rimmed minimap buttons.
local ICON_SIZE,ICON=25,"UI/Minimap"
local RING_PAD=3
local RING_SIZE=ICON_SIZE+2*RING_PAD
local PANEL_W,PANEL_H=536,330

-- Only a complete live plan from the leader is an invitation.
local function invitation(app,opened)
    local v,r=app.net.remote,app.roster
    if not v or not v.plan or v.ended or v.stale or app.net.locked or app.carry
        or app.rosterPending or not r.leader or r.leader.online==false or r.isLeader then return end
    if not v.missedSeen and EC.Ready.missed(app) then
        if not opened then return "missed" end
        v.missedSeen=true
    end
    if not app.window or not app.window.frame:IsShown() then return "closed" end
end

-- The child frame runs only while visible. The button's own OnUpdate is
-- reserved for dragging. Neither ring changes the hit area or the icon.
local function animate(pulse)
    local t=((GetTime()-pulse.started)/1.6)%1
    local size=RING_SIZE+15*(1-(1-t)^2)
    pulse.rim:SetAlpha(.62+.35*math.cos(2*math.pi*t))
    pulse.wave:SetSize(size,size)
    pulse.wave:SetAlpha(.92*(1-t)^2)
end

local function makePulse(button)
    local pulse=UI.child(button,0,0,ICON_SIZE,ICON_SIZE)
    pulse:Hide()
    pulse:EnableMouse(false)
    pulse.rim=K.art(pulse,-RING_PAD,-RING_PAD,RING_SIZE,RING_SIZE,"UI/Selection","OVERLAY")
    pulse.rim:SetVertexColor(1,.87,.54)
    pulse.wave=K.art(pulse,0,0,RING_SIZE,RING_SIZE,"UI/Selection","ARTWORK")
    pulse.wave:ClearAllPoints()
    pulse.wave:SetPoint("CENTER",pulse,"CENTER",0,0)
    pulse.wave:SetVertexColor(1,.73,.36)
    pulse:SetScript("OnUpdate",animate)
    return pulse
end

-- Hover animates the artwork only. Keep the button's hit area still and
-- leave the independent live invitation running at its original cadence.
local function animateHover(f)
    local t=((GetTime()-f.started)/1.3)%1
    local swell=.5+.5*math.cos(2*math.pi*t)
    local flash=(.5+.5*math.cos(4*math.pi*t))^3
    local size=ICON_SIZE+3*swell
    f.icon:SetSize(size,size)
    f.shine:SetAlpha(.04+.46*flash)
    f.rim:SetSize(size+4,size+4)
    f.rim:SetAlpha(f:GetParent().reminder and 0 or .16+.67*swell)
end

local function makeHover(button)
    local f=UI.child(button,0,0,ICON_SIZE,ICON_SIZE)
    f:Hide()
    f:EnableMouse(false)
    f.icon=button.icon
    f.shine=K.art(f,0,0,ICON_SIZE,ICON_SIZE,ICON,"ARTWORK")
    f.shine:ClearAllPoints()
    f.shine:SetAllPoints(button.icon)
    f.shine:SetVertexColor(1,.89,.67)
    f.shine:SetBlendMode("ADD")
    f.rim=K.art(f,0,0,ICON_SIZE+4,ICON_SIZE+4,"UI/Selection","OVERLAY")
    f.rim:ClearAllPoints()
    f.rim:SetPoint("CENTER",f,"CENTER",0,0)
    f.rim:SetVertexColor(1,.87,.54)
    f:SetScript("OnUpdate",animateHover)
    return f
end

local function stopHover(button)
    button.hoverPulse:Hide()
    button.icon:SetSize(ICON_SIZE,ICON_SIZE)
    button.icon:SetAlpha(.94)
end

-- Bindings.xml and Blizzard's AddOn Compartment resolve these names globally.
BINDING_HEADER_LOCKIN=TITLE
BINDING_NAME_EC_OPEN="Toggle Lock In!"
BINDING_NAME_EC_MAP="Open encounter map"

local function command(text)
    if EC.App.db then EC.App:command(text) end
end
function LockIn_Toggle() command("") end
function LockIn_OpenMap() command("map") end
function LockIn_Compartment(_,button)
    local app=EC.App
    if button~="RightButton" and app.net and invitation(app) then
        local win=app.window
        if not win or not win.frame:IsShown() then app:show("follow")
        elseif win.inspect then win:navigate("follow") end
        Launcher.update(app,true)
        return
    end
    command(button=="RightButton" and "settings" or "")
end

local function tooltip(owner,draggable)
    local tip=GameTooltip
    if not tip or not owner or not tip.SetOwner then return end
    tip:SetOwner(owner,"ANCHOR_LEFT")
    tip:SetText(TITLE,1,.82,.51)
    if EC.App.net then
        local reason=invitation(EC.App)
        if reason then
            tip:AddLine(EC.App.roster.leader.name.." is sharing a live map.",1,.82,.42)
            if reason=="missed" then tip:AddLine("Ready check missed.",1,.67,.45) end
            tip:AddLine("Left-click to return to the live map.",1,1,1)
        else
            local state=EC.App:status()
            tip:AddLine(state,.72,.81,.89)
            tip:AddLine("Left-click to open or close.",1,1,1)
        end
    end
    tip:AddLine("Right-click for settings.",1,1,1)
    if draggable then tip:AddLine("Drag to reposition.",.75,.78,.81) end
    tip:Show()
end

local function leave(owner)
    local tip=GameTooltip
    if tip and tip.Hide and (not tip.IsOwned or tip:IsOwned(owner)) then tip:Hide() end
end
function LockIn_CompartmentEnter(_,owner) tooltip(owner,false) end
function LockIn_CompartmentLeave(_,owner) leave(owner) end

local function position(state)
    local button,map=state.button,state.map
    if not button then return end
    local angle=state.app.db.minimapAngle*math.pi/180
    local rx,ry=map:GetWidth()/2+3,map:GetHeight()/2+3
    button:ClearAllPoints()
    button:SetPoint("CENTER",map,"CENTER",math.cos(angle)*rx,math.sin(angle)*ry)
end

function Launcher.update(app,opened)
    local button=app.launcher and app.launcher.button
    local reason=invitation(app,opened)
    if not button then return end
    if not button:IsShown() then reason=nil end
    if reason==button.reminder then return end
    button.reminder=reason
    local pulse=button.pulse
    if reason and not pulse:IsShown() then
        pulse.started=GetTime()
        animate(pulse)
        pulse:Show()
    elseif not reason then pulse:Hide() end
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(button) then tooltip(button,true) end
end

local function updateButton(state)
    if not state.button then return end
    position(state)
    state.button:SetShown(state.app.db.showMinimap)
    Launcher.update(state.app)
end

local function bearing(x,y)
    if math.atan2 then return math.atan2(y,x) end
    if x==0 then return y<0 and -math.pi/2 or math.pi/2 end
    return math.atan(y/x)+(x<0 and math.pi or 0)
end

local function installButton(state,map)
    local db=state.app.db
    local button=CreateFrame("Button","LockInMinimapButton",map)
    state.map,state.button=map,button
    button:SetSize(ICON_SIZE,ICON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(map:GetFrameLevel()+8)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp","RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button.icon=K.art(button,0,0,ICON_SIZE,ICON_SIZE,ICON)
    button.icon:ClearAllPoints()
    button.icon:SetPoint("CENTER",button,"CENTER",0,0)
    button.icon:SetAlpha(.94)
    button.pulse=makePulse(button)
    button.hoverPulse=makeHover(button)

    local function track()
        -- GetCenter uses minimap units, but the cursor uses physical pixels.
        local mx,my=map:GetCenter()
        local scale=map:GetEffectiveScale()
        if not EC.Roster.readable(mx) or not EC.Roster.readable(my)
            or not mx or not my or not scale or scale<=0 then return end
        local x,y=GetCursorPosition()
        if not EC.Roster.readable(x) or not EC.Roster.readable(y) then return end
        x,y=x/scale-mx,y/scale-my
        if x*x+y*y<1 then return end
        db.minimapAngle=(bearing(x,y)*180/math.pi)%360
        position(state)
    end
    button:SetScript("OnMouseDown",function(b) b.dragged=nil end)
    button:SetScript("OnDragStart",function(b)
        b.dragged=true
        stopHover(b)
        leave(b)
        track()
        b:SetScript("OnUpdate",track)
    end)
    button:SetScript("OnDragStop",function(b)
        b:SetScript("OnUpdate",nil)
        track()
    end)
    button:SetScript("OnClick",function(b,key)
        if b.dragged then b.dragged=nil return end
        leave(b)
        LockIn_Compartment(nil,key)
    end)
    button:SetScript("OnEnter",function(b)
        if b:GetScript("OnUpdate") then return end
        b.icon:SetAlpha(1)
        local f=b.hoverPulse
        f.started=GetTime()
        animateHover(f)
        f:Show()
        tooltip(b,true)
    end)
    button:SetScript("OnLeave",function(b) stopHover(b) leave(b) end)
    button:SetScript("OnHide",function(b)
        stopHover(b)
        b:SetScript("OnUpdate",nil)
        b.dragged=nil
        leave(b)
    end)
    if map.HookScript then
        map:HookScript("OnSizeChanged",function() position(state) end)
    end
    updateButton(state)
end

local function refreshPanels(state)
    if state.panel then state.panel:OnRefresh() end
    if state.fallback then state.fallback:OnRefresh() end
end

local function resetButton(state)
    local db=state.app.db
    db.minimapAngle,db.showMinimap=DEFAULT_ANGLE,true
    updateButton(state)
end

-- This canvas also works as a self-contained settings window on clients
-- where the Blizzard category API cannot be opened.
local function makePanel(state,standalone)
    local app=state.app
    local db=app.db
    local name=standalone and "LockInOptions" or "LockInSettings"
    local panel=CreateFrame("Frame",name,UIParent)
    panel:Hide()
    panel.name=TITLE
    local body
    if standalone then
        body=K.windowContent(panel,PANEL_W,PANEL_H)
        K.fill(body,"08090b")
    else
        -- The game already frames the native settings category.
        K.fill(panel,"08090b")
        body=UI.child(panel,0,0,PANEL_W,PANEL_H)
        body:ClearAllPoints()
        body:SetPoint("TOP",panel,"TOP",0,0)
    end
    panel.headerIcon=K.art(body,22,13,34,34,ICON)
    K.font(body,66,9,375,42,TITLE,24,"f0e8d7","LEFT","title")
    local function rule(y) UI.rect(body,23,y,PANEL_W-46,1,K.color("2c2f33")) end
    rule(59)
    local rows={}
    local function toggle(key,y,label,help)
        local b=K.link(body,24,y,488,29,label,function()
            db[key]=not db[key]
            if key=="showMinimap" then updateButton(state)
            elseif key=="autoOpen" and not db.autoOpen then app.pendingOpen=nil
            elseif key=="highlight" then app:refresh() end
            refreshPanels(state)
        end,15,"d5dbe0","LEFT","bold")
        b.caption:SetWidth(406)
        b.edge=UI.rect(b,431,2,57,25,K.color("2c2f33"))
        b.fill=UI.rect(b,432,3,55,23,K.color("08090b"),"BACKGROUND",1)
        b.mode=K.font(b,431,2,57,25,"",13,"eac07e","CENTER","bold")
        K.font(body,24,y+29,PANEL_W-48,18,help,13,"aab6bf")
        rows[key]=b
    end
    toggle("showMinimap",63,"Show minimap button","A gold pulse calls you to the live map. Drag the button to move it.")
    toggle("autoOpen",113,"Open the leader's board automatically","Waits until you leave combat. Hidden boards still receive updates.")
    toggle("highlight",163,"My spot","Highlight your character and raid group on the leader's map.")
    panel.toggles=rows
    rule(216)
    K.font(body,24,224,226,31,"Window scale",15,"d5dbe0","LEFT","bold")
    local function scale(step)
        db.scale=math.max(.6,math.min(1.5,math.floor(db.scale*10+step+.5)/10))
        if app.window then app.window:zoom(0) end
        refreshPanels(state)
    end
    panel.smaller=K.tool(body,372,224,38,31,"-",function() scale(-1) end)
    panel.percent=K.font(body,410,224,64,31,"",14,"f0e8d7","CENTER")
    panel.larger=K.tool(body,474,224,38,31,"+",function() scale(1) end)
    panel.resetWindow=K.link(body,24,256,271,26,"Reset window position and scale",function()
        app:command("reset")
        refreshPanels(state)
    end,14,nil,"LEFT")
    panel.resetMinimap=K.link(body,300,256,212,26,"Reset minimap button",function()
        resetButton(state)
        refreshPanels(state)
    end,14,nil,"RIGHT")
    rule(285)
    panel.status=K.link(body,24,290,288,28,"Print status    /lockin status",function()
        app:command("status")
    end,14,nil,"LEFT")
    K.font(body,340,290,172,28,"v"..app.version,13,"8c99a5","RIGHT")

    function panel:OnRefresh()
        for key,b in pairs(rows) do
            b.mode:SetText(db[key] and "On" or "Off")
            UI.tint(b.edge,K.color(db[key] and "977a4c" or "40444a"))
            UI.tint(b.fill,K.color(db[key] and "292117" or "101114"))
            UI.textColor(b.mode,K.color(db[key] and "ffdf9e" or "aab6bf"))
        end
        self.percent:SetText(math.floor(db.scale*100+.5).."%")
        K.enabled(self.smaller,db.scale>.6)
        K.enabled(self.larger,db.scale<1.5)
    end
    function panel:OnDefault()
        db.autoOpen,db.highlight=true,true
        db.x,db.y,db.scale=0,0,1
        resetButton(state)
        if app.window then app.window:zoom(0) app:refresh() end
        refreshPanels(state)
    end
    local function fit()
        if standalone then
            local scale=math.min(1,UIParent:GetWidth()/(panel:GetWidth()+24),UIParent:GetHeight()/(panel:GetHeight()+24))
            if scale>0 and panel:GetScale()~=scale then panel:SetScale(scale) end
        else
            local w,h=panel:GetWidth(),panel:GetHeight()
            if w>0 and h>0 then body:SetScale(math.min(1,w/PANEL_W,h/PANEL_H)) end
        end
    end
    panel:SetScript("OnSizeChanged",fit)
    panel:SetScript("OnShow",function() fit() panel:OnRefresh() end)
    if standalone then
        panel:SetFrameStrata("DIALOG")
        panel:SetPoint("CENTER",UIParent,"CENTER",0,0)
        panel:SetClampedToScreen(true)
        panel:EnableMouse(true)
        panel:SetMovable(true)
        panel:RegisterForDrag("LeftButton")
        panel:SetScript("OnDragStart",function() panel:StartMoving() end)
        panel:SetScript("OnDragStop",function() panel:StopMovingOrSizing() end)
        panel.close=K.link(body,447,14,65,31,"Close",function() panel:Hide() end)
        if UISpecialFrames then table.insert(UISpecialFrames,name) end
    end
    panel:OnRefresh()
    return panel
end

function Launcher.install(app)
    local db=app.db
    db.showMinimap=db.showMinimap~=false
    local angle=db.minimapAngle
    if type(angle)~="number" or angle~=angle or angle<0 or angle>=360 then
        db.minimapAngle=DEFAULT_ANGLE
    end
    local state=app.launcher or {app=app}
    app.launcher=state
    local map=Minimap or (MinimapCluster and MinimapCluster.MinimapContainer and MinimapCluster.MinimapContainer.Minimap)
    if map and not state.button then installButton(state,map) end
    if not state.category and Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        state.panel=state.panel or makePanel(state,false)
        local ok,category=pcall(Settings.RegisterCanvasLayoutCategory,state.panel,TITLE)
        if ok and category and category.GetID and pcall(Settings.RegisterAddOnCategory,category) then
            state.category=category
        end
    end
    return state
end

local function options(state)
    if state.category and Settings and Settings.OpenToCategory then
        local ok,opened=pcall(Settings.OpenToCategory,state.category:GetID())
        if ok and opened~=false then return end
    end
    if not state.map and not state.panel then
        print("Lock In! settings require the game client. Use /lockin status for diagnostics.")
        return
    end
    state.fallback=state.fallback or makePanel(state,true)
    state.fallback:Show()
end

function Launcher.command(app,cmd,args)
    if cmd~="settings" and cmd~="options" and cmd~="minimap" then return false end
    local state=app.launcher or Launcher.install(app)
    if cmd=="minimap" then
        local value=string.lower((args or ""):match("^%s*(.-)%s*$"))
        if value=="reset" then resetButton(state)
        elseif value=="" then app.db.showMinimap=not app.db.showMinimap
        elseif value=="show" or value=="hide" then app.db.showMinimap=value=="show"
        else print("Use /lockin minimap show, hide or reset.") return true end
        updateButton(state)
        refreshPanels(state)
    else
        options(state)
    end
    return true
end
