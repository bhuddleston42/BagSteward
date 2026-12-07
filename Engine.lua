local _, BS = ...
_G.BagSteward = BS
BS.VERSION = "0.4.8"
BS.defaults = {
    evaluator = "practical", autoVendor = true, autoAH = true, lootHelper = true, bagMarks = true,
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
    return letter=="M" and "|TInterface\\MailFrame\\Mail-Icon:12:12|t" or letter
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

function BS.BadgeText(row)
    return BS.Color(BS.BadgeSymbol(row.letter or BS.marks[row.verdict]),row.obsoleteQuest and "Obsolete" or row.verdict)
end

-- Pure valuation: unit quotes in copper, returned amounts for this whole stack.
-- Nothing in this module picks up, destroys, sells or casts on an item.
function BS.Evaluate(item, quote, ctx, cfg)
    cfg, quote, ctx = cfg or BS.defaults, quote or {}, ctx or {}
    local count = item.count or 1
    local r = {item = item, quote = quote, verdict = "Review", reasons = {},
        vendor = item.vendor and item.vendor * count or nil, count = count}
    local vendor = r.vendor or 0
    local pressure = math.max(0, math.min(1, ctx.pressure or 0))
    local income = cfg.copperPerHour > 0 and cfg.copperPerHour or
        (600 + 8 * ((ctx.level or 1) - 1)^2)
    r.hourValue = income
    r.threshold = math.max(cfg.minGain, vendor * cfg.relativeGain) *
        (1 + math.max(0, (pressure - 0.75) / 0.25) * 2)
    r.holdingCost = 0
    -- A short conservative horizon; regional sale rate is a per-listing proxy,
    -- not a promise that this stack will sell.
    local p = math.max(0, math.min(1, quote.saleRate or cfg.defaultSaleRate))
    local tries = math.max(1, math.min(5, math.floor(cfg.attempts)))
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
        r.deposit = quote.deposit
        r.depositEstimated = r.deposit == nil
        if r.deposit == nil then
            r.deposit = math.max(cfg.depositFloor, vendor * 0.15 * ({1, 4, 12})[cfg.duration])
        end
        local handling = r.listings * income * cfg.secondsPerListing / 3600
        -- Value the blocked slot for 2 minutes at full bags, zero at <=75%.
        r.holdingCost = income * 120 / 3600 * math.max(0, (pressure-0.75)/0.25)
        r.ah = r.pSold * gross * (1-cfg.ahCut) + (1-r.pSold)*vendor
            - r.failed*r.deposit - handling - r.holdingCost
        r.depositUnaffordable = ctx.money ~= nil and r.deposit > ctx.money
    end
    if quote.de and item.gear then
        r.grossDE = quote.de * count
        -- Expected materials value, with an explicit realization allowance.
        r.de = r.grossDE * cfg.deRealization * (1-cfg.ahCut)
            - income * cfg.deSeconds * count / 3600
    end
    if item.loaded and r.vendor ~= nil and r.vendor > 0 then
        r.verdict, r.reason = "Vendor", "Reliable cash; other routes do not clear the effort hurdle."
    else
        r.reason = item.loaded and "No vendor return. Review its use before discarding." or
            "Item data pending; this is not a zero-value appraisal."
    end
    local best = vendor
    if r.ah and not r.depositUnaffordable and r.ah > best + r.threshold then
        best, r.verdict, r.reason = r.ah, "AH", "Expected extra return clears the time and bag-space hurdle."
    end
    if r.de and ctx.canDE and r.de > best + r.threshold then
        best, r.verdict, r.reason = r.de, "DE", "Expected materials return is better; check item/skill eligibility."
    end
    if item.tool and cfg.ignoreTools then
        r.verdict, r.reason, r.protectedTool = "Keep", "Profession tool: protected by the Ignore profession tools setting.", true
    end
    if BS.IsQuestKept(item, cfg, ctx.releasedQuestKeeps) then
        r.verdict, r.reason, r.questKeep = "Keep", "Automatically kept as a quest item.", true
        if item.questUse then r.reason="Quest turn-in: "..item.questUse.text.."." end
    elseif item.quest and not cfg.ignoreQuest and not r.protectedTool then
        r.verdict, r.reason = "Review", "Quest auto-keep is off. Check its use before discarding."
    end
    if ctx.ignored and ctx.ignored[item.id] then
        r.verdict, r.reason, r.ignored = "Keep", "Marked Keep (all copies of this item on this character).", true
    end
    -- Opportunity cost per occupied slot, never the unit price. Quest/tool
    -- protections are separate from manual ignores; other types stay eligible.
    r.loss = math.max(vendor, r.ah or 0, ctx.canDE and r.de or 0)
    r.unknown = not item.loaded or (vendor == 0 and not r.ah and not (ctx.canDE and r.de))
    return r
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
