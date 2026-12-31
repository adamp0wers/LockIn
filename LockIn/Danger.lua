-- Translucent danger paint is stored as short paths on the phase. The
-- cursor, editing handles and pending stroke stay outside the saved layout.
local _,EC=...
local B,UI=EC.Board,EC.UI
local D={}
EC.Danger=D
local radius=B.BRUSH_RADIUS

local function distance(x,y,a,b,c,d)
    local u,v=c-a,d-b
    local k=B.clamp(((x-a)*u+(y-b)*v)/math.max(1,u*u+v*v),0,1)
    return B.distance2(x,y,a+k*u,b+k*v)
end

function D.hit(page,x,y)
    if not page.danger then return end
    for id=#page.danger,1,-1 do
        local p=page.danger[id]
        if B.distance2(x,y,p[1],p[2])<=radius^2 then return id end
        for i=3,#p,2 do
            if distance(x,y,p[i-2],p[i-1],p[i],p[i+1])<=radius^2 then return id end
        end
    end
end

function D.erase(page,x,y)
    local i=D.hit(page,x,y)
    if not i then return false end
    table.remove(page.danger,i)
    if #page.danger==0 then page.danger=nil end
    return true
end

-- Rasterize round-ended segments into non-overlapping horizontal spans.
-- Overlapping brush passes stay equally transparent, even on a filled area.
local step=1
local function span(rows,index,left,right)
    left,right=math.max(0,math.floor(left+.5)),math.min(B.W,math.floor(right+.5))
    if right<=left then return end
    local row=rows[index]
    if not row then rows[index]={left,right} return end
    local at=1
    while row[at] and row[at+1]<left do at=at+2 end
    if not row[at] or row[at]>right then
        table.insert(row,at,left)
        table.insert(row,at+1,right)
        return
    end
    row[at]=math.min(row[at],left)
    right=math.max(right,row[at+1])
    while row[at+2] and row[at+2]<=right do
        right=math.max(right,row[at+3])
        table.remove(row,at+2)
        table.remove(row,at+2)
    end
    row[at+1]=right
end

local function capsule(rows,x,y,tx,ty,r)
    if y>ty then x,y,tx,ty=tx,ty,x,y end
    local dx,dy=tx-x,ty-y
    local len=math.sqrt(dx*dx+dy*dy)
    local ox,oy=0,0
    if len>0 then ox,oy=r*dy/len,r*dx/len end
    local first=math.max(0,math.floor((y-r)/step))
    local last=math.min(B.H/step-1,math.floor((ty+r)/step))
    for row=first,last do
        local cy=(row+.5)*step
        local left,right=B.W,0
        if math.abs(cy-y)<=r then
            local d=math.sqrt(r*r-(cy-y)^2)
            left,right=x-d,x+d
        end
        if math.abs(cy-ty)<=r then
            local d=math.sqrt(r*r-(cy-ty)^2)
            left,right=math.min(left,tx-d),math.max(right,tx+d)
        end
        if dy>0 then
            for sign=-1,1,2 do
                local u=cy-y+sign*oy
                if u>=0 and u<=dy then
                    local edge=x+sign*ox+dx*u/dy
                    left,right=math.min(left,edge),math.max(right,edge)
                end
            end
        end
        span(rows,row,left,right)
    end
end

local function path(rows,points,r)
    if #points==2 then capsule(rows,points[1],points[2],points[1],points[2],r) end
    for i=3,#points,2 do capsule(rows,points[i-2],points[i-1],points[i],points[i+1],r) end
end

local function render(surface,layer,strokes,current)
    -- Reuse the committed mask during a drag, copying just its row data.
    if layer.source~=strokes or layer.count~=(strokes and #strokes or 0) or not layer.rows then
        layer.source,layer.count,layer.rows=strokes,strokes and #strokes or 0,{}
        if strokes then for _,points in ipairs(strokes) do path(layer.rows,points,layer.r) end end
    elseif current==layer.current then return end
    layer.current=current
    local rows=layer.rows
    if current then rows=B.copy(rows) path(rows,current,layer.r) end
    local used=0
    for row=0,B.H/step-1 do
        local parts=rows[row]
        if parts then
            for i=1,#parts,2 do
                local x,x2=parts[i],parts[i+1]
                -- Coalesce vertical runs, especially large filled rectangles.
                local prev=rows[row-1]
                if not prev or prev[i]~=x or prev[i+1]~=x2 then
                    local h=step
                    local below=rows[row+1]
                    while below and below[i]==x and below[i+1]==x2 do
                        h=h+step
                        below=rows[row+h/step]
                    end
                    used=used+1
                    local t=layer[used]
                    if not t then
                        t=UI.rect(surface,x,row*step,x2-x,h,layer.color,"BACKGROUND",layer.sub)
                        layer[used]=t
                    else
                        if t.paintX~=x or t.paintY~=row then t:SetPoint("TOPLEFT",surface,"TOPLEFT",x,-row*step) end
                        if t.paintW~=x2-x or t.paintH~=h then t:SetSize(x2-x,h) end
                        if used>layer.used then t:Show() end
                    end
                    t.paintX,t.paintY,t.paintW,t.paintH=x,row,x2-x,h
                end
            end
        end
    end
    for i=used+1,layer.used do layer[i]:Hide() end
    layer.used=used
end

function D.draw(canvas,page,v)
    local current=v and v.op=="D" and v.stroke or nil
    if not canvas.paint then
        if not page.danger and not current then return end
        canvas.paint={
            {r=radius+2,color={1,.13,.09,.20},sub=-7,used=0},
            {r=radius,color={1,.035,.045,.33},sub=-6,used=0},
        }
    end
    for _,layer in ipairs(canvas.paint) do render(canvas.surface,layer,page.danger,current) end
end

function D.cursor(win,x,y)
    local canvas=win.canvas
    local ring=canvas.brush
    if not x then if ring then ring:Hide() end return end
    if not ring then
        ring=EC.Kit.art(canvas.surface,0,0,1,1,"UI/RangePulse","OVERLAY")
        ring:SetVertexColor(1,.42,.28)
        canvas.brush=ring
    end
    local r=radius+2
    local left,top=math.max(0,x-r),math.max(0,y-r)
    local right,bottom=math.min(B.W,x+r),math.min(B.H,y+r)
    ring:SetPoint("TOPLEFT",canvas.surface,"TOPLEFT",left,-top)
    ring:SetSize(right-left,bottom-top)
    ring:SetTexCoord((left-x+r)/(2*r),(right-x+r)/(2*r),(top-y+r)/(2*r),(bottom-y+r)/(2*r))
    ring:Show()
end

local function sample(points,x,y)
    local n=#points
    if n>0 and points[n-1]==x and points[n]==y then return false end
    if n>=4 and distance(points[n-1],points[n],points[n-3],points[n-2],x,y)<=2
        and B.distance2(points[n-3],points[n-2],x,y)<=40^2 then
        -- Retain corners, but a straight sweep needs only two samples.
        n=n-2
    elseif n>=B.MAX_POINTS*2 then
        local best,at=math.huge
        for i=3,n-3,2 do
            local d=distance(points[i],points[i+1],points[i-2],points[i-1],points[i+2],points[i+3])
            if d<best then best,at=d,i end
        end
        table.remove(points,at)
        table.remove(points,at)
        n=n-2
    end
    points[n+1],points[n+2]=x,y
    return true
end

function D.track(win,g,x,y)
    x=B.clamp(math.floor(x/2+.5)*2,0,B.W)
    y=B.clamp(math.floor(y/2+.5)*2,0,B.H)
    D.cursor(win,x,y)
    if not sample(g.paint,x,y) then return end
    local v={op="D",stroke=B.copy(g.paint)}
    win.localPreview=v
    win.canvas:show(g.page,v,false,GetTime())
    win.app.net:preview(v)
end

function D.press(win,page,key,x,y)
    if key=="RightButton" then
        if D.hit(page,x,y) then win.app:edit(function(_,p) D.erase(p,x,y) end) end
        return
    end
    if page.danger and #page.danger>=B.MAX_STROKES then
        win:message("Danger limit reached. Right-click a stroke to remove it.")
        return
    end
    EC.Selection.watchEscape(win)
    win.gesture={page=page,sx=x,sy=y,paint={}}
    D.track(win,win.gesture,x,y)
end
