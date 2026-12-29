local _,EC=...
local R,W=EC.Roster,EC.Wire
local H={}
EC.Handoff=H

-- A handoff contains only the boards that went live. The leader's unrelated
-- drafts, personal saves, notes, undo stack and UI preferences never go out.
local function code(p)
    return p.boss and p.boss*2+(p.small and 1 or 0) or 0
end

local function valid(k)
    local room=EC.Hyjal.roomPlans[math.floor(k/2)]
    return k==0 or room and (k%2==0 or room.small)
end

function H.remember(session,body,plan)
    if not plan or not body then return end
    local maps=session.maps or {order={},bodies={}}
    session.maps=maps
    local id=code(plan)
    if maps.order[1]~=id then
        for i,k in ipairs(maps.order) do
            if k==id then table.remove(maps.order,i) break end
        end
        table.insert(maps.order,1,id)
    end
    maps.bodies[id]=body
end

-- Rank updates can briefly report zero or two leaders. Freeze the picture,
-- cancel pointer capture and recheck before treating that as a group change.
function H.pending(app,old,r)
    local n=app.net
    local s=n.out or n.remote
    if old and old.channel and old.channel==r.channel and old.category==r.category and
        old.leader and (s and not s.ended or app.carry) and
        (not r.leader or not r.me or not r.byName[r.me] or (r.me==r.leader.name and not r.isLeader)) then
        local now=GetTime()
        if not app.rosterPending then
            app.rosterPending=now+5
            if app.window then app.window:cancel() end
            app:refresh()
        end
        if now<app.rosterPending then app.rosterAt=now+.2 return true end
    end
    app.rosterPending=nil
end

function H.prepare(app,old,r)
    local n=app.net
    local s=n.out or n.remote
    local carry=app.carry
    app.carry,app.handoff=nil,nil
    -- Several promotions can arrive before another complete board. Keep the
    -- last shared copy available through the intervening role change.
    if old and old.leader and carry and carry.new==old.leader.name and carry.body
        and (not s or not s.body and not s.ended and not s.stale) then
        s={sid=s and s.sid or math.max(carry.sid+1,GetServerTime()),rev=0,body=carry.body,maps=carry.maps}
    end
    if not app.ready or not old or not s or s.ended or s.stale or not old.channel or
        not old.leader or not r.leader or not r.me or old.me~=r.me or
        old.channel~=r.channel or old.category~=r.category or old.leader.name==r.leader.name or
        not old.byName[r.leader.name] or not R.currentLeader(r,r.leader) then return end
    local h={old=old.leader.name,new=r.leader.name,sid=s.sid,rev=s.rev,body=s.body,
        maps=s.maps or {order={},bodies={}},expires=GetTime()+90,at=0}
    if s.body then h.plan=W.decodeLive(s.body) end
    if n.out then h.sending=true
    elseif r.isLeader then h.receiving=true end
    local c=app.coedit
    if c and c.base~=c.body and (r.isLeader or R.canAssist(r)) then
        h.edit={base=c.base,body=c.body}
    end
    app.carry=h
    return h
end

local function rebase(base,proposed,current)
    if not base or not proposed or not current then return end
    if current==base then return proposed end
    if current==proposed or proposed==base then return current end
    local p=EC.Merge.rebase(W.decodeLive(base),W.decodeLive(proposed),W.decodeLive(current))
    return p and W.encode(p)
end

local function key(app,id)
    if id==0 then return 1 end
    return app:mapKey(math.floor(id/2),id%2==1)
end

local function store(app,db,id,body)
    if id==0 then db.slots[1]=body
    else
        db.hyjal[key(app,id)]=body
        db.variants[math.floor(id/2)]=id%2==1
    end
end

local function activate(app,db,p)
    db.boss,db.lastView=p.boss,p.boss and "map" or "generic"
    db.guideBoss=p.boss or 1
    if p.boss then db.variants[p.boss]=p.small==true end
    app:loadSlot()
end

local function adopt(app,h)
    if not h.plan or not R.canPresent(app.roster) then return end
    local db={slots={},slot=1,hyjal={},variants={}}
    -- Snapshot the last received version for each encounter so late repairs
    -- can be merged without replacing new edits made after the promotion.
    h.original={}
    for i=#h.maps.order,1,-1 do
        local k=h.maps.order[i]
        local body=h.maps.bodies[k]
        h.original[k]=body
        store(app,db,k,body)
    end
    if h.edit then
        local body=rebase(h.edit.base,h.edit.body,h.body)
        if body then store(app,db,code(h.plan),body) end
        h.edit=nil
    end
    app.carry=nil
    app.db.raidMaps,app.db.useRaidMaps=db,true
    app.planKey,app.planHistory,app.past,app.future=nil,nil,{},{}
    activate(app,db,h.plan)
    app.db.last=math.max(app.db.last+1,GetServerTime(),h.sid+1)
    h.newSid=app.db.last
    app.net:start(h.newSid,app:storedBody(),h.maps)
    local win=app.window
    if win and win.frame:IsShown() then
        win:navigate("current")
        win:message("You have raid lead. Live map continued.")
    end
end

function H.resume(app,h)
    app.net.ended=h.sid
    if h.sending or h.receiving then app.handoff=h end
    if h.receiving then adopt(app,h) end
end

function H.link(app,event)
    if event=="end" or event=="stop" then app.handoff,app.carry=nil,nil end
    if event=="resume" then
        -- A pull can outlast the entire transfer timeout. No packets were
        -- allowed in that interval, so resume from the last complete part.
        if app.handoff then app.handoff.expires=GetTime()+90 end
        if app.carry then app.carry.expires=GetTime()+90 end
    end
    local h=app.carry
    if not h then return end
    if event=="connecting" and app.net.remote then
        if app.net.remote.sid>h.sid then
            -- Detach the former leader's frozen repair data from future edits.
            app.net.remote.maps=EC.Board.copy(h.maps)
        end
    elseif event=="open" then
        app.carry=nil
        return h
    end
end

function H.rejoin(app,h)
    if not h.edit or not EC.Collab.active(app) then return end
    local body=rebase(h.edit.base,h.edit.body,app.coedit.body)
    if not body or body==app.coedit.body then return end
    app.plan=W.decodeLive(body)
    EC.Collab.edit(app,body)
end

-- The new leader can take over immediately from the last complete snapshot.
-- If their client missed a board (or the very last edit), compare a compact
-- inventory with the former leader and request only the missing snapshots.
-- These checksums identify changes. Authority always comes from the roster.
local function digest(body)
    local v=1.0
    for i=1,#body do v=(v*257+body:byte(i))%2147483647 end
    return string.format("%08x",v)
end

local function inventory(maps)
    local entries={}
    for i,k in ipairs(maps.order) do
        entries[i]=string.format("%02d",k)..digest(maps.bodies[k])
    end
    return table.concat(entries)
end

local function fields(h)
    return h.sid..":"..h.rev..":"
end

local function saveMissing(app,h,k,body)
    local plan=W.decodeLive(body)
    if not plan or code(plan)~=k or plan.boss and not plan.phaseNames then return false end
    if not h.newSid then
        h.plan,h.body=plan,body
        H.remember(h,body,plan)
        adopt(app,h)
        return h.newSid~=nil
    end
    local o=app.net.out
    if not o or o.sid~=h.newSid then return false end
    local db=app:book()
    local current=o.maps.bodies[k]
    local unchanged=current==h.original[k]
    if current and not unchanged and current~=body then
        local combined=rebase(h.original[k],body,current)
        if not combined then
            -- The new owner edited that very same object. Keep the live
            -- choice and never replace a complete board with a partial one.
            if app.window then app.window:message("Conflicting edit. Kept the new leader’s map.") end
            return true
        end
        body=combined
    end
    local active=code(app.plan)==k
    local focus=active or k==h.first and o.rev==1
    local prior=plan.boss and db.variants[plan.boss]
    store(app,db,k,body)
    if not focus and plan.boss then
        if app.plan.boss==plan.boss or current then db.variants[plan.boss]=prior
        else
            for _,id in ipairs(h.order) do
                if math.floor(id/2)==plan.boss then db.variants[plan.boss]=id%2==1 break end
            end
        end
    end
    if not o.maps.bodies[k] then o.maps.order[#o.maps.order+1]=k end
    o.maps.bodies[k]=body
    if focus and body~=o.body then
        local win=app.window
        if win then win:cancel() win:dismiss() end
        activate(app,db,plan)
        if active then app.past,app.future={},{} end
        app.net:commit(app:storedBody())
        app:refresh("board")
    end
    return true
end

local function enqueue(app,h,list)
    if #list==0 or #list%10~=0 then return end
    local used,order,want={},{},{}
    for i=1,#list,10 do
        local entry=list:sub(i,i+9)
        if not entry:match("^%d%d%x%x%x%x%x%x%x%x$") then return end
        local k,check=tonumber(entry:sub(1,2)),entry:sub(3)
        if used[k] or not valid(k) then return end
        used[k]=true
        order[#order+1]=k
        local body=h.original and h.original[k]
        if not body or check~=digest(body) then
            want[#want+1]={id=k,check=check,parts={},first=1}
        end
    end
    h.first,h.want,h.order,h.at=order[1],want,order,0
    -- A last-second boss switch can refer to an identical, cached layout.
    if h.newSid and app.net.out.rev==1 and h.first~=code(app.plan) and
        (not want[1] or want[1].id~=h.first) then
        saveMissing(app,h,h.first,h.original[h.first])
    end
end

local function part(app,h,data)
    local t=h.want and h.want[1]
    if not t then return end
    local k,i,n,chunk=data:match("^(%d%d?):(%d%d?):(%d%d?):(.+)$")
    if not k then return end
    k,i,n=tonumber(k),tonumber(i),tonumber(n)
    if k~=t.id or i<1 or i>n or n>W.MAX_PARTS or (t.count and t.count~=n) or
        t.parts[i] or #chunk>W.CHUNK or (i<n and #chunk~=W.CHUNK) then return end
    t.count,t.parts[i]=n,chunk
    while t.parts[t.first] do t.first=t.first+1 end
    h.at=GetTime()+2.75
    if t.first<=n then return end
    local body=table.concat(t.parts)
    if digest(body)~=t.check then
        t.count,t.parts,t.first=nil,{},1
        return
    end
    t.complete=body
    h.at=0
end

function H.receive(app,text,member)
    local h=app.handoff
    if not h or GetTime()>=h.expires or #text>W.PACKET or text:find("[^ -~]") then return end
    local kind,sid,rev,data=text:match("^(..)(%d+):(%d+):(.*)$")
    if not sid or #sid>11 or #rev>9 or tonumber(sid)~=h.sid then return end
    local r,n=app.roster,app.net
    rev=tonumber(rev)
    if h.sending then
        if kind~="Qh" or rev~=h.rev or member.name~=h.new or not R.currentLeader(r,member) then return end
        if data=="" then app.handoff=nil return end
        local k,i=data:match("^(%d%d?):(%d%d?)$")
        if not k then return end
        k,i=tonumber(k),tonumber(i)
        local body=h.maps.bodies[k]
        if not body or i<1 or i>math.ceil(#body/W.CHUNK) then return end
        h.send,h.i,h.at=k,i,0
    elseif h.receiving then
        if member.name~=h.old or not R.currentMember(r,member) or not R.canPresent(r)
            or (h.newSid and (not n.out or n.out.sid~=h.newSid)) then return end
        if kind=="Rh" and not h.want and rev>=math.max(h.rev,1) then
            enqueue(app,h,data)
            if not h.want then return end
            h.rev=rev
        elseif kind=="Rm" and rev==h.rev and h.want then part(app,h,data)
        else return end
    else return end
    h.expires=GetTime()+90
end

local function send(n,packet)
    if #packet>W.PACKET then return false end
    local last=n.lastSend
    local ok=n:transmit(packet)
    n.lastSend=last
    return ok
end

function H.tick(app,now)
    local h,n,r=app.handoff,app.net,app.roster
    if n.locked then return end
    if app.carry and now>=app.carry.expires then
        app.carry=nil
        app:refresh("reset")
    end
    if not h then return end
    if now>=h.expires then app.handoff=nil return end
    if not r.leader or r.leader.name~=h.new then return end
    local nextMap=h.want and h.want[1]
    if nextMap and nextMap.complete then
        local win=app.window
        if win and (win.activeInput or win.gesture or win.arrowStart) then return end
        if not R.canPresent(r) or not saveMissing(app,h,nextMap.id,nextMap.complete) then
            app.handoff=nil
            return
        end
        table.remove(h.want,1)
    end
    if now<h.at or now<n.after or n.credit<1 then return end
    if h.sending and R.currentLeader(r,r.leader) then
        if h.send then
            local body=h.maps.bodies[h.send]
            local count=math.ceil(#body/W.CHUNK)
            local chunk=body:sub((h.i-1)*W.CHUNK+1,h.i*W.CHUNK)
            if send(n,"Rm"..fields(h)..h.send..":"..h.i..":"..count..":"..chunk) then
                h.expires=now+90
                h.i=h.i+1
                if h.i>count then h.send,h.at=nil,now+4 end
            end
        elseif (h.offers or 0)<4 then
            h.list=h.list or inventory(h.maps)
            if send(n,"Rh"..fields(h)..h.list) then
                h.offers=(h.offers or 0)+1
                h.at=now+3*h.offers
            end
        end
    elseif h.receiving and h.want and R.canPresent(r) then
        local t=h.want[1]
        if send(n,"Qh"..fields(h)..(t and t.id..":"..t.first or "")) then
            if not t then app.handoff=nil
            else h.at=now+3.5 end
        end
    end
end
