-- A visit is local to the character and never enters the plan, wire or
-- SavedVariables. Guide indices, lock rows and DungeonEncounter IDs differ.
local _,EC=...
local Progress={}
EC.RaidProgress=Progress
local readable=EC.Roster.readable

local function valid(value,kind)
    return readable(value) and type(value)==kind
end
local function number(value)
    return valid(value,"number") and value>0 and value==math.floor(value)
end
local function key(name)
    if valid(name,"string") then return name:lower():gsub("[^a-z0-9]","") end
end

local function inside()
    if type(GetInstanceInfo)~="function" then return end
    if type(IsInInstance)=="function" then
        local ok,inInstance=pcall(IsInInstance)
        if not ok or not readable(inInstance) or inInstance~=true then return end
    end
    local ok,_,kind,diff,_,_,_,_,map=pcall(GetInstanceInfo)
    if not ok or not valid(kind,"string") or kind~="raid" or not number(map) or not number(diff) then return end
    for _,raid in ipairs(EC.Catalog.raids) do
        if raid.mapID==map then return raid,diff end
    end
end

local function visit(app)
    local raid,diff=inside()
    if not raid then app.raidVisit=nil return end
    local v=app.raidVisit
    if not v or v.raid~=raid or v.diff~=diff then
        v={raid=raid,diff=diff,byID={},byName={},observed={}}
        for _,item in ipairs(raid.items) do
            if item.encounterID then
                v.byID[item.encounterID]=item
                v.byName[key(item.name)]=item
                v.byName[key(item.encounterName or item.name)]=item
            end
        end
        app.raidVisit=v
    end
    return v
end

-- Both of the named APIs have a texture as result 2. The third result is
-- the actual kill flag. The fourth result of the lock prompt is eligibility.
local function named(v,total,fn,slot)
    if type(fn)~="function" or not number(total) or total>128 then return end
    local states={}
    for i=1,total do
        local ok,name,_,killed
        if slot then ok,name,_,killed=pcall(fn,slot,i)
        else ok,name,_,killed=pcall(fn,i) end
        if ok and valid(killed,"boolean") then
            local item=v.byName[key(name)]
            if item then states[item]=killed end
        end
    end
    return states
end

-- A lock offer is the game's direct view of the group being joined.
-- Keep it for this visit so an older character lock cannot replace it
-- when the dialog closes. Extending an old lock is a separate action.
local function offer(v)
    if type(GetInstanceLockTimeRemaining)~="function" then return end
    local ok,_,extending,total,completed=pcall(GetInstanceLockTimeRemaining)
    if not ok or not readable(extending) or extending or not number(total) then return end
    local states=named(v,total,GetInstanceLockTimeRemainingEncounter)
    if not states or not next(states) then return end
    -- Never turn a count or an unreadable/deferred name into a guessed kill.
    -- A zero count on a not-yet-loaded row does not erase positive flags.
    if valid(completed,"number") and completed>0 then
        local confirmed=0
        for _,done in pairs(states) do if done then confirmed=confirmed+1 end end
        if confirmed<completed then
            for item,done in pairs(states) do if not done then states[item]=nil end end
        end
    end
    v.offer=states
end

local function saved(v)
    if type(GetNumSavedInstances)~="function" or type(GetSavedInstanceInfo)~="function" then return end
    local ok,n=pcall(GetNumSavedInstances)
    if not ok or not number(n) or n>512 then return end
    for i=1,n do
        local good,_,_,reset,diff,locked,_,_,raid,_,_,total,_,_,map=pcall(GetSavedInstanceInfo,i)
        if good and valid(raid,"boolean") and raid and valid(locked,"boolean") and locked
            and valid(reset,"number") and reset>0 and number(map) and map==v.raid.mapID
            and number(diff) and diff==v.diff then
            return named(v,total,GetSavedInstanceEncounterInfo,i)
        end
    end
end

local function snapshot(v)
    local states={}
    if v.offer then
        for item,value in pairs(v.offer) do states[item]=value end
    else
        -- The Forever interface uses DungeonEncounter IDs with RaidLocks.
        -- Only query the map and difficulty the character is inside now.
        local lookup=C_RaidLocks and C_RaidLocks.IsEncounterComplete
        if type(lookup)=="function" then
            for id,item in pairs(v.byID) do
                local ok,done=pcall(lookup,v.raid.mapID,id,v.diff)
                if ok and valid(done,"boolean") then states[item]=done end
            end
        end
        for _,entry in ipairs(v.raid.items) do
            if states[entry]==nil then
                for item,value in pairs(saved(v) or {}) do
                    if states[item]==nil then states[item]=value end
                end
                break
            end
        end
    end
    -- Encounter events can arrive before the refreshed instance data.
    for item,value in pairs(v.observed) do states[item]=value end
    local total,kills=0,0
    for _,value in pairs(states) do
        total=total+1
        if value then kills=kills+1 end
    end
    if total==0 or kills==0 and total<#v.raid.items then return end
    return {raid=v.raid,states=states,count=kills,known=total,diff=v.diff,offered=v.offer~=nil}
end

local function request(app)
    if type(RequestRaidInfo)~="function" or InCombatLockdown() then return end
    local now=GetTime()
    if app.raidRequestAt and now<app.raidRequestAt then return end
    app.raidRequestAt=now+30
    pcall(RequestRaidInfo)
end

function Progress.read(app,refresh)
    local v=visit(app)
    if not v then return end
    offer(v)
    if refresh then request(app) end
    return snapshot(v)
end

function Progress.event(app,event,id,name,difficulty,size,success)
    local win=app.window
    local picker=win and win.picker
    if event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_LEAVING_WORLD" then app.raidVisit=nil end
    local v
    if event~="PLAYER_LEAVING_WORLD" then v=visit(app) end
    if v then
        if event=="PLAYER_ENTERING_WORLD" then request(app) end
        if event=="INSTANCE_LOCK_START" then v.offer=nil end
        if event=="ENCOUNTER_START" or event=="ENCOUNTER_END" or event=="BOSS_KILL" then
            local item=number(id) and v.byID[id]
            if item and (event=="BOSS_KILL" or number(difficulty) and difficulty==v.diff) then
                if event=="ENCOUNTER_START" then
                    -- A real pull overrides any stale positive lock result.
                    v.observed[item]=false
                elseif event=="BOSS_KILL" or valid(success,"number") and success==1 then
                    v.observed[item]=true
                end
            end
        else
            offer(v)
        end
    end
    if picker and picker:IsVisible() then
        picker.progress=v and snapshot(v)
        EC.Picker.sync(win,true)
    end
end
