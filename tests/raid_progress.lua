-- Use the actual picker and the WoW event driver. Keep the expected ID and
-- lock-dialog orders independent of the addon's encounter catalog.
return function(World,test,eq)
    local ids={3337,3344,3339,3340,3338,3345,3346,3341,3342,3343,3347,3348,3349}
    local lockNames={
        "Bandalar, Summit Guardian","Old Gloomlurker","Time-Lost Battalion",
        "Sylvestris and Stormwraith","Priestess of the Eclipse","The Restoration of Ala'ro",
        "Tracker Stillwind","Ancient of Decay","Gharalis the Abyssal","Kathris the Haunted",
        "Council of Thorns","Nythus the Dreambound","The Wild King",
    }

    local function fixture()
        local w=World.new(2,"RAID")
        local c=w:add(1)
        local state={map=2981,kind="raid",difficulty=9,personal={},queries={}}
        local env=c.env
        env.IsInInstance=function() return state.kind~="none",state.kind end
        env.GetInstanceInfo=function()
            return "Hyjal Summit",state.kind,state.difficulty,"Raid",20,0,false,state.map,20
        end
        env.C_RaidLocks={IsEncounterComplete=function(map,id,difficulty)
            state.queries[#state.queries+1]={map,id,difficulty}
            return state.personal[id]==true
        end}
        env.GetInstanceLockTimeRemaining=function()
            if not state.lock then return 0,false,0,0 end
            return state.timer or 60,state.extending==true,#state.lock,state.kills or 0
        end
        env.GetInstanceLockTimeRemainingEncounter=function(i)
            local row=state.lock[i]
            return row[1],"boss icon",row[2],row[3] or false
        end
        c:event("PLAYER_ENTERING_WORLD")
        w:advance(.4)
        local win=c:cmd("map")
        return w,c,win,state
    end

    local function open(win)
        if win.picker and win.picker:IsShown() then win.picker.close:click() end
        win.bossPick:click()
        assert(win.picker:IsVisible())
        return win.picker
    end

    local function checkStrike(line,label,center)
        if not line:IsShown() then return end
        local len=math.min(label:GetWidth(),label:GetUnboundedStringWidth())
        local x,y=line:GetCenter()
        local tx,ty=label:GetCenter()
        if not center then tx=tx-(label:GetWidth()-len)/2 end
        assert(math.abs(x-tx)<1 and math.abs(y-ty)<=1.01,"Strike misses the name")
        assert(line:GetWidth()>=len and line:GetWidth()<len+8,"Strike should follow the fitted text")
        assert(not line.mouse and not line.ink.mouse,"Strike blocks opening a defeated encounter")
    end
    local function check(d,defeated,count)
        local seen=0
        for _,row in ipairs(d.rows) do
            if row:IsVisible() then
                seen=seen+1
                eq(row.defeated:IsShown(),defeated[row.item.index]==true,d.mode.." strike for "..row.item.name)
                checkStrike(row.defeated,row.caption,d.mode=="gallery")
            end
        end
        assert(seen>0,"no visible encounters")
        if d.mode=="spotlight" then
            assert(d.hero:IsVisible())
            local item=d.items[d.selected]
            eq(d.hero.defeated:IsShown(),defeated[item.index]==true,"spotlight for "..item.name)
            checkStrike(d.hero.defeated,d.hero.title,true)
        end
        if count then
            local label=d.raidCount:GetText():gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
            assert(d.raidCount:IsVisible() and label:match("%f[%d]"..count.."%f[%D]"),
                "expected raid count "..count.." in "..label)
        elseif count==false then
            assert(not d.raidCount:IsVisible() or d.raidCount:GetText()=="","unknown progress presented as a count")
        end
    end

    test("the picker requests all thirteen dungeon encounter IDs on this map and difficulty",function()
        local w,c,win,s=fixture()
        local original=c.app:storedBody()
        s.personal={[3344]=true,[3338]=true,[3349]=true}
        s.queries={}
        local d=open(win)
        eq(#d.items,13)
        local seen={}
        for _,args in ipairs(s.queries) do
            eq(args[1],2981)
            eq(args[3],s.difficulty)
            seen[args[2]]=true
        end
        for i,id in ipairs(ids) do
            eq(d.items[i].encounterID,id)
            assert(seen[id],"missing dungeon encounter "..id)
        end
        local dead={[2]=true,[5]=true,[13]=true}
        for _,mode in ipairs({"gallery","list","spotlight"}) do
            d.tabs[mode]:click()
            check(d,dead,3)
            d.rows[5]:invoke("OnEnter")
            check(d,dead)
            d.rows[1]:invoke("OnEnter")
            check(d,dead)
            d.search:SetText("Gloomlurker")
            eq(d.items[1].index,5)
            check(d,dead)
            d.search:SetText("9")
            eq(d.items[1].index,9)
            check(d,dead)
            d.search:SetText("")
        end
        eq(c.app:storedBody(),original)
        s.personal={[3341]=true}
        check(open(win),{[8]=true},1)
    end)

    test("an incoming instance lock resolves names and overrides conflicting personal kills",function()
        local w,c,win,s=fixture()
        s.personal={[3344]=true,[3349]=true}
        local d=open(win)
        check(d,{[2]=true,[13]=true},2)
        s.lock={}
        for i,name in ipairs(lockNames) do
            s.lock[i]={name,i==1 or i==4 or i==5 or i==6,i==2}
        end
        s.kills=4
        c:event("INSTANCE_LOCK_START")
        w:advance(.5)
        check(d,{[1]=true,[4]=true,[8]=true,[9]=true},4)
        d.tabs.spotlight:click()
        d.rows[8]:invoke("OnEnter")
        check(d,{[1]=true,[4]=true,[8]=true,[9]=true})
        s.lock[5][2],s.lock[7][2]=false,true
        c:event("INSTANCE_LOCK_WARNING")
        w:advance(.5)
        check(d,{[1]=true,[4]=true,[9]=true,[10]=true},4)
        s.lock=nil
        s.personal={[3339]=true}
        c:event("INSTANCE_LOCK_STOP")
        w:advance(.5)
        check(d,{[1]=true,[4]=true,[9]=true,[10]=true},4)
        c:event("PLAYER_ENTERING_WORLD")
        w:advance(.5)
        check(d,{[3]=true},1)
        s.extending,s.lock,s.kills=true,{{"The Wild King",true}},1
        c:event("INSTANCE_LOCK_START")
        w:advance(.5)
        check(d,{[3]=true},1)
        s.personal={[3344]=true,[3349]=true}
        c:event("UPDATE_INSTANCE_INFO")
        w:advance(.5)
        check(d,{[2]=true,[13]=true},2)
    end)

    test("aggregate counts alone cannot mark the first bosses or turn loot ineligibility into kills",function()
        local w,c,win,s=fixture()
        c.env.C_RaidLocks=nil
        s.lock={{"Unknown encounter",true},{"Another unknown encounter",true}}
        s.kills=2
        local d=open(win)
        check(d,{},false)
        s.lock={{"Unknown encounter",true},{"The Wild King",false},{"Old Gloomlurker",World.secret}}
        c:event("INSTANCE_LOCK_START")
        w:advance(.5)
        check(d,{},false)
        s.lock[2][2]=true
        c:event("INSTANCE_LOCK_WARNING")
        w:advance(.5)
        check(d,{[13]=true},1)
        s.lock={{"Ancient of Decay",false,true},{"Old Gloomlurker",false,true},{"The Wild King",true}}
        s.kills=1
        c:event("INSTANCE_LOCK_START")
        w:advance(.5)
        check(d,{[13]=true},1)
    end)

    test("a saved raid can fill unknown results only for an active matching lock",function()
        local w,c,win,s=fixture()
        local env=c.env
        local slots={
            {409,9,100,true,true},       -- unrelated map
            {2981,10,100,true,true},     -- different difficulty
            {2981,9,0,true,true},        -- expired
            {2981,9,100,false,true},     -- unlocked
            {2981,9,100,true,false},     -- not a raid
        }
        env.GetNumSavedInstances=function() return #slots end
        env.GetSavedInstanceInfo=function(i)
            local a=slots[i]
            return "Hyjal Summit",123+i,a[3],a[2],a[4],false,0,a[5],20,"Raid",3,2,false,a[1]
        end
        env.GetSavedInstanceEncounterInfo=function(slot,i)
            if slot~=6 then return lockNames[13],"texture",true end
            return lockNames[i],"texture",i~=3
        end
        env.C_RaidLocks=nil
        local d=open(win)
        check(d,{},false)
        slots[6]={2981,9,100,true,true}
        c:event("UPDATE_INSTANCE_INFO")
        w:advance(.5)
        check(d,{[1]=true,[5]=true},2)
        env.C_RaidLocks={IsEncounterComplete=function(_,id)
            if id==3337 then return false end
            if id==3339 then return true end
        end}
        c:event("UPDATE_INSTANCE_INFO")
        w:advance(.5)
        check(d,{[3]=true,[5]=true},2)
    end)

    test("a real pull supersedes stale completion data for this difficulty",function()
        local w,c,win,s=fixture()
        s.personal={[3338]=true}
        local d=open(win)
        check(d,{[5]=true},1)
        c:event("ENCOUNTER_START",3338,"Old Gloomlurker",s.difficulty,20)
        w:advance(.5)
        check(d,{},0)
        c:event("ENCOUNTER_END",3338,"Old Gloomlurker",s.difficulty,20,0,{})
        w:advance(.5)
        check(d,{},0)
        s.personal={}
        c:event("ENCOUNTER_END",3338,"Old Gloomlurker",s.difficulty,20,1,{})
        c:event("UPDATE_INSTANCE_INFO")
        w:advance(.5)
        check(d,{[5]=true},1)
        s.difficulty=s.difficulty+1
        c:event("UPDATE_INSTANCE_INFO")
        w:advance(.5)
        check(d,{},0)
    end)

    test("confirmed kills are deduplicated for this visit and cleared on re-entry",function()
        local w,c,win,s=fixture()
        c.env.C_RaidLocks=nil
        c.env.GetInstanceLockTimeRemaining=nil
        c.env.GetInstanceLockTimeRemainingEncounter=nil
        local d=open(win)
        c:event("ENCOUNTER_END",3337,lockNames[1],s.difficulty,20,0,{})
        c:event("ENCOUNTER_END",3344,"Ancient of Decay",s.difficulty+1,20,1,{})
        c:event("ENCOUNTER_END",3345,"Gharalis the Abyssal",s.difficulty,20,0,{})
        c:event("ENCOUNTER_END",3345,"Gharalis the Abyssal",s.difficulty,20,World.secret,{})
        c:event("BOSS_KILL",99999,"Unrelated encounter")
        w:advance(.5)
        check(d,{},false)
        c:event("ENCOUNTER_END",3338,"Old Gloomlurker",s.difficulty,20,1,{})
        w:advance(.5)
        check(d,{[5]=true},1)
        c:event("BOSS_KILL",3338,"Old Gloomlurker")
        c:event("BOSS_KILL",3342,"Localized boss name")
        w:advance(.5)
        check(d,{[5]=true,[9]=true},2)
        d.close:click()
        c:event("BOSS_KILL",3348,"Nythus the Dreambound")
        w:advance(.5)
        d=open(win)
        check(d,{[5]=true,[9]=true,[12]=true},3)
        c:event("PLAYER_ENTERING_WORLD")
        w:advance(.5)
        check(d,{},false)
    end)

    test("wrong instances and reused encounter indexes cannot inherit Hyjal completion badges",function()
        local w,c,win,s=fixture()
        s.personal={[3337]=true}
        local d=open(win)
        check(d,{[1]=true},1)
        for _,where in ipairs({{409,"raid"},{2981,"party"},{0,"none"}}) do
            s.map,s.kind=where[1],where[2]
            c:event("PLAYER_ENTERING_WORLD")
            c:event("BOSS_KILL",3337,lockNames[1])
            c:event("ENCOUNTER_END",3342,lockNames[6],s.difficulty,20,1,{})
            w:advance(.5)
            check(d,{},false)
            d=open(win)
            check(d,{},false)
        end
        s.map,s.kind=2981,"raid"
        c:event("PLAYER_ENTERING_WORLD")
        w:advance(.5)
        check(d,{[1]=true},1)
        c.EC.Catalog.register({id="other",name="Other raid",mapID=409,open=function() end,
            items={{index=1,name="Other sentinel",encounterID=3337}}})
        d=open(win)
        d.raidButton:click()
        d.raidMenu.buttons[3]:click()
        d.search:SetText("Other sentinel")
        eq(#d.items,1)
        eq(d.items[1].raid.id,"other")
        check(d,{},false)
        d.tabs.spotlight:click()
        check(d,{},false)
    end)

    test("missing, secret or failing encounter APIs cannot fabricate defeated bosses",function()
        local w,c,win,s=fixture()
        local e=c.env
        local function blocked() error("restricted") end
        local function secret() return World.secret end
        local info=e.GetInstanceInfo
        local d=open(win)
        s.personal={[3337]=true}
        for _,field in ipairs({"map","difficulty","kind"}) do
            local old=s[field]
            s[field]=World.secret
            c:event("PLAYER_ENTERING_WORLD")
            w:advance(.5)
            check(d,{},false)
            s[field]=old
        end
        for _,f in ipairs({blocked,secret}) do
            e.C_RaidLocks.IsEncounterComplete=f
            e.GetInstanceLockTimeRemaining=f
            e.GetInstanceLockTimeRemainingEncounter=f
            c:event("UPDATE_INSTANCE_INFO")
            c:event("BOSS_KILL",World.secret,World.secret)
            c:event("ENCOUNTER_END",World.secret,World.secret,World.secret,20,World.secret,{})
            w:advance(.5)
            check(d,{},false)
            e.GetInstanceLockTimeRemaining=function() return 60,false,13,7 end
            check(open(win),{},false)
            e.GetInstanceInfo=f
            c:event("PLAYER_ENTERING_WORLD")
            w:advance(.5)
            check(open(win),{},false)
            e.GetInstanceInfo=info
        end
        e.GetInstanceInfo,e.IsInInstance,e.C_RaidLocks=nil,nil,nil
        e.GetInstanceLockTimeRemaining,e.GetInstanceLockTimeRemainingEncounter=nil,nil
        c:event("PLAYER_ENTERING_WORLD")
        w:advance(.5)
        check(open(win),{},false)
    end)
end
