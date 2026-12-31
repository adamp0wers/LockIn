local _, EC = ...
local B, W = EC.Board, {}
EC.Wire = W

-- Keep each string printable and below the chat API's message limit, including
-- protocol fields. The prefix identifies this wire version.
W.PREFIX = "EncounterCoord5"
W.CHUNK, W.LIMIT, W.MAX_PARTS = 200, 12000, 60
W.MAX_PHASES, W.MAX_PHASE_ID = 8, 2147483647
W.PACKET = 255-#W.PREFIX-1
local symbols = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"
local chars, numbers = {}, {}
for i=0,63 do
    chars[i] = symbols:sub(i+1,i+1)
    numbers[chars[i]] = i
end

-- A multi-enemy map uses the existing one-byte marker type for the portrait
-- slot. Custom boards, single bosses and older snapshots keep their plain b.
local enemyKind={"i","j","k","n"}
local enemySlot={}
for id,kind in ipairs(enemyKind) do enemySlot[kind]=id end

-- Earlier readers validate every dictionary label but only display referenced
-- entries. Keep captions in a separate trailing section of that dictionary.
local aliasPrefix="[ECN]"
local scalePrefix,paintPrefix="[ECS]","[ECD]"

local function pair(n)
    return chars[math.floor(n/64)] .. chars[n%64]
end

local function value(s,i)
    local hi,lo = numbers[s:sub(i,i)], numbers[s:sub(i+1,i+1)]
    if hi and lo then return hi*64 + lo end
end

local function point(x,y)
    return pair(x) .. pair(y)
end

local function readPoint(s,i)
    return value(s,i), value(s,i+2)
end

-- An ordinary single click uses the original Pg payload. A burst fits
-- up to 36 points beneath the longest session header. Each fifth symbol
-- is the age in 25 ms increments so queued rings still fade in order.
W.PING_BATCH,W.PING_TTL=36,1.5
function W.packPings(points,now)
    local n=math.min(#points,W.PING_BATCH)
    if n==1 and now-points[1].at<.1 then
        return points[1].x..":"..points[1].y,1
    end
    local out={"~"}
    for i=1,n do
        local p=points[i]
        local age=B.clamp(math.floor((now-p.at)*40+.5),0,W.PING_TTL*40)
        out[i+1]=point(p.x,p.y)..chars[age]
    end
    return table.concat(out),n
end

function W.readPings(data)
    if type(data)~="string" then return end
    if data:sub(1,1)~="~" then
        local x,y=data:match("^(%d%d?%d?):(%d%d?%d?)$")
        if x and tonumber(x)<=B.W and tonumber(y)<=B.H then return {{x=tonumber(x),y=tonumber(y)}} end
        return
    end
    if #data<6 or #data>1+5*W.PING_BATCH or (#data-1)%5~=0 then return end
    local points,last={},W.PING_TTL*40
    for i=2,#data,5 do
        local x,y=readPoint(data,i)
        local age=numbers[data:sub(i+4,i+4)]
        if not x or not y or not age or x>B.W or y>B.H or age>last then return end
        points[#points+1]={x=x,y=y,age=age/40}
        last=age
    end
    return points
end

local function strokeData(points)
    local records={}
    for i=1,#points,2 do
        local n=points[i]/2*(B.H/2+1)+points[i+1]/2
        records[#records+1]=chars[math.floor(n/4096)]..pair(n%4096)
    end
    return table.concat(records)
end

local function readStroke(data,points)
    if #data<3 or #data%3~=0 or #points+#data/3*2>B.MAX_POINTS*2 then return end
    for i=1,#data,3 do
        local hi,lo=numbers[data:sub(i,i)],value(data,i+1)
        if not hi or not lo then return end
        local n=hi*4096+lo
        if n>=(B.W/2+1)*(B.H/2+1) then return end
        points[#points+1]=math.floor(n/(B.H/2+1))*2
        points[#points+1]=n%(B.H/2+1)*2
    end
    return points
end

-- Pack literal text bytes into the same 64 printable symbols as coordinates.
-- The longest allowed UTF-8 label or name fits in one preview packet. Text
-- punctuation can never be confused with part, patch or movement separators.
local function packText(text)
    if type(text)~="string" then return end
    local out,acc,bits={},0,0
    for i=1,#text do
        acc,bits=acc*256+text:byte(i),bits+8
        while bits>=6 do
            bits=bits-6
            local n=2^bits
            out[#out+1]=chars[math.floor(acc/n)]
            acc=acc%n
        end
    end
    if bits>0 then out[#out+1]=chars[acc*2^(6-bits)] end
    return table.concat(out)
end

local function unpackText(s,maxBytes)
    if type(s)~="string" or type(maxBytes)~="number" or maxBytes<0 or maxBytes%1~=0
        or #s>math.ceil(maxBytes*8/6) then return end
    local out,acc,bits={},0,0
    for i=1,#s do
        local v=numbers[s:sub(i,i)]
        if not v then return end
        acc,bits=acc*64+v,bits+6
        if bits>=8 then
            bits=bits-8
            local n=2^bits
            out[#out+1]=string.char(math.floor(acc/n))
            acc=acc%n
        end
    end
    if bits>=6 or acc~=0 then return end
    return table.concat(out)
end

-- These operate on bytes. Each caller validates the decoded text for its use.
W.packText,W.unpackText=packText,unpackText

local function unpackLabel(s)
    local text=unpackText(s,B.MAX_LABEL*4)
    if B.validLabel(text) then return text end
end

local function escapeByte(c) return string.format("~%02x",c:byte()) end
local function player(t,compact)
    local name=t.name
    if name:find("[\128-\255]") then
        local packed="="..packText(name)
        if compact then
            local escaped=name:gsub("[\128-\255]",escapeByte)
            if #escaped<#packed then packed=escaped end
        end
        name=packed
    end
    return chars[t.class]..name
end

local function unescapeByte(s) return string.char(tonumber(s,16)) end
local function readPlayer(s)
    if #s>1+B.MAX_NAME_BYTES*3 then return end
    local class=numbers[s:sub(1,1)]
    local name=s:sub(2)
    if name:sub(1,1)=="=" then
        name=unpackText(name:sub(2),B.MAX_NAME_BYTES)
    else
        -- Earlier drafts stored each non-ASCII byte as a hex escape.
        name=name:gsub("~(%x%x)",unescapeByte)
    end
    if class and (class==0 or B.classes[class]) and B.validName(name) then
        return name,class
    end
end

local function arrow(a)
    return chars[a.anchor] .. point(a.x,a.y) .. point(a.tx,a.ty)
end

local function readArrow(s,i)
    local x,y = readPoint(s,i+1)
    local tx,ty = readPoint(s,i+5)
    return { anchor=numbers[s:sub(i,i)], x=x, y=y, tx=tx, ty=ty }
end

function W.validPhaseID(id)
    return type(id)=="number" and id>=1 and id<=W.MAX_PHASE_ID and id%1==0
end

local function validHeader(boss,small,active,count)
    if type(active)~="number" or active%1~=0 or active<1 or active>(count or B.PHASES) then return false end
    if small~=nil and type(small)~="boolean" then return false end
    if boss==0 then return not small and not count end
    local room=EC.Hyjal.roomPlans[boss]
    if not room or (small and not room.small) then return false end
    return count~=nil or (small and room.small or room.views)[active]~=nil
end

local function array(t,count)
    if type(t)~="table" or #t~=count then return false end
    for i in pairs(t) do
        if type(i)~="number" or i<1 or i>count or i%1~=0 then return false end
    end
    return true
end

-- Non-referenced, valid dictionary labels keep the ordinary token stream
-- readable on 1.0 clients. Their alias reader expects [ECN] entries last.
local function writeDetails(out,page,pageID)
    local scales={}
    for i,t in ipairs(page.tokens) do
        local icon,text=t.iconScale or 100,t.textScale or 100
        if icon~=100 or text~=100 then
            scales[#scales+1]=chars[i]..chars[icon/B.SCALE_STEP]..chars[text/B.SCALE_STEP]
        end
    end
    local function emit(prefix,data)
        for at=1,#data,24 do
            local tag=prefix..chars[pageID]..(at==1 and "+" or "-")
            out[#out+1]="~"..packText(tag..data:sub(at,at+23))
        end
    end
    emit(scalePrefix,table.concat(scales))
    if page.danger~=nil then
        local strokes=page.danger
        if type(strokes)~="table" or #strokes==0 or #strokes>B.MAX_STROKES or not array(strokes,#strokes) then return false end
        for _,points in ipairs(strokes) do
            if not B.validStroke(points) or not array(points,#points) then return false end
            emit(paintPrefix,strokeData(points))
        end
    end
    return true
end

local function acceptPhase(seen,id,name)
    if not W.validPhaseID(id) or not B.validAlias(name) then return false end
    local key=name:lower()
    if seen[id] or seen[key] then return false end
    seen[id],seen[key]=true,true
    return true
end

-- Named maps extend the three-byte header with one comma-separated
-- ID~packedName record per phase. Stable IDs let layouts survive renaming
-- and reordering. A-P replace the variant digit
-- only when default names and IDs would push a full draft over the limit.
local defaultBase=36
local function makeHeader(plan,boss)
    local names,ids=plan.phaseNames,plan.phaseIds
    local count
    if names~=nil then
        if type(names)~="table" then return end
        count=#names
        if count<1 or count>W.MAX_PHASES or not array(names,count)
            or (ids~=nil and not array(ids,count)) then return end
    elseif ids~=nil then return end
    if not validHeader(boss,plan.small,plan.active,count) then return end
    local base=chars[plan.active]..chars[boss]
    local variant=plan.small and 1 or 0
    local header=base..chars[variant]
    if not count then return header end
    local parts,seen,defaults={header},{},true
    for i=1,count do
        local id=i
        if ids then id=ids[i] end
        if not acceptPhase(seen,id,names[i]) then return end
        if id~=i or names[i]~="Phase "..i then defaults=false end
        parts[i+1]=string.format("%d",id).."~"..packText(names[i])
    end
    local short=defaults and base..chars[defaultBase+(count-1)*2+variant]
    return table.concat(parts,","),count,short
end

local function readHeader(header,plan)
    local active=numbers[header:sub(1,1)]
    plan.active=active
    if #header==1 then return validHeader(0,false,active) end
    local boss=numbers[header:sub(2,2)]
    local variant=numbers[header:sub(3,3)]
    if not boss or not variant then return false end
    if variant>=defaultBase and variant<defaultBase+2*W.MAX_PHASES then
        if #header~=3 then return false end
        plan.phaseNames,plan.phaseIds={},{}
        for i=1,1+math.floor((variant-defaultBase)/2) do
            plan.phaseNames[i],plan.phaseIds[i]="Phase "..i,i
        end
        variant=variant%2
    elseif variant>1 then return false
    elseif #header>3 then
        if header:sub(4,4)~="," or #header>3+W.MAX_PHASES*(12+math.ceil(B.MAX_ALIAS*32/6)) then
            return false
        end
        local seen={}
        plan.phaseNames,plan.phaseIds={},{}
        for item in (header:sub(5)..","):gmatch("([^,]*),") do
            local i=#plan.phaseNames+1
            local raw,packed=item:match("^([1-9]%d*)~([%w_%-]+)$")
            if i>W.MAX_PHASES or not raw or #raw>10 then return false end
            local id=tonumber(raw)
            local name=unpackText(packed,B.MAX_ALIAS*4)
            if not acceptPhase(seen,id,name) then return false end
            plan.phaseNames[i],plan.phaseIds[i]=name,id
        end
    end
    plan.small=variant==1
    if boss>0 then plan.boss=boss end
    return validHeader(boss,plan.small,active,plan.phaseNames and #plan.phaseNames)
end

-- The header names a local map. Terrain, briefing text, baselines and private
-- notes never go over chat. Each phase references one shared text dictionary.
local function encode(plan,compact)
    if type(plan)~="table" or type(plan.pages)~="table" then return end
    local header,count,short=makeHeader(plan,plan.boss or 0)
    if not header then return end
    local slots=math.max(B.PHASES,count or 0)
    if count and not array(plan.pages,slots) then return end
    local parts, index, names = { header }, {}, {}
    local aliases,details=nil,{}
    local multi=(B.enemyCount(plan.boss) or 0)>1
    for i = 1,slots do
        local page = plan.pages[i]
        if type(page)~="table" or not B.rooms[page.room] or type(page.tokens)~="table"
            or type(page.arrows)~="table" or #page.tokens>B.MAX_TOKENS or #page.arrows>B.MAX_ARROWS then return end
        if count and i>count and (page.room~=1 or #page.tokens>0 or #page.arrows>0 or page.danger) then return end
        -- A copy or baseline inherits its destination's phase identity.
        page.boss,page.phase=plan.boss,plan.boss and i
        page.custom=count and true or nil
        if not B.prepareTokens(page,plan.boss) then return end
        if not writeDetails(details,page,i) then return end
        local records = { chars[page.room] }
        for id,t in ipairs(page.tokens) do
            local kind=multi and enemyKind[t.enemy] or t.kind
            local v = kind .. point(t.x,t.y)
            if t.kind == "p" or t.kind=="l" then
                local key=t.kind=="p" and player(t,compact) or "~"..packText(t.text)
                if not index[key] then
                    names[#names+1] = key
                    index[key] = #names
                end
                v = v .. pair(index[key])
            elseif t.kind=="s" then
                if not chars[t.spell] then return end
                v=v..chars[t.spell]
            elseif B.isRole(t.kind) then
                v=v..chars[t.num]
            elseif B.isMark(t.kind) then
                v=v..chars[t.anchor or 0]
            end
            if t.alias~=nil then
                aliases=aliases or {}
                aliases[#aliases+1]="~"..packText(aliasPrefix..chars[i]..chars[id]..t.alias)
            end
            records[#records+1] = v
        end
        records[#records+1] = "."
        for _,a in ipairs(page.arrows) do
            if not B.validArrow(page,a) then return end
            records[#records+1] = arrow(a)
        end
        parts[i+1] = table.concat(records)
    end
    if #names+#details>slots*B.MAX_TOKENS then return end
    for _,key in ipairs(details) do names[#names+1]=key end
    if aliases then
        if #names+#aliases>slots*B.MAX_TOKENS then return end
        -- A real label can contain exactly the same text. Never deduplicate
        -- its referenced entry against a caption record.
        for _,key in ipairs(aliases) do names[#names+1]=key end
    end
    parts[slots+2] = table.concat(names,",")
    local body = table.concat(parts,";")
    if #body <= W.LIMIT then return body end
    if short and #body-#header+#short<=W.LIMIT then return short..body:sub(#header+1) end
    -- Long names with very few accents can be shorter in the old escaped
    -- form. Preserve such full drafts without ever sending retired roles.
    if not compact and #names>0 then return encode(plan,true) end
end

function W.encode(plan)
    return encode(plan,false)
end

local function readAliases(plan,names)
    local started=false
    local n=#aliasPrefix
    for _,entry in ipairs(names) do
        local text=entry.text
        if not entry.used and text and text:sub(1,n)==aliasPrefix then
            started=true
            local page=plan.pages[numbers[text:sub(n+1,n+1)]]
            local t=page and page.tokens[numbers[text:sub(n+2,n+2)]]
            local alias=text:sub(n+3)
            if not t or t.kind=="l" or t.alias~=nil or not B.validAlias(alias) then return false end
            t.alias=alias
        elseif started then
            return false
        end
    end
    return true
end

local function readDetails(plan,names)
    local previous,previousSize
    for _,entry in ipairs(names) do
        local raw=not entry.used and entry.text
        local prefix=raw and raw:sub(1,5)
        if prefix==scalePrefix or prefix==paintPrefix then
            local pageID=numbers[raw:sub(6,6)]
            local page=plan.pages[pageID]
            local flag,data=raw:sub(7,7),raw:sub(8)
            if not page or (plan.phaseNames and not plan.phaseNames[pageID]) or #data<3 or #data>24 or #data%3~=0
                or (flag~="+" and (flag~="-" or previous~=raw:sub(1,6) or previousSize~=24)) then return false end
            if prefix==scalePrefix then
                for i=1,#data,3 do
                    local t=page.tokens[numbers[data:sub(i,i)]]
                    local a,b=numbers[data:sub(i+1,i+1)],numbers[data:sub(i+2,i+2)]
                    if not t or t.iconScale or t.textScale or not a or not b then return false end
                    a,b=a*B.SCALE_STEP,b*B.SCALE_STEP
                    if a==100 and b==100 then return false end
                    t.iconScale,t.textScale=a~=100 and a or nil,b~=100 and b or nil
                    if not B.validSizes(t,plan.boss) then return false end
                end
            else
                page.danger=page.danger or {}
                local strokes=page.danger
                if flag=="+" then
                    if #strokes>=B.MAX_STROKES then return false end
                    strokes[#strokes+1]={}
                end
                if not strokes[#strokes] or not readStroke(data,strokes[#strokes]) then return false end
            end
            previous,previousSize=raw:sub(1,6),#data
        else previous=nil end
    end
    return true
end

local function decode(s,live)
    if type(s) ~= "string" or #s > W.LIMIT or s:find("[^ -~]") then return end
    local fields = {}
    for field in (s..";"):gmatch("([^;]*);") do
        fields[#fields+1] = field
        if #fields > W.MAX_PHASES+2 then return end
    end
    -- The first release saved a single phase digit and no role/mark metadata.
    -- Decode those saved plans before turning on the new session prefix.
    local header=fields[1]
    local old=#header==1
    local plan = { pages={}, small=false }
    if not readHeader(header,plan) then return end
    local count=plan.phaseNames and #plan.phaseNames
    local slots=math.max(B.PHASES,count or 0)
    if #fields~=slots+2 then return end
    local names, last = {}, fields[#fields]
    if #last > 0 then
        for entry in (last..","):gmatch("([^,]*),") do
            if #names >= slots*B.MAX_TOKENS then return end
            if not old and entry:sub(1,1)=="~" then
                local text=unpackLabel(entry:sub(2))
                if not text then return end
                names[#names+1]={kind="l",text=text}
            else
                local name,class = readPlayer(entry)
                if not name then return end
                names[#names+1] = {kind="p",name=name,class=class}
            end
        end
    end
    local multi=(B.enemyCount(plan.boss) or 0)>1
    local compact
    for i = 1,slots do
        if count and i>count and fields[i+1]~="1." then return end
        local room,markers,arrows = fields[i+1]:match("^([1-3])([%w_%-]*)%.([%w_%-]*)$")
        if not room or #arrows%9 ~= 0 or #arrows > B.MAX_ARROWS*9 then return end
        local page = B.empty(tonumber(room),plan.boss,plan.boss and i)
        page.custom=count and true or nil
        plan.pages[i] = page
        local originalRoles
        local pos = 1
        while pos <= #markers do
            if #page.tokens >= B.MAX_TOKENS then return end
            local x,y = readPoint(markers,pos+1)
            local t = { kind=markers:sub(pos,pos), x=x, y=y }
            if t.kind=="m" or t.kind=="r" then
                if live then return end
                if old then
                    -- A full v1 board may have no space for numbered roles.
                    -- Replace only the type byte in its compact fallback.
                    local field=fields[i+1]
                    fields[i+1]=field:sub(1,pos).."d"..field:sub(pos+2)
                    compact=true
                else
                    originalRoles=originalRoles or {}
                    originalRoles[t]=t.kind
                end
                t.kind="d"
            end
            pos = pos+5
            if enemySlot[t.kind] then
                if not multi then return end
                t.enemy,t.kind=enemySlot[t.kind],"b"
            elseif t.kind=="p" or t.kind=="l" then
                local entry = names[value(markers,pos)]
                if not entry or entry.kind~=t.kind then return end
                entry.used=true
                t.name, t.class, t.text = entry.name, entry.class, entry.text
                pos = pos+2
            elseif t.kind=="s" then
                t.spell=numbers[markers:sub(pos,pos)]
                pos=pos+1
            elseif not old and (B.isRole(t.kind) or B.isMark(t.kind)) then
                local n=numbers[markers:sub(pos,pos)]
                if not n then return end
                if B.isRole(t.kind) then t.num=n
                elseif n>0 then t.anchor=n end
                pos=pos+1
            end
            page.tokens[#page.tokens+1] = t
        end
        for j=1,#arrows,9 do
            local a = readArrow(arrows,j)
            if not B.validArrow(page,a) then return end
            page.arrows[#page.arrows+1] = a
        end
        if not B.prepareTokens(page,nil,originalRoles) then return end
    end
    if not readAliases(plan,names) or not readDetails(plan,names) then return end
    return plan,compact and table.concat(fields,";")
end

-- Saved drafts and baselines can predate the DPS role. A sender on the
-- current live channel must use current role kinds, including in snapshots.
function W.decode(s)
    return decode(s,false)
end

function W.decodeLive(s)
    return decode(s,true)
end

-- A marquee moves at most 56 icons and 40 arrows. Store their selection
-- bits consecutively in sixteen printable characters, six bits per character.
local function groupMask(v)
    local out,mask={},0
    for i=1,B.MAX_TOKENS+B.MAX_ARROWS do
        if v.tokens[i] or v.arrows[i-B.MAX_TOKENS] then mask=mask+2^((i-1)%6) end
        if i%6==0 then out[#out+1]=chars[mask] mask=0 end
    end
    return table.concat(out)
end

local function readGroup(s,v)
    if #s~=5+(B.MAX_TOKENS+B.MAX_ARROWS)/6 then return false end
    local dx,dy=readPoint(s,2)
    if not dx or not dy then return false end
    v.dx,v.dy,v.tokens,v.arrows=dx-B.W,dy-B.H,{},{}
    for at=6,#s do
        local mask=numbers[s:sub(at,at)]
        if not mask then return false end
        for bit=1,6 do
            if mask%2==1 then
                local i=(at-6)*6+bit
                if i<=B.MAX_TOKENS then v.tokens[i]=true else v.arrows[i-B.MAX_TOKENS]=true end
            end
            mask=math.floor(mask/2)
        end
    end
    return true
end

-- While the mouse is down, only the unfinished edit crosses the wire.
local parts={icon="i",text="t",both="b",i="icon",t="text",b="both"}
function W.preview(v,boss)
    if v.op=="D" and B.validStroke(v.stroke) then return "D"..strokeData(v.stroke) end
    if v.op=="S" and B.validResize(v) then
        local ids={}
        for i=1,B.MAX_TOKENS do if v.tokens[i] then ids[#ids+1]=chars[i] end end
        return "S"..parts[v.part]..chars[16+v.delta/B.SCALE_STEP]..table.concat(ids)
    end
    if v.op=="G" and B.validGroup(v) then return "G"..point(v.dx+B.W,v.dy+B.H)..groupMask(v) end
    if v.op == "M" then return "M" .. chars[v.id] .. point(v.x,v.y) end
    if v.op == "A" then return "A" .. arrow(v) .. (v.id and chars[v.id] or "") end
    if v.op == "N" then
        if v.kind=="s" then
            -- Live strokes typically have no page argument at the sender.
            -- Reject unknown rows here, then require the exact encounter in
            -- readPreview and again when committing the saved placement.
            if v.alias~=nil or not chars[v.spell] then return end
            if not boss then
                for i in ipairs(EC.Hyjal.encounters) do
                    if B.spell(i,v.spell) then boss=i break end
                end
            end
        end
        if v.iconScale or v.textScale or not B.validToken(v,boss) then return end
        return "N" .. (enemyKind[v.enemy] or v.kind) .. point(v.x,v.y) ..
            (v.kind=="p" and player(v) or v.kind=="l" and packText(v.text) or
             v.kind=="s" and chars[v.spell] or "")
    end
end

function W.readPreview(s, page)
    if type(s)~="string" or #s>W.CHUNK then return end
    local v = { op=s:sub(1,1) }
    if v.op=="D" then
        v.stroke=readStroke(s:sub(2),{})
    elseif v.op=="S" and #s>=4 and #s<=B.MAX_TOKENS+3 then
        local diff=numbers[s:sub(3,3)]
        if not diff then return end
        v.part,v.delta,v.tokens=parts[s:sub(2,2)],(diff-16)*B.SCALE_STEP,{}
        for i=4,#s do
            local id=numbers[s:sub(i,i)]
            if not id or v.tokens[id] then return end
            v.tokens[id]=true
        end
    elseif v.op=="G" then
        if not readGroup(s,v) then return end
    elseif v.op == "M" and #s == 6 then
        v.id = numbers[s:sub(2,2)]
        v.x, v.y = readPoint(s,3)
    elseif v.op == "A" and (#s==10 or #s==11) then
        v = readArrow(s,2)
        v.op = "A"
        if #s==11 then
            v.id=numbers[s:sub(11)]
            if not v.id then return end
        end
    elseif v.op == "N" and #s >= 6 then
        v.kind = s:sub(2,2)
        if enemySlot[v.kind] then v.enemy,v.kind=enemySlot[v.kind],"b" end
        v.x, v.y = readPoint(s,3)
        if v.kind == "p" then v.name, v.class = readPlayer(s:sub(7))
        elseif v.kind=="l" then v.text=unpackLabel(s:sub(7))
        elseif v.kind=="s" and #s==7 then v.spell=numbers[s:sub(7)]
        elseif #s ~= 6 then return end
    else return end
    if B.validPreview(page,v) then return v end
end

-- A large plan usually changes by a few coordinates. A patch is only valid
-- against the exact previously published revision and is parsed as data.
local function splice(old,new)
    local a,b = 0,0
    local limit = math.min(#old,#new)
    while a < limit and old:byte(a+1) == new:byte(a+1) do a = a+1 end
    while b < limit-a and old:byte(#old-b) == new:byte(#new-b) do b = b+1 end
    return a .. "," .. b .. "," .. new:sub(a+1,#new-b)
end

local function replace(old,delta)
    local left,right,middle = delta:match("^(%d+),(%d+),(.*)$")
    if not left or #left > 5 or #right > 5 then return end
    left, right = tonumber(left), tonumber(right)
    if left+right > #old or left+right+#middle > W.LIMIT then return end
    return old:sub(1,left) .. middle .. old:sub(#old-right+1)
end

-- Named maps reserve a patch field for every name, marker list and arrow
-- list. Empty fields add no bytes to the board. Adding phase five therefore
-- leaves the earlier field numbers and the roster dictionary in place.
local function fields(body)
    local pieces={}
    local named=body:sub(4,4)=="," or body:sub(3,3):match("[A-P]")
    if named then
        local header,rest=body:match("^([^;]*);(.*)$")
        if header then
            pieces[1]=header:sub(1,3)
            for entry in header:gmatch(",[^,]*") do pieces[#pieces+1]=entry end
            while #pieces<W.MAX_PHASES+1 do pieces[#pieces+1]="" end
            pieces[#pieces+1]=";"
            body=rest
        end
    end
    for part in (body..";"):gmatch("[^.;]*[.;]") do pieces[#pieces+1]=part end
    local dictionary=table.remove(pieces):sub(1,-2)
    if named then
        while #pieces<2+3*W.MAX_PHASES do pieces[#pieces+1]="" end
    end
    pieces[#pieces+1]=dictionary
    return pieces
end

function W.patch(old,new)
    local simple=splice(old,new)
    if #simple<60 then return simple end
    local a,b=fields(old),fields(new)
    if #a~=#b then return simple end
    local pieces={}
    for i=1,#a do
        if a[i]~=b[i] then pieces[#pieces+1]="@"..i..","..splice(a[i],b[i]) end
    end
    local split=table.concat(pieces)
    return #split<=W.LIMIT and #split<#simple and split or simple
end

function W.apply(old,delta)
    if delta:sub(1,1)~="@" then return replace(old,delta) end
    if #delta>W.LIMIT or delta:sub(-1)=="@" or delta:find("@@",1,true) then return end
    local sections,prev=fields(old),0
    for piece in delta:gmatch("@([^@]+)") do
        local idx,edit=piece:match("^(%d%d?),(.+)$")
        idx=tonumber(idx)
        if not idx or idx<=prev or not sections[idx] then return end
        local result=replace(sections[idx],edit)
        if not result then return end
        sections[idx],prev=result,idx
    end
    local body=table.concat(sections)
    if #body<=W.LIMIT then return body end
end
