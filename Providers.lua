local _, BS = ...
BS.providers = {}
BS.decisionListeners = {}

function BS.RegisterEvaluator(key, provider)
    assert(type(key) == "string" and type(provider.Evaluate) == "function")
    BS.providers[key] = provider
end

function BS.ConfiguredEvaluator()
    return BS.db and BS.db.evaluator or "practical"
end

function BS.ActiveEvaluator()
    local selected = BS.ConfiguredEvaluator()
    -- Only Practical adapts to the character's loadout. A loading provider
    -- or an unknown individual item must never become a financial guess.
    if selected == "practical" and not ItemTreeAPI then
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
        if not loaded or not loaded("ItemTree") then return "legacy" end
    end
    return selected
end

function BS.SelectEvaluator(key)
    if not BS.providers[key] then return false end
    BS.db.evaluator = key
    BS.ClearPrices()
    BS.Scan()
    return true
end

function BS.OnDecisionsChanged(fn)
    BS.decisionListeners[#BS.decisionListeners + 1] = fn
end

function BS.NotifyDecisionsChanged()
    for _, fn in ipairs(BS.decisionListeners) do pcall(fn) end
end

function BS.ItemTreeFacts(item)
    local api = ItemTreeAPI
    if not api or api.version ~= 1 or (api.demo and api.demo.on) then return nil end
    if api.IsReady and not api.IsReady() then return nil end
    local ok, facts = pcall(api.GetItemFacts, item.id, item.link)
    return ok and facts or nil
end

local function HasTag(keep, tag)
    for _, value in ipairs(keep.tags or {}) do if value == tag then return true end end
    return false
end

-- Use the same market evidence for bag and bank decisions. ItemTree also
-- supports price sources that are not directly available to the native reader.
function BS.SaleQuote(item, facts, canDE)
    local q = {}
    if BS.GetQuote and (not facts or Auctionator or TSM_API or BS.atAH or canDE) then
        q = BS.GetQuote(item) or {}
    end
    local price = facts and facts.price
    if not q.ah and price and type(price.copper) == "number" and price.copper > 0 and
        not (facts.keep and facts.keep.noAuctionData) then
        local combined={}
        for key,value in pairs(q) do combined[key]=value end
        combined.ah,combined.source=price.copper,price.source or "ItemTree"
        q=combined
    end
    return q
end

local function eligibleForDE(item, facts, ctx)
    return ctx.canDE and item.gear and BS.CanDisenchant and BS.CanDisenchant(item, facts) or false
end

-- Capture the observed quote and eligibility once. Splitting the stack can
-- change the best sale because deposits and the minimum gain apply per stack.
local function saleFor(item,ctx,cfg,facts)
    local canDE=eligibleForDE(item,facts,ctx)
    local quote={}
    if facts or BS.ActiveEvaluator()=="legacy" then quote=BS.SaleQuote(item,facts,canDE) end
    local saleItem=item
    if item.questUse and item.quest and not item.permanentQuest and item.classID~=12 then
        saleItem={}
        for key,value in pairs(item) do saleItem[key]=value end
        saleItem.quest=false -- Only the allocated units of a trade good are committed to the quest.
    end
    return function(units)
        local sale=BS.Liquidate(saleItem,units,quote,ctx,cfg,canDE)
        sale.item=item
        sale.letter=BS.marks[sale.verdict]
        if sale.letter=="?" then sale.letter=nil end
        if sale.verdict=="AH" then sale.priceSource=quote.source or "Auction"
        elseif sale.verdict=="DE" then sale.priceSource=quote.deSource or "Expected materials"
        elseif sale.verdict=="Vendor" then
            sale.priceSource="Vendor"
            if sale.depositUnaffordable then sale.reason="The auction deposit exceeds your available money."
            elseif sale.quoteStale then sale.reason="The auction quote is older than your price setting."
            elseif sale.auctionGain then
                sale.reason="Estimated auction gain "..BS.Money(sale.auctionGain)..
                    " falls below your minimum of "..BS.Money(math.ceil(sale.threshold)).."."
            end
        end
        return sale
    end
end

-- This is also the K/V/A badge translation. It never judges gear or recipes itself.
function BS.ItemTreeLetter(facts, item)
    local keep = facts and facts.keep
    if not keep or keep.off or facts.known==false then return nil end
    local bags = DaylightUI and DaylightUI.GetModule and DaylightUI:GetModule("Bags")
    local bridge = bags and bags.ns and bags.ns.ItemTree
    local kept
    if bridge and bridge.IsKeep then
        local ok, result = pcall(BS.originalItemTreeIsKeep or bridge.IsKeep, facts)
        if ok then kept = result end
    end
    if kept == nil then
        kept = not keep.never and (keep.marked or keep.always or keep.byUse or HasTag(keep, "keep"))
    end
    if kept or (not keep.never and ((keep.action and keep.action.now) or
        (keep.gear and keep.gear.upgrade))) then return "K" end
    local auction, vendor = HasTag(keep, "auction"), HasTag(keep, "vendor")
    if auction and item.bound == false and not keep.noAuctionData then return "A" end
    if HasTag(keep, "disenchant") and not vendor then return "K" end
    if (vendor or auction) and item.noValue ~= true then return "V" end
end

local routes = {K="Keep", V="Vendor", A="AH"}
BS.RegisterEvaluator("itemtree", {
    label = "ItemTree",
    Evaluate = function(item, ctx, cfg, suppliedFacts)
        local facts = suppliedFacts or BS.ItemTreeFacts(item)
        local letter = BS.ItemTreeLetter(facts, item)
        local keep = facts and facts.keep
        local price = facts and facts.price
        local unit = price and type(price.copper) == "number" and price.copper >= 0 and price.copper or nil
        local vendor = type(item.vendor) == "number" and item.vendor * item.count or nil
        local source = price and price.source or nil
        if letter == "V" then unit, source = item.vendor, "Vendor" end
        local row = {item=item, count=item.count, verdict=routes[letter] or "Review", letter=letter,
            provider="itemtree", providerLabel="ItemTree", facts=facts, quote={}, vendor=vendor,
            loss=type(unit)=="number" and unit * item.count or 0,
            unknown=not item.loaded or unit==nil or not facts or not keep or facts.known==false,
            priceSource=source or "Unknown", reason=keep and (keep.line or
                (keep.action and keep.action.words)) or "ItemTree is not ready. Review its use first."}
        if not row.reason or row.reason == "" then row.reason = "ItemTree: " .. (row.verdict or "Review") end
        if row.verdict == "Keep" then row.protectedByProvider = true end
        return row
    end,
})

BS.RegisterEvaluator("legacy", {
    label = "Bag Steward appraisal",
    Evaluate = function(item, ctx, cfg, facts, saleForUnits)
        local row = (saleForUnits or saleFor(item,ctx,cfg,facts))(item.count)
        if item.id == 6948 then
            row.verdict,row.letter,row.reason = "Keep","K","Hearthstone for return travel."
            row.protectedByProvider=true
        elseif item.quest and not cfg.ignoreQuest then
            row.verdict,row.letter,row.reason = "Review",nil,"Quest auto-keep is off. Check its use before discarding."
        end
        row.provider,row.providerLabel = "legacy","Bag Steward appraisal"
        return row
    end,
})

local function untrackedQuestReagent(item,facts,ctx)
    local quests=facts and facts.quests
    -- ItemTree only supplies keepUpTo here when removing quest uses from
    -- its score would remove its Keep. A recipe in its catalogue can coexist.
    if item.classID~=7 or item.quest or item.questUse or not quests or not quests.keepUpTo
        or not BS.questNeeds or not BS.questNeeds.logKnown or #(quests.needs or {})==0
        or #(quests.starts or {})>0 then return false end
    for _,id in ipairs(quests.needs) do
        if BS.questNeeds.active[id] or (BS.questNeeds.zygorQuests and BS.questNeeds.zygorQuests[id]) then return false end
    end
    return not BS.FutureQuestReason(item,facts,ctx)
end

BS.RegisterEvaluator("practical", {
    label = "Practical / ItemTree facts",
    Evaluate = function(item, ctx, cfg, suppliedFacts)
        local row = BS.providers.itemtree.Evaluate(item, ctx, cfg, suppliedFacts)
        row.provider, row.providerLabel = "practical", "Practical / ItemTree facts"
        local keep = row.facts and row.facts.keep
        local gear = keep and keep.gear
        if row.letter ~= "K" or keep.always or (keep.action and keep.action.now)
            or (keep.bag and keep.bag.keep) or (keep.stock and keep.stock.every) then return row end
        local questOnly=untrackedQuestReagent(item,row.facts,ctx)
        -- A weapon or armor piece can be a turn-in even when it cannot be equipped.
        if gear and (item.classID==2 or item.classID==4) then
            local quests = row.facts.quests
            if (quests and (quests.keepUpTo or 0)>0) or
                (keep.upToParts and (keep.upToParts.quests or 0)>0) then return row end
        end
        if not gear and not questOnly then return row end
        local usable
        if questOnly then
            usable=false
        elseif type(item.requiredLevel) == "number" and item.requiredLevel > UnitLevel("player") then
            usable = false
        elseif C_Item and C_Item.IsUsableItem and not InCombatLockdown() then
            local ok, value = pcall(C_Item.IsUsableItem, item.link or item.id)
            if ok and (not issecretvalue or not issecretvalue(value)) and type(value) == "boolean" then usable = value end
        end
        if usable == false then
            row.protectedByProvider = nil
            row.verdict, row.letter = "Review", nil
            row.reason = questOnly and "No tracked quest needs this reagent." or "Not usable now; future training or levels do not create an automatic Keep."
            if row.vendor and row.vendor > 0 then
                row.verdict, row.letter = "Vendor", "V"
                row.loss, row.unknown, row.priceSource = row.vendor, false, "Vendor"
                row.reason = row.reason .. " Vendor value shown; check any auction value before disposing."
            end
            local price = row.facts.price
            if item.bound == false and price and type(price.copper)=="number" and
                price.copper * item.count > (row.vendor or 0) and not keep.noAuctionData then
                row.verdict, row.letter = "AH", "A"
                row.loss, row.unknown = price.copper * item.count, false
                row.priceSource = price.source or "ItemTree auction quote"
                row.reason = questOnly and "No tracked quest needs this reagent. ItemTree quotes an auction value." or
                    "Not usable now; future training is not a Keep. ItemTree quotes an auction value."
            end
        end
        return row
    end,
})

function BS.EvaluateUsingProvider(item, ctx, cfg, facts)
    -- Retired and obsolete quest flags describe this evaluation only.
    -- Several views may evaluate the same observed slot independently.
    local observation = item
    item = {}
    for key, value in pairs(observation) do item[key] = value end
    item.obsoleteQuest=nil
    facts = facts or BS.ItemTreeFacts(item)
    if item.quest and BS.QuestIsRetired and BS.QuestIsRetired(item, facts) then
        item.quest, item.retiredQuest = false, true
    end
    local evaluator=BS.ActiveEvaluator()
    local provider=BS.providers[evaluator]
    local saleForUnits=saleFor(item,ctx,cfg,facts)
    local advice=provider and provider.Evaluate(item,ctx,cfg,facts,saleForUnits) or
        {item=item,count=item.count,verdict="Review",unknown=true,loss=0,
            reason="The selected evaluator is unavailable.",quote={}}
    local claims={}
    local storage=BS.BankClaims and BS.BankClaims(claims,advice,item,ctx)
    local hold=advice.verdict=="Keep"
    local questOnly=ctx.questReserves and item.questUse and facts and facts.quests and facts.quests.keepUpTo
        and not (facts.keep and (facts.keep.always or facts.keep.stock or facts.keep.action and facts.keep.action.now))
    local material=ctx.materialClaims and ctx.materialClaims[tostring(item.bag)..":"..tostring(item.slot)]
    if material and (material.id~=item.id or material.link~=item.link or material.count~=item.count) then material=nil end
    if hold and material and material.quantity>0 then
        local reason=("ItemTree material estimate: %d for training, %d for carried crates."):format(material.route,material.crates)
        claims[#claims+1]={kind="supply",route="Keep",units=material.quantity,reason=reason}
    end
    if hold and not material and not storage and not questOnly then
        claims[#claims+1]={kind="providerKeep",route="Keep",reason=advice.reason,
            fields={protectedByProvider=true}}
    end
    BS.ProtectClaims(claims,item,ctx,cfg,storage)
    local reserved=BS.ProfessionReserve and BS.ProfessionReserve(item,ctx)
    if reserved and reserved.quantity>0 then
        claims[#claims+1]={kind="project",route="Keep",units=reserved.quantity,
            reason=("Reserved %d of this stack for %s."):format(reserved.quantity,reserved.project or "active profession projects"),
            fields={professionReserve=reserved.quantity,protectedByProvider=true}}
    end
    local supply=evaluator=="practical" and BS.SupplyReason and BS.SupplyReason(item,facts,ctx)
    if not supply and item.id==255663 and BS.ConfiguredEvaluator()=="practical" and GetInstanceInfo
        and select(8,GetInstanceInfo())==2991 and not (facts and facts.keep and (facts.keep.never or facts.keep.off)) then
        supply="Windstones are local currency and restore health and mana on Zephras Isle."
    end
    if supply then
        claims[#claims+1]={kind="supply",route="Keep",reason=supply,fields={supplyReserve=true,protectedByProvider=true}}
    end

    local clutter=BS.QuestClutter and BS.QuestClutter(item,facts,ctx)
    local obsolete=BS.ObsoleteQuestClaim and BS.ObsoleteQuestClaim(item,facts,clutter)
    if obsolete then claims[#claims+1]=obsolete end
    local released=ctx.releasedKeeps and ctx.releasedKeeps[item.id]
    local base=advice
    if hold or released or evaluator=="practical" and (advice.letter=="A" or advice.letter=="V") then
        base=saleForUnits(item.count)
        base.provider,base.providerLabel=advice.provider,advice.providerLabel
        if advice.letter=="V" and base.letter=="V" and not base.quoteStale and not base.auctionGain
            and not base.depositUnaffordable then base.reason=advice.reason end
    end
    base.item,base.facts,base.questClutter,base.saleForUnits=item,facts,clutter,saleForUnits
    if released then
        local fields={userReleased=true}
        if obsolete then for k,v in pairs(obsolete.fields) do fields[k]=v end end
        claims[#claims+1]={kind="release",route=obsolete and obsolete.route or base.verdict,
            reason="You chose Stop keeping.",fields=fields}
    end
    return BS.ResolveStack(base,claims)
end

-- Older Steward Badges releases have a fixed color table and only understand K here.
function BS.BadgeLetter(facts, info, bag, slot, supportsMailBadge)
    -- The older Daylight companion also reads this display preference here.
    if BS.db and BS.db.daylightBagMarks == false then return nil end
    local id = info and info.itemID
    if not id or BS.IsSpellTotem(id) then return nil end
    local function mark(row)
        if not row.letter or row.letter=="?" then return end
        if row.letter=="M" and (not supportsMailBadge or bag==nil or slot==nil) then return "K",row.split end
        return row.letter,row.split
    end
    if BS.initialized then
        if bag~=nil and slot~=nil then
            local decision=BS.Decision(bag,slot,id,info.hyperlink,info.stackCount,info.itemGUID)
            if decision then return mark(decision) end
        else
            -- Item-only tooltips have no stack identity. Use a cached result only
            -- when every matching copy agrees on its badge and split state.
            local found,letter,split
            for _,row in ipairs(BS.rows or {}) do
                if row.item.id==id and (not info.itemGUID or row.item.guid==info.itemGUID) and (not info.hyperlink or row.item.link==info.hyperlink) and
                    (not info.stackCount or row.item.count==info.stackCount) then
                    local badge,mixed=mark(row)
                    if found and (badge~=letter or mixed~=split) then return nil end
                    found,letter,split=true,badge,mixed
                end
            end
            if found then return letter,split end
        end
    end
    if not facts then return nil end
    local getter = C_Item and C_Item.GetItemInfo or GetItemInfo
    local data = getter and {getter(info.hyperlink or id)} or {}
    local item = {id=id, link=info.hyperlink, count=info.stackCount or 1, name=data[1], loaded=data[1]~=nil,
        bound=info.isBound, noValue=info.hasNoValue, vendor=data[11], classID=data[12],
        subClassID=data[13], requiredLevel=data[5], quality=data[3], equipLoc=data[9],
        guid=info.itemGUID, questID=info.questID, bag=bag, slot=slot}
    item.questUse = BS.GetQuestUse and BS.GetQuestUse(item)
    item.permanentQuest = data[12]==12 or data[14]==4 or type(info.questID)=="number" and info.questID>0
    item.quest = item.permanentQuest or (item.questUse and item.questUse.blocked) or (not item.questUse and info.isQuestItem)
    item.gear = BS.IsDisenchantGear(item)
    item.tool = BS.IsProfessionTool(id,data[12],data[13])
    local row = BS.EvaluateUsingProvider(item, BS.context or {}, BS.db or BS.defaults, facts)
    return mark(row)
end

function BS.ProviderDetail(row)
    if row.provider ~= "itemtree" and row.provider ~= "practical" then return nil end
    return (row.item.link or row.item.name) .. " x" .. row.count .. "\n\n" ..
        "Evaluator: " .. (row.providerLabel or "ItemTree") .. "\n" .. row.reason .. "\n\n" ..
        "Whole-stack value: " .. (row.unknown and "Unknown" or BS.Money(row.loss)) ..
        "\nPrice source: " .. (row.priceSource or "Unknown") ..
        "\nVendor return: " .. BS.Money(row.vendor) ..
        "\n\nThe loot panel, K/V/A/B/D badge and Mail Steward use this same decision.\n" ..
        "An auction quote is an asking price, not a guaranteed sale." ..
        (BS.QuestClutterDetail and BS.QuestClutterDetail(row) or "")
end

function BS.ConnectEvaluator()
    local api = ItemTreeAPI
    if api and not BS.itemTreeConnected then
        BS.itemTreeConnected = true
        if api.RegisterReadyCallback then api.RegisterReadyCallback(function() BS.QueueScan() end) end
        if api.RegisterChangeCallback then api.RegisterChangeCallback(function() BS.QueueScan() end) end
        if api.RequestData then pcall(api.RequestData) end
    end
    local module = DaylightUI and DaylightUI.GetModule and DaylightUI:GetModule("Bags")
    local bridge = module and module.ns and module.ns.ItemTree
    if bridge and bridge.IsKeep and not BS.originalItemTreeIsKeep then
        BS.originalItemTreeIsKeep = bridge.IsKeep
        local function reserved(row, released)
            if not row then return false end
            -- An explicit release still leaves DE and excluded alt mail here.
            if row.verdict=="DE" or row.altMailExcluded then return true end
            return not released and (row.split or BS.IsKept(row) or BS.IsProtected(row)
                or row.supplyReserve or BS.AltUpgrade(row))
        end
        bridge.IsKeep = function(facts,bag,slot)
            local id = type(facts)=="table" and facts.itemId
            if id then
                local char=BS.char
                local released=char and char.releasedKeeps and char.releasedKeeps[id]
                if not released and char and ((char.ignored and char.ignored[id])
                    or (char.banked and char.banked[id])) then return true end
                bag,slot=bag or facts.bag,slot or facts.slot
                local exact=BS.Decision(bag,slot,id,facts.hyperlink,facts.stackCount,facts.itemGUID)
                if exact then
                    if reserved(exact,released) then return true end
                else
                    -- Daylight normally supplies item-wide facts here. Selling
                    -- any copy could consume a reserve in a different stack.
                    for _,row in ipairs(BS.rows or {}) do
                        if row.item.id==id and reserved(row,released) then return true end
                    end
                end
                if released then return false end
            end
            return BS.originalItemTreeIsKeep(facts)
        end
    end
end
