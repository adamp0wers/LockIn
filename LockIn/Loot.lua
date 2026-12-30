-- Local encounter loot. Never change the plan, selection or saved settings
-- when a player searches, switches scope or turns a page.
local _,EC=...
local K,UI,H=EC.Kit,EC.UI,EC.Hyjal
local Loot={}
Loot.__index=Loot
EC.Loot=Loot

local WIDTH,TOP,ROW=372,161,37
local rarity={[2]="56e44b",[4]="cc91ff",[5]="ff9d36"}
local normal="b5c1cc"
local aliases={Feet="boots shoes",Waist="belt",Finger="ring",Neck="necklace",
    Wrist="bracers",Hands="gloves",Legs="pants",Head="helm",Shoulder="shoulders",
    ["One-Hand"]="1h",["Two-Hand"]="2h",["Off Hand"]="offhand",["Main Hand"]="mainhand"}
local function normalize(text)
    return text:lower():gsub("’",""):gsub("'",""):gsub("[^%w]+"," ")
end

local function describe(item)
    local kind,slot=item.kind,item.slot
    if item.boss==0 then return "Quest only" end
    if item.id==272403 and not item.count then return "Plate waist · Unverified drop" end
    if item.id==266151 then return "Staff · Quest starter" end
    if kind=="Tier Token" then return slot.." token" end
    if kind=="Mount" or kind=="Book" then return kind end
    if slot and (kind=="Plate" or kind=="Mail" or kind=="Leather" or kind=="Cloth") then
        kind=kind.." "..slot:lower()
    elseif slot=="Main Hand" or slot=="Off Hand" or kind=="Dagger" or kind=="Fist Weapon" then
        kind=slot.." "..kind:gsub("^One%-Handed ",""):lower()
    end
    return kind
end

-- Build the index once, on first use. No item data requests during login,
-- filtering or paging. An all-raid search includes the shared quest item once.
local index
local function catalog()
    if index then return index end
    index={}
    for _,item in ipairs(EC.LootData) do
        local boss=H.encounters[item.boss]
        local source=boss and boss.n or "Any Hyjal boss"
        local kind=describe(item)
        local detail=kind
        if item.kind=="Tier Token" then
            detail=kind.." · "..item.classes
        elseif item.id==16665 then detail="Hunter · Book"
        elseif item.boss==0 then detail="Quest only · Undying Leaves"
        elseif item.slot and item.count then detail=kind.." · ilvl "..item.level end
        local text=table.concat({item.name,kind,item.kind,item.slot or "",aliases[item.slot] or "",
            item.classes or "",item.level,source,detail}," ")
        local percent=item.count and 100*item.count/item.sample
        index[#index+1]={item=item,source=source,kind=kind,detail=detail,search=normalize(text),
            rate=percent and string.format(percent<1 and "%.2f%%" or "%.1f%%",percent) or "—"}
    end
    table.sort(index,function(a,b)
        if a.item.boss==0 then return false end
        if b.item.boss==0 then return true end
        return a.item.name<b.item.name
    end)
    return index
end

local function matches(record,words)
    if words.id and record.item.id~=words.id then return false end
    if words.level and record.item.level~=words.level then return false end
    for _,word in ipairs(words) do
        if not record.search:find(word,1,true) then return false end
    end
    return true
end

function Loot:filter()
    local briefing=self.briefing
    if self.setting or briefing.tab~="loot" or not briefing.boss then return end
    local text=self.search:GetText()
    self.placeholder:SetShown(text=="")
    self.clear:SetShown(text~="")
    local words,results={},{}
    -- Accept raw IDs, item links and exact item levels. Plain text never
    -- becomes a Lua pattern, even when pasted from chat.
    local query=normalize(text)
    local linked=text:match("|Hitem:(%d+)")
    if linked then
        words.id=tonumber(linked)
    else
        query=query:gsub("item%s+level","ilvl"):gsub("item%s+id","item")
        query=query:gsub("ilvl%s*(%d+)",function(n) words.level=tonumber(n) return " " end)
        query=query:gsub("item%s*(%d+)",function(n) words.id=tonumber(n) return " " end)
        for word in query:gmatch("%S+") do
            if word:match("^%d%d%d%d%d+$") then words.id=tonumber(word)
            else words[#words+1]=word end
        end
    end
    for _,record in ipairs(catalog()) do
        local boss=record.item.boss
        if (self.all or boss==0 or boss==briefing.index) and matches(record,words) then
            results[#results+1]=record
        end
    end
    self.results=results
    self.count:SetText(#results==1 and "1 item" or #results.." items")
    self.empty:SetShown(#results==0)
    self.reset:SetShown(#results==0)
    self.rateLabel:SetShown(#results>0)
    self.footer:SetShown(#results>0)
    local pages=math.max(1,math.ceil(#results/self.perPage))
    briefing:setPageCount(pages)
    briefing:showPage(1)
end

local function setScope(self,all)
    self.all=all
    self.bossFill:SetShown(not all)
    self.raidFill:SetShown(all)
    self.boss.ecColor=K.color(all and normal or "ffe4ac")
    self.raid.ecColor=K.color(all and "ffe4ac" or normal)
    K.restyle(self.boss)
    K.restyle(self.raid)
    self:filter()
end

local function controls(self)
    local panel=self.frame
    local box=UI.child(panel,0,0,238,34)
    local rim=K.fill(box,"48535d")
    UI.rect(box,1,1,236,32,K.color("090c11"),"BACKGROUND",1)
    K.art(box,9,9,16,16,"UI/PickerSearch")
    self.placeholder=K.font(box,33,0,172,34,"Search loot",14,"a2afbd")
    local search=UI.child(box,31,1,175,32,"EditBox")
    self.search=search
    search.ecSearch=true
    search.ecName="Search loot"
    search:SetAutoFocus(false)
    search:SetMaxLetters(64)
    search:SetFont(UI.fontFile,14,"")
    search:SetTextInsets(2,2,1,1)
    search:SetTextColor(.98,.97,.93,1)
    search:SetJustifyH("LEFT")
    search:SetJustifyV("MIDDLE")
    search:EnableMouse(true)
    search:SetScript("OnTextChanged",function() self:filter() end)
    search:SetScript("OnEditFocusGained",function() UI.tint(rim,K.color("eac07e")) end)
    search:SetScript("OnEditFocusLost",function() UI.tint(rim,K.color("48535d")) end)
    search:SetScript("OnEscapePressed",function() search:SetText("") search:ClearFocus() end)
    search:SetScript("OnEnterPressed",function() search:ClearFocus() end)
    search:SetScript("OnArrowPressed",function(_,key)
        if key=="UP" or key=="DOWN" then self.briefing.wheel(nil,key=="UP" and 1 or -1) end
    end)
    local function clear() search:SetText("") search:SetFocus() end
    self.clear=K.link(box,206,1,31,32,"",clear)
    self.clear.ecName="Clear loot search"
    K.art(self.clear,8,9,14,14,"UI/Close")
    local scope=UI.child(panel,248,0,124,34)
    K.fill(scope,"10151b")
    self.boss=K.link(scope,0,0,62,34,"Boss",function() setScope(self,false) end,14)
    self.raid=K.link(scope,62,0,62,34,"Raid",function() setScope(self,true) end,14)
    self.boss.ecName="Loot for this boss"
    self.raid.ecName="Loot for all bosses"
    self.bossFill=K.fill(self.boss,"483921")
    self.raidFill=K.fill(self.raid,"483921")
    self.count=K.font(panel,1,36,79,22,"",13,normal)
    self.linkHint=K.font(panel,82,36,208,22,"",12,normal,"CENTER")
    self.rateLabel=K.font(panel,292,36,77,22,"Observed",13,normal,"RIGHT")
    UI.rect(panel,0,57,WIDTH,1,K.color("39414b"))
    self.empty=K.font(panel,0,100,WIDTH,24,"No matching loot",16,"e1d8c7","CENTER","bold")
    self.reset=K.link(panel,112,130,148,32,"Clear search",clear)
    self.footer=K.font(panel,0,0,WIDTH,22,"",12,normal,"CENTER")
end

local function footnote(r)
    local item=r.item
    if item.count then
        return string.format("Wowhead · %d drops in %d %s",item.count,item.sample,
            item.source==673725 and "chests" or "records")
    end
    if item.boss==0 then return "Requires the Undying Leaves quest." end
    return "Listed by Wowhead without a recorded drop."
end

local function clearHover(self)
    local row=self.hover
    if not row then return end
    self.hover,self.pending,self.pendingLink=nil,nil,nil
    row.glow:Hide()
    local win=self.briefing.win
    if win.tipOwner==row then win:hideTip() end
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
    self.footer:SetText("Wowhead samples · Hover for details")
end

local modifierNames={SHIFT="Shift",CTRL="Ctrl",ALT="Alt"}
local function updateLinkHint(self)
    local key=GetModifiedClick and GetModifiedClick("CHATLINK") or "SHIFT"
    local label=modifierNames[key]
    local supported=ChatFrameUtil and (ChatFrameUtil.LinkItem or ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
    self.linkHint:SetText(label and label.."-click to link in chat" or "")
    self.linkHint:SetShown(#self.results>0 and label~=nil and supported~=nil)
end

-- Use the full localized item hyperlink from the client. LinkItem inserts
-- at the cursor or opens an unsent draft. The addon never submits chat.
local function insertItem(self,record)
    local item=record.item
    local lookup=C_Item and C_Item.GetItemInfo or GetItemInfo
    local ok,_,link=pcall(lookup,item.id)
    if not ok or not EC.Roster.readable(link) or type(link)~="string"
        or tonumber(link:match("|Hitem:(%d+)"))~=item.id then
        self.footer:SetText("Item details unavailable. Try linking again.")
        return
    end
    local result
    if ChatFrameUtil and ChatFrameUtil.LinkItem then
        ok,result=pcall(ChatFrameUtil.LinkItem,item.id,link)
    else
        local insert=ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
        ok,result=pcall(insert,link)
    end
    if not ok or result==false then
        self.footer:SetText("Open chat and try linking again.")
    else
        self.footer:SetText(footnote(record))
    end
end

local function clickItem(self,row,button)
    if button~="LeftButton" then return end
    local pressed=row.pressedRecord
    row.pressedRecord=nil
    if not row.record or not row:IsVisible() or (pressed and pressed~=row.record) then return end
    if IsModifiedClick then
        if not IsModifiedClick("CHATLINK") then return end
    elseif not IsShiftKeyDown or not IsShiftKeyDown() then return end
    local item=row.record.item
    if self.pending==item.id and self.hover==row then
        -- First hover may still be fetching the link. Never deliver a late
        -- result into another edit box or a recycled row.
        if not GetCurrentKeyBoardFocus then
            self.footer:SetText("Item is loading. Try linking again.")
            return
        end
        self.pendingLink={focus=GetCurrentKeyBoardFocus(),expires=GetTime()+2}
        self.footer:SetText("Loading item link…")
        return
    end
    insertItem(self,row.record)
end

-- A link renders the client's own Classic tooltip, including current stats,
-- prerequisites and comparisons. Never append text to a shared game tooltip.
local function showLink(row,item)
    GameTooltip:SetOwner(row,"ANCHOR_LEFT")
    GameTooltip:SetHyperlink("item:"..item.id)
    GameTooltip:Show()
end

local function fallback(row,item,loading)
    local tip=GameTooltip
    if not tip or not tip.SetText or not tip.AddLine then return end
    local color=K.color(rarity[item.quality])
    tip:SetOwner(row,"ANCHOR_LEFT")
    tip:SetText(item.name,color[1],color[2],color[3])
    tip:AddLine(row.record.detail,.94,.93,.86)
    tip:AddLine(loading and "Loading item details…" or "Item "..item.id,.7,.75,.8)
    tip:Show()
end

local function enter(self,row)
    if not row.record then return end
    clearHover(self)
    local win=self.briefing.win
    win:hideTip()
    self.hover=row
    row.glow:Show()
    self.footer:SetText(footnote(row.record))
    local item=row.record.item
    if not GameTooltip or not GameTooltip.SetHyperlink or not GameTooltip.SetOwner then
        -- The standalone browser simulation has no client item cache.
        row.tipTitle=item.name
        row.tipDetail=row.record.detail.." · Item "..item.id
        win.tipOwner,win.tipDue=row,GetTime()
        return
    end
    if Loot.events and C_Item and C_Item.IsItemDataCachedByID and C_Item.RequestLoadItemDataByID then
        local ok,cached=pcall(C_Item.IsItemDataCachedByID,item.id)
        if ok and cached==false then
            self.pending=item.id
            fallback(row,item,true)
            if pcall(C_Item.RequestLoadItemDataByID,item.id) then return end
            self.pending=nil
        end
    end
    if not pcall(showLink,row,item) then fallback(row,item,false) end
end

function Loot.loaded(win,id,success)
    local self=win and win.briefing and win.briefing.loot
    if not self or not self.pending or not EC.Roster.readable(id) or self.pending~=id then return end
    local request=self.pendingLink
    self.pending,self.pendingLink=nil,nil
    local row=self.hover
    if not row or not row:IsVisible() or not row.record or row.record.item.id~=id
        or (GameTooltip.IsOwned and not GameTooltip:IsOwned(row)) then return end
    local loaded=EC.Roster.readable(success) and success
    if not loaded or not pcall(showLink,row,row.record.item) then
        fallback(row,row.record.item,false)
    end
    if request then
        if loaded and GetTime()<=request.expires and GetCurrentKeyBoardFocus()==request.focus then
            insertItem(self,row.record)
        else self.footer:SetText("Try linking the item again.") end
    end
end

local function createRow(self,i)
    local row=UI.child(self.frame,0,TOP-103+(i-1)*ROW,WIDTH,ROW,"Button")
    row.glow=K.fill(row,"ffffff13")
    row.glow:Hide()
    UI.rect(row,0,ROW-1,WIDTH,1,K.color("ffffff12"))
    -- Native FileDataIDs only. No downloaded item textures or substitute art.
    local left=GameTooltip and 37 or 2
    if GameTooltip then
        row.icon=row:CreateTexture(nil,"ARTWORK")
        row.icon:SetSize(28,28)
        row.icon:SetPoint("TOPLEFT",row,"TOPLEFT",2,-4)
        row.icon:SetTexCoord(.07,.93,.07,.93)
    end
    row.nameText=K.font(row,left,1,WIDTH-left-62,18,"",14,"ffffff","LEFT","bold")
    row.description=K.font(row,left,18,WIDTH-left-2,17,"",12,normal)
    row.rate=K.font(row,WIDTH-60,1,57,18,"",13,"e8dfc8","RIGHT")
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel",self.briefing.wheel)
    row:SetScript("OnEnter",function(btn) enter(self,btn) end)
    row:SetScript("OnLeave",function(btn) if self.hover==btn then clearHover(self) end end)
    row:SetScript("OnHide",row:GetScript("OnLeave"))
    row:SetScript("OnMouseDown",function(btn,button)
        -- Paging or a live boss change can reuse this button before release.
        if button=="LeftButton" then btn.pressedRecord=btn.record end
        self.search:ClearFocus()
    end)
    row:SetScript("OnClick",function(btn,key) clickItem(self,btn,key) end)
    self.rows[i]=row
    return row
end

local function fit(label,text,size)
    label:SetText(text)
    label:SetFont(UI.fontFile,size,"")
    while size>11 and label:GetUnboundedStringWidth()>label:GetWidth()-1 do
        size=size-1
        label:SetFont(UI.fontFile,size,"")
    end
end

function Loot:draw(page)
    local previous=self.hover
    clearHover(self)
    updateLinkHint(self)
    self.footer:SetText("Wowhead samples · Hover for details")
    local offset=(page-1)*self.perPage
    local n=math.min(self.perPage,#self.results-offset)
    for i=1,n do
        local row=self.rows[i] or createRow(self,i)
        local record=self.results[offset+i]
        local item=record.item
        row.record,row.ecName=record,item.name
        if row.icon then row.icon:SetTexture(item.icon) end
        UI.textColor(row.nameText,K.color(rarity[item.quality]))
        fit(row.nameText,item.name,14)
        fit(row.description,self.all and record.source.." · "..record.kind or record.detail,12)
        row.rate:SetText(record.rate)
        row:Show()
    end
    for i=n+1,#self.rows do
        self.rows[i].record=nil
        self.rows[i]:Hide()
    end
    -- The mouse can stay still while the wheel rebinds this same frame.
    if previous and previous.record and previous:IsVisible() and previous:IsMouseOver() then
        enter(self,previous)
    end
end

function Loot:blur()
    clearHover(self)
    self.search:ClearFocus()
end

function Loot:hide()
    self:blur()
    self.frame:Hide()
end

function Loot:show()
    local b=self.briefing
    local changed=self.index~=b.index
    self.frame:SetHeight(b.height-103)
    self.frame:Show()
    self.perPage=math.max(1,math.floor((b.height-TOP-32)/ROW))
    K.place(self.footer,self.frame,0,self.frame:GetHeight()-28)
    if changed and not self.all then
        self.setting=true
        self.search:SetText("")
        self.setting=nil
    end
    self.index=b.index
    local page=b.positions.loot
    setScope(self,self.all)
    if page and page>1 then b:showPage(page) end
end

function Loot.new(briefing)
    local self=setmetatable({briefing=briefing,rows={},all=false},Loot)
    self.frame=UI.child(briefing.body,20,103,WIDTH,1)
    self.frame:SetScript("OnHide",function() self:blur() end)
    controls(self)
    return self
end
