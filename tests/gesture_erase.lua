return function(test,World,eq,matches)
    local function tap(c,x,y,button)
        c:down(x,y,button)
        c:up(x,y)
    end

    local function selectEnemy(c,slot)
        c:cursor(12,-18)
        local u=c.app.window
        u:startPick({kind="b",enemy=slot})
        u:release()
    end

    test("right-click erases marks, enemies, roles, labels and arrows with any tool",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        for _,tool in ipairs({"Move","Arrow","Erase"}) do
            u.tools[tool]:click()
            c.app:edit(function(_,p)
                p.tokens={{kind="A",x=85,y=90},{kind="b",x=170,y=90},
                          {kind="t",x=255,y=90},{kind="l",x=340,y=90,text="Stack"}}
                p.arrows={{x=80,y=170,tx=260,ty=170,anchor=0}}
            end)
            local page=c.app.plan.pages[1]
            for i=1,4 do
                tap(c,i*85,90,"RightButton")
                eq(#page.tokens,4-i,tool.." right-click token "..i)
            end
            tap(c,170,170,"RightButton")
            eq(#page.arrows,0,tool.." right-click arrow")
            eq(u.tool,tool)
            assert(not u.gesture and not u.arrowStart and not u.activeInput)
        end
        eq(#w.messages,0)
    end)

    test("right-click cancels a pending palette choice before deleting the item below it",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        u:navigate("map",11)
        local page=c.app.plan.pages[1]
        local first,count=page.tokens[1],#page.tokens
        selectEnemy(c,2)
        selectEnemy(c,3)
        eq(u.pick.enemy,3,"another portrait should replace the selection")
        selectEnemy(c,3)
        eq(u.pick,nil,"choosing the same portrait should deselect it")
        selectEnemy(c,2)
        tap(c,first.x,first.y,"RightButton")
        eq(u.pick,nil)
        eq(#page.tokens,count)
        tap(c,first.x,first.y,"RightButton")
        eq(#page.tokens,count-1)
    end)

    local function watch(window)
        local result={calls=0}
        local show=assert(window.enemyHover)
        function window:enemyHover(name)
            result.calls=result.calls+1
            result.name=name
            show(self,name)
        end
        return result
    end

    test("portrait choice and hover follow live placements and motion without granting edit access",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("live")
        u:navigate("map",11)
        w:advance(.9)
        matches(l,g)
        local r=g.app.net.remote
        local count=#r.plan.pages[1].tokens
        local leader,guest=watch(u),watch(g.app.window)
        local expected=l.EC.Portraits.name(11,1,2)
        g:cursor(110,210)
        selectEnemy(l,2)
        l:down(110,210)
        w:advance(.65)
        eq(r.preview.op,"N")
        eq(r.preview.enemy,2)
        eq(guest.name,expected,"new portrait under stationary pointer")
        eq(#r.plan.pages[1].tokens,count)
        l:up(110,210)
        w:advance(.65)
        matches(l,g)
        eq(r.plan.pages[1].tokens[count+1].enemy,2)
        eq(leader.name,expected)
        eq(guest.name,expected)
        local calls=guest.calls
        g:cursor(115,213)
        w:advance(.3)
        eq(guest.calls,calls,"repeated hover while still on one portrait")
        tap(g,110,210,"RightButton")
        eq(#r.plan.pages[1].tokens,count+1)
        assert(not g.app.window.gesture)
        l:down(110,210)
        l:cursor(500,320)
        w:advance(.7)
        eq(guest.name,nil,"the old position must stop responding during a drag")
        g:cursor(500,320)
        w:advance(.15)
        eq(guest.name,expected)
        l:up(500,320)
        w:advance(.7)
        matches(l,g)
        g:cursor(-10,20)
        l:cursor(-10,20)
        w:advance(.2)
        eq(guest.name,nil)
        eq(leader.name,nil)
        eq(w.overBudget,nil)
    end)

    test("changing form updates the name under a stationary raid member's pointer",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("live")
        u:navigate("map",13)
        w:advance(.8)
        local guest=watch(g.app.window)
        g:cursor(360,185)
        w:advance(.1)
        eq(guest.name,l.EC.Portraits.name(13,1,1))
        l.app:phase(2)
        w:advance(.8)
        matches(l,g)
        eq(guest.name,l.EC.Portraits.name(13,2,1))
    end)
end
