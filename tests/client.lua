-- Offline WoW API fixture. Every player has a separate addon environment,
-- SavedVariables, event driver, UI tree, clock view and chat allowance.
local World={}
World.__index=World
local Client={}
Client.__index=Client
local Widget={}
Widget.__index=Widget

local function widget(owner,kind,parent,name,layer,sub)
    local w=setmetatable({
        owner=owner, kind=kind, parent=parent, name=name, shown=true, enabled=true,
        alpha=1, scale=1, width=0, height=0, anchors={}, scripts={}, registered={},
        level=parent and parent.level+1 or 1, layer=layer, sub=sub or 0, order=#owner.widgets+1,
    },Widget)
    owner.widgets[w.order]=w
    if name then owner.env[name]=w end
    return w
end

function Widget:CreateTexture(name,layer,_,sub) return widget(self.owner,"Texture",self,name,layer,sub) end
function Widget:CreateLine(name,layer,_,sub) return widget(self.owner,"Line",self,name,layer,sub) end
function Widget:CreateFontString(name,layer,template)
    local f=widget(self.owner,"FontString",self,name,layer or "ARTWORK")
    f.template=template
    return f
end
function Widget:SetColorTexture(r,g,b,a) self.texture=nil self.color={r,g,b,a} end
function Widget:SetVertexColor(r,g,b,a) self.vertex={r,g,b,a} end
function Widget:SetBlendMode(mode) self.blend=mode end
function Widget:SetRotation(radians) self.rotation=radians end
function Widget:SetDrawLayer(layer,sub) self.layer=layer self.sub=sub or 0 end
function Widget:SetTextColor(r,g,b,a) self.color={r,g,b,a} end
function Widget:SetText(s)
    self.text=tostring(s or "")
    if self.kind=="EditBox" then
        self.cursor=#self.text
        self:invoke("OnTextChanged",false)
    end
end
function Widget:GetText() return self.text or "" end
function Widget:SetFormattedText(fmt,...) self:SetText(string.format(fmt,...)) end
function Widget:SetShadowColor(r,g,b,a) self.shadow={r,g,b,a} end
function Widget:SetShadowOffset(x,y) self.shadowX,self.shadowY=x,y end
function Widget:GetUnboundedStringWidth()
    local s=self:GetText():gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
    if self.owner.measure then return self.owner.measure(self,s) end
    local width=0
    for line in s:gmatch("[^\n]+") do width=math.max(width,#line:gsub("[\128-\191]","")) end
    return width*(self.fontSize or 12)*.56
end
function Widget:GetStringWidth()
    local w=self:GetUnboundedStringWidth()
    return self.width>0 and math.min(w,self.width) or w
end
function Widget:GetStringHeight()
    local _,breaks=self:GetText():gsub("\n","")
    local lines=breaks+1
    if self.wrap and self.width>0 then lines=math.max(lines,math.ceil(self:GetUnboundedStringWidth()/self.width)) end
    return lines*(self.fontSize or 12)*1.2+(lines-1)*(self.spacing or 0)
end
function Widget:SetFont(path,size,flags) self.font,self.fontSize,self.flags=path,size,flags return true end
function Widget:GetFont() return self.font or "Test",self.fontSize or 12,self.flags or "" end
function Widget:SetFontObject(obj) self.template=obj end
function Widget:SetJustifyH(h) self.align=h end
function Widget:SetJustifyV(v) self.valign=v end
function Widget:SetWordWrap(v) self.wrap=v end
function Widget:SetNonSpaceWrap(v) self.nonSpaceWrap=v end
function Widget:SetMaxLines(n) self.maxLines=n end
function Widget:SetScrollChild(child)
    assert(self.kind=="ScrollFrame" and child.parent==self)
    self.scrollChild=child
end
function Widget:GetVerticalScrollRange() return math.max(0,self.scrollChild:GetHeight()-self:GetHeight()) end
function Widget:SetVerticalScroll(value)
    assert(value>=0 and value<=self:GetVerticalScrollRange())
    self.scrollY=value
end
function Widget:GetVerticalScroll() return self.scrollY or 0 end
function Widget:SetSpacing(n) self.spacing=n end
function Widget:SetTextInsets(l,r,t,b) self.insets={l,r,t,b} end
function Widget:SetAutoFocus(v) self.autoFocus=v end
function Widget:SetMultiLine(v) self.multiline=v end
function Widget:SetMaxLetters(n) self.maxLetters=n end
function Widget:SetMaxBytes(n) self.maxBytes=n end
function Widget:SetCursorPosition(p) self.cursor=p end
function Widget:GetCursorPosition() return self.cursor or 0 end
function Widget:HighlightText(start,finish)
    self.selection={start or 0,finish or -1}
    self.selectionVersion=(self.selectionVersion or 0)+1
end
function Widget:HasFocus() return self.owner.focus==self end
function Widget:SetFocus()
    if self:HasFocus() then return end
    if self.owner.focus then self.owner.focus:ClearFocus() end
    self.owner.focus=self
    self:invoke("OnEditFocusGained")
end
function Widget:ClearFocus()
    if not self:HasFocus() then return end
    self.owner.focus=nil
    self:invoke("OnEditFocusLost")
end
function Widget:SetStartPoint(_,parent,x,y) assert(parent==self.parent) self.x1,self.y1=x,-y end
function Widget:SetEndPoint(_,parent,x,y) assert(parent==self.parent) self.x2,self.y2=x,-y end
function Widget:SetThickness(t) self.thickness=t end
function Widget:SetTexture(s) self.color=nil self.texture=s return true end
function Widget:SetAtlas(s) self.color=nil self.texture=s end
function Widget:SetTexCoord(...) self.uv={...} end
function Widget:SetAlpha(a) self.alpha=a end
function Widget:SetWidth(w) self.width=w end
function Widget:SetHeight(h) self.height=h end
function Widget:SetSize(w,h) self.width,self.height=w,h end
function Widget:GetWidth() return self.width end
function Widget:GetHeight() return self.height end
function Widget:SetPoint(anchor,p,point,x,y)
    if type(p)=="number" then x,y,p,point=p,point,self.parent,anchor end
    if type(point)=="number" then x,y,point=point,x,anchor end
    p=p or self.parent
    point=point or anchor
    assert(p and anchor and point)
    for i,prior in ipairs(self.anchors) do
        if prior[1]==anchor then self.anchors[i]={anchor,p,point,x or 0,y or 0} return end
    end
    self.anchors[#self.anchors+1]={anchor,p,point,x or 0,y or 0}
end
function Widget:SetAllPoints(p)
    self:SetPoint("TOPLEFT",p,"TOPLEFT",0,0)
    self:SetPoint("BOTTOMRIGHT",p,"BOTTOMRIGHT",0,0)
end
function Widget:ClearAllPoints() self.anchors={} end
function Widget:GetParent() return self.parent end
function Widget:GetName() return self.name end
function Widget:SetFrameLevel(n) self.level=n end
function Widget:GetFrameLevel() return self.level end
function Widget:SetFrameStrata() end
function Widget:EnableMouse(v) self.mouse=v end
function Widget:EnableMouseWheel(v) self.wheel=v end
function Widget:IsMouseOver() return self.owner.over==self end
function Widget:EnableKeyboard(v) self.keyboard=v end
function Widget:SetPropagateKeyboardInput(v) self.propagate=v end
function Widget:SetMovable() end
function Widget:SetClampedToScreen() end
function Widget:RegisterForDrag() end
function Widget:StartMoving() end
function Widget:StopMovingOrSizing() end
function Widget:SetScale(v) self.scale=v end
function Widget:GetScale() return self.scale end
function Widget:GetEffectiveScale() return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
function Widget:SetEnabled(v) self.enabled=v end
function Widget:SetMotionScriptsWhileDisabled(v) self.motionWhileDisabled=v end
function Widget:Enable() self:SetEnabled(true) end
function Widget:Disable() self:SetEnabled(false) end
function Widget:IsEnabled() return self.enabled end
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Widget:Show()
    if not self.shown then self.shown=true self:invoke("OnShow") end
end
function Widget:Hide()
    if self.shown then
        self.shown=false
        if self.owner.focus and not self.owner.focus:IsVisible() then self.owner.focus:ClearFocus() end
        self:invoke("OnHide")
    end
end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:SetScript(name,fn)
    self.scripts[name]=fn
    if name=="OnUpdate" then self.owner.drivers[#self.owner.drivers+1]=self end
end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:RegisterForClicks(...) self.clicks={...} end
function Widget:RegisterEvent(s) self.registered[s]=true self.owner.driver=self end
function Widget:invoke(name,...)
    if self.scripts[name] then return self.scripts[name](self,...) end
end
function Widget:click(key)
    assert(self:IsVisible() and self:IsEnabled(),"Click on unavailable button: "..tostring(self.caption and self.caption.text))
    self:invoke("OnClick",key or "LeftButton")
end

local function origin(anchor,w,h)
    return (anchor:find("LEFT") and 0 or anchor:find("RIGHT") and w or w/2),
           (anchor:find("TOP") and 0 or anchor:find("BOTTOM") and h or h/2)
end
function Widget:box()
    local scale=self:GetEffectiveScale()
    local w,h=self.width*scale,self.height*scale
    local pt=self.anchors[1]
    if not pt then return 0,0,w,h end
    local left,top,pw,ph=pt[2]:box()
    local ax,ay=origin(pt[1],w,h)
    local bx,by=origin(pt[3],pw,ph)
    local x,y=left+bx-ax+pt[4]*scale,top+by-ay-pt[5]*scale
    local second=self.anchors[2]
    if second then
        w=left+pw+second[4]*scale-x
        h=top+ph-second[5]*scale-y
    end
    return x,y,w,h
end
function Widget:GetLeft() local x=self:box() return x/self:GetEffectiveScale() end
function Widget:GetTop() local _,y=self:box() return (self.owner.screenH-y)/self:GetEffectiveScale() end
function Widget:GetCenter()
    local x,y,w,h=self:box()
    return (x+w/2)/self:GetEffectiveScale(),(self.owner.screenH-y-h/2)/self:GetEffectiveScale()
end

local function readToc()
    local files={}
    local root=(EC_ROOT or "LockIn").."/"
    for name in io.lines(root.."LockIn.toc") do
        local file=name:match("^([%w_]+%.lua)%s*$")
        if file then files[#files+1]=root..file end
    end
    assert(#files>0)
    return files
end
local files=readToc()
local firstNames={"Arden","Arden","Kael","Elia","Rowan","Fen","Reya","Kara","Hale","Borin"}
local surnames={"Ash","Vale","Ironbloom","Reed","Keen","Frost","Gray","Holt","Fern","Reef"}
local secret={}

function World.new(n,mode)
    local w=setmetatable({
        mode=mode or "PARTY", roster={}, clients={}, leader=1, now=0, messages={},
        pending={}, latency=0, restricted=false, combat=false, realmFlag=true, errors=0,
    },World)
    for i=1,n do
        local row=(i-1)%10+1
        local first=firstNames[row]
        local last=surnames[row]..({"","wood","vale","fall"})[math.ceil(i/10)]
        w.roster[i]={first=first,last=last,full=first.." "..last,group=math.ceil(i/5),class=(i-1)%9+1}
    end
    return w
end

function World:add(id,db,screen,legacy)
    local c=setmetatable({
        w=self,id=id,drivers={},widgets={},budget=10,budgetAt=self.now,log={},
        screenW=screen and screen[1] or 1366,screenH=screen and screen[2] or 768,
        phaseSecret=false,env={},EC={},measure=self.measure,
    },Client)
    self.clients[id]=c
    local e=c.env
    for k,v in pairs(_G) do
        if type(v)=="function" or k=="table" or k=="math" or k=="string" then e[k]=v end
    end
    e._G=e
    e.LockInDB=db
    if legacy then
        e.EncounterCoordinatorDB=legacy.db
        if legacy.enabled then e.EncounterCoordinator_Toggle=function() end end
    end
    e.STANDARD_TEXT_FONT="Test"
    e.MORPHEUS_FONT="Fonts\\MORPHEUS.TTF"
    e.DAMAGE_TEXT_FONT="Fonts\\FRIZQT__.TTF"
    e.GameFontHighlight="GameFontHighlight"
    e.ChatFontNormal="ChatFontNormal"
    e.GameFontNormal="GameFontNormal"
    e.IsShiftKeyDown=function() return c.shift or false end
    e.IsControlKeyDown=function() return c.ctrl or false end
    e.IsAltKeyDown=function() return c.alt or false end
    e.UISpecialFrames,e.SlashCmdList={},{}
    e.UIParent=widget(c,"Frame",nil,"UIParent")
    e.UIParent:SetSize(c.screenW,c.screenH)
    e.SlashCmdList={}
    e.UNKNOWNOBJECT="Unknown"
    e.RAID_CLASS_COLORS={WARRIOR={r=.78,g=.61,b=.43},PALADIN={r=.96,g=.55,b=.73},
          HUNTER={r=.67,g=.83,b=.45},ROGUE={r=1,g=.96,b=.41},PRIEST={r=1,g=1,b=1}}
    e.LE_PARTY_CATEGORY_HOME,e.LE_PARTY_CATEGORY_INSTANCE=1,2
    e.Enum={ RegisterAddonMessagePrefixResult={Success=0,DuplicatePrefix=1},
        SendAddonMessageResult={ Success=0,AddonMessageThrottle=3,ChannelThrottle=8,AddOnMessageLockdown=11 },
        AddOnRestrictionType={Chat=5,Encounter=1},AddOnRestrictionState={Inactive=0,Activating=1,Active=2} }
    e.CreateFrame=function(kind,name,parent) return widget(c,kind,parent,name) end
    e.GetCurrentKeyBoardFocus=function() return c.focus end
    e.SetRaidTargetIconTexture=function(t,i) t.texture="Mark"..i end
    e.C_Texture={GetAtlasInfo=function() return true end}
    e.print=function(s) c.log[#c.log+1]=s end
    e.GetTime=function() return self.now end
    e.GetServerTime=function() return 1798500000+math.floor(self.now) end
    e.GetBuildInfo=function() return "1.60.1","71619","",16001 end
    e.GetCursorPosition=function() return c.x or 0,c.y or 0 end
    e.IsMouseButtonDown=function(key) return c.button==key end
    e.InCombatLockdown=function() return self.combat end
    e.issecretvalue=function(v) return v==secret end
    e.IsInGroup=function(cat)
        return self.mode~="SOLO" and (not cat or cat==(self.mode=="INSTANCE_CHAT" and 2 or 1))
    end
    e.IsInRaid=function() return self.mode=="RAID" or self.instanceRaid end
    e.GetNumGroupMembers=function() return self.mode=="SOLO" and 0 or #self.roster end
    local function unitNumber(unit)
        if unit=="player" then return c.id end
        local party=unit:match("^party(%d+)$")
        if party then return tonumber(party)>=id and tonumber(party)+1 or tonumber(party) end
        return tonumber(unit:match("^raid(%d+)$"))
    end
    e.UnitName=function(unit)
        if c.phaseSecret then return secret,secret end
        local m=self.roster[unitNumber(unit)]
        if m then
            if c.combined then return m.full,nil end
            return m.first,m.last
        end
    end
    e.UnitClass=function(unit)
        if c.phaseSecret then return secret,secret,secret end
        local m=self.roster[unitNumber(unit)]
        if m then return "Class","CLASS",m.class end
    end
    e.GetRaidRosterInfo=function(i)
        if c.phaseSecret then return secret,secret,secret end
        local m=self.roster[i]
        return m.full,i==self.leader and 2 or m.assistant and 1 or 0,m.group
    end
    e.UnitIsGroupAssistant=function(unit)
        if c.phaseSecret then return secret end
        local i=unitNumber(unit)
        return e.IsInRaid() and i~=self.leader and self.roster[i] and self.roster[i].assistant==true or false
    end
    e.UnitIsGroupLeader=function(unit)
        if c.phaseSecret then return secret end
        return self.mode~="SOLO" and unitNumber(unit)==self.leader
    end
    e.C_InstanceEncounter={IsEncounterInProgress=function() return self.encounter or false end}
    e.C_ChatInfo={
        RegisterAddonMessagePrefix=function(prefix)
            assert(#prefix<=16 and #prefix>=1)
            if not self.noPrefix then c.prefix=prefix return 0 end
            return 3
        end,
        IsAddonMessagePrefixRegistered=function(prefix) return prefix==c.prefix end,
        AreOutgoingAddonChatMessagesRestricted=function() return self.realmFlag end,
        InChatMessagingLockdown=function() return self.restricted end,
        SendAddonMessage=function(prefix,data,channel) return self:send(c,prefix,data,channel) end,
    }
    for _,file in ipairs(files) do
        setfenv(assert(loadfile(file)),e)("LockIn",c.EC)
    end
    if self.bareMaps then c.EC.DefaultSetup=nil end
    c.app=c.EC.App
    c:event("PLAYER_LOGIN")
    c:event("PLAYER_ENTERING_WORLD")
    return c
end

function World:send(c,prefix,data,channel)
    local function check(test)
        if not test then self.errors=self.errors+1 return false end
        return true
    end
    if not check(c.prefix==prefix and #prefix+1+#data<=255 and not data:find("[^ -~]") and channel==self.mode
        and (c.id==self.leader or data:sub(1,1)=="Q" or data:sub(1,1)=="R" or
            (c.env.UnitIsGroupAssistant("player")==true and data:find("^[EJ]")))) then return 9 end
    if not check(not self.restricted and not self.encounter) then return 11 end
    if self.forced then
        local value=self.forced
        self.forced=nil
        if value=="error" then error("native failure") end
        return value
    end
    c.budget=math.min(10,c.budget+self.now-c.budgetAt)
    c.budgetAt=self.now
    if c.budget<1 then self.overBudget=(self.overBudget or 0)+1 return 3 end
    c.budget=c.budget-1
    local item={from=c.id,prefix=prefix,data=data,channel=channel,sender=self.roster[c.id].full,
                at=self.now,arrival=self.now+self.latency}
    self.messages[#self.messages+1]=item
    if self.onSend then self.onSend(item) end
    self.pending[#self.pending+1]=item
    return 0
end

-- A raid with no saved layouts may exchange discovery and an empty inventory.
-- Tests of unrelated private traffic must still catch any actual map contents,
-- targeted requests, version reports or unexpected sends in other channels.
function World:withoutDiscovery()
    local other={}
    for _,m in ipairs(self.messages) do
        local inventory=m.data:match("^Mb1%d+:([0-9a-f]+)$")
        local discovery=m.data:match("^Qb1%d+:$")
        if m.channel~="RAID" or not (discovery or inventory==string.rep("00000131",13)) then
            other[#other+1]=m
        end
    end
    return other
end

function World:deliver()
    local pending=self.pending
    self.pending={}
    for _,item in ipairs(pending) do
        if item.arrival<=self.now then
            for id,c in pairs(self.clients) do
                if id~=item.drop and not item.lost then
                    c:event("CHAT_MSG_ADDON",item.prefix,item.data,item.channel,item.sender)
                end
            end
        else self.pending[#self.pending+1]=item end
    end
end

function World:advance(seconds,step)
    local finish=self.now+seconds
    while self.now+.00001<finish do
        local dt=math.min(step or .025,finish-self.now)
        self.now=self.now+dt
        for _,c in pairs(self.clients) do
            for _,driver in ipairs(c.drivers) do
                if driver:IsVisible() then driver:invoke("OnUpdate",dt) end
            end
        end
        self:deliver()
        assert(self.errors==0,"invalid attempt to send")
    end
end

function World:notify(event,...)
    for _,c in pairs(self.clients) do c:event(event,...) end
end

function World:assistant(index,enabled)
    self.roster[index].assistant=enabled==true
    self:notify("GROUP_ROSTER_UPDATE")
end

function World:lock(on)
    self.restricted,self.combat,self.encounter=on,on,on
    self:notify("ADDON_RESTRICTION_STATE_CHANGED",5,on and 1 or 0)
    self:notify(on and "ENCOUNTER_START" or "ENCOUNTER_END")
    self:advance(.17)
end

function Client:event(name,...)
    if self.driver.registered[name] then self.driver:invoke("OnEvent",name,...) end
end
function Client:cmd(s)
    assert(self.env.SLASH_LOCKIN1=="/lockin")
    self.env.SlashCmdList.LOCKIN(s or "")
    return self.app.window
end
function Client:cursor(x,y)
    local s=self.app.window.canvas.surface
    local scale=s:GetEffectiveScale()
    self.x,self.y=(s:GetLeft()+x)*scale,(s:GetTop()-y)*scale
end
function Client:down(x,y,key,w)
    self:cursor(x,y)
    self.button=key or "LeftButton"
    self.clicked=w or self.app.window.canvas.surface
    self.clicked:invoke("OnMouseDown",self.button)
end
function Client:up(x,y)
    self:cursor(x,y)
    local key=self.button
    self.button=nil
    self.clicked:invoke("OnMouseUp",key)
end
function Client:drag(x,y,u,v,duration,palette)
    self:down(x,y,"LeftButton",palette)
    local steps=math.max(1,math.ceil(duration/.04))
    for i=1,steps do
        self:cursor(x+(u-x)*i/steps,y+(v-y)*i/steps)
        self.w:advance(duration/steps)
    end
    self:up(u,v)
end
function Client:body()
    return self.app.net.remote and self.app.net.remote.body
end
World.secret=secret
World.Widget=Widget
return World
