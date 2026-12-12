local _, BS = ...
local P = {}
BS.BankPlanner = P

local function add(t, id, n)
    t[id] = (t[id] or 0) + n
end

local function counts(snapshot)
    local result = {}
    for _, item in ipairs(snapshot and snapshot.items or {}) do
        add(result, item.id, item.count or 1)
    end
    return result
end

-- Choose one modest training batch per profession. Never reserve every recipe
-- someone knows, or count interchangeable reagents as separate requirements.
local function training(skill, book)
    local rank = skill.rank
    if not rank or rank<=0 or not skill.maximum then return end
    if skill.line==129 and rank>=50 and rank<80 then return BS.BankStarterRecipes[3276],80 end
    if skill.line==129 and rank>0 and rank<40 then return BS.BankStarterRecipes[3275],40 end
    if rank >= skill.maximum then return end
    local best, bestScore
    for _, recipe in ipairs(book and book.items or {}) do
        local limits = BS.BankRecipeRanks[recipe.id]
        if limits and limits[1] == skill.line and limits[3] > rank and recipe.reagents and #recipe.reagents > 0 then
            local units = 0
            for _, reagent in ipairs(recipe.reagents) do
                if #reagent.ids ~= 1 then units = math.huge; break end
                units = units + reagent.quantity
            end
            -- Prefer reliable gains, then the smaller material bill.
            local score = units * (rank < limits[2] and 1 or 2)
            if units < math.huge and (not best or score < bestScore or
                (score == bestScore and recipe.id < best.id)) then
                best, bestScore = recipe, score
            end
        end
    end
    local goal = math.min(skill.maximum, rank + 5)
    if not best and not book then
        for id,recipe in pairs(BS.BankStarterRecipes) do
            local limits=BS.BankRecipeRanks[id]
            if limits[1]==skill.line and rank<limits[3] and id~=3276 then
                best=recipe
                break
            end
        end
    end
    return best, goal
end

-- Orders and forecasts for the same recipient overlap. Consumption by two
-- different characters or by two separate activities is additive.
function P.Demand(roster, orders, stockNames, now)
    local needed, reasons, gaps, uncertain = {}, {}, {}, {}
    local function note(id, text)
        reasons[id] = reasons[id] or {}
        table.insert(reasons[id], text)
    end
    local byOwner,credits = {},{}
    gaps.lines={}
    for _, order in ipairs(orders or {}) do
        if order.fulfiller and order.remaining > 0 then
            local key = order.requesterGUID or order.requester
            byOwner[key] = byOwner[key] or {}
            add(byOwner[key], order.itemID, order.remaining)
            note(order.itemID, ("%s ordered %d"):format(order.requester or "Alt", order.remaining))
        end
    end
    local function old(at) return not at or now - at > 7 * 86400 end
    for _, c in ipairs(roster) do
        local forecast, held = {}, counts(c.bags)
        credits[c.guid]={}
        local flags = {}
        if old(c.bags and c.bags.at) then
            held = {}
            flags[#flags+1] = "bags"
        end
        if old(c.skillsAt) then flags[#flags+1] = "professions"; gaps.skills=true end
        if old(c.quests and c.quests.at) or (c.quests and c.quests.partial) then flags[#flags+1] = "quests"; gaps.quests=true end
        local ranks={}
        for _, skill in ipairs(c.skills or {}) do
            if skill.line then ranks[skill.line]=true end
            local book = c.recipes and c.recipes[skill.line]
            local recipe, goal = training(skill, book)
            if old(book and book.at) and skill.rank and skill.maximum and skill.rank < skill.maximum
                and P.craftingLines[skill.line] then
                flags[#flags+1] = skill.name.." recipes"
                if not recipe or book then gaps.lines[skill.line]=true end
            end
            if recipe then
                local crafts = math.min(goal, (BS.BankRecipeRanks[recipe.id] or {})[3] or goal) - skill.rank
                for _, r in ipairs(recipe.reagents) do
                    local id, n = r.ids[1], r.quantity * crafts
                    add(forecast, id, n)
                    note(id, ("%s: %d for %s (%d to %d, estimated minimum)"):format(
                        c.name, n, recipe.name, skill.rank, skill.rank + crafts))
                end
            end
        end
        local function unknownRank(line,name)
            if not ranks[line] then
                flags[#flags+1]=name.." rank"
                gaps.lines[line]=true
                ranks[line]=true
            end
        end
        for line,book in pairs(c.recipes or {}) do
            if book.items and #book.items>0 then unknownRank(line,book.name or "Profession") end
        end
        if not ranks[129] then
            for _,spell in ipairs(c.spells and c.spells.items or {}) do
                if spell.name=="First Aid" then unknownRank(129,"First Aid"); break end
            end
        end
        for _, q in ipairs(c.quests and c.quests.items or {}) do
            local objectiveIDs = {}
            for _, o in ipairs(q.objectives or {}) do
                local label = (o.text or ""):match("^(.-):%s*%d+%s*/%s*%d+")
                local id = o.itemID or (label and stockNames[label:lower()])
                if o.type == "item" and id and o.required and o.required > 0 then
                    add(forecast, id, o.required)
                    objectiveIDs[id] = true
                    note(id, ("%s: %d for %s"):format(c.name, o.required, q.title))
                end
            end
            if BS.BankQuestItems then
                for id,n in pairs(BS.BankQuestItems(q.id)) do
                    if not objectiveIDs[id] then
                        if n == math.huge then uncertain[id] = q.title
                        else add(forecast,id,n); note(id, ("%s: %d for %s"):format(c.name,n,q.title)) end
                    end
                end
            end
        end
        local ownOrders = byOwner[c.guid] or {}
        for id,n in pairs(forecast) do
            local credit = math.min(n,held[id] or 0)
            credits[c.guid][id]=credit
            if credit > 0 then note(id, ("%s carries %d toward this"):format(c.name,credit)) end
            add(needed, id, math.max(n-credit, ownOrders[id] or 0))
            ownOrders[id] = nil
        end
        if #flags > 0 then gaps[#gaps+1] = c.name.." ("..table.concat(flags,", ")..")" end
    end
    for _, group in pairs(byOwner) do
        for id,n in pairs(group) do add(needed,id,n) end
    end
    return needed,reasons,gaps,uncertain,credits
end

P.craftingLines = {[129]=true,[164]=true,[165]=true,[171]=true,[185]=true,[186]=true,
    [197]=true,[202]=true,[333]=true,[755]=true,[773]=true}

function P.Build(stacks, needs, reasons, gaps, uncertain, floors, cfg, acceptGaps)
    local plan = {rows={}, bySlot={}, freeable={}, gaps=gaps}
    local groups = {}
    for _, stack in ipairs(stacks) do
        local id = stack.item.id
        groups[id] = groups[id] or {}
        table.insert(groups[id], stack)
    end
    for id,group in pairs(groups) do
        local left = math.max(needs[id] or 0, floors[id] or 0)
        local missing=gaps.all or gaps.quests or (#gaps>0 and not gaps.lines)
        for _,line in ipairs(BS.BankReagentLines[id] or {}) do
            if gaps.skills or (gaps.lines and gaps.lines[line]) then missing=true end
        end
        table.sort(group,function(a,b)
            if a.bank ~= b.bank then return a.bank end
            if a.item.count ~= b.item.count then return a.item.count > b.item.count end
            if a.item.bag ~= b.item.bag then return a.item.bag < b.item.bag end
            return a.item.slot < b.item.slot
        end)
        for _, s in ipairs(group) do
            local i,q = s.item,s.quote or {}
            local qty = i.count
            local reserved = i.bound == false and (not s.protection or s.letter=="B") and math.min(qty,left) or 0
            left = left-reserved
            local extra = qty-reserved
            local row = {item=i,bank=s.bank,keep=reserved,extra=extra,quote=q,reason=s.protection,
                protected=s.protection~=nil,notes=reasons[id],floor=floors[id],need=needs[id] or 0}
            local verdict,letter = "Review","?"
            if s.protection then
                verdict,letter=s.verdict or "Keep",s.letter or "K"
            elseif extra == 0 then verdict,letter="Bank","B"
            elseif not i.loaded or i.bound == nil or i.locked then row.reason="Waiting for item details."
            elseif uncertain[id] then row.reason="Quest quantity unknown: "..uncertain[id]
            elseif missing and not acceptGaps and (i.quality~=0 or (needs[id] or 0)>0) then
                row.reason="Check missing or older alt records before selling."
            elseif i.gear or (i.equipLoc and i.equipLoc~="") then row.reason="Check equipment for alt upgrades."
            elseif q.ah and (not q.confidence or q.confidence<0.8 or (q.age and q.age>cfg.maxAge)) and not i.bound then
                row.reason="Refresh the auction price before selling."
            elseif not q.ah and i.quality~=0 and not i.bound then row.reason="No auction price recorded."
            else
                local part = {}
                for k,v in pairs(i) do part[k]=v end
                part.count=extra
                local quote = BS.Copy(q)
                if extra ~= qty then quote.deposit=nil end
                local value=BS.Evaluate(part,quote,{},cfg)
                row.vendor,row.ah=value.vendor,value.ah
                if value.ah and value.ah > (value.vendor or 0)+value.threshold then verdict,letter="Auction","A"
                elseif value.vendor and value.vendor>0 and not i.noValue then verdict,letter="Vendor","V"
                else row.reason="No reliable sale value." end
            end
            row.surplusAction=verdict
            if reserved>0 and extra>0 and not s.protection then verdict,letter="Bank","B" end
            row.verdict,row.letter=verdict,letter
            plan.rows[#plan.rows+1]=row
            plan.bySlot[i.bag..":"..i.slot]=row
            if s.bank and reserved==0 and (letter=="A" or letter=="V") then
                row.cost=math.max(0,math.max(q.ah or 0,i.vendor or 0)*qty -
                    (letter=="A" and row.ah or row.vendor))
                plan.freeable[#plan.freeable+1]=row
            end
        end
    end
    local function order(a,b)
        if a.item.name~=b.item.name then return a.item.name<b.item.name end
        if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
        return a.item.slot<b.item.slot
    end
    table.sort(plan.rows,order)
    table.sort(plan.freeable,function(a,b)
        if a.cost~=b.cost then return a.cost<b.cost end
        return order(a,b)
    end)
    return plan
end
