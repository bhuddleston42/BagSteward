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

-- Plan actual recipes over the remaining ranks of each trained profession.
local catalogByLine={}
for _,recipe in pairs(BS.BankTrainingCatalog) do
    local line=recipe.line
    catalogByLine[line]=catalogByLine[line] or {}
    table.insert(catalogByLine[line],recipe)
end

local function choices(skill,book,held)
    local rows,seen={},{}
    local function include(r,learn,known)
        local limits=BS.BankRecipeRanks[r.id]
        if not limits or limits[1]~=skill.line or limits[3]<=skill.rank or seen[r.id] then return end
        if not r.reagents or #r.reagents==0 then return end
        for _,m in ipairs(r.reagents) do
            if not m.ids or #m.ids~=1 or not m.quantity or m.quantity<=0 then return end
        end
        seen[r.id]=true
        rows[#rows+1]={r=r,learn=learn,known=known,yellow=limits[2],grey=limits[3]}
    end
    for _,r in ipairs(book and book.items or {}) do include(r,0,true) end
    for _,r in ipairs(catalogByLine[skill.line] or {}) do
        if not r.pattern or (held and held[r.pattern] and not r.prerequisite) then include(r,r.learn,false) end
    end
    return rows
end

local function take(pool,id,n)
    local used=math.min(pool[id] or 0,n)
    pool[id]=(pool[id] or 0)-used
    return used
end

-- With equally supported routes and no comparable prices, forecast only their
-- shared inputs. An arbitrary recipe ID cannot establish demand for one meat.
local function sharedRoute(tied,cache)
    table.sort(tied,function(a,b) return a.r.id<b.r.id end)
    local keys={}
    for _,entry in ipairs(tied) do keys[#keys+1]=entry.r.id end
    local key=table.concat(keys,",")
    if cache[key] then return cache[key] end
    local shared={}
    for _,m in ipairs(tied[1].r.reagents) do shared[m.ids[1]]=m.quantity end
    for j=2,#tied do
        local inputs={}
        for _,m in ipairs(tied[j].r.reagents) do inputs[m.ids[1]]=m.quantity end
        for id,n in pairs(shared) do shared[id]=inputs[id] and math.min(n,inputs[id]) end
    end
    local bill={}
    for id,n in pairs(shared) do bill[#bill+1]={ids={id},quantity=n} end
    local entry={known=true,r={id=0,name="alternative recipes (shared materials)",reagents=bill}}
    cache[key]=entry
    return entry
end

local function planTraining(c,held,bank,forecast,note,steps,prices,stages)
    local own,made,producers={},{},{}
    for id,n in pairs(held) do own[id]=n end
    local function output(r)
        local base=BS.BankTrainingCatalog[r.id] or {}
        return r.outputItemID or tonumber((r.link or ""):match("item:(%d+)")) or base.outputItemID,
            r.minYield or base.minYield or 1
    end
    for _,book in pairs(c.recipes or {}) do
        for _,r in ipairs(book.items or {}) do
            local id=output(r)
            local valid=id and r.reagents and #r.reagents>0
            for _,m in ipairs(r.reagents or {}) do
                if not m.ids or #m.ids~=1 or not m.quantity or m.quantity<1 then valid=false end
            end
            if valid and (not producers[id] or r.id<producers[id].id) then producers[id]=r end
        end
    end
    local function supply(id,n,label,path,depth)
        n=n-take(made,id,n)
        if n<=0 then return end
        local stocked=take(own,id,n)
        stocked=stocked+take(bank,id,n-stocked)
        local missing=n-stocked
        local sub=producers[id]
        if missing>0 and sub and not path[id] then
            path[id]=true
            local _,yield=output(sub)
            local batches=math.ceil(missing/yield)
            for _,m in ipairs(sub.reagents) do
                supply(m.ids[1],batches*m.quantity,label.." via "..sub.name,path,depth)
            end
            path[id]=nil
            add(made,id,batches*yield-missing)
            n=stocked
        end
        if n>0 then
            add(forecast,id,n)
            stages[id]=stages[id] or {}
            add(stages[id],depth,n)
            note(id,("%s: %d for %s"):format(c.name,n,label))
        end
    end
    for _,skill in ipairs(c.skills or {}) do
        local rank,cap=skill.rank,skill.maximum
        local trained=cap
        local tiers={}
        for _,limit in ipairs(BS.BankTrainingCaps[skill.line] or {}) do
            if trained and limit>trained and #tiers<2 then tiers[#tiers+1]=limit; cap=limit end
        end
        if rank and cap and rank>0 and rank<cap and P.craftingLines[skill.line] then
            local rows=choices(skill,c.recipes and c.recipes[skill.line],held)
            -- Compare copper with copper or units with units. Never treat
            -- an unpriced reagent as costing a copper.
            local priced
            local stage,depth=nil,0
            local sharedRoutes={}
            local function materialCost(id,n,path)
                local available=(own[id] or 0)+(bank[id] or 0)+(made[id] or 0)
                if stage and not next(path) then
                    for _,m in ipairs(stage.entry.r.reagents) do
                        if m.ids[1]==id then available=available-m.quantity*stage.crafts end
                    end
                end
                local stocked=math.min(n,math.max(0,available))
                if priced then return prices[id]*(2*n-stocked) end
                local sub=producers[id]
                if not sub or path[id] or stocked==n then return 2*n-stocked end
                local _,yield=output(sub)
                local cost=stocked
                path[id]=true
                for _,m in ipairs(sub.reagents) do
                    cost=cost+materialCost(m.ids[1],m.quantity*(n-stocked)/yield,path)
                end
                path[id]=nil
                return cost
            end
            local function finish()
                if not stage then return end
                local r=stage.entry.r
                local batches=math.ceil(stage.crafts-0.000001)
                local label=("%s %d-%d, %s%s x%d"):format(skill.name,stage.from,rank,
                    stage.entry.known and "" or (stage.entry.r.pattern and "learn from pattern: " or "train "),r.name,batches)
                if stage.from>=trained then label=label.." after raising the profession cap" end
                steps[#steps+1]=c.name.." - "..label
                depth=depth+1
                for _,m in ipairs(r.reagents) do supply(m.ids[1],m.quantity*batches,label,{},depth) end
                local id,yield=output(r)
                if id then add(made,id,batches*yield) end
                stage=nil
            end
            while rank<cap do
                local best,score,expected,tied
                local nextUnlock=cap+1
                priced=prices~=nil
                for _,entry in ipairs(rows) do
                    if entry.learn>rank then nextUnlock=math.min(nextUnlock,entry.learn) end
                    if priced and rank>=entry.learn and rank<entry.grey then
                        for _,m in ipairs(entry.r.reagents) do
                            if not prices[m.ids[1]] then priced=false; break end
                        end
                    end
                end
                for _,entry in ipairs(rows) do
                    if rank>=entry.learn and rank<entry.grey then
                        local chance=math.min(1,(entry.grey-rank)/math.max(1,entry.grey-entry.yellow))
                        local cost,canMake=0,true
                        for _,m in ipairs(entry.r.reagents) do
                            local id=m.ids[1]
                            local value=materialCost(id,m.quantity,{})
                            cost=cost+value
                            if not priced and value>m.quantity then canMake=false end
                        end
                        if priced then cost=cost/chance
                        elseif canMake then cost=1-chance
                        else cost=2 end -- unavailable inputs with unknown prices are incomparable
                        local bridge=nextUnlock<=cap and nextUnlock<entry.grey and chance>=0.25
                        if chance>=0.5 or bridge then
                            if not best or cost<score then
                                best,score,expected,tied=entry,cost,1/chance,nil
                            elseif cost==score then
                                if not priced then
                                    tied=tied or {best}
                                    tied[#tied+1]=entry
                                end
                                if entry.r.id<best.r.id then best,expected=entry,1/chance end
                            end
                        end
                    end
                end
                if tied then best=sharedRoute(tied,sharedRoutes) end
                if stage and (stage.entry~=best or rank==trained or rank==tiers[1]) then finish() end
                if not best and nextUnlock<=cap then
                    steps[#steps+1]=("%s - %s %d-%d: route not established"):format(c.name,skill.name,rank,nextUnlock)
                    rank=nextUnlock
                    depth=depth+1
                elseif not best then
                    steps[#steps+1]=("%s - %s %d/%d - check trainer for the next efficient recipe"):format(c.name,skill.name,rank,cap)
                    break
                else
                    if not stage then stage={entry=best,from=rank,crafts=0} end
                    stage.crafts=stage.crafts+expected
                    rank=rank+1
                end
            end
            finish()
        end
    end
end


local function recorded(snapshot,id)
    for _,entry in ipairs(snapshot and snapshot.items or {}) do
        if entry.id==id then return true end
    end
    return false
end

local function planScrolls(c,scrolls,old,forecast,immediate,stages,note,held,learners,orders,now)
    if old(c.skillsAt) then return end
    for _,skill in ipairs(c.skills or {}) do
        local book=c.recipes and c.recipes[skill.line]
        for _,id in ipairs(scrolls[skill.line] or {}) do
            local data=BS.BankRecipeScrolls[id]
            local spell,rank,prerequisite=data[1],data[3],data[4]
            if skill.rank and skill.maximum and rank<=skill.maximum then
                if not book or old(book.at) or book.partial or type(book.items)~="table" then
                    note(id,c.name..": no current "..skill.name.." recipe book")
                elseif not recorded(book,spell) and (not prerequisite or recorded(c.spells,prerequisite))
                    and not (c.mail and not old(c.mail.at) and recorded(c.mail,id))
                    and not (c.recipeDeliveries and c.recipeDeliveries[id] and c.recipeDeliveries[id]>now) then
                    add(forecast,id,1)
                    if skill.rank>=rank then
                        add(immediate,id,1)
                        if not c.isBanker and not held[id] and not orders[id] and not old(c.bags and c.bags.at) then
                            learners[id]=learners[id] or {}
                            learners[id][#learners[id]+1]={kind="recipe",guid=c.guid,name=c.name,itemID=id,slot=spell,at=book.at}
                        end
                        note(id,c.name..": can learn this recipe ("..skill.name.." "..skill.rank..")")
                    else
                        stages[id]=stages[id] or {}
                        add(stages[id],2,1)
                        note(id,c.name..": can learn at "..skill.name.." "..rank.." (currently "..skill.rank..")")
                    end
                end
            end
        end
    end
end

-- Orders and forecasts for the same recipient overlap. Consumption by two
-- different characters or by two separate activities is additive.
local function planOptionalCraft(c,stock,forecast,stages,note)
    if not stock then return end
    for _,skill in ipairs(c.skills or {}) do
        local offers={}
        for _,r in ipairs(catalogByLine[skill.line] or {}) do
            local limits=BS.BankRecipeRanks[r.id]
            if skill.rank and skill.maximum and r.learn<=skill.maximum and skill.rank<limits[3] and
                (not r.prerequisite or recorded(c.spells,r.prerequisite)) then
                for _,m in ipairs(r.reagents) do
                    local id=m.ids[1]
                    if stock[id] and (forecast[id] or 0)==0 then
                        local best=offers[id]
                        local distance=math.max(0,r.learn-skill.rank)
                        if not best or distance<best.distance or distance==best.distance and
                            (m.quantity<best.quantity or m.quantity==best.quantity and r.id<best.recipe.id) then
                            offers[id]={recipe=r,quantity=m.quantity,distance=distance}
                        end
                    end
                end
            end
        end
        for id,v in pairs(offers) do
            local depth=2+math.ceil(v.distance/25)
            local r=v.recipe
            add(forecast,id,v.quantity)
            stages[id]=stages[id] or {}
            add(stages[id],depth,v.quantity)
            note(id,("%s: optional %s craft, %d for %s at skill %d%s"):format(
                c.name,skill.name,v.quantity,r.name,r.learn,r.pattern and " (pattern required)" or ""))
        end
    end
end

function P.ReadyLearner(c,id,now)
    local r=BS.BankRecipeScrolls[id]
    if not r then return end
    local old=function(at) return not at or now-at>7*86400 end
    local learners={}
    local held=counts(c.bags)
    if c.bank and not old(c.bank.at) and recorded(c.bank,id) then held[id]=1 end
    planScrolls(c,{[r[2]]={id}},old,{},{},{},function() end,held,learners,{},now)
    return learners[id] and learners[id][1]
end

function P.Demand(roster, orders, stockNames, now, stock, prices, optionalStock)
    local needed, reasons, gaps, uncertain = {}, {}, {}, {}
    local function note(id, text)
        reasons[id] = reasons[id] or {}
        table.insert(reasons[id], text)
    end
    local byOwner,credits,steps,bank,firm,horizons = {},{},{},{},{},{}
    for id,n in pairs(stock or {}) do bank[id]=n end
    gaps.lines={}
    for _, order in ipairs(orders or {}) do
        if order.fulfiller and order.remaining > 0 then
            local key = order.requesterGUID or order.requester
            byOwner[key] = byOwner[key] or {}
            add(byOwner[key], order.itemID, order.remaining)
            add(firm,order.itemID,order.remaining)
            note(order.itemID, ("%s ordered %d"):format(order.requester or "Alt", order.remaining))
        end
    end
    local scrolls,seen,learners={},{},{}
    local function consider(id)
        local data=BS.BankRecipeScrolls[id]
        if data and not seen[id] then
            seen[id]=true
            local line=data[2]
            scrolls[line]=scrolls[line] or {}
            table.insert(scrolls[line],id)
        end
    end
    for id in pairs(stock or {}) do consider(id) end
    for _,id in pairs(stockNames or {}) do consider(id) end
    local function old(at) return not at or now - at > 7 * 86400 end
    for _, c in ipairs(roster) do
        local forecast, held = {}, counts(c.bags)
        credits[c.guid]={}
        local flags = {}
        if old(c.bags and c.bags.at) then
            held = {}
            flags[#flags+1] = "bags"
        end
        local deposited={}
        if c.bank and not old(c.bank.at) then
            deposited=counts(c.bank)
            local paired=c.bags and not old(c.bags.at) and math.abs(c.bags.at-c.bank.at)<=60
            for id,n in pairs(deposited) do
                -- A stack may have moved between separate observations.
                held[id]=paired and ((held[id] or 0)+n) or math.max(held[id] or 0,n)
            end
        end
        local staleSkills = old(c.skillsAt)
        if staleSkills then flags[#flags+1] = "professions" end
        if old(c.quests and c.quests.at) or (c.quests and c.quests.partial) then flags[#flags+1] = "quests" end
        local ranks={}
        for _, skill in ipairs(c.skills or {}) do
            if skill.line then ranks[skill.line]=true end
            if staleSkills and P.craftingLines[skill.line] then gaps.lines[skill.line]=true end
            local book = c.recipes and c.recipes[skill.line]
            if old(book and book.at) and skill.rank and skill.maximum and skill.rank < skill.maximum
                and P.craftingLines[skill.line] then
                flags[#flags+1] = skill.name.." recipes"
                if #choices(skill,book)==0 then gaps.lines[skill.line]=true end
            end
        end
        local stages,immediate={},{}
        planScrolls(c,scrolls,old,forecast,immediate,stages,note,held,learners,byOwner[c.guid] or {},now)
        planTraining(c,held,bank,forecast,note,steps,prices,stages)
        if not staleSkills then planOptionalCraft(c,optionalStock,forecast,stages,note) end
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
                    add(immediate,id,o.required)
                    objectiveIDs[id] = true
                    note(id, ("%s: %d for %s"):format(c.name, o.required, q.title))
                end
            end
            if BS.BankQuestItems then
                for id,n in pairs(BS.BankQuestItems(q.id)) do
                    if not objectiveIDs[id] then
                        if n == math.huge then uncertain[id] = q.title
                        else add(forecast,id,n); add(immediate,id,n); note(id, ("%s: %d for %s"):format(c.name,n,q.title)) end
                    end
                end
            end
        end
        local ownOrders = byOwner[c.guid] or {}
        for id,n in pairs(forecast) do
            local credit = math.min(n,held[id] or 0)
            credits[c.guid][id]=math.max(0,credit-(deposited[id] or 0))
            if credit > 0 then note(id, ("%s already has %d toward this"):format(c.name,credit)) end
            add(needed, id, math.max(n-credit, ownOrders[id] or 0))
            local immediateShort=math.max(0,(immediate[id] or 0)-credit)
            local ordered=ownOrders[id] or 0
            add(firm,id,math.max(0,immediateShort-ordered))
            local covered=math.max(0,credit-(immediate[id] or 0))+math.max(0,ordered-immediateShort)
            local depths={}
            for depth in pairs(stages[id] or {}) do depths[#depths+1]=depth end
            table.sort(depths)
            for _,depth in ipairs(depths) do
                local qty=stages[id][depth]
                local remaining=math.max(0,qty-covered)
                covered=math.max(0,covered-qty)
                if remaining>0 then
                    horizons[id]=horizons[id] or {}
                    add(horizons[id],depth,remaining)
                end
            end
            ownOrders[id] = nil
        end
        if #flags > 0 then gaps[#gaps+1] = c.name.." ("..table.concat(flags,", ")..")" end
    end
    for _, group in pairs(byOwner) do
        for id,n in pairs(group) do add(needed,id,n) end
    end
    return needed,reasons,gaps,uncertain,credits,steps,firm,horizons,learners
end

P.craftingLines = {[129]=true,[164]=true,[165]=true,[171]=true,[185]=true,[186]=true,
    [197]=true,[202]=true,[333]=true,[755]=true,[773]=true}

-- Rank alternatives for the whole bank. A training step's weight is 1 / its
-- position within that profession. Only an observed buying price values a
-- replacement. A sale price is what the character receives, never a buy price.
local function sale(i,q,n,cfg)
    if n<=0 then return nil,nil end
    local part,quote=BS.Copy(i),BS.Copy(q)
    if quote.ah and ((quote.confidence or 0)<0.8 or quote.age and quote.age>cfg.maxAge) then quote.ah=nil end
    part.count=n
    if n~=i.count then quote.deposit=nil end
    local v=BS.Evaluate(part,quote,{},cfg)
    if v.ah and v.ah>(v.vendor or 0)+v.threshold then return "Auction",v.ah,v end
    if v.vendor and v.vendor>0 and not i.noValue then return "Vendor",v.vendor,v end
    return nil,nil,v
end

function P.Replacement(q,cfg)
    local ah=q.confidence==1 and q.age and q.age<=cfg.maxAge and not q.capped and q.ah
    if q.vendorBuy and q.vendorBuy>0 and (not ah or q.vendorBuy<=ah) then return q.vendorBuy,"unlimited vendor" end
    if ah and ah>0 then return ah,"auction house" end
end

local function stackDetails(s,cfg,missing,unknown,accept,need)
    local i,q=s.item,s.quote or {}
    local action,proceeds=sale(i,q,i.count,cfg)
    local reason=s.protection
    if not reason then
        if not i.loaded or i.bound==nil or i.locked then reason="Waiting for item details."
        elseif unknown then reason="Quest quantity unknown: "..unknown
        elseif missing and not accept and i.quality~=0 and need and (missing=="all" or not action) then reason="Check missing or older alt records before selling."
        elseif need and not action and not i.bound and q.ah and ((q.confidence or 0)<0.8 or (q.age and q.age>cfg.maxAge)) then
            reason="Refresh the auction price before selling."
        elseif need and not action and not i.bound and not q.ah and i.quality~=0 then reason="No auction price recorded." end
    end
    if not action and not reason then reason="No reliable sale value." end
    local price,source=P.Replacement(q,cfg)
    return {s=s,price=price,source=source,action=action,reason=reason,proceeds=proceeds or 0,
        fixed=s.protection~=nil or i.bound~=false or i.locked or not i.loaded}
end

local function slotOrder(a,b)
    -- Spend mandatory occupied slots and existing bank stacks first.
    if (a.reason~=nil)~=(b.reason~=nil) then return a.reason~=nil end
    if a.s.bank~=b.s.bank then
        if a.s.preferCarried and b.s.preferCarried then return not a.s.bank end
        return a.s.bank
    end
    if a.s.item.count~=b.s.item.count then return a.s.item.count>b.s.item.count end
    if a.s.item.bag~=b.s.item.bag then return a.s.item.bag<b.s.item.bag end
    return a.s.item.slot<b.s.item.slot
end

local function alternatives(group,need,firm,horizon)
    table.sort(group,slotOrder)
    local units,mandatory=0,0
    local limits={ [0]=true }
    for _,v in ipairs(group) do
        if not v.fixed then
            units=units+v.s.item.count
            limits[units]=true
        elseif v.s.letter=="B" and v.s.item.bound==false then mandatory=mandatory+v.s.item.count end
    end
    local target=math.min(units,math.max(0,need-mandatory))
    local hard=math.min(target,math.max(0,firm-mandatory))
    local bands={}
    for depth,n in pairs(horizon or {}) do bands[#bands+1]={depth=depth,n=n} end
    table.sort(bands,function(a,b) return a.depth<b.depth end)
    local softTotal=0
    for _,band in ipairs(bands) do softTotal=softTotal+band.n end
    local position=math.max(0,need-softTotal)
    if position>0 then table.insert(bands,1,{depth=1,n=position}) end
    position=-mandatory
    for _,band in ipairs(bands) do position=position+band.n; limits[position]=true end
    local maxStack
    for _,v in ipairs(group) do
        local i=v.s.item
        if not v.fixed and i.maxStack and i.maxStack>1 then maxStack=i.maxStack end
    end
    -- Pack safely fungible stacks after following the plan. Occupied specialty
    -- bank slots are usable for their current stack only.
    if maxStack then for n=maxStack,target,maxStack do limits[n]=true end end
    limits[target],limits[hard]=true,true
    local function weighted(first,count)
        local stop=first+count
        local start,total=0,0
        for _,band in ipairs(bands) do
            local last=start+band.n
            total=total+math.max(0,math.min(stop,last)-math.max(first,start))/band.depth
            start=last
        end
        return total
    end
    local function measure(n,apply)
        local left,placed,score,slots,packed=n,mandatory,0,0,0
        local unpriced=0
        for _,v in ipairs(group) do
            local s,i=v.s,v.s.item
            local keep=not v.fixed and math.min(left,i.count) or 0
            left=left-keep
            if apply then
                v.keep=s.letter=="B" and i.count or keep
                v.weightedUnits=weighted(placed,keep)
            end
            -- If the step is skipped, the kept units can still be sold. Weight
            -- the saving on the units used; releasing the slot is the alternative.
            local importance=weighted(placed,keep)
            if v.price then score=score+importance*(v.price-v.proceeds/i.count)
            else unpriced=unpriced+importance end
            placed=placed+keep
            if s.bank and v.reason then
                if not s.special then slots=slots+1 end
            elseif s.protection and s.letter=="B" then slots=slots+1
            elseif keep>0 and not (s.bank and s.special) then
                if maxStack then packed=packed+keep else slots=slots+1 end
            end
        end
        if maxStack then slots=slots+math.ceil(packed/maxStack) end
        return {keep=n,slots=slots,score=score,unpriced=unpriced}
    end
    local best={}
    for n in pairs(limits) do
        if n>=hard and n<=target then
            local option=measure(n)
            local prior=best[option.slots]
            if not prior or option.score>prior.score or option.score==prior.score and (option.unpriced>prior.unpriced or option.unpriced==prior.unpriced and n<prior.keep) then best[option.slots]=option end
        end
    end
    local options={}
    for _,o in pairs(best) do options[#options+1]=o end
    table.sort(options,function(a,b) return a.slots<b.slots end)
    return options,measure
end

function P.Build(stacks,needs,reasons,gaps,uncertain,floors,cfg,acceptGaps,firm,horizons,space)
    local plan={rows={},bySlot={},freeable={},gaps=gaps,allocated={}}
    local groups,ids={},{}
    local occupied=0
    for _,s in ipairs(stacks) do
        local id=s.item.id
        if not groups[id] then groups[id]={}; ids[#ids+1]=id end
        local missing=gaps.all and "all" or (#gaps>0 and not gaps.lines)
        for _,line in ipairs(BS.BankReagentLines[id] or {}) do
            if not missing and gaps.lines and gaps.lines[line] then missing=true end
        end
        local g=groups[id]
        g[#g+1]=stackDetails(s,cfg,missing,uncertain[id],acceptGaps,
            gaps.all or (needs[id] or 0)>0 or (firm and (firm[id] or 0)>0) or (floors[id] or 0)>0)
        if s.bank and not s.special then occupied=occupied+1 end
    end
    table.sort(ids)
    local fixedSlots,choices,apply=0,{},{}
    for _,id in ipairs(ids) do
        local hard=math.max(firm and firm[id] or 0,floors[id] or 0)
        local need=math.max(needs[id] or 0,hard)
        choices[id],apply[id]=alternatives(groups[id],need,hard,horizons and horizons[id])
        fixedSlots=fixedSlots+choices[id][1].slots
    end
    -- Multiple-choice knapsack: one quantity per material, one common slot
    -- budget. Each state stores a predecessor for reconstructing the picks.
    local budget=space and math.max(0,space.capacity-space.goal-fixedSlots) or #stacks
    local states={[0]={score=0,unpriced=0}}
    for _,id in ipairs(ids) do
        local nextStates={}
        for used,state in pairs(states) do
            for _,o in ipairs(choices[id]) do
                local usedNow=used+o.slots-choices[id][1].slots
                if usedNow>budget then break end
                local score=state.score+o.score
                local unpriced=state.unpriced+o.unpriced
                local prior=nextStates[usedNow]
                if not prior or score>prior.score or score==prior.score and (unpriced>prior.unpriced or unpriced==prior.unpriced and o.keep<prior.keep) then
                    nextStates[usedNow]={score=score,unpriced=unpriced,prev=state,keep=o.keep}
                end
            end
        end
        states=nextStates
    end
    local best,usage
    for used,state in pairs(states) do
        if not best or state.score>best.score or state.score==best.score and (state.unpriced>best.unpriced or state.unpriced==best.unpriced and used<usage) then best,usage=state,used end
    end
    if space then
        plan.freeNow=space.capacity-occupied
        plan.freeAfter=space.capacity-fixedSlots-usage
        plan.slotGoal=space.goal
    end
    for j=#ids,1,-1 do
        local id=ids[j]
        apply[id](best.keep,true)
        best=best.prev
        local allocated=0
        for _,v in ipairs(groups[id]) do allocated=allocated+v.keep end
        plan.allocated[id]=allocated
        for _,v in ipairs(groups[id]) do
            local s,i=v.s,v.s.item
            local qty,keep=i.count,v.keep
            local extra=qty-keep
            local r={item=i,bank=s.bank,keep=keep,extra=extra,quote=s.quote or {},reason=v.reason,
                protected=s.protection~=nil,notes=reasons[id],floor=floors[id],need=needs[id] or 0,
                replacement=v.price,replacementSource=v.source,allocated=allocated,
                weightedSaving=v.price and v.weightedUnits*((v.price or 0)-v.proceeds/qty),
                saleNow=v.proceeds,saleAction=v.action,spaceLimited=space and allocated<(needs[id] or 0) and
                    choices[id][#choices[id]].slots>choices[id][1].slots and fixedSlots+usage>=space.capacity-space.goal}
            local action,_,value=sale(i,r.quote,extra,cfg)
            r.vendor,r.ah=value and value.vendor,value and value.ah
            r.surplusAction=v.reason and "Review" or action or "Review"
            if s.protection then r.verdict,r.letter=s.verdict or "Keep",s.letter or "K"
            elseif keep>0 then r.verdict,r.letter="Bank","B"
            elseif r.surplusAction=="Vendor" then r.verdict,r.letter="Vendor","V"
            elseif r.surplusAction=="Auction" then r.verdict,r.letter="Auction","A"
            else r.verdict,r.letter="Review","?" end
            if s.bank and not s.special and keep==0 and (r.letter=="A" or r.letter=="V") then plan.freeable[#plan.freeable+1]=r end
            plan.rows[#plan.rows+1]=r
            plan.bySlot[i.bag..":"..i.slot]=r
        end
    end
    local function order(a,b)
        if a.item.name~=b.item.name then return a.item.name<b.item.name end
        if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
        return a.item.slot<b.item.slot
    end
    table.sort(plan.rows,order)
    table.sort(plan.freeable,order)
    return plan
end
