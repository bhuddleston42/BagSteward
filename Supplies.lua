local _, BS = ...
local labels = {bandage="bandage", food="food", drink="water", health="healing potion", mana="mana potion", pet="pet food"}
local potionPools = {}
local lastPetFood
local function Plain(v)
    return not (issecretvalue and issecretvalue(v))
end

-- The client's answer includes the current pet's diet. Player food tiers and
-- ItemTree's buff/reagent classifications do not decide whether a pet can eat.
local function PetContext()
    if not UnitClass or select(2,UnitClass("player"))~="HUNTER" then
        lastPetFood=nil
        return
    end
    local present=UnitExists and UnitExists("pet")
    local guid=present and UnitGUID and UnitGUID("pet")
    if guid and Plain(guid) then
        if not lastPetFood or lastPetFood.guid~=guid then lastPetFood={guid=guid,eats={}} end
        return {snapshot=lastPetFood,read=not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("pet"))}
    end
    -- A dismissed/dead pet or briefly missing API answer must not immediately
    -- turn its known working food into a mail/discard suggestion.
    if lastPetFood then return {snapshot=lastPetFood} end
end

function BS.PetSupplyInfo(item,facts,ctx)
    if not BS.KeepEnabled("keepPet") then return end
    local pet=ctx.petFood
    local keep=facts and facts.keep
    if not pet or not item.loaded or (keep and keep.never) then return end
    local eats=pet.snapshot.eats[item.id]
    local ask=pet.read and C_PetInfo and C_PetInfo.CanPetEatItem
    if ask then
        local ok,value=pcall(ask,item.id)
        if ok and Plain(value) and type(value)=="boolean" then
            eats=value
            pet.snapshot.eats[item.id]=value
        end
    end
    if eats==true then
        return {strength=tonumber(item.requiredLevel) or 0,pools={"pet"},item=item}
    end
end

-- Keep the provider's class/spec and carried-buff comparison, rather than
-- inventing another set of food-stat weights. A stronger *healing* food does
-- not replace a class-appropriate stat buff or a useful XP-food buff.
function BS.BuffSupplyInfo(item,facts,ctx)
    if not BS.KeepEnabled("keepBuffs") then return end
    local keep=facts and facts.keep
    local c=keep and keep.consumable
    if not facts or facts.known==false or not keep or keep.off or keep.never or
        not item.loaded or not c or c.judged~=true or c.notFood or
        (c.buffFood~=true and c.xpFood~=true) then return end
    if c.why~=nil and c.why~="weak" and c.why~="rested" then return end
    if type(item.requiredLevel)~="number" or item.requiredLevel>(ctx.level or UnitLevel("player")) then return end
    -- The public facts say which foods are wanted and not bettered, but don't
    -- rank incomparable buff families. Retain one stack per such food; do not
    -- guess that a different stat/XP effect supersedes it.
    return {strength=0,pools={"buff:"..item.id},
        label=c.buffFood and "class-appropriate food buff" or "XP food buff",item=item}
end

-- ItemTree exposes potion strength but not its resource pool. Read the client's
-- localized tooltip only to separate pools; never infer usefulness or amounts.
local function Pools(item)
    local cached = potionPools[item.id]
    if cached then return cached end
    local ok, data
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        ok, data = pcall(C_TooltipInfo.GetItemByID, item.id)
    end
    local health, mana = false, false
    local h, m = HEALTH or HEALTH_POINTS, MANA
    h = type(h)=="string" and h:lower() or nil
    m = type(m)=="string" and m:lower() or nil
    for _, line in ipairs(ok and type(data)=="table" and data.lines or {}) do
        local text = line.leftText
        if Plain(text) and type(text)=="string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
            health = health or (h and text:find(h,1,true)~=nil) or false
            mana = mana or (m and text:find(m,1,true)~=nil) or false
        end
    end
    local pools = {}
    if health then pools[#pools+1]="health" end
    if mana then pools[#pools+1]="mana" end
    if #pools==0 then
        -- Unidentified potions cannot displace a known health/mana supply.
        return {"potion:"..item.id}
    end
    potionPools[item.id] = pools
    return pools
end

-- Unrestricted Forever bandages, using the same healing and First Aid
-- requirements as Macro Steward. Battleground-only items need extra checks.
local bandages = {
    [1251]={84,1}, [2581]={144,20}, [3530]={203,50}, [3531]={378,75},
    [6450]={504,100}, [6451]={800,125}, [8544]={1000,150}, [8545]={1384,175},
    [14529]={1704,200}, [14530]={2504,225}, [23684]={3130,225},
}

local supplyRules={food="keepFood",drink="keepWater",potion="keepPotions",bandage="keepBandages"}
function BS.SupplyInfo(item, facts, ctx)
    local keep = facts and facts.keep
    local bandage=bandages[item.id]
    if bandage and not BS.KeepEnabled("keepBandages") then return end
    if bandage and item.loaded and not (keep and (keep.off or keep.never)) then
        local read=C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
        if read then
            local ok,skill=pcall(read,2942)
            local rank=ok and skill and skill.rank
            if Plain(rank) and type(rank)=="number" then
                ctx.bandageRank=rank
                if rank<bandage[2] or (item.requiredLevel or 0)>(ctx.level or UnitLevel("player")) then return end
                return {strength=bandage[1],pools={"bandage"}}
            end
        end
    end
    local c = keep and keep.consumable
    if not facts or facts.known==false or not keep or keep.off or keep.never or
        not item.loaded or not c or c.judged~=true or c.notFood then return end
    if not supplyRules[c.kind] or not BS.KeepEnabled(supplyRules[c.kind]) then return end
    -- These reasons have already passed ItemTree's class/skill/use gates.
    -- Weakness and a better tier are the only rejections this rule overrides.
    if c.why~=nil and c.why~="weak" and c.why~="better" then return end
    if type(c.restore)~="number" or not Plain(c.restore) or c.restore<=0 then return end
    if type(item.requiredLevel)~="number" or item.requiredLevel>(ctx.level or UnitLevel("player")) then return end
    return {strength=c.restore, pools=c.kind=="potion" and Pools(item) or {c.kind}}
end

local function Slot(item) return tostring(item.bag)..":"..tostring(item.slot) end

function BS.BandageComparison(item,ctx)
    local data=bandages[item.id]
    if not data or not ctx.supplies or item.incoming then return end
    if not BS.KeepEnabled("keepBandages") then return "Best bandages is off in Settings → Keep rules." end
    local best=ctx.supplies.best.bandage
    local skill=ctx.bandageRank
    if skill and skill<data[2] then
        return ("Best bandages · Requires First Aid %d. Your skill is %d."):format(data[2],skill)
    end
    if not best or Slot(best.item)==Slot(item) then return end
    local i=best.item
    return ("Best bandages · %s × %d in bag %d, slot %d restores %d health each. %s"):format(
        i.name or i.link or ("Item "..i.id),i.count,i.bag,i.slot,best.strength,
        data[1]==best.strength and "Equal healing favors the larger stack, then bag and slot order."
            or ("This stack restores "..data[1].." each."))
end

local function stackBefore(a,b)
    if a.count~=b.count then return a.count>b.count end
    if a.bag~=b.bag then return a.bag<b.bag end
    return a.slot<b.slot
end

-- A known quest bill covers units across the bags once. Checking only whether
-- each whole stack can be removed would mark every copy spare when two stacks
-- each contain enough for the same turn-in.
local function questReserves(items)
    local result,groups={},{}
    for _,item in ipairs(items) do
        local use=item.questUse
        if use and type(use.required)=="number" and use.required>0 then
            local group=groups[item.id] or {}
            group[#group+1]=item
            groups[item.id]=group
        end
    end
    for _,group in pairs(groups) do
        table.sort(group,stackBefore)
        local remaining=group[1].questUse.required
        for _,item in ipairs(group) do
            local quantity=math.min(item.count,remaining)
            result[Slot(item)]={id=item.id,link=item.link,count=item.count,quantity=quantity}
            remaining=remaining-quantity
        end
    end
    return result
end

function BS.QuestReserveUnits(item,ctx,cfg,storage)
    if not cfg.ignoreQuest or (ctx.releasedQuestKeeps and ctx.releasedQuestKeeps[item.id]) then return end
    if item.questUse then
        if item.permanentQuest or item.classID==12 then return item.count end
        local entry=ctx.questReserves and ctx.questReserves[Slot(item)]
        if entry and entry.id==item.id and entry.link==item.link and entry.count==item.count then
            return entry.quantity
        end
        return item.questUse.blocked and item.count or nil
    end
    if BS.IsQuestKept(item,cfg,ctx.releasedQuestKeeps) and
        (not storage or item.permanentQuest or (item.questID and BS.questNeeds and BS.questNeeds.active and BS.questNeeds.active[item.questID])) then
        return item.count
    end
end

local function castReserves(items,ctx)
    local player=UnitGUID and UnitGUID("player")
    local chars=AltSteward and AltSteward.db and AltSteward.db.characters
    local book=chars and chars[player] and chars[player].spells
    local needs=BS.CastNeeds(book,true)
    ctx.castNeeds=needs
    local result,stacks={},{}
    for _,i in ipairs(items) do
        if needs[i.id] then stacks[#stacks+1]=i end
    end
    table.sort(stacks,stackBefore)
    local allocated={}
    for _,i in ipairs(stacks) do
        local need=needs[i.id]
        local available=i.count-(BS.QuestReserveUnits(i,ctx,BS.db or BS.defaults) or 0)
        local n=math.min(available,need.quantity-(allocated[i.id] or 0))
        if n>0 then
            result[Slot(i)]={id=i.id,link=i.link,count=i.count,units=n,spell=need.spell,perCast=need.perCast}
            allocated[i.id]=(allocated[i.id] or 0)+n
        end
    end
    return result
end

local professionSource
local function professionReserves(items,ctx)
    local result = {}
    local source = ProfessionStewardAPI
    if not (source and source.GetMaterialReservations) then return result end
    if source ~= professionSource and source.OnMaterialPlansChanged then
        source.OnMaterialPlansChanged(function() BS.QueueScan() end)
        professionSource = source
    end
    local needs, stacks = source.GetMaterialReservations(), {}
    for _, item in ipairs(items) do
        if needs[item.id] then
            local group = stacks[item.id] or {}
            group[#group+1] = item
            stacks[item.id] = group
        end
    end
    for id, group in pairs(stacks) do
        table.sort(group,stackBefore)
        local need = needs[id]
        local remaining = need.quantity
        for _, item in ipairs(group) do
            if remaining<=0 then break end
            local alreadyClaimed=BS.QuestReserveUnits(item,ctx,BS.db or BS.defaults) or 0
            local cast=ctx.castReserves and ctx.castReserves[Slot(item)]
            local quantity=math.min(remaining,item.count-alreadyClaimed-(cast and cast.units or 0))
            if quantity>0 then
                result[Slot(item)]={id=id,link=item.link,count=item.count,quantity=quantity,project=need.project}
                remaining=remaining-quantity
            end
        end
    end
    return result
end

function BS.ProfessionReserve(item,ctx)
    if item.bag == nil or item.slot == nil then return end
    local row = ctx.professionReserves and ctx.professionReserves[Slot(item)]
    if row and row.id == item.id and row.link == item.link and row.count == item.count then return row end
end

local function Better(a,b)
    if not b or a.strength~=b.strength then return not b or a.strength>b.strength end
    if a.item.count~=b.item.count then return a.item.count>b.item.count end
    if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
    return a.item.slot<b.item.slot
end

-- ItemTree reports one material requirement for the character. Share it
-- between carried stacks, crediting the project's overlapping profession use.
local function materialClaims(items,ctx)
    local groups,result={},{}
    for _,item in ipairs(items) do
        local facts=item.supplyFacts
        local keep=facts and facts.keep
        if item.classID==7 and keep and not (keep.always or keep.off or keep.never or keep.camp or keep.toy
            or keep.action and keep.action.now) then
            local parts=keep.upToParts or {}
            local route=facts.route and tonumber(facts.route.need)
            if (tonumber(parts.route) or 0)>0 then route=parts.route end
            local crates=BS.KeepEnabled("keepCrates") and tonumber(parts.crates) or 0
            if route==nil and not (facts.quests and facts.quests.keepUpTo) then route=tonumber(keep.need) end
            if not BS.KeepEnabled("keepTraining") then route=0 end
            if (route or 0)>0 or crates>0 or (tonumber(parts.stock) or 0)>0
                or route==0 and facts.route and facts.route.needed then
                local group=groups[item.id] or {items={},route=0,crates=0,project=0}
                groups[item.id]=group
                if BS.KeepEnabled("keepTraining") then
                    group.route=math.max(group.route,route or 0,tonumber(parts.stock) or 0,tonumber(keep.stock and keep.stock.cap) or 0)
                end
                group.crates=math.max(group.crates,crates)
                local project=BS.ProfessionReserve(item,ctx)
                group.project=group.project+(project and project.quantity or 0)
                group.items[#group.items+1]=item
            end
        end
    end
    for _,group in pairs(groups) do
        table.sort(group.items,stackBefore)
        local remaining=math.max(0,group.route-group.project)+group.crates
        for _,item in ipairs(group.items) do
            local project=BS.ProfessionReserve(item,ctx)
            local used=(project and project.quantity or 0)+(BS.QuestReserveUnits(item,ctx,BS.db or BS.defaults) or 0)
            local units=math.min(remaining,math.max(0,item.count-used))
            result[Slot(item)]={id=item.id,link=item.link,count=item.count,quantity=units,
                route=group.route,crates=group.crates}
            remaining=remaining-units
        end
    end
    return result
end

-- Index the game's action slots, including paged bars. A macro counts only
-- when the client resolves an item link. Spell IDs can overlap item IDs.
local actionSlots, actionItems, pendingBars
local function actionItem(slot)
    local ok,kind,id=pcall(GetActionInfo,slot)
    if not ok or not Plain(kind) or not Plain(id) or type(id)~="number" or id<=0 then return end
    if kind=="item" then return id end
    if kind=="macro" and GetMacroItem then
        local found,_,link=pcall(GetMacroItem,id)
        if found and Plain(link) and type(link)=="string" then
            local item=link:match("item:(%d+)")
            if item then
                local okName,name=pcall(GetMacroInfo,id)
                if not okName or not Plain(name) or type(name)~="string" or name=="" then name="#"..id end
                return tonumber(item),name:gsub("|","||")
            end
        end
    end
end

local function reference(slot)
    local id,macro=actionItem(slot)
    if not id then return end
    local source="action bar slot "..slot
    if macro then source=source.." (macro "..macro..")" end
    return id,source
end

local function barItems()
    if not actionItems then
        actionItems,actionSlots={},{}
        if GetActionInfo then
            for slot=1,MAX_ACTION_BUTTONS or 180 do
                local id,source=reference(slot)
                if id then
                    actionSlots[slot]={id=id,source=source}
                    actionItems[id]=actionItems[id] and (actionItems[id]..", "..source) or source
                end
            end
        end
    end
    return actionItems
end

function BS.ActionBarChanged(slot)
    if not BS.KeepEnabled("keepActionBar") then actionItems=nil; return end
    if pendingBars then actionItems=nil; return end
    if slot and slot>0 and actionItems and GetActionInfo then
        local id,source=reference(slot)
        local old=actionSlots[slot]
        if (not id and not old) or (old and old.id==id and old.source==source) then return end
    end
    actionItems=nil
    pendingBars=true
    -- Coalesce rebuilds. A move or macro rename changes the explanation.
    C_Timer.After(0.1,function()
        pendingBars=nil
        if not BS.KeepEnabled("keepActionBar") or not BS.context then return end
        local old,new=BS.context.actionItems or {},barItems()
        for id,source in pairs(old) do if new[id]~=source then BS.QueueScan();return end end
        for id in pairs(new) do if not old[id] then BS.QueueScan();return end end
    end)
end

function BS.BuildSupplyContext(items, ctx)
    if BS.KeepEnabled("keepActionBar") then ctx.actionItems=barItems()
    else ctx.actionItems=nil; actionItems=nil end
    ctx.bandageRank=nil
    local supplies = {best={}, reserves={}}
    ctx.supplies = supplies
    ctx.questReserves = questReserves(items)
    ctx.castReserves = BS.KeepEnabled("keepCast") and castReserves(items,ctx) or {}
    ctx.professionReserves = BS.KeepEnabled("keepProjects") and professionReserves(items,ctx) or {}
    if BS.ActiveEvaluator()~="practical" then return end
    ctx.petFood=PetContext()
    for _, item in ipairs(items) do
        local facts = BS.ItemTreeFacts(item)
        item.supplyFacts = facts
        local info = not (ctx.releasedKeeps and ctx.releasedKeeps[item.id])
            and not (ctx.banked and ctx.banked[item.id]) and BS.SupplyInfo(item,facts,ctx)
        if info then
            info.item = item
            for _, pool in ipairs(info.pools) do
                if Better(info,supplies.best[pool]) then supplies.best[pool]=info end
            end
        end
        local petInfo=not (ctx.releasedKeeps and ctx.releasedKeeps[item.id])
            and not (ctx.banked and ctx.banked[item.id]) and BS.PetSupplyInfo(item,facts,ctx)
        if petInfo and Better(petInfo,supplies.best.pet) then supplies.best.pet=petInfo end
        local buffInfo=not (ctx.releasedKeeps and ctx.releasedKeeps[item.id])
            and not (ctx.banked and ctx.banked[item.id]) and BS.BuffSupplyInfo(item,facts,ctx)
        if buffInfo then
            local pool=buffInfo.pools[1]
            if Better(buffInfo,supplies.best[pool]) then supplies.best[pool]=buffInfo end
        end
    end
    for pool, best in pairs(supplies.best) do
        local key = Slot(best.item)
        local reserve = supplies.reserves[key]
        if not reserve then
            reserve={id=best.item.id,link=best.item.link,guid=best.item.guid,pools={},rules={}}
            supplies.reserves[key]=reserve
        end
        local label=labels[pool] or best.label or "restoration potion (type unknown)"
        reserve.rules[label]=supplyRules[pool] or (pool=="pet" and "keepPet") or
            (pool:match("^buff:") and "keepBuffs") or "keepPotions"
        if pool=="bandage" then reserve.healing=best.strength end
        reserve.pools[#reserve.pools+1] = label
    end
    ctx.materialClaims=materialClaims(items,ctx)
    if BS.BuildBankContext then BS.BuildBankContext(items,ctx) end
end

function BS.SupplyReason(item, facts, ctx)
    local supplies = ctx and ctx.supplies
    if not supplies then return end
    if item.bag~=nil and item.slot~=nil then
        local reserve = supplies.reserves[Slot(item)]
        if reserve and reserve.id==item.id and reserve.link==item.link and
            (not reserve.guid or reserve.guid==item.guid) then
            table.sort(reserve.pools)
            return "Carried reserve: best usable "..table.concat(reserve.pools," / ")..
                " in your bags."..(reserve.healing and (" Restores "..reserve.healing.." health each.") or "")..
                " Reserving one stack of "..item.count..".",reserve.rules[reserve.pools[1]]
        end
    elseif item.incoming then
        local buffInfo=BS.BuffSupplyInfo(item,facts,ctx)
        if buffInfo and not supplies.best[buffInfo.pools[1]] then
            return "Usable "..buffInfo.label..": none currently reserved in your bags."
        end
        local petInfo=BS.PetSupplyInfo(item,facts,ctx)
        if petInfo and not supplies.best.pet then
            return "Usable pet food: none currently reserved in your bags."
        end
        local info = BS.SupplyInfo(item,facts,ctx)
        if info then
            for _, pool in ipairs(info.pools) do
                local best = supplies.best[pool]
                if not best or info.strength>best.strength then
                    return "Usable "..(labels[pool] or "restoration potion")..
                        (best and ": stronger than your carried reserve." or ": none currently reserved in your bags.")
                end
            end
        end
    end
end
