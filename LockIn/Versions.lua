local _,EC=...
local V={}
EC.Versions=V

-- Outside a presentation, a click sends Qv<server second>:<version>. It
-- doubles as the requester's report. Everyone else sends one staggered Rv
-- with the same timestamp. Neither packet contains a name or any plan data.
local WINDOW,COOLDOWN,EXPIRE=8,15,120
local valid=EC.Presence.validVersion

local function available(app)
    local n,r=app.net,app.roster
    if not app.ready or not n or not r or not r.channel or r.total<2 then return false end
    if n.out or (n.remote and not n.remote.ended and not n.remote.stale) then return false end
    return r.byName[r.me] and r.channel==EC.Roster.route() and valid(app.version)
end

local function current(app,now)
    local s=app.versionCheck
    if not s then return end
    if now>=s.started+EXPIRE then app.versionCheck=nil return end
    if s.roster~=app.roster then
        s.roster=app.roster
        for name in pairs(s.versions) do
            local m=s.roster.byName[name]
            if not m or m.online==false then s.versions[name]=nil end
        end
    end
    return s
end

local function begin(app,now,stamp)
    local s={started=now,roster=app.roster,versions={},ids={},stamp=stamp}
    if stamp then
        s.ids[stamp]=true
        local delay=app.net.receiptDelay
        -- In a party each client calls itself unit 1. Use the shared sorted
        -- roster there, so all four replies do not arrive at the same time.
        if not s.roster.raid then
            for i,m in ipairs(s.roster.members) do
                if m.name==s.roster.me then delay=.5+i*.16 break end
            end
        end
        s.pending,s.due="Rv",now+delay
    else
        s.pending,s.due="Qv",now
    end
    app.versionCheck=s
    return s
end

function V.request(app)
    if not available(app) or app:sharingPaused() then return false end
    local now=GetTime()
    local s=current(app,now)
    if s and now<s.started+COOLDOWN then return false end
    begin(app,now)
    return true
end

-- Main has already authenticated the sender and group channel. A reply can
-- only fill its sender's row in a check we actually saw. It cannot start one.
function V.receive(app,packet,sender)
    if not available(app) or app:sharingPaused() or type(packet)~="string" or #packet>28 then return end
    local m=app.roster.byName[sender]
    if not m or m.online==false or sender==app.roster.me then return end
    local op,stamp,version=packet:match("^([QR]v)([1-9]%d*):(%d+%.%d+%.%d+)$")
    if not op or #stamp>11 or not valid(version) then return end
    local now=GetTime()
    local s=current(app,now)
    if op=="Qv" then
        if math.abs(GetServerTime()-tonumber(stamp))>4 then return end
        if not s or s.pending=="Qv" or now>=s.started+COOLDOWN then
            s=begin(app,now,stamp)
        elseif now-s.started<=2 then
            -- Concurrent clicks can straddle a second. Join the results of
            -- both checks without scheduling another response or extending it.
            s.ids[stamp]=true
        else return end
    elseif not s or not s.ids[stamp] or now>=s.started+WINDOW then return end
    if not s.versions[sender] then s.versions[sender]=version end
end

-- Run after Live:tick so board transfers, repairs and end notices have first
-- use of the existing send allowance. Never replay a check after lockdown.
function V.tick(app,now)
    local s=current(app,now)
    if not s or not s.pending then return end
    local n=app.net
    if now<s.due and not n.locked then return end
    if not available(app) then app.versionCheck=nil return end
    local query=s.pending=="Qv"
    if app:sharingPaused() or now>=s.started+(query and 3 or WINDOW) then
        if query then app.versionCheck=nil else s.pending=nil end
        return
    end
    if now<n.after or n.credit<2 or n.finishing or n.stopPacket or n.requestAt then return end
    local stamp=s.stamp or string.format("%.0f",GetServerTime())
    local last,after,problem=n.lastSend,n.after,n.problem
    local ok=n:transmit(s.pending..stamp..":"..app.version)
    n.lastSend=last
    if not ok and n.problem=="throttle" then return end
    if not ok then
        if n.problem~="locked" then n.after,n.problem=after,problem end
        if query then app.versionCheck=nil end
    elseif query then
        s.started,s.ids[stamp]=now,true
    end
    s.pending=nil
end

function V.summary(app)
    if not available(app) then return end
    local now=GetTime()
    local s=current(app,now)
    local r=app.roster
    local result={versions={[r.me]=app.version},total=r.total,missing={},checking=false,
                  checked=false,paused=app:sharingPaused(),cooldown=0}
    if s then
        local known=1
        for name,version in pairs(s.versions) do
            result.versions[name]=version
            known=known+1
        end
        result.checking=now<s.started+WINDOW and (s.pending~=nil or known<r.total)
        result.checked=not result.checking
        result.cooldown=math.max(0,math.ceil(s.started+COOLDOWN-now))
    end
    return result
end
