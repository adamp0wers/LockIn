return function(World,test,eq)
    local function tap(c,x,y,key)
        c:down(x,y,key)
        c:up(x,y)
    end

    local function open(c,id)
        local win,p=c.app.window,c.app.plan
        local x,y=c.EC.Board.tokenPoint(p.pages[p.active],id)
        tap(c,x,y)
        tap(c,x,y)
        local input=assert(win.activeInput)
        assert(input==win.inlineInput and input.ecInline and input:IsVisible())
        eq(c.env.GetCurrentKeyBoardFocus(),input)
        assert(not win.modal or not win.modal:IsVisible())
        assert(not win.dialogSave or not win.dialogSave:IsVisible())
        assert(not win.dialogCancel or not win.dialogCancel:IsVisible())
        eq(input.selection[1],0)
        eq(input.selection[2],-1)
        return input
    end

    local function closeEnough(a,b)
        assert(math.abs(a-b)<.01,tostring(a).." differs from "..tostring(b))
    end

    local function geometry(win,id)
        local input,marker=win.activeInput,win.canvas.markers[id]
        local x,y,w,h=input:box()
        local left,top,width,height=win.canvas.surface:box()
        local scale=win.canvas.surface:GetEffectiveScale()
        assert(x>=left and y>=top and x+w<=left+width and y+h<=top+height)
        assert(input:GetFrameLevel()>marker:GetFrameLevel())
        assert(input:GetWidth()<=320 and input:GetHeight()<=24)
        local cx,cy
        if marker.border:IsShown() then
            local bx,by,bw,bh=marker.border:box()
            cx,cy=bx+bw/2,by+bh/2
        else
            cx,cy=left+marker.ecX*scale,top+(marker.ecY+24)*scale
        end
        closeEnough(x,math.max(left+2*scale,math.min(cx-w/2,left+width-w-2*scale)))
        closeEnough(y,math.max(top+2*scale,math.min(cy-h/2,top+height-h-2*scale)))
    end

    test("the inline field follows role chips, full names, aliases and spells at any board scale",function()
        local c=World.new(1,"SOLO"):add(1,nil,{1120,660})
        local win=c:cmd("map")
        local long=string.rep("A",63).." Realm"
        c.app:edit(function(_,page)
            page.tokens={
                {kind="b",enemy=1,x=360,y=80},{kind="t",num=1,x=132,y=219},
                {kind="h",num=2,x=544,y=170,alias="Right side"},
                {kind="p",class=1,name=long,x=19,y=366},
                {kind="s",spell=1,x=701,y=366},{kind="1",x=19,y=19},
            }
        end)
        local first
        for id=1,6 do
            local input=open(c,id)
            first=first or input
            eq(input,first)
            if id==2 then eq(input:GetText(),"T1") end
            if id==3 then eq(input:GetText(),"Right side") end
            if id==4 then eq(input:GetText(),long) end
            if id==5 then eq(input:GetText(),(c.EC.Board.spell(c.app.plan.boss,1))) end
            geometry(win,id)
            input:SetText("Wide marker name")
            geometry(win,id)
            win:zoom(-.05)
            geometry(win,id)
            input:invoke("OnEscapePressed")
            assert(not win.activeInput and not input:IsVisible() and not input:HasFocus())
        end
        local input=open(c,5)
        input:SetText("First soak")
        input:invoke("OnEnterPressed")
        local spell=c.app.plan.pages[1].tokens[5]
        eq(spell.alias,"First soak")
        eq(spell.spell,1)
        input=open(c,5)
        geometry(win,5)
        input:SetText("")
        input:ClearFocus()
        eq(spell.alias,nil)
        eq(spell.spell,1)
    end)

    test("clicking away commits once without dragging or erasing another marker",function()
        local c=World.new(1,"SOLO"):add(1)
        local win=c:cmd("generic")
        local tokens=c.app.plan.pages[1].tokens
        local input=open(c,2)
        local history=#c.app.past
        input:SetText("  West  ")
        tap(c,tokens[1].x,tokens[1].y,"RightButton")
        eq(tokens[2].alias,"West")
        eq(#tokens,6)
        eq(#c.app.past,history+1)
        assert(not win.activeInput and not win.gesture and not win.iconTap)
        input:invoke("OnEditFocusLost")
        eq(#c.app.past,history+1)
        input=open(c,2)
        input:SetText("East")
        tap(c,661,180)
        eq(tokens[2].alias,"East")
        assert(not win.selection and not win.gesture)
        input=open(c,2)
        input:SetText("")
        input:ClearFocus()
        eq(tokens[2].alias,nil)
        eq(win.canvas.markers[2].glyph:GetText(),"T1")
        input=open(c,2)
        input:SetText("|cffffffffBad")
        input:ClearFocus()
        eq(tokens[2].alias,nil)
        assert(not win.activeInput)
    end)

    test("hiding the workspace, navigation, a phase change or a new dialog discards the unfinished name",function()
        local c=World.new(1,"SOLO"):add(1)
        local win=c:cmd("generic")
        local original=c.app:storedBody()
        local input=open(c,2)
        input:SetText("Not on close")
        win.frame:Hide()
        eq(c.app:storedBody(),original)
        assert(not input:HasFocus() and not win.activeInput)
        win=c:cmd("generic")
        input=open(c,2)
        input:SetText("Not on navigation")
        win:navigate("map",1)
        assert(not input:IsVisible() and not win.activeInput)
        win:navigate("generic")
        eq(c.app:storedBody(),original)
        input=open(c,2)
        input:SetText("Not in the menu")
        win:menu(50,50,160,{"Cancel"},nil,function() end)
        assert(not win.activeInput and not input:HasFocus())
        win:menuHide()
        eq(c.app:storedBody(),original)
        input=open(c,2)
        input:SetText("Not on new phase")
        c.app:phase(2)
        assert(not win.activeInput and not input:HasFocus())
        c.app:phase(1)
        eq(c.app:storedBody(),original)
        input=open(c,2)
        input:SetText("Not in the label")
        win:editLabel(105,105)
        assert(win.modal:IsVisible() and win.dialogSave:IsVisible() and win.activeInput==win.dialogInput)
        eq(win.input:GetText(),"")
        input:invoke("OnEnterPressed")
        assert(win.activeInput==win.dialogInput and win.dialogInput:HasFocus())
        win.dialogCancel:click()
        eq(c.app:storedBody(),original)
        input=open(c,2)
        input:SetText("Still typing")
        win.dialogInput:invoke("OnEnterPressed")
        assert(win.activeInput==input and input:HasFocus())
        input:invoke("OnEscapePressed")
        eq(c.app:storedBody(),original)
    end)

    test("a live assistant publishes a name only on commit and cannot commit after a demotion",function()
        local w=World.new(3,"RAID")
        local leader,assistant,viewer=w:add(1),w:add(2),w:add(3)
        w:assistant(2,true)
        w:advance(.5)
        leader:cmd("live")
        w:advance(1.2)
        assert(assistant.app.coedit)
        local before=leader.app:storedBody()
        local input=open(assistant,1)
        input:SetText("Spread")
        w:advance(.8)
        eq(assistant.app:storedBody(),before)
        eq(leader.app:storedBody(),before)
        eq(viewer:body(),before)
        assert(not assistant.app.coedit.pending)
        tap(assistant,611,278)
        w:advance(1.8)
        local saved=leader.app:storedBody()
        assert(saved~=before)
        eq(viewer:body(),saved)
        eq(leader.app.plan.pages[1].tokens[1].alias,"Spread")
        input=open(assistant,1)
        input:SetText("Not after demotion")
        w:assistant(2,false)
        input:ClearFocus()
        w:advance(1.2)
        eq(leader.app:storedBody(),saved)
        eq(viewer:body(),saved)
        assert(not assistant.app.window.activeInput)
        input=open(leader,1)
        input:SetText("Not after transfer")
        w.leader=2
        input:ClearFocus()
        eq(leader.app:storedBody(),saved)
    end)
end
