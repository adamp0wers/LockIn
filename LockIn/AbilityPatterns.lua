-- Local spell diagrams. The spell rows supply the measured parts, the impact
-- and the response. Additional units, arrows and organic patches are examples.
local _,EC=...
local B,K,UI,A=EC.Board,EC.Kit,EC.UI,EC.AbilityHover
local W,H=B.W,B.H
local clamp,min,max=B.clamp,math.min,math.max
local cos,sin,pi=math.cos,math.sin,math.pi
local draw=A.draw
local line,token=draw.line,draw.token
local move,shadow,white=K.color("8cf3ec"),K.color("071017e0"),K.color("fff8e8")
local spore,venom,arcane=K.color("c5f56d"),K.color("a7ee64"),K.color("d5abff")

-- Use cropped masks instead of an extra frame per patch. The entire layer
-- stays under the pointer surface, unit labels and arrow handles.
local function mask(l,asset,x,y,w,h,color,opacity,variation)
    local a,b,c,d=max(0,x-w),max(0,y-h),min(W,x+w),min(H,y+h)
    if c-a<.02 or d-b<.02 then return end
    local p=l.details
    p.n=p.n+1
    local t=p[p.n]
    if not t then
        t=l:CreateTexture(nil,"ARTWORK")
        p[p.n]=t
    end
    if t.asset~=asset then t:SetTexture(K.asset("UI/"..asset)) t.asset=asset end
    K.place(t,l,a,b)
    t:SetSize(c-a,d-b)
    if variation then
        if variation%2==0 then w=-w end
        if variation%4>=2 then h=-h end
    end
    t:SetTexCoord(.5+(a-x)/(2*w),.5+(c-x)/(2*w),.5+(b-y)/(2*h),.5+(d-y)/(2*h))
    t:SetVertexColor(color[1],color[2],color[3])
    t:SetAlpha(opacity or 1)
    t:Show()
end

local function pigment(boss,tone)
    if boss==2 then return spore end
    if boss==6 then return venom end
    if boss==9 or boss==13 then return arcane end
    return tone.line
end

local function placedLayer(canvas)
    local l=UI.child(canvas.root,0,0,W,H)
    l:EnableMouse(false)
    l:SetFrameLevel(canvas.surface:GetFrameLevel()-1)
    l.lines,l.strips,l.fills,l.details={},{},{},{}
    canvas.spellLayer=l
    return l
end

-- Persistent range marks cost at most two texture regions per placement.
-- No full-raid tint, sample spawns or fabricated distances on a saved map.
function A.placed(canvas,page,v)
    local l=canvas.spellLayer
    local n=0
    local data=page.boss and EC.AbilityData[page.boss]
    local ghost=v and v.op=="N" and v.kind=="s"
    if data then
        for i=1,#page.tokens+(ghost and 1 or 0) do
            local t=page.tokens[i] or v
            local d=t.kind=="s" and data[B.spell(page.boss,t.spell)]
            local measured=d and d.radius and (d.shape=="circle" or d.shape=="spread")
            if d and (measured or d.pattern=="patches" or d.pattern=="trail" or d.pattern=="dodge") then
                if n==0 then
                    l=l or placedLayer(canvas)
                    l.details.n,l.lines.n,l.fills.n,l.strips.n=0,0,0,0
                    l.dx,l.dy=EC.ArenaPosition.scale(page.boss)
                end
                n=n+1
                local x,y=B.tokenPoint(page,i,v)
                local tone=A.tones[d.intent] or A.tones.attention
                if measured then
                    local rx,ry=d.radius/l.dx,d.radius/l.dy
                    -- Very large search areas would obscure all other markup.
                    local alpha=rx>H*.6 and .16 or .7
                    mask(l,"RangeZone",x,y,rx,ry,tone.line,alpha)
                    if d.inner then mask(l,"RangeZone",x,y,d.inner/l.dx,d.inner/l.dy,tone.line,.65) end
                else
                    mask(l,"RangePool",x,y,27,25,pigment(page.boss,tone),.84)
                end
            end
        end
    end
    if l then
        if n>0 then draw.endPools(l) end
        l.count=n
        l:SetShown(n>0)
    end
end

-- A movement cue is aqua. Incoming damage and forced movement use the cast
-- colour. Keep a dark edge on the shafts for bright terrain and frost rooms.
local function stroke(l,x,y,u,v,c,w)
    line(l,x,y,u,v,shadow,(w or 2)+2.3)
    line(l,x,y,u,v,c,w or 2)
end

local function arrow(l,x,y,u,v,c,gap,tail)
    local dx,dy=u-x,v-y
    local len=math.sqrt(dx*dx+dy*dy)
    gap,tail=gap or 0,tail or 0
    if len<gap+tail+8 then return end
    dx,dy=dx/len,dy/len
    x,y,u,v=x+dx*tail,y+dy*tail,u-dx*gap,v-dy*gap
    local a=min(10,(len-gap-tail)*.38)
    stroke(l,x,y,u,v,c,2.5)
    for side=-1,1,2 do
        stroke(l,u,v,u-a*dx+side*a*.65*dy,v-a*dy-side*a*.65*dx,c,2.5)
    end
end

local function pip(l,x,y,color,size)
    size=size or 6
    mask(l,"UnitDot",x,y,size,size,color)
end

local function radial(l,x,y,a,start,finish,c)
    arrow(l,x+start*cos(a),y+start*sin(a),x+finish*cos(a),y+finish*sin(a),c)
end

local function rays(l,x,y,inner,outer,count,c)
    for i=1,count do
        radial(l,x,y,2*pi*(i-.5)/count,inner,outer,c)
    end
end

-- Fixed examples stay put across redraws and across clients. Avoid the
-- compass and caption edges, leaving a clear lane between the spore patches.
local samples={{253,128},{427,103},{519,213},{306,254},{424,293},{185,215},{339,85},{491,146}}
local spores={{209,145},{279,79},{465,127},{297,226},{420,238},{169,243},{537,202},{331,295}}
function A.patchPoint(boss,i)
    local p=(boss==2 and spores or samples)[i]
    return p[1],p[2]
end

local function far(l,x,y,sep)
    for _,z in ipairs(l.zones) do if B.distance2(x,y,z.x,z.y)<sep*sep then return false end end
    return true
end

local function patches(l,page,zone)
    local d=l.effect
    if l.placed==0 then
        for j=1,#samples do
            if #l.zones>=d.count then break end
            local x,y=A.patchPoint(page.boss,j)
            if far(l,x,y,62) then zone(x,y,false) end
        end
    end
    for i,z in ipairs(l.zones) do
        if not d.radius then
            local size=z.real and 27 or 20+(i*5)%9
            mask(l,"RangePool",z.x,z.y,size,size*(.76+i%3*.10),pigment(page.boss,l.tone),.97,i)
        elseif not z.real then
            pip(l,z.x,z.y,l.tone.line,6)
        end
    end
end

local function trail(l,zone,z)
    local dir=z.x>W/2 and -1 or 1
    local vertical=z.y>H*.58 and -1 or 1
    local step=clamp((z.rx or 20)*1.6,33,57)
    if l.placed==0 then
        for i=1,l.effect.count-1 do
            zone(z.x+dir*step*i,z.y+vertical*step*i*i*.11,false)
        end
    end
    local prev
    for _,p in ipairs(l.zones) do
        if not l.effect.radius then mask(l,"RangePool",p.x,p.y,16,15,l.tone.line,.92) end
        if prev and l.placed==0 then arrow(l,prev.x,prev.y,p.x,p.y,move,5,7) end
        prev=p
    end
end

local function spread(l,zone,z)
    local d=l.effect
    local example=d.origin=="boss" and l.placed==0
    if l.placed==0 then
        local spots={{195,196},{520,196},{320,90},{419,290},{248,285},{453,105},{362,193},{304,134}}
        for _,point in ipairs(spots) do
            if #l.zones>=d.count+(example and 1 or 0) then break end
            if far(l,point[1],point[2],min(108,(z.rx or 34)*1.75)) then
                zone(point[1],point[2],false)
            end
        end
    end
    for i,p in ipairs(l.zones) do
        if (i>1 or not example) and not p.real then pip(l,p.x,p.y,l.tone.line,8) end
    end
end

local function chain(l,zone,z)
    local prev=z
    local dir=z.x>W/2 and -1 or 1
    local vertical=z.y>H/2 and -1 or 1
    local step=clamp((z.rx or 68)*.72,24,68)
    if l.placed==0 then
        for i=1,l.effect.count-1 do
            zone(clamp(z.x+i*step*dir,19,W-19),clamp(z.y+vertical*step*(i%2)*.68,19,H-19),false)
        end
    end
    for j=2,min(8,#l.zones) do
        local p=l.zones[j]
        local x,y=prev.x,prev.y
        for i=1,5 do
            local px=prev.x+(p.x-prev.x)*i/5
            local py=prev.y+(p.y-prev.y)*i/5+(i<5 and (i%2==0 and -5 or 5) or 0)
            stroke(l,x,y,px,py,l.tone.line)
            x,y=px,py
        end
        if not p.real then pip(l,p.x,p.y,white,7) end
        prev=p
    end
end

local function adds(l,zone,z,bx,by)
    local d=l.effect
    if l.placed==0 then
        local start=d.origin=="boss" and 1 or 0
        for i=start==1 and 1 or 2,d.count do
            local a=2*pi*(i-1)/d.count-.3
            local x,y=clamp(bx,155,W-155)+135*cos(a),clamp(by,112,H-112)+90*sin(a)
            zone(x,y,false)
        end
    end
    for i,p in ipairs(l.zones) do
        if not p.real then
            pip(l,p.x,p.y,l.tone.line,12)
            if d.shape=="raid" then arrow(l,p.x,p.y,bx,by,l.tone.line,32,13) end
        end
    end
end

local function swap(l,page,v,z)
    local x,y=token(page,v,function(t) return t.kind=="t" and t.num==2 end)
    if not x or B.distance2(x,y,z.x,z.y)<39*39 then
        x,y=z.x+(z.x>W/2 and -95 or 95),z.y
        pip(l,x,y,move,11)
    end
    local a,b=x-z.x,y-z.y
    local len=math.sqrt(a*a+b*b)
    a,b=-b*8/len,a*8/len
    arrow(l,z.x+a,z.y+b,x+a,y+b,l.tone.line,20,20)
    arrow(l,x-a,y-b,z.x-a,z.y-b,move,20,20)
end

local function split(l,page,v,z)
    local p=l.zones[2]
    local x,y
    if p then x,y=p.x,p.y
    else
        x,y=token(page,v,function(t) return t.kind=="a" end)
        if not x then
            x,y=z.x+(z.x>W/2 and -98 or 98),z.y
            pip(l,x,y,l.tone.line,11)
        end
    end
    local a,b=x-z.x,y-z.y
    local len=math.sqrt(a*a+b*b)
    if len<4 then a,b=1,0 else a,b=a/len,b/len end
    arrow(l,z.x,z.y,z.x-a*87,z.y-b*87,move,0,26)
    -- The Horror is stationary. Only the paired Huntresses both move.
    if p then arrow(l,x,y,x+a*87,y+b*87,move,0,26) end
end

local function pullOrPush(l,d,z,bx,by)
    local x,y=z.x,z.y
    local color=l.tone.line
    if d.origin=="tank" then
        local a,b=x-bx,y-by
        local length=math.sqrt(a*a+b*b)
        if length<1 then a,b=0,-1 else a,b=a/length,b/length end
        arrow(l,x,y,x+98*a,y+98*b,color,0,24)
    elseif d.pattern=="pull" then
        rays(l,x,y,clamp(z.rx or 97,65,122),26,6,color)
        if not z.real then pip(l,x,y,color,11) end
    else
        rays(l,x,y,37,113,8,color)
    end
end

local function markDispel(l,z)
    local x=clamp(z.x+(z.real and 25 or 0),12,W-12)
    local y=clamp(z.y-(z.real and 23 or 0),12,H-12)
    mask(l,"RangeZone",x,y,12,12,move,.8)
    stroke(l,x-6,y,x+6,y,move,3.7)
    stroke(l,x,y-6,x,y+6,move,3.7)
end

local function cast(l,p,page,v,z,bx,by)
    local x,y=z.x,z.y
    local c=l.tone.line
    if p=="channel" then
        local u,w=draw.caster(page,v,EC.PortraitData[page.boss].friendly)
        if u then arrow(l,x,y,u,w,c,23,15) end
    elseif p=="link" then
        local u,w=token(page,v,function(t,i)
            return t.kind=="b" and (B.enemyID(page,i,v) or 1)~=l.effect.enemy
        end)
        if u then
            stroke(l,x,y,u,w,c,3)
            mask(l,"RangePulse",u,w,36,36,c)
        end
    elseif p=="return" then
        local tx,ty=draw.target(page,v,"player",x,y)
        local a,b=tx-x,ty-y
        local len=math.sqrt(a*a+b*b)
        if len<1 then a,b=1,0 else a,b=a/len,b/len end
        local reach=max(119,len)
        arrow(l,x-b*7,y+a*7,x+a*reach-b*7,y+b*reach+a*7,c,0,24)
        arrow(l,x+a*reach+b*7,y+b*reach-a*7,x+b*7,y-a*7,c,24,0)
    elseif z.tx then
        arrow(l,x,y,z.tx,z.ty,c,16,26)
    elseif l.effect.origin=="boss" then
        local u,w=draw.target(page,v,"player",x,y)
        arrow(l,x,y,u,w,c,5,23)
    else
        arrow(l,bx,by,x,y,c,12,23)
    end
end

function A.diagram(l,page,v,zone,bx,by,hint)
    local d,p=l.effect,l.pattern
    local z=l.zones[1]
    if not z and d.shape=="raid" then
        z={x=bx,y=by,real=true}
    end
    if not z then return hint end
    local x,y=z.x,z.y
    local c=l.tone.line
    if p=="patches" then
        patches(l,page,zone)
        if l.placed==0 and not z.real then hint="Example patches" end
    elseif p=="trail" then
        trail(l,zone,z)
    elseif p=="spread" then
        spread(l,zone,z)
        if l.placed==0 and hint=="Example target" then hint="Example targets" end
    elseif p=="chain" then
        chain(l,zone,z)
        if l.placed==0 then hint="Example jumps" end
    elseif p=="adds" then
        adds(l,zone,z,bx,by)
        if l.placed==0 then hint="Example spawns" end
    elseif p=="swap" then
        swap(l,page,v,z)
        if l.placed==0 then hint="Tank swap" end
    elseif p=="split" then
        split(l,page,v,z)
    elseif p=="push" or p=="pull" then
        pullOrPush(l,d,z,bx,by)
    elseif p=="travel" or p=="return" or p=="channel" or p=="link" then
        cast(l,p,page,v,z,bx,by)
    elseif p=="dispel" then
        markDispel(l,z)
    elseif p=="pulse" then
        for i=1,min(6,max(1,#l.zones)) do
            local a=l.zones[i] or z
            local radius=min(a.rx or 116,150)
            mask(l,"RangePulse",a.x,a.y,radius,radius*l.dx/l.dy,c,.8)
        end
    elseif p=="stack" then
        rays(l,x,y,84,24,5,move)
        if not z.real then pip(l,x,y,move,9) end
    elseif p=="interrupt" then
        local a,b=clamp(x+24,13,W-13),clamp(y-24,13,H-13)
        mask(l,"RangeZone",a,b,13,13,c)
        stroke(l,a-6,b-6,a+6,b+6,c,3)
        stroke(l,a+6,b-6,a-6,b+6,c,3)
    elseif p=="kite" or p=="pursuit" then
        local sx=x>W/2 and -1 or 1
        local sy=y>H/2 and -1 or 1
        arrow(l,x,y,x+sx*80,y+sy*12,c,8,20)
        pip(l,x+sx*80,y+sy*12,move,8)
        arrow(l,x+sx*80,y+sy*12,x+sx*152,y+sy*62,move,0,12)
    elseif p=="dodge" then
        if not d.radius then mask(l,"RangePool",x,y,25,24,c,.76) end
        local dir=x>W/2 and -1 or 1
        arrow(l,x,y,x+dir*max((z.rx or 0)+31,74),y,move,0,22)
    elseif p=="focus" then
        mask(l,"RangePulse",x,y,32,32,c,.91)
    end
    return hint
end
