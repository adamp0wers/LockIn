return function(World,test,eq)
    local ec=World.new(1,"SOLO"):add(1).EC
    local B,W,H=ec.Board,ec.Wire,ec.Hyjal

    local function map(boss)
        local p=B.new(false)
        p.boss,p.phaseNames,p.phaseIds=boss,{"Plan"},{12}
        for i,page in ipairs(p.pages) do page.boss,page.phase,page.custom=boss,i,true end
        return p,p.pages[1]
    end

    local function spell(row,x,y)
        return {op="N",kind="s",spell=row,x=x,y=y}
    end

    test("ability markers use original encounter rows and never section headings",function()
        local count=0
        for boss,encounter in ipairs(H.encounters) do
            local p,page=map(boss)
            for row,move in ipairs(encounter.moves) do
                local title,entry=B.spell(boss,row)
                local v=spell(row,120+row*30,130)
                if move[2] then
                    count=count+1
                    eq(title,move[1])
                    eq(entry,H.spellIndex[encounter.slug][title])
                    eq(B.spellID(boss,title),row)
                    eq(B.iconDefault(page,#page.tokens+1,v),title)
                    local data=assert(W.preview(v,boss))
                    eq(#data,7)
                    eq(W.preview(v),data)
                    local copy=assert(W.readPreview(data,page))
                    eq(copy.spell,row)
                    assert(B.finish(page,copy))
                    eq(B.iconDefault(page,#page.tokens),title)
                else
                    eq(title,nil)
                    eq(B.spellID(boss,move[1]),nil)
                    assert(not W.preview(v,boss) and not B.finish(page,v))
                end
            end
            local body=assert(W.encode(p))
            local copy=assert(W.decodeLive(body))
            eq(W.encode(copy),body)
            for i,t in ipairs(page.tokens) do eq(copy.pages[1].tokens[i].spell,t.spell) end
        end
        eq(count,100)
        eq(B.spell(3,1),nil)
        eq(B.spellID(3,"Chaos Brand"),2)
        eq(B.spellID(1,"Chaos Brand"),nil)
        eq(B.spellID(999,"Chaos Brand"),nil)
        eq(B.spell(999,1),nil)
        local _,creature=B.spell(6,5)
        eq(creature.target,"npc=254472")
        local _,souls=B.spell(7,7)
        eq(souls.target,"npc=256819")
    end)

    test("unknown, missing and mismatched ability references fail closed",function()
        local p,page=map(3)
        local v=spell(2,120,130)
        local data=assert(W.preview(v))
        local first=data:sub(1,-2)
        local body=assert(W.encode(p))
        for _,bad in ipairs({first,first.."1",first.."0",first.."_",first.."?",data.."2"}) do
            assert(not W.readPreview(bad,page))
            local raw=body:gsub(";1%.",";1"..bad:sub(2)..".",1)
            assert(not W.decode(raw) and not W.decodeLive(raw))
        end
        for _,id in ipairs({false,0,-1,1,1.5,5,9,13,64,"2",{},math.huge}) do
            local bad=spell(id,120,130)
            assert(not B.validToken(bad,3) and not B.finish(page,bad))
            assert(not W.preview(bad,3))
            page.tokens[1]=bad
            assert(not W.encode(p))
            page.tokens[1]=nil
        end
        assert(not B.finish(page,spell(nil,120,130)))
        assert(not B.validToken({kind="t",x=120,y=130,spell=2},3))
        assert(not B.validToken({kind="s",x=120,y=130,spell=2,name="Arden"},3))
        local plain=B.new(false)
        assert(not B.finish(plain.pages[1],v) and not W.readPreview(data,plain.pages[1]))
        plain.pages[1].tokens[1]=v
        assert(not W.encode(plain))
        local source=H.spellIndex[H.encounters[3].slug]
        local entry=source["Chaos Brand"]
        source["Chaos Brand"]={target="invalid"}
        local invalid=B.spell(3,2)
        source["Chaos Brand"]=nil
        local missing=B.spellID(3,"Chaos Brand")
        source["Chaos Brand"]=entry
        eq(invalid,nil)
        eq(missing,nil)
    end)

    test("ability copies keep separate captions, raid marks, arrows and identity after erasing",function()
        local p,page=map(1)
        local before=assert(W.encode(p))
        assert(B.finish(page,spell(1,120,140)))
        assert(B.finish(page,spell(1,360,140)))
        page.tokens[1].alias="North"
        page.tokens[2].alias="South 🌿"
        assert(B.finish(page,{op="N",kind="A",x=360,y=140}))
        assert(B.finish(page,{op="A",anchor=2,x=360,y=140,tx=540,ty=250}))
        eq(page.tokens[3].anchor,2)
        assert(B.finish(page,{op="M",id=2,x=430,y=210}))
        eq(page.tokens[1].x,120)
        eq(B.origin(page,page.arrows[1]),430)
        local left,top,width=B.aliasRect(page,2,nil,430,210)
        eq(B.hitToken(page,left+width/2,top+8),2)
        local encoded=assert(W.encode(p))
        eq(W.apply(before,W.patch(before,encoded)),encoded)
        eq(W.apply(encoded,W.patch(encoded,before)),before)
        local restored=assert(W.decodeLive(encoded)).pages[1]
        eq(restored.tokens[1].alias,"North")
        eq(restored.tokens[2].alias,"South 🌿")
        assert(B.erase(restored,120,140))
        eq(restored.tokens[1].spell,1)
        eq(restored.tokens[2].anchor,1)
        eq(restored.arrows[1].anchor,1)
        assert(B.erase(restored,430,210))
        eq(restored.tokens[1].kind,"A")
        eq(restored.tokens[1].anchor,nil)
        eq(#restored.arrows,0)
    end)

    test("0.4.0 custom phase drafts are unchanged until a new marker is placed",function()
        local old="230,51~jT1BrCBKpM,68~kT1Iqng;1.;1j2Q2Bh443s4.12Q2B5p4j;1.;1.;~mQl3jBQOcltBsTg"
        local p=assert(W.decode(old))
        eq(W.encode(p),old)
        eq(p.phaseNames[2],"Split")
        eq(p.pages[2].tokens[1].alias,"West")
        assert(B.finish(p.pages[2],spell(7,410,180)))
        local body=assert(W.encode(p))
        eq(#body,#old+6)
        eq(W.apply(old,W.patch(old,body)),body)
        eq(W.decodeLive(body).pages[2].tokens[3].spell,7)
        eq(W.apply(body,W.patch(body,old)),old)
    end)

    test("coediting matches the correct ability when a different ability is deleted",function()
        local p,page=map(1)
        assert(B.finish(page,spell(1,130,130)))
        assert(B.finish(page,spell(2,230,130)))
        local a,b=B.copy(p),B.copy(p)
        assert(B.erase(a.pages[1],130,130))
        assert(B.finish(a.pages[1],{op="M",id=1,x=270,y=204}))
        b.pages[1].tokens[2].alias="Dispel"
        local result=assert(ec.Merge.rebase(p,a,b))
        local t=result.pages[1].tokens[1]
        eq(t.spell,2)
        eq(t.x,270)
        eq(t.alias,"Dispel")
        a,b=B.copy(result),B.copy(result)
        for i,plan in ipairs({a,b}) do
            local side=plan.pages[1]
            assert(B.finish(side,spell(2,100*i,70)))
            assert(B.finish(side,{op="A",anchor=2,x=100*i,y=70,tx=500,ty=100*i}))
        end
        local merged=assert(ec.Merge.rebase(result,a,b)).pages[1]
        eq(#merged.tokens,3)
        eq(#merged.arrows,2)
        for _,arrow in ipairs(merged.arrows) do eq(merged.tokens[arrow.anchor].x,arrow.ty) end
    end)

    test("a group preview fits all 96 selections and checks references against the receiving page",function()
        local p,page=map(1)
        local tokens,arrows={},{}
        for i=1,B.MAX_TOKENS do
            assert(B.finish(page,spell(1,100+i,140)))
            tokens[i]=true
        end
        for i=1,B.MAX_ARROWS do
            assert(B.finish(page,{op="A",anchor=i,x=100+i,y=140,tx=410+i,ty=240}))
            arrows[i]=true
        end
        local full=assert(B.groupPreview(page,tokens,arrows,-15,35))
        local data=assert(W.preview(full))
        eq(#data,21)
        eq(data:sub(6),string.rep("_",16))
        local read=assert(W.readPreview(data,page))
        eq(read.dx,-15)
        eq(read.dy,35)
        for i=1,B.MAX_TOKENS do assert(read.tokens[i]) end
        for i=1,B.MAX_ARROWS do assert(read.arrows[i]) end
        local sparse=assert(B.groupPreview(page,{[1]=true,[56]=true},{[1]=true,[40]=true},10,7))
        read=assert(W.readPreview(W.preview(sparse),page))
        for i=1,B.MAX_TOKENS do eq(read.tokens[i],sparse.tokens[i]) end
        for i=1,B.MAX_ARROWS do eq(read.arrows[i],sparse.arrows[i]) end
        local before=assert(W.encode(p))
        assert(B.finish(page,read))
        eq(page.tokens[1].x,111)
        eq(page.tokens[2].x,102)
        eq(page.arrows[1].anchor,1)
        eq(page.arrows[40].anchor,0)
        eq(page.arrows[40].x,150)
        local after=assert(W.encode(p))
        eq(W.apply(before,W.patch(before,after)),after)
        assert(not W.readPreview(data,B.empty()))
        for _,bad in ipairs({data.."1",data:sub(1,-2),data:sub(1,-2).."?",
            "G____"..data:sub(6),data:sub(1,5)..string.rep("0",16)}) do
            assert(not W.readPreview(bad,page))
        end
        for _,bad in ipairs({{},{[0]=true},{[57]=true},{[1]=false},{[1.5]=true},{a=true}}) do
            local invalid={op="G",tokens=bad,arrows={},dx=20,dy=-10}
            assert(not B.finish(page,invalid) and not W.preview(invalid))
        end
        eq(W.encode(p),after)
    end)

    test("group translation clamps once and keeps owners, captions and attached arrows together",function()
        local p,page=map(1)
        assert(B.finish(page,spell(2,120,120)))
        page.tokens[1].alias="Roots"
        assert(B.finish(page,{op="N",kind="H",x=120,y=120}))
        assert(B.finish(page,{op="N",kind="l",text="Spread here",x=260,y=120}))
        assert(B.finish(page,{op="A",anchor=1,x=120,y=120,tx=560,ty=330}))
        assert(B.finish(page,{op="A",anchor=1,x=120,y=120,tx=420,ty=230}))
        local before=assert(W.encode(p))
        local group=assert(B.groupPreview(page,{[2]=true,[3]=true},{true},999,999))
        assert(group.tokens[1] and group.tokens[2])
        eq(group.dx,B.W-3-560)
        eq(group.dy,B.H-3-330)
        local moved=B.groupPage(page,group)
        eq(W.encode(p),before)
        eq(moved.tokens[2].anchor,1)
        eq(moved.tokens[3].x-moved.tokens[1].x,140)
        eq(moved.arrows[1].anchor,1)
        eq(moved.arrows[1].tx,717)
        eq(moved.arrows[2].tx,420)
        eq(B.origin(page,page.arrows[2],group),277)
        eq(B.hitToken(page,277,187,group),1)
        eq(B.hitToken(page,120,120,group),nil)
        local bad=B.copy(group)
        bad.dx=bad.dx+1
        assert(not W.readPreview(W.preview(bad),page))
        assert(not B.finish(page,bad))
        assert(B.finish(page,group))
        eq(page.tokens[1].alias,"Roots")
        eq(page.tokens[3].text,"Spread here")
        local expected=B.copy(p)
        expected.pages[1]=moved
        eq(W.encode(p),W.encode(expected))
        local noop=assert(B.groupPreview(page,{}, {true},0,0))
        assert(not B.finish(page,noop))
        eq(page.arrows[1].anchor,1)
    end)

    test("leader and assistant broadcast ability and group motion before committing",function()
        local w=World.new(3,"RAID")
        w.roster[2].assistant=true
        local l,a,g=w:add(1),w:add(2),w:add(3)
        l:cmd("live")
        w:advance(2)
        local original=g:body()
        local v=spell(2,220,160)
        l.app.net:preview(v)
        w:advance(.6)
        eq(g.app.net.remote.preview.spell,2)
        eq(g:body(),original)
        l.app.net:preview(nil)
        l.app:edit(function(_,page)
            assert(B.finish(page,v))
            assert(B.finish(page,spell(2,290,160)))
        end)
        w:advance(1.5)
        local page=a.app.plan.pages[1]
        local group=assert(B.groupPreview(page,{[2]=true,[3]=true},{},60,35))
        local committed=g:body()
        a.app.net:preview(group)
        w:advance(.6)
        local overlay=g.EC.Collab.overlay(g.app,g.app.net.remote.plan.pages[1])
        eq(overlay.tokens[2].x,280)
        eq(overlay.tokens[3].x,350)
        eq(g:body(),committed)
        a.app.net:preview(nil)
        a.app:edit(function(_,working) assert(B.finish(working,group)) end)
        w:advance(3)
        eq(g:body(),l.app:storedBody())
        eq(a.app:storedBody(),g:body())
        eq(g.app.net.remote.plan.pages[1].tokens[3].x,350)
        eq(g.app.net.remote.plan.pages[1].tokens[2].spell,2)
        assert(not a.app.coedit.pending and not w.overBudget)
    end)
end
