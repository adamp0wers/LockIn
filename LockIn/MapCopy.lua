-- Show a clean snapshot for a manual rectangular snip. Nothing is written
-- to disk, sent to chat or placed on the clipboard by the game addon.
local _,EC=...
local K,UI,B,R=EC.Kit,EC.UI,EC.Board,EC.Roster
local Copy={}
EC.MapCopy=Copy

function Copy.allowed(win)
    local app=win.app
    local r=app.roster
    if not r or app.coedit or not app:editable() then return false end
    return not r.channel and not R.route() or R.canPresent(r) or false
end

local function current(win)
    if win.mode~="map" or not win.frame:IsVisible() or not win.editing or win.inspect
        or win.activeInput or win.gesture or not Copy.allowed(win) then return end
    local plan,page,phase=win.app:display()
    if not page or not plan.boss or win.phaseShown~=phase or win.boss~=plan.boss then return end
    return plan,page,phase
end

function Copy.close(win)
    if not win or not win.capturing then return end
    win.capturing=nil
    win.captureView.frame:Hide()
end

local function create(win)
    local f=CreateFrame("Frame",nil,UIParent)
    f:Hide()
    f:SetAllPoints(UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetFrameLevel(500)
    f:EnableMouse(true)
    K.fill(f,"080b10")
    -- Let all other keys through. Escape must not reach LockInWindow in
    -- UISpecialFrames, since closing the leader's board also ends live mode.
    f:SetScript("OnKeyDown",function(frame,key)
        if key=="ESCAPE" and not InCombatLockdown() then
            frame:SetPropagateKeyboardInput(false)
            Copy.close(win)
        end
    end)
    f:EnableKeyboard(true)

    local sheet=CreateFrame("Frame",nil,f)
    sheet:SetSize(720,512)
    sheet:SetPoint("CENTER",f,"CENTER",0,0)
    UI.rect(sheet,-2,-2,724,444,K.color("eac07e"))
    local card=UI.child(sheet,0,0,720,440)
    UI.rect(card,0,0,720,40,K.color("11151c"))
    local title=K.font(card,14,0,385,40,"",18,"f5e7c9","LEFT","bold")
    local detail=K.font(card,401,0,305,40,"",14,"dbe0e4","RIGHT")
    local canvas=EC.Canvas.new(card,0,40,1)
    canvas.surface:EnableMouse(false)

    -- Keep every instruction and click target outside the image.
    UI.rect(sheet,0,462,134,38,K.color("75603c"))
    UI.rect(sheet,1,463,132,36,K.color("211d17"),"BORDER")
    local keys=K.font(sheet,0,462,134,38,"Win+Shift+S",17,"ffdf9e","CENTER","bold")
    local hint=K.font(sheet,152,457,386,24,"Drag around the gold frame.",16,"f2eee4","LEFT","bold")
    local paste=K.font(sheet,152,481,386,22,"Press Ctrl+V in Discord to paste the map.",14,"b9c4ce")
    K.font(sheet,540,462,58,38,"Esc",14,"b9c4ce","CENTER")
    local done=K.cta(sheet,604,462,116,38,"Done",function() Copy.close(win) end)
    return {frame=f,sheet=sheet,card=card,canvas=canvas,title=title,detail=detail,
        keys=keys,hint=hint,paste=paste,done=done}
end

function Copy.start(win)
    if win.capturing then return end
    local plan,page,phase=current(win)
    if not plan then return end
    if win.briefing and win.briefing.loot then win.briefing.loot:blur() end
    win:hideTip()
    if Copy.preview then Copy.preview() return end
    if InCombatLockdown() or win.app.net.locked then win:message("Copy map after the encounter.") return end
    local view=win.captureView or create(win)
    win.captureView=view
    view.sheet:SetScale(math.min(UIParent:GetWidth()/768,UIParent:GetHeight()/548))
    view.title:SetText(EC.Hyjal.encounters[plan.boss].n)
    view.detail:SetText(plan.phaseNames and plan.phaseNames[phase] or "Phase "..phase)
    -- Only committed placements belong on the snapshot. Live edits can
    -- continue behind it without changing the image under the snipping tool.
    view.canvas:draw(B.copy(page))
    win.capturing={page=page}
    view.frame:SetPropagateKeyboardInput(true)
    view.frame:Show()
end

function Copy.tick(win,now)
    local capture=win.capturing
    if not capture or now<(capture.nextCheck or 0) then return end
    capture.nextCheck=now+.1
    local _,page=current(win)
    if page~=capture.page or not win.captureView.frame:IsVisible()
        or win.app.net.locked or InCombatLockdown() then Copy.close(win) end
end
