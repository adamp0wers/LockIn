return function(World,test,eq)
    local function save(c,i,name,x,small)
        local a=c.app
        assert(a:selectBoss(i,small))
        if name~=a.plan.phaseNames[a.plan.active] then assert(a:renamePhase(name)) end
        a:edit(function(_,page) page.tokens[1].x=x end)
        assert(a:saveBaseline())
    end

    local function settle(w,client,boss,timeout)
        for _=1,math.floor((timeout or 10)*10) do
            w:advance(.1)
            local s=client.app.mapShelf
            local m=s and s.maps[boss]
            if m and not m.blank and m.hash==s.hashes[boss] then return m.plan end
        end
        error("no complete member map for "..boss)
    end

    local function large(l)
        local a=l.app
        assert(a:selectBoss(2))
        assert(a:renamePhase("Long"))
        a:edit(function(_,p)
            for i=1,50 do
                p.tokens[#p.tokens+1]={kind="l",x=241,y=42+i*6,text="Position "..i.." spread carefully"}
            end
        end)
        assert(a:saveBaseline())
    end

    test("a cold raid join fills all 13 encounters from saves while drafts, private warnings and notes stay local",function()
        local w=World.new(3,"RAID")
        local l,g,h=w:add(1),w:add(2,{notes={[5]="Member only"},lastView="generic"}),w:add(3)
        local view=g:cmd()
        local original=g.app:storedBody()
        assert(not view.waiting:IsVisible() and view.inspect and not view.editing and view.mode=="map")
        l.app.db.notes[5]="Private notes"
        l.app.db.warnings={[5]="Private warning"}
        for i=1,13 do save(l,i,"Saved "..i,i*20+110,i==5 or i==11) end
        local a=l.app
        a:selectBoss(5,true)
        assert(a:renamePhase("Draft title"))
        a:edit(function(_,page)
            page.tokens[1].x=599
            page.tokens[3]={kind="p",name="Private Player",x=215,y=198,class=5}
        end)
        assert(a:addPhase("Never saved"))
        assert(a:addPhase("Second save"))
        assert(a:saveBaseline())
        a:selectBoss(5,false)
        assert(a:renamePhase("Secret normal"))
        local body=a:storedBody()
        settle(w,h,13,22)
        for i=1,13 do
            view:navigate("map",i)
            eq(view.boss,i)
            eq(view.small,i==5 or i==11)
            eq(view.inspect.phaseNames[1],"Saved "..i)
            eq(view.canvas.page.tokens[1].x,i*20+110)
            eq(view.action.caption:GetText(),"Leader")
            assert(not view.toolbar:IsVisible() and not view.addPhase:IsVisible() and not view.back:IsVisible())
        end
        view:navigate("map",5)
        eq(#view.inspect.phaseIds,2)
        eq(view.inspect.phaseNames[2],"Second save")
        view.phaseTabs[2]:click()
        eq(view.mapPhase,2) eq(h.app.mapShelf.maps[5].plan.active,1)
        eq(g.app.mapShelf.maps[5].plan.active,1)
        eq(a:storedBody(),body) eq(g.app:storedBody(),original)
        eq(g.app.db.notes[5],"Member only") eq(g.app.db.warnings,nil)
        eq(next(g.app.db.hyjal),nil) eq(next(g.app.db.baselines),nil)
        eq(h.app.window,nil) eq(h.app.net.remote,nil) eq(l.app.net.out,nil)
        eq(g.app.net.remote,nil) eq(g.app.review,nil)
        assert(not g.app:editable() and not g.app:saveBaseline())
        for _,p in ipairs(w.messages) do
            assert(p.data:match("^[QMB]b1") and #p.data<=g.EC.Wire.PACKET)
            assert(not p.data:find("Private",1,true))
            assert(not p.data:find(l.EC.Wire.packText("Draft title"),1,true))
        end
        eq(w.overBudget,nil)
    end)

    test("a pre-upgrade checkpoint survives an unsaved alternate switch and a later phase rename",function()
        local solo=World.new(1,"SOLO"):add(1)
        save(solo,11,"Previously saved",288,true)
        solo.app:selectBoss(11,false)
        local db=solo.app.db
        db.layoutNames,db.savedVariants=nil,nil
        local w=World.new(2,"RAID")
        local l,g=w:add(1,db),w:add(2)
        l.app:selectBoss(11,true)
        assert(l.app:renamePhase("Private rename"))
        l.app:selectBoss(11,false)
        local received=settle(w,g,11)
        assert(received.small)
        eq(received.phaseNames[1],"Previously saved")
        eq(received.pages[1].tokens[1].x,288)
        eq(l.app.plan.small,false)
    end)

    test("a late reload, another save, independent phase selection, deletion and undo work without a live session",function()
        local w=World.new(3,"RAID")
        local l=w:add(1)
        save(l,1,"Take one",202)
        local a=l.app
        assert(a:addPhase("Spread"))
        assert(a:saveBaseline())
        w:advance(7)
        local g=w:add(2,{autoOpen=false})
        local v=g:cmd()
        settle(w,g,1)
        eq(#v.inspect.phaseIds,2)
        v.phaseTabs[2]:click()
        local selected=v.inspect.phaseIds[2]
        a:phase(1)
        a:edit(function(_,p) p.tokens[1].x=450 end)
        assert(a:renamePhase("Kite"))
        w:advance(3)
        eq(v.inspect.phaseNames[1],"Take one")
        eq(v.inspect.pages[1].tokens[1].x,202)
        assert(a:saveBaseline())
        w:advance(2)
        eq(v.inspect.phaseNames[1],"Kite") eq(v.inspect.pages[1].tokens[1].x,450)
        eq(v.mapPhase,2)
        assert(a:deletePhase())
        w:advance(2)
        eq(#v.inspect.phaseIds,1) eq(v.inspect.phaseIds[1],selected)
        a:history(false)
        w:advance(2)
        eq(#v.inspect.phaseIds,2) eq(v.mapPhase,2)
        eq(v.inspect.phaseIds[2],selected)
        eq(a.plan.active,1)
        eq(a.net.out,nil)
        local h=w:add(3)
        settle(w,h,1)
        eq(h.app.window,nil)
        eq(h.app.mapShelf.maps[1].plan.pages[1].tokens[1].x,450)
        eq(w.overBudget,nil)
    end)

    test("a missing middle chunk repairs once and incomplete data never replaces a previous full layout",function()
        local w=World.new(4,"RAID")
        local l,g,h=w:add(1),w:add(2),w:add(3)
        save(l,2,"Before",238)
        local v=g:cmd()
        v:navigate("map",2)
        settle(w,g,2)
        local old=v.inspect
        local lost,repair=false,0
        w.onSend=function(packet)
            if packet.data:match("^Bb102:%x+:2:") and not lost then
                packet.drop=2 lost=true
            elseif packet.data:match("^Bb102:%x+:1:") then
                packet.arrival=w.now+.6
            elseif packet.data:match("^Qb1%d+:%d+") then repair=repair+1 end
        end
        large(l)
        w:advance(4)
        assert(lost) eq(v.inspect,old)
        local id=v.inspect.phaseIds[1]
        for n=1,300 do
            w:advance(.1)
            if v.inspect~=old then break end
            eq(v.inspect.phaseNames[1],"Before")
        end
        assert(repair>0 and repair<=3)
        eq(v.inspect.phaseNames[1],"Long")
        eq(v.inspect.phaseIds[1],id) eq(#v.inspect.pages[1].tokens,51)
        eq(h.app.mapShelf.maps[2].plan.phaseNames[1],"Long")
        w:advance(6)
        local sent=0
        for _,m in ipairs(w.messages) do
            if m.data:match("^Bb102:%x+:3:") then sent=sent+1 end
        end
        eq(sent,1,"repair resent the entire suffix")
        eq(w.overBudget,nil)
    end)

    test("members reject spoofed or stale libraries and release all received maps when the leader changes",function()
        local w=World.new(4,"RAID")
        local l,g,h=w:add(1),w:add(2),w:add(3)
        save(l,1,"First lead",227)
        local v=g:cmd()
        settle(w,g,1)
        local function inject(data,id)
            g:event("CHAT_MSG_ADDON",g.prefix,data,"RAID",w.roster[id].full)
        end
        local first=w.messages[1].data
        local now=g.env.GetServerTime()
        local fake="Mb1"..now.."999:"..string.rep("00000131",13)
        inject(fake,3)
        inject(fake.."bad",1)
        inject("Mb1"..(now-120).."999:"..string.rep("00000131",13),1)
        inject("Bb101:ff:0:499:garbage",1)
        eq(v.inspect.phaseNames[1],"First lead")
        save(l,1,"Revised",213)
        w:advance(2)
        inject(first,1)
        eq(v.inspect.phaseNames[1],"Revised")
        w.leader=3
        inject(fake,1)
        eq(v.inspect.phaseNames[1],"Revised")
        w:notify("PARTY_LEADER_CHANGED")
        eq(v.inspect.phaseNames[1],"Phase 1")
        assert(h.app:editable())
        save(h,1,"New lead",321)
        w:advance(2)
        inject(first,1)
        eq(v.inspect.phaseNames[1],"New lead")
        eq(v.canvas.page.tokens[1].x,321)
        w.mode="SOLO"
        w:notify("GROUP_LEFT")
        eq(g.app.mapShelf,nil)
        assert(v.editing and not v.inspect)
        assert(v.canvas.page.tokens[1].x~=321)
        eq(next(g.app.db.baselines),nil)
    end)

    test("assistants can browse and switch to their own drafts, then edit live without publishing their personal plan",function()
        local w=World.new(3,"RAID")
        local l,a=w:add(1),w:add(2)
        w:assistant(2,true)
        w:advance(.15)
        local v=a:cmd("map")
        save(l,1,"Leader",270)
        settle(w,a,1)
        eq(v.inspect.phaseNames[1],"Leader")
        assert(not v.editing)
        local function choose(text)
            v.more:click()
            for _,r in ipairs(v.drop.rows) do if r:IsVisible() and r.caption:GetText()==text then r:click() return end end
            error("no "..text)
        end
        choose("Open my drafts")
        assert(v.editing and not v.inspect)
        save(a,1,"Personal",210)
        choose("Browse leader maps")
        eq(v.inspect.phaseNames[1],"Leader")
        l:cmd("live")
        w:advance(2)
        assert(a.app.coedit and v.editing and not v.inspect)
        eq(a.app.plan.phaseNames[1],"Leader")
        eq(l.app.plan.phaseNames[1],"Leader")
        l:cmd("stop")
        w:advance(1)
        eq(a.app.plan.phaseNames[1],"Personal")
    end)

    test("switching from a saved preview to live keeps start, join and return separate from browsing",function()
        local w=World.new(3,"RAID")
        local l,g,h=w:add(1),w:add(2,{autoOpen=false}),w:add(3,{autoOpen=false})
        save(l,1,"Saved",180)
        local v=g:cmd()
        settle(w,h,1)
        local app=l.app
        l:cmd("map"):navigate("map",2)
        assert(app:renamePhase("Live only"))
        app:toggleLive()
        w:advance(2)
        eq(h.app.window,nil)
        assert(v.follow and not v.inspect and not v.editing)
        eq(v.boss,2) eq(v.canvas.page,g.app.net.remote.plan.pages[1])
        v:navigate("map",1)
        eq(v.inspect.phaseNames[1],"Saved")
        assert(v.back:IsVisible())
        eq(app.plan.boss,2)
        v.back:click()
        eq(v.boss,2)
        eq(v.canvas.page,g.app.net.remote.plan.pages[1])
        eq(w.overBudget,nil)
    end)

    test("layout delivery respects channel, encounter lockdown, throttle and missing or outdated addons",function()
        for _,mode in ipairs({"RAID","PARTY","INSTANCE_CHAT"}) do
            local w=World.new(3,mode)
            w.instanceRaid=mode=="INSTANCE_CHAT"
            local l,g=w:add(1),w:add(2)
            w:lock(true)
            save(l,1,"On resume",192)
            w:advance(15,.25)
            eq(#w.messages,0)
            w:lock(false)
            w.forced=3
            w:advance(16)
            if mode=="PARTY" then
                eq(#w.messages,0)
                eq(g.app.mapShelf,nil)
                assert(g:cmd().inspect)
            else
                eq(g.app.mapShelf.maps[1].plan.phaseNames[1],"On resume")
                eq(l.app.net.throttleCount,1)
                for _,m in ipairs(w.messages) do eq(m.channel,mode) end
            end
            eq(w.overBudget,nil)
        end
        local w=World.new(2,"RAID")
        local c=w:add(2)
        local v=c:cmd()
        w:advance(100,.25)
        eq(#w.messages,4)
        assert(v.inspect and not v.waiting:IsVisible())
        eq(v.action.caption:GetText(),"Starter")
        local l=w:add(1)
        save(l,1,"Now online",319)
        settle(w,c,1)
        eq(v.canvas.page.tokens[1].x,319)
    end)

    test("forty simultaneous logins share one library stream and stay silent after sync",function()
        local w=World.new(40,"RAID")
        local l=w:add(1)
        save(l,4,"Shared",295)
        for i=2,40 do w:add(i) end
        w.latency=.12
        w:advance(12,.1)
        for i=2,40 do
            local client=w.clients[i]
            eq(client.app.mapShelf.maps[4].plan.phaseNames[1],"Shared")
            eq(client.app.net.remote,nil)
            eq(client.app.window,nil)
        end
        eq(#w.messages,3)
        w:advance(60,.25)
        eq(#w.messages,3)
        eq(w.overBudget,nil)
    end)

    test("reloading mid-presentation receives both the current live plan and the older saved maps",function()
        local w=World.new(3,"RAID")
        local l,g=w:add(1),w:add(2)
        save(l,3,"Saved elsewhere",244)
        l:cmd("map"):navigate("map",2)
        l.app:toggleLive()
        w:advance(16)
        local h=w:add(3)
        local plan=settle(w,h,3,14)
        eq(plan.phaseNames[1],"Saved elsewhere")
        eq(h.app.net.remote.plan.boss,2)
        local v=h.app.window
        assert(v.follow and not v.inspect)
        v:navigate("map",3)
        eq(v.inspect.phaseNames[1],"Saved elsewhere")
        eq(g.app.window.boss,2)
        v.frame:Hide()
        w.leader=2
        w:notify("PARTY_LEADER_CHANGED")
        eq(v.libraryShelf,nil) eq(v.inspect,nil)
        eq(w.overBudget,nil)
    end)
end
