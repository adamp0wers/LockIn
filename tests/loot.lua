-- Exercise the same Lua and item links used by the game. All counts are
-- per source, not a weighted average of dissimilar encounters.
return function(World,test,eq)
local function native(c)
    local tip={links={},owned=nil}
    function tip:SetOwner(owner,anchor) self.owned=owner eq(anchor,"ANCHOR_LEFT") end
    function tip:IsOwned(owner) return self.owned==owner end
    function tip:SetHyperlink(link)
        if self.fail then error("client has no item data") end
        self.link=link
        self.links[#self.links+1]=link
    end
    function tip:SetText(text) self.text=text self.link=nil end
    function tip:AddLine(text) self.line=text end
    function tip:Hide() self.owned,self.link=nil,nil end
    function tip:Show() self.shown=true end
    c.env.GameTooltip=tip
    return tip
end

local function open(win)
    local b=win.briefing
    b.tabs.loot:click()
    return b.loot,b
end
local function hover(c,row)
    c.over=row
    row:invoke("OnEnter")
end

-- Verify the reviewed snapshot without freezing yesterday's sample sizes.
local function total(c,match)
    local n=0
    for _,item in ipairs(c.EC.LootData) do
        if match(item) then n=n+1 end
    end
    return n
end

local function expectedRate(item)
    local raw=100*item.count/item.sample
    return string.format(raw<1 and "%.2f%%" or "%.1f%%",raw)
end

test("each Forever drop has one boss assignment or a shared quest, with a measured or explicitly missing rate",function()
    local c=World.new(1):add(1)
    local seen,byBoss={},{}
    local samples={}
    local owners={[249790]=1,[250076]=2,[250081]=3,[257638]=4,[250070]=5,
        [250075]=6,[250077]=7,[249787]=8,[253861]=9,[250074]=10,[250085]=11,
        [250083]=11,[673725]=12,[250079]=13}
    local measured=0
    for _,item in ipairs(c.EC.LootData) do
        assert(not seen[item.id] and item.id>0 and item.name~="" and item.icon>0)
        assert(item.boss==0 or c.EC.Hyjal.encounters[item.boss])
        seen[item.id]=item
        byBoss[item.boss]=(byBoss[item.boss] or 0)+1
        if item.boss~=0 then eq(owners[item.source],item.boss) end
        if item.count then
            assert(item.sample and item.sample>0 and item.sample%1==0 and item.count%1==0)
            samples[item.source]=samples[item.source] or item.sample
            eq(item.sample,samples[item.source])
            assert(item.count>0 and item.count<=item.sample)
            measured=measured+1
        else
            assert(item.id==266436 or item.id==272403)
            eq(item.sample,nil)
        end
    end
    for source in pairs(owners) do assert(samples[source],"missing source "..source) end
    eq(measured,#c.EC.LootData-(seen[272403].count and 1 or 2))
    eq(byBoss[0],1)
    for i,minimum in ipairs({19,20,19,19,18,18,11,19,19,12,18,16,22}) do assert(byBoss[i]>=minimum) end
    eq(seen[266436].boss,0)
    eq(seen[266152],nil)
    eq(seen[278408].boss,12)
    eq(seen[278411].boss,11)
    eq(seen[266151].source,673725)
    eq(seen[280603].name,"Mossmane Groverunner")
    eq(seen[280603].source,250079)
    eq(seen[272403].boss,2)
end)

test("the small loot table fits all encounters and both panel heights including native icon, pager and longest name",function()
    local w=World.new(2,"RAID")
    local l,g=w:add(1),w:add(2)
    native(l) native(g)
    l:cmd("live")
    w:advance(1)
    for _,client in ipairs({l,g}) do
        local win=client.app.window
        local t,b=open(win)
        local function fits(label)
            assert(label:GetUnboundedStringWidth()<=label:GetWidth()+.01,"Clipped "..label:GetText())
        end
        local function pages(boss)
            local seen={}
            local count=0
            for i=1,b.pageCount do
                b:showPage(i)
                fits(b.pageLabel) fits(t.count) fits(t.rateLabel) fits(t.footer)
                for _,btn in pairs(b.tabs) do fits(btn.caption) end
                local _,first=t.rateLabel:box()
                local _,foot=t.footer:box()
                local last=first
                for _,row in ipairs(t.rows) do
                    if row:IsVisible() then
                        local item=row.record.item
                        assert(not seen[item.id])
                        assert(not boss or item.boss==0 or boss==item.boss)
                        seen[item.id]=true
                        count=count+1
                        eq(row.icon.texture,item.icon)
                        eq(row.nameText:GetText(),item.name)
                        fits(row.nameText) fits(row.description) fits(row.rate)
                        if item.count then
                            local number=tonumber(row.rate:GetText():match("^([%d.]+)%%$"))
                            assert(math.abs(number-item.count/item.sample*100)<=.051)
                        else eq(row.rate:GetText(),"—") end
                        local _,top,_,height=row:box()
                        assert(top>=last-.01 and top+height<=foot+.01)
                        last=top+height
                    end
                end
            end
            assert(seen[266436])
            eq(count,#t.results)
        end
        for id=1,13 do
            -- Exercise the two panel heights without broadcasting 13 changes.
            b:refresh(id,false,"loot")
            pages(id)
        end
        t.raid:click()
        eq(#t.results,#client.EC.LootData)
        pages()
        assert(#t.rows<=12)
    end
end)

test("loot search accepts slot, token class, punctuation, boss, ID, pasted link and exact ilvl without changing the map",function()
    local c=World.new(1):add(1)
    local win=c:cmd("map")
    local t,b=open(win)
    eq(#t.results,total(c,function(i) return i.boss==1 or i.boss==0 end))
    eq(b.page,1)
    t.search:SetFocus()
    t.search:SetText("BANDALAR’S grasp")
    eq(#t.results,1)
    eq(t.rows[1].record.item.id,278209)
    eq(t.rows[1].rate:GetText(),expectedRate(t.results[1].item))
    eq(t.rows[2]:IsVisible(),false)
    t.search:SetText("leather    boots")
    eq(t.results[1].item.name,"Grovewalker Treads")
    t.search:SetText("Mossmane")
    eq(t.empty:IsVisible(),true)
    t.raid:click()
    eq(#t.results,1)
    eq(t.rows[1].rate:GetText(),expectedRate(t.results[1].item))
    assert(t.rows[1].description:GetText():find("The Wild King",1,true))
    for _,text in ipairs({"item 280603","item ID 280603","280603","|cffa335ee|Hitem:280603:0:0:0|h[Mossmane Groverunner]|h|r"}) do
        t.search:SetText(text)
        eq(#t.results,1)
        eq(t.results[1].item.id,280603)
    end
    t.search:SetText("ilvl 75")
    eq(#t.results,total(c,function(i) return i.level==75 end))
    for _,r in ipairs(t.results) do eq(r.item.level,75) end
    t.search:SetText("item level 70")
    assert(#t.results>10)
    for _,r in ipairs(t.results) do eq(r.item.level,70) end
    t.search:SetText("Council of Thorns")
    eq(#t.results,total(c,function(i) return i.boss==11 end))
    t.search:SetText("priest token")
    eq(#t.results,total(c,function(i) return i.kind=="Tier Token" and i.classes:find("Priest",1,true) end))
    t.search:SetText("Undying Leaf")
    eq(#t.results,1)
    eq(t.rows[1].rate:GetText(),"—")
    t.search:SetText("[%.*]  no_such_loot")
    eq(#t.results,0)
    eq(b.pageCount,1)
    eq(b.pageNext:IsShown(),false)
    t.reset:click()
    eq(#t.results,#c.EC.LootData)
    t.search:invoke("OnArrowPressed","DOWN")
    eq(b.page,2)
    t.search:SetText("staff")
    eq(b.page,1)
    t.search:invoke("OnEscapePressed")
    eq(t.search:GetText(),"")
    eq(t.search:HasFocus(),false)
    eq(win.boss,1)
    eq(win.mode,"map")
    assert(win.frame:IsShown())
end)

test("hover uses the client's Classic item hyperlink, changes with the wheel and never hides another tooltip",function()
    local c=World.new(1):add(1)
    local tip=native(c)
    local win=c:cmd("map")
    local t,b=open(win)
    local row=t.rows[1]
    eq(#tip.links,0)
    hover(c,row)
    eq(tip.link,"item:"..row.record.item.id)
    eq(tip.owned,row)
    local item=row.record.item
    assert(t.footer:GetText():find(item.count.." drops in "..item.sample.." records",1,true))
    local old=tip.link
    row:invoke("OnMouseWheel",-1)
    eq(b.page,2)
    eq(tip.link,"item:"..row.record.item.id)
    assert(tip.link~=old)
    local other={}
    tip.owned=other
    row:invoke("OnLeave")
    eq(tip.owned,other)
    tip.fail=true
    hover(c,row)
    eq(tip.text,row.record.item.name)
    eq(tip.line,"Item "..row.record.item.id)
    b.tabs.roles:click()
    eq(tip.owned,nil)
    eq(t.frame:IsVisible(),false)
    eq(win.boss,1)
end)

test("uncached loot requests only the hovered item and ignores late, failed or reassigned responses",function()
    local c=World.new(1):add(1)
    local tip=native(c)
    local requests={}
    c.env.C_Item={
        IsItemDataCachedByID=function() return false end,
        RequestLoadItemDataByID=function(id) requests[#requests+1]=id end,
    }
    local win=c:cmd("map")
    local t,b=open(win)
    eq(#requests,0)
    local row=t.rows[1]
    hover(c,row)
    eq(#requests,1)
    eq(t.pending,requests[1])
    eq(#tip.links,0)
    row:invoke("OnMouseWheel",-1)
    eq(#requests,2)
    c:event("ITEM_DATA_LOAD_RESULT",requests[1],true)
    eq(#tip.links,0)
    c:event("ITEM_DATA_LOAD_RESULT",requests[2],true)
    eq(tip.link,"item:"..requests[2])
    hover(c,t.rows[2])
    c:event("ITEM_DATA_LOAD_RESULT",requests[3],false)
    eq(tip.line,"Item "..requests[3])
    eq(t.pending,nil)
    hover(c,t.rows[3])
    b.collapse:click()
    c:event("ITEM_DATA_LOAD_RESULT",requests[4],true)
    eq(t.pending,nil)
    eq(tip.owned,nil)
    eq(#tip.links,1)
end)

-- Only the game supplies hyperlinks. The fixture includes localization and
-- a non-default item string so a reconstructed or stale link fails the test.
local function gameLink(id)
    return "|cffa335ee|Hitem:"..id.."::::::::60:::::|h[Localized "..id.."]|h|r"
end

test("Shift-click links the current drop once at the chat cursor without sending or changing the raid",function()
    local w=World.new(2,"RAID")
    local l,g=w:add(1),w:add(2)
    local e=g.env
    native(g)
    local calls,lookups,chat=0,0,nil
    e.IsModifiedClick=function(action) eq(action,"CHATLINK") return g.shift end
    e.C_Item={GetItemInfo=function(id)
        lookups=lookups+1
        return "Localized "..id,gameLink(id)
    end}
    e.ChatFrameUtil={LinkItem=function(id,link)
        calls=calls+1
        chat=chat or e.CreateFrame("EditBox",nil,e.UIParent)
        chat:SetFocus()
        local text,at=chat:GetText(),chat:GetCursorPosition()
        chat:SetText(text:sub(1,at)..link..text:sub(at+1))
        chat.item=id
    end}
    l:cmd("live")
    w:advance(1)
    local win=g.app.window
    local t,b=open(win)
    local row=t.rows[1]
    local before,traffic=g:body(),#w.messages
    assert(t.linkHint:IsVisible())
    eq(t.linkHint:GetText(),"Shift-click to link in chat")
    assert(t.linkHint:GetUnboundedStringWidth()<t.linkHint:GetWidth())
    t.search:SetFocus()
    t.search:SetText("grasp")
    hover(g,row)
    row:invoke("OnMouseDown","LeftButton")
    row:click()
    g.shift=true
    row:invoke("OnClick","RightButton")
    eq(lookups,0)
    eq(calls,0)
    row:click()
    eq(calls,1)
    eq(chat.item,278209)
    eq(chat:GetText(),gameLink(278209))
    assert(chat:HasFocus())
    t.raid:click()
    t.search:SetText("Mossmane")
    eq(t.rows[1],row)
    eq(row.record.item.id,280603)
    chat:SetText("Need  tonight")
    chat:SetCursorPosition(5)
    hover(g,row)
    row:invoke("OnMouseDown","LeftButton")
    row:click()
    eq(chat:GetText(),"Need "..gameLink(280603).." tonight")
    eq(chat.item,280603)
    eq(lookups,2)
    eq(calls,2)
    eq(t.search:GetText(),"Mossmane")
    eq(b.tab,"loot")
    eq(g:body(),before)
    eq(#w.messages,traffic)
    eq(l.app.window.boss,1)
end)

test("item linking respects a remapped chat modifier, ignores hidden rows and does not insert twice",function()
    local c=World.new(1):add(1)
    local e=c.env
    local links={}
    e.GetModifiedClick=function(action) eq(action,"CHATLINK") return "ALT" end
    e.IsModifiedClick=function(action) eq(action,"CHATLINK") return c.alt end
    e.GetItemInfo=function(id) return "item",gameLink(id) end
    e.ChatFrameUtil={InsertLink=function(link) links[#links+1]=link return true end}
    e.ChatEdit_InsertLink=function(link) links[#links+1]="duplicate" end
    local t,b=open(c:cmd("map"))
    eq(t.linkHint:GetText(),"Alt-click to link in chat")
    local row=t.rows[1]
    c.shift=true
    row:click()
    eq(#links,0)
    c.shift,c.alt=false,true
    t.search:SetText("Undying Leaf")
    row:click()
    eq(links[1],gameLink(266436))
    t.search:SetText("no matching loot")
    row:invoke("OnClick","LeftButton")
    assert(not t.linkHint:IsVisible())
    t.search:SetText("")
    b.tabs.moves:click()
    row:invoke("OnClick","LeftButton")
    eq(#links,1)
end)

test("reusing a row between mouse down and release never links the replacement item",function()
    local c=World.new(1):add(1)
    local links={}
    c.shift=true
    c.env.GetItemInfo=function(id) return "item",gameLink(id) end
    c.env.ChatFrameUtil={LinkItem=function(id,link) links[#links+1]=link end}
    local t=open(c:cmd("map"))
    local row=t.rows[1]
    local old=row.record
    row:invoke("OnMouseDown","LeftButton")
    row:invoke("OnMouseWheel",-1)
    assert(row.record~=old)
    row:click()
    eq(#links,0)
    row:invoke("OnMouseDown","LeftButton")
    row:click()
    eq(links[1],gameLink(row.record.item.id))
end)

test("cold item links wait for the right result and cancel on paging, lost focus, failure or a late callback",function()
    local w=World.new(1)
    local c=w:add(1)
    native(c)
    local links={}
    local ready={}
    c.env.C_Item={
        IsItemDataCachedByID=function() return false end,
        RequestLoadItemDataByID=function() end,
        GetItemInfo=function(id) if ready[id] then return "item",gameLink(id) end end,
    }
    c.env.ChatFrameUtil={LinkItem=function(id,link) links[#links+1]=link end}
    local t,b=open(c:cmd("map"))
    local row=t.rows[1]
    c.shift=true
    local function queue()
        hover(c,row)
        row:click()
        assert(t.pendingLink)
        return row.record.item.id
    end
    local function finish(id,ok)
        ready[id]=ok
        c:event("ITEM_DATA_LOAD_RESULT",id,ok)
    end
    local id=queue()
    finish(280603,true)
    eq(#links,0)
    finish(id,true)
    finish(id,true)
    eq(links[1],gameLink(id))
    eq(#links,1)
    id=queue()
    row:invoke("OnMouseWheel",-1)
    finish(id,true)
    id=queue()
    t.search:SetFocus()
    finish(id,true)
    t.search:ClearFocus()
    id=queue()
    finish(id,false)
    id=queue()
    w:advance(2.2)
    finish(id,true)
    id=queue()
    b.collapse:click()
    finish(id,true)
    eq(#links,1)
    eq(t.pendingLink,nil)
end)

test("no placeholder link is inserted when the item lookup or chat API is unavailable",function()
    local c=World.new(1):add(1)
    c.shift=true
    local linked={}
    c.env.ChatEdit_InsertLink=function(link) linked[#linked+1]=link return true end
    local t=open(c:cmd("map"))
    local row=t.rows[1]
    c.env.GetItemInfo=function() return nil end
    row:click()
    c.env.GetItemInfo=function() error("unavailable") end
    row:click()
    c.env.GetItemInfo=function(id) return "wrong item",gameLink(id+1) end
    row:click()
    c.env.GetItemInfo=function() return "item","[plain text]" end
    row:click()
    eq(#linked,0)
    c.env.GetItemInfo=function(id) return "item",gameLink(id) end
    row:click()
    eq(#linked,1)
    eq(linked[1],gameLink(row.record.item.id))
    c.env.ChatEdit_InsertLink=nil
    row:click()
    eq(#linked,1)
    assert(t.footer:GetText():find("Open chat",1,true))
end)

test("private loot search and focus stay separate across live changes, copied maps and closed windows",function()
    local w=World.new(2,"RAID")
    local l,g=w:add(1),w:add(2)
    local u=l:cmd("live")
    w:advance(1.2)
    local v=g.app.window
    local before=g:body()
    local t,b=open(v)
    local leader=open(u)
    t.search:SetFocus()
    t.search:SetText("grasp")
    t.raid:click()
    eq(leader.search:GetText(),"")
    eq(leader.all,false)
    eq(g:body(),before)
    eq(u.boss,1)
    assert(v.follow and not v.inspect)
    u:navigate("map",12)
    w:advance(1.5)
    eq(b.index,12)
    eq(t.search:GetText(),"grasp")
    eq(v.boss,12)
    t.boss:click()
    u:navigate("map",13)
    w:advance(1.5)
    eq(t.search:GetText(),"")
    eq(t.all,false)
    eq(#t.results,total(g,function(i) return i.boss==13 or i.boss==0 end))
    eq(b.page,1)
    t.search:SetFocus()
    v.more:click()
    eq(t.search:HasFocus(),false)
    v:menuHide()
    t.search:SetFocus()
    b.tabs.notes:click()
    eq(t.search:HasFocus(),false)
    leader.search:SetFocus()
    u.copyMap:click()
    assert(u.capturing)
    eq(leader.search:HasFocus(),false)
    u.captureView.done:click()
    eq(u.briefing.tab,"loot")
    assert(l.app.net.out)
    b.tabs.loot:click()
    t.search:SetFocus()
    v.frame:Hide()
    eq(t.search:HasFocus(),false)
    assert(l.app.net.out)
end)
end
