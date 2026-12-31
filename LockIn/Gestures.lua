local _, EC = ...
local B, Win = EC.Board, EC.Window
local DOUBLE_CLICK = .4

-- Motion stays separate from the saved page. A release commits a single undo
-- step, including an attached raid mark or a change to an existing arrow.
local function currentPage(self)
    local plan=self.app.plan
    return plan.pages[plan.active]
end

local function hover(self,id,token)
    local erase=self.tool=="Erase"
    if self.hoveredArrow~=id or self.hoveredToken~=token or ((id or token) and self.hoverErase~=erase) then
        self.hoveredArrow,self.hoveredToken,self.hoverErase=id,token,erase
        self.canvas:hoverArrow(id,erase,token)
    end
end

local function enemy(self,name)
    if self.hoveredEnemy~=name then self:enemyHover(name) end
end

function Win:cancel()
    self.pingArmed,self.pingHint=nil,nil
    EC.Resize.clear(self)
    EC.Danger.cursor(self)
    EC.Selection.clear(self)
    self.iconTap=nil
    self.gesture,self.pick,self.localPreview,self.arrowStart=nil,nil,nil,nil
    self.hoverX,self.hoverY,self.hoverPage,self.hoverPreview=nil,nil,nil,nil
    enemy(self,nil)
    EC.AbilityHover.marker(self,nil)
    hover(self,nil)
    self.app.net:preview(nil)
end

-- A briefing row is a drag source only. A plain icon click must still
-- follow its guide link, and must never arm a placement on the next tap.
function Win:startSpell(button,row)
    if self.inlineCurrent then self.inlineInput:ClearFocus() end
    if not self.app:editable() or self.activeInput or self.mode~="map" or self.inspect
        or not row:IsVisible() or not button:IsVisible() then return end
    local page=currentPage(self)
    local id=page.boss==row.boss and B.spellID(page.boss,row.title)
    if not id then return end
    local x,y=self:cursor()
    self:menuHide()
    self:cancel()
    self.gesture={page=page,sx=x,sy=y,palette=true,spellButton=button,spellRow=row,
        spellTitle=row.title,source={kind="s",spell=id}}
    self:refresh()
end

function Win:startPick(token,markShortcut)
    if not self.app:editable() then return end
    if self.inlineCurrent then self.inlineInput:ClearFocus() end
    self:menuHide()
    local toggle=self.pick and self.pick.kind==token.kind and self.pick.name==token.name
        and self.pick.enemy==token.enemy
    self:cancel()
    if B.isMark(token.kind) and self.markToggle then
        self.markToggle.token=token
        EC.UI.icon(self.markToggle.image,token)
        self.markToggle.tipDetail="Drag "..B.kinds[token.kind][1].." or click to choose a marker."
    end
    self.tool,self.pick="Move",token
    local x,y=self:cursor()
    self.gesture={page=currentPage(self),source=token,palette=true,toggle=toggle or markShortcut,sx=x,sy=y}
    self:refresh()
end

local function arrowTail(page,x,y,id)
    if id and page.tokens[id].kind~="l" then
        local ax,ay=B.tokenPoint(page,id)
        return ax,ay,id
    end
    local ax,ay=B.point(x,y)
    return ax,ay,0
end

function Win:press(key)
    local previous=self.iconTap
    self.iconTap=nil
    if self.activeInput or not self.app:editable() or (key~="LeftButton" and key~="RightButton") then return end
    local x,y,inside=self:cursor()
    if not inside then return end
    -- Ping mode stays selected for repeated clicks. Alt-click temporarily
    -- bypasses the current tool, even over a marker with Erase selected.
    if self.pingArmed or (key=="LeftButton" and IsAltKeyDown() and
        (self.app.net.out or self.app.net.remote)) then
        if key=="RightButton" then
            self:cancel()
            self:refresh()
        elseif EC.Reactions.ping(self.app,x,y) then
            if self.pingHint then self.pingHint=nil self:boardFeedback() end
        else
            if not self.app.net.out then self:message("Only the presenter can ping.")
            elseif self.app:sharingPaused() then self:message("Pings are paused.")
            else self:message("Ping unavailable. Check the live session.") end
        end
        return
    end
    local page=currentPage(self)
    if not self.gesture and not self.pick then
        if self.tool=="Danger" then return EC.Danger.press(self,page,key,x,y) end
        if self.tool=="Move" and EC.Resize.press(self,page,key,x,y) then
            enemy(self,nil)
            EC.AbilityHover.marker(self,nil)
            return
        end
    end
    -- Cancel an unfinished action before treating a right-click as erasure.
    -- In particular, don't delete the unit under a pending palette drop.
    if key=="RightButton" and (self.pick or self.gesture or self.arrowStart or self.selection) then
        self:cancel()
        self:refresh()
        return
    end
    local id=self.canvas:hitToken(page,x,y)
    if key=="RightButton" or self.tool=="Erase" then
        self.app:edit(function(_,p)
            if not B.erase(p,x,y,id) then EC.Danger.erase(p,x,y) end
        end)
        return
    end
    EC.AbilityHover.marker(self,nil)
    if self.tool=="Move" and not self.pick and EC.Selection.press(self,page,x,y,id) then
        enemy(self,nil)
        hover(self,nil,nil)
        self:track()
        return
    end
    local g={page=page,sx=x,sy=y}
    if self.pick then
        g.source=self.pick
    elseif self.tool=="Arrow" then
        if #page.arrows>=B.MAX_ARROWS then
            self:message("This phase has reached its arrow limit.")
            return
        end
        g.arrow=true
        local start=self.arrowStart
        if start and start.page==page then
            g.secondTap=true
            g.x,g.y,g.anchor=start.x,start.y,start.anchor
        else
            g.x,g.y,g.anchor=arrowTail(page,x,y,id)
        end
        self.arrowStart=nil
    elseif id then
        g.id,g.token=id,page.tokens[id]
        g.x,g.y=B.tokenPoint(page,id)
        if self.tool=="Move" and g.token.kind~="l" then
            g.down=GetTime()
            g.lastClick=previous and previous.page==page and previous.id==id
                and previous.token==g.token and B.distance2(x,y,previous.x,previous.y)<=6^2
                and previous.time
        end
    else
        g.line,g.handle=B.hitArrow(page,x,y)
        if not g.line then return end
        local a=page.arrows[g.line]
        g.x,g.y=B.origin(page,a)
        g.tx,g.ty,g.anchor=a.tx,a.ty,a.anchor
        -- A tip drawn against another unit stops short of the stored endpoint.
        -- When grabbed, keep that visible tip under the pointer.
        if g.handle=="end" then
            local _,_,tx,ty=B.arrowSpan(page,a)
            if tx and B.distance2(tx,ty,a.tx,a.ty)>1 then g.tx,g.ty=x,y end
        end
    end
    self.gesture=g
    enemy(self,nil)
    hover(self,g.line,g.id)
    self:track()
end

local function place(g,x,y)
    local page,source=g.page,g.source
    local id
    if source.kind=="p" then id=B.findPlayer(page,source.name)
    elseif B.isMark(source.kind) then id=B.findMark(page,source.kind) end
    x,y=B.point(x,y,true)
    if id then return {op="M",id=id,x=x,y=y} end
    if #page.tokens>=B.MAX_TOKENS then g.full=true return end
    return {op="N",kind=source.kind,x=x,y=y,name=source.name,class=source.class,enemy=source.enemy,spell=source.spell,
            text=source.kind=="l" and "Label" or nil}
end

local function adjust(g,dx,dy)
    local x,y,tx,ty,anchor=g.x,g.y,g.tx,g.ty,g.anchor
    if g.handle=="start" then
        if anchor>0 then x,y=B.point(g.sx+dx,g.sy+dy)
        else x,y=B.point(x+dx,y+dy) end
        anchor=0
    elseif g.handle=="end" then
        tx,ty=B.point(tx+dx,ty+dy)
    else
        -- Keep the original direction and length at the board edges.
        dx=B.clamp(math.floor(dx+.5),3-math.min(x,tx),B.W-3-math.max(x,tx))
        dy=B.clamp(math.floor(dy+.5),3-math.min(y,ty),B.H-3-math.max(y,ty))
        x,y,tx,ty,anchor=x+dx,y+dy,tx+dx,ty+dy,0
    end
    if B.distance2(x,y,tx,ty)<(anchor>0 and 30 or 12)^2 then return end
    return {op="A",id=g.line,x=x,y=y,tx=tx,ty=ty,anchor=anchor}
end

local function drawArrow(g,x,y)
    local tx,ty=B.point(x,y)
    return {op="A",x=g.x,y=g.y,anchor=g.anchor,tx=tx,ty=ty}
end

local function show(self,page,v)
    self.localPreview=v
    self.canvas:show(page,v,false,GetTime())
    if v and v.op=="N" and v.kind=="l" then
        -- A placeholder helps position the local input. Only its saved text
        -- belongs in the presentation.
        v=nil
    elseif v and v.op=="A" and not v.id then
        local length=v.anchor>0 and 44 or 12
        if B.distance2(v.x,v.y,v.tx,v.ty)<length*length then v=nil end
    end
    self.app.net:preview(v)
end

local function idle(self,page,x,y,inside,readOnly)
    -- Followers can identify a portrait even as the leader drags it under a
    -- stationary pointer. Always hit-test the page and motion actually drawn.
    local v=readOnly and self.canvas.current or nil
    if v and v.op=="A" then v=nil end
    if self.hoverX==x and self.hoverY==y and self.hoverPage==page and self.hoverPreview==v
        and not (v and self.canvas.tween) then return end
    self.hoverX,self.hoverY,self.hoverPage,self.hoverPreview=x,y,page,v
    if not readOnly and self.tool=="Danger" and not self.pick then
        EC.Danger.cursor(self,inside and x or nil,y)
        return
    end
    local start=not readOnly and self.arrowStart
    if start then
        if not inside then x,y=start.x,start.y end
        show(self,page,drawArrow(start,x,y))
        return
    end
    local id=inside and not self.pick and self.canvas:hitToken(page,x,y,v) or nil
    if not readOnly and not self.pick and self.tool=="Move" and EC.Resize.hover(self,page,x,y,inside,id) then
        EC.AbilityHover.marker(self,nil)
        hover(self,nil,nil)
        return enemy(self,nil)
    end
    local token=id and (page.tokens[id] or v)
    EC.AbilityHover.marker(self,token and token.kind=="s" and page.tokens[id] and id or nil)
    local name
    if page.boss and token and token.kind=="b" then
        -- A custom callout must not hide which encounter portrait this is.
        name=EC.Portraits.name(page.boss,page.phase,B.enemyID(page,id,v))
    elseif token and token.alias then
        local marker=self.canvas.markers[id]
        if marker and marker.ecAliasClipped or B.labelWidth(token.alias)>130 then name=token.alias end
    elseif token and token.kind=="p" then
        local marker=self.canvas.markers[id]
        if marker and marker.ecShortName then name=token.name end
    elseif token and token.kind=="a" then name="Adds" end
    enemy(self,name)
    if readOnly then return end
    if inside and not self.pick and (self.tool=="Move" or self.tool=="Erase") then
        local line=not id and B.hitArrow(page,x,y) or nil
        hover(self,line,id)
    else hover(self,nil) end
end

function Win:track()
    if self.pingArmed then return end
    local g=self.gesture
    if not self.app:editable() then
        local page=self.canvas.page
        if not page then
            self.hoverPage,self.hoverPreview=nil,nil
            EC.AbilityHover.marker(self,nil)
            return enemy(self,nil)
        end
        local x,y,inside=self:cursor()
        return idle(self,page,x,y,inside,true)
    end
    local page=currentPage(self)
    if self.tool=="Danger" and not self.activeInput then EC.Selection.watchEscape(self) end
    if (g and (g.page~=page or g.id and g.token~=page.tokens[g.id]))
        or (g and g.spellButton and (not g.spellButton:IsVisible() or not g.spellRow:IsVisible()
            or g.spellRow.boss~=page.boss or g.spellRow.title~=g.spellTitle))
        or (self.arrowStart and self.arrowStart.page~=page) then
        self:cancel()
        self:refresh()
        return
    end
    local x,y,inside=self:cursor()
    if not g then return idle(self,page,x,y,inside) end
    if g.rawX==x and g.rawY==y then return end
    g.rawX,g.rawY,g.inside=x,y,inside
    local dx,dy=x-g.sx,y-g.sy
    if dx*dx+dy*dy>9 then g.moved=true end
    if g.resize then return EC.Resize.track(self,g,x,y) end
    if g.paint then return EC.Danger.track(self,g,x,y) end
    if g.box or g.group then return EC.Selection.track(self,g,x,y) end
    if g.palette and not g.moved then return end
    if g.spellButton and not g.spellButton.spellDragged then
        g.spellButton.spellDragged=true
        EC.AbilityHover.clear(self)
    end
    local v
    if inside then
        if g.source then v=place(g,x,y)
        elseif g.arrow then
            -- A click on a caption can be several units away from its icon.
            -- Keep the tip at the icon until the pointer actually moves.
            if not g.moved and not g.secondTap then x,y=g.x,g.y end
            v=drawArrow(g,x,y)
        elseif g.line then
            if g.moved then v=adjust(g,dx,dy) end
        elseif g.moved or (not g.token.anchor and g.token.kind~="l") then
            -- Start live motion at the first pixel. Small movement on a tap
            -- is discarded on release and never becomes a saved edit.
            local tx,ty=B.point(g.x+dx,g.y+dy,true)
            if tx~=g.x or ty~=g.y then v={op="M",id=g.id,x=tx,y=ty} end
        end
    end
    show(self,page,v)
end

function Win:release()
    if not self.gesture then return end
    if not self.app:editable() then self:cancel() self:refresh() return end
    self:track()
    local g,v=self.gesture,self.localPreview
    if not g then return end
    self.gesture,self.localPreview=nil,nil
    self.pick=nil
    if g.resize then return EC.Resize.release(self,g,v) end
    if g.box or g.group then return EC.Selection.release(self,g,v) end
    if g.palette and not g.moved then
        if not g.toggle and not g.spellButton then self.pick=g.source end
        self:refresh()
        return
    end
    if g.arrow and v then
        local length=v.anchor>0 and 30 or 12
        if B.distance2(v.x,v.y,v.tx,v.ty)<length*length then
            -- A tap plants the tail. The next click supplies the tip.
            self.arrowStart={page=g.page,x=g.x,y=g.y,anchor=g.anchor}
            self.hoverX,self.hoverY=nil,nil
            show(self,g.page,drawArrow(g,g.x,g.y))
            self:labels()
            return
        end
    end
    -- Wait for release before treating the second press as a double-click.
    -- A quick second press can still turn into a drag.
    if g.id and not g.moved then
        self:cancel()
        self:refresh()
        if not g.inside or self.canvas:hitToken(g.page,g.rawX,g.rawY)~=g.id then return end
        local now=GetTime()
        if g.token.kind=="l" then
            self:editLabel(g.x,g.y,g.id)
        elseif g.down and now-g.down<=DOUBLE_CLICK then
            if g.lastClick and now-g.lastClick<=DOUBLE_CLICK then self:editIcon(g.id)
            else
                self.iconTap={page=g.page,id=g.id,token=g.token,x=g.rawX,y=g.rawY,time=now}
                EC.Resize.focus(self,g.page,g.id)
            end
        end
    elseif v and v.op=="N" and v.kind=="l" then
        self:cancel()
        self:refresh()
        self:editLabel(v.x,v.y)
    elseif v then
        if g.spellButton then self.tool="Move" end
        self.app:edit(function(_,page) B.finish(page,v) end)
    else
        self:cancel()
        if g.full then self:message("This phase has reached its marker limit.") end
        self:refresh()
    end
end
