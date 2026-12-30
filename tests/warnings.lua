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

    test("every Quick Call and encounter warning opens the exact one-line chat draft without sending",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        manualOnly(c)
        local drafts={}
        local chat=c.env.CreateFrame("EditBox",nil,c.env.UIParent)
        chat.chatFrame={}
        c.env.ChatFrameUtil={
            GetActiveWindow=function() return chat end,
            ChooseBoxForSend=function() return chat end,
            OpenChat=function(command,target)
                assert(target==chat.chatFrame)
                drafts[#drafts+1]=command
                chat:SetText(command)
            end,
        }
        local win=c:cmd("map")
        local b=win.briefing
        b.tabs.calls:click()
        local warnings,calls=0,0
        for i,boss in ipairs(c.EC.Hyjal.encounters) do
            for variant=1,boss.small and 2 or 1 do
                win:navigate("map",i,variant==2)
                local source=variant==2 and boss.small or boss
                local count=0
                for page=1,b.pageCount do
                    b:showPage(page)
                    local pool=b.pool.drafts
                    eq(pool.used,#b.pages[page])
                    for j=1,pool.used do
                        local button=pool[j]
                        local heading=b.pool[15][j]
                        local x,_,width=heading:box()
                        local bx=button:box()
                        assert(button:IsVisible() and x+width<=bx and button:IsEnabled())
                        assert(button.caption:GetUnboundedStringWidth()<=button:GetWidth())
                        local expected
                        if button.row.warning then
                            local cx,_,cw=b.copyWarning:box()
                            assert(cx+cw<=bx)
                            expected=source.rw
                            warnings=warnings+1
                        else
                            count=count+1
                            calls=calls+1
                            eq(heading:GetText(),source.calls[count][1])
                            expected=source.calls[count][2]
                        end
                        local n=#drafts
                        button:invoke("OnMouseDown","LeftButton")
                        button:click()
                        eq(#drafts,n+1)
                        eq(drafts[n+1],"/rw "..expected)
                        chat:SetText("")
                    end
                end
                eq(count,#source.calls)
            end
        end
        eq(warnings,15)
        assert(calls>50)
        eq(#w.messages,0)
    end)

    test("drafting protects existing chat, preserves custom UTF-8 and rejects unsafe text or a stale row",function()
        local w=World.new(2,"RAID")
        local c,viewer=w:add(1),w:add(2)
        manualOnly(c)
        local active=c.env.CreateFrame("EditBox",nil,c.env.UIParent)
        local target=c.env.CreateFrame("EditBox",nil,c.env.UIParent)
        local calls={}
        c.env.ChatFrameUtil={
            GetActiveWindow=function() return active end,
            ChooseBoxForSend=function() return target end,
            OpenChat=function(text) calls[#calls+1]=text end,
        }
        local win=c:cmd("live")
        w:advance(.8)
        local side=win.briefing
        side.tabs.calls:click()
        local rev,before=c.app.net.out.rev,viewer:body()
        local custom=string.rep("é",125).."!"
        side.editWarning:click()
        save(win,"/rw "..custom)
        local function current()
            local b=side.pool.drafts[side.pool.drafts.used]
            assert(b.row.warning)
            return b
        end
        current():click()
        eq(calls[1],"/rw "..custom)
        eq(#calls[1],255)
        active:SetText("unsent whisper")
        current():click()
        eq(active:GetText(),"unsent whisper")
        active:SetText("")
        target:SetText("another draft")
        current():click()
        eq(target:GetText(),"another draft")
        target:SetText("")
        local get=active.GetText
        active.GetText=function() return World.secret end
        current():click()
        active.GetText=get
        for _,bad in ipairs({"","/rw","/say ignored","/rw /g hi","first\n/second","|r",custom.."x"}) do
            win:draftWarning(bad)
        end
        eq(#calls,1)
        eq(c.app.net.out.rev,rev)
        eq(viewer:body(),before)
        local button=side.pool.drafts[1]
        button:invoke("OnMouseDown","LeftButton")
        win:navigate("map",3,false)
        button:click()
        eq(#calls,1)
        button:click()
        eq(calls[2],"/rw "..c.EC.Hyjal.encounters[3].calls[1][2])
        side.tabs.moves:click()
        assert(not button:IsVisible())
        button:invoke("OnClick","LeftButton")
        eq(#calls,2)
    end)

    test("offline and failed chat editors show a selected draft without changing plans or warning overrides",function()
        local c=World.new(1,"SOLO"):add(1)
        manualOnly(c)
        local win=c:cmd("map")
        local side=win.briefing
        side.tabs.calls:click()
        for attempt=1,2 do
            if attempt==2 then c.env.ChatFrameUtil={OpenChat=function() error("Unavailable") end} end
            side.pool.drafts[1]:click()
            assert(win.activeInput and not win.dialogSave:IsVisible())
            eq(win.activeInput:GetText(),"/rw "..side.active.calls[1][2])
            eq(win.activeInput.selection[1],0)
            eq(win.activeInput.selection[2],-1)
            win.dialogCancel:click()
            eq(win.activeInput,nil)
        end
        local text
        c.env.ChatFrameUtil=nil
        c.env.ChatFrame_OpenChat=function(command) text=command end
        side.pool.drafts[2]:click()
        eq(text,"/rw "..side.active.calls[2][2])
        assert(not win.activeInput)
        eq(next(c.app.db.warnings or {}),nil)
    end)

    test("all encounter warnings open selected, with the chat prefix only in the copy dialog",function()
        local world=World.new(1,"SOLO")
        local c=world:add(1)
        manualOnly(c)
        local win=c:cmd("map")
        local side=win.briefing
        side.tabs.calls:click()
        local count=0
        for index,boss in ipairs(c.EC.Hyjal.encounters) do
            for variant=1,boss.small and 2 or 1 do
                win:navigate("map",index,variant==2)
                eq(side.tab,"calls")
                local titles=side.pool[15]
                local heading=titles[titles.used]
                eq(heading:GetText(),"Raid warning")
                local right=0
                for _,widget in ipairs({heading,side.editWarning,side.copyWarning}) do
                    local x,_,width=widget:box()
                    assert(widget:IsVisible() and x>=right,"overlapping Quick calls controls")
                    local text=widget.caption or widget
                    assert(text:GetUnboundedStringWidth()<=text:GetWidth(),text:GetText())
                    right=x+width
                end
                local message=variant==2 and boss.small.rw or boss.rw
                assert(#message>0 and #message+4<=255)
                side.editWarning:click()
                checkSelection(win,message)
                win.dialogSave:click()
                side.copyWarning:click()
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

    test("Quick calls keeps local edits and copy corrections across layouts and resets by encounter",function()
        local world=World.new(1,"SOLO")
        local c=world:add(1)
        local win=c:cmd("map")
        local side=win.briefing
        local H=c.EC.Hyjal
        win:navigate("map",11,false)
        side.tabs.calls:click()
        local first="Interrupt Mave, then move left."
        side.editWarning:click()
        save(win,first)
        win:navigate("map",11,true)
        side.copyWarning:click()
        checkSelection(win,"/rw "..first)
        local second="Tanks north. Healers south."
        save(win,"  /RW   "..second.."  ")
        eq(c.app.db.warnings[11],second)
        side.tabs.moves:click()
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
        side.collapse:click()
        c:cmd("guide")
        side.copyWarning:click()
        checkSelection(win,"/rw "..revised)
        win.multiInput:SetText("Canceled")
        win.dialogCancel:click()
        win:navigate("map",1)
        eq(win:warningText(),H.encounters[1].rw)
        side.editWarning:click()
        save(win,"Keep this one")
        local again=world:add(1,c.app.db)
        local nextWin=again:cmd("map")
        nextWin:navigate("map",11)
        nextWin.briefing.tabs.calls:click()
        eq(nextWin:warningText(),revised)
        nextWin.briefing.editWarning:click()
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
        local win=c:cmd("map")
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
        local win=c:cmd("map")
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
