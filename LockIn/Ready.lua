local _,EC=...
local Ready={}
EC.Ready=Ready

local R=EC.Roster
local COOLDOWN,PAIR_WINDOW,KEEP_RESULTS=15,5,60

-- These are native ready-check results only. No reply is inferred from
-- receiving a board, opening the map, or sending a presence report.
function Ready.reset(app)
    local s=app.readyCheck
    -- A cancelled native check must clear the result even on clients that
    -- missed READY_CHECK_FINISHED. Never carry this into a different session.
    if s and s.started and s.session and s.session==app.net.out then
        s.session.clearReports=2
    end
    app.readyCheck=nil
end

local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and R.readable(value) then return value end
end

local function memberFor(r,token)
    if not R.readable(token) or type(token)~="string" then return end
    if token=="player" then return r.byName[r.me] end
    for _,m in ipairs(r.members) do
        if m.unit==token then return m end
    end
    return R.sender(r,token)
end

-- A native reply can arrive after raid slots have moved but before the
-- pending roster refresh. Read the current units without changing sessions.
local function freshRoster(r)
    local current=R.scan()
    if current.channel==r.channel and current.me==r.me and r.leader and current.leader
        and current.leader.name==r.leader.name then return current end
end

local function respondent(r,token)
    local m=memberFor(r,token)
    if not m or R.currentMember(r,m) then return m end
    local current=freshRoster(r)
    m=current and memberFor(current,token)
    if m and R.currentMember(current,m) then return m end
end

-- Called only on the actual Start live button click. Do not retry a
-- restricted or rejected action from an OnUpdate, message or timer.
function Ready.start(app)
    local o,r=app.net.out,app.roster
    if not o or o.readyAttempted then return false end
    o.readyAttempted=true
    local now=GetTime()
    if not app.ready or not r.leader or r.total<2 or not R.canPresent(r)
        or app:sharingPaused() or now<(app.readyNextAt or 0) then return false end
    local combat=InCombatLockdown()
    if not R.readable(combat) or combat then return false end
    local left=read(GetReadyCheckTimeLeft)
    if type(left)~="number" or not (left<=0) then return false end
    local start=C_PartyInfo and C_PartyInfo.DoReadyCheck or DoReadyCheck
    if type(start)~="function" then return false end
    -- READY_CHECK may arrive during the call, or several frames later.
    app.readyCheck={session=o,leader=r.me,requested=now}
    app.readyNextAt=now+COOLDOWN
    local ok=pcall(start)
    if not ok then Ready.reset(app) end
    return ok
end

-- The game event and the first board packet travel independently. Associate
-- them only for the same leader and a short window around the session start.
local function matches(s,v)
    return v and v.readyArrival and not v.ended and not v.stale
        and math.abs(s.started-v.readyArrival)<=PAIR_WINDOW and math.abs(s.server-v.sid)<=PAIR_WINDOW
end

function Ready.attach(app)
    local v,s=app.net.remote,app.readyCheck
    if not v or v.ended or v.stale then return end
    local now=GetTime()
    v.readyArrival=v.readyArrival or now
    if not s or s.session==v then return end
    if s.session or not s.started or not app.roster.leader or app.roster.leader.name~=s.leader
        or not matches(s,v) then
        Ready.reset(app)
        return
    end
    s.session=v
end

local function sample(app,s)
    if app:sharingPaused() then return end
    local r=app.roster
    if app.rosterAt then r=freshRoster(r) end
    if not r then return end
    for _,m in ipairs(r.members) do
        if s.answers[m.name]=="waiting" and m.online~=false then
            local value=read(GetReadyCheckStatus,m.unit)
            if (value=="ready" or value=="notready") and R.currentMember(r,m) then
                s.answers[m.name]=value
            end
        end
    end
end

local function begin(app,initiator,seconds)
    local r,n=app.roster,app.net
    local leader=memberFor(r,initiator)
    -- Blizzard also accepts a native unit name as the initiator. Rely on
    -- the client to identify it, never compare just the first name.
    if not leader and r.leader and R.readable(initiator) and type(initiator)=="string"
        and read(UnitIsUnit,r.leader.unit,initiator)==true then leader=r.leader end
    if app:sharingPaused() or not R.readable(seconds) or type(seconds)~="number"
        or not (seconds>0 and seconds<=120) or not R.currentLeader(r,leader) then
        Ready.reset(app)
        return
    end
    local now,s=GetTime(),app.readyCheck
    if s and s.started and not s.finished and now<s.ends and s.leader==leader.name then return end
    if r.isLeader then
        if not s or not n.out or s.session~=n.out or not s.requested or s.started
            or now-s.requested>PAIR_WINDOW or s.leader~=leader.name then return end
    else
        s={leader=leader.name}
        app.readyCheck=s
    end
    s.started,s.server,s.ends=now,GetServerTime(),now+seconds
    s.answers={}
    for _,m in ipairs(r.members) do s.answers[m.name]="waiting" end
    s.answers[s.leader]="ready"
    if r.isLeader then
        -- Blizzard's ReadyCheckListenerFrame plays this on every recipient.
        -- The initiator's listener is hidden, so only the initiator needs it.
        if type(PlaySound)=="function" then pcall(PlaySound,SOUNDKIT and SOUNDKIT.READY_CHECK or 8960) end
    elseif matches(s,n.remote) then
        s.session=n.remote
    end
    -- If the previous end notice was lost, keep an unmatched early event
    -- pending for the incoming board instead of binding it to the old one.
    sample(app,s)
end

function Ready.event(app,event,first,second)
    -- Until the first report, a matching local native event can populate
    -- the list immediately. From then on all viewers follow the presenter.
    local remote=app.net.remote
    local published=remote and remote.readySerial and not remote.ended and not remote.stale
    if published and event~="READY_CHECK_CONFIRM" then return end
    if event=="READY_CHECK" then begin(app,first,second) return end
    local s=app.readyCheck
    if not s or not s.started or s.finished or GetTime()>=s.ends then return end
    if event=="READY_CHECK_CONFIRM" then
        if not R.readable(second) then return end
        local answer
        if second==true or second==1 then answer="ready"
        elseif second==false or second==0 then answer="notready"
        else return end
        local m=respondent(app.roster,first)
        if not m or not s.answers[m.name] then return end
        if published then
            -- A lost result must not make this player's own reply look
            -- missed. Leave the shared roster entirely under leader control.
            if s.session==remote and m.name==app.roster.me then s.selfAnswered=true end
        else s.answers[m.name]=answer end
    elseif event=="READY_CHECK_FINISHED" then
        if not R.readable(first) or first then Ready.reset(app) return end
        sample(app,s)
        s.finished=GetTime()
    end
end

-- Read just this character's result for the minimap. A live check in
-- progress, an explicit decline, and an unrelated check do not qualify.
function Ready.missed(app)
    local s,r=app.readyCheck,app.roster
    if not s or not s.started or not s.session or s.session~=app.net.remote
        or not r.leader or s.leader~=r.leader.name then return false end
    local finished=s.finished or s.ends
    local now=GetTime()
    if now<finished or now>=finished+KEEP_RESULTS then return false end
    local reply=s.answers[r.me]
    if s.selfAnswered then return false end
    -- The final roster also shows "noanswer" for people joining after the
    -- check. Require evidence this character was waiting on this session.
    return reply=="waiting" or (reply=="noanswer" and s.selfWaiting==true)
end

function Ready.status(app)
    local n,s,r=app.net,app.readyCheck,app.roster
    local session=n.out or n.remote
    if not s or not s.started or not session or session.ended or session.stale
        or session~=s.session or not r.leader or r.leader.name~=s.leader then return end
    local now=GetTime()
    if now>=s.ends then s.finished=s.finished or s.ends end
    if s.finished and now>=s.finished+KEEP_RESULTS then Ready.reset(app) return end
    if not s.published and not s.finished and now>=(s.nextSample or 0) then
        sample(app,s)
        s.nextSample=now+.5
    end
    local statuses={}
    for _,m in ipairs(r.members) do
        local result=s.answers[m.name] or "noanswer"
        if not s.published and m.online==false then result="offline"
        elseif result=="waiting" and s.finished then result="noanswer" end
        statuses[m.name]=result
    end
    return statuses,not s.finished
end

-- Only native events and GetReadyCheckStatus feed the leader's report.
-- Keep the result lifetime tied to the original check, including late joins.
function Ready.report(app,now)
    local answers,active=Ready.status(app)
    if not answers then
        if app.net.out.clearReports then return "X",0 end
        return
    end
    local s=app.readyCheck
    local remaining=(active and s.ends or s.finished+KEEP_RESULTS)-now
    return active and "A" or "F",math.ceil(remaining),answers
end

-- The caller has verified the leader, session, roster and report order.
-- This affects only the addon's roster, never the game's response dialog.
function Ready.apply(app,serial,mode,remaining,answers)
    local v=app.net.remote
    v.readySerial=serial
    if mode=="X" then Ready.reset(app) return end
    local now=GetTime()
    local s={session=v,leader=app.roster.leader.name,started=now,published=true,answers=answers}
    local previous=app.readyCheck
    if previous and previous.session==v and previous.answers then
        local reply=previous.answers[app.roster.me]
        s.selfWaiting=previous.selfWaiting or reply=="waiting"
        s.selfAnswered=previous.selfAnswered or reply=="ready" or reply=="notready"
    end
    if mode=="A" then
        s.ends=now+remaining
    else
        s.finished=now+remaining-KEEP_RESULTS
        s.ends=s.finished
    end
    app.readyCheck=s
end
