return function(World,test,eq)
    local c=World.new(1,"SOLO"):add(1)
    local B,W,M=c.EC.Board,c.EC.Wire,c.EC.Merge

    local function decode(plan)
        return assert(W.decodeLive(assert(W.encode(B.copy(plan)))))
    end
    local function same(a,b)
        if type(a)~="table" then eq(a,b) return end
        assert(type(b)=="table" and a~=b)
        for k,v in pairs(a) do same(v,b[k]) end
        for k in pairs(b) do assert(a[k]~=nil) end
    end
    local function rebase(base,p,current,reject)
        local a,b,d=decode(base),decode(p),decode(current)
        local ac,bc,dc=B.copy(a),B.copy(b),B.copy(d)
        local result,why=M.rebase(a,b,d)
        same(a,ac)
        same(b,bc)
        same(d,dc)
        if reject then
            eq(result,nil)
            eq(why,"conflict")
            return
        end
        assert(result,why)
        same(result,decode(result))
        local seen={}
        local function visit(t,output)
            if output then assert(not seen[t],"merged plan retained an input table")
            else seen[t]=true end
            for _,v in pairs(t) do if type(v)=="table" then visit(v,output) end end
        end
        visit(a)
        visit(b)
        visit(d)
        visit(result,true)
        return result
    end
    local function branches(base)
        return base,B.copy(base),B.copy(base)
    end
    local function named(n)
        local plan={boss=3,small=false,active=1,pages={},phaseNames={},phaseIds={}}
        for i=1,n do
            plan.phaseNames[i]="Stage "..i
            plan.phaseIds[i]=100300+i
            local page=B.empty(1,3,i)
            page.tokens[1]={kind="b",enemy=i%3+1,x=60*i,y=180}
            plan.pages[i]=page
        end
        for i=n+1,B.PHASES do plan.pages[i]=B.empty(1,3,i) end
        return plan
    end

    test("merge independent moves, captions, text and arrow handles without mutating inputs",function()
        local initial=B.new(true)
        initial.pages[1].tokens[7]={kind="l",text="Mid",x=400,y=330}
        initial.pages[1].tokens[1].alias="Old"
        local a,b,d=branches(initial)
        b.pages[1].tokens[1].alias=nil
        b.pages[1].tokens[2].x=250
        b.pages[1].tokens[7].text="North"
        b.pages[1].arrows[1].ty=110
        d.pages[1].tokens[1].x=410
        d.pages[1].tokens[2].alias="Main tank"
        d.pages[1].tokens[5].y=200
        d.pages[1].tokens[7].x=290
        d.pages[1].arrows[2].tx=601
        local result=rebase(a,b,d)
        local page=result.pages[1]
        eq(page.tokens[1].alias,nil)
        eq(page.tokens[1].x,410)
        eq(page.tokens[2].x,250)
        eq(page.tokens[2].alias,"Main tank")
        eq(page.tokens[7].x,290)
        eq(page.tokens[7].text,"North")
        eq(page.arrows[2].tx,601)
        eq(page.arrows[1].ty,110)
        local x,y=B.origin(page,page.arrows[1])
        eq(x,204)
        eq(y,200)
        eq(W.encode(result),W.encode(rebase(a,b,d)))
    end)

    test("two role placements keep attachments and reserve noncolliding numbers",function()
        local a,b,d=branches(B.new(false))
        for _,branch in ipairs({b,d}) do
            local page=branch.pages[1]
            local x=branch==b and 100 or 200
            page.tokens[1]={kind="t",num=1,x=x,y=100,alias=branch==b and "Adds" or "Main"}
            page.tokens[2]={kind=branch==b and "H" or "A",x=x,y=80,anchor=1}
            page.arrows[1]={anchor=1,x=150,y=100,tx=300,ty=180}
            page.arrows[2]={anchor=2,x=x,y=80,tx=340,ty=140}
        end
        b.pages[1].tokens[3]={kind="t",num=2,x=159,y=244}
        local page=rebase(a,b,d).pages[1]
        eq(#page.tokens,5)
        eq(page.tokens[1].num,1)
        eq(page.tokens[1].alias,"Main")
        eq(page.tokens[2].anchor,1)
        eq(page.tokens[3].num,3)
        eq(page.tokens[3].alias,"Adds")
        eq(page.tokens[4].anchor,3)
        eq(page.tokens[5].num,2)
        eq(#page.arrows,4)
        for i=1,4 do eq(page.arrows[i].anchor,i) end
    end)

    test("same placements coalesce while unrelated labels and arrows survive",function()
        local a,b,d=branches(B.new(false))
        for _,branch in ipairs({b,d}) do
            local page=branch.pages[1]
            page.tokens={{kind="p",name="Lina",class=5,x=160,y=190},
                {kind="H",anchor=1,x=178,y=172}}
            page.arrows[1]={anchor=2,x=178,y=172,tx=450,ty=190}
        end
        b.pages[1].tokens[3]={kind="l",text="Soak",x=450,y=190}
        d.pages[1].arrows[2]={anchor=0,x=450,y=190,tx=580,ty=280}
        local page=rebase(a,b,d).pages[1]
        eq(#page.tokens,3)
        eq(page.tokens[3].text,"Soak")
        eq(#page.arrows,2)
        eq(page.arrows[2].anchor,0)
    end)

    test("pending edits follow an acknowledged healer past intervening placements",function()
        local sent=named(1)
        sent.pages[1].tokens[2]={kind="h",num=1,x=150,y=190}
        sent.pages[1].arrows[1]={anchor=2,x=150,y=190,tx=200,ty=240}
        for _,kind in ipairs({"t","h"}) do
            local a,b,d=branches(sent)
            local pending,live=b.pages[1],d.pages[1]
            pending.tokens[2].alias="West"
            pending.tokens[2].x=130
            pending.tokens[3]={kind="H",anchor=2,x=148,y=172}
            pending.arrows[1].ty=310
            pending.arrows[2]={anchor=2,x=130,y=190,tx=305,ty=335}
            table.insert(live.tokens,2,{kind=kind,num=1,x=280,y=290})
            if kind=="h" then live.tokens[3].num=2 end
            live.arrows[1].anchor=3
            table.insert(live.arrows,1,{anchor=2,x=280,y=290,tx=351,ty=147})
            local page=rebase(a,b,d).pages[1]
            eq(page.tokens[2].kind,kind)
            eq(page.tokens[2].alias,nil)
            eq(page.tokens[2].x,280)
            eq(page.tokens[3].x,130)
            eq(page.tokens[3].num,kind=="h" and 2 or 1)
            eq(page.tokens[3].alias,"West")
            eq(page.tokens[4].anchor,3)
            eq(page.arrows[1].anchor,2)
            eq(page.arrows[2].anchor,3)
            eq(page.arrows[2].ty,310)
            eq(page.arrows[3].anchor,3)
        end
    end)

    test("identical new marks and arrows coalesce after host reindexing",function()
        local a,b,d=branches(B.new(true))
        assert(B.erase(d.pages[1],360,138))
        for _,branch in ipairs({b,d}) do
            local page=branch.pages[1]
            local mark=#page.tokens+1
            page.tokens[mark]={kind="H",anchor=branch==b and 2 or 1,x=378,y=37}
            page.arrows[3]={anchor=mark,x=378,y=37,tx=450,ty=190}
        end
        local page=rebase(a,b,d).pages[1]
        eq(#page.tokens,6)
        eq(page.tokens[6].kind,"H")
        eq(page.tokens[6].anchor,1)
        eq(#page.arrows,3)
        eq(page.arrows[3].anchor,6)
    end)

    test("erase compaction cannot redirect another editor's move or its attached arrows",function()
        for remove=1,6 do
            for move=1,6 do
                if remove~=move then
                    local a,b,d=branches(B.new(true))
                    local t=d.pages[1].tokens[remove]
                    assert(B.erase(d.pages[1],t.x,t.y))
                    b.pages[1].tokens[move].x=311
                    for _,result in ipairs({rebase(a,b,d),rebase(a,d,b)}) do
                        local page=result.pages[1]
                        local i=move-(remove<move and 1 or 0)
                        eq(#page.tokens,5)
                        eq(page.tokens[i].kind,a.pages[1].tokens[move].kind)
                        eq(page.tokens[i].x,311)
                        for _,arrow in ipairs(page.arrows) do
                            eq(page.tokens[arrow.anchor].kind,arrow.tx==108 and "1" or "2")
                        end
                    end
                end
            end
        end
    end)

    test("marks detach on host deletion and new anchors follow surviving reindexed icons",function()
        local initial=B.new(true)
        initial.pages[1].tokens[7]={kind="A",anchor=1,x=360,y=107}
        local a,b,d=branches(initial)
        assert(B.erase(d.pages[1],360,138))
        b.pages[1].tokens[8]={kind="H",anchor=2,x=378,y=37}
        b.pages[1].arrows[3]={anchor=8,x=378,y=37,tx=560,ty=280}
        local page=rebase(a,b,d).pages[1]
        eq(page.tokens[6].kind,"A")
        eq(page.tokens[6].anchor,nil)
        eq(page.tokens[7].anchor,1)
        eq(page.arrows[3].anchor,7)
        b.pages[1].tokens[8].anchor=1
        b.pages[1].tokens[7].anchor=nil
        rebase(a,b,d,true)
        b=B.copy(a)
        b.pages[1].arrows[3]={anchor=1,x=360,y=138,tx=560,ty=280}
        rebase(a,b,d,true)
    end)

    test("competing drags, captions, arrow edits and erase versus move are conflicts",function()
        local a,b,d=branches(B.new(true))
        b.pages[1].tokens[1].x=450
        d.pages[1].tokens[1].y=170
        rebase(a,b,d,true)
        d=B.copy(a)
        assert(B.erase(d.pages[1],360,138))
        rebase(a,b,d,true)
        b,d=B.copy(a),B.copy(a)
        b.pages[1].tokens[1].alias="Left"
        d.pages[1].tokens[1].alias="Right"
        rebase(a,b,d,true)
        b,d=B.copy(a),B.copy(a)
        b.pages[1].arrows[1].tx=400
        d.pages[1].arrows[1].ty=200
        rebase(a,b,d,true)
        eq(W.encode(rebase(a,b,b)),W.encode(b))
    end)

    test("ambiguous same-kind replacements and competing raid marks fail closed",function()
        local initial=B.new(false)
        initial.pages[1].tokens={{kind="a",x=110,y=100},{kind="a",x=210,y=100}}
        local a,b,d=branches(initial)
        b.pages[1].tokens[1].alias="Loose"
        assert(B.erase(d.pages[1],110,100))
        d.pages[1].tokens[2]={kind="a",x=305,y=100}
        rebase(a,b,d,true)
        b,d=B.copy(a),B.copy(a)
        b.pages[1].tokens[3]={kind="H",anchor=1,x=130,y=80}
        d.pages[1].tokens[3]={kind="H",anchor=2,x=230,y=80}
        rebase(a,b,d,true)
        d.pages[1].tokens[3]={kind="A",anchor=1,x=130,y=80}
        rebase(a,b,d,true)
        b.pages[1].tokens[3]={kind="p",name="Lina",class=5,x=190,y=150}
        d.pages[1].tokens[3]={kind="p",name="Lina",class=5,x=270,y=150}
        rebase(a,b,d,true)
    end)

    test("stable phase IDs keep independent edits through renames, navigation and deletion",function()
        local a,b,d=branches(named(5))
        b.phaseNames[4]="Split"
        b.pages[4].tokens[1].alias="North"
        b.active=4
        d.phaseNames[3]="Stack"
        d.pages[4].tokens[1].x=177
        d.active=5
        local result=rebase(a,b,d)
        eq(result.active,5)
        eq(result.phaseNames[3],"Stack")
        eq(result.phaseNames[4],"Split")
        eq(result.pages[4].tokens[1].x,177)
        eq(result.pages[4].tokens[1].alias,"North")
        table.remove(d.phaseIds,2)
        table.remove(d.phaseNames,2)
        table.remove(d.pages,2)
        d.active=4
        result=rebase(a,b,d)
        eq(result.active,4)
        eq(#result.pages,4)
        eq(result.phaseIds[3],a.phaseIds[4])
        eq(result.pages[3].phase,3)
        eq(result.pages[3].tokens[1].alias,"North")
        eq(result.phaseNames[3],"Split")
        b.pages[2].tokens[1].x=325
        rebase(a,b,d,true)
        rebase(a,d,b,true)
    end)

    test("higher phase slots, padding, phase rename conflicts and map boundaries",function()
        local a,b,d=branches(named(7))
        b=named(8)
        b.active=8
        d.pages[7].tokens[1].y=145
        local result=rebase(a,b,d)
        eq(result.active,8)
        eq(result.pages[7].tokens[1].y,145)
        eq(result.pages[8].phase,8)
        b=named(7)
        b.phaseNames[1]="Left"
        d.phaseNames[1]="Right"
        rebase(a,b,d,true)
        a,b,d=branches(named(2))
        b=named(1)
        d.phaseNames[1]="Solo"
        result=rebase(a,b,d)
        eq(result.phaseNames[1],"Solo")
        eq(#result.pages,4)
        eq(#result.pages[2].tokens,0)
        rebase(a,c.app:starter(4),d,true)
        rebase(c.app:starter(5),c.app:starter(5,true),c.app:starter(5),true)
        rebase(a,a,B.new(false),true)
    end)

    test("merged drafts respect token, arrow and encoded byte limits",function()
        local a,b,d=branches(B.new(false))
        for i=1,30 do
            b.pages[1].tokens[i]={kind="a",x=100+i,y=100}
            d.pages[1].tokens[i]={kind="a",x=200+i,y=100}
        end
        rebase(a,b,d,true)
        b,d=B.copy(a),B.copy(a)
        for i=1,21 do
            b.pages[1].arrows[i]={anchor=0,x=80,y=20+i,tx=500,ty=310}
            d.pages[1].arrows[i]={anchor=0,x=80,y=80+i,tx=500,ty=310}
        end
        rebase(a,b,d,true)
        b,d=B.copy(a),B.copy(a)
        for i=1,50 do
            b.pages[1].tokens[i]={kind="l",text=string.rep("東",30)..i,x=90+i,y=230}
            d.pages[2].tokens[i]={kind="l",text=string.rep("南",30)..i,x=90+i,y=245}
        end
        rebase(a,b,d,true)
    end)
end
