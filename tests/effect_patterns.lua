return function(World,test,eq)
    local function row(win,title)
        local side=win.briefing
        side:refresh(side.index,side.small,"moves")
        for i=1,side.pageCount do
            side:showPage(i)
            for _,r in ipairs(side.abilityRows) do
                if r:IsVisible() and r.title==title then
                    r:invoke("OnEnter")
                    return assert(win.abilityLayer),r
                end
            end
        end
        error(title)
    end
    local function maskBounds(l)
        for i,t in ipairs(l.details) do
            eq(t:IsVisible(),i<=l.details.n)
            if i<=l.details.n then
                local _,_,_,x,y=unpack(t.anchors[1])
                assert(x>=-.001 and -y>=-.001 and t:GetWidth()>0 and t:GetHeight()>0)
                assert(x+t:GetWidth()<=720.001 and -y+t:GetHeight()<=400.001)
                for _,n in ipairs(t.uv) do assert(n>=-.001 and n<=1.001) end
            end
        end
    end
    local function setUp()
        local c=World.new(1,"SOLO"):add(1)
        return c,c:cmd("map")
    end
    test("Spore-Scarred scatters six illustrative patches, then respects each placed copy and only that copy on hover",function()
        local c,u=setUp()
        u:navigate("map",2)
        local canvas=u.canvas
        local p=canvas.page
        local B,A=c.EC.Board,c.EC.AbilityHover
        local index=assert(B.spellID(2,"Spore-Scarred"))
        local l,r=row(u,"Spore-Scarred")
        eq(l.pattern,"patches")
        eq(l.effect.radius,nil)
        eq(l.fills.n,0)
        eq(l.details.n,6)
        eq(#l.zones,6)
        assert(l.impact:GetText():find("20%%"))
        assert(l.title:GetText():match("Range unverified") and l.title:GetText():match("Example patches"))
        for i,z in ipairs(l.zones) do
            eq(l.details[i].asset,"RangePool")
            eq(z.rx,nil)
            for j=1,i-1 do
                local a=l.zones[j]
                assert(B.distance2(z.x,z.y,a.x,a.y)>60^2)
            end
        end
        maskBounds(l)
        for _,pos in ipairs({{19,19},{420,211},{701,366}}) do
            assert(B.finish(p,{op="N",kind="s",spell=index,x=pos[1],y=pos[2]}))
        end
        canvas:draw(p)
        local base=canvas.spellLayer
        eq(base.count,3)
        eq(l.placed,3)
        eq(#l.zones,3)
        eq(l.zones[1].x,19)
        eq(l.zones[3].x,701)
        maskBounds(l)
        maskBounds(base)
        r:invoke("OnLeave")
        assert(not l.caption:IsVisible() and base:IsVisible())
        A.marker(u,3)
        eq(l.name,"Spore-Scarred")
        eq(#l.zones,1)
        eq(l.zones[1].x,420)
        canvas:draw(p,{op="M",id=3,x=265,y=91})
        eq(l.zones[1].x,265)
        eq(l.zones[1].y,91)
        eq(p.tokens[3].x,420)
        A.clear(u)
        u:navigate("map",1)
        assert(not base:IsVisible() and not l.caption:IsVisible())
    end)

    test("all one hundred abilities have an impact, action and map diagram, and every placed spell can be inspected near either edge",function()
        local c,u=setUp()
        local A,B=c.EC.AbilityHover,c.EC.Board
        local patterns,count={},0
        for boss=1,13 do
            u:navigate("map",boss)
            local p=u.canvas.page
            for title,d in pairs(c.EC.AbilityData[boss]) do
                local index=assert(B.spellID(boss,title))
                count=count+1
                patterns[d.pattern]=true
                local prev=#p.tokens
                p.tokens[prev+1]={kind="s",spell=index,x=19,y=19}
                p.tokens[prev+2]={kind="s",spell=index,x=701,y=366}
                u.canvas:draw(p)
                local l=row(u,title)
                eq(l.pattern,d.pattern)
                eq(l.impact:GetText(),d.impact)
                assert(l.impact:GetUnboundedStringWidth()<=l.impact:GetWidth())
                assert(l.impact:GetStringHeight()<=l.impact:GetHeight()+.01)
                assert(l.cue:GetStringHeight()<=l.cue:GetHeight()+.01)
                eq(l.placed,2)
                eq(#l.zones,2)
                maskBounds(l)
                if u.canvas.spellLayer and u.canvas.spellLayer:IsShown() then maskBounds(u.canvas.spellLayer) end
                for i=prev+1,prev+2 do
                    A.marker(u,i)
                    eq(#l.zones,1)
                    eq(l.zones[1].x,p.tokens[i].x)
                    eq(l.zones[1].y,p.tokens[i].y)
                    maskBounds(l)
                    A.clear(u)
                end
                p.tokens[prev+1],p.tokens[prev+2]=nil,nil
            end
        end
        eq(count,100)
        for _,name in ipairs({"patches","spread","chain","adds","kite","pull","push","dodge","travel",
            "return","frontal","swap","dispel","interrupt","pulse","link","stack","focus","channel","trail","split"}) do
            assert(patterns[name],name)
        end
    end)

    test("different mechanics use discontinuous paths, single-target pushes, raid knockback, and the correct ground counts",function()
        local c,u=setUp()
        local l=row(u,"Heaven’s Wrath")
        eq(#l.zones,3)
        eq(l.fills.n,3)
        l=row(u,"Force of Nature")
        eq(#l.zones,7)
        eq(l.details.n,7)
        u:navigate("map",2)
        l=row(u,"Putrefaction")
        eq(#l.zones,4)
        eq(l.fills.n,4)
        assert(l.lines.n>4*30)
        u:navigate("map",4)
        l=row(u,"Ricochet")
        eq(#l.zones,4)
        assert(l.lines.n>=4*30+30)
        u:navigate("map",5)
        l=row(u,"Mournful Blow")
        eq(l.pattern,"push")
        eq(#l.zones,1)
        local one=l.lines.n
        u:navigate("map",8)
        l=row(u,"Lunar Cascade")
        eq(l.pattern,"push")
        assert(l.lines.n>one*2)
        l=row(u,"Umbral Mark")
        eq(l.pattern,"pull")
        assert(l.fills.n==1 and l.lines.n>30)
    end)

    test("a crowded page reuses bounded persistent effect masks and follows moving groups without ghost areas",function()
        local c,u=setUp()
        u:navigate("map",2)
        local B=c.EC.Board
        local p=u.canvas.page
        local ids={}
        for i=2,B.MAX_TOKENS do
            local title=i%2==0 and "Putrefaction" or "Spore-Scarred"
            p.tokens[i]={kind="s",spell=B.spellID(2,title),x=45+i%9*50,y=45+math.floor(i/9)*40}
            ids[i]=true
        end
        u.canvas:draw(p)
        local l=assert(u.canvas.spellLayer)
        eq(l.count,B.MAX_TOKENS-1)
        local allocated=#l.details
        eq(allocated,B.MAX_TOKENS-1)
        local x=l.details[1].anchors[1][4]
        for n=1,35 do
            u.canvas:draw(p,B.groupPreview(p,ids,{},n,0))
            assert(math.abs(l.details[1].anchors[1][4]-x-n)<.01)
            eq(#l.details,allocated)
        end
        for i=#p.tokens,3,-1 do p.tokens[i]=nil end
        u.canvas:draw(p)
        eq(l.details.n,1)
        maskBounds(l)
        p.tokens[2]=nil
        u.canvas:draw(p)
        assert(not l:IsShown())
    end)
end
