local _, BS = ...
BS.rows, BS.ranked, BS.bySlot = {}, {}, {}
BS.bagRevision = 0

-- Item data is broadcast for the whole client. Only a cache miss we
-- actually observed can complete a pending appraisal.
local waitingForItem = {}
function BS.WaitForItem(id)
    if not id or waitingForItem[id] then return end
    waitingForItem[id] = true
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(id)
    end
end

function BS.Print(text)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff88ccffBag Steward:|r " .. text) end
end

local limits = {
    duration = {1,3}, attempts = {1,5}, ahCut = {0,0.30}, defaultSaleRate = {0.01,1},
    minGain = {0,1000000}, relativeGain = {0,10}, copperPerHour = {0,100000000},
    secondsPerListing = {0,600}, deSeconds = {0,60}, deRealization = {0,1},
    depositFloor = {0,100000}, maxAge = {0,21},
}
function BS.Initialize()
    BagStewardDB = type(BagStewardDB) == "table" and BagStewardDB or {}
    BagStewardCharDB = type(BagStewardCharDB) == "table" and BagStewardCharDB or {}
    BS.db, BS.char = BagStewardDB, BagStewardCharDB
    -- Preserve the established controls for existing shared-guidance users.
    if BS.db.sharedGuidanceMigration then
        if BS.db.makeRoomHotkey == nil then BS.db.makeRoomHotkey = true end
        if BS.db.pauseRXPDiscard == nil then BS.db.pauseRXPDiscard = true end
    end
    for k, v in pairs(BS.defaults) do
        if type(BS.db[k]) ~= type(v) then BS.db[k] = v end
        if limits[k] then
            BS.db[k] = math.max(limits[k][1], math.min(limits[k][2], BS.db[k]))
        end
    end
    BS.db.duration, BS.db.attempts = math.floor(BS.db.duration), math.floor(BS.db.attempts)
    BS.char.ignored = type(BS.char.ignored) == "table" and BS.char.ignored or {}
    BS.char.banked = type(BS.char.banked) == "table" and BS.char.banked or {}
    BS.char.releasedQuestKeeps = type(BS.char.releasedQuestKeeps) == "table" and BS.char.releasedQuestKeeps or {}
    BS.char.releasedKeeps = type(BS.char.releasedKeeps) == "table" and BS.char.releasedKeeps or {}
    for id,released in pairs(BS.char.releasedQuestKeeps) do
        if released then BS.char.releasedKeeps[id]=true end
    end
    BS.char.minimap = type(BS.char.minimap) == "table" and BS.char.minimap or {minimapPos = 225}
    BS.char.expandedReview = BS.char.expandedReview == true
    BS.char.history = type(BS.char.history) == "table" and BS.char.history or {}
    BS.initialized = true
end

local function Bags()
    local t = {}
    local last = NUM_BAG_SLOTS or 4
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag then
        last = math.max(last, Enum.BagIndex.ReagentBag)
    end
    for b = 0, last do t[#t+1] = b end
    return t
end

local function SpecialtyBag(bag, family)
    local indexes = Enum and Enum.BagIndex
    return family ~= 0 or (indexes and bag == indexes.ReagentBag) or false
end

function BS.ReadItem(bag, slot)
    local raw = C_Container.GetContainerItemInfo(bag, slot)
    if not raw or not raw.itemID then return nil end
    local link = raw.hyperlink or C_Container.GetContainerItemLink(bag, slot)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local info = getInfo and {getInfo(link or raw.itemID)} or {}
    local location = ItemLocation and ItemLocation:CreateFromBagAndSlot(bag, slot)
    local bound = raw.isBound
    if location and C_Item and C_Item.IsBound then bound = C_Item.IsBound(location) end
    local family = select(2, C_Container.GetContainerNumFreeSlots(bag)) or 0
    local guid = location and C_Item and C_Item.GetItemGUID and C_Item.GetItemGUID(location)
    local questInfo = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
    local permanentQuest = info[12] == 12 or info[14] == 4 or
        (type(questInfo)=="table" and type(questInfo.questID)=="number" and questInfo.questID>0)
    local quest = permanentQuest or type(questInfo)=="table" and questInfo.isQuestItem or false
    local item = {
        bag = bag, slot = slot, id = raw.itemID, link = link, count = raw.stackCount or 1,
        icon = raw.iconFileID, name = info[1] or ("Item " .. raw.itemID),
        loaded = info[1] ~= nil, vendor = info[11], maxStack = info[8], quality = info[3] or raw.quality,
        level = info[4], requiredLevel = info[5], classID = info[12], subClassID = info[13],
        equipLoc = info[9], bound = bound, locked = raw.isLocked, guid = guid,
        special = SpecialtyBag(bag, family), bagFamily = family, noValue = raw.hasNoValue, quest = quest, permanentQuest = permanentQuest,
        questID = type(questInfo)=="table" and questInfo.questID or nil,
        revision = BS.bagRevision,
    }
    item.questUse=BS.GetQuestUse(item)
    if item.questUse then
        item.quest=permanentQuest or item.questUse.blocked
    end
    item.tool = BS.IsProfessionTool(item.id, item.classID, item.subClassID)
    item.gear = BS.IsDisenchantGear(item)
    if not item.loaded then BS.WaitForItem(item.id) end
    return item
end

function BS.LootSourceKey(slot)
    if not GetLootSourceInfo then return end
    local values = {pcall(GetLootSourceInfo, slot)}
    if not values[1] or #values < 2 then return end
    table.remove(values, 1)
    for n,value in ipairs(values) do values[n] = tostring(value) end
    return table.concat(values, ":")
end

function BS.LootVisitMatches(loot)
    return BS.lootOpen and loot.session == BS.lootSession and
        (not loot.sourceKey or loot.sourceKey == BS.LootSourceKey(loot.slot))
end

function BS.ReadBlockedLoot(onlySlot)
    local pending, waiting = {}, false
    if not BS.lootOpen then return pending, waiting end
    local lootType = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or LOOT_SLOT_ITEM or 1
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local getFamily = C_Item and C_Item.GetItemFamily or GetItemFamily
    local count = GetNumLootItems() or 0
    local unsettled, hasItem = count == 0, false
    if onlySlot and onlySlot > count then return pending, waiting end
    for slot = onlySlot or 1, onlySlot or count do
        local kind = GetLootSlotType(slot)
        if not kind or kind == 0 then unsettled = true end
        if kind == lootType then
            hasItem = true
            local icon, name, quantity, _, _, locked = GetLootSlotInfo(slot)
            if locked then unsettled = true end
            local link = GetLootSlotLink(slot)
            local id = link and tonumber(link:match("item:(%d+)"))
            if not locked then
                local info = id and {getInfo(link)}
                if info and info[1] and type(info[8]) == "number" and info[8] >= 1 and quantity and quantity > 0 then
                    pending[#pending + 1] = {
                        slot = slot, id = id, link = link, name = name or info[1], quantity = quantity,
                        icon = icon or info[10],
                        stackSize = info[8], class = info[12], reagent = info[17],
                        family = getFamily(id) or 0, capacity = 0,
                        session = BS.lootSession, sourceKey = BS.LootSourceKey(slot),
                    }
                else
                    if id then BS.WaitForItem(id) end
                    waiting = true
                end
            end
        end
    end
    if #pending == 0 then return pending, waiting, unsettled, hasItem end

    local bags = Bags()
    local keyring = Enum and Enum.BagIndex and Enum.BagIndex.Keyring
    if keyring and keyring < 0 then bags[#bags + 1] = keyring end
    for _, bag in ipairs(bags) do
        local size = C_Container.GetContainerNumSlots(bag) or 0
        if size > 0 then
            local empty, family = C_Container.GetContainerNumFreeSlots(bag)
            for _, loot in ipairs(pending) do
                if BS.BagAcceptsLoot(bag, family or 0, loot) then
                    loot.capacity = loot.capacity + (empty or 0) * loot.stackSize
                end
            end
            for slot = 1, size do
                local item = C_Container.GetContainerItemInfo(bag, slot)
                if item and not item.isLocked then
                    for _, loot in ipairs(pending) do
                        if item.itemID == loot.id then
                            loot.capacity = loot.capacity + math.max(0, loot.stackSize - (item.stackCount or 1))
                        end
                    end
                end
            end
        end
    end

    local blocked = {}
    for _, loot in ipairs(pending) do
        if loot.capacity < loot.quantity then blocked[#blocked + 1] = loot end
    end
    return blocked, waiting, unsettled, hasItem
end

function BS.ReadCarriedItems()
    local items = {}
    for _, bag in ipairs(Bags()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item = BS.ReadItem(bag, slot)
            if item then items[#items+1]=item end
        end
    end
    return items
end

function BS.KnowsDisenchant()
    for _,fn in pairs({C_SpellBook and C_SpellBook.IsSpellKnown, IsPlayerSpell, IsSpellKnown}) do
        if type(fn)=="function" then
            local ok,value=pcall(fn,13262)
            if ok and (not issecretvalue or not issecretvalue(value)) and value==true then return true end
        end
    end
    return false
end

function BS.CanDisenchant(item,facts)
    if not BS.KnowsDisenchant() then return false,"Disenchant is not known on this character." end
    if not item or not item.loaded then return false,"Item data is not ready." end
    if item.count~=1 or not BS.IsDisenchantGear(item) then return false,"Choose one uncommon, rare or epic weapon or piece of gear." end
    facts=facts or BS.ItemTreeFacts(item)
    if facts and facts.noDisenchant then return false,"This item cannot be disenchanted." end
    local api=ItemTreeAPI
    if api and api.version==1 and type(api.NoDisenchant)=="function" then
        local ok,no=pcall(api.NoDisenchant,item.id)
        if ok and no==true then return false,"This item cannot be disenchanted." end
    end
    return true
end

-- Forever UI map IDs. Only your faction's capitals are auction towns throughout.
local capitals = {
    [1453]="Alliance", [1455]="Alliance", [1457]="Alliance",
    [1454]="Horde", [1456]="Horde", [1458]="Horde",
}
-- Match the localized town within its zone. Also cover nearby auctioneers
-- when a building has its own subzone or no town name is available.
local markets = {
    [1413]={area=380, x=.4995, y=.2945, radius=.012}, -- The Crossroads
    [1434]={area=35, x=.2778, y=.7705, radius=.018}, -- Booty Bay
    [1446]={area=976, x=.5196, y=.2965, radius=.014}, -- Gadgetzan
    [1452]={area=2255, x=.6145, y=.3720, radius=.014}, -- Everlook
    [2521]={x=.5791, y=.7712, radius=.04}, -- Zephras Isle, market only
}

local function nearMarket(map, market)
    local name = market.area and C_Map.GetAreaInfo and C_Map.GetAreaInfo(market.area)
    if name and name ~= "" and GetSubZoneText and GetSubZoneText() == name then return true end
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map,"player")
    if not pos then return false end
    local x,y = pos:GetXY()
    return x and y and (x-market.x)^2 + (y-market.y)^2 <= market.radius^2
end

local function auctionAccess()
    if BS.atAH then return "open" end
    if UnitOnTaxi and UnitOnTaxi("player") then return "field" end
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if capitals[map] and UnitFactionGroup and UnitFactionGroup("player") == capitals[map] then
        return "town"
    end
    local market = markets[map]
    if market then return nearMarket(map,market) and "town" or "field", true end
    return "field"
end

-- Crossing a market radius need not fire a zone event. Only watch mixed
-- maps, and only rescan bags if the recommendation tier actually changes.
local marketTicker
local function scanAuctionAccess()
    local access, watch = auctionAccess()
    if watch and not marketTicker and C_Timer and C_Timer.NewTicker then
        marketTicker = C_Timer.NewTicker(2, function()
            local current, mixed = auctionAccess()
            if not mixed or (BS.context and BS.context.auctionAccess ~= current) then BS.QueueScan() end
        end)
    elseif not watch and marketTicker then
        marketTicker:Cancel()
        marketTicker = nil
    end
    return access
end

-- Scans compute advice for display. Item actions only need the physical stack.
local function refreshDecisions()
    BS.RebuildQuestNeeds()
    local rows, bySlot, free, total = {}, {}, 0, 0
    for _, bag in ipairs(Bags()) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        local f, family = C_Container.GetContainerNumFreeSlots(bag)
        if not SpecialtyBag(bag, family or 0) then free, total = free + (f or 0), total + n end
    end
    local canDE = BS.KnowsDisenchant()
    local ctx = {pressure = total > 0 and 1-free/total or 0, level = UnitLevel("player"),
        auctionAccess = scanAuctionAccess(),
        money = GetMoney(), ignored = BS.char.ignored, banked = BS.char.banked, releasedQuestKeeps = BS.char.releasedQuestKeeps,
        releasedKeeps = BS.char.releasedKeeps, canDE = canDE}
    local items = BS.ReadCarriedItems()
    BS.BuildSupplyContext(items,ctx)
    for _, item in ipairs(items) do
        local row = BS.EvaluateUsingProvider(item, ctx, BS.db, item.supplyFacts)
        rows[#rows+1], bySlot[item.bag .. ":" .. item.slot] = row, row
    end
    -- A newly freed general slot supersedes an earlier rejected pickup.
    if BS.inventoryFull and BS.free and free > BS.free then BS.inventoryFull = false end
    BS.rows, BS.bySlot, BS.context, BS.free, BS.total = rows, bySlot, ctx, free, total
    if BS.BankPlanner then BS.BankPlanner.Refresh() end
    BS.ranked = BS.Rank(BS.rows, free == 0)
end

function BS.Scan()
    if not BS.initialized then return end
    refreshDecisions()
    if BS.BankPlanner then BS.BankPlanner.UpdateWindow() end
    BS.NotifyDecisionsChanged()
    if BS.UpdateBroker then BS.UpdateBroker() end
    if BS.UpdateReview then BS.UpdateReview() end
    if BS.UpdateLoot then BS.UpdateLoot() end
    if Baganator and Baganator.API and Baganator.API.RequestItemButtonsRefresh then
        Baganator.API.RequestItemButtonsRefresh()
    end
end

function BS.QueueScan(clear)
    if clear then BS.ClearPrices() end
    if BS.scanQueued then return end
    BS.scanQueued = true
    C_Timer.After(0.2, function() BS.scanQueued = false; BS.Scan() end)
end

-- Returning to automatic advice is different from forcing Stop keeping.
function BS.UseAutomaticAdvice(row)
    local item=row and row.item
    local id=item and item.id
    if not id or BS.char.banked[id] then return end
    if not (BS.char.ignored[id] or BS.char.releasedKeeps[id] or BS.char.releasedQuestKeeps[id]) then return end
    BS.char.ignored[id],BS.char.releasedKeeps[id],BS.char.releasedQuestKeeps[id]=nil,nil,nil
    if BS.selected and BS.selected.id==id then BS.selected=nil end
    BS.absentSelected=nil
    BS.notice="Automatic advice restored for "..(item.link or item.name or tostring(id)).."."
    BS.Scan()
end

function BS.SetIgnored(row, value)
    if not row then return end
    local item = row.item
    BS.char.banked[item.id]=nil
    if value then
        BS.char.releasedQuestKeeps[item.id] = nil
        BS.char.releasedKeeps[item.id] = nil
    else
        BS.char.releasedKeeps[item.id]=true
        for _, stack in ipairs(BS.rows) do
            if stack.item.id == item.id and stack.questKeep then
                BS.char.releasedQuestKeeps[item.id] = true
                break
            end
        end
    end
    BS.char.ignored[item.id] = value and item.name or nil
    BS.notice = (value and "Keeping " or "Released ") .. (row.item.link or row.item.name) ..
        (value and " on this character. Manage it in Kept items." or " from Kept items on this character.")
    if BS.selected and BS.selected.id == row.item.id then BS.selected = nil end
    BS.absentSelected = nil
    BS.Scan()
end

function BS.SetBanked(row)
    if not row then return end
    local id=row.item.id
    BS.char.banked[id]=row.item.name
    BS.char.ignored[id],BS.char.releasedKeeps[id],BS.char.releasedQuestKeeps[id]=nil,nil,nil
    BS.notice="Keeping "..(row.item.link or row.item.name).." in the bank / bank alt."
    BS.Scan()
end

-- Same modifiers on review rows, LibDataBroker and its minimap wrapper.
function BS.QuickItemClick(row,button)
    if row and row.absent and button=="LeftButton" and (IsControlKeyDown() or IsShiftKeyDown()) then
        BS.Print("That item is not in your bags.");return true
    end
    -- A right click only opens a menu or settings, even with modifiers.
    if button=="LeftButton" and IsControlKeyDown() then
        if IsShiftKeyDown() and row then
            BS.ExecuteAction(row.item,true)
        else
            BS.RequestAction(row,true)
        end
        return true
    elseif button=="LeftButton" and IsShiftKeyDown() then
        BS.RequestAction(row,false);return true
    end
    return false
end

function BS.ValidateTarget(target, selling)
    if not target then return nil, "No item selected." end
    if InCombatLockdown() then return nil, "Try again out of combat." end
    if CursorHasItem() or (GetCursorInfo and GetCursorInfo() ~= nil) then return nil, "Clear your cursor first." end
    if selling and not BS.atVendor then return nil, "A vendor must be open." end
    -- A different recommendation never invalidates a click on the same stack.
    local item = BS.ReadItem(target.bag, target.slot)
    if not item or item.id ~= target.id or item.link ~= target.link or item.count ~= target.count or
        (target.guid and target.guid ~= item.guid) or
        (not target.guid and target.revision ~= BS.bagRevision) then
        return nil, "That stack changed. Refresh and choose it again."
    end
    if item.locked then return nil, "That stack is locked; wait and try again." end
    if selling and (not item.vendor or item.vendor == 0 or item.noValue) then
        return nil, "This stack has no vendor return."
    end
    return item
end

local function LootDropStillHelps(item, requestedLoot)
    if not BS.LootVisitMatches(requestedLoot) then return false end
    local blocked = BS.ReadBlockedLoot(requestedLoot.slot)
    local loot = blocked[1]
    return loot and loot.link == requestedLoot.link and loot.quantity == requestedLoot.quantity and
        loot.stackSize == requestedLoot.stackSize and BS.LootDropHelps(item, loot)
end

function BS.ExecuteAction(target, selling, requestedLoot, lootAfterDrop)
    local item, why = BS.ValidateTarget(target, selling)
    if not item then BS.Print(why); return false end
    if requestedLoot and not LootDropStillHelps(item, requestedLoot) then
        BS.Print("The loot or bag space changed. Review it again before dropping a stack.")
        BS.UpdateLoot()
        return false
    end
    if BS.BeginDisposal then BS.BeginDisposal(item, selling) end
    if lootAfterDrop and not selling and BS.pendingDisposal then
        BS.pendingDisposal.lootAfterDrop = BS.Copy(lootAfterDrop)
    end
    if selling then
        C_Container.UseContainerItem(item.bag, item.slot)
    else
        C_Container.PickupContainerItem(item.bag, item.slot)
        -- Verify what was actually picked up before DeleteCursorItem.
        local kind, id, link = GetCursorInfo()
        if kind ~= "item" or id ~= item.id or (link and link ~= item.link) then
            if BS.CancelDisposal then BS.CancelDisposal("Cursor mismatch; nothing deleted") end
            BS.Print("Cursor did not match the selected item; nothing was deleted. Clear your cursor.")
            return false
        end
        DeleteCursorItem()
    end
    BS.QueueScan()
    return true
end

-- One click can discard at most the exact displayed stack.
function BS.QuickDropShown(target, requestedLoot)
    if not target then BS.Print("No eligible stack selected."); return false end
    if BS.pendingDisposal then BS.Print("Wait for the current stack action to finish."); return false end
    local ok = BS.ExecuteAction(BS.Copy(target), false, requestedLoot, requestedLoot)
    if ok then BS.RefreshGuidance() end
    return ok
end

function BS.TryLootAfterDrop(entry)
    local loot = entry.lootAfterDrop
    entry.lootAfterDrop = nil -- one attempt, including when the client rejects it
    if not loot then return end
    local function changed()
        BS.Print("Stack deleted; the loot or available space changed. Pick up the remaining loot normally.")
    end
    if not BS.LootVisitMatches(loot) or InCombatLockdown() or
        (GetCursorInfo and GetCursorInfo() ~= nil) or not LootSlot or
        loot.slot > (GetNumLootItems() or 0) then changed(); return end
    local kind = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or LOOT_SLOT_ITEM or 1
    local _, _, quantity, _, _, locked = GetLootSlotInfo(loot.slot)
    if GetLootSlotType(loot.slot) ~= kind or locked or quantity ~= loot.quantity or
        GetLootSlotLink(loot.slot) ~= loot.link then changed(); return end
    local blocked, waiting = BS.ReadBlockedLoot(loot.slot)
    if #blocked > 0 or waiting then changed(); return end
    -- Native loot rules and any bind/quest confirmation still apply.
    local ok = pcall(LootSlot, loot.slot)
    if not ok then BS.Print("Stack deleted; pick up the remaining loot normally.") end
end

function BS.RequestAction(row, selling, requestedLoot, lootAfterDrop)
    if not row then BS.Print("No eligible stack selected."); return end
    local target = BS.Copy(row.item)
    if not BS.db[selling and "confirmSell" or "confirmDrop"] then
        return BS.ExecuteAction(target, selling, requestedLoot, lootAfterDrop)
    end
    local item, why = BS.ValidateTarget(target, selling)
    if not item then BS.Print(why); return end
    if requestedLoot and not LootDropStillHelps(item, requestedLoot) then
        BS.Print("That stack no longer makes room for the selected loot.")
        BS.UpdateLoot()
        return
    end
    local key = selling and "BAGSTEWARD_SELL" or "BAGSTEWARD_DROP"
    local value = row.appraisal or row
    local detail = (item.link or item.name) .. " x" .. item.count ..
        "\nVendor: " .. BS.Money(row.vendor) .. "   Stack value: " .. (value.unknown and "?" or BS.Money(value.loss))
    if item.quest then detail = detail .. "\nQuest item" end
    if item.bound then detail = detail .. "\nSoulbound item" end
    StaticPopup_Show(key, detail, nil, {target=target, selling=selling, loot=requestedLoot,
        lootAfterDrop=lootAfterDrop and BS.Copy(lootAfterDrop)})
end

for _, action in ipairs({"DROP", "SELL"}) do
    StaticPopupDialogs["BAGSTEWARD_" .. action] = {
        text = (action == "SELL" and "Sell this whole stack?\n%s" or "Permanently destroy this whole stack?\n%s"),
        button1 = action == "SELL" and "Sell stack" or "Destroy stack", button2 = CANCEL,
        OnAccept = function(_, data) if data then BS.ExecuteAction(data.target, data.selling, data.loot, data.lootAfterDrop) end end,
        timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
    }
end

-- Quick loot can fail before LOOT_OPENED, or leave a window with only
-- LOOT_READY. Keep the same visit (and any dismissal) across both events.
local function beginLoot()
    if BS.lootOpen then return end
    BS.lootSession = (BS.lootSession or 0) + 1
    BS.lootOpen, BS.inventoryFull, BS.guidanceDismissed = true, false, false
    if BS.loot then BS.loot.target=nil; BS.loot.candidateChosen=nil end
end

local function bagsFull(code, text)
    local message = text or code
    return message and (message == ERR_INV_FULL or message == ERR_BAG_FULL
        or message == ERR_LOOT_NO_SPACE or (code and code == LE_GAME_ERR_INV_FULL))
end

local events = CreateFrame("Frame")
BS.events = events
events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if event == "ADDON_LOADED" then
        if arg1 == "BagSteward" then BS.Initialize()
        elseif BS.initialized then
            if BS.RegisterBaganator then BS.RegisterBaganator() end
            BS.ConnectEvaluator()
            BS.QueueScan(true)
        end
        return
    end
    if not BS.initialized then return end
    if event=="ACTIONBAR_SLOT_CHANGED" or event=="UPDATE_MACROS" then
        BS.ActionBarChanged(event=="ACTIONBAR_SLOT_CHANGED" and arg1 or nil)
        return
    end
    if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
        if not waitingForItem[arg1] or arg2 == false then return end
        -- A premature or duplicate success must not start another request loop.
        local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
        if getInfo and not getInfo(arg1) then return end
        waitingForItem[arg1] = nil
        BS.QueueScan()
        return
    end
    if event == "PLAYER_LOGIN" then
        BS.CreateUI(); BS.RegisterIntegrations(); BS.WatchQuestGuide(); BS.ConnectEvaluator(); BS.Scan()
        if BS.SetupGuidance then BS.SetupGuidance() end
        BS.Print("Ready. /bstew opens review; /bstew options opens settings. Advice only until you click an action.")
    elseif event == "PLAYER_ENTERING_WORLD" then
        BS.ActionBarChanged()
        BS.atAH = false
        BS.QueueScan()
    elseif event == "MERCHANT_SHOW" then
        BS.atVendor = true; BS.Scan()
        if BS.db.autoVendor then BS.OpenReview("vendor", true) end
    elseif event == "MERCHANT_CLOSED" then
        BS.atVendor = false; BS.CloseContext("vendor"); BS.QueueScan()
    elseif event == "AUCTION_HOUSE_SHOW" then
        BS.atAH = true; BS.ClearPrices(); BS.Scan()
        if BS.db.autoAH then BS.OpenReview("ah", true) end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        BS.atAH = false; BS.CloseContext("ah"); BS.QueueScan()
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        beginLoot()
        BS.QueueScan()
    elseif event == "LOOT_CLOSED" then
        BS.lootSession = (BS.lootSession or 0) + 1
        BS.lootOpen, BS.inventoryFull, BS.lootRecheck = false, false, nil
        BS.guidanceManual, BS.guidanceDismissed = false, false
        BS.UpdateLoot()
    elseif event == "LOOT_SLOT_CLEARED" or event == "LOOT_SLOT_CHANGED" then
        if event == "LOOT_SLOT_CLEARED" then BS.inventoryFull = false end
        if BS.lootOpen then BS.QueueScan() end
    elseif event == "UI_ERROR_MESSAGE" then
        if bagsFull(arg1,arg2) and (BS.lootOpen or (GetNumLootItems() or 0)>0) then
            beginLoot()
            BS.inventoryFull = true
            BS.lootRecheck = nil -- a new rejection can outlast the first unlock checks
            BS.QueueScan()
        end
    elseif event:match("^UNIT_SPELLCAST_") then
        if arg1~="player" or arg3~=13262 then return end
        local entry=BS.pendingDisposal
        if entry and entry.action=="Disenchanted" then
            if event=="UNIT_SPELLCAST_START" then entry.castGUID=arg2
            elseif entry.castGUID==arg2 then
                if event=="UNIT_SPELLCAST_SUCCEEDED" then
                    entry.spellSucceeded=true;BS.CheckDisposal()
                else BS.CancelDisposal("Disenchant failed or was interrupted") end
            end
        end
        BS.QueueScan()
    elseif event == "BAG_UPDATE_DELAYED" then
        BS.bagRevision = BS.bagRevision + 1
        if BS.CheckDisposal then BS.CheckDisposal() end
        BS.QueueScan()
    else
        if event=="CALENDAR_UPDATE_EVENT_LIST" and BS.ResetFutureBankData then BS.ResetFutureBankData() end
        BS.QueueScan(event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    end
end)
for _, event in ipairs({"ADDON_LOADED", "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
    "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
    "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_REGEN_ENABLED",
    "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS",
    "PLAYER_MONEY", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "QUEST_LOG_UPDATE",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
    "MERCHANT_SHOW", "MERCHANT_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "UI_ERROR_MESSAGE"}) do
    events:RegisterEvent(event)
end
for _,event in ipairs({"LOOT_READY","LOOT_SLOT_CHANGED","TRADE_SKILL_LIST_UPDATE","NEW_RECIPE_LEARNED","SKILL_LINES_CHANGED","CALENDAR_UPDATE_EVENT_LIST",
    "UNIT_PET","PET_UI_UPDATE","UNIT_LEVEL","PLAYER_ENTERING_WORLD"}) do
    pcall(events.RegisterEvent,events,event)
end

SLASH_BAGSTEWARD1, SLASH_BAGSTEWARD2 = "/bagsteward", "/bstew"
SlashCmdList.BAGSTEWARD = function(input)
    local cmd, arg = input:match("^(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "options" then BS.OpenOptions()
    elseif cmd == "bank" or cmd == "bankplan" then BS.OpenBankPlan()
    elseif cmd == "audit" then BS.ShowPlanReport()
    elseif cmd == "why" then BS.ShowPlanReport(arg)
    elseif cmd == "triage" then BS.OpenReview("manual",false); BS.SetReviewFilter("Triage keeps")
    elseif cmd == "quests" or cmd == "leftovers" then BS.OpenReview("manual",false); BS.SetReviewFilter("Quest leftovers")
    elseif cmd == "mail" then BS.OpenReview("manual",false); BS.SetReviewFilter("Send to alt")
    elseif cmd == "refresh" then BS.ClearPrices(); BS.Scan(); BS.Print("Prices and bags refreshed.")
    elseif cmd == "restore" then
        local id = tonumber(arg)
        if id then BS.char.ignored[id] = nil; BS.char.banked[id]=nil; BS.char.releasedKeeps[id]=true; BS.Scan(); BS.Print("Stopped keeping item " .. id .. ".")
        else BS.Print("Use /bstew restore <itemID>.") end
    elseif cmd == "resetposition" then BS.char.position = nil; BS.ResetPosition()
    elseif cmd == "status" then
        BS.Print(BS.BankPlanner.StatusText())
        BS.Print(string.format("%d stacks; %d/%d general slots free. Auctionator %s; TSM %s.",
            #BS.rows, BS.free or 0, BS.total or 0, Auctionator and "available" or "absent",
            TSM_API and "available" or "absent") .. " " .. (BS.questStatus or "Quest sources not scanned."))
    elseif cmd == "" then BS.ToggleReview()
    else BS.Print("/bstew, triage, bank, mail, quests, options, refresh, status, audit, why <item or bag:slot>, restore <itemID>, resetposition. Keep filter lists ignores.") end
end

-- BEGIN STEWARD SHORT COMMANDS 20261203
do
    local specs = {{target="BAGSTEWARD",aliases={"/bs","/bst"},label="Bag Steward",fallback="/bstew"}}
    local function occupied(alias)
        local upper=alias:upper()
        for _,name in ipairs({"hash_SlashCmdList","hash_EmoteTokenList","hash_ChatTypeInfoList"}) do
            local cache=_G[name]
            if type(cache)=="table" and cache[upper]~=nil then return true end
        end
        -- Pending addon aliases and native secure/emote aliases may not yet
        -- have been imported into the client's dispatch caches.
        for name,value in pairs(_G) do
            if type(name)=="string" and (name:match("^SLASH_") or name:match("^EMOTE%d+_CMD%d+$"))
                and type(value)=="string" and not (issecretvalue and issecretvalue(value))
                and value:lower()==alias then return true end
        end
        return false
    end
    local done=false
    local function register()
        if done then return end
        done=true
        for _,spec in ipairs(specs) do
            local handler=SlashCmdList[spec.target]
            if type(handler)~="function" and type(hash_SlashCmdList)=="table" then
                handler=hash_SlashCmdList[spec.fallback:upper()]
            end
            -- An intentionally inactive companion must stay inactive.
            if type(handler)=="function" then
                local key="STEWARD_SHORT_"..spec.target
                local index,first=1,nil
                for _,alias in ipairs(spec.aliases) do
                    if not occupied(alias) then
                        _G["SLASH_"..key..index]=alias
                        first=first or alias;index=index+1
                    end
                end
                if first then
                    -- Globals precede the handler: native SlashCmdList may
                    -- import aliases immediately through its metatable.
                    SlashCmdList[key]=handler
                    if spec.chosen then spec.chosen(first) end
                elseif #spec.fallback>4 then
                    print(spec.label..": short commands are in use; use "..spec.fallback..".")
                end
            end
        end
    end
    local frame=CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:SetScript("OnEvent",function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        C_Timer.After(0,register)
    end)
    if IsLoggedIn and IsLoggedIn() then C_Timer.After(0,register) end
end
-- END STEWARD SHORT COMMANDS 20261203
