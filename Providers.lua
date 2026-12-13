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

-- One auction threshold for the default evaluator, badges and Mail Steward.
-- Estimate a 5% AH cut, half a deposit lost to relisting, and 30c postage per stack.
-- The minimum gain and percentage are the existing configurable Steward settings.
function BS.ApplyAuctionThreshold(row,item,cfg)
    if row.letter~="A" or type(row.loss)~="number" or type(row.vendor)~="number" then return end
    local mult=({1,4,12})[cfg.duration or 3] or 12
    local deposit=math.max(cfg.depositFloor or 100,math.floor(row.vendor*.05)*mult)
    local net=math.floor(row.loss*(1-(cfg.ahCut or .05)))-math.floor(deposit*.5)-30
    local gain=net-row.vendor
    local threshold=math.max(cfg.minGain or 100,row.vendor*(cfg.relativeGain or .25))
    row.auctionNet,row.auctionGain,row.auctionThreshold=net,gain,threshold
    row.ah=net
    if gain<threshold then
        row.verdict,row.letter,row.protectedByProvider="Vendor","V",nil
        row.loss,row.priceSource,row.unknown=row.vendor,"Vendor",false
        row.reason="Auction gain after cut, estimated relisting and postage: "..BS.Money(gain)..
            "; below your "..BS.Money(math.ceil(threshold)).." minimum. Vendor this stack."
    else
        row.reason=(row.reason or "Auction").." Auction gain after estimated costs: "..BS.Money(gain)..
            "; minimum "..BS.Money(math.ceil(threshold)).."."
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
    Evaluate = function(item, ctx, cfg)
        local row = BS.Evaluate(item, BS.GetQuote(item), ctx, cfg)
        if item.id == 6948 then
            row.verdict, row.protectedByProvider, row.reason = "Keep", true, "Hearthstone for return travel."
        end
        row.provider, row.providerLabel = "legacy", "Bag Steward appraisal"
        row.letter = row.verdict == "Keep" and "K" or row.verdict == "AH" and "A" or
            row.verdict == "Vendor" and "V" or row.verdict == "DE" and "D" or nil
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
        local reserve = BS.SupplyReason and BS.SupplyReason(item,row.facts,ctx)
        if reserve then
            row.verdict, row.letter, row.protectedByProvider = "Keep", "K", true
            row.reason, row.supplyReserve = reserve, true
            return row
        end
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
    item.obsoleteQuest=nil
    facts = facts or BS.ItemTreeFacts(item)
    if item.quest and BS.QuestIsRetired and BS.QuestIsRetired(item, facts) then
        item.quest, item.retiredQuest = false, true
    end
    local provider = BS.providers[BS.ActiveEvaluator()]
    -- Explicitly selected providers stay unknown if unavailable.
    local row = provider and provider.Evaluate(item, ctx, cfg, facts) or
        {item=item, count=item.count, verdict="Review", unknown=true, loss=0,
            reason="The selected evaluator is unavailable.", quote={}}
    -- Explicit keeps and action protections are shared by every surface.
    if ctx.ignored and ctx.ignored[item.id] then
        row.verdict, row.letter, row.ignored = "Keep", "K", true
        row.reason = "You marked this item Keep on this character."
    elseif item.tool and cfg.ignoreTools then
        row.verdict, row.letter, row.protectedTool = "Keep", "K", true
        row.reason = "Profession tool: kept by Bag Steward's protection setting."
    elseif BS.IsQuestKept(item, cfg, ctx.releasedQuestKeeps) then
        row.verdict, row.letter, row.questKeep = "Keep", "K", true
        row.reason = item.questUse and ("Quest reserve: " .. item.questUse.text) or "Quest item: protected."
    elseif item.id==255663 and BS.ConfiguredEvaluator()=="practical" and GetInstanceInfo
        and select(8,GetInstanceInfo())==2991 and not (ctx.banked and ctx.banked[item.id])
        and not (facts and facts.keep and (facts.keep.never or facts.keep.off)) then
        row.verdict,row.letter,row.supplyReserve,row.protectedByProvider="Keep","K",true,true
        row.reason="Windstones are local currency and restore health and mana on Zephras Isle."
    end
    if BS.ApplyBankDecision then BS.ApplyBankDecision(row,item,ctx) end
    -- The user's explicit release is final, including quest/tool/supply/bank keeps.
    if ctx.releasedKeeps and ctx.releasedKeeps[item.id] and not row.altMailExcluded then
        local previous=row.reason
        row.ignored,row.questKeep,row.protectedTool,row.protectedByProvider,row.supplyReserve=nil,nil,nil,nil,nil
        row.bankKeep,row.altBagUpgrade,row.altEquipmentUpgrade=nil,nil,nil
        row.userReleased=true
        row.verdict,row.letter="Review",nil
        local keep,price=row.facts and row.facts.keep,row.facts and row.facts.price
        if keep and HasTag(keep,"auction") and item.bound==false and not keep.noAuctionData and
            price and type(price.copper)=="number" then
            row.verdict,row.letter,row.loss="AH","A",price.copper*item.count
            row.priceSource,row.unknown=price.source or "ItemTree auction quote",false
        elseif row.vendor and row.vendor>0 and not item.noValue then
            row.verdict,row.letter,row.loss,row.priceSource,row.unknown="Vendor","V",row.vendor,"Vendor",false
        end
        row.reason="You chose Stop keeping."..(previous and (" Previous advice: "..previous) or "")
    end
    if BS.ActiveEvaluator()=="practical" then
        BS.ApplyAuctionThreshold(row,item,cfg)
        if BS.ApplyDisenchantDecision then BS.ApplyDisenchantDecision(row,item,ctx,cfg) end
    end
    row.questClutter=BS.QuestClutter and BS.QuestClutter(item,facts,ctx)
    if BS.ApplyObsoleteQuestDecision then BS.ApplyObsoleteQuestDecision(row,item,ctx) end
    return row
end

-- Older Steward Badges releases have a fixed color table and only understand K here.
function BS.BadgeLetter(facts, info, bag, slot, supportsMailBadge)
    local id = info and info.itemID
    if not id then return nil end
    -- Native quest/tool protections and manual keeps use this same final answer.
    if BS.initialized then
        if BS.char.ignored[id] then return "K" end
        local plan=BS.BankPlanner and BS.BankPlanner.Lookup(bag,slot,id,info.hyperlink,info.stackCount)
        if plan and plan.letter=="?" then return nil end
        if plan then return plan.letter=="M" and not supportsMailBadge and "K" or plan.letter end
        local exact = bag~=nil and slot~=nil and BS.bySlot and BS.bySlot[bag..":"..slot]
        local candidates = bag~=nil and slot~=nil and (exact and {exact} or {}) or BS.rows or {}
        for _, row in ipairs(candidates) do
            if row.item.id == id and (not info.hyperlink or row.item.link == info.hyperlink) and
                (not info.stackCount or row.item.count == info.stackCount) then
                if row.verdict=="Bank" then return "B" end
                if BS.AltUpgrade(row) then return exact and supportsMailBadge and "M" or "K" end
                if BS.IsProtected(row) or row.ignored then return "K" end
                if BS.ActiveEvaluator() ~= "itemtree" then return row.letter end
            end
        end
    end
    if not facts then return nil end
    local getter = C_Item and C_Item.GetItemInfo or GetItemInfo
    local data = getter and {getter(info.hyperlink or id)} or {}
    local item = {id=id, link=info.hyperlink, count=info.stackCount or 1, name=data[1], loaded=data[1]~=nil,
        bound=info.isBound, noValue=info.hasNoValue, vendor=data[11], classID=data[12],
        subClassID=data[13], requiredLevel=data[5], bag=bag, slot=slot}
    item.questUse = BS.GetQuestUse and BS.GetQuestUse(item)
    item.quest = data[12]==12 or data[14]==4 or info.isQuestItem or (item.questUse and item.questUse.blocked)
    item.tool = BS.IsProfessionTool(id,data[12],data[13])
    local row = BS.EvaluateUsingProvider(item, BS.context or {}, BS.db or BS.defaults, facts)
    if BS.AltUpgrade(row) and not supportsMailBadge then return "K" end
    return row.letter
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
        -- An explicit Bag Steward Keep must also be respected by Daylight's seller.
        bridge.IsKeep = function(facts)
            local id = facts and facts.itemId
            -- D is kept for this character to disenchant, not vendor stock.
            for _,row in ipairs(BS.rows or {}) do
                if row.item.id==id and (row.verdict=="DE" or row.altMailExcluded) then return true end
            end
            if BS.char and id and BS.char.releasedKeeps[id] then return false end
            if BS.char and id and BS.char.ignored[id] then return true end
            if BS.char and id and BS.char.banked[id] then return true end
            for _,row in ipairs(BS.rows or {}) do
                if row.item.id==id and (row.bankKeep or row.supplyReserve or BS.AltUpgrade(row)) then return true end
            end
            return BS.originalItemTreeIsKeep(facts)
        end
    end
end
