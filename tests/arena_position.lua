return function(World,test,eq)
    local function setup()
        local client=World.new(3,"RAID"):add(1)
        return client.EC.ArenaPosition,client.env
    end
    local function point(north,west)
        return {north=north,west=west,z=75,instance=2981}
    end
    local function near(actual,expected)
        assert(math.abs(actual-expected)<1e-6,actual.." differs from "..expected)
    end

    test("arena reads only ordinary player and group positions from Hyjal",function()
        local A,e=setup()
        local function failed(unit,expected)
            local p,reason=A.read(unit)
            eq(p,nil)
            eq(reason,expected)
        end
        e.UnitPosition=nil
        failed("player","unavailable")
        local calls=0
        e.UnitPosition=function(unit)
            calls=calls+1
            return -5100.25,4200.5,75,2981
        end
        for _,unit in ipairs({"player","raid1","raid40","party4"}) do
            local p=assert(A.read(unit))
            eq(p.north,-5100.25)
            eq(p.west,4200.5)
            eq(p.z,75)
            eq(p.instance,2981)
        end
        for _,unit in ipairs({"raid0","raid41","raid01","party5","target","boss1",false,1}) do
            failed(unit,"unit")
        end
        eq(calls,4)
        e.UnitPosition=function() return -5100,4200,75,2482 end
        failed("raid2","instance")
        e.UnitPosition=function() error("restricted position") end
        failed("player","restricted")
        e.UnitPosition=function() return nil end
        failed("player","unavailable")
        e.UnitPosition=function() return 0,0,0,2981 end
        failed("player","unavailable")
        for _,v in ipairs({false,"42",math.huge,-math.huge,0/0}) do
            e.UnitPosition=function() return v,4200,75,2981 end
            failed("player","unavailable")
        end
        e.UnitPosition=function() return -5100,4200,nil,2981 end
        failed("player","unavailable")
        e.UnitPosition=function() return -5100,4200,75,nil end
        failed("player","unavailable")
    end)

    test("protected arena fields and tables do not become readable through calibration",function()
        local A,e=setup()
        local p=point(-5100,4200)
        local c=assert(A.calibrate(1,p,360,200))
        e.UnitPosition=function() return p.north,p.west,p.z,p.instance end
        for _,value in ipairs({p.north,p.west,p.z,p.instance}) do
            -- A numeric-looking protected field must fail even if its value is plausible.
            e.issecretvalue=function(v) return v==value end
            local result,reason=A.read("player")
            eq(result,nil)
            eq(reason,"restricted")
            eq(A.calibrate(1,p,360,200),nil)
            eq(A.project(c,1,p),nil)
        end
        e.issecretvalue=function() return false end
        e.canaccessvalue=function(v) return v~=4200 end
        eq(A.read("raid1"),nil)
        e.canaccessvalue=nil
        local blocked=setmetatable({}, {__index=function() error("read protected table") end})
        e.issecrettable=function(t) return t==blocked end
        eq(A.project(blocked,1,p),nil)
        eq(A.project(c,1,blocked),nil)
        eq(A.calibrate(1,blocked,360,200),nil)
        e.issecrettable=nil
        e.canaccesstable=function(t) return t~=blocked end
        eq(A.project(blocked,1,p),nil)
    end)

    test("all 13 arenas project surveyed landmarks with north up and east right",function()
        local A=setup()
        -- Visible height in yards and full-texture origin on the 720 x 400 board.
        local heights={67.5,92,100,82.5,90.75,116,90,104,100,85.8,69.75,76.8,112}
        local centers={
            [4]={409.090909,228.956229},[5]={436.363636,228.956229},
            [10]={354.545455,196.632997},[11]={360,210.752688},[12]={317.8125,202.777778},
        }
        local p=point(-5100,4200)
        for boss,height in ipairs(heights) do
            local center=centers[boss] or {360,200}
            local c=assert(A.calibrate(boss,p,center[1],center[2]))
            near(c.north,p.north)
            near(c.west,p.west)
            eq(c.instance,2981)
            eq(c.boss,boss)
            eq(c.z,p.z)
            local q=point(p.north+height/4,p.west-height*4/9)
            local x,y=A.project(c,boss,q)
            near(x,center[1]+180)
            near(y,center[2]-100)
            for _,xy in ipairs({{0,0},{720,400},{121.25,283.125}}) do
                local anchor=assert(A.calibrate(boss,p,xy[1],xy[2]))
                local u,v=A.project(anchor,boss,p)
                near(u,xy[1])
                near(v,xy[2])
            end
        end
    end)

    test("invalid or stale calibration and off-map units never produce map dots",function()
        local A=setup()
        local p=point(-5100,4200)
        local c=assert(A.calibrate(1,p,360,200))
        eq(A.project(nil,1,p),nil)
        eq(A.project(c,1,nil),nil)
        eq(A.project(c,2,p),nil)
        for _,boss in ipairs({false,0,14,1.5,"1",0/0}) do
            eq(A.calibrate(boss,p,360,200),nil)
            eq(A.project(c,boss,p),nil)
        end
        for _,xy in ipairs({{-1,0},{0,-1},{721,200},{300,401},{0/0,1},{1,math.huge}}) do
            eq(A.calibrate(1,p,xy[1],xy[2]),nil)
        end
        for _,q in ipairs({point(-5100,4260.01),point(-5100,4139.99),
                          point(-5133.76,4200),point(-5066.24,4200)}) do
            eq(A.project(c,1,q),nil)
        end
        for name,value in pairs({north=math.huge,west=0/0,z="75",instance=530}) do
            local q=point(-5100,4200)
            q[name]=value
            eq(A.calibrate(1,q,360,200),nil)
            eq(A.project(c,1,q),nil)
            local old=c[name]
            c[name]=value
            eq(A.project(c,1,p),nil)
            c[name]=old
        end
        c.revision=c.revision+1
        eq(A.project(c,1,p),nil)
    end)
end
