-- Exercise the real native controls at both widths, including a second
-- raid registered only in this client fixture.
return function(World,test,eq)
    local function start(db)
        local c=World.new(1,"SOLO"):add(1,db,{1280,720})
        local u=c:cmd("map")
        u.bossPick:click()
        return c,u,u.picker
    end

    test("Gallery defaults per character and the last style survives a fresh client",function()
        local c,u,d=start()
        eq(d.mode,"gallery")
        assert(d.search:HasFocus() and d.rows[1]:GetWidth()>1.8*d.rows[2]:GetWidth())
        for _,mode in ipairs({"list","gallery","spotlight"}) do
            d.tabs[mode]:click()
            d.search:SetText("force of nature")
            eq(#d.items,2)
            eq(d.items[2].index,11)
            d.search:invoke("OnArrowPressed","DOWN")
            eq(d.selected,2)
            d.raidButton:click()
            assert(d.raidMenu:IsVisible() and d.search:HasFocus())
            d.search:invoke("OnEscapePressed")
            assert(d:IsVisible() and not d.raidMenu:IsShown() and d.search:HasFocus())
            eq(d.selected,2)
            eq(d.search:GetText(),"force of nature")
            d.search:invoke("OnEscapePressed")
            assert(not d:IsShown() and not d.search:HasFocus())
            u.bossPick:click()
            eq(d.mode,mode)
            eq(d.search:GetText(),"")
        end
        eq(c.app.db.pickerStyle,"spotlight")
        local _,_,other=start(c.app.db)
        eq(other.mode,"spotlight")
        local _,_,fresh=start({pickerStyle="retired"})
        eq(fresh.mode,"gallery")
    end)

    test("official encounter titles and boss names find the same map",function()
        local c,u,d=start()
        for _,item in ipairs(c.EC.Catalog.raids[1].items) do
            d.search:SetText(item.encounterName)
            eq(d.items[1],item)
            d.search:SetText(item.name)
            eq(d.items[1],item)
        end
        for _,mode in ipairs({"gallery","list","spotlight"}) do
            d.tabs[mode]:click()
            d.search:SetText("no such encounter")
            eq(#d.items,0)
            assert(d.empty:IsVisible() and not d.hero:IsVisible())
            d.search:invoke("OnEnterPressed")
            assert(d:IsVisible())
            d.reset:click()
            eq(#d.items,13)
        end
        d.search:SetText("restoration of alaro")
        d.search:invoke("OnEnterPressed")
        eq(u.boss,9)
    end)

    test("picker choices keep private notes attached to the selected map in every layout",function()
        local notes={[1]="Treants behind",[9]="Guard Ala'ro",[13]="Leave a lane"}
        local c,u,d=start({notes=notes})
        d.close:click()
        u.briefing.tabs.notes:click()
        for i,style in ipairs({"gallery","list","spotlight"}) do
            local boss=({9,13,1})[i]
            u.bossPick:click()
            d.tabs[style]:click()
            d.search:SetText("#"..boss)
            d.search:invoke("OnEnterPressed")
            eq(u.mode,"map")
            eq(u.boss,boss)
            eq(u.briefing.index,boss)
            eq(u.briefing.tab,"notes")
            eq(u.briefing.note,notes[boss])
            assert(u.canvas.surface:IsVisible() and u.briefing.notes:IsVisible())
        end
        eq(#c.w.messages,0)
    end)

    test("pages, raid filters and selected results work with a second native catalog",function()
        local c,u,d=start()
        d.close:click()
        local catalog=c.EC.Catalog
        local raid=catalog.register({id="other",name="Fixture Keep",mapID=9001,
            open=function(win,idx) win.pickedFixture=idx end,
            items={{index=1,name="Bandalar"},{index=2,name="Orchid"}}})
        u.bossPick:click()
        eq(d.raid,nil)
        eq(#d.results,15)
        for _,mode in ipairs({"gallery","list","spotlight"}) do
            d.tabs[mode]:click()
            assert(d.pages:IsVisible() and d.next:IsEnabled())
            d.next:click()
            eq(d.page,2)
            eq(d.items[1],raid.items[1])
            eq(#d.items,2)
            assert(not d.rows[3]:IsVisible() and not d.next:IsEnabled())
            assert(not d.rows[1].tick:IsShown())
            d.search:invoke("OnArrowPressed","UP")
            eq(d.page,1)
            eq(d.selected,13)
            d.search:invoke("OnArrowPressed","DOWN")
            eq(d.page,2)
            eq(d.selected,1)
            d.previous:click()
            eq(d.page,1)
            eq(d.items[1].raid.id,"hyjal")
        end
        d.search:SetText("bandalar")
        eq(#d.items,2)
        d.raidButton:click()
        d.raidMenu.buttons[3]:click()
        eq(d.raid,raid)
        eq(d.search:GetText(),"bandalar")
        eq(#d.items,1)
        eq(d.items[1],raid.items[1])
        d.clear:click()
        d.rows[2]:click()
        eq(u.pickedFixture,2)
        eq(u.boss,1)
    end)

    test("every Gallery result count fits complete rows without clipping or overlap",function()
        local c,u,d=start()
        local items={}
        for i=1,13 do
            items[i]={name="Example "..i,index=i,aliases={}}
            for n=i,13 do table.insert(items[i].aliases,"match"..string.char(64+n)) end
        end
        c.EC.Catalog.register({id="sample",name="Sample",items=items,open=function() end})
        d.close:click()
        u.bossPick:click()
        for count=1,13 do
            d.search:SetText("match"..string.char(64+count))
            eq(#d.items,count)
            local left,top,width,height=d.panel:box()
            local right=left+width-18*d.panel:GetEffectiveScale()
            local lastY,edge=0,nil
            for i=1,count do
                local r=d.rows[i]
                local x,y,w,h=r:box()
                assert(x>=left and y>top and x+w<=left+width and y+h<top+height)
                assert(y>=lastY)
                if y==lastY then assert(x>edge) elseif edge then assert(math.abs(edge-right)<.01) end
                lastY,edge=y,x+w
            end
            assert(math.abs(edge-right)<.01)
        end
    end)
end
