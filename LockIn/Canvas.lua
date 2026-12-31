local addonName, EC = ...
local B = EC.Board
local UI, Canvas = {}, {}
EC.UI, EC.Canvas = UI, Canvas
Canvas.__index = Canvas
local media="Interface\\AddOns\\"..addonName.."\\Media\\"
local sprites=media.."UI\\"
local roleArt={t="Tank",h="Healer",d="DPS"}
local atan2=math.atan2 or math.atan
local rootTwo=math.sqrt(2)

-- Only the local installer enables this probe. Standard releases never ask
-- the client for a missing file. CJK clients keep their localized font.
local function localSegoeUI()
    local supported={enUS=true,enGB=true,deDE=true,frFR=true,itIT=true,esES=true,
        esMX=true,ptBR=true,ptPT=true,ruRU=true}
    if not GetLocale or not supported[GetLocale()] then return end
    local path=media.."Fonts\\segoeui.ttf"
    local probe=UIParent:CreateFontString(nil,"OVERLAY")
    probe:Hide()
    if not probe:SetFont(path,14,"") then return end
    local actual=probe:GetFont()
    if type(actual)=="string" and actual:lower():gsub("/","\\")==path:lower() then return path end
end

local function selectFont()
    if EC.useSegoeUI==true then
        -- An invalid font asset can raise an error instead of returning false.
        local ok,path=pcall(localSegoeUI)
        if ok and path then return path,true end
    end
    local face=GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()
    return face or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",false
end
UI.fontFile,UI.usingSegoeUI=selectFont()

local C = {
    outer={.031,.035,.043}, panel={.051,.059,.071}, field={.012,.016,.020},
    dark={.012,.016,.020}, rim={.212,.224,.247}, faint={.161,.173,.196},
    gold={.918,.753,.494}, brass={.58,.45,.26}, warm={.20,.17,.13},
    ink={.941,.910,.843}, sub={.839,.859,.878}, muted={.643,.690,.725},
    green={.584,.831,.655}, live={.085,.26,.23}, red={1,.54,.44},
    shadow={0,0,0,.65}, grid={.48,.64,.71,.105}, stone={.58,.66,.70,.38},
    ring={.60,.68,.71,.2}, trim={.84,.71,.48,.55},
    tag={.012,.016,.020,.94}, tagRim={.761,.710,.6,.94}, tagInk={1,.965,.843},
    friendlyRim={.22,.79,.65}, friendlyInk={.66,1,.88},
    arrow={1,.875,.514}, outline={.067,.078,.110}, focus={1,.949,.722},
    glyph={.031,.078,.118}, link={.686,.804,.890},
}
UI.c=C

function UI.tint(texture,c)
    texture:SetColorTexture(c[1],c[2],c[3],c[4] or 1)
end

function UI.textColor(text,c)
    text:SetTextColor(c[1],c[2],c[3],c[4] or 1)
end

function UI.rect(parent,x,y,w,h,color,layer,sub)
    local t=parent:CreateTexture(nil,layer or "BACKGROUND",nil,sub or 0)
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    t:SetSize(w,h)
    UI.tint(t,color)
    return t
end

function UI.label(parent,x,y,w,h,text,size,color,align)
    local f=parent:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    f:SetFont(UI.fontFile,size or 13,"")
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    f:SetSize(w,h)
    f:SetJustifyH(align or "LEFT")
    f:SetJustifyV("MIDDLE")
    f:SetWordWrap(false)
    f:SetShadowColor(0,0,0,.85)
    f:SetShadowOffset(1,-1)
    UI.textColor(f,color or C.ink)
    f:SetText(text or "")
    return f
end

function UI.child(parent,x,y,w,h,kind)
    local f=CreateFrame(kind or "Frame",nil,parent)
    f:SetSize(w,h)
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    return f
end

local classColors={}
function UI.tokenColor(t)
    if t.kind=="p" and t.class and B.classes[t.class] and RAID_CLASS_COLORS then
        local color=RAID_CLASS_COLORS[B.classes[t.class]]
        if color then
            local cached=classColors[t.class]
            if not cached or cached[1]~=color.r or cached[2]~=color.g or cached[3]~=color.b then
                cached={color.r,color.g,color.b}
                classColors[t.class]=cached
            end
            return cached
        end
    end
    return B.kinds[t.kind][2]
end

-- A pooled region can switch between an atlas, a portrait and a full TGA.
-- Clear the previous source as well as its crop before choosing the next.
local function resetIcon(texture)
    texture:SetTexture(nil)
    texture:SetTexCoord(0,1,0,1)
    texture:SetVertexColor(1,1,1,1)
end

local function setAtlas(texture,atlas)
    if not atlas or not texture.SetAtlas or not C_Texture or not C_Texture.GetAtlasInfo
        or not C_Texture.GetAtlasInfo(atlas) then return false end
    texture:SetAtlas(atlas,false,nil,true)
    return true
end

-- Use Forever's own Group Finder symbols wherever raid roles are shown.
function UI.roleIcon(texture,kind)
    local fallback=roleArt[kind]
    if not fallback then return false end
    resetIcon(texture)
    if not setAtlas(texture,B.kinds[kind][3]) then
        texture:SetTexture(sprites..fallback..".tga")
    end
    texture:Show()
    return true
end

function UI.icon(texture,t)
    if UI.roleIcon(texture,t.kind) then return true end
    local kind=B.kinds[t.kind]
    local atlas=kind and kind[3]
    if t.kind=="p" and B.classes[t.class] then atlas="classicon-"..string.lower(B.classes[t.class]) end
    resetIcon(texture)
    if t.kind=="b" then
        texture:SetTexture(sprites.."Enemy.tga")
    elseif t.kind=="a" then
        texture:SetTexture(sprites.."Adds.tga")
    elseif kind and kind[4] then
        texture:SetTexture(media.."Marks\\"..kind[4]..".tga")
    elseif not setAtlas(texture,atlas) then
        texture:Hide()
        return false
    end
    texture:Show()
    return true
end

local function drawLine(parent,l,x1,y1,x2,y2,color,thick)
    l:SetStartPoint("TOPLEFT",parent,x1,-y1)
    l:SetEndPoint("TOPLEFT",parent,x2,-y2)
    l:SetThickness(thick)
    UI.tint(l,color)
    l:Show()
end

-- Static geometry is built once. Pools keep live mouse updates allocation-light.
local function makeRoom(parent,style)
    local width,height=B.W,B.H
    local room=UI.child(parent,0,0,width,height)
    room:EnableMouse(false)
    local function line(x1,y1,x2,y2,color,thickness)
        local l=room:CreateLine(nil,"BACKGROUND",nil,1)
        drawLine(room,l,x1,y1,x2,y2,color or C.stone,thickness or 1)
    end
    local function polygon(pts,c,thick)
        for i=1,#pts-3,2 do line(pts[i],pts[i+1],pts[i+2],pts[i+3],c,thick) end
    end
    local function circle(x,y,rad,segments,c,thick)
        local px,py=x+rad,y
        for i=1,segments do
            local angle=2*math.pi*i/segments
            local nx,ny=x+math.cos(angle)*rad,y+math.sin(angle)*rad
            line(px,py,nx,ny,c,thick)
            px,py=nx,ny
        end
    end
    if style==1 then
        polygon({310,371,112,371,34,300,34,96,112,23,608,23,686,96,686,300,608,371,410,371}, C.trim,2)
        polygon({310,364,115,364,41,297,41,99,115,30,605,30,679,99,679,297,605,364,410,364})
        for _,x in ipairs({124,596}) do
            for _,y in ipairs({68,325}) do
                circle(x,y,17,8,C.trim,2)
                circle(x,y,11,12,C.stone,1.4)
            end
        end
        circle(360,200,87,40,C.ring,1.5)
        circle(360,200,79,40,C.ring)
        polygon({360,102,373,187,458,200,373,213,360,298,347,213,262,200,347,187,360,102},C.ring)
    elseif style==2 then
        circle(360,200,183,72,C.trim,2)
        circle(360,200,176,72,C.stone)
        circle(360,200,110,48,C.ring)
        circle(360,200,52,24,C.ring)
        for i=1,8 do
            local a=math.pi*i/4
            local x,y=math.cos(a),math.sin(a)
            line(360+52*x,200+52*y,360+176*x,200+176*y,C.ring)
        end
    end
    if style~=3 then
        for i=0,4 do line(310-i*3,362+i*7,410+i*3,362+i*7,C.stone) end
        UI.rect(room,315,371,90,20,C.field,"ARTWORK")
        UI.label(room,315,371,90,20,"ENTRANCE",11,C.sub,"CENTER")
    end
    return room
end

-- A single texture is reused across bosses so visiting the guide doesn't
-- keep every full-resolution arena bound to a hidden region.
local function ground(self,page)
    if page.boss then
        if self.boss==page.boss then return end
        if self.room then self.rooms[self.room]:Hide() self.room=nil end
        if not self.terrain then
            self.terrain=self.root:CreateTexture(nil,"ARTWORK")
            self.terrain:SetAllPoints(self.root)
        end
        self.boss=page.boss
        local crop=EC.Hyjal.roomPlans[page.boss].crop
        local left,top,span=0,0,1
        if crop then
            left,top,span=crop[1]/640,crop[2]/360,crop[3]/640
        end
        self.terrain:SetTexture(media..string.format("Arenas\\%02d.tga",page.boss))
        -- The supplied arena images are square. The original board uses
        -- the same normalized span for both axes, with distinct origins.
        self.terrain:SetTexCoord(left,left+span,top,top+span)
        self.terrain:Show()
    elseif self.room~=page.room then
        if self.terrain then self.terrain:Hide() self.boss=nil end
        if self.room then self.rooms[self.room]:Hide() end
        self.room=page.room
        if not self.rooms[page.room] then self.rooms[page.room]=makeRoom(self.root,page.room) end
        self.rooms[page.room]:Show()
    end
end

local function centered(parent,layer,size,sub)
    local t=parent:CreateTexture(nil,layer,nil,sub or 0)
    t:SetSize(size,size)
    t:SetPoint("CENTER",parent,"CENTER",0,0)
    return t
end

local function createToken(parent)
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(34,34)
    f:EnableMouse(false)
    f.halo=centered(f,"BACKGROUND",42,-1)
    f.edge=centered(f,"BACKGROUND",34)
    f.inset=centered(f,"BACKGROUND",31,1)
    UI.tint(f.inset,C.dark)
    f.icon=centered(f,"ARTWORK",35)
    f.glyph=UI.label(f,0,0,34,34,"",14,C.glyph,"CENTER")
    f.glyph.ecBold=true
    f.glyph:SetShadowColor(0,0,0,0)
    f.border=UI.rect(f,0,0,52,16,C.tagRim,"ARTWORK",1)
    f.plate=UI.rect(f,0,0,52,16,C.tag,"ARTWORK",2)
    f.text=UI.label(f,0,0,52,16,"",12,C.ink,"CENTER")
    return f
end

local function fitText(font,text,size,maxWidth)
    font:SetFont(UI.fontFile,size,"")
    font:SetText(text)
    local width=font:GetUnboundedStringWidth()
    if width>maxWidth then
        font:SetFont(UI.fontFile,math.max(7,math.floor(size*maxWidth/width)),"")
    end
    return width
end

-- Only the rendered caption can be shortened. Preserve the complete UTF-8
-- name for the edit field, the hover popup and live snapshots.
local function fitNameplate(font,text,width,automatic,scale)
    font:SetText(text)
    -- Keep boss captions at a consistent size even for long titles.
    local first=math.max(7,math.floor((automatic and 11 or 12)*scale+.5))
    local last=automatic and first or math.max(7,math.floor(10*scale+.5))
    for size=first,last,-1 do
        font:SetFont(UI.fontFile,size,"")
        if font:GetUnboundedStringWidth()<=width then return false end
    end
    repeat
        text=text:gsub("[^\128-\191][\128-\191]*$",""):gsub(" +$","")
        font:SetText(text.."…")
    until #text==0 or font:GetUnboundedStringWidth()<=width
    return true
end

-- Full player names can run into one another even when their class icons
-- have plenty of space. Share the gap between neighboring nameplates. This
-- is presentation only, independent of the canonical name in the plan.
local function playerRoom(page,index,v,x,y,scale)
    local left,right=2,B.W-2
    for i=1,#page.tokens+(v and v.op=="N" and v.kind=="p" and 1 or 0) do
        local other=page.tokens[i] or v
        if i~=index and other.kind=="p" then
            local px,py=other.x,other.y
            if v and v.op=="M" and v.id==i then px,py=v.x,v.y end
            if math.abs(y-py)<16*math.max(scale,(other.textScale or 100)/100) then
                if px<x then left=math.max(left,(px+x)/2+2)
                elseif px>x then right=math.min(right,(px+x)/2-2) end
            end
        end
    end
    -- The map edges can push a caption inward, but never push it across
    -- the midpoint shared with a neighboring player.
    local room=right-left
    if left>2 then room=math.min(room,2*(x-left)) end
    if right<B.W-2 then room=math.min(room,2*(right-x)) end
    return B.clamp(math.floor(room),24,math.ceil(140*scale))
end

local function playerName(f,name,room,scale)
    local text=f.text
    local size=math.max(7,math.floor(11*scale+.5))
    text:SetFont(UI.fontFile,size,"")
    text:SetText(name)
    if room>=120*scale and text:GetUnboundedStringWidth()>room-7 then
        text:SetFont(UI.fontFile,math.max(7,math.floor(9*scale),math.floor(size*(room-7)/text:GetUnboundedStringWidth())),"")
    end
    f.ecShortName=text:GetUnboundedStringWidth()>room-7
    if f.ecShortName then
        local first,last=name:match("^([^ ]+) (.+)$")
        local compact=name
        if first then
            local initial=first:match("^[^\128-\191][\128-\191]*")
            compact=initial..". "..last
            if room<40 then compact=initial..last:match("^[^\128-\191][\128-\191]*") end
        end
        -- Keep the end of a long surname as well as its start, including
        -- multi-byte characters. Hover and inline editing use the full name.
        text:SetText(compact)
        if text:GetUnboundedStringWidth()>room-7 then
            local prefix,suffix=compact:match("^(.-)([^\128-\191][\128-\191]*[^\128-\191][\128-\191]*)$")
            if prefix and room>=48*scale then
                repeat
                    prefix=prefix:gsub("[^\128-\191][\128-\191]*$","")
                    text:SetText(prefix.."…"..suffix)
                until prefix=="" or text:GetUnboundedStringWidth()<=room-7
            else fitNameplate(text,compact,room-7,true,scale) end
        end
    end
    f.captionWidth=math.min(room,math.max(28,math.ceil(text:GetUnboundedStringWidth())+7))
end

local function captionAt(f,left,top,width,height)
    if f.ecLeft==left and f.ecTop==top and f.ecWidth==width and f.ecHeight==height then return end
    f.ecLeft,f.ecTop,f.ecWidth,f.ecHeight=left,top,width,height
    f.text:ClearAllPoints()
    f.plate:ClearAllPoints()
    f.border:ClearAllPoints()
    f.text:SetPoint("TOPLEFT",f,"TOPLEFT",left+2,-top)
    f.plate:SetPoint("TOPLEFT",f,"TOPLEFT",left+1,-top-1)
    f.border:SetPoint("TOPLEFT",f,"TOPLEFT",left,-top)
    f.text:SetSize(width-4,height)
    f.plate:SetSize(width-2,height-2)
    f.border:SetSize(width,height)
end

-- Use the capitalized words in a guide title. Three letters distinguish
-- single-word spells with the same opening pair, e.g. Ruination and Rupture.
local function spellGlyph(title)
    if not title then return "?" end
    local initials=title:gsub("[^A-Z]","")
    if #initials<2 then initials=title:sub(1,3):upper() end
    return initials:sub(1,3)
end

local function markerImage(f,t,face,size,role,above,color,entry,scale,fontScale)
    f.icon:SetSize(size,size)
    f.icon:ClearAllPoints()
    f.icon:SetPoint("CENTER",f,"CENTER",0,role and (above and -2 or 2)*scale or 0)
    local icon
    local spell=t.kind=="s"
    if face or spell then resetIcon(f.icon) end
    f.ecHasPortrait=not not face and EC.Portraits.set(f.icon,face)~=false
    if f.ecHasPortrait then
        f.icon:Show()
        if not f.portraitRing then
            f.portraitRing=centered(f,"ARTWORK",size,1)
            f.portraitRing:SetTexture(sprites.."PortraitRing.tga")
        end
        f.portraitRing:SetSize(size,size)
        f.portraitRing:Show()
        icon=true
    else
        if f.portraitRing then f.portraitRing:Hide() end
        if spell then
            if entry then icon=EC.SpellIcons.set(f.icon,entry) else f.icon:Hide() end
        else
            icon=EC.Portraits.fallback(f.icon,face) or UI.icon(f.icon,t)
        end
    end
    f.ecHasSpellIcon=spell and icon or false

    f.glyph:ClearAllPoints()
    f.glyph:SetShown(not f.ecHasSpellIcon)
    if role then
        local width=math.ceil((#role>2 and 22 or 18)*fontScale)
        UI.tint(f.border,C.brass)
        UI.tint(f.plate,C.dark)
        f.glyph:SetPoint("CENTER",f.border,"CENTER",0,0)
        f.glyph:SetSize(width,14*fontScale)
        fitText(f.glyph,role,math.max(7,math.floor(10*fontScale+.5)),width-2)
        UI.textColor(f.glyph,C.tagInk)
    else
        local glyph=not icon and (B.kinds[t.kind][5] or (t.kind=="p" and "P")) or ""
        if spell and not icon then glyph=spellGlyph(f.ecSpellTitle) end
        f.glyph:SetPoint("CENTER",f,"CENTER",0,0)
        f.glyph:SetSize(34*scale,34*scale)
        fitText(f.glyph,glyph,math.floor((spell and 12 or 14)*scale+.5),(spell and 19 or 21)*scale)
        UI.textColor(f.glyph,color)
    end
end

local function marker(self,page,i,t,v)
    local f=self.markers[i]
    if not f then
        f=createToken(self.surface)
        self.markers[i]=f
    end
    local x,y=B.tokenPoint(page,i,v)
    local scale,fontScale=(t.iconScale or 100)/100,(t.textScale or 100)/100
    local role
    if not t.alias then role=B.roleID(page,i,v) end
    local face,bossName,friendly
    if t.kind=="b" and page.boss then
        local boss,phase=page.boss,page.phase
        local enemy=B.enemyID(page,i,v)
        face=EC.Portraits.face(boss,phase,enemy)
        bossName=EC.Portraits.name(boss,phase,enemy)
        local data=EC.PortraitData[boss]
        friendly=data and enemy~=nil and data.friendly==enemy
    end
    local spell=t.kind=="s"
    local spellBoss=spell and page.boss or nil
    local revision=(face or spellBoss) and (EC.Portraits.revision or 0)
    local above=false
    local mark=self.attached[i]
    if mark then
        self.attached[i]=nil
        if role then
            local _,my=B.tokenPoint(page,mark,v)
            above=my>y
        end
    end
    local label=t.kind=="l"
    local nameplate=t.alias or bossName
    local left,top,nameWidth,nameHeight
    if nameplate then left,top,nameWidth,nameHeight=B.aliasRect(page,i,v,x,y,bossName) end
    local pin=B.isMark(t.kind)
    local attached=pin and t.anchor and not (v and v.op=="M" and v.id==i)
    local player=t.kind=="p"
    local room=player and not nameplate and playerRoom(page,i,v,x,y,fontScale) or nil
    local roster=self.roster
    local personal=player and roster and t.name==roster.me
    local mine=self.highlight and (personal or (roster and roster.channel and t.kind==tostring(roster.subgroup)))
    local selected=self.selection and self.selection.page==self.page and self.selection.tokens[i]
        or self.sizeFocus and self.sizeFocus.page==self.page and self.sizeFocus.id==i
    local hot=self.hoverTokenID==i and (self.erasing and "EraseSelection" or "Selection")
        or selected and "Selection" or nil

    -- Pool by draw order. Only update appearance when this slot changes its
    -- identity or state, keeping a live drag cheap even for a 40-person raid.
    if f.ecKind~=t.kind or f.ecName~=t.name or f.ecClass~=t.class or f.ecText~=t.text or f.ecAlias~=t.alias
        or f.ecIconScale~=scale or f.ecTextScale~=fontScale
        or f.ecSpell~=t.spell or f.ecSpellBoss~=spellBoss or f.ecPlayerRoom~=room
        or f.ecBossName~=bossName or f.ecFriendly~=friendly or (nameWidth and f.captionWidth~=nameWidth)
        or f.ecFace~=face or f.ecRevision~=revision or f.ecAbove~=above
        or f.ecRole~=role or f.ecMine~=mine or f.ecAttached~=attached or f.ecHot~=hot then
        f.ecKind,f.ecName,f.ecClass,f.ecText=t.kind,t.name,t.class,t.text
        f.ecIconScale,f.ecTextScale=scale,fontScale
        f.ecPlayerRoom,f.ecShortName=room,false
        f.ecAlias,f.ecAliasClipped=t.alias,false
        f.ecBossName,f.ecBossClipped,f.ecFriendly=bossName,false,friendly
        f.ecFace,f.ecRevision,f.ecAbove=face,revision,above
        f.ecRole,f.ecMine,f.ecAttached,f.ecHot=role,mine,attached,hot
        f:SetFrameLevel(self.surface:GetFrameLevel()+(pin and 3 or label and 2 or 1))
        local color=UI.tokenColor(t)
        local entry
        f.ecSpell,f.ecSpellBoss,f.ecSpellTitle,f.ecIntent=t.spell,spellBoss,nil,nil
        if spell then
            f.ecSpellTitle,entry=B.spell(page.boss,t.spell)
            local data=EC.AbilityData[page.boss]
            local effect=data and data[f.ecSpellTitle]
            f.ecIntent=effect and effect.intent
            local tone=EC.AbilityHover.tones[f.ecIntent]
            if tone then color=tone.line end
        end
        local framed=player or spell or tonumber(t.kind)~=nil
        local cap=player or label or nameplate~=nil
        local focus=hot and (hot=="EraseSelection" and C.red or C.focus)
        f.halo:SetShown(spell or not not mine)
        if spell or mine then
            local outer=spell and (hot and 28 or 25) or (player and B.sizes.player or B.sizes.group)+3
            f.halo:SetSize(outer*scale,outer*scale)
            UI.tint(f.halo,spell and (focus or C.dark) or C.gold)
        end
        f.edge:SetShown(framed)
        f.inset:SetShown(framed)
        f.border:SetShown(cap or role~=nil)
        f.plate:SetShown(cap or role~=nil)
        f.text:SetShown(cap)
        if framed then
            local side=spell and B.sizes.spell or player and B.sizes.player or B.sizes.group
            f.edge:SetSize(side*scale,side*scale)
            local inset=side-(player and 2 or 3)
            f.inset:SetSize(inset*scale,inset*scale)
            UI.tint(f.edge,spell and color or focus or color)
        end
        local size=attached and B.sizes.attached or player and B.sizes.player-4
            or spell and B.sizes.spell-3 or t.kind=="b" and B.sizes.boss or B.sizes.unit
        size=size*scale
        markerImage(f,t,face,size,role,above,color,entry,scale,fontScale)
        if hot and not label and not framed then
            -- Keep the selection ring behind the role chip at every size.
            if not f.hoverRing then f.hoverRing=centered(f,"ARTWORK",40,0) end
            f.hoverRing:SetTexture(sprites..hot..".tga")
            f.hoverRing:SetSize(size+5,size+5)
            f.hoverRing:Show()
        elseif f.hoverRing then f.hoverRing:Hide() end
        if nameplate then
            f.text.ecBold=true
            f.captionWidth=nameWidth
            local clipped=fitNameplate(f.text,nameplate,nameWidth-6,not t.alias,fontScale)
            if t.alias then f.ecAliasClipped=clipped else f.ecBossClipped=clipped end
            local rim=friendly and C.friendlyRim or (hot and C.focus or C.brass)
            UI.tint(f.border,hot=="EraseSelection" and C.red or rim)
            UI.tint(f.plate,C.dark)
            UI.textColor(f.text,mine and C.gold or (friendly and C.friendlyInk or C.tagInk))
        elseif cap then
            local caption=label and t.text or (personal and self.highlight and "You" or t.name)
            f.text.ecBold=label
            if label then
                f.captionWidth=B.labelWidth(caption,t.textScale)
                fitText(f.text,caption,math.floor(14*fontScale+.5),f.captionWidth-8)
            else playerName(f,caption,room,fontScale) end
            UI.tint(f.border,focus or (label and C.tagRim or C.dark))
            UI.tint(f.plate,C.tag)
            UI.textColor(f.text,mine and C.gold or (label and C.tagInk or C.ink))
        end
    end
    if f.ecX~=x or f.ecY~=y then
        f.ecX,f.ecY=x,y
        f:ClearAllPoints()
        f:SetPoint("CENTER",self.surface,"TOPLEFT",x,-y)
    end
    if nameplate then
        captionAt(f,left-x+17,top-y+17,nameWidth,nameHeight)
    elseif role or player then
        if role then left,top,nameWidth,nameHeight=B.roleCaption(t,role,x,y,above)
        else left,top,nameWidth,nameHeight=B.playerCaption(t,x,y,f.captionWidth) end
        captionAt(f,left-x+17,top-y+17,nameWidth,nameHeight)
    elseif label then
        local h=math.ceil(24*fontScale)
        captionAt(f,17-f.captionWidth/2,17-h/2,f.captionWidth,h)
    end
    if not f:IsShown() then f:Show() end
end

local function segment(self,x,y,u,v,c,w,layer)
    self.used=self.used+1
    local slot=self.lines[self.used]
    if not slot then
        slot={line=self.surface:CreateLine(nil,"ARTWORK",nil,layer)}
        self.lines[self.used]=slot
    end
    -- A busy board may have hundreds of line pieces. Only change the native
    -- endpoints of pieces affected by this cursor sample.
    local line=slot.line
    if slot.x~=x or slot.y~=y then
        line:SetStartPoint("TOPLEFT",self.surface,x,-y)
        slot.x,slot.y=x,y
    end
    if slot.u~=u or slot.v~=v then
        line:SetEndPoint("TOPLEFT",self.surface,u,-v)
        slot.u,slot.v=u,v
    end
    if slot.w~=w then line:SetThickness(w) slot.w=w end
    if slot.c~=c then UI.tint(line,c) slot.c=c end
    if not slot.shown then line:Show() slot.shown=true end
end

local function sprite(self,path,x,y,size,angle)
    -- Rotating a WoW texture changes its UV transform, even for a zero
    -- angle. Keep unrotated handles in a separate pool above the heads.
    local pool=angle and self.heads or self.handles
    pool.used=pool.used+1
    local slot=pool[pool.used]
    if not slot then
        slot={texture=self.surface:CreateTexture(nil,"OVERLAY",nil,angle and 1 or 2)}
        pool[pool.used]=slot
        slot.texture:SetTexture(sprites..path..".tga")
    end
    local tex=slot.texture
    if size~=slot.size then tex:SetSize(size,size) slot.size=size end
    if angle~=nil and slot.angle~=angle then tex:SetRotation(angle) slot.angle=angle end
    if slot.x~=x or slot.y~=y then
        slot.x,slot.y=x,y
        tex:ClearAllPoints()
        tex:SetPoint("CENTER",self.surface,"TOPLEFT",x,-y)
    end
    if not slot.shown then tex:Show() slot.shown=true end
end

local function finishSprites(pool)
    for i=pool.used+1,pool.last do
        local slot=pool[i]
        slot.texture:Hide()
        slot.shown=false
    end
    pool.last,pool.used=pool.used,0
end

local function outlinedLine(self,x,y,u,v,c)
    segment(self,x,y,u,v,C.outline,6.9,0)
    segment(self,x,y,u,v,c,3.9,1)
end

local function drawArrow(self,page,a,v,index)
    local x,y,tx,ty,dx,dy,length=B.arrowSpan(page,a,v)
    local hovered=index and self.hoverArrowID==index
    local selected=hovered or (index and self.selection and self.selection.page==self.page and self.selection.arrows[index])
    local draft=a==v
    if not x then
        -- A click without a drag plants the first point of a two-tap arrow.
        if draft then
            x,y=B.origin(page,a,v)
            sprite(self,"Handle",x,y,13)
        end
        return
    end
    if draft or selected then
        sprite(self,"Handle",x,y,draft and 13 or 11)
        if index then sprite(self,"Handle",tx,ty,11) end
    end
    local origin=page.tokens[a.anchor]
    local color=C.arrow
    if not page.boss and origin then color=UI.tokenColor(origin) end
    if selected or draft then color=hovered and self.erasing and C.red or C.focus end
    if page.boss then
        -- The sprite tip is at 90% of its width, the notch at 31%. WoW's
        -- SetRotation scales to fit the diagonal, including at angle zero.
        local head=math.min(16.8,length*.48)
        outlinedLine(self,x,y,tx-dx*head*.65,ty-dy*head*.65,color)
        sprite(self,"Head",tx-dx*head*.5,ty-dy*head*.5,head*rootTwo/.8,-atan2(dy,dx))
    else
        local head=math.min(14,length*.57)
        local side=head*.57
        outlinedLine(self,x,y,tx,ty,color)
        outlinedLine(self,tx,ty,tx-dx*head+dy*side,ty-dy*head-dx*side,color)
        outlinedLine(self,tx,ty,tx-dx*head-dy*side,ty-dy*head+dx*side,color)
    end
end

function Canvas.new(parent,x,y,scale)
    local self=setmetatable({rooms={},markers={},attached={},lines={},used=0,
        handles={used=0,last=0},heads={used=0,last=0}},Canvas)
    self.root=UI.child(parent,x,y,B.W,B.H)
    self.root:SetScale(scale or 1)
    UI.rect(self.root,0,0,B.W,B.H,C.field)
    for i=20,B.W-1,34 do UI.rect(self.root,i,0,1,B.H,C.grid,"BACKGROUND",1) end
    for i=13,B.H-1,34 do UI.rect(self.root,0,i,B.W,1,C.grid,"BACKGROUND",1) end
    self.surface=UI.child(self.root,0,0,B.W,B.H)
    self.surface:SetFrameLevel(self.root:GetFrameLevel()+2)
    self.surface:EnableMouse(true)
    self.compass=EC.Kit.compass(self.surface,B.W,self.root:GetScale(),"BACKGROUND")
    return self
end

function Canvas:draw(page,v)
    ground(self,page)
    self.portraitRevision=page.boss and (EC.Portraits.revision or 0)
    if self.page~=page then
        self.hoverTokenID,self.hoverArrowID,self.erasing=nil,nil,nil
    end
    self.page,self.current=page,v
    if self.app then page=EC.Collab.overlay(self.app,page,v) end
    EC.Danger.draw(self,page,v)
    if v and v.op=="G" then page,v=B.groupPage(page,v),nil end
    if v and v.op=="S" then page,v=B.resizePage(page,v),nil end
    if EC.AbilityHover and type(EC.AbilityHover.placed)=="function" then EC.AbilityHover.placed(self,page,v) end
    if self.app and self.app.window and self.app.window.hoverAbility then
        EC.AbilityHover.update(self.app.window,page,v)
    end
    local previous=self.used
    self.used=0
    local arrow=v and v.op=="A" and v
    for i,a in ipairs(page.arrows) do
        drawArrow(self,page,arrow and arrow.id==i and arrow or a,v,i)
    end
    if arrow and not arrow.id then drawArrow(self,page,arrow,v) end
    for i=self.used+1,previous do
        local slot=self.lines[i]
        slot.line:Hide()
        slot.shown=false
    end
    finishSprites(self.heads)
    finishSprites(self.handles)
    for i,t in ipairs(page.tokens) do
        if t.anchor and not (v and v.op=="M" and v.id==i) then self.attached[t.anchor]=i end
    end
    for i,t in ipairs(page.tokens) do marker(self,page,i,t,v) end
    local n=#page.tokens
    if v and v.op=="N" then n=n+1 marker(self,page,n,v,v) end
    for i=n+1,(self.activeMarkers or 0) do self.markers[i]:Hide() end
    self.activeMarkers=n
    if self.sizeFocus then EC.Resize.draw(self,page) end
end

-- A player name's real width depends on the local font and neighboring
-- players. Test the displayed rectangle after giving all icons priority.
function Canvas:hitToken(page,x,y,v)
    local id=B.hitToken(page,x,y,v)
    if id or self.page~=page then return id end
    for i=#page.tokens,1,-1 do
        local t,m=page.tokens[i],self.markers[i]
        if t.kind=="p" and not t.alias and m and m:IsShown() and m.border:IsShown() then
            local cx,cy=self:captionCenter(i)
            if math.abs(x-cx)<=m.ecWidth/2 and math.abs(y-cy)<=m.ecHeight/2 then return i end
        end
    end
end

-- Inline editors use the same coordinates as the rendered name or role chip.
-- A recycled marker can retain old caption geometry after its plate is hidden.
function Canvas:captionCenter(id)
    local f=self.markers[id]
    if not f or not f:IsShown() then return end
    if f.border:IsShown() then
        return f.ecX-17+f.ecLeft+f.ecWidth/2,f.ecY-17+f.ecTop+f.ecHeight/2
    end
    return f.ecX,f.ecY+24
end

function Canvas:hoverArrow(index,erase,token)
    if not index and not token then erase=nil end
    if self.hoverArrowID==index and self.erasing==erase and self.hoverTokenID==token then return end
    self.hoverArrowID,self.erasing,self.hoverTokenID=index,erase,token
    if self.page then self:draw(self.page,self.current) end
end

local function sameSelection(a,b)
    for id in pairs(a) do if not b[id] then return false end end
    for id in pairs(b) do if not a[id] then return false end end
    return true
end

-- Dragging an existing line can move just its tail, just its head or both.
-- Start each tween at the position the viewer actually saw, including an
-- earlier interpolation which hasn't reached its target yet.
function Canvas:show(page, v, animate, now)
    self.tween=nil
    if not animate or not v or v.op=="S" or v.op=="D" or self.page~=page then self:draw(page,v) return end
    local prior=self.current
    local x,y,tx,ty
    local destX,destY=v.x,v.y
    if v.op=="G" then
        -- A single displacement keeps the selection, marks and arrow tips
        -- together. A new selection always starts on the committed board.
        destX,destY=v.dx,v.dy
        x,y=0,0
        if prior and prior.op=="G" and sameSelection(prior.tokens,v.tokens)
            and sameSelection(prior.arrows,v.arrows) then x,y=prior.dx,prior.dy end
    elseif prior and prior.op==v.op and prior.id==v.id and prior.kind==v.kind and prior.name==v.name
        and prior.spell==v.spell
        and (v.op~="A" or v.id or (prior.x==v.x and prior.y==v.y and prior.anchor==v.anchor)) then
        x,y,tx,ty=prior.x,prior.y,prior.tx,prior.ty
        if v.op=="A" then x,y=B.origin(page,prior) end
    elseif v.op=="M" then
        -- A marquee containing one item commits as an ordinary move.
        x,y=B.tokenPoint(page,v.id,prior and prior.op=="G" and prior or nil)
    elseif v.op=="A" then
        local shown=prior and prior.op=="G" and B.groupPage(page,prior) or page
        local old=shown.arrows[v.id]
        x,y=B.origin(shown,old or v)
        tx,ty=old and old.tx or x,old and old.ty or y
    end
    if not x or (B.distance2(x,y,destX,destY)<4 and (not tx or B.distance2(tx,ty,v.tx,v.ty)<4)) then
        self:draw(page,v)
        return
    end
    local interval=self.lastPreview and now-self.lastPreview or .18
    self.lastPreview=now
    self.tween={start=now,duration=B.clamp(interval*.78,.09,.29),x=x,y=y,tx=tx,ty=ty,
                target=v,item=B.copy(v)}
    self:tick(now)
end

-- A quick drop may land before the first preview. Animate a single final
-- change. Never morph between bosses or animate unrelated bulk edits.
function Canvas:commit(page,now)
    local prev=self.page
    if not prev or prev.boss~=page.boss or prev.phase~=page.phase or prev.room~=page.room
        or #prev.tokens~=#page.tokens then return false end
    local v
    for id,t in ipairs(page.tokens) do
        local old=prev.tokens[id]
        if t.kind~=old.kind or t.name~=old.name or t.alias~=old.alias or t.text~=old.text or t.num~=old.num
            or t.iconScale~=old.iconScale or t.textScale~=old.textScale
            or t.class~=old.class or t.enemy~=old.enemy or t.spell~=old.spell then
            return false
        end
        if t.x~=old.x or t.y~=old.y or t.anchor~=old.anchor then
            if v then return false end
            local x,y=B.tokenPoint(page,id)
            v={op="M",id=id,x=x,y=y}
        end
    end
    if not v and #page.arrows==#prev.arrows+1 then
        v=B.copy(page.arrows[#page.arrows])
        v.op="A"
    elseif #prev.arrows~=#page.arrows then return false end
    for i,old in ipairs(prev.arrows) do
        local a=page.arrows[i]
        if a.anchor~=old.anchor or a.x~=old.x or a.y~=old.y or a.tx~=old.tx or a.ty~=old.ty then
            if v then return false end
            v=B.copy(a)
            v.op,v.id="A",i
        end
    end
    if not v then return false end
    self:show(prev,v,true,now)
    if self.tween then
        self.tween.commit=page
        self.tween.duration=.13
        return true
    end
    return false
end

function Canvas:tick(now)
    local t=self.tween
    if not t then
        -- A game portrait may become available while everyone is idle.
        if self.page and self.page.boss and self.portraitRevision~=(EC.Portraits.revision or 0) then
            self:draw(self.page,self.current)
        end
        return
    end
    local f=B.clamp((now-t.start)/t.duration,0,1)
    if f>=1 then
        self.tween=nil
        if t.commit then self:draw(t.commit,nil) else self:draw(self.page,t.target) end
        return
    end
    if t.item.op=="G" then
        t.item.dx=math.floor(t.x+(t.target.dx-t.x)*f+.5)
        t.item.dy=math.floor(t.y+(t.target.dy-t.y)*f+.5)
    else
        t.item.x=t.x+(t.target.x-t.x)*f
        t.item.y=t.y+(t.target.y-t.y)*f
    end
    if t.tx then
        t.item.tx=t.tx+(t.target.tx-t.tx)*f
        t.item.ty=t.ty+(t.target.ty-t.ty)*f
    end
    self:draw(self.page,t.item)
end
