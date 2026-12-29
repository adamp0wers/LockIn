return function(World,test,eq,matches)
    local function tap(c,x,y,key)
        c:down(x,y,key)
        c:up(x,y)
    end

    local function open(c,id)
        local u,plan=c.app.window,c.app.plan
        local x,y=c.EC.Board.tokenPoint(plan.pages[plan.active],id)
        tap(c,x,y)
        assert(not u.activeInput,"one click opened the icon editor")
        tap(c,x,y)
        assert(not u.modal or not u.modal:IsShown())
        eq(u.activeInput,u.inlineInput)
        eq(u.activeInput,u.input)
        assert(u.input:IsVisible() and u.input:HasFocus())
        eq(u.input.selection[1],0)
        eq(u.input.selection[2],-1)
        return u.input
    end

    local function enter(input,text)
        input:SetText(text)
        input:invoke("OnEnterPressed")
    end

    test("double-click names every placed icon without changing its identity or attachments",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local B=c.EC.Board
        c.app:edit(function(_,page)
            page.tokens={
                {kind="b",enemy=1,x=70,y=70}, {kind="t",num=3,x=210,y=70},
                {kind="h",num=2,x=350,y=70}, {kind="d",num=4,x=490,y=70},
                {kind="a",x=630,y=70}, {kind="p",name="Alexandrine Dawnstrider",class=2,x=70,y=150},
            }
            for i=1,8 do
                page.tokens[#page.tokens+1]={kind=tostring(i),x=i*80,y=220}
            end
            for i=1,8 do
                page.tokens[#page.tokens+1]={kind=string.char(64+i),x=i*80,y=310,anchor=i==1 and 2 or nil}
            end
            page.arrows={{anchor=2,x=210,y=70,tx=210,ty=160}}
        end)
        local page=c.app.plan.pages[1]
        for id,t in ipairs(page.tokens) do
            local original=B.copy(t)
            local default=B.iconDefault(page,id)
            local input=open(c,id)
            eq(input:GetText(),default)
            assert(input.ecInline and input.ecName=="Name icon")
            if t.kind=="p" then
                assert(input.maxLetters>=#t.name,"default player name would be truncated")
                input:invoke("OnEnterPressed")
                eq(t.alias,nil)
                input=open(c,id)
            end
            enter(input,"Pin "..id)
            eq(t.alias,"Pin "..id)
            for key,value in pairs(original) do eq(t[key],value,t.kind.." changed "..key) end
        end
        eq(page.arrows[1].anchor,2)
        eq(#w.messages,0)
    end)

    test("icon names validate, cancel, reset, undo and redo independently of role numbering",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("generic")
        local input=open(c,2)
        local function tank() return c.app.plan.pages[1].tokens[2] end
        eq(input:GetText(),"T1")
        eq(input.maxLetters,c.EC.Board.MAX_ALIAS)
        for _,bad in ipairs({"|cff00ff00Test",string.rep("x",21),"Bad\nname"}) do
            enter(input,bad)
            eq(u.activeInput,input)
            eq(tank().alias,nil)
        end
        local alias=string.rep("é",20)
        enter(input,alias)
        eq(tank().alias,alias)
        input=open(c,2)
        eq(input:GetText(),alias)
        input:SetText("Unconfirmed")
        input:invoke("OnEscapePressed")
        eq(u.activeInput,nil)
        eq(tank().alias,alias)
        enter(open(c,2),"  ")
        eq(tank().alias,nil)
        u.undo:click()
        eq(tank().alias,alias)
        u.redo:click()
        eq(tank().alias,nil)
        enter(open(c,2),"  North tank  ")
        eq(tank().alias,"North tank")
        enter(open(c,2),"T1")
        eq(tank().alias,nil)
        eq(tank().num,1)
    end)

    test("double-click tolerates jitter but ignores drags, slow clicks, other targets and tools",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("generic")
        local page=c.app.plan.pages[1]
        local tank=page.tokens[2]
        tap(c,360,55)
        w:advance(.6)
        tap(c,360,55)
        tap(c,360,138)
        tap(c,360,55)
        tap(c,95,70)
        tap(c,360,55)
        assert(not u.activeInput)
        c:drag(360,55,420,70,.18)
        eq(tank.x,420)
        assert(not u.activeInput)
        local history=#c.app.past
        c:down(420,70)
        c:up(422,71)
        w:advance(.15)
        c:down(423,72)
        c:up(421,72)
        eq(u.activeInput,u.input)
        eq(tank.x,420)
        eq(tank.y,70)
        eq(#c.app.past,history)
        u.input:invoke("OnEscapePressed")
        u.tools.Arrow:click()
        tap(c,420,70)
        tap(c,420,70)
        assert(not u.activeInput and u.arrowStart)
        tap(c,420,70,"RightButton")
        u.tools.Erase:click()
        tap(c,420,70)
        assert(not u.activeInput and page.tokens[2]~=tank)
        u.tools.Move:click()
        c.app:edit(function(_,p)
            assert(c.EC.Board.finish(p,{kind="l",op="N",x=100,y=60,text="Stack"}))
        end)
        tap(c,100,60)
        eq(u.dialogTitle:GetText(),"Edit label")
        eq(u.input:GetText(),"Stack")
    end)

    test("an inline name cannot apply to a replacement icon, page or phase",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("generic")
        local original=c.app.plan.pages[1]
        local tank=original.tokens[2]
        local input=open(c,2)
        c.app:edit(function(_,p) p.tokens[2]=c.EC.Board.copy(tank) end)
        enter(input,"Stale token")
        eq(tank.alias,nil)
        eq(original.tokens[2].alias,nil)
        input=open(c,2)
        c.app:edit(function(plan,p) plan.pages[1]=c.EC.Board.copy(p) end)
        enter(input,"Stale page")
        eq(original.tokens[2].alias,nil)
        eq(c.app.plan.pages[1].tokens[2].alias,nil)
        input=open(c,2)
        c.app:phase(2)
        enter(input,"Stale phase")
        eq(c.app.plan.pages[1].tokens[2].alias,nil)
        assert(not u.activeInput)
    end)

    test("only the leader can share a confirmed name and a leadership change cancels editing",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("live")
        w:advance(.8)
        local r=g.app.net.remote
        local page=l.app.plan.pages[1]
        local boss=page.tokens[1]
        local default=l.EC.Board.iconDefault(page,1)
        local guest=g.app.window.canvas.markers[1]
        eq(guest.ecBossName,default)
        local x,y,width,height=l.EC.Board.aliasRect(page,1,nil,boss.x,boss.y)
        tap(g,x+width/2,y+height/2)
        tap(g,x+width/2,y+height/2)
        assert(not g.app.window.activeInput)
        local input=open(l,1)
        input:SetText("Focus")
        w:advance(.6)
        eq(r.plan.pages[1].tokens[1].alias,nil)
        input:invoke("OnEnterPressed")
        w:advance(.8)
        matches(l,g)
        eq(r.plan.pages[1].tokens[1].alias,"Focus")
        eq(guest.text:GetText(),"Focus")
        eq(guest.ecBossName,default)
        eq(g.app.window.hoveredEnemy,default)
        input=open(l,1)
        input:SetText("Not saved")
        w.leader=2
        w:notify("PARTY_LEADER_CHANGED")
        w:advance(.2)
        eq(u.activeInput,nil)
        input:invoke("OnEnterPressed")
        eq(boss.alias,"Focus")
    end)
end
