local _,EC=...
local S,Win,K,UI=EC.RaidSetup,EC.Window,EC.Kit,EC.UI

function Win:exportSetup()
    local code,problem=S.export(self.app)
    if not code then self:message(problem) return end
    self:dialog("Export raid setup  ·  "..#EC.Hyjal.encounters.." bosses",code,S.LIMIT,nil,true)
    self.dialogHint:SetText("Ctrl+C copies layouts, drafts, player names and warnings. Notes stay private.")
    if self.activeInput:GetText()~=code then
        self:dismiss()
        self:message("The game could not display the full code. Nothing was copied.")
    end
end

local function makeSummary(win)
    local f=UI.child(win.dialogFrame,21,87,580,191)
    win.setupReview=f
    f.values={}
    K.fill(f,"10141b")
    UI.rect(f,0,73,580,1,K.color("353d47"))
    for i,label in ipairs({"Bosses","Layouts","Saved phases","Custom warnings"}) do
        local x=(i-1)*145
        if i>1 then UI.rect(f,x,13,1,46,K.color("343a45")) end
        f.values[i]=K.font(f,x,5,145,36,"",23,"ffdb91","CENTER","bold")
        K.font(f,x,37,145,26,label,14,"c1ccdc","CENTER")
    end
    f.description=K.font(f,14,80,552,24,"",14,"e5ebf4")
    K.font(f,14,105,552,24,"Private notes, custom boards and settings stay as they are.",14,"c1ccdc")
    K.font(f,14,130,552,24,"To undo, choose … → Restore previous setup.",14,"c1ccdc")
    f.sharing=K.font(f,14,155,552,24,"",14,"a0e7bd","LEFT","bold")
    f:SetScript("OnKeyDown",function(frame,key)
        if key=="ESCAPE" and not InCombatLockdown() then
            frame:SetPropagateKeyboardInput(false)
            win:dismiss()
        end
    end)
    f:EnableKeyboard(true)
    return f
end

local function review(win,source,info)
    local restore=not source
    local app=win.app
    if restore then
        local previous=app.db.previousSetup
        local code=previous and S.export(app,previous,previous.warnings)
        local restored
        if code then restored,info=S.parse(code) end
        if not restored then win:message("The previous setup could not be read.") return end
    end
    win:dialog(restore and "Restore previous setup?" or "Review raid setup","",1,function()
        local ok,problem=S.install(app,source)
        if not ok then win.dialogHint:SetText(problem) return false end
        win:message(restore and "Previous setup restored." or "Raid setup imported.")
    end,true)
    win.activeInput:ClearFocus()
    win.multiInput:Hide()
    win.noteScroll:Hide()
    local f=win.setupReview or makeSummary(win)
    f.values[1]:SetText(tostring(info.bosses))
    f.values[2]:SetText(tostring(info.layouts))
    f.values[3]:SetText(info.saved.." / "..info.phases)
    f.values[4]:SetText(tostring(info.warnings))
    f.description:SetText(info.different==0 and "Includes working drafts and assigned player names."
        or info.different==1 and "One saved phase also has a newer draft. Both versions will be kept."
        or info.different.." saved phases have newer drafts. Both versions will be kept.")
    f.sharing:SetText(app.roster.isLeader and app.roster.raid and "Your raid will receive only the saved layouts."
        or app.roster.raid and "You’ll keep browsing the leader’s maps."
        or "Saved layouts will sync when you lead a raid.")
    if not InCombatLockdown() then f:SetPropagateKeyboardInput(true) end
    f:Show()
    win.dialogHint:SetText("This replaces your boss maps and raid warnings on this character.")
    win.dialogSave.caption:SetText(restore and "Restore" or "Import")
end

function Win:importSetup(restore)
    local ok,problem=S.canImport(self.app)
    if not ok then self:message(problem) return end
    if restore then review(self) return end
    self:dialog("Import raid setup","",S.LIMIT,function(text)
        local source,info=S.parse(text)
        if not source then
            self.dialogHint:SetText(info)
            self.activeInput:HighlightText()
            return false
        end
        review(self,source,info)
        return false
    end,true)
    self.dialogHint:SetText("Paste the full LOCKIN1- code with Ctrl+V. Review it before replacing anything.")
    self.dialogSave.caption:SetText("Review")
end

function Win:setupMenu(item)
    local app=self.app
    local s=app.mapShelf
    if s and not s.own and not app.net.remote and EC.Roster.canAssist(app.roster) then
        item(s.browse and "Open my drafts" or "Browse leader maps","LoadLayout",function()
            if app.mapShelf~=s or app.net.remote then return end
            s.browse=not s.browse
            self:navigate(s.browse and "map" or "current")
        end)
    end
    local personal=app.roster.channel and not app.roster.isLeader
    item(personal and "Export my setup" or "Export raid setup","Copy",function() self:exportSetup() end)
    item("Import raid setup","LoadLayout",function() self:importSetup() end)
    if app.db.previousSetup then
        item("Restore previous setup","UndoSmall",function() self:importSetup(true) end)
    end
end
