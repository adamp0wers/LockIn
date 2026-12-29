return function(World,test,eq)
    test("toolbar drags default and selected raid marks, including reusing Diamond and attaching it live",function()
        local w=World.new(3,"RAID")
        local l,a,g=w:add(1),w:add(2),w:add(3)
        w:assistant(2,true)
        local u=l:cmd("live")
        w:advance(1)
        local B=l.EC.Board
        local function matches(p)
            eq(g:body(),l.app:storedBody())
            eq(a:body(),g:body())
            eq(a.app:storedBody(),g:body())
            eq(#g.app.net.remote.plan.pages[1].tokens,#p.tokens)
        end
        l:drag(346,-20,187,154,.32,u.markToggle)
        w:advance(1)
        local p=l.app.plan.pages[1]
        matches(p)
        eq(p.tokens[2].kind,"A")
        assert(not u.markCover:IsVisible() and not u.pick)
        u.markToggle:click()
        l:drag(285,30,303,254,.3,u.markButtons[3])
        eq(u.markToggle.token.kind,"C")
        eq(u.markToggle.image.texture,u.markButtons[3].image.texture)
        w:advance(.8)
        matches(p)
        l:down(346,-20,"LeftButton",u.markToggle)
        l:cursor(427,216)
        w:advance(.45)
        local v=g.app.net.remote.preview
        assert(v and v.op=="M" and v.id==3 and v.x==427)
        eq(p.tokens[3].x,303)
        l:up(360,135)
        w:advance(1.5)
        matches(p)
        eq(#p.tokens,3)
        eq(p.tokens[3].anchor,1)
        eq(u.canvas.markers[3].icon:GetWidth(),18)
        eq(u.canvas.markers[2].icon:GetWidth(),26)
        eq(u.canvas.markers[1].icon:GetWidth(),32)
        local viewer=g.app.window
        assert(not viewer.markToggle:IsVisible())
        local peer=a.app.window
        peer.markToggle:click()
        a:drag(302,24,418,202,.2,peer.markButtons[8])
        w:advance(1.4)
        a:drag(390,-24,470,237,.3,peer.markToggle)
        w:advance(2.5)
        p=l.app.plan.pages[1]
        matches(p)
        eq(#p.tokens,4)
        eq(B.findMark(p,"H"),4)
        eq(p.tokens[4].x,470)
        eq(p.tokens[4].y,237)
        eq(peer.markToggle.token.kind,"H")
        eq(u.markToggle.token.kind,"C","an assistant's last selected marker belongs to that assistant")
        local before=l.app:storedBody()
        l:drag(360,-20,750,150,.22,u.markToggle)
        eq(before,l.app:storedBody())
        assert(not u.pick and not u.gesture and not u.markCover:IsVisible())
    end)

    test("all eight raid markers support click, drag from the tray and drag from the main toolbar",function()
        local w=World.new(1,"SOLO")
        local c=w:add(1)
        local u=c:cmd("map")
        for i=1,8 do
            c:down(320,-17,"LeftButton",u.markToggle)
            c:up(320,-17)
            assert(not u.pick)
            u.markToggle:click()
            assert(u.markTray:IsVisible())
            c:drag(300,19,65+i*66,245,.12,u.markButtons[i])
            local kind=string.char(64+i)
            eq(u.markToggle.token.kind,kind)
            eq(u.markToggle.image.texture,u.markButtons[i].image.texture)
            c:drag(340,-13,66+i*66,298,.12,u.markToggle)
            local p=c.app.plan.pages[1]
            eq(#p.tokens,i+1)
            eq(p.tokens[i+1].kind,kind)
            eq(p.tokens[i+1].y,298)
            assert(not u.pick and not u.markCover:IsVisible())
        end
    end)

    test("forty class icons have smaller frames, readable separate labels and full names on hover",function()
        local w=World.new(40,"RAID")
        local c=w:add(1)
        local u=c:cmd("map")
        local B=c.EC.Board
        c.app:edit(function(_,page)
            page.tokens[1].y=58
            for i,m in ipairs(w.roster) do
                page.tokens[i+1]={kind="p",x=62+(i-1)%8*82,y=112+math.floor((i-1)/8)*55,name=m.full,class=m.class}
            end
        end)
        local p=c.app.plan.pages[1]
        local before=c.app:storedBody()
        local abbreviated=0
        for i=2,41 do
            local f,t=u.canvas.markers[i],p.tokens[i]
            eq(f.edge:GetWidth(),22)
            eq(f.icon:GetWidth(),18)
            eq(f.ecName,t.name)
            eq(B.hitToken(p,t.x,t.y),i)
            assert(f.text:GetUnboundedStringWidth()<=f.text:GetWidth()+.1)
            if (i-2)%8>0 then
                local prev=u.canvas.markers[i-1]
                assert(prev.ecX+prev.ecLeft+prev.ecWidth<f.ecX+f.ecLeft)
            end
            if f.ecShortName then
                abbreviated=abbreviated+1
                c:cursor(t.x,t.y)
                u:track()
                eq(u.hoveredEnemy,t.name)
            end
        end
        assert(abbreviated>0)
        eq(c.app:storedBody(),before)
        local shift=B.copy(p)
        shift.tokens[41].x,shift.tokens[41].y=shift.tokens[2].x,shift.tokens[2].y-22
        eq(B.hitToken(shift,shift.tokens[2].x,shift.tokens[2].y),2)
        shift.tokens[41].y=shift.tokens[2].y-10
        eq(B.hitToken(shift,shift.tokens[2].x,shift.tokens[2].y),2)
        u.canvas.highlight=true
        u.canvas:draw(p)
        eq(u.canvas.markers[2].text:GetText(),"You")
        eq(u.canvas.markers[2].halo:GetWidth(),25)
    end)
end
