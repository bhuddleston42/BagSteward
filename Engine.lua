local _, BS = ...
_G.BagSteward = BS
BS.VERSION = "0.7.0"
BS.defaults = {
    evaluator = "practical", autoVendor = true, autoAH = true, lootHelper = true, bagMarks = true, daylightBagMarks = true,
    makeRoomHotkey = false, pauseRXPDiscard = false,
    minimapButton = true, ignoreQuest = true, ignoreTools = true,
    confirmDrop = false, confirmSell = true, duration = 3, attempts = 2,
    ahCut = 0.05, defaultSaleRate = 0.35, minGain = 100, relativeGain = 0.25,
    copperPerHour = 0, secondsPerListing = 15, deSeconds = 5,
    deRealization = 0.85, depositFloor = 100, maxAge = 3,
}
BS.colors = {AH = "ff77bbff", Vendor = "ffffcc66", DE = "ffc68cff",
    Keep = "ff88dd88", Bank = "ffc7a3ff", Review = "ffbbbbbb", Obsolete = "ffff8059", Discard = "ffff8059"}
BS.marks = {AH = "A", Vendor = "V", DE = "D", Keep = "K", Bank = "B", Review = "?", Discard = "X"}
BS.colors["Send to alt"],BS.marks["Send to alt"]="ff95e6e0","M"
function BS.BadgeSymbol(letter)
    -- Keep one readable letter per route across bag displays.
    return letter
end

function BS.IsDisenchantGear(item)
    return (item.classID==2 or item.classID==4) and type(item.quality)=="number" and
        item.quality>=2 and item.quality<=4 and type(item.equipLoc)=="string" and
        item.equipLoc~="" and item.equipLoc~="INVTYPE_BAG"
end

-- Reusable profession-tool item IDs, checked against the installed Forever
-- 1.60.1 tool data. Raw rods, vials and other consumed materials are not tools.
local professionTools = {
    [2901]=true, [4471]=true, [5956]=true, [6206]=true,
    [6218]=true, [6219]=true, [6339]=true, [7005]=true,
    [9149]=true, [10498]=true, [11130]=true, [11145]=true,
    [13503]=true, [16207]=true,
    [259229]=true, [269716]=true, [285280]=true, [285281]=true,
}
-- SpellTotems / ToolItems categories 2-5 in the Forever client data.
-- These are reusable spell requirements. Equippable relics have separate IDs.
local spellTotems = {[5175]=true, [5176]=true, [5177]=true, [5178]=true}
function BS.IsSpellTotem(id)
    return spellTotems[id] == true
end

function BS.IsProfessionTool(id, classID, subClassID)
    if professionTools[id] then return true end
    if classID == 2 and subClassID == 20 then return true end -- Fishing poles.
    local professionClass = Enum and Enum.ItemClass and Enum.ItemClass.Profession
    return professionClass ~= nil and classID == professionClass or false
end

function BS.IsQuestKept(item, cfg, released)
    return cfg.ignoreQuest and item.quest and not (released and released[item.id])
end

function BS.IsKept(row)
    return row and (row.verdict=="Keep" or row.verdict=="Bank" or row.verdict=="Send to alt")
end
function BS.IsProtected(row)
    return row and (row.questKeep or row.protectedTool or row.protectedByProvider or row.bankKeep)
end

function BS.Copy(t)
    local r = {}
    for k, v in pairs(t or {}) do r[k] = type(v) == "table" and BS.Copy(v) or v end
    return r
end

function BS.Money(value)
    if type(value) ~= "number" then return "--" end
    local sign = value < 0 and "-" or ""
    value = math.floor(math.abs(value) + 0.5)
    local g, s, c = math.floor(value / 10000), math.floor(value / 100) % 100, value % 100
    if g > 0 then return string.format("%s%dg %02ds %02dc", sign, g, s, c) end
    if s > 0 then return string.format("%s%ds %02dc", sign, s, c) end
    return sign .. c .. "c"
end

function BS.Color(text, verdict)
    return "|c" .. (BS.colors[verdict] or BS.colors.Review) .. text .. "|r"
end

-- Sources describe their use of this physical stack. Only this allocator assigns
-- its units and writes the verdict consumed by badges, bank, mail and actions.
local claimPriority = {
    spellFocus=0, excluded=1, release=2, manualKeep=3, manualBank=4, tool=5, quest=6,
    order=7, project=8, floor=9, transfer=10, supply=11, obsolete=12,
    providerKeep=13, storage=14, bankAward=14, sale=15,
}

local function shallowCopy(source)
    local copy={}
    for key,value in pairs(source) do copy[key]=value end
    return copy
end

local function recipientKey(claim)
    local recipient=claim.recipient
    if type(recipient)=="table" then return recipient.guid or recipient.name or "" end
    return recipient or ""
end

local function claimBefore(a,b)
    local left,right=claimPriority[a.kind],claimPriority[b.kind]
    if left~=right then return left<right end
    if (a.value or 0)~=(b.value or 0) then return (a.value or 0)>(b.value or 0) end
    -- Equal economic value must not make the outcome depend on roster/table order.
    if a.route~=b.route then return a.route<b.route end
    local ar,br=recipientKey(a),recipientKey(b)
    if ar~=br then return ar<br end
    if (a.source or "")~=(b.source or "") then return (a.source or "")<(b.source or "") end
    if (a.reason or "")~=(b.reason or "") then return (a.reason or "")<(b.reason or "") end
    return (a.units or math.huge)>(b.units or math.huge)
end

function BS.ResolveStack(base,claims,options)
    options=options or {}
    local count=base.item.count or base.count or 1
    local row=shallowCopy(base)
    row.appraisal,row.claims=base,claims
    row.count,row.localKeep,row.bankUnits,row.mailUnits=count,0,0,0
    row.allocations,row.trace={},{}
    local eligible={}
    local function gather(list)
        for _,claim in ipairs(list or {}) do
            if claim.kind=="storage" and options.storagePlanned then
                row.trace[#row.trace+1]={claim=claim,units=0,storagePlanned=true}
            else
                assert(claimPriority[claim.kind] and BS.marks[claim.route],"Invalid Bag Steward claim")
                eligible[#eligible+1]=claim
            end
        end
    end
    if BS.IsSpellTotem(base.item.id) then
        eligible[#eligible+1]={kind="spellFocus",route="Keep",reason="Required to cast shaman totem spells."}
    end
    gather(claims)
    gather(options.additional)
    table.sort(eligible,claimBefore)

    local remaining=count
    local primary,primaryRecipient
    local function allocate(route,units,claim)
        local allocations=row.allocations
        allocations[#allocations+1]={route=route,units=units,claim=claim}
        local recipient=claim and recipientKey(claim) or ""
        if not primary then
            primary,primaryRecipient=route,recipient
        elseif primary~=route or primaryRecipient~=recipient then
            row.split=true
        end
        if route=="Keep" then row.localKeep=row.localKeep+units
        elseif route=="Bank" then row.bankUnits=row.bankUnits+units
        elseif route=="Send to alt" then row.mailUnits=row.mailUnits+units end
        remaining=remaining-units
    end
    for _,claim in ipairs(eligible) do
        local units=math.min(remaining,math.max(0,math.floor(claim.units or count)))
        row.trace[#row.trace+1]={claim=claim,units=units}
        if units>0 then
            allocate(claim.route,units,claim)
            if claim.kind=="project" and claim.fields and claim.fields.professionReserve then
                row.professionReserve=(row.professionReserve or 0)+units
            end
        end
    end
    local residual=base
    if remaining>0 then
        local price=options.saleForUnits or (remaining<count and base.saleForUnits)
        if price then residual=price(remaining) end
        allocate(residual.verdict,remaining,nil)
    end

    local first=row.allocations[1]
    local winner=first and first.claim
    if winner then
        for key,value in pairs(winner.fields or {}) do
            if key~="professionReserve" then row[key]=value end
        end
        row.reason=winner.reason or base.reason
    else
        for key,value in pairs(residual) do
            if key~="item" and key~="count" then row[key]=value end
        end
    end
    row.verdict=primary or base.verdict
    row.letter=(winner and winner.fields and winner.fields.letter) or
        (not winner and residual.letter) or BS.marks[row.verdict]
    row.keep=row.localKeep+row.bankUnits+row.mailUnits
    row.extra=count-row.keep
    if row.extra>0 then
        local last=row.allocations[#row.allocations]
        row.surplusAction=last.route=="AH" and "Auction" or last.route
    else row.surplusAction="Keep" end
    if row.keep>0 then
        row.unknown=false
        row.protectedByProvider=true
        if row.bankUnits>0 then row.bankKeep=true end
    else
        row.unknown=row.verdict=="Review" or row.unknown==true
    end
    row.loss=row.loss or 0
    if row.obsoleteQuest then
        row.item=shallowCopy(base.item)
        row.item.obsoleteQuest,row.item.retiredQuest,row.item.quest=true,true,false
    end
    return row
end

-- Return the final appraisal for this physical stack. A matching bank plan is
-- the second result when callers also need its allocation and demand evidence.
function BS.Decision(bag,slot,id,link,count,guid)
    if bag==nil or slot==nil then return end
    local row=BS.bySlot and BS.bySlot[bag..":"..slot]
    if row then
        local item=row.item
        if (id and item.id~=id) or (link and item.link~=link) or (count and item.count~=count)
            or (guid and item.guid and guid~=item.guid) then return end
        id=id or item.id
    end
    local planner=BS.BankPlanner
    local pick=planner and planner.Lookup and planner.Lookup(bag,slot,id,link,count)
    if pick and guid and pick.item.guid and pick.item.guid~=guid then pick=nil end
    return row or pick,pick
end

function BS.BadgeText(row)
    local mark=BS.BadgeSymbol(row.letter or BS.marks[row.verdict]) or "?"
    return BS.Color(mark..(row.split and "+" or ""),row.obsoleteQuest and "Obsolete" or row.verdict)
end

-- Pure valuation: unit quotes in copper, returned amounts for this whole stack.
-- Nothing in this module picks up, destroys, sells or casts on an item.
function BS.Liquidate(item, count, quote, ctx, cfg, canDE)
    cfg, quote, ctx = cfg or BS.defaults, quote or {}, ctx or {}
    count = count or item.count or 1
    local r = {item = item, quote = quote, verdict = "Review", reasons = {},
        vendor = item.noValue and 0 or item.vendor and item.vendor * count or nil, count = count}
    local vendor = r.vendor or 0
    local pressure = math.max(0, math.min(1, ctx.pressure or 0))
    local income = (cfg.copperPerHour or 0) > 0 and cfg.copperPerHour or
        (600 + 8 * ((ctx.level or 1) - 1)^2)
    r.hourValue = income
    r.threshold = math.max(cfg.minGain or BS.defaults.minGain, vendor * (cfg.relativeGain or BS.defaults.relativeGain)) *
        (1 + math.max(0, (pressure - 0.75) / 0.25) * 2)
    r.holdingCost = 0
    -- A short conservative horizon; regional sale rate is a per-listing proxy,
    -- not a promise that this stack will sell.
    local p = math.max(0, math.min(1, quote.saleRate or cfg.defaultSaleRate or BS.defaults.defaultSaleRate))
    local tries = math.max(1, math.min(5, math.floor(cfg.attempts or BS.defaults.attempts)))
    r.saleRate, r.assumedRate = p, quote.saleRate == nil
    r.pSold, r.failed, r.listings = 1 - (1-p)^tries, 0, 0
    for k = 1, tries do
        r.failed = r.failed + (1-p)^k
        r.listings = r.listings + (1-p)^(k-1)
    end
    if quote.ah and item.bound == false and not item.quest then
        r.grossAH = quote.ah * count
        r.confidence = quote.confidence or 0.8
        local gross = r.grossAH * r.confidence
        r.deposit = count == (item.count or 1) and quote.deposit or nil
        r.depositEstimated = r.deposit == nil
        if r.deposit == nil then
            -- Estimated Forever listing durations are 2, 8 and 24 hours.
            local factor = ({1, 4, 12})[cfg.duration] or 12
            r.deposit = math.max(cfg.depositFloor or BS.defaults.depositFloor, math.floor(vendor * 0.05) * factor)
        end
        local handling = r.listings * income * (cfg.secondsPerListing or BS.defaults.secondsPerListing) / 3600
        -- Value the blocked slot for 2 minutes at full bags, zero at <=75%.
        r.holdingCost = income * 120 / 3600 * math.max(0, (pressure-0.75)/0.25)
        r.ah = r.pSold * gross * (1 - (cfg.ahCut or BS.defaults.ahCut)) + (1-r.pSold)*vendor
            - r.failed*r.deposit - handling - r.holdingCost
        r.depositUnaffordable = ctx.money ~= nil and r.deposit > ctx.money
    end
    if type(quote.de) == "number" and quote.de > 0 and item.gear then
        r.grossDE = quote.de * count
        -- Expected materials value, with an explicit realization allowance.
        r.de = r.grossDE * (cfg.deRealization or BS.defaults.deRealization) * (1 - (cfg.ahCut or BS.defaults.ahCut))
            - income * (cfg.deSeconds or BS.defaults.deSeconds) * count / 3600
    end
    if item.loaded and r.vendor ~= nil and r.vendor > 0 then
        r.verdict, r.reason = "Vendor", "Reliable cash; other routes do not clear the effort hurdle."
    else
        r.reason = item.loaded and "No vendor return. Review its use before discarding." or
            "Item data pending; this is not a zero-value appraisal."
    end
    local best = vendor
    r.auctionNet = r.ah
    r.auctionGain = r.ah and (r.ah - vendor)
    r.auctionThreshold = r.threshold
    r.quoteStale = quote.age and quote.age > (cfg.maxAge or BS.defaults.maxAge)
    if item.loaded and r.ah and not r.depositUnaffordable and not r.quoteStale
        and r.ah > best and r.ah >= best + r.threshold then
        best, r.verdict, r.reason = r.ah, "AH", "Expected extra return clears the time and bag-space hurdle."
    end
    r.deGain = r.de and (r.de - best)
    r.deThreshold = r.threshold
    if item.loaded and r.de and ctx.canDE and canDE ~= false and r.de > best and r.de >= best + r.threshold then
        best, r.verdict, r.reason = r.de, "DE", "Expected materials return is better; check item/skill eligibility."
    end
    r.loss = best
    r.unknown = r.verdict == "Review"
    return r
end

function BS.ProtectClaims(claims,item,ctx,cfg,storage)
    if ctx.ignored and ctx.ignored[item.id] then
        claims[#claims+1]={kind="manualKeep",route="Keep",fields={ignored=true},
            reason="You marked this item Keep on this character."}
    end
    if item.tool and cfg.ignoreTools then
        claims[#claims+1]={kind="tool",route="Keep",fields={protectedTool=true},
            reason="Profession tool: kept by Bag Steward's protection setting."}
    end
    local required
    if BS.QuestReserveUnits then
        required=BS.QuestReserveUnits(item,ctx,cfg,storage)
    elseif BS.IsQuestKept(item,cfg,ctx.releasedQuestKeeps) then
        required=item.count or 1
    end
    if required and required>0 then
        claims[#claims+1]={kind="quest",route="Keep",units=required,fields={questKeep=true},
            reason=item.questUse and ("Quest reserve: "..item.questUse.text) or "Quest item: protected."}
    end
end

function BS.Evaluate(item, quote, ctx, cfg, canDE)
    cfg, ctx = cfg or BS.defaults, ctx or {}
    local base=BS.Liquidate(item,item.count,quote,ctx,cfg,canDE)
    local claims={}
    BS.ProtectClaims(claims,item,ctx,cfg)
    if item.quest and not cfg.ignoreQuest then
        claims[#claims+1]={kind="sale",route="Review",reason="Quest auto-keep is off. Check its use before discarding."}
    end
    base.saleForUnits=function(units) return BS.Liquidate(item,units,quote,ctx,cfg,canDE) end
    return BS.ResolveStack(base,claims)
end

function BS.Rank(rows, full)
    local list = {}
    for _, row in ipairs(rows) do
        if not row.ignored and not BS.IsProtected(row) then list[#list+1] = row end
    end
    table.sort(list, function(a, b)
        if full and a.item.special ~= b.item.special then return not a.item.special end
        if a.unknown ~= b.unknown then return not a.unknown end
        if a.loss ~= b.loss then return a.loss < b.loss end
        if a.item.bag ~= b.item.bag then return a.item.bag < b.item.bag end
        return a.item.slot < b.item.slot
    end)
    return list
end

function BS.BagAcceptsLoot(bag, family, loot)
    local indexes = Enum and Enum.BagIndex
    if indexes and bag == indexes.ReagentBag then return loot.reagent == true end
    if indexes and bag == indexes.Keyring then return loot.family == 256 end
    if family == 0 then return true end
    local classes = Enum and Enum.ItemClass
    if classes and loot.class and (loot.class == classes.Container or loot.class == classes.Quiver) then return false end
    return bit.band(family, loot.family) ~= 0
end

function BS.LootDropHelps(item, loot)
    if item.locked or item.id == loot.id then return false end
    if not BS.BagAcceptsLoot(item.bag, item.bagFamily, loot) then return false end
    return loot.capacity < loot.quantity and loot.capacity + loot.stackSize >= loot.quantity
end

function BS.FindLootDrop(rows, needs)
    for _, row in ipairs(rows) do
        for _, loot in ipairs(needs) do
            if BS.LootDropHelps(row.item, loot) then return row, loot end
        end
    end
end
