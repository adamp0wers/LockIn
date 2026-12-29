local _, EC = ...
local B, R = EC.Board, {}
EC.Roster = R

function R.readable(v)
    return not (issecretvalue and issecretvalue(v))
end

local function nameOf(unit)
    local first,last = UnitName(unit)
    if not R.readable(first) or not R.readable(last) then return end
    if not first or first == "" or first == UNKNOWNOBJECT then return end
    -- On Forever, UnitName returns first name and surname. Some client
    -- contexts already combine them. Keep both parts for authorization.
    local name = first
    if last and last ~= "" and not first:find(" ",1,true) then name = first .. " " .. last end
    if B.validName(name) then return name end
end

local function isLeader(unit, category)
    local value = UnitIsGroupLeader(unit,category)
    return R.readable(value) and value == true
end

local function assistant(unit,index)
    if UnitIsGroupAssistant then
        local rank=UnitIsGroupAssistant(unit)
        return R.readable(rank) and rank==true
    end
    if GetRaidRosterInfo then
        local _,rank=GetRaidRosterInfo(index)
        return R.readable(rank) and rank==1
    end
    return false
end

function R.route()
    local category = IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and LE_PARTY_CATEGORY_INSTANCE or LE_PARTY_CATEGORY_HOME
    local raid = IsInRaid(category)
    if category == LE_PARTY_CATEGORY_INSTANCE then return "INSTANCE_CHAT", category, raid end
    if raid then return "RAID", category, true end
    if IsInGroup(category) then return "PARTY", category, false end
    return nil, category, false
end

function R.scan()
    local channel,category,raid = R.route()
    local r = { channel=channel, category=category, members={}, byName={}, aliases={},
                me=nameOf("player"), raid=raid, subgroup=1 }
    local count = channel and GetNumGroupMembers(category) or 1
    r.total=count
    local function alias(key,member)
        key = string.lower(key)
        if r.aliases[key] == nil then r.aliases[key] = member
        elseif r.aliases[key] ~= member then r.aliases[key] = false end
    end
    local leaders = 0
    for i=1,count do
        local unit = raid and ("raid"..i) or (i == 1 and "player" or ("party"..(i-1)))
        local name = nameOf(unit)
        if name then
            local _,_,classID = UnitClass(unit)
            if not R.readable(classID) or not B.classes[classID] then classID=0 end
            local group = 1
            if raid and GetRaidRosterInfo then
                local _,_,n = GetRaidRosterInfo(i)
                if R.readable(n) and type(n)=="number" and n>=1 and n<=8 then group=n end
            end
            local member={ unit=unit, name=name, class=classID, group=group, index=i,
                assistant=raid and assistant(unit,i) or false }
            if UnitIsConnected then
                local online=UnitIsConnected(unit)
                if R.readable(online) and type(online)=="boolean" then member.online=online end
            end
            r.members[#r.members+1] = member
            r.byName[name] = member
            alias(name,member)
            alias((name:gsub(" ","-")),member)
            if name == r.me then r.subgroup=group end
            if channel and isLeader(unit,category) then
                leaders = leaders+1
                r.leader = member
            end
        end
    end
    if leaders ~= 1 or not r.aliases[string.lower(r.leader.name)] then r.leader=nil end
    r.isLeader = r.leader ~= nil and r.me == r.leader.name and isLeader("player",category)
    local me=r.byName[r.me]
    r.isAssistant=not r.isLeader and me and me.assistant and assistant("player",me.index) or false
    table.sort(r.members,function(a,b)
        if a.group == b.group then return a.name < b.name end
        return a.group < b.group
    end)
    return r
end

-- Some chat senders include a realm suffix even on Forever. Never reduce a
-- full character name to just the first name or trust a name inside a packet.
function R.sender(r,sender)
    if not R.readable(sender) or type(sender) ~= "string" or #sender > 160 then return end
    local raw = string.lower(sender)
    local direct = r.aliases[raw]
    if direct ~= nil then return direct or nil end
    local key = raw:match("^(.+)%-[^%-]+$")
    if key and key:find("[ %-]") then return r.aliases[key] or nil end
end

function R.currentLeader(r,member)
    return member and member == r.leader and r.channel == R.route()
        and nameOf(member.unit) == member.name and isLeader(member.unit,r.category)
end

function R.currentMember(r,member)
    return member and r.byName[member.name]==member and member.online~=false and
        r.channel==R.route() and nameOf(member.unit)==member.name
end

function R.canPresent(r)
    return r.isLeader and r.channel and r.channel == R.route()
        and isLeader("player",r.category) and nameOf("player") == r.me
end

-- Re-read the live role on each authoring message. A promotion or demotion
-- can precede the debounced GROUP_ROSTER_UPDATE scan.
function R.currentAssistant(r,member)
    local route,category,raid=R.route()
    return raid and r.raid and r.channel==route and r.category==category and
        member and member.assistant and r.byName[member.name]==member and member.online~=false and
        nameOf(member.unit)==member.name and assistant(member.unit,member.index) and
        not isLeader(member.unit,category)
end

function R.canAssist(r)
    return r.isAssistant and R.currentAssistant(r,r.byName[r.me]) and nameOf("player")==r.me
end
