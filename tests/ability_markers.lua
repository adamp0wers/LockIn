return function(World,test,eq)
    local function setup()
        local c=World.new(1,"SOLO"):add(1)
        return c,c:cmd("map").canvas,c.EC.Board
    end

    local function eachAbility(c,canvas,check)
        local B=c.EC.Board
        local count=0
        for boss,data in ipairs(c.EC.Hyjal.encounters) do
            local page=B.empty(1,boss,1)
            for i,move in ipairs(data.moves) do
                if move[2] then
                    local name,entry=B.spell(boss,i)
                    eq(name,move[1])
                    page.tokens[1]={kind="s",spell=i,x=210,y=105}
                    canvas:draw(page)
                    local f=canvas.markers[1]
                    eq(f.ecSpell,i)
                    eq(f.ecSpellTitle,name)
                    eq(f.ecIntent,c.EC.AbilityData[boss][name].intent)
                    assert(f.edge:IsVisible() and f.edge:GetWidth()<26)
                    assert(not f.text:IsShown() and not f.border:IsShown())
                    for k,value in ipairs(c.EC.AbilityHover.tones[f.ecIntent].line) do
                        eq(f.edge.color[k],value,name)
                    end
                    check(f,boss,entry)
                    count=count+1
                end
            end
        end
        eq(count,100)
    end

    test("placed abilities use their original client texture, real portrait or text-only reference",function()
        local c,canvas=setup()
        c.env.C_Spell={GetSpellTexture=function(id) return id+1000000,id+2000000 end}
        c.env.SetPortraitTextureFromCreatureDisplayID=function(region,id) region:SetTexture("npc-"..id) end
        eachAbility(c,canvas,function(f,boss,entry)
            if entry.textOnly then
                eq(f.glyph:GetText(),"FS")
                assert(f.glyph:IsVisible() and not f.icon:IsShown() and not f.ecHasSpellIcon)
            else
                assert(f.icon:IsVisible() and f.ecHasSpellIcon and not f.glyph:IsShown())
                eq(f.icon:GetWidth(),20)
                eq(f.icon:GetHeight(),20)
                local id=tonumber(entry.target:match("^spell=(%d+)$"))
                eq(f.icon.texture,id and id+2000000 or "npc-136184",f.ecSpellTitle)
            end
        end)
    end)

    test("unavailable ability art leaves distinct readable abbreviations in each encounter",function()
        local c,canvas=setup()
        c.env.C_Spell={GetSpellTexture=function() return World.secret end}
        c.env.SetPortraitTextureFromCreatureDisplayID=nil
        local seen={}
        eachAbility(c,canvas,function(f,boss)
            eq(f.icon.texture,nil)
            assert(not f.icon:IsShown() and f.glyph:IsVisible())
            assert(f.glyph:GetUnboundedStringWidth()<=20)
            local glyph=f.glyph:GetText()
            assert(glyph:match("^[A-Z][A-Z][A-Z]?$"))
            seen[boss]=seen[boss] or {}
            assert(not seen[boss][glyph],f.ecSpellTitle.." repeats "..glyph)
            seen[boss][glyph]=true
        end)
    end)

    test("a preview never morphs between abilities and reused markers reset art and caption geometry",function()
        local c,canvas,B=setup()
        local page=B.empty(1,1,1)
        local calls=0
        c.env.C_Spell={GetSpellTexture=function(id) calls=calls+1 return id end}
        canvas:draw(page,{op="N",kind="a",x=80,y=120})
        local f=canvas.markers[1]
        eq(f.icon.texture,c.EC.Kit.asset("UI/Adds"))
        eq(f.icon:GetWidth(),B.sizes.unit)
        canvas:draw(page,{op="N",kind="s",spell=1,x=95,y=105})
        eq(f.icon.texture,1250387)
        eq(f.icon.vertex[2],1)
        assert(f.ecHasSpellIcon and f.edge:IsShown())
        eq(f.icon:GetWidth(),B.sizes.spell-3)
        for x=105,205,10 do canvas:draw(page,{op="N",kind="s",spell=1,x=x,y=105}) end
        eq(calls,1,"moving an unchanged spell looked up its texture again")
        canvas:show(page,{op="N",kind="s",spell=2,x=409,y=155},true,2)
        eq(canvas.tween,nil)
        eq(f.ecX,409)
        eq(f.icon.texture,1250381)
        assert(B.finish(page,canvas.current))
        canvas:draw(page)
        local changed=B.copy(page)
        changed.tokens[1].spell,changed.tokens[1].x=3,450
        assert(not canvas:commit(changed,3))
        page.tokens[1].alias="North"
        canvas:draw(page)
        eq(f.text:GetText(),"North")
        local cx,cy=canvas:captionCenter(1)
        eq(B.hitToken(page,cx,cy),1)
        page.tokens[1]={kind="t",num=2,x=90,y=124}
        canvas:draw(page)
        eq(f.ecSpell,nil)
        eq(f.ecSpellTitle,nil)
        assert(f.glyph:IsVisible() and not f.text:IsShown() and not f.halo:IsShown())
        eq(f.glyph:GetText(),"T2")
        cx,cy=canvas:captionCenter(1)
        eq(B.hitToken(page,cx,cy),1)
        page.tokens[1]={kind="3",x=113,y=143}
        canvas:draw(page)
        eq(f.edge:GetWidth(),24)
        eq(f.inset:GetWidth(),21)
        cx,cy=canvas:captionCenter(1)
        eq(cx,113)
        eq(cy,167)
        page.tokens[1]={kind="p",name="Arden Vale",class=2,x=113,y=143}
        canvas:draw(page)
        eq(f.edge:GetWidth(),22)
        eq(f.inset:GetWidth(),20)
        eq(f.icon:GetWidth(),18)
    end)

    test("a selected spell, role, linked mark and arrow move together above the projected effect",function()
        local c,canvas,B=setup()
        local page=B.empty(1,1,1)
        page.tokens={{kind="s",spell=1,x=150,y=160},{kind="t",num=1,x=230,y=160},
            {kind="A",anchor=1,x=168,y=142}}
        page.arrows={{anchor=1,x=150,y=160,tx=150,ty=305}}
        local selection={page=page,tokens={[1]=true,[2]=true},arrows={[1]=true}}
        canvas.selection=selection
        local hover=c.EC.AbilityHover
        local placed,projected=hover.placed
        function hover.placed(owner,drawn,v)
            if owner==canvas then projected=drawn end
            if placed then placed(owner,drawn,v) end
        end
        canvas:draw(page)
        local spell,role=canvas.markers[1],canvas.markers[2]
        eq(spell.ecHot,"Selection")
        eq(role.ecHot,"Selection")
        eq(canvas.handles.last,2)
        canvas:hoverArrow(nil,true,1)
        eq(spell.ecHot,"EraseSelection")
        eq(role.ecHot,"Selection")
        eq(canvas.lines[2].c,c.EC.UI.c.focus)
        canvas:hoverArrow(1,true)
        eq(spell.ecHot,"Selection")
        eq(canvas.lines[2].c,c.EC.UI.c.red)
        canvas:hoverArrow(nil)
        local v=B.groupPreview(page,selection.tokens,selection.arrows,95,-42)
        canvas:show(page,v,true,2)
        canvas:tick(2.06)
        assert(spell.ecX>150 and spell.ecX<245)
        eq(spell.ecX,projected.tokens[1].x)
        eq(role.ecX-spell.ecX,80)
        eq(projected.arrows[1].tx,spell.ecX)
        canvas:tick(3)
        eq(spell.ecX,245)
        eq(spell.ecY,118)
        eq(canvas.current,v)
        eq(page.tokens[1].x,150)
        local mx,my=B.tokenPoint(page,3,v)
        eq(canvas.markers[3].ecX,mx)
        eq(canvas.markers[3].ecY,my)
        canvas:draw(B.copy(page))
        eq(spell.ecHot,nil)
        eq(canvas.handles.last,0)

        -- A one-item marquee becomes a normal move in the saved layout.
        -- The final interpolation must start at the preview the viewer saw.
        local single=B.empty(1,1,1)
        single.tokens[1]={kind="s",spell=1,x=110,y=90}
        canvas:draw(single,B.groupPreview(single,{true},{},40,10))
        local final=B.groupPage(single,B.groupPreview(single,{true},{},65,10))
        assert(canvas:commit(final,4))
        eq(spell.ecX,150)
        canvas:tick(5)
        eq(spell.ecX,175)
    end)

    test("a raider sees one of two matching abilities move with its mark before release and erase separately",function()
        local world=World.new(2,"RAID")
        local l,g=world:add(1),world:add(2)
        local B=l.EC.Board
        local win=l:cmd("map")
        l.app:edit(function(_,page)
            for _,x in ipairs({90,230}) do
                assert(B.finish(page,{op="N",kind="s",spell=1,x=x,y=180}))
            end
            assert(B.finish(page,{op="N",kind="H",x=90,y=180}))
        end)
        win.action:click()
        world:advance(1.5)
        local canvas=g.app.window.canvas
        local first,second=canvas.markers[2],canvas.markers[3]
        local before=g:body()
        l:down(90,180)
        l:cursor(120,260)
        world:advance(.6)
        eq(g:body(),before)
        eq(first.ecX,120)
        eq(first.ecY,260)
        eq(second.ecX,230)
        eq(first.ecSpell,second.ecSpell)
        assert(first.icon:IsVisible() and second.icon:IsVisible())
        local mx,my=B.tokenPoint(canvas.page,4,canvas.current)
        eq(canvas.markers[4].ecX,mx)
        eq(canvas.markers[4].ecY,my)
        l:up(120,260)
        world:advance(.8)
        eq(g:body(),l.app:storedBody())
        l:down(120,260,"RightButton")
        l:up(120,260)
        world:advance(.8)
        eq(g:body(),l.app:storedBody())
        eq(#canvas.page.tokens,3)
        eq(canvas.markers[2].ecSpell,1)
        eq(canvas.markers[2].ecX,230)
        eq(canvas.page.tokens[3].anchor,nil)
        eq(canvas.markers[3].ecSpell,nil)
        assert(not canvas.markers[4]:IsShown())
    end)
end
