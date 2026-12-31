local _, EC = ...
local UI,K,H = EC.UI,EC.Kit,EC.Hyjal
local Briefing={}
Briefing.__index=Briefing
EC.Briefing=Briefing

local W,L,R=412,20,392
local C={
    bg=K.color("0b0c0e"), edge=K.color("35383b"), line=K.color("2b2f33"),
    title=K.color("f7ebd5"), gold=K.color("eac07e"), link=K.color("b5d3e9"),
    text=K.color("d9dee1"), muted=K.color("a1acb6"), rim=K.color("5c4c36"),
}
local tabs={
    {"moves","Abilities",9,76}, {"roles","Roles",89,54}, {"calls","Quick calls",147,88},
    {"loot","Loot",239,49}, {"notes","Private notes",292,111},
}
local roles={
    {"Tanks","GuideTank","95c7ef"}, {"Healers","GuideHealer","99d9aa"}, {"DPS","GuideDPS","ffae92"},
}

local function stroke(parent,color,x1,y1,x2,y2)
    local line=parent:CreateLine(nil,"ARTWORK")
    line:SetStartPoint("TOPLEFT",parent,x1,-y1)
    line:SetEndPoint("TOPLEFT",parent,x2,-y2)
    line:SetThickness(1.25)
    UI.tint(line,color)
end

local function wrap(self,text,width)
    local lines={}
    local function fits(s)
        self.probe:SetText(s)
        return self.probe:GetUnboundedStringWidth()<=width-3
    end
    for paragraph in (text:gsub("\r\n?","\n").."\n"):gmatch("(.-)\n") do
        local current=""
        for word in paragraph:gmatch("%S+") do
            local trial=current=="" and word or current.." "..word
            if current~="" and not fits(trial) then
                lines[#lines+1]=current
                current=""
                trial=word
            end
            if current~="" or fits(word) then
                current=trial
            else
                -- A pasted URL or long name in a note may span several lines.
                for ch in word:gmatch("[^\128-\191][\128-\191]*") do
                    if current~="" and not fits(current..ch) then
                        lines[#lines+1]=current
                        current=""
                    end
                    current=current..ch
                end
            end
        end
        lines[#lines+1]=current
    end
    return lines
end

-- The briefing is repainted only on a change of content or available space.
-- Reuse the display objects across bosses, tab changes and page turns.
local function label(self,x,y,width,height,text,color,size,bold)
    local pool=self.pool[bold and (size or 15) or "body"]
    pool.used=pool.used+1
    local f=pool[pool.used]
    if not f then
        f=K.font(self.body,x,y,width,height,"",size or 15,color,"LEFT",bold and "bold" or nil)
        pool[pool.used]=f
    end
    K.place(f,self.body,x,y)
    f:SetSize(width,height)
    UI.textColor(f,self.theme and color==C.gold and self.theme.accent or K.color(color))
    f:SetText(text)
    f:Show()
    return f
end

local function rule(self,y)
    local pool=self.pool.rules
    pool.used=pool.used+1
    local line=pool[pool.used]
    if not line then
        line=UI.rect(self.body,L,y,R-L,1,C.line)
        pool[pool.used]=line
    end
    K.place(line,self.body,L,y)
    UI.tint(line,self.theme and self.theme.divider or C.line)
    line:Show()
end

local function spell(self,y,row)
    local pool=self.icons
    pool.used=pool.used+1
    local b=pool[pool.used]
    if not b then
        b=EC.SpellIcons.new(self.win,self.body,33,C.rim,C.gold,self.wheel)
        b.icon=b.image
        pool[pool.used]=b
    end
    EC.SpellIcons.enableDrag(b,self.abilityRow)
    return EC.SpellIcons.place(b,L,y,row.spell,self.probe,row.title)
end

local function content(self)
    local rows,active,boss={},self.active,self.boss
    if self.tab=="moves" then
        local phase
        for _,move in ipairs(boss.moves) do
            local name,detail=move[1],move[2]
            if detail then
                local text=active.changes and active.changes[name] or detail
                local entry=H.spellIndex[boss.slug][name]
                local width=R-L-(entry.textOnly and 0 or 42)
                rows[#rows+1]={title=name,phase=phase,lines=wrap(self,text,width),spell=entry}
            else
                phase=name
            end
        end
    elseif self.tab=="roles" then
        for i,items in ipairs(active.roles) do
            local row={role=i,lines={},bullets={},extra=6*(#items-1)+4}
            for _,text in ipairs(items) do
                row.bullets[#row.lines+1]=true
                for _,s in ipairs(wrap(self,text,R-L-20)) do row.lines[#row.lines+1]=s end
            end
            rows[#rows+1]=row
        end
    elseif self.tab=="calls" then
        for _,call in ipairs(active.calls) do
            rows[#rows+1]={title=call[1],lines=wrap(self,call[2],R-L),draft=call[2]}
        end
        local message=self.warning~="" and self.warning or "No warning set."
        rows[#rows+1]={title="Raid warning",lines=wrap(self,message,R-L),warning=true,draft=self.warning}
    end
    return rows
end

local function paginate(self,capacity)
    local pages={{}}
    self.pages=pages
    if self.tab=="notes" then
        local note=self.note
        self.noteLines=wrap(self,note~="" and note or "Click to add a personal reminder.",R-L-26)
        self.perPage=math.max(1,math.floor((capacity-94)/21))
        for i=self.perPage+1,#self.noteLines,self.perPage do pages[#pages+1]={} end
        return
    end

    local rows=content(self)
    local gap=self.tab=="moves" and 15 or self.tab=="roles" and 32 or 26
    local leading,split=21,nil
    -- Tighten the gaps only if this keeps a list together on the shorter
    -- viewer panel. Divide long ungrouped lists into two balanced pages.
    if rows[1] and rows[1].phase then
        if capacity<390 then leading,gap=19,12 end
    else
        local fixed,lines=0,0
        for _,row in ipairs(rows) do
            fixed=fixed+23+(row.extra or 0)
            lines=lines+#row.lines
        end
        local breaks=math.max(1,#rows-1)
        local available=capacity-fixed
        local minGap=self.tab=="moves" and 10 or 14
        local fit=math.floor((available-minGap*breaks)/math.max(lines,1))
        if fit>=19 then
            leading=math.min(21,fit)
            gap=math.min(gap,math.floor((available-leading*lines)/breaks))
        elseif self.tab=="moves" then
            split=math.ceil(#rows/2)+1
        end
    end
    self.leading=leading
    for _,row in ipairs(rows) do row.height=23+#row.lines*leading+(row.extra or 0) end

    local page,used,phase=pages[1],0,nil
    for i,row in ipairs(rows) do
        local spacing=used>0 and gap or 0
        local heading=row.phase and row.phase~=phase
        local needed=row.height
        if heading then
            needed=needed+28
            -- Avoid splitting a named phase that would fit on a fresh page.
            local groupHeight=needed
            for j=i+1,#rows do
                if rows[j].phase~=row.phase then break end
                groupHeight=groupHeight+gap+rows[j].height
            end
            if groupHeight<=capacity then needed=groupHeight end
        end
        if used>0 and (used+spacing+needed>capacity or i==split and #pages==1) then
            page,used,spacing={},0,0
            pages[#pages+1]=page
            heading=row.phase~=nil
        end
        used=used+spacing
        if spacing>0 and self.tab~="moves" then row.rule=used-math.ceil(spacing/2) end
        if heading then
            row.heading=used
            used=used+28
        end
        row.y=used
        page[#page+1]=row
        phase=row.phase
        used=used+row.height
    end
end

local function draftButton(self,row,y)
    local pool=self.pool.drafts
    pool.used=pool.used+1
    local b=pool[pool.used]
    if not b then
        b=K.link(self.body,R-85,y,85,26,"Draft /rw",function(btn)
            local pressed=btn.pressed
            btn.pressed=nil
            if not btn:IsVisible() or self.tab~="calls" or (pressed and pressed~=btn.row) then return end
            self.win:draftWarning(btn.row.draft)
        end,14,C.link,"RIGHT")
        b:SetScript("OnMouseDown",function(btn) btn.pressed=btn.row end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",self.wheel)
        pool[pool.used]=b
    end
    b.row,b.ecName=row,"Draft /rw · "..row.title
    K.place(b,self.body,R-85,y-3)
    K.enabled(b,row.draft~="")
    b:Show()
end

local function drawRow(self,row)
    local x,y=L,self.start+row.y
    if row.rule then rule(self,self.start+row.rule) end
    if row.heading then label(self,L,self.start+row.heading,R-L,21,row.phase,C.gold,14,true) end
    if row.spell then EC.AbilityHover.row(self,row,L,y,R-L,row.height) end
    if row.role then
        local role=roles[row.role]
        local art=self.roleArt[row.role]
        K.place(art,self.body,L,y+2)
        art:Show()
        label(self,L+27,y,R-L-27,23,role[1],role[3],16,true)
        x,y=L+20,y+27
    else
        if row.spell and spell(self,y+2,row) then x=L+42 end
        local reserve=row.warning and 230 or row.draft and 92 or 0
        label(self,x,y,R-x-reserve,20,row.title,C.gold,15,true)
        if row.draft then draftButton(self,row,y) end
        y=y+23
    end
    for i,text in ipairs(row.lines) do
        if row.bullets and row.bullets[i] then
            if i>1 then y=y+6 end
            label(self,L+2,y,14,self.leading,"•",C.muted)
        end
        label(self,x,y,R-x,self.leading,text,C.text)
        y=y+self.leading
    end
end

local function drawNote(self)
    local first=1+(self.page-1)*self.perPage
    local last=math.min(first+self.perPage-1,#self.noteLines)
    local y=self.start
    label(self,L,y,R-L,22,"Private notes for "..self.boss.n,C.gold,14,true)
    local height=math.max(150,26+21*(last-first+1))
    K.place(self.notes,self.body,L,y+30)
    self.notes:SetHeight(height)
    K.place(self.noteRim,self.body,L,y+30)
    self.noteRim:SetHeight(height)
    K.place(self.noteFill,self.body,L+1,y+31)
    self.noteFill:SetHeight(height-2)
    K.place(self.editNote,self.body,L,y+height+37)
    K.place(self.notePrivacy,self.body,L+105,y+height+37)
    -- Notes are local plain text. Escape the game's formatting delimiter.
    for i=first,last do
        local s=self.noteLines[i]:gsub("|","||")
        label(self,L+13,y+43+(i-first)*21,R-L-26,21,s,self.note~="" and C.text or C.muted)
    end
end

function Briefing:setPageCount(n)
    self.pageCount=n
    self.pagePrev:SetShown(n>1)
    self.pageNext:SetShown(n>1)
    self.pageLabel:SetShown(n>1)
end

function Briefing:showPage(n)
    EC.AbilityHover.reset(self)
    if not self.boss then return end
    self.page=math.max(1,math.min(n,self.pageCount))
    self.positions[self.tab]=self.page
    self.pageLabel:SetText(string.format("%d / %d",self.page,self.pageCount))
    K.enabled(self.pagePrev,self.page>1)
    K.enabled(self.pageNext,self.page<self.pageCount)
    for _,pool in pairs(self.pool) do pool.used=0 end
    for _,art in ipairs(self.roleArt) do art:Hide() end
    self.adviceLines={}
    if self.tab=="moves" then
        for i,text in ipairs(self.prep) do label(self,L,133+(i-1)*21,R-L,21,text,C.text) end
        rule(self,self.start-17)
    elseif self.tab=="notes" and self.adviceView then
        for i,text in ipairs(self.adviceWrap) do
            self.adviceLines[i]=label(self,L,133+(i-1)*21,R-L,21,text,C.text)
        end
        rule(self,self.start-17)
    end
    local warningY
    if self.tab=="loot" then
        self.loot:draw(self.page)
    elseif self.tab=="notes" then
        drawNote(self)
    else
        for _,row in ipairs(self.pages[self.page]) do
            drawRow(self,row)
            if row.warning then warningY=self.start+row.y-5 end
        end
    end
    self.editWarning:SetShown(warningY~=nil)
    self.copyWarning:SetShown(warningY~=nil)
    if warningY then
        K.place(self.editWarning,self.body,R-222,warningY)
        K.place(self.copyWarning,self.body,R-156,warningY)
    end
    self.iconCount=self.icons.used
    for _,pool in pairs(self.pool) do
        for i=pool.used+1,#pool do pool[i]:Hide() end
    end
end

function Briefing:refresh(index,small,tab)
    local boss=H.encounters[index]
    small=not not (boss and boss.small and small)
    tab=tab and self.tabs[tab] and tab or self.tab
    local height=math.floor(self.root:GetHeight()+.5)
    local note=boss and self.win.app.db.notes[index] or ""
    local warning=boss and tab=="calls" and self.win:warningText(index,small) or ""
    local room=boss and H.roomPlans[index]
    local views=room and (small and room.small or room.views)
    local view=views and views[1]
    if self.height==height and self.boss==boss and self.small==small and self.tab==tab
        and self.note==note and self.warning==warning and self.adviceView==view then return end
    if self.boss~=boss or self.small~=small then self.positions={} end
    self.index,self.small,self.tab,self.boss=index,small,tab,boss
    local p=EC.Themes[index]
    if p and self.theme~=p then
        self.theme=p
        UI.tint(self.back,p.base)
        self.wash:SetVertexColor(p.side[1],p.side[2],p.side[3])
        UI.tint(self.edge,p.rule)
        UI.tint(self.tabsRule,p.divider)
        UI.textColor(self.title,p.title)
        UI.textColor(self.adviceTitle,p.accent)
    end
    self.note,self.warning,self.height=note,warning,height
    self.adviceView,self.adviceText=view,view and view[2] or ""
    self.adviceLines={}
    self.adviceTitle:SetShown(tab=="notes" and view~=nil)
    self.beforePull:SetShown(tab=="moves")
    self.edge:SetHeight(height)
    self.body:SetHeight(height)
    self.body:SetShown(boss~=nil)
    self.empty:SetShown(boss==nil)
    for key,b in pairs(self.tabs) do
        b.active=key==tab
        b.ecColor=b.active and (p and p.accent or C.gold) or (p and p.link or C.link)
        UI.tint(b.bar,p and p.accent or C.gold)
        b.bar:SetShown(b.active)
        K.enabled(b,boss~=nil)
    end
    self.active=boss and (small and boss.small or boss)
    if self.active and tab~="loot" then
        self.prep=wrap(self,self.active.prep,R-L)
        self.start=107
        if tab=="moves" then
            self.start=133+#self.prep*21+33
        elseif tab=="notes" and view then
            self.adviceWrap=wrap(self,self.adviceText,R-L)
            self.start=133+#self.adviceWrap*21+33
        end
        paginate(self,height-self.start-16)
    else
        self.pages={{}}
        self.page,self.iconCount,self.prep=1,0,{}
    end
    self.notes:SetShown(tab=="notes")
    self.noteRim:SetShown(tab=="notes")
    self.noteFill:SetShown(tab=="notes")
    self.editNote:SetShown(tab=="notes")
    self.notePrivacy:SetShown(tab=="notes")
    if tab=="loot" and boss then
        self.loot=self.loot or EC.Loot.new(self)
        self.loot:show()
    else
        if self.loot then self.loot:hide() end
        self:setPageCount(#self.pages)
        self:showPage(self.positions[tab] or 1)
    end
end

local function iconButton(parent,x,width,name,fn)
    local button=K.link(parent,x,11,width,34,"",fn)
    button.ecName=name
    local hover=K.fill(button,"ffffff10")
    hover:Hide()
    button:SetScript("OnEnter",function(b) hover:SetShown(b:IsEnabled()) end)
    button:SetScript("OnLeave",function() hover:Hide() end)
    return button
end

local function header(self)
    local root=self.root
    self.back=K.fill(root,C.bg,"BACKGROUND",-2)
    self.wash=EC.Themes.wash(root,"Side",-1)
    self.edge=UI.rect(root,0,0,1,root:GetHeight(),C.edge)
    self.title=K.font(root,L,12,164,32,"Briefing",24,C.title,"LEFT","title")
    local close=iconButton(root,362,34,"Collapse briefing",function() self.win:toggleBriefing() end)
    self.collapse=close
    for _,p in ipairs({{10,11,24,11},{24,11,24,23},{24,23,10,23},{10,23,10,11},
        {19,11,19,23},{13,15,15,17},{15,17,13,19}}) do
        stroke(close,C.link,p[1],p[2],p[3],p[4])
    end
    local function pager(x,delta,name,icon)
        local b=iconButton(root,x,32,name,function() self:showPage(self.page+delta) end)
        K.art(b,7,8,18,18,"UI/"..icon)
        return b
    end
    self.pagePrev=pager(222,-1,"Previous briefing page","Prev")
    self.pageLabel=K.font(root,254,11,54,34,"",13,C.muted,"CENTER")
    self.pageNext=pager(308,1,"Next briefing page","Next")
    self.tabsRule=UI.rect(root,1,91,W-1,1,C.line)
    for _,item in ipairs(tabs) do
        local key,name,x,w=item[1],item[2],item[3],item[4]
        local b=K.link(root,x,48,w,44,name,function()
            self:refresh(self.index,self.small,key)
        end,14,C.link)
        b.bar=UI.rect(b,0,42,w,2,C.gold)
        self.tabs[key]=b
    end
    self.empty=K.font(root,L,109,R-L,24,"Select a boss to view its briefing.",15,C.muted)
end

local function actions(self)
    local body,win=self.body,self.win
    self.beforePull=UI.child(body,L,107,R-L,21)
    local flag=UI.child(self.beforePull,0,3,16,16)
    for _,p in ipairs({{3,15,3,2},{3,3,6,2},{6,2,10,4},{10,4,13,3},
        {13,3,13,10},{13,10,10,11},{10,11,6,9},{6,9,3,10}}) do
        stroke(flag,C.title,p[1],p[2],p[3],p[4])
    end
    K.font(self.beforePull,24,0,190,21,"Before pull",14,C.title,"LEFT","bold")
    self.adviceTitle=K.font(body,L,107,R-L,21,"Positioning",14,C.gold,"LEFT","bold")
    self.editWarning=K.link(body,R-222,102,55,31,"Edit",function()
        win:editWarning(self.index,self.small)
    end,14,C.link,"RIGHT")
    self.editWarning.ecName="Edit /rw"
    K.art(self.editWarning,4,7,17,17,"UI/Pencil")
    self.copyWarning=K.link(body,R-156,102,60,31,"Copy",function()
        win:copyWarning(self.index,self.small)
    end,14,C.link,"RIGHT")
    self.copyWarning.ecName="Copy /rw"
    K.art(self.copyWarning,4,7,17,17,"UI/Copy")
    local function edit()
        local id=self.index
        win:dialog("Private notes · "..self.boss.n,self.note,512,function(text)
            win.app.db.notes[id]=text
            if self.index==id then
                self.positions.notes=1
                self:refresh(id,self.small)
            end
        end,true)
        win.dialogHint:SetText("Only you can see these notes. Saved to this character.")
    end
    self.notes=UI.child(body,L,0,R-L,150,"Button")
    self.notes.ecName="Private notes"
    local rim=UI.rect(body,L,0,R-L,150,K.color("43464a"))
    self.noteRim=rim
    self.noteFill=UI.rect(body,L+1,1,R-L-2,148,K.color("050608"),"BACKGROUND",1)
    self.notes:SetScript("OnClick",edit)
    self.notes:SetScript("OnEnter",function() UI.tint(rim,C.gold) end)
    self.notes:SetScript("OnLeave",function() UI.tint(rim,K.color("43464a")) end)
    self.notes:EnableMouseWheel(true)
    self.notes:SetScript("OnMouseWheel",self.wheel)
    self.editNote=K.link(body,L,0,100,30,"Edit notes",edit,14,C.link,"LEFT")
    self.notePrivacy=K.font(body,L+105,0,R-L-105,30,"Only you can see these notes.",14,C.muted,"RIGHT")
end

function Briefing.new(win,parent)
    local self=setmetatable({win=win,root=parent,tabs={},tab="moves",page=1,
        positions={},roleArt={},pool={body={},[14]={},[15]={},[16]={},rules={},icons={},drafts={}}},Briefing)
    self.icons=self.pool.icons
    header(self)
    self.body=UI.child(parent,0,0,W,parent:GetHeight())
    self.wheel=function(_,direction)
        local nextPage=self.page+(direction>0 and -1 or 1)
        if nextPage>=1 and nextPage<=self.pageCount then self:showPage(nextPage) end
    end
    self.body:EnableMouseWheel(true)
    self.body:SetScript("OnMouseWheel",self.wheel)
    self.probe=K.font(self.body,0,0,W,22,"",15,C.text)
    self.probe:Hide()
    for i,role in ipairs(roles) do
        self.roleArt[i]=K.art(self.body,L,0,19,19,"UI/"..role[2])
        UI.roleIcon(self.roleArt[i],("thd"):sub(i,i))
    end
    actions(self)
    self:refresh(nil)
    return self
end
