-- A marquee belongs to one editor and one page. Only a drag of the selected
-- items produces a live preview or a saved edit.
local _,EC=...
local B,UI=EC.Board,EC.UI
local S={}
EC.Selection=S

function S.escape(win)
    local g=win.gesture
    if win.capturing or not (win.pingArmed or win.selection or win.canvas.sizeFocus
        or win.tool=="Danger" or g and (g.box or g.group or g.resize or g.paint)) or win.activeInput or
        InCombatLockdown() or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then return false end
    if win.selectionKeys then win.selectionKeys:SetPropagateKeyboardInput(false) end
    if win.tool=="Danger" and not g and not win.pingArmed then win.tool="Move" end
    win:cancel()
    win:refresh()
    return true
end

-- Use a temporary listener so Escape can cancel a box or ping without closing the
-- live presentation. Pass all other keys through, including during combat.
function S.watchEscape(win)
    if InCombatLockdown() then return end
    local keys=win.selectionKeys
    if keys and keys:IsShown() then return end
    if not keys then
        keys=UI.child(win.canvas.surface,0,0,1,1)
        win.selectionKeys=keys
        keys:EnableMouse(false)
        keys:SetScript("OnKeyDown",function(_,key)
            if key=="ESCAPE" then S.escape(win) end
        end)
        keys:EnableKeyboard(true)
    end
    keys:SetPropagateKeyboardInput(true)
    keys:Show()
end

local function assign(win,selection)
    win.selection=selection
    win.canvas.selection=selection
    if selection then S.watchEscape(win) end
end
S.assign=assign

function S.clear(win)
    if win.marquee then win.marquee:Hide() end
    if win.selectionKeys then win.selectionKeys:Hide() end
    local s=win.selection
    if not s then return end
    assign(win,nil)
    -- Some callers, such as the notes dialog, cancel without refreshing the
    -- whole window. Remove the handles immediately in that case as well.
    if win.canvas.page==s.page and win.canvas.root:IsVisible() then
        win.canvas:show(s.page,nil,false,GetTime())
    end
end

local function rectangle(win,left,top,width,height)
    local f=win.marquee
    if not f then
        local surface=win.canvas.surface
        f=UI.child(surface,0,0,1,1)
        win.marquee=f
        f:EnableMouse(false)
        f:SetFrameLevel(surface:GetFrameLevel()+5)
        f.fill=UI.rect(f,0,0,1,1,{.19,.54,.88,.18})
        f.fill:SetAllPoints(f)
        f.top=UI.rect(f,0,0,1,1,UI.c.gold,"BORDER")
        f.left=UI.rect(f,0,0,1,1,UI.c.gold,"BORDER")
        f.bottom=UI.rect(f,0,0,1,1,UI.c.gold,"BORDER")
        f.right=UI.rect(f,0,0,1,1,UI.c.gold,"BORDER")
    end
    width,height=math.max(1,width),math.max(1,height)
    f:SetPoint("TOPLEFT",win.canvas.surface,"TOPLEFT",math.min(left,B.W-1),-math.min(top,B.H-1))
    f:SetSize(width,height)
    f.top:SetWidth(width)
    f.bottom:SetWidth(width)
    f.bottom:SetPoint("TOPLEFT",f,"TOPLEFT",0,1-height)
    f.left:SetHeight(height)
    f.right:SetHeight(height)
    f.right:SetPoint("TOPLEFT",f,"TOPLEFT",width-1,0)
    f:Show()
end

-- Cache the visible centers when a box starts. The page cannot change under
-- an active gesture. This also avoids recomputing every arrow's clipped ends
-- on each frame as the pointer moves.
local function targets(page)
    local points={}
    for i=1,#page.tokens do
        local x,y=B.tokenPoint(page,i)
        points[#points+1]={x=x,y=y,token=i}
    end
    for i,a in ipairs(page.arrows) do
        local x,y,tx,ty=B.arrowSpan(page,a)
        if x then points[#points+1]={x=(x+tx)/2,y=(y+ty)/2,arrow=i} end
    end
    return points
end

local function same(a,b)
    for i in pairs(a) do if not b[i] then return false end end
    for i in pairs(b) do if not a[i] then return false end end
    return true
end

local function sweep(win,g,x,y)
    local page=g.page
    local x0,y0=math.floor(g.sx+.5),math.floor(g.sy+.5)
    x,y=B.clamp(math.floor(x+.5),0,B.W),B.clamp(math.floor(y+.5),0,B.H)
    local left,right=math.min(x,x0),math.max(x,x0)
    local top,bottom=math.min(y,y0),math.max(y,y0)
    rectangle(win,left,top,right-left,bottom-top)
    g.points=g.points or targets(page)
    local tokens,arrows={},{}
    for _,point in ipairs(g.points) do
        if point.x>=left and point.x<=right and point.y>=top and point.y<=bottom then
            if point.token then tokens[point.token]=true else arrows[point.arrow]=true end
        end
    end
    -- A badge can sit outside the rectangle or cover its owner's edge.
    -- Selecting either should leave the pair attached.
    for i,t in ipairs(page.tokens) do
        if t.anchor and (tokens[t.anchor] or tokens[i]) then
            tokens[t.anchor],tokens[i]=true,true
        end
    end
    local old=win.selection
    if old and same(old.tokens,tokens) and same(old.arrows,arrows) then return end
    if next(tokens) or next(arrows) then
        assign(win,{page=page,tokens=tokens,arrows=arrows})
    elseif old then assign(win,nil)
    else return end
    win.canvas:show(page,nil,false,GetTime())
end

function S.press(win,page,x,y,id)
    local focused=win.canvas.sizeFocus
    EC.Resize.clear(win)
    if focused and not win.selection then win.canvas:draw(page,nil) end
    local arrow=not id and B.hitArrow(page,x,y)
    local s=win.selection
    if s and s.page==page and (s.tokens[id] or s.arrows[arrow]) then
        S.watchEscape(win)
        win.gesture={page=page,sx=x,sy=y,group=s}
        return true
    end
    if s then S.clear(win) end
    -- A press on an unselected item still uses its ordinary single-item
    -- controls, including an arrow's endpoint handles and label editing.
    if id or arrow then return false end
    win.gesture={page=page,sx=x,sy=y,box=true}
    return true
end

function S.track(win,g,x,y)
    if not g.moved then return end
    if g.box then
        if not g.points then S.watchEscape(win) end
        return sweep(win,g,x,y)
    end
    local s=g.group
    local v=B.groupPreview(g.page,s.tokens,s.arrows,x-g.sx,y-g.sy)
    if v and v.dx==0 and v.dy==0 then v=nil end
    local old=win.localPreview
    if (not old and not v) or (v and old and v.dx==old.dx and v.dy==old.dy) then return end
    win.localPreview=v
    win.canvas:show(g.page,v,false,GetTime())
    win.app.net:preview(v)
end

function S.release(win,g,v)
    if g.box then
        if win.marquee then win.marquee:Hide() end
        if not win.selection then S.clear(win) end
        if win.selection then
            for i in ipairs(g.page.tokens) do
                if win.selection.tokens[i] then EC.Resize.focus(win,g.page,i,true) break end
            end
        end
        return
    end
    if not v then
        local id=next(g.group.tokens)
        if id then EC.Resize.focus(win,g.page,id,true) end
        return
    end
    -- App:edit clears the gesture and its preview. Retain the selection only
    -- on this same page, so a second drag can refine the placement.
    win.app:edit(function(_,page)
        if page==g.page and B.finish(page,v) then
            assign(win,g.group)
            local id=next(g.group.tokens)
            if id then EC.Resize.focus(win,page,id,true) end
        end
    end)
end
