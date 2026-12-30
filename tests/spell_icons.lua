-- IDs in briefing order, including the two rows that describe NPCs.
local expected={
    {1250387,1250381,1250316,1250494,1250462},
    {1258971,1258974,1258753,1258572,1258277},
    {1290793,1290729,1291019,1313152,1291080,1291107,1313330,1291149,1291146},
    {1272771,1272758,1272591,1272794,1272959,1272973,1272982,1307007},
    {1271816,1306438,1315307,1289927,1271867,1271848},
    {1298627,1263086,1263726,1263129,"npc=254472",1287664},
    {1269546,1289435,1269404,1269872,1270498,1269555,"npc=256819"},
    {1271351,1271414,1270650,1286114,1288388,1271352,1270651,1293989},
    {1307848,1288471,1288490,1306794,1331089,1307882,1288561,1286043,1331079,1289916,1293889},
    {1294269,1288961,1287976,1294273,1288908,1288850,1285990},
    {1280634,1289238,1289144,1289145,1281765,1289129,1289128,1280468,1289133,1280472},
    {1315237,1296416,1271000,1331365,1270643,1270260,1270648},
    {1270178,1269767,1269624,1269585,1269603,1269904,1269868,1269045,1269047,1269150,1269048},
}

return function(World,test,eq)
    test("all 98 briefing spells request their real ID and prefer the original texture over overrides",function()
        local c=World.new(1,"SOLO"):add(1)
        local icon=c.env.UIParent:CreateTexture()
        local H,S=c.EC.Hyjal,c.EC.SpellIcons
        local calls,portraits=0,0
        c.env.C_Spell={GetSpellTexture=function(id)
            calls=calls+1
            return id+1000000,id+2000000,id+3000000
        end}
        c.env.SetPortraitTextureFromCreatureDisplayID=function(texture,display)
            portraits=portraits+1
            texture:SetTexture("portrait-"..display)
        end
        eq(#H.encounters,#expected)
        for i,boss in ipairs(H.encounters) do
            local count=0
            for _,move in ipairs(boss.moves) do
                if move[2] then
                    count=count+1
                    local entry=H.spellIndex[boss.slug][move[1]]
                    local target=expected[i][count]
                    if type(target)=="number" then
                        eq(entry.target,"spell="..target,move[1])
                        assert(S.set(icon,entry) and icon:IsShown())
                        eq(icon.texture,target+2000000,entry.label)
                    else
                        eq(entry.target,target,move[1])
                        eq(entry.icon,nil)
                        if target=="npc=254472" then
                            assert(S.set(icon,entry) and icon:IsShown())
                            eq(icon.texture,"portrait-136184")
                        else
                            assert(not S.set(icon,entry) and not icon:IsShown())
                            eq(icon.texture,nil)
                        end
                    end
                end
            end
            eq(count,#expected[i],boss.n)
        end
        eq(calls,98)
        eq(portraits,1)
    end)

    test("only an absent spell API permits lookup by the built-in texture name",function()
        local c=World.new(1,"SOLO"):add(1)
        local S=c.EC.SpellIcons
        local icon=c.env.UIParent:CreateTexture()
        local entry=c.EC.Hyjal.spellIndex.bandalar["Heaven’s Wrath"]
        c.env.C_Spell=nil
        assert(S.set(icon,entry))
        eq(icon.texture,"Interface\\Icons\\ability_vehicle_electrocharge")
        c.env.C_Spell={}
        assert(S.set(icon,entry))
        eq(icon.texture,"Interface\\Icons\\ability_vehicle_electrocharge")
        c.env.C_Spell.GetSpellTexture=function() return 12345 end
        assert(S.set(icon,entry))
        eq(icon.texture,12345)
        for _,lookup in ipairs({
            function() end,
            function() return nil,12345 end,
            function() error("unavailable") end,
            function() return World.secret,12345 end,
            function() return 12345,World.secret end,
            function() return 0 end,
            function() return -1 end,
            function() return "unrecognized" end,
        }) do
            icon:SetTexture(12345)
            icon:Show()
            c.env.C_Spell.GetSpellTexture=lookup
            assert(not S.set(icon,entry))
            eq(icon.texture,nil)
            assert(not icon:IsShown())
        end
        local kathris=c.EC.Hyjal.spellIndex["gharalis-the-abyssal"]["Kathris emerges"]
        c.env.SetPortraitTextureFromCreatureDisplayID=function() error("no portrait") end
        assert(not S.set(icon,kathris))
        eq(icon.texture,nil)
        assert(not icon:IsShown())
        c.env.C_Spell=nil
        assert(not S.set(icon,{target="spell=1270187",icon="inv_shadowflame_nova"}))
        assert(not S.set(icon,{target="npc=256819",icon="inv_shadowflame_nova"}))
        assert(not icon:IsShown())
    end)

    test("briefing links stay clickable and clear stale art when a spell becomes unreadable",function()
        local c=World.new(1,"SOLO"):add(1)
        local env=c.env
        env.C_Spell={}
        local function readable(id) return id+1000000 end
        env.C_Spell.GetSpellTexture=readable
        local win=c:cmd("map")
        local panel=win.briefing
        local function verify()
            local firstLine=panel.pool[15][1]
            local item=panel.icons[1]
            eq(item.image.texture,2250387)
            assert(item.image:IsVisible() and item.edge:IsVisible())
            local x=firstLine:box()
            env.C_Spell.GetSpellTexture=function() return World.secret end
            panel:showPage(1)
            assert(item:IsVisible() and not item.image:IsVisible() and not item.edge:IsVisible())
            eq(item.image.texture,nil)
            assert(firstLine:IsVisible() and firstLine:GetText():find("Heaven’s Wrath",1,true))
            assert(firstLine:box()<x)
            item:invoke("OnEnter")
            assert(item.underline:IsVisible())
            item:invoke("OnLeave")
            item:click()
            eq(win.input:GetText(),"https://www.wowhead.com/forever/spell=1250387")
            win.dialogCancel:click()
            env.C_Spell.GetSpellTexture=readable
            panel:showPage(1)
            assert(item.image:IsVisible() and item.edge:IsVisible() and not item.underline:IsVisible())
            eq(item.image.texture,2250387)
            eq(firstLine:box(),x)
        end
        verify()
        -- Reused buttons must bind to the current boss when returning to Abilities.
        win.nextBoss:click()
        eq(panel.icons[1].entry.target,"spell=1258971")
        eq(panel.icons[1].image.texture,2258971)
        panel.tabs.roles:click()
        assert(not panel.icons[1]:IsVisible())
        win.previous:click()
        panel.tabs.moves:click()
        verify()
    end)
end
