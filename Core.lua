local _, BS = ...
BS.rows, BS.ranked, BS.bySlot = {}, {}, {}
BS.bagRevision = 0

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
    for k, v in pairs(BS.defaults) do
        if type(BS.db[k]) ~= type(v) then BS.db[k] = v end
        if limits[k] then
            BS.db[k] = math.max(limits[k][1], math.min(limits[k][2], BS.db[k]))
        end
    end
    BS.db.duration, BS.db.attempts = math.floor(BS.db.duration), math.floor(BS.db.attempts)
    BS.char.ignored = type(BS.char.ignored) == "table" and BS.char.ignored or {}
    BS.char.minimap = type(BS.char.minimap) == "table" and BS.char.minimap or {minimapPos = 225}
    BS.char.expandedReview = BS.char.expandedReview == true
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
        loaded = info[1] ~= nil, vendor = info[11], quality = info[3] or raw.quality,
        level = info[4], requiredLevel = info[5], classID = info[12], subClassID = info[13],
        equipLoc = info[9], bound = bound, locked = raw.isLocked, guid = guid,
        special = family ~= 0, noValue = raw.hasNoValue, quest = quest,
        revision = BS.bagRevision,
    }
    item.questUse=BS.GetQuestUse(item)
    if item.questUse then
        item.quest=permanentQuest or item.questUse.blocked
    end
    item.tool = BS.IsProfessionTool(item.id, item.classID, item.subClassID)
    item.gear = (item.classID == 2 or item.classID == 4) and
        item.quality and item.quality >= 2 and item.quality <= 4 and
        item.equipLoc ~= "INVTYPE_BAG" and item.equipLoc ~= ""
    if not item.loaded and C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(item.id)
    end
    return item
end

function BS.Scan()
    if not BS.initialized then return end
    BS.RebuildQuestNeeds()
    local rows, bySlot, free, total = {}, {}, 0, 0
    for _, bag in ipairs(Bags()) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        local f, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then free, total = free + (f or 0), total + n end
    end
    local canDE = (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(13262)) or
        (IsPlayerSpell and IsPlayerSpell(13262)) or (IsSpellKnown and IsSpellKnown(13262)) or false
    local ctx = {pressure = total > 0 and 1-free/total or 0, level = UnitLevel("player"),
        money = GetMoney(), ignored = BS.char.ignored, canDE = canDE}
    for _, bag in ipairs(Bags()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item = BS.ReadItem(bag, slot)
            if item then
                local row = BS.Evaluate(item, BS.GetQuote(item), ctx, BS.db)
                rows[#rows+1], bySlot[bag .. ":" .. slot] = row, row
            end
        end
    end
    BS.rows, BS.bySlot, BS.context, BS.free, BS.total = rows, bySlot, ctx, free, total
    BS.ranked = BS.Rank(rows, free == 0)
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

function BS.SetIgnored(row, value)
    if not row then return end
    BS.char.ignored[row.item.id] = value and row.item.name or nil
    BS.notice = (value and "Keeping " or "Released ") .. (row.item.link or row.item.name) ..
        (value and " on this character. Manage it in Kept items." or " from your saved keeps.")
    if BS.selected and BS.selected.id == row.item.id then BS.selected = nil end
    BS.absentSelected = nil
    BS.Scan()
end

-- Same modifiers on review rows, LibDataBroker and its minimap wrapper.
function BS.QuickItemClick(row,button)
    if row and row.absent and button=="LeftButton" and (IsControlKeyDown() or IsShiftKeyDown()) then
        BS.Print("That item is not in your bags.");return true
    end
    if button=="RightButton" and IsControlKeyDown() then
        if row and BS.IsProtected(row) then BS.Print(row.reason or "This item is already protected.")
        else BS.SetIgnored(row,true) end
        return true
    elseif button=="LeftButton" and IsShiftKeyDown() then
        BS.RequestAction(row,false);return true
    elseif button=="LeftButton" and IsControlKeyDown() then
        BS.RequestAction(row,true);return true
    end
    return false
end

function BS.ValidateTarget(target, selling)
    if not target then return nil, "No item selected." end
    if InCombatLockdown() then return nil, "Try again out of combat." end
    if CursorHasItem() or (GetCursorInfo and GetCursorInfo() ~= nil) then return nil, "Clear your cursor first." end
    if selling and not BS.atVendor then return nil, "A vendor must be open." end
    -- Re-read both requirements and actual bag counts at the click/confirmation:
    -- two previously spare stacks cannot both consume the same quest reserve.
    BS.RebuildQuestNeeds()
    local item = BS.ReadItem(target.bag, target.slot)
    if not item or item.id ~= target.id or item.link ~= target.link or item.count ~= target.count or
        (target.guid and target.guid ~= item.guid) or
        (not target.guid and target.revision ~= BS.bagRevision) then
        return nil, "That stack changed. Refresh and choose it again."
    end
    if item.locked then return nil, "That stack is locked; wait and try again." end
    if BS.char.ignored[item.id] then
        return nil, "This item is marked Keep. Select it in Kept items and click Stop keeping first."
    end
    if item.quest and BS.db.ignoreQuest then return nil, "Quest items are protected. See Ignore quest items in settings." end
    if item.tool and BS.db.ignoreTools then return nil, "Profession tools are protected. See Ignore profession tools in settings." end
    if selling and (not item.vendor or item.vendor == 0 or item.noValue) then
        return nil, "This stack has no vendor return."
    end
    return item
end

function BS.ExecuteAction(target, selling)
    local item, why = BS.ValidateTarget(target, selling)
    if not item then BS.Print(why); return false end
    if selling then
        C_Container.UseContainerItem(item.bag, item.slot)
    else
        C_Container.PickupContainerItem(item.bag, item.slot)
        -- Verify what was actually picked up before DeleteCursorItem.
        local kind, id, link = GetCursorInfo()
        if kind ~= "item" or id ~= item.id or (link and link ~= item.link) then
            BS.Print("Cursor did not match the selected item; nothing was deleted. Clear your cursor.")
            return false
        end
        DeleteCursorItem()
    end
    BS.QueueScan()
    return true
end

function BS.RequestAction(row, selling)
    if not row then BS.Print("No eligible stack selected."); return end
    local target = BS.Copy(row.item)
    local item, why = BS.ValidateTarget(target, selling)
    if not item then BS.Print(why); return end
    if BS.db[selling and "confirmSell" or "confirmDrop"] then
        local key = selling and "BAGSTEWARD_SELL" or "BAGSTEWARD_DROP"
        local detail = (item.link or item.name) .. " x" .. item.count ..
            "\nVendor: " .. BS.Money(row.vendor) .. "   Modeled value: " .. BS.Money(row.loss)
        if item.quest then detail = detail .. "\nQUEST ITEM: check its use." end
        if item.bound then detail = detail .. "\nSoulbound item." end
        if row.unknown then detail = detail .. "\nValue is uncertain." end
        StaticPopup_Show(key, detail, nil, {target = target, selling = selling})
    else
        BS.ExecuteAction(target, selling)
    end
end

for _, action in ipairs({"DROP", "SELL"}) do
    StaticPopupDialogs["BAGSTEWARD_" .. action] = {
        text = (action == "SELL" and "Sell this whole stack?\n%s" or "Permanently destroy this whole stack?\n%s"),
        button1 = action == "SELL" and "Sell stack" or "Destroy stack", button2 = CANCEL,
        OnAccept = function(_, data) if data then BS.ExecuteAction(data.target, data.selling) end end,
        timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
    }
end

local events = CreateFrame("Frame")
BS.events = events
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == "BagSteward" then BS.Initialize()
        elseif BS.initialized then
            if BS.RegisterBaganator then BS.RegisterBaganator() end
            BS.QueueScan(true)
        end
        return
    end
    if not BS.initialized then return end
    if event == "PLAYER_LOGIN" then
        BS.CreateUI(); BS.RegisterIntegrations(); BS.WatchQuestGuide(); BS.Scan()
        BS.Print("Ready. /bstew opens review; /bstew options opens settings. Advice only until you click an action.")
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
    elseif event == "LOOT_OPENED" then
        BS.lootOpen, BS.inventoryFull = true, false; BS.QueueScan()
    elseif event == "LOOT_CLOSED" then
        BS.lootOpen, BS.inventoryFull = false, false; BS.UpdateLoot()
    elseif event == "UI_ERROR_MESSAGE" then
        if arg2 == ERR_INV_FULL then BS.inventoryFull = true; BS.QueueScan() end
    elseif event == "BAG_UPDATE_DELAYED" then
        BS.bagRevision = BS.bagRevision + 1; BS.QueueScan()
    else
        BS.QueueScan(event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    end
end)
for _, event in ipairs({"ADDON_LOADED", "PLAYER_LOGIN", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_REGEN_ENABLED",
    "PLAYER_MONEY", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "QUEST_LOG_UPDATE",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
    "MERCHANT_SHOW", "MERCHANT_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "LOOT_OPENED", "LOOT_CLOSED", "UI_ERROR_MESSAGE"}) do
    events:RegisterEvent(event)
end

SLASH_BAGSTEWARD1, SLASH_BAGSTEWARD2 = "/bagsteward", "/bstew"
SlashCmdList.BAGSTEWARD = function(input)
    local cmd, arg = input:match("^(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "options" then BS.OpenOptions()
    elseif cmd == "refresh" then BS.ClearPrices(); BS.Scan(); BS.Print("Prices and bags refreshed.")
    elseif cmd == "restore" then
        local id = tonumber(arg)
        if id then BS.char.ignored[id] = nil; BS.Scan(); BS.Print("Removed ignore for item " .. id .. ".")
        else BS.Print("Use /bstew restore <itemID>.") end
    elseif cmd == "resetposition" then BS.char.position = nil; BS.ResetPosition()
    elseif cmd == "status" then
        BS.Print(string.format("%d stacks; %d/%d general slots free. Auctionator %s; TSM %s.",
            #BS.rows, BS.free or 0, BS.total or 0, Auctionator and "available" or "absent",
            TSM_API and "available" or "absent") .. " " .. (BS.questStatus or "Quest sources not scanned."))
    elseif cmd == "" then BS.ToggleReview()
    else BS.Print("/bstew, options, refresh, status, restore <itemID>, resetposition. Keep filter lists ignores.") end
end
