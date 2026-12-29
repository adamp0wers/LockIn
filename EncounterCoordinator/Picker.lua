-- Raid selection and search are local until the user opens an encounter.
local _,EC=...
local K,UI,P,C=EC.Kit,EC.UI,EC.Portraits,EC.Catalog
local Picker={}
EC.Picker=Picker

local modes={"gallery","list","spotlight"}
local labels={gallery="Gallery",list="List",spotlight="Spotlight"}
local CAPACITY=13
local dark=K.color("0b0d12")
local gold=K.color("ffdc91")
local mint=K.color("85efcc")
local dim=K.color("98a4b6")
local ink=K.color("eeeef2")
local border=K.color("35363e")
local blank={}
local function place(t,p,x,y,w,h)
    K.place(t,p,x,y)
    t:SetSize(w,h)
end
local function tint(t,c)
    t:SetVertexColor(c[1],c[2],c[3])
end
local function fit(f,text,wide,size,minimum)
    f:SetText(text or "")
    f:SetFont(UI.fontFile,size,"")
    f:SetWidth(wide)
    local actual=f:GetUnboundedStringWidth()
    if actual>wide then
        f:SetFont(UI.fontFile,math.max(minimum or 13,math.floor(size*wide/actual)),"")
    end
end
local function glyph(p,x,y,size,key,c)
    local t=K.art(p,x,y,size,size,"UI/"..key,"ARTWORK",3)
    tint(t,c or dim)
    return t
end
local function portrait(t,p,x,y,s,display)
    place(t,p,x,y,s,s)
    place(t.ring,p,x,y,s,s)
    P.paint(t,display)
    t:Show()
    t.ring:SetShown(t.ecHasPortrait)
end
-- The gold check marks the open map. Use a mouse-transparent child above
-- the text for kills, measuring the actual fitted name after each reflow.
local function strike(parent,large)
    local r=UI.child(parent,0,0,1,large and 4 or 3)
    r:EnableMouse(false)
    K.fill(r,"030608a8")
    r.ink=UI.rect(r,0,0,1,large and 3 or 2,K.color("9cdec9"),"ARTWORK")
    r:Hide()
    return r
end
local function killed(d,item)
    return d.progress and d.progress.states[item]==true or false
end
local function status(row,done,label,center)
    local line=row.defeated
    if done then
        local w=math.ceil(math.min(label:GetWidth(),label:GetUnboundedStringWidth()))+6
        line:ClearAllPoints()
        if center then line:SetPoint("CENTER",label,"CENTER",0,-1)
        else line:SetPoint("LEFT",label,"LEFT",-3,-1) end
        line:SetWidth(w)
        line.ink:SetWidth(w)
    end
    line:SetShown(done)
    label:SetAlpha(done and .74 or 1)
    row.portrait:SetAlpha(done and .62 or 1)
    row.portrait.ring:SetAlpha(done and .67 or 1)
end
local function button(p,name,w,h,callback)
    local b=UI.child(p,0,0,w,h,"Button")
    b.ecName=name
    b:SetScript("OnClick",callback)
    return b
end
local function tool(p,name,key,size,callback)
    local b=button(p,name,38,38,callback)
    b.lit=K.fill(b,"27242a")
    b.image=glyph(b,(38-size)/2,(38-size)/2,size,key)
    b.lit:Hide()
    b:SetScript("OnEnter",function() b.lit:Show() tint(b.image,gold) end)
    b:SetScript("OnLeave",function() b.lit:Hide() tint(b.image,dim) end)
    return b
end
local function current(d,item)
    return item.raid==C.raids[1] and d.win.boss==item.index
end
local function choose(d,item)
    if not item or not d:IsVisible() or not d.win.frame:IsVisible() then return end
    d.win:menuHide()
    item.raid.open(d.win,item.index)
end

-- Arena textures are cropped, without stretching the circle into an oval.
local function landscape(p)
    local art=K.art(p,0,0,1,1,"Arenas/01","BACKGROUND",1)
    local shade=K.art(p,0,0,1,1,"UI/PickerShade","BACKGROUND",2)
    return art,shade
end
local function paint(p,item,w,h)
    local art,shade=p.art,p.shade
    local theme=item.theme or blank
    art:SetShown(item.arena~=nil)
    shade:Show()
    if item.arena then
        place(art,p,2,2,w-4,h-4)
        art:SetTexture(K.asset(item.arena))
        local ratio=(w-4)/(h-4)
        local u,v=math.min(.5,.5*ratio/1.78),math.min(.5,.5*1.78/ratio)
        art:SetTexCoord(.5-u,.5+u,.5-v,.5+v)
    end
    place(shade,p,2,2,w-4,h-4)
    tint(shade,theme.base or dark)
end

local function decorate(d,row)
    local item=row.item
    if not item then return end
    local theme=item.theme or blank
    local chosen=current(d,item)
    local focused=d.selected==row.slot
    local isCard=d.mode=="gallery"
    local accent=theme.accent or gold
    UI.tint(row.edge,focused and gold or chosen and K.color("bf8f55") or isCard and theme.rule or K.color("181a21"))
    UI.tint(row.bg,focused and K.color("29231c") or chosen and K.color("241e1a")
        or isCard and (theme.light or dark) or row.slot%2==0 and K.color("101319") or K.color("0c0f15"))
    row.art:SetAlpha(killed(d,item) and (focused and .63 or .37) or focused and .93 or .65)
    UI.textColor(row.num,focused and gold or isCard and ink or dim)
    UI.textColor(row.caption,(focused or chosen) and gold or ink)
    UI.textColor(row.meta,isCard and accent or dim)
    row.tick:SetShown(chosen)
    row.mark:SetShown(chosen)
    row.flag:SetShown(focused)
    UI.tint(row.flag,focused and gold or accent)
end

local function feature(d,item)
    local h=d.hero
    if not item or d.mode~="spotlight" then h:Hide() return end
    local w,height=h:GetWidth(),h:GetHeight()
    local t=item.theme or blank
    h:Show()
    UI.tint(h.fill,t.light or dark)
    paint(h,item,w,height)
    h.art:SetAlpha(killed(d,item) and .56 or .84)
    local shift=math.max(0,517-height)
    local size=math.min(199,math.floor(w*.45))-math.floor(shift/2)
    local x=math.floor((w-size)/2)
    local top=58-math.ceil(shift/2)
    portrait(h.portrait,h,x,top,size,item.display)
    place(h.line,h,math.floor(w/2)-142,282-shift,284,5)
    place(h.crest,h,math.floor(w/2)-24,276-shift,48,16)
    place(h.title,h,16,298-shift,w-32,47)
    fit(h.title,item.name,w-32,34,20)
    status(h,killed(d,item),h.title,true)
    place(h.wing,h,22,344-shift,w-44,26)
    local location=item.wing or item.raid.name
    if item.location and item.location~=location then location=location.."  ·  "..item.location end
    fit(h.wing,location,w-44,16,12)
    UI.textColor(h.wing,t.accent or gold)
    place(h.index,h,15,14,w-30,24)
    h.index:SetText(item.raid.name.."   /   "..string.format("%02d",item.index))
    local n=0
    local spells=item.raid==C.raids[1] and EC.Hyjal.spellIndex[item.data.slug]
    if spells then
        for _,m in ipairs(item.data.moves) do
            if n==7 then break end
            if m[2] and spells[m[1]] and EC.SpellIcons.set(h.icons[n+1],spells[m[1]]) then n=n+1 end
        end
    end
    for i=1,#h.icons do
        local icon=h.icons[i]
        if i<=n then place(icon,h,math.floor((w-40*n+8)/2)+(i-1)*40,height-128,32,32)
        else icon:Hide() end
    end
    place(h.go,h,math.floor((w-188)/2),height-70,188,44)
end

local function highlight(d,slot)
    local prev=d.selected
    d.selected=slot
    if d.rows[prev] then decorate(d,d.rows[prev]) end
    if d.rows[slot] then decorate(d,d.rows[slot]) end
    if prev~=slot then feature(d,d.items[slot]) end
end

local function makeRow(d,i)
    local b=button(d.panel,"",1,1,function() choose(d,d.items[i]) end)
    b.slot=i
    b.edge=K.fill(b,border,"BACKGROUND",-2)
    b.bg=UI.rect(b,1,1,1,1,dark,"BACKGROUND",-1)
    b.art,b.shade=landscape(b)
    b.portrait=P.frame(b,0,0,36)
    b.portrait:SetDrawLayer("ARTWORK",1)
    b.portrait.ring:SetDrawLayer("ARTWORK",2)
    b.caption=K.font(b,0,0,1,1,"",18,ink,"LEFT","bold")
    b.meta=K.font(b,0,0,1,1,"",14,dim)
    b.num=K.font(b,0,0,1,1,"",14,dim,"CENTER","bold")
    b.numberBG=UI.rect(b,0,0,1,1,K.color("05070aca"),"BORDER")
    b.flag=UI.rect(b,0,0,1,1,gold,"OVERLAY",2)
    b.mark=K.art(b,0,0,24,24,"UI/UnitDot","ARTWORK",2)
    tint(b.mark,K.color("282014"))
    b.tick=glyph(b,0,0,17,"PickerCheck",gold)
    b.defeated=strike(b)
    b:SetScript("OnEnter",function() if b.item and b:IsVisible() then highlight(d,i) end end)
    return b
end

local function layoutRow(d,i,x,y,w,h)
    local b=d.rows[i]
    local item=d.items[i]
    b.item=item
    b.ecName=string.format("%02d    %s",item.index,item.name)
    b.num:SetText(string.format("%02d",item.index))
    place(b,d.panel,x,y,w,h)
    b.bg:SetSize(w-2,h-2)
    local card=d.mode=="gallery"
    local spot=d.mode=="spotlight"
    local done=killed(d,item)
    b.numberBG:SetShown(card)
    local info=(d.raid or #C.raids==1) and item.wing or item.raid.name
    if card then
        paint(b,item,w,h)
        place(b.flag,b,2,h-4,w-4,2)
        place(b.numberBG,b,9,9,33,23)
        place(b.num,b,9,8,33,24)
        b.num:SetFont(UI.fontFile,14,"")
        local side=math.min(h-67,131)
        portrait(b.portrait,b,math.floor((w-side)/2),math.floor((h-side-49)/2),side,item.display)
        place(b.caption,b,8,h-57,w-16,30)
        b.caption:SetJustifyH("CENTER")
        fit(b.caption,item.name,w-16,22,13)
        place(b.meta,b,6,h-29,w-12,22)
        b.meta:SetJustifyH("CENTER")
        fit(b.meta,info,w-12,15)
        place(b.mark,b,w-34,8,25,25)
        place(b.tick,b,w-30,12,17,17)
    else
        b.art:Hide()
        b.shade:Hide()
        place(b.flag,b,0,0,3,h)
        place(b.num,b,12,0,34,h)
        b.num:SetFont(UI.fontFile,14,"")
        local side=h-4
        portrait(b.portrait,b,54,2,side,item.display)
        local start=54+side+13
        local wide=spot and w-start-48 or w-start-240
        place(b.caption,b,start,0,wide,h)
        b.caption:SetJustifyH("LEFT")
        fit(b.caption,item.name,wide,spot and 18 or 17,13)
        place(b.meta,b,w-222,0,170,h)
        b.meta:SetJustifyH("RIGHT")
        fit(b.meta,info,170,15)
        place(b.mark,b,w-38,math.floor((h-24)/2),24,24)
        place(b.tick,b,w-34,math.floor((h-24)/2)+4,16,16)
    end
    status(b,done,b.caption,card)
    b.meta:SetShown(not spot)
    decorate(d,b)
    b:Show()
end

local function segment(d,key,x)
    local b=d.tabs[key]
    local selected=d.mode==key
    local c=selected and gold or b.hot and ink or dim
    UI.tint(b.bg,K.color(selected and "31271a" or b.hot and "20232b" or "101217"))
    b.bar:SetShown(selected)
    tint(b.image,c)
    UI.textColor(b.caption,c)
    if x then
        K.place(b,d.panel,x,16)
        return x+b:GetWidth()+2
    end
end

local function layout(d)
    local panel,win=d.panel,d.win
    local list=d.mode=="list"
    local spot=d.mode=="spotlight"
    local width=list and 756 or math.min(win.width-48,spot and 1160 or 1350)
    local count=#d.items
    local height=list and 614 or 623
    local top=list and math.min(64,win.height-height-9) or math.floor((win.height-height)/2)
    -- Keep the search box fixed while the results contract underneath it.
    local multi=#d.results>CAPACITY
    local footer=multi and 36 or 0
    if count==0 then height=list and 307 or 267
    elseif list then height=math.min(height,143+count*36+footer)
    elseif not spot and count<=4 then height=316+footer
    elseif not spot and count<=10 then height=526+footer end
    place(panel,d,list and 22 or math.floor((win.width-width)/2),top,width,height)
    d:SetSize(win.width,win.height)
    d.boss,d.layoutWidth,d.layoutHeight=win.boss,win.width,win.height
    d.inner:SetSize(width-4,height-4)
    d.top:SetSize(width-4,list and 116 or 74)
    place(d.line,panel,2,list and 116 or 74,width-4,1)
    place(d.close,panel,width-51,18,38,38)
    local left=width-386
    for _,key in ipairs(modes) do left=segment(d,key,left) end
    local sx,sy,sw=list and 16 or 257,list and 65 or 16,list and width-32 or width-658
    place(d.searchBar,panel,sx,sy,sw,43)
    d.searchBar.inside:SetSize(sw-2,41)
    place(d.search,d.searchBar,43,3,sw-85,37)
    place(d.clear,d.searchBar,sw-40,3,38,38)
    place(d.placeholder,d.searchBar,45,0,sw-87,43)
    fit(d.placeholder,"Search bosses, raids or abilities",sw-87,17,13)
    d.pages:SetShown(multi)
    if multi then
        place(d.pages,panel,width-184,height-48,166,40)
        d.pages.label:SetText(d.page.." / "..math.ceil(#d.results/CAPACITY))
        K.enabled(d.previous,d.page>1)
        K.enabled(d.next,d.page*CAPACITY<#d.results)
    end
    local inset=list and 15 or 18
    local y=list and 128 or 88
    local area=height-y-inset-footer
    local full=width-2*inset
    local heroWidth=math.floor(full*.52)
    place(d.hero,panel,inset,y,heroWidth,area)
    local col=0
    local bands=count<=4 and 1 or count<=10 and 2 or 3
    local cols=math.max(1,math.ceil(count/bands))
    local extra=cols*bands-count
    local gh=math.floor((area-10*(bands-1))/bands)
    local rowH=list and math.min(36,math.floor(area/math.max(1,count))) or math.floor(area/CAPACITY)
    local rowsWidth=spot and full-heroWidth-15 or full
    local rx=spot and inset+heroWidth+15 or inset
    for i=1,CAPACITY do
        local b=d.rows[i]
        if i>count then b.item=nil b:Hide()
        elseif d.mode=="gallery" then
            -- Widen the bookends on a full page. Filtered pages retain
            -- reading order and use a balanced grid for short result sets.
            local wide=(extra>=1 and i==1) or (extra==2 and i==count)
            local span=wide and 2 or 1
            local unit=(full+10)/cols
            local row=math.floor(col/cols)
            local gx=math.floor((col%cols)*unit)
            local right=math.floor((col%cols+span)*unit)-10
            layoutRow(d,i,inset+gx,y+row*(gh+10),right-gx,gh)
            col=col+span
        else
            layoutRow(d,i,rx,y+(i-1)*rowH,rowsWidth,rowH-1)
        end
    end
    d.empty:SetShown(count==0)
    place(d.empty,panel,0,y+math.floor(area/2)-52,width,38)
    place(d.reset,panel,math.floor(width/2)-84,y+math.floor(area/2)+6,168,39)
    d.reset:SetShown(count==0)
    d.placeholder:SetShown(d.search:GetText()=="")
    d.clear:SetShown(d.search:GetText()~="")
    local progress=d.progress
    local show=progress and (d.raid==progress.raid or not d.raid and #C.raids==1)
    local heading=d.raidButton.caption
    place(heading,d.raidButton,45,show and -1 or 0,158,show and 26 or 43)
    fit(heading,d.raid and d.raid.name or "All raids",158,show and 20 or 22)
    d.raidCount:SetShown(not not show)
    if show then
        local total=progress.known==#progress.raid.items and " of "..progress.known or ""
        fit(d.raidCount,progress.count..total.." defeated",158,14,12)
    else d.raidCount:SetText("") end
    feature(d,d.items[d.selected])
end

local function page(d,n,focus)
    d.page=math.max(1,math.min(n,math.ceil(#d.results/CAPACITY)))
    d.items={}
    local start=(d.page-1)*CAPACITY
    for i=1,CAPACITY do d.items[i]=d.results[start+i] end
    d.selected=math.max(1,math.min(focus or 1,#d.items))
    layout(d)
end

local function filter(d)
    local text=d.search:GetText()
    d.results=C.search(text,d.raid and d.raid.id)
    local idx=1
    if not text:find("%S") then
        for i,item in ipairs(d.results) do
            if current(d,item) then idx=i break end
        end
    end
    page(d,math.ceil(idx/CAPACITY),(idx-1)%CAPACITY+1)
end

local function cycle(d,amount)
    if not d:IsShown() or #d.results==0 then return end
    local pos=((d.page-1)*CAPACITY+d.selected-1+amount)%#d.results+1
    local slot=(pos-1)%CAPACITY+1
    local dest=math.ceil(pos/CAPACITY)
    if dest~=d.page then page(d,dest,slot) else highlight(d,slot) end
end

local function switch(d,key)
    if not labels[key] then return end
    d.mode=key
    d.win.app.db.pickerStyle=key
    d.raidMenu:Hide()
    layout(d)
    d.search:SetFocus()
end

local function raidMenu(d)
    local overlay=button(d,"Close raid list",1,1,function()
        d.raidMenu:Hide()
        d.search:SetFocus()
    end)
    d.raidMenu=overlay
    overlay:SetAllPoints(d)
    overlay:SetFrameLevel(d:GetFrameLevel()+12)
    local frame=UI.child(overlay,0,0,252,40)
    overlay.panel=frame
    K.fill(frame,"a28b5d")
    overlay.buttons={}
    overlay.offset=0
    local function fill()
        local options=math.min(10,#C.raids+1)
        frame:SetHeight(2+options*41)
        for i=1,options do
            local row=overlay.buttons[i]
            if not row then
                row=button(frame,"",250,41,function(b)
                    d.raid=b.raid
                    overlay:Hide()
                    filter(d)
                    d.search:SetFocus()
                end)
                K.place(row,frame,1,1+(i-1)*41)
                row.bg=K.fill(row,"101218")
                row.nameText=K.font(row,12,0,218,41,"",16,ink)
                row.tick=glyph(row,218,12,17,"PickerCheck",gold)
                row:SetScript("OnEnter",function() UI.tint(row.bg,K.color("302719")) end)
                row:SetScript("OnLeave",function() UI.tint(row.bg,K.color("101218")) end)
                overlay.buttons[i]=row
            end
            local raid=C.raids[overlay.offset+i-1]
            row.raid=raid
            row.ecName=raid and raid.name or "All raids"
            fit(row.nameText,row.ecName,204,17)
            UI.tint(row.bg,K.color("101218"))
            row.tick:SetShown(d.raid==raid)
            row:Show()
        end
    end
    overlay:EnableMouseWheel(true)
    overlay:SetScript("OnMouseWheel",function(_,delta)
        overlay.offset=math.max(0,math.min(#C.raids-9,overlay.offset+(delta>0 and -1 or 1)))
        fill()
    end)
    overlay:SetScript("OnShow",function()
        -- Keep the EditBox in view so Escape dismisses just this submenu.
        K.place(frame,d.raidButton,0,d.mode=="list" and 96 or 47)
        fill()
    end)
    overlay:Hide()
end

local function makeHero(d)
    local h=UI.child(d.panel,0,0,480,512)
    h.fill=K.fill(h,dark)
    h.art,h.shade=landscape(h)
    h.index=K.font(h,0,0,1,24,"",15,"ffe6b5","CENTER","bold")
    h.portrait=P.frame(h,0,0,170)
    h.defeated=strike(h,true)
    h.line=K.art(h,0,0,1,1,"UI/BossLine")
    h.crest=K.art(h,0,0,1,1,"UI/BossCrest")
    h.title=K.font(h,0,0,1,42,"",34,"ffe3a6","CENTER","bold")
    h.wing=K.font(h,0,0,1,23,"",16,dim,"CENTER")
    h.icons={}
    for i=1,7 do h.icons[i]=h:CreateTexture(nil,"ARTWORK",nil,3) end
    h.go=K.cta(h,0,0,188,44,"Open map",function() choose(d,d.items[d.selected]) end)
    return h
end

local function makePicker(win)
    local d=button(win.content,"Dismiss menu",win.width,win.height,function() win:menuHide() end)
    d:Hide()
    d:SetFrameLevel(win.content:GetFrameLevel()+28)
    d:SetPoint("TOPLEFT",win.content,"TOPLEFT",0,0)
    d.win,d.rows,d.tabs=win,{},{}
    K.fill(d,"010207bf")
    local p=UI.child(d,0,0,1020,620)
    p:EnableMouse(true)
    d.panel=p
    K.fill(p,"826b41","BACKGROUND",-5)
    d.inner=UI.rect(p,2,2,1,1,K.color("090b0f"),"BACKGROUND",-3)
    d.top=UI.rect(p,2,2,1,1,K.color("15151b"),"BACKGROUND",-1)
    d.line=UI.rect(p,2,74,1,1,K.color("554631"),"BACKGROUND",0)
    d.close=tool(p,"Close picker","Close",20,function() win:menuHide() end)
    local raid=button(p,"Choose raid",228,43,function()
        d.raidMenu:SetShown(not d.raidMenu:IsShown())
    end)
    d.raidButton=raid
    K.place(raid,p,16,16)
    d.raidIcon=glyph(raid,6,7,28,"PickerRaid",gold)
    raid.caption=K.font(raid,45,0,158,43,"",22,gold,"LEFT","bold")
    d.raidCount=K.font(raid,45,23,158,20,"",14,mint,"LEFT","bold")
    raid.arrow=glyph(raid,204,13,15,"Down",gold)
    raid:SetScript("OnEnter",function() UI.textColor(raid.caption,ink) end)
    raid:SetScript("OnLeave",function() UI.textColor(raid.caption,gold) end)

    local widths={gallery=106,list=86,spotlight=122}
    for _,mode in ipairs(modes) do
        local key,w=mode,widths[mode]
        local b=button(p,labels[key],w,43,function() switch(d,key) end)
        b.bg=K.fill(b,dark)
        b.bar=UI.rect(b,7,41,w-14,2,gold,"ARTWORK")
        b.image=glyph(b,10,12,19,"Picker"..labels[key])
        b.caption=K.font(b,36,0,w-38,43,labels[key],15,dim,"LEFT","bold")
        d.tabs[key]=b
        b:SetScript("OnEnter",function() b.hot=true segment(d,key) end)
        b:SetScript("OnLeave",function() b.hot=false segment(d,key) end)
    end

    local box=UI.child(p,0,0,330,43)
    d.searchBar=box
    box.edge=K.fill(box,"40404a")
    box.inside=UI.rect(box,1,1,328,41,K.color("08090d"),"BACKGROUND",1)
    box.icon=glyph(box,13,11,21,"PickerSearch")
    d.placeholder=K.font(box,45,0,1,43,"",16,"99a2b0")
    local input=UI.child(box,43,3,200,37,"EditBox")
    d.search=input
    input.ecSearch=true
    input.ecName="Search encounters"
    input:SetAutoFocus(false)
    input:SetFont(UI.fontFile,18,"")
    input:SetMaxLetters(64)
    input:SetTextInsets(2,2,1,1)
    input:SetTextColor(.98,.97,.93,1)
    input:SetJustifyH("LEFT")
    input:SetJustifyV("MIDDLE")
    input:EnableMouse(true)
    if input.SetAltArrowKeyMode then input:SetAltArrowKeyMode(false) end
    input:SetScript("OnEditFocusGained",function() UI.tint(box.edge,K.color("ac8d57")) tint(box.icon,gold) end)
    input:SetScript("OnEditFocusLost",function() UI.tint(box.edge,border) tint(box.icon,dim) end)
    input:SetScript("OnTextChanged",function()
        if not d:IsShown() or d.setting then return end
        d.raidMenu:Hide()
        filter(d)
    end)
    input:SetScript("OnEnterPressed",function()
        if d.raidMenu:IsShown() then d.raidMenu:Hide() return end
        choose(d,d.items[d.selected])
    end)
    input:SetScript("OnEscapePressed",function()
        if d.raidMenu:IsShown() then d.raidMenu:Hide()
        else win:menuHide() end
    end)
    input:SetScript("OnArrowPressed",function(_,key)
        if d.raidMenu:IsShown() then return end
        if key=="UP" then cycle(d,-1) elseif key=="DOWN" then cycle(d,1) end
    end)
    local function clear()
        input:SetText("")
        input:SetFocus()
    end
    d.clear=tool(box,"Clear search","Close",14,clear)
    d.empty=K.font(p,0,0,1,1,"No matching encounters",22,"c6cbd3","CENTER","bold")
    d.reset=K.link(p,0,0,168,39,"Reset search",function()
        d.raid=nil
        clear()
        filter(d)
    end,17,gold,"CENTER","bold")
    d.hero=makeHero(d)
    for i=1,CAPACITY do d.rows[i]=makeRow(d,i) end
    d.pages=UI.child(p,0,0,166,40)
    d.pages.label=K.font(d.pages,39,0,88,38,"",16,ink,"CENTER")
    d.previous=tool(d.pages,"Previous results","Prev",21,function() page(d,d.page-1) input:SetFocus() end)
    d.next=tool(d.pages,"Next results","Next",21,function() page(d,d.page+1) input:SetFocus() end)
    K.place(d.previous,d.pages,0,0)
    K.place(d.next,d.pages,128,0)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel",function(_,delta)
        if #d.results>CAPACITY then page(d,d.page+(delta>0 and -1 or 1)) end
    end)
    raidMenu(d)
    d:SetScript("OnHide",function()
        d.raidMenu:Hide()
        input:ClearFocus()
    end)
    return d
end

function Picker.open(win,key)
    if win.mode~="map" or not win.frame:IsVisible() then return end
    if win.inlineCurrent then win:dismiss() end
    if win.activeInput then return end
    win:menuHide()
    win:cancel()
    win.rosterPanel:Hide()
    EC.AbilityHover.clear(win)
    win:refresh()
    local d=win.picker or makePicker(win)
    win.picker,win.drop=d,d
    d.mode=labels[key] and key or labels[win.app.db.pickerStyle] and win.app.db.pickerStyle or "gallery"
    if labels[key] then win.app.db.pickerStyle=key end
    d.progress=EC.RaidProgress.read(win.app,true)
    d.raid=d.progress and d.progress.raid or #C.raids==1 and C.raids[1] or nil
    d.setting=true
    d.search:SetText("")
    d.setting=nil
    d:Show()
    filter(d)
    d.search:SetFocus()
end

function Picker.sync(win,force)
    local d=win.picker
    if not d or not d:IsShown() then return end
    if win.mode~="map" then win:menuHide()
    elseif force or d.boss~=win.boss or d.layoutWidth~=win.width or d.layoutHeight~=win.height then layout(d) end
end
