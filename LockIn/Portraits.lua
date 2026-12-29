local _,EC=...
local P={data=EC.PortraitData,revision=0}
EC.Portraits=P
local single={1}
-- If portrait lookup is temporarily unavailable, don't mark a friendly NPC
-- as a hostile unit. The fallback also comes from the player's own client.
local friendlyArt={}
for _,row in pairs(P.data) do
    if row.friendly then
        friendlyArt[row.faces[row.friendly]]="Interface\\Icons\\Ability_Hunter_Pet_Bear"
    end
end

function P.fallback(texture,display)
    local icon=friendlyArt[display]
    if not icon then return false end
    texture:SetTexCoord(.07,.93,.07,.93)
    texture:SetTexture(icon)
    texture:Show()
    return true
end

function P.count(boss)
    local row=P.data[boss]
    return row and #row.faces or 1
end

function P.order(boss,phase)
    local row=P.data[boss]
    return row and row.phases and (row.phases[phase] or row.phases[1]) or single
end

-- IDs stay local. The wire carries only a slot number within an encounter.
function P.face(boss,phase,enemy)
    local row=P.data[boss]
    if not row then return end
    -- Custom phase order says nothing about shapeshifts.
    return row.faces[enemy or 1]
end

function P.name(boss,phase,enemy)
    local row=P.data[boss]
    return row and row.names and row.names[enemy or 1] or EC.Hyjal.encounters[boss].n
end

function P.set(texture,display)
    if not display or type(SetPortraitTextureFromCreatureDisplayID)~="function" then return false end
    texture:SetTexCoord(0,1,0,1)
    local ok,result=pcall(SetPortraitTextureFromCreatureDisplayID,texture,display)
    if not ok or result==false then return false end
    texture:Show()
    return true
end

function P.frame(parent,x,y,size)
    local kit=EC.Kit
    local portrait=kit.art(parent,x,y,size,size,"UI/Enemy")
    portrait.ring=kit.art(parent,x,y,size,size,"UI/PortraitRing","ARTWORK",1)
    portrait.ring:Hide()
    return portrait
end

-- The client fills the texture from its own creature models. Some models
-- finish loading after the first call. Retry only on PORTRAITS_UPDATED.
function P.paint(texture,display)
    if texture.ecDisplay==display and texture.ecRevision==P.revision then return end
    texture.ecDisplay,texture.ecRevision=display,P.revision
    local ok=P.set(texture,display)
    texture.ecHasPortrait=ok
    if not ok and not P.fallback(texture,display) then
        texture:SetTexture(EC.Kit.asset("UI/Enemy"))
        texture:SetTexCoord(0,1,0,1)
    end
    if texture.ring then texture.ring:SetShown(ok) end
end
