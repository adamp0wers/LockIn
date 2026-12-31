-- Both clients run the actual Lua files from the release. Only the preview
-- fixture uses Fengari and the drawing bridge below.
local js=require("js")
local Widget=World.Widget
local function changed(w)
    local c=w.owner
    c.dirty=c.dirty or {}
    c.dirty[w.order]=w
    -- Paging and filtering can rebind a visible row without changing its frame.
    if w.parent and (w.parent.caption==w or w.parent.nameText==w
            or w.parent.mouse and w.parent.scripts.OnEnter) then
        c.dirty[w.parent.order]=w.parent
    end
end

local function unchanged(w,key,...)
    local value=select(1,...)
    if key=="SetText" then return w.kind~="EditBox" and w.text==value end
    if key=="Show" then return w.shown end
    if key=="Hide" then return not w.shown end
    if key=="SetShown" then return w.shown==not not value end
    if key=="SetEnabled" then return w.enabled==value end
    if key=="SetAlpha" then return w.alpha==value end
    if key=="SetTextColor" or key=="SetColorTexture" then
        local r,g,b,a=...
        local c=w.color
        return c and c[1]==r and c[2]==g and c[3]==b and c[4]==a
    end
end

for name,func in pairs(Widget) do
    if type(func)=="function" and (name:match("^Set") or name=="ClearAllPoints"
        or name=="Hide" or name=="Show" or name=="HighlightText" or name=="ClearFocus"
        or name=="EnableMouse" or name=="EnableMouseWheel") then
        local key,original=name,func
        Widget[name]=function(self,...)
            if unchanged(self,key,...) then return end
            changed(self)
            return original(self,...)
        end
    end
end

local blank={}
local function serif(r)
    return r.ecSerif or (r.font~=nil and r.font==r.owner.env.MORPHEUS_FONT)
end

local function flush(c)
    if not c.dirty then return end
    local win=c.app.window
    for _,r in pairs(c.dirty) do
        local a,b=r.anchors[1] or blank,r.anchors[2] or blank
        local color,vertex=r.color or blank,r.vertex or blank
        local uv=r.uv or blank
        local x1,x2,y1,y2=uv[1],uv[2],uv[3],uv[4]
        if uv[5] then x2,y1=uv[5],uv[2] end
        local action
        if r.scripts.OnMouseDown and (r.kind=="Button" or r.mouse) then
            action="pick"
        elseif r.kind=="Button" then action="button"
        elseif r.kind=="EditBox" then action="input"
        elseif r.mouse and (r.scripts.OnEnter or r.scripts.OnLeave) then action="hover"
        elseif r.mouse then action="block" end
        if not r.enabled and r.motionWhileDisabled then action="hover" end
        if win then
            if win.canvas and win.canvas.surface==r then action="surface" end
            if win.frame==r then action="window" end
        end
        local name=r.ecName or r.caption and r.caption.text or r.name
        if r.kind=="EditBox" and not r.ecInline and not r.ecSearch and win and win.dialogTitle then name=win.dialogTitle:GetText() end
        if r.token and r.token.kind then
            local kind=c.EC.Board.kinds[r.token.kind]
            name=r.ecName or r.token.name or (kind and kind[1]) or name
        end
        js.global:ecNode(c.id,r.order,r.parent and r.parent.order,r.kind,r.layer,r.level,r.sub,
            r.shown,r.enabled,r.alpha,r.width,r.height,r.scale,
            a[1],a[2] and a[2].order,a[3],a[4],a[5],b[4],b[5],
            r.x1,r.y1,r.x2,r.y2,r.thickness,color[1],color[2],color[3],color[4],
            type(r.text)=="string" and r.text,r.fontSize,r.align,r.texture,action,name,
            serif(r),r.ecBold,r.valign,r.wrap,r.spacing,r.maxLines,r.wheel and r.scripts.OnMouseWheel~=nil,
            x1,x2,y1,y2,r.rotation,vertex[1],vertex[2],vertex[3],vertex[4],
            r.scripts.OnEnter~=nil or r.scripts.OnLeave~=nil,r.shadow and r.shadow[4] or 0)
        if r.kind=="EditBox" then
            local insets,sel=r.insets or blank,r.selection or blank
            js.global:ecInput(c.id,r.order,r.multiline,r.maxLetters,r.maxBytes,r:HasFocus(),
                sel[1],sel[2],r.selectionVersion,insets[1],insets[2],insets[3],insets[4],
                r.scripts.OnEnterPressed~=nil,r.ecInline==true)
        end
    end
    if win then
        local plan,page,phase=c.app:display()
        if win.inspect and not win.editing then
            plan=win.inspect
            phase=plan.active
            page=plan.pages[phase]
        end
        local onBoard=win.mode=="map" or win.mode=="generic"
        local i,small=win.boss,win.small
        if onBoard then i,small=plan and plan.boss,plan and plan.small else page,phase=nil,nil end
        local hyjal=c.EC.Hyjal
        local boss=hyjal and i and hyjal.encounters[i]
        local room=hyjal and i and hyjal.roomPlans[i]
        local views=room and (small and room.small or room.views)
        local view=views and views[phase]
        local roles={}
        for _,t in ipairs(page and page.tokens or blank) do roles[t.kind]=true end
        local name=boss and boss.n or "Custom board"
        local custom=phase and plan and plan.phaseNames and plan.phaseNames[phase]
        local subtitle=custom and custom~="" and custom or view and view[1] or phase and "Phase "..phase or ""
        local covered=not page or (win.drop and win.drop:IsVisible()) or (win.markCover and win.markCover:IsVisible())
            or (win.rosterPanel and win.rosterPanel:IsVisible()) or (win.modal and win.modal:IsVisible())
        local launcher=c.app.launcher
        local panel,button=launcher.fallback,launcher.button
        local options=panel and panel:IsVisible() and panel.order
        js.global:ecState(c.id,win.mode or "map",name,subtitle,roles.t,roles.h,roles.d,
            i,phase,small,c.app.net.out~=nil,c.app.net.locked,covered,options,
            button:IsVisible() and button.icon.order,c.app.db.scale,win.positions and win.positions.count or 0,
            button.reminder,c.env.UnitIsGroupAssistant("player"),win.editing,
            c.id==c.w.leader,c.w.roster[c.id].full)
    end
    c.dirty=nil
end

local w=World.new(2,"RAID")
w.latency=.075
w.measure=function(r,text)
    return js.global:ecMeasure(text,r.fontSize or 12,serif(r),r.ecBold)
end
local leader=w:add(1,nil,{1760,1300})
local viewer=w:add(2,nil,{1760,1300})
-- Optional URL fixture for joining a partially cleared raid. The numbers
-- in the link are picker positions. Each client gets only the game APIs.
local function raidVisit(value)
    for _,c in ipairs(w.clients) do
        local raid=c.EC.Catalog.raids[1]
        if value~="" then
            local killed={}
            for slot in value:gmatch("%d+") do
                local item=raid.items[tonumber(slot)]
                if item then killed[item.encounterID]=true end
            end
            c.env.GetInstanceInfo=function() return raid.name,"raid",242,"20 Player",20,0,nil,raid.mapID end
            c.env.C_RaidLocks={IsEncounterComplete=function(map,id,diff)
                return map==raid.mapID and diff==242 and killed[id]==true
            end}
        else
            c.env.GetInstanceInfo,c.env.C_RaidLocks=nil,nil
        end
        c:event("UPDATE_INSTANCE_INFO")
    end
end
-- Model the native event stream on the two offline clients only. The actual
-- addon never answers a player's ready check, even when a map auto-opens.
local checkEnd
local function finishCheck(answer)
    if not checkEnd then return end
    if answer~=nil then w:notify("READY_CHECK_CONFIRM","raid"..viewer.id,answer) end
    checkEnd=nil
    w:notify("READY_CHECK_FINISHED",false)
    js.global:ecCheck(false)
end
-- Provide only the minimap in this preview. Launcher.install is idempotent
-- and picks up the newly available minimap after PLAYER_LOGIN. With no
-- Blizzard Settings API, the addon's own standalone panel handles options.
for _,c in ipairs(w.clients) do
    -- Keep the pointer event's user activation for the browser clipboard.
    local client=c.id
    c.EC.MapCopy.preview=function() js.global:ecCopyBoard(client) end
    c.env.GetReadyCheckTimeLeft=function() return checkEnd and math.max(0,checkEnd-w.now) or 0 end
    c.env.C_PartyInfo={DoReadyCheck=function()
        if c~=leader then return end
        checkEnd=w.now+30
        w:notify("READY_CHECK",w.roster[leader.id].full,30)
        js.global:ecCheck(true)
    end}
    -- Two synthetic clients exercise the normal client API and crop math.
    -- No simulator coordinates or pre-set landmarks belong to the addon.
    local mock={north=3000,west=5000,z=36,instance=2981}
    c.EC.ArenaPosition.origins={}
    for boss=1,#c.EC.Hyjal.encounters do
        c.EC.ArenaPosition.origins[boss]=c.EC.ArenaPosition.calibrate(boss,mock,360,200)
    end
    c.EC.ArenaPosition.preview=true
    c.app.hidePositions=true
    c.env.UnitPosition=function(unit)
        local i=unit=="player" and c.id or tonumber(unit:match("^raid(%d+)$"))
        if w.encounter or not i or not w.roster[i] then return end
        local orbit=w.now*.45+i
        local north=mock.north+(i==1 and 4 or -9)+math.cos(orbit)*2.25
        local west=mock.west+(i==1 and 15 or -15)+math.sin(orbit)*2.25
        return north,west,mock.z,mock.instance
    end
    c.env.C_Spell={GetSpellTexture=function(id)
        return spellTextures[id],spellTextures[id]
    end}
    c.env.SetPortraitTextureFromCreatureDisplayID=function(texture,display)
        texture:SetTexture("Portrait/"..display)
    end
    local map=c.env.CreateFrame("Frame","Minimap",c.env.UIParent)
    map:SetSize(140,140)
    map:SetPoint("TOPRIGHT",c.env.UIParent,"TOPRIGHT",-20,-20)
    c.EC.Launcher.install(c.app)
    -- The toolbar animates the rings and icon without repainting the board.
    c.app.launcher.button.pulse:SetScript("OnUpdate",nil)
    c.app.launcher.button.hoverPulse:SetScript("OnUpdate",nil)
end
local browseSetup=js.global.location.hash=="#setup"
if browseSetup then
    leader:cmd("map")
    viewer:cmd("map")
    w:advance(3)
else
    leader:cmd("map").action:click()
    w:advance(1.2)
end
-- The comparison link shows a decline alongside a positive answer. Both
-- clients see the same results through the real addon transport.
local compareRoster=js.global.location.hash=="#roster"
if not browseSetup then finishCheck(not compareRoster) end
leader.app.readyNextAt=nil
if compareRoster then
    w:advance(1.5)
    for _,c in ipairs(w.clients) do c.app.window.viewers:click() end
end
for _,c in ipairs(w.clients) do
    for _,r in ipairs(c.widgets) do changed(r) end
    flush(c)
end

local function hover(c,btn)
    if c.over==btn then return end
    if c.over then c.over:invoke("OnLeave") end
    c.over=btn
    if btn and btn:IsVisible() then btn:invoke("OnEnter") end
end

return function(_,event,id,x,y,key,widgetID,alt,shift)
    local c=w.clients[id]
    local win=c.app.window
    local btn=c.widgets[widgetID]
    if event=="tick" then
        w:advance(x,.12)
        if checkEnd and (not leader.app.net.out or w.now>=checkEnd) then finishCheck(nil) end
    elseif event=="readyReply" then
        finishCheck(key=="ready")
    elseif event=="assistant" then
        -- Only the simulated roster changes. Permission checks and editing
        -- still go through the addon's normal group events and live messages.
        w:assistant(viewer.id,x==1)
        changed(viewer.app.window.frame)
    elseif event=="handoff" then
        -- Preserve both clients, their local preferences and in-flight packets.
        -- The live addon handles resuming the presentation on the new leader.
        finishCheck(nil)
        leader,viewer=viewer,leader
        w.leader=leader.id
        w.roster[leader.id].assistant=false
        w:notify("PARTY_LEADER_CHANGED")
        w:notify("GROUP_ROSTER_UPDATE")
        changed(leader.app.window.frame)
        changed(viewer.app.window.frame)
    elseif event=="visit" then
        raidVisit(key)
    elseif event=="picker" and win and win.mode=="map" then
        c.EC.Picker.open(win,key)
    elseif event=="openBoss" and c==leader and win and c.EC.Hyjal.encounters[x] then
        -- JS passes a floating-point number. The Lua 5.3 browser runtime
        -- would stringify an integral float as "13.0" in the presence key.
        win:navigate("map",math.floor(x))
        w:advance(1.2)
    elseif event=="minimap" then
        local launcher=c.app.launcher
        local button=launcher.button
        if button:IsVisible() then
            if key=="LeftButton" and launcher.fallback then launcher.fallback:Hide() end
            button:invoke("OnMouseDown",key)
            button:click(key)
        end
    elseif event=="minimapHover" then
        c.app.launcher.button:invoke(key)
    elseif event=="settings" then
        c:cmd("settings")
    elseif event=="toggle" then
        c:cmd()
    elseif event=="lock" then
        w:lock(not w.encounter)
    elseif event=="hover" then
        hover(c,btn)
    elseif event=="button" then
        if btn and btn:IsVisible() and btn:IsEnabled() then
            local last=#c.log
            btn:click(key)
            local panel=c.app.launcher.fallback
            if panel and btn==panel.status and #c.log>last then
                js.global:ecChat(c.id,table.concat(c.log,"\n",last+1))
            end
        end
    elseif event=="down" then
        c.alt=alt==true
        c.shift=shift==true
        c:down(x,y,key,btn)
        c.shift=false
        c.alt=false
    elseif event=="move" then
        if win and win.canvas and win.canvas.surface:IsVisible() then
            c:cursor(x,y)
            win:track()
        end
    elseif event=="up" then
        if c.clicked then
            local source=c.clicked
            c:up(x,y)
            c.clicked=nil
            -- Native buttons fire OnClick after release when the press and
            -- release hit the same button. Dropping a spell only fires OnMouseUp.
            if source==btn and source.scripts.OnClick and source:IsVisible() and source:IsEnabled() then
                source:click(key)
            end
        end
    elseif event=="cancel" or event=="escape" then
        c.button,c.clicked=nil,nil
        local panel=c.app.launcher.fallback
        if event=="escape" and panel and panel:IsShown() then
            panel:Hide()
        elseif win and not (event=="escape" and c.EC.Selection.escape(win)) then
            if event=="escape" then
                win:dismiss()
                win:menuHide()
                win.rosterPanel:Hide()
            end
            win:cancel()
            c.app:refresh()
        end
    elseif event=="wheel" then
        if btn and btn:IsVisible() then btn:invoke("OnMouseWheel",x>0 and -1 or 1) end
    elseif event=="edit" then
        if btn and btn:IsVisible() and btn.kind=="EditBox" then
            btn.text=key
            btn.cursor=x
            btn:invoke("OnTextChanged",true)
            changed(btn)
        end
    elseif event=="inputKey" then
        if btn and btn:IsVisible() and btn.kind=="EditBox" then
            if key=="Enter" then btn:invoke("OnEnterPressed") end
            if key=="Escape" then btn:invoke("OnEscapePressed") end
            if btn.ecSearch and (key=="ArrowUp" or key=="ArrowDown") then
                btn:invoke("OnArrowPressed",key=="ArrowUp" and "UP" or "DOWN")
            end
            if key=="focus" then btn:SetFocus() end
            if key=="blur" then btn:ClearFocus() end
        end
    elseif event=="printBoard" then
        -- Use the same committed drawing path as the in-game snipping view.
        -- The print canvas is a sibling of the window and never interactive.
        local _,page=c.app:display()
        if win.inspect and not win.editing then page=win.inspect.pages[win.inspect.active] end
        if not page then return end
        if not c.printBoard then
            c.printBoard=c.EC.Canvas.new(c.env.UIParent,0,0,1)
            c.printBoard.surface:EnableMouse(false)
        end
        c.printBoard:draw(c.EC.Board.copy(page))
        flush(c)
        return c.printBoard.root.order
    elseif event=="tokens" then
        -- Return independent copies for read-only browser checks. Anchored
        -- marks report the same effective position as the board renderer.
        local _,page=c.app:display()
        if win.inspect and not win.editing then page=win.inspect.pages[win.inspect.active] end
        local result=js.new(js.global.Array)
        for i,t in ipairs(page and page.tokens or blank) do
            local item=js.new(js.global.Object)
            item.kind=t.kind
            item.x,item.y=c.EC.Board.tokenPoint(page,i)
            item.spell,item.anchor,item.enemy=t.spell,t.anchor,t.enemy
            item.alias,item.name,item.text=t.alias,t.name,t.text
            item.iconScale,item.textScale=t.iconScale,t.textScale
            result:push(item)
        end
        return result
    elseif event=="status" then
        local r=viewer.app.net.remote
        local v=r and r.preview
        local body=leader.app:storedBody()
        -- A restarted session can have the identical map while its opening
        -- message is still in flight. The previous roster is not current.
        local out=leader.app.net.out
        local same=body==viewer:body() and (not out or r and r.sid==out.sid and not r.ended and not r.stale)
        return table.concat({out and "live" or "private",
            r and r.rev or 0,v and v.op or "-",v and (v.tx or v.x or v.dx) or 0,
            r and r.plan and r.plan.active or 0,same and "equal" or "different",
            w.encounter and "locked" or "open"},",")
    end
    flush(leader)
    flush(viewer)
end
