-- Exercise the real briefing frames, spell links and board gestures.
return function(World,test,eq)
    local function page(c)
        local _,p=c.app:display()
        return assert(p)
    end

    local function press(c,button)
        local map=c.app.window.canvas.surface
        local mx,my=map:box()
        local x,y,w,h=button:box()
        local scale=map:GetEffectiveScale()
        x,y=(x+w/2-mx)/scale,(y+h/2-my)/scale
        assert(button:IsVisible() and x>c.EC.Board.W)
        c:down(x,y,"LeftButton",button)
        return x,y
    end

    local function link(c,icon)
        local u=c.app.window
        local before=c.app:storedBody()
        local x,y=press(c,icon)
        c:up(x+1,y)
        icon:click()
        eq(u.input:GetText(),"https://www.wowhead.com/forever/"..icon.entry.target)
        assert(u.input:HasFocus() and not u.pick and not u.gesture)
        u.dialogCancel:click()
        eq(c.app:storedBody(),before)
    end

    local function placed(c,i,id,x,y)
        local token=assert(page(c).tokens[i])
        eq(token.kind,"s")
        eq(token.spell,id)
        eq(token.x,x)
        eq(token.y,y)
        local f=assert(c.app.window.canvas.markers[i])
        assert(f:IsVisible())
        eq(f.ecSpell,id)
        eq(f.ecSpellTitle,c.EC.Hyjal.encounters[page(c).boss].moves[id][1])
    end

    local function raid()
        local w=World.new(3,"RAID")
        local l,a,g=w:add(1),w:add(2),w:add(3)
        w:assistant(2,true)
        w:advance(.4)
        l:cmd("live")
        w:advance(1.6)
        assert(l.app:editable() and a.app:editable() and not g.app:editable())
        return w,l,a,g
    end

    test("every briefing row and source link places the correct ability, including pooled and text-only links",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local side=u.briefing
        local count,textOnly=0,0
        for boss,encounter in ipairs(c.EC.Hyjal.encounters) do
            u:navigate("map",boss)
            local index=0
            for n=1,side.pageCount do
                side:showPage(n)
                for i=1,side.abilityCount do
                    repeat index=index+1 until encounter.moves[index][2]
                    local row,icon=side.abilityRows[i],side.icons[i]
                    eq(icon.abilityRow,row)
                    eq(row.title,encounter.moves[index][1])
                    eq(row.boss,boss)
                    if icon.entry.textOnly then textOnly=textOnly+1 end
                    for j,button in ipairs({row,icon}) do
                        local k=#page(c).tokens+1
                        local x,y=75+index*42,205+j*70
                        press(c,button)
                        -- An immediate release can arrive before the next frame.
                        c:up(x,y)
                        assert(not u.activeInput and not u.gesture and not u.pick)
                        placed(c,k,index,x,y)
                    end
                    link(c,icon)
                    count=count+1
                end
            end
            eq(index,#encounter.moves)
        end
        eq(count,100)
        eq(textOnly,1)
        eq(#w.messages,0)
        side.collapse:click()
        c:cmd("guide")
        eq(u.mode,"map")
        eq(side.index,13)
        local icon=side.icons[1]
        assert(icon:IsVisible() and icon:GetScript("OnMouseDown"),"lost the map gesture on reopen")
        link(c,icon)
    end)

    test("a click, aborted drag, page turn or changed encounter leaves no armed ability",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        c.env.C_Spell={GetSpellTexture=function() return nil end}
        local u=c:cmd("map")
        u:navigate("map",3)
        local s=u.briefing
        local icon,row=s.icons[1],s.abilityRows[1]
        assert(not icon.hasIcon and s.pageCount>1)
        local before=c.app:storedBody()
        link(c,icon)
        local x,y=press(c,row)
        c:up(x,y)
        assert(not u.activeInput and not u.pick and not u.gesture)
        icon:invoke("OnEnter")
        assert(icon.underline:IsVisible() and u.hoverAbility==row)
        x,y=press(c,icon)
        c:cursor(274,199)
        w:advance(.16)
        assert(u.localPreview and not u.hoverAbility)
        c:up(x,y)
        icon:click()
        assert(not u.activeInput and not u.pick and not u.gesture and not u.localPreview)
        link(c,icon)
        press(c,row)
        c:cursor(274,199)
        w:advance(.16)
        c:up(-30,-15)
        eq(c.app:storedBody(),before)
        press(c,icon)
        s.pageNext:click()
        c:up(147,214)
        eq(c.app:storedBody(),before)
        assert(not u.gesture and not u.pick)
        press(c,s.abilityRows[1])
        u:navigate("map",1)
        c:up(161,269)
        eq(#page(c).tokens,1)
        u:navigate("map",3)
        eq(c.app:storedBody(),before)
        eq(#w.messages,0)
    end)

    test("leaders and assistants stream independent copies before mouse-up while viewers can only read links",function()
        local w,l,a,g=raid()
        for i,c in ipairs({l,a}) do
            local s=c.app.window.briefing
            local button=i==1 and s.abilityRows[1] or s.icons[1]
            local x,y=120*i,219
            local before=g:body()
            press(c,button)
            c:cursor(x,y)
            w:advance(.75)
            eq(g:body(),before)
            for _,peer in ipairs({l,a,g}) do
                eq(#page(peer).tokens,i)
                local f=assert(peer.app.window.canvas.markers[i+1])
                assert(f:IsVisible())
                eq(f.ecSpell,1)
                eq(f.ecX,x)
                eq(f.ecY,y)
            end
            c:up(x+5,y+7)
            w:advance(1.5)
            for _,peer in ipairs({l,a,g}) do placed(peer,i+1,1,x+5,y+7) end
            eq(a:body(),l.app:storedBody())
            eq(g:body(),l.app:storedBody())
            c:cursor(-1,-1)
        end
        local side=g.app.window.briefing
        local before=g:body()
        for _,button in ipairs({side.icons[1],side.abilityRows[1]}) do
            press(g,button)
            g:cursor(325,210)
            w:advance(.3)
            assert(not g.app.window.gesture and not g.app.window.pick)
            g:up(325,210)
        end
        link(g,side.icons[1])
        w:advance(.6)
        eq(g:body(),before)
        eq(l.app:storedBody(),before)
        eq(w.overBudget,nil)
    end)

    test("leaving the map or losing assistant permission withdraws the live ability preview",function()
        local w,l,a,g=raid()
        local before=g:body()
        local side=a.app.window.briefing
        for _,demote in ipairs({false,true}) do
            press(a,side.icons[2])
            a:cursor(172,242)
            w:advance(.75)
            local marker=g.app.window.canvas.markers[2]
            assert(marker:IsVisible() and marker.ecSpell==2)
            if demote then
                w:assistant(2,false)
                w:advance(.8)
                assert(not a.app:editable())
                a:up(172,242)
            else
                a:up(-50,275)
            end
            w:advance(1.6)
            assert(not a.app.window.gesture and not a.app.window.localPreview)
            for _,peer in ipairs({l,a,g}) do
                eq(#page(peer).tokens,1)
                eq(peer.app.window.canvas.activeMarkers,1)
            end
            eq(g:body(),before)
            eq(l.app:storedBody(),before)
        end
    end)

    test("the marker cap refuses another copy without replacing an existing ability",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd()
        local B=c.EC.Board
        c.app:edit(function(_,p)
            for i=#p.tokens+1,B.MAX_TOKENS do
                assert(B.finish(p,{op="N",kind="s",spell=1,x=65+i*8,y=123}))
            end
        end)
        local before=c.app:storedBody()
        press(c,u.briefing.icons[1])
        c:up(185,123)
        eq(#page(c).tokens,B.MAX_TOKENS)
        eq(c.app:storedBody(),before)
        assert(not u.gesture and not u.pick and not u.localPreview)
        assert(u.notice:find("marker limit",1,true))
    end)

    test("hover, rename, move and right-click erase use the selected spell token only",function()
        local w,l,a,g=raid()
        local u=l.app.window
        local row=u.briefing.abilityRows[1]
        for _,x in ipairs({157,413}) do
            press(l,row)
            l:up(x,186)
            w:advance(.8)
        end
        for _,c in ipairs({l,a,g}) do c:cursor(413,186) end
        w:advance(.3)
        for _,c in ipairs({l,a,g}) do
            local win=c.app.window
            eq(win.abilityToken,3)
            assert(win.abilityLayer.caption:IsVisible())
            eq(win.abilityLayer.name,row.title)
            c:cursor(-1,-1)
        end
        w:advance(.3)
        for _,c in ipairs({l,a,g}) do
            eq(c.app.window.abilityToken,nil)
            assert(not c.app.window.abilityLayer.caption:IsVisible())
        end
        for i=1,2 do l:down(413,186) l:up(413,186) end
        eq(u.activeInput:GetText(),row.title)
        u.activeInput:SetText("Second impact")
        u.activeInput:invoke("OnEnterPressed")
        l:drag(413,186,473,264,.24)
        w:advance(1.5)
        for _,c in ipairs({l,a,g}) do
            placed(c,2,1,157,186)
            placed(c,3,1,473,264)
            eq(page(c).tokens[2].alias,nil)
            eq(page(c).tokens[3].alias,"Second impact")
        end
        l:down(473,264,"RightButton")
        l:up(473,264)
        w:advance(1)
        for _,c in ipairs({l,a,g}) do
            eq(#page(c).tokens,2)
            placed(c,2,1,157,186)
        end
    end)
end
