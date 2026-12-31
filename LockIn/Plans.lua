local _,EC=...
local App,B,W,H=EC.App,EC.Board,EC.Wire,EC.Hyjal

-- Keep legacy keys and the last layout in use for each encounter. This
-- leaves both older drafts and their saved checkpoints intact on upgrade.
local function keyFor(db,boss,small)
    if not boss then return db.slot end
    return H.encounters[boss].slug..(small and ".small" or ".normal")
end

-- A promoted player works in a separate set of maps. Never expose an
-- unrelated personal draft just because a new leader has the same boss open.
function App:book()
    local db=self.db
    return db.useRaidMaps and type(db.raidMaps)=="table" and db.raidMaps or db
end

function App:mapKey(boss,small)
    return keyFor(self:book(),boss,small)
end

function App:switchMaps(raid)
    if self.net.out or self.net.remote or not self:editable() or self.coedit or
        (raid and type(self.db.raidMaps)~="table") then return end
    if self.window then self.window:cancel() end
    self.db.useRaidMaps=raid or nil
    self.planKey,self.planHistory,self.past,self.future=nil,nil,{},{}
    self:loadSlot()
    EC.LeaderMaps.changed(self)
    self:show("current")
end

local function views(boss,small)
    local room=H.roomPlans[boss]
    return small and room.small or room.views
end

-- Historical guide positions are also the reference for upgrading drafts.
local function guidePage(boss,small,phase)
    local page=B.empty(1,boss,phase)
    local step=views(boss,small)[phase]
    if not step then return page end
    -- Source positions are in a 640 x 360 space before the terrain crop.
    -- Only the enemies are placed initially. Roles belong to the raid leader.
    local crop=H.roomPlans[boss].crop
    local left,top,width=0,0,640
    if crop then left,top,width=crop[1],crop[2],crop[3] end
    local order=EC.Portraits.order(boss,phase)
    for i,pos in ipairs(step[4]) do
        local x,y=B.point((pos[1]-left)*B.W/width,(pos[2]-top)*B.H*640/(width*360),true)
        page.tokens[#page.tokens+1]={kind="b",x=x,y=y,enemy=EC.Portraits.count(boss)>1 and order[i] or nil}
    end
    return page
end

local function starterPage(boss,small,phase)
    local page=guidePage(boss,small,1)
    page.phase,page.custom=phase,true
    if boss==9 then
        -- Ala'ro stands with the opening pair.
        page.tokens[#page.tokens+1]={kind="b",enemy=4,x=360,y=318}
    end
    return page
end

local function padPages(plan)
    for i=#plan.phaseNames+1,B.PHASES do
        plan.pages[i]=B.empty(1,plan.boss,i)
    end
end

local function starter(db,boss,small)
    if not boss then return B.new(db.slot==1) end
    small=H.roomPlans[boss].small and small==true or false
    local plan={boss=boss,small=small,active=1,phaseNames={"Phase 1"},phaseIds={1},
        pages={starterPage(boss,small,1)}}
    padPages(plan)
    return plan
end

-- A member may inspect an encounter without touching personal drafts,
-- switching the followed session or acquiring any edit permissions.
function App:starter(boss,small)
    if boss~=nil and not H.encounters[boss] then return end
    return starter(self:book(),boss,small)
end

local function unchanged(page,original)
    if page.room~=original.room or page.danger or #page.arrows>0 or #page.tokens~=#original.tokens then return false end
    for i,t in ipairs(page.tokens) do
        local old=original.tokens[i]
        if t.kind~="b" or t.alias or t.iconScale or t.textScale or t.x~=old.x or t.y~=old.y or
            (t.enemy or 1)~=(old.enemy or 1) then return false end
    end
    return true
end

-- Retain the opening phase and every edited page, including intentionally
-- cleared pages. Only discard exact matches to the old guide defaults.
local function migrate(plan)
    local pages,active=plan.pages,plan.active
    plan.pages,plan.active,plan.phaseNames,plan.phaseIds={},1,{},{}
    for i,page in ipairs(pages) do
        local original=guidePage(plan.boss,plan.small,i)
        local edited=not unchanged(page,original)
        if i==1 or edited then
            local n=#plan.pages+1
            if not edited then page=starterPage(plan.boss,plan.small,n) end
            page.phase,page.custom=n,true
            plan.pages[n],plan.phaseNames[n],plan.phaseIds[n]=page,"Phase "..n,n
            if i==active then plan.active=n end
        end
    end
    padPages(plan)
end

local function decode(body,boss,small)
    local plan,compact=W.decode(body)
    if not plan or plan.boss~=boss then return end
    if boss and (plan.small==true)~=small then return end
    local pair
    if boss and not plan.phaseNames then
        if boss==9 then pair=plan.pages[1] end
        migrate(plan)
    end
    local encoded=W.encode(plan)
    if not encoded and pair and pair~=plan.pages[1] then
        -- Keep the original pair on a completely full draft. The new
        -- friendly actor must never displace an existing placement.
        plan.pages[1],pair.custom=pair,true
        encoded=W.encode(plan)
    end
    -- Numbered roles may exceed the old draft's byte limit. The compact
    -- fallback retains every placement while updating its DPS type bytes.
    return plan,encoded or compact or body
end

-- Read without opening a map, switching history, or writing a draft.
function App:raidPlan(db,boss,small)
    local body=db.hyjal[keyFor(db,boss,small)]
    if body==nil then return starter(db,boss,small) end
    return (decode(body,boss,small))
end

function App:storedBody()
    if self.coedit then return self.coedit.body end
    local db=self:book()
    local plans=self.plan.boss and db.hyjal or db.slots
    return plans[self.planKey]
end

function App:storeBody(body)
    local db=self:book()
    local plans=self.plan.boss and db.hyjal or db.slots
    local previous=plans[self.planKey]
    plans[self.planKey]=body
    if self.plan.boss then EC.RaidSetup.edited(self,db,self.planKey,previous,self.plan) end
end

-- Keep only the three most recently visited inactive history stacks. Saved
-- variables contain the last complete layouts, never the undo history.
local function switchHistory(self,key,body)
    if not self.planHistory then self.planHistory={} end
    local recent=self.planHistory
    local past,future={},{}
    for i,entry in ipairs(recent) do
        if entry.key==key then
            table.remove(recent,i)
            if entry.body==body then past,future=entry.past,entry.future end
            break
        end
    end
    if self.planKey and self.planKey~=key and (#self.past>0 or #self.future>0) then
        table.insert(recent,1,{key=self.planKey,body=self:storedBody(),past=self.past,future=self.future})
        recent[4]=nil
    end
    self.planKey,self.past,self.future=key,past,future
end

function App:loadSlot()
    local db=self:book()
    if db~=self.db then
        db.slot=type(db.slot)=="number" and B.clamp(math.floor(db.slot),1,B.SLOTS) or 1
        db.lastView=db.lastView=="generic" and "generic" or "map"
        db.guideBoss=H.encounters[db.guideBoss] and db.guideBoss or 1
        db.slots=type(db.slots)=="table" and db.slots or {}
    end
    db.hyjal=type(db.hyjal)=="table" and db.hyjal or {}
    db.variants=type(db.variants)=="table" and db.variants or {}
    db.baselines=type(db.baselines)=="table" and db.baselines or {}
    db.layoutNames=type(db.layoutNames)=="table" and db.layoutNames or {}
    db.savedVariants=type(db.savedVariants)=="table" and db.savedVariants or {}
    for i,room in ipairs(H.roomPlans) do
        db.variants[i]=room.small and db.variants[i]==true or false
    end
    if not H.encounters[db.boss] then db.boss=nil end
    local boss=db.boss
    local small=boss and db.variants[boss] or false
    local key=keyFor(db,boss,small)
    local plans=boss and db.hyjal or db.slots
    local plan,body=decode(plans[key],boss,small)
    if not plan then
        plan=starter(db,boss,small)
        body=W.encode(plan)
    end
    switchHistory(self,key,body)
    self.plan,self.review=plan,nil
    plans[key]=body
end

function App:selectBoss(index,small)
    if self.coedit then return EC.Collab.selectBoss(self,index,small) end
    if not self:editable() or (index~=nil and not H.encounters[index]) then return false end
    local db=self:book()
    if index then
        if small==nil then small=db.variants[index] end
        if H.roomPlans[index].small and db.savedVariants[index]==nil then
            db.savedVariants[index]=db.variants[index]
        end
        db.variants[index]=H.roomPlans[index].small and small==true or false
    end
    if self.window then self.window:cancel() end
    db.boss=index
    if self.planKey~=keyFor(db,index,index and db.variants[index]) then
        self:loadSlot()
        self.net:commit(self:storedBody())
    end
    self:refresh()
    return true
end

function App:slot(delta)
    if not self:editable() or self.coedit or self.net.out or self.plan.boss then return end
    local db=self:book()
    local slot=B.clamp(db.slot+delta,1,B.SLOTS)
    if slot==db.slot then return end
    if self.window then self.window:cancel() end
    db.slot=slot
    self:loadSlot()
    self:refresh()
end

-- The old encounter-wide save contained no phase number. Keep its key for
-- phase ID 1. Other saves follow the phase ID through renames, deletes, and
-- undo/redo. An assistant's displayed plan may differ from their local draft.
local function baselineKey(self,id)
    local p=self.plan
    local key=keyFor(self:book(),p.boss,p.small)
    if not p.boss then return key end
    id=id or (p.phaseIds and p.phaseIds[p.active]) or p.active
    return EC.RaidSetup.phaseKey(key,id)
end

-- Editors can create phases on different clients. Use independent 31-bit
-- IDs, reserving the small sequential IDs used by migrated drafts.
local function nextId(self)
    local used={}
    for _,id in ipairs(self.plan.phaseIds) do used[id]=true end
    local id=math.random(0,32767)*65536+math.random(1,65535)
    while id<=W.MAX_PHASES or used[id] or self:book().baselines[baselineKey(self,id)] do
        id=id==W.MAX_PHASE_ID and W.MAX_PHASES+1 or id+1
    end
    return id
end

local function uniqueName(plan,name,skip)
    if not B.validAlias(name) then return false end
    for i,other in ipairs(plan.phaseNames) do
        if i~=skip and other:lower()==name:lower() then return false end
    end
    return true
end

function App:defaultPhaseName()
    local p=self.plan
    if not p.phaseNames or #p.phaseNames>=W.MAX_PHASES then return end
    local i=#p.phaseNames+1
    while not uniqueName(p,"Phase "..i) do i=i+1 end
    return "Phase "..i
end

local function change(self,fn)
    local old=self:storedBody()
    self:edit(fn)
    return old~=self:storedBody()
end

function App:addPhase(name)
    if not self:editable() then return false end
    local default=self:defaultPhaseName()
    if not default then return false end
    name=name==nil and default or B.cleanLabel(name)
    if not uniqueName(self.plan,name) then return false end
    local id=nextId(self)
    return change(self,function(p)
        local n=#p.phaseNames+1
        p.phaseNames[n],p.phaseIds[n],p.active=name,id,n
        p.pages[n]=starterPage(p.boss,p.small,n)
    end)
end

function App:renamePhase(name)
    local p=self.plan
    if not self:editable() or not p.phaseNames then return false end
    name=B.cleanLabel(name)
    if not uniqueName(p,name,p.active) or name==p.phaseNames[p.active] then return false end
    return change(self,function(plan) plan.phaseNames[plan.active]=name end)
end

function App:deletePhase()
    local p=self.plan
    if not self:editable() or not p.phaseNames or #p.phaseNames==1 then return false end
    return change(self,function(plan)
        local i=plan.active
        table.remove(plan.phaseNames,i)
        table.remove(plan.phaseIds,i)
        table.remove(plan.pages,i)
        for n=i,#plan.phaseNames do plan.pages[n].phase=n end
        padPages(plan)
        plan.active=math.min(i,#plan.phaseNames)
    end)
end

local function copyPage(page,boss,phase)
    local copy=B.copy(page)
    if boss then copy.boss,copy.phase,copy.custom=boss,phase,true end
    return copy
end

function App:copyToNext()
    local p=self.plan
    if not self:editable() or (p.boss and not p.phaseNames)
        or p.active>=(p.phaseNames and W.MAX_PHASES or B.PHASES) then return false end
    local name,id
    if p.phaseNames and p.active==#p.phaseNames then
        name,id=self:defaultPhaseName(),nextId(self)
    end
    return change(self,function(plan,page)
        local n=plan.active+1
        if name then plan.phaseNames[n],plan.phaseIds[n]=name,id end
        plan.pages[n],plan.active=copyPage(page,plan.boss,n),n
    end)
end

local function snapshot(plan,page)
    -- Compare contents independently of phase number, ID and display name.
    local base={boss=plan.boss,small=plan.small,active=1,pages={copyPage(page,plan.boss,1)}}
    if plan.boss then base.phaseNames,base.phaseIds={"Phase 1"},{1} end
    for i=2,B.PHASES do base.pages[i]=B.empty(1,plan.boss,plan.boss and i) end
    return W.encode(base)
end

EC.RaidSetup.snapshot=snapshot

local function baseline(self)
    local key=baselineKey(self)
    local saves=self:book().baselines
    local source=saves[key]
    if type(source)~="string" then return end
    if source~=self.baselineSource or key~=self.baselineKey then
        local plan=self.plan
        local p,compact=W.decode(source)
        self.baselinePage=nil
        if p and p.boss==plan.boss and (p.small==true)==(plan.small==true) then
            -- An old save was a snapshot of page 1, even if captured from a
            -- later phase. Preserve that snapshot exactly, including blanks.
            local updated=p.boss and snapshot(p,p.pages[1]) or W.encode(p) or compact
            if updated and updated~=source then
                saves[key]=updated
                source=updated
            end
            self.baselinePage=p.pages[1]
        end
        self.baselineSource,self.baselineKey=source,key
    end
    return self.baselinePage
end

function App:hasBaseline()
    return self:editable() and baseline(self)~=nil
end

function App:layoutActions()
    if not self:editable() then return end
    local p=self.plan
    local page=p.pages[p.active]
    local current=snapshot(p,page)
    local original=p.boss and starterPage(p.boss,p.small,p.active) or B.new(self:book().slot==1).pages[p.active]
    local stored=baseline(self)
    local changed=not stored or current~=snapshot(p,stored)
    local book=self:book()
    local savedName=book.layoutNames[baselineKey(self)]
    local publish=p.boss and (savedName and savedName~=p.phaseNames[p.active]
        or book.savedVariants[p.boss]~=nil and book.savedVariants[p.boss]~=p.small)
    local occupied=#page.tokens>0 or #page.arrows>0 or page.danger~=nil
    local reset=current~=snapshot(p,original)
    local originalOccupied=#original.tokens>0 or #original.arrows>0
    local sameReset=not originalOccupied and page.room==original.room
    local count=p.phaseNames and #p.phaseNames
    return {save=(changed or publish) and current~=nil and (p.boss~=nil or occupied),
        load=changed and stored~=nil,reset=reset and not sameReset,clear=occupied,
        add=count~=nil and count<W.MAX_PHASES,rename=count~=nil,delete=count~=nil and count>1,
        copy=(not p.boss or count~=nil) and p.active<(count and W.MAX_PHASES or B.PHASES)}
end

function App:saveBaseline()
    if not self:editable() then return false end
    if self.window then self.window:cancel() end
    local plan=self.plan
    local body=snapshot(plan,plan.pages[plan.active])
    if not body then return false end
    local db,key=self:book(),baselineKey(self)
    db.baselines[key]=body
    if plan.boss then
        db.layoutNames[key]=plan.phaseNames[plan.active]
        db.savedVariants[plan.boss]=plan.small==true
        EC.LeaderMaps.changed(self,plan.boss)
    end
    self:refresh()
    if self.window then
        self.window:message(plan.boss and self.roster.raid and self.roster.isLeader
            and "Layout saved. This phase will sync with the raid." or "Layout saved.")
    end
    return true
end

function App:loadBaseline()
    if not self:editable() then return false end
    local page=baseline(self)
    if not page then return false end
    local before,body=self.plan,self:storedBody()
    self:edit(function(p) p.pages[p.active]=copyPage(page,p.boss,p.active) end)
    if self.plan~=before and self:storedBody()==body then return false end
    if self.window then
        self.window:message(body==self:storedBody() and "This phase already matches the saved layout."
            or "Layout loaded.")
    end
    return true
end

function App:resetPhase()
    if not self:editable() then return false end
    local before,body=self.plan,self:storedBody()
    self:edit(function(p)
        if p.boss then p.pages[p.active]=starterPage(p.boss,p.small,p.active)
        else p.pages[p.active]=B.new(self:book().slot==1).pages[p.active] end
    end)
    return self.plan==before or self:storedBody()~=body
end
