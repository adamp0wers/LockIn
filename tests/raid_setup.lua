return function(World,test,eq)
    local function button(win,label)
        win.more:click()
        for _,row in ipairs(win.drop.rows) do
            if row:IsVisible() and row.caption:GetText()==label then row:click() return end
        end
        error("missing menu item "..label)
    end

    local function author(c)
        local app=c.app
        app.db.warnings={[1]="Regroup behind the tank.",[5]="Écartez-vous !"}
        app.db.notes[5]="Only the author should ever see this"
        app:selectBoss(5,true)
        assert(app:renamePhase("Split left"))
        app:edit(function(plan,page)
            page.tokens[2]={kind="p",x=180,y=152,name="Arden Vale",class=3,alias="Kite",iconScale=150,textScale=120}
            page.tokens[3]={kind="A",x=180,y=152,anchor=2}
            page.tokens[4]={kind="l",x=337,y=262,text="Stack → here",textScale=160}
            page.arrows[1]={anchor=2,x=180,y=152,tx=491,ty=274}
            page.danger={{44,180,68,202,92,224},{198,74}}
        end)
        assert(app:saveBaseline())
        assert(app:addPhase("Bürst"))
        assert(app:saveBaseline())
        app:edit(function(_,page) page.tokens[2]={kind="l",text="Secret draft",x=199,y=210} end)
        assert(app:renamePhase("Unfinished"))
        assert(app:addPhase("Never saved"))
        app:selectBoss(5,false)
        assert(app:renamePhase("Normal"))
        app:selectBoss(11,true)
        assert(app:renamePhase("Other variant"))
        assert(app:saveBaseline())
        app:selectBoss(5,false)
        app.db.guideBoss=5
        return assert(c.EC.RaidSetup.export(app))
    end

    test("the bundled default is valid, saved-only and loaded only for a new character",function()
        local w=World.new(1,"SOLO")
        w.bareMaps=false
        local c=w:add(1)
        local S,code=c.EC.RaidSetup,c.EC.DefaultSetup
        if code~=nil then
            local source=assert(S.parse(code))
            eq(S.forDefaults(c.app,source),code,"template includes draft-only data")
            eq(S.export(c.app),code,"new character did not inherit the entire template")
        else
            eq(next(c.app.db.hyjal),nil)
        end
        local existing=w:add(1,{notes={[3]="existing player"}})
        eq(existing.app.db.notes[3],"existing player")
        eq(next(existing.app.db.hyjal),nil)
        eq(next(existing.app.db.baselines),nil)
    end)

    test("portable setup round trips every layout, saved phase, draft, player, warning and board detail",function()
        local w=World.new(2,"SOLO")
        local a,b=w:add(1),w:add(2)
        local code=author(a)
        local S=b.EC.RaidSetup
        assert(code:match("^LOCKIN1%-%x%x%x%x%x%x%x%x%-[%w_%-]+$"))
        local before=a.app.plan
        local past=a.app.past
        a.app.db.notes[5]="Private after"
        a.app.db.slots[1]="Private board"
        a.app.db.baselines[1]="Private generic baseline"
        a.app.db.scale=1.4
        a.app.db.raidMaps={hyjal={}}
        eq(S.export(a.app),code)
        eq(a.app.plan,before)
        eq(a.app.past,past)
        local db,info=S.parse(" \n"..code:sub(1,99).."\r\n "..code:sub(100).."\t")
        assert(db,info)
        eq(info.bosses,13) eq(info.layouts,15) eq(info.phases,17)
        eq(info.saved,3) eq(info.different,1) eq(info.warnings,2)
        eq(db.notes,nil) eq(db.scale,nil) eq(db.slots,nil) eq(db.baselines[1],nil)
        eq(db.variants[5],false) eq(db.savedVariants[5],true)
        eq(db.warnings[5],a.app.db.warnings[5])
        assert(S.install(b.app,db))
        eq(S.export(b.app),code)
        b.app:selectBoss(5,true)
        local p=b.app.plan
        eq(p.phaseNames[2],"Unfinished") eq(p.phaseNames[3],"Never saved")
        eq(p.pages[2].tokens[2].text,"Secret draft")
        local page=p.pages[1]
        eq(page.tokens[2].name,"Arden Vale") eq(page.tokens[2].alias,"Kite")
        eq(page.tokens[2].iconScale,150) eq(page.tokens[2].textScale,120)
        eq(page.tokens[3].anchor,2) eq(page.arrows[1].anchor,2)
        eq(page.tokens[4].text,"Stack → here") eq(page.tokens[4].textScale,160)
        eq(page.danger[1][5],92)
        b.app:phase(2) assert(b.app:loadBaseline())
        eq(b.app.plan.pages[2].tokens[2].kind,"b")
        b.app:phase(3) assert(not b.app:hasBaseline())
        eq(#w.messages,0)
    end)

    test("ellipsis export, paste, review, cancel, confirm and restore affect only personal encounters",function()
        local w=World.new(2,"SOLO")
        local l,g=w:add(1),w:add(2,{notes={[1]="Keep me"},scale=.8,autoOpen=false,warnings={[1]="Before"}})
        local code=author(l)
        local u=l:cmd("map")
        button(u,"Export raid setup")
        eq(u.activeInput:GetText(),code)
        assert(u.activeInput:HasFocus() and not u.dialogSave:IsVisible())
        assert(u.dialogHint:GetText():find("Ctrl+C",1,true))
        u.dialogCancel:click()
        local app=g.app
        assert(app:saveBaseline())
        local scratch,base=app.db.slots[1],app.db.baselines[1]
        local v=g:cmd("map")
        assert(app:renamePhase("Original"))
        local personal=app:storedBody()
        button(v,"Import raid setup")
        local function paste(value)
            v.activeInput:SetText(value)
            v.dialogSave:click()
        end
        eq(v.dialogSave.caption:GetText(),"Review")
        paste(code:sub(1,-4))
        assert(v.dialogHint:GetText():find("invalid") and not app.db.previousSetup)
        paste(code)
        eq(v.dialogSave.caption:GetText(),"Import")
        assert(v.setupReview:IsVisible() and not v.activeInput:IsVisible())
        eq(v.setupReview.values[1]:GetText(),"13")
        eq(v.setupReview.values[3]:GetText(),"3 / 17")
        eq(app:storedBody(),personal)
        v.setupReview:invoke("OnKeyDown","ESCAPE")
        assert(not v.activeInput and not v.setupReview:IsVisible())
        eq(app:storedBody(),personal)
        button(v,"Import raid setup") paste(code)
        v.dialogSave:click()
        assert(not v.activeInput)
        eq(app.db.notes[1],"Keep me") eq(app.db.warnings[1],"Regroup behind the tank.")
        eq(app.db.scale,.8) eq(app.db.autoOpen,false)
        eq(app.db.slots[1],scratch) eq(app.db.baselines[1],base)
        eq(app.plan.boss,5) eq(app.plan.phaseNames[1],"Normal")
        eq(#app.past,0) eq(#app.future,0)
        app.db.notes[2]="New personal note"
        button(v,"Restore previous setup")
        eq(v.dialogSave.caption:GetText(),"Restore")
        v.dialogSave:click()
        eq(app:storedBody(),personal)
        eq(app.db.notes[2],"New personal note") eq(app.db.warnings[1],"Before")
        eq(app.db.slots[1],scratch) eq(app.db.baselines[1],base)
        v:phaseDialog(true)
        eq(v.dialogSave.caption:GetText(),"Save")
    end)

    test("setup text rejects corruption, truncation, mismatched encounters and commands even with a new checksum",function()
        local c=World.new(1,"SOLO"):add(1)
        local S,W=c.EC.RaidSetup,c.EC.Wire
        local code=author(c)
        local body=W.unpackText(code:sub(18),10000)
        local original=c.app:storedBody()
        local function wrap(raw)
            return "LOCKIN1-"..S.digest(raw).."-"..W.packText(raw)
        end
        local function bad(value)
            local db,reason=S.parse(value)
            assert(not db and type(reason)=="string")
            eq(c.app:storedBody(),original)
        end
        bad(nil) bad({}) bad("return setmetatable({},{})")
        bad(string.rep("A",S.LIMIT+1))
        bad(code.."Z") bad(code:sub(2)) bad(code:sub(1,-7))
        bad(code:gsub("LOCKIN1","LOCKIN2"))
        bad(code:sub(1,100).."|"..code:sub(102))
        bad(wrap(body.."junk"))
        bad(wrap("99"..body:sub(3)))
        bad(wrap(body:gsub("bandalar","bad-map!")))
        bad(wrap(body:gsub("Regroup","/reload")))
        bad(wrap(body:gsub("Regroup","|cffbad")))
        bad(wrap(body:gsub("00008bandalar","99999bandalar")))
        bad(wrap(body:gsub("110,1~","120,1~",1)))
        c.app.db.warnings[1]="/reload"
        assert(not S.export(c.app))
    end)

    test("the maintainer filter drops all unsaved work and only seeds new characters once",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local S=c.EC.RaidSetup
        local code=author(c)
        local source=assert(S.parse(code))
        local packed=assert(S.forDefaults(c.app,source))
        local defaults=assert(S.parse(packed))
        local p=c.app:raidPlan(defaults,5,true)
        eq(#p.phaseNames,2)
        eq(p.phaseNames[2],"Bürst") eq(p.pages[2].tokens[2].kind,"b")
        eq(p.pages[1].tokens[2].name,"Arden Vale")
        eq(defaults.variants[5],true)
        eq(c.app:raidPlan(defaults,5,false).phaseNames[1],"Phase 1")
        eq(S.forDefaults(c.app,defaults),packed)
        c.EC.DefaultSetup=packed
        local fresh={}
        S.seed(fresh)
        local loaded=w:add(1,fresh)
        loaded.app:selectBoss(5)
        eq(loaded.app.plan.phaseNames[1],"Split left")
        assert(loaded.app:hasBaseline())
        loaded.app.db.warnings[1]="Local change"
        S.seed(loaded.app.db)
        eq(loaded.app.db.warnings[1],"Local change")
        local old={notes={[2]="legacy character"}}
        S.seed(old)
        eq(old.hyjal,nil)
        c.EC.DefaultSetup="corrupt"
        local empty={}
        S.seed(empty)
        eq(next(empty),nil)
    end)

    test("large raid books survive clipboard wrapping and block boundaries with all 120 phase IDs",function()
        local c=World.new(1,"SOLO"):add(1)
        local a,S=c.app,c.EC.RaidSetup
        for i,room in ipairs(c.EC.Hyjal.roomPlans) do
            for v=0,room.small and 1 or 0 do
                a:selectBoss(i,v==1)
                for phase=1,8 do
                    if phase>1 then assert(a:addPhase("Step "..phase)) end
                    a:edit(function(_,page)
                        for j=1,20 do
                            page.tokens[#page.tokens+1]={kind="l",x=225,y=120+j*8,
                                text="Arena "..i.." Wave "..phase.." · "..j}
                        end
                    end)
                    assert(a:saveBaseline())
                end
            end
        end
        local code=assert(S.export(a))
        assert(#code>65000)
        local source,info=S.parse((code:gsub(string.rep(".",64),"%0\n")))
        assert(source,info)
        eq(info.phases,120) eq(info.saved,120) eq(info.different,0)
        eq(S.export(a,source,source.warnings),code)
    end)

    test("an import cannot silently switch plans while the leader is live or the raid book is active",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("map")
        local S=l.EC.RaidSetup
        local data=assert(S.parse(S.export(l.app)))
        l:cmd("live")
        w:advance(.7)
        assert(not S.install(l.app,data))
        assert(not g.EC.RaidSetup.install(g.app,data))
        assert(not l.app.db.previousSetup and not g.app.db.previousSetup)
        u.action:click()
        w:advance(1)
        l.app.db.raidMaps={slots={},slot=1,boss=1}
        l.app:switchMaps(true)
        assert(not S.install(l.app,data))
        assert(not l.app:hasBaseline())
    end)
end
