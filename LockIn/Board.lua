local _, EC = ...
local B = {}
EC.Board = B

-- All clients use the same logical, top-left origin, independent of their UI scale.
B.W, B.H = 720, 400
B.PHASES, B.SLOTS, B.MAX_TOKENS, B.MAX_ARROWS = 4, 6, 56, 40
B.MAX_LABEL, B.MAX_NAME_BYTES, B.MAX_ALIAS = 32, 72, 20
B.INSET = 19
-- Logical map units. A square class icon covers more of the field than
-- a round role badge, so its rim stays inside the normal marker diameter.
B.sizes={boss=32,unit=26,player=22,group=24,spell=23,attached=18}
-- The absence of a scale is the original size, including in saved plans.
B.MIN_SCALE,B.MAX_SCALE,B.SCALE_STEP=60,200,10
B.MAX_STROKES,B.MAX_POINTS,B.BRUSH_RADIUS=24,48,22
B.rooms = { "Hall", "Ring", "Grid" }
B.classes = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT",
    "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }
B.kinds = {
    b = { "Boss",   {1, .42, .32}, "UI-HUD-Nameplates-LevelIndicator-Skull" },
    t = { "Tank",   {.561, .792, 1}, "UI-LFG-RoleIcon-Tank" },
    h = { "Healer", {.482, .918, .604}, "UI-LFG-RoleIcon-Healer" },
    d = { "DPS",    {1, .624, .533}, "UI-LFG-RoleIcon-DPS" },
    a = { "Add",    {1, .65, .48} },
    p = { "Player", {.84, .89, .96} },
    s = { "Ability",{1, .84, .47} },
    l = { "Label",  {1, .965, .843} },
}
B.marks = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local groupColors = {
    {.78,.63,1}, {.29,.89,.86}, {1,.70,.41}, {.95,.52,.69},
    {.60,.84,1}, {.68,.92,.50}, {.96,.87,.41}, {.97,.74,.87},
}
local markColors = {
    {1,.90,.25}, {1,.54,.14}, {.80,.47,1}, {.37,.95,.30},
    {.70,.84,1}, {.29,.62,1}, {1,.31,.31}, {.95,.95,.93},
}
for i = 1, 8 do
    B.kinds[tostring(i)] = { "Group " .. i, groupColors[i], nil, nil, "G" .. i }
    B.kinds[string.char(64 + i)] = { B.marks[i], markColors[i], nil, i }
end

function B.clamp(n, low, high)
    return math.max(low, math.min(high, n))
end

function B.point(x, y, marker)
    local pad = marker and B.INSET or 3
    return B.clamp(math.floor(x + .5), pad, B.W - pad),
           B.clamp(math.floor(y + .5), pad, B.H - (marker and 34 or pad))
end

function B.inBounds(x, y, marker)
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    local a, b = B.point(x, y, marker)
    return x == a and y == b
end

function B.empty(room,boss,phase)
    return { room = room or 1, boss=boss, phase=phase, tokens = {}, arrows = {} }
end

function B.new(example)
    local plan = { active = 1, pages = {} }
    for i = 1, B.PHASES do plan.pages[i] = B.empty() end
    if example then
        local page = plan.pages[1]
        page.tokens = {
            { kind="b", x=360, y=138 }, { kind="t", num=1, x=360, y=55 },
            { kind="d", num=1, x=360, y=216 }, { kind="h", num=1, x=360, y=310 },
            { kind="1", x=204, y=260 }, { kind="2", x=516, y=260 },
        }
        page.arrows = {
            { anchor=5, x=204, y=260, tx=108, ty=164 },
            { anchor=6, x=516, y=260, tx=612, ty=164 },
        }
    end
    return plan
end

function B.copy(t)
    local result = {}
    for k,v in pairs(t) do
        result[k] = type(v) == "table" and B.copy(v) or v
    end
    return result
end

-- Count visible input in code points, even on clients using Lua 5.1. A remote
-- label must never introduce WoW markup, control codes or malformed UTF-8.
local function textLength(s)
    local i,count = 1,0
    while i <= #s do
        local c = s:byte(i)
        if c < 128 then
            if c < 32 or c == 124 or c == 127 then return end
            i = i + 1
        else
            local n = c >= 194 and c < 224 and 1 or c >= 224 and c < 240 and 2
                      or c >= 240 and c < 245 and 3
            if not n or i + n > #s then return end
            local c2 = s:byte(i+1)
            if c == 194 and c2 < 160 or c == 224 and c2 < 160 or c == 237 and c2 >= 160 or
               c == 240 and c2 < 144 or c == 244 and c2 > 143 then return end
            if c == 226 and c2 == 128 and s:byte(i+2) >= 168 and s:byte(i+2) <= 174 then return end
            for j=i+1,i+n do
                local b = s:byte(j)
                if b < 128 or b > 191 then return end
            end
            i = i + n + 1
        end
        count=count+1
    end
    return count
end
B.textLength=textLength

function B.validName(s)
    if type(s) ~= "string" or #s == 0 or #s > B.MAX_NAME_BYTES or s:find("[^%a '%-\128-\255]")
        or s:find("^ ") or s:find(" $") or s:find("  ") then return false end
    return textLength(s)~=nil
end

function B.validLabel(s)
    if type(s)~="string" or #s==0 or #s>B.MAX_LABEL*4 or s:find("^ ") or s:find(" $") then return false end
    local length=textLength(s)
    return length~=nil and length<=B.MAX_LABEL
end

function B.cleanLabel(s)
    if type(s)~="string" then return end
    s=s:match("^ *(.-) *$")
    if B.validLabel(s) then return s end
end

-- An optional display name belongs to the placed icon, independently of
-- role numbering, roster identity, enemy slot, and any attached raid mark.
function B.validAlias(s)
    if not B.validLabel(s) or #s>B.MAX_ALIAS*4 then return false end
    return textLength(s)<=B.MAX_ALIAS
end

function B.labelWidth(text,percent)
    local base=math.min(252,18+8*(textLength(text) or 0))
    return 2*math.ceil(base*(percent or 100)/200)
end

function B.isMark(kind)
    return B.kinds[kind]~=nil and B.kinds[kind][4]~=nil
end

local roleLetters={t="T",h="H",d="D"}
function B.isRole(kind)
    return roleLetters[kind]~=nil
end

function B.hasText(t,boss)
    return t.kind=="l" or t.alias~=nil or B.isRole(t.kind) or t.kind=="p" or (t.kind=="b" and boss~=nil)
end

function B.diameter(t,attached)
    local base=attached and B.sizes.attached or t.kind=="p" and B.sizes.player
        or t.kind=="s" and B.sizes.spell or t.kind=="b" and B.sizes.boss
        or tonumber(t.kind) and B.sizes.group or B.sizes.unit
    return base*(t.iconScale or 100)/100
end

local function validScale(value)
    return type(value)=="number" and value>=B.MIN_SCALE and value<=B.MAX_SCALE and value%B.SCALE_STEP==0
end

function B.validSizes(t,boss)
    return (t.iconScale==nil or (t.kind~="l" and validScale(t.iconScale)))
        and (t.textScale==nil or (B.hasText(t,boss) and validScale(t.textScale)))
end

-- Allocate the lowest free number independently for each role. Deleting T1
-- should leave T2 assigned to the same group throughout the presentation.
function B.nextRole(page,kind)
    if not B.isRole(kind) then return end
    local used={}
    for _,t in ipairs(page.tokens) do
        if t.kind==kind and t.num then used[t.num]=true end
    end
    local n=1
    while used[n] do n=n+1 end
    return n
end

local function tokenAt(page,index,v)
    if v and v.op=="N" and index==#page.tokens+1 then return v end
    return page.tokens[index]
end

function B.roleID(page,index,v)
    local t=tokenAt(page,index,v)
    local letter=t and roleLetters[t.kind]
    if letter then return letter..(t.num or B.nextRole(page,t.kind)) end
end

function B.enemyCount(boss)
    return boss and EC.Portraits and EC.Portraits.count(boss)
end

-- Legacy guide phases have a preferred order. Named phases are independent
-- of guide order and start with the first unused portrait in the encounter.
local function chooseEnemy(order,count,used)
    local best=order[1] or 1
    for _,id in ipairs(order) do
        if used[id]<used[best] then best=id end
    end
    for id=1,count do
        if used[id]<used[best] then best=id end
    end
    return best
end

-- Older layouts contain only anonymous boss markers. Reserve any explicit
-- slots first, then assign the rest in placement order. Reading a preview
-- must never modify the committed page.
local function resolveEnemies(page,index,save)
    local count=B.enemyCount(page.boss)
    if not count then return end
    local order=not page.custom and EC.Portraits.order(page.boss,page.phase or 1) or {}
    local used={0,0,0,0}
    for _,t in ipairs(page.tokens) do
        if t.enemy then used[t.enemy]=used[t.enemy]+1 end
    end
    for i,t in ipairs(page.tokens) do
        if t.kind=="b" and not t.enemy then
            local id=chooseEnemy(order,count,used)
            if i==index then return id end
            if save then t.enemy=id end
            used[id]=used[id]+1
        end
    end
    return chooseEnemy(order,count,used)
end

function B.nextEnemy(page)
    return resolveEnemies(page)
end

function B.enemyID(page,index,v)
    local t=tokenAt(page,index,v)
    if t and t.kind=="b" then return t.enemy or resolveEnemies(page,index) end
end

-- A marker stores the original guide row, counting section headings. The
-- title, target and art come from this encounter's local guide on each client.
function B.spell(boss,index)
    local encounter=EC.Hyjal.encounters[boss]
    if not encounter or type(index)~="number" then return end
    local row=encounter.moves[index]
    if not row or not row[2] then return end
    local entries=EC.Hyjal.spellIndex[encounter.slug]
    local entry=entries and entries[row[1]]
    if type(entry)~="table" or type(entry.target)~="string" then return end
    -- Two guide rows refer to creatures rather than combat spells.
    if entry.target:match("^spell=[1-9]%d*$") or entry.target:match("^npc=[1-9]%d*$") then
        return row[1],entry
    end
end

function B.spellID(boss,title)
    local encounter=EC.Hyjal.encounters[boss]
    if not encounter or type(title)~="string" then return end
    for i,row in ipairs(encounter.moves) do
        if row[1]==title and B.spell(boss,i) then return i end
    end
end

function B.iconDefault(page,id,v)
    local t=tokenAt(page,id,v)
    if not t or t.kind=="l" then return end
    if B.isRole(t.kind) then return B.roleID(page,id,v) end
    if t.kind=="p" then return t.name end
    if t.kind=="s" then return (B.spell(page.boss,t.spell)) end
    if t.kind=="a" then return "Adds" end
    if t.kind=="b" and page.boss and EC.Portraits then
        return EC.Portraits.name(page.boss,page.phase,B.enemyID(page,id,v))
    end
    return B.kinds[t.kind][5] or B.kinds[t.kind][1]
end

function B.validToken(t,boss)
    if type(t)~="table" or not B.kinds[t.kind] or not B.inBounds(t.x, t.y, true) then return false end
    if not B.validSizes(t,boss) then return false end
    if t.alias~=nil and (t.kind=="l" or not B.validAlias(t.alias)) then return false end
    if t.anchor and not B.isMark(t.kind) then return false end
    if t.num~=nil and not B.isRole(t.kind) then return false end
    if t.spell~=nil and t.kind~="s" then return false end
    if t.enemy~=nil and (t.kind~="b" or type(t.enemy)~="number" or t.enemy%1~=0 or
            t.enemy<1 or t.enemy>(B.enemyCount(boss) or 4)) then return false end
    if t.kind=="s" then
        return t.name==nil and t.class==nil and t.text==nil and B.spell(boss,t.spell)~=nil
    elseif t.kind == "p" then
        return B.validName(t.name) and (t.class == 0 or B.classes[t.class] ~= nil)
    elseif t.kind=="l" then
        return B.validLabel(t.text)
    elseif t.num~=nil then
        return type(t.num)=="number" and t.num>=1 and t.num<=B.MAX_TOKENS and t.num%1==0
    end
    return true
end

local function canHost(t)
    return type(t)=="table" and t.kind~="l" and not B.isMark(t.kind)
end

-- Resolve forward references only once the whole token list is available.
function B.prepareTokens(page,boss,originalRoles)
    local occupied,used={},{}
    local anonymous=false
    for _,t in ipairs(page.tokens) do
        if not B.validToken(t,boss or page.boss) then return false end
        if t.kind=="b" and not t.enemy then anonymous=true end
        -- Older custom boards could contain repeated ground marks.
        if (boss or page.boss) and B.isMark(t.kind) then
            if used[t.kind] then return false end
            used[t.kind]=true
        end
        if t.anchor then
            if occupied[t.anchor] or not canHost(page.tokens[t.anchor]) then return false end
            occupied[t.anchor]=true
        end
        if t.num then
            -- Validate each original role's IDs before merging saved roles.
            local id=(originalRoles and originalRoles[t] or t.kind)..t.num
            if used[id] then return false end
            used[id]=true
        end
    end
    if anonymous then resolveEnemies(page,nil,true) end
    if originalRoles then
        -- Keep the first occurrence of each previous number, respecting any
        -- existing DPS slots. Allocate collisions only after all reservations.
        for _,t in ipairs(page.tokens) do
            if originalRoles[t] and t.num then
                local id=t.kind..t.num
                if used[id] then t.num=nil else used[id]=true end
            end
        end
    end
    -- Old saved drafts and hand-built pages may predate numbered roles.
    for _,t in ipairs(page.tokens) do
        if B.isRole(t.kind) and not t.num then t.num=B.nextRole(page,t.kind) end
    end
    return true
end

-- Prefer the original offsets. For a crowded pull, try the other sides so
-- that a boss's skull doesn't cover a nearby tank or its role number.
local enemyOffsets={{0,31},{31,0},{-31,0},{0,-31},{22,22},{-22,22},{22,-22},{-22,-22}}
local unitOffsets={{18,18},{-18,18},{26,0},{-26,0},{0,26},{18,-18},{-18,-18},{0,-26}}

local function namedIcon(page,t)
    return t.alias or (page.boss and t.kind=="b")
end

local function freeSpot(page,owner,x,y,v,extra)
    local moving=v and v.op=="M" and v.id
    for i,t in ipairs(page.tokens) do
        -- Test only independent positions, so two attached marks can never
        -- move each other back and forth or depend on the rendering order.
        if i~=owner and not t.anchor then
            local px,py=t.x,t.y
            if i==moving then px,py=v.x,v.y end
            local dx,dy=x-px,y-py
            if t.kind=="l" then
                if math.abs(dy)<12*(t.textScale or 100)/100+16+extra and
                    math.abs(dx)<B.labelWidth(t.text,t.textScale)/2+16+extra then return false end
            elseif dx*dx+dy*dy<(32+extra+math.max(0,B.diameter(t)/2-16))^2 then return false
            elseif (t.kind=="p" or namedIcon(page,t)) and math.abs(dx)<41*(t.textScale or 100)/100+extra
                and dy>0 and dy<49+extra+math.max(0,B.diameter(t)/2-16) then return false end
        end
    end
    return true
end

local function badgePoint(page,owner,x,y,v,mark)
    local kind=page.tokens[owner].kind
    local keepBelowClear=kind=="p" or namedIcon(page,page.tokens[owner]) and y<35
    local enemy=kind=="b" or kind=="a"
    local offsets=enemy and enemyOffsets or unitOffsets
    local extra=math.max(0,B.diameter(mark,true)/2-9)
    local gap=extra+math.max(0,B.diameter(page.tokens[owner])/2-(enemy and 16 or 13))
    local sx=x>B.W-42-gap and -1 or 1
    local sy=y<(enemy and 51 or 40)+gap and 1 or -1
    local function offset(n)
        return (n<0 and -1 or 1)*math.floor(math.abs(n)*(1+gap/(enemy and 31 or 26))+.5)
    end
    for _,d in ipairs(offsets) do
        local px,py=x+sx*offset(d[1]),y+sy*offset(d[2])
        if px>=B.INSET and px<=B.W-B.INSET and py>=B.INSET and py<=B.H-34
            and not (keepBelowClear and py>y) and freeSpot(page,owner,px,py,v,extra) then
            return px,py
        end
    end
    return B.clamp(x+sx*offset(offsets[1][1]),B.INSET,B.W-B.INSET),
        B.clamp(y+sy*offset(offsets[1][2]),B.INSET,B.H-34)
end

local function margins(t,attached)
    if t.kind=="l" then
        return math.max(B.INSET,B.labelWidth(t.text,t.textScale)/2+2),
            math.max(B.INSET,math.ceil(12*(t.textScale or 100)/100)+2)
    end
    local gap=math.max(B.INSET,math.ceil(B.diameter(t,attached)/2)+2)
    return gap,gap
end

-- Attached marks follow their owner even while a drag is only a preview.
-- Dragging the mark itself temporarily detaches it until the next drop.
function B.tokenPoint(page,index,v)
    if v and v.op=="G" then return B.tokenPoint(B.groupPage(page,v),index) end
    if v and v.op=="S" then return B.tokenPoint(B.resizePage(page,v),index) end
    local t=tokenAt(page,index,v)
    if not t then return end
    local x,y=t.x,t.y
    if v and v.op=="M" and v.id==index then
        x,y=v.x,v.y
    elseif t.anchor then
        x,y=B.tokenPoint(page,t.anchor,v)
        x,y=badgePoint(page,t.anchor,x,y,v,t)
    end
    if t.kind=="l" or t.iconScale then
        local pad,upper=margins(t,t.anchor and not (v and v.op=="M" and v.id==index))
        x,y=B.clamp(x,pad,B.W-pad),B.clamp(y,upper,B.H-34)
    end
    return x,y
end

-- In close pairs, give each boss its own side of the gap. Keep a caption
-- clear of a lower portrait even when the pair is staggered.
local function bossCaption(page,index,v,x,y,top,width,height)
    local left,right=2,B.W-2
    for i=1,#page.tokens+(v and v.op=="N" and 1 or 0) do
        local t=tokenAt(page,i,v)
        if i~=index and t.kind=="b" then
            local px,py=B.tokenPoint(page,i,v)
            local radius=B.diameter(t)/2+2
            if math.abs(py-y)<math.max(height,16*(t.textScale or 100)/100) then
                if px<x then left=math.max(left,(px+x)/2+1)
                elseif px>x then right=math.min(right,(px+x)/2-1) end
            elseif py>top-radius and py<top+height+radius then
                if px<x then left=math.max(left,px+radius)
                elseif px>x then right=math.min(right,px-radius) end
            end
        end
    end
    if right-left<36 or left>x or right<x then left,right=2,B.W-2 end
    width=math.min(width,right-left)
    return B.clamp(x-width/2,left,right-width),top,width,height
end

-- Keep captions on the map without changing a marker's saved position.
local function captionTop(y,offset,height,above)
    if above and y-offset-height<2 then above=false end
    if y+offset+height>B.H-2 then above=true end
    return above and y-offset-height or y+offset
end

function B.playerCaption(t,x,y,width)
    local height=math.ceil(15*(t.textScale or 100)/100)
    local top=captionTop(y,B.diameter(t)/2+2,height)
    return B.clamp(x-width/2,2,B.W-2-width),top,width,height
end

function B.roleCaption(t,role,x,y,above)
    local factor=(t.textScale or 100)/100
    local w,h=math.ceil((#role>2 and 22 or 18)*factor),math.ceil(11*factor)
    local dy=math.max(B.diameter(t)/2-4.5,4)+math.max(0,h-11)/2
    if y-dy-h/2<2 then above=false end
    if y+dy+h/2>B.H-2 then above=true end
    local cx=x+(#role>2 and 0 or 2)
    return B.clamp(cx-w/2,2,B.W-2-w),y+(above and -dy or dy)-h/2,w,h
end

-- Drawing, clicks and arrow handles use the same rectangle. A supplied
-- name always takes precedence over the automatic encounter caption.
function B.aliasRect(page,index,v,x,y,bossName)
    local t=tokenAt(page,index,v)
    local caption=t.alias or bossName or B.iconDefault(page,index,v)
    local factor=(t.textScale or 100)/100
    local width=math.ceil(B.clamp(11+7*textLength(caption),36,t.alias and 126 or 90)*factor)
    local height=math.ceil(16*factor)
    local above=false
    if y>=35 then
        if t.anchor and not (v and v.op=="M" and v.id==index) then
            local _,cy=B.tokenPoint(page,t.anchor,v)
            above=cy>=y
        elseif not B.isMark(t.kind) then
            for j,m in ipairs(page.tokens) do
                if m.anchor==index and not (v and v.op=="M" and v.id==j) then
                    local _,my=B.tokenPoint(page,j,v)
                    above=my>y
                    break
                end
            end
        end
    end
    local attached=t.anchor and not (v and v.op=="M" and v.id==index)
    local offset=math.max(16,B.diameter(t,attached)/2+(t.kind=="b" and 0 or 2))
    local top=captionTop(y,offset,height,above)
    if page.boss and t.kind=="b" then return bossCaption(page,index,v,x,y,top,width,height) end
    return B.clamp(x-width/2,2,B.W-2-width),top,width,height
end

local function projectedArrow(page,arrow,v)
    local moved=v.op=="S" and B.resizePage(page,v) or B.groupPage(page,v)
    for i,a in ipairs(page.arrows) do
        if a==arrow then return moved,moved.arrows[i] end
    end
    return moved,arrow
end

function B.origin(page, arrow, v)
    if v and (v.op=="G" or v.op=="S") then return B.origin(projectedArrow(page,arrow,v)) end
    if page.tokens[arrow.anchor] then return B.tokenPoint(page,arrow.anchor,v) end
    return arrow.x, arrow.y
end

function B.distance2(x1, y1, x2, y2)
    return (x1-x2)^2 + (y1-y2)^2
end

function B.validArrow(page, a)
    return type(a)=="table" and type(a.anchor) == "number" and (a.anchor == 0 or page.tokens[a.anchor] ~= nil)
        and B.inBounds(a.x,a.y) and B.inBounds(a.tx,a.ty)
end

local function handleGap(page,index,t,x,y,dx,dy,v)
    local attached=t.anchor and not (v and v.op=="M" and v.id==index)
    local base=math.max(21,B.diameter(t,attached)/2+5)
    if namedIcon(page,t) then
        -- The name can be above its icon, wide or pushed away from a map
        -- edge. Keep the arrow handle outside its actual clickable area.
        local left,top,w,h=B.aliasRect(page,index,v,x,y)
        local toward=top>y and dy or -dy
        if toward>0 then
            local side=dx<0 and x-left or left+w-x
            local exit=(side+4)/math.max(.01,math.abs(dx))
            local far=math.max(top+h-y,y-top)
            if exit*toward>=far-h-2 then return math.max(base,math.min(exit,(far+4)/toward)) end
        end
    elseif t.kind=="p" then
        -- Find the nearest edge of the player caption's hit rectangle.
        local scale=(t.textScale or 100)/100
        local _,top,_,h=B.playerCaption(t,x,y,32*scale)
        local toward=top>y and dy or -dy
        if toward>0 then return math.max(base,math.min((math.max(top+h-y,y-top)+8)/toward,
            (16*scale+5)/math.max(.01,math.abs(dx)))) end
    elseif B.isRole(t.kind) and t.textScale then
        return math.max(base,B.diameter(t)/2+11*t.textScale/100)
    end
    return base
end

-- The visible ends of an arrow need to stay outside any marker at either
-- end. Rendering and dragging use the same shortened span so the painted
-- arrowhead itself remains a handle, even if the actual tip is under a unit.
function B.arrowSpan(page,a,v)
    if v and (v.op=="G" or v.op=="S") then return B.arrowSpan(projectedArrow(page,a,v)) end
    local x,y=B.origin(page,a,v)
    local origin=page.tokens[a.anchor]
    local dx,dy=a.tx-x,a.ty-y
    local length=math.sqrt(dx*dx+dy*dy)
    if length<3 then return end
    dx,dy=dx/length,dy/length
    -- Keep the grab handle outside its owner's hit area as well as the art.
    local gap=origin and handleGap(page,a.anchor,origin,x,y,dx,dy,v) or 0
    if length<gap+4 then return end
    if length>gap+20 then
        for id,t in ipairs(page.tokens) do
            if id~=a.anchor and t.kind~="l" then
                local cx,cy=B.tokenPoint(page,id,v)
                local distance=B.distance2(a.tx,a.ty,cx,cy)
                local clearance=distance<140^2 and handleGap(page,id,t,cx,cy,-dx,-dy,v) or 0
                if distance<clearance*clearance then
                    local d=(cx-x)*dx+(cy-y)*dy
                    local lateral=(cx-x)*dy-(cy-y)*dx
                    if d>gap+9 and math.abs(lateral)<clearance then
                        length=math.min(length,math.max(gap+9,d-math.sqrt(clearance^2-lateral^2)))
                    end
                end
            end
        end
    end
    return x+gap*dx,y+gap*dy,x+length*dx,y+length*dy,dx,dy,length-gap
end

function B.hitToken(page, x, y, v)
    if v and v.op=="G" then return B.hitToken(B.groupPage(page,v),x,y) end
    if v and v.op=="S" then return B.hitToken(B.resizePage(page,v),x,y) end
    -- Match the drawing order. An attached mark overlaps its owner.
    local count=#page.tokens+(v and v.op=="N" and 1 or 0)
    for i=count,1,-1 do
        local t=tokenAt(page,i,v)
        if B.isMark(t.kind) then
            local px,py=B.tokenPoint(page,i,v)
            local attached=t.anchor and not (v and v.op=="M" and i==v.id)
            if B.distance2(x,y,px,py)<=(B.diameter(t,attached)/2+2)^2 then return i end
        end
    end
    for i=count,1,-1 do
        local t=tokenAt(page,i,v)
        if t.kind=="l" then
            local px,py=B.tokenPoint(page,i,v)
            if math.abs(x-px)<=B.labelWidth(t.text,t.textScale)/2 and
                math.abs(y-py)<=12*(t.textScale or 100)/100+1 then return i end
        end
    end
    local closest,near,caption
    for i=count,1,-1 do
        local t=tokenAt(page,i,v)
        if canHost(t) then
            local px,py=B.tokenPoint(page,i,v)
            local reach=(t.kind=="b" and 18 or t.kind=="p" and 14 or 16)*(t.iconScale or 100)/100
            local delta=B.distance2(x,y,px,py)
            if delta<=reach^2 and (not near or delta<near) then closest,near=i,delta end
            if not caption and not t.alias and (t.kind=="p" or B.isRole(t.kind)) then
                local left,top,w,h
                if t.kind=="p" then
                    left,top,w,h=B.playerCaption(t,px,py,32*(t.textScale or 100)/100)
                else
                    local above=false
                    for j,m in ipairs(page.tokens) do
                        if m.anchor==i and not (v and v.op=="M" and v.id==j) then
                            local _,my=B.tokenPoint(page,j,v)
                            above=my>py
                            break
                        end
                    end
                    left,top,w,h=B.roleCaption(t,B.roleID(page,i,v),px,py,above)
                end
                if x>=left and x<=left+w and y>=top and y<=top+h then caption=i end
            end
        end
    end
    if closest or caption then return closest or caption end
    -- A long caption must never steal a direct hit on another icon.
    for i=count,1,-1 do
        if namedIcon(page,tokenAt(page,i,v)) then
            local px,py=B.tokenPoint(page,i,v)
            if math.abs(y-py)<=66 and math.abs(y-py)>=16 then
                local left,top,w,h=B.aliasRect(page,i,v,px,py)
                if x>=left and x<=left+w and y>=top and y<=top+h then return i end
            end
        end
    end
end

function B.hitArrow(page, x, y, v)
    if v and v.op=="G" then return B.hitArrow(B.groupPage(page,v),x,y) end
    for i = #page.arrows, 1, -1 do
        local a = page.arrows[i]
        local x1, y1 = B.origin(page,a)
        local dx, dy = a.tx-x1, a.ty-y1
        local s = B.clamp(((x-x1)*dx + (y-y1)*dy) / math.max(1, dx*dx+dy*dy), 0, 1)
        if B.distance2(x,y,x1+s*dx,y1+s*dy) <= 10*10 then
            local ax,ay,tx,ty,_,_,length=B.arrowSpan(page,a)
            if ax then
                local radius=math.min(14,length*.32)
                if B.distance2(x,y,tx,ty)<=radius^2 then return i,"end" end
                if B.distance2(x,y,ax,ay)<=radius^2 then return i,"start" end
                return i,"middle"
            end
        end
    end
end

local function removeToken(page,idx)
    for i,t in ipairs(page.tokens) do
        if t.anchor==idx then
            -- Keep the mark at its visible ground position when its unit goes.
            t.x,t.y=B.tokenPoint(page,i)
            t.anchor=nil
        elseif t.anchor and t.anchor>idx then
            t.anchor=t.anchor-1
        end
    end
    table.remove(page.tokens, idx)
    for i = #page.arrows, 1, -1 do
        local a = page.arrows[i]
        if a.anchor == idx then table.remove(page.arrows,i)
        elseif a.anchor > idx then a.anchor = a.anchor - 1 end
    end
end

function B.erase(page, x, y, id)
    local idx = id or B.hitToken(page,x,y)
    if idx then removeToken(page,idx) return true end
    idx = B.hitArrow(page,x,y)
    if idx then table.remove(page.arrows,idx) return true end
    return false
end

function B.findPlayer(page, name)
    for i, t in ipairs(page.tokens) do
        if t.kind == "p" and t.name == name then return i end
    end
end

function B.findMark(page,kind)
    if not B.isMark(kind) then return end
    for i,t in ipairs(page.tokens) do
        if t.kind==kind then return i end
    end
end

local function placeMark(page,index)
    local mark=page.tokens[index]
    mark.anchor=nil
    for i=#page.tokens,1,-1 do
        local t=page.tokens[i]
        if canHost(t) then
            local x,y=B.tokenPoint(page,i)
            if B.distance2(mark.x,mark.y,x,y)<=(18*(t.iconScale or 100)/100)^2 then
                mark.anchor=i
                mark.x,mark.y=B.tokenPoint(page,index)
                -- A unit can carry only one marker, just as in the guide.
                for j,other in ipairs(page.tokens) do
                    if j~=index and other.anchor==i then removeToken(page,j) break end
                end
                return
            end
        end
    end
end

local function existing(page,v)
    if v.kind=="p" then return B.findPlayer(page,v.name) end
    return B.findMark(page,v.kind)
end

local function validSet(ids,limit)
    if type(ids)~="table" then return false end
    for i,selected in pairs(ids) do
        if selected~=true or type(i)~="number" or i<1 or i>limit or i%1~=0 then return false end
    end
    return true
end

-- One delta describes the whole drag, even when selected markers start at
-- different sizes. Project from the original page, never the last sample.
function B.validResize(v,limit)
    return type(v)=="table" and v.op=="S" and (v.part=="icon" or v.part=="text" or v.part=="both")
        and type(v.delta)=="number" and v.delta%B.SCALE_STEP==0 and v.delta~=0
        and math.abs(v.delta)<=B.MAX_SCALE-B.MIN_SCALE and validSet(v.tokens,limit or B.MAX_TOKENS)
        and next(v.tokens)~=nil
end

local function resize(page,v,commit)
    if not B.validResize(v,#page.tokens) then return false end
    local changed=false
    local function adjust(t,field)
        local before=t[field] or 100
        local n=B.clamp(before+v.delta,B.MIN_SCALE,B.MAX_SCALE)
        if n~=before then
            changed=true
            if commit then t[field]=n~=100 and n or nil end
        end
    end
    for i in pairs(v.tokens) do
        local t=page.tokens[i]
        if v.part~="text" and t.kind~="l" then adjust(t,"iconScale") end
        if v.part~="icon" and B.hasText(t,page.boss) then adjust(t,"textScale") end
    end
    return changed
end

function B.resizePage(page,v)
    local result=B.copy(page)
    resize(result,v,true)
    return result
end

-- Round to even board coordinates so one sample always fits in three
-- printable characters, including both edges of the 720 by 400 field.
function B.validStroke(points)
    if type(points)~="table" or #points<2 or #points>2*B.MAX_POINTS or #points%2~=0 then return false end
    for i=1,#points do
        local n=points[i]
        if type(n)~="number" or n%2~=0 or n<0 or n>(i%2==1 and B.W or B.H) then return false end
    end
    return true
end

-- The sender can validate the mask and displacement without access to the
-- current page. The receiver also checks every reference and the common bounds.
function B.validGroup(v)
    return type(v)=="table" and v.op=="G" and
        type(v.dx)=="number" and v.dx%1==0 and math.abs(v.dx)<=B.W and
        type(v.dy)=="number" and v.dy%1==0 and math.abs(v.dy)<=B.H and
        validSet(v.tokens,B.MAX_TOKENS) and validSet(v.arrows,B.MAX_ARROWS) and
        (next(v.tokens)~=nil or next(v.arrows)~=nil)
end

-- Clamp the displacement once for the whole selection. A linked raid mark
-- travels with its owner and can still switch sides at a crowded map edge.
function B.groupPreview(page,tokens,arrows,dx,dy)
    if not validSet(tokens,#page.tokens) or not validSet(arrows,#page.arrows)
        or not (next(tokens) or next(arrows)) or type(dx)~="number" or type(dy)~="number"
        or not (math.abs(dx)<math.huge and math.abs(dy)<math.huge) then return end
    local selected=B.copy(tokens)
    for i,t in ipairs(page.tokens) do
        if t.anchor and (selected[i] or selected[t.anchor]) then
            selected[i],selected[t.anchor]=true,true
        end
    end
    local left,right,top,bottom=-B.W,B.W,-B.H,B.H
    local function limit(x,y,pad,upper,lower)
        left,right=math.max(left,pad-x),math.min(right,B.W-pad-x)
        top,bottom=math.max(top,upper-y),math.min(bottom,B.H-lower-y)
    end
    for i in pairs(selected) do
        local t=page.tokens[i]
        if not t.anchor then
            local x,y=B.tokenPoint(page,i)
            local pad,upper=margins(t)
            limit(x,y,pad,upper,34)
        end
    end
    for i in pairs(arrows) do
        local a=page.arrows[i]
        limit(a.tx,a.ty,3,3,3)
        if not selected[a.anchor] then
            local x,y=B.origin(page,a)
            limit(x,y,3,3,3)
        end
    end
    return {op="G",tokens=selected,arrows=B.copy(arrows),
        dx=B.clamp(math.floor(dx+.5),left,right),dy=B.clamp(math.floor(dy+.5),top,bottom)}
end

local function checkedGroup(page,v)
    if not B.validGroup(v) then return end
    local g=B.groupPreview(page,v.tokens,v.arrows,v.dx,v.dy)
    if g and g.dx==v.dx and g.dy==v.dy then return g end
end

local function translate(page,g)
    if g.dx==0 and g.dy==0 then return false end
    -- Arrow-only drags detach at the actual tail. An unselected arrow keeps
    -- pointing to the same location when its owner moves.
    for i in pairs(g.arrows) do
        local a=page.arrows[i]
        if not g.tokens[a.anchor] then
            local x,y=B.origin(page,a)
            a.x,a.y,a.anchor=x+g.dx,y+g.dy,0
        end
        a.tx,a.ty=a.tx+g.dx,a.ty+g.dy
    end
    for i in pairs(g.tokens) do
        local t=page.tokens[i]
        if not t.anchor then
            local x,y=B.tokenPoint(page,i)
            t.x,t.y=x+g.dx,y+g.dy
        end
    end
    for i in pairs(g.tokens) do
        local t=page.tokens[i]
        if t.anchor then t.x,t.y=B.tokenPoint(page,i) end
    end
    for i in pairs(g.arrows) do
        local a=page.arrows[i]
        if a.anchor>0 then a.x,a.y=B.origin(page,a) end
    end
    return true
end

-- Rendering and hover tests project a temporary page. Saving the gesture
-- uses the same translation, after validating it against the current plan.
function B.groupPage(page,v)
    if not v or v.op~="G" then return page end
    local g=B.groupPreview(page,v.tokens,v.arrows,v.dx,v.dy)
    if not g or g.dx==0 and g.dy==0 then return page end
    local moved=B.copy(page)
    translate(moved,g)
    return moved
end

-- A preview is deliberately separate from the saved page. Losing focus, a
-- cancelled gesture or an interrupted transfer must never commit a partial edit.
function B.validPreview(page, preview)
    if type(preview) ~= "table" then return false end
    if preview.op=="D" then
        return (not page.danger or #page.danger<B.MAX_STROKES) and B.validStroke(preview.stroke)
    elseif preview.op=="S" then
        return resize(page,preview,false)
    elseif preview.op=="G" then
        return checkedGroup(page,preview)~=nil
    elseif preview.op == "M" then
        return page.tokens[preview.id] ~= nil and B.inBounds(preview.x,preview.y,true)
    elseif preview.op == "A" then
        if preview.id~=nil then
            if not page.arrows[preview.id] then return false end
        elseif #page.arrows>=B.MAX_ARROWS then return false end
        return B.validArrow(page,preview)
    elseif preview.op == "N" then
        return not preview.anchor and preview.alias==nil and not preview.iconScale and not preview.textScale
            and B.validToken(preview,page.boss) and
            (#page.tokens < B.MAX_TOKENS or existing(page,preview)~=nil)
    end
    return false
end

function B.finish(page, v)
    if type(v)=="table" and v.op=="S" then return resize(page,v,true) end
    if type(v)=="table" and v.op=="G" then
        local g=checkedGroup(page,v)
        if not g then return false end
        return translate(page,g)
    end
    if not B.validPreview(page, v) then return false end
    if v.op=="D" then
        page.danger=page.danger or {}
        page.danger[#page.danger+1]=B.copy(v.stroke)
        return true
    end
    if v.op == "A" then
        local ax, ay = B.origin(page,v)
        if B.distance2(ax,ay,v.tx,v.ty) < (v.anchor > 0 and 30 or 12)^2 or not B.arrowSpan(page,v) then
            return false
        end
        page.arrows[v.id or #page.arrows+1] = { anchor=v.anchor, x=ax, y=ay, tx=v.tx, ty=v.ty }
        return true
    end
    local index=v.op=="M" and v.id or existing(page,v)
    local t=index and page.tokens[index]
    if t then
        local x,y=B.tokenPoint(page,index)
        if x==v.x and y==v.y then return false end
        t.x,t.y=v.x,v.y
    else
        index=#page.tokens+1
        t={kind=v.kind,x=v.x,y=v.y,name=v.name,class=v.class,text=v.text,spell=v.spell}
        if B.isRole(t.kind) then t.num=B.nextRole(page,t.kind) end
        if t.kind=="b" then t.enemy=v.enemy or B.nextEnemy(page) end
        page.tokens[index]=t
    end
    if B.isMark(t.kind) then
        placeMark(page,index)
    elseif t.kind=="l" then
        t.x,t.y=B.tokenPoint(page,index)
    end
    return true
end
