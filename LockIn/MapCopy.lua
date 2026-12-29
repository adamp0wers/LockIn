-- Only an explicit click invokes a local screenshot. The optional desktop
-- helper recognizes the registration marks and puts the card on the clipboard.
local _,EC=...
local K,UI,B,R=EC.Kit,EC.UI,EC.Board,EC.Roster
local Copy={}
EC.MapCopy=Copy

function Copy.allowed(win)
    local app=win.app
    local r=app.roster
    if not r or app.coedit or not app:editable() then return false end
    -- A solo author can prepare a pull in advance. In a group, recheck
    -- authority at the button and at capture, even during a roster refresh.
    return not r.channel and not R.route() or R.canPresent(r) or false
end

local function current(win)
    if win.mode~="map" or not win.frame:IsVisible() or not win.editing or win.inspect
        or win.activeInput or win.gesture or not Copy.allowed(win) then return end
    local plan,page,phase=win.app:display()
    if not page or not plan.boss or win.phaseShown~=phase or win.boss~=plan.boss then return end
    return plan,page,phase
end

-- Protocol shared with tools/clipboard/MarkedMap.cs. All twelve squares
-- are outside a centered 720 x 440 card on an opaque black background.
local function registration(card,y,order)
    local colors={T="10daca",G="ffad1a",P="ae4fff"}
    for i,x in ipairs({0,16,32,676,692,708}) do
        UI.rect(card,x,y,12,12,K.color(colors[order:sub(i,i)]),"ARTWORK")
    end
end

local function create()
    local f=CreateFrame("Frame",nil,UIParent)
    f:Hide()
    f:SetAllPoints(UIParent)
    f:SetFrameStrata("TOOLTIP")
    f:SetFrameLevel(500)
    f:EnableMouse(true)
    local backdrop=f:CreateTexture(nil,"BACKGROUND")
    backdrop:SetAllPoints(f)
    backdrop:SetColorTexture(0,0,0,1)
    local card=CreateFrame("Frame",nil,f)
    card:SetSize(720,440)
    card:SetPoint("CENTER",f,"CENTER",0,0)
    UI.rect(card,0,0,720,40,K.color("08090b"))
    registration(card,-20,"TGPPTG")
    registration(card,448,"GPTTPG")
    local title=K.font(card,12,0,385,39,"",18,"f5e7c9","LEFT","bold")
    local detail=K.font(card,401,0,307,39,"",14,"dbe0e4","RIGHT")
    local canvas=EC.Canvas.new(card,0,40,1)
    canvas.surface:EnableMouse(false)
    return {frame=f,card=card,canvas=canvas,title=title,detail=detail}
end

function Copy.close(win,text)
    if not win or not win.capturing then return end
    win.capturing=nil
    win.captureView.frame:Hide()
    if text and win.frame:IsVisible() then win:message(text) end
end

function Copy.start(win)
    if win.capturing then return end
    local plan,page,phase=current(win)
    if not plan then return end
    win:hideTip()
    if Copy.preview then Copy.preview() return end
    if type(Screenshot)~="function" then win:message("Screenshots unavailable. Use Win+Shift+S.") return end
    if InCombatLockdown() or win.app.net.locked then win:message("Copy map after the encounter.") return end
    local now=GetTime()
    if now<(win.captureAfter or 0) then win:message("Wait a moment to capture another map.") return end
    local view=win.captureView or create()
    win.captureView=view
    view.card:SetScale(math.min(UIParent:GetWidth()/784,UIParent:GetHeight()/504))
    view.title:SetText(EC.Hyjal.encounters[plan.boss].n)
    local label=plan.phaseNames and plan.phaseNames[phase] or "Phase "..phase
    view.detail:SetText(label)
    -- Freeze the committed page, without selections, other players' tentative
    -- drags, my-spot highlights, the briefing, live dots, or floating emotes.
    view.canvas:draw(B.copy(page))
    win.capturing={page=page,ready=now+.12,limit=now+3,frames=0}
    view.frame:Show()
end

function Copy.result(win,success)
    local capture=win and win.capturing
    if not capture or not capture.sent then return end
    -- The game can confirm a file save only. The helper confirms the copy.
    Copy.close(win,success and "Map saved. Wait for Map Clipboard to confirm the copy."
        or "Screenshot failed. Try Win+Shift+S.")
end

function Copy.tick(win,now)
    local capture=win.capturing
    if not capture then return end
    local _,page=current(win)
    if page~=capture.page or not win.captureView.frame:IsVisible()
        or win.app.net.locked or InCombatLockdown() then Copy.close(win) return end
    if now>=capture.limit then Copy.close(win,"Capture timed out. Check Map Clipboard.") return end
    if capture.sent then return end
    capture.frames=capture.frames+1
    -- Let the game render the card before requesting the screenshot.
    if now<capture.ready or capture.frames<3 then return end
    capture.sent=true
    win.captureAfter=now+1.1
    local ok,result=pcall(Screenshot)
    if not ok or result==false then Copy.result(win,false) end
end
