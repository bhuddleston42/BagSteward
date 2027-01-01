local _, BS = ...
_G.BagSteward = BS
BS.VERSION = "0.9.0"
BS.defaults = {
    evaluator = "practical", autoVendor = true, autoAH = true, lootHelper = true, bagMarks = true, daylightBagMarks = true,
    makeRoomHotkey = false, pauseRXPDiscard = false,
    minimapButton = true,
    showBagAdvice = true, confirmDrop = false, confirmSell = true, duration = 3, attempts = 2,
    ahCut = 0.05, defaultSaleRate = 0.35, minGain = 100, relativeGain = 0.25,
    copperPerHour = 0, secondsPerListing = 15, deSeconds = 5,
    deRealization = 0.85, depositFloor = 100, maxAge = 3,
}
-- Keys are the saved profile fields. The options panel renders this same list.
BS.keepRules = {
    { "ignoreQuest", "Quest items", "Active quest items and quantities needed for turn-ins." },
    { "ignoreTools", "Profession tools", "Reusable tools, fishing poles and rods." },
    { "keepHearth", "Hearthstone", "Your return trip." },
    { "keepTotems", "Shaman totems", "The four reusable spell requirements." },
    { "keepActionBar", "Action bar items", "Items placed on your bars or identified by item macros." },
    { "keepCast", "Spell reagents", "Supplies for spells you know." },
    { "keepProjects", "Active crafting projects", "Materials reserved by Profession Steward." },
    { "keepGear", "Usable gear upgrades", "Upgrades you can equip now, identified by Poise or ItemTree." },
    { "keepBags", "Bag upgrades", "Useful bags identified by ItemTree." },
    { "keepCrates", "Waylaid Crates", "Useful crates and materials to fill them." },
    { "keepTraining", "Training materials", "Materials for ItemTree training and stock targets." },
    { "keepWind", "Windstones", "Healing and currency on Zephras Isle." },
    { "keepBandages", "Best bandages", "One stack of the strongest usable bandage." },
    { "keepFood", "Best food", "One stack for restoring health." },
    { "keepWater", "Best drinks", "One stack for restoring mana." },
    { "keepPotions", "Best potions", "One stack for each type of restoration." },
    { "keepBuffs", "Food buffs", "One stack per useful class or XP food." },
    { "keepPet", "Pet food", "One stack your current pet can eat." },
    { "keepActions", "Ready to use", "Items with an immediate ItemTree action." },
    { "keepFaire", "Darkmoon Faire", "Items for Faire turn-ins." },
    { "keepAmmo", "Ammunition", "Ammo identified for your character." },
    { "keepCollectibles", "Collectibles and camping", "Toys, cosmetics and camp items." },
    { "keepLegendary", "Legendary items", "Legendary items identified by ItemTree." },
    { "keepTracked", "Tracked professions", "Materials for a profession you track in ItemTree." },
    { "keepChain", "Intermediate materials", "Materials used through another recipe." },
    { "keepCurrent", "Current use count", "ItemTree reports a current use without a named rule." },
}
BS.ruleTitles={}
for _,rule in ipairs(BS.keepRules) do
    BS.defaults[rule[1]]=true
    BS.ruleTitles[rule[1]]=rule[2]
end

function BS.KeepEnabled(key,cfg)
    return (cfg or BS.db or BS.defaults)[key]~=false
end

BS.colors = {AH = "ff77bbff", Vendor = "ffffcc66", DE = "ffc68cff",
    Keep = "ff88dd88", Bank = "ffc7a3ff", Review = "ffbbbbbb", Obsolete = "ffff8059", Discard = "ffff8059"}
BS.marks = {AH = "A", Vendor = "V", DE = "D", Keep = "K", Bank = "B", Review = "?", Discard = "X"}
BS.colors["Send to alt"],BS.marks["Send to alt"]="ff95e6e0","M"
function BS.BadgeSymbol(letter,manual)
    -- Preserve the single-letter API for older displays.
    if letter=="K" and manual then return "K*" end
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
    return spellTotems[id] == true and BS.KeepEnabled("keepTotems")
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

-- Forever 1.60.1.71346. SkillLineAbility joined to SpellReagents and
-- SpellName, class casts only. Ranks run highest first. A shared item has
-- one reserve, regardless of how many known spells consume it.
local costs = {
    {name="Arcane Brilliance",waivable=true,ranks={{23028,17020,1}}},
    {name="Blind",ranks={{2094,5530,1}}},
    {name="Create Firestone",personal=true,ranks={{17953,6265,1},{17952,6265,1},{17951,6265,1},{6366,6265,1}}},
    {name="Create Healthstone",personal=true,ranks={{11730,6265,1},{11729,6265,1},{6202,6265,1},{6201,6265,1},{5699,6265,1}}},
    {name="Create Soulstone",personal=true,ranks={{20757,6265,1},{20756,6265,1},{20755,6265,1},{20752,6265,1},{693,6265,1}}},
    {name="Create Spellstone",personal=true,ranks={{17728,6265,1},{17727,6265,1},{2362,6265,1}}},
    {name="Divine Intervention",waivable=true,ranks={{19752,17033,1}}},
    {name="Gift of the Wild",waivable=true,ranks={{21850,17026,1},{21849,17021,1}}},
    {name="Greater Blessing of Kings",waivable=true,ranks={{25898,21177,1}}},
    {name="Greater Blessing of Might",waivable=true,ranks={{25916,21177,1},{25782,21177,1}}},
    {name="Greater Blessing of Wisdom",waivable=true,ranks={{25918,21177,1},{25894,21177,1}}},
    {name="Inferno",waivable=true,ranks={{1122,5565,1}}},
    {name="Levitate",ranks={{1706,17056,1}}},
    {name="Portal of Summoning",personal=true,ranks={{437169,6265,5}}},
    {name="Portal: Darnassus",waivable=true,ranks={{11419,17032,1}}},
    {name="Portal: Ironforge",waivable=true,ranks={{11416,17032,1}}},
    {name="Portal: Orgrimmar",waivable=true,ranks={{11417,17032,1}}},
    {name="Portal: Stormwind",waivable=true,ranks={{10059,17032,1}}},
    {name="Portal: Thunder Bluff",waivable=true,ranks={{11420,17032,1}}},
    {name="Portal: Undercity",waivable=true,ranks={{11418,17032,1}}},
    {name="Prayer of Fortitude",waivable=true,ranks={{21564,17029,1},{21562,17028,1}}},
    {name="Prayer of Shadow Protection",waivable=true,ranks={{27683,17029,1}}},
    {name="Prayer of Spirit",waivable=true,ranks={{27681,17029,1}}},
    {name="Rebirth",waivable=true,ranks={{20748,17038,1},{20747,17037,1},{20742,17036,1},{20739,17035,1},{20484,17034,1}}},
    {name="Reincarnation",waivable=true,trigger=true,ranks={{21169,17030,1},{20608,17030,1}}},
    {name="Ritual of Doom",waivable=true,ranks={{18540,16583,1}}},
    {name="Ritual of Summoning",personal=true,ranks={{698,6265,1}}},
    {name="Shadowburn",personal=true,ranks={{18871,6265,1},{18870,6265,1},{18869,6265,1},{18868,6265,1},{18867,6265,1},{17877,6265,1}}},
    {name="Slow Fall",ranks={{130,17056,1}}},
    {name="Soul Fire",personal=true,ranks={{17924,6265,1},{6353,6265,1}}},
    {name="Study",ranks={{1302508,17056,1}}},
    {name="Subjugate Demon",personal=true,ranks={{11726,6265,1},{11725,6265,1},{1098,6265,1}}},
    {name="Summon Felhunter",personal=true,ranks={{691,6265,1}}},
    {name="Summon Incubus",personal=true,ranks={{713,6265,1}}},
    {name="Summon Succubus",personal=true,ranks={{712,6265,1}}},
    {name="Summon Voidwalker",personal=true,ranks={{697,6265,1}}},
    {name="Teleport: Dalaran",waivable=true,ranks={{1297659,17031,1}}},
    {name="Teleport: Darnassus",waivable=true,ranks={{3565,17031,1}}},
    {name="Teleport: Ironforge",waivable=true,ranks={{3562,17031,1}}},
    {name="Teleport: Orgrimmar",waivable=true,ranks={{3567,17031,1}}},
    {name="Teleport: Stormwind",waivable=true,ranks={{3561,17031,1}}},
    {name="Teleport: Thunder Bluff",waivable=true,ranks={{3566,17031,1}}},
    {name="Teleport: Undercity",waivable=true,ranks={{3563,17031,1}}},
    {name="Vanish",ranks={{1857,5140,1},{1856,5140,1}}},
    {name="Water Breathing",ranks={{131,17057,1}}},
    {name="Water Walking",ranks={{546,17058,1}}},
}
local economy = {1225503,1262636,1262638,1262643,1262647,1262650,1262654,1262662}
local function readKnown(id)
    local fn=C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell or IsSpellKnown
    if not fn then return end
    local ok,result=pcall(fn,id)
    if ok and not (issecretvalue and issecretvalue(result)) and type(result)=="boolean" then return result end
end

-- Never apply the logged-in character's exemption to an alt.
local function waived(book,learned,live)
    if book and book.reagentEconomy then return true end
    for _,id in ipairs(economy) do
        if learned[id] or live and readKnown(id) then return true end
        if live and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            local ok,aura=pcall(C_UnitAuras.GetPlayerAuraBySpellID,id)
            if ok and not (issecretvalue and issecretvalue(aura)) and aura then return true end
        end
    end
end

function BS.CastNeeds(book,live)
    local learned,needs={},{}
    for _,s in ipairs(book and book.items or {}) do
        if s.id and not (s.isUnlearned or s.isOffSpec or s.isTemporary or s.inactive or s.active==false
            or s.learned==false or s.isActive==false or s.disabled) then learned[s.id]=s end
    end
    local free=waived(book,learned,live)
    for _,cost in ipairs(costs) do
        for _,rank in ipairs(cost.ranks) do
            local id,item,perCast=rank[1],rank[2],rank[3]
            local row=learned[id]
            local known
            if live then known=readKnown(id) end
            if known==true or known==nil and row then
                -- A passive trigger can itself consume its listed reagent.
                if not (row and (row.passive or row.isPassive) and not cost.trigger)
                    and not (free and cost.waivable)
                    and not (row and (row.noReagentCost or row.reagentExempt)) then
                    local quantity=math.max(5,perCast)
                    if not needs[item] or needs[item].quantity<quantity then
                        needs[item]={quantity=quantity,spell=row and row.name or cost.name,
                            perCast=perCast,personal=cost.personal}
                    end
                end
                break
            end
        end
    end
    return needs
end

-- Sources describe their use of this physical stack. Only this allocator assigns
-- its units and writes the verdict consumed by badges, bank, mail and actions.
local claimPriority = {
    spellFocus=0, excluded=1, release=2, manualKeep=3, manualBank=4, actionBar=4.5, tool=5, quest=6,
    order=7, cast=7.5, project=8, floor=9, transfer=10, supply=11, obsolete=12,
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

local auctionLabels = {field="Away from AH", town="AH nearby", open="AH open"}

function BS.AuctionContextText(sale)
    if not sale.ah or not sale.auctionThreshold then return end
    local label = auctionLabels[sale.auctionAccess] or auctionLabels.field
    if sale.bagPressure then
        if sale.auctionAccess=="town" then label = label.." · Half bag penalty"
        elseif sale.auctionAccess=="open" then label = label.." · No bag penalty" end
    end
    return label.." · Minimum gain "..BS.Money(math.ceil(sale.auctionThreshold))
end

function BS.AddStackAdvice(tip,row)
    if not row or not row.verdict then return end
    local sale=row.appraisal or row
    local value=(sale.unknown or not sale.loss) and "Value unknown" or (BS.Money(sale.loss).." per stack")
    local label=row.ignored and "Always keep" or row.obsoleteQuest and "Quest leftover"
        or row.verdict=="AH" and "Auction" or row.verdict=="DE" and "Disenchant" or row.verdict
    local title="Bag Steward · "..BS.Color(label,row.verdict)
    if tip.AddDoubleLine then tip:AddDoubleLine(title,value,1,.82,.3,1,1,1)
    else tip:AddLine(title.." · "..value,1,.82,.3,true) end
    if row.reason and row.reason~="" then tip:AddLine(row.reason,.9,.9,.9,true) end
    if (row.verdict=="Vendor" or row.verdict=="AH") and not sale.quoteStale and not sale.depositUnaffordable then
        local detail = BS.AuctionContextText(sale)
        if detail then tip:AddLine(detail,.65,.8,1,true) end
    end
end

function BS.BadgeText(row)
    local mark=BS.BadgeSymbol(row.letter or BS.marks[row.verdict],row.ignored) or "?"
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
    local minimum = math.max(cfg.minGain or BS.defaults.minGain, vendor * (cfg.relativeGain or BS.defaults.relativeGain))
    local crowding = math.max(0, (pressure - 0.75) / 0.25)
    -- Proximity discounts only the cost of carrying a stack to auction.
    -- Preserve both configured minimums and the ordinary disenchant hurdle.
    r.auctionAccess = ctx.auctionAccess or "field"
    r.bagPressure = crowding > 0
    local auctionPressure = crowding * (r.auctionAccess=="open" and 0 or r.auctionAccess=="town" and .5 or 1)
    r.threshold = minimum * (1 + 2*crowding)
    r.auctionThreshold = minimum * (1 + 2*auctionPressure)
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
        r.holdingCost = income * 120 / 3600 * auctionPressure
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
    r.quoteStale = quote.age and quote.age > (cfg.maxAge or BS.defaults.maxAge)
    if item.loaded and r.ah and not r.depositUnaffordable and not r.quoteStale
        and r.ah > best and r.ah >= best + r.auctionThreshold then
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
            reason="K* Always keep applies to every copy on this character."}
    end
    if BS.KeepEnabled("keepActionBar",cfg) and ctx.actionItems and ctx.actionItems[item.id] then
        local source=ctx.actionItems[item.id]
        claims[#claims+1]={kind="actionBar",rule="keepActionBar",route="Keep",
            reason=type(source)=="string" and ("Assigned to "..source..". Slots include inactive pages.") or "Assigned to an action bar."}
    end
    local cast=ctx.castReserves and ctx.castReserves[tostring(item.bag)..":"..tostring(item.slot)]
    if BS.KeepEnabled("keepCast",cfg) and cast and cast.id==item.id and cast.count==item.count and cast.link==item.link then
        claims[#claims+1]={kind="cast",route="Keep",units=cast.units,fields={supplyReserve=true},
            reason=("Keep %d for %s (%d per cast)."):format(cast.units,cast.spell,cast.perCast)}
    end
    if item.tool and cfg.ignoreTools then
        claims[#claims+1]={kind="tool",route="Keep",fields={protectedTool=true},
            reason="Reusable tool for your profession."}
    end
    local required
    if BS.QuestReserveUnits then
        required=BS.QuestReserveUnits(item,ctx,cfg,storage)
    elseif BS.IsQuestKept(item,cfg,ctx.releasedQuestKeeps) then
        required=item.count or 1
    end
    if required and required>0 then
        claims[#claims+1]={kind="quest",route="Keep",units=required,fields={questKeep=true},
            reason=item.questUse and ("Quest reserve: "..item.questUse.text) or "This item is marked for a quest."}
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

-- Filter by the slot the loot actually needs before deciding whether a Keep
-- is the last resort. Never change the underlying verdict or saved choice.
function BS.Rank(rows, full, need)
    local list, fallback = {}, nil
    local function cheaper(a,b)
        if full and not need and (not a.item.special)~=(not b.item.special) then return not a.item.special end
        if (not a.unknown)~=(not b.unknown) then return not a.unknown end
        if a.loss~=b.loss then return a.loss<b.loss end
        if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
        return a.item.slot<b.item.slot
    end
    for _,row in ipairs(rows) do
        local item=row.item
        if not item.locked and not row.split and not BS.IsSpellTotem(item.id)
            and (not need or BS.LootDropHelps(item,need)) then
            if not row.ignored and not BS.IsProtected(row) and not BS.IsKept(row) then
                list[#list+1]=row
            elseif row.verdict=="Keep" and item.loaded then
                local option=shallowCopy(row)
                option.lastResort=true
                option.unknown=row.unknown or (row.appraisal and row.appraisal.unknown) or false
                if not fallback or cheaper(option,fallback) then fallback=option end
            end
        end
    end
    if #list==0 and fallback then return {fallback} end
    table.sort(list,cheaper)
    return list
end

-- Read the same choice the player sees, including any slot constraint for open loot.
function BS.DropContext()
    local f=BS.loot
    if BS.lootOpen and f and f.need and f:IsShown() then return f.firstCandidate,f.need end
    return BS.ranked and BS.ranked[1]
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
