local _,EC=...

-- Keep punctuation out of the query language. Index both word starts and
-- compact spellings such as Time-Lost / timelost and Ala'ro / alaro.
local function words(text)
    local value=text:lower():gsub("[^a-z0-9]+"," ")
    return (value:gsub("^ ",""):gsub(" $",""))
end

local function joined(text)
    return words(text:gsub("’",""):gsub("‘",""):gsub("'",""))
end

local function field(text)
    if not text then return "" end
    local value=joined(text)
    local key=" "..value
    if value:find(" ",1,true) then
        key=key.." "..value:gsub(" ","")
    end
    local split=words(text)
    if split~=value then key=key.." "..split end
    return key
end

local function entry(raid,item,order)
    local names,details={},{
        field(raid.name),field(item.wing),field(item.location)
    }
    for _,list in pairs({item.names,item.formNames,item.aliases}) do
        for _,name in ipairs(list) do names[#names+1]=field(name) end
    end
    -- Move headings group the guide by actor or phase. Skip those headings,
    -- spell descriptions and tactical prose when indexing ability names.
    for _,move in ipairs(item.data and item.data.moves or {}) do
        if move[2] then details[#details+1]=field(move[1]) end
    end
    return {
        item=item, order=order, name=field(item.name), title=joined(item.name),
        names=table.concat(names), details=table.concat(details),
    }
end

-- Require connectors to match, but don't rank "Force of Nature" higher on
-- Council of Thorns just because both happen to contain the word "of".
local connector={[" of"]=true,[" the"]=true,[" and"]=true,[" in"]=true,[" by"]=true}
local function rank(row,terms,phrase)
    local score=0
    for _,term in ipairs(terms) do
        if type(term)=="number" then
            if row.item.index~=term then return end
        elseif not row.name:find(term,1,true) then
            local weight
            if row.names:find(term,1,true) then weight=1
            elseif (#terms>1 or #term>2) and row.details:find(term,1,true) then weight=3
            else return end
            if #terms==1 or not connector[term] then score=score+weight end
        end
    end
    return phrase==row.title and -1 or score
end

local function earlier(a,b)
    if a.score~=b.score then return a.score<b.score end
    return a.row.order<b.row.order
end

-- Registration is local to each catalog. The picker calls raid.open itself
-- so future raid data need not share Hyjal's navigation or wire identifiers.
local function new()
    local catalog,byId,rows={raids={}},{},{}

    function catalog.register(raid)
        assert(type(raid.id)=="string" and raid.id~="" and not byId[raid.id],"Invalid or duplicate raid ID")
        assert(type(raid.name)=="string" and type(raid.open)=="function" and type(raid.items)=="table")
        for index,item in ipairs(raid.items) do
            assert(item.index==index and type(item.name)=="string" and (not item.raid or item.raid==raid))
        end
        byId[raid.id]=raid
        catalog.raids[#catalog.raids+1]=raid
        for _,item in ipairs(raid.items) do
            if not item.raid then item.raid=raid end
            rows[#rows+1]=entry(raid,item,#rows+1)
        end
        return raid
    end

    function catalog.search(query,raidId)
        local matches,results,terms={},{},{}
        query=tostring(query or "")
        local phrase=joined(query)
        for word in phrase:gmatch("%S+") do
            -- Numbers always mean the exact encounter index. In particular,
            -- "1" must never select encounters 10 through 13.
            terms[#terms+1]=word:match("^%d+$") and tonumber(word) or " "..word
        end
        if #terms==0 and query:find("%S") then return results end
        for _,row in ipairs(rows) do
            if not raidId or row.item.raid.id==raidId then
                if #terms==0 then
                    results[#results+1]=row.item
                else
                    local score=rank(row,terms,phrase)
                    if score then matches[#matches+1]={row=row,score=score} end
                end
            end
        end
        table.sort(matches,earlier)
        for _,match in ipairs(matches) do results[#results+1]=match.row.item end
        return results
    end

    return catalog
end

local H,P=EC.Hyjal,EC.Portraits
-- Guide order follows the route, not the order of the DungeonEncounter
-- records. The lock dialog also uses different names for four fights.
local ids={3337,3344,3339,3340,3338,3345,3346,3341,3342,3343,3347,3348,3349}
local titles={
    [1]="Bandalar, Summit Guardian", [4]="Sylvestris and Stormwraith",
    [8]="Priestess of the Eclipse", [9]="The Restoration of Ala'ro",
}
local hyjal={
    id="hyjal", name="Hyjal Summit", mapID=2981, items={},
    open=function(win,index) return win:navigate("map",index) end,
}
for index,boss in ipairs(H.encounters) do
    local actor=P.data[index]
    hyjal.items[index]={
        index=index, name=boss.n, wing=H.wings[boss.w+1], location=boss.loc,
        encounterID=ids[index], encounterName=titles[index] or boss.n,
        aliases=titles[index] and {titles[index]} or nil,
        display=P.face(index), arena=string.format("Arenas/%02d",index),
        theme=EC.Themes[index], data=boss, names=actor.names, formNames=actor.formNames,
    }
end
EC.Catalog=new()
EC.Catalog.new=new
EC.Catalog.register(hyjal)
