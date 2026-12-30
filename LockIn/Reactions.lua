local _,EC=...
local R=EC.Roster
local Reactions={}
EC.Reactions=Reactions

Reactions.names={"Up Vote","Down Vote","Cry","Laugh","Love","Clap","Wow","Thinking","Angry","Celebrate"}
local INTERVAL,JITTER,MAX_AGE=1,.2,5

-- A reaction never opens a board, renews a heartbeat or acknowledges a plan.
local function session(app)
    local n,r=app.net,app.roster
    local s=n and (n.out or n.remote)
    if not s or s.ended or s.stale or not app.ready or not r or not r.channel or r.total<2
        or not r.leader or r.leader.online==false or app:sharingPaused() then return end
    local me=r.byName[r.me]
    if not me or me.online==false or not R.currentLeader(r,r.leader) then return end
    if n.out then
        if s.sentRev and R.canPresent(r) then return s,app.plan,me end
    elseif not r.isLeader and s.plan and GetTime()-s.seen<=25 then
        return s,s.plan,me
    end
end

local function phase(plan)
    return plan.phaseIds and plan.phaseIds[plan.active] or plan.active
end

-- A delayed emote must not land on a different encounter, setup or phase.
-- Matching the stable ID lets ordinary edits and renames keep the audience.
local function context(plan)
    local setup=(plan.boss or 0)*2+(plan.small and 1 or 0)
    return setup..":"..string.format("%.0f",phase(plan))
end

local function visible(app,plan)
    local w=app.window
    if not w or not w.frame:IsVisible() or w.inspect or w.phaseShown~=plan.active
        or w.mode~=(plan.boss and "map" or "generic") or not w.canvas.surface:IsVisible() then return false end
    if plan.boss and (w.boss~=plan.boss or (w.small==true)~=(plan.small==true)) then return false end
    if app.coedit and phase(app.plan)~=phase(plan) then return false end
    return true
end

function Reactions.available(app)
    local s,plan=session(app)
    return s~=nil and visible(app,plan)
end

-- Assistants remain part of the audience. Only the presenter can ping.
function Reactions.canSend(app)
    return app.net.remote~=nil and not app.roster.isLeader and Reactions.available(app)
end

function Reactions.reset(app)
    app.reactions=nil
end

local function state(app,s)
    local v=app.reactions
    if not v or v.session~=s then
        v={session=s,received={},serial=0}
        app.reactions=v
    end
    return v
end

function Reactions.remaining(app)
    local left=(app.nextReaction or 0)-GetTime()
    return left>.000001 and left or 0
end

function Reactions.send(app,index)
    if not R.readable(index) or type(index)~="number" or index%1~=0
        or index<1 or index>#Reactions.names then return false end
    local s,plan=session(app)
    if not s or s~=app.net.remote or not visible(app,plan) or Reactions.remaining(app)>0 then return false end
    local v,now=state(app,s),GetTime()
    app.nextReaction=now+INTERVAL
    v.pending={index=index,expires=app.nextReaction,context=context(plan)}
    return true
end

-- A ping is a temporary pointer in logical map coordinates. It shares the
-- spare message budget with reactions and never enters a plan or undo stack.
function Reactions.ping(app,x,y)
    local s,plan=session(app)
    if not s or s~=app.net.out or not visible(app,plan) or app.window.capturing then return false end
    local now=GetTime()
    if now<(app.nextPing or 0) or type(x)~="number" or type(y)~="number"
        or not (x>=0 and x<=EC.Board.W and y>=0 and y<=EC.Board.H) then return false end
    app.nextPing=now+INTERVAL
    state(app,s).pending={x=math.floor(x+.5),y=math.floor(y+.5),expires=now+INTERVAL,context=context(plan)}
    return true
end

function Reactions.receivePing(app,packet,member)
    if not app.net.remote or member~=app.roster.leader or not R.readable(packet)
        or type(packet)~="string" or #packet>64 then return end
    local sid,stamp,where,serial,x,y=packet:match(
        "^Pg([1-9]%d*):([1-9]%d*):(%d%d?:[1-9]%d*):([1-9]%d*):(%d%d?%d?):(%d%d?%d?)$")
    if not sid or #sid>11 or #stamp>11 or #serial>13 then return end
    local s,plan=session(app) -- rechecks the current leader and channel
    if not s or s~=app.net.remote or s.sid~=tonumber(sid) then return end
    stamp,serial,x,y=tonumber(stamp),tonumber(serial),tonumber(x),tonumber(y)
    local age=GetServerTime()-stamp
    if age< -1 or age>2 or x>EC.Board.W or y>EC.Board.H then return end
    local v,now=state(app,s),GetTime()
    local old=v.lastPing
    if old and (serial<=old.serial or stamp<old.stamp or now+JITTER<old.due) then return end
    v.lastPing={stamp=stamp,serial=serial,due=math.max(now,old and old.due or 0)+INTERVAL}
    if where==context(plan) and visible(app,plan) then EC.Emotes.ping(app.window,x,y) end
end

-- App:incoming verified the channel, prefix and actual chat sender. The
-- packet contains only positive integers, never names or user-authored text.
function Reactions.receive(app,packet,member)
    if not R.readable(packet) or type(packet)~="string" or #packet>56 then return end
    local sid,stamp,where,serial,index=packet:match("^Re([1-9]%d*):([1-9]%d*):(%d%d?:[1-9]%d*):([1-9]%d*):([1-9]%d*)$")
    if not sid or #sid>11 or #stamp>11 or #serial>13 or #index>2 then return end
    local r=app.roster
    if not r or type(member)~="table" or member.name==r.me or member==r.leader or not R.currentMember(r,member) then return end
    stamp,serial,index=tonumber(stamp),tonumber(serial),tonumber(index)
    local age=GetServerTime()-stamp
    if not Reactions.names[index] or age< -1 or age>MAX_AGE then return end
    local s,plan=session(app)
    if not s or s.sid~=tonumber(sid) then return end
    local v,now=state(app,s),GetTime()
    local old=v.received[member.name]
    -- Allow a small change in network delay without granting an extra
    -- allowance on each packet. Hidden boards still consume the sequence.
    if old and (serial<=old.serial or stamp<old.stamp or now+JITTER<old.due) then return end
    local due=math.max(now,old and old.due or 0)+INTERVAL
    v.received[member.name]={stamp=stamp,serial=serial,due=due}
    if where==context(plan) and visible(app,plan) then EC.Emotes.float(app.window,index,member.name) end
end

-- At most one short-lived packet waits for spare credit. Board transfers,
-- repairs, assistant edits and presence reports have already run this frame.
function Reactions.tick(app,now)
    local v,n=app.reactions,app.net
    if not v then return end
    if v.session~=(n.out or n.remote) then Reactions.reset(app) return end
    if v.roster~=app.roster then
        v.roster=app.roster
        for name,old in pairs(v.received) do
            if not v.roster.byName[name] and now>old.due+MAX_AGE then v.received[name]=nil end
        end
    end
    local pending=v.pending
    if not pending then return end
    local s,plan,me=session(app)
    local ping=pending.x~=nil
    if not s or (ping and s~=n.out) or (not ping and s~=n.remote)
        or not visible(app,plan) or pending.context~=context(plan) then
        v.pending=nil
        return
    end
    if now>=pending.expires then
        v.pending=nil
        if ping then app.window:message("Map busy. Try pinging again.") end
        return
    end
    if ping and (s.transfer or s.full or s.sentRev~=s.rev or s.motion or next(s.repairs)) then return end
    local c=app.coedit
    if now<(app.nextReactionSend or 0) or now<n.after or n.credit<2.5 or n.requestAt or n.stopPacket or n.finishing
        or c and (c.pending or c.motion or c.held or c.deferred) then return end
    v.pending=nil
    -- Server seconds give a fresh client a monotonic starting point after
    -- a UI reload. No reaction counters or history enter SavedVariables.
    local stamp=GetServerTime()
    v.serial=math.max(v.serial+1,stamp*100.0)
    local payload=ping and (pending.x..":"..pending.y) or pending.index
    local packet=(ping and "Pg" or "Re")..s.sid..":"..stamp..":"..pending.context..":"..string.format("%.0f",v.serial)..":"..payload
    local last,after,problem=n.lastSend,n.after,n.problem
    local ok=n:transmit(packet)
    n.lastSend=last
    if ok then
        app.nextReactionSend=now+INTERVAL
        if ping then EC.Emotes.ping(app.window,pending.x,pending.y)
        else EC.Emotes.float(app.window,pending.index,me.name) end
    elseif n.problem=="failed" or n.problem=="unavailable" then
        -- Respect real throttles and lockdowns, but never hold a board edit
        -- for a failed reaction. There are no retries or delivery receipts.
        n.after,n.problem=after,problem
    end
    if ping and not ok then app.window:message("Ping unavailable. Try again.") end
end
