local _,EC=...
local B,W=EC.Board,EC.Wire
local Merge={}
EC.Merge=Merge

-- Nil is a valid result for deletions and clearing a caption.
local conflict={}
local function equal(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

local function choose(base,proposal,current)
    if equal(proposal,base) or equal(proposal,current) then return current end
    if equal(current,base) then return proposal end
    return conflict
end

local function sameIdentity(a,b)
    return a.kind==b.kind and a.num==b.num and a.enemy==b.enemy and a.spell==b.spell
        and a.name==b.name and a.class==b.class
end

local function roleMap(rows)
    local map={}
    for _,row in ipairs(rows) do
        if row.num then map[row.kind..row.num]=row end
    end
    return map
end

-- The host may have placed T1 before accepting an assistant's T1. In that
-- acknowledgement the original position and caption survive under a fresh
-- number. A queued mark or arrow must keep following that placement.
local function weight(a,b,original,live)
    if sameIdentity(a,b) then
        if equal(a,b) then return 2 end
        local samePoint=a.x==b.x and a.y==b.y
        if not a.kind then
            -- A handle drag preserves one end. A whole-line drag preserves
            -- its vector. Retargeting after its host moved is less certain.
            if a.anchor==b.anchor and samePoint or a.tx==b.tx and a.ty==b.ty or
                a.tx-a.x==b.tx-b.x and a.ty-a.y==b.ty-b.y then return 1 end
            return a.anchor>0 and a.anchor==b.anchor and .5 or .25
        end
        if a.kind=="l" and not samePoint and a.text~=b.text then return .5 end
        return 1
    end
    if original and a.num and b.num and a.kind==b.kind and
        not original[b.kind..b.num] and a.x==b.x and a.y==b.y and a.alias==b.alias then
        local taken=live[a.kind..a.num]
        if taken and (taken.x~=a.x or taken.y~=a.y or taken.alias~=a.alias) then return 2 end
    end
end

-- Match surviving rows in order. Local edits append, but an acknowledgement
-- may insert another editor's placements before our most recent additions.
-- Exact matches save two edits, changed matches save at most one. Reject
-- any tie between different mappings of the same original row.
local function align(base,side,renumbered)
    local n,m=#base,#side
    local ids={}
    if n<=m then
        for i=1,n do
            if not equal(base[i],side[i]) then break end
            ids[i]=i
        end
        if #ids==n then return ids end
        ids={}
    end
    local original,live
    if renumbered and m>n then original,live=roleMap(base),roleMap(side) end
    local score={[n+1]={}}
    for j=1,m+1 do score[n+1][j]=0 end
    for i=n,1,-1 do
        local row,after={},score[i+1]
        score[i]=row
        row[m+1]=0
        for j=m,1,-1 do
            local saved=weight(base[i],side[j],original,live)
            local best=math.max(after[j],row[j+1])
            row[j]=saved and math.max(best,after[j+1]+saved) or best
        end
    end
    local j=1
    for i=1,n do
        if j>m then break end
        local best,match=score[i][j]
        if best==0 then break end
        for k=j,m do
            if score[i][k]<best then break end
            local saved=weight(base[i],side[k],original,live)
            if saved and best==score[i+1][k+1]+saved then
                if match or best==score[i+1][j] then return end
                match=k
            end
        end
        if match then ids[match],j=i,match+1 end
    end
    return ids
end

local function remap(rows,ids)
    for _,row in ipairs(rows) do
        if row.anchor and row.anchor>0 then
            if not ids[row.anchor] then return false end
            row.anchor=ids[row.anchor]
        end
    end
    return true
end

-- Original IDs are the base indices. Give each branch's additions separate
-- temporary IDs so the same local index can refer to two different units.
local function slots(base,proposal,current,tokens)
    local p,c=align(base,proposal),align(base,current,tokens)
    if not p or not c then return end
    local last=#base
    for i=1,#current do
        if not c[i] then last=last+1 c[i]=last end
    end
    local currentEnd=last
    for i=1,#proposal do
        if not p[i] then last=last+1 p[i]=last end
    end
    -- Two clients may send the same placement. Match equal additions just
    -- once, resolving hosts before the marks attached to them.
    local matched={}
    for pass=1,(tokens and 2 or 1) do
        if pass==2 and (not remap(proposal,p) or not remap(current,c)) then return end
        for i=1,#proposal do
            local a=proposal[i]
            local step=tokens and a.anchor and 2 or 1
            if p[i]>currentEnd and pass==step then
                for j=1,#current do
                    local b=current[j]
                    if c[j]>#base and not matched[j] and equal(a,b) then
                        p[i],matched[j]=c[j],true
                        break
                    end
                end
            end
        end
    end
    local left,right={},{}
    for i,id in ipairs(p) do left[id]=proposal[i] end
    for i,id in ipairs(c) do right[id]=current[i] end
    return left,right,p,c,currentEnd,last
end

local function mergeRow(base,proposal,current)
    local row=choose(base,proposal,current)
    if row~=conflict then return row end
    if not base or not base.kind or not proposal or not current then return conflict end
    -- An alias or label can change independently of a move. Keep location
    -- and anchor together, even when two drags changed different axes.
    local alias=choose(base.alias,proposal.alias,current.alias)
    local text=choose(base.text,proposal.text,current.text)
    local iconScale=choose(base.iconScale,proposal.iconScale,current.iconScale)
    local textScale=choose(base.textScale,proposal.textScale,current.textScale)
    if alias==conflict or text==conflict or iconScale==conflict or textScale==conflict then return conflict end
    local function location(t) return {t.x,t.y,t.anchor} end
    local pos=choose(location(base),location(proposal),location(current))
    if pos==conflict then return conflict end
    local result=B.copy(current)
    result.x,result.y,result.anchor=pos[1],pos[2],pos[3]
    result.alias,result.text=alias,text
    result.iconScale,result.textScale=iconScale,textScale
    return result
end

local function combine(base,proposal,current,tokens)
    local left,right,p,c,currentEnd,last=slots(base,proposal,current,tokens)
    if not left then return end
    local out,indices,roles={},{},{}
    for id=1,#base do
        if not right[id] and left[id] and not equal(base[id],left[id]) then return end
    end
    -- Preserve host order, then append any placements unique to the proposal.
    for i=1,#c+last-currentEnd do
        local id=c[i] or currentEnd+i-#c
        local row=mergeRow(base[id],left[id],right[id])
        if row==conflict then return end
        if row then
            if tokens then
                if B.isRole(row.kind) then
                    local role=row.kind..row.num
                    -- Preserve current assignments. Wire.encode fills the
                    -- gaps after all noncolliding numbers have been reserved.
                    if roles[role] then row.num=nil else roles[role]=true end
                elseif id>currentEnd then
                    local page={tokens=out}
                    if row.kind=="p" and B.findPlayer(page,row.name)
                        or B.isMark(row.kind) and B.findMark(page,row.kind) then return end
                end
            end
            out[#out+1]=row
            indices[id]=#out
        end
    end
    return out,p,c,indices
end

local function samePage(a,b)
    return a.room==b.room and equal(a.tokens,b.tokens) and equal(a.arrows,b.arrows) and equal(a.danger,b.danger)
end

local function mergePaint(base,proposal,current)
    local result=choose(base,proposal,current)
    if result~=conflict then return result and B.copy(result) end
    -- Only concurrent additions can safely be concatenated. Never restore
    -- a deleted stroke by guessing which mark the other author removed.
    if not proposal or not current then return conflict end
    for i,stroke in ipairs(base or {}) do
        if not equal(proposal[i],stroke) or not equal(current[i],stroke) then return conflict end
    end
    local combined=B.copy(current)
    for i=(base and #base or 0)+1,#proposal do combined[#combined+1]=B.copy(proposal[i]) end
    return combined
end

local function mergePage(base,proposal,current)
    if samePage(base,proposal) or samePage(proposal,current) then return B.copy(current) end
    if samePage(base,current) then return B.copy(proposal) end
    local room=choose(base.room,proposal.room,current.room)
    if room==conflict then return end
    local page=B.empty(room)
    page.danger=mergePaint(base.danger,proposal.danger,current.danger)
    if page.danger==conflict then return end
    local p,c,indices
    page.tokens,p,c,indices=combine(base.tokens,B.copy(proposal.tokens),B.copy(current.tokens),true)
    if not page.tokens or not remap(page.tokens,indices) then return end
    local pa,ca=B.copy(proposal.arrows),B.copy(current.arrows)
    if not remap(pa,p) or not remap(ca,c) then return end
    page.arrows=combine(base.arrows,pa,ca,false)
    if not page.arrows or not remap(page.arrows,indices) then return end
    return page
end

local function positions(ids)
    local result={}
    for i,id in ipairs(ids) do result[id]=i end
    return result
end

local function merge(base,proposal,current)
    local named=base.phaseIds~=nil
    for _,plan in ipairs({proposal,current}) do
        if plan.boss~=base.boss or (plan.small==true)~=(base.small==true)
            or (plan.phaseIds~=nil)~=named then return end
    end
    local plain={1,2,3,4}
    local b,p,c=base.phaseIds or plain,proposal.phaseIds or plain,current.phaseIds or plain
    local ids=choose(b,p,c)
    if ids==conflict then return end
    local bi,pi,ci,oi=positions(b),positions(p),positions(c),positions(ids)
    local result={boss=current.boss,small=current.small,pages={}}
    if named then result.phaseIds,result.phaseNames=B.copy(ids),{} end
    -- A deleted phase can only disappear if the other editor left it alone.
    for i,id in ipairs(b) do
        if not oi[id] then
            local other,j=proposal,pi[id]
            if not j then other,j=current,ci[id] end
            if j and (base.phaseNames[i]~=other.phaseNames[j]
                or not samePage(base.pages[i],other.pages[j])) then return end
        end
    end
    for i,id in ipairs(ids) do
        local a,l,r=bi[id],pi[id],ci[id]
        if a then
            if named then
                local name=choose(base.phaseNames[a],proposal.phaseNames[l],current.phaseNames[r])
                if name==conflict then return end
                result.phaseNames[i]=name
            end
            result.pages[i]=mergePage(base.pages[a],proposal.pages[l],current.pages[r])
            if not result.pages[i] then return end
        else
            if l and r and (proposal.phaseNames[l]~=current.phaseNames[r]
                or not samePage(proposal.pages[l],current.pages[r])) then return end
            local source=l and proposal or current
            result.pages[i]=B.copy(source.pages[l or r])
            result.phaseNames[i]=source.phaseNames[l or r]
        end
    end
    for i=#ids+1,B.PHASES do result.pages[i]=B.empty() end
    -- Navigation belongs to the stable phase ID, not its old array index.
    local before,requested,live=b[base.active],p[proposal.active],c[current.active]
    result.active=oi[live~=before and live or requested] or oi[live] or oi[requested]
    if result.active and W.encode(result) then return result end
end

function Merge.rebase(base,proposal,current)
    local result=merge(base,proposal,current)
    if result then return result end
    return nil,"conflict"
end
