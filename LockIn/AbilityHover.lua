-- Local planning aids. A hovered ability never writes to a plan, starts an
-- encounter, or assumes any real player is at an assignment on the board.
local _,EC=...
local B,K,UI=EC.Board,EC.Kit,EC.UI
local A={}
EC.AbilityHover=A
local W,H=B.W,B.H
local clamp,min,max,abs=B.clamp,math.min,math.max,math.abs
local pi,cos,sin=math.pi,math.cos,math.sin
local tones={
    avoid={line=K.color("ff8768"),fill=K.color("ff401c"),text=K.color("ffb592")},
    attention={line=K.color("ffd37b"),fill=K.color("ffb02c"),text=K.color("ffdb98")},
    soak={line=K.color("66dfed"),fill=K.color("2cb1d4"),text=K.color("9cf4ff")},
}
A.tones=tones
local function makeLayer(win)
    local root=win.canvas.root
    local layer=UI.child(root,0,0,W,H)
    layer:EnableMouse(false)
    layer:SetFrameLevel(win.canvas.surface:GetFrameLevel()-1)
    layer.lines,layer.strips,layer.fills,layer.details={},{},{},{}
    local caption=UI.child(root,10,10,450,46)
    caption:EnableMouse(false)
    caption:SetFrameLevel(win.canvas.surface:GetFrameLevel()+7)
    layer.caption=caption
    K.fill(caption,"05070bf5")
    layer.accent=UI.rect(caption,0,0,3,46,K.color("ff8768"),"BORDER")
    layer.title=K.font(caption,12,4,428,17,"",12,"fff1d0","LEFT","bold")
    layer.impact=K.font(caption,12,21,428,16,"",12,"f0efef","LEFT","bold")
    layer.cue=K.font(caption,12,38,428,18,"",12,"dbdee5","LEFT")
    layer.cue:SetWordWrap(true)
    win.abilityLayer=layer
    return layer
end

-- Clip the area, including its outline, at the map bounds. Some bosses are
-- draggable all the way to an edge and raid effects can exceed the room.
local function clip(x,y,dx,lo,hi)
    if abs(dx)<.0001 then
        if x<1.5 or x>y-1.5 then return 1,0 end
    else
        local a,b=(1.5-x)/dx,(y-1.5-x)/dx
        lo,hi=max(lo,min(a,b)),min(hi,max(a,b))
    end
    return lo,hi
end

local function line(l,x,y,u,v,color,thick)
    local dx,dy=u-x,v-y
    local a,b=clip(x,W,dx,0,1)
    a,b=clip(y,H,dy,a,b)
    if a>=b then return end
    local pool=l.lines
    pool.n=pool.n+1
    local t=pool[pool.n]
    if not t then t=l:CreateLine(nil,"ARTWORK") pool[pool.n]=t end
    t:SetStartPoint("TOPLEFT",l,x+a*dx,-y-a*dy)
    t:SetEndPoint("TOPLEFT",l,x+b*dx,-y-b*dy)
    t:SetThickness(thick or 1.7)
    UI.tint(t,color or l.tone.line)
    t:Show()
end

local function strip(l,x,y,w,h)
    local x0,y0=max(0,x),max(0,y)
    local width,height=min(W,x+w)-x0,min(H,y+h)-y0
    if width<.01 or height<.01 then return end
    local pool=l.strips
    pool.n=pool.n+1
    local t=pool[pool.n]
    if not t then
        t=UI.rect(l,0,0,1,1,l.tone.fill)
        pool[pool.n]=t
    end
    UI.tint(t,l.tone.fill)
    t:SetAlpha(l.fillAlpha)
    K.place(t,l,x0,y0)
    t:SetSize(width,height)
    t:Show()
end

-- All measured sectors are convex. Fill horizontal sections of the clipped
-- polygon using native pooled UI regions, independent of monitor resolution.
local function polygon(l,points)
    local low,high=H,0
    local prev=points[#points]
    for _,p in ipairs(points) do
        low,high=min(low,p[2]),max(high,p[2])
        line(l,prev[1],prev[2],p[1],p[2])
        prev=p
    end
    low,high=max(0,low),min(H,high)
    if high<=low then return end
    local count=math.ceil((high-low)/2)
    local step=(high-low)/count
    for j=1,count do
        local y=low+(j-.5)*step
        local left,right=W,0
        for _,p in ipairs(points) do
            if (p[2]>y)~=(prev[2]>y) then
                local x=prev[1]+(y-prev[2])*(p[1]-prev[1])/(p[2]-prev[2])
                left,right=min(left,x),max(right,x)
            end
            prev=p
        end
        if right>left then strip(l,left,y-step/2,right-left,step) end
    end
end

local function circle(l,x,y,radius,outline)
    local rx,ry=radius/l.dx,radius/l.dy
    if not outline then
        local pool=l.fills
        pool.n=pool.n+1
        local t=pool[pool.n]
        if not t then t=K.art(l,0,0,1,1,"UI/RangeFill","BACKGROUND") pool[pool.n]=t end
        local x0,y0,x1,y1=max(0,x-rx),max(0,y-ry),min(W,x+rx),min(H,y+ry)
        K.place(t,l,x0,y0)
        t:SetSize(x1-x0,y1-y0)
        t:SetTexCoord(.5+(x0-x)/(2*rx),.5+(x1-x)/(2*rx),.5+(y0-y)/(2*ry),.5+(y1-y)/(2*ry))
        local c=l.tone.fill
        t:SetVertexColor(c[1],c[2],c[3])
        t:SetAlpha(l.fillAlpha*1.25)
        t:Show()
    end
    local count=clamp(math.ceil(rx*.6),30,110)
    local ax,ay=x+rx,y
    for i=1,count do
        local theta=i*2*pi/count
        local bx,by=x+rx*cos(theta),y+ry*sin(theta)
        if not outline or i%2==0 then line(l,ax,ay,bx,by) end
        ax,ay=bx,by
    end
end

local function brackets(l,x,y,real)
    local size=real and 23 or 8
    for u=-1,1,2 do
        for v=-1,1,2 do
            local a,b=x+u*size,y+v*size
            line(l,a,b,a-u*size*.45,b)
            line(l,a,b,a,b-v*size*.45)
        end
    end
    if not real then
        line(l,x-4,y,x+4,y)
        line(l,x,y-4,x,y+4)
    end
end

-- Project direction vectors in yards before converting each axis back to
-- map units. The map's visible aspect ratio differs slightly from 16:9.
local function frontal(l,x,y,tx,ty,d)
    local u,v=(tx-x)*l.dx,(ty-y)*l.dy
    local len=math.sqrt(u*u+v*v)
    if len<.01 then u,v=0,-1 else u,v=u/len,v/len end
    local points={}
    local function at(f,s)
        return x+(u*f-v*s)/l.dx,y+(v*f+u*s)/l.dy
    end
    local function add(f,s)
        points[#points+1]={at(f,s)}
    end
    if d.shape=="cone" and d.angle and d.radius then
        add(0,0)
        local angle=d.angle*pi/180
        for i=0,40 do
            local a=angle*(i/40-.5)
            add(cos(a)*d.radius,sin(a)*d.radius)
            if d.inner and i%2==1 then
                local prev=a-angle/40
                local ax,ay=at(cos(prev)*d.inner,sin(prev)*d.inner)
                local bx,by=at(cos(a)*d.inner,sin(a)*d.inner)
                line(l,ax,ay,bx,by)
            end
        end
    elseif d.shape=="line" and d.width then
        local half=d.width/2
        local reach=d.radius or W*l.dx+H*l.dy
        add(0,-half) add(reach,-half) add(reach,half) add(0,half)
    end
    if #points>0 then polygon(l,points) end
end

local function token(page,v,match)
    for i,t in ipairs(page.tokens) do
        if match(t,i) then
            local x,y=B.tokenPoint(page,i,v)
            return x,y,t.alias or B.iconDefault(page,i,v),i
        end
    end
end

local function caster(page,v,slot)
    return token(page,v,function(t,i)
        return t.kind=="b" and (not slot or (B.enemyID(page,i,v) or 1)==slot)
    end)
end

local function tank(page,v)
    local x,y,name=token(page,v,function(t) return t.kind=="t" and t.num==1 end)
    if x then return x,y,name end
    return token(page,v,function(t) return t.kind=="t" end)
end

-- A free star lets a leader demonstrate any ground impact or random target.
-- A sample point is never confused with an actual raid position.
local function target(page,v,origin,bx,by)
    local x,y,name
    if origin=="tank" then x,y,name=tank(page,v)
    elseif origin=="add" then x,y,name=token(page,v,function(t) return t.kind=="a" end)
    else
        x,y,name=token(page,v,function(t) return t.kind=="A" and not t.anchor end)
        if not x then
            x,y,name=token(page,v,function(t) return t.kind=="p" or t.kind=="d" or t.kind=="h" end)
        end
    end
    if x then return x,y,"Example · "..name,true end
    if origin=="tank" then return bx,by+(by>70 and -48 or 48),"Example tank" end
    local label=origin=="ground" and "Example impact" or origin=="add" and "Example add" or "Example target"
    return bx+(bx>W-120 and -94 or 94),clamp(by+47,45,H-48),label
end

local function arcLabel(d)
    if d.shape=="raid" then return d.radius and "Raid-wide · "..d.radius.." yd" or "Raid-wide" end
    if d.shape=="cone" and d.radius and d.angle then return d.radius.." yd · "..d.angle.."° cone" end
    if d.shape=="line" and d.width then return d.width.." yd wide · path" end
    if d.shape=="circle" and d.inner then return d.radius.." yd pulses · "..d.inner.." yd burst" end
    if d.radius then return d.radius.." yd" end
    if d.origin=="ally" then return "Friendly cast" end
    if d.shape=="target" then return "Target only" end
    if d.shape~="none" then return "Range unverified" end
end

local function endPools(l)
    for _,pool in ipairs({l.lines,l.strips,l.fills,l.details}) do
        for i=pool.n+1,(pool.last or 0) do pool[i]:Hide() end
        pool.last=pool.n
    end
end

-- Prefer the edge opposite the effect. Move to a clear corner if a name,
-- an assignment or a second caster would be hidden there.
local function captionPoint(l,page,v,width,height,focusY)
    local top,bottom=10,H-height-9
    local a,b=bottom,top
    if (focusY or 0)>H*.56 then a,b=top,bottom end
    local x,y,score=10,a,math.huge
    for _,cy in ipairs({a,b}) do
        local right=W-width-(cy==top and 80 or 10)
        for _,cx in ipairs({10,right}) do
            local hits=0
            local function touches(px,py,half,margin)
                return px+half>=cx and px-half<=cx+width and
                    py+margin>=cy and py-margin<=cy+height
            end
            for _,z in ipairs(l.zones) do
                if touches(z.x,z.y,25,25) then hits=hits+100 end
            end
            for i,t in ipairs(page.tokens) do
                local tx,ty=B.tokenPoint(page,i,v)
                local scale=(t.textScale or 100)/100
                local half=t.kind=="l" and B.labelWidth(t.text,t.textScale)/2+2 or
                    (t.alias or t.kind=="p") and 73*scale or t.kind=="b" and 49*scale or 21
                local reach=B.diameter(t,t.anchor)/2+5
                if touches(tx,ty,max(half,reach),max(37,reach+16*scale)) then hits=hits+(t.kind=="b" and 4 or 1) end
            end
            if hits==0 then return cx,cy end
            if hits<score then x,y,score=cx,cy,hits end
        end
    end
    return x,y
end

local function caption(l,name,label,cue,y,page,v)
    l.title:SetText(name..(label~="" and "   ·   "..label or ""))
    UI.textColor(l.title,l.tone.text)
    UI.tint(l.accent,l.tone.line)
    l.impact:SetText(l.effect.impact)
    l.cue:SetText(cue)
    local width=clamp(math.ceil(max(l.title:GetUnboundedStringWidth(),l.impact:GetUnboundedStringWidth(),
        min(l.cue:GetUnboundedStringWidth(),436)))+27,294,W-105)
    l.caption:SetWidth(width)
    l.title:SetWidth(width-23)
    l.impact:SetWidth(width-23)
    l.cue:SetWidth(width-23)
    local tall=l.cue:GetUnboundedStringWidth()>width-23
    local height=tall and 76 or 60
    l.caption:SetHeight(height)
    l.cue:SetHeight(height-43)
    l.accent:SetHeight(height)
    K.place(l.caption,l:GetParent(),captionPoint(l,page,v,width,height,y))
    l.caption:Show()
end

local function paint(win,button,page,v)
    local d=button.effect
    if not d or not page or page.boss~=button.boss then return end
    local l=win.abilityLayer or makeLayer(win)
    l.dx,l.dy=EC.ArenaPosition.scale(page.boss)
    l.lines.n,l.strips.n,l.fills.n,l.details.n=0,0,0,0
    l.tone=tones[d.intent] or tones.attention
    l.fillAlpha=d.intent=="avoid" and .36 or .22
    l.effect,l.name,l.zones,l.pattern=d,button.title,{},d.pattern
    local hint,focusY
    local label=arcLabel(d)
    local which=d.enemies or {d.origin=="ally" and EC.PortraitData[page.boss].friendly or d.enemy or 1}
    local bx,by=caster(page,v,which[1])
    if not bx then bx,by=caster(page,v) end
    bx,by=bx or W/2,by or H/2
    local function zone(x,y,real)
        focusY=focusY or y
        local z={x=x,y=y,real=real,rx=d.radius and d.radius/l.dx,ry=d.radius and d.radius/l.dy}
        l.zones[#l.zones+1]=z
        if d.shape=="cone" or d.shape=="line" and d.width then
            local tx,ty,who
            if d.shape=="line" then
                tx,ty,who=token(page,v,function(t) return t.kind=="A" and not t.anchor end)
            else tx,ty,who=tank(page,v) end
            if not tx or B.distance2(x,y,tx,ty)<1 then
                tx,ty=x,y-36
                hint="Example facing north"
            else hint=(d.shape=="line" and "Example toward " or "Facing ")..who end
            frontal(l,x,y,tx,ty,d)
            l.zones[#l.zones].tx,l.zones[#l.zones].ty=tx,ty
        elseif d.radius and (d.shape=="circle" or d.shape=="spread") then
            circle(l,x,y,d.radius)
            if d.inner then circle(l,x,y,d.inner,true) end
        end
        if real or (d.pattern~="patches" and d.pattern~="trail" and d.pattern~="adds") then
            brackets(l,x,y,real)
        end
        return z
    end
    local copies={}
    for id,t in ipairs(page.tokens) do
        if t.kind=="s" and (not button.tokenID or button.tokenID==id) and
            B.spell(page.boss,t.spell)==button.title then
            copies[#copies+1]=id
        end
    end
    l.placed=#copies
    if d.shape=="raid" then
        l.fillAlpha=.13
        strip(l,0,0,W,H)
        line(l,2,2,W-2,2) line(l,W-2,2,W-2,H-2)
        line(l,W-2,H-2,2,H-2) line(l,2,H-2,2,2)
        focusY=by
    end
    if l.placed>0 then
        for i,id in ipairs(copies) do
            local x,y=B.tokenPoint(page,id,v)
            if i<=6 then zone(x,y,true)
            else l.zones[i]={x=x,y=y,real=true} end
        end
        if not hint then hint=l.placed==1 and "Placed" or l.placed.." placed" end
    elseif d.shape=="raid" then
        -- A raid-wide effect is drawn once even when it has several casters.
    elseif d.origin=="boss" or d.origin=="ally" then
        for _,slot in ipairs(which) do
            local x,y,who=caster(page,v,slot)
            if x then
                zone(x,y,true)
                if not hint and #which==1 then hint=who end
            end
        end
        if #l.zones==0 then
            hint="Place "..EC.Portraits.name(page.boss,0,which[1])
        end
    elseif d.origin~="none" and d.origin~="raid" then
        local x,y,who,real=target(page,v,d.origin,bx,by)
        hint=who
        if not real and d.pattern=="patches" then x,y=A.patchPoint(page.boss,1) end
        zone(x,y,real)
    end
    hint=A.diagram(l,page,v,zone,bx,by,hint)
    endPools(l)
    local title=label or ""
    if hint then title=title~="" and title.."   ·   "..hint or hint end
    caption(l,button.title,title,d.cue,focusY,page,v)
    l:Show()
end

A.draw={line=line,strip=strip,circle=circle,brackets=brackets,token=token,caster=caster,
    tank=tank,target=target,endPools=endPools}

function A.leave(button)
    local win=button.win
    if button.hot then button.hot:Hide() button.bar:Hide() end
    if win.hoverAbility~=button then return end
    win.hoverAbility,win.abilityToken=nil,nil
    if win.abilityLayer then
        win.abilityLayer:Hide()
        win.abilityLayer.caption:Hide()
    end
end

function A.clear(win)
    if win.hoverAbility then A.leave(win.hoverAbility) end
end

function A.marker(win,id)
    if not id or win.activeInput or win.mode~="map" then
        if win.abilityToken then A.clear(win) end
        return
    end
    local page=win.canvas.page
    local t=page and page.tokens[id]
    local title=t and t.kind=="s" and B.spell(page.boss,t.spell)
    local effect=title and EC.AbilityData[page.boss][title]
    if not effect then return A.marker(win,nil) end
    if win.abilityToken==id and win.hoverAbility.effect==effect then return end
    A.clear(win)
    local button={win=win,title=title,effect=effect,boss=page.boss,tokenID=id}
    win.abilityToken,win.hoverAbility=id,button
    paint(win,button,page,win.canvas.current)
end

function A.enter(button)
    local win=button.win
    if win.activeInput or win.mode~="map" or not button:IsVisible() or not button.effect then return end
    if win.hoverAbility~=button then A.clear(win) end
    win.hoverAbility=button
    button.hot:Show()
    button.bar:Show()
    paint(win,button,win.canvas.page,win.canvas.current)
end

function A.update(win,page,v)
    local button=win.hoverAbility
    if not button then return end
    local t=button.tokenID and page and page.tokens[button.tokenID]
    if not page or (not button.tokenID and not button:IsVisible()) or button.boss~=page.boss
        or (button.tokenID and (not t or t.kind~="s" or B.spell(page.boss,t.spell)~=button.title))
        or win.mode~="map" or win.activeInput then
        A.clear(win)
    else paint(win,button,page,v) end
end

function A.reset(side)
    A.clear(side.win)
    side.abilityRow=nil
    for _,row in ipairs(side.abilityRows or {}) do row:Hide() end
    side.abilityCount=0
end

function A.row(side,row,x,y,w,h)
    local pool=side.abilityRows or {}
    side.abilityRows=pool
    side.abilityCount=side.abilityCount+1
    local b=pool[side.abilityCount]
    if not b then
        b=UI.child(side.body,x,y,w,h)
        -- Put the wide hover area behind the clickable Wowhead icon.
        b:SetFrameLevel(side.body:GetFrameLevel())
        b.win=side.win
        b:EnableMouse(true)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",side.wheel)
        b:SetScript("OnEnter",A.enter)
        b:SetScript("OnLeave",A.leave)
        if EC.SpellIcons.enableDrag then EC.SpellIcons.enableDrag(b,b) end
        b.hot=K.fill(b,"ffffff0b")
        b.bar=UI.rect(b,0,0,2,h,K.color("efc477"))
        pool[side.abilityCount]=b
    end
    b.boss,b.title=side.index,row.title
    b.effect=EC.AbilityData[side.index][row.title]
    b.ecName="Ability · "..row.title
    b.hot:Hide()
    b.bar:Hide()
    K.place(b,side.body,x-9,y-4)
    b:SetSize(w+18,h+8)
    b.bar:SetHeight(h+8)
    b:Show()
    side.abilityRow=b
end
