local addonName, EC = ...
local B,W,R,C = EC.Board,EC.Wire,EC.Roster,EC.UI.c
local App={past={},future={},blank=B.empty(),version="1.0.2"}
EC.App=App
local driver=CreateFrame("Frame")

local function say(text)
    print("|cffffcf76Lock In!|r  "..text)
end

local function bounded(x,default,low,high)
    if type(x)~="number" or x~=x or x<low or x>high then return default end
    return x
end

local function loadDB()
    -- An old per-character file copied to LockIn.lua still sets the former
    -- global. Always prefer an existing Lock In! save, including an empty one.
    local db=LockInDB
    if db==nil then db=EncounterCoordinatorDB end
    if type(db)~="table" then db={} end
    if not next(db) then EC.RaidSetup.seed(db) end
    if not db.lastView then
        db.lastView=type(db.slots)=="table" and next(db.slots) and "generic" or "map"
    end
    -- Previous versions opened a separate full guide. Keep old custom boards
    -- and all draft data, and open the combined map for Hyjal on upgrade.
    if db.lastView~="generic" then db.lastView="map" end
    db.briefingCollapsed=db.briefingCollapsed==true
    db.guideBoss=math.floor(bounded(db.guideBoss,1,1,#EC.Hyjal.encounters))
    db.notes=type(db.notes)=="table" and db.notes or {}
    for i=1,#EC.Hyjal.encounters do
        if type(db.notes[i])~="string" then db.notes[i]=nil end
    end
    db.autoOpen=db.autoOpen~=false
    db.slot=math.floor(bounded(db.slot,1,1,B.SLOTS))
    db.slots=type(db.slots)=="table" and db.slots or {}
    db.scale=bounded(db.scale,1,.6,1.5)
    db.x,db.y=bounded(db.x,0,-10000,10000),bounded(db.y,0,-10000,10000)
    db.last=math.floor(bounded(db.last,0,0,9999999999))
    db.highlight=db.highlight~=false
    LockInDB=db
    return db
end

function App:editable()
    local r=self.roster
    if self.carry or self.rosterPending then return false end
    if self.coedit then return EC.Collab.active(self) end
    return not r.channel or r.isLeader or (not self.net.remote and R.canAssist(r)
        and not (self.mapShelf and self.mapShelf.browse)) or false
end

function App:display()
    local p
    if self:editable() then p=self.plan
    elseif self.net.remote then p=self.net.remote.plan end
    if not p then p=self.carry and self.carry.plan or (self.net.out and self.plan) end
    if not p then return end
    local i=self.review or p.active
    return p,p.pages[i],i
end

function App:refresh(reason)
    if self.window then self.window:refresh(reason) end
end

function App:show(mode)
    self.pendingOpen=nil
    if not self.window then self.window=EC.Window.new(self) end
    self.window:show(mode)
    if EC.Launcher then EC.Launcher.update(self,mode~="follow") end
end

function App:save(body)
    if self.coedit then EC.Collab.edit(self,body) self:refresh() return end
    self:storeBody(body)
    self.net:commit(body)
    self:refresh()
end

function App:edit(fn)
    if not self:editable() then return end
    if self.window then self.window:cancel() end
    local old=self:storedBody()
    fn(self.plan,self.plan.pages[self.plan.active])
    local body=W.encode(self.plan)
    if not body then
        self.plan=W.decode(old)
        if self.window then self.window:message("Plan full. Remove a marker or start another plan.") end
        self:refresh()
        return
    end
    if body==old then self:refresh() return end
    self.past[#self.past+1]=old
    if #self.past>40 then table.remove(self.past,1) end
    self.future={}
    self:save(body)
end

function App:history(redo)
    if not self:editable() then return end
    if self.window then self.window:cancel() end
    local src,dest=self.past,self.future
    if redo then src,dest=dest,src end
    if #src==0 then return end
    dest[#dest+1]=self:storedBody()
    local body=table.remove(src)
    self.plan=W.decode(body)
    self:save(body)
end

function App:phase(index)
    if type(index)~="number" or index%1~=0 or index<1 or index>W.MAX_PHASES then return end
    local shown=self:display()
    if not shown or index>(shown.phaseNames and #shown.phaseNames or shown.boss and 1 or B.PHASES) then return end
    if self:editable() then
        self:edit(function(p) p.active=index end)
    else
        local r=self.net.remote
        if r and r.plan and (self.net.locked or r.ended or r.stale) then
            self.review=index
            self:refresh()
        end
    end
end

local function blocked()
    if GetTime()<(App.holdUntil or 0) then return true end
    local inChat=C_ChatInfo.InChatMessagingLockdown()
    if not R.readable(inChat) or inChat then return true end
    if C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress then
        local fighting=C_InstanceEncounter.IsEncounterInProgress()
        if not R.readable(fighting) or fighting then return true end
    end
    return false
end

function App:sharingPaused()
    return self.rosterPending~=nil or self.net.locked or blocked()
end

local function send(packet)
    local r=App.roster
    if not App.ready or App.rosterPending or not r.channel or r.channel~=R.route() then return "unavailable" end
    if blocked() then return "locked" end
    local op=packet:sub(1,1)
    if op=="E" or op=="J" then
        if not EC.Collab.active(App) then return "unavailable" end
    elseif op~="Q" and op~="R" and not R.canPresent(r) then return "unavailable" end
    -- The realm-level flag can be true even for normal, accepted sends on
    -- Forever. Respect actual chat lockdown and the dedicated API's result.
    local ok,result=pcall(C_ChatInfo.SendAddonMessage,W.PREFIX,packet,r.channel)
    if not ok or not R.readable(result) then App.lastResult="error" return "failed" end
    App.lastResult=result
    local codes=Enum.SendAddonMessageResult
    if result==codes.Success then return "ok" end
    if result==codes.AddonMessageThrottle or result==codes.ChannelThrottle then return "throttle" end
    if result==codes.AddOnMessageLockdown then
        App.holdUntil=GetTime()+2
        return "locked"
    end
    return "failed"
end

function App:toggleLive(fromButton)
    if self.rosterPending or self.carry then return end
    if self.net.out then self.net:stop() return end
    if not self.ready then say("Addon messaging is unavailable. Use /lockin status.") return end
    if not R.canPresent(self.roster) then say("Only the current party or raid leader can start live mode.") return end
    if blocked() or self.net.locked then say("Sharing is paused until the encounter or chat restriction ends.") return end
    self:show("present")
    self.window:cancel()
    self.db.last=math.max(self.db.last+1,GetServerTime())
    self.net:start(self.db.last,self:storedBody())
    if fromButton and self.net.out then EC.Ready.start(self) end
end

function App:status(compact)
    local n,r=self.net,self.roster
    if not r.channel then return "Solo draft",C.sub end
    if not self.ready then return compact and "Unavailable" or "Messaging unavailable",C.red end
    if self.rosterPending or self.carry then return compact and "Changing leads" or "Transferring the live map",C.gold end
    if n.locked then return "Sharing paused",C.gold end
    if n.problem and n.problem~="throttle" and (n.out or n.stopPacket or n.requestAt) then
        if n.problem=="locked" then return "Sharing paused",C.gold end
        return compact and "Retrying" or "Send failed. Retrying",C.red
    end
    if not r.leader then return compact and "Roster pending" or "Waiting for roster",C.sub end
    if n.out then
        local o=n.out
        if o.transfer and o.transfer.count>1 then
            return (compact and "Sending  " or "Sending plan  ")..o.transfer.part.." / "..o.transfer.count,C.gold
        end
        if n.problem=="throttle" or o.sentRev~=o.rev then return "Live  /  Updating",C.gold end
        if compact then return "Sharing live",C.green end
        local count=0
        for member in pairs(o.joined) do if r.byName[member] then count=count+1 end end
        return "Live  /  v"..o.rev.."  /  Joined "..count.." of "..math.max(0,#r.members-1),C.green
    end
    if r.isLeader then return compact and "Private draft" or "Leader  /  Private draft",C.sub end
    local v=n.remote
    if not v then return EC.LeaderMaps.status(self,compact),C.sub end
    if v.ended then return compact and "Live ended" or "Presentation ended",C.sub end
    if v.stale then return compact and "No updates" or "No recent updates",C.gold end
    if n.requestAt or v.buffer or not v.plan then return "Syncing plan",C.gold end
    return compact and "Following" or "Following  /  v"..v.rev,C.green
end

function App:linkChanged(event)
    local continuing=EC.Handoff.link(self,event)
    if event=="reset" or event=="start" or event=="connecting" or event=="end" or event=="stop" then
        EC.Reactions.reset(self)
    end
    EC.Collab.link(self,event)
    if continuing and event=="open" then EC.Handoff.rejoin(self,continuing) end
    if event=="connecting" then EC.Ready.attach(self)
    elseif event=="reset" or event=="end" or event=="stop" then EC.Ready.reset(self) end
    if event=="reset" or event=="start" or event=="connecting" or event=="reconnected" then self.versionCheck=nil end
    if event=="sent" then
        if self.window and self.window.frame:IsShown() then self.window:labels() end
        return
    end
    if event~="motion" and event~="expire" then self.review=nil end
    if event=="open" and self.db.autoOpen and not continuing then
        if InCombatLockdown() then self.pendingOpen=self.net.remote.sid
        else self:show("follow") return end
    elseif event=="reset" or event=="end" then
        self.pendingOpen=nil
    end
    if EC.Launcher and event~="motion" and event~="board" and event~="expire" then EC.Launcher.update(self) end
    self:refresh(event)
end

function App:scan()
    local old=self.roster
    -- A temporary loss of access to identities must not discard a received
    -- board mid-fight. Rebuild and verify the roster before the first send.
    if old and old.channel==R.route() and (self.net.locked or blocked()) then
        self.net:setLocked(true)
        return
    end
    local r=R.scan()
    if EC.Handoff.pending(self,old,r) then return end
    self.roster=r
    local changed=not old or old.channel~=r.channel or old.isLeader~=r.isLeader
        or (old.leader and old.leader.name)~=(r.leader and r.leader.name)
    local me=r.me and r.byName[r.me]
    self.net.jitter=.18+((me and me.index or 1)%17)*.065
    self.net.receiptDelay=.5+(me and me.index or 1)*.16
    EC.LeaderMaps.scan(self,old)
    if self.net.out then
        for name in pairs(self.net.out.joined) do
            if not r.byName[name] then self.net.out.joined[name]=nil end
        end
    end
    if changed then
        local transfer=EC.Handoff.prepare(self,old,r)
        if self.window then self.window:cancel() end
        self.net:reset()
        if transfer then EC.Handoff.resume(self,transfer) end
    elseif self.net.out and #r.members>#old.members then
        self.net:resync()
    end
    if r.channel and (not r.leader or not r.me or #r.members<GetNumGroupMembers(r.category)) then
        self.rosterAt=GetTime()+1
    end
    EC.Collab.link(self,"roster")
    self:refresh()
end

function App:incoming(prefix,text,channel,sender)
    if not self.ready or not R.readable(prefix) or prefix~=W.PREFIX or not R.readable(text) or type(text)~="string"
        or not R.readable(channel) or not R.readable(sender) then return end
    local r=self.roster
    if not r.channel or channel~=r.channel or channel~=R.route() or self.rosterPending or self.net.locked or blocked() then return end
    local member=R.sender(r,sender)
    if not member then
        self.unmatched=(self.unmatched or 0)+1
        self.rosterAt=self.rosterAt or (GetTime()+.25)
        return
    end
    if member.name==r.me then return end
    local kind=text:sub(1,2)
    if kind=="Qb" or kind=="Mb" or kind=="Bb" then EC.LeaderMaps.receive(self,text,member) return end
    if kind=="Rh" or kind=="Qh" or kind=="Rm" then EC.Handoff.receive(self,text,member) return end
    if kind=="Re" then EC.Reactions.receive(self,text,member) return end
    if kind=="Pg" then EC.Reactions.receivePing(self,text,member) return end
    if kind=="Qv" or kind=="Rv" then EC.Versions.receive(self,text,member.name) return end
    local leader=R.currentLeader(r,member)
    local op=text:sub(1,1)
    if op=="R" then EC.Presence.receive(self,text,member.name) return end
    if op=="E" or op=="J" or op=="K" then
        EC.Collab.receive(self,text,member,leader)
        return
    end
    if not leader and op~="Q" then return end
    if op=="Q" and self.net.out then EC.LeaderMaps.liveRequest(self,text,member) end
    self.net:receive(text,leader,member.name)
end

function App:tick()
    local now=GetTime()
    if now>=self.nextCheck or (not self.net.locked and self.net.problem=="locked") then
        self.nextCheck=now+.12
        local paused=blocked()
        if self.net.locked and not paused then
            self.net:setLocked(false)
            self:scan()
        elseif paused and not self.net.locked then
            self.net:setLocked(true)
        end
        -- Ready checks can time out without a final event.
        if EC.Launcher and self.net.remote then EC.Launcher.update(self) end
    end
    if self.rosterAt and now>=self.rosterAt then
        self.rosterAt=nil
        self:scan()
    end
    if self.rosterPending then return end
    if self.pendingOpen and not self.net.locked and not InCombatLockdown() then
        local v=self.net.remote
        if self.db.autoOpen and v and v.sid==self.pendingOpen and not v.ended and not v.stale then self:show("follow") end
        self.pendingOpen=nil
    end
    EC.Presence.tick(self,now)
    self.net:tick(now)
    EC.Collab.tick(self,now)
    EC.Versions.tick(self,now)
    EC.Reactions.tick(self,now)
    EC.LeaderMaps.tick(self,now)
end

function App:diagnose()
    local n,r=self.net,self.roster
    local version,build,_,api=GetBuildInfo()
    local status=self:status()
    local advisory=C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()
    local flag="unknown"
    if R.readable(advisory) then flag=tostring(advisory) end
    say(self.version.."  /  WoW "..version.." ("..build..")  /  Interface "..api)
    say("Font  /  "..(EC.UI.usingSegoeUI and "Segoe UI" or "Game default").."  /  "..EC.ArenaPosition.status(self))
    say(status.."  /  "..(r.channel or "solo").."  /  "..#r.members.." roster entries")
    local progress=EC.RaidProgress.read(self,true)
    if progress then
        say(progress.raid.name.."  /  Difficulty "..progress.diff.."  /  "..progress.count..
            " defeated  /  "..progress.known.." known"..(progress.offered and "  /  Instance lock" or ""))
    end
    say("Prefix "..(self.ready and "ready" or "unavailable").."  /  Lockdown "..tostring(n.locked).."  /  Realm flag "..flag)
    say("Queued "..n.sent.."  /  Received "..n.received.."  /  Throttled "..n.throttleCount..
        "  /  Unmatched "..(self.unmatched or 0).."  /  Last result "..tostring(self.lastResult or "none"))
end

function App:command(message)
    local cmd,args=string.lower(message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    if cmd=="live" then
        if self.net.out then self:show("current") else self:toggleLive() end
    elseif cmd=="positions" then
        local u=self.window
        if not u or not u.frame:IsShown() or u.mode~="map" then self:show("map") end
        self.window:togglePositions()
    elseif cmd=="briefing" or cmd=="guide" then
        local u=self.window
        if u and u.frame:IsShown() and u.mode=="map" then
            if cmd=="briefing" or self.db.briefingCollapsed then u:toggleBriefing() end
        else self.db.briefingCollapsed=false self:show("map") end
    elseif cmd=="map" or cmd=="generic" then
        self:show(cmd)
    elseif cmd=="stop" then self.net:stop()
    elseif cmd=="status" then self:diagnose()
    elseif cmd=="reset" then
        self.db.x,self.db.y,self.db.scale=0,0,1
        self:show()
        self.window:zoom(0)
    elseif cmd=="" then
        if self.window and self.window.frame:IsShown() then self.window.frame:Hide()
        else self:show() end
    elseif EC.Launcher and EC.Launcher.command(self,cmd,args) then return
    else
        say("/lockin toggles the window. Use map, briefing or generic.")
        say("Use live or stop to present. Other commands include positions, status, settings, minimap and reset.")
    end
end

function App:login()
    if self.net then return end
    -- Both versions use the same live prefix. Don't send two sets of replies.
    if EncounterCoordinator_Toggle then
        say("Disable Encounter Coordinator and reload to use Lock In!")
        return
    end
    self.db=loadDB()
    self:loadSlot()
    local ok,result=pcall(C_ChatInfo.RegisterAddonMessagePrefix,W.PREFIX)
    self.ready=ok and (result==Enum.RegisterAddonMessagePrefixResult.Success
        or C_ChatInfo.IsAddonMessagePrefixRegistered(W.PREFIX)) or false
    self.net=EC.Live.new(send,function(event) self:linkChanged(event) end,GetTime())
    self.net.app=self
    self.nextCheck=0
    self:scan()
    self.net:setLocked(blocked())
    SLASH_LOCKIN1="/lockin"
    SLASH_LOCKIN2="/ec"
    SLASH_LOCKIN3="/ecoord"
    SlashCmdList.LOCKIN=function(msg) self:command(msg) end
    driver:SetScript("OnUpdate",function() self:tick() end)
    if EC.Launcher then EC.Launcher.install(self) end
    if not self.db.welcomed then
        say("Click the minimap button or type /lockin to open. Type /lockin live to present.")
        self.db.welcomed=true
    end
end

local instanceEvents={
    BOSS_KILL=true, UPDATE_INSTANCE_INFO=true, INSTANCE_LOCK_START=true,
    INSTANCE_LOCK_WARNING=true, INSTANCE_LOCK_STOP=true, PLAYER_LEAVING_WORLD=true,
}
driver:SetScript("OnEvent",function(_,event,...)
    if event=="PLAYER_LOGIN" then App:login() return end
    if not App.net then return end
    if event=="ITEM_DATA_LOAD_RESULT" then EC.Loot.loaded(App.window,...) return end
    if instanceEvents[event] then EC.RaidProgress.event(App,event,...) return end
    if event=="PLAYER_ENTERING_WORLD" or event=="ENCOUNTER_START" or event=="ENCOUNTER_END" then
        EC.RaidProgress.event(App,event,...)
    end
    if App.window and App.window.capturing and (event=="PLAYER_ENTERING_WORLD"
        or event=="PLAYER_REGEN_DISABLED" or event=="ENCOUNTER_START"
        or event=="DISPLAY_SIZE_CHANGED" or event=="UI_SCALE_CHANGED"
        or event=="PARTY_LEADER_CHANGED" or event=="GROUP_LEFT") then
        EC.MapCopy.close(App.window)
    end
    if App.window and App.window.positions and (event=="ENCOUNTER_START" or event=="PLAYER_REGEN_DISABLED"
        or event=="PLAYER_ENTERING_WORLD" or event=="GROUP_LEFT" or event=="PARTY_LEADER_CHANGED") then
        App.window:endPositions()
    end
    if event=="PLAYER_ENTERING_WORLD" then EC.Ready.reset(App) end
    if event=="READY_CHECK" or event=="READY_CHECK_CONFIRM" or event=="READY_CHECK_FINISHED" then
        EC.Ready.event(App,event,...)
        if App.window and App.window.frame:IsShown() then App.window:labels() end
    elseif event=="CHAT_MSG_ADDON" then App:incoming(...)
    elseif event=="PLAYER_REGEN_DISABLED" then return
    elseif event=="ADDON_RESTRICTION_STATE_CHANGED" then
        local kind,state=...
        local types=Enum.AddOnRestrictionType
        if kind==types.Chat or kind==types.Encounter then
            if state~=Enum.AddOnRestrictionState.Inactive then App.net:setLocked(true) end
            App.nextCheck=0
        end
    elseif event=="ENCOUNTER_START" then
        App.net:setLocked(true)
        App.nextCheck=GetTime()+.3
    elseif event=="ENCOUNTER_END" then
        App.nextCheck=0
    elseif event=="PORTRAITS_UPDATED" then
        EC.Portraits.revision=EC.Portraits.revision+1
        if App.window then App.window.repaintPortraits=true end
    elseif event=="UI_SCALE_CHANGED" or event=="DISPLAY_SIZE_CHANGED" then
        if App.window then App.window:zoom(0) end
    else
        App.rosterAt=GetTime()+.08
        if event=="GROUP_LEFT" or event=="PARTY_LEADER_CHANGED" then App:scan() end
    end
end)

for _,event in ipairs({
    "PLAYER_LOGIN","PLAYER_ENTERING_WORLD","CHAT_MSG_ADDON","GROUP_ROSTER_UPDATE","GROUP_LEFT",
    "PARTY_LEADER_CHANGED","ENCOUNTER_START","ENCOUNTER_END","ADDON_RESTRICTION_STATE_CHANGED",
    "UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED","PORTRAITS_UPDATED","PLAYER_REGEN_DISABLED",
    "READY_CHECK","READY_CHECK_CONFIRM","READY_CHECK_FINISHED",
}) do driver:RegisterEvent(event) end
for event in pairs(instanceEvents) do driver:RegisterEvent(event) end
EC.Loot.events=pcall(driver.RegisterEvent,driver,"ITEM_DATA_LOAD_RESULT")
