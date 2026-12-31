-- Read-only, raid-scoped map library. It never creates a Live session,
-- changes a personal plan, opens a window or acknowledges a ready check.
local _,EC=...
local L,S,W,R,H= {},EC.RaidSetup,EC.Wire,EC.Roster,EC.Hyjal
EC.LeaderMaps=L
local COUNT=#H.encounters
local MAX_PARTS=math.ceil(S.MAP_LIMIT/W.CHUNK)
local BLANK={[S.digest("0")]="0",[S.digest("1")]="1"}

local function eligible(app)
    local r=app.roster
    return app.ready and r.raid and r.channel and r.total>1 and r.leader and
        r.me and r.byName[r.me] and r.leader.online~=false
end

function L.scan(app,old)
    local r,s=app.roster,app.mapShelf
    local active=eligible(app)
    if active and s and s.leader==r.leader.name and s.channel==r.channel and s.own==r.isLeader then
        if s.own and s.custom and old then
            for _,m in ipairs(r.members) do
                local was=old.byName[m.name]
                if m.online~=false and (not was or was.online==false) then
                    s.announce,s.verify=true,GetTime()+5
                    break
                end
            end
        end
        return
    end
    local win=app.window
    if win and s and win.libraryShelf==s then
        win.inspect,win.libraryShelf,win.libraryEntry,win.libraryIdle=nil,nil,nil,nil
    end
    if not active then app.mapShelf=nil return end
    local now=GetTime()
    s={leader=r.leader.name,channel=r.channel,own=r.isLeader,maps={},hashes={},parts={},
        delay=.18+r.byName[r.me].index*.13,tries=0}
    app.mapShelf=s
    if s.own then
        s.queue={}
        -- A leader reloading in an existing raid also refreshes everyone.
        s.dirty=now+.75
    else
        s.ask=now+1.3+s.delay
    end
end

-- Reloading the UI doesn't necessarily change the roster. A viewer joining
-- a running presentation already requests revision zero. Answer that request
-- with the saved inventory too, without making every active member poll.
function L.liveRequest(app,packet,member)
    local s=app.mapShelf
    if not s or not s.own or not s.custom or GetTime()<(s.nextJoin or 0) then return end
    if packet~=string.format("Q%.0f:0:",app.net.out.sid) or not R.currentMember(app.roster,member) then return end
    s.announce,s.nextJoin,s.verify=true,GetTime()+2,GetTime()+5
end

function L.changed(app,boss)
    local s=app.mapShelf
    if not s or not s.own then return end
    s.failures=0
    s.dirty=GetTime()+.22
    if boss and not s.all then
        s.changed=s.changed or {}
        s.changed[boss]=true
    else s.changed,s.all=nil,true end
end

-- A membership change needs only one request for the whole raid. Existing
-- members retain complete maps with matching hashes and ignore their chunks.
local function rebuild(app,s,now)
    local book=app:book()
    local updated,any=false,false
    for i=1,COUNT do
        if not s.maps[i] or s.book~=book or not s.changed or s.changed[i] then
            local ok,body=pcall(S.shared,app,book,i)
            if not ok or #body>S.MAP_LIMIT then body="0" end
            if s.maps[i]~=body then
                s.maps[i],s.hashes[i]=body,S.digest(body)
                s.queue[i]=#body>1 and 1 or nil
                updated=true
            end
        end
        if s.maps[i]~="0" then any=true end
    end
    if updated and (s.book or any or s.requested) then
        s.announce=true
        -- Repeat a changed inventory once, so a missed save notification
        -- doesn't leave a member who already had the previous version behind.
        s.verify=now+5
    end
    s.book,s.custom,s.changed,s.all,s.dirty=book,any,nil,nil,nil
end

local function trusted(app,s)
    local r=app.roster
    local route,category,raid=R.route()
    return raid and eligible(app) and s.leader==r.leader.name and s.channel==route
        and category==r.category and R.currentLeader(r,r.leader)
        and (not s.own or R.canPresent(r))
end

local function firstMissing(s,i)
    local m=s.maps[i]
    if m and m.hash==s.hashes[i] then return 0 end
    local buffer=s.parts[i]
    if not buffer then return 1 end
    for part=1,buffer.total do
        if not buffer[part] then
            -- Once the end arrived, ask for just the hole, not another copy
            -- of every part after it. The top half of the field marks this.
            return buffer[buffer.total] and part+500 or part
        end
    end
    return 1
end

local function missing(s)
    if not s.stamp or s.refresh then return "" end
    local out={}
    for i=1,COUNT do out[i]=string.format("%03d",firstMissing(s,i)) end
    return table.concat(out)
end

local function complete(s)
    if not s.stamp then return false end
    for i=1,COUNT do
        if not s.maps[i] or s.maps[i].hash~=s.hashes[i] then return false end
    end
    return true
end

local function progress(s,now)
    s.tries=0
    if complete(s) then s.ask=nil
    else s.ask=now+2.6+s.delay end
end

local function request(app,s,packet,member,now)
    local stamp,wanted=packet:match("^Qb1(%d+):(%d*)$")
    if not stamp or #stamp>11 or math.abs(GetServerTime()-tonumber(stamp))>6 or
        (#wanted~=0 and #wanted~=3*COUNT) then return end
    if not s.own then
        if not s.ask or now<s.ask-s.delay-.2 then return end
        if wanted==missing(s) then s.ask=now+3.2+s.delay end
        return
    end
    s.replies=s.replies or {}
    if now<(s.replies[member.name] or 0) then return end
    s.replies[member.name]=now+.6
    s.failures=0
    if wanted=="" then
        s.requested=true
        s.announce=true
        return
    end
    for i=1,COUNT do
        local part=tonumber(wanted:sub(i*3-2,i*3))
        local body=s.maps[i]
        local one=part>500
        if one then part=part-500 end
        if body and #body>1 and part>0 and part<=math.ceil(#body/W.CHUNK) and not s.queue[i] then
            s.queue[i]=one and -part or part
        end
    end
end

local function repaint(app,boss)
    local win=app.window
    if win and win.frame:IsShown() and (win.inspect or not app.net.remote) and (not boss or win.boss==boss) then
        app:refresh("library")
    end
end

local function inventory(app,s,packet,now)
    local stamp,hashes=packet:match("^Mb1(%d+):([0-9a-f]+)$")
    if not stamp or #stamp>15 or #hashes~=COUNT*8 then return end
    stamp=tonumber(stamp)
    if math.abs(GetServerTime()-stamp/1000)>60 or (s.stamp and s.stamp>=stamp) then return end
    local first=not s.stamp
    s.stamp,s.manual,s.refresh=stamp,nil,nil
    local custom=false
    for i=1,COUNT do
        local hash=hashes:sub(i*8-7,i*8)
        if not BLANK[hash] then custom=true end
        if hash~=s.hashes[i] then
            s.hashes[i],s.parts[i]=hash,nil
            local body=BLANK[hash]
            if body then
                local plan=S.readShared(app,i,body)
                if plan then s.maps[i]={hash=hash,plan=plan,blank=true} end
            end
        end
    end
    if custom and s.browse==nil then
        local win=app.window
        -- An assistant who has already started editing can switch manually.
        s.browse=not (win and win.editing and win.frame:IsShown() and not app.coedit
            and (win.gesture or win.activeInput or #app.past>0))
    end
    progress(s,now)
    if first and s.ask then s.ask=now+.5+s.delay end
    repaint(app)
end

local function chunk(app,s,packet,now)
    local i,hash,part,total,body=packet:match("^Bb1(%d%d):([0-9a-f]+):(%d+):(%d+):(.+)$")
    if not i or #part>3 or #total>3 or #body>W.CHUNK or body:find("[^ -~]") then return end
    i,part,total=tonumber(i),tonumber(part),tonumber(total)
    if not s.stamp or s.hashes[i]~=hash or (s.maps[i] and s.maps[i].hash==hash) or
        part<1 or part>total or total>MAX_PARTS or (part<total and #body~=W.CHUNK) then return end
    local buffer=s.parts[i]
    if not buffer then buffer={total=total,n=0} s.parts[i]=buffer end
    if buffer.total~=total or buffer[part] then return end
    buffer[part],buffer.n=body,buffer.n+1
    if buffer.n==total then
        local text=table.concat(buffer)
        s.parts[i]=nil
        local plan=S.digest(text)==hash and S.readShared(app,i,text)
        if not plan then return end
        s.maps[i]={hash=hash,plan=plan}
        repaint(app,i)
    end
    progress(s,now)
end

function L.receive(app,packet,member)
    local s=app.mapShelf
    if not s or #packet>W.PACKET or not trusted(app,s) or not R.currentMember(app.roster,member) then return end
    local op,now=packet:sub(1,2),GetTime()
    if op=="Qb" then request(app,s,packet,member,now)
    elseif not s.own and member==app.roster.leader then
        if op=="Mb" then inventory(app,s,packet,now)
        elseif op=="Bb" then chunk(app,s,packet,now) end
    end
end

-- Use only spare capacity, preserving the live heartbeat and retry state.
local function send(app,s,packet,now)
    local n=app.net
    local last,after,problem=n.lastSend,n.after,n.problem
    local ok=n:transmit(packet)
    n.lastSend=last
    if not ok then
        if n.problem~="locked" and n.problem~="throttle" then n.after,n.problem=after,problem end
        s.after=now+2
        if n.problem~="locked" and n.problem~="throttle" then
            s.failures=(s.failures or 0)+1
            if s.failures>=3 then
                s.ask,s.announce,s.verify,s.queue=nil,nil,nil,{}
            end
        end
    else
        s.failures=0
        if problem then n.problem=problem end
    end
    return ok
end

local function broadcast(app,s,now)
    if s.dirty then
        if now<s.dirty then return end
        rebuild(app,s,now)
    end
    if s.verify and now>=s.verify then s.announce,s.verify=true,nil end
    if s.announce and now>=(s.nextNotice or 0) then
        local stamp=math.max((app.mapStamp or 0)+1,GetServerTime()*1000.0)
        local packet="Mb1"..string.format("%.0f",stamp)..":"..table.concat(s.hashes)
        if send(app,s,packet,now) then
            app.mapStamp=stamp
            s.announce,s.requested,s.nextNotice=nil,nil,now+.5
        end
        return
    end
    if s.announce then return end
    for i=1,COUNT do
        local cursor=s.queue[i]
        if cursor then
            local part=math.abs(cursor)
            local body=s.maps[i]
            local total=math.ceil(#body/W.CHUNK)
            local packet=string.format("Bb1%02d:%s:%d:%d:",i,s.hashes[i],part,total)
                ..body:sub((part-1)*W.CHUNK+1,part*W.CHUNK)
            if send(app,s,packet,now) then s.queue[i]=cursor>0 and part<total and part+1 or nil end
            return
        end
    end
end

function L.tick(app,now)
    local s=app.mapShelf
    if not s or now<(s.after or 0) then return end
    if s.own then
        if s.book and s.book~=app:book() and not s.dirty then L.changed(app) end
        if not (s.dirty or s.announce or (s.verify and now>=s.verify) or next(s.queue)) then return end
    elseif not s.ask or now<s.ask then return end
    local n=app.net
    -- A live leader announces non-empty libraries when a member joins.
    -- Don't poll for an empty library during a presentation or recovery.
    if not s.own and not s.stamp and n.remote and not n.remote.ended and not s.manual then return end
    if n.locked or now<n.after or n.credit<5 or n.stopPacket or n.finishing or n.requestAt or
        app.handoff or app.carry or app:sharingPaused() or not trusted(app,s) then return end
    if n.out and (n.out.transfer or n.out.rev~=n.out.sentRev or n.out.motion) then return end
    if s.own then broadcast(app,s,now)
    else
        local packet="Qb1"..string.format("%.0f",GetServerTime())..":"..missing(s)
        if send(app,s,packet,now) then
            s.tries=s.tries+1
            s.ask=s.tries<4 and now+3*s.tries+s.delay or nil
        end
    end
end

function L.retry(app)
    local s=app.mapShelf
    if s and not s.own then
        s.tries,s.ask,s.manual,s.failures=0,GetTime(),true,0
        s.refresh=true
    end
end

function L.status(app,compact)
    local s=app.mapShelf
    if s and not s.own then
        if s.stamp and complete(s) then return compact and "Leader maps" or "Browsing the leader’s saved maps" end
        if s.ask then return compact and "Syncing maps" or "Getting the leader’s saved maps" end
    end
    return compact and "Boss maps" or "Browsing boss maps"
end

-- The viewer owns the tab selection. A newer saved version keeps the same
-- phase ID, even if a phase earlier in the list has been removed.
function L.browse(win,boss,small)
    local app=win.app
    local s=app.mapShelf
    local entry=s and not s.own and s.maps[boss]
    local old=win.inspect
    if old and old.boss==boss and s==win.libraryShelf then
        if entry==win.libraryEntry then return end
        if entry and entry.blank and not win.libraryEntry and old.small==entry.plan.small then
            win.libraryEntry=entry
            return
        end
    end
    local plan=entry and EC.Board.copy(entry.plan) or app:starter(boss,small)
    if old and old.boss==boss and s==win.libraryShelf and old.phaseIds then
        local id=old.phaseIds[old.active]
        for i,other in ipairs(plan.phaseIds) do if other==id then plan.active=i end end
    end
    win.inspect,win.libraryEntry,win.libraryShelf=plan,entry,s
    win.libraryIdle=not (app.net.remote and app.net.remote.plan)
    win.follow=false
end

function L.badge(win)
    local s=win.app.mapShelf
    if s and not s.own then
        local entry=s.maps[win.boss]
        if entry and entry.hash==s.hashes[win.boss] and not entry.blank then
            return "Leader",s.leader.."  ·  Click to refresh.",true
        end
        if s.ask and (not entry or entry.hash~=s.hashes[win.boss]) then
            return "Syncing","Getting the raid leader’s saved layouts."
        end
        if entry and entry.blank then
            return "Starter","No saved layout. Click to refresh."
        end
        return "Starter","Click to request the leader’s maps again."
    end
    return "Starter","Showing starting positions."
end
