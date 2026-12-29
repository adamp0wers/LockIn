return function(World,test,eq)
    test("Tank, Healer and DPS are the only roles accepted for placement",function()
        local c=World.new(1,"SOLO"):add(1)
        local B,W=c.EC.Board,c.EC.Wire
        local page=B.empty()
        local names={t="Tank",h="Healer",d="DPS"}
        for kind in pairs(B.kinds) do eq(B.isRole(kind),names[kind]~=nil) end
        for i,kind in ipairs({"t","h","d","d"}) do
            eq(B.kinds[kind][1],names[kind])
            local v={op="N",kind=kind,x=i*100,y=185}
            local preview=assert(W.readPreview(W.preview(v),page))
            local badge=({"T1","H1","D1","D2"})[i]
            eq(B.roleID(page,i,preview),badge)
            assert(B.finish(page,preview))
            eq(B.roleID(page,i),badge)
        end
        assert(B.erase(page,300,185))
        eq(B.roleID(page,3),"D2")
        eq(B.nextRole(page,"d"),1)
        for _,kind in ipairs({"m","r"}) do
            local v={op="N",kind=kind,x=105,y=201}
            assert(not B.kinds[kind] and not B.isRole(kind) and not B.nextRole(page,kind))
            assert(not B.validToken(v) and not B.validPreview(page,v) and not B.finish(page,v))
            assert(not W.preview(v) and not W.readPreview("N"..kind.."1F39",page))
            local p=B.new(false)
            p.pages[1].tokens[1]=v
            assert(not W.encode(p))
        end
        eq(B.roleID(B.new(true).pages[1],3),"D1")
    end)

    test("saved role collisions keep all distinct numbers before filling the gaps",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local B,W=c.EC.Board,c.EC.Wire
        local old="100;1m1F392r2F392r3F391m4F394.;1r1F397m2F397.;1.;1.;"
        local expected="100;1d1F392d2F393d3F391d4F394.;1d1F397d2F391.;1.;1.;"
        local db={slot=2,slots={[2]=old},baselines={[2]=old}}
        local app=w:add(1,db).app
        eq(app:storedBody(),expected)
        assert(app:hasBaseline())
        eq(db.baselines[2],expected)
        eq(B.roleID(app.plan.pages[1],2),"D3")
        eq(B.roleID(app.plan.pages[2],1),"D7")
        eq(B.roleID(app.plan.pages[2],2),"D1")
        eq(W.encode(W.decodeLive(expected)),expected)
        eq(w:add(1,db).app:storedBody(),expected)
        local mixed="100;1m1F391r2F391d3F391.;1.;1.;1.;"
        eq(W.encode(W.decode(mixed)),"100;1d1F392d2F393d3F391.;1.;1.;1.;")
    end)

    test("Hyjal drafts and baselines retain portraits, pins, arrows, names and labels through migration",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local app,B,W=c.app,c.EC.Board,c.EC.Wire
        assert(app:selectBoss(9))
        local p=app:starter(9)
        local page=p.pages[1]
        page.tokens[3]={kind="d",num=2,x=169,y=201}
        page.tokens[4]={kind="d",num=3,x=233,y=201}
        page.tokens[5]={kind="d",num=1,x=297,y=201}
        page.tokens[6]={kind="H",anchor=4,x=251,y=183}
        page.tokens[7]={kind="p",name="Márin Realm",class=8,x=475,y=274}
        page.tokens[8]={kind="l",text="Group m1 + r1 → 東",x=380,y=275}
        page.arrows[1]={anchor=4,x=233,y=201,tx=470,ty=130}
        local current=assert(W.encode(p))
        local old=current:gsub("^[^;]+","190",1):gsub("d2F392","m2F392",1)
            :gsub("d3F393","r3F392",1):gsub("d4F391","r4F391",1)
        assert(old~=current and not W.decodeLive(old))
        local key,db=app.planKey,app.db
        db.hyjal[key]=old:gsub(";1%.;1%.;1%.;",";1i5E2W.;1.;1.;",1)
        db.baselines[key]=old
        app=w:add(1,db).app
        eq(app:storedBody(),current)
        assert(app:hasBaseline())
        eq(db.baselines[key],current)
        app:resetPhase()
        assert(app:loadBaseline())
        local before=app:storedBody()
        assert(app:copyToNext())
        assert(not app:hasBaseline())
        local copy=app.plan.pages[2]
        eq(copy.phase,2)
        eq(B.enemyID(copy,1),2)
        eq(B.enemyID(copy,2),3)
        eq(B.roleID(copy,4),"D3")
        eq(copy.tokens[4].x,233)
        eq(copy.tokens[6].anchor,4)
        eq(copy.tokens[7].name,"Márin Realm")
        eq(copy.tokens[8].text,page.tokens[8].text)
        eq(copy.arrows[1].anchor,4)
        local changed=app:storedBody()
        eq(W.apply(before,W.patch(before,changed)),changed)
        app:history(false)
        eq(app:storedBody(),before)
        app:history(true)
        eq(app:storedBody(),changed)
        eq(w:add(1,db).app:storedBody(),changed)
    end)

    test("invalid role numbers, duplicate original IDs and broken references cannot be repaired as DPS",function()
        local c=World.new(1,"SOLO"):add(1)
        local W=c.EC.Wire
        for _,records in ipairs({"m1F39.","r1F390.","r1F39_.","m00001.","m1F391m2F391.",
                "r1F391r2F391.","m1F391r2F391r3F391.","d1F391d2F391.","m1F391H2F393.",
                "r1F391.21F392F39"}) do
            local raw="100;1"..records..";1.;1.;1.;"
            assert(not W.decode(raw) and not W.decodeLive(raw),raw)
        end
        for _,raw in ipairs({"1;1m1F39r2F39.;1.;1.;1.;","100;1m1F391r2F391.;1.;1.;1.;"}) do
            assert(not W.decodeLive(raw))
            assert(W.decodeLive(W.encode(W.decode(raw))))
        end
    end)

    test("a raider sees DPS during a live drag and rejects retired role packets",function()
        local w=World.new(2,"PARTY")
        local host,guest=w:add(1),w:add(2)
        local u=host:cmd("live")
        w:advance(.6)
        local net,B,W=guest.app.net,guest.EC.Board,guest.EC.Wire
        local r=net.remote
        host:down(-30,-20,"LeftButton",u.picks[3])
        host:cursor(146,235)
        w:advance(.45)
        eq(r.preview.kind,"d")
        eq(B.roleID(r.plan.pages[1],2,r.preview),"D1")
        eq(#r.plan.pages[1].tokens,1)
        host:up(146,235)
        w:advance(.65)
        eq(B.roleID(r.plan.pages[1],2),"D1")
        eq(guest:body(),host.app:storedBody())
        local sid,rev,body=r.sid,r.rev,r.body
        local frame=sid..":"..(rev+1)..":"
        local old="110;1m1F391r2F391.;1.;1.;1.;"
        net:receive("V"..sid..":"..rev..":90:Nm1F39",true)
        net:receive("S"..frame.."1:1:"..old,true)
        net:receive("D"..frame..rev..":"..W.patch(body,old),true)
        net:receive("X"..frame..old,true)
        eq(r.body,body)
        eq(r.rev,rev)
        assert(not r.ended and not r.preview)
    end)

    test("a full v1 draft upgrades only type bytes when numbering cannot fit",function()
        local alphabet="0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"
        local function code(n) return alphabet:sub(n+1,n+1) end
        local old,compact,names={"1"},{"1"},{}
        for phase=1,4 do
            local tokens={"1"}
            for _=1,41 do
                local id=#names+1
                names[id]="1"..string.char(65+id%26)..string.rep("mr",30)..string.char(65+math.floor(id/26))
                tokens[#tokens+1]="p5m2r"..code(math.floor(id/64))..code(id%64)
            end
            local prefix=table.concat(tokens)
            old[phase+1]=prefix..string.rep("m5m2rr5m2r",7).."m5m2r."
            compact[phase+1]=prefix..string.rep("d5m2r",15).."."
        end
        old[6]=table.concat(names,",")
        compact[6]=old[6]
        local c=World.new(1,"SOLO"):add(1,{slot=1,slots={table.concat(old,";")}})
        local app,B,W=c.app,c.EC.Board,c.EC.Wire
        local expected=table.concat(compact,";")
        eq(app:storedBody(),expected)
        assert(not W.encode(app.plan))
        eq(B.roleID(W.decodeLive(expected).pages[4],56),"D15")
        app:edit(function(_,p) table.remove(p.tokens,1) end)
        assert(W.encode(app.plan))
        app:history(false)
        eq(app:storedBody(),expected)
    end)

    test("a nearly full numbered draft with escaped roster names stays editable after migration",function()
        local alphabet="0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"
        local function code(n) return alphabet:sub(n+1,n+1) end
        local parts,names={"100"},{}
        for phase=1,4 do
            local records={"1m1F391r2F391m3F392"}
            for _=1,40 do
                local id=#names+1
                names[id]="1~c3~81"..string.char(65+id%26)..string.rep("mr",28)..string.char(65+math.floor(id/26))
                records[#records+1]="p5m2r"..code(math.floor(id/64))..code(id%64)
            end
            parts[phase+1]=table.concat(records).."."
        end
        parts[6]=table.concat(names,",")
        local raw=table.concat(parts,";")
        local c=World.new(1,"SOLO"):add(1,{slot=1,slots={raw}})
        local app,B,W=c.app,c.EC.Board,c.EC.Wire
        local plan=assert(W.decodeLive(app:storedBody()))
        eq(B.roleID(plan.pages[4],2),"D3")
        eq(plan.pages[1].tokens[4].name,"ÁB"..string.rep("mr",28).."A")
        app:edit(function(_,page) assert(B.finish(page,{op="M",id=2,x=290,y=240})) end)
        eq(W.decodeLive(app:storedBody()).pages[1].tokens[2].x,290)
    end)
end
