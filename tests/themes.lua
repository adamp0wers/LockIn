return function(World,test,eq)
    local function luminance(color)
        local function channel(x)
            return x<=.04045 and x/12.92 or ((x+.055)/1.055)^2.4
        end
        return channel(color[1])*.2126+channel(color[2])*.7152+channel(color[3])*.0722
    end
    local function contrast(fg,bg)
        return (luminance(fg)+.05)/(luminance(bg)+.05)
    end
    local function same(actual,expected)
        for i=1,3 do eq(actual[i],expected[i]) end
    end
    test("all 13 portrait palettes are distinct and preserve text contrast on the brightest background",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local lights,bases={},{}
        eq(#c.EC.Themes,#c.EC.Hyjal.encounters)
        for i,p in ipairs(c.EC.Themes) do
            local key,base=table.concat(p.light,","),table.concat(p.base,",")
            assert(not lights[key] and not bases[base])
            lights[key],bases[base]=true,true
            assert(contrast(p.title,p.light)>4.5,"Boss title "..i)
            assert(contrast(p.title,p.base)>12,"Boss title on dark end "..i)
            assert(contrast(p.link,p.side)>4.5,"Inactive tab "..i)
            assert(contrast(p.accent,p.side)>4.5,"Active tab "..i)
            assert(contrast(c.EC.Kit.color("d9dee1"),p.side)>7,"Briefing text "..i)
        end
        eq(#w.messages,0)
    end)
    test("live and private palettes follow the displayed boss with no change to terrain or role assets",function()
        local w=World.new(2,"RAID")
        local l,m=w:add(1),w:add(2)
        local leader=l:cmd("live")
        w:advance(1.5)
        local viewer=m.app.window
        local function colors(c,u,i)
            local p=c.EC.Themes[i]
            eq(u.appliedTheme,p)
            same(u.bossBackground.color,p.base)
            same(u.headerWash.vertex,p.light)
            same(u.briefing.wash.vertex,p.side)
            same(u.briefing.back.color,p.base)
            same(u.briefing.tabs.moves.bar.color,p.accent)
            eq(u.mode,"map")
            eq(u.canvas.terrain.texture,c.EC.Kit.asset(string.format("Arenas/%02d",i)))
        end
        for i=1,13 do
            leader:navigate("map",i)
            w:advance(.7)
            colors(l,leader,i)
            colors(m,viewer,i)
            viewer.briefing.tabs.notes:click()
            viewer.briefing.collapse:click()
            m:cmd("guide")
            eq(viewer.briefing.index,i)
            eq(viewer.briefing.tab,"notes")
            assert(viewer.headerWash:IsVisible() and viewer.briefingFrame:IsVisible())
            viewer.briefing.tabs.moves:click()
            colors(m,viewer,i)
            viewer.briefing.collapse:click()
            viewer.bossPick:click()
            viewer.drop.rows[i%13+1]:click()
            viewer.showBriefing:click()
            colors(m,viewer,i%13+1)
            colors(l,leader,i)
            viewer.back:click()
            colors(m,viewer,i)
            for k,name in ipairs({"Tank","Healer","DPS"}) do
                eq(leader.picks[k].image.texture,"UI-LFG-RoleIcon-"..name)
            end
        end
        l:cmd("generic")
        assert(not leader.headerWash:IsVisible())
        eq(leader.appliedTheme,nil)
    end)
end
