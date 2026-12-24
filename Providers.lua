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
    return BS.ConfiguredEvaluator()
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
    if api.IsReady then
        local ok,ready=pcall(api.IsReady)
        if not ok or not ready then return nil end
    end
    local ok, facts = pcall(api.GetItemFacts, item.id, item.link)
    return ok and type(facts)=="table" and facts or nil
end

local function HasTag(keep, tag)
    for _, value in ipairs(keep.tags or {}) do if value == tag then return true end end
    return false
end

-- Use the same market evidence for bag and bank decisions. ItemTree also
-- supports price sources that are not directly available to the native reader.
local function nativeQuote(item)
    return BS.GetQuote and BS.GetQuote(item) or {}
end

function BS.SaleQuote(item, facts, canDE, observed)
    local q = observed or nativeQuote(item)
    local price = facts and facts.known~=false and facts.price
    if not q.ah and price and not (price.source and tostring(price.source):lower()=="vendor")
        and type(price.copper) == "number" and price.copper > 0 and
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
local function saleFor(item,ctx,cfg,facts,observed)
    local canDE=eligibleForDE(item,facts,ctx)
    local quote={}
    local evaluator=BS.ActiveEvaluator()
    if facts or evaluator=="legacy" or evaluator=="practical" then
        quote=BS.SaleQuote(item,facts,canDE,observed)
    end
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
        elseif sale.verdict=="Vendor" or (sale.verdict=="Review" and item.loaded and sale.ah) then
            if sale.verdict=="Vendor" then sale.priceSource="Vendor" end
            if sale.depositUnaffordable then sale.reason="The auction deposit exceeds your available money."
            elseif sale.quoteStale then sale.reason=("Auction quote is %d days old (limit %d days)."):format(quote.age,cfg.maxAge or BS.defaults.maxAge)
            elseif sale.auctionGain then
                sale.reason="Estimated auction gain "..BS.Money(sale.auctionGain)..
                    " falls below your minimum of "..BS.Money(math.ceil(sale.auctionThreshold)).."."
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
        local ok, result = pcall(bridge.IsKeep, facts)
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
        if item.id == 6948 and BS.KeepEnabled("keepHearth",cfg) then
            row.keepRule="keepHearth"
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

-- Practical starts from the same appraisal with or without ItemTree.
-- Only a specific use can reserve the item. Generic tags never set its sale route.
-- Use the same live item link and primary scale as Poise's own bag arrows.
-- Its verdict includes wearability, weapon pairs and any selected gear set.
-- Never persist it as a manual Keep or use it to score another character.
local function poiseUpgrade(p,link)
    local scale=p.Scales:Main()
    if not scale then return end
    local v=p.Upgrades:Check(link,scale)
    if not v or not v.usable or not v.upgrade or v.later or v.barred then return end
    local label=p.GearSets and p.GearSets.Label and p.GearSets:Label(scale) or scale.name
    local gain=type(v.gain)=="number" and v.gain>0 and (" (+%.0f%%)"):format(v.gain) or ""
    return "Poise"..(label and (" · "..label) or "").." · Usable upgrade"..gain.."."
end

function BS.PlayerGearUpgrade(item,cfg)
    if not item.loaded or not item.link or (item.classID~=2 and item.classID~=4)
        or not BS.KeepEnabled("keepGear",cfg) or type(Poise)~="table" or not Poise.ready then return end
    local ok,reason=pcall(poiseUpgrade,Poise,item.link)
    if ok then return reason end
end

local function hasUse(item, facts, ctx, cfg)
    local keep = facts and facts.keep
    if not keep or facts.known==false or keep.off or keep.never then return false end
    if keep.always then return "external" end
    local function enabled(key) return BS.KeepEnabled(key,cfg) and key end
    local parts=keep.upToParts or {}
    if keep.crate then return keep.crate.verdict=="keep" and enabled("keepCrates") end
    if (tonumber(parts.crates) or 0)>0 and enabled("keepCrates") then return "keepCrates" end
    if (tonumber(parts.route) or 0)>0 or (tonumber(parts.stock) or 0)>0
        or (facts.route and facts.route.needed and (tonumber(facts.route.need) or 0)>0)
        or (keep.stock and keep.stock.every) then return enabled("keepTraining") end
    if keep.bag and keep.bag.keep then return enabled("keepBags") end
    if item.tool or keep.tool then return (keep.marked or keep.byUse) and enabled("ignoreTools") end
    if item.quest or item.questUse then return false end -- QuestReserveUnits owns the quantity.
    local c=keep.consumable
    if c and (c.kind=="bandage" or c.kind=="food" or c.kind=="drink" or c.kind=="potion"
        or c.xpFood or c.buffFood) then return false end -- SupplyReason owns the stack.
    if keep.action and keep.action.now then return enabled("keepActions") end
    local upgrade=keep.gear and keep.gear.upgrade
    if not (upgrade or keep.marked or keep.byUse or HasTag(keep,"keep")) then return false end
    if untrackedQuestReagent(item,facts,ctx) then return false end
    if (facts.quests and (facts.quests.keepUpTo or 0)>0) or (parts.quests or 0)>0 then
        return enabled("ignoreQuest")
    end
    if keep.gear then
        if not enabled("keepGear") or not upgrade then return false end
        if type(item.requiredLevel)=="number" and item.requiredLevel>UnitLevel("player") then return false end
        if C_Item and C_Item.IsUsableItem and not InCombatLockdown() then
            local ok,value=pcall(C_Item.IsUsableItem,item.link or item.id)
            if ok and (not issecretvalue or not issecretvalue(value)) and value==false then return false end
        end
        return "keepGear"
    end
    if keep.legendary then return enabled("keepLegendary") end
    if keep.darkmoon then return enabled("keepFaire") end
    if keep.ammo then return enabled("keepAmmo") end
    if keep.camp or keep.toy or keep.cosmetic then return enabled("keepCollectibles") end
    if keep.stock or (tonumber(keep.need) or 0)>0 or (facts.route and facts.route.needed)
        or (keep.why and (keep.why.kind=="trade" or keep.why.kind=="recipe")) then return enabled("keepTraining") end
    if BS.FutureQuestReason and BS.FutureQuestReason(item,facts,ctx) then return enabled("ignoreQuest") end
    if keep.why and keep.why.kind=="chain" then return enabled("keepChain") end
    if keep.why and keep.why.kind=="tracked" then return enabled("keepTracked") end
    return facts.uses and (tonumber(facts.uses.current) or 0)>0 and enabled("keepCurrent")
end

BS.RegisterEvaluator("practical", {
    label = "Practical",
    Evaluate = function(item, ctx, cfg, facts, saleForUnits)
        local row=BS.providers.legacy.Evaluate(item,ctx,cfg,facts,saleForUnits)
        row.provider,row.providerLabel,row.facts="practical","Practical",facts
        local upgrade=BS.PlayerGearUpgrade(item,cfg)
        if upgrade then
            row.verdict,row.letter,row.keepRule,row.reason="Keep","K","keepGear",upgrade
            return row
        end
        local key=item.id~=6948 and hasUse(item,facts,ctx,cfg)
        if key then
            if key~="external" then row.keepRule=key end
            local keep=facts.keep
            row.verdict,row.letter="Keep","K"
            local why=type(keep.why)=="table" and keep.why or {}
            local use=why.name or why.profession
            row.reason=key=="external" and "Always keep is set in ItemTree."
                or key=="keepGear" and "ItemTree identifies an upgrade you can equip now."
                or key=="keepCurrent" and ("ItemTree counts "..facts.uses.current.." current uses.")
                or key=="keepLegendary" and "ItemTree identifies a legendary item."
                or key=="keepActions" and keep.action.words
                or use and ("ItemTree use: "..use..(why.viaProfession and (" via "..why.viaProfession) or ""))
                or keep.line
                or "ItemTree reports a current use."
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
    local evaluator=BS.ActiveEvaluator()
    local observed=evaluator=="practical" and nativeQuote(item) or nil
    facts = facts or BS.ItemTreeFacts(item)
    if item.quest and BS.QuestIsRetired and BS.QuestIsRetired(item, facts) then
        item.quest, item.retiredQuest = false, true
    end
    local provider=BS.providers[evaluator]
    local saleForUnits=saleFor(item,ctx,cfg,facts,observed)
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
        claims[#claims+1]={kind="supply",rule=material.crates>0 and "keepCrates" or "keepTraining",route="Keep",units=material.quantity,reason=reason}
    end
    if hold and not material and not storage and not questOnly then
        claims[#claims+1]={kind="providerKeep",rule=advice.keepRule,route="Keep",reason=advice.reason,
            fields={protectedByProvider=true}}
    end
    BS.ProtectClaims(claims,item,ctx,cfg,storage)
    local reserved=BS.KeepEnabled("keepProjects",cfg) and BS.ProfessionReserve and BS.ProfessionReserve(item,ctx)
    if reserved and reserved.quantity>0 then
        claims[#claims+1]={kind="project",route="Keep",units=reserved.quantity,
            reason=("Reserved %d of this stack for %s."):format(reserved.quantity,reserved.project or "active profession projects"),
            fields={professionReserve=reserved.quantity,protectedByProvider=true}}
    end
    local supply,supplyRule
    if evaluator=="practical" and BS.SupplyReason then supply,supplyRule=BS.SupplyReason(item,facts,ctx) end
    if not supply and BS.KeepEnabled("keepWind",cfg) and item.id==255663 and BS.ConfiguredEvaluator()=="practical" and GetInstanceInfo
        and select(8,GetInstanceInfo())==2991 and not (facts and facts.keep and (facts.keep.never or facts.keep.off)) then
        supplyRule="keepWind"
        supply="Windstones are local currency and restore health and mana on Zephras Isle."
    end
    if supply then
        claims[#claims+1]={kind="supply",rule=supplyRule,route="Keep",reason=supply,fields={supplyReserve=true,protectedByProvider=true}}
    end

    local clutter=BS.QuestClutter and BS.QuestClutter(item,facts,ctx)
    local obsolete=BS.ObsoleteQuestClaim and BS.ObsoleteQuestClaim(item,facts,clutter)
    if obsolete then claims[#claims+1]=obsolete end
    local released=ctx.releasedKeeps and ctx.releasedKeeps[item.id]
    local base=advice
    if hold or released then
        base=saleForUnits(item.count)
        base.provider,base.providerLabel=advice.provider,advice.providerLabel
        if advice.letter=="V" and base.letter=="V" and not base.quoteStale and not base.auctionGain
            and not base.depositUnaffordable then base.reason=advice.reason end
    end
    if evaluator=="practical" and BS.BandageComparison then
        base.bandageComparison=BS.BandageComparison(item,ctx)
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

-- Unfilled Forever crates have no vendor fallback. Show Review even without ItemTree.
function BS.IsCrateReview(row)
    if row.verdict~="Review" or not row.item or not row.item.loaded then return false end
    local id=row.item.id
    return (row.facts and row.facts.keep and type(row.facts.keep.crate)=="table")
        or (type(id)=="number" and (id==248549 or (id>=248682 and id<=248699) or (id>=248702 and id<=248713)))
end

-- Older Steward Badges releases have a fixed color table and only understand K here.
function BS.BadgeLetter(facts, info, bag, slot, supportsMailBadge)
    -- The older Daylight companion also reads this display preference here.
    if BS.db and BS.db.daylightBagMarks == false then return nil end
    local id = info and info.itemID
    if not id or BS.IsSpellTotem(id) then return nil end
    local function mark(row)
        if supportsMailBadge and BS.IsCrateReview(row) then return "?",row.split end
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
    -- Daylight can defer its optional facts lookup until after the exact stack lookup.
    if type(facts)=="function" then
        local ok,result=pcall(facts,id,info.hyperlink,bag)
        facts=ok and result or nil
    end
    if type(facts)~="table" then return nil end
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

-- Use the resolved scan for both Details and /bs why. No second policy or price lookup.
local ruleForClaim={spellFocus="keepTotems",quest="ignoreQuest",tool="ignoreTools",
    cast="keepCast",project="keepProjects"}
local claimLabels={manualKeep="Always keep",manualBank="Keep in bank",excluded="Keep here",
    release="Stop keeping",order="Order",floor="Bank minimum",transfer="Alt upgrade",
    storage="Bank demand",bankAward="Bank plan",obsolete="Obsolete quest",sale="Appraisal",
    providerKeep="ItemTree",supply="Carried supplies"}

local function dropReason(row)
    local i=row.item
    if i.locked then return "Stack locked." end
    if row.split then return "Only part is reserved. Split off the surplus to drop it separately." end
    if BS.IsSpellTotem(i.id) then return "Reusable spell requirement." end
    if row.bankKeep or row.verdict=="Bank" or row.verdict=="Send to alt" then return "Reserved for storage or delivery." end
    if not i.loaded then return "Waiting for item data." end
    local first,need=BS.DropContext()
    if i.bag==nil or i.slot==nil then return end
    if need and not BS.LootDropHelps(i,need) then return "This slot cannot make room for the selected loot." end
    if not first then return "No eligible stack can free the requested slot." end
    local winner=first.item
    local chosen=i.bag==winner.bag and i.slot==winner.slot and i.id==winner.id
    local value=first.unknown and "value unknown" or BS.Money(first.loss)
    local name=(winner.name or winner.link or ("Item "..winner.id)).." × "..winner.count..
        " ("..value..", bag "..winner.bag..", slot "..winner.slot..")"
    if chosen then
        if first.lastResort then
            return "No eligible ordinary stack. "..(first.unknown and "Keep value unknown." or "Cheapest Keep.")
        end
        if first.unknown then return "No priced option in this bag group. Review before dropping." end
        return "First choice at "..value.." for the whole stack. Ties use bag and slot order."
    end
    if row.verdict=="Keep" and not first.lastResort then return "Keep waits until ordinary options run out. First choice is "..name.."." end
    if not need and BS.free==0 and i.special and not winner.special then return "General bag space comes first. First choice is "..name.."." end
    if (row.appraisal or row).unknown and not first.unknown then return "Known prices come first. First choice is "..name.."." end
    if first.unknown then return "Values unknown. Bag and slot order favor "..name.."." end
    if row.loss==first.loss then return "Same value. Bag and slot order favor "..name.."." end
    return "First choice is "..name.."."
end

function BS.DecisionEvidence(row)
    local lines={}
    local automatic=false
    for _,entry in ipairs(row.trace or {}) do
        local c=entry.claim
        local key=c.rule or ruleForClaim[c.kind]
        local label=BS.ruleTitles[key] or claimLabels[c.kind]
        if label and entry.units>0 then
            lines[#lines+1]=label.." · "..c.route.." "..entry.units.." of "..row.count
            if c.reason and c.reason~=row.reason then lines[#lines+1]=c.reason end
            if key then automatic=true end
        elseif key and c.route=="Keep" and row.verdict=="Keep" and (c.units or row.count)>0 then
            lines[#lines+1]="Also matches "..label..". "..(c.reason or "")
            automatic=true
        end
    end
    if row.bandageComparison then lines[#lines+1]=row.bandageComparison end
    if row.provider=="practical" and not row.split and (row.keep or 0)==0 and not row.userReleased then
        lines[#lines+1]="No Keep, bank or delivery rule reserved this stack."
    end
    if automatic then lines[#lines+1]="Change automatic rules in Settings > Keep rules." end
    if row.item and row.item.bag~=nil and row.item.slot~=nil and BS.bySlot and
        BS.bySlot[row.item.bag..":"..row.item.slot] then
        local why=dropReason(row)
        if why then lines[#lines+1]="Make room · "..why end
    end
    return table.concat(lines,"\n")
end

function BS.ProviderDetail(row,planText)
    if row.provider ~= "itemtree" and row.provider ~= "practical" then return nil end
    local sale=row.appraisal or row
    local q=sale.quote or {}
    local lines={row.reason or row.verdict}
    if planText then lines[#lines+1]="\n|cffffd100Bank Plan|r\n"..planText end
    local evidence=BS.DecisionEvidence(row)
    if evidence~="" then lines[#lines+1]="\n|cffffd100How Bag Steward decided|r\n"..evidence end
    lines[#lines+1]="\n|cffffd100Whole-stack value|r  "..(sale.unknown and "Unknown" or BS.Money(sale.loss))
    lines[#lines+1]="Vendor return: "..BS.Money(sale.vendor)
    if sale.grossAH then
        lines[#lines+1]="Last auction quote: "..BS.Money(q.ah).." each · "..BS.Money(sale.grossAH).." total ("..(q.source or "Auction")..")"
        lines[#lines+1]="Expected return: "..BS.Money(sale.ah).." after fees, risk and time."
        if q.age then lines[#lines+1]="Quote age: "..q.age.." days"..(sale.quoteStale and " (stale)" or "") end
        if sale.depositUnaffordable then lines[#lines+1]="Cannot cover the "..BS.Money(sale.deposit).." deposit." end
    elseif q.ah then
        lines[#lines+1]="Auction excluded for bound, quest or unconfirmed trade status."
    elseif row.provider=="practical" then
        lines[#lines+1]="No auction quote available."
    end
    if sale.de then lines[#lines+1]="Estimated disenchant return: "..BS.Money(sale.de) end
    local auction = BS.AuctionContextText(sale)
    if auction then
        lines[#lines+1]=auction
        lines[#lines+1]="Bag holding cost: "..BS.Money(sale.holdingCost)
    end
    if sale.de and sale.deThreshold then lines[#lines+1]="Minimum disenchant gain: "..BS.Money(math.ceil(sale.deThreshold)) end
    if row.verdict~="Keep" and sale.reason and sale.reason~=row.reason then lines[#lines+1]=sale.reason end
    if sale.priceSource then lines[#lines+1]="Price source: "..sale.priceSource end
    lines[#lines+1]="Evaluator: "..(row.providerLabel or "ItemTree")
    return table.concat(lines,"\n")..(BS.QuestClutterDetail and BS.QuestClutterDetail(row) or "")
end

function BS.ConnectEvaluator()
    if type(Poise)=="table" and Poise.On and BS.poiseConnected~=Poise then
        if pcall(Poise.On,Poise,"REFRESH",function() BS.QueueScan() end) then BS.poiseConnected=Poise end
    end
    local api = ItemTreeAPI
    if api and not BS.itemTreeConnected then
        BS.itemTreeConnected = true
        if api.RegisterReadyCallback then api.RegisterReadyCallback(function() BS.QueueScan() end) end
        if api.RegisterChangeCallback then api.RegisterChangeCallback(function() BS.QueueScan() end) end
        if api.RequestData then pcall(api.RequestData) end
    end
end
