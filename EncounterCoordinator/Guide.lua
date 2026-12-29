local _, EC = ...
local UI, K, H = EC.UI, EC.Kit, EC.Hyjal
local Guide = {}
Guide.__index = Guide
EC.Guide = Guide

local W,HGT,RAIL = 1210,814,224
local LEFT,RIGHT,DIVIDE,ROLES = 255,1178,786,813
local BODY_TOP,BODY_END,FOOT = 199,689,704
local C = {
    bg=K.color("08090b"), rail=K.color("030405"), title=K.color("f0e8d7"),
    body=K.color("d5dbe0"), muted=K.color("a4b0b9"), gold=K.color("eac07e"),
    line=K.color("292c32"), link=K.color("afcde3"), white=K.color("ffffff"),
    active=K.color("292722"), hover=K.color("14191e"), nav=K.color("cad3da"),
}
local roles = {
    {"Tanks","GuideTank","93c3ed"}, {"Healers","GuideHealer","95d4a7"}, {"DPS","GuideDPS","eca491"},
}

local function link(parent,x,y,w,h,text,fn,size,color,icon)
    local b=K.link(parent,x,y,w,h,text,fn,size or 14,color or C.link,"LEFT",color==C.gold and "bold" or nil)
    if icon then
        local d=math.min(19,h-4)
        b.icon=K.art(b,text=="" and (w-d)/2 or 0,(h-d)/2,d,d,"UI/"..icon)
        if text~="" then
            K.place(b.caption,b,d+6,0)
            b.caption:SetWidth(w-d-6)
        end
    end
    return b
end

local function ruler(parent,y)
    UI.rect(parent,LEFT,y,RIGHT-LEFT,1,C.line)
end

-- Measure plain text in the client's font, then apply colour to the prefix.
-- Explicit lines keep the icons and the section titles aligned at any UI scale.
local function wrap(probe,text,width,prefix)
    local lines,current={},prefix or ""
    for word in text:gmatch("%S+") do
        local trial=current=="" and word or current.." "..word
        probe:SetText(trial)
        if current~="" and probe:GetUnboundedStringWidth()>width-4 then
            lines[#lines+1]=current
            current=word
        else
            current=trial
        end
    end
    if current~="" then lines[#lines+1]=current end
    return lines
end

local function measure(self,size)
    if not self.probes[size] then
        local f=K.font(self.root,0,0,W,24,"",size,C.body)
        f:Hide()
        self.probes[size]=f
    end
    return self.probes[size]
end

-- Reuse only as many font strings and spell buttons as fit on a single page.
local function line(self,x,y,width,height,text,size,color,bold)
    self.used=self.used+1
    local f=self.lines[self.used]
    if not f then
        f=K.font(self.body,x,y,width,height,"",size,color)
        self.lines[self.used]=f
    end
    f.ecBold=bold
    if f.ecGuideSize~=size then
        if UI.fontFile then f:SetFont(UI.fontFile,size,"") end
        f.ecGuideSize=size
    end
    K.place(f,self.body,x,y)
    f:SetSize(width,height)
    UI.textColor(f,color)
    f:SetText(text)
    f:Show()
end

local function spell(self,y,row)
    self.iconCount=self.iconCount+1
    local b=self.icons[self.iconCount]
    if not b then
        b=EC.SpellIcons.new(self.win,self.body,30,C.line,C.gold)
        self.icons[self.iconCount]=b
    end
    return EC.SpellIcons.place(b,LEFT,y,row.spell,measure(self,16),row.name)
end

local function makePages(self,boss,active)
    local calls=self.callsOpen
    local source=calls and active.calls or boss.moves
    local width=DIVIDE-LEFT-23
    local probe=measure(self,16)
    local groups,group={},nil
    for _,move in ipairs(source) do
        if not group or not move[2] then
            group={title=not move[2] and move[1] or nil,rows={},height=move[2] and 0 or 28}
            groups[#groups+1]=group
        end
        if move[2] then
            local title=move[1]
            local detail=not calls and active.changes and active.changes[title] or move[2]
            local entry=not calls and H.spellIndex[boss.slug][title]
            local prefix=title.."  –"
            local lines=wrap(probe,detail,width-(entry and not entry.textOnly and 40 or 0),prefix)
            lines[1]="|cffeac07e"..title.."|r  |cff939aa2–|r"..lines[1]:sub(#prefix+1)
            local row={name=title,spell=entry,lines=lines,height=math.max(30,#lines*22)+11}
            group.rows[#group.rows+1]=row
            group.height=group.height+row.height
        end
    end

    -- Keep complete named phases together where possible. If a phase is
    -- longer than a page, repeat its heading above the remaining abilities.
    local capacity=BODY_END-BODY_TOP-40
    local pages={{}}
    local page,used=pages[1],0
    for _,section in ipairs(groups) do
        local header=section.title and 28 or 0
        local limit=capacity
        if #groups==1 and section.height>capacity then
            limit=math.min(capacity,math.ceil(section.height/math.ceil(section.height/capacity))+30)
        end
        for number,row in ipairs(section.rows) do
            local heading=number==1 and section.title
            local needed=number==1 and math.min(section.height,capacity) or row.height
            if used>0 and used+needed>limit then
                page,used={},0
                pages[#pages+1]=page
                heading=section.title
            end
            if heading then
                page[#page+1]={title=heading,height=header}
                used=used+header
            end
            page[#page+1]=row
            used=used+row.height
        end
    end
    self.pages=pages
    self.pageCount=#pages
    self.page=1
end

local function makeRoles(self,active)
    local width=RIGHT-ROLES-22
    for size=16,12,-1 do
        local probe=measure(self,size)
        local sections,height={},0
        local lineHeight=size+6
        for _,items in ipairs(active.roles) do
            local section={}
            for _,text in ipairs(items) do
                local lines=wrap(probe,text,width)
                section[#section+1]=lines
                height=height+#lines*lineHeight+6
            end
            sections[#sections+1]=section
            height=height+34
        end
        local space=BODY_END-BODY_TOP-height
        if space>=12 or size==12 then
            self.roleSections=sections
            self.roleSize,self.roleHeight=size,lineHeight
            self.roleGap=math.min(23,math.max(0,math.floor(space/2)))
            return
        end
    end
end

function Guide:showPage(n)
    self.page=math.max(1,math.min(n,self.pageCount))
    local multiple=self.pageCount>1
    self.pagePrev:SetShown(multiple)
    self.pageNext:SetShown(multiple)
    self.pageLabel:SetShown(multiple)
    K.enabled(self.pagePrev,self.page>1)
    K.enabled(self.pageNext,self.page<self.pageCount)
    self.pageLabel:SetText(string.format("%d / %d",self.page,self.pageCount))
    self.abilitiesTitle:SetText(self.callsOpen and "Quick calls" or "Abilities to watch")
    self.quickCalls.caption:SetText(self.callsOpen and "Abilities to watch" or "Quick calls")
    self.used,self.iconCount=0,0
    local y=BODY_TOP+40
    for _,row in ipairs(self.pages[self.page]) do
        if row.title then
            line(self,LEFT,y,DIVIDE-LEFT-23,22,row.title,15,C.muted,true)
        else
            local x=row.spell and spell(self,y,row) and LEFT+40 or LEFT
            for i,text in ipairs(row.lines) do
                line(self,x,y+22*(i-1),DIVIDE-x-23,22,text,16,C.body)
            end
        end
        y=y+row.height
    end
    y=BODY_TOP
    for i,section in ipairs(self.roleSections) do
        local heading=self.roleHeads[i]
        K.place(heading,self.body,ROLES,y)
        y=y+34
        for _,lines in ipairs(section) do
            line(self,ROLES+3,y,16,self.roleHeight,"•",self.roleSize,C.muted)
            for _,text in ipairs(lines) do
                line(self,ROLES+22,y,RIGHT-ROLES-22,self.roleHeight,text,self.roleSize,C.body)
                y=y+self.roleHeight
            end
            y=y+6
        end
        y=y+self.roleGap
    end
    for i=self.used+1,#self.lines do self.lines[i]:Hide() end
    for i=self.iconCount+1,#self.icons do self.icons[i]:Hide() end
end

local function navStyle(button)
    local active=button.active
    button.caption.ecBold=active
    button.fill:SetShown(active or button.hot or false)
    button.strip:SetShown(active)
    UI.tint(button.fill,active and C.active or C.hover)
    UI.textColor(button.caption,active and C.gold or button.hot and C.white or C.nav)
    UI.textColor(button.number,active and C.gold or C.muted)
end

local function buildRail(self)
    local root,win=self.root,self.win
    UI.rect(root,0,0,RAIL,HGT,C.rail)
    UI.rect(root,RAIL,0,1,HGT,C.line)
    local identity=UI.child(root,0,0,RAIL,82)
    win:draggable(identity)
    K.font(identity,21,16,194,32,"Hyjal Summit",24,C.gold,"LEFT","title")
    K.font(identity,22,48,196,21,"Trample · WoW Forever",13,C.muted)
    self.navigation={}
    local y,previous=84,nil
    for i,boss in ipairs(H.encounters) do
        if previous~=boss.w then
            if previous then y=y+16 end
            K.font(root,21,y,RAIL-34,25,H.wings[boss.w+1],14,C.muted,"LEFT","bold")
            previous=boss.w
            y=y+28
        end
        local b=UI.child(root,0,y,RAIL,32,"Button")
        b.id=i
        b.fill=UI.rect(b,0,0,RAIL,32,C.active)
        b.strip=UI.rect(b,0,0,3,32,C.gold,"ARTWORK")
        b.number=K.font(b,21,0,25,32,string.format("%02d",i),13,C.muted)
        b.caption=K.font(b,47,0,RAIL-52,32,boss.n,14,C.nav,"LEFT","bold")
        if b.caption:GetUnboundedStringWidth()>RAIL-52 and UI.fontFile then
            b.caption:SetFont(UI.fontFile,13,"")
        end
        b:SetScript("OnClick",function(btn)
            if self.sourcePanel and self.sourcePanel:IsShown() then self:sources(false) end
            win:navigate("guide",btn.id)
        end)
        b:SetScript("OnEnter",function(btn) btn.hot=true navStyle(btn) end)
        b:SetScript("OnLeave",function(btn) btn.hot=false navStyle(btn) end)
        self.navigation[i]=b
        y=y+32
    end
end

local sources={
    {"Blizzard hotfixes","December 16–18, 2026. Encounter and balance changes.",
     "https://us.forums.blizzard.com/en/wow/t/wow-forever-hotfixes-december-18-2026/2403040/1"},
    {"Icy Veins","Nythus bramble changes and corrections.",
     "https://www.icy-veins.com/wow-forever/news/wow-forever-players-catch-a-problem-with-blizzards-latest-raid-nerfs/"},
    {"ForG","Encounter logs and fight layouts.","https://forg.gg/en/forever/raids/hyjal-summit"},
    {"Method","Role assignments and boss mechanics.","https://www.method.gg/wow-forever/raids"},
    {"Bulwark Guides","Wing layout, locations and kill order.","https://bulwarkguides.com/wow-forever/raids/hyjal-summit-guide/"},
    {"WoW Campfire","Boss positions and encounter guidance.","https://wowcampfire.com/guides/raid-hyjal-summit"},
    {"ByteTavern","Approach to the raid entrance.","https://bytetavern.com/wow-forever-hyjal-summit-raid-guide/"},
    {"PullPlan","Gharalis positioning and water timing.","https://pullplan.net/hyjal-summit/gharalis.html"},
    {"Warcraft Wiki","Raid target icons by Blizzard Entertainment.","https://warcraft.wiki.gg/wiki/Raid_target_icon"},
    {"Wowhead Forever","Blizzard spell icons from WoW. Click an icon or text-only title for its link.",
     "https://www.wowhead.com/forever/spells"},
    {"Forever Dungeon Routes","Arena scale data in yards for all 13 encounters.",
     "https://github.com/Checkov23/ForeverDungeonRoutes/blob/27f74e296dd2c2c72550a8aa7b0b1d1288dc7a2a/ForeverDungeonRoutes/Data/Guides.lua"},
    {"Hyjal Summit walkthrough","Chapters for all 13 encounters.","https://www.youtube.com/watch?v=p-IMkCkh0vM"},
    {"Boss maps","Original low-poly diagrams created independently for Encounter Coordinator."},
}

function Guide:sources(open)
    if open and not self.sourcePanel then
        local panel=UI.child(self.root,0,0,W,HGT)
        self.sourcePanel=panel
        K.font(panel,LEFT,77,440,48,"Sources",32,C.title,"LEFT","title")
        link(panel,RIGHT-120,86,120,32,"Back to briefing",function() self:sources(false) end)
        K.font(panel,LEFT,131,RIGHT-LEFT,24,"Trample guide · December 28, 2026. Select a source, then copy its address.",15,C.muted)
        ruler(panel,173)
        for i,source in ipairs(sources) do
            local y=184+(i-1)*45
            local name,url=source[1],source[3]
            if url then
                link(panel,LEFT,y,240,38,name,function() self.win:dialog(name,url,512,nil,false) end,15)
            else
                K.font(panel,LEFT,y,240,38,name,15,C.title,"LEFT","bold")
            end
            K.font(panel,LEFT+247,y,RIGHT-LEFT-247,38,source[2],15,C.body)
        end
        ruler(panel,780)
    end
    if self.sourcePanel then self.sourcePanel:SetShown(open) end
    self.detail:SetShown(not open)
end

local function buildHeader(self)
    local win=self.win
    local top=UI.child(self.root,RAIL+1,0,W-RAIL-1,62)
    win:draggable(top)
    self.refs=link(top,30,14,80,34,"Sources",function() self:sources(self.detail:IsShown()) end)
    if EC.Launcher then
        self.settings=link(top,118,14,80,34,"Settings",function() win.app:command("settings") end)
    end
    self.returnLive=link(top,206,14,132,34,"Return to live",function()
        local net=win.app.net
        if net.out then win:navigate("current")
        elseif net.remote and net.remote.plan then win:navigate("follow") end
    end)
    self.statusText=K.font(top,341,14,287,34,"",13,C.muted,"CENTER")
    self.previous=link(top,652,14,34,34,"",function() win:navigate("guide",self.index-1) end,nil,nil,"Prev")
    self.count=K.font(top,689,14,66,34,"",13,C.muted,"CENTER")
    self.nextBoss=link(top,758,14,34,34,"",function() win:navigate("guide",self.index+1) end,nil,nil,"Next")
    self.previous.ecName,self.nextBoss.ecName="Previous boss","Next boss"
    UI.rect(top,809,21,1,21,C.line)
    self.zoomOut=K.link(top,820,14,33,34,"−",function() win:zoom(-.1) end,20)
    self.zoomIn=K.link(top,855,14,33,34,"+",function() win:zoom(.1) end,20)
    self.close=K.link(top,901,14,62,34,"Close",function() win.frame:Hide() end,14)
    ruler(self.root,62)
end

local function buildBriefing(self)
    local parent,win=self.detail,self.win
    self.title=K.font(parent,LEFT,78,555,47,"",34,C.title,"LEFT","title")
    self.bossMap=link(parent,RIGHT-342,84,109,34,"Boss map",function()
        win:navigate("map",self.index)
    end,15,C.gold,"Map")
    self.editWarning=link(parent,RIGHT-218,84,103,34,"Edit /rw",function()
        win:editWarning(self.index,self.small)
    end,15,C.link,"Pencil")
    self.copyWarning=link(parent,RIGHT-98,84,98,34,"Copy /rw",function()
        win:copyWarning(self.index,self.small)
    end,15,C.link,"Copy")
    self.prepHeading=K.font(parent,LEFT,132,94,23,"Before pull",15,C.title,"LEFT","bold")
    self.prep={}
    for i=1,2 do self.prep[i]=K.font(parent,LEFT,132,800,23,"",15,C.body) end
    ruler(parent,181)

    self.body=UI.child(parent,0,0,W,HGT)
    local body=self.body
    UI.rect(body,DIVIDE,BODY_TOP+2,1,BODY_END-BODY_TOP-5,C.line)
    self.abilitiesTitle=K.font(body,LEFT,BODY_TOP,330,26,"Abilities to watch",18,C.title,"LEFT","bold")
    self.pagePrev=link(body,DIVIDE-152,BODY_TOP-2,30,30,"",function() self:showPage(self.page-1) end,nil,nil,"Prev")
    self.pageLabel=K.font(body,DIVIDE-120,BODY_TOP-2,56,30,"",13,C.muted,"CENTER")
    self.pageNext=link(body,DIVIDE-62,BODY_TOP-2,30,30,"",function() self:showPage(self.page+1) end,nil,nil,"Next")
    self.pagePrev.ecName,self.pageNext.ecName="Previous abilities","Next abilities"
    self.roleHeads={}
    for i,role in ipairs(roles) do
        local heading=UI.child(body,ROLES,0,RIGHT-ROLES,26)
        UI.roleIcon(K.art(heading,0,4,18,18,"UI/"..role[2]),("thd"):sub(i,i))
        K.font(heading,26,0,220,26,role[1],17,role[3],"LEFT","bold")
        self.roleHeads[i]=heading
    end
    local function scroll(_,direction)
        self:showPage(self.page+(direction>0 and -1 or 1))
    end
    local wheel=UI.child(body,LEFT,BODY_TOP,RIGHT-LEFT,BODY_END-BODY_TOP)
    wheel:EnableMouseWheel(true)
    wheel:SetScript("OnMouseWheel",scroll)

    ruler(parent,FOOT)
    self.quickCalls=link(parent,LEFT,FOOT+9,259,35,"Quick calls",function()
        if not self.callsOpen then self.abilityPage=self.page end
        self.callsOpen=not self.callsOpen
        makePages(self,self.boss,self.active)
        self:showPage(self.callsOpen and 1 or self.abilityPage)
    end,15,C.body,"Right")
    self.notes=link(parent,ROLES,FOOT+9,287,35,"Assignments & notes",function()
        local id=self.index
        local notes=win.app.db.notes
        win:dialog("Assignments & notes · "..self.boss.n,notes[id] or "",512,function(text)
            notes[id]=text
            if self.index==id then self:noteStatus() end
        end,true)
    end,15,C.body,"Right")
    self.noteSaved=K.font(parent,RIGHT-95,FOOT+9,95,35,"",13,C.muted,"RIGHT")
    ruler(parent,FOOT+55)
    self.layoutRef=link(parent,LEFT,FOOT+64,102,30,"Fight layout",function()
        win:dialog("Fight layout","https://forg.gg/en/forever/raids/hyjal-summit/"..self.boss.slug,512,nil,false)
    end,13)
    self.guideRef=link(parent,LEFT+107,FOOT+64,116,30,"Method guide",function()
        win:dialog("Method guide","https://www.method.gg/wow-forever/raids/hyjal-summit/"..self.boss.slug,512,nil,false)
    end,13)
    self.location=K.font(parent,LEFT+246,FOOT+64,RIGHT-LEFT-246,30,"",13,C.muted,"RIGHT")
end

function Guide:noteStatus()
    local text=self.win.app.db.notes[self.index]
    self.noteSaved:SetText(text and text~="" and "Saved locally" or "")
end

function Guide:status()
    local app=self.win.app
    local live=self.win:updateViewers()
    self.statusText:SetWidth(live and 116 or 287)
    local text,color=app:status(live)
    self.statusText:SetText(text)
    UI.textColor(self.statusText,color)
    local remote=app.net.remote
    local received=remote and remote.plan
    local label=received and remote.ended and "Last plan" or "Return to live"
    if self.navLabel~=label then
        self.navLabel=label
        self.returnLive.caption:SetText(label)
    end
    self.returnLive:SetShown(app.net.out~=nil or received~=nil)
end

function Guide:refresh(index,small)
    local boss=H.encounters[index]
    small=not not (small and boss.small)
    self:status()
    if self.index==index and self.small==small then return end
    self.index,self.small=index,small
    self.boss,self.active=boss,small and boss.small or boss
    self.callsOpen,self.abilityPage=false,nil
    self:sources(false)
    self.count:SetText(string.format("%02d / %02d",index,#H.encounters))
    K.enabled(self.previous,index>1)
    K.enabled(self.nextBoss,index<#H.encounters)
    self.title:SetText(boss.n)
    self.location:SetText(H.wings[boss.w+1].." · "..boss.loc)
    for id,button in ipairs(self.navigation) do
        button.active=id==index
        navStyle(button)
    end
    local x=LEFT+98
    local lines=wrap(measure(self,15),self.active.prep,RIGHT-x)
    for i,f in ipairs(self.prep) do
        K.place(f,self.detail,x,132+(i-1)*21)
        f:SetWidth(RIGHT-x)
        f:SetText(lines[i] or "")
    end
    makeRoles(self,self.active)
    makePages(self,boss,self.active)
    self:showPage(1)
    self:noteStatus()
end

function Guide.new(win,parent)
    local self=setmetatable({win=win,root=parent,probes={},lines={},icons={}},Guide)
    K.fill(parent,C.bg,"BACKGROUND",-2)
    buildRail(self)
    buildHeader(self)
    self.detail=UI.child(parent,0,0,W,HGT)
    buildBriefing(self)
    return self
end
