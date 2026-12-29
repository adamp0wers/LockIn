return function(World,test,eq)
    local function setup()
        local c=World.new(1,"SOLO"):add(1)
        return c,c:cmd("map").canvas,c.EC.Board
    end

    local function rect(B,canvas,i)
        local f=canvas.markers[i]
        local page,v=canvas.page,canvas.current
        local x,y=B.tokenPoint(page,i,v)
        local l,t,w,h=B.aliasRect(page,i,v,x,y)
        eq(f.ecLeft,l-x+17)
        eq(f.ecTop,t-y+17)
        eq(f.ecWidth,w)
        eq(f.ecHeight,h)
        assert(l>=2 and t>=2 and l+w<=B.W-2 and t+h<=B.H-2)
        assert(f.text:IsShown() and f.text:GetUnboundedStringWidth()<=f.text:GetWidth())
        eq(B.hitToken(page,l+w/2,t+h/2,v),i)
        return l,t,w,h
    end

    test("starter boss captions identify each portrait and leave neighboring portraits readable",function()
        local c,canvas,B=setup()
        local function check(boss,small)
            local page=c.app:starter(boss,small).pages[1]
            canvas:draw(page)
            assert(#page.tokens>0)
            for i,t in ipairs(page.tokens) do
                local f=canvas.markers[i]
                local name=B.iconDefault(page,i)
                if boss==13 then eq(name,"The Wild King") end
                eq(f.ecBossName,name)
                eq(t.alias,nil)
                local l,top,w,h=rect(B,canvas,i)
                assert(top>t.y and w<=90 and f.text.fontSize==11)
                if f.ecBossClipped then
                    local prefix=assert(f.text:GetText():match("^(.+)…$"))
                    eq(name:sub(1,#prefix),prefix)
                else eq(f.text:GetText(),name) end
                for j,other in ipairs(page.tokens) do
                    if j~=i then
                        local a,b,u,v=B.aliasRect(page,j,nil,other.x,other.y)
                        assert(l+w<=a or l>=a+u or top+h<=b or top>=b+v)
                        assert(l+w<=other.x-17 or l>=other.x+17 or top+h<=other.y-17 or top>=other.y+17)
                    end
                end
            end
        end
        for boss,room in ipairs(c.EC.Hyjal.roomPlans) do
            check(boss,false)
            if room.small then check(boss,true) end
        end
        local page=c.app:starter(11,true).pages[1]
        page.tokens[1].alias="First interruption"
        canvas:draw(page)
        local left,_,width=rect(B,canvas,1)
        local other=rect(B,canvas,2)
        assert(left+width<other,"a custom name overlaps the next council member")
    end)

    test("Ala'ro keeps a friendly rim on placement, rename and motion without leaking to other icons",function()
        local c,canvas,B=setup()
        local page=B.empty(1,9,1)
        local v={op="N",kind="b",enemy=4,x=205,y=115}
        canvas:draw(page,v)
        local f=canvas.markers[1]
        eq(f.text:GetText(),"Ala'ro")
        assert(f.ecFriendly and f.border.color[2]>f.border.color[1])
        rect(B,canvas,1)
        assert(B.finish(page,v))
        page.tokens[1].alias="Protect"
        canvas:draw(page,{op="M",id=1,x=701,y=366})
        eq(f.text:GetText(),"Protect")
        eq(f.ecBossName,"Ala'ro")
        eq(f.border.color[2],c.EC.UI.c.friendlyRim[2])
        rect(B,canvas,1)
        page.tokens[1].alias=nil
        page.tokens[1].enemy=3
        canvas:draw(page)
        assert(not f.ecFriendly and f.border.color[2]<f.border.color[1])
        eq(f.ecBossName,"Huntress Aelandra")
        local generic=B.empty()
        generic.tokens[1]={kind="b",x=205,y=115}
        canvas:draw(generic)
        assert(not f.text:IsShown() and not f.border:IsShown() and not f.ecBossName)
    end)

    test("an unavailable friendly portrait uses the client bear icon and recovers when the model loads",function()
        local c,canvas=setup()
        local win=c.app.window
        c.env.SetPortraitTextureFromCreatureDisplayID=function() return false end
        win:navigate("map",9,false)
        local mark=canvas.markers[3]
        local tool=win.enemies[4].image
        assert(mark.ecFriendly and mark.icon.texture:find("Ability_Hunter_Pet_Bear",1,true))
        eq(tool.texture,mark.icon.texture)
        c.env.SetPortraitTextureFromCreatureDisplayID=function(t,face) t:SetTexture("model/"..face) end
        c.EC.Portraits.revision=c.EC.Portraits.revision+1
        win:refreshPortraits()
        canvas:draw(canvas.page)
        eq(tool.texture,"model/136173")
        eq(mark.icon.texture,tool.texture)
        assert(mark.ecFriendly and mark.ecHasPortrait)
    end)

    test("moving a marked boss keeps its caption, skull and arrow handles separate at map edges",function()
        local _,canvas,B=setup()
        local page=B.empty(1,12,1)
        page.tokens={{kind="b",x=360,y=200},{kind="H",anchor=1,x=360,y=169}}
        for _,x in ipairs({19,360,701}) do
            for _,y in ipairs({19,35,180,366}) do
                local v={op="M",id=1,x=x,y=y}
                canvas:draw(page,v)
                local l,t,w,h=rect(B,canvas,1)
                local mx,my=B.tokenPoint(page,2,v)
                eq(B.hitToken(page,mx,my,v),2)
                assert(my+15<=t or my-15>=t+h or mx+15<=l or mx-15>=l+w)
                local tx,ty=x,y+150
                if t<y or ty>B.H-3 then tx,ty=x+(x<360 and 150 or -150),y end
                local ax,ay=B.arrowSpan(page,{anchor=1,tx=tx,ty=ty},v)
                assert(ax and ay)
                eq(B.hitToken(page,ax,ay,v),nil)
            end
        end
    end)

    test("double-clicking a shortened caption edits its full name and clearing restores the default",function()
        local c,canvas,B=setup()
        local u=c.app.window
        u:navigate("map",12)
        local f=canvas.markers[1]
        local name=B.iconDefault(canvas.page,1)
        assert(f.ecBossClipped and f.text:GetText()~=name)
        local function edit(original,replacement)
            local l,t,w,h=rect(B,canvas,1)
            for _=1,2 do
                c:down(l+w/2,t+h/2)
                c:up(l+w/2,t+h/2)
            end
            eq(u.activeInput,u.input)
            eq(u.input:GetText(),original)
            u.input:SetText(replacement)
            u.input:invoke("OnEnterPressed")
        end
        edit(name,"North")
        eq(f.text:GetText(),"North")
        local wide=string.rep("東",20)
        -- The fixture normally models half-width glyphs for every script.
        local measure=f.text.GetUnboundedStringWidth
        function f.text:GetUnboundedStringWidth()
            if self:GetText():find("東",1,true) then return B.textLength(self:GetText())*self.fontSize end
            return measure(self)
        end
        edit("North",wide)
        assert(f.ecAliasClipped and B.validLabel(f.text:GetText()) and f.text:GetText():match("…$"))
        edit(wide,"")
        eq(canvas.page.tokens[1].alias,nil)
        eq(f.ecBossName,name)
        assert(f.ecBossClipped and not f.ecAliasClipped)
    end)
end
