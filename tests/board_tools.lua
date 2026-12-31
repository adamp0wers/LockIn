return function(World,test,eq)
    local function tap(c,x,y,key)
        c:down(x,y,key)
        c:up(x,y)
    end
    local function grip(c,which)
        local f=assert(c.app.window.canvas.grips[which])
        assert(f:IsVisible() and not f.mouse)
        return f
    end
    local function drag(c,part,steps)
        local f=grip(c,part)
        local x,y=f.x,f.y
        local dx=part=="text" and steps*4 or steps*4/1.4
        c:drag(x,y,x+f.sx*dx,y+(part=="text" and 0 or f.sy*dx),.25)
    end

    test("corner and side drags separately resize the icon and actual type, never the position",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("generic")
        local app=c.app
        local t=app.plan.pages[1].tokens[2]
        local start=app:storedBody()
        local n=#app.past
        tap(c,t.x,t.y)
        local m=u.canvas.markers[2]
        local f=grip(c,"icon")
        local x,y=f.x,f.y
        c:down(x,y)
        c:cursor(x+f.sx*14,y+f.sy*14)
        w:advance(.2)
        eq(app:storedBody(),start)
        eq(#app.past,n)
        eq(t.iconScale,nil)
        eq(m.icon:GetWidth(),39)
        eq(m.glyph.fontSize,10)
        assert(u.canvas.sizeBadge:IsVisible())
        c:up(x+f.sx*14,y+f.sy*14)
        eq(t.iconScale,150)
        eq(#app.past,n+1)
        eq(t.textScale,nil)
        drag(c,"text",6)
        eq(#app.past,n+2)
        eq(t.textScale,160)
        eq(m.glyph.fontSize,16)
        eq(m.icon:GetWidth(),39)
        eq(t.x,360) eq(t.y,55)
        local saved=app:storedBody()
        app:history()
        eq(m.glyph.fontSize,10)
        eq(m.icon:GetWidth(),39)
        app:history(true)
        eq(app:storedBody(),saved)
        eq(m.glyph.fontSize,16)
        tap(c,360,55)
        f=grip(c,"text")
        tap(c,f.x,f.y,"RightButton")
        eq(m.glyph.fontSize,10)
        eq(m.icon:GetWidth(),39)
        f=grip(c,"icon")
        tap(c,f.x,f.y,"RightButton")
        eq(app:storedBody(),start)
        eq(m.icon:GetWidth(),26)
        tap(c,74,63)
        assert(not u.canvas.sizeFocus and not f:IsShown())
        assert(not u.canvas.markers[2].ecHot)
    end)

    test("font grips on standalone Unicode labels work before a click and near both board edges",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        c.app:edit(function(_,p)
            p.tokens[2]={kind="l",text="Équipe 火",x=701,y=19}
            p.tokens[3]={kind="l",text="Stack here",x=19,y=366}
        end)
        local p=c.app.plan.pages[1]
        for i=2,3 do
            local m=u.canvas.markers[i]
            c:cursor(m.ecX,m.ecY)
            u:track()
            local f=grip(c,"text")
            assert(not u.canvas.grips.icon:IsShown())
            eq(f.sx,i==2 and -1 or 1)
            drag(c,"text",15)
            eq(p.tokens[i].textScale,200)
            eq(m.text.fontSize,28)
            assert(m.ecX-m.ecWidth/2>=1 and m.ecX+m.ecWidth/2<=719)
            assert(m.ecY-m.ecHeight/2>=1 and m.ecY+m.ecHeight/2<=399)
            eq(c.EC.Board.hitToken(p,m.ecX+m.ecWidth/2-3,m.ecY),i)
            local n=#c.app.past
            drag(c,"text",4)
            eq(#c.app.past,n)
            drag(c,"text",-20)
            eq(p.tokens[i].textScale,60)
            assert(m.text.fontSize>=7 and m.text.fontSize<14)
            local x,y=m.ecX,m.ecY
            c:drag(x,y,310,220,.2)
            eq(p.tokens[i].textScale,60)
            eq(p.tokens[i].x,310)
            eq(p.tokens[i].y,220)
            tap(c,310,220)
            eq(u.dialogTitle:GetText(),"Edit label")
            eq(u.input:GetText(),p.tokens[i].text)
            u:dismiss()
            if i==2 then c:drag(310,220,440,120,.2) end
        end
    end)

    test("Shift sizing handles mixed box selections, cancel, attachments, and one undo per edit",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local B=c.EC.Board
        c.app:edit(function(_,p)
            p.tokens[2]={kind="t",num=1,x=110,y=130,alias="Kite",textScale=120}
            p.tokens[3]={kind="l",x=205,y=135,text="Stack"}
            p.tokens[4]={kind="A",x=110,y=104,anchor=2}
            p.arrows[1]={anchor=2,x=110,y=130,tx=270,ty=130}
        end)
        local p=c.app.plan.pages[1]
        local start=c.app:storedBody()
        local n=#c.app.past
        c:drag(55,74,285,170,.22)
        assert(u.selection.tokens[2] and u.selection.tokens[3] and u.selection.tokens[4])
        local f=grip(c,"icon")
        c:down(f.x,f.y)
        c:cursor(f.x+30,f.y-30)
        w:advance(.2)
        assert(u.localPreview and u.localPreview.op=="S")
        u.selectionKeys:invoke("OnKeyDown","ESCAPE")
        c:up(290,130)
        eq(c.app:storedBody(),start)
        eq(#c.app.past,n)
        assert(not u.gesture and not u.selection and not u.canvas.sizeFocus)
        c:drag(55,74,285,170,.22)
        c.shift=true
        drag(c,"icon",5)
        c.shift=false
        eq(#c.app.past,n+1)
        assert(u.selection)
        eq(p.tokens[1].iconScale,nil)
        eq(p.tokens[2].iconScale,150)
        eq(p.tokens[2].textScale,170)
        eq(p.tokens[3].textScale,150)
        eq(p.tokens[3].iconScale,nil)
        eq(p.tokens[4].iconScale,150)
        eq(p.tokens[4].anchor,2)
        eq(p.tokens[4].textScale,nil)
        eq(p.arrows[1].anchor,2)
        local x,y=B.tokenPoint(p,4)
        assert(B.distance2(x,y,110,130)>30^2)
        local ax,ay=B.arrowSpan(p,p.arrows[1])
        assert(ax>130 and ay==130)
        c.app:history()
        eq(c.app:storedBody(),start)
    end)

    test("brush paints across a marker without moving it, merges overlap and protects the marker during erasure",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local start=c.app:storedBody()
        local n=#c.app.past
        u.tools.Danger:click()
        c:down(210,135)
        c:cursor(467,135)
        w:advance(.2)
        assert(u.localPreview and u.localPreview.op=="D" and u.canvas.brush:IsVisible())
        eq(c.app:storedBody(),start)
        eq(#c.app.past,n)
        c:up(467,135)
        local p=c.app.plan.pages[1]
        eq(#p.danger,1)
        eq(#c.app.past,n+1)
        eq(c.EC.Danger.hit(p,360,135),1)
        assert(not c.EC.Danger.hit(p,360,178))
        local a=u.canvas.paint[2]
        local count=a.used
        assert(count>0 and a[1].color[4]<.5)
        c:drag(210,135,467,135,.25)
        eq(#p.danger,2)
        eq(a.used,count)
        eq(c.EC.Danger.hit(p,360,135),2)
        tap(c,360,135,"RightButton")
        eq(#p.tokens,1) eq(#p.danger,1)
        tap(c,360,135,"RightButton")
        eq(#p.tokens,1) eq(p.danger,nil)
        eq(c.app:storedBody(),start)
        eq(a.used,0)
        c.app:history()
        assert(a.used>0)
        c.app:history(true)
        eq(a.used,0)
        tap(c,145,112)
        eq(#c.app.plan.pages[1].danger[1],2)
        u.tools.Erase:click()
        tap(c,145,112)
        eq(c.app:storedBody(),start)
    end)

    test("escape cancels danger, handles long paths at map edges, and never changes a closed plan",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local start=c.app:storedBody()
        u.tools.Danger:click()
        c:down(0,0)
        c:cursor(730,430)
        u:track()
        assert(u.localPreview)
        u.selectionKeys:invoke("OnKeyDown","ESCAPE")
        c:up(730,430)
        eq(c.app:storedBody(),start)
        eq(u.canvas.paint[1].used,0)
        assert(not u.gesture)
        u.selectionKeys:invoke("OnKeyDown","ESCAPE")
        eq(u.tool,"Move")
        assert(u.frame:IsShown())
        u.tools.Danger:click()
        c:down(2,4)
        for i=1,94 do c:cursor(6*i,i%2==1 and 20 or 60) u:track() end
        c:up(723,91)
        local p=c.app.plan.pages[1]
        eq(#p.danger[1],c.EC.Board.MAX_POINTS*2)
        assert(c.EC.Danger.hit(p,720,92))
        for _,layer in ipairs(u.canvas.paint) do
            for i=1,layer.used do
                local rect=layer[i]
                assert(rect.paintX>=0 and rect.paintX+rect.paintW<=720 and
                    rect.paintY>=0 and rect.paintY+rect.paintH<=400)
            end
        end
        local stored=c.app:storedBody()
        c:down(500,130)
        u.frame:Hide()
        c:up(519,273)
        eq(c.app:storedBody(),stored)
        eq(c.EC.Wire.encode(c.EC.Wire.decode(stored)),stored)
    end)

    test("saved layouts, copied phases and the clean snip include sizes and paint without controls",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local app=c.app
        u.tools.Danger:click()
        c:drag(80,80,225,240,.24)
        u.tools.Move:click()
        tap(c,360,135)
        drag(c,"icon",5)
        drag(c,"text",4)
        eq(u.canvas.markers[1].icon:GetWidth(),48)
        assert(app:saveBaseline())
        u.copyMap:click()
        assert(u.capturing)
        local clean=u.captureView.canvas
        assert(clean.paint[1].used>0)
        eq(clean.markers[1].icon:GetWidth(),48)
        eq(clean.markers[1].text.fontSize,15)
        assert(not clean.grips and not clean.brush and not clean.sizeFocus)
        c.EC.MapCopy.close(u)
        assert(app:copyToNext())
        eq(app.plan.active,2)
        local p,q=app.plan.pages[1],app.plan.pages[2]
        assert(p.danger~=q.danger and p.danger[1]~=q.danger[1])
        eq(q.tokens[1].iconScale,150)
        eq(q.tokens[1].textScale,140)
        app:phase(1)
        app:resetPhase()
        assert(not app.plan.pages[1].danger)
        assert(app:loadBaseline())
        eq(app.plan.pages[1].tokens[1].textScale,140)
        eq(#app.plan.pages[1].danger,1)
    end)

    test("sizing and danger records are compact, validated and independent of normal labels",function()
        local c=World.new(1,"SOLO"):add(1)
        local B,W=c.EC.Board,c.EC.Wire
        local p=B.new(false)
        local page=p.pages[1]
        local initial=W.encode(p)
        local function packed(text) return "~"..W.packText(text) end
        page.tokens[1]={kind="l",x=120,y=104,text="[ECS]1+1aa",textScale=180}
        page.tokens[2]={kind="d",x=244,y=142,num=1,alias="[ECD]1+000",iconScale=60,textScale=130}
        for i=3,42 do page.tokens[i]={kind="a",x=i*13,y=101,iconScale=120} end
        local points={0,0,720,400}
        for i=3,B.MAX_POINTS do points[2*i-1],points[2*i]=i*4,i*8 end
        page.danger={points,{36,94}}
        local body=assert(W.encode(p))
        local q=assert(W.decodeLive(body))
        eq(W.encode(q),body)
        eq(W.apply(initial,W.patch(initial,body)),body)
        eq(q.pages[1].tokens[1].text,"[ECS]1+1aa")
        eq(q.pages[1].tokens[2].alias,"[ECD]1+000")
        eq(q.pages[1].tokens[42].iconScale,120)
        eq(q.pages[1].danger[1][4],400)
        eq(q.pages[1].danger[2][2],94)
        local live=assert(W.preview({op="D",stroke=points}))
        assert(#live<=180)
        eq(W.preview(W.readPreview(live,page)),live)
        local v={op="S",part="both",tokens={[1]=true,[42]=true},delta=30}
        eq(W.readPreview(W.preview(v),page).delta,30)
        for _,bad in ipairs({"S","Stgaa","SiU1","Sit0","Sxxxxx","D","D---","D0010","D"..string.rep("000",49)}) do
            assert(not W.readPreview(bad,page),bad)
        end
        for _,bad in ipairs({"[ECS]1+16a","[ECS]0+1af","[ECD]1-000","[ECD]9+000","[ECD]1+---","[ECD]1+01"}) do
            assert(not W.decodeLive(initial..packed(bad)),bad)
        end
        local base=B.new(false)
        base.pages[1].tokens[1]={kind="l",x=120,y=95,text="Any"}
        local plain=W.encode(base)
        for _,bad in ipairs({"[ECS]1+1bb","[ECS]1+1a1","[ECS]1+1aa","[ECS]1+1af1ag","[ECS]1+1a_"}) do
            assert(not W.decodeLive(plain..","..packed(bad)),bad)
        end
        for _,bad in ipairs({0,59,61,210,false,"150",0/0}) do
            base.pages[1].tokens[1].textScale=bad
            assert(not W.encode(base))
        end
        base.pages[1].tokens[1].textScale=nil
        for _,bad in ipairs({{},{{}},{{2,3}},{{12,20,24}},{{724,400}},{{-2,0}}}) do
            base.pages[1].danger=bad
            assert(not W.encode(base))
        end
    end)

    test("leader and assistant preview both tools without leaking grips or changing viewers' drafts",function()
        local w=World.new(3,"RAID")
        local l,a,g=w:add(1),w:add(2),w:add(3)
        w:assistant(2,true)
        local u=l:cmd("live")
        w:advance(1)
        local old=g:body()
        local private=g.app:storedBody()
        tap(l,360,135)
        local h=grip(l,"icon")
        local x,y=h.x,h.y
        l:down(x,y)
        l:cursor(x+h.sx*14,y+h.sy*14)
        w:advance(.5)
        eq(g:body(),old)
        for _,peer in ipairs({a,g}) do
            eq(peer.app.window.canvas.markers[1].icon:GetWidth(),48)
            assert(not peer.app.window.canvas.sizeFocus)
        end
        l:up(x+h.sx*14,y+h.sy*14)
        w:advance(1)
        eq(g.app.net.remote.plan.pages[1].tokens[1].iconScale,150)
        local au=a.app.window
        au.tools.Danger:click()
        a:down(155,130)
        a:cursor(195,220)
        w:advance(.55)
        assert(u.canvas.paint[1].used>0 and g.app.window.canvas.paint[1].used>0)
        assert(not l.app.plan.pages[1].danger)
        a:up(195,220)
        w:advance(2)
        eq(g:body(),l.app:storedBody())
        eq(#l.app.plan.pages[1].danger,1)
        au.tools.Move:click()
        tap(a,360,135)
        drag(a,"text",5)
        w:advance(2)
        eq(l.app.plan.pages[1].tokens[1].textScale,150)
        eq(g.app.window.canvas.markers[1].text.fontSize,17)
        eq(g:body(),l.app:storedBody())
        eq(g.app:storedBody(),private)
        assert(not g.app.window.tools.Danger:IsVisible())
        local body=g:body()
        tap(g,360,135)
        g:drag(360,135,210,180,.2)
        w:advance(.4)
        eq(g:body(),body)
        assert(not g.app.window.canvas.sizeFocus)
    end)

    test("resizing every icon family preserves positions, names and normal sizes on recycled frames",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local app,B=c.app,c.EC.Board
        local spell=assert(B.spellID(1,"Entangling Roots"))
        app:edit(function(_,p)
            p.tokens={
                {kind="b",x=19,y=19,enemy=1},
                {kind="p",x=170,y=218,name="Arden Ironbloom",class=1},
                {kind="h",num=12,x=701,y=366},
                {kind="a",x=120,y=116},
                {kind="3",x=320,y=122},
                {kind="s",x=510,y=144,spell=spell},
                {kind="H",x=640,y=200,alias="Skull"},
            }
        end)
        local page=app.plan.pages[1]
        local base={32,18,26,26,26,20,26}
        for i,t in ipairs(page.tokens) do
            local m=u.canvas.markers[i]
            local x,y=t.x,t.y
            tap(c,m.ecX,m.ecY)
            c.shift=true
            drag(c,"icon",11)
            c.shift=false
            eq(t.x,x) eq(t.y,y)
            eq(t.iconScale,200)
            eq(m.icon:GetWidth(),2*base[i])
            if B.hasText(t,1) then
                eq(t.textScale,200)
                local cx,cy=u.canvas:captionCenter(i)
                assert(cx-m.ecWidth/2>=0 and cx+m.ecWidth/2<=720)
                assert(cy-m.ecHeight/2>=0 and cy+m.ecHeight/2<=400)
                local h=grip(c,"text")
                assert(h.x>=7 and h.x<=713 and h.y>=7 and h.y<=393)
                if t.kind=="p" then
                    eq(u.canvas:hitToken(page,cx+m.ecWidth/2-3,cy),i)
                    eq(m.ecName,t.name)
                end
            else assert(not u.canvas.grips.text:IsShown()) end
            if i==1 and m.portraitRing then eq(m.portraitRing:GetWidth(),64) end
            if t.kind=="a" then
                eq(m.icon:GetHeight(),52)
                eq(m.icon.texture,c.EC.Kit.asset("UI/Adds"))
            end
        end
        app:resetPhase()
        local m=u.canvas.markers[1]
        eq(m.icon:GetWidth(),32)
        eq(m.text.fontSize,11)
        assert(not u.canvas.sizeFocus)
    end)

    test("a small grip drag crosses the dead zone once, and a paused gesture cancels cleanly",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        tap(c,360,135)
        local f=grip(c,"text")
        local x,y=f.x,f.y
        local n=#c.app.past
        c:down(x,y)
        c:cursor(x+2.5,y) u:track()
        assert(not u.localPreview)
        c:cursor(x+4,y) u:track()
        c:up(x+4,y)
        eq(c.app.plan.pages[1].tokens[1].textScale,110)
        eq(#c.app.past,n+1)
        f=grip(c,"icon")
        x,y=f.x,f.y
        c:down(x,y)
        c:cursor(x+20,y-18) u:track()
        assert(u.localPreview)
        u.tools.Arrow:click()
        c:up(x+20,y-18)
        eq(#c.app.past,n+1)
        eq(c.app.plan.pages[1].tokens[1].iconScale,nil)
        assert(not f:IsVisible() and not u.canvas.sizeFocus and not u.gesture)
    end)

    test("paint-only maps stay editable up to the stroke limit with no partial commits",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        local app,B=c.app,c.EC.Board
        app:edit(function(_,p) p.tokens={} end)
        u.tools.Danger:click()
        for i=1,B.MAX_STROKES do tap(c,50+i*14,105) end
        local cap=app:storedBody()
        eq(#app.plan.pages[1].danger,B.MAX_STROKES)
        local n=#app.past
        tap(c,50,250)
        eq(#app.past,n)
        eq(app:storedBody(),cap)
        assert(app:layoutActions().clear and app:layoutActions().save)
        assert(app:saveBaseline())
        tap(c,64,105,"RightButton")
        eq(#app.plan.pages[1].danger,B.MAX_STROKES-1)
        assert(app:loadBaseline())
        eq(app:storedBody(),cap)
    end)

    test("parallel edits preserve independent font, art, movement and painted strokes",function()
        local c=World.new(1,"SOLO"):add(1)
        local B,M=c.EC.Board,c.EC.Merge
        local base=B.new(true)
        local a,b=B.copy(base),B.copy(base)
        a.pages[1].tokens[2].iconScale=150
        a.pages[1].danger={{100,80}}
        b.pages[1].tokens[2].textScale=140
        b.pages[1].tokens[2].x=237
        b.pages[1].danger={{150,80}}
        local result=assert(M.rebase(base,a,b)).pages[1]
        eq(result.tokens[2].iconScale,150)
        eq(result.tokens[2].textScale,140)
        eq(result.tokens[2].x,237)
        eq(#result.danger,2)
        b.pages[1].tokens[2].iconScale=110
        assert(not M.rebase(base,a,b))
    end)
end
