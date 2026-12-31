-- Shared controls for the map. Keep the map available while a tip is visible.
local _,EC=...
local Win,K,UI,B=EC.Window,EC.Kit,EC.UI,EC.Board

function Win:hideTip()
    self.tipOwner=nil
    if self.tip then self.tip.anchorButton=nil self.tip:Hide() end
end

function Win:tickTip(now)
    local b=self.tipOwner
    if not b then return end
    if self.gesture or self.activeInput or not b:IsVisible() or not self.frame:IsVisible()
        or self.drop and self.drop:IsVisible() then self:hideTip() return end
    if now<self.tipDue then return end
    local t=self.tip
    local title=b.ecEnemyName or b.tipTitle or b.ecName or b.caption:GetText()
    local detail=b.tipDetail
    if not title or title=="" then self:hideTip() return end
    if t:IsShown() and t.anchorButton==b and t.title:GetText()==title and t.detail:GetText()==(detail or "") then return end
    local bx,by=b:GetLeft(),b:GetTop()
    if not bx or not by then return end
    t.title:SetText(title)
    t.detail:SetText(detail or "")
    local w=math.min(460,math.ceil(math.max(t.title:GetUnboundedStringWidth(),t.detail:GetUnboundedStringWidth()))+28)
    local h=detail and 57 or 36
    t:SetSize(w,h)
    t.bg:SetSize(w-2,h-2)
    t.title:SetWidth(w-24)
    t.detail:SetWidth(w-24)
    t.detail:SetShown(detail~=nil)
    local x=math.floor(bx-self.content:GetLeft()+(b:GetWidth()-w)/2)
    local y=math.floor(self.content:GetTop()-by+b:GetHeight()+6)
    if y+h>self.height then y=y-b:GetHeight()-h-12 end
    K.place(t,self.content,math.max(5,math.min(x,self.width-w-5)),math.max(4,y))
    t.anchorButton=b
    t:Show()
end

local function hint(win,b,title,detail)
    b.tipTitle,b.tipDetail=title,detail
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    local enter,leave=b:GetScript("OnEnter"),b:GetScript("OnLeave")
    b:SetScript("OnEnter",function(btn)
        if enter then enter(btn) end
        if btn.mapOnly and win.mode~="map" then return end
        win:hideTip()
        win.tipOwner,win.tipDue=btn,GetTime()+.16
    end)
    b:SetScript("OnLeave",function(btn)
        if leave then leave(btn) end
        if win.tipOwner==btn then win:hideTip() end
    end)
end

local function icon(win,b,name,key,size,width,height)
    local w,h=width or 42,height or 40
    b.ecStyle="icon"
    b.ecName=name
    b:SetSize(w,h)
    b.caption:Hide()
    b.shade=K.fill(b,"191d22","BACKGROUND",1)
    b.underline=UI.rect(b,6,h-2,w-12,2,K.color("edc47e"),"BORDER")
    if b.initials then
        K.place(b.initials,b,0,0)
        b.initials:SetSize(w,h)
        b.initials:SetFont(UI.fontFile,18,"")
    end
    if key then
        b.ecGlyph=b.ecGlyph or K.art(b,0,0,size,size,"UI/"..key)
        b.ecGlyph:SetTexture(K.asset("UI/"..key))
        b.mono=not b.ecSwap and b.ecGlyph or nil
    end
    local art=b.ecGlyph or b.image
    if art then
        art:SetSize(size,size)
        K.place(art,b,(w-size)/2,(h-size)/2)
        if art.ring then
            K.place(art.ring,b,(w-size)/2,(h-size)/2)
            art.ring:SetSize(size,size)
        end
    end
    K.restyle(b)
    hint(win,b)
end

-- A hover can follow a portrait or player stack. Feedback for an action
-- stays put and expires independently, without reserving a footer.
function Win:boardFeedback()
    local p=self.popup
    if not p then return end
    if self.notice and GetTime()>=self.noticeUntil then self.notice=nil end
    if (self.mode~="map" and self.mode~="generic") or not self.frame:IsVisible()
        or self.gesture or self.pick or self.arrowStart or self.activeInput
        or self.rosterPanel:IsShown() or self.markCover:IsShown() or self.drop and self.drop:IsShown() then
        p:Hide()
        return
    end
    local name=self.positions and self.positions.hover or self.hoveredEnemy
    if self.pingArmed then name=nil end
    local text=self.pingHint and "Click to ping. Right-click or Esc to finish." or name or self.notice
    if not text then p:Hide() return end
    if p.text:GetText()~=text then
        p.text:SetText(text)
        local w=math.min(1050,math.ceil(p.text:GetUnboundedStringWidth())+26)
        p:SetWidth(w)
        p.bg:SetWidth(w-2)
        p.text:SetWidth(w-20)
    end
    local f=self.canvas.root
    local scale=f:GetScale()
    local w=p:GetWidth()
    local top=self.mode=="map" and (self.editing and 128 or 76) or (self.editing and 144 or 98)
    local left,y=(B.W*scale-w)/2,top+10
    p.follow=name~=nil
    if name then
        local x,cy,inside=self:cursor()
        if not inside then p:Hide() return end
        left=B.clamp(x*scale-w/2,5,B.W*scale-w-5)
        y=top+cy*scale+(cy*scale>52 and -47 or 18)
    end
    if left~=p.left or y~=p.y then
        K.place(p,self.editor,left,y)
        p.left,p.y=left,y
    end
    p:Show()
end

function Win:openMore()
    local labels,actions,images={},{},{}
    local app=self.app
    local function item(name,key,action)
        labels[#labels+1]=name
        actions[#labels]=action
        images[#labels]=key
    end
    local legacy=self.mode=="generic"
    if not legacy then self:positionMenu(item) end
    if EC.Launcher then item("Settings","Settings",function() app:command("settings") end) end
    self:setupMenu(item)
    local divider=#labels
    if self.editing and (self.mode=="map" or legacy) then
        local plan,phase=app.plan,app.plan.active
        local options=app:layoutActions()
        local function boardItem(name,key,action)
            item(name,key,function()
                if app:editable() and app.plan==plan and plan.active==phase then action() end
            end)
        end
        if not app.net.out and not app.net.remote and type(app.db.raidMaps)=="table" then
            local raid=app:book()~=app.db
            boardItem(raid and "Open my drafts" or "Open last raid maps","LoadLayout",function()
                app:switchMaps(not raid)
            end)
        end
        if options.save then boardItem(legacy and "Save baseline" or "Save layout","Baseline",function() app:saveBaseline() end) end
        if options.load then boardItem(legacy and "Load baseline" or "Load layout","LoadLayout",function() app:loadBaseline() end) end
        if not legacy then
            if options.copy then boardItem("Copy to next phase","CopyNext",function() self:copyPhase() end) end
            if options.rename then boardItem("Rename phase","Pencil",function() self:phaseDialog(true) end) end
            if options.delete then boardItem("Delete phase","Clear",function()
                self:menu(self.width-286,66,264,{"Delete "..plan.phaseNames[phase],"Cancel"},nil,function(i)
                    if i==1 and app.plan==plan and plan.active==phase and app:editable() then app:deletePhase() end
                end)
            end) end
        end
        if options.reset then
            boardItem("Reset map","UndoSmall",function()
                if app:resetPhase() then self:message("Starting positions restored.") end
            end)
        end
        if options.clear then
            local function clear()
                if app.plan~=plan or plan.active~=phase or not app:editable() then return end
                app:edit(function(p,page) p.pages[p.active]=B.empty(page.room,p.boss,p.active) end)
                self:message("Map cleared.")
            end
            boardItem("Clear map","Clear",function()
                if not legacy then clear() return end
                self:menu(735,96,195,{"Confirm clear","Cancel"},nil,function(i) if i==1 then clear() end end)
                self.drop.expires=GetTime()+3
            end)
        end
    end
    self:menu(legacy and 724 or self.width-252,legacy and 96 or 62,235,labels,nil,function(i) actions[i]() end)
    for i,key in ipairs(images) do
        local row=self.drop.rows[i]
        row.actionIcon=row.actionIcon or K.art(row,12,7,20,20,"UI/"..key)
        row.actionIcon:SetTexture(K.asset("UI/"..key))
        if key=="Clear" then
            row.actionIcon:SetVertexColor(1,.56,.47)
            row.ecColor=K.color("ffab98")
            K.restyle(row)
        else row.actionIcon:SetVertexColor(.81,.83,.86) end
        row.actionIcon:Show()
        if i==divider+1 then
            row.divider=row.divider or UI.rect(row,9,0,215,1,K.color("343639"),"BORDER")
            row.divider:Show()
        end
        K.place(row.caption,row,43,0)
        row.caption:SetWidth(185)
    end
end

function Win:buildChrome()
    local top=self.header
    local t=UI.child(self.content,0,0,110,40)
    t:SetFrameLevel(self.content:GetFrameLevel()+35)
    K.fill(t,"675942")
    t.bg=UI.rect(t,1,1,108,38,K.color("090b0ffb"),"BACKGROUND",1)
    t.title=K.font(t,12,6,430,23,"",15,"f5d99f","LEFT","bold")
    t.detail=K.font(t,12,29,430,20,"",13,"cbd2da")
    t:Hide()
    self.tip=t
    self.more=K.link(top,0,0,40,40,"",function() self:openMore() end)
    self.dismissMap=K.link(top,0,0,40,40,"",function() self.frame:Hide() end)
    icon(self,self.more,"More","More",23)
    icon(self,self.dismissMap,"Close","Close",18)
    icon(self,self.showBriefing,"Briefing","Expand",23)
    self.action.mapOnly,self.back.mapOnly=true,true
    hint(self,self.bossPick)
    hint(self,self.previous,"Previous boss")
    hint(self,self.nextBoss,"Next boss")
    hint(self,self.addPhase,"Add phase")
    for _,tab in ipairs(self.phaseTabs) do hint(self,tab) end
    hint(self,self.action)
    hint(self,self.back)
    for _,chip in ipairs({self.action,self.back}) do
        chip.edge=K.fill(chip,"3e464b","BACKGROUND")
        chip.body=UI.rect(chip,1,1,110,34,K.color("13171a"),"BACKGROUND",1)
        chip.symbol=K.art(chip,12,8,20,20,"UI/Broadcast")
    end

    self.railDivider=UI.rect(top,0,24,1,28,K.color("2d3034"),"BACKGROUND",2)
    self.markToggle=K.link(self.palette,0,0,44,40,"",function()
        if not self.app:editable() then return end
        self:cancel()
        self:menuHide()
        self.rosterPanel:Hide()
        self:refresh()
        self.markCover:Show()
    end)
    self.markToggle.image=K.art(self.markToggle,0,0,28,28,"Marks/1")
    icon(self,self.markToggle,"Raid markers",nil,27,54)
    -- Click still opens the entire rack. Drag the visible symbol directly,
    -- including whichever symbol was most recently chosen from the rack.
    self.markToggle.token=self.markButtons[1].token
    self.markToggle.tipDetail="Drag Star or click to choose a marker."
    self.markToggle:SetScript("OnMouseDown",function(btn,key)
        if key=="LeftButton" and btn:IsEnabled() then self:startPick(btn.token,true) end
    end)
    self.markToggle:SetScript("OnMouseUp",function(_,key)
        if key=="LeftButton" then self:release() end
    end)
    K.place(self.markToggle.image,self.markToggle,6,6)
    K.art(self.markToggle,35,13,13,13,"UI/Down")
    icon(self,self.tools.Move,"Move","Move",21,39)
    self.tools.Move.tipDetail="Click an icon to resize. Shift-drag a grip to size both."
    icon(self,self.tools.Arrow,"Arrow","Arrow",23,39)
    icon(self,self.tools.Erase,"Erase","Erase",22,39)
    local danger=self.tools.Danger
    icon(self,danger,"Danger","RangeFill",26,39)
    danger.mono=nil
    danger.ecGlyph:SetVertexColor(1,.14,.08)
    danger.warning=UI.label(danger,0,0,39,40,"!",18,{1,.96,.8},"CENTER")
    danger.warning.ecBold=true
    danger.tipDetail="Drag to paint. Right-click a stroke to remove it."
    self.pingButton=K.tool(self.palette,164,6,40,40,"",function()
        if not self.app.net.out or self.app:sharingPaused() or self.activeInput then return end
        local arm=not self.pingArmed
        self:menuHide()
        self:hideTip()
        self.rosterPanel:Hide()
        self:cancel()
        if arm then
            self.pingArmed,self.pingHint=true,true
            EC.Selection.watchEscape(self)
        end
        self:refresh()
    end)
    icon(self,self.pingButton,"Ping map","RangePulse",26,40)
    self.pingButton.dot=K.art(self.pingButton,14,14,12,12,"UI/UnitDot","OVERLAY")
    icon(self,self.undo,"Undo","UndoSmall",22)
    icon(self,self.redo,"Redo","RedoSmall",22)
    self.copyMap=K.tool(self.palette,780,6,40,40,"",function() EC.MapCopy.start(self) end)
    icon(self,self.copyMap,"Copy map","CopyMap",25,40)
    self.copyMap.tipDetail=EC.MapCopy.preview and "Copy an image to paste in Discord."
        or "Open a clean map to snip with Win+Shift+S."
    self.saveLayout=K.tool(self.palette,825,6,40,40,"",function() self.app:saveBaseline() end)
    self.loadLayout=K.tool(self.palette,867,6,40,40,"",function() self.app:loadBaseline() end)
    self.copyNext=K.tool(self.palette,909,6,40,40,"",function() self:copyPhase() end)
    icon(self,self.saveLayout,"Save layout","Baseline",21,40)
    icon(self,self.loadLayout,"Load layout","LoadLayout",22,40)
    icon(self,self.copyNext,"Copy to next phase","CopyNext",23,40)
    self.saveLayout.tipDetail="Raid leaders share this phase on save."
    self.loadLayout.tipDetail="Restore your saved layout for this phase."
    self.copyNext.tipDetail="Copy markers and arrows to the next phase."
    icon(self,self.labelControl,"Label",nil,20)
    self.labelControl.tipDetail="Hover a label. Drag the side grip to resize its text."
    icon(self,self.rosterToggle,"Players & groups","Team",25)
    for i=1,3 do icon(self,self.picks[i],self.picks[i].ecName,nil,35,44) end
    for i,b in ipairs(self.markButtons) do
        hint(self,b,B.marks[i])
    end
    for _,b in ipairs(self.enemies) do icon(self,b,"Boss",nil,34,46) end
    icon(self,self.bossControl,"Boss",nil,28,46)
    local adds=self.adds
    adds:SetSize(80,40)
    adds.image:SetTexture(K.asset("UI/Adds"))
    adds.image:SetSize(30,30)
    K.place(adds.image,adds,1,5)
    adds.image:Show()
    K.place(adds.caption,adds,33,0)
    adds.caption:SetSize(43,40)
    adds.caption:SetFont(UI.fontFile,15,"")
    adds.ecStyle="icon"
    adds.ecColor=K.color("ebd2ab")
    adds.shade=K.fill(adds,"191d22","BACKGROUND",1)
    adds.underline=UI.rect(adds,6,38,68,2,K.color("edc47e"),"BORDER")
    hint(self,adds,"Adds")
    for i=4,5 do self.rackLines[i]=UI.rect(self.palette,0,12,1,26,K.color("32353a"),"BORDER") end
end

function Win:updatePingButton()
    local button,app=self.pingButton,self.app
    local enabled=self.editing and app.net.out~=nil and not app:sharingPaused()
    button.mono=enabled and button.ecGlyph or nil
    K.state(button,enabled,enabled and self.pingArmed)
    if enabled then
        button.dot:SetVertexColor(1,.85,.49)
        button.tipDetail="Click repeatedly or Alt-click. Each ping lasts 3 seconds."
    else
        button.ecGlyph:SetVertexColor(.82,.82,.82)
        button.dot:SetVertexColor(.82,.82,.82)
        button.tipDetail=app.net.out and "Pings resume when live sharing resumes."
            or app.coedit and "Only the presenter can ping."
            or "Start live to ping the map."
    end
end

function Win:liveControl(status)
    local back=self.back:IsShown()
    local chip=back and self.back or self.action
    local app=self.app
    local live=app.net.out~=nil
    local paused=app.net.locked
    local label,symbol,ink,fill,rim,name,detail
    if back then
        name=self.backName
        label,symbol,detail="Return","Prev","Go back to the presented map."
    elseif self.inspect then
        local saved
        label,detail,saved=EC.LeaderMaps.badge(self)
        name,symbol=saved and "Leader’s saved map" or label,"LoadLayout"
        if saved then ink,fill,rim="a0e7bd","0e221c","355448"
        else ink,fill,rim="c2d6ea","121f30","395475" end
    elseif not self.editing or app.coedit then
        name,label,symbol="My spot","My spot","Crosshair"
        detail=app.db.highlight and "Stop highlighting your marker." or "Highlight your marker on the live map."
        if not self.action:IsEnabled() then detail="Available while following a live map." end
        if app.db.highlight then ink,fill,rim="ffda94","2a2215","765d31" end
        if app.coedit then
            name,label,symbol="Editing live",app.coedit.pending and "Syncing" or "Editing","Pencil"
            detail="Raid assistant. Click to toggle your personal highlight."
            ink,fill,rim="a0e7bd","0e221c","355448"
        end
    elseif live then
        name,label,symbol="Stop live",paused and "Paused" or "Live","Broadcast"
        detail="Click to end the presentation."
        if paused then ink,fill,rim="f5ce83","2c2315","6a5230"
        elseif chip.hot then ink,fill,rim,symbol,label="ffc8bd","351819","81413a","Stop","Stop"
        else ink,fill,rim="a0e7bd","0e221c","355448" end
    else
        name,label,symbol="Start live","Start live","Broadcast"
        ink,fill,rim="ffdc9a","2a2215","765d31"
        detail="Share this map and its phases with your group."
        if not self.action:IsEnabled() then
            ink,fill,rim="a6adb6","121419","2d3137"
            detail=not app.roster.channel and "Join a party or raid to present." or status
        end
    end
    chip.ecStyle="flat"
    chip.ecName=name
    chip.tipTitle=name
    chip.tipDetail=(live and status and status~="Sharing live") and status.."  ·  "..detail or detail
    chip.caption:SetText(label)
    chip.symbol:SetTexture(K.asset("UI/"..symbol))
    chip.ecColor=K.color(ink or "d7e3ef")
    local c=chip.ecColor
    chip.symbol:SetVertexColor(c[1],c[2],c[3])
    UI.tint(chip.edge,K.color(rim or "3a454f"))
    UI.tint(chip.body,K.color(fill or "131921"))
    K.restyle(chip)
    chip:Show()
end
