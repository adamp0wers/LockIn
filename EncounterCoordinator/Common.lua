local addonName,EC=...
local UI=EC.UI
local K={}
EC.Kit=K
local colors={}
local path="Interface\\AddOns\\"..addonName.."\\Media\\"

function K.color(s)
    if type(s)=="table" then return s end
    s=s or "d5dbe0"
    local c=colors[s]
    if not c then
        local h=s:gsub("^#","")
        c={tonumber(h:sub(1,2),16)/255,tonumber(h:sub(3,4),16)/255,tonumber(h:sub(5,6),16)/255}
        if #h==8 then c[4]=tonumber(h:sub(7,8),16)/255 end
        colors[s]=c
    end
    return c
end

function K.place(f,parent,x,y)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
end

function K.asset(name)
    return path..(name:gsub("/","\\"))..".tga"
end

function K.art(parent,x,y,w,h,name,layer,sub)
    local t=parent:CreateTexture(nil,layer or "ARTWORK",nil,sub or 0)
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    t:SetSize(w,h)
    t:SetTexture(K.asset(name))
    return t
end

-- Keep the compass in map space. A texture has no mouse handlers, so the
-- same area remains usable for drawing and dragging on both clients.
function K.compass(parent,right,scale,layer)
    local size,pad=75/scale,12/scale
    local rose=K.art(parent,right-pad-size,pad,size,size,"UI/Compass",layer)
    rose:SetAlpha(.9)
    return rose
end

function K.font(parent,x,y,w,h,text,size,color,align,style)
    local f=UI.label(parent,x,y,w,h,text,size or 14,K.color(color),align or "LEFT")
    f.ecBold=style=="bold"
    f.ecSerif=style=="title"
    -- UI.label applies the selected font consistently at every size.
    return f
end

local function face(b,key)
    if key==b.ecFace and (not key or b.ecFill:GetWidth()==b:GetWidth() and b.ecFill:GetHeight()==b:GetHeight()) then return end
    b.ecFace=key
    if not key then
        if b.ecFill then b.ecFill:Hide() end
        return
    end
    if not b.ecFill then
        b.ecFill=K.art(b,0,0,b:GetWidth(),b:GetHeight(),"UI/"..key,"BACKGROUND")
    else
        b.ecFill:SetTexture(K.asset("UI/"..key))
        b.ecFill:SetSize(b:GetWidth(),b:GetHeight())
        b.ecFill:Show()
    end
end

function K.restyle(b)
    local enabled=b:IsEnabled()
    local hot=b.hot and enabled
    local mode=b.ecStyle
    local color=b.ecColor or K.color("afcde3")
    if mode=="flat" then
        face(b,nil)
        if hot then color=K.color("ffffff") end
    elseif mode=="icon" then
        face(b,nil)
        local active=b.active
        if b.shade then
            UI.tint(b.shade,K.color(active and "352b1c" or "1b2026"))
            b.shade:SetShown(hot or active)
        end
        if b.underline then b.underline:SetShown(active) end
        local ink=K.color(active and "f3cc82" or hot and "fff4da" or "bfc8d2")
        if b.mono then b.mono:SetVertexColor(ink[1],ink[2],ink[3]) end
        if b.initials then UI.textColor(b.initials,ink) end
        if b.ecSwap then
            local name=b.ecSwap..(active and "Active" or "")
            if name~=b.ecLastGlyph then
                b.ecGlyph:SetTexture(K.asset("UI/"..name))
                b.ecLastGlyph=name
            end
        end
    elseif mode=="phase" then
        face(b,b.active and "PhaseActive" or hot and "PhaseHot" or "Phase")
        color=K.color(b.active and "291906" or hot and "fff2cd" or "dadce3")
    elseif mode=="primary" or mode=="stop" then
        local stop=mode=="stop"
        face(b,(stop and "ButtonStop" or "ButtonGold")..(hot and "Hot" or ""))
        color=K.color(stop and "ffefe9" or "211809")
    elseif mode=="tool" or mode=="control" then
        local active=b.active
        local raised=mode~="tool" or b.ecSwap
        local key=active and "ButtonActive" or hot and "ButtonHot" or raised and "Button" or nil
        face(b,key)
        color=K.color(hot and "ffffff" or active and "ffe5a9" or "c3daec")
        if b.ecGlyph and b.ecSwap then
            local name=b.ecSwap..(active and "Active" or "")
            if name~=b.ecLastGlyph then
                b.ecGlyph:SetTexture(K.asset("UI/"..name))
                b.ecLastGlyph=name
            end
        end
    elseif hot then color=K.color("ffffff") end
    if b.caption then
        UI.textColor(b.caption,color)
        if mode then b.caption:SetShadowColor(0,0,0,(mode=="primary" or mode=="phase" and b.active) and 0 or .85) end
    end
    b:SetAlpha(enabled and 1 or b.active and .95 or mode=="phase" and .72 or .43)
end

function K.enabled(b,enabled)
    b:SetEnabled(not not enabled)
    K.restyle(b)
end

function K.link(parent,x,y,w,h,text,callback,size,color,align,style)
    local b=UI.child(parent,x,y,w,h,"Button")
    b.ecColor=K.color(color or "afcde3")
    b.caption=K.font(b,0,0,w,h,text or "",size or 14,b.ecColor,align or "CENTER",style)
    b:SetScript("OnEnter",function(s) s.hot=true K.restyle(s) end)
    b:SetScript("OnLeave",function(s) s.hot=false K.restyle(s) end)
    if callback then b:SetScript("OnClick",callback) end
    return b
end

function K.cta(parent,x,y,w,h,text,callback)
    local b=K.link(parent,x,y,w,h,text,callback,14,"120f0b","CENTER","bold")
    b.ecStyle="primary"
    K.restyle(b)
    return b
end

function K.tool(parent,x,y,w,h,text,callback,icon)
    local b=K.link(parent,x,y,w,h,text,callback,14)
    b.ecStyle="tool"
    if icon then
        b.ecGlyph=K.art(b,8,(h-16)/2,16,16,"UI/"..icon)
        if icon=="Move" or icon=="Arrow" or icon=="Erase" then b.ecSwap=icon end
        K.place(b.caption,b,29,0)
        b.caption:SetWidth(w-32)
        b.caption:SetJustifyH("LEFT")
    end
    K.restyle(b)
    return b
end

function K.state(b,enabled,active)
    b.active=not not active
    K.enabled(b,enabled)
end

function K.fill(parent,color,layer,sub)
    local t=parent:CreateTexture(nil,layer or "BACKGROUND",nil,sub or 0)
    t:SetAllPoints(parent)
    UI.tint(t,K.color(color))
    return t
end

-- The clamped window includes the rim. All controls and map coordinates
-- are relative to the inner frame. The eight textures never take clicks.
local pad,corner=8,32
function K.sizeWindow(body,w,h)
    local frame=body:GetParent()
    local width,height=w+2*pad,h+2*pad
    frame:SetSize(width,height)
    body:SetSize(w,h)
    local rim=body.rim
    -- Overlap the uniform ends by one unit to avoid seams at fractional scale.
    rim.top:SetWidth(width-2*(corner-1))
    rim.bottom:SetWidth(width-2*(corner-1))
    rim.left:SetHeight(height-2*(corner-1))
    rim.right:SetHeight(height-2*(corner-1))
end

function K.windowContent(frame,w,h)
    K.fill(frame,"030405","BACKGROUND",-1)
    local body=UI.child(frame,pad,pad,w,h)
    local function piece(anchor,x,y,width,height,l,r,t,b)
        local tex=frame:CreateTexture(nil,"BORDER")
        tex:SetTexture(K.asset("UI/WindowRim"))
        tex:SetPoint(anchor,frame,anchor,x,-y)
        tex:SetSize(width,height)
        tex:SetTexCoord(l,r,t,b)
        return tex
    end
    local start,span=corner-1,pad/corner
    body.rim={
        piece("TOPLEFT",0,0,corner,corner,0,1,0,1),
        piece("TOPRIGHT",0,0,corner,corner,1,0,0,1),
        piece("BOTTOMLEFT",0,0,corner,corner,0,1,1,0),
        piece("BOTTOMRIGHT",0,0,corner,corner,1,0,1,0),
        top=piece("TOPLEFT",start,0,1,pad,.75,.9375,0,span),
        bottom=piece("BOTTOMLEFT",start,0,1,pad,.75,.9375,span,0),
        left=piece("TOPLEFT",0,start,pad,1,0,span,.75,.9375),
        right=piece("TOPRIGHT",0,start,pad,1,span,0,.75,.9375),
    }
    K.sizeWindow(body,w,h)
    return body
end
