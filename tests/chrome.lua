-- Exercise the actual header, tool strip and popup callbacks on simulated clients.
return function(World,test,eq)
    local function fits(item,parent)
        local x,y,w,h=item:box()
        local px,py,pw,ph=parent:box()
        local text=item.kind=="FontString" and item:GetText() or item.kind
        assert(w>0 and h>0 and x>=px-1 and y>=py-1 and x+w<=px+pw+1 and y+h<=py+ph+1,
            (item.ecName or text).." outside "..parent.kind)
        if item.kind=="FontString" then
            assert(item:GetUnboundedStringWidth()<=item:GetWidth()+1,"clipped text "..text)
        end
    end

    local function layout(parent,buttons)
        local boxes={}
        for _,b in ipairs(buttons) do
            if b:IsVisible() then
                fits(b,parent)
                if b.caption and b.caption:IsVisible() then fits(b.caption,b) end
                local x,y,w,h=b:box()
                local name=b.ecName or b.caption and b.caption:GetText() or b.kind
                -- Labels can extend into a button's margin without trapping clicks.
                -- Compare the drawn text, and keep the full hit box for buttons.
                if b.kind=="FontString" then
                    name=b:GetText()
                    local textWidth=b:GetUnboundedStringWidth()*b:GetEffectiveScale()
                    if b.align=="CENTER" then x=x+(w-textWidth)/2
                    elseif b.align=="RIGHT" then x=x+w-textWidth end
                    w=textWidth
                end
                for _,other in ipairs(boxes) do
                    assert(x+w<=other.x+.1 or other.r<=x+.1 or y+h<=other.y+.1 or other.b<=y+.1,
                        name.." overlaps "..other.name)
                end
                boxes[#boxes+1]={x=x,y=y,r=x+w,b=y+h,name=name}
            end
        end
    end

    local function header(u)
        local buttons={u.hero,u.bossPick,u.previous,u.nextBoss,u.addPhase,u.showBriefing,
            u.action,u.back,u.more,u.dismissMap}
        for i,b in ipairs(u.phaseTabs) do
            buttons[#buttons+1]=b
            if b:IsVisible() then
                assert(u.mode=="map")
                eq(b.num:IsVisible(),b.seal:IsVisible())
                assert(b.caption:GetText()==b.ecName or b.caption:GetText()==tostring(i))
                if b.seal:IsVisible() then
                    assert(u.briefingFrame:IsVisible() and b.ecName~="Phase "..i)
                    fits(b.num,b)
                    layout(b,{b.seal,b.caption})
                end
            end
        end
        if u.viewers then buttons[#buttons+1]=u.viewers end
        if u.versionBadge and u.versionBadge~=u.viewers then buttons[#buttons+1]=u.versionBadge end
        layout(u.header,buttons)
        assert(u.previous:IsVisible() and u.previous:IsEnabled() and u.nextBoss:IsVisible() and u.nextBoss:IsEnabled())
        assert(not u.guideTab and not u.guideFrame and not u.guide,"standalone guide returned")
        for _,v in ipairs({u.status,u.count,u.title,u.percent,
            u.bossTab,u.plus,u.minus,u.close,u.more.caption,
            u.dismissMap.caption,u.showBriefing.caption}) do
            assert(not v:IsVisible(),"extra header label or control "..(v.ecName or v:GetText()))
        end
        assert(u.bossPick.caption:IsVisible() and u.bossPick.down:IsVisible())
        local pick=u.bossPick
        assert(pick.caption.ecBold and pick.caption.flags=="OUTLINE")
        assert(pick.caption.fontSize>=(u.briefingFrame:IsVisible() and 36 or 16))
        eq(pick.line:GetWidth(),pick.caption:GetWidth())
        for _,part in ipairs({pick.line,pick.crest,pick.down}) do
            assert(part:IsVisible())
            fits(part,pick)
        end
        local cx,_,cw=pick.crest:box()
        local tx,_,tw=pick.caption:box()
        local dx=pick.down:box()
        assert(math.abs(cx+cw/2-tx-tw/2)<1,"crest out of alignment")
        assert(dx>=tx+tw,"dropdown overlaps boss title")
        assert(u.more.ecGlyph:IsVisible() and u.dismissMap.ecGlyph:IsVisible())
        assert(not u.footer:IsVisible(),"custom phase footer leaked onto the encounter")
        if u.mode=="map" then
            local _,top,_,height=u.canvas.root:box()
            local _,y,_,h=u.content:box()
            assert(math.abs((top+height)-(y+h))<1,"unused strip or clipped map below the canvas")
        end
    end

    local function strip(c)
        local u=c.app.window
        local buttons={u.tools.Move,u.tools.Arrow,u.tools.Erase,u.tools.Danger,u.pingButton,u.undo,u.redo,
            u.copyMap,u.saveLayout,u.loadLayout,u.copyNext,u.picks[1],u.picks[2],
            u.picks[3],u.markToggle,u.labelControl,u.rosterToggle,u.adds,u.bossControl}
        for _,b in ipairs(u.enemies) do buttons[#buttons+1]=b end
        layout(u.palette,buttons)
        for _,b in ipairs(buttons) do
            if b==u.adds then
                assert(b.caption:IsVisible() and b.image:IsVisible(),"Adds must show an icon beside its label")
                eq(b.caption:GetText(),"Adds")
                eq(b.image.texture,c.EC.Kit.asset("UI/Adds"))
                layout(b,{b.image,b.caption})
            elseif b:IsVisible() then
                assert(not b.caption:IsVisible(),"extra tool caption "..b.caption:GetText())
                local icon=b.initials or b.ecGlyph or b.image
                assert(icon and icon:IsVisible(),"missing tool icon "..b.ecName)
                fits(icon,b)
            end
        end
    end

    local function tip(w,u,b,title,detail)
        assert(b:IsVisible(),"missing control "..title)
        b:invoke("OnEnter")
        w:advance(.4)
        local t=u.tip
        assert(t:IsVisible(),"no hint for "..title)
        eq(t.title:GetText(),title)
        if detail then
            assert(t.detail:IsVisible(),"missing tooltip detail on "..title)
            eq(t.detail:GetText(),detail)
        end
        fits(t,u.frame)
        fits(t.title,t)
        if t.detail and t.detail:IsVisible() then
            assert(detail or b==u.action or b==u.back or b==u.bossPick or b==u.adds,"extra tooltip text on "..title)
            fits(t.detail,t)
        end
        b:invoke("OnLeave")
        assert(not t:IsVisible(),"lingering hint for "..title)
    end

    local common={Settings=true,["Export raid setup"]=true,["Export my setup"]=true,
        ["Import raid setup"]=true,["Restore previous setup"]=true}
    local edits={["Save layout"]=true,["Load layout"]=true,["Copy to next phase"]=true,
        ["Rename phase"]=true,["Delete phase"]=true,["Reset map"]=true,["Clear map"]=true}
    local legacyEdits={["Save baseline"]=true,["Load baseline"]=true,["Reset map"]=true,["Clear map"]=true}
    local function more(u)
        u.more:click()
        local drop=u.drop
        assert(drop:IsVisible() and not u.tip:IsVisible())
        fits(drop.panel,u.frame)
        layout(drop.panel,drop.rows)
        local rows={}
        local offered=u.mode=="generic" and legacyEdits or edits
        for _,row in ipairs(drop.rows) do
            if row:IsVisible() then
                local text=row.caption:GetText()
                assert(text~="" and not rows[text],"unlabeled or duplicate menu action "..text)
                assert(row:IsEnabled(),"inactive More item "..text)
                assert(common[text] or offered[text] or text=="Player positions" or text=="Hide player positions",
                    "unexpected More item "..text)
                if not u.editing then assert(not offered[text],"editing item "..text) end
                assert(not row.portrait or not row.portrait:IsVisible(),"stale portrait in More")
                assert(row.actionIcon and row.actionIcon:IsVisible(),"missing icon in More for "..text)
                fits(row.actionIcon,row)
                rows[text]=row
            end
        end
        assert(rows.Settings,"missing Settings")
        assert(rows["Export raid setup"] or rows["Export my setup"])
        assert(rows["Import raid setup"])
        assert(not rows["Raid guide"],"retired Raid guide entry in More")
        return rows
    end

    local function plainRow(row)
        assert(row:IsVisible())
        assert(not row.actionIcon or not row.actionIcon:IsVisible(),"stale More icon")
        assert(not row.divider or not row.divider:IsVisible(),"stale More separator")
        assert(not row.portrait or not row.portrait:IsVisible(),"stale boss portrait")
    end

    test("window rim surrounds every layout without overlapping the playable surface",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1,nil,{1920,1080}),w:add(2,nil,{854,480})
        for _,c in ipairs({l,g}) do
            local u=c:cmd("map")
            local body=u.content
            local rim=body.rim
            local function near(a,b) assert(math.abs(a-b)<.01,"rim misalignment") end
            local function check()
                local f=u.frame
                fits(f,c.env.UIParent)
                local x,y,width,height=f:box()
                local a,b,w,h=body:box()
                local pad=8*f:GetEffectiveScale()
                near(a-x,pad) near(b-y,pad)
                near(x+width-a-w,pad) near(y+height-b-h,pad)
                if u.mode=="map" then
                    local mx,my,mw,mh=u.canvas.surface:box()
                    near(mx,a) near(my+mh,b+h)
                    near(mx+mw,u.briefingFrame:IsVisible() and u.briefingFrame:box() or a+w)
                end
                local count=0
                for _,tex in pairs(rim) do
                    count=count+1
                    assert(tex:IsVisible() and not tex.mouse and tex:GetParent()==f)
                    eq(tex.texture,c.EC.Kit.asset("UI/WindowRim"))
                    fits(tex,f)
                end
                eq(count,8)
                local tx,ty,tw,th=rim.top:box()
                near(ty,y) near(th,pad) near(tx+tw/2,x+width/2)
                local rx,ry,rw,rh=rim.right:box()
                near(rx+rw,x+width) near(rw,pad) near(ry+rh/2,y+height/2)
                local bx,by,bw,bh=rim.bottom:box()
                near(bx,tx) near(by+bh,y+height) near(bw,tw)
                local lx,ly,lw,lh=rim.left:box()
                near(lx,x) near(ly,ry) near(lh,rh) near(lw,pad)
            end
            check()
            u:toggleBriefing() check()
            u:zoom(-.4) check()
            c:cmd("guide") check()
            assert(u.briefingFrame:IsVisible() and u.canvas.surface:IsVisible())
            u:navigate("map",13) check()
            u:toggleBriefing() check()
            u:zoom(.9) check()
            assert(body==u.content and rim==body.rim)
        end
    end)

    test("the boss header keeps labels, phase buttons and tools clear at both widths",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1,nil,{1920,1080}),w:add(2,nil,{854,480})
        for _,c in ipairs({l,g}) do
            local u=c:cmd()
            for pass=1,2 do
                if pass==2 then u.briefing.collapse:click() end
                for i,boss in ipairs(c.EC.Hyjal.encounters) do
                    u:navigate("map",i,false)
                    header(u)
                    eq(u.bossPick.caption:GetText(),boss.n)
                    eq(u.tankPick,nil)
                    assert(not u.stackedPhases,"A single phase should stay on the title row")
                    eq(u.palette:IsVisible(),c==l)
                    eq(u.addPhase:IsVisible(),c==l)
                    for _,button in ipairs({u.saveLayout,u.loadLayout,u.copyNext}) do
                        eq(button:IsVisible(),c==l)
                    end
                    eq(u.briefingFrame:IsVisible(),pass==1)
                    eq(u.showBriefing:IsVisible(),pass==2)
                    if c==l then strip(c) end
                    if boss.small then
                        u:navigate("map",i,true) -- A legacy saved layout.
                        assert(u.small)
                        assert(not u.stackedPhases)
                        header(u)
                    end
                    for phase,button in ipairs(u.phaseTabs) do
                        if button:IsVisible() then
                            assert(button:IsEnabled())
                            button:click()
                            if c==l then
                                eq(u.dialogTitle:GetText(),"Rename phase")
                                u.dialogCancel:click()
                            else
                                assert(not u.activeInput)
                            end
                            eq(u.phaseShown,phase)
                            assert(button.active)
                            header(u)
                        end
                    end
                    eq(u.briefingFrame:IsVisible(),pass==1)
                    eq(u.boss,i)
                end
            end
        end
        eq(#w.messages,0)
    end)

    test("the live ping tool stays clear of every editing control with the briefing open and collapsed",function()
        local w=World.new(2,"RAID")
        local l=w:add(1,nil,{1366,768})
        w:add(2)
        local u=l:cmd("live")
        w:advance(.6)
        for pass=1,2 do
            if pass==2 then u.briefing.collapse:click() end
            for i in ipairs(l.EC.Hyjal.encounters) do
                u:navigate("map",i,false)
                assert(u.pingButton:IsVisible())
                strip(l)
            end
        end
    end)

    test("boss arrows wrap the list, restore the selected phase and keep viewer navigation local",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("live")
        w:advance(1.5)
        local v=g.app.window
        local sid=l.app.net.out.sid
        local function shared(boss,phase)
            w:advance(1.2)
            eq(l.app.net.out.sid,sid)
            eq(g:body(),l.app:storedBody())
            for _,win in ipairs({u,v}) do
                eq(win.boss,boss)
                eq(win.phaseShown,phase)
                assert(not win.inspect and not win.activeInput)
            end
        end
        u.previous:click()
        shared(13,1)
        assert(l.app:addPhase("Regroup"))
        shared(13,2)
        local body=g:body()
        v.nextBoss:click()
        eq(v.boss,1)
        assert(v.inspect and not v.addPhase:IsVisible() and v.back:IsVisible())
        eq(g:body(),body)
        eq(u.boss,13)
        v.previous:click()
        shared(13,2)
        u.nextBoss:click()
        shared(1,1)
        u.previous:click()
        shared(13,2)
        eq(v.phaseTabs[2].ecName,"Regroup")
        tip(w,v,v.phaseTabs[2],"Phase 2 of 2    ·    Regroup","Following the leader")
    end)

    test("tool hints wait for a hover, follow the current tool and clear on menu, drag or close",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1,nil,{854,480})
        local u=c:cmd()
        assert(not u.action:IsEnabled())
        tip(w,u,u.action,"Start live")
        tip(w,u,u.bossPick,"Choose a boss")
        tip(w,u,u.previous,"Previous boss")
        tip(w,u,u.nextBoss,"Next boss")
        tip(w,u,u.addPhase,"Add phase")
        tip(w,u,u.copyMap,"Copy map","Open a clean map to snip with Win+Shift+S.")
        tip(w,u,u.saveLayout,"Save layout","Raid leaders share this phase on save.")
        assert(not u.loadLayout:IsEnabled())
        tip(w,u,u.loadLayout,"Load layout","Restore your saved layout for this phase.")
        tip(w,u,u.copyNext,"Copy to next phase","Copy markers and arrows to the next phase.")
        tip(w,u,u.dismissMap,"Close")
        tip(w,u,u.more,"More")
        tip(w,u,u.rosterToggle,"Players & groups")
        tip(w,u,u.labelControl,"Label","Hover a label. Drag the side grip to resize its text.")
        tip(w,u,u.adds,"Adds")
        assert(u.adds.tipDetail:find("Treants",1,true))
        u:navigate("map",5)
        assert(u.adds.tipDetail:find("Horror",1,true))
        u:navigate("map",2)
        assert(not u.adds.tipDetail,"An add hint leaked into a different encounter")
        u:navigate("map",1)
        tip(w,u,u.tools.Erase,"Erase")
        tip(w,u,u.tools.Danger,"Danger","Drag to paint. Right-click a stroke to remove it.")
        tip(w,u,u.tools.Move,"Move","Click an icon to resize. Shift-drag a grip to size both.")
        for _,b in ipairs({u.undo,u.redo,u.tools.Arrow}) do tip(w,u,b,b.ecName) end
        u.tools.Move:invoke("OnEnter")
        w:advance(.05)
        assert(not u.tip:IsVisible(),"a flyover should not open a tooltip")
        u.tools.Arrow:invoke("OnEnter")
        u.tools.Move:invoke("OnLeave")
        w:advance(.4)
        eq(u.tip.title:GetText(),"Arrow")
        assert(u.tip:IsVisible())
        u.more:click()
        assert(not u.tip:IsVisible())
        u.drop:click()
        local b=u.picks[1]
        b:invoke("OnEnter")
        w:advance(.4)
        assert(u.tip:IsVisible())
        c:down(120,-12,"LeftButton",b)
        c:cursor(180,90)
        w:advance(.4)
        assert(u.gesture and not u.tip:IsVisible())
        c:up(180,90)
        b:invoke("OnLeave")
        u.more:invoke("OnEnter")
        w:advance(.4)
        assert(u.tip:IsVisible())
        u.dismissMap:click()
        c:cmd()
        w:advance(.4)
        assert(u.frame:IsVisible() and not u.tip:IsVisible())
    end)

    test("the three roles use the client atlases with an independent fallback on every surface",function()
        local roles={"Tank","Healer","DPS"}
        for _,mode in ipairs({"native","missing","partial"}) do
            local w=World.new(1,"SOLO")
            local c=w:add(1)
            if mode=="missing" then c.env.C_Texture=nil
            elseif mode=="partial" then
                c.env.C_Texture.GetAtlasInfo=function(key) return key~="UI-LFG-RoleIcon-Healer" end
            end
            local u=c:cmd()
            more(u)["Clear map"]:click()
            u.briefing.tabs.roles:click()
            for i,name in ipairs(roles) do
                local atlas="UI-LFG-RoleIcon-"..name
                local native=mode=="native" or mode=="partial" and i~=2
                local asset=native and atlas or c.EC.Kit.asset("UI/"..name)
                local button=u.picks[i]
                tip(w,u,button,name)
                eq(button.image.texture,asset)
                eq(u.briefing.roleArt[i].texture,asset)
                c:drag(150,-12,150*i,130,.2,button)
                local marker=u.canvas.markers[i]
                assert(marker.icon:IsVisible())
                eq(marker.icon.texture,asset)
                eq(marker.glyph:GetText(),name:sub(1,1).."1")
            end
            u.briefing.collapse:click()
            c:cmd("guide")
            eq(u.briefing.tab,"roles")
            for i=1,#roles do
                assert(u.briefing.roleArt[i]:IsVisible())
                eq(u.briefing.roleArt[i].texture,u.picks[i].image.texture)
            end
        end
    end)

    test("the raid marker tray names and places all eight symbols and closes after selection",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd()
        more(u)["Clear map"]:click()
        tip(w,u,u.markToggle,"Raid markers","Drag Star or click to choose a marker.")
        u.rosterToggle:click()
        assert(u.rosterPanel:IsVisible())
        u.markToggle:click()
        assert(not u.rosterPanel:IsVisible() and u.markTray:IsVisible())
        u.markCover:click()
        assert(not u.markTray:IsVisible() and not u.pick)
        local page=c.app.plan.pages[1]
        local names={"Star","Circle","Diamond","Triangle","Moon","Square","Cross","Skull"}
        eq(#u.markButtons,#names)
        for i,name in ipairs(names) do
            u.markToggle:click()
            fits(u.markTray,u.frame)
            layout(u.markTray,u.markButtons)
            local btn=u.markButtons[i]
            local kind=string.char(64+i)
            eq(btn.token.kind,kind)
            eq(btn.image.texture,c.EC.Kit.asset("Marks/"..i))
            tip(w,u,btn,name)
            local x=45+i*75
            if i%2==0 then
                c:drag(390,15,x,175,.25,btn)
            else
                c:down(390,15,"LeftButton",btn)
                c:up(390,15)
                eq(u.pick.kind,kind)
                assert(u.markToggle.active and not u.markCover:IsVisible())
                c:down(x,175)
                c:up(x,175)
            end
            assert(not u.markCover:IsVisible() and not u.pick and not u.markToggle.active)
            eq(#page.tokens,i)
            eq(page.tokens[i].kind,kind)
            eq(page.tokens[i].x,x)
            eq(u.canvas.markers[i].icon.texture,btn.image.texture)
        end
    end)

    test("boss tools and placed portraits identify full names and only editors can right-click to erase",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd()
        u:navigate("map",11)
        local names={"Mave Whisperwind","Baelin Ashleaf","Elder Sendariel","Lady Starsong"}
        for i,name in ipairs(names) do
            local b=u.enemies[i]
            tip(w,u,b,name)
            assert(not b.caption:IsVisible())
        end
        u.action:click()
        w:advance(2)
        local v=g.app.window
        local page=l.app.plan.pages[1]
        local x,y=l.EC.Board.tokenPoint(page,1)
        l:cursor(x,y)
        g:cursor(x,y)
        w:advance(.4)
        for _,win in ipairs({u,v}) do
            assert(win.popup:IsVisible())
            eq(win.popup.text:GetText(),names[1])
            fits(win.popup,win.frame)
            fits(win.popup.text,win.popup)
        end
        local before=g:body()
        g:down(x,y,"RightButton")
        g:up(x,y)
        w:advance(.35)
        eq(g:body(),before)
        eq(#page.tokens,4)
        l:down(x,y,"RightButton")
        l:up(x,y)
        w:advance(.8)
        eq(#page.tokens,3)
        eq(#v.canvas.page.tokens,3)
        assert(not u.hoveredEnemy and not v.hoveredEnemy)
        assert(not u.popup:IsVisible() and not v.popup:IsVisible())
        u.undo:click()
        w:advance(.8)
        eq(g:body(),before)
        eq(v.popup.text:GetText(),names[1])
        g:cursor(-10,-10)
        w:advance(.4)
        assert(not v.popup:IsVisible(),"old boss name remained after leaving the map")
        l:cmd("stop")
        u:navigate("map",9)
        local detail=u.enemies[4].tipDetail
        assert(detail and detail:lower():find("heal",1,true))
        tip(w,u,u.enemies[4],"Ala'ro",detail)
        u:navigate("map",13)
        tip(w,u,u.phaseTabs[1],"Phase 1 of 1    ·    Phase 1","Click to rename.")
        local phases={"Opening","Spread","Stack","Final burn"}
        assert(l.app:renamePhase(phases[1]))
        for i=2,#phases do assert(l.app:addPhase(phases[i])) end
        for i,name in ipairs(phases) do
            local title="Phase "..i.." of 4    ·    "..name
            tip(w,u,u.phaseTabs[i],title)
            u.phaseTabs[i]:click()
            eq(u.phaseShown,i)
            assert(u.phaseTabs[i].active)
            assert(not u.drop or not u.drop:IsVisible())
            tip(w,u,u.phaseTabs[i],title,"Click to rename.")
            tip(w,u,u.enemies[1],"The Wild King")
            eq(u.heroID,136172)
        end
    end)

    test("More opens Settings and the old guide command expands Briefing on the same phase",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        c.env.Minimap=c.env.CreateFrame("Frame",nil,c.env.UIParent)
        c.env.Minimap:SetSize(160,160)
        local launcher=c.EC.Launcher.install(c.app)
        local u=c:cmd()
        local rows=more(u)
        assert(not rows["Player positions"] and not rows["Hide player positions"])
        rows.Settings:click()
        assert(launcher.fallback:IsVisible() and not u.drop:IsVisible())
        launcher.fallback.close:click()
        u.bossPick:click()
        layout(u.drop.panel,u.drop.rows)
        for i,boss in ipairs(c.EC.Hyjal.encounters) do
            local row=u.drop.rows[i]
            assert(row.caption:GetText():find(boss.n,1,true))
            assert(not row.actionIcon or not row.actionIcon:IsVisible(),"stale More icon in boss list")
        end
        u.drop.rows[13]:click()
        assert(c.app:addPhase("Burn"))
        u.phaseTabs[1]:click()
        more(u)
        u.drop:click()
        u.phaseTabs[2]:click()
        assert(not u.drop:IsVisible())
        eq(u.phaseShown,2)
        u.briefing.collapse:click()
        assert(not u.briefingFrame:IsVisible() and u.showBriefing:IsVisible())
        tip(w,u,u.showBriefing,"Briefing")
        more(u)
        u.drop:click()
        eq(u.phaseShown,2)
        u.showBriefing:click()
        assert(u.briefingFrame:IsVisible() and not u.showBriefing:IsVisible())
        assert(u.phaseTabs[2].active)
        u.briefing.tabs.notes:click()
        u.briefing.collapse:click()
        c:cmd("guide")
        c:cmd("guide")
        eq(u.mode,"map")
        assert(u.briefingFrame:IsVisible() and u.canvas.surface:IsVisible())
        eq(u.briefing.tab,"notes")
        eq(u.briefing.index,13)
        assert(not u.guideTab and not u.guideFrame and not u.guide and not c.EC.Guide)
        u:navigate("guide",1)
        eq(u.mode,"map")
        eq(u.boss,13)
        more(u).Settings:click()
        assert(launcher.fallback:IsVisible())
        launcher.fallback.close:click()
        eq(u.briefing.tab,"notes")
        eq(u.mode,"map")
        eq(u.boss,13)
        eq(u.phaseShown,2)
        assert(u.phaseTabs[2].active)
        eq(#w.messages,0)
    end)

    test("the old guide shortcut opens the selected map from a closed or custom board",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1,{lastView="guide",guideBoss=9,briefingCollapsed=true})
        local u=c:cmd("guide")
        local function expanded()
            eq(u.mode,"map")
            eq(u.boss,9)
            eq(u.briefing.index,9)
            assert(u.canvas.surface:IsVisible() and u.briefingFrame:IsVisible())
            assert(not u.guideTab and not u.guideFrame and not u.guide)
        end
        expanded()
        u.briefing.collapse:click()
        u.dismissMap:click()
        assert(not u.frame:IsVisible())
        c:cmd("guide")
        expanded()
        c:cmd("briefing")
        assert(not u.briefingFrame:IsVisible())
        c:cmd("generic")
        eq(u.mode,"generic")
        c:cmd("guide")
        expanded()
        eq(#w.messages,0)
    end)

    test("More offers only useful layout actions for the active phase",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd()
        local function available(expected)
            local rows=more(u)
            local wanted={["Rename phase"]=true,["Copy to next phase"]=true}
            for _,name in ipairs(expected) do wanted[name]=true end
            for name in pairs(edits) do eq(rows[name]~=nil,wanted[name]==true,name) end
            return rows
        end
        local starter=c.app:storedBody()
        available({"Save layout","Clear map"})
        u.drop:click()
        c:drag(100,-10,240,90,.2,u.picks[1])
        local saved=c.app:storedBody()
        assert(starter~=saved)
        available({"Save layout","Reset map","Clear map"})["Save layout"]:click()
        assert(c.app:hasBaseline())
        eq(c.app:storedBody(),saved,"saving changed the displayed map")
        available({"Reset map","Clear map"})["Clear map"]:click()
        eq(#c.app.plan.pages[1].tokens,0)
        available({"Save layout","Load layout","Reset map"})["Load layout"]:click()
        eq(c.app:storedBody(),saved)
        available({"Reset map","Clear map"})["Reset map"]:click()
        eq(c.app:storedBody(),starter)
        available({"Save layout","Load layout","Clear map"})
        u.drop:click()
        u.undo:click()
        eq(c.app:storedBody(),saved,"reset could not be undone")
        u.redo:click()
        eq(c.app:storedBody(),starter)
        more(u)["Clear map"]:click()
        u.tools.Arrow:click()
        c:drag(75,185,250,190,.25)
        eq(#c.app.plan.pages[1].arrows,1)
        available({"Save layout","Load layout","Reset map","Clear map"})["Clear map"]:click()
        eq(#c.app.plan.pages[1].arrows,0)
        available({"Save layout","Load layout","Reset map"})["Load layout"]:click()
        eq(c.app:storedBody(),saved)
        available({"Reset map","Clear map"})
        u.drop:click()
        u.bossPick:click()
        u.drop.rows[2]:click()
        available({"Save layout","Clear map"})
        u.drop:click()
        eq(#w.messages,0)
    end)

    test("full plans hide unavailable phase actions and keep replacement confirmations distinct",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1,nil,{854,480})
        local u=c:cmd()
        local limit=c.EC.Wire.MAX_PHASES
        for i=2,limit do assert(c.app:addPhase("North platform "..i)) end
        u.briefing.collapse:click()
        local final=more(u)
        assert(final["Delete phase"] and final["Rename phase"])
        assert(not final["Copy to next phase"] and not u.copyNext:IsEnabled() and not u.addPhase:IsVisible())
        final["Delete phase"]:click()
        plainRow(u.drop.rows[1])
        plainRow(u.drop.rows[2])
        layout(u.drop.panel,u.drop.rows)
        eq(u.drop.rows[1].caption:GetText(),"Delete North platform "..limit)
        u.drop.rows[2]:click()
        u.phaseTabs[limit-1]:click()
        assert(u.copyNext:IsEnabled() and not u.addPhase:IsVisible())
        local prior=more(u)
        prior["Copy to next phase"]:click()
        plainRow(u.drop.rows[1])
        plainRow(u.drop.rows[2])
        layout(u.drop.panel,u.drop.rows)
        eq(u.drop.rows[1].caption:GetText(),"Replace North platform "..limit)
        u.drop.rows[2]:click()
        eq(c.app.plan.active,limit-1)
        eq(#c.app.plan.phaseNames,limit)
        eq(#w.messages,0)
    end)

    test("More exposes the local player position toggle only when a map can show positions",function()
        local w=World.new(2,"RAID")
        local c=w:add(1)
        c.env.UnitPosition=function(unit)
            if unit=="player" then return 3000,5000,100,2981 end
        end
        local u=c:cmd()
        local body=c.app:storedBody()
        local function positionItem()
            local rows=more(u)
            assert(not (rows["Player positions"] and rows["Hide player positions"]))
            return rows["Player positions"] or rows["Hide player positions"]
        end
        local arena=c.EC.ArenaPosition
        arena.origins={}
        w:advance(1.2)
        assert(not positionItem(),"missing map calibration")
        u.drop:click()
        local center={north=3000,west=5000,z=100,instance=2981}
        arena.origins[1]=arena.calibrate(1,center,360,200)
        w:advance(1.2)
        assert(u.positionLayer and u.positionLayer:IsVisible())
        positionItem():click()
        assert(not u.positionLayer or not u.positionLayer:IsVisible())
        positionItem():click()
        assert(u.positionLayer and u.positionLayer:IsVisible())
        w:lock(true)
        w:advance(.5)
        assert(not positionItem(),"unavailable positions still offered in combat")
        u.drop:click()
        w:lock(false)
        w:advance(1.3)
        positionItem():click()
        assert(c.app.hidePositions)
        w:lock(true)
        w:advance(.5)
        assert(not positionItem(),"an earlier hidden layer still offered positions in combat")
        u.drop:click()
        w:lock(false)
        w:advance(1.3)
        assert(positionItem(),"positions could not be restored after combat")
        u.drop:click()
        eq(c.app:storedBody(),body)
        u:navigate("map",2)
        w:advance(1.3)
        assert(not positionItem(),"an earlier hidden layer leaked into an uncalibrated map")
        u.drop:click()
        eq(#w.messages,0)
    end)

    test("leaders present and stop, viewers highlight locally and return from inspecting another arena",function()
        local w=World.new(2,"PARTY")
        local l,g=w:add(1),w:add(2)
        local u,v=l:cmd(),g:cmd()
        assert(u.action:IsEnabled() and not v.action:IsEnabled())
        tip(w,v,v.action,"Starter")
        tip(w,u,u.action,"Start live")
        more(v)
        v.drop:click()
        u.action:click()
        w:advance(2)
        assert(l.app.net.out and g.app.net.remote)
        eq(u.action.caption:GetText(),"Live")
        eq(u.action.ecName,"Stop live")
        u.action:invoke("OnEnter")
        w:advance(.4)
        eq(u.action.caption:GetText(),"Stop")
        eq(u.tip.title:GetText(),"Stop live")
        u.action:invoke("OnLeave")
        w:advance(.4)
        eq(u.action.caption:GetText(),"Live")
        assert(v.action:IsEnabled() and not v.palette:IsVisible() and not v.toolbar:IsVisible())
        assert(not v.phaseTabs[1]:IsEnabled())
        tip(w,v,v.phaseTabs[1],"Phase 1 of 1    ·    Phase 1","Following the leader")
        local highlight=g.app.db.highlight
        local body=g:body()
        v.action:click()
        eq(g.app.db.highlight,not highlight)
        w:advance(.4)
        eq(g:body(),body)
        for _,win in ipairs({u,v}) do
            header(win)
            more(win)
            win.drop:click()
            win.briefing.tabs.calls:click()
            win.briefing.collapse:click()
            win.showBriefing:click()
            eq(win.mode,"map")
            eq(win.briefing.tab,"calls")
            eq(win.briefing.index,u.boss)
            header(win)
            assert(win.action:IsVisible() and not win.back:IsVisible())
        end
        v.bossPick:click()
        v.drop.rows[2]:click()
        header(v)
        assert(v.inspect and not v.action:IsVisible() and v.back:IsVisible())
        tip(w,v,v.back,"Return to live")
        v.back:click()
        eq(v.mode,"map")
        eq(v.boss,u.boss)
        eq(g:body(),body)
        assert(v.action:IsVisible() and not v.back:IsVisible())
        w:lock(true)
        w:advance(.6)
        eq(u.action.caption:GetText(),"Paused")
        w:lock(false)
        w:advance(.8)
        eq(u.action.caption:GetText(),"Live")
        u.action:click()
        w:advance(.8)
        assert(not l.app.net.out and g.app.net.remote.ended)
        eq(u.action.caption:GetText(),"Start live")
    end)

    test("custom boards restore the original header and leave no stale live icons when switching back",function()
        local w=World.new(2,"PARTY")
        local l=w:add(1)
        w:add(2)
        local u=l:cmd()
        u.briefing.collapse:click()
        l:cmd("generic")
        eq(u.mode,"generic")
        for _,f in ipairs({u.bossPick,u.hero,u.dismissMap,u.showBriefing,u.action.symbol,u.previous,u.nextBoss,
            u.addPhase,u.phaseTabs[1],u.saveLayout,u.loadLayout,u.copyNext,
            u.action.edge,u.action.body,u.briefingFrame}) do assert(not f:IsVisible()) end
        assert(not u.guideTab and not u.guideFrame and not u.guide)
        for _,f in ipairs({u.more,u.title,u.status,u.minus,u.percent,u.plus,u.close,u.bossTab,
            u.room,u.slot,u.phaseLabel,u.bossControl,u.action}) do assert(f:IsVisible()) end
        layout(u.header,{u.title,u.status,u.minus,u.percent,u.plus,u.close,u.bossTab,
            u.prevSlot,u.slot,u.nextSlot,u.room,u.action,u.more})
        local original=l.app:storedBody()
        local function confirm()
            more(u)["Clear map"]:click()
            local rows=u.drop.rows
            plainRow(rows[1])
            plainRow(rows[2])
            eq(rows[1].caption:GetText(),"Confirm clear")
            eq(rows[2].caption:GetText(),"Cancel")
            eq(l.app:storedBody(),original)
            return rows
        end
        confirm()[2]:click()
        eq(l.app:storedBody(),original)
        confirm()
        w:advance(3.5)
        assert(not u.drop:IsVisible(),"expired confirmation stayed active")
        eq(l.app:storedBody(),original)
        confirm()[1]:click()
        eq(#l.app.plan.pages[1].tokens,0)
        eq(#l.app.plan.pages[1].arrows,0)
        assert(u.popup:IsVisible())
        fits(u.popup,u.frame)
        fits(u.popup.text,u.popup)
        w:advance(3.5)
        assert(not u.popup:IsVisible())
        u.undo:click()
        eq(l.app:storedBody(),original)
        strip(l)
        eq(u.action.caption:GetText(),"Start live")
        u.action:invoke("OnEnter")
        w:advance(.4)
        assert(not u.tip:IsVisible(),"map tooltip leaked onto the custom board")
        u.action:invoke("OnLeave")
        u.bossTab:click()
        header(u)
        strip(l)
        assert(u.action.symbol:IsVisible() and u.showBriefing:IsVisible())
        u.showBriefing:click()
        assert(u.briefingFrame:IsVisible())
        tip(w,u,u.action,"Start live")
        eq(#w.messages,0)
    end)
end
