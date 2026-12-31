-- Sizing grips live on the editor's canvas. They never enter a presentation,
-- a copied map or the hit boxes for normal movement, arrows and erasure.
local _,EC=...
local B,UI,S=EC.Board,EC.UI,EC.Selection
local R={}
EC.Resize=R

local gold,light,dark={1,.78,.4},{1,.94,.71},{.12,.08,.045}
local side=14
local function grip(surface,part)
    local f=UI.child(surface,0,0,side,side)
    f:EnableMouse(false)
    f:SetFrameLevel(surface:GetFrameLevel()+6)
    UI.rect(f,0,0,side,side,dark)
    f.fill=UI.rect(f,1,1,side-2,side-2,gold,"BORDER")
    f.part=part
    f.lines={}
    for i=1,5 do
        local line=f:CreateLine(nil,"ARTWORK")
        line:SetThickness(1.45)
        UI.tint(line,dark)
        f.lines[i]=line
    end
    f:Hide()
    return f
end

local function place(f,x,y,sx,sy)
    x,y=B.clamp(x,7,B.W-7),B.clamp(y,7,B.H-7)
    if x~=f.x or y~=f.y then
        f.x,f.y=x,y
        f:SetPoint("TOPLEFT",f:GetParent(),"TOPLEFT",x-7,7-y)
    end
    if f.sx~=sx or f.sy~=sy then
        f.sx,f.sy=sx,sy
        local function line(i,a,b,c,d)
            f.lines[i]:SetStartPoint("TOPLEFT",f,7+sx*a,-7-sy*b)
            f.lines[i]:SetEndPoint("TOPLEFT",f,7+sx*c,-7-sy*d)
        end
        if f.part=="icon" then
            line(1,-3,-3,3,3)
            line(2,-3,-3,-3,0) line(3,-3,-3,0,-3)
            line(4,3,3,3,0) line(5,3,3,0,3)
        else
            line(1,-4,0,4,0)
            line(2,-4,0,-1,-3) line(3,-4,0,-1,3)
            line(4,4,0,1,-3) line(5,4,0,1,3)
        end
    end
    f:Show()
end

local function badge(canvas,part,icon,text,x,y,hint)
    local f=canvas.sizeBadge
    if not part then if f then f:Hide() end return end
    if not f then
        f=UI.child(canvas.surface,0,0,100,21)
        f:EnableMouse(false)
        f:SetFrameLevel(canvas.surface:GetFrameLevel()+7)
        f.edge=UI.rect(f,0,0,100,21,UI.c.brass)
        f.fill=UI.rect(f,1,1,98,19,UI.c.tag,"BORDER")
        f.label=UI.label(f,4,0,92,21,"",11,light,"CENTER")
        canvas.sizeBadge=f
    end
    local title=part=="icon" and "Icon "..icon.."%" or part=="text" and "Text "..text.."%"
        or "Icon "..icon.."%   Text "..text.."%"
    if hint then title=title.."   ·   Drag to resize   ·   Right-click to reset" end
    f.label:SetText(title)
    local width=math.ceil(f.label:GetUnboundedStringWidth())+18
    f:SetWidth(width)
    f.edge:SetWidth(width)
    f.fill:SetWidth(width-2)
    f.label:SetWidth(width-8)
    f:SetPoint("TOPLEFT",canvas.surface,"TOPLEFT",B.clamp(x-width/2,2,B.W-width-2),-(y>=58 and y-53 or y+28))
    f:Show()
end

function R.hide(canvas)
    if canvas.grips then
        canvas.grips.icon:Hide()
        canvas.grips.text:Hide()
        badge(canvas)
    end
end

function R.draw(canvas,page)
    local s=canvas.sizeFocus
    local t=page.tokens[s.id]
    local m=canvas.markers[s.id]
    if s.page~=canvas.page or not t or not m or not m:IsShown() then return R.hide(canvas) end
    if not canvas.grips then
        canvas.grips={icon=grip(canvas.surface,"icon"),text=grip(canvas.surface,"text")}
    end
    local icon,text=canvas.grips.icon,canvas.grips.text
    local x,y=m.ecX,m.ecY
    local caption=m.border:IsShown()
    local cx,cy=canvas:captionCenter(s.id)
    if t.kind~="l" then
        local gap=B.diameter(t,m.ecAttached)/2+2
        local sx=x+gap+9>B.W and -1 or 1
        -- Stay on the opposite side of a caption. This also separates a
        -- T1/H1 role chip from the diagonal grip on small markers.
        local sy=caption and cy>=y and -1 or 1
        if not caption and y+gap>B.H-7 then sy=-1 end
        place(icon,x+sx*gap,y+sy*gap,sx,sy)
    else icon:Hide() end
    if caption then
        local gap=m.ecWidth/2+6
        local sx=cx+gap+8>B.W and -1 or 1
        if icon:IsShown() and math.abs(cx+sx*gap-icon.x)<15 and math.abs(cy-icon.y)<15 then sx=-sx end
        place(text,cx+sx*gap,cy,sx,1)
    else text:Hide() end
    local part=s.drag or s.hot
    UI.tint(icon.fill,(part=="icon" or part=="both") and light or gold)
    UI.tint(text.fill,(part=="text" or part=="both") and light or gold)
    if part then
        local f=part=="text" and text or icon
        badge(canvas,part,math.floor(m.ecIconScale*100+.5),math.floor(m.ecTextScale*100+.5),
            s.mx or f.x,s.my or f.y,not s.drag)
    else badge(canvas) end
end

function R.clear(win)
    local c=win.canvas
    if not c or not c.sizeFocus then return end
    c.sizeFocus=nil
    R.hide(c)
    if not win.selection and win.selectionKeys then win.selectionKeys:Hide() end
end

function R.focus(win,page,id,transient)
    local c=win.canvas
    R.clear(win)
    c.sizeFocus={page=page,id=id,token=page.tokens[id],transient=transient}
    if not transient then S.watchEscape(win) end
    if c.page==page then c:draw(page,c.current) end
end

local function hit(c,page,x,y)
    local s=c.sizeFocus
    if not s or s.page~=page or page.tokens[s.id]~=s.token or not c.grips then return end
    for _,f in ipairs({c.grips.text,c.grips.icon}) do
        if f:IsShown() and math.abs(x-f.x)<=8 and math.abs(y-f.y)<=8 then return f end
    end
end

function R.hover(win,page,x,y,inside,id)
    local c=win.canvas
    local handle=inside and hit(c,page,x,y)
    local s=c.sizeFocus
    if not handle and id and (win.selection and win.selection.tokens[id]
        or not win.selection and page.tokens[id].kind=="l") then
        if not s or s.id~=id then R.focus(win,page,id,true) s=c.sizeFocus end
    elseif s and s.transient and not handle and not win.selection and id~=s.id then
        R.clear(win)
        c:draw(page,c.current)
        return
    end
    if s then
        local hot=handle and handle.part or nil
        if hot~=s.hot then
            s.hot=hot
            R.draw(c,page)
        end
    end
    return handle
end

-- Preserve a box selection across the one history entry made on release.
local function edit(win,s,selection,fn)
    win.app:edit(function(_,page)
        if page~=s.page or page.tokens[s.id]~=s.token then return end
        fn(page)
        if selection then S.assign(win,selection) end
        R.focus(win,page,s.id,selection~=nil)
    end)
end

function R.press(win,page,key,x,y)
    local c=win.canvas
    local grip=hit(c,page,x,y)
    if not grip then return false end
    local s=c.sizeFocus
    local linked=IsShiftKeyDown() and (win.selection or (c.grips.text:IsShown() and c.grips.icon:IsShown()))
    local part=linked and "both" or grip.part
    local ids=win.selection and win.selection.tokens or {[s.id]=true}
    if key=="RightButton" then
        edit(win,s,win.selection,function(p)
            for id in pairs(ids) do
                if part~="text" then p.tokens[id].iconScale=nil end
                if part~="icon" then p.tokens[id].textScale=nil end
            end
        end)
        return true
    end
    s.drag,s.hot,s.mx,s.my=part,nil,x,y
    S.watchEscape(win)
    win.gesture={page=page,id=s.id,token=s.token,sx=x,sy=y,resize=s,selection=win.selection,
        signX=grip.sx,signY=grip.sy,part=part,axis=grip.part,tokens=ids}
    R.draw(c,page)
    return true
end

function R.track(win,g,x,y)
    local dx,dy=(x-g.sx)*g.signX,(y-g.sy)*g.signY
    local travel=g.axis=="text" and dx or (dx+dy)*.7
    local delta=g.moved and B.clamp(math.floor(travel/4+.5)*B.SCALE_STEP,
        B.MIN_SCALE-B.MAX_SCALE,B.MAX_SCALE-B.MIN_SCALE) or 0
    local s=g.resize
    s.mx,s.my=x,y
    if delta==g.lastDelta then return end
    g.lastDelta=delta
    local v={op="S",tokens=g.tokens,part=g.part,delta=delta}
    if not B.validPreview(g.page,v) then v=nil end
    win.localPreview=v
    win.canvas:show(g.page,v,false,GetTime())
    win.app.net:preview(v)
end

function R.release(win,g,v)
    local s=g.resize
    s.drag,s.mx,s.my=nil,nil,nil
    win.hoverX,win.hoverY=nil,nil
    if v then
        edit(win,s,g.selection,function(page) B.finish(page,v) end)
    else
        win.app.net:preview(nil)
        win.canvas:show(g.page,nil,false,GetTime())
    end
end
