-- Run all map-copy interactions in the Lua fixture. A spy counts any
-- attempted native screenshot, without accessing a screen or clipboard.
return function(World,test,eq)
    local function hook(c)
        local calls={}
        c.env.Screenshot=function()
            calls[#calls+1]=c.w.now
        end
        return calls
    end

    local function solo(size)
        local w=World.new(1,"SOLO")
        local c=w:add(1,nil,size)
        local calls=hook(c)
        return w,c,c:cmd("map"),calls
    end

    local function closed(u)
        assert(not u.capturing)
        assert(not u.captureView or not u.captureView.frame:IsVisible())
    end

    local function near(a,b)
        assert(math.abs(a-b)<.001,tostring(a).." differs from "..tostring(b))
    end

    local function inside(f,parent)
        while f do
            if f==parent then return true end
            f=f:GetParent()
        end
        return false
    end

    -- Compare physical screen coordinates at different UI and board scales.
    -- Only the boss, phase and map belong inside the frame the player snips.
    local function checkCard(c,view)
        local sw,sh=c.screenW,c.screenH
        local s=math.min(sw/768,sh/548)
        local l,t=(sw-720*s)/2,(sh-512*s)/2
        local function rectangle(widget,left,top,width,height)
            local x,y,w,h=widget:box()
            near(x,left)
            near(y,top)
            near(w,width)
            near(h,height)
        end
        assert(view.frame:IsVisible() and view.frame.mouse and not view.canvas.surface.mouse)
        assert(view.frame.keyboard and view.frame.propagate)
        rectangle(view.frame,0,0,sw,sh)
        rectangle(view.sheet,l,t,720*s,512*s)
        rectangle(view.card,l,t,720*s,440*s)
        rectangle(view.canvas.surface,l,t+40*s,720*s,400*s)
        eq(view.keys:GetText(),"Win+Shift+S")
        assert(view.hint:GetText():find("gold frame",1,true))
        assert(view.paste:GetText():find("Ctrl+V",1,true))
        eq(view.done.caption:GetText(),"Done")
        local matte,rim,escape
        local controls={view.keys,view.hint,view.paste,view.done}
        for _,f in ipairs(c.widgets) do
            if f:IsVisible() and f.kind=="Texture" and f:GetParent()==view.frame then
                rectangle(f,0,0,sw,sh)
                assert(f.color and f.color[4]==1 and f.alpha==1,"the board must be covered")
                matte=true
            elseif f:IsVisible() and f:GetParent()==view.sheet and f.kind=="Texture" and f:GetWidth()>720 then
                rectangle(f,l-2*s,t-2*s,724*s,444*s)
                assert(f.color[1]>f.color[2] and f.color[2]>f.color[3] and f.color[4]==1)
                rim=true
            elseif f:IsVisible() and f:GetParent()==view.sheet and f.kind=="FontString" and f:GetText()=="Esc" then
                escape=true
                controls[#controls+1]=f
            elseif f:IsVisible() and inside(f,view.card) then
                assert(f.kind~="Button","interactive control inside the copied map")
                if f:GetParent()==view.card and f.kind=="FontString" then
                    assert(f==view.title or f==view.detail,"unexpected header text")
                end
                assert(f:GetParent()~=view.card or f.kind~="Texture" or f.layer~="ARTWORK",
                    "obsolete screenshot markers on the card")
            end
        end
        assert(matte and rim and escape,"missing background, gold frame or Escape hint")
        assert(l>2*s and t>2*s and l+722*s<=sw and t+512*s<=sh,"snip is outside the screen")
        for i,f in ipairs(controls) do
            assert(f:IsVisible())
            local x,y,w,h=f:box()
            assert(x>=l-.01 and x+w<=l+720*s+.01 and y>=t+442*s and y+h<=t+512*s+.01,
                "instructions or Done clipped or inside the image")
            local label=f.caption or f
            assert(label:GetUnboundedStringWidth()<=label:GetWidth() and label:GetStringHeight()<=label:GetHeight(),
                "clipped instruction: "..label:GetText())
            for j=1,i-1 do
                local a,b,u,v=controls[j]:box()
                assert(x+w<=a+.01 or a+u<=x+.01 or y+h<=b+.01 or b+v<=y+.01,"overlapping instructions")
            end
        end
        local tx,ty,tw,th=view.title:box()
        local dx,dy,dw,dh=view.detail:box()
        assert(tx>=l and tx+tw<=dx and dx+dw<=l+720*s+.01,"overlapping boss and phase")
        assert(ty>=t-.01 and dy>=t-.01 and ty+th<=t+40*s+.01 and dy+dh<=t+40*s+.01)
    end

    test("manual Copy map keeps all instructions outside the clean snip across screen shapes and scales",function()
        for _,size in ipairs({{854,480,1},{1024,1024,.8},{1920,1080,.71},{3440,1440,1.2}}) do
            local w,c,u,calls=solo(size)
            local scale=size[3]
            c.env.UIParent:SetScale(scale)
            c.env.UIParent:SetSize(size[1]/scale,size[2]/scale)
            u:navigate("map",5,true)
            assert(c.app:addPhase("Stack at the gate"))
            u:zoom(-.2)
            w:advance(.5)
            assert(u.copyMap:IsVisible() and u.copyMap:IsEnabled())
            assert(u.copyMap.tipDetail:find("Win+Shift+S",1,true))
            eq(u.copyMap.ecName,"Copy map")
            eq(u.captureView,nil)
            eq(#calls,0)
            local body=c.app:storedBody()
            u.copyMap:click()
            local view=assert(u.captureView)
            checkCard(c,view)
            eq(view.title:GetText(),c.EC.Hyjal.encounters[5].n)
            eq(view.detail:GetText(),"Stack at the gate")
            assert(view.title:GetUnboundedStringWidth()<=view.title:GetWidth())
            assert(view.detail:GetUnboundedStringWidth()<=view.detail:GetWidth())
            eq(view.canvas.page.boss,5)
            eq(view.canvas.page.phase,2)
            eq(c.app:storedBody(),body)
            eq(#w.messages,0)
            eq(#calls,0)
            view.done:click()
            closed(u)
            assert(u.frame:IsVisible())
            eq(c.app:storedBody(),body)
        end
    end)

    test("a private leader map stays private and waits indefinitely for Done or Escape without a screenshot",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local calls=hook(l)
        local u=l:cmd("map")
        local body=l.app:storedBody()
        assert(not l.driver.registered.SCREENSHOT_SUCCEEDED and not l.driver.registered.SCREENSHOT_FAILED)
        u.copyMap:click()
        local view,first=assert(u.captureView),assert(u.capturing)
        local widgets=#l.widgets
        u.copyMap:click()
        eq(u.capturing,first)
        view.frame:invoke("OnKeyDown","S")
        assert(view.frame.propagate and view.frame:IsVisible())
        w:advance(65,.2)
        l:event("SCREENSHOT_SUCCEEDED")
        l:event("SCREENSHOT_FAILED")
        eq(u.capturing,first)
        assert(view.frame:IsVisible() and u.frame:IsVisible())
        eq(#calls,0)
        view.frame:invoke("OnKeyDown","ESCAPE")
        assert(not view.frame.propagate,"Escape must stop before reaching the board")
        closed(u)
        assert(u.frame:IsVisible())
        -- No delay or helper is needed before a second snip.
        u.copyMap:click()
        eq(u.captureView,view)
        assert(view.frame:IsVisible() and view.frame.propagate)
        view.done:click()
        closed(u)
        assert(u.frame:IsVisible() and not l.app.net.out and not g.app.net.remote)
        eq(#l.widgets,widgets)
        eq(l.app:storedBody(),body)
        eq(#calls,0)
        eq(#w:withoutDiscovery(),0)
    end)

    test("Done and Escape return to the same live session with the active map and selection intact",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local calls=hook(l)
        local u=l:cmd("map")
        l:cmd("live")
        w:advance(1)
        local session=assert(l.app.net.out)
        local body=l.app:storedBody()
        local boss=l.app.plan.pages[1].tokens[1]
        l:drag(boss.x-38,boss.y-38,boss.x+38,boss.y+38,.2)
        local selection=assert(u.selection)
        for _,how in ipairs({"Escape","Done"}) do
            u.copyMap:click()
            local view=assert(u.captureView)
            assert(view.frame.propagate and view.frame:IsVisible())
            w:advance(.7)
            if how=="Escape" then
                assert(not l.EC.Selection.escape(u),"the editor must not consume Escape during a snip")
                view.frame:invoke("OnKeyDown","ESCAPE")
                assert(not view.frame.propagate)
            else view.done:click() end
            closed(u)
            w:advance(.7)
            assert(u.frame:IsVisible() and g.app.window.frame:IsVisible())
            eq(u.selection,selection)
            eq(l.app.net.out,session)
            eq(g.app.net.remote.sid,session.sid)
            assert(not g.app.net.remote.ended)
            eq(l.app:storedBody(),body)
            eq(g:body(),body)
        end
        eq(#calls,0)
        for _,m in ipairs(w.messages) do assert(m.data:sub(1,1)~="X","sent a session end") end
    end)

    test("the frozen card excludes pending drags, selection handles, floating reactions and live raid positions",function()
        local w=World.new(3,"RAID")
        local l,a,g=w:add(1),w:add(2),w:add(3)
        local calls=hook(l)
        w:assistant(2,true)
        w:advance(.4)
        local u=l:cmd("map")
        local A=l.EC.ArenaPosition
        local origin={north=3000,west=5000,z=100,instance=2981}
        A.origins={[1]=A.calibrate(1,origin,360,200)}
        l.env.UnitPosition=function(unit)
            if unit=="player" then return 3000,5000,100,2981 end
            if unit=="raid2" then return 3016,5010,100,2981 end
        end
        l.app:edit(function(_,page)
            page.tokens[2]={kind="t",num=1,x=180,y=140,alias="West"}
            page.tokens[3]={kind="A",anchor=2,x=198,y=122}
            page.arrows[1]={anchor=2,x=180,y=140,tx=270,ty=190}
        end)
        l:cmd("live")
        w:advance(1.8)
        local body=l.app:storedBody()
        local page=l.app.plan.pages[1]
        l:drag(108,83,303,220,.2)
        assert(u.selection and u.canvas.handles.last>0)
        local boss=page.tokens[1]
        a:down(boss.x,boss.y)
        a:cursor(552,275)
        w:advance(.42)
        assert(g.EC.Reactions.send(g.app,1))
        w:advance(.3)
        assert(u.emotes.active>0 and u.positionLayer:IsVisible() and u.positions.count==2)
        eq(u.canvas.markers[1].ecX,552)
        assert(boss.x~=552)
        u.copyMap:click()
        local view=assert(u.captureView)
        local canvas=view.canvas
        assert(canvas.page~=page and canvas.page.tokens[1]~=boss and canvas.page.arrows[1]~=page.arrows[1])
        eq(canvas.markers[1].ecX,boss.x)
        eq(canvas.markers[2].text:GetText(),"West")
        eq(canvas.page.tokens[3].anchor,2)
        eq(canvas.heads.last,1)
        eq(canvas.handles.last,0)
        assert(not canvas.selection and not canvas.current and not canvas.highlight)
        for _,f in ipairs(l.widgets) do
            if f:IsVisible() and inside(f,view.frame) then
                if type(f.texture)=="string" then
                    assert(not f.texture:find("UnitDot",1,true))
                    assert(not f.texture:find("Emote",1,true))
                end
                if f.kind=="FontString" then
                    assert(f:GetText()~="You" and f:GetText()~=u.positionLayer.pool[2].name:GetText())
                end
            end
        end
        eq(l.app:storedBody(),body)
        a.app.window:cancel()
        l.app:edit(function(_,p)
            p.tokens[1].x=370
            p.tokens[2].alias="East"
            p.arrows[1].tx=388
        end)
        w:advance(.75)
        eq(#calls,0)
        eq(g:body(),l.app:storedBody())
        assert(g:body()~=body)
        assert(canvas.page.tokens[1].x~=370)
        eq(canvas.page.tokens[2].alias,"West")
        eq(canvas.page.arrows[1].tx,270)
        view.done:click()
        closed(u)
    end)

    test("a placed ability and range ring survive a snip without the editor's unfinished arrow",function()
        local w,c,u,calls=solo()
        c.app:edit(function(_,p)
            p.tokens[2]={kind="s",spell=1,x=200,y=220,alias="Out"}
        end)
        local body=c.app:storedBody()
        u.tools.Arrow:click()
        c:down(200,220)
        c:up(200,220)
        c:cursor(420,320)
        w:advance(.23)
        assert(u.arrowStart and u.canvas.current.op=="A" and u.canvas.heads.last==1)
        u.copyMap:click()
        local card=u.captureView.canvas
        eq(card.markers[2].ecSpell,1)
        eq(card.markers[2].text:GetText(),"Out")
        assert(card.spellLayer:IsVisible() and card.spellLayer.count==1)
        eq(#card.page.arrows,0)
        eq(card.heads.last,0)
        eq(card.handles.last,0)
        w:advance(.23)
        eq(#calls,0)
        u.captureView.done:click()
        closed(u)
        eq(c.app:storedBody(),body)
        assert(u.arrowStart and u.canvas.current.op=="A")
    end)

    test("replacing a page closes the frozen overlay and reusing the card clears previous markers and arrows",function()
        local w,c,u,calls=solo()
        u:navigate("map",11,true)
        c.app:edit(function(_,p) p.arrows[1]={anchor=1,x=336,y=110,tx=485,ty=264} end)
        u.copyMap:click()
        local view=assert(u.captureView)
        assert(view.canvas.markers[4]:IsVisible() and view.canvas.heads.last==1)
        assert(c.app:addPhase("Spread"))
        w:advance(.3)
        closed(u)
        eq(#calls,0)
        u:navigate("map",1,false)
        u.copyMap:click()
        eq(u.captureView,view)
        eq(view.title:GetText(),c.EC.Hyjal.encounters[1].n)
        eq(view.detail:GetText(),"Phase 1")
        eq(view.canvas.page.boss,1)
        assert(view.canvas.markers[1]:IsVisible() and not view.canvas.markers[2]:IsVisible())
        eq(view.canvas.heads.last,0)
        assert(not view.canvas.lines[1].line:IsVisible())
        w:advance(.2)
        eq(#calls,0)
        view.done:click()
        closed(u)
    end)

    test("assistants and spectators cannot force capture, including before a live broadcast or during a role change",function()
        local w=World.new(3,"RAID")
        local l,a,g=w:add(1),w:add(2),w:add(3)
        local lc,ac,gc=hook(l),hook(a),hook(g)
        w:assistant(2,true)
        w:advance(.4)
        local u=l:cmd("map")
        a:cmd("map")
        g:cmd("map")
        local function denied(c)
            local win=c.app.window
            assert(not win.copyMap:IsVisible())
            win.copyMap:invoke("OnClick","LeftButton")
            closed(win)
        end
        assert(a.app:editable() and not g.app:editable())
        denied(a)
        denied(g)
        l:cmd("live")
        w:advance(1.5)
        assert(a.app.coedit)
        denied(a)
        denied(g)
        u.copyMap:click()
        assert(u.capturing)
        w.leader=3
        w:advance(.2)
        closed(u)
        u.copyMap:invoke("OnClick","LeftButton")
        closed(u)
        w:notify("PARTY_LEADER_CHANGED")
        w:advance(.3)
        eq(#lc+#ac+#gc,0)
    end)

    test("hidden maps, open inputs, active gestures and combat cannot capture or leave a stuck overlay",function()
        local w,c,u,calls=solo()
        u:navigate("generic")
        assert(not u.copyMap:IsVisible())
        u.copyMap:invoke("OnClick","LeftButton")
        closed(u)
        u:navigate("map",1)
        u.frame:Hide()
        u.copyMap:invoke("OnClick","LeftButton")
        closed(u)
        c:cmd("map")
        local boss=c.app.plan.pages[1].tokens[1]
        c:down(boss.x,boss.y)
        assert(u.gesture)
        u.copyMap:click()
        closed(u)
        c:up(boss.x,boss.y)
        u:editIcon(1)
        assert(u.activeInput)
        u.copyMap:click()
        closed(u)
        u:dismiss()
        for _,event in ipairs({"PLAYER_REGEN_DISABLED","ENCOUNTER_START","DISPLAY_SIZE_CHANGED",
            "UI_SCALE_CHANGED","PLAYER_ENTERING_WORLD","GROUP_LEFT","PARTY_LEADER_CHANGED"}) do
            u.copyMap:click()
            assert(u.capturing)
            c:event(event)
            closed(u)
            if event=="ENCOUNTER_START" then c:event("ENCOUNTER_END") end
            w:advance(.5)
        end
        u.copyMap:click()
        w.combat=true
        w:advance(.2)
        closed(u)
        u.copyMap:click()
        closed(u)
        w.combat=false
        w:lock(true)
        u.copyMap:invoke("OnClick","LeftButton")
        closed(u)
        w:lock(false)
        w:advance(.5)
        u.copyMap:click()
        assert(u.capturing)
        u.frame:Hide()
        closed(u)
        w:advance(1)
        eq(#calls,0)
    end)

    test("no native screenshot function is needed and a hidden overlay is safely reusable",function()
        local w,c,u,calls=solo()
        c.env.Screenshot=nil
        u.copyMap:click()
        local view=assert(u.captureView)
        w:advance(4)
        assert(u.capturing and view.frame:IsVisible())
        view.frame:Hide()
        w:advance(.25)
        closed(u)
        assert(u.frame:IsVisible())
        c.env.Screenshot=function()
            calls[#calls+1]=w.now
            error("Copy map must never call Screenshot")
        end
        u.copyMap:click()
        w:advance(4)
        eq(u.captureView,view)
        assert(u.capturing and view.frame:IsVisible())
        view.done:click()
        closed(u)
        eq(#calls,0)
    end)
end
