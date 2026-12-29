-- Exercise the same model and codec loaded from the TOC by the game fixture.
return function(World,test,eq)
    local function modules()
        local client=World.new(1,"SOLO"):add(1)
        return client.EC.Board,client.EC.Wire
    end

    test("all 32 UTF-8 label characters fit a preview and preserve wire punctuation",function()
        local B,W=modules()
        local plan=B.new(false)
        plan.boss,plan.small=11,true
        local wide=string.rep("🌿",32)
        local punctuation="Stack !@;,.:^~ %, #1 → 東"
        for i,page in ipairs(plan.pages) do
            for j,text in ipairs({wide,punctuation}) do
                local v={op="N",kind="l",text=text,x=j==1 and 19 or 701,y=i*75}
                local wire=assert(W.preview(v))
                assert(#wire<=W.CHUNK and not wire:find("[^%w_%-]"))
                local input=assert(W.readPreview(wire,page))
                eq(input.text,text)
                assert(B.finish(page,input))
                local x,y=B.tokenPoint(page,j)
                local half=B.labelWidth(text)/2
                assert(x-half>=2 and x+half<=B.W-2)
                eq(B.hitToken(page,x,y),j)
            end
        end
        local body=assert(W.encode(plan))
        assert(not body:find("[!@%^|]"))
        local decoded=assert(W.decode(body))
        eq(decoded.boss,11)
        eq(decoded.small,true)
        for _,page in ipairs(decoded.pages) do
            eq(page.boss,11)
            eq(page.tokens[1].text,wide)
            eq(page.tokens[2].text,punctuation)
        end
        eq(W.encode(decoded),body)
        eq(B.cleanLabel("   Stack A   "),"Stack A")
        local player={op="N",kind="p",x=250,y=175,name=string.rep("東",24),class=8}
        local packed=assert(W.preview(player))
        assert(#packed<=W.CHUNK)
        eq(W.readPreview(packed,plan.pages[1]).name,player.name)
        assert(B.finish(plan.pages[1],player))
        eq(W.decode(W.encode(plan)).pages[1].tokens[3].name,player.name)
        local older=assert(W.decode("1;1p1F3901.;1.;1.;1.;8~c3~81ine"))
        eq(older.pages[1].tokens[1].name,"Áine")
    end)

    test("labels reject WoW markup, controls, malformed UTF-8 and oversized text",function()
        local B,W=modules()
        for _,bad in ipairs({"","     ","|Tcustom:20|t","|cffffffffx|r","a\nb","\0","A\127",
            "\194\128","\192\175","\237\160\128","\244\144\128\128","\226\128\174",
            "\240\159",string.rep("a",33),string.rep("東",33)}) do
            assert(not B.validLabel(bad))
            assert(not W.preview({op="N",kind="l",text=bad,x=400,y=100}))
        end
        local page=B.empty(1,1)
        for _,bad in ipairs({"","0","00","v0","!!!","~","!@:","V","_"}) do
            assert(not W.readPreview("Nl1F39"..bad,page))
            assert(not W.decode("110;1l1F3901.;1.;1.;1.;~"..bad))
        end
    end)

    test("invalid Hyjal headers, dangling attachments and duplicate identities fail closed",function()
        local _,W=modules()
        for _,header in ipairs({"010","510","1e0","001","112","111","1a1","1x0","1000","210","3b1"}) do
            assert(not W.decode(header..";1.;1.;1.;1.;"))
        end
        for _,markers in ipairs({"A1F391","A1F392B1F391","b1F39B1F391A1F391",
            "t1F390","t1F391t1F391","A1F39","A1F390A1F390","t1F39","l1F3901"}) do
            assert(not W.decode("110;1"..markers..".;1.;1.;1.;"))
        end
        assert(not W.decode("110;1p1F3901.;1.;1.;1.;~gg"))
        assert(not W.decode("110;1l1F3901.;1.;1.;1.;1Arden Vale"))
    end)

    test("role numbers and forward mark references survive removal, reuse and a round trip",function()
        local B,W=modules()
        local plan=B.new(false)
        plan.boss=1
        local page=plan.pages[1]
        page.boss=1
        local function place(kind,x,y)
            assert(B.finish(page,{op="N",kind=kind,x=x,y=y}))
        end
        place("H",50,50)
        place("t",150,180)
        place("t",360,180)
        place("H",360,180)
        eq(#page.tokens,3)
        eq(page.tokens[1].anchor,3)
        assert(B.erase(page,150,180))
        eq(page.tokens[1].anchor,2)
        eq(B.roleID(page,2),"T2")
        place("t",160,180)
        eq(B.roleID(page,3),"T1")
        local x,y=B.tokenPoint(page,1,{op="M",id=2,x=480,y=85})
        assert(B.finish(page,{op="M",id=2,x=480,y=85}))
        local reloaded=W.decode(W.encode(plan)).pages[1]
        eq(B.roleID(reloaded,2),"T2")
        eq(reloaded.tokens[1].anchor,2)
        assert(B.erase(reloaded,480,85))
        eq(reloaded.tokens[1].anchor,nil)
        eq(reloaded.tokens[1].x,x)
        eq(reloaded.tokens[1].y,y)
    end)

    test("clipped arrow tips remain draggable and a full phase can edit its final arrow",function()
        local B,W=modules()
        local p=B.empty(1,2)
        assert(B.finish(p,{op="N",kind="t",x=100,y=180}))
        assert(B.finish(p,{op="N",kind="b",x=500,y=180}))
        for _=1,B.MAX_ARROWS do
            assert(B.finish(p,{op="A",anchor=1,x=100,y=180,tx=500,ty=180}))
        end
        local ax,ay,tx,ty=B.arrowSpan(p,p.arrows[1])
        eq(ax,121)
        eq(B.hitToken(p,ax,ay),nil)
        eq(tx,479)
        local id,handle=B.hitArrow(p,tx,ty)
        eq(id,B.MAX_ARROWS)
        eq(handle,"end")
        eq(select(2,B.hitArrow(p,ax+2,ay)),"start")
        eq(select(2,B.hitArrow(p,300,180)),"middle")
        local motion={op="A",id=id,anchor=0,x=220,y=70,tx=550,ty=260}
        local wire=assert(W.preview(motion))
        assert(not W.readPreview(wire:sub(1,-2),p))
        assert(not W.readPreview(wire:sub(1,-2).."0",p))
        assert(B.finish(p,W.readPreview(wire,p)))
        eq(#p.arrows,B.MAX_ARROWS)
        eq(p.arrows[id].tx,550)
        eq(p.arrows[id-1].tx,500)
        local q=B.empty()
        assert(B.finish(q,{op="N",kind="p",name="Arden",class=1,x=100,y=100}))
        assert(not B.finish(q,{op="A",anchor=1,x=100,y=100,tx=100,ty=132}))
        eq(#q.arrows,0)
        assert(B.finish(q,{op="A",anchor=1,x=100,y=100,tx=100,ty=200}))
        local px,py=B.arrowSpan(q,q.arrows[1])
        eq(B.hitToken(q,px,py),nil)
        eq(select(2,B.hitArrow(q,px,py)),"start")
        for _,direction in ipairs({{80,60},{44,90},{-44,90},{-80,60}}) do
            local startX,startY=B.arrowSpan(q,{anchor=1,tx=100+direction[1],ty=100+direction[2]})
            eq(B.hitToken(q,startX,startY),nil)
        end
        assert(not B.finish(q,{op="A",id=1,anchor=1,x=100,y=100,tx=100,ty=132}))
        eq(q.arrows[1].ty,200)
    end)

    test("a corrected label and a phase switch share one compact patch",function()
        local B,W=modules()
        local plan=B.new(false)
        plan.boss=13
        for _,page in ipairs(plan.pages) do
            for i=1,40 do
                assert(B.finish(page,{op="N",kind="h",x=i*16+19,y=100}))
            end
            assert(B.finish(page,{op="N",kind="l",text="Stack @1. → 東",x=400,y=210}))
        end
        local before=assert(W.encode(plan))
        plan.active=4
        plan.pages[4].tokens[41].text="Group 4! ;^,@~"
        local after=assert(W.encode(plan))
        local patch=W.patch(before,after)
        assert(#patch<100 and not patch:find("[!%^]"))
        eq(W.apply(before,patch),after)
        local decoded=assert(W.decode(after))
        eq(decoded.active,4)
        eq(decoded.pages[4].tokens[41].text,"Group 4! ;^,@~")
        eq(B.roleID(decoded.pages[4],40),"H40")
    end)
end
