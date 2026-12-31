-- Combined boss map and personal briefing. Only the selected
-- encounter, phase and board edits belong to the leader's live session.
local _,EC=...
local Win,K,UI,H,P=EC.Window,EC.Kit,EC.UI,EC.Hyjal,EC.Portraits
local MAP,SIDE,HEAD=1080,412,76
local NAME_X,NAME_SIZE=92,36
local function place(f,parent,x,y) K.place(f,parent,x,y) end
local function hideMenu(self)
    self:menuHide()
    self.rosterPanel:Hide()
    self:cancel()
end

function Win:toggleBriefing()
    if self.mode~="map" then return end
    hideMenu(self)
    self.app.db.briefingCollapsed=not self.app.db.briefingCollapsed
    self:refresh()
end

local function phaseTab(win,i)
    local b=K.link(win.header,0,18,120,40,"",function()
        local tab=win.phaseTabs[i]
        if win.mode~="map" or not tab:IsVisible() or not tab:IsEnabled() then return end
        hideMenu(win)
        if i==win.phaseShown then
            win:refresh()
            if win.editing then win:phaseDialog(true) end
        elseif win.inspect then
            win.inspect.active=i
            win:refresh()
        else
            win.app:phase(i)
        end
    end,16,"dadce3","CENTER","bold")
    b.ecStyle="phase"
    b.seal=K.art(b,8,7,26,26,"UI/PhaseIndex")
    b.num=K.font(b,8,7,26,26,tostring(i),14,"ffda91","CENTER","bold")
    b:Hide()
    return b
end

function Win:phaseDialog(rename)
    local app=self.app
    local p=app.plan
    if not app:editable() or not p.phaseNames then return end
    local phase=p.active
    local initial=rename and p.phaseNames[phase] or app:defaultPhaseName()
    if not initial then return end
    self:dialog(rename and "Rename phase" or "Add phase",initial,20,function(text)
        if not app:editable() or app.plan~=p or p.active~=phase then return end
        if rename and text==initial then return end
        local fn=rename and app.renamePhase or app.addPhase
        if not fn(app,text) then
            self.dialogHint:SetText("Choose a unique name of 1–20 characters.")
            return false
        end
    end)
end

function Win:copyPhase()
    local app=self.app
    local p=app.plan
    if not app:editable() or not p.phaseNames or p.active>=EC.Wire.MAX_PHASES then return end
    local phase=p.active
    local function copy()
        if app.plan==p and p.active==phase and app:editable() and app:copyToNext() then
            self:message("Copied to "..p.phaseNames[p.active]..".")
        end
    end
    if not p.phaseNames[phase+1] then return copy() end
    self:menu(self.width-286,66,264,{"Replace "..p.phaseNames[phase+1],"Cancel"},nil,
        function(i) if i==1 then copy() end end)
end

-- Name widths are measured in the active client font. A crowded row keeps
-- direct numbered buttons and the full phase names on hover.
function Win:phaseButtons(list,phase,canChoose)
    local n=list and #list or 0
    local compact=self.width==MAP
    local stacked=compact and n>=3
    local add=n>0 and self.editing and n<EC.Wire.MAX_PHASES
    local extra=add and (compact and 86 or 98) or 0
    self.addPhase:SetShown(add)
    self.addPhase:SetSize(compact and 80 or 92,stacked and 30 or 40)
    self.addPhase.caption:SetSize(self.addPhase:GetWidth(),self.addPhase:GetHeight())
    K.restyle(self.addPhase)
    self.stackedPhases=stacked
    self.phaseSummary:Hide()
    self.compactPhase=nil
    local gap=compact and 4 or 6
    local limit=compact and (stacked and 268 or 236-extra) or 535-extra
    local available=math.floor((limit-gap*(n-1))/math.max(1,n))
    local width=0
    for i,b in ipairs(self.phaseTabs) do
        local title=list and list[i]
        b:SetShown(not not title)
        if title then
            b.ecName=title
            b.tipTitle=string.format("Phase %d of %d    ·    %s",i,n,title)
            b.tipDetail=not canChoose and "Following the leader" or (i==phase and self.editing and "Click to rename." or nil)
            b.caption:SetFont(UI.fontFile,compact and 14 or 16,"")
            b.caption:SetText(title)
            local text=math.ceil(b.caption:GetUnboundedStringWidth())
            local seal=not compact and n<=3 and text+49<=available and title~="Phase "..i
            local number=text+16>available
            local w=number and math.min(available,compact and 38 or 50)
                or math.min(available,math.max(compact and 66 or 90,text+(seal and 49 or 22)))
            local h=stacked and 32 or 40
            if number then
                b.caption:SetText(tostring(i))
                if stacked and n>=3 then self.compactPhase=list[phase] end
            end
            b:SetSize(w,h)
            b.seal:SetShown(seal)
            b.num:SetShown(seal)
            place(b.caption,b,seal and 36 or 4,0)
            b.caption:SetSize(w-(seal and 42 or 8),h)
            K.state(b,canChoose,i==phase)
            if i>1 then width=width+gap end
            b.offset=width
            width=width+w
        else
            b.active,b.hot,b.ecName=nil,nil,nil
            b:SetEnabled(false)
        end
    end
    self.phaseWidth,self.phaseExtra=width,extra
end

function Win:buildWorkspace()
    local top=self.header
    self.phaseTabs={}
    for i=1,EC.Wire.MAX_PHASES do self.phaseTabs[i]=phaseTab(self,i) end
    self.addPhase=K.link(top,0,18,92,40,"+ Phase",function() self:phaseDialog(false) end,15,"fadc9b","CENTER","bold")
    self.addPhase.ecName="Add phase"
    self.addPhase.ecStyle="phase"
    self.addPhase:Hide()
    self.phaseSummary=K.font(top,0,5,150,30,"",14,"ffdf98","CENTER","bold")
    self.phaseSummary:Hide()
    self.briefingFrame=UI.child(self.editor,MAP,HEAD,SIDE,752)
    self.briefingFrame:Hide()
    self.bossBackground=K.fill(top,"050608","BACKGROUND",-1)
    self.headerWash=EC.Themes.wash(top,"Header",0)
    self.headerWash:Hide()
    self.bossRule=UI.rect(top,0,HEAD-1,MAP,1,K.color("403829"),"BACKGROUND",2)
    self.hero=P.frame(top,15,6,64)
    self.bossPick=K.link(top,NAME_X,6,333,64,"",function()
        EC.Picker.open(self)
    end,NAME_SIZE,"ffe09b","LEFT","bold")
    self.bossPick.ecName="Choose a boss"
    self.bossPick.caption:SetHeight(50)
    self.bossPick.caption:SetShadowColor(0,0,0,1)
    self.bossPick.caption:SetShadowOffset(1,-2)
    self.bossPick.line=K.art(self.bossPick,0,50,150,6,"UI/BossLine")
    self.bossPick.crest=K.art(self.bossPick,50,46,52,14,"UI/BossCrest")
    self.bossPick.down=K.art(self.bossPick,300,16,21,21,"UI/BossChevron")
    self.showBriefing=K.tool(top,710,6,109,32,"Briefing",function() self:toggleBriefing() end,"Right")
    self.rackLines={}
    for i=1,3 do
        self.rackLines[i]=UI.rect(self.palette,0,11,1,24,K.color("34383a"),"BORDER")
    end
    self.adds.ecEnemyName="Adds"
end

-- The tool strip stays on the left, aligned with the map at either width.
-- The briefing occupies the full height under the title.
function Win:layoutWorkspace(encounter,pinned)
    local editing=self.editing
    EC.Themes.apply(self,encounter)
    if not pinned and self.briefing and self.briefing.loot then self.briefing.loot:blur() end
    self.briefingFrame:SetShown(pinned)
    if pinned then
        place(self.briefingFrame,self.editor,MAP,HEAD)
        self.briefingFrame:SetHeight(self.height-HEAD)
        if not self.briefing then self.briefing=EC.Briefing.new(self,self.briefingFrame) end
        self.briefing:refresh(self.boss,self.small)
    end
    local row=self.palette
    local h=encounter and 52 or 46
    local y=(h-40)/2
    row:SetSize(MAP,h)
    place(row,self.editor,0,encounter and HEAD or 98)
    place(self.rackRule,row,0,h-1)
    self.rackRule:SetWidth(MAP)
    local live=editing and self.app.net.out~=nil
    self.pingButton:SetShown(live)
    if live then
        place(self.pingButton,row,164,y)
        K.state(self.pingButton,not self.app:sharingPaused(),self.pingArmed)
    end
    for i,key in ipairs({"Move","Arrow","Erase","Danger"}) do
        place(self.tools[key],row,live and 4+(i-1)*40 or 5+(i-1)*43,y)
    end
    for i=1,3 do place(self.picks[i],row,live and 210+(i-1)*45 or 188+(i-1)*49,y) end
    place(self.bossControl,row,366,y)
    place(self.markToggle,row,635,y)
    place(self.labelControl,row,744,y)
    place(self.rosterToggle,row,696,y)
    place(self.rosterPanel,self.editor,548,encounter and 128 or 144)
    place(self.undo,row,969,y)
    place(self.redo,row,1018,y)
    self.copyMap:SetShown(encounter and editing and EC.MapCopy.allowed(self))
    self.saveLayout:SetShown(encounter and editing)
    self.loadLayout:SetShown(encounter and editing)
    self.copyNext:SetShown(encounter and editing)
    if encounter and editing then
        K.enabled(self.saveLayout,true)
        K.enabled(self.loadLayout,self.app:hasBaseline())
        K.enabled(self.copyNext,self.app.plan.active<EC.Wire.MAX_PHASES)
    end
    self.markCover:SetSize(self.width,self.height)
    place(self.markTray,self.content,488,encounter and 128 or 144)
    for i,x in ipairs({live and 207 or 181,348,616,801,956}) do
        place(self.rackLines[i],row,x,y+8)
        self.rackLines[i]:SetShown(i~=4)
    end
end

local function returnLegacy(self)
    local h=self.header
    h:SetSize(MAP,98)
    place(self.status,h,410,0)
    self.status:SetSize(256,53)
    place(self.minus,h,859,8)
    place(self.percent,h,893,0)
    self.percent:SetHeight(53)
    place(self.plus,h,941,8)
    place(self.close,h,997,8)
    place(self.action,h,930,59)
    place(self.back,h,748,56)
    self.more:SetShown(self.mode=="generic" and self.editing)
    place(self.more,h,760,55)
    for _,b in ipairs({self.action,self.back}) do
        local w=b==self.action and 130 or 161
        b.ecName=nil
        b:SetSize(w,b==self.action and 33 or 38)
        b.edge:Hide() b.body:Hide() b.symbol:Hide()
        place(b.caption,b,0,0)
        b.caption:SetSize(w,b:GetHeight())
        b.caption:SetJustifyH(b==self.action and "CENTER" or "RIGHT")
        if b==self.back then b.ecStyle=nil b.ecColor=K.color("eac07e") end
        K.restyle(b)
    end
end

local function layoutTitle(self,name)
    local top,pick=self.header,self.bossPick
    local phaseW=self.phaseWidth or 0
    local extra=self.phaseExtra
    local stacked=self.stackedPhases
    local summaryW=0
    if self.compactPhase then
        -- Numbered tabs need a readable active name even with the briefing
        -- collapsed. Keep a stable width as the user steps between phases.
        local summary=self.phaseSummary
        summaryW=math.min(268-extra,math.max(154,phaseW-extra))
        local title=self.compactPhase
        summary:SetWidth(summaryW-9)
        summary:SetText(title)
        while #title>0 and summary:GetUnboundedStringWidth()>summaryW-9 do
            title=title:gsub("[^\128-\191][\128-\191]*$","")
            summary:SetText(title.."…")
        end
        summary:Show()
    end
    local occupied=stacked and math.max(phaseW,summaryW+extra) or phaseW+extra
    local right=self.width-(self.showBriefing:IsShown() and 462 or 413)
    local limit=right-NAME_X-occupied-132
    local cap=pick.caption
    cap:SetText(name)
    local size=NAME_SIZE
    cap:SetFont(UI.fontFile,size,"OUTLINE")
    while size>14 and cap:GetUnboundedStringWidth()>limit-4 do
        size=size-1
        cap:SetFont(UI.fontFile,size,"OUTLINE")
    end
    local short=name
    while #short>0 and cap:GetUnboundedStringWidth()>limit-4 do
        short=short:gsub("[^\128-\191][\128-\191]*$","")
        cap:SetText(short.."…")
    end
    local tw=math.min(limit,math.ceil(cap:GetUnboundedStringWidth())+4)
    local baseline=math.floor(31+size*.62)
    cap:SetWidth(tw)
    pick:SetWidth(tw+30)
    pick.line:SetWidth(tw)
    place(pick.line,pick,0,baseline-3)
    place(pick.crest,pick,math.floor((tw-52)/2),baseline-7)
    place(pick.down,pick,tw+6,16)
    local nav=NAME_X+tw+35
    place(self.previous,top,nav,19)
    place(self.nextBoss,top,nav+36,19)
    local px=nav+82
    local start=math.floor(px+math.max(0,right-px-occupied-9)/2)
    local offset=stacked and math.floor((occupied-phaseW)/2) or 0
    for _,tab in ipairs(self.phaseTabs) do
        if tab:IsShown() then place(tab,top,start+offset+tab.offset,stacked and 39 or 18) end
    end
    if stacked then
        local x=start+math.floor((occupied-summaryW-extra)/2)
        place(self.phaseSummary,top,x+4,5)
        place(self.addPhase,top,x+summaryW+3,5)
    else
        place(self.addPhase,top,start+phaseW+6,18)
    end
end

function Win:workspaceHead(encounter,plan,phase)
    local top=self.header
    for _,r in ipairs(self.headerBase) do r:SetShown(not encounter) end
    for _,f in ipairs({self.bossBackground,self.bossRule,self.hero,self.bossPick,
        self.more,self.dismissMap,self.railDivider}) do f:SetShown(encounter) end
    for _,f in ipairs({self.title,self.bossTab,self.close,self.percent,self.minus,
        self.plus,self.status}) do f:SetShown(not encounter) end
    self.count:Hide()
    self.previous:SetShown(encounter)
    self.nextBoss:SetShown(encounter)
    self.hero.ring:Hide()
    self.showBriefing:SetShown(encounter and self.app.db.briefingCollapsed)
    if not encounter then returnLegacy(self) return end
    local boss=H.encounters[self.boss]
    local w=self.width
    top:SetSize(w,HEAD)
    self.bossRule:SetWidth(w)
    layoutTitle(self,boss.n)
    self.bossPick.tipTitle="Choose a boss"
    self.bossPick.tipDetail=string.format("%02d / %02d    ·    %s",self.boss,#H.encounters,H.wings[boss.w+1])
    local phaseAt=phase or 1
    self.heroID=P.face(self.boss,phaseAt,1)
    P.paint(self.hero,self.heroID)
    self.hero.ring:SetShown(self.hero.ecHasPortrait)
    place(self.showBriefing,top,w-462,18)
    self.railDivider:SetShown(self.showBriefing:IsShown())
    place(self.railDivider,top,w-408,24)
    place(self.more,top,w-102,18)
    place(self.dismissMap,top,w-52,18)
    self.backName=self.back.caption:GetText()
    if self.back:IsShown() then self.action:Hide() end
    for _,b in ipairs({self.action,self.back}) do
        b:SetSize(112,36)
        b.edge:Show() b.body:Show() b.symbol:Show()
        place(b,top,w-229,20)
        place(b.caption,b,29,0)
        b.caption:SetSize(79,36)
        b.caption:SetJustifyH("CENTER")
    end
end

local shortNames={
    [4]={"Sylvestris","Stormwraith"},
    [9]={"Minderel","Sylandris","Aelandra","Ala'ro"},
    [11]={"Mave","Baelin","Sendariel","Starsong"},
}

-- These are encounter hints, never a claim that an enemy has spawned.
-- The leader can use the same symbol for any assignment or wave.
local addNames={
    [1]="Treants  ·  Force of Nature",
    [3]="Summon Troops  ·  Archers first",
    [5]="Foglurker  ·  Mist-Forgotten Horror",
    [7]="Fragmented Souls  ·  30%, 20%, 10%",
    [9]="Claw  ·  Talon  ·  Blackthorne Sentinel",
    [11]="Treants  ·  Sendariel’s seed",
    [13]="Wild Spirits  ·  Convoke the Spirits",
}

function Win:enemyTools(plan,page,phase)
    local boss=plan.boss
    local generic=self.bossControl
    generic:SetShown(not boss)
    local row=self.palette
    local count=boss and P.count(boss) or 0
    local y=(row:GetHeight()-40)/2
    local compact=count==4 and self.copyMap:IsShown()
    local x=compact and 355 or 364
    for i,b in ipairs(self.enemies) do
        b:SetShown(i<=count)
        if i<=count then
            b.token.enemy=count>1 and i or nil
            local full=P.name(boss,phase,i)
            local short=shortNames[boss] and shortNames[boss][i] or boss==13 and H.encounters[13].n or full
            b.ecEnemyName=full
            local friendly=P.data[boss].friendly==i
            b.tipDetail=friendly and "Heal to start. Top off after the Huntresses die." or nil
            if b.image.ring then b.image.ring:SetVertexColor(friendly and .4 or 1,1,friendly and .78 or 1) end
            b.ecName=short
            b.caption:SetText(short)
            P.paint(b.image,P.face(boss,phase,i))
            place(b,row,x,y)
            x=x+(compact and 46 or 50)
            K.state(b,true,self.pick and self.pick.kind=="b" and self.pick.enemy==b.token.enemy)
        end
    end
    if count==0 then x=x+50 end
    self.adds.tipDetail=addNames[boss]
    place(self.adds,row,x,y)
    K.state(self.adds,true,self.pick and self.pick.kind=="a")
    -- Keep the related placement tools together for encounters with one to four bosses.
    x=x+self.adds:GetWidth()+8
    place(self.rackLines[3],row,x,y+8)
    place(self.markToggle,row,x+(compact and 6 or 13),y)
    place(self.rosterToggle,row,x+(compact and 62 or 76),y)
    place(self.labelControl,row,x+(compact and 106 or 124),y)
    place(self.markTray,self.content,x-135,boss and 128 or 144)
    place(self.rosterPanel,self.editor,x-70,boss and 128 or 144)
    K.state(self.markToggle,true,self.pick and self.pick.kind:match("^[A-H]$")~=nil)
end

function Win:refreshPortraits()
    if self.mode~="map" then return end
    P.paint(self.hero,self.heroID)
    if self.mode=="map" and self.editing then
        local plan=self.app.plan
        self:enemyTools(plan,plan.pages[plan.active],plan.active)
    end
    if self.drop and self.drop:IsVisible() then
        for _,row in ipairs(self.drop.rows) do
            if row.portrait and row.portrait:IsVisible() then P.paint(row.portrait,row.portrait.ecDisplay) end
        end
        if self.drop==self.picker then EC.Picker.sync(self,true) end
    end
end
