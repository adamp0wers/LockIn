local _, EC = ...
local B,H,Win=EC.Board,EC.Hyjal,EC.Window
local PREFIX="/rw "
local LIMIT=255-#PREFIX
local tooLong="The warning must fit in "..LIMIT.." bytes. Shorten it and save again."
local plainOnly="Use one line of plain text without commands or game formatting."

-- Keep only the body in character data. Accept an already-prefixed warning
-- pasted into either dialog, but never turn arbitrary pasted commands into one.
local function parse(text)
    if type(text)~="string" then return nil,plainOnly end
    if #text>512 then return nil,tooLong end
    text=text:match("^ *(.-) *$")
    if text:sub(1,#PREFIX):lower()==PREFIX or text:lower()=="/rw" then
        text=text:sub(#PREFIX+1):gsub("^ +","")
    end
    if #text>LIMIT then return nil,tooLong end
    if text:sub(1,1)=="/" or not B.textLength(text) then return nil,plainOnly end
    return text
end

function Win:warningText(index,small)
    index=index or self.boss
    local boss=H.encounters[index]
    if not boss then return "" end
    if small==nil and index==self.boss then small=self.small end
    local saved=self.app.db.warnings
    local override=type(saved)=="table" and parse(saved[index])
    if override and override~="" then return override end
    local alternate=small and boss.small and parse(boss.small.rw)
    if alternate and alternate~="" then return alternate end
    return parse(boss.rw) or ""
end

local function open(win,index,small,copy)
    index=index or win.boss
    local boss=H.encounters[index]
    if not boss then return end
    local db=win.app.db
    local current=win:warningText(index,small)
    local initial=copy and current~="" and PREFIX..current or current
    local function save(raw)
        if win.callback~=save or win.app.db~=db then return end
        local text,problem=parse(raw)
        if not text then
            win.dialogHint:SetText(problem)
            return false
        end
        if text~="" and text==current then return end
        if type(db.warnings)~="table" then db.warnings={} end
        -- A leader can change the displayed map while a member is typing.
        -- Save to the encounter that opened the dialog, never the new one.
        db.warnings[index]=text~="" and text or nil
        local side=win.briefing
        if side and side.index==index and side.tab=="calls" then
            side:refresh(index,side.small)
            -- The warning is the final row. Keep it visible if a long edit
            -- changes the page count on the shorter viewer panel.
            if side.page~=side.pageCount then side:showPage(side.pageCount) end
        end
    end
    -- Leave room for an over-limit paste to trigger an error instead of
    -- silently accepting a truncated chat command.
    local title=copy and "Copy raid warning" or "Edit raid warning"
    win:dialog(title.." · "..boss.n,initial,256,save,true)
    win.dialogHint:SetText(copy and current~="" and
        "Ctrl+C copies. Save keeps your edits locally. Clear to reset."
        or "One line, up to "..LIMIT.." bytes. Clear and save to restore the default.")
end

function Win:editWarning(index,small)
    open(self,index,small,false)
end

function Win:copyWarning(index,small)
    open(self,index,small,true)
end
