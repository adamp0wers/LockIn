-- Use separate WoW clients, live roster ranks and the real transport. Only
-- the raid leader can publish a revision, including an assistant's change.
return function(World,test,eq)
    local function raid(second,db)
        local w=World.new(second and 4 or 3,"RAID")
        local l,a,g=w:add(1),w:add(2,db),w:add(3)
        local other=second and w:add(4)
        w:assistant(2,true)
        if other then w:assistant(4,true) end
        w:advance(.3)
        return w,l,a,g,other
    end

    local function synced(w)
        local host=w.clients[1].app
        local out=assert(host.net.out)
        local body=assert(w.clients[1].EC.Wire.encode(host.plan))
        eq(host:storedBody(),body,"leader's saved plan")
        eq(out.sentBody,body,"published plan")
        eq(out.sentRev,out.rev,"unpublished revision")
        for i,c in pairs(w.clients) do
            if i~=1 then
                local app=c.app
                local remote=assert(app.net.remote)
                eq(remote.rev,out.rev,"revision on client "..i)
                eq(remote.body,body,"received plan on client "..i)
                eq(c.EC.Wire.encode(remote.plan),body,"decoded plan on client "..i)
                eq(c.EC.Wire.encode(app:display()),body,"visible plan on client "..i)
                if w.roster[i].assistant then
                    assert(app:editable() and c.EC.Collab.active(app))
                    assert(not app.coedit.pending,"assistant still awaiting acceptance")
                    eq(app:storedBody(),body,"assistant's working plan")
                else
                    assert(not app:editable() and not app.coedit)
                end
            end
        end
        eq(w.overBudget or 0,0,"client chat allowance exceeded")
    end

    local function start(w,l,boss)
        l:cmd("map")
        if boss then assert(l.app:selectBoss(boss)) end
        l:cmd("live")
        w:advance(1.8)
        synced(w)
    end

    local function page(c)
        local _,p=c.app:display()
        return assert(p)
    end

    local function place(c,kind,x,y)
        c.app:edit(function(_,p)
            assert(c.EC.Board.finish(p,{op="N",kind=kind,x=x,y=y}))
        end)
    end

    local function packet(c,m,sender)
        c:event("CHAT_MSG_ADDON",m.prefix,m.data,m.channel,c.w.roster[sender].full)
    end

    local function shownAt(c,id,x,y)
        local canvas=c.app.window.canvas
        local marker=assert(canvas.markers[id])
        assert(marker:IsVisible())
        local left,top,width,height=marker:box()
        local x0,y0=canvas.surface:box()
        local scale=canvas.surface:GetEffectiveScale()
        assert(math.abs((left+width/2-x0)/scale-x)<1 and math.abs((top+height/2-y0)/scale-y)<1,
            "drag missing on client "..c.id)
    end

    test("leader drag and assistant arrow are visible together before either release",function()
        local w,l,a,g=raid()
        start(w,l)
        local initial=g:body()
        local boss=page(l).tokens[1]
        l:down(boss.x,boss.y)
        l:cursor(138,91)
        a.app.window.tools.Arrow:click()
        a:down(450,240)
        a:cursor(550,318)
        w:advance(.55)
        eq(g:body(),initial)
        eq(l.app:storedBody(),initial)
        eq(a.app:storedBody(),initial)
        for _,c in ipairs({g,a,l}) do
            shownAt(c,1,138,91)
            assert(c.app.window.canvas.used>0,"arrow missing on client "..c.id)
            eq(#page(c).arrows,0,"a preview changed the saved board")
        end
        a:up(550,318)
        w:advance(.35)
        assert(l.app.window.gesture,"assistant interrupted the leader's drag")
        eq(l.app:storedBody(),initial)
        l:up(138,91)
        w:advance(2)
        synced(w)
        local p=page(g)
        eq(p.tokens[1].x,138)
        eq(p.tokens[1].y,91)
        eq(#p.arrows,1)
        eq(p.arrows[1].x,450)
        eq(p.arrows[1].ty,318)
    end)

    test("an assistant can hold a stationary drag, then cancel even if a viewer misses the clear",function()
        local w,l,a,g=raid()
        start(w,l)
        local original=g:body()
        local x,y=page(a).tokens[1].x,page(a).tokens[1].y
        a:down(x,y)
        a:cursor(100,208)
        for i=1,7 do
            w:advance(.65)
            shownAt(g,1,100,208)
            shownAt(l,1,100,208)
            eq(g:body(),original)
        end
        local missed
        w.onSend=function(m)
            if m.from==2 and m.data:match("^J%d+:%d+:%d+:$") then missed=true m.drop=3 end
        end
        a.app.window:cancel()
        a:up(100,208)
        w:advance(.8)
        assert(missed,"no clear was sent on cancel")
        shownAt(l,1,x,y)
        w:advance(3)
        shownAt(g,1,x,y)
        eq(g:body(),original)
        synced(w)
    end)

    test("two assistants and the leader add tank icons at the same time without losing placements",function()
        local w,l,a,g,b=raid(true)
        start(w,l)
        for _,c in ipairs({l,a,b}) do
            c:down(120,-18,"LeftButton",c.app.window.picks[1])
            c:cursor(c.id*120,260)
        end
        w:advance(.45)
        eq(g.app.window.canvas.activeMarkers,4,"concurrent palette previews")
        eq(#page(g).tokens,1)
        for _,c in ipairs({a,b,l}) do c:up(c.id*120,260) end
        w:advance(3)
        synced(w)
        local p=page(g)
        eq(#p.tokens,4)
        local positions,numbers={},{}
        for i=2,4 do
            local t=p.tokens[i]
            eq(t.kind,"t")
            eq(t.y,260)
            positions[t.x],numbers[t.num]=true,true
        end
        assert(positions[120] and positions[240] and positions[480])
        assert(numbers[1] and numbers[2] and numbers[3],"roles were not renumbered")
    end)

    test("assistant can release a drag after the leader publishes an independent edit",function()
        local w,l,a,g=raid()
        start(w,l)
        place(l,"h",145,220)
        w:advance(.8)
        a:down(145,220)
        a:cursor(205,240)
        w:advance(.4)
        shownAt(g,2,205,240)
        place(l,"d",520,215)
        w:advance(.65)
        assert(a.app.window.gesture)
        eq(#page(g).tokens,3)
        a:up(218,260)
        w:advance(2)
        synced(w)
        eq(page(l).tokens[2].x,218)
        eq(page(l).tokens[3].kind,"d")
        eq(#a.app.past,0,"assistant undo could roll back the leader's edit")
        a.app:history()
        w:advance(.5)
        synced(w)
        eq(#page(g).tokens,3)
    end)

    test("late conflicting moves leave the published location intact and allow another edit",function()
        local w,l,a,g=raid()
        start(w,l)
        local t=page(a).tokens[1]
        a:down(t.x,t.y)
        a:cursor(530,260)
        w:advance(.3)
        l:drag(t.x,t.y,125,175,.3)
        w:advance(.6)
        eq(page(g).tokens[1].x,125)
        a:up(535,275)
        w:advance(2)
        synced(w)
        eq(page(g).tokens[1].x,125,"conflicting proposal replaced the leader's move")
        a:drag(125,175,150,225,.35)
        w:advance(1.5)
        synced(w)
        eq(page(g).tokens[1].y,225)
    end)

    test("opening a quiet assistant window follows the latest boss without switching the raid",function()
        local w,l,a,g=raid(false,{autoOpen=false})
        start(w,l,6)
        assert(not a.app.window or not a.app.window.frame:IsShown())
        local opened=a:cmd()
        w:advance(.8)
        eq(l.app.plan.boss,6,"first open selected a private boss")
        eq(opened.boss,6)
        opened.frame:Hide()
        assert(l.app:selectBoss(5,true))
        w:advance(42,.1)
        synced(w)
        assert(not opened.frame:IsShown())
        local before=l.app.net.out.rev
        a:cmd("map")
        w:advance(.85)
        eq(opened.boss,5)
        assert(opened.small and opened.picks[1]:IsVisible())
        eq(l.app.net.out.rev,before,"reopen sent a boss selection")
        a:drag(120,-18,485,265,.35,opened.picks[1])
        w:advance(1.5)
        synced(w)
        eq(page(g).tokens[#page(g).tokens].x,485)
    end)

    test("assistant draft, undo, redo and local saved layouts survive sharing and a boss switch",function()
        local w,l,a,g=raid()
        a:cmd("map")
        assert(a.app:selectBoss(5,true))
        assert(a.app:addPhase("Private strategy"))
        place(a,"d",110,250)
        assert(a.app:saveBaseline())
        a.app:history()
        local draft,key=a.app:storedBody(),a.app.planKey
        local past,future=a.app.past,a.app.future
        assert(#past>0 and #future>0)
        local db=a.EC.Board.copy(a.app.db)
        local function unchanged()
            eq(a.app.db.boss,db.boss)
            eq(a.app.planKey,key)
            for _,field in ipairs({"hyjal","slots","baselines","variants"}) do
                for k,v in pairs(db[field]) do eq(a.app.db[field][k],v,field.." "..k) end
                for k,v in pairs(a.app.db[field]) do eq(db[field][k],v,field.." "..k) end
            end
        end
        a:cmd("live")
        assert(not a.app.net.out,"assistant started a presentation")
        start(w,l)
        eq(#a.app.past,0)
        place(a,"h",120,255)
        assert(a.app:selectBoss(8))
        w:advance(3)
        synced(w)
        eq(page(g).boss,8)
        unchanged()
        assert(l.app:selectBoss(1))
        w:advance(1)
        synced(w)
        eq(page(g).tokens[2].kind,"h","queued switch skipped the assistant's edit")
        l:cmd("stop")
        w:advance(1)
        assert(a.app.net.remote.ended and not a.app.coedit)
        eq(a.app:storedBody(),draft)
        eq(a.EC.Wire.encode(a.app.plan),draft)
        eq(a.app.past,past)
        eq(a.app.future,future)
        unchanged()
    end)

    test("assistant navigation uses the leader's last layout even when personal legacy settings differ",function()
        local w,l,a,g=raid()
        local saved={}
        for _,id in ipairs({5,11}) do
            local legacy=id==5
            assert(l.app:selectBoss(id,legacy))
            assert(l.app:addPhase("Shared "..id))
            place(l,"t",100+id,120)
            saved[id]=l.app:storedBody()
            assert(a.app:selectBoss(id,not legacy))
            assert(a.app:addPhase("Private "..id))
        end
        local private=a.app:storedBody()
        start(w,l,1)
        for _,id in ipairs({5,11,5}) do
            local u=a.app.window
            u.bossPick:click()
            u.picker.rows[id]:click()
            w:advance(2)
            synced(w)
            eq(l.app.plan.boss,id)
            eq(l.app:storedBody(),saved[id])
            eq(g.app.window.boss,id)
            eq(a.app.db.variants[id],id~=5)
        end
        l:cmd("stop")
        w:advance(1)
        eq(a.app:storedBody(),private)
    end)

    test("assistant phase creation, rename, undo and redo follow the same live revision stream",function()
        local w,l,a,g=raid()
        start(w,l)
        assert(a.app:addPhase("East exit"))
        local id=a.app.plan.phaseIds[2]
        w:advance(1)
        synced(w)
        eq(l.app.plan.active,2)
        eq(l.app.plan.phaseIds[2],id)
        assert(a.app:renamePhase("Run east"))
        place(a,"t",180,280)
        w:advance(2)
        synced(w)
        eq(g.app.net.remote.plan.phaseNames[2],"Run east")
        local edited=g:body()
        a.app:history()
        w:advance(1)
        synced(w)
        eq(#page(g).tokens,1)
        a.app:history(true)
        w:advance(1)
        synced(w)
        eq(g:body(),edited)
        a.app:phase(1)
        w:advance(1)
        synced(w)
        eq(l.app.plan.active,1)
        eq(l.app.plan.phaseIds[2],id)
    end)

    test("demotion during a queued proposal revokes editing before the leader commits",function()
        local w,l,a,g=raid()
        start(w,l)
        local original=g:body()
        local t=page(l).tokens[1]
        l:down(t.x,t.y)
        a:drag(125,-18,205,207,.4,a.app.window.picks[2])
        w:advance(.25)
        assert(a.app.coedit.pending and l.app.net.out.inbox[w.roster[2].full])
        w:assistant(2,false)
        l:up(t.x,t.y)
        w:advance(1)
        synced(w)
        eq(g:body(),original,"a demoted assistant's queued proposal committed")
        a.app:edit(function() error("demoted viewer still editable") end)
        assert(not a.app.window.palette:IsVisible())
        w:assistant(2,true)
        w:advance(.3)
        place(a,"h",315,195)
        w:advance(1.5)
        synced(w)
        eq(page(g).tokens[2].x,315)
    end)

    test("a raider cannot replay another editor's preview, proposal or receipt",function()
        local w,l,a,g=raid()
        start(w,l)
        local captured={}
        w.onSend=function(m)
            local op=m.data:sub(1,1)
            if op=="J" or op=="E" or op=="K" then captured[op]=m m.lost=true end
        end
        local rev=l.app.net.out.rev
        local t=page(a).tokens[1]
        a:drag(t.x,t.y,188,187,.35)
        w:advance(.35)
        packet(l,assert(captured.J),3)
        packet(l,assert(captured.E),3)
        assert(not l.app.net.out.strokes or not next(l.app.net.out.strokes))
        eq(l.app.net.out.rev,rev)
        packet(l,captured.E,2)
        w:advance(.65)
        eq(l.app.net.out.rev,rev+1)
        assert(a.app.coedit.pending)
        packet(a,assert(captured.K),3)
        assert(a.app.coedit.pending,"accepted a receipt from a viewer")
        packet(a,captured.K,1)
        synced(w)
        eq(page(g).tokens[1].x,188)
    end)

    test("a dropped proposal and a dropped acknowledgement retry without duplicating an edit",function()
        local w,l,a,g=raid()
        start(w,l)
        local sent,acks,history=0,0,#l.app.past
        w.onSend=function(m)
            if m.data:match("^E") then
                sent=sent+1
                if sent==1 then m.drop=1 end
            elseif m.data:match("^K") then
                acks=acks+1
                if acks==1 then m.drop=2 end
            end
        end
        place(a,"d",221,209)
        w:advance(1)
        eq(#page(g).tokens,1)
        w:advance(10,.05)
        synced(w)
        assert(sent>=3 and acks>=2,"missing proposal or receipt retry")
        eq(#l.app.past,history+1)
        eq(#page(g).tokens,2)
        eq(page(g).tokens[2].x,221)
    end)

    test("missing middle fragments are repaired on both the proposal and the return path",function()
        local w,l,a,g=raid()
        start(w,l)
        local missedEdit,missedBoard,requested
        w.onSend=function(m)
            if not missedEdit and m.data:match("^E%d+:%d+:%d+:2:") then
                missedEdit=true
                m.drop=1
            elseif not missedBoard and m.data:match("^S%d+:%d+:2:") then
                missedBoard=true
                m.drop=2
            elseif m.from==2 and m.data:match("^Q%d+:") then requested=true end
        end
        a.app:edit(function(_,p)
            for j=1,14 do
                local label={op="N",kind="l",x=100+(j%4)*155,y=65+math.floor(j/4)*86,
                    text="Position for group "..j}
                assert(a.EC.Board.finish(p,label))
            end
        end)
        w:advance(1.5)
        assert(missedEdit)
        eq(#page(l).tokens,1,"partial proposal changed the leader's plan")
        eq(#page(g).tokens,1)
        w:advance(14,.05)
        assert(missedBoard and requested,"missing return fragment did not request repair")
        synced(w)
        eq(#page(g).tokens,15)
        eq(page(g).tokens[15].text,"Position for group 14")
    end)

    test("an unanswered proposal times out, restores the shared board and allows a fresh edit",function()
        local w,l,a,g=raid()
        start(w,l)
        local original=g:body()
        local sent=0
        w.onSend=function(m)
            if m.data:match("^E") then sent=sent+1 m.drop=1 end
        end
        place(a,"d",330,265)
        w:advance(42,.1)
        assert(sent>1 and sent<10,"proposals did not use bounded retries")
        synced(w)
        eq(g:body(),original)
        w.onSend=nil
        place(a,"h",100,155)
        w:advance(2)
        synced(w)
        eq(#page(g).tokens,2)
        eq(page(g).tokens[2].kind,"h")
    end)

    local function queuedGestures(kind)
        local w,l,a,g=raid()
        start(w,l)
        w.latency=1.85
        place(a,"h",150,190)
        place(a,"d",210,250)
        a.app.window.tools.Arrow:click()
        a:drag(150,190,315,340,.2)
        place(l,kind,280,290)
        w:advance(16,.05)
        synced(w)
        local p=page(g)
        eq(#p.tokens,4)
        eq(#p.arrows,1)
        local arrow=p.arrows[1]
        eq(arrow.tx,315)
        eq(p.tokens[arrow.anchor].x,150,"rebase lost the assistant's arrow anchor")
        local locations={}
        for _,t in ipairs(p.tokens) do locations[t.x]=t end
        eq(locations[150].kind,"h")
        eq(locations[210].kind,"d")
        eq(locations[280].kind,kind)
        if kind=="h" then assert(locations[150].num~=locations[280].num) end
    end

    test("queued gestures converge when round-trip time exceeds the proposal retry interval",function()
        queuedGestures("t")
    end)

    test("an arrow drawn before a healer is renumbered stays with the assistant's healer",function()
        queuedGestures("h")
    end)

    test("temporary restrictions and a missing leader heartbeat suspend assistance until resync",function()
        local w,l,a,g=raid()
        start(w,l)
        w:lock(true)
        local traffic=#w.messages
        assert(not a.app:editable() and not a.app.coedit)
        a.app:edit(function() error("assistant edited while paused") end)
        place(l,"d",125,305)
        w:advance(.8)
        eq(#w.messages,traffic)
        w:lock(false)
        w:advance(2)
        synced(w)
        w.onSend=function(m) if m.from==1 then m.drop=2 end end
        w:advance(27,.1)
        assert(a.app.net.remote.stale and not a.app.coedit and not a.app:editable())
        w.onSend=nil
        place(l,"t",270,245)
        w:advance(1.5)
        synced(w)
        place(a,"h",440,160)
        w:advance(2)
        synced(w)
        eq(#page(g).tokens,4)
    end)
end
