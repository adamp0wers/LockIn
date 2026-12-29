local _,EC=...
local UI,K=EC.UI,EC.Kit
local Icons={}
EC.SpellIcons=Icons

-- These two rows describe creatures. The original references used an
-- encounter symbol and Soul Vigor (a separate buff), respectively.
local kathris="npc=254472"
local souls="npc=256819"
for _,group in pairs(EC.Hyjal.spellIndex) do
    for _,entry in pairs(group) do
        if entry.target==kathris then
            entry.label,entry.icon="Kathris · NPC 254472",nil
        elseif entry.target=="spell=1270187" or entry.target==souls then
            entry.target,entry.label,entry.icon=souls,"Fragmented Souls · NPC 256819",nil
            entry.textOnly=true
        end
    end
end

local function fileID(value)
    return type(value)=="number" and value>0 and value%1==0
end

local function paint(texture,entry)
    if entry.target==kathris then
        texture:SetTexture(nil)
        return EC.Portraits.set(texture,136184)
    end
    local id=tonumber(entry.target:match("^spell=(%d+)$"))
    if not id or id<=0 or id==1270187 then return false end
    local asset
    if C_Spell and type(C_Spell.GetSpellTexture)=="function" then
        local current,original=C_Spell.GetSpellTexture(id)
        if issecretvalue and (issecretvalue(current) or issecretvalue(original)) then return false end
        if not fileID(current) then return false end
        -- A temporary override on a player's spell should not change a guide.
        asset=fileID(original) and original or current
    elseif type(entry.icon)=="string" and entry.icon:match("^[%w_%-]+$") then
        -- Only clients without the spell API use the exact built-in name.
        asset="Interface\\Icons\\"..entry.icon
    else
        return false
    end
    texture:SetTexCoord(0,1,0,1)
    return texture:SetTexture(asset)~=false
end

function Icons.set(texture,entry)
    -- A pooled row must never retain the previous ability if a lookup fails.
    local ok,shown=pcall(paint,texture,entry)
    if not ok or not shown then
        texture:Hide()
        pcall(texture.SetTexture,texture,nil)
        return false
    end
    texture:Show()
    return true
end

local function press(button,key)
    if key~="LeftButton" then return end
    button.spellDragged=nil
    local row=button.abilityRow
    if row then row.win:startSpell(button,row) end
end

local function release(button,key)
    if key~="LeftButton" then return end
    local row=button.abilityRow
    local win=row and row.win
    if win and win.gesture and win.gesture.spellButton==button then win:release() end
end

-- Only briefing rows and their source links get map input. Both pools are
-- reused across page turns, so read the current binding on each mouse-down.
function Icons.enableDrag(button,row)
    if button.abilityRow~=row then
        button.abilityRow=row
        button:SetScript("OnMouseDown",press)
        button:SetScript("OnMouseUp",release)
    end
end

function Icons.new(win,parent,size,rim,gold,wheel)
    local b=UI.child(parent,0,0,size,size,"Button")
    b.iconSize=size
    b.edge=UI.rect(b,0,0,size,size,rim)
    b.image=b:CreateTexture(nil,"ARTWORK")
    b.image:SetPoint("CENTER",b,"CENTER",0,0)
    b.image:SetSize(size-2,size-2)
    b.underline=UI.rect(b,0,20,1,1,gold)
    b:SetScript("OnEnter",function(btn)
        UI.tint(btn.edge,gold)
        btn.underline:SetShown(not btn.hasIcon)
        if btn.abilityRow then EC.AbilityHover.enter(btn.abilityRow) end
    end)
    b:SetScript("OnLeave",function(btn)
        UI.tint(btn.edge,rim)
        btn.underline:Hide()
        if btn.abilityRow then EC.AbilityHover.leave(btn.abilityRow) end
    end)
    b:SetScript("OnClick",function(btn)
        -- Returning to the same icon after a cancelled drag can also
        -- produce a click. A fresh press always restores the source link.
        if btn.spellDragged then btn.spellDragged=nil return end
        win:dialog(btn.entry.label,"https://www.wowhead.com/forever/"..btn.entry.target,512,nil,false)
    end)
    if wheel then
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",wheel)
    end
    return b
end

function Icons.place(b,x,y,entry,probe,title)
    if b.entry~=entry then b.spellDragged=nil end
    b.entry,b.ecName=entry,entry.label
    b.hasIcon=Icons.set(b.image,entry)
    b.edge:SetShown(b.hasIcon)
    b.underline:Hide()
    if b.hasIcon then
        b:SetSize(b.iconSize,b.iconSize)
    else
        -- Keep the reference on the text itself, with no empty icon frame.
        probe:SetText(title)
        local width=math.ceil(probe:GetUnboundedStringWidth())+4
        b:SetSize(width,22)
        b.underline:SetWidth(width)
    end
    K.place(b,b:GetParent(),x,y)
    b:Show()
    return b.hasIcon
end
