-- The open-map count and version breakdown are available to every participant.
-- A visible map is not a manual acknowledgement.
local _,EC=...
local Win,UI,K=EC.Window,EC.UI,EC.Kit
local PAD,COL,ROW=16,423,24
local function resizeText(label,text,size,width)
    if label.ecValue==text and label.ecWidth==width then return end
    label.ecValue,label.ecWidth=text,width
    label:SetFont(UI.fontFile,size,"")
    label:SetText(text)
    local measure=label:GetUnboundedStringWidth()
    if measure>width then label:SetFont(UI.fontFile,math.max(9,math.floor(size*width/measure)),"") end
end

local function versionNewer(left,right)
    if not right then return true end
    local a,b,c=left:match("^(%d+)%.(%d+)%.(%d+)$")
    local d,e,f=right:match("^(%d+)%.(%d+)%.(%d+)$")
    if tonumber(a)~=tonumber(d) then return tonumber(a)>tonumber(d) end
    if tonumber(b)~=tonumber(e) then return tonumber(b)>tonumber(e) end
    return tonumber(c)>tonumber(f)
end

local function versions(info)
    local reported,latest,behind=0,nil,0
    for _,v in pairs(info.versions) do
        reported=reported+1
        if versionNewer(v,latest) then latest=v end
    end
    for _,v in pairs(info.versions) do
        if versionNewer(latest,v) then behind=behind+1 end
    end
    info.latest,info.behind,info.unknown=latest,behind,info.total-reported
end

-- Report a ready check only when the native client supplied responses.
-- Someone who clicked Ready but left the briefing still needs attention.
local answers={ready="Ready",notready="Not ready",waiting="Waiting",noanswer="No reply",offline="Offline"}
local function readiness(self,info)
    local states,active=EC.Ready.status(self.app)
    if not states then return end
    info.answers,info.checkActive=states,active
    local missing={}
    for _,m in ipairs(info.missing) do missing[m.name]=true end
    local n=0
    for _,m in ipairs(self.app.roster.members) do
        if not missing[m.name] and states[m.name]=="ready" then n=n+1 end
    end
    info.ready=n
end

local function makePanel(self)
    local panel=UI.child(self.content,0,0,390,90)
    panel:SetFrameLevel(self.content:GetFrameLevel()+20)
    K.fill(panel,"706149")
    panel.fill=UI.rect(panel,1,1,388,88,K.color("090b0ffc"),"BACKGROUND",1)
    panel.heading=K.font(panel,PAD,9,420,24,"",16,"f6dfaf","LEFT","bold")
    panel.subtitle=K.font(panel,PAD,34,420,20,"",13,"abbac5")
    panel.again=K.font(panel,PAD,0,300,22,"Click to check again",14,"bcd8ed")
    panel.rule=UI.rect(panel,PAD,85,COL,1,K.color("35383e"),"ARTWORK")
    panel.rows,panel.headers={},{}
    for i=1,2 do
        local group=UI.child(panel,PAD+(i-1)*COL,60,COL,23)
        K.font(group,0,0,193,23,"Player",13,"abbac5")
        group.state=K.font(group,199,0,116,23,"Live map",13,"abbac5")
        group.answer=K.font(group,321,0,87,23,"WoW check",13,"abbac5")
        group.version=K.font(group,318,0,94,23,"Version",13,"abbac5","RIGHT")
        panel.headers[i]=group
    end
    self.viewers.panel=panel
    return panel
end

local function renderPanel(self,info)
    local button=info.check and self.versionBadge or self.viewers
    local panel=self.viewers.panel or makePanel(self)
    -- Put anyone who needs attention first, keeping the roster order in each group.
    local entries,missing={},{}
    local members=self.app.roster.members
    if info.check then
        local others={}
        for _,m in ipairs(members) do
            local v=info.versions[m.name]
            local old=v and versionNewer(info.latest,v)
            local reason=m.online==false and "Offline" or old and "Update"
                or not v and (info.checking and "Waiting" or info.checked and "No reply" or "Not checked")
            local group=reason and entries or others
            group[#group+1]={name=m.name,reason=reason}
        end
        for i=#members+1,info.total do entries[#entries+1]={name="Unknown member",reason="Roster pending"} end
        for _,m in ipairs(others) do entries[#entries+1]=m end
    else
        for _,person in ipairs(info.missing) do
            entries[#entries+1]=person
            missing[person.name]=true
        end
        for _,m in ipairs(members) do
            if not missing[m.name] and info.answers and info.answers[m.name]~="ready" then
                entries[#entries+1]={name=m.name}
                missing[m.name]=true
            end
        end
        for _,m in ipairs(members) do
            if not missing[m.name] then entries[#entries+1]={name=m.name} end
        end
    end
    local n=#entries
    local columns=n>20 and 2 or 1
    local length=math.ceil(n/columns)
    local col=info.answers and 513 or COL
    local width,height=PAD*2+col*columns,102+ROW*length
    local again=info.check and info.checked and not info.paused and info.cooldown==0
    panel.again:SetShown(not not again)
    if again then
        K.place(panel.again,panel,PAD,height-7)
        height=height+24
    end
    local left=math.max(6,math.min(self.width-width-6,button.x+button:GetWidth()-width))
    K.place(panel,self.content,left,math.min(button.y+button:GetHeight()+5,self.height-height-5))
    panel:SetSize(width,height)
    panel.fill:SetSize(width-2,height-2)
    panel.heading:SetWidth(width-2*PAD)
    local heading=info.paused and "Last reported viewing status" or #info.missing==0 and "Everyone has the live map open"
        or #info.missing.." not viewing the current map and phase"
    local detail=info.paused and "Sharing paused" or "Newest reported  "..(info.latest or "Unknown")
    if info.behind>0 then detail=detail.."    ·    "..info.behind.." behind" end
    if info.unknown>0 then detail=detail.."    ·    "..info.unknown.." unknown" end
    if info.check then
        heading="Addon versions"
        if info.checking or info.checked then
            heading=heading.."    ·    "..(info.total-info.unknown).." of "..info.total.." reported"
        else
            detail=info.paused and "Group messaging paused" or "Click to check versions"
        end
    end
    if info.answers and not info.paused then
        heading=info.ready.." of "..info.total.." ready    ·    "..info.count.." viewing the live map"
        if info.checkActive then heading=heading.."    ·    Checking" end
    end
    resizeText(panel.heading,heading,16,width-2*PAD)
    for i,group in ipairs(panel.headers) do
        group.state:SetText(info.check and "Status" or "Live map")
        group.answer:SetShown(info.answers~=nil)
        group:SetWidth(col)
        K.place(group,panel,PAD+(i-1)*col,60)
        K.place(group.version,group,col-105,0)
    end
    panel.subtitle:SetWidth(width-2*PAD)
    resizeText(panel.subtitle,detail,13,width-2*PAD)
    panel.headers[2]:SetShown(columns==2)
    panel.rule:SetWidth(width-2*PAD)
    for i,person in ipairs(entries) do
        local row=panel.rows[i]
        if not row then
            row=UI.child(panel,0,0,COL,ROW)
            row.name=K.font(row,0,0,193,ROW,"",14,"e4e8ea")
            row.reason=K.font(row,199,0,116,ROW,"",13,"e9be81")
            row.answer=K.font(row,321,0,87,ROW,"",13,"e9be81")
            row.version=K.font(row,318,0,94,ROW,"",13,"c4d7e6","RIGHT","bold")
            panel.rows[i]=row
        end
        row:SetWidth(col)
        K.place(row.version,row,col-105,0)
        K.place(row,panel,PAD+col*math.floor((i-1)/length),89+ROW*((i-1)%length))
        row.answer:SetShown(info.answers~=nil)
        if info.answers then
            local a=info.answers[person.name]
            resizeText(row.answer,answers[a] or "No reply",13,87)
            UI.textColor(row.answer,K.color(a=="ready" and "9ce4b9" or a=="notready" and "ffa28a" or "f1c98a"))
        end
        local label=person.name
        if label==self.app.roster.me then label=label.." (you)" end
        local ver=info.versions[person.name]
        local old=ver and versionNewer(info.latest,ver)
        resizeText(row.name,label,14,193)
        resizeText(row.reason,person.reason or (info.check and "Current" or "Viewing"),13,116)
        resizeText(row.version,ver and (old and ver.."  *" or ver) or "Unknown",13,94)
        UI.textColor(row.reason,K.color(person.reason and "f1c98a" or "9ce4b9"))
        UI.textColor(row.version,K.color(not ver and "aeafb8" or old and "ffa28a" or "b8e2c4"))
        row:Show()
    end
    for i=n+1,#panel.rows do panel.rows[i]:Hide() end
    panel:Show()
end

local function clearHover(b)
    b.hovered,b.pinned=nil,nil
    if b.shield then b.shield:Hide() end
    if b.panel then b.panel:Hide() end
end

function Win:buildViewers()
    local b=UI.child(self.content,0,0,157,32,"Button")
    self.viewers=b
    b:SetFrameLevel(self.content:GetFrameLevel()+8)
    b.shield=UI.child(self.content,0,0,1,1,"Button")
    b.shield:SetFrameLevel(b:GetFrameLevel()-1)
    b.shield.ecName="Dismiss roster"
    b.shield:SetScript("OnClick",function() clearHover(b) self:updateViewers() end)
    b.shield:Hide()
    b:SetScript("OnClick",function()
        if b.pinned then clearHover(b) else
            b.pinned=true
            b.shield:SetSize(self.width,self.height)
            b.shield:Show()
        end
        self:updateViewers()
    end)
    b.eye=K.art(b,9,6,20,20,"UI/Eye")
    b.glint=K.art(b,1,1,43,38,"UI/ReadyGlint","BACKGROUND",3)
    b.glint:Hide()
    b.caption=K.font(b,31,0,120,32,"",14,"e2d4aa","CENTER","bold")
    b.dot=K.font(b,91,0,13,19,"•",18,"ff9857","CENTER","bold")
    b.dot:SetShadowColor(0,0,0,0)
    local versionsButton=K.link(self.content,0,0,104,34,"",nil,14,"c4d4dd","CENTER")
    versionsButton:SetFrameLevel(b:GetFrameLevel())
    versionsButton.icon=K.art(versionsButton,39,4,26,26,"UI/Versions")
    versionsButton:SetScript("OnClick",function()
        if versionsButton.check and EC.Versions.request(self.app) then self:updateViewers() end
    end)
    self.versionBadge=versionsButton
    for _,control in ipairs({b,versionsButton}) do
        control.outer=K.fill(control,"424441")
        control.fill=UI.rect(control,1,1,155,30,K.color("14191d"),"BACKGROUND",1)
        control.shine=UI.rect(control,1,1,155,15,K.color("14191d"),"BACKGROUND",2)
        control.shine:SetAlpha(.55)
        control.progress=UI.rect(control,1,28,155,3,K.color("ffaf80"),"BORDER",1)
        control:SetScript("OnEnter",function(which)
            if not which:IsVisible() then return end
            b.hovered=which
            self:updateViewers()
        end)
        control:SetScript("OnLeave",function(which)
            if b.hovered~=which then return end
            if b.pinned then b.hovered=nil return end
            clearHover(b)
            self:updateViewers()
        end)
        control:SetScript("OnHide",function(which)
            if b.hovered==which or which==b and b.pinned then clearHover(b) end
        end)
        control:Hide()
    end
end

-- Private checks and live viewing share one hit area. A hidden button or a
-- change in layout must not leave its old tooltip under the new control.
local function layout(self,encounter)
    local b,v=self.viewers,self.versionBadge
    local x,y,w,h=671,10,160,32
    if encounter then x,y,w,h=self.width-397,18,156,40
    elseif self.mode=="guide" then x,y,w=688,15,162 end
    if b.x==x and b.y==y and b:GetWidth()==w then return end
    clearHover(b)
    b.x,b.y,v.x,v.y=x,y,x,y
    K.place(b,self.content,x,y)
    K.place(v,self.content,x,y)
    for _,badge in ipairs({b,v}) do
        badge:SetSize(w,h)
        badge.fill:SetSize(w-2,h-2)
        badge.shine:SetSize(w-2,math.floor(h/2))
        K.place(badge.progress,badge,1,h-4)
        local inset=badge==b or encounter
        K.place(badge.caption,badge,inset and 34 or 1,0)
        badge.caption:SetSize(inset and w-41 or w-2,h)
        badge.caption.ecBold=true
        badge.style=nil
    end
    K.place(b.eye,b,9,(h-22)/2)
    b.eye:SetSize(22,22)
    b.glint:SetHeight(h-2)
    K.place(b.dot,b,w-14,0)
    v.icon:SetShown(encounter)
    K.place(v.icon,v,9,(h-22)/2)
    v.icon:SetSize(22,22)
end

local function paintBadge(b,tone,hot,portion)
    local style=tone..(hot and "hot" or "")
    if b.style~=style then
        b.style=style
        local colors={
            mint={"69f3b9","0c473b","116253","91f9c9","b9ffda"},
            amber={"e6a741","522d0a","743d0d","ffd16d","ffeab6"},
            blue={"549bdc","112e50","194577","79cfff","d5ecff"},
            grey={"657081","212836","313849","c2c9d4","e2e8f0"},
        }
        local c=colors[tone]
        UI.tint(b.outer,K.color(hot and "f6fff0" or c[1]))
        UI.tint(b.fill,K.color(hot and c[3] or c[2]))
        UI.tint(b.shine,K.color(c[3]))
        UI.tint(b.progress,K.color(c[4]))
        local ink=K.color(c[4])
        local icon=b.eye or b.icon
        icon:SetVertexColor(ink[1],ink[2],ink[3])
        UI.textColor(b.caption,K.color(hot and "ffffff" or c[5]))
    end
    if portion and portion>0 then
        local width=math.max(1,math.floor((b:GetWidth()-2)*portion+.5))
        if b.progress:GetWidth()~=width then b.progress:SetWidth(width) end
        b.progress:Show()
    else b.progress:Hide() end
end

local function privateBadge(self,info,encounter)
    local v=self.versionBadge
    local current=info.total-info.unknown-info.behind
    local label,tone,progress="Check versions","blue"
    if info.paused then label,tone="Check paused","grey"
    elseif info.checking or info.checked then
        label=current.." of "..info.total.." current"
        tone=current==info.total and "mint" or "amber"
        progress=current/math.max(1,info.total)
    end
    v.ecName=label
    resizeText(v.caption,label,encounter and 15 or 14,v.caption:GetWidth())
    paintBadge(v,tone,self.viewers.hovered==v,progress)
end

local function liveBadge(b,info,encounter)
    local n=info.ready or info.count
    local tone=info.paused and "grey" or n==info.total and "mint" or "amber"
    local suffix=info.paused and " last seen" or info.answers and " ready" or " viewing"
    local label=n.." of "..info.total..suffix
    b.ecName=label
    resizeText(b.caption,label,encounter and 16 or 14,b.caption:GetWidth())
    local symbol=info.answers and "UI/Ready" or "UI/Eye"
    if b.symbol~=symbol then b.eye:SetTexture(K.asset(symbol)) b.symbol=symbol end
    b.dot:SetShown(encounter and info.behind>0)
    paintBadge(b,tone,b.hovered or b.pinned,n/math.max(1,info.total))
    local full=info.answers and not info.paused and n==info.total
    if full and not b.full then b.flashStarted=GetTime()
    elseif not full then b.flashStarted=nil b.glint:Hide() end
    b.full=full
end

function Win:tickReadiness(now)
    local b=self.viewers
    if not b or not b.flashStarted then return end
    local fraction=(now-b.flashStarted)/.78
    if fraction>=1 or not b:IsVisible() then
        b.flashStarted=nil
        b.glint:Hide()
        return
    end
    b.glint:SetAlpha(.30*math.sin(fraction*math.pi))
    K.place(b.glint,b,1+(b:GetWidth()-45)*fraction,1)
    b.glint:Show()
end

function Win:updateViewers()
    local b,version=self.viewers,self.versionBadge
    if not b then return end
    local info=EC.Presence.summary(self.app)
    if not info then
        info=EC.Versions.summary(self.app)
        if info then info.check=true end
    end
    if not info then
        clearHover(b)
        b:Hide()
        version:Hide()
        return false
    end
    local encounter=self.mode=="map"
    layout(self,encounter)
    if version.check~=info.check or self.activeInput or (self.drop and self.drop:IsVisible()) then
        clearHover(b)
    end
    version.check=info.check
    versions(info)
    if not info.check then readiness(self,info) end
    b:SetShown(not info.check)
    if info.check then b.full=nil end
    version:SetShown(not not info.check)
    if info.check then privateBadge(self,info,encounter)
    else liveBadge(b,info,encounter) end
    if b.hovered or b.pinned then renderPanel(self,info) end
    return true
end
