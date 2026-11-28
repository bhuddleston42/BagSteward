local _, BS = ...
local labels = {food="food", drink="water", health="healing potion", mana="mana potion", pet="pet food"}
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

function BS.SupplyInfo(item, facts, ctx)
    local keep = facts and facts.keep
    local c = keep and keep.consumable
    if not facts or facts.known==false or not keep or keep.off or keep.never or
        not item.loaded or not c or c.judged~=true or c.notFood then return end
    if c.kind~="food" and c.kind~="drink" and c.kind~="potion" then return end
    -- These reasons have already passed ItemTree's class/skill/use gates.
    -- Weakness and a better tier are the only rejections this rule overrides.
    if c.why~=nil and c.why~="weak" and c.why~="better" then return end
    if type(c.restore)~="number" or not Plain(c.restore) or c.restore<=0 then return end
    if type(item.requiredLevel)~="number" or item.requiredLevel>(ctx.level or UnitLevel("player")) then return end
    return {strength=c.restore, pools=c.kind=="potion" and Pools(item) or {c.kind}}
end

local function Slot(item) return tostring(item.bag)..":"..tostring(item.slot) end
local function Better(a,b)
    if not b or a.strength~=b.strength then return not b or a.strength>b.strength end
    if a.item.count~=b.item.count then return a.item.count>b.item.count end
    if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
    return a.item.slot<b.item.slot
end

function BS.BuildSupplyContext(items, ctx)
    local supplies = {best={}, reserves={}}
    ctx.supplies = supplies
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
            reserve={id=best.item.id,link=best.item.link,guid=best.item.guid,pools={}}
            supplies.reserves[key]=reserve
        end
        reserve.pools[#reserve.pools+1] = labels[pool] or best.label or "restoration potion (type unknown)"
    end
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
                " in your bags. Keeping this stack, even below your current tier."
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
