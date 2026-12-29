-- Load the real TOC in the offline WoW fixture. No world coordinates are
-- supplied. Every preview is driven by marks on this viewer's board.
return function(World,test,eq)
    local function room(boss)
        local c=World.new(1,"SOLO"):add(1)
        local u=c:cmd("map")
        u:navigate("map",boss,false)
        return c,u,u.briefing
    end

    local function find(side,name)
        side:refresh(side.index,side.small,"moves")
        for p=1,side.pageCount do
            side:showPage(p)
            for i,r in ipairs(side.abilityRows) do
                if r:IsVisible() and r.title==name then
                    r:invoke("OnEnter")
                    local l=assert(side.win.abilityLayer)
                    eq(side.win.hoverAbility,r)
                    assert(l:IsVisible() and l.caption:IsVisible())
                    return l,r,side.icons[i]
                end
            end
        end
        error("Ability not found: "..name)
    end

    local function near(x,y)
        assert(math.abs(x-y)<.0001,tostring(x).." differs from "..tostring(y))
    end

    local function bounds(l,B)
        for i,t in ipairs(l.lines) do
            eq(t:IsVisible(),i<=l.lines.n)
            if t:IsVisible() then
                assert(t.x1>=0 and t.x1<=B.W and t.x2>=0 and t.x2<=B.W)
                assert(t.y1>=0 and t.y1<=B.H and t.y2>=0 and t.y2<=B.H)
            end
        end
        for _,group in ipairs({l.fills,l.strips}) do
            for i,t in ipairs(group) do
                eq(t:IsVisible(),i<=group.n)
                if t:IsVisible() then
                    local _,_,_,x,y=unpack(t.anchors[1])
                    assert(x>=-.001 and -y>=-.001 and t:GetWidth()>0 and t:GetHeight()>0)
                    assert(x+t:GetWidth()<=B.W+.001 and -y+t:GetHeight()<=B.H+.001)
                end
            end
        end
        for i=1,l.fills.n do
            local t=l.fills[i]
            for _,n in ipairs(t.uv) do assert(n>=-.001 and n<=1.001) end
            assert(t.uv[1]<t.uv[2] and t.uv[3]<t.uv[4])
        end
    end

    test("all 100 ability rows show local cues, leave no stale shapes and preserve their source links",function()
        local c,u,s=room(1)
        local n,measured,unknown=0,0,0
        local B=c.EC.Board
        for boss=1,13 do
            u:navigate("map",boss,false)
            local before=c.EC.Wire.encode(c.app.plan)
            local seen={}
            s:refresh(boss,false,"moves")
            for p=1,s.pageCount do
                s:showPage(p)
                for i,r in ipairs(s.abilityRows) do
                    if r:IsVisible() then
                        local icon=assert(s.icons[i])
                        eq(icon.abilityRow,r)
                        assert(icon.entry.target)
                        r:invoke("OnEnter")
                        local l,d=u.abilityLayer,r.effect
                        eq(u.hoverAbility,r)
                        eq(l.effect,c.EC.AbilityData[boss][r.title])
                        assert(r.hot:IsVisible() and r.bar:IsVisible() and l:IsVisible() and l.caption:IsVisible())
                        eq(l.alpha,1,"only the fill may fade")
                        assert(l.title:GetText():find(r.title,1,true))
                        eq(l.cue:GetText(),d.cue)
                        assert(l.title:GetUnboundedStringWidth()<=l.title:GetWidth())
                        assert(l.cue:GetStringHeight()<=l.cue:GetHeight()+.1)
                        assert(not seen[r.title])
                        seen[r.title]=true
                        n=n+1
                        if d.radius or d.width then measured=measured+1
                        elseif d.shape~="raid" then
                            eq(l.strips.n,0)
                            eq(l.fills.n,0)
                            if d.shape~="target" then
                                unknown=unknown+1
                                assert(l.title:GetText():find("Range unverified",1,true))
                            end
                        end
                        bounds(l,B)
                        r:invoke("OnLeave")
                        assert(not l:IsVisible() and not l.caption:IsVisible() and not u.hoverAbility)
                        icon:invoke("OnEnter")
                        eq(u.hoverAbility,r)
                        icon:invoke("OnLeave")
                        eq(u.hoverAbility,nil)
                    end
                end
            end
            for title in pairs(c.EC.AbilityData[boss]) do assert(seen[title],title) end
            eq(c.EC.Wire.encode(c.app.plan),before)
        end
        eq(n,100)
        eq(measured,48)
        eq(unknown,13)
    end)

    test("Wild Slash faces the planned main tank at 15 yards and follows a live move across the crop",function()
        local c,u,s=room(1)
        local p=u.canvas.page
        local B=c.EC.Board
        p.tokens[2]={kind="t",num=2,x=260,y=135}
        p.tokens[3]={kind="t",num=1,x=475,y=135,alias="Torren"}
        u.canvas:draw(p)
        local l=find(s,"Wild Slash")
        local z=assert(l.zones[1])
        eq(z.x,p.tokens[1].x)
        eq(z.y,p.tokens[1].y)
        eq(z.tx,475)
        eq(z.ty,135)
        assert(l.title:GetText():find("Facing Torren",1,true))
        eq(l.fills.n,0)
        assert(l.strips.n>20)
        local span=c.EC.Hyjal.roomPlans[1].crop[3]/640
        near(z.rx,15*B.W/(160*span))
        near(z.ry,15*B.H/(90*span))
        local minX,maxX,minY,maxY=math.huge,-math.huge,math.huge,-math.huge
        for i=1,l.lines.n-8 do
            local t=l.lines[i]
            minX,maxX=math.min(minX,t.x1),math.max(maxX,t.x1)
            minY,maxY=math.min(minY,t.y1),math.max(maxY,t.y1)
        end
        near(minX,z.x)
        near(maxX,z.x+z.rx)
        near(maxY-minY,z.ry) -- 2 * sin(60 degrees / 2) == 1
        u.canvas:draw(p,{op="M",id=3,x=360,y=23})
        eq(l.zones[1].ty,23)
        eq(p.tokens[3].y,135)
        u.canvas:draw(p,{op="M",id=1,x=690,y=366})
        eq(l.zones[1].x,690)
        eq(l.zones[1].y,366)
        bounds(l,B)
        local lines,strips=#l.lines,#l.strips
        for i=1,5 do u.canvas:draw(p) end
        eq(#l.lines,lines)
        eq(#l.strips,strips)
    end)

    test("a free Star demonstrates spread targets, ignores attached marks and clips a circular hit at the edge",function()
        local c,u,s=room(1)
        local p=u.canvas.page
        p.tokens[2]={kind="d",num=1,x=282,y=119,alias="Rin"}
        p.tokens[3]={kind="A",x=350,y=122,anchor=1}
        local l=find(s,"Heaven’s Wrath")
        eq(l.zones[1].x,282)
        assert(l.title:GetText():find("Example · Rin",1,true))
        p.tokens[3].anchor=nil
        for _,pt in ipairs({{19,19},{701,19},{19,366},{701,366}}) do
            p.tokens[3].x,p.tokens[3].y=pt[1],pt[2]
            u.canvas:draw(p)
            eq(l.zones[1].x,pt[1])
            eq(l.zones[1].y,pt[2])
            eq(l.fills.n,3,"all three marked players need separated blast zones")
            assert(l.title:GetText():find("Example · Star",1,true))
            local t=l.fills[1]
            near(t:GetWidth()/(t.uv[2]-t.uv[1]),2*l.zones[1].rx)
            near(t:GetHeight()/(t.uv[4]-t.uv[3]),2*l.zones[1].ry)
            bounds(l,c.EC.Board)
        end
        p.tokens[3],p.tokens[2]=nil,nil
        u.canvas:draw(p)
        assert(l.title:GetText():find("Example target",1,true))
        eq(#p.tokens,1)
    end)

    test("Boulder Toss keeps its measured width and follows Basaltus and a free Star",function()
        local c,u,s=room(3)
        local p=u.canvas.page
        local x,y=p.tokens[2].x,p.tokens[2].y
        p.tokens[3]={kind="A",x=701,y=y}
        local l=find(s,"Boulder Toss")
        eq(l.zones[1].x,x)
        eq(l.zones[1].y,y)
        eq(l.zones[1].tx,701)
        eq(l.strips.n>0,true)
        local height=0
        for i=1,l.strips.n do height=height+l.strips[i]:GetHeight() end
        near(height*l.dy,10)
        bounds(l,c.EC.Board)
    end)

    test("secondary marks distinguish reduced healing and the final lunar and umbral tank bursts",function()
        local c,u,s=room(2)
        local l=find(s,"Rotting Breath")
        eq(l.effect.inner,10)
        eq(l.effect.angle,120)
        eq(l.effect.radius,15)
        assert(l.lines.n>50)
        u:navigate("map",8,false)
        local p=u.canvas.page
        p.tokens[2]={kind="t",x=370,y=200,num=1}
        for _,spell in ipairs({"Lunar Fire","Umbral Fire"}) do
            l=find(s,spell)
            eq(l.effect.inner,10)
            eq(l.fills.n,1)
            assert(l.title:GetText():find("20 yd pulses · 10 yd burst",1,true))
            local hits={}
            for i=1,l.lines.n-8 do
                local t=l.lines[i]
                local dist=math.sqrt(((t.x1-370)*l.dx)^2+((t.y1-200)*l.dy)^2)
                hits[math.floor(dist+.5)]=true
            end
            assert(hits[10] and hits[20])
        end
    end)

    test("Minderel highlights both Huntresses and friendly Ala'ro without inventing a missing boss position",function()
        local c,u,s=room(9)
        local l=find(s,"Lunar Rage")
        eq(#l.zones,2)
        eq(l.fills.n,2)
        local caption=l.caption
        local x,y=caption.anchors[1][4],-caption.anchors[1][5]
        local a,b,w,h=c.EC.Board.aliasRect(u.canvas.page,3,nil,360,318)
        assert(x+caption:GetWidth()<a or x>a+w or y+caption:GetHeight()<b or y>b+h,
            "the planning cue obscured the friendly bear")
        for i=1,2 do
            eq(l.zones[i].x,u.canvas.page.tokens[i].x)
            near(l.zones[i].rx*l.dx,12)
        end
        l=find(s,"Crystallize")
        eq(#l.zones,1)
        eq(l.zones[1].y,u.canvas.page.tokens[3].y)
        assert(l.title:GetText():find("Ala'ro",1,true))
        l=find(s,"Moonfire")
        eq(#l.zones,0)
        eq(l.fills.n,0)
        assert(l.title:GetText():find("Place Elder Minderel",1,true))
        local p=u.canvas.page
        p.tokens[4]={kind="b",enemy=1,x=48,y=330}
        u.canvas:draw(p)
        eq(l.zones[1].x,48)
        eq(l.zones[1].y,330)
        bounds(l,c.EC.Board)
    end)

    test("hover clears on tab, page, boss, spell URL, collapse and close",function()
        local c,u,s=room(9)
        local l,r,icon=find(s,"Lunar Rage")
        local function clear()
            assert(not u.hoverAbility and not l:IsVisible() and not l.caption:IsVisible())
        end
        s:showPage(s.page+1)
        clear()
        find(s,"Lunar Rage")
        s:refresh(9,false,"calls")
        clear()
        find(s,"Moonfire")
        u:navigate("map",1,false)
        clear()
        l,r,icon=find(s,"Wild Slash")
        icon:click()
        clear()
        assert(u.activeInput and u.activeInput:GetText():find("spell=1250494",1,true))
        u.activeInput:invoke("OnEscapePressed")
        find(s,"Wild Slash")
        s.collapse:click()
        clear()
        u.showBriefing:click()
        find(s,"Wild Slash")
        u.frame:Hide()
        clear()
    end)

    test("a follower can inspect a cone as the boss moves without changing the live plan or transmitting a hover",function()
        local w=World.new(2,"RAID")
        local l,g=w:add(1),w:add(2)
        local u=l:cmd("map")
        u.action:click()
        w:advance(2.5)
        local v=g.app.window
        local n=#w.messages
        local rev=l.app.net.out.rev
        local body=g:body()
        local layer=find(v.briefing,"Wild Slash")
        assert(not u.hoverAbility and not g.app:editable())
        eq(#w.messages,n)
        eq(g:body(),body)
        eq(l.app.net.out.rev,rev)
        l.app:edit(function(_,p) p.tokens[1].x=215 end)
        w:advance(1.5)
        eq(layer.zones[1].x,215)
        assert(layer:IsVisible() and not u.hoverAbility)
        eq(g:body(),l.EC.Wire.encode(l.app.plan))
    end)
end
