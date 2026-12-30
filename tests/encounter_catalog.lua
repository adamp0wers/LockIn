return function(World,test,eq)
    local function catalog()
        local ec=World.new(1,"SOLO"):add(1).EC
        return ec.Catalog,ec
    end
    local function expect(c,q,...)
        local result,wanted=c.search(q),{...}
        eq(#result,#wanted,tostring(q))
        for i,index in ipairs(wanted) do
            eq(result[i],c.raids[1].items[index],tostring(q).." result "..i)
        end
    end
    local function includes(c,item,q)
        local count=0
        for _,found in ipairs(c.search(q)) do
            if found==item then count=count+1 end
        end
        eq(count,1,item.name.." / "..q)
    end

    test("encounter catalog keeps all Hyjal art, data and navigation in map order",function()
        local c,ec=catalog()
        eq(#c.raids,1)
        local raid=c.raids[1]
        eq(raid.id,"hyjal")
        eq(raid.name,"Hyjal Summit")
        eq(#raid.items,13)
        local window={navigate=function(self,mode,index)
            eq(mode,"map")
            self.last=index
        end}
        local all,scoped,blank=c.search(),c.search("","hyjal"),c.search(" \t  ")
        eq(#all,#ec.Hyjal.encounters)
        eq(#scoped,#all)
        eq(#blank,#all)
        for i,item in ipairs(raid.items) do
            local boss=ec.Hyjal.encounters[i]
            eq(all[i],item)
            eq(scoped[i],item)
            eq(blank[i],item)
            eq(item.raid,raid)
            eq(item.index,i)
            eq(item.name,boss.n)
            eq(item.wing,ec.Hyjal.wings[boss.w+1])
            eq(item.location,boss.loc)
            eq(item.display,ec.Portraits.face(i))
            eq(item.arena,string.format("Arenas/%02d",i))
            eq(item.theme,ec.Themes[i])
            eq(item.data,boss)
            eq(item.names,ec.Portraits.data[i].names)
            raid.open(window,item.index)
            eq(window.last,i)
        end
        all[1]=nil
        eq(c.search()[1],raid.items[1])
    end)

    test("each encounter, creature, shapeshift, location and indexed spell is discoverable once",function()
        local c,ec=catalog()
        for i,item in ipairs(c.raids[1].items) do
            eq(c.search(item.name)[1],item)
            expect(c,tostring(i),i)
            expect(c,string.format("#%02d",i),i)
            includes(c,item,item.wing)
            includes(c,item,item.location)
            local actors=ec.Portraits.data[i]
            for _,name in ipairs(actors.names or {}) do includes(c,item,name) end
            for _,form in ipairs(actors.formNames or {}) do includes(c,item,form) end
            for spell in pairs(ec.Hyjal.spellIndex[item.data.slug]) do includes(c,item,spell) end
        end
    end)

    test("search tolerates partial words, punctuation and mixed case across multiple fields",function()
        local c=catalog()
        expect(c,"  HYjAl  #02  mUSh RoTT ",2)
        expect(c,"2",2)
        expect(c,"#02",2)
        expect(c,"02 sporescar",2)
        expect(c,"time/lost batt",3)
        expect(c,"timelost",3)
        expect(c,"bloom   Astra",3)
        expect(c,"stormwraith grace",4)
        expect(c,"foglurker",5)
        expect(c,"Gharalis's island",7)
        for _,q in ipairs({"Ala’ro","Ala'ro","ala ro","Alaro","Ala‘ro"}) do expect(c,q,9) end
        expect(c,"mAve",11)
        expect(c,"MaVe AshLeaF",11)
        expect(c,"thunder-liz",13)
        expect(c,"raven",13)
        expect(c,"heavens wr",1)
        expect(c,"The Rootspire",1)
        expect(c,"verd lab",2,3,4)
        expect(c,"Undergrove",5,6,7)
        expect(c,"southern peaks",8,9,10)
        expect(c,"final asc",11,12,13)
        expect(c,"Hyjal Summit",1,2,3,4,5,6,7,8,9,10,11,12,13)
    end)

    test("encounter and creature names outrank weak hits without matching briefing prose or patterns",function()
        local c=catalog()
        expect(c,"thorns",11,1)
        expect(c,"hyjal wild",13,1)
        expect(c,"star",11,8)
        expect(c,"kathris",7,6)
        expect(c,"dreambound",12,13)
        expect(c,"force of nature",1,11)
        expect(c,"moonfire",9,11)
        for _,q in ipairs({"0","#14","1 2","02 Mave","[","%","%.*$","a[missing","tank",
            "dispel","health thresholds","1250387","dalar","mave thunder"}) do expect(c,q) end
    end)

    test("an isolated catalog scopes duplicate numbers and names across raids",function()
        local live=catalog()
        local c=live.new()
        local first=c.register(live.raids[1])
        local other=c.register({
            id="fixture",name="Fixture Keep",open=function(win,index) win.fixture=index end,
            items={
                {index=1,name="Thorns",aliases={"Orchid"},data={moves={{"Green Mist","Hide."}}}},
                {index=2,name="Ancient of Decay",location="South gate"},
            },
        })
        eq(#c.raids,2)
        eq(#c.search(),15)
        eq(c.search()[14],other.items[1])
        eq(other.items[2].raid,other)
        eq(c.search("orchid")[1],other.items[1])
        eq(c.search("green mist")[1],other.items[1])
        eq(c.search("fixture #2")[1],other.items[2])
        eq(c.search("thorns")[1],other.items[1])
        eq(c.search("thorns","hyjal")[1],first.items[11])
        eq(c.search("ancient","fixture")[1],other.items[2])
        local both=c.search("#02")
        eq(#both,2)
        eq(both[1],first.items[2])
        eq(both[2],other.items[2])
        eq(#c.search("","missing"),0)
        eq(#c.search("hyjal","fixture"),0)
        eq(#c.search("","fixture"),2)
        local win={}
        other.open(win,2)
        eq(win.fixture,2)
        assert(not pcall(c.register,other))
        eq(#c.search(),15)
        eq(#live.raids,1)
        eq(#live.search("fixture"),0)
    end)
end
