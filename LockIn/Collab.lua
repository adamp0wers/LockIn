-- Only the leader publishes board revisions. Assistants propose changes based
-- on a known revision and keep their private plan and history out of the raid.
local _,EC=...
local B,W,R=EC.Board,EC.Wire,EC.Roster
local C={}
EC.Collab=C
local CHUNK=180
local PARTS=math.ceil((W.LIMIT+24)/CHUNK)

local function busy(app)
    local u=app.window
    return u and u.frame:IsShown() and (u.gesture or u.arrowStart or u.activeInput)
end

local function message(app,text)
    if app.window then app.window:message(text) end
end

local function eligible(app)
    local r=app.net.remote
    return r and r.plan and (not r.plan.boss or r.plan.phaseNames) and
        not r.ended and not r.stale and not app.net.locked and R.canAssist(app.roster)
end

function C.active(app)
    return app.coedit and app.coedit.session==app.net.remote and eligible(app) or false
end

local function stop(app)
    local c=app.coedit
    app.coedit=nil
    app.plan,app.past,app.future,app.review=c.private,c.past,c.future,nil
    if app.window then
        app.window:cancel()
        app.window:dismiss()
        app.window:menuHide()
        app.window.inspect=nil
    end
    if c.pending or c.body~=c.base then message(app,"Editing paused. Check the last shared layout.") end
end

local function begin(app,r)
    if app.window then
        app.window:cancel()
        app.window:dismiss()
        app.window:menuHide()
        app.window.inspect=nil
    end
    app.coedit={session=r,private=app.plan,past=app.past,future=app.future,
        rev=r.rev,base=r.body,body=r.body,after=0}
    app.plan,app.past,app.future,app.review=B.copy(r.plan),{},{},nil
end

local function serial(app)
    local db=app.db
    local old=db.editSerial
    local now=GetServerTime()*100.0
    if type(old)~="number" or not (old>=now and old<now+100000) then old=now end
    db.editSerial=math.floor(old)+1
    return string.format("%.0f",db.editSerial)
end

-- At most one proposal in flight per editor. Further gestures accumulate
-- locally and are rebased once the leader acknowledges the first one.
local function propose(app,c,data)
    local count=math.ceil(#data/CHUNK)
    c.pending={seq=serial(app),rev=c.rev,body=c.body,data=data,n=count,part=1,tries=0,at=0}
    c.motion,c.held=nil,nil
end

function C.edit(app,body)
    local c=app.coedit
    c.body=body
    if not c.pending and body~=c.base then propose(app,c,"P"..W.patch(c.base,body)) end
end

function C.selectBoss(app,index,small)
    if not C.active(app) or not EC.Hyjal.encounters[index] then return false end
    local c=app.coedit
    small=small and EC.Hyjal.roomPlans[index].small and true or false
    if c.pending or c.body~=c.base then
        c.navigation={index,small}
    elseif app.plan.boss~=index or not not app.plan.small~=small then
        propose(app,c,"B"..index..":"..(small and 1 or 0))
    end
    return true
end

local function reconcile(app,c,r)
    if busy(app) then c.deferred=true return end
    c.deferred=nil
    local p=c.pending
    if p and (not p.ack or r.rev<p.ack) then return end
    if not p and c.rev==r.rev then return end
    local body=r.body
    if p and p.rejected then
        c.navigation=nil
        message(app,"Layout changed elsewhere. Check the board and retry your edit.")
    elseif p and p.body~=c.body then
        local merged=EC.Merge.rebase(W.decodeLive(p.body),app.plan,r.plan)
        local updated=merged and W.encode(merged)
        if updated then body=updated
        else message(app,"Overlapping edit. Check the shared layout.") end
    end
    c.pending=nil
    c.base,c.rev=r.body,r.rev
    if body~=c.body then
        -- Never let an assistant undo an unrelated edit from another author.
        app.plan,app.past,app.future=W.decodeLive(body),{},{}
        c.body=body
        if app.window then
            app.window.iconTap=nil
            app.window:menuHide()
            if app.window.pick and app.window.boss~=app.plan.boss then app.window.pick=nil end
        end
    end
    if body~=r.body then propose(app,c,"P"..W.patch(r.body,body))
    elseif c.navigation then
        local nextBoss=c.navigation
        c.navigation=nil
        C.selectBoss(app,nextBoss[1],nextBoss[2])
    end
end

function C.link(app,event)
    local n=app.net
    if event=="sent" then
        local o=n.out
        if o and o.sentBody then
            o.editBases=o.editBases or {}
            if not o.editBases[1] or o.editBases[1].rev~=o.sentRev then
                table.insert(o.editBases,1,{rev=o.sentRev,body=o.sentBody})
                o.editBases[25]=nil
            end
        end
        return
    end
    if event=="motion" or event=="expire" then return end
    local s=n.out or n.remote
    if s and (event=="pause" or event=="end" or event=="stale") then
        s.strokes,s.inbox=nil,nil
    end
    if app.coedit and not C.active(app) then stop(app) end
    if eligible(app) then
        if not app.coedit then begin(app,n.remote)
        else reconcile(app,app.coedit,n.remote) end
    end
end

local function baseBody(o,rev)
    if rev==o.sentRev then return o.sentBody end
    for _,v in ipairs(o.editBases or {}) do
        if v.rev==rev then return v.body end
    end
end

local function apply(app,o,item)
    local old=baseBody(o,item.rev)
    if not old then return false end
    local base=W.decodeLive(old)
    if not base or base.boss~=app.plan.boss or base.small~=(app.plan.small==true) then return false end
    local text=item.data
    local index,small=text:match("^B([1-9]%d?):([01])$")
    if index then
        index=tonumber(index)
        local room=EC.Hyjal.roomPlans[index]
        if not base.boss or not room or (small=="1" and not room.small) then return false end
        -- Keep accepting the old packet shape, but the assistant selects
        -- an encounter. Its saved layout belongs to the leader's book.
        local saved=app:book().variants[index]
        if app.window and app.window.frame:IsShown() then app.window:navigate("map",index,saved)
        else return app:selectBoss(index,saved) end
        return true
    end
    if text:sub(1,1)~="P" then return false end
    local proposed=W.decodeLive(W.apply(old,text:sub(2)))
    if not proposed or proposed.boss~=base.boss or proposed.small~=base.small or
        (proposed.boss and not proposed.phaseNames) then return false end
    local merged=EC.Merge.rebase(base,proposed,app.plan)
    if not merged then return false end
    local body=W.encode(merged)
    if not body then return false end
    if body~=o.body then
        app.past[#app.past+1]=o.body
        if #app.past>40 then table.remove(app.past,1) end
        app.plan,app.future=merged,{}
        if app.window then
            app.window.iconTap=nil
            app.window:menuHide()
            if merged.boss~=base.boss or merged.active~=base.active then app.window:cancel() end
        end
        app:save(body)
    end
    return true
end

-- Recheck the sender immediately before commit, including after a local
-- gesture held up processing. Duplicate proposals only repeat the receipt.
local function drain(app,o,now)
    if not o.inbox then return end
    local wait=busy(app)
    for name,item in pairs(o.inbox) do
        local m=app.roster.byName[name]
        if not R.currentAssistant(app.roster,m) or now-item.at>90 then
            o.inbox[name]=nil
        elseif item.data and (not wait or now-item.at>=8) then
            o.inbox[name]=nil
            local ok=not wait and apply(app,o,item)
            o.receipts=o.receipts or {}
            o.receipts[name]={seq=item.seq,rev=o.rev,ok=ok,pending=true}
        end
    end
end

local function receiveEdit(app,o,member,rev,seq,data)
    local part,total,piece=data:match("^(%d%d?):(%d%d?):(.+)$")
    if not part or #piece>CHUNK then return end
    part,total=tonumber(part),tonumber(total)
    if part<1 or part>total or total>PARTS or (part<total and #piece~=CHUNK) then return end
    local name=member.name
    local old=o.receipts and o.receipts[name]
    if old and old.seq>=seq then
        if old.seq==seq and GetTime()>=(old.retry or 0) then old.pending=true end
        return
    end
    o.inbox=o.inbox or {}
    local item=o.inbox[name]
    if not item or item.seq<seq then
        item={rev=rev,seq=seq,n=total,got=0,parts={}}
        o.inbox[name]=item
    end
    if item.seq~=seq or item.rev~=rev or item.n~=total or item.parts[part] then return end
    item.parts[part],item.got,item.at=piece,item.got+1,GetTime()
    if item.got==total then
        item.data=table.concat(item.parts)
        if o.strokes then o.strokes[name]=nil end
        drain(app,o,item.at)
    end
end

-- Temporary assistant strokes are broadcast directly to the raid. A stroke
-- can be drawn only on the exact board revision the author was looking at.
function C.preview(app,v)
    local c=app.coedit
    if not C.active(app) or c.pending then return end
    local data=v and W.preview(v) or ""
    if not data or #data>CHUNK then return end
    c.held=data~="" and data or nil
    if data=="" and not c.showing then c.motion=nil else c.motion=data end
end

local function redraw(app)
    local u=app.window
    if u and u.frame:IsVisible() and not u.inspect and u.canvas.page then
        u.canvas:draw(u.canvas.page,u.canvas.current)
    end
end

local function stroke(app,s,member,rev,seq,data)
    if s.rev~=rev or #data>CHUNK then return end
    local plan=app.net.out and app.plan or s.plan
    if not plan then return end
    local v=data~="" and W.readPreview(data,plan.pages[plan.active])
    if data~="" and not v then return end
    s.strokeSeq=s.strokeSeq or {}
    if seq<=(s.strokeSeq[member.name] or 0) then return end
    s.strokeSeq[member.name]=seq
    s.strokes=s.strokes or {}
    s.strokes[member.name]=v and {v=v,rev=rev,at=GetTime()} or nil
    redraw(app)
end

function C.overlay(app,page,v)
    local n=app and app.net
    local s=n and (n.out or n.remote)
    if not s or s.ended or s.stale or n.locked or app.window.inspect then return page end
    local c=app.coedit
    if c and c.body~=s.body then return page end
    local plan=n.out and app.plan or s.plan
    if not plan or page~=(c and app.plan or plan).pages[plan.active] then return page end
    local leader=c and s.preview
    if not leader and not (s.strokes and next(s.strokes)) then return page end
    -- Group motion is a delta from the committed page. Applying two deltas
    -- to one item would show a location neither author chose. Keep each
    -- group intact and give the local pointer, then the leader, priority.
    local tokens,arrows={},{}
    local function claim(move)
        if move.op=="G" or move.op=="S" then
            for id in pairs(move.tokens) do if tokens[id] then return false end end
            for id in pairs(move.arrows or {}) do if arrows[id] then return false end end
            for id in pairs(move.tokens) do tokens[id]=true end
            for id in pairs(move.arrows or {}) do arrows[id]=true end
        elseif move.id then
            local set=move.op=="M" and tokens or arrows
            if set[move.id] then return false end
            set[move.id]=true
        end
        return true
    end
    if v then claim(v) end
    local drawn
    local function add(move)
        if not B.validPreview(page,move) or not claim(move) then return end
        drawn=drawn or B.copy(page)
        -- Marks are attached only on release. A visual preview must never
        -- remove or reorder a real token under someone else's pointer.
        if B.isMark(move.kind) or (move.op=="M" and B.isMark(page.tokens[move.id].kind)) then
            if move.op=="M" then
                local t=drawn.tokens[move.id]
                t.anchor,t.x,t.y=nil,move.x,move.y
            elseif #drawn.tokens<B.MAX_TOKENS and not B.findMark(drawn,move.kind) then
                drawn.tokens[#drawn.tokens+1]={kind=move.kind,x=move.x,y=move.y}
            end
        else B.finish(drawn,move) end
    end
    if leader then add(leader) end
    if s.strokes then
        -- Resolve overlapping assistant gestures identically on all viewers.
        local names={}
        for name,st in pairs(s.strokes) do
            if st.rev==s.rev then names[#names+1]=name end
        end
        table.sort(names)
        for _,name in ipairs(names) do add(s.strokes[name].v) end
    end
    return drawn or page
end

function C.receive(app,text,member,leader)
    local n=app.net
    local s=n.out or n.remote
    if not s or n.locked or s.ended or s.stale or #text>W.PACKET or text:find("[^ -~]") then return end
    local op,sid,rev,seq,data=text:match("^([EJK])([1-9]%d*):([1-9]%d*):([1-9]%d*):(.*)$")
    if not op or #sid>11 or #rev>9 or #seq>13 or tonumber(sid)~=s.sid then return end
    rev,seq=tonumber(rev),tonumber(seq)
    if op=="K" then
        if not leader or not C.active(app) then return end
        local c=app.coedit
        local p=c.pending
        local me=app.roster.byName[app.roster.me]
        if not p or not me then return end
        local target,ok=W.packText(me.name)
        for item in (string.format("%.0f",seq)..":"..data):gmatch("[^,]+") do
            local key,who,status=item:match("^(%d+):([%w_%-]+):([01])$")
            if key==p.seq and who==target then ok=status break end
        end
        if not ok then return end
        p.ack,p.rejected=rev,ok=="0"
        if s.rev<rev then n:resync() end
        reconcile(app,c,s)
        app:refresh()
    elseif R.currentAssistant(app.roster,member) then
        if op=="J" then stroke(app,s,member,rev,seq,data)
        elseif n.out and R.canPresent(app.roster) and rev<=s.rev then
            receiveEdit(app,s,member,rev,seq,data)
        end
    end
end

local function transmit(n,packet)
    if n.locked or n.credit<1 or n.time<n.after or #packet>W.PACKET then return false end
    local last=n.lastSend
    local ok=n:transmit(packet)
    n.lastSend=last
    return ok
end

function C.ack(app,o,now)
    if not o.receipts or not o.sentRev then return end
    -- Batch accepted changes at the latest published revision. Full packed
    -- names remain unambiguous when two assistants swap roster slots.
    local packet="K"..o.sid..":"..o.sentRev..":"
    local sent
    for name,v in pairs(o.receipts) do
        local m=app.roster.byName[name]
        if v.pending and m and o.sentRev>=v.rev then
            local key=(sent and "," or "")..string.format("%.0f",v.seq)..":"..W.packText(name)..":"..(v.ok and 1 or 0)
            if #packet+#key<=W.PACKET then
                packet=packet..key
                sent=sent or {}
                sent[#sent+1]=v
            end
        end
    end
    if not sent then return end
    if transmit(app.net,packet) then
        for _,v in ipairs(sent) do v.pending,v.retry=nil,now+3 end
    end
    return true
end

function C.tick(app,now)
    local n=app.net
    local s=n.out or n.remote
    if not s or n.locked or s.stale or s.ended then return end
    if s.strokes then
        local changed
        for name,st in pairs(s.strokes) do
            if st.rev~=s.rev or now-st.at>2.4 or not app.roster.byName[name] or
                not app.roster.byName[name].assistant then s.strokes[name]=nil changed=true end
        end
        if changed then redraw(app) end
    end
    if n.out then
        if s.inbox then drain(app,s,now) end
        return
    end
    local c=app.coedit
    if not c then return end
    if c.deferred and not busy(app) then reconcile(app,c,s) app:refresh() end
    if n.credit<1 or now<n.after then return end
    local p=c.pending
    if c.held and now>=(c.repeatAt or 0) then c.motion=c.held end
    if p and not p.ack and now>=p.at then
        -- A near-limit snapshot may be delivering its 60 parts at only
        -- one packet per second. Give progressing transfers time to finish.
        if p.tries>=9 or p.tries>=5 and s.rev==p.rev and not (s.buffer and s.buffer.rev>p.rev) then
            p.ack,p.rejected=s.rev,true
            n:resync()
            reconcile(app,c,s)
            app:refresh()
            return
        end
        local packet="E"..s.sid..":"..p.rev..":"..p.seq..":"..p.part..":"..p.n..":"..
            p.data:sub((p.part-1)*CHUNK+1,p.part*CHUNK)
        if transmit(n,packet) then
            c.showing=nil
            if p.part==p.n then
                p.part,p.at,p.tries=1,now+3+math.min(p.tries*2,7),p.tries+1
            else p.part=p.part+1 end
        end
    elseif not p and c.motion and now>=c.after and (n.credit>=2 or c.motion=="") then
        local packet="J"..s.sid..":"..c.rev..":"..serial(app)..":"..c.motion
        if transmit(n,packet) then
            c.showing,c.motion=c.motion~="",nil
            c.repeatAt=now+1.5
            c.after=now+(n.credit>=5 and .19 or .52)
        end
    end
end
