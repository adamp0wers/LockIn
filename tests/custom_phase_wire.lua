return function(World,test,eq)
    local function modules()
        local c=World.new(1,"SOLO"):add(1)
        return c.EC.Board,c.EC.Wire
    end

    local function named(B,boss,count)
        local p=B.new(false)
        p.boss,p.active,p.phaseNames=boss,count,{}
        for i=1,math.max(count,B.PHASES) do
            if i<=count then p.phaseNames[i]="Phase "..i end
            p.pages[i]=B.empty(1,boss,i)
        end
        return p
    end

    test("legacy snapshots retain their original headers and four unnamed pages",function()
        local B,W=modules()
        eq(B.PHASES,4)
        eq(W.MAX_PHASES,8)
        eq(W.PREFIX,"EncounterCoord5")
        for _,body in ipairs({"400;1t1F391.;1.;1.;1.;","230;1i1F39.;1j2F39.;1.;1.;",
                "1b1;1n1F39.;1.;1.;1.;","4d0;1b1F39.;1.;1.;1.;"}) do
            local p=assert(W.decode(body))
            eq(p.phaseNames,nil)
            eq(p.phaseIds,nil)
            eq(p.pages[1].custom,nil)
            eq(#p.pages,4)
            eq(W.encode(p),body)
        end
        local old=assert(W.decode("2;1m1F39.;1.;1.;1.;"))
        eq(old.phaseNames,nil)
        eq(B.roleID(old.pages[1],1),"D1")
        eq(W.decode("210;1.;1.;1.;1.;"),nil)
    end)

    test("named phases use their own active range, stable IDs and neutral enemy order",function()
        local B,W=modules()
        for count=1,W.MAX_PHASES do
            local p=named(B,1,count)
            p.phaseNames[1]="Pull !@:^~;, → 東"
            local body=assert(W.encode(p))
            assert(not body:find("[!@%^:|]"))
            local r=assert(W.decodeLive(body))
            eq(r.active,count)
            eq(#r.pages,math.max(4,count))
            eq(#r.phaseNames,count)
            for i,page in ipairs(r.pages) do
                eq(page.boss,1)
                eq(page.phase,i)
                eq(page.custom,true)
                eq(r.phaseNames[i],p.phaseNames[i])
                eq(r.phaseIds[i],i<=count and i or nil)
            end
            eq(W.encode(r),body)
        end
        local p=named(B,9,3)
        p.phaseNames={"South","North","East"}
        p.phaseIds={W.MAX_PHASE_ID,300,2}
        p.pages[1].tokens[1]={kind="b",x=110,y=240}
        p.pages[2].tokens[1]={kind="b",x=220,y=240,enemy=3}
        local r=assert(W.decode(W.encode(p)))
        eq(B.enemyID(r.pages[1],1),1)
        eq(B.enemyID(r.pages[2],1),3)
        eq(r.phaseIds[1],W.MAX_PHASE_ID)
        eq(r.phaseIds[2],300)
        eq(r.phaseIds[3],2)
        eq(r.phaseNames[2],"North")
    end)

    test("phase names and assistant byte fields round trip without transport delimiters",function()
        local B,W=modules()
        for _,raw in ipairs({"","!@^:;,.=~_-","A\0B\255","Mark 東 → #5",string.rep("🌿",20)}) do
            local packed=W.packText(raw)
            assert(not packed:find("[^%w_%-]"))
            eq(W.unpackText(packed,#raw),raw)
            if #raw>0 then eq(W.unpackText(packed,#raw-1),nil) end
        end
        for _,bad in ipairs({"!","0","_","01","0000!","00001"}) do eq(W.unpackText(bad,50),nil) end
        eq(W.unpackText(false,80),nil)
        eq(W.unpackText("",-1),nil)
        eq(W.unpackText("00",nil),nil)
        local p=named(B,13,8)
        p.phaseIds={}
        for i=1,8 do
            p.phaseIds[i]=W.MAX_PHASE_ID-i
            p.phaseNames[i]=string.rep("🌿",19)..i
        end
        local r=assert(W.decodeLive(W.encode(p)))
        eq(r.phaseNames[8],p.phaseNames[8])
        eq(r.phaseIds[8],p.phaseIds[8])
    end)

    test("malformed names, IDs, active phases and hidden extra content fail closed",function()
        local B,W=modules()
        local first=W.packText("North")
        local second=W.packText("South")
        local one="110,1~"..first
        local blank=";1.;1.;1.;1.;"
        for _,header in ipairs({"100,1~"..first,"210,1~"..first,"110,","110,1~","110,1~0",
                "110,0~"..first,"110,01~"..first,"110,2147483648~"..first,"110,1.5~"..first,
                one..",",one..",1~"..second,one..",2~"..W.packText("NORTH"),"11A,1~"..first,
                "110,1~"..W.packText("|Tfoo|t"),"110,1~"..W.packText(" foo"),"110,1~"..W.packText("\255"),
                "110,1~"..W.packText(string.rep("東",21))}) do
            assert(not W.decode(header..blank) and not W.decodeLive(header..blank),header)
        end
        assert(not W.decodeLive(one..";1.;1b1F39.;1.;1.;"))
        assert(not W.decodeLive(one..";1.;1.;1.;1.;1.;"))
        assert(not W.decodeLive("11I"..blank))
        for _,ids in ipairs({{}, {1}, {1,1}, {1,0}, {-1,2}, {1,"2"}, {1,2,3}, {1,1.5}}) do
            local p=named(B,1,2)
            p.phaseIds=ids
            assert(not W.encode(p))
        end
        for _,names in ipairs({{}, {"A","a"}, {"A",""}, {"A","B "}, {"A",[3]="C"},
                {first="Name"}, {"A","B","C","D","E","F","G","H","I"}}) do
            local p=named(B,1,1)
            p.phaseNames=names
            assert(not W.encode(p))
        end
        local p=named(B,1,1)
        p.pages[2].tokens[1]={kind="a",x=110,y=160}
        assert(not W.encode(p))
        assert(not W.encode(named(B,nil,2)))
    end)

    test("extending, renaming and switching a large map use compact reversible deltas",function()
        local B,W=modules()
        local p=named(B,1,4)
        for _,page in ipairs(p.pages) do
            for i=1,40 do page.tokens[i]={kind="d",num=i,x=i*14+20,y=170,alias="Left"} end
        end
        local previous=assert(W.encode(p))
        local function check()
            local body=assert(W.encode(p))
            local delta=W.patch(previous,body)
            assert(#delta+12<=W.CHUNK and not delta:find("[!%^:]"))
            eq(W.apply(previous,delta),body)
            eq(W.apply(body,W.patch(body,previous)),previous)
            eq(W.encode(W.decodeLive(body)),body)
            previous=body
        end
        for i=5,8 do
            p.phaseNames[i]=string.rep("🌿",19)..i
            p.pages[i]=B.empty(1,1,i)
            p.active=i
            check()
        end
        p.active=1
        p.pages[1].tokens[37].x=171
        p.phaseNames[8]="Eight !@~:;^"
        check()
        while #p.phaseNames>4 do
            table.remove(p.phaseNames)
            table.remove(p.pages)
            check()
        end
    end)

    test("eight pages retain the same per-page budgets and the overall transport limit",function()
        local B,W=modules()
        local p=named(B,5,8)
        p.small=true
        for _,page in ipairs(p.pages) do
            for i=1,B.MAX_TOKENS do page.tokens[i]={kind="t",num=i,x=120,y=120,alias="X"} end
            for i=1,B.MAX_ARROWS do page.arrows[i]={anchor=i,x=120,y=120,tx=350,ty=300} end
        end
        local full=assert(W.encode(p))
        assert(#full<=W.LIMIT and math.ceil(#full/W.CHUNK)<=W.MAX_PARTS)
        local r=assert(W.decodeLive(full))
        eq(r.small,true)
        eq(r.active,8)
        eq(r.pages[8].tokens[B.MAX_TOKENS].alias,"X")
        eq(#r.pages[8].arrows,B.MAX_ARROWS)
        local page=p.pages[8]
        page.arrows[B.MAX_ARROWS+1]=page.arrows[1]
        assert(not W.encode(p))
        table.remove(page.arrows)
        page.tokens[B.MAX_TOKENS+1]={kind="a",x=123,y=234}
        assert(not W.encode(p))
        table.remove(page.tokens)
        for _,t in ipairs(page.tokens) do t.alias=string.rep("🌿",20) end
        assert(not W.encode(p))
    end)

    test("default phase metadata fits even when a legacy boss draft is nearly full",function()
        local B,W=modules()
        local p=B.new(false)
        p.boss,p.small=11,true
        for phase,page in ipairs(p.pages) do
            for j=1,41 do
                local id=(phase-1)*41+j
                local name=string.char(65+id%26)..string.rep("a",60)..string.char(65+math.floor(id/26))
                page.tokens[j]={kind="p",name=name,class=1,x=230,y=120}
            end
            for j=42,56 do page.tokens[j]={kind="1",x=450,y=290} end
        end
        local legacy=assert(W.encode(p))
        p.phaseNames={"Phase 1","Phase 2","Phase 3","Phase 4"}
        p.active=4
        local current=assert(W.encode(p))
        eq(#current,#legacy)
        eq(current:sub(4),legacy:sub(4))
        local r=assert(W.decodeLive(current))
        eq(r.active,4)
        eq(r.small,true)
        eq(r.phaseNames[4],"Phase 4")
        eq(r.phaseIds[4],4)
        eq(W.encode(r),current)
        -- Custom names and IDs are never discarded just to make a draft fit.
        r.phaseNames[1]="Renamed"
        assert(not W.encode(r))
        r.phaseNames[1]="Phase 1"
        r.phaseIds[1]=300
        assert(not W.encode(r))
    end)
end
