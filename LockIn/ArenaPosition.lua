local _,EC=...
local B=EC.Board
local A={}
EC.ArenaPosition=A

local HYJAL,REVISION=2981,1

-- Forever Dungeon Routes Data/Guides.lua and GuideStage.lua, in our encounter
-- order. Full textures cover 16:9 in world yards, with north at the top.
-- Bump REVISION when the source artwork or its world scale changes.
local halfHeights={45,46,50,50,55,58,45,52,50,52,45,48,56}
local arenas={}
for boss,half in ipairs(halfHeights) do
    -- Match Canvas.lua, including the asymmetric crops. cx,cy locate the
    -- full texture's center on the board. dx,dy are yards per board unit.
    local crop=EC.Hyjal.roomPlans[boss].crop
    local left,top,span=0,0,1
    if crop then left,top,span=crop[1]/640,crop[2]/360,crop[3]/640 end
    arenas[boss]={
        cx=(.5-left)*B.W/span, cy=(.5-top)*B.H/span,
        dx=2*half*span*16/9/B.W, dy=2*half*span/B.H,
    }
end

-- Local distances need the room's scale and crop, but no world origin.
function A.scale(boss)
    local arena=arenas[boss]
    if arena then return arena.dx,arena.dy end
end

local function readable(v)
    return (not issecretvalue or not issecretvalue(v)) and (not canaccessvalue or canaccessvalue(v))
end

local function finite(v)
    return type(v)=="number" and v > -math.huge and v < math.huge
end

local function invalid(north,west,z,instance)
    -- Check all four results before inspecting values or comparing the map ID.
    if not (readable(north) and readable(west) and readable(z) and readable(instance)) then
        return "restricted"
    end
    if not (finite(north) and finite(west) and finite(z) and finite(instance)) then return "unavailable" end
    if instance~=HYJAL then return "instance" end
    if north==0 and west==0 and z==0 then return "unavailable" end
end

local function valid(p)
    return readable(p) and type(p)=="table" and (not issecrettable or not issecrettable(p))
        and (not canaccesstable or canaccesstable(p))
        and not invalid(p.north,p.west,p.z,p.instance)
end

A.validPosition=valid

function A.read(unit)
    if not readable(unit) or type(unit)~="string" then return nil,"unit" end
    if unit~="player" and not unit:match("^party[1-4]$") then
        local i=tonumber(unit:match("^raid([1-9]%d?)$"))
        if not i or i>40 then return nil,"unit" end
    end
    if type(UnitPosition)~="function" then return nil,"unavailable" end
    local ok,north,west,z,instance=pcall(UnitPosition,unit)
    if not ok then return nil,"restricted" end
    local reason=invalid(north,west,z,instance)
    if reason then return nil,reason end
    return {north=north,west=west,z=z,instance=instance}
end

function A.calibrate(boss,position,boardX,boardY)
    local a=readable(boss) and finite(boss) and arenas[boss]
    if not a or not valid(position) or not readable(boardX) or not readable(boardY)
        or not finite(boardX) or not finite(boardY) or boardX<0 or boardX>B.W or boardY<0 or boardY>B.H then
        return nil
    end
    -- One known landmark fixes the world coordinates of the texture center.
    return {
        north=position.north+(boardY-a.cy)*a.dy,
        west=position.west+(boardX-a.cx)*a.dx,
        z=position.z,instance=HYJAL,boss=boss,revision=REVISION,
    }
end

function A.project(calibration,boss,position)
    local a=readable(boss) and finite(boss) and arenas[boss]
    if not a or not valid(calibration) or not valid(position)
        or not readable(calibration.boss) or calibration.boss~=boss
        or not readable(calibration.revision) or calibration.revision~=REVISION then return nil end
    local x=a.cx+(calibration.west-position.west)/a.dx
    local y=a.cy+(calibration.north-position.north)/a.dy
    -- Allow floating-point noise when round-tripping an exact map edge.
    local epsilon=1e-7
    if x < -epsilon or x>B.W+epsilon or y < -epsilon or y>B.H+epsilon then return nil end
    return B.clamp(x,0,B.W),B.clamp(y,0,B.H)
end
