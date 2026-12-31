local _, EC = ...
local W = EC.Wire
local Live = {HEARTBEAT=8}
Live.__index = Live
EC.Live = Live

-- One prefix and a single coalescing queue for the whole group. The transport
-- owns the most recent complete revision separately from transient movement.
-- send(packet) returns "ok", "throttle", "locked", "unavailable" or "failed".
function Live.new(send,changed,now)
    return setmetatable({
        send=send, changed=changed, credit=9, time=now, after=0, motionAfter=0,
        sent=0, received=0, retries=0, throttleCount=0, lastSend=0,
        nextAnswer=0, jitter=.25, receiptDelay=.8, locked=false, ended=0,
    },Live)
end

local function frame(op,sid,rev,body)
    return op .. sid .. ":" .. rev .. ":" .. (body or "")
end

function Live:reset()
    self.out,self.stopPacket,self.remote,self.requestAt = nil,nil,nil,nil
    self.presence=nil
    self.ended,self.after,self.nextAnswer,self.motionAfter = 0,0,0,0
    self.problem,self.finishing=nil,nil
    self.stopFailures=0
    self.changed("reset")
end

function Live:start(session,body,maps)
    self.stopPacket, self.remote, self.requestAt = nil,nil,nil
    self.motionAfter,self.finishing,self.problem=0,nil,nil
    self.out = { sid=session, rev=1, body=body, seq=0, full=true, joined={},
                 recent={}, repairs={}, repairedAt={}, maps=maps }
    if self.app then EC.Handoff.remember(self.out,body,self.app.plan) end
    self.changed("start")
end

local function endPacket(o)
    -- Repeat a small complete board in the end notice. A dropped last edit
    -- must not leave a viewer looking at the wrong marker after a quick close.
    local body=o.sentBody
    if body and #body>W.CHUNK then body=nil end
    return frame("X",o.sid,o.sentRev or 1,body)
end

function Live:stop()
    local o=self.out
    if not o then return end
    -- Closing immediately after a drop can leave the final edit waiting for
    -- a token. Freeze that exact body here. Subsequent private edits stay local.
    if not self.locked and o.sentRev and o.rev>o.sentRev then
        o.motion,o.held,o.visibleMotion=nil,nil,nil
        self.finishing=o
    end
    self.stopPacket = endPacket(o)
    self.stopFailures=0
    self.out = nil
    self.changed("stop")
end

function Live:commit(body)
    local o = self.out
    if not o then return end
    o.body,o.rev,o.motion,o.visibleMotion,o.held = body,o.rev+1,nil,nil,nil
    if self.app then EC.Handoff.remember(o,body,self.app.plan) end
    o.dirtySince=o.dirtySince or self.time
    self.motionAfter=0
    if o.transfer and o.transfer.part == 1 then o.transfer=nil end
end

function Live:preview(v)
    local o = self.out
    if not o and self.app and self.app.coedit then return EC.Collab.preview(self.app,v) end
    if not o or self.locked then return end
    local data = v and W.preview(v) or nil
    if not data or #data > W.CHUNK then data = o.visibleMotion and "" or nil end
    o.held=data
    if o.visibleMotion == data then data = nil end
    o.motion = data
end

function Live:resync()
    if self.out then
        if not self.out.transfer then self.out.full=true end
    elseif self.remote and not self.remote.ended then
        self.requestAt=self.time+self.jitter
    end
end

function Live:setLocked(locked)
    if self.locked == locked then return end
    self.locked=locked
    self.problem=nil
    if locked then self.finishing=nil end
    local o,r = self.out,self.remote
    if o then
        o.transfer,o.motion,o.visibleMotion,o.held,o.full = nil,nil,nil,nil,true
        o.repairs={}
    end
    if r then
        r.preview,r.buffer = nil,nil
        if not locked and not r.ended then
            r.seen = self.time
            self.requestAt=self.time+1.5+self.jitter
        end
    end
    self.changed(locked and "pause" or "resume")
end

function Live:transmit(packet)
    assert(#packet <= W.PACKET, "Lock In! packet size")
    local result = self.send(packet)
    if result == "ok" then
        self.credit = self.credit-1
        self.after = self.time+.09
        self.lastSend = self.time
        self.sent = self.sent+1
        self.problem = nil
        return true
    end
    self.retries = self.retries+1
    if self.stopPacket and (result=="failed" or result=="unavailable") then
        self.stopFailures=self.stopFailures+1
        if self.stopFailures>=3 then
            self.stopPacket,self.finishing=nil,nil
            self.problem=nil
            return false
        end
    end
    self.problem = result or "failed"
    if result == "throttle" then
        self.throttleCount = self.throttleCount+1
        self.credit=0
        self.after=self.time+1.15
    elseif result == "locked" then
        self.after=self.time+2
    else
        self.after=self.time+5
    end
    return false
end

local function partPacket(sid,rev,body,part,total)
    local start=(part-1)*W.CHUNK+1
    return frame("S",sid,rev,part..":"..total..":"..body:sub(start,start+W.CHUNK-1))
end

local function prepare(o)
    local transfer = { rev=o.rev, body=o.body, part=1, count=math.ceil(#o.body/W.CHUNK) }
    if not o.full and o.sentBody and transfer.count>1 then
        local delta=o.sentRev..":"..W.patch(o.sentBody,o.body)
        if #delta<=W.CHUNK then
            -- Use spare space to let a viewer that missed one or two edits
            -- jump straight to this revision. Leave room for a live stroke.
            transfer.bases={[o.sentRev]=true}
            for _,entry in ipairs(o.recent) do
                local fallback="^"..entry.rev..":"..W.patch(entry.body,o.body)
                if #delta+#fallback>W.CHUNK-14 then break end
                delta=delta..fallback
                transfer.bases[entry.rev]=true
            end
            transfer.packet=frame("D",o.sid,o.rev,delta)
            transfer.count=1
        end
    end
    o.full=false
    o.transfer=transfer
end

local function sentMotion(self,o)
    local gap = self.credit>5 and .19 or self.credit>2 and .36 or self.credit>1 and .60 or .96
    o.seq=o.seq+1
    o.visibleMotion = o.motion~="" and o.motion or nil
    o.motion=nil
    self.motionAfter=self.time+gap
end

function Live:sendPart(o)
    local t=o.transfer
    local packet=t.packet or partPacket(o.sid,t.rev,t.body,t.part,t.count)
    -- Under sustained drawing, the next gesture may have started while the
    -- previous drop waited for credit. Deliver both together in one message.
    local combo
    if t.part==t.count and t.rev==o.rev and o.motion and o.motion~="" then
        local withMotion=packet.."!"..(o.seq+1)..":"..o.motion
        if #withMotion<=W.PACKET then packet,combo=withMotion,true end
    end
    if not self:transmit(packet) then return end
    if combo then sentMotion(self,o) end
    if t.part < t.count then
        t.part=t.part+1
    else
        if o.sentRev and o.sentRev~=t.rev then
            table.insert(o.recent,1,{rev=o.sentRev,body=o.sentBody})
            o.recent[3]=nil
        end
        o.lastDelta,o.bases,o.repairs[0]=t.packet,t.bases,nil
        o.sentBody,o.sentRev,o.transfer=t.body,t.rev,nil
        if o.rev==t.rev then o.dirtySince=nil end
        self.changed("sent")
    end
end

local function requestParts(buf)
    if not buf then return "" end
    local missing={}
    for i=1,buf.count do missing[i]=buf.parts[i] and "0" or "1" end
    return buf.rev..":"..table.concat(missing)
end

local function queueRepair(o,index,packet,now)
    if not o.repairs[index] and now>=(o.repairedAt[index] or 0) then
        o.repairs[index]=packet
    end
end

local function answer(self,o,rev,data,now)
    if data~="" then
        local target,bits=data:match("^(%d+):([01]+)$")
        if not target or #target>9 or #bits>W.MAX_PARTS or not bits:find("1",1,true) then return end
        target=tonumber(target)
        local body=target==o.sentRev and o.sentBody
        if not body then
            for _,entry in ipairs(o.recent) do
                if entry.rev==target then body=entry.body break end
            end
        end
        if body and math.ceil(#body/W.CHUNK)==#bits then
            for i=1,#bits do
                if bits:sub(i,i)=="1" then
                    queueRepair(o,i,partPacket(o.sid,target,body,i,#bits),now)
                end
            end
            return
        end
    elseif o.bases and o.bases[rev] then
        queueRepair(o,0,o.lastDelta,now)
        return
    end
    if now>=self.nextAnswer then
        if not o.transfer or o.transfer.packet then o.full=true end
        self.nextAnswer=now+3
    end
end

function Live:tick(now)
    self.credit=math.min(9,self.credit+math.max(0,now-self.time)*.96)
    self.time=now
    local r=self.remote
    if r and r.closeUntil and now>=r.closeUntil then
        r.closeUntil,r.buffer=nil,nil
    end
    if r and not r.ended and not self.locked then
        if r.preview and now-r.previewAt>2.4 then
            r.preview=nil
            self.changed("expire")
        end
        if r.buffer and now-r.buffer.last>14 then
            r.buffer=nil
            self.requestAt=now+self.jitter
        end
        if now-r.seen>25 and not r.stale then
            r.stale=true
            self.requestAt=nil
            self.changed("stale")
        end
    end
    -- Prioritize the small recovery request before spending all remaining
    -- credit on a very large, potentially out-of-date first snapshot.
    if self.app and (self.app.handoff or self.app.carry) then EC.Handoff.tick(self.app,now) end
    if self.locked or now<self.after or self.credit<1 then return end
    if self.finishing then
        local final=self.finishing
        if not final.transfer then prepare(final) end
        self:sendPart(final)
        if final.sentRev==final.rev then
            self.stopPacket=endPacket(final)
            self.finishing=nil
        end
        return
    end
    if self.stopPacket then
        if self:transmit(self.stopPacket) then self.stopPacket=nil end
        return
    end
    local o=self.out
    if o then
        if o.held and o.held~="" and not o.motion and now-self.lastSend>=1.5 then
            o.motion=o.held
        end
        if not o.transfer and (o.full or o.rev~=o.sentRev) then
            if not o.full and o.dirtySince and not o.motion and self.credit<2.5
                and now-o.dirtySince<.15 then return end
            prepare(o)
        end
        if o.transfer then
            self:sendPart(o)
        elseif o.receipts and now-self.lastSend>=Live.HEARTBEAT then
            self:transmit(frame("H",o.sid,o.rev))
        elseif o.receipts and EC.Collab.ack(self.app,o,now) then
            -- Acknowledge accepted edits before spending credit on motion.
            return
        elseif next(o.repairs) then
            local key,packet=next(o.repairs)
            if self:transmit(packet) then
                o.repairs[key],o.repairedAt[key]=nil,now+1
            end
        elseif o.motion and (o.motion=="" or now>=self.motionAfter) then
            -- More samples in short bursts. At the sustained rate discard
            -- intermediate positions, keeping just the latest one for the next slot.
            local seq=o.seq+1
            if self:transmit(frame("V",o.sid,o.rev,seq..":"..o.motion)) then
                sentMotion(self,o)
            end
        elseif now-self.lastSend>=Live.HEARTBEAT then
            self:transmit(frame("H",o.sid,o.rev))
        elseif self.presence and not o.motion and (not o.held or o.held=="") and self.credit>=2.5 then
            EC.Presence.flush(self,now)
        end
    elseif r and not r.ended and not r.stale then
        if self.requestAt and now>=self.requestAt then
            if self:transmit(frame("Q",r.sid,r.rev,requestParts(r.buffer))) then
                self.requestAt=now+5+self.jitter
            end
        elseif self.presence then
            if not self.requestAt or (self.requestAt-now>.3 and self.credit>=2.5) then
                EC.Presence.flush(self,now)
            end
        elseif r.receiptAt and now>=r.receiptAt and not self.requestAt then
            -- One staggered receipt per viewer per session, never per motion.
            if self:transmit(frame("R",r.sid,r.rev)) or self.problem=="failed" then r.receiptAt=nil end
        end
    end
end

local function missing(self)
    if self.remote and self.remote.ended then return end
    if not self.requestAt then self.requestAt=self.time+self.jitter end
end

local function applyMotion(self,r,data)
    local seq,move=data:match("^(%d+):(.*)$")
    if not seq or #seq>9 or tonumber(seq)<=r.seq then return false end
    local v=move~="" and W.readPreview(move,r.plan.pages[r.plan.active]) or nil
    if move~="" and not v then return false end
    r.seq,r.preview,r.previewAt=tonumber(seq),v,self.time
    return true
end

local function install(self,r,rev,body,motion)
    local plan=W.decodeLive(body)
    if not plan then missing(self) return end
    local first = not r.plan
    r.plan,r.body,r.rev,r.preview,r.buffer=plan,body,rev,nil,nil
    if self.app then EC.Handoff.remember(r,body,plan) end
    if first then r.receiptAt=self.time+self.receiptDelay end
    if motion and not r.ended then applyMotion(self,r,motion) end
    self.requestAt=nil
    self.changed(first and "open" or "board")
end

local function readPart(self,r,rev,data,motion)
    local part,total,text=data:match("^(%d+):(%d+):(.+)$")
    if not part or #part>2 or #total>2 or #text>W.CHUNK then return end
    part,total=tonumber(part),tonumber(total)
    if part<1 or part>total or total>W.MAX_PARTS or (part<total and #text~=W.CHUNK) then return end
    if rev==r.rev and r.plan then
        self.requestAt=nil
        if motion and applyMotion(self,r,motion) then self.changed("motion") end
        return
    end
    if r.buffer and r.buffer.rev>rev then return end
    if not r.buffer or r.buffer.rev~=rev then
        r.buffer={ rev=rev, count=total, got=0, parts={} }
    end
    local buf=r.buffer
    if total~=buf.count or buf.parts[part] then return end
    if part==total then buf.motion=motion end
    buf.parts[part],buf.got,buf.last=text,buf.got+1,self.time
    if not r.ended then self.requestAt=self.time+3+self.jitter end
    if buf.got==total then
        local body=table.concat(buf.parts)
        r.buffer=nil
        install(self,r,rev,body,buf.motion)
    end
end

-- Call only after checking the chat prefix, group channel and roster sender.
-- A non-leader can request a refresh, never change a board or open a window.
function Live:receive(packet,fromLeader,sender)
    if self.locked or type(packet)~="string" or #packet>W.PACKET or packet:find("[^ -~]") then return end
    local op,sid,rev,data=packet:match("^([SHVDXQR])(%d+):(%d+):(.*)$")
    if not op or #sid>11 or #rev>9 then return end
    sid,rev=tonumber(sid),tonumber(rev)
    if sid<1 or (rev<1 and op~="Q") then return end
    local now=self.time
    if op=="R" then
        local o=self.out
        if sender and o and o.sid==sid and rev<=o.rev and data=="" then o.joined[sender]=true end
        return
    end
    if op=="Q" then
        -- Send only the missing parts if the requester already has the rest.
        local o=self.out
        if o and o.sid==sid then
            answer(self,o,rev,data,now)
        elseif self.remote and self.remote.sid==sid and self.requestAt and
            self.remote.rev==rev and data==requestParts(self.remote.buffer) then
            self.requestAt=math.max(self.requestAt,now+2+self.jitter)
        end
        return
    end
    if not fromLeader or self.out then return end
    local r=self.remote
    if r and sid<r.sid then return end
    if sid<=self.ended then
        -- A final multipart board or delta may arrive just after X. Only
        -- finish an existing view, never reopen it or take motion updates.
        if not (r and sid==r.sid and r.closeUntil and now<r.closeUntil and
            rev>r.rev and rev<=r.closeRev and (op=="S" or op=="D")) then return end
    end
    self.received=self.received+1
    if op=="X" then
        local plan
        if data~="" then
            if #data>W.CHUNK then return end
            plan=W.decodeLive(data)
            if not plan then return end
        end
        self.ended=sid
        self.requestAt=nil
        if r then
            r.ended,r.preview,r.receiptAt=true,nil,nil
            if r.sid==sid and r.plan and rev>r.rev then
                if plan then
                    r.plan,r.body,r.rev=plan,data,rev
                else
                    r.closeUntil,r.closeRev=now+2,rev
                end
            end
            if not r.closeUntil then r.buffer=nil end
            self.changed("end")
        end
        return
    end
    if not r or r.sid~=sid then
        r={ sid=sid, rev=0, seq=0, seen=now }
        self.remote,self.requestAt=r,nil
        self.changed("connecting")
    end
    if rev<r.rev then return end
    local wasStale=r.stale
    r.seen,r.stale=now,false
    if wasStale then self.changed("reconnected") end
    local motion
    if op=="S" or op=="D" then
        local split=data:find("!",1,true)
        if split then data,motion=data:sub(1,split-1),data:sub(split+1) end
    end
    if op=="S" then
        readPart(self,r,rev,data,motion)
    elseif op=="D" and rev>r.rev then
        if r.body then
            for part in data:gmatch("[^^]+") do
                local base,delta=part:match("^(%d+):(.+)$")
                if base and #base<=9 and tonumber(base)==r.rev then
                    local body=W.apply(r.body,delta)
                    if body then install(self,r,rev,body,motion) return end
                end
            end
        end
        missing(self)
    elseif op=="V" and rev==r.rev and r.plan then
        if applyMotion(self,r,data) then self.changed("motion") end
    elseif rev>r.rev then
        missing(self)
    end
end
