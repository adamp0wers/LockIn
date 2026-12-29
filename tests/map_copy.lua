-- Exercise the real button, OnUpdate and screenshot events with a local
-- function in each simulated WoW client. No screen or clipboard access.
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

    -- These are the sample locations and RGB values used by MarkedMap.cs.
    -- Derive them from screen dimensions, independently of the frame anchors.
    local function checkCard(c,view)
        local sw,sh=c.screenW,c.screenH
        local s=math.min(sw/784,sh/504)
        local l,t=(sw-720*s)/2,(sh-440*s)/2
        local function rectangle(widget,left,top,width,height)
            local x,y,w,h=widget:box()
            near(x,left)
            near(y,top)
            near(w,width)
            near(h,height)
        end
        assert(view.frame:IsVisible() and view.frame.mouse and not view.canvas.surface.mouse)
        rectangle(view.frame,0,0,sw,sh)
        rectangle(view.card,l,t,720*s,440*s)
        rectangle(view.canvas.surface,l,t+40*s,720*s,400*s)
        local colors={T={16,218,202},G={255,173,26},P={174,79,255}}
        local centers={6,22,38,682,698,714}
        local expected={}
        for row,order in ipairs({"TGPPTG","GPTTPG"}) do
            for i,x in ipairs(centers) do
                expected[#expected+1]={x=x,y=row==1 and -14 or 454,color=colors[order:sub(i,i)]}
            end
        end
        local matte
        for _,f in ipairs(c.widgets) do
            if f:IsVisible() and f.kind=="Texture" and f:GetParent()==view.frame then
                rectangle(f,0,0,sw,sh)
                for i=1,3 do eq(f.color[i],0) end
                eq(f.color[4],1)
                matte=true
            elseif f:IsVisible() and f:GetParent()==view.card and f.kind=="Texture" and f.layer=="ARTWORK" then
                local x,y,w,h=f:box()
                local match
                for _,m in ipairs(expected) do
                    if math.abs((x+w/2-l)/s-m.x)<.001 and math.abs((y+h/2-t)/s-m.y)<.001 then
                        match=m
                    end
                end
                assert(match and not match.found,"unexpected registration square")
                match.found=true
                near(w,12*s)
                near(h,12*s)
                for i=1,3 do near(255*f.color[i],match.color[i]) end
                eq(f.color[4],1)
            end
        end
        assert(matte,"capture needs a full opaque black background")
        for _,m in ipairs(expected) do assert(m.found,"missing registration square") end
    end

    test("private map capture requires a button click and matches the desktop crop at different aspect ratios",function()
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
            u.frame:Hide()
            closed(u)
        end
    end)

    test("capture waits for time and three frames, sends once, handles both native events and throttles repeats",function()
        local w,c,u,calls=solo()
        c:event("SCREENSHOT_FAILED")
        closed(u)
        u.copyMap:click()
        local first=assert(u.capturing)
        c:event("SCREENSHOT_SUCCEEDED")
        u.copyMap:click()
        eq(u.capturing,first)
        w:advance(.11,.01)
        eq(#calls,0)
        w:advance(.02,.01)
        eq(#calls,1)
        assert(calls[1]>=.12 and u.captureView.frame:IsVisible())
        w:advance(.3)
        eq(#calls,1)
        c:event("SCREENSHOT_SUCCEEDED")
        closed(u)
        assert(u.notice:find("Map saved",1,true) and u.notice:find("Map Clipboard",1,true))
        local message=u.notice
        c:event("SCREENSHOT_FAILED")
        eq(u.notice,message)
        u.copyMap:click()
        closed(u)
        w:advance(1.2)
        u.copyMap:click()
        w:advance(.2,.2)
        w:advance(.03,.03)
        eq(#calls,1)
        w:advance(.03,.03)
        eq(#calls,2)
        c:event("SCREENSHOT_FAILED")
        closed(u)
        assert(u.notice:find("failed") and u.notice:find("Win+Shift+S",1,true))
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
        eq(#calls,1)
        eq(g:body(),l.app:storedBody())
        assert(g:body()~=body)
        assert(canvas.page.tokens[1].x~=370)
        eq(canvas.page.tokens[2].alias,"West")
        eq(canvas.page.arrows[1].tx,270)
        l:event("SCREENSHOT_SUCCEEDED")
        closed(u)
    end)

    test("a placed ability and range ring survive capture without the editor's unfinished arrow",function()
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
        eq(#calls,1)
        c:event("SCREENSHOT_SUCCEEDED")
        eq(c.app:storedBody(),body)
        assert(u.arrowStart and u.canvas.current.op=="A")
    end)

    test("replacing a page cancels the pending shot and reusing the card clears previous markers and arrows",function()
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
        eq(#calls,1)
        c:event("SCREENSHOT_SUCCEEDED")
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
        for _,mode in ipairs({"guide","generic"}) do
            u:navigate(mode)
            assert(not u.copyMap:IsVisible())
            u.copyMap:invoke("OnClick","LeftButton")
            closed(u)
        end
        u:navigate("map",1)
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

    test("missing, failing, throwing or silent screenshot APIs release the card and allow retry",function()
        local w,c,u,calls=solo()
        local screenshot=c.env.Screenshot
        c.env.Screenshot=nil
        u.copyMap:click()
        closed(u)
        assert(u.notice:find("unavailable"))
        for _,result in ipairs({"false","exception","silent"}) do
            c.env.Screenshot=function()
                screenshot()
                if result=="false" then return false end
                if result=="exception" then error("native API failure") end
            end
            u.copyMap:click()
            w:advance(.25)
            if result=="silent" then
                assert(u.capturing and u.capturing.sent)
                w:advance(3)
                assert(u.notice:find("timed out"))
            else assert(u.notice:find("failed")) end
            closed(u)
            w:advance(1.2)
        end
        eq(#calls,3)
        c.env.Screenshot=function()
            screenshot()
            c:event("SCREENSHOT_SUCCEEDED")
        end
        u.copyMap:click()
        w:advance(.25)
        eq(#calls,4)
        closed(u)
        assert(u.notice:find("Map saved",1,true))
    end)
end
