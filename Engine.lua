local _, BS = ...
_G.BagSteward = BS
BS.VERSION = "0.1.9"
BS.defaults = {
    autoVendor = true, autoAH = true, lootHelper = true, bagMarks = true,
    minimapButton = true, ignoreQuest = true, ignoreTools = true,
    confirmDrop = true, confirmSell = true, duration = 1, attempts = 2,
    ahCut = 0.05, defaultSaleRate = 0.35, minGain = 100, relativeGain = 0.25,
    copperPerHour = 0, secondsPerListing = 15, deSeconds = 5,
    deRealization = 0.85, depositFloor = 100, maxAge = 3,
}
BS.colors = {AH = "ff77bbff", Vendor = "ffffcc66", DE = "ffc68cff",
    Keep = "ff88dd88", Review = "ffbbbbbb"}
BS.marks = {AH = "A", Vendor = "V", DE = "D", Keep = "K", Review = "?"}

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

function BS.IsProtected(row)
    return row and (row.protectedQuest or row.protectedTool)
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
            r.deposit = math.max(cfg.depositFloor, vendor * 0.15 * 2^(cfg.duration-1))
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
    if item.quest then
        if cfg.ignoreQuest then
            r.verdict, r.reason, r.protectedQuest = "Keep", "Quest item: protected by the Ignore quest items setting.", true
            if item.questUse then r.reason="Quest turn-in: "..item.questUse.text.."." end
        else
            r.verdict, r.reason = "Review", "Quest protection disabled. Check its use before discarding."
        end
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
