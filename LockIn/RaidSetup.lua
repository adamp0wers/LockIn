-- A transferable setup contains encounter data only. Never serialize the
-- character table, the six scratch boards or the live session into a code.
local _,EC=...
local B,W,H=EC.Board,EC.Wire,EC.Hyjal
local S={LIMIT=2300000,MAP_LIMIT=98000}
EC.RaidSetup=S

-- Transcription check, not sender authentication. Leader identity is checked
-- separately against the live roster for every packet.
function S.digest(body)
    local v=1.0
    for i=1,#body do v=(v*257+body:byte(i))%2147483647 end
    return string.format("%08x",v)
end

function S.phaseKey(key,id)
    return id==1 and key or key.."/"..string.format("%.0f",id)
end

-- Older checkpoints did not record the phase name. Freeze it before the
-- first rename. Moving a marker or selecting a tab doesn't dirty the library.
function S.edited(app,db,key,previous,plan)
    if not previous or not plan.phaseIds then return end
    local current=db.hyjal[key]
    if previous:match("^.[^;]*"):sub(2)==current:match("^.[^;]*"):sub(2) then return end
    local old=W.decode(previous)
    if not old or not old.phaseIds then return end
    local function saved(p)
        local ids={}
        for i,id in ipairs(p.phaseIds) do
            local k=S.phaseKey(key,id)
            if db.baselines[k] then
                db.layoutNames[k]=db.layoutNames[k] or p.phaseNames[i]
                ids[#ids+1]=string.format("%.0f",id)
            end
        end
        return table.concat(ids,",")
    end
    if saved(old)~=saved(plan) then EC.LeaderMaps.changed(app,plan.boss) end
end

local function field(text)
    return string.format("%05d",#text)..text
end

-- All reads are bounded. Strings from an import are always data, never Lua.
local function reader(body)
    local at=1
    local function take(n)
        assert(n>=0 and at+n-1<=#body)
        at=at+n
        return body:sub(at-n,at-1)
    end
    local function number(size)
        local digits=take(size)
        assert(digits:match("^%d+$"))
        return tonumber(digits)
    end
    local function get(limit)
        local n=number(5)
        assert(n<=limit)
        return take(n)
    end
    return take,number,get,function() return at>#body end
end

local function checked(body,boss,small)
    local plan=W.decodeLive(body)
    assert(plan and plan.boss==boss and plan.phaseNames and (plan.small==true)==small)
    assert(W.encode(plan)==body)
    return plan
end

local function layoutKey(boss,small)
    return H.encounters[boss].slug..(small and ".small" or ".normal")
end

local function savedSmall(db,boss)
    if not H.roomPlans[boss].small then return false end
    local choice=db.savedVariants[boss]
    if choice==nil then choice=db.variants[boss] end
    -- Older books remember only the last variant opened. Prefer a variant
    -- with an actual saved phase over an unsaved switch to the other one.
    local function saved(small)
        local key=layoutKey(boss,small)
        local plan=W.decode(db.hyjal[key])
        if not plan or not plan.phaseIds then return db.baselines[key]~=nil end
        for _,id in ipairs(plan.phaseIds) do
            if db.baselines[S.phaseKey(key,id)] then return true end
        end
        return false
    end
    choice=choice==true
    if saved(choice) then return choice end
    return not choice and saved(true) or false
end

-- The only source of placements on the passive raid channel is the explicit
-- checkpoint for that phase ID. No draft, current tab, warning or note is sent.
local function checkpoints(db,plan,manual)
    local key=layoutKey(plan.boss,plan.small)
    local out={plan.small and "1" or "0"}
    for i,id in ipairs(plan.phaseIds) do
        local k=S.phaseKey(key,id)
        local raw=db.baselines[k]
        if raw~=nil then
            local saved=W.decode(raw)
            if saved and saved.boss==plan.boss and (saved.small==true)==(plan.small==true) then
                local body=assert(S.snapshot(saved,saved.pages[1]))
                local name=db.layoutNames[k] or plan.phaseNames[i]
                assert(B.validAlias(name))
                if manual and body==S.snapshot(plan,plan.pages[i]) then body="=" end
                out[#out+1]=string.format("%010.0f",id)..field(W.packText(name))..field(body)
            elseif manual then
                error("Unusable checkpoint")
            end
        end
    end
    return table.concat(out)
end

function S.shared(app,db,boss,small)
    if small==nil then small=savedSmall(db,boss) end
    local plan=app:raidPlan(db,boss,small)
    if not plan then return "0" end
    return checkpoints(db,plan,false)
end

local function readCheckpoints(body,boss,draft,db,info)
    assert(#body<=S.MAP_LIMIT)
    local take,number,get,done=reader(body)
    local variant=take(1)
    assert(variant=="0" or (variant=="1" and H.roomPlans[boss].small))
    local small=variant=="1"
    assert(not draft or (draft.small==true)==small)
    local key=layoutKey(boss,small)
    local plan={boss=boss,small=small,active=1,pages={},phaseIds={},phaseNames={}}
    local seen,last={},0
    while not done() do
        local n=#plan.phaseIds+1
        local id=number(10)
        assert(n<=W.MAX_PHASES and W.validPhaseID(id) and not seen[id])
        local name=W.unpackText(get(120),B.MAX_ALIAS*4)
        assert(B.validAlias(name))
        local raw=get(W.LIMIT)
        if draft then
            repeat last=last+1 until last>#draft.phaseIds or draft.phaseIds[last]==id
            assert(last<=#draft.phaseIds)
            if raw=="=" then raw=assert(S.snapshot(draft,draft.pages[last])) end
        end
        local p=checked(raw,boss,small)
        assert(#p.phaseIds==1 and p.phaseIds[1]==1 and p.phaseNames[1]=="Phase 1")
        if db then
            local k=S.phaseKey(key,id)
            db.baselines[k],db.layoutNames[k]=raw,name
            info.saved=info.saved+1
            if name~=draft.phaseNames[last] or raw~=S.snapshot(draft,draft.pages[last]) then
                info.different=info.different+1
            end
        end
        -- Temporarily equal saved names are possible while swapping two
        -- phase titles. Disambiguate without revealing an unsaved rename.
        local suffix=0
        while seen[name:lower()] do
            suffix=suffix+1
            name="Phase "..n.."."..suffix
        end
        seen[id],seen[name:lower()]=true,true
        plan.phaseIds[n],plan.phaseNames[n]=id,name
        local page=p.pages[1]
        page.phase=n
        plan.pages[n]=page
    end
    for i=#plan.pages+1,B.PHASES do plan.pages[i]=B.empty(1,boss,i) end
    return plan
end

function S.readShared(app,boss,body)
    if not H.encounters[boss] or type(body)~="string" then return end
    local ok,plan=pcall(readCheckpoints,body,boss)
    if not ok then return end
    if #plan.phaseIds==0 then return app:starter(boss,plan.small) end
    return plan
end

-- Pack in blocks divisible by three so a full book never needs a temporary
-- Lua table with millions of single-character entries.
local function convert(s,step,fn)
    local blocks={}
    for i=1,#s,step do blocks[#blocks+1]=assert(fn(s:sub(i,i+step-1),4095)) end
    return table.concat(blocks)
end

local function flag(v) return v and "1" or "0" end

local function encode(app,db,warnings)
    local out={string.format("%02d",db.guideBoss or 1)}
    for i,encounter in ipairs(H.encounters) do
        local warning=warnings and warnings[i] or ""
        assert(EC.parseRaidWarning(warning)==warning)
        out[#out+1]=field(encounter.slug)..flag(db.variants[i])..flag(savedSmall(db,i))..field(warning)
        for variant=0,H.roomPlans[i].small and 1 or 0 do
            local plan=assert(app:raidPlan(db,i,variant==1))
            out[#out+1]=field(assert(W.encode(plan)))..field(checkpoints(db,plan,true))
        end
    end
    local body=table.concat(out)
    local code="LOCKIN1-"..S.digest(body).."-"..convert(body,4095,W.packText)
    assert(#code<=S.LIMIT)
    return code
end

function S.export(app,db,warnings)
    if not db then db,warnings=app:book(),app.db.warnings end
    local ok,code=pcall(encode,app,db,warnings)
    if ok then return code end
    return nil,"A layout or warning could not be read. No partial setup was exported."
end

local function newBook()
    return {hyjal={},variants={},savedVariants={},baselines={},layoutNames={},warnings={}}
end

local function decode(code)
    local checksum=code:sub(9,16)
    assert(code:sub(1,8)=="LOCKIN1-" and code:sub(17,17)=="-")
    local body=convert(code:sub(18),5460,W.unpackText)
    assert(S.digest(body)==checksum)
    local take,number,get,done=reader(body)
    local db=newBook()
    local info={bosses=#H.encounters,layouts=0,phases=0,saved=0,different=0,warnings=0}
    db.guideBoss=number(2)
    assert(H.encounters[db.guideBoss])
    local function choice(i)
        local v=take(1)
        assert(v=="0" or (v=="1" and H.roomPlans[i].small))
        return v=="1"
    end
    for i,encounter in ipairs(H.encounters) do
        assert(get(80)==encounter.slug)
        db.variants[i],db.savedVariants[i]=choice(i),choice(i)
        local warning=get(251)
        if warning~="" then
            assert(EC.parseRaidWarning(warning)==warning)
            db.warnings[i]=warning
            info.warnings=info.warnings+1
        end
        for variant=0,H.roomPlans[i].small and 1 or 0 do
            local small=variant==1
            local raw=get(W.LIMIT)
            local draft=checked(raw,i,small)
            db.hyjal[layoutKey(i,small)]=raw
            info.layouts=info.layouts+1
            info.phases=info.phases+#draft.phaseIds
            readCheckpoints(get(S.MAP_LIMIT),i,draft,db,info)
        end
    end
    assert(done())
    return db,info
end

function S.parse(text)
    if type(text)~="string" or #text>S.LIMIT then return nil,"Setup is too large." end
    local code=text:gsub("%s","")
    if code:sub(1,8)~="LOCKIN1-" then return nil,"Paste a full LOCKIN1- setup code." end
    local ok,db,info=pcall(decode,code)
    if not ok then return nil,"Incomplete or invalid setup. Copy the entire export and try again." end
    return db,info
end

-- The maintainer tool calls this same filter. It deliberately strips all
-- unfinished work and makes each saved phase the starting layout as well.
function S.forDefaults(app,source)
    local db=newBook()
    db.guideBoss=1
    db.warnings=B.copy(source.warnings)
    for i in ipairs(H.encounters) do
        db.variants[i]=savedSmall(source,i)
        db.savedVariants[i]=db.variants[i]
        for v=0,H.roomPlans[i].small and 1 or 0 do
            local small=v==1
            local key=layoutKey(i,small)
            local body=S.shared(app,source,i,small)
            local plan=S.readShared(app,i,body)
            local raw=plan and W.encode(plan)
            if not raw then return nil,"Saved phases exceed the map limit for "..H.encounters[i].n end
            db.hyjal[key]=raw
            if #body>1 then
                for n,id in ipairs(plan.phaseIds) do
                    local k=S.phaseKey(key,id)
                    db.baselines[k]=S.snapshot(plan,plan.pages[n])
                    db.layoutNames[k]=plan.phaseNames[n]
                end
            end
        end
    end
    return S.export(app,db,db.warnings)
end

-- Only replace encounter fields. Preserve generic saves, per-character notes,
-- scratch boards, settings, handoff history and all live-session counters.
local function replace(db,source)
    local old={hyjal=db.hyjal,variants=db.variants,savedVariants=db.savedVariants,
        baselines=db.baselines,layoutNames=db.layoutNames,warnings=db.warnings,guideBoss=db.guideBoss}
    local baselines=B.copy(source.baselines)
    for i=1,B.SLOTS do baselines[i]=old.baselines and old.baselines[i] or nil end
    db.hyjal,db.variants,db.savedVariants=source.hyjal,source.variants,source.savedVariants
    db.baselines,db.layoutNames,db.warnings=baselines,source.layoutNames,source.warnings
    db.guideBoss=source.guideBoss
    return old
end

function S.seed(db)
    if not EC.DefaultSetup or next(db) then return end
    local source=S.parse(EC.DefaultSetup)
    if source then replace(db,source) end
end

function S.canImport(app)
    local n=app.net
    if n.out or n.stopPacket or app.carry or app.coedit or app.rosterPending or (n.remote and not n.remote.ended) then
        return false,"Finish the live session before importing a setup."
    end
    if app:book()~=app.db then return false,"Open my drafts before replacing your personal setup." end
    return true
end

function S.install(app,source)
    local ok,problem=S.canImport(app)
    if not ok then return false,problem end
    local db=app.db
    if not source then source=db.previousSetup end
    if not source then return false,"No previous setup is available." end
    if app.window then app.window:cancel() end
    db.previousSetup=replace(db,source)
    app.planHistory=nil
    if db.boss then
        db.boss=db.guideBoss
        app.planKey,app.past,app.future=nil,{},{}
        app.baselineSource,app.baselinePage=nil,nil
        app:loadSlot()
    end
    EC.LeaderMaps.changed(app)
    app:refresh("setup")
    return true
end
