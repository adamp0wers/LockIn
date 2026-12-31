local _, EC=...
local UI,K,B,H=EC.UI,EC.Kit,EC.Board,EC.Hyjal
local Win={}
Win.__index=Win
EC.Window=Win
local W,EDIT_H=1080,744
local BASE,RAIL,INSET,LINE="08090b","030405","0d0f12","292c32"
local GOLD,LINK,TEXT,TITLE,MUTED="eac07e","afcde3","d5dbe0","f0e8d7","a4b0b9"
local function rect(f,x,y,w,h,color,layer,sub)
    return UI.rect(f,x,y,w,h,K.color(color),layer,sub)
end

local function iconLink(parent,x,y,w,h,icon,name,callback)
    local b=K.link(parent,x,y,w,h,"",callback)
    b.ecName=name
    b.icon=K.art(b,(w-20)/2,(h-20)/2,20,20,"UI/"..icon)
    b:SetScript("OnEnter",function() b.icon:SetAlpha(1) end)
    b:SetScript("OnLeave",function() b.icon:SetAlpha(.82) end)
    b.icon:SetAlpha(.82)
    return b
end

local function selectBox(parent,x,y,width,callback)
    local b=K.link(parent,x,y,width,31,"",callback,14,TEXT,"LEFT")
    K.place(b.caption,b,10,0)
    b.caption:SetWidth(width-34)
    b.ecStyle="control"
    K.restyle(b)
    b.chevron=K.art(b,width-23,8,15,15,"UI/Down")
    return b
end

local function buildHead(self)
    local top=UI.child(self.editor,0,0,W,98)
    self.header=top
    self:draggable(top)
    self.headerBase={
        rect(top,0,0,W,53,RAIL),rect(top,0,53,W,1,LINE),
        rect(top,0,54,W,43,BASE),rect(top,0,97,W,1,LINE),
        rect(top,846,15,1,23,LINE),
    }
    self.title=K.font(top,20,0,384,53,"",25,TITLE,"LEFT","title")
    self.status=K.font(top,410,0,282,53,"",14,MUTED,"LEFT")
    self.previous=iconLink(top,690,8,35,37,"Prev","Previous boss",function()
        self:navigate("map",(self.boss-2)%#H.encounters+1)
    end)
    self.count=K.font(top,728,0,68,53,"",14,MUTED,"CENTER")
    self.nextBoss=iconLink(top,795,8,35,37,"Next","Next boss",function()
        self:navigate("map",self.boss%#H.encounters+1)
    end)
    self.minus=K.link(top,859,8,34,37,"−",function() self:zoom(-.1) end,20)
    self.percent=K.font(top,893,0,48,53,"100%",13,MUTED,"CENTER")
    self.plus=K.link(top,941,8,34,37,"+",function() self:zoom(.1) end,20)
    self.close=K.link(top,997,8,68,37,"Close",function() self.frame:Hide() end,15)
    self.bossTab=K.link(top,20,54,94,43,"Boss map",function()
        self:navigate("map",self.boss)
    end,15,LINK,"LEFT")
    self.back=K.link(top,748,56,161,38,"Return to live",function()
        self:navigate(self.app:editable() and "current" or "follow")
    end,14,GOLD,"RIGHT","bold")
    self.action=K.cta(top,930,59,130,33,"Start live",function()
        if self.inspect then EC.LeaderMaps.retry(self.app) self:labels()
        elseif self.editing and not self.app.coedit then self.app:toggleLive(true)
        else
            self.app.db.highlight=not self.app.db.highlight
            self:refresh()
        end
    end)
    self.prevSlot=iconLink(top,422,57,33,36,"Prev","Previous plan",function() self.app:slot(-1) end)
    self.slot=K.font(top,454,55,100,40,"",15,TEXT,"CENTER")
    self.nextSlot=iconLink(top,555,57,33,36,"Next","Next plan",function() self.app:slot(1) end)
    self.room=selectBox(top,613,60,120,function()
        self.app:edit(function(_,page) page.room=page.room%#B.rooms+1 end)
    end)
end

local function pickButton(self,parent,x,y,w,h,token,caption)
    local b=K.tool(parent,x,y,w,h,caption or "")
    b.token=token
    b.image=b:CreateTexture(nil,"ARTWORK")
    local iconOnly=caption==""
    local role=token and (token.kind=="t" or token.kind=="h" or token.kind=="d")
    local size=iconOnly and 28 or role and 31 or token and 29 or 23
    b.image:SetSize(size,size)
    local lx=iconOnly and (w-size)/2 or role and 9 or token and 3 or 6
    b.image:SetPoint("TOPLEFT",b,"TOPLEFT",lx,-(h-size)/2)
    if not iconOnly then
        local offset=role and 47 or 34
        K.place(b.caption,b,offset,0)
        b.caption:SetWidth(w-offset-2)
        if role then b.caption:SetFont(UI.fontFile,15,"") end
        b.caption:SetJustifyH("LEFT")
    end
    if token then
        local kind=token.kind
        if kind=="a" then
            b.image:Hide()
            K.place(b.caption,b,0,0)
            b.caption:SetWidth(w)
            b.caption:SetJustifyH("CENTER")
        elseif kind=="l" then
            b.image:Hide()
            b.initials=K.font(b,5,0,25,h,"Aa",15,LINK,"CENTER","bold")
        elseif kind:match("^%d$") then
            b.image:Hide()
            b.caption:SetText("G"..kind)
        else
            UI.icon(b.image,token)
            if kind=="b" then b.image.ring=K.art(b,lx,(h-size)/2,size,size,"UI/PortraitRing","ARTWORK",1) end
        end
        b.ecName=caption~="" and caption or B.kinds[kind][1]
    end
    b:SetScript("OnMouseDown",function(btn,key)
        if key=="LeftButton" and btn.token and btn:IsEnabled() then self:startPick(btn.token) end
    end)
    b:SetScript("OnMouseUp",function(_,key)
        if key=="LeftButton" then self:release() end
    end)
    return b
end

local function buildRack(self)
    local row=UI.child(self.editor,0,98,W,46)
    self.palette=row
    self.rackFill=K.fill(row,"0b0d10")
    self.rackRule=rect(row,0,45,W,1,"37332b","BORDER")
    self.picks,self.markButtons,self.groups={},{},{}
    local roles={{"t","Tank",109},{"h","Healer",122},{"d","DPS",107},
                 {"b","Boss",83},{"l","Label",79}}
    local x=13
    for i,p in ipairs(roles) do
        self.picks[i]=pickButton(self,row,x,5,p[3],36,{kind=p[1]},p[2])
        self.picks[i].rackX=x
        x=x+p[3]+1
    end
    self.bossControl,self.labelControl=self.picks[4],self.picks[5]
    self.adds=pickButton(self,row,438,5,77,36,{kind="a"},"Adds")
    self.enemies={}
    for i=1,4 do
        local b=pickButton(self,row,0,5,120,36,{kind="b",enemy=i},"Boss")
        b:Hide()
        self.enemies[i]=b
    end
    self.rosterToggle=K.tool(row,537,5,153,36,"Players & groups",function()
        self:cancel()
        self:menuHide()
        self.rosterPanel:SetShown(not self.rosterPanel:IsShown())
        self:refresh()
    end)
    K.place(self.rosterToggle.caption,self.rosterToggle,5,0)
    self.rosterToggle.caption:SetWidth(127)
    self.markCover=UI.child(self.content,0,0,W,EDIT_H,"Button")
    self.markCover:SetFrameLevel(self.content:GetFrameLevel()+25)
    self.markCover.ecName="Dismiss markers"
    self.markCover:SetScript("OnClick",function() self:menuHide() end)
    self.markTray=UI.child(self.markCover,0,0,346,51)
    K.fill(self.markTray,"48433b")
    rect(self.markTray,1,1,344,49,"0c0f13","BACKGROUND",1)
    self.markCover:Hide()
    for i=1,8 do
        local b=pickButton(self,self.markTray,7+(i-1)*42,5,38,40,{kind=string.char(64+i)},"")
        self.picks[i+#roles],self.markButtons[i]=b,b
    end
    local panel=UI.child(self.editor,442,143,345,340)
    self.rosterPanel=panel
    panel:SetFrameLevel(self.content:GetFrameLevel()+15)
    panel:EnableMouse(true)
    K.fill(panel,"41454b")
    rect(panel,1,1,343,338,INSET,"BACKGROUND",1)
    K.font(panel,13,6,159,25,"Groups",14,TITLE,"LEFT","bold")
    for i=1,8 do
        self.groups[i]=pickButton(self,panel,11+(i-1)*41,36,37,30,{kind=tostring(i)},"")
    end
    rect(panel,11,76,323,1,LINE,"BORDER")
    K.font(panel,13,80,90,34,"Players",14,TITLE,"LEFT","bold")
    self.prevPlayers=iconLink(panel,208,80,34,34,"Prev","Previous players",function() self:scrollPlayers(-1) end)
    self.countPlayers=K.font(panel,243,80,50,34,"",13,MUTED,"CENTER")
    self.nextPlayers=iconLink(panel,294,80,34,34,"Next","Next players",function() self:scrollPlayers(1) end)
    self.players={}
    local wheel=function(_,d) self:scrollPlayers(d>0 and -1 or 1) end
    for i=1,5 do
        local b=pickButton(self,panel,10,115+(i-1)*35,325,34,nil,nil)
        b.caption:SetWidth(238)
        b.group=K.font(b,272,0,44,34,"",14,MUTED,"RIGHT")
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",wheel)
        self.players[i]=b
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel",wheel)
    self.addPick=pickButton(self,panel,11,297,101,34,{kind="a"},"Adds")
    K.link(panel,244,297,80,34,"Close",function() panel:Hide() self:refresh() end)
    panel:Hide()
end

local function buildTools(self)
    local bar=self.palette
    self.toolbar=bar
    self.tools={}
    for i,name in ipairs({"Move","Arrow","Erase","Danger"}) do
        local tool=name
        self.tools[tool]=K.tool(bar,14+(i-1)*83,7,80,34,tool,function()
            if self.inlineCurrent then self.inlineInput:ClearFocus() end
            self:cancel()
            self.tool=tool=="Danger" and self.tool==tool and "Move" or tool
            self:refresh()
        end,tool=="Danger" and "RangeFill" or tool)
    end
    self.undo=K.tool(bar,263,7,76,34,"Undo",function() self.app:history(false) end,"Undo")
    self.redo=K.tool(bar,342,7,76,34,"Redo",function() self.app:history(true) end,"Redo")
    local footer=UI.child(self.editor,684,105,255,32)
    self.footer=footer
    footer:SetFrameLevel(self.editor:GetFrameLevel()+4)
    self.phaseLabel=K.font(footer,20,0,56,30,"Phase",14,MUTED)
    self.phases={}
    for i=1,B.PHASES do
        local index=i
        self.phases[i]=K.tool(footer,77+(i-1)*43,0,36,29,tostring(i),function() self.app:phase(index) end)
    end
    local popup=UI.child(self.editor,12,140,140,32)
    self.popup=popup
    popup:SetFrameLevel(self.content:GetFrameLevel()+16)
    popup:EnableMouse(false)
    K.fill(popup,"62523ef0")
    popup.bg=rect(popup,1,1,138,30,"080a0df9","BACKGROUND",1)
    popup.text=K.font(popup,10,0,120,32,"",14,"ffe5bc","CENTER")
    popup:Hide()
end

local function buildDialog(self)
    local mask=UI.child(self.content,0,0,W,EDIT_H)
    self.modal=mask
    mask:SetFrameLevel(self.content:GetFrameLevel()+40)
    mask:EnableMouse(true)
    K.fill(mask,"000000b0")
    local panel=CreateFrame("Frame",nil,mask)
    panel:SetPoint("CENTER",mask,"CENTER",0,0)
    panel:SetSize(622,194)
    self.dialogFrame=panel
    K.fill(panel,"565451")
    local inside=panel:CreateTexture(nil,"BACKGROUND",nil,1)
    inside:SetPoint("TOPLEFT",panel,"TOPLEFT",1,-1)
    inside:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-1,1)
    UI.tint(inside,K.color(BASE))
    self.dialogTitle=K.font(panel,20,12,582,38,"",21,TITLE,"LEFT","title")
    self.dialogHint=K.font(panel,21,50,580,35,"",14,MUTED)
    local function inputBox(multi)
        local h=multi and 191 or 40
        local scroll=multi and UI.child(panel,21,87,580,h,"ScrollFrame")
        local f=UI.child(scroll or panel,multi and 0 or 21,multi and 0 or 87,580,h,"EditBox")
        f:SetAutoFocus(false)
        f:SetFont(UI.fontFile,16,"")
        f:SetMultiLine(multi)
        f:SetTextInsets(10,10,7,7)
        f:SetTextColor(.92,.93,.94,1)
        f:SetJustifyH("LEFT")
        f:SetJustifyV(multi and "TOP" or "MIDDLE")
        K.fill(scroll or f,"464643")
        rect(scroll or f,1,1,578,h-2,"030405","BACKGROUND",1)
        if scroll then
            -- A multiline WoW EditBox grows with its contents. Keep long
            -- assignments inside the dialog and follow the insertion point.
            self.noteScroll=scroll
            scroll:SetScrollChild(f)
            scroll:EnableMouse(true)
            scroll:EnableMouseWheel(true)
            local function seek(y)
                scroll:SetVerticalScroll(B.clamp(y,0,scroll:GetVerticalScrollRange()))
            end
            scroll:SetScript("OnMouseWheel",function(_,delta)
                seek(scroll:GetVerticalScroll()-delta*48)
            end)
            scroll:SetScript("OnMouseDown",function() f:SetFocus() end)
            f:SetScript("OnCursorChanged",function(_,_,y,_,lineHeight)
                if not f:HasFocus() then return end
                local top=scroll:GetVerticalScroll()
                local line=math.abs(y)
                if line<top+7 then seek(line-7)
                elseif line+lineHeight>top+h-7 then seek(line+lineHeight+7-h) end
            end)
            scroll:Hide()
        else
            f:SetScript("OnEnterPressed",function(input)
                if self.activeInput==input then self:acceptDialog() end
            end)
        end
        f:SetScript("OnEscapePressed",function(input)
            if self.activeInput==input then self:dismiss() end
        end)
        f:Hide()
        return f
    end
    self.dialogInput=inputBox(false)
    self.multiInput=inputBox(true)
    self.dialogSave=K.cta(panel,488,145,113,34,"Save",function() self:acceptDialog() end)
    self.dialogCancel=K.link(panel,374,145,102,34,"Cancel",function() self:dismiss() end,15)
    mask:Hide()
end

function Win:dismiss()
    -- A programmatic dismissal must disarm the focus-loss handler first.
    local active=self.activeInput
    self.activeInput,self.callback,self.inlineCurrent=nil,nil,nil
    if active then
        active:ClearFocus()
        if active.ecInline then
            active:Hide()
            active:SetText("")
        end
    end
    if self.setupReview then self.setupReview:Hide() end
    if self.modal then self.modal:Hide() end
end

function Win:acceptDialog()
    if not self.activeInput then return end
    local text=self.activeInput:GetText()
    if self.callback and self.callback(text)==false then return end
    self:dismiss()
end

function Win:dialog(title,initial,maxLetters,callback,multiline)
    EC.AbilityHover.clear(self)
    if not self.modal then buildDialog(self) end
    self:dismiss()
    self.input=self.dialogInput
    local hadPreview=self.localPreview or self.pingArmed
    self:cancel()
    if hadPreview then self:refresh() end
    self:menuHide()
    self.rosterPanel:Hide()
    self.modal:SetSize(self.content:GetWidth(),self.content:GetHeight())
    self.dialogFrame:SetHeight(multiline and 346 or 196)
    self.dialogTitle:SetText(title)
    self.dialogHint:SetText(not callback and "Press Ctrl+C to copy the selected text."
        or multiline and "Saved to this character only." or "Enter saves. Escape cancels.")
    self.dialogSave:SetShown(callback~=nil)
    self.dialogSave.caption:SetText("Save")
    self.dialogCancel.caption:SetText(callback and "Cancel" or "Close")
    local y=multiline and 295 or 145
    K.place(self.dialogCancel,self.dialogFrame,callback and 374 or 498,y)
    K.place(self.dialogSave,self.dialogFrame,488,y)
    self.input:SetShown(not multiline)
    self.noteScroll:SetShown(not not multiline)
    self.multiInput:SetShown(not not multiline)
    local active=multiline and self.multiInput or self.input
    self.activeInput,self.callback=active,callback
    active:SetMaxLetters(maxLetters or 512)
    active:SetText(initial or "")
    self.modal:Show()
    active:SetFocus()
    active:HighlightText()
    if multiline then self.noteScroll:SetVerticalScroll(0) end
end

function Win:editLabel(x,y,id)
    local app=self.app
    local p=app.plan
    local phase=p.active
    local page=p.pages[phase]
    local old=id and page.tokens[id]
    self:dialog(id and "Edit label" or "Add label",old and old.text or "",32,function(text)
        if p~=app.plan or p.active~=phase or not app:editable() then return end
        text=B.cleanLabel(text)
        if not text or not B.validLabel(text) then
            self.dialogHint:SetText("Use 1–32 characters of plain text, without game formatting.")
            return false
        end
        app:edit(function(_,current)
            if id then
                if current.tokens[id]==old and old.kind=="l" then old.text=text end
            else
                B.finish(current,{op="N",kind="l",x=x,y=y,text=text})
            end
        end)
    end,false)
end

local function buildInline(self)
    -- Keep the field in board coordinates so it follows the caption at any
    -- window scale. A single EditBox serves every marker on every map.
    local root=self.canvas.root
    local f=UI.child(root,0,0,64,21,"EditBox")
    self.inlineInput=f
    f.ecInline,f.ecName=true,"Name icon"
    f:SetFrameLevel(self.canvas.surface:GetFrameLevel()+8)
    f:SetAutoFocus(false)
    f:SetMultiLine(false)
    f:EnableMouse(true)
    f:SetFont(UI.fontFile,12,"")
    f:SetTextInsets(6,6,1,1)
    f:SetTextColor(1,.97,.88,1)
    f:SetJustifyH("CENTER")
    f:SetJustifyV("MIDDLE")
    f.rim=K.fill(f,GOLD)
    local inside=f:CreateTexture(nil,"BACKGROUND",nil,1)
    inside:SetPoint("TOPLEFT",f,"TOPLEFT",1,-1)
    inside:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-1,1)
    UI.tint(inside,K.color("0c1016"))
    local measure=K.font(f,0,0,320,21,"",12,TEXT)
    measure:Hide()
    f:SetScript("OnTextChanged",function(input)
        if self.activeInput~=input then return end
        UI.tint(input.rim,K.color(GOLD))
        measure:SetText(input:GetText())
        local width=B.clamp(math.ceil(measure:GetUnboundedStringWidth())+18,input.minimum,320)
        local x=B.clamp(input.cx,width/2+2,B.W-width/2-2)
        local y=B.clamp(input.cy,12.5,B.H-12.5)
        input:SetWidth(width)
        K.place(input,root,x-width/2,y-10.5)
    end)
    f:SetScript("OnEnterPressed",function(input)
        if self.activeInput==input then self:acceptDialog() end
    end)
    f:SetScript("OnEscapePressed",function(input)
        if self.activeInput==input then self:dismiss() end
    end)
    f:SetScript("OnEditFocusLost",function(input)
        if self.activeInput~=input then return end
        if input:IsVisible() and not self.navigating then self:acceptDialog() end
        if self.activeInput==input then self:dismiss() end
    end)
    f:Hide()
end

function Win:editIcon(id)
    local app=self.app
    if self.activeInput or not app:editable() or self.tool~="Move" then return end
    local plan=app.plan
    local phase=plan.active
    local page=plan.pages[phase]
    local token=page.tokens[id]
    if not token or token.kind=="l" then return end
    local x,y=self.canvas:captionCenter(id)
    if not x or not self.canvas.root:IsVisible() then return end
    local original,default=token.alias,B.iconDefault(page,id)
    local function current()
        return self.tool=="Move" and not self.pick and not self.gesture and app:editable() and app.plan==plan
            and plan.active==phase and plan.pages[phase]==page
            and page.tokens[id]==token and token.alias==original
    end
    local function save(text)
        if self.callback~=save or not current() then return end
        if app.roster.isLeader and app.roster.channel and not EC.Roster.canPresent(app.roster) then return end
        local alias=text:match("^ *(.-) *$")
        if alias=="" or alias==default then alias=nil
        elseif not B.validAlias(alias) then
            UI.tint(self.inlineInput.rim,UI.c.red)
            self:message("Use up to "..B.MAX_ALIAS.." plain characters.")
            return false
        end
        if alias==original then return end
        app:edit(function(p,active)
            if p==plan and active==page and current() then
                token.alias=alias
                if not B.hasText(token,page.boss) then token.textScale=nil end
            end
        end)
    end
    -- A player's full name can exceed the custom name limit. Leave it intact
    -- when preselected so confirming an unchanged default cannot truncate it.
    local initial=original or default
    local limit=B.validAlias(initial) and B.MAX_ALIAS or math.max(B.MAX_ALIAS,#initial)
    EC.AbilityHover.clear(self)
    self:cancel()
    self:menuHide()
    self.rosterPanel:Hide()
    if not self.inlineInput then buildInline(self) end
    local input,marker=self.inlineInput,self.canvas.markers[id]
    input.cx,input.cy=x,y
    input.minimum=math.max(64,marker.border:IsShown() and marker.ecWidth+4 or 0)
    self.input,self.activeInput,self.callback,self.inlineCurrent=input,input,save,current
    input:SetMaxLetters(limit)
    input:SetText(initial)
    input:Show()
    input:SetFocus()
    input:HighlightText()
end

function Win:menuHide()
    if self.drop then self.drop.expires=nil self.drop:Hide() end
    if self.markCover then self.markCover:Hide() end
    self:hideTip()
end

function Win:menu(x,y,width,options,active,callback)
    if self.briefing and self.briefing.loot then self.briefing.loot:blur() end
    if self.inlineCurrent then self:dismiss() end
    self:menuHide()
    self:cancel()
    self.rosterPanel:Hide()
    self:refresh()
    self.drop=self.menuDrop
    if not self.drop then
        local shield=UI.child(self.content,0,0,W,EDIT_H,"Button")
        shield:SetFrameLevel(self.content:GetFrameLevel()+25)
        shield.ecName="Dismiss menu"
        shield:SetScript("OnClick",function() self:menuHide() end)
        shield.panel=UI.child(shield,0,0,width,33)
        K.fill(shield.panel,"3b3f47")
        shield.rows={}
        self.menuDrop,self.drop=shield,shield
    end
    local drop=self.drop
    drop:SetSize(self.content:GetWidth(),self.content:GetHeight())
    K.place(drop.panel,self.content,x,y)
    drop.panel:SetSize(width,#options*34+2)
    for i,label in ipairs(options) do
        local row=drop.rows[i]
        if not row then
            local idx=i
            row=K.link(drop.panel,1,1+(i-1)*34,width-2,34,"",function()
                self:menuHide()
                drop.callback(idx)
            end,14,LINK,"LEFT")
            row.bg=K.fill(row,INSET)
            K.place(row.caption,row,10,0)
            drop.rows[i]=row
        end
        local isActive=active==i
        if row.divider then row.divider:Hide() end
        if row.actionIcon then row.actionIcon:Hide() end
        K.place(row.caption,row,10,0)
        if row.portrait then
            row.portrait:Hide()
            row.portrait.ring:Hide()
            K.place(row.caption,row,10,0)
        end
        row.ecColor=K.color(isActive and GOLD or TEXT)
        row:SetWidth(width-2)
        row.caption:SetWidth(width-18)
        row.caption:SetText(label)
        UI.tint(row.bg,K.color(isActive and "282217" or INSET))
        row:Show()
        K.restyle(row)
    end
    for i=#options+1,#drop.rows do drop.rows[i]:Hide() end
    drop.callback=callback
    drop:Show()
end

function Win:draggable(f)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function() self.frame:StartMoving() end)
    f:SetScript("OnDragStop",function() self:savePosition() end)
end

function Win.new(app)
    local self=setmetatable({app=app,tool="Move",playerPage=1,boss=app:book().guideBoss or 1},Win)
    local f=CreateFrame("Frame","LockInWindow",UIParent)
    self.frame=f
    f:Hide()
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetPoint("CENTER",UIParent,"CENTER",0,0)
    table.insert(UISpecialFrames,"LockInWindow")
    self.content=K.windowContent(f,W,EDIT_H)
    self.editor=UI.child(self.content,0,0,W,EDIT_H)
    self.editorFill=K.fill(self.editor,BASE,"BACKGROUND",-7)
    buildHead(self)
    buildRack(self)
    buildTools(self)
    self:buildWorkspace()
    self:buildChrome()
    self:buildViewers()
    self.canvas=EC.Canvas.new(self.editor,0,0,W/B.W)
    self.canvas.app=app
    local surface=self.canvas.surface
    surface:SetScript("OnMouseDown",function(_,key)
        if self.briefing and self.briefing.loot then self.briefing.loot.search:ClearFocus() end
        if self.activeInput and self.activeInput.ecInline then self.activeInput:ClearFocus() return end
        if self.rosterPanel:IsShown() then self.rosterPanel:Hide() self:refresh() return end
        self:press(key)
    end)
    surface:SetScript("OnMouseUp",function(_,key) if key=="LeftButton" then self:release() end end)
    self.waiting=UI.child(self.editor,230,362,620,66)
    self.waiting:SetFrameLevel(self.content:GetFrameLevel()+10)
    K.fill(self.waiting,"050505ed")
    self.waitLabel=K.font(self.waiting,10,0,600,66,"Receiving the leader’s live plan…",17,TEXT,"CENTER")
    f:SetScript("OnHide",function()
        EC.MapCopy.close(self)
        if self.briefing and self.briefing.loot then self.briefing.loot:blur() end
        EC.AbilityHover.clear(self)
        EC.Emotes.close(self)
        local suspended=f:IsShown()
        self:endPositions()
        self.notice=nil
        self.popup:Hide()
        self:cancel()
        self:menuHide()
        self:dismiss()
        self.rosterPanel:Hide()
        if self.viewers then
            self.viewers.hovered,self.viewers.pinned=nil,nil
            if self.viewers.shield then self.viewers.shield:Hide() end
            if self.viewers.panel then self.viewers.panel:Hide() end
        end
        self.canvas.tween=nil
        -- Hiding the entire game UI (for example during a cinematic) also
        -- fires OnHide. Only an explicit close should end a presentation.
        if suspended then self.resumeAfterHide=true
        elseif self.app.net.out then self.app.net:stop()
        elseif EC.Launcher then EC.Launcher.update(self.app) end
    end)
    f:SetScript("OnShow",function()
        if self.resumeAfterHide then
            self.resumeAfterHide=nil
            self:refresh()
        end
    end)
    f:SetScript("OnUpdate",function(_,elapsed) self:tick(elapsed) end)
    return self
end

function Win:savePosition()
    local f=self.frame
    f:StopMovingOrSizing()
    local x,y=f:GetCenter()
    local cx,cy=UIParent:GetCenter()
    if x and y and cx and cy then
        self.app.db.x=x*f:GetScale()-cx
        self.app.db.y=y*f:GetScale()-cy
    end
end

function Win:zoom(delta)
    local db,f=self.app.db,self.frame
    db.scale=B.clamp(db.scale+delta,.6,1.5)
    local scale=math.max(.25,math.min(db.scale,(UIParent:GetWidth()-20)/f:GetWidth(),(UIParent:GetHeight()-20)/f:GetHeight()))
    f:SetScale(scale)
    f:ClearAllPoints()
    f:SetPoint("CENTER",UIParent,"CENTER",db.x/scale,db.y/scale)
    self.percent:SetText(math.floor(scale*100+.5).."%")
end

function Win:cursor()
    local f=self.canvas.surface
    local x,y=GetCursorPosition()
    local scale=f:GetEffectiveScale()
    local left,top=f:GetLeft(),f:GetTop()
    if not left or not top or not EC.Roster.readable(x) or not EC.Roster.readable(y) then return 0,0,false end
    x,y=x/scale-left,top-y/scale
    return x,y,x>=0 and y>=0 and x<=B.W and y<=B.H
end

function Win:show(mode)
    local app=self.app
    local remote=app.net.remote
    if app.coedit and (not mode or mode=="map") then mode="follow" end
    if not mode and not app:editable() and remote and remote.plan then mode="follow" end
    if not mode and app.net.out then mode="current" end
    if not mode and not self.mode then mode=app:book().lastView end
    self.frame:Show()
    if mode then
        if mode=="map" and not app:editable() and remote and remote.plan then mode="follow" end
        self:navigate(mode)
    else self:refresh() end
end

function Win:navigate(mode,index,small)
    local app=self.app
    local db=app:book()
    local r=app.net.remote
    local editable=app:editable()
    if index and not H.encounters[index] then return end
    if mode~="map" and mode~="generic" and mode~="follow"
        and mode~="present" and mode~="current" then return end
    if mode=="current" then
        if editable then mode=app.plan.boss and "map" or "generic" index,small=app.plan.boss,app.plan.small
        else mode="follow" end
    elseif mode=="present" then
        local last=self.mode or db.lastView
        if last=="generic" and not app.plan.boss then mode="generic" else
            mode="map"
            if not self.mode and last=="map" then index=db.guideBoss small=db.variants[index] end
        end
    end
    self.navigating=true
    self:endPositions()
    self:dismiss()
    self:menuHide()
    self.rosterPanel:Hide()
    self:cancel()
    self.tool,self.notice,self.phaseShown="Move",nil,nil
    self.canvas.tween=nil
    self.follow,self.inspect=false,nil
    self.libraryEntry,self.libraryShelf,self.libraryIdle=nil,nil,nil
    if not index then index=self.boss or db.guideBoss or 1 end
    if small==nil then
        -- Selecting the presented boss must rejoin its actual map, even if
        -- the member last used a different layout in an older release.
        if r and r.plan and r.plan.boss==index and (not editable or app.coedit) then
            small=r.plan.small
        elseif index==self.boss and self.small~=nil then small=self.small
        else small=db.variants[index] end
    end
    small=H.roomPlans[index].small and small==true or false
    if mode=="follow" or (app.coedit and mode=="generic") then
        self.follow=true
        if r and r.plan and r.plan.boss then
            index,small,mode=r.plan.boss,r.plan.small,"map"
        else mode="generic" end
    elseif mode=="map" then
        if editable then
            app:selectBoss(index,small)
            db.lastView,db.guideBoss="map",index
        elseif r and not r.ended and r.plan and r.plan.boss==index and (r.plan.small==true)==small then self.follow=true
        else EC.LeaderMaps.browse(self,index,small) end
    elseif mode=="generic" then
        if editable then
            -- Opening a private custom board from a boss map ends any
            -- presentation first. Its saved names never leak to that raid.
            if app.plan.boss and app.net.out then app.net:stop() end
            app:selectBoss(nil)
            db.lastView="generic"
        else self.follow=true end
    end
    self.boss,self.small=index,small
    self.mode=mode
    self.navigating=nil
    self:refresh("navigate")
end

function Win:scrollPlayers(delta)
    self.playerPage=self.playerPage+delta
    self:playerList()
end

function Win:playerList()
    local members=self.app.roster.members
    local count=math.max(1,math.ceil(#members/5))
    self.playerPage=B.clamp(self.playerPage,1,count)
    self.countPlayers:SetText(self.playerPage.." / "..count)
    K.enabled(self.prevPlayers,self.playerPage>1)
    K.enabled(self.nextPlayers,self.playerPage<count)
    for i,btn in ipairs(self.players) do
        local m=members[(self.playerPage-1)*5+i]
        btn:SetShown(m~=nil)
        if m then
            btn.token={kind="p",name=m.name,class=m.class}
            btn.caption:SetText(m.name)
            btn.group:SetText("G"..m.group)
            UI.icon(btn.image,btn.token)
            K.state(btn,true,self.pick and self.pick.name==m.name)
        else btn.token=nil end
    end
    for _,btn in ipairs(self.groups) do K.state(btn,true,self.pick and self.pick.kind==btn.token.kind) end
    K.state(self.addPick,true,self.pick and self.pick.kind=="a")
end

function Win:message(text)
    self.notice,self.noticeUntil=text,GetTime()+2.6
    self:labels()
end

function Win:enemyHover(name)
    self.hoveredEnemy=name
    self:labels()
end

function Win:labels()
    local app=self.app
    local reporting=self:updateViewers()
    local status,color=app:status(reporting)
    if self.mode=="map" then
        self:liveControl(status)
    end
    if self.inspect then status,color=EC.LeaderMaps.badge(self),K.color(MUTED) end
    self.status:SetText(status)
    UI.textColor(self.status,color)
    self:boardFeedback()
end

function Win:head(plan,phase,canChoose)
    local mode,app=self.mode,self.app
    local edit=self.editing
    local map=mode=="map"
    local generic=mode=="generic"
    local boss=H.encounters[self.boss]
    local list=map and plan and plan.phaseNames
    self.title:SetText(generic and "Custom board" or boss.n)
    self.previous:SetShown(map)
    self.nextBoss:SetShown(map)
    self.count:SetShown(map)
    self.count:SetText(string.format("%02d / %02d",self.boss,#H.encounters))
    K.enabled(self.previous,map)
    K.enabled(self.nextBoss,map)
    self:phaseButtons(list,phase,canChoose)
    self.prevSlot:SetShown(generic and edit)
    self.nextSlot:SetShown(generic and edit)
    self.slot:SetShown(generic and edit)
    self.room:SetShown(generic and edit)
    if generic and edit then
        self.room.caption:SetText(B.rooms[plan.pages[phase].room].."  >")
        local slot=app:book().slot
        self.slot:SetText("Plan "..slot.." / "..B.SLOTS)
        K.enabled(self.prevSlot,not app.net.out and slot>1)
        K.enabled(self.nextSlot,not app.net.out and slot<B.SLOTS)
    end
    self.action:SetShown(map or generic)
    if edit and not app.coedit then
        local live=app.net.out~=nil
        self.action.caption:SetText(live and "Stop live" or "Start live")
        self.action.ecStyle=live and "stop" or "primary"
        K.state(self.action,live or (app.ready and app.roster.isLeader and not app.net.locked),false)
    else
        self.action.ecStyle=app.db.highlight and "primary" or "control"
        self.action.caption:SetText("My spot")
        K.state(self.action,plan~=nil and (not self.inspect or app.mapShelf~=nil),app.db.highlight)
    end
    local canReturn=app.net.out~=nil or (app.net.remote and app.net.remote.plan)
    self.back:SetShown(not not (canReturn and self.inspect))
    self.back.caption:SetText(app.net.remote and app.net.remote.ended and "Last plan" or "Return to live")
    self:workspaceHead(map,plan,phase)
    self:labels()
end

function Win:layout()
    if self.positions and (self.boss~=self.positions.boss or self.mode~="map") then self:endPositions() end
    local edit=self.editing
    local encounter=self.mode=="map"
    local pinned=encounter and not self.app.db.briefingCollapsed
    if not pinned then EC.AbilityHover.clear(self) end
    local w=pinned and W+412 or W
    local h=encounter and (edit and 728 or 676) or (edit and EDIT_H or 698)
    if w~=self.width or h~=self.height then
        self.width,self.height=w,h
        K.sizeWindow(self.content,w,h)
        self.editor:SetSize(w,h)
        self:zoom(0)
    end
    self:layoutWorkspace(encounter,pinned)
    self.palette:SetShown(edit)
    self.footer:SetShown(self.mode=="generic")
    if self.mode=="generic" then K.place(self.footer,self.editor,edit and 676 or 412,edit and 106 or 61) end
    self.waiting:Hide()
    if not edit or self.pick then self.rosterPanel:Hide() end
    local scale=self.canvas.root:GetScale()
    local boardTop=encounter and (edit and 128 or 76) or (edit and 144 or 98)
    K.place(self.canvas.root,self.editor,0,boardTop/scale)
    self.phaseLabel:SetShown(self.mode=="generic")
end

function Win:refresh(reason)
    if self.navigating or not self.frame:IsShown() or not self.mode then return end
    local app=self.app
    local edit=app:editable()
    local r=app.net.remote
    if self.pingArmed and (not app.net.out or app:sharingPaused()) then self:cancel() end
    local changedRole=self.editing~=nil and self.editing~=edit
    self.editing=edit
    if changedRole or reason=="reset" then
        self:cancel()
        self:dismiss()
        self:menuHide()
        self.inspect=nil
        self.libraryEntry,self.libraryShelf,self.libraryIdle=nil,nil,nil
        self.follow=not edit
    elseif self.inlineCurrent and not self.inlineCurrent() then
        self:dismiss()
    end
    if not edit and not app.carry and not app.net.out then
        if self.libraryIdle and r and r.plan and not r.ended then
            self.inspect,self.libraryEntry,self.libraryShelf,self.libraryIdle=nil,nil,nil,nil
            self.follow=true
        elseif self.inspect or not (r and r.plan) then
            EC.LeaderMaps.browse(self,self.inspect and self.inspect.boss or self.boss or 1,self.small)
        end
    end
    local plan,page,idx
    if self.inspect and not edit then
        if reason=="motion" or reason=="expire" then return end
        plan=self.inspect
        idx=plan.active
        page=plan.pages[idx]
    else plan,page,idx=app:display() end
    if self.selection and self.selection.page~=page then EC.Selection.clear(self) end
    local focus=self.canvas.sizeFocus
    if focus and (focus.page~=page or not page or page.tokens[focus.id]~=focus.token) then
        EC.Resize.clear(self)
    end
    if plan then
        self.mode=plan.boss and "map" or "generic"
        if plan.boss then
            self.boss,self.small=plan.boss,not not plan.small
        end
    end
    self.canvas.roster=app.roster
    self.canvas.highlight=(not edit or app.coedit~=nil) and app.db.highlight
    if reason=="motion" and r and not edit and page and r.plan==plan then
        self.canvas:show(page,r.preview,true,GetTime())
        return
    end
    self.mapPhase=idx or 1
    self:layout()
    local canChoose=page and (edit or self.inspect or app.net.locked or (r and (r.ended or r.stale)))
    self:head(plan,idx,canChoose)
    self.waiting:SetShown(not page)
    if edit and page then
        for name,b in pairs(self.tools) do K.state(b,true,self.tool==name and not self.pick and not self.pingArmed) end
        K.enabled(self.undo,#app.past>0)
        K.enabled(self.redo,#app.future>0)
        K.state(self.rosterToggle,true,self.rosterPanel:IsShown())
        for _,b in ipairs(self.picks) do
            K.state(b,true,self.pick and self.pick.kind==b.token.kind)
        end
        self:playerList()
        self:enemyTools(plan,page,idx)
    end
    for i,b in ipairs(self.phases) do
        b:SetShown(self.mode=="generic")
        K.state(b,canChoose,i==idx)
    end
    local v
    if edit then v=self.localPreview
    elseif r and r.plan==plan and page and idx==plan.active then v=r.preview end
    local samePhase=self.phaseShown==idx and plan and self.previousBoss==plan.boss and self.previousSmall==plan.small
    self.phaseShown,self.previousBoss,self.previousSmall=idx,plan and plan.boss,plan and plan.small
    if self.picker and self.picker:IsShown() then EC.Picker.sync(self) end
    EC.Emotes.refresh(self)
    if not edit and not self.inspect and reason=="board" and page then
        if v then
            self.canvas:show(page,nil,false,GetTime())
            self.canvas:show(page,v,true,GetTime())
            return
        elseif samePhase and self.canvas:commit(page,GetTime()) then return end
    end
    self.canvas:show(page or app.blank,v,false,GetTime())
end

function Win:tick(elapsed)
    local now=GetTime()
    if self.capturing then EC.MapCopy.tick(self,now) end
    EC.Emotes.tick(self,now)
    self:tickTip(now)
    self:tickReadiness(now)
    if self.popup:IsShown() and self.popup.follow then self:boardFeedback() end
    self:samplePositions(now)
    if self.repaintPortraits then
        self.repaintPortraits=nil
        self:refreshPortraits()
    end
    if (self.mode=="map" or self.mode=="generic") and not self.activeInput
        and not (self.drop and self.drop:IsShown()) and not self.rosterPanel:IsShown()
        and not self.markCover:IsShown() then
        if self.editing and self.gesture and not IsMouseButtonDown("LeftButton") then self:release()
        else self:track() end
    end
    self.canvas:tick(now)
    self.labelElapsed=(self.labelElapsed or 0)+elapsed
    if self.labelElapsed>.25 then
        self.labelElapsed=0
        if self.drop and self.drop.expires and now>self.drop.expires then self:menuHide() end
        self:labels()
    end
end
