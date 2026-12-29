return function(World,test,eq)
    local canvas=(EC_ROOT or "EncounterCoordinator").."/Canvas.lua"
    local localFile="Interface\\AddOns\\EncounterCoordinator\\Media\\Fonts\\segoeui.ttf"
    local gameFile="Fonts\\LocalizedGameFont.ttf"

    local function check(c,enabled,locale,result,expected,attempts)
        local parent=c.env.CreateFrame("Frame",nil,c.env.UIParent)
        local env=setmetatable({
            UIParent=parent,
            GameFontNormal={GetFont=function() return gameFile,12,"" end},
            GetLocale=function() return locale end,
        },{__index=c.env})
        local create=parent.CreateFontString
        local calls,probe=0
        function parent:CreateFontString(...)
            local label=create(self,...)
            local set=label.SetFont
            function label:SetFont(file,size,flags)
                if file==localFile then
                    calls=calls+1
                    probe=self
                    if result=="missing" then return false end
                    if result=="unsupported" then error("Invalid font asset") end
                    if result=="substituted" then file=gameFile end
                    if result=="normalized" then file=file:lower():gsub("\\","/") end
                end
                return set(self,file,size,flags)
            end
            return label
        end
        local addon={Board=c.EC.Board,useSegoeUI=enabled}
        setfenv(assert(loadfile(canvas)),env)("EncounterCoordinator",addon)
        parent.CreateFontString=create
        local ui=addon.UI
        eq(calls,attempts,"font load attempts")
        if probe then assert(not probe:IsShown()) end
        eq(ui.fontFile,expected,"selected font")
        eq(ui.usingSegoeUI,expected==localFile,"local font state")
        local label=ui.label(parent,0,0,120,20,"Raid",13)
        eq(label.font,expected,"label font")
        eq(label.fontSize,13)
    end

    test("standard releases skip the local font and keep the localized game face",function()
        local c=World.new(1,"SOLO"):add(1)
        check(c,false,"enUS","missing",gameFile,0)
        check(c,nil,"frFR","unsupported",gameFile,0)
        for _,locale in ipairs({"zhCN","zhTW","koKR","jaJP","unknown"}) do
            check(c,true,locale,"available",gameFile,0)
        end
    end)

    test("missing, rejected or silently substituted Segoe UI falls back once",function()
        local c=World.new(1,"SOLO"):add(1)
        for _,result in ipairs({"missing","unsupported","substituted"}) do
            check(c,true,"ruRU",result,gameFile,1)
        end
    end)

    test("a verified local Segoe UI file is used for Latin and Cyrillic clients",function()
        local c=World.new(1,"SOLO"):add(1)
        for _,locale in ipairs({"enUS","enGB","deDE","esES","esMX","frFR","itIT","ptBR","ptPT","ruRU"}) do
            check(c,true,locale,"available",localFile,1)
        end
        check(c,true,"enUS","normalized",localFile,1)
    end)
end
