return function(World,test,eq)
    local function modules()
        local c=World.new(1,"SOLO"):add(1)
        return c.EC.Board,c.EC.Wire
    end

    local function label(B,W,text)
        local p=B.new(false)
        p.pages[1].tokens[1]={kind="l",text=text,x=304,y=115}
        return assert(W.encode(p)):match("([^;]+)$")
    end

    test("icon captions append ordinary dictionary labels without changing existing marker records",function()
        local B,W=modules()
        local p=B.new(false)
        local t={kind="t",num=1,x=105,y=201}
        p.pages[1].tokens[1]=t
        local base="100;1t1F391.;1.;1.;1.;"
        eq(W.PREFIX,"EncounterCoord5")
        eq(W.encode(p),base)
        t.alias="Tank"
        local entry=label(B,W,"[ECN]11Tank")
        local body=assert(W.encode(p))
        eq(body,base..entry)
        -- A 0.3.1 reader validates the entry as a label but has no marker
        -- that references it. Removing it leaves the original board intact.
        local ordinary=assert(W.decodeLive(body:sub(1,#base)))
        eq(B.roleID(ordinary.pages[1],1),"T1")
        eq(ordinary.pages[1].tokens[1].alias,nil)
        local restored=assert(W.decodeLive(body))
        eq(#restored.pages[1].tokens,1)
        eq(restored.pages[1].tokens[1].alias,"Tank")
        restored.pages[1].tokens[1].alias=nil
        eq(W.encode(restored),base)
    end)

    test("captions preserve portrait slots, numbered roles, roster identity, pins and arrow anchors",function()
        local B,W=modules()
        local p=B.new(false)
        p.boss=9
        local wide=string.rep("🌿",B.MAX_ALIAS)
        local page=p.pages[1]
        page.tokens={
            {kind="b",enemy=3,x=104,y=210,alias="Left"},
            {kind="d",num=7,x=210,y=205,alias="!@^.,;~% #1 → 東"},
            {kind="H",anchor=2,x=228,y=187,alias="Mark"},
            {kind="p",name="Márin Realm",class=8,x=400,y=205,alias=wide},
            {kind="3",x=310,y=150,alias="Soak"},
            {kind="a",x=400,y=285,alias="Second"},
            {kind="h",num=3,x=455,y=320,alias="Cleanse"},
        }
        page.arrows[1]={anchor=2,x=210,y=205,tx=510,ty=105}
        p.pages[2]=B.copy(page)
        p.pages[2].tokens[4].alias="Other phase"
        local body=assert(W.encode(p))
        assert(not body:find("[!@%^|]") and not body:find("[^ -~]"))
        local restored=assert(W.decode(body))
        eq(W.encode(restored),body)
        for i=1,2 do
            local copy=restored.pages[i]
            for id,token in ipairs(p.pages[i].tokens) do
                eq(copy.tokens[id].alias,token.alias)
                eq(copy.tokens[id].kind,token.kind)
            end
            eq(B.enemyID(copy,1),3)
            eq(B.roleID(copy,2),"D7")
            eq(B.roleID(copy,7),"H3")
            eq(copy.tokens[3].anchor,2)
            eq(copy.tokens[4].name,"Márin Realm")
            eq(copy.tokens[4].class,8)
            eq(copy.arrows[1].anchor,2)
        end
    end)

    test("a visible label matching a caption record is independent even when both texts are identical",function()
        local B,W=modules()
        local p=B.new(false)
        local page=p.pages[1]
        page.tokens={{kind="t",x=150,y=120,num=3},{kind="l",x=300,y=180,text="[ECN]11Tank"},
            {kind="l",x=310,y=260,text="[ECN]"}}
        local plain=assert(W.encode(p))
        eq(W.decodeLive(plain).pages[1].tokens[1].alias,nil)
        page.tokens[1].alias="Tank"
        local body=assert(W.encode(p))
        eq(body,plain..","..label(B,W,"[ECN]11Tank"))
        local copy=assert(W.decodeLive(body))
        eq(copy.pages[1].tokens[1].alias,"Tank")
        eq(copy.pages[1].tokens[2].text,"[ECN]11Tank")
        eq(copy.pages[1].tokens[3].text,"[ECN]")
        eq(W.encode(copy),body)
    end)

    test("invalid caption targets, duplicate assignments and unsafe or oversized text are rejected",function()
        local B,W=modules()
        local base="100;1t1F391.;1.;1.;1.;"
        local function reject(body)
            assert(not W.decode(body) and not W.decodeLive(body),body)
        end
        for _,suffix in ipairs({"","1","11","01x","10x","12x","21x","51x","!1x","1!x","11 x",
                "11"..string.rep("x",21)}) do
            reject(base..label(B,W,"[ECN]"..suffix))
        end
        local valid=label(B,W,"[ECN]11Tank")
        reject(base..valid..","..label(B,W,"[ECN]11Other"))
        reject(base..valid..",8Arden")
        reject("100;1l1F3901.;1.;1.;1.;"..label(B,W,"Text")..","..valid)
        -- Packed records containing a texture escape, line break or invalid UTF-8.
        for _,entry in ipairs({"~mQl3jBQNcnNkqmdLrDNQ","~mQl3jBQNck4agw","~mQl3jBQNcm9xpfY"}) do
            reject(base..entry)
        end
        local p=assert(W.decode(base))
        for _,bad in ipairs({""," x","x ","|Ticon|t","a\nb","\255",string.rep("東",21),false,3}) do
            p.pages[1].tokens[1].alias=bad
            assert(not W.encode(p))
        end
        p.pages[1].tokens[1]={kind="l",x=260,y=160,text="Text",alias="Other"}
        assert(not W.encode(p))
    end)

    test("the current and previous readers' dictionary and byte budgets include captions",function()
        local B,W=modules()
        local p=B.new(false)
        for _,page in ipairs(p.pages) do
            for i=1,B.MAX_TOKENS do
                page.tokens[i]={kind="d",num=i,x=100,y=130,alias="x"}
            end
        end
        local full=assert(W.encode(p))
        local _,commas=full:gsub(",","")
        eq(commas+1,B.PHASES*B.MAX_TOKENS)
        eq(W.decodeLive(full).pages[4].tokens[B.MAX_TOKENS].alias,"x")
        assert(not W.decodeLive(full..","..label(B,W,"[ECN]11Too many")))
        p.pages[1].tokens[1]={kind="p",x=200,y=230,name="Arden",class=1,alias="x"}
        assert(not W.encode(p))
        p.pages[1].tokens[1].alias=nil
        assert(W.encode(p))
        for _,page in ipairs(p.pages) do
            for _,t in ipairs(page.tokens) do if t.alias then t.alias=string.rep("🌿",20) end end
        end
        assert(not W.encode(p))
    end)

    test("a caption change and a phase switch fit a patch while movement keeps the same identity",function()
        local B,W=modules()
        local p=B.new(false)
        for _,page in ipairs(p.pages) do
            for i=1,40 do page.tokens[i]={kind="d",num=i,x=40+i*15,y=240,alias="Stack "..i} end
        end
        local before=assert(W.encode(p))
        p.active=4
        p.pages[4].tokens[39].alias="Move !@^; Left"
        local after=assert(W.encode(p))
        local patch=W.patch(before,after)
        assert(#patch<W.CHUNK)
        eq(W.apply(before,patch),after)
        eq(W.apply(after,W.patch(after,before)),before)
        local page=assert(W.decodeLive(after)).pages[4]
        local v=W.readPreview(W.preview({op="M",id=39,x=553,y=270}),page)
        assert(B.finish(page,v))
        eq(page.tokens[39].alias,"Move !@^; Left")
        eq(B.roleID(page,39),"D39")
    end)
end
