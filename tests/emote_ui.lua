return function(World,test,eq)
    local function live(generic)
        local w=World.new(3,"RAID")
        local host=w:add(1,nil,{1920,1080})
        local assist=w:add(2,nil,{1366,768})
        local viewer=w:add(3,nil,{854,480})
        w:assistant(2,true)
        w:advance(.3)
        if generic then host:cmd("generic") end
        host:cmd("live")
        w:advance(1.8)
        return w,host,assist,viewer
    end

    local function inside(f,parent)
        local x,y,w,h=f:box()
        local a,b,p,q=parent:box()
        assert(f:IsVisible() and w>0 and h>0 and x>=a-.1 and x+w<=a+p+.1
            and y>=b-.1 and y+h<=b+q+.1,"reaction outside map or window")
    end

    local function sent(w)
        local n=0
        for _,m in ipairs(w.messages) do if m.data:sub(1,2)=="Re" then n=n+1 end end
        return n
    end

    local function presenter(c)
        local e=assert(c.app.window.emotes)
        assert(e.layer:IsVisible(),"presenter must still see incoming reactions")
        assert(not e.button:IsShown() and not e.palette:IsShown() and not e.progress:IsVisible())
        for _,b in ipairs(e.choices) do assert(not b:IsVisible()) end
    end

    test("only assistants and spectators have a reaction button and ten named choices",function()
        local w,host,assist,viewer=live()
        presenter(host)
        local hidden=host.app.window.emotes
        hidden.button:invoke("OnClick","LeftButton")
        hidden.choices[1]:invoke("OnClick","LeftButton")
        presenter(host)
        local names={"Up Vote","Down Vote","Cry","Laugh","Love","Clap","Wow","Thinking","Angry","Celebrate"}
        for _,c in ipairs({assist,viewer}) do
            local u=c.app.window
            local e=assert(u.emotes)
            local map=u.canvas.surface
            inside(e.button,map)
            local x,y=e.button:box()
            local mx,my,mw,mh=map:box()
            assert(x>mx+.9*mw and y>my+.85*mh)
            eq(e.button.icon.texture,c.EC.Kit.asset("UI/Emote04"))
            assert(not e.palette:IsVisible() and not e.progress:IsVisible())
            e.button:invoke("OnEnter")
            w:advance(.2)
            inside(u.tip,u.content)
            eq(u.tip.title:GetText(),"Reactions")
            e.button:click()
            e.button:invoke("OnLeave")
            inside(e.palette,map)
            eq(#e.choices,#names)
            for i,b in ipairs(e.choices) do
                inside(b,e.palette)
                eq(b.ecName,names[i])
                eq(b.icon.texture,c.EC.Kit.asset(string.format("UI/Emote%02d",i)))
                b:invoke("OnEnter")
                w:advance(.2)
                inside(u.tip,u.content)
                eq(u.tip.title:GetText(),names[i])
                assert(b.ring:IsVisible())
                b:invoke("OnLeave")
                assert(not b.ring:IsVisible() and not u.tip:IsVisible())
            end
            w:advance(.5)
            assert(not e.palette:IsVisible())
        end
        eq(sent(w),0,"hover traffic")
    end)

    test("a spectator click floats once at every rank and shows a one-second cooldown",function()
        local w,host,assist,viewer=live()
        local wire=host.EC.Wire.encode(host.app.plan)
        local e=viewer.app.window.emotes
        e.button:click()
        e.choices[5]:click()
        assert(not e.palette:IsVisible() and e.progress:IsVisible())
        local width=e.progress:GetWidth()
        e.button:click()
        assert(not e.choices[4]:IsEnabled())
        e.choices[4]:invoke("OnClick","LeftButton")
        w:advance(.25)
        eq(sent(w),1)
        presenter(host)
        assert(e.progress:GetWidth()<width and e.button.icon.alpha<1)
        for _,c in ipairs(w.clients) do
            local ui=c.app.window.emotes
            eq(ui.active,1)
            eq(ui.floats[1].texture,c.EC.Kit.asset("UI/Emote05"))
            assert(ui.floats[1]:IsVisible())
        end
        w:advance(.7)
        assert(not e.choices[1]:IsEnabled())
        w:advance(.06)
        assert(e.choices[1]:IsEnabled() and not e.progress:IsVisible())
        eq(e.button.icon.alpha,1)
        e.choices[1]:click()
        w:advance(.3)
        eq(sent(w),2)
        eq(assist.app.window.emotes.active,2)
        eq(host.EC.Wire.encode(host.app.plan),wire,"reaction changed the plan")
        eq(viewer:body(),wire)
    end)

    test("reaction textures rise, drift and fade without blocking drawing or growing the pool",function()
        local w,host=live(true)
        local u,E=host.app.window,host.EC.Emotes
        local e,map=u.emotes,u.canvas.surface
        eq(u.mode,"generic")
        presenter(host)
        assert(map.mouse and not e.layer.mouse)
        E.float(u,0)
        E.float(u,11)
        eq(e.active,0)
        for i=1,40 do E.float(u,(i-1)%10+1) end
        eq(#e.floats,40)
        local allocated=#host.widgets
        for i=1,100 do E.float(u,(i-1)%10+1) end
        eq(#host.widgets,allocated)
        eq(e.active,40)
        for _,f in ipairs(e.floats) do
            inside(f,map)
            eq(f.kind,"Texture")
            eq(f:GetWidth(),40)
            eq(f:GetHeight(),40)
            assert(not f.mouse)
        end
        local f=e.floats[1]
        local x,y=f:box()
        local _,top,_,height=map:box()
        assert(y>top+.9*height)
        w:advance(.6,.05)
        local dx,dy=f:box()
        assert(dx~=x and dy<y and f.alpha==1)
        local centers={}
        for _,item in ipairs(e.floats) do
            local a,b=item:GetCenter()
            for _,p in ipairs(centers) do
                assert((a-p[1])^2+(b-p[2])^2>=30^2,"simultaneous reactions overlap")
            end
            centers[#centers+1]={a,b}
        end
        w:advance(2.15,.05)
        for _,item in ipairs(e.floats) do
            inside(item,map)
            assert(item.alpha>0 and item.alpha<1)
        end
        local _,higher=f:box()
        assert(dy-higher>90*f:GetEffectiveScale())
        w:advance(.4)
        eq(e.active,0)
        for _,item in ipairs(e.floats) do assert(not item:IsVisible()) end
        eq(sent(w),0)
    end)

    test("the reaction button moves from a promoted assistant to the former leader",function()
        local w,host,assist,viewer=live()
        presenter(host)
        local e=assist.app.window.emotes
        e.button:click()
        e.choices[4]:click()
        w:advance(.25)
        eq(sent(w),1)
        eq(e.active,1)
        eq(host.app.window.emotes.active,1)
        e.button:click()
        assert(e.palette:IsVisible())
        w.leader=2
        w:notify("GROUP_ROSTER_UPDATE")
        w:advance(1.4)
        assert(assist.app.net.out and not host.app.net.out)
        presenter(assist)
        for _,c in ipairs(w.clients) do
            local ui=c.app.window.emotes
            eq(ui.button:IsVisible(),c~=assist)
            assert(not ui.palette:IsVisible())
            eq(ui.active,0,"old reaction survived a leader change")
        end
        e.choices[7]:invoke("OnClick","LeftButton")
        local former=host.app.window.emotes
        former.button:click()
        former.choices[10]:click()
        w:advance(.5)
        eq(sent(w),2)
        presenter(assist)
        assert(viewer.app.window.emotes.button:IsVisible())
        for _,c in ipairs(w.clients) do
            local ui=c.app.window.emotes
            eq(ui.active,1)
            eq(ui.floats[1].texture,c.EC.Kit.asset("UI/Emote10"))
        end
    end)

    test("a full raid can react every second through a change of leader with bounded animation pools",function()
        local w=World.new(40,"RAID")
        for i=1,40 do
            local c=w:add(i)
            local float=c.EC.Emotes.float
            c.received=0
            c.EC.Emotes.float=function(...)
                c.received=c.received+1
                return float(...)
            end
        end
        local function burst()
            for t=1,5 do
                for i,c in ipairs(w.clients) do
                    local reactions=c.EC.Reactions
                    eq(reactions.canSend(c.app),i~=w.leader)
                    eq(reactions.send(c.app,1+(i+t)%10),i~=w.leader)
                    assert(not reactions.send(c.app,3),"extra send")
                end
                w:advance(1,.1)
            end
        end
        w.clients[1]:cmd("live")
        w:advance(2.4,.1)
        burst()
        eq(sent(w),195)
        w.leader=9
        w:notify("PARTY_LEADER_CHANGED")
        w:advance(3,.1)
        burst()
        w:advance(3,.1)
        eq(sent(w),390)
        for i,c in ipairs(w.clients) do
            local e=c.app.window.emotes
            eq(c.received,390)
            eq(e.active,0)
            eq(e.button:IsVisible(),i~=w.leader)
            assert(#e.floats<=40)
        end
        assert(not w.overBudget)
    end)

    test("private, inspected, closed, paused and ended boards hide and clear reactions",function()
        local private=World.new(1,"SOLO"):add(1)
        local own=private:cmd("map")
        assert(not own.emotes or not own.emotes.button:IsVisible())
        local w,host,_,c=live()
        local u,E=c.app.window,c.EC.Emotes
        local e=u.emotes
        local function inactive()
            E.float(u,6)
            eq(e.active,0)
            assert(not e.palette:IsVisible() and not e.button:IsVisible())
        end
        u.briefing.collapse:click()
        c:cmd("guide")
        assert(u.briefingFrame:IsVisible() and e.button:IsVisible())
        for _,mode in ipairs({"map","hidden"}) do
            E.float(u,6)
            eq(e.active,1)
            e.button:click()
            if mode=="hidden" then u.frame:Hide() else u:navigate(mode,5,true) end
            inactive()
            if mode=="hidden" then c:cmd("map") else u:navigate("follow") end
            assert(e.button:IsVisible() and not e.palette:IsVisible())
            eq(e.active,0)
        end
        w:lock(true)
        inactive()
        w:lock(false)
        w:advance(1.3)
        assert(e.button:IsVisible())
        presenter(host)
        host:cmd("stop")
        w:advance(.3)
        inactive()
        assert(not host.app.window.emotes.button:IsVisible())
    end)
end
