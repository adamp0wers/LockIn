-- Exercise the map and its pinned briefing through the same controls as a player.
return function(test,World,eq,matches)
    local function inside(child,frame)
        local x,y,w,h=child:box()
        local left,top,width,height=frame:box()
        return w>0 and h>0 and x>=left-1 and y>=top-1
            and x+w<=left+width+1 and y+h<=top+height+1
    end

    local function checkHeader(c,win,crowded)
        local caption=win.bossPick.caption
        local fullName=c.EC.Hyjal.encounters[win.boss].n
        if crowded and win.showBriefing:IsVisible() and caption:GetText()~=fullName then
            local prefix=caption:GetText():match("^(.+)…$")
            assert(prefix and fullName:find(prefix,1,true)==1,"missing compact boss title")
        else
            eq(caption:GetText(),fullName)
        end
        assert(caption:GetUnboundedStringWidth()<=caption:GetWidth()+1,
            "boss name clipped: "..caption:GetText())
        assert(inside(win.frame,c.env.UIParent),"workspace extends beyond the screen")
        local controls={}
        for _,button in ipairs(c.widgets) do
            if button.kind=="Button" and button:GetParent()==win.header and button:IsVisible() then
                local name=button.ecName or button.caption:GetText()
                assert(inside(button,win.header),name.." outside the header")
                local x,y,w,h=button:box()
                for _,prior in ipairs(controls) do
                    local dx=math.min(x+w,prior.right)-math.max(x,prior.x)
                    local dy=math.min(y+h,prior.bottom)-math.max(y,prior.y)
                    assert(dx<.1 or dy<.1,name.." overlaps "..prior.name)
                end
                controls[#controls+1]={name=name,x=x,y=y,right=x+w,bottom=y+h}
            end
        end
    end

    local function pinned(win,boss)
        eq(win.mode,"map")
        eq(win.boss,boss)
        local panel=win.briefingFrame
        local map=win.canvas.surface
        eq(win.briefing.index,boss,"briefing did not follow the chosen map")
        eq(not not win.briefing.small,not not win.small,"wrong tank setup in briefing")
        assert(panel:IsVisible() and map:IsVisible(),"briefing and map must both be visible")
        assert(inside(panel,win.frame) and inside(map,win.frame),"panel or map clipped")
        local x,_,w=panel:box()
        local mx,_,mw=map:box()
        assert(x+w<=mx+1 or mx+mw<=x+1,"briefing covers the map")
        for _,tab in pairs(win.briefing.tabs) do
            assert(tab:IsVisible() and inside(tab,panel),"briefing tab outside panel")
        end
    end

    local function selectBoss(win,index)
        win.bossPick:click()
        local choices=win.drop.rows
        for i=1,13 do
            assert(choices[i]:IsVisible() and inside(choices[i],win.frame),"boss "..i.." must be reachable")
        end
        choices[index]:click()
        assert(not win.drop:IsVisible())
        pinned(win,index)
    end

    local function tab(win,name)
        win.briefing.tabs[name]:click()
        eq(win.briefing.tab,name)
    end

    local function checkPage(win)
        local side,frame=win.briefing,win.briefingFrame
        local function fits(widget)
            local title=widget.ecName or widget:GetText() or widget.kind
            assert(widget:IsVisible() and inside(widget,frame),"outside briefing: "..title)
            if widget.kind=="FontString" then
                assert(widget:GetUnboundedStringWidth()<=widget:GetWidth()+1,"clipped in briefing: "..title)
            end
        end
        for _,pool in pairs(side.pool) do
            for i=1,pool.used do fits(pool[i]) end
        end
        for _,widget in ipairs({side.pagePrev,side.pageNext,side.pageLabel}) do
            eq(widget:IsVisible(),side.pageCount>1,"briefing page controls")
            if side.pageCount>1 then fits(widget) end
        end
        eq(side.beforePull:IsVisible(),side.tab=="moves","Before pull visibility")
        local warning=false
        for _,row in ipairs(side.pages[side.page]) do
            if row.warning then warning=true end
        end
        for _,button in ipairs({side.editWarning,side.copyWarning}) do
            eq(button:IsVisible(),warning,"raid warning control visibility")
            if warning then
                fits(button)
                fits(button.caption)
            end
        end
        eq(side.adviceTitle:IsVisible(),side.tab=="notes","Positioning visibility")
        eq(side.notePrivacy:IsVisible(),side.tab=="notes","personal note privacy hint")
        if side.tab=="notes" then
            local lines={}
            for _,widget in ipairs({side.adviceTitle,side.notes,side.editNote,side.noteFill,side.notePrivacy}) do
                fits(widget)
            end
            eq(side.notePrivacy:GetText(),"Only you can see these notes.")
            local loot,_,width=side.tabs.loot:box()
            local notes=side.tabs.notes:box()
            assert(loot+width<notes,"private notes should be to the right of Loot")
            eq(side.tabs.notes.caption:GetText(),"Private notes")
            local _,boxTop=side.notes:box()
            for i,line in ipairs(side.adviceLines) do
                fits(line)
                local _,y,_,h=line:box()
                assert(y+h<boxTop,"positioning text covers private notes")
                lines[i]=line:GetText()
            end
            eq(table.concat(lines," "),side.adviceText,"rendered positioning text")
            for i=#side.adviceLines+1,side.pool.body.used do
                assert(inside(side.pool.body[i],side.notes),"text outside the private note box")
            end
        else
            eq(#side.adviceLines,0,"stale positioning lines")
        end
    end

    -- Read the rendered lines, including subsequent pages. The currently
    -- selected page may be remembered when moving between tabs.
    local function readTab(win,name)
        tab(win,name)
        local side=win.briefing
        for page=side.page,2,-1 do side.pagePrev:click() end
        local words,links,personal,titles={},{},{},{}
        for page=1,side.pageCount do
            eq(side.page,page)
            checkPage(win)
            for _,size in ipairs({14,15,16}) do
                local pool=side.pool[size]
                for i=1,pool.used do titles[pool[i]:GetText()]=true end
            end
            local body=side.pool.body
            for i=1,body.used do
                local line=body[i]
                words[#words+1]=line:GetText()
                if name=="notes" and i>#side.adviceLines then personal[#personal+1]=line:GetText() end
            end
            for i=1,side.iconCount do
                local icon=side.icons[i]
                assert(icon:IsVisible() and inside(icon,win.briefingFrame),icon.entry.label)
                links[icon.entry.target]=true
            end
            if page<side.pageCount then side.pageNext:click() end
        end
        return table.concat(words," "):gsub("%s+"," "),links,personal,titles
    end

    local function checkContent(win,H,boss,small)
        local b=H.encounters[boss]
        local active=small and b.small or b
        local side=win.briefing
        eq(table.concat(side.prep," "),active.prep,b.n.." before pull")
        local moves,links,_,titles=readTab(win,"moves")
        assert(moves:find(active.prep,1,true),b.n.." missing Before pull")
        assert(side.pageCount<=3,b.n.." excessive ability pagination")
        for _,row in ipairs(b.moves) do
            assert(titles[row[1]],b.n.." missing heading "..row[1])
            if row[2] then
                local detail=active.changes and active.changes[row[1]] or row[2]
                assert(moves:find(detail,1,true),b.n.." / "..row[1])
                assert(links[H.spellIndex[b.slug][row[1]].target],"missing link for "..row[1])
            end
        end
        local roles,_,_,roleNames=readTab(win,"roles")
        eq(side.pageCount,1,b.n.." split roles")
        assert(roleNames.Tanks and roleNames.Healers and roleNames.DPS,b.n.." missing role section")
        for _,role in ipairs(active.roles) do
            for _,line in ipairs(role) do assert(roles:find(line,1,true),b.n.." / "..line) end
        end
        local calls,_,_,callNames=readTab(win,"calls")
        eq(side.pageCount,1,b.n.." split quick calls")
        for _,row in ipairs(active.calls) do
            assert(callNames[row[1]] and calls:find(row[2],1,true),b.n.." / "..row[1])
        end
        assert(callNames["Raid warning"])
        assert(calls:find(active.rw,1,true),b.n.." raid warning")
        side.editWarning:click()
        eq(win.multiInput:GetText(),active.rw)
        win.dialogCancel:click()
        side.copyWarning:click()
        eq(win.multiInput:GetText(),"/rw "..active.rw)
        win.dialogCancel:click()
    end

    local function livePair()
        local w=World.new(2,"RAID")
        w.latency=.065
        local l,g=w:add(1),w:add(2,nil,{960,600})
        local u=l:cmd("live")
        w:advance(1.5)
        matches(l,g)
        local v=g.app.window
        pinned(u,1)
        pinned(v,1)
        return w,l,g,u,v
    end

    test("all 15 setups and their custom phases fit both briefing sizes with full private notes",function()
        local w,l,g,u,v=livePair()
        local H=l.EC.Hyjal
        local assignments={}
        for i=1,28 do assignments[i]=string.format("Team %02d north",i) end
        local prefix=table.concat(assignments,"\n").."\n"
        local word=string.rep("W",512-#prefix-5)
        local long=prefix..word.."\nLast"
        eq(#long,512)
        local count=0
        for boss,room in ipairs(H.roomPlans) do
            l.app.db.notes[boss],g.app.db.notes[boss]=long,long
            for which=1,room.small and 2 or 1 do
                local small=which==2
                u:navigate("map",boss,small)
                local intro=(small and room.small or room.views)[1]
                for phase,name in ipairs({"Phase 1","Interrupt rotation"}) do
                    if phase>1 then assert(l.app:addPhase(name)) end
                    -- Leave room for plan and receipt traffic across rapid boss changes.
                    w:advance(1.5)
                    matches(l,g)
                    for _,win in ipairs({u,v}) do
                        pinned(win,boss)
                        local side=win.briefing
                        eq(side.height,win==u and 652 or 600)
                        eq(win.canvas.page.phase,phase,name)
                        eq(win.phaseTabs[phase].ecName,name)
                        eq(side.adviceText,intro[2],name.." positioning")
                        if phase>1 then
                            eq(side.tab,"notes","a phase change replaced the active briefing tab")
                            checkPage(win)
                        end
                        checkContent(win,H,boss,small)
                        local _,_,private=readTab(win,"notes")
                        eq(side.adviceTitle:GetText(),"Positioning")
                        assert(side.pageCount>1,"long notes did not paginate")
                        for i,line in ipairs(assignments) do eq(private[i],line) end
                        eq(table.concat(private,"",#assignments+1,#private-1),word,"wrapped private note")
                        eq(private[#private],"Last")
                        count=count+1
                    end
                end
            end
        end
        eq(count,60)
    end)

    test("first open pins the Bandalar briefing beside the map for solo and party leaders",function()
        for _,mode in ipairs({"SOLO","PARTY"}) do
            local w=World.new(mode=="SOLO" and 1 or 2,mode)
            local c=w:add(1,nil,{960,540})
            local u=c:cmd()
            pinned(u,1)
            eq(c.app.plan.boss,1)
            assert(inside(u.frame,c.env.UIParent),"window does not fit a small display")
            local before=c.app:storedBody()
            u.briefing.collapse:click()
            assert(c.app.db.briefingCollapsed and not u.briefingFrame:IsVisible())
            assert(u.showBriefing:IsVisible() and u.canvas.surface:IsVisible())
            local nextClient=w:add(1,c.app.db)
            local restored=nextClient:cmd()
            assert(not restored.briefingFrame:IsVisible(),"collapsed preference was lost on reload")
            restored.showBriefing:click()
            pinned(restored,1)
            assert(not nextClient.app.db.briefingCollapsed)
            eq(nextClient.app:storedBody(),before)
            w:advance(1)
            eq(#w.messages,0)
        end
    end)

    test("boss picker and briefing preserve all 13 arenas and both legacy layouts",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local win=c:cmd()
        local H=c.EC.Hyjal
        local count=0
        for boss,b in ipairs(H.encounters) do
            selectBoss(win,boss)
            for variant=1,b.small and 2 or 1 do
                if variant==2 then win:navigate("map",boss,true) end
                local small=variant==2
                eq(c.app.plan.boss,boss)
                eq(not not c.app.plan.small,small)
                local before=c.app:storedBody()
                checkContent(win,H,boss,small)
                tab(win,"notes")
                win.briefing.collapse:click()
                c:cmd("guide")
                pinned(win,boss)
                eq(win.briefing.tab,"notes")
                eq(not not win.small,small)
                eq(c.app:storedBody(),before,b.n.." changed after reopening the briefing")
                tab(win,"moves")
                count=count+1
            end
        end
        eq(count,15)
        eq(#w.messages,0)
    end)

    test("boss names and header controls fit every arena with the briefing open or collapsed",function()
        for _,size in ipairs({{1920,1080},{854,480}}) do
            local w=World.new(1,"SOLO")
            local c=w:add(1,nil,size)
            local win=c:cmd()
            for i=1,13 do
                selectBoss(win,i)
                checkHeader(c,win)
                win.briefing.collapse:click()
                assert(not win.briefingFrame:IsVisible() and win.showBriefing:IsVisible())
                checkHeader(c,win)
                assert(c.app:addPhase("Regroup at the gate"))
                checkHeader(c,win)
                for _,phase in ipairs(win.phaseTabs) do
                    if phase:IsVisible() then
                        phase:click()
                        checkHeader(c,win)
                    end
                end
                assert(not win.briefingFrame:IsVisible() and win.canvas.surface:IsVisible())
                win.showBriefing:click()
                pinned(win,i)
            end
        end
    end)

    test("a full set of named phases stays reachable at either width",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1,nil,{854,480})
        local win=c:cmd()
        local limit=c.EC.Wire.MAX_PHASES
        selectBoss(win,11)
        for n=2,limit do
            win.addPhase:click()
            win.input:SetText("Group "..n.." at the gate")
            win.dialogSave:click()
            eq(c.app.plan.active,n)
            eq(win.addPhase:IsVisible(),n<limit)
            eq(win.copyNext:IsEnabled(),n<limit)
            checkHeader(c,win)
            win.briefing.collapse:click()
            checkHeader(c,win,true)
            win.showBriefing:click()
        end
        for width=1,2 do
            if width==2 then win.briefing.collapse:click() end
            for i=1,limit do
                local button=win.phaseTabs[i]
                local name=c.app.plan.phaseNames[i]
                assert(button:IsVisible() and button:IsEnabled())
                eq(button.ecName,name)
                assert(button.tipTitle:find(name,1,true),"missing hover name")
                assert(button.caption:GetUnboundedStringWidth()<=button.caption:GetWidth()+1)
                button:click()
                eq(c.app.plan.active,i)
                eq(win.copyNext:IsEnabled(),i<limit)
                if width==2 then
                    local text=win.phaseSummary:GetText()
                    assert(win.phaseSummary:IsVisible() and name:find((text:gsub("…$","")),1,true)==1)
                    assert(win.phaseSummary:GetUnboundedStringWidth()<=win.phaseSummary:GetWidth()+.1)
                    assert(inside(win.phaseSummary,win.header))
                end
                assert(not win.addPhase:IsVisible())
                checkHeader(c,win,true)
            end
        end
        eq(#w.messages,0)
    end)

    test("long player names fit the roster and both edges of the map after collapsing the briefing",function()
        local w=World.new(2,"RAID")
        local row=w.roster[2]
        row.first,row.last="Windwanderer","Shadowcaster"
        row.full=row.first.." "..row.last
        local l,g=w:add(1,nil,{854,480}),w:add(2)
        local win=l:cmd("live")
        w:advance(.6)
        for turn,target in ipairs({692,28}) do
            if turn==2 then win.briefing.collapse:click() end
            win.rosterToggle:click()
            local button
            for _,b in ipairs(win.players) do
                if b.caption:GetText()==row.full then button=b end
            end
            assert(button and button:IsVisible() and inside(button,win.rosterPanel))
            assert(button.caption:GetUnboundedStringWidth()<=button.caption:GetWidth())
            local x,y,width,height=button:box()
            local surface=win.canvas.surface
            local left,top=surface:box()
            local scale=surface:GetEffectiveScale()
            l:drag((x+width/2-left)/scale,(y+height/2-top)/scale,target,315,.4,button)
            w:advance(.6)
            matches(l,g)
            local label=win.canvas.markers[2].text
            eq(label:GetText(),row.full)
            assert(inside(label,surface) and label:GetUnboundedStringWidth()<=label:GetWidth())
            eq(g.app.window.canvas.markers[2].text:GetText(),"You")
        end
    end)

    test("briefing notes stay private on each client and survive reopening the panel",function()
        local w,l,g,u,v=livePair()
        local outgoing=l.app.net.out
        local revision,body,sent=outgoing.rev,g:body(),#w.messages
        local notes="North group first\nSecond group behind"
        tab(u,"notes")
        u.briefing.editNote:click()
        assert(u.dialogHint:GetText():find("Only you can see these notes",1,true))
        assert(u.dialogHint:GetUnboundedStringWidth()<=u.dialogHint:GetWidth(),"privacy hint too long")
        u.multiInput:SetText(notes)
        u.dialogSave:click()
        eq(u.briefing.note,notes)
        eq(l.app.db.notes[1],notes)
        tab(v,"notes")
        eq(v.briefing.note,"")
        local lines={}
        for i=1,32 do lines[i]="Assignment "..i end
        local private=table.concat(lines,"\n")
        v.briefing.notes:click()
        v.multiInput:SetText(private)
        v.dialogSave:click()
        eq(g.app.db.notes[1],private)
        local shown=readTab(v,"notes")
        assert(v.briefing.pageCount>1 and shown:find(lines[#lines],1,true),"last note page missing")
        eq(l.app.db.notes[1],notes)
        u.briefing.collapse:click()
        l:cmd("guide")
        pinned(u,1)
        u.briefing.notes:click()
        eq(u.multiInput:GetText(),notes)
        u.multiInput:SetText("New order")
        u.dialogSave:click()
        tab(u,"roles")
        tab(u,"notes")
        eq(u.briefing.note,"New order")
        eq(v.briefing.note,private)
        w:advance(.6)
        eq(#w.messages,sent)
        eq(g:body(),body)
        eq(l.app.net.out,outgoing)
        eq(outgoing.rev,revision)
        matches(l,g)
    end)

    test("reading, collapsing and reopening the briefing do not send edits or interrupt live movement",function()
        local w,l,g,u,v=livePair()
        local session=l.app.net.out
        local revision,sent,body=session.rev,#w.messages,g:body()
        tab(u,"roles")
        tab(v,"calls")
        eq(u.briefing.tab,"roles")
        u.briefing.collapse:click()
        assert(v.briefingFrame:IsVisible() and not g.app.db.briefingCollapsed)
        u.showBriefing:click()
        l:cmd("guide")
        pinned(u,1)
        eq(u.briefing.tab,"roles")
        pinned(v,1)
        tab(u,"notes")
        w:advance(.6)
        eq(#w.messages,sent)
        eq(l.app.net.out,session)
        eq(session.rev,revision)
        eq(g:body(),body)
        matches(l,g)
        pinned(u,1)
        local token=l.app.plan.pages[1].tokens[1]
        l:down(token.x,token.y)
        l:cursor(210,262)
        w:advance(.5)
        eq(g.app.net.remote.preview.x,210)
        eq(v.canvas.markers[1].ecY,262)
        eq(v.briefing.tab,"calls","motion changed the viewer's tab")
        l:up(233,270)
        w:advance(.6)
        matches(l,g)
        eq(v.canvas.markers[1].ecX,233)
        eq(l.app.net.out,session)
        eq(v.briefing.tab,"calls","a drop changed the viewer's tab")
        local after=session.rev
        u.briefing.collapse:click()
        assert(u.canvas.surface:IsVisible() and not u.briefingFrame:IsVisible())
        l:cmd("guide")
        pinned(u,1)
        eq(u.briefing.tab,"notes")
        w:advance(.4)
        eq(session.rev,after)
        eq(u.canvas.markers[1].ecX,233,"reopening the briefing discarded the last edit")
        matches(l,g)
    end)

    test("a raider editing a private note keeps the original boss when the leader switches maps",function()
        local w,l,g,u,v=livePair()
        tab(v,"notes")
        v.briefing.editNote:click()
        v.multiInput:SetText("My Bandalar assignment")
        selectBoss(u,13)
        w:advance(.6)
        matches(l,g)
        pinned(v,13)
        v.dialogSave:click()
        eq(g.app.db.notes[1],"My Bandalar assignment")
        eq(g.app.db.notes[13],nil)
        eq(l.app.db.notes[1],nil)
        eq(v.briefing.note,"")
    end)

    test("returning from private inspection rejoins the latest boss and phase without selecting a stale plan",function()
        local w,l,g,u,v=livePair()
        local sid=l.app.net.out.sid
        local personal=g.app:storedBody()
        tab(v,"notes")
        selectBoss(v,6)
        local preview=v.inspect
        assert(preview and v.back:IsVisible())
        local title=v.bossPick.caption:GetText()
        g:cmd("guide")
        pinned(v,6)
        eq(v.inspect,preview)
        selectBoss(u,13)
        for _,name in ipairs({"Split","Regroup","Final burn"}) do assert(l.app:addPhase(name)) end
        w:advance(.7)
        matches(l,g)
        pinned(v,6)
        eq(v.inspect,preview,"incoming edits closed the private preview")
        eq(v.bossPick.caption:GetText(),title,"incoming edits changed the reader's boss")
        eq(v.briefing.tab,"notes")
        eq(v.briefing.adviceText,g.EC.Hyjal.roomPlans[6].views[1][2])
        assert(v.back:IsVisible())
        v.back:click()
        pinned(v,13)
        eq(v.phaseShown,4)
        checkPage(v)
        eq(v.phaseTabs[4].ecName,"Final burn")
        local current=g.EC.Hyjal.roomPlans[13].views[1][2]
        eq(v.briefing.adviceText,current,"rejoining did not update positioning")
        eq(v.canvas.page,g.app.net.remote.plan.pages[4])
        assert(not v.inspect and not v.toolbar:IsVisible())
        eq(v.heroID,136172,"the custom phase should retain The Wild King portrait")
        v.briefing.collapse:click()
        g:cmd("guide")
        pinned(v,13)
        eq(v.heroID,136172,"reopening the briefing changed the boss portrait")
        eq(v.briefing.adviceText,current,"reopening the briefing changed positioning")
        eq(v.phaseShown,4)
        checkContent(v,g.EC.Hyjal,13,false)
        eq(g.app:storedBody(),personal)
        eq(g.app.net.remote.sid,sid)
        eq(l.app.net.out.sid,sid)
    end)

    test("the former leader and a raider can both inspect and rejoin the briefing after a leadership handoff",function()
        local w=World.new(3,"RAID")
        local first,member,nextLeader=w:add(1),w:add(2),w:add(3)
        first:cmd("live")
        w:advance(1.6)
        local readers={member,first}
        -- Both clients keep their own tab open while presentation rights change.
        for _,c in ipairs(readers) do
            c.app.db.autoOpen=false
            pinned(c.app.window,1)
            tab(c.app.window,"roles")
        end
        w.leader=3
        w:notify("PARTY_LEADER_CHANGED")
        w:advance(.3)
        local presenter=nextLeader:cmd("map")
        nextLeader.app:book().variants[11]=true
        selectBoss(presenter,11)
        nextLeader:cmd("live")
        w:advance(.75)
        checkHeader(nextLeader,presenter)
        for _,c in ipairs(readers) do
            local v=c.app.window
            matches(nextLeader,c)
            pinned(v,11)
            eq(v.briefing.tab,"roles")
            assert(not v.editing and not v.toolbar:IsVisible())
            selectBoss(v,6)
            assert(v.inspect and v.back:IsVisible())
            eq(c.app.net.remote.plan.boss,11)
            v.back:click()
            pinned(v,11)
            checkHeader(c,v)
            assert(v.small and not v.inspect)
            eq(v.canvas.page,c.app.net.remote.plan.pages[1])
        end
    end)

    test("the guide alias opens the map briefing while the briefing command toggles it",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local win=c:cmd("guide")
        pinned(win,1)
        local side=win.briefing
        c:cmd("briefing")
        assert(not win.briefingFrame:IsVisible() and win.canvas.surface:IsVisible())
        c:cmd("briefing")
        pinned(win,1)
        c:cmd("guide")
        pinned(win,1)
        eq(win.briefing,side)
        c.app:book().variants[11]=true
        selectBoss(win,11)
        assert(c.app.plan.small)
        side.collapse:click()
        c:cmd("generic")
        assert(not win.briefingFrame:IsVisible(),"Hyjal briefing shown on a custom board")
        c:cmd("guide")
        pinned(win,11)
        assert(win.small)
        selectBoss(win,6)
        c:cmd()
        assert(not win.frame:IsVisible())
        c:cmd("guide")
        pinned(win,6)
        eq(win.briefing,side)
        eq(#w.messages,0)
    end)
end
