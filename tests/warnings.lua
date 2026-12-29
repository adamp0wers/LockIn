return function(World,test,eq)
    local function checkSelection(win,expected)
        local input=win.multiInput
        assert(win.activeInput==input and input:IsVisible() and input:HasFocus())
        eq(input:GetText(),expected)
        eq(input.selection[1],0)
        eq(input.selection[2],-1)
        assert(win.dialogSave:IsVisible() and win.dialogCancel:IsVisible())
        for _,line in ipairs({win.dialogTitle,win.dialogHint}) do
            assert(line:GetUnboundedStringWidth()<=line:GetWidth(),line:GetText())
        end
    end

    local function save(win,text)
        win.multiInput:SetText(text)
        win.dialogSave:click()
        assert(not win.activeInput)
    end

    local function manualOnly(c)
        local function unexpected() error("A warning was sent to chat") end
        c.env.SendChatMessage=unexpected
        c.env.C_ChatInfo.SendChatMessage=unexpected
    end

    test("all encounter warnings open selected, with the chat prefix only in Copy /rw",function()
        local world=World.new(1,"SOLO")
        local c=world:add(1)
        manualOnly(c)
        local win=c:cmd("guide")
        local guide=win.guide
        local count=0
        for index,boss in ipairs(c.EC.Hyjal.encounters) do
            guide.navigation[index]:click()
            local right=0
            for _,widget in ipairs({guide.title,guide.bossMap,guide.editWarning,guide.copyWarning}) do
                local x,_,width=widget:box()
                assert(widget:IsVisible() and x>=right,"overlapping raid guide controls")
                local text=widget.caption or widget
                assert(text:GetUnboundedStringWidth()<=text:GetWidth(),text:GetText())
                right=x+width
            end
            for variant=1,boss.small and 2 or 1 do
                if variant==2 then win:navigate("guide",index,true) end
                local message=variant==2 and boss.small.rw or boss.rw
                assert(#message>0 and #message+4<=255)
                guide.editWarning:click()
                checkSelection(win,message)
                win.dialogSave:click()
                guide.copyWarning:click()
                checkSelection(win,"/rw "..message)
                win.multiInput:SetText("Do not save")
                win.multiInput:invoke("OnEscapePressed")
                eq(win:warningText(),message)
                count=count+1
            end
        end
        eq(count,15)
        eq(#world.messages,0)
    end)

    test("guide and briefing share local edits, copy corrections and per-encounter resets",function()
        local world=World.new(1,"SOLO")
        local c=world:add(1)
        local win=c:cmd("guide")
        local guide=win.guide
        local H=c.EC.Hyjal
        guide.navigation[11]:click()
        local first="Interrupt Mave, then move left."
        guide.editWarning:click()
        save(win,first)
        win:navigate("guide",11,true)
        guide.copyWarning:click()
        checkSelection(win,"/rw "..first)
        local second="Tanks north. Healers south."
        save(win,"  /RW   "..second.."  ")
        eq(c.app.db.warnings[11],second)
        guide.bossMap:click()
        local side=win.briefing
        side.tabs.calls:click()
        side.copyWarning:click()
        checkSelection(win,"/rw "..second)
        win.dialogCancel:click()
        side.editWarning:click()
        checkSelection(win,second)
        local revised="Group 2 near café."
        save(win,revised)
        local displayed=false
        for i=1,side.pool.body.used do
            if side.pool.body[i]:GetText()==revised then displayed=true end
        end
        assert(displayed,"saved warning missing from Quick calls")
        c:cmd("guide")
        guide.copyWarning:click()
        checkSelection(win,"/rw "..revised)
        win.multiInput:SetText("Canceled")
        win.dialogCancel:click()
        guide.navigation[1]:click()
        eq(win:warningText(),H.encounters[1].rw)
        guide.editWarning:click()
        save(win,"Keep this one")
        local again=world:add(1,c.app.db)
        local nextWin=again:cmd("guide")
        nextWin.guide.navigation[11]:click()
        eq(nextWin:warningText(),revised)
        nextWin.guide.editWarning:click()
        save(nextWin,"   ")
        eq(again.app.db.warnings[11],nil)
        eq(nextWin:warningText(11,true),H.encounters[11].small.rw)
        eq(nextWin:warningText(11,false),H.encounters[11].rw)
        eq(nextWin:warningText(1),"Keep this one")
        eq(#world.messages,0)
    end)

    test("255-byte warnings preserve UTF-8 and reject commands, markup and malformed pastes",function()
        local world=World.new(1,"SOLO")
        local c=world:add(1)
        local win=c:cmd("guide")
        local full=string.rep("é",124).."abc"
        eq(#full+4,255)
        win:editWarning()
        save(win,full)
        win:copyWarning()
        checkSelection(win,"/rw "..full)
        for _,text in ipairs({full.."x","/rw "..full.."x","/run blocked","/rw /say blocked",
            "Call\n/command","/rw Line\r\n/command","Text|Ticon|t","a\000b","a\127b",
            "a\226\128\168b","a\194\133b","\192\175","\237\160\128","\255","\240\159"}) do
            win.multiInput:SetText(text)
            win.dialogSave:click()
            eq(win.activeInput,win.multiInput,"invalid input closed the editor")
            eq(win:warningText(),full)
        end
        save(win,"/rw Move at 30/20/10%")
        eq(win:warningText(),"Move at 30/20/10%")
        win:copyWarning()
        save(win,"/rw ")
        eq(win:warningText(),c.EC.Hyjal.encounters[1].rw)
        eq(#world.messages,0)
    end)

    test("missing defaults and invalid saved warnings cannot produce an unsafe copy",function()
        local world=World.new(1,"SOLO")
        local c=world:add(1,{warnings={[1]="Bad\n/command",[2]=42}})
        local win=c:cmd("guide")
        local encounters=c.EC.Hyjal.encounters
        eq(win:warningText(1),encounters[1].rw)
        eq(win:warningText(2),encounters[2].rw)
        encounters[1].rw=""
        win:copyWarning()
        checkSelection(win,"")
        save(win,"Custom")
        eq(win:warningText(),"Custom")
        encounters[1].rw=nil
        win:editWarning()
        save(win,"")
        eq(win:warningText(),"")
        eq(#world.messages,0)
    end)

    test("a long warning keeps its own buttons when Quick calls gains or loses a page",function()
        local world=World.new(2,"RAID")
        local leader,viewer=world:add(1),world:add(2,nil,{960,600})
        local u=leader:cmd("live")
        world:advance(1.5)
        u:navigate("map",13)
        world:advance(1)
        local win=viewer.app.window
        local side=win.briefing
        side.tabs.calls:click()
        local word=string.rep("W",24)
        local long=string.rep(word.." ",9)..word
        side.editWarning:click()
        save(win,long)
        assert(side.pageCount>1 and side.page==side.pageCount)
        assert(side.editWarning:IsVisible() and side.copyWarning:IsVisible())
        side.pagePrev:click()
        assert(not side.editWarning:IsVisible() and not side.copyWarning:IsVisible())
        side.pageNext:click()
        side.copyWarning:click()
        checkSelection(win,"/rw "..long)
        save(win,"")
        eq(side.pageCount,1)
        eq(side.page,1)
        eq(side.warning,viewer.EC.Hyjal.encounters[13].rw)
        assert(side.editWarning:IsVisible() and side.copyWarning:IsVisible())
    end)

    test("warnings remain character-local during live changes and are saved to the original encounter",function()
        local world=World.new(2,"RAID")
        local leader,viewer=world:add(1),world:add(2)
        manualOnly(leader)
        manualOnly(viewer)
        local u=leader:cmd("live")
        world:advance(1)
        local v=viewer.app.window
        local live=leader.app.net.out
        local revision,body=live.rev,viewer:body()
        u.briefing.tabs.calls:click()
        u.briefing.editWarning:click()
        save(u,"Leader only")
        world:advance(.4)
        eq(live.rev,revision)
        eq(viewer:body(),body)
        eq(v:warningText(),viewer.EC.Hyjal.encounters[1].rw)
        v.briefing.tabs.calls:click()
        v.briefing.editWarning:click()
        v.multiInput:SetText("Viewer only")
        u.bossPick:click()
        u.drop.rows[2]:click()
        world:advance(.8)
        eq(v.boss,2)
        v.dialogSave:click()
        eq(v:warningText(1),"Viewer only")
        eq(u:warningText(1),"Leader only")
        eq(v:warningText(2),viewer.EC.Hyjal.encounters[2].rw)
        eq(viewer:body(),leader.app:storedBody())
        assert(not viewer:body():find("Viewer only",1,true))
    end)
end
