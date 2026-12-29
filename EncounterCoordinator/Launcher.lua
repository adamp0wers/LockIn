local _,EC=...
local K,UI=EC.Kit,EC.UI
local Launcher={}
EC.Launcher=Launcher

local TITLE="Encounter Coordinator"
local DEFAULT_ANGLE=215
local ICON_SIZE,ICON_COUNT,DEFAULT_ICON=34,30,23
local PANEL_W,PANEL_H=536,494

-- Keep the default separate from an explicit saved choice.
function Launcher.iconChoice(db)
    return db.minimapIcon or DEFAULT_ICON
end

local function choiceLabel(id)
    return string.format("%02d",id)
end

local function validIcon(id)
    return type(id)=="number" and id>=1 and id<=ICON_COUNT and id%1==0
end

local function iconPath(id)
    return string.format("UI/Choice%02d",id or DEFAULT_ICON)
end

local function applyIcon(texture,id)
    if texture.ecIconID==id then return end
    texture:SetTexture(K.asset(iconPath(id)))
    texture.ecIconID=id
end

-- Bindings.xml and Blizzard's AddOn Compartment resolve these names globally.
BINDING_HEADER_ENCOUNTERCOORDINATOR=TITLE
BINDING_NAME_EC_OPEN="Toggle Encounter Coordinator"
BINDING_NAME_EC_MAP="Open encounter map"

local function command(text)
    if EC.App.db then EC.App:command(text) end
end
function EncounterCoordinator_Toggle() command("") end
function EncounterCoordinator_OpenMap() command("map") end
function EncounterCoordinator_Compartment(_,button)
    command(button=="RightButton" and "settings" or "")
end

local function tooltip(owner,draggable)
    local tip=GameTooltip
    if not tip or not owner or not tip.SetOwner then return end
    tip:SetOwner(owner,"ANCHOR_LEFT")
    tip:SetText(TITLE,1,.82,.51)
    if EC.App.net then
        local state=EC.App:status()
        tip:AddLine(state,.72,.81,.89)
    end
    tip:AddLine("Left-click to open or close.",1,1,1)
    tip:AddLine("Right-click for settings.",1,1,1)
    if draggable then tip:AddLine("Drag to reposition.",.75,.78,.81) end
    tip:Show()
end

local function leave(owner)
    local tip=GameTooltip
    if tip and tip.Hide and (not tip.IsOwned or tip:IsOwned(owner)) then tip:Hide() end
end
function EncounterCoordinator_CompartmentEnter(_,owner) tooltip(owner,false) end
function EncounterCoordinator_CompartmentLeave(_,owner) leave(owner) end

local function position(state)
    local button,map=state.button,state.map
    if not button then return end
    local angle=state.app.db.minimapAngle*math.pi/180
    local rx,ry=map:GetWidth()/2+3,map:GetHeight()/2+3
    button:ClearAllPoints()
    button:SetPoint("CENTER",map,"CENTER",math.cos(angle)*rx,math.sin(angle)*ry)
end

local function updateButton(state)
    if not state.button then return end
    applyIcon(state.button.icon,state.app.db.minimapIcon)
    position(state)
    state.button:SetShown(state.app.db.showMinimap)
end

local function bearing(x,y)
    if math.atan2 then return math.atan2(y,x) end
    if x==0 then return y<0 and -math.pi/2 or math.pi/2 end
    return math.atan(y/x)+(x<0 and math.pi or 0)
end

local function installButton(state,map)
    local db=state.app.db
    local button=CreateFrame("Button","EncounterCoordinatorMinimapButton",map)
    state.map,state.button=map,button
    button:SetSize(ICON_SIZE,ICON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(map:GetFrameLevel()+8)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp","RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button.icon=K.art(button,0,0,ICON_SIZE,ICON_SIZE,iconPath(DEFAULT_ICON))
    button.icon:SetAlpha(.94)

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
        EncounterCoordinator_Compartment(nil,key)
    end)
    button:SetScript("OnEnter",function(b)
        b.icon:SetAlpha(1)
        if not b:GetScript("OnUpdate") then tooltip(b,true) end
    end)
    button:SetScript("OnLeave",function(b) b.icon:SetAlpha(.94) leave(b) end)
    button:SetScript("OnHide",function(b)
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

-- A gallery change only swaps the art. Keep the player's drag position and
-- visibility setting, even if their minimap is currently hidden.
function Launcher.setIcon(app,id)
    if not app or not app.db or (id~=nil and not validIcon(id)) then return false end
    app.db.minimapIcon=id
    local state=app.launcher
    if state then
        if state.button then applyIcon(state.button.icon,id) end
        refreshPanels(state)
    end
    return true
end

local function resetButton(state)
    local db=state.app.db
    db.minimapAngle,db.showMinimap,db.minimapIcon=DEFAULT_ANGLE,true,nil
    updateButton(state)
end

local function styleChoice(b)
    b.icon:SetAlpha((b.active or b.hot) and 1 or .91)
    b.ring:SetShown(b.active or b.hot==true)
    b.ring:SetAlpha(b.active and 1 or .6)
    b.checkBase:SetShown(b.active)
    b.check:SetShown(b.active)
end

local function buildChoices(panel,body,app)
    K.font(body,24,114,108,24,"Minimap icon",15,"d5dbe0","LEFT","bold")
    panel.iconValue=K.font(body,134,114,126,24,"",14,"f3cc82","LEFT","bold")
    panel.iconChoices={}
    for i=1,ICON_COUNT do
        local x,y=28+(i-1)%10*49,141+math.floor((i-1)/10)*42
        local b=UI.child(body,x,y,40,40,"Button")
        b.ecName=string.format("Minimap icon %02d",i)
        b.icon=K.art(b,3,3,ICON_SIZE,ICON_SIZE,iconPath(i))
        b.ring=K.art(b,0,0,40,40,"UI/Selection","OVERLAY")
        b.checkBase=K.art(b,22,22,18,18,"UI/UnitDot","OVERLAY",1)
        b.checkBase:SetVertexColor(.04,.03,.02)
        b.check=K.art(b,24,24,14,14,"UI/Ready","OVERLAY",2)
        b.check:SetVertexColor(1,.83,.5)
        b:SetScript("OnEnter",function(s)
            s.hot=true
            styleChoice(s)
            panel.iconValue:SetText(choiceLabel(i))
        end)
        b:SetScript("OnLeave",function(s)
            s.hot=nil
            styleChoice(s)
            panel.iconValue:SetText(choiceLabel(Launcher.iconChoice(app.db)))
        end)
        b:SetScript("OnClick",function() Launcher.setIcon(app,i) end)
        panel.iconChoices[i]=b
    end
end

-- This canvas also works as a self-contained settings window on clients
-- where the Blizzard category API cannot be opened.
local function makePanel(state,standalone)
    local app=state.app
    local db=app.db
    local name=standalone and "EncounterCoordinatorOptions" or "EncounterCoordinatorSettings"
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
    panel.headerIcon=K.art(body,22,13,ICON_SIZE,ICON_SIZE,iconPath(DEFAULT_ICON))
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
    toggle("showMinimap",63,"Show minimap button","Left-click to toggle the window. Right-click for settings.")
    buildChoices(panel,body,app)
    panel.resetIcon=K.link(body,291,112,221,28,"Reset minimap button",function()
        resetButton(state)
        refreshPanels(state)
    end,14,nil,"RIGHT")
    rule(272)
    toggle("autoOpen",278,"Open the leader's board automatically","Waits until you leave combat. Hidden boards still receive updates.")
    toggle("highlight",328,"My spot","Highlight your character and raid group on the leader's map.")
    panel.toggles=rows
    rule(381)
    K.font(body,24,389,226,31,"Window scale",15,"d5dbe0","LEFT","bold")
    local function scale(step)
        db.scale=math.max(.6,math.min(1.5,math.floor(db.scale*10+step+.5)/10))
        if app.window then app.window:zoom(0) end
        refreshPanels(state)
    end
    panel.smaller=K.tool(body,372,389,38,31,"-",function() scale(-1) end)
    panel.percent=K.font(body,410,389,64,31,"",14,"f0e8d7","CENTER")
    panel.larger=K.tool(body,474,389,38,31,"+",function() scale(1) end)
    panel.resetWindow=K.link(body,24,420,271,26,"Reset window position and scale",function()
        app:command("reset")
        refreshPanels(state)
    end,14,nil,"LEFT")
    rule(449)
    panel.status=K.link(body,24,454,288,28,"Print status in chat    /ecoord status",function()
        app:command("status")
    end,14,nil,"LEFT")
    K.font(body,340,454,172,28,"v"..app.version,13,"8c99a5","RIGHT")

    function panel:OnRefresh()
        local id=Launcher.iconChoice(db)
        applyIcon(self.headerIcon,id)
        self.iconValue:SetText(choiceLabel(id))
        for i,b in ipairs(self.iconChoices) do
            b.active=i==id
            styleChoice(b)
        end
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
    panel:SetScript("OnHide",function()
        for _,b in ipairs(panel.iconChoices) do b.hot=nil end
    end)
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
    if not validIcon(db.minimapIcon) then db.minimapIcon=nil end
    db.showMinimap=db.showMinimap~=false
    local angle=db.minimapAngle
    if type(angle)~="number" or angle~=angle or angle<0 or angle>=360 then
        db.minimapAngle=DEFAULT_ANGLE
    end
    local state=app.launcher or {app=app}
    app.launcher=state
    local map=Minimap or (MinimapCluster and MinimapCluster.MinimapContainer and MinimapCluster.MinimapContainer.Minimap)
    if map and not state.button then installButton(state,map)
    elseif state.button then applyIcon(state.button.icon,db.minimapIcon) end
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
        print("Encounter Coordinator settings require the game client. Use /ecoord status for diagnostics.")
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
        else print("Use /ecoord minimap show, hide or reset.") return true end
        updateButton(state)
        refreshPanels(state)
    else
        options(state)
    end
    return true
end
