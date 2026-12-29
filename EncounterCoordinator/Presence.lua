local _, EC = ...
local P = {}
EC.Presence = P

-- A receipt confirms delivery. Only V confirms that the live map is visible.
-- No character names, notes, or details of a private preview go on the wire.
local reason = {
    C="Closed", H="UI hidden", G="Guide", M="Other map",
    D="Other phase", S="Syncing", O="Offline", E="Expired", Z="No report",
}
local answer={Y="ready",N="notready",W="waiting",T="noanswer",O="offline"}
local viewCode,answerCode={},{}
for code,label in pairs(reason) do viewCode[label]=code end
for code,label in pairs(answer) do answerCode[label]=code end
local EXPIRE=65

function P.validVersion(v)
    if type(v)~="string" or #v>14 then return false end
    local a,b,c=v:match("^(%d+)%.(%d+)%.(%d+)$")
    return a and #a<=4 and #b<=4 and #c<=4 or false
end

local function visible(app,plan)
    local w=app.window
    if not w or not w.frame:IsShown() then return "C" end
    if not w.frame:IsVisible() then return "H" end
    if w.mode=="guide" then return "G" end
    if w.inspect or w.mode~=(plan.boss and "map" or "generic") then return "M" end
    if plan.boss and (w.boss~=plan.boss or (w.small==true)~=(plan.small==true)) then return "M" end
    if w.phaseShown~=plan.active then return "D" end
    if app.coedit and plan.phaseIds and app.plan.phaseIds
        and app.plan.phaseIds[plan.active]~=plan.phaseIds[plan.active] then return "D" end
    if not w.canvas.surface:IsVisible() then return "H" end
    return "V"
end

local function focus(plan)
    return (plan.boss or 0)..":"..(plan.small and 1 or 0)..plan.active
end

local function soon(p,now,rosterChange)
    -- Answer a wave of new arrivals once. Ordinary reports never ask for replies.
    if not rosterChange and now<(p.answerAt or 0) then return end
    p.answerAt=now+8
    p.refresh=math.min(p.refresh,now+.45+p.app.net.jitter)
end

local function current(app,now)
    local n,r=app.net,app.roster
    local s=n.out or n.remote
    if not s or s.ended or not r.leader then n.presence=nil return end
    local p=n.presence
    if not p or p.session~=s then
        -- The presenter is on the map at Start live. Avoid an extra packet
        -- in front of the opening board. Explicit reports supersede this.
        p={app=app,session=s,roster=r,reports={},refresh=now+(n.out and .55 or 40+n.receiptDelay),
           initialUntil=now+EXPIRE,late=GetServerTime()-s.sid>3,
           lastState=n.out and "V" or nil}
        n.presence=p
    end
    if p.roster~=r then
        for name,v in pairs(p.reports) do
            if not r.byName[name] or r.byName[name].online==false then
                -- Retain the sequence while a pre-disconnect packet could
                -- still be in flight, even if the same name rejoins.
                v.seen=nil
                if GetServerTime()-math.floor(v.seq/100)>15 then p.reports[name]=nil end
            end
        end
        for name,m in pairs(r.byName) do
            local old=p.roster.byName[name]
            if not old or (old.online==false and m.online~=false) then soon(p,now,true) break end
        end
        p.roster=r
    end
    if n.locked or s.stale then
        p.pause=p.pause or now
    elseif p.pause then
        -- Do not carry a positive report through a period when closes could
        -- not be sent. Keep sequence numbers to reject delayed duplicates.
        for _,v in pairs(p.reports) do v.seen=nil end
        p.pause,p.initialUntil=nil,0
        p.late,p.answerAt=true,now+8
        p.refresh,p.earliest=now+.85+n.jitter,now+.85+n.jitter
        p.readyViews,p.readyRefresh=nil,0
    end
    local plan=n.out and app.plan or s.plan
    if plan and (not p.pause or not p.target) and p.rev~=s.rev then
        local target=focus(plan)
        local phaseId=plan.phaseIds and plan.phaseIds[plan.active]
        if p.target~=target or p.phaseId~=phaseId then
            p.since=p.target and s.rev or 1
            p.target,p.phaseId=target,phaseId
            -- Going A -> B -> A needs a new confirmation even if B was
            -- coalesced. Moving a marker on A never needs a confirmation.
            p.lastTarget=n.out and not p.sentAt and target or nil
        end
        p.rev=s.rev
    end
    return p,plan
end

-- One byte per response and one per map state, indexed by the same sorted
-- roster on every client. A partial, changed or differently ordered roster
-- must never shift one character's ready answer onto another character.
local function rosterTag(r)
    if r.readyTag then return r.readyTag end
    if #r.members~=r.total or r.total<2 or r.total>40 then return end
    local check=1.0
    for _,m in ipairs(r.members) do
        if r.byName[m.name]~=m then return end
        for i=1,#m.name do check=(check*131.0+m.name:byte(i))%2147483647 end
        check=check*131.0%2147483647
    end
    r.readyTag=string.format("%.0f",check)
    return r.readyTag
end

local function validTarget(boss,small,phase)
    if #boss>2 or tostring(tonumber(boss))~=boss then return false end
    if boss=="0" then return small=="0" and tonumber(phase)<=EC.Board.PHASES end
    local room=EC.Hyjal.roomPlans[tonumber(boss)]
    return room and (small=="0" or room.small) and tonumber(phase)<=EC.Wire.MAX_PHASES
end

function P.tick(app,now)
    local p,plan=current(app,now)
    if not plan or p.pause then return end
    local n=app.net
    if n.requestAt then p.wait=p.wait or now else p.wait=nil end
    p.state=p.wait and now-p.wait>5 and "S" or visible(app,plan)
    if p.session.receiptAt then
        p.due=p.session.receiptAt
    elseif p.state~=p.lastState or p.target~=p.lastTarget then
        -- Small delay merges rapid UI changes. Stagger the whole raid when
        -- the presenter changes phase, but report individual closes quickly.
        p.due=p.due or now+(p.target~=p.lastTarget and n.jitter or .18)
    else p.due=nil end
end

-- Low-priority traffic shares the board's throttle and never substitutes
-- for its heartbeat. A rejected report cannot delay a new edit or repair.
local function transmit(n,packet)
    local last,after,problem=n.lastSend,n.after,n.problem
    local ok=n:transmit(packet)
    n.lastSend=last
    if not ok and (n.problem=="failed" or n.problem=="unavailable") then
        n.after,n.problem=after,problem
    end
    return ok
end

local function publishReady(n,p,now)
    local app,r,o=p.app,p.roster,n.out
    if not o or not o.sentRev or now<(p.readyPoll or 0)
        or (not app.readyCheck and not o.clearReports) then return end
    p.readyPoll=now+.12
    local mode,remaining,states=EC.Ready.report(app,now)
    if not mode then return end
    local tag=rosterTag(r)
    if not tag or not EC.Roster.canPresent(r) then return end
    local answers,views={},{}
    if states then
        local info=P.summary(app)
        local absent={}
        for _,m in ipairs(info.missing) do absent[m.name]=viewCode[m.reason] end
        for i,m in ipairs(r.members) do
            answers[i]=answerCode[states[m.name]]
            views[i]=absent[m.name] or "V"
        end
    end
    local a,v=table.concat(answers),table.concat(views)
    local key=mode..tag..":"..p.since..":"..a..":"..v
    if key==p.readyKey and now<(p.readyRefresh or 0) then p.readyDirty=nil return end
    -- Merge answer bursts. A large raid sends its opening map receipts
    -- over several seconds. Don't rebroadcast the roster for each receipt.
    local changed=a~=p.lastAnswers or mode~=p.lastMode
    if not changed then
        p.readyDirty=p.readyDirty or now
        if now-p.readyDirty<.2 then return end
    end
    local gap=changed and .25 or r.total>10 and .85 or .35
    if p.readySent and now-p.readySent<gap then return end
    local serial=(p.readySerial or 0)+1
    local packet="Rr"..o.sid..":"..o.rev..":"..serial..":"..GetServerTime()..":"..
        tag..":"..mode..remaining..":"..a..":"..v
    if not transmit(n,packet) then p.readyPoll=now+2 return end
    -- Count successful sends, not elapsed time. A cancellation during a
    -- long encounter lock still needs to reach followers when chat resumes.
    if mode=="X" then o.clearReports=o.clearReports==2 and 1 or nil end
    p.readyKey,p.lastAnswers,p.lastMode,p.readySerial,p.readySent=key,a,mode,serial,now
    p.readyDirty=nil
    p.readyRefresh=now+(mode=="F" and 10 or 5)
end

-- Live:tick calls this only in a spare send slot after board work and repairs.
function P.flush(n,now)
    local p=n.presence
    if not p or not p.state or p.pause then return end
    local s=p.session
    if s~=(n.out or n.remote) or s.ended or s.stale then return end
    if s.receiptAt and (now<s.receiptAt or n.requestAt) then return end
    if now<(p.earliest or 0) or now<math.min(p.due or p.refresh,p.refresh) then
        if n.out then publishReady(n,p,now) end
        return
    end
    local db=p.app.db
    -- Server seconds with a two-digit counter survive fast UI reloads and
    -- give the receiver a bound on how late a packet can be accepted.
    local seq=GetServerTime()*100.0
    local prev=db.viewSequence
    if type(prev)=="number" and prev%1==0 and prev>=seq and prev<seq+1000 then seq=prev+1 end
    local join=p.late and "J" or ""
    local packet="R"..s.sid..":"..s.rev..":"..string.format("%.0f",seq)..":"..p.state..p.target..join
    if P.validVersion(p.app.version) then packet=packet..":"..p.app.version end
    if not transmit(n,packet) then p.earliest=now+5 return end
    db.viewSequence=seq
    p.lastState,p.lastTarget,p.sentAt,p.late=p.state,p.target,now,false
    p.due,s.receiptAt=nil,nil
    p.earliest=now+.4
    p.refresh=now+(p.state=="V" and 40 or 14)+n.receiptDelay
end

local function receiveReady(app,packet,sender)
    local n,r=app.net,app.roster
    local s=n.remote
    if n.out or not s or s.ended or s.stale or not s.plan or #packet>150
        or not EC.Roster.currentLeader(r,sender) then return end
    local sid,rev,serial,stamp,tag,mode,seconds,a,v=packet:match(
        "^Rr([1-9]%d*):([1-9]%d*):([1-9]%d*):([1-9]%d*):(%d+):([AFX])(%d+):([YNWTO]*):([VCHGMDSOZE]*)$")
    if not sid or #sid>11 or #rev>9 or #serial>6 or #stamp>11 or #seconds>3
        or tonumber(sid)~=s.sid or tonumber(rev)>s.rev or tonumber(serial)<=(s.readySerial or 0)
        or tag~=rosterTag(r) then return end
    local age=GetServerTime()-tonumber(stamp)
    if math.abs(age)>15 then return end
    local left=tonumber(seconds)-math.max(0,age)
    local answers,views={},{}
    if mode=="X" then
        if seconds~="0" or a~="" or v~="" then return end
    else
        if left<=0 or tonumber(seconds)>(mode=="A" and 120 or 60)
            or #a~=r.total or #v~=r.total or (mode=="F" and a:find("W",1,true)) then return end
        for i,m in ipairs(r.members) do
            answers[m.name]=answer[a:sub(i,i)]
            views[m.name]=v:sub(i,i)
            if (answers[m.name]=="offline")~=(views[m.name]=="O") then return end
        end
    end
    local p=current(app,GetTime())
    if not p or p.pause then return end
    EC.Ready.apply(app,tonumber(serial),mode,left,answers)
    p.readyViews,p.readyRev=views,tonumber(rev)
end

-- App:incoming has already checked the addon prefix, channel and roster
-- identity. All group clients consume the same packet, including the sender's
-- peers. Reports never mutate a board, extend its lifetime, or open a window.
function P.receive(app,packet,sender)
    local n,r=app.net,app.roster
    local m=r.byName[sender]
    if n.locked or not m or m.online==false or sender==r.me then return end
    if type(packet)~="string" then return end
    if packet:sub(1,2)=="Rr" then receiveReady(app,packet,m) return end
    if #packet>64 then return end
    local sid,rev,data=packet:match("^R([1-9]%d*):([1-9]%d*):(.*)$")
    if not sid or #sid>11 or #rev>9 then return end
    local s=n.out or n.remote
    rev=tonumber(rev)
    if not s or s.ended or s.stale or s.sid~=tonumber(sid) then return end
    if rev>(s.buffer and s.buffer.rev or s.rev) then return end
    if data=="" then
        if n.out then s.joined[sender]=true end
        return
    end
    local core,version=data:match("^(.+):(%d+%.%d+%.%d+)$")
    if version and not P.validVersion(version) then return end
    local seq,state,boss,small,phase,join=(core or data):match("^([1-9]%d*):([VCHGMDSF])(%d+):([01])([1-9])(J?)$")
    if state=="F" then state="M" end -- 0.3.1 clients can still report an alternate map.
    if not seq or #seq>13 or (state~="V" and not reason[state]) then return end
    if not validTarget(boss,small,phase) then return end
    seq=tonumber(seq)
    if math.abs(GetServerTime()-math.floor(seq/100))>15 then return end
    local now=GetTime()
    local p=current(app,now)
    if not p then return end
    local old=p.reports[sender]
    if old and seq<=old.seq then return end
    local target=boss..":"..small..phase
    if rev==s.rev and target~=p.target then return end
    if n.out then s.joined[sender]=true end
    p.reports[sender]={seq=seq,state=state,target=target,rev=rev,seen=now,version=version}
    if join=="J" and p.sentAt and now-p.sentAt>1 then
        if n.out and now>=(p.answerAt or 0) then p.readyRefresh=0 end
        soon(p,now)
    end
end

local function missing(p,m,now,localState)
    if m.online==false then return "Offline" end
    if m.name==p.roster.me then return reason[localState] end
    local v=p.reports[m.name]
    if not v then
        if m==p.roster.leader and now<p.initialUntil then return end
        return "No report"
    end
    if not v.seen or now-v.seen>=EXPIRE then return "Expired" end
    if v.state~="V" then return reason[v.state] end
    if v.target~=p.target and v.target:sub(1,-2)~=p.target:sub(1,-2) then return "Other map" end
    if v.target~=p.target or v.rev<p.since then return "Other phase" end
end

function P.summary(app)
    local now=GetTime()
    local p,plan=current(app,now)
    if not plan or p.session.stale then return end
    local r=p.roster
    local result={count=0,total=r.total or #r.members,missing={},versions={},paused=not not p.pause}
    local state=(p.pause and p.state) or (p.wait and now-p.wait>5 and "S") or visible(app,plan)
    local s=app.readyCheck
    local views=s and s.published and s.session==p.session and p.readyViews
        and p.readyRev>=p.since and p.readyViews
    for _,m in ipairs(r.members) do
        local why
        if views and views[m.name] then why=reason[views[m.name]]
        else why=missing(p,m,p.pause or now,state) end
        if why then result.missing[#result.missing+1]={name=m.name,reason=why}
        else result.count=result.count+1 end
        local v=p.reports[m.name]
        if m.name==r.me and P.validVersion(app.version) then result.versions[m.name]=app.version
        elseif v and v.seen and now-v.seen<EXPIRE and m.online~=false then result.versions[m.name]=v.version end
    end
    for i=#r.members+1,result.total do
        result.missing[#result.missing+1]={name="Unknown member",reason="Roster pending"}
    end
    return result
end
