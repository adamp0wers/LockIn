-- Encounter hues are chosen from the identifying feature of each portrait.
-- Keep role, hazard, connectivity, and ready-check colors independent.
local _,EC=...
local UI,K=EC.UI,EC.Kit
local themes={}
EC.Themes=themes

local function mix(a,b,t)
    return {a[1]*(1-t)+b[1]*t,a[2]*(1-t)+b[2]*t,a[3]*(1-t)+b[3]*t}
end

-- The three inputs are the near-black base, the light at the right edge
-- and the accent for active controls. Derived colors always use the same
-- contrast relationships on both clients, independent of local portrait art.
local function theme(index,base,light,accent)
    base,light,accent=K.color(base),K.color(light),K.color(accent)
    themes[index]={
        base=base, light=light, accent=accent,
        strip=mix(base,light,.21), side=mix(base,light,.48),
        divider=mix(base,accent,.23), rule=mix(base,accent,.36),
        title=mix(accent,K.color("ffe09b"),.9),
        link=mix(accent,K.color("c8d6ee"),.74),
    }
end

theme(1, "12090e","602435","ffbe89") -- Bandalar, copper antlers and rose skin
theme(2, "100f05","49420c","e8d977") -- Ancient of Decay, lichen and tarnished gold
theme(3, "07111b","174568","a9deff") -- Time-Lost Battalion, spectral frost
theme(4, "0f0920","382871","c6acff") -- Sylvestris, night indigo
theme(5, "0b1008","364810","d9ed75") -- Old Gloomlurker, yellow iris and kelp
theme(6, "051114","0a454f","62dfdf") -- Gharalis, lagoon scales
theme(7, "09111c","2d496c","c6edff") -- Kathris, pale ice
theme(8, "090b21","223483","a3b7ff") -- Anara, sapphire hair
theme(9, "14081e","5a256f","e3adff") -- Elder Minderel, amethyst helm
theme(10,"16070a","721326","ff958d") -- Stillwind, scarlet gaze
theme(11,"05110f","075242","77eacb") -- Council of Thorns, jade and gold
theme(12,"130c06","563117","ffd48b") -- Nythus, bark and tusks
theme(13,"110921","48205e","ffda78") -- The Wild King, violet and gold

function themes.wash(parent,name,sub)
    local t=parent:CreateTexture(nil,"BACKGROUND",nil,sub)
    t:SetTexture(K.asset("UI/"..name.."Wash"))
    t:SetAllPoints(parent)
    return t
end

function themes.apply(win,encounter)
    local p=encounter and themes[win.boss] or nil
    if p==win.appliedTheme then return end
    win.appliedTheme=p
    UI.tint(win.editorFill,p and p.base or K.color("08090b"))
    UI.tint(win.rackFill,p and p.strip or K.color("0b0d10"))
    UI.tint(win.rackRule,p and p.rule or K.color("37332b"))
    for _,line in ipairs(win.rackLines) do UI.tint(line,p and p.divider or K.color("34383a")) end
    win.headerWash:SetShown(p~=nil)
    if p then
        UI.tint(win.bossBackground,p.base)
        win.headerWash:SetVertexColor(p.light[1],p.light[2],p.light[3])
        UI.tint(win.bossRule,p.rule)
        UI.tint(win.railDivider,p.divider)
        win.bossPick.ecColor=p.title
        K.restyle(win.bossPick)
    end
end
