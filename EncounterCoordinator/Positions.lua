-- Pre-pull positions are a local overlay. Never put dots into saved board data.
local _,EC=...
local Win,K,UI,B,A,R=EC.Window,EC.Kit,EC.UI,EC.Board,EC.ArenaPosition,EC.Roster
local nextSample=.25
local cases={
    unavailable="The client did not provide player coordinates.",
    restricted="The client has restricted player coordinates here.",
    instance="Player positions are available only inside Hyjal Summit.",
    paused="Player positions are off during combat or an encounter.",
    unit="No player position is available.",
}
local function paused(app)
    if app:sharingPaused() then return true end
    local combat=InCombatLockdown()
    return not R.readable(combat) or combat
end

local function readPlayer(app)
    if paused(app) then return nil,"paused" end
    return A.read("player")
end

local function measure(app,player)
    local result={}
    for _,m in ipairs(app.roster.members) do
        if m.online~=false then
            local p
            if m.name==app.roster.me then p=player
            elseif R.sender(app.roster,m.name)==m then
                -- Avoid a stale roster index during raid rearrangements.
                local first,last=UnitName(m.unit)
                if R.readable(first) and R.readable(last) and first and
                    (first==m.name or (last and first.." "..last==m.name)) then
                    p=A.read(m.unit)
                end
            end
            if p then result[#result+1]={member=m,position=p} end
        end
    end
    return result
end

function A.status(app)
    local p,reason=readPlayer(app)
    if not p then return cases[reason] or cases.unavailable end
    local count=#measure(app,p)
    return "Player coordinates available for "..count.." of "..app.roster.total.."."
end

local function layerFor(self)
    local surface=self.canvas.surface
    local layer=self.mapPositions
    if not layer then
        layer=UI.child(surface,0,0,B.W,B.H)
        self.mapPositions=layer
        layer:SetFrameLevel(surface:GetFrameLevel()+5)
        layer:EnableMouse(false)
        layer.pool={}
    end
    return layer
end

local function marker(layer,i)
    local dot=layer.pool[i]
    if not dot then
        dot=UI.child(layer,0,0,13,13)
        dot:EnableMouse(false)
        dot.art=K.art(dot,0,0,13,13,"UI/UnitDot")
        dot.nameplate=UI.child(dot,0,0,66,15)
        dot.nameplate:EnableMouse(false)
        K.fill(dot.nameplate,"03070be3")
        dot.name=K.font(dot.nameplate,3,0,60,15,"",10,"f5f6f7","CENTER","bold")
        layer.pool[i]=dot
    end
    return dot
end

-- Names may move to avoid a collision. Dots always sit on their own sampled
-- coordinates. A stack can be inspected by hovering the dots on the map.
local function placeNames(layer,n)
    local labels={}
    local width,height=layer:GetWidth(),layer:GetHeight()
    for i=1,n do
        local dot=layer.pool[i]
        local w=math.min(72,math.ceil(dot.name:GetUnboundedStringWidth())+8)
        local x=B.clamp(dot.x-w/2,1,width-w-1)
        local shown=false
        for _,dy in ipairs({-22,8}) do
            local y=dot.y+dy
            local free=y>=0 and y+15<=height
            for _,r in ipairs(labels) do
                if x<r.x+r.w+2 and x+w+2>r.x and math.abs(y-r.y)<16 then free=false break end
            end
            if free then
                for j=1,n do
                    local other=layer.pool[j]
                    if j~=i and other.x>=x-6 and other.x<=x+w+6 and other.y>=y-6 and other.y<=y+21 then
                        free=false break
                    end
                end
            end
            if free then
                dot.nameplate:SetWidth(w)
                dot.name:SetWidth(w-6)
                K.place(dot.nameplate,layer,x,y)
                labels[#labels+1]={x=x,y=y,w=w}
                shown=true
                break
            end
        end
        dot.nameplate:SetShown(shown)
    end
    for i=n+1,#layer.pool do layer.pool[i]:Hide() end
end

function Win:endPositions()
    self.positions=nil
    self.positionDue=nil
    if self.positionLayer then
        for _,dot in ipairs(self.positionLayer.pool) do dot:Hide() end
        self.positionLayer:Hide()
        self.positionLayer=nil
    end
end

-- An arena needs its own verified world origin. A saved draft or a click
-- on the canvas must never supply one.
local function originFor(self)
    if self.mode~="map" or not self.app.roster.channel then return end
    local origin=A.origins and A.origins[self.boss]
    if origin and self.canvas.surface:IsVisible() then return origin end
end

function Win:togglePositions()
    if self.positions then
        self.app.hidePositions=true
        self:endPositions()
    else
        self.app.hidePositions=false
        self.positionDue=nil
        local reason=self:samplePositions(GetTime())
        if not self.positions then
            self:message(cases[reason] or "No verified player positions for this map.")
        end
    end
    self:labels()
end

local function hide(self,now)
    if self.positions or self.positionLayer then self:endPositions() end
    self.positionDue=now+1
end

local function cursor(layer)
    local x,y=GetCursorPosition()
    if not R.readable(x) or not R.readable(y) or not x or not y then return end
    local scale=layer:GetEffectiveScale()
    return x/scale-layer:GetLeft(),layer:GetTop()-y/scale
end

local function project(origin,boss,position)
    local x,y=A.project(origin,boss,position)
    if x and x>=6.5 and x<=B.W-6.5 and y>=6.5 and y<=B.H-6.5 then return x,y end
end

-- Validate availability on this specific map when the menu opens. A layer
-- hidden by the player does not need to poll or cache any coordinates.
function Win:positionMenu(item)
    local origin=originFor(self)
    if not origin then return end
    local app=self.app
    local player=readPlayer(app)
    if not player then return end
    for _,entry in ipairs(measure(app,player)) do
        if project(origin,self.boss,entry.position) then
            local hidden=app.hidePositions
            item(hidden and "Player positions" or "Hide player positions","Crosshair",function()
                if hidden then self:togglePositions()
                elseif self.positions then self:togglePositions()
                else app.hidePositions=true end
            end)
            return
        end
    end
end

local function labelFor(m,me)
    if m.name==me then return "You" end
    local first,last=m.name:match("^(%S+)%s+(.+)$")
    if not first then return m.name end
    local initial=last:match("^([%z\1-\127\194-\244][\128-\191]*)")
    return initial and first.." "..initial.."." or first
end

function Win:samplePositions(now)
    local origin=not self.app.hidePositions and originFor(self)
    if not origin then
        if self.positions then self:endPositions() end
        return
    end
    if self.positions and paused(self.app) then hide(self,now) return "paused" end
    if self.positionDue and now<self.positionDue then return end
    local player,reason=readPlayer(self.app)
    if not player then hide(self,now) return reason end
    local layer=layerFor(self)
    self.positionDue=now+nextSample
    self.positionLayer=layer
    local x0,y0=cursor(layer)
    local count,nearby=0,{}
    local me=self.app.roster.me
    for _,entry in ipairs(measure(self.app,player)) do
        local m=entry.member
        local x,y=project(origin,self.boss,entry.position)
        if x then
            count=count+1
            local dot=marker(layer,count)
            local color=m.name==me and K.color("76ffea") or UI.tokenColor({kind="p",class=m.class})
            if dot.x~=x or dot.y~=y then K.place(dot,layer,x-6.5,y-6.5) end
            dot.x,dot.y,dot.fullName=x,y,m.name
            dot.art:SetVertexColor(color[1],color[2],color[3])
            dot.name:SetText(labelFor(m,me))
            UI.textColor(dot.name,color)
            dot:Show()
            if x0 and B.distance2(x,y,x0,y0)<=100 then nearby[#nearby+1]=m.name end
        end
    end
    if count==0 then hide(self,now) return end
    placeNames(layer,count)
    layer:Show()
    local s=self.positions or {}
    self.positions=s
    s.count,s.boss=count,self.boss
    local source=A.preview and "Simulated positions" or "Pre-pull positions"
    s.status=source.."   ·   "..count.." of "..self.app.roster.total.." on this map"
    if #nearby>3 then s.hover=table.concat(nearby,"  ·  ",1,3).."    +"..(#nearby-3)
    else s.hover=#nearby>0 and table.concat(nearby,"  ·  ") or nil end
end
