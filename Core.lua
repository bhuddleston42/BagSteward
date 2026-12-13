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
        special = SpecialtyBag(bag, family), bagFamily = family, noValue = raw.hasNoValue, quest = quest,
        questID = type(questInfo)=="table" and questInfo.questID or nil,
        revision = BS.bagRevision,
    }
    item.questUse=BS.GetQuestUse(item)
    if item.questUse then
        item.quest=permanentQuest or item.questUse.blocked
    end
    item.tool = BS.IsProfessionTool(item.id, item.classID, item.subClassID)
    item.gear = BS.IsDisenchantGear(item)
    if not item.loaded and C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(item.id)
    end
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
    if onlySlot and onlySlot > count then return pending, waiting end
    for slot = onlySlot or 1, onlySlot or count do
        if GetLootSlotType(slot) == lootType then
            local icon, name, quantity, _, _, locked = GetLootSlotInfo(slot)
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
                    waiting = true
                end
            end
        end
    end
    if #pending == 0 then return pending, waiting end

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
    return blocked, waiting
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

function BS.ApplyDisenchantDecision(row,item,ctx,cfg)
    if not ctx.canDE or row.unknown or row.letter=="K" or row.letter=="B" or
        BS.IsProtected(row) or not BS.CanDisenchant(item,row.facts) then return end
    local quote=BS.GetQuote(item)
    local gross=quote and quote.de
    if type(gross)~="number" or gross~=gross or gross<=0 or gross>=1e13 then return end
    local net=math.floor(gross*item.count*(cfg.deRealization or .85)*(1-(cfg.ahCut or .05))-
        (cfg.copperPerHour or 0)*(cfg.deSeconds or 5)*item.count/3600)
    local sale=row.letter=="A" and row.auctionNet or row.vendor
    if type(sale)~="number" then return end
    local threshold=math.max(cfg.minGain or 100,(row.vendor or 0)*(cfg.relativeGain or .25))
    row.de,row.grossDE,row.deGain,row.deThreshold=net,gross*item.count,net-sale,threshold
    row.quote=row.quote or {};row.quote.de,row.quote.deSource=gross,quote.deSource
    if net>sale and net-sale>=threshold then
        row.verdict,row.letter,row.loss,row.unknown="DE","D",net,false
        row.priceSource=quote.deSource or "Expected disenchant materials"
        row.reason="Expected disenchant materials after costs: "..BS.Money(net)..
            "; gain over selling: "..BS.Money(net-sale)..". The game checks item eligibility and Enchanting skill."
    end
end

function BS.Scan()
    if not BS.initialized then return end
    BS.RebuildQuestNeeds()
    local rows, bySlot, free, total = {}, {}, 0, 0
    for _, bag in ipairs(Bags()) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        local f, family = C_Container.GetContainerNumFreeSlots(bag)
        if not SpecialtyBag(bag, family or 0) then free, total = free + (f or 0), total + n end
    end
    local canDE = BS.KnowsDisenchant()
    local ctx = {pressure = total > 0 and 1-free/total or 0, level = UnitLevel("player"),
        money = GetMoney(), ignored = BS.char.ignored, banked = BS.char.banked, releasedQuestKeeps = BS.char.releasedQuestKeeps,
        releasedKeeps = BS.char.releasedKeeps, canDE = canDE}
    local items = BS.ReadCarriedItems()
    BS.BuildSupplyContext(items,ctx)
    for _, item in ipairs(items) do
        local row = BS.EvaluateUsingProvider(item, ctx, BS.db, item.supplyFacts)
        rows[#rows+1], bySlot[item.bag .. ":" .. item.slot] = row, row
    end
    BS.rows, BS.bySlot, BS.context, BS.free, BS.total = rows, bySlot, ctx, free, total
    if BS.BankPlanner then BS.BankPlanner.Refresh(); BS.BankPlanner.UpdateWindow() end
    BS.ranked = BS.Rank(rows, free == 0)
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
    if button=="RightButton" and IsControlKeyDown() then
        if row and row.altMailExcluded then BS.SetAltBagExcluded(row,false)
        elseif row then BS.SetIgnored(row,not BS.IsKept(row)) end
        return true
    elseif button=="LeftButton" and IsControlKeyDown() then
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

function BS.ValidateTarget(target, selling, providerOverride, reviewOnly)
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
    local plannedRow
    if BS.BankPlanner and (BS.BankPlanner.Active() or BS.BankPlanner.sender) then
        BS.Scan()
        local pick=BS.BankPlanner.Lookup(item.bag,item.slot,item.id,item.link,item.count)
        if pick then plannedRow=BS.bySlot[item.bag..":"..item.slot] end
        if pick and (pick.keep>0 or pick.letter=="?" or (selling and pick.letter=="A")) then
            return nil, "Check Bank Plan for this stack. "..BS.BankPlanner.Explain(pick)
        end
    end
    local context = {}
    for key,value in pairs(BS.context or {ignored=BS.char.ignored}) do
        if key~="supplies" and key~="bankSurplus" then context[key]=value end
    end
    context.level = UnitLevel("player")
    BS.BuildSupplyContext(BS.ReadCarriedItems(),context)
    local current = plannedRow or BS.EvaluateUsingProvider(item, context, BS.db)
    if target.obsoleteQuest and not current.obsoleteQuest then
        return nil,"That item's obsolete-quest advice changed. Refresh and review it again."
    end
    if BS.IsKept(current) then
        local reviewed=type(providerOverride)=="table" and providerOverride.allowKeep==true
        if not (reviewed or (providerOverride==true and reviewOnly)) then
            return nil,current.reason
        end
    end
    if selling and (not item.vendor or item.vendor == 0 or item.noValue) then
        return nil, "This stack has no vendor return."
    end
    return item,nil,current
end

local function LootDropStillHelps(item, requestedLoot)
    if not BS.LootVisitMatches(requestedLoot) then return false end
    local blocked = BS.ReadBlockedLoot(requestedLoot.slot)
    local loot = blocked[1]
    return loot and loot.link == requestedLoot.link and loot.quantity == requestedLoot.quantity and
        loot.stackSize == requestedLoot.stackSize and BS.LootDropHelps(item, loot)
end

function BS.ExecuteAction(target, selling, requestedLoot, providerOverride, lootAfterDrop)
    local item, why = BS.ValidateTarget(target, selling, providerOverride)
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

-- Only the deliberate Make room shortcut bypasses its confirmation. It never
-- grants a Keep override, and one click can discard at most this exact stack.
function BS.QuickDropShown(target, requestedLoot)
    if not target then BS.Print("No eligible stack selected."); return false end
    if BS.pendingDisposal then BS.Print("Wait for the current stack action to finish."); return false end
    local ok = BS.ExecuteAction(BS.Copy(target), false, requestedLoot, nil, requestedLoot)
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

function BS.RequestAction(row, selling, requestedLoot, overrideProviderKeep, lootAfterDrop)
    if not row then BS.Print("No eligible stack selected."); return end
    local target = BS.Copy(row.item)
    local item, why, current = BS.ValidateTarget(target, selling, overrideProviderKeep==true, true)
    if not item then BS.Print(why); return end
    if requestedLoot and not LootDropStillHelps(item, requestedLoot) then
        BS.Print("That stack no longer makes room for the selected loot.")
        BS.UpdateLoot()
        return
    end
    local override = {allowKeep=overrideProviderKeep==true}
    if BS.IsKept(current) or BS.db[selling and "confirmSell" or "confirmDrop"] then
        local key = selling and "BAGSTEWARD_SELL" or "BAGSTEWARD_DROP"
        local detail = (item.link or item.name) .. " x" .. item.count ..
            "\nVendor: " .. BS.Money(current.vendor) .. "   Stack value: " .. BS.Money(current.loss)
        if BS.IsKept(current) then detail=detail.."\n\nOverride Keep for THIS STACK?\n"..current.reason end
        if item.quest then detail = detail .. "\nQUEST ITEM: check its use." end
        if item.bound then detail = detail .. "\nSoulbound item." end
        if row.unknown then detail = detail .. "\nValue is uncertain." end
        StaticPopup_Show(key, detail, nil, {target = target, selling = selling, loot = requestedLoot, providerOverride=override,
            lootAfterDrop=lootAfterDrop and BS.Copy(lootAfterDrop)})
    else
        BS.ExecuteAction(target, selling, requestedLoot, override, lootAfterDrop)
    end
end

for _, action in ipairs({"DROP", "SELL"}) do
    StaticPopupDialogs["BAGSTEWARD_" .. action] = {
        text = (action == "SELL" and "Sell this whole stack?\n%s" or "Permanently destroy this whole stack?\n%s"),
        button1 = action == "SELL" and "Sell stack" or "Destroy stack", button2 = CANCEL,
        OnAccept = function(_, data) if data then BS.ExecuteAction(data.target, data.selling, data.loot, data.providerOverride, data.lootAfterDrop) end end,
        timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
    }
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
    if event == "PLAYER_LOGIN" then
        BS.CreateUI(); BS.RegisterIntegrations(); BS.WatchQuestGuide(); BS.ConnectEvaluator(); BS.Scan()
        if BS.SetupGuidance then BS.SetupGuidance() end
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
        BS.lootSession = (BS.lootSession or 0) + 1
        BS.lootOpen, BS.inventoryFull = true, false; BS.QueueScan()
    elseif event == "LOOT_CLOSED" then
        BS.lootSession = (BS.lootSession or 0) + 1
        BS.lootOpen, BS.inventoryFull = false, false; BS.UpdateLoot()
    elseif event == "LOOT_SLOT_CLEARED" then
        if BS.lootOpen then BS.QueueScan() end
    elseif event == "UI_ERROR_MESSAGE" then
        if arg2 == ERR_INV_FULL then BS.inventoryFull = true; BS.QueueScan() end
    elseif event:match("^UNIT_SPELLCAST_") then
        local entry=BS.pendingDisposal
        if arg1=="player" and arg3==13262 and entry and entry.action=="Disenchanted" then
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
for _, event in ipairs({"ADDON_LOADED", "PLAYER_LOGIN", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_REGEN_ENABLED",
    "PLAYER_MONEY", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "QUEST_LOG_UPDATE",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
    "MERCHANT_SHOW", "MERCHANT_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "UI_ERROR_MESSAGE"}) do
    events:RegisterEvent(event)
end
for _,event in ipairs({"TRADE_SKILL_LIST_UPDATE","NEW_RECIPE_LEARNED","SKILL_LINES_CHANGED","CALENDAR_UPDATE_EVENT_LIST",
    "UNIT_PET","PET_UI_UPDATE","UNIT_LEVEL","PLAYER_ENTERING_WORLD"}) do
    pcall(events.RegisterEvent,events,event)
end

SLASH_BAGSTEWARD1, SLASH_BAGSTEWARD2 = "/bagsteward", "/bstew"
SlashCmdList.BAGSTEWARD = function(input)
    local cmd, arg = input:match("^(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "options" then BS.OpenOptions()
    elseif cmd == "bank" or cmd == "bankplan" then BS.OpenBankPlan()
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
        BS.Print(string.format("%d stacks; %d/%d general slots free. Auctionator %s; TSM %s.",
            #BS.rows, BS.free or 0, BS.total or 0, Auctionator and "available" or "absent",
            TSM_API and "available" or "absent") .. " " .. (BS.questStatus or "Quest sources not scanned."))
    elseif cmd == "" then BS.ToggleReview()
    else BS.Print("/bstew, triage, bank, mail, quests, options, refresh, status, restore <itemID>, resetposition. Keep filter lists ignores.") end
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
