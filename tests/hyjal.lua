-- Integration checks for the Hyjal Summit briefing and its live board.
-- This oracle uses the handoff's original 640 x 360 space rather than deriving
-- expectations from the addon's generated table. Each row records the boss,
-- ability count, terrain crop, opening lineup, and optional smaller lineup.
local source={
    {"Bandalar",5,{80,45,480},{320,136}},
    {"Ancient of Decay",5,{0,0,640},{306,105}},
    {"Time-Lost Battalion",9,{0,0,640},{298,158,365,151}},
    {"Sylvestris Dusksong",8,{20,10,528},{260,88}},
    {"Old Gloomlurker",6,{0,10,528},{129,133,239,75},{129,133,163,68}},
    {"Gharalis the Abyssal",6,{0,0,640},{266,122}},
    {"Kathris the Haunted",7,{0,0,640},{317,176}},
    {"Anara Chillwind",8,{0,0,640},{321,108}},
    {"Elder Minderel",11,{0,0,640},{266,191,374,191}},
    {"Tracker Stillwind",7,{60,34,528},{320,155}},
    {"Council of Thorns",10,{72,33,496},{293,110,382,120,294,245,386,231},{305,108,343,108,294,245,386,231}},
    {"Nythus the Dreambound",7,{94,34,512},{248,172}},
    {"The Wild King",11,{0,0,640},{320,164}},
}

return function(test,World,eq,matches)
    local function tap(c,x,y,button,widget)
        c:down(x,y,button,widget)
        c:up(x,y)
    end

    local function pick(c,widget,x,y)
        assert(widget:IsVisible() and widget:IsEnabled(),"unavailable palette control")
        tap(c,-20,-20,"LeftButton",widget)
        tap(c,x,y)
    end

    local function more(win,label)
        win.more:click()
        for _,row in ipairs(win.drop.rows) do
            if row:IsVisible() and row.caption:GetText()==label then row:click() return end
        end
        error("Missing menu option "..label)
    end

    local function pair()
        local w=World.new(2,"RAID")
        w.latency=.055
        local leader,raider=w:add(1),w:add(2,nil,{960,650})
        local u=leader:cmd("live")
        w:advance(.6)
        matches(leader,raider)
        eq(leader.app.plan.boss,1)
        eq(raider.app.window.mode,"map")
        return w,leader,raider,u,raider.app.net.remote
    end

    local function visibleMedia(c)
        local result={}
        for _,widget in ipairs(c.widgets) do
            if widget.kind=="Texture" and type(widget.texture)=="string" and widget:IsVisible() then
                local file=widget.texture:gsub("\\","/"):gsub("%.tga$",""):match("Media/(.+)$")
                if file then result[file]=widget end
            end
        end
        return result
    end

    test("compass stays inside each boss arena and every custom room",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local win=c:cmd("map")
        local function check()
            local map=win.canvas.surface
            local compass=assert(visibleMedia(c)["UI/Compass"])
            eq(compass.kind,"Texture")
            eq(compass.layer,"BACKGROUND")
            assert(not compass.mouse and not next(compass.scripts))
            assert(compass.alpha>0 and compass.alpha<1)
            local x,y,width,height=compass:box()
            local mx,my,mw,mh=map:box()
            assert(math.abs(width-height)<.01)
            assert(width<mw*.09 and height<mh*.14)
            assert(x>mx+mw*.89 and y>my and y<my+mh*.04)
            assert(math.abs((mx+mw-x-width)-(y-my))<.01)
        end
        for i=1,13 do
            win:navigate("map",i)
            check()
        end
        win.briefing.collapse:click()
        check()
        win.showBriefing:click()
        check()
        win:navigate("generic")
        for i=1,3 do
            win:zoom(-.1)
            check()
            win.room:click()
        end
    end)

    test("both clients can see the compass while the leader edits over it",function()
        local w,l,g,win,r=pair()
        local x,y=687,33
        for _,c in ipairs({l,g}) do
            local canvas=c.app.window.canvas
            eq(visibleMedia(c)["UI/Compass"],canvas.compass)
            eq(canvas.compass.parent,canvas.surface)
        end
        pick(l,win.picks[1],x,y)
        w:advance(.65)
        matches(l,g)
        eq(r.plan.pages[1].tokens[2].x,x)
        l:drag(x,y,512,128,.4)
        w:advance(.65)
        matches(l,g)
        eq(r.plan.pages[1].tokens[2].x,512)
        win.tools.Arrow:click()
        l:drag(x,y,571,121,.4)
        w:advance(.65)
        matches(l,g)
        eq(r.plan.pages[1].arrows[1].x,x)
        eq(r.plan.pages[1].arrows[1].y,y)
        eq(visibleMedia(g)["UI/Compass"],g.app.window.canvas.compass)
    end)

    test("Hyjal briefing links all 100 rows and uses in-game spell textures for 13 bosses",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("guide")
        eq(u.mode,"map")
        eq(u.boss,1)
        local side,H=u.briefing,c.EC.Hyjal
        assert(u.canvas.surface:IsVisible() and u.briefingFrame:IsVisible())
        eq(#H.encounters,#source)
        local total=0
        for i,ref in ipairs(source) do
            if i~=1 then u.nextBoss:click() end
            local b=H.encounters[i]
            eq(u.boss,i)
            eq(b.n,ref[1])
            eq(u.bossPick.caption:GetText(),b.n)
            eq(side.index,i)
            eq(side.tab,"moves")
            eq(table.concat(side.prep," "),b.prep,b.n.." before pull")
            local seen={}
            assert(side.pageCount>=1 and side.pageCount<=3)
            for page=1,side.pageCount do
                eq(side.page,page,b.n)
                for slot=1,side.iconCount do
                    local icon=side.icons[slot]
                    local spell=icon.entry
                    assert(icon:IsVisible(),spell.label)
                    if spell.target:match("^spell=") then
                        assert(icon.image:IsVisible(),spell.label)
                        eq(icon.image.texture,"Interface\\Icons\\"..spell.icon,spell.label)
                    else
                        assert(spell.target=="npc=254472" or spell.target=="npc=256819")
                        assert(not icon.image:IsVisible() and not icon.edge:IsVisible())
                    end
                    icon:click()
                    eq(u.input:GetText(),"https://www.wowhead.com/forever/"..spell.target)
                    u.dialogCancel:click()
                    seen[spell.target]=true
                end
                if page<side.pageCount then side.pageNext:click() end
            end
            local count=0
            for _,move in ipairs(b.moves) do
                if move[2] then
                    local spell=H.spellIndex[b.slug][move[1]]
                    assert(seen[spell.target],"missing ability link for "..b.n.." / "..move[1])
                    count=count+1
                end
            end
            eq(count,ref[2],b.n.." ability count")
            total=total+count
        end
        eq(total,100)
        assert(not u.activeInput and u.canvas.surface:IsVisible())
        eq(#w.messages,0)
    end)

    test("all 15 Hyjal setups use the opening positions and portraits on new phases",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd()
        local H,B=c.EC.Hyjal,c.EC.Board
        local layouts=0
        for boss,ref in ipairs(source) do
            local left,top,width=unpack(ref[3])
            for which=4,#ref do
                local small=which==5
                u:navigate("map",boss,small)
                eq(u.mode,"map")
                eq(c.app.plan.boss,boss,ref[1])
                eq(not not c.app.plan.small,small,ref[1].." tank setup")
                local room=H.roomPlans[boss]
                local intro=(small and room.small or room.views)[1]
                local terrain=string.format("Arenas/%02d",boss)
                local expected=ref[which]
                eq(#c.app.plan.phaseNames,1)
                for phase,name in ipairs({"Phase 1","Raid regroup"}) do
                    if phase>1 then
                        u.addPhase:click()
                        eq(u.dialogTitle:GetText(),"Add phase")
                        eq(u.input:GetText(),"Phase 2")
                        assert(u.input:HasFocus())
                        u.input:SetText("Regroup")
                        u.dialogSave:click()
                        eq(c.app.plan.phaseNames[phase],"Regroup")
                        u.phaseTabs[phase]:click()
                        eq(u.dialogTitle:GetText(),"Rename phase")
                        eq(u.input:GetText(),"Regroup")
                        u.input:SetText(name)
                        u.input:invoke("OnEnterPressed")
                        assert(not u.activeInput)
                    end
                    local plan,page,index=c.app:display()
                    eq(index,phase)
                    eq(plan.phaseNames[phase],name)
                    eq(page.boss,boss)
                    eq(page.phase,phase)
                    assert(page.custom)
                    for i,tab in ipairs(u.phaseTabs) do
                        eq(tab:IsVisible(),i<=phase)
                        if i<=phase then
                            eq(tab.ecName,plan.phaseNames[i])
                            eq(tab.active,i==phase)
                        end
                    end
                    local label=ref[1].." / "..name
                    u.briefing.tabs.notes:click()
                    eq(u.briefing.adviceText,intro[2])
                    assert(#u.briefing.adviceLines>0,label.." hidden positioning notes")
                    for _,line in ipairs(u.briefing.adviceLines) do assert(line:IsVisible()) end
                    u.briefing.tabs.moves:click()
                    local map=assert(visibleMedia(c)[terrain],"missing terrain for "..label)
                    local crop={left/640,(left+width)/640,top/360,top/360+width/640}
                    for n,v in ipairs(crop) do
                        assert(math.abs(map.uv[n]-v)<.00001,label.." texture crop "..n)
                    end
                    -- The friendly Ala'ro joins the original huntresses.
                    eq(#page.tokens,#expected/2+(boss==9 and 1 or 0),label.." starting actor count")
                    eq(#page.arrows,0,label)
                    for j,token in ipairs(page.tokens) do
                        eq(token.kind,"b",label.." unexpected starting marker")
                        local marker=u.canvas.markers[j]
                        local id=boss==9 and j+1 or j
                        eq(B.enemyID(page,j),id,label.." actor identity")
                        eq(marker.ecFace,c.EC.Portraits.face(boss,phase,id))
                        eq(marker.ecBossName,c.EC.Portraits.name(boss,phase,id))
                        assert(marker.text:IsVisible() and marker.text:GetText()~="")
                        local friendly=boss==9 and j==3
                        eq(not not marker.ecFriendly,friendly)
                        local x=friendly and 360 or (expected[2*j-1]-left)*B.W/width
                        local y=friendly and 318 or (expected[2*j]-top)*B.H*640/(width*360)
                        assert(math.abs(token.x-x)<=1 and math.abs(token.y-y)<=1,label.." enemy "..j.." is outside its source position")
                    end
                    layouts=layouts+1
                end
            end
        end
        eq(layouts,30)
        eq(#w.messages,0)
    end)

    test("map arrows and the boss list reach all 13 arenas and wrap at both ends",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        for boss,ref in ipairs(source) do
            eq(u.mode,"map")
            eq(c.app.plan.boss,boss)
            eq(u.bossPick.caption:GetText(),ref[1])
            assert(visibleMedia(c)[string.format("Arenas/%02d",boss)])
            assert(u.previous:IsVisible() and u.previous:IsEnabled())
            assert(u.nextBoss:IsVisible() and u.nextBoss:IsEnabled())
            u.previous:click()
            eq(u.briefing.index,(boss-2)%#source+1)
            u.nextBoss:click()
            eq(u.briefing.index,boss)
            u.bossPick:click()
            local nextBoss=boss%#source+1
            local row=u.drop.rows[nextBoss]
            assert(row:IsVisible() and row.caption:GetText():find(source[nextBoss][1],1,true))
            row:click()
            eq(c.app.plan.boss,nextBoss)
            assert(visibleMedia(c)[string.format("Arenas/%02d",nextBoss)])
            eq(u.briefing.index,nextBoss)
            assert(u.canvas.surface:IsVisible() and u.briefingFrame:IsVisible())
        end
        eq(#w.messages,0)
    end)

    test("long notes scroll inside the dialog, reopen at the top and stay private",function()
        local w=World.new(1,"SOLO")
        local l=w:add(1)
        local win=l:cmd("map")
        win.briefing.tabs.notes:click()
        win.briefing.editNote:click()
        local box,scroll=win.multiInput,win.noteScroll
        local text=string.rep("Team 1\nTeam 2\n",16)
        box:SetText(text)
        box:SetHeight(512)
        box:invoke("OnCursorChanged",14,-480,1,16)
        assert(scroll:GetVerticalScroll()>0)
        scroll:invoke("OnMouseWheel",-10)
        eq(scroll:GetVerticalScroll(),321)
        box:invoke("OnCursorChanged",14,-5,1,16)
        eq(scroll:GetVerticalScroll(),0)
        scroll:invoke("OnMouseWheel",-1)
        eq(scroll:GetVerticalScroll(),48)
        win.dialogSave:click()
        win.briefing.notes:click()
        eq(scroll:GetVerticalScroll(),0)
        eq(box:GetText(),text)
        win.dialogCancel:click()
        eq(#w.messages,0)
    end)

    test("the leader can read the briefing while a raider previews a boss and returns to the live or last map",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local win=l:cmd("live")
        w:advance(.8)
        local sid=l.app.net.out.sid
        local member=g.app.window
        win.briefing.tabs.roles:click()
        member:navigate("map",6)
        assert(member.inspect and member.back:IsVisible())
        eq(member.briefing.index,6)
        eq(member.back.tipTitle,"Return to live")
        eq(win.briefing.index,1)
        eq(win.briefing.tab,"roles")
        assert(not win.back:IsVisible())
        member.back:click()
        eq(member.mode,"map")
        eq(member.boss,1)
        assert(member.follow and not member.inspect)
        eq(l.app.net.out.sid,sid)
        matches(l,g)
        l:cmd("stop")
        w:advance(.6)
        member:navigate("map",6)
        assert(member.inspect and member.back:IsVisible())
        eq(member.back.tipTitle,"Last plan")
        member.back:click()
        eq(member.canvas.page,g.app.net.remote.plan.pages[1])
        eq(member.briefing.index,1)
        assert(not win.back:IsVisible() and not member.back:IsVisible())
    end)

    test("briefing notes, quick calls and alternate raid warnings stay local",function()
        local w=World.new(2,"RAID")
        local c,g=w:add(1),w:add(2)
        local u=c:cmd("map")
        local side=u.briefing
        local notes="Healer rotations\nGroup 2 first"
        u:navigate("map",11)
        side.tabs.notes:click()
        side.editNote:click()
        u.multiInput:SetText(notes)
        u.dialogSave:click()
        eq(c.app.db.notes[11],notes)
        eq(side.note,notes)
        side.tabs.moves:click()
        assert(side.tabs.moves.active and not side.copyWarning:IsVisible())
        side.tabs.calls:click()
        assert(side.tabs.calls.active and side.copyWarning:IsVisible())
        local boss=c.EC.Hyjal.encounters[11]
        for variant=1,2 do
            if variant==2 then u:navigate("map",11,true) end
            side.copyWarning:click()
            local message=variant==1 and boss.rw or boss.small.rw
            eq(u.multiInput:GetText(),"/rw "..message)
            assert(u.multiInput:HasFocus() and u.dialogSave:IsVisible())
            u.dialogCancel:click()
        end
        w:advance(1)
        eq(#w.messages,0)
        c:cmd("live")
        w:advance(1)
        matches(c,g)
        eq(g.app.net.remote.plan.boss,11)
        assert(g.app.net.remote.plan.small and not g.app.db.notes[11])
        assert(not g:body():find("Healer rotations",1,true))
        local again=w:add(1,c.app.db)
        eq(again.app.db.notes[11],notes)
        assert(not again.app.net.out)
    end)

    test("a skull attached to the boss keeps the tank number clear for both clients",function()
        local w,l,g,u,r=pair()
        local B=l.EC.Board
        local page=l.app.plan.pages[1]
        local boss=page.tokens[1]
        local x,y=boss.x,boss.y
        pick(l,u.picks[1],x,y-45)
        u.markToggle:click()
        pick(l,u.markButtons[8],x,y)
        w:advance(1)
        matches(l,g)
        eq(page.tokens[3].anchor,1)
        local mx,my=B.tokenPoint(page,3)
        assert(B.distance2(mx,my,x,y-45)>=32*32)
        eq(B.hitToken(page,x,y-45),2)
        eq(B.hitToken(page,mx,my),3)
        eq(g.app.window.canvas.markers[3].ecX,mx)
        eq(g.app.window.canvas.markers[3].ecY,my)
        l:down(x,y-45)
        l:cursor(x+140,y-55)
        w:advance(.65)
        eq(r.preview.id,2)
        eq(g.app.window.canvas.markers[3].ecX,x)
        eq(g.app.window.canvas.markers[3].ecY,y-31)
        l:up(x+140,y-55)
        w:advance(.65)
        matches(l,g)
        local sx,sy=B.tokenPoint(r.plan.pages[1],3)
        eq(sx,x)
        eq(sy,y-31)
    end)

    test("moving a numbered role carries its attached raid mark on both boards before mouse-up",function()
        local w,l,g,u,r=pair()
        local B=g.EC.Board
        l:down(-30,-20,"LeftButton",u.picks[1])
        l:cursor(146,235)
        w:advance(.45)
        eq(r.preview.kind,"t")
        eq(#r.plan.pages[1].tokens,1,"preview must leave the committed page intact")
        l:up(146,235)
        w:advance(.55)
        pick(l,u.picks[1],465,303)
        w:advance(.5)
        u.markToggle:click()
        pick(l,u.markButtons[1],146,235)
        w:advance(.65)
        matches(l,g)
        local page=r.plan.pages[1]
        eq(B.roleID(page,2),"T1")
        eq(B.roleID(page,3),"T2")
        eq(page.tokens[4].kind,"A")
        eq(page.tokens[4].anchor,2)
        local x,y=B.tokenPoint(page,4)
        l:down(146,235)
        l:cursor(260,285)
        w:advance(.65)
        eq(r.preview.id,2)
        local mx,my=B.tokenPoint(page,4,r.preview)
        eq(mx-x,114,"displayed mark X while dragging owner")
        eq(my-y,50,"displayed mark Y while dragging owner")
        local badge=g.app.window.canvas.markers[4]
        assert(badge:IsVisible())
        eq(badge.ecX,mx,"raider's rendered mark X")
        eq(badge.ecY,my,"raider's rendered mark Y")
        eq(page.tokens[2].x,146)
        l:up(260,285)
        w:advance(.65)
        matches(l,g)
        local sx,sy=B.tokenPoint(r.plan.pages[1],4)
        eq(sx,mx)
        eq(sy,my)
        u.markToggle:click()
        pick(l,u.markButtons[2],260,285)
        w:advance(.65)
        eq(#r.plan.pages[1].tokens,4,"only one raid mark on a role")
        eq(r.plan.pages[1].tokens[4].kind,"B")
        tap(l,260,285,"RightButton")
        w:advance(.65)
        matches(l,g)
        page=r.plan.pages[1]
        eq(B.roleID(page,2),"T2","surviving roles keep their assigned number")
        eq(page.tokens[3].kind,"B")
        assert(not page.tokens[3].anchor)
        local dx,dy=B.tokenPoint(page,3)
        eq(dx,sx)
        eq(dy,sy)
        eq(w.overBudget,nil)
    end)

    test("live arrows support two taps, translation and dragging either end",function()
        local w,l,g,u,r=pair()
        u.tools.Arrow:click()
        tap(l,84,82)
        l:cursor(205,89)
        w:advance(.5)
        eq(r.preview.op,"A","raider sees the line before the second tap")
        eq(r.preview.tx,205)
        eq(r.preview.ty,89)
        assert(visibleMedia(g)["UI/Head"],"raider did not render the arrowhead")
        eq(#r.plan.pages[1].arrows,0)
        tap(l,244,82)
        w:advance(.65)
        local page=r.plan.pages[1]
        eq(#page.arrows,1)
        eq(page.arrows[1].tx,244)
        u.tools.Move:click()
        local function change(atX,atY,toX,toY,x,y,tx,ty)
            l:down(atX,atY)
            l:cursor(toX,toY)
            w:advance(.65)
            local draft=r.preview
            assert(draft,"viewer missed arrow edit before release")
            eq(draft.op,"A")
            eq(draft.id,1)
            eq(draft.x,x)
            eq(draft.y,y)
            eq(draft.tx,tx)
            eq(draft.ty,ty)
            l:up(toX,toY)
            w:advance(.65)
            matches(l,g)
            eq(#r.plan.pages[1].arrows,1,"editing should replace the arrow")
            local a=r.plan.pages[1].arrows[1]
            eq(a.x,x)
            eq(a.y,y)
            eq(a.tx,tx)
            eq(a.ty,ty)
        end
        change(164,82,202,132,122,132,282,132)
        change(282,132,295,245,122,132,295,245)
        change(122,132,89,245,89,245,295,245)
        u.tools.Erase:click()
        tap(l,192,245)
        w:advance(.6)
        eq(#r.plan.pages[1].arrows,0)
        assert(not visibleMedia(g)["UI/Head"],"erased arrowhead is still visible")
        u.undo:click()
        w:advance(.65)
        matches(l,g)
        eq(r.plan.pages[1].arrows[1].x,89)
        eq(w.overBudget,nil)
    end)

    test("tapping the active phase cancels the unfinished arrow on both maps",function()
        local w,l,g,u,r=pair()
        u.bossPick:click()
        u.drop.rows[u.boss+1]:click()
        w:advance(.55)
        local before=g:body()
        u.tools.Arrow:click()
        tap(l,112,227)
        l:cursor(370,280)
        w:advance(.5)
        assert(r.preview and visibleMedia(l)["UI/Head"] and visibleMedia(g)["UI/Head"])
        u.phaseTabs[1]:click()
        eq(u.dialogTitle:GetText(),"Rename phase")
        eq(u.input:GetText(),"Phase 1")
        w:advance(.55)
        for _,c in ipairs({l,g}) do
            local media=visibleMedia(c)
            assert(not media["UI/Head"] and not media["UI/Handle"],"cancelled arrow still on screen")
        end
        u.dialogCancel:click()
        assert(not u.arrowStart and not r.preview)
        eq(g:body(),before)
        matches(l,g)
    end)

    test("raiders browsing another encounter return to the leader's saved layout without a setup switch",function()
        local w,l,g,u,r=pair()
        local viewer=g.app.window
        local personal=g.app:storedBody()
        for _,boss in ipairs({5,11}) do
            l.app:book().variants[boss]=true
            u.bossPick:click()
            u.drop.rows[boss]:click()
            w:advance(.65)
            matches(l,g)
            assert(r.plan.small and viewer.small)
            eq(viewer.boss,boss)
            viewer.bossPick:click()
            viewer.drop.rows[1]:click()
            assert(viewer.inspect and not viewer.small and not viewer.toolbar:IsVisible())
            eq(#viewer.canvas.page.tokens,#source[1][4]/2)
            viewer.bossPick:click()
            viewer.drop.rows[boss]:click()
            assert(viewer.follow and viewer.small and not viewer.inspect)
            eq(viewer.canvas.page,r.plan.pages[r.plan.active])
            viewer.bossPick:click()
            viewer.drop.rows[1]:click()
            tap(g,200,221,"RightButton")
            u.bossPick:click()
            u.drop.rows[u.boss+1]:click()
            w:advance(.65)
            matches(l,g)
            eq(r.plan.boss,boss+1)
            eq(viewer.boss,1,"local preview should remain open")
            viewer.back:click()
            eq(viewer.boss,boss+1)
            assert(not viewer.inspect and not viewer.phaseTabs[1]:IsEnabled())
            assert(not viewer.addPhase:IsVisible())
            eq(g.app:storedBody(),personal)
        end
    end)

    test("only confirmed labels are shared, then they can be edited, moved and erased",function()
        local w,l,g,u,r=pair()
        local original=g:body()
        local text="Stack at café 2"
        pick(l,u.labelControl,120,270)
        assert(u.input:IsVisible())
        u.input:SetText(text)
        w:advance(.4)
        eq(g:body(),original)
        u.input:invoke("OnEnterPressed")
        w:advance(.6)
        matches(l,g)
        local tag=r.plan.pages[1].tokens[2]
        eq(tag.kind,"l")
        eq(tag.text,text)
        local label=g.app.window.canvas.markers[2].text
        assert(label:IsVisible())
        eq(label:GetText(),text)
        tap(l,120,270)
        eq(u.input:GetText(),text)
        u.input:SetText("Not saved")
        u.dialogCancel:click()
        w:advance(.6)
        eq(r.plan.pages[1].tokens[2].text,text)
        tap(l,120,270)
        u.input:SetText("Group 2")
        u.dialogSave:click()
        w:advance(.6)
        eq(#r.plan.pages[1].tokens,2)
        eq(r.plan.pages[1].tokens[2].text,"Group 2")
        l:down(120,270)
        l:cursor(288,310)
        w:advance(.5)
        eq(r.preview.id,2)
        eq(r.preview.x,288)
        l:up(288,310)
        w:advance(.65)
        matches(l,g)
        eq(r.plan.pages[1].tokens[2].y,310)
        tap(l,288,310,"RightButton")
        w:advance(.6)
        eq(#r.plan.pages[1].tokens,1)
        u.undo:click()
        w:advance(.6)
        eq(r.plan.pages[1].tokens[2].text,"Group 2")
        matches(l,g)
    end)

    test("save, load, reset and undo preserve the active phase and share only the chosen layout",function()
        local w,l,g,u,r=pair()
        u:navigate("map",2)
        w:advance(.5)
        assert(not l.app:hasBaseline())
        pick(l,u.picks[2],147,147)
        w:advance(.55)
        more(u,"Save layout")
        assert(l.app:hasBaseline())
        assert(l.app:addPhase("Second pull"))
        assert(not l.app:hasBaseline(),"phase inherited an unrelated save")
        w:advance(.6)
        eq(r.plan.active,2)
        eq(#r.plan.pages[2].tokens,1)
        local ox=r.plan.pages[2].tokens[1].x
        pick(l,u.picks[2],266,272)
        more(u,"Save layout")
        more(u,"Reset map")
        eq(#l.app.plan.pages[2].tokens,1)
        more(u,"Load layout")
        w:advance(.65)
        matches(l,g)
        eq(r.plan.active,2)
        eq(r.plan.pages[2].tokens[2].kind,"h")
        eq(r.plan.pages[2].tokens[2].x,266)
        eq(r.plan.pages[1].tokens[2].x,147)
        eq(r.plan.phaseNames[2],"Second pull")
        eq(r.plan.pages[2].tokens[1].x,r.plan.pages[1].tokens[1].x)
        more(u,"Reset map")
        w:advance(.65)
        eq(#r.plan.pages[2].tokens,1)
        eq(r.plan.pages[2].tokens[1].x,ox)
        eq(#r.plan.pages[1].tokens,2)
        u.undo:click()
        w:advance(.6)
        matches(l,g)
        eq(#r.plan.pages[2].tokens,2)
        more(u,"Clear map")
        w:advance(.6)
        eq(#r.plan.pages[2].tokens,0)
        eq(#r.plan.pages[1].tokens,2)
        u.undo:click()
        w:advance(.6)
        matches(l,g)
        eq(#r.plan.pages[2].tokens,2)
    end)

    test("phase controls save, copy, replace and delete a live layout without losing local saves",function()
        local w,l,g,u,r=pair()
        local viewer=g.app.window
        local function sync(index)
            w:advance(1.2,.05)
            matches(l,g)
            eq(r.plan.active,index)
            eq(viewer.phaseShown,index)
            eq(viewer.phaseTabs[index].ecName,r.plan.phaseNames[index])
        end
        for _,key in ipairs({"saveLayout","loadLayout","copyNext","addPhase"}) do
            assert(u[key]:IsVisible() and not viewer[key]:IsVisible(),key)
        end
        assert(not u.loadLayout:IsEnabled())
        pick(l,u.picks[1],137,182)
        u.tools.Arrow:click()
        l:drag(137,182,315,287,.20)
        sync(1)
        local revision=l.app.net.out.rev
        u.saveLayout:click()
        assert(u.loadLayout:IsEnabled())
        eq(l.app.net.out.rev,revision,"local save was broadcast")
        u.copyNext:click()
        sync(2)
        eq(r.plan.phaseNames[2],"Phase 2")
        eq(r.plan.pages[2].tokens[2].x,137)
        eq(r.plan.pages[2].arrows[1].anchor,2)
        eq(r.plan.pages[2].arrows[1].tx,315)
        assert(not u.loadLayout:IsEnabled(),"new phase inherited the previous save")

        more(u,"Rename phase")
        u.input:SetText("phase 1")
        u.dialogSave:click()
        assert(u.activeInput==u.input,"duplicate phase name accepted")
        u.input:SetText("Regroup")
        u.dialogSave:click()
        u.tools.Move:click()
        l:drag(137,182,421,255,.20)
        sync(2)
        eq(r.plan.phaseNames[2],"Regroup")
        eq(r.plan.pages[2].tokens[2].x,421)
        eq(r.plan.pages[1].tokens[2].x,137)
        u.saveLayout:click()
        u.phaseTabs[1]:click()
        sync(1)
        local before=g:body()
        u.copyNext:click()
        eq(u.drop.rows[1].caption:GetText(),"Replace Regroup")
        u.drop.rows[2]:click()
        eq(l.app:storedBody(),before)
        more(u,"Copy to next phase")
        u.drop.rows[1]:click()
        sync(2)
        eq(r.plan.phaseNames[2],"Regroup")
        eq(r.plan.pages[2].tokens[2].x,137)
        u.loadLayout:click()
        sync(2)
        eq(r.plan.pages[2].tokens[2].x,421,"saved layout lost after replacing its phase")
        before=g:body()
        more(u,"Delete phase")
        eq(u.drop.rows[1].caption:GetText(),"Delete Regroup")
        u.drop.rows[2]:click()
        eq(l.app:storedBody(),before)
        more(u,"Delete phase")
        u.drop.rows[1]:click()
        sync(1)
        eq(#r.plan.phaseNames,1)
        assert(not viewer.phaseTabs[2]:IsVisible() and not u.phaseTabs[2]:IsVisible())
        u.undo:click()
        sync(2)
        eq(g:body(),before)
        assert(u.loadLayout:IsEnabled())
        assert(not next(g.app.db.baselines),"viewer received the leader's private saves")
    end)

    test("40 clients follow every Hyjal setup through sustained drags and drawings",function()
        local w=World.new(40,"RAID")
        w.latency=.095
        for i=1,40 do w:add(i,nil,i%2==0 and {1280,720} or {1920,1080}) end
        local l=w.clients[1]
        local ui=l:cmd("live")
        local sid=l.app.net.out.sid
        local previews,layouts=0,0
        local function complete(op)
            local body=l.app:storedBody()
            for i=2,40 do
                local g=w.clients[i]
                local r=g.app.net.remote
                if not r or r.sid~=sid or g:body()~=body then return false end
                if op and (not r.preview or r.preview.op~=op) then return false end
            end
            return true
        end
        local function check(op)
            -- Keep this pace fast enough to exhaust the initial message burst.
            -- The next sustained send slot can be a full second away.
            w:advance(op and .75 or .9,.05)
            for i=1,12 do
                if complete(op) then break end
                w:advance(.05)
            end
            assert(complete(op),"layout "..layouts.." failed to deliver "..(op or "final plan"))
            if op then previews=previews+39 end
        end
        w:advance(8,.1)
        for index,room in ipairs(l.EC.Hyjal.roomPlans) do
            for variant=1,(room.small and 2 or 1) do
                ui:navigate("map",index,variant==2)
                for phase=1,2 do
                    layouts=layouts+1
                    if phase==2 then assert(l.app:addPhase("Burn")) end
                    w:advance(1.15,.05)
                    assert(complete(),"missing phase on layout "..layouts)
                    local enemy=l.app.plan.pages[phase].tokens[1]
                    ui.tools.Move:click()
                    l:down(enemy.x,enemy.y)
                    l:cursor(403,187)
                    check("M")
                    l:up(401,190)
                    check()
                    ui.tools.Arrow:click()
                    l:down(86,295)
                    l:cursor(207,204)
                    check("A")
                    l:up(236,200)
                    check()
                end
            end
        end
        eq(layouts,30)
        eq(previews,2340)
        -- A burst of edits can skip intermediate revisions. Verify the
        -- final phase and every drop arrive after the burst without polling.
        for i=1,12 do
            local enemy=l.app.plan.pages[l.app.plan.active].tokens[1]
            ui.tools.Move:click()
            l:drag(enemy.x,enemy.y,210+12*i,180+4*i,.14)
        end
        w:advance(2,.05)
        assert(complete(),"final drop during rapid edits")
        eq(w.overBudget,nil)
        eq(w.errors,0)
    end)

    test("20-player Hyjal raid keeps one live session through private previews, arena changes and a pull",function()
        local w=World.new(20,"RAID")
        w.latency=.075
        for i=1,20 do w:add(i) end
        local l,g=w.clients[1],w.clients[2]
        local u=l:cmd("live")
        w:advance(4,.05)
        local sid=l.app.net.out.sid
        local initial=g:body()
        local viewer=g.app.window
        viewer.bossPick:click()
        viewer.drop.rows[12]:click()
        assert(viewer.inspect and viewer.briefing.index==12)
        u.briefing.tabs.roles:click()
        w:advance(.4)
        eq(g:body(),initial)
        viewer.nextBoss:click()
        w:advance(.4)
        eq(g:body(),initial)
        eq(viewer.briefing.index,13)
        eq(l.app.plan.boss,1,"a private preview changed the presentation")
        viewer.back:click()
        eq(viewer.briefing.index,1)
        u.bossPick:click()
        u.drop.rows[13]:click()
        w:advance(.65)
        for i=2,20 do
            local v=w.clients[i]
            matches(l,v)
            eq(v.app.net.remote.sid,sid)
            eq(v.app.window.boss,13)
            assert(visibleMedia(v)["Arenas/13"])
        end
        pick(l,u.picks[3],215,302)
        w:advance(.5)
        u.tools.Arrow:click()
        l:down(215,302)
        l:cursor(454,234)
        w:advance(.55)
        for i=2,20 do
            local v=w.clients[i]
            local remote=v.app.net.remote
            eq(remote.preview.anchor,2,"arrow starts at D1")
            eq(#remote.plan.pages[1].arrows,0)
            assert(visibleMedia(v)["UI/Head"])
        end
        l:up(456,241)
        w:advance(.5)
        for i=2,20 do
            local v=w.clients[i]
            matches(l,v)
            eq(v.app.net.remote.plan.pages[1].arrows[1].tx,456)
        end
        for _,name in ipairs({"Split","Regroup","Burn"}) do assert(l.app:addPhase(name)) end
        u.phaseTabs[1]:click()
        w:advance(1.5,.05)
        matches(l,g)
        eq(g.app.net.remote.plan.phaseNames[4],"Burn")
        local first=g:body()
        local sent=#w.messages
        w:lock(true)
        l.app:phase(4)
        pick(l,u.picks[3],226,262)
        w:advance(3,.05)
        eq(#w.messages,sent,"no chat during the encounter")
        eq(g:body(),first)
        g.app:phase(3)
        eq(g.app.review,3)
        w:lock(false)
        w:advance(2,.05)
        for i=2,20 do
            local v=w.clients[i]
            matches(l,v)
            local plan,page,index=v.app:display()
            eq(index,4)
            eq(plan.boss,13)
            eq(page.tokens[2].kind,"d")
            eq(v.app.net.remote.sid,sid)
        end
        eq(w.overBudget,nil)
    end)
end
