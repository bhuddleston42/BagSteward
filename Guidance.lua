local _, BS = ...

local function Same(a, b)
    return a and b and a.id == b.id and a.link == b.link and a.count == b.count and
        a.bag == b.bag and a.slot == b.slot and (not a.guid or a.guid == b.guid)
end

local function BagCount(id, guid)
    local total, found = 0, false
    local last = NUM_BAG_SLOTS or 4
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag then last=math.max(last,Enum.BagIndex.ReagentBag) end
    for bag=0,last do
        for slot=1,(C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == id then
                total = total + (info.stackCount or 1)
                if guid and C_Item.GetItemGUID and ItemLocation then
                    local ok, value = pcall(C_Item.GetItemGUID, ItemLocation:CreateFromBagAndSlot(bag,slot))
                    if ok and value == guid then found = true end
                end
            end
        end
    end
    return total, found
end

function BS.BeginDisposal(item, selling)
    if BS.pendingDisposal then BS.CancelDisposal("No confirmed bag change before the next action") end
    local row = BS.EvaluateUsingProvider(item, BS.context, BS.db)
    local entry = {id=item.id, link=item.link, name=item.name, count=item.count,
        guid=item.guid, before=BagCount(item.id), revision=BS.bagRevision,
        action=selling and "Sold" or "Deleted", status="Requested", at=time(),
        value=not row.unknown and row.loss or nil, source=row.priceSource or row.providerLabel}
    table.insert(BS.char.history, 1, entry)
    while #BS.char.history > 10 do table.remove(BS.char.history) end
    BS.pendingDisposal = entry
    C_Timer.After(12, function()
        if BS.pendingDisposal == entry then BS.CancelDisposal("Not confirmed by a bag change") end
    end)
end

function BS.CancelDisposal(reason)
    local entry = BS.pendingDisposal
    if entry then entry.status, entry.note = "Not confirmed", reason end
    BS.pendingDisposal = nil
    BS.RefreshGuidance()
end

function BS.CheckDisposal()
    local entry = BS.pendingDisposal
    if not entry or BS.bagRevision <= entry.revision then return end
    if GetCursorInfo() ~= nil then return end
    local total, guidFound = BagCount(entry.id, entry.guid)
    if entry.before - total == entry.count and not guidFound then
        entry.status = entry.action
        BS.pendingDisposal = nil
        BS.Print(entry.action .. " " .. (entry.link or entry.name) .. " x" .. entry.count ..
            (entry.value and (" (stack value " .. BS.Money(entry.value) .. ").") or " (value unknown)."))
        BS.RefreshGuidance()
    end
end

function BS.LootAppraisal(loot)
    if not loot then return end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local data = {getInfo(loot.link)}
    local item = {id=loot.id, link=loot.link, name=loot.name, count=loot.quantity, incoming=true,
        loaded=data[1]~=nil, vendor=data[11], quality=data[3], classID=data[12],
        subClassID=data[13], requiredLevel=data[5], bound=data[14]==1,
        noValue=data[11]==0, equipLoc=data[9], tool=BS.IsProfessionTool(loot.id,data[12],data[13])}
    item.questUse = BS.GetQuestUse(item)
    item.quest = data[12]==12 or data[14]==4 or (item.questUse and item.questUse.blocked)
    return BS.EvaluateUsingProvider(item, BS.context, BS.db)
end

local function Value(row)
    if not row or row.unknown then return "Unknown value" end
    return BS.Money(row.loss) .. " / stack - " .. (row.priceSource or row.providerLabel or "Appraisal")
end

function BS.GuidanceAdvice(row, incoming)
    if not row then return "No unkept stack makes room. Review kept items, visit a vendor, or use a mailbox." end
    if not incoming then return "Review the shown whole stack and its reason before choosing Drop." end
    if BS.IsKept(incoming) then return "The incoming item has a current use. This unkept stack can make room." end
    if row.unknown or incoming.unknown then return "A value is unknown. There is not enough information to recommend exchanging these stacks." end
    if incoming.loss <= row.loss then return "Leave this loot: the carried stack is worth at least as much." end
    return "The incoming stack has the higher quoted value. You can make room by dropping the shown stack."
end

function BS.GuidanceCandidates(need)
    local rows = {}
    for _, row in ipairs(BS.ranked or {}) do
        if not need or BS.LootDropHelps(row.item, need) then rows[#rows+1] = row end
    end
    return rows
end

function BS.RefreshGuidance(nextCandidate)
    local f = BS.loot
    if not f or not BS.initialized then return end
    local needs, waiting = BS.ReadBlockedLoot()
    local automatic = BS.db.lootHelper and BS.lootOpen and not BS.guidanceDismissed and
        ((BS.free or 1)==0 or BS.inventoryFull) and (#needs>0 or waiting)
    if not BS.guidanceManual and not automatic then f:Hide(); return end
    local need = needs[1]
    local candidates = BS.GuidanceCandidates(need)
    local index = 1
    for n,row in ipairs(candidates) do if Same(f.target,row.item) then index=n; break end end
    if nextCandidate and #candidates>0 then index = index % #candidates + 1 end
    local row = candidates[index]
    f.row, f.need = row, need
    f.target = row and BS.Copy(row.item) or nil
    local incoming = need and BS.LootAppraisal(need)
    f:ClearAllPoints()
    if BS.lootOpen and LootFrame and LootFrame:IsShown() then
        f:SetPoint("TOPLEFT",LootFrame,"BOTTOMLEFT",0,-5)
    else
        f:SetPoint("CENTER",UIParent,"CENTER",220,30)
    end
    f.status:SetText(string.format("%d/%d general slots free  |  %s", BS.free or 0, BS.total or 0,
        (BS.providers[BS.ActiveEvaluator()] or {}).label or "Evaluator unavailable"))
    f.incoming:SetText(need and ("Incoming: " .. (need.link or need.name) .. " x" .. need.quantity ..
        "\n" .. Value(incoming)) or (waiting and "Waiting for incoming item data..." or "No blocked loot. Review your carried items."))
    f.candidate:SetText(row and ((row.letter or "?") .. "  " .. (row.item.link or row.item.name) ..
        " x" .. row.count .. "\n" .. Value(row) .. "\n" .. row.reason) or "No unkept candidate.")
    f.advice:SetText(BS.GuidanceAdvice(row,incoming))
    f.drop:SetEnabled(row~=nil and row.item.loaded and not BS.IsKept(row) and not InCombatLockdown())
    f.keep:SetEnabled(row~=nil)
    f.next:SetEnabled(#candidates>1)
    f.next:SetText(#candidates>0 and ("Next (" .. index .. "/" .. #candidates .. ")") or "Next")
    f.leave:SetEnabled(BS.lootOpen==true)
    local history = {}
    for n=1,math.min(3,#BS.char.history) do
        local entry = BS.char.history[n]
        history[#history+1] = entry.status .. ": " .. (entry.link or entry.name) .. " x" .. entry.count
    end
    f.history:SetText(#history>0 and table.concat(history,"\n") or "No drops recorded by Bag Steward yet.")
    f:Show()
end

function BS.OpenGuidance()
    if BS.details and BS.details:IsShown() then BS.details.returnSource=nil;BS.details:Hide() end
    if BS.review and BS.review:IsShown() then BS.review:Hide() end
    BS.guidanceManual, BS.guidanceDismissed = true, false
    BS.Scan()
end

function BS.CreateGuidance()
    local f = BS.GuidanceWindow("BagStewardLootHelper", "Make room", 430, 368)
    BS.loot = f
    local text,button = BS.GuidanceText,BS.GuidanceButton
    f.status = text(f,"GameFontHighlightSmall",15,-42,400)
    f.incoming = text(f,"GameFontNormal",15,-66,400); f.incoming:SetHeight(40)
    f.candidate = text(f,"GameFontHighlight",15,-116,400); f.candidate:SetHeight(77)
    f.candidate:SetJustifyV("TOP")
    f.advice = text(f,"GameFontHighlightSmall",15,-200,400); f.advice:SetHeight(42)
    f.advice:SetJustifyV("TOP")
    f.drop = button(f,"Drop shown stack",145,15,-246,function()
        -- Use the target that was actually displayed, not the new top of a rescan.
        if f.row and Same(f.target,f.row.item) then BS.RequestAction(f.row,false,f.need) end
    end)
    f.keep = button(f,"Keep item",112,166,-246,function() if f.row then BS.SetIgnored(f.row,true) end end)
    f.next = button(f,"Next",126,284,-246,function() BS.RefreshGuidance(true) end)
    f.leave = button(f,"Leave loot",130,15,-276,function()
        BS.guidanceManual, BS.guidanceDismissed = false, true
        if CloseLoot and BS.lootOpen then CloseLoot() end
        f:Hide()
    end)
    button(f,"Review all bags",130,151,-276,function() BS.OpenReview("manual",false) end)
    button(f,"Details",124,287,-276,function() if f.row then BS.ShowDetails(f.row,f) end end)
    f.history = text(f,"GameFontDisableSmall",15,-310,400); f.history:SetHeight(46)
    f.history:SetJustifyV("TOP")
    f:SetScript("OnHide",function() BS.guidanceManual=false; BS.guidanceDismissed=true end)
    f.candidateOwner = CreateFrame("Frame",nil,f)
    f.candidateOwner:SetPoint("TOPLEFT",15,-112); f.candidateOwner:SetSize(400,80)
    f.candidateOwner:EnableMouse(true)
    f.candidateOwner:SetScript("OnEnter",function(self) if f.row then BS.Tooltip(f.row,self) end end)
    f.candidateOwner:SetScript("OnLeave",function() GameTooltip:Hide() end)
end

function BS.TakeReviewBinding()
    if InCombatLockdown() then return end
    if not BS.reviewBindingOwner then
        BS.reviewBindingOwner = CreateFrame("Button","BagStewardMakeRoomButton",UIParent)
        BS.reviewBindingOwner:SetScript("OnClick",function() BS.ToggleReview() end)
    end
    if BS.db.makeRoomHotkey and SetOverrideBindingClick then
        SetOverrideBindingClick(BS.reviewBindingOwner,true,"CTRL-D","BagStewardMakeRoomButton","LeftButton")
    end
    if not BS.db.makeRoomHotkey and ClearOverrideBindings then ClearOverrideBindings(BS.reviewBindingOwner) end
    local rxp = BS.GetRXP()
    if rxp and rxp.settings and rxp.settings.profile then
        BS.db.previousRXPDiscard = BS.db.previousRXPDiscard or {}
        local key = rxp.settings.GetSettingsDB and rxp.settings:GetSettingsDB() or "active"
        if BS.db.pauseRXPDiscard and not BS.db.previousRXPDiscard[key] then
            BS.db.previousRXPDiscard[key] = {value=rxp.settings.profile.autoDiscardItems==true}
        end
        if BS.db.pauseRXPDiscard then
            rxp.settings.profile.autoDiscardItems = false
            BS.db.previousRXPDiscard[key].applied = true
        elseif BS.db.previousRXPDiscard[key] and BS.db.previousRXPDiscard[key].applied then
            rxp.settings.profile.autoDiscardItems = BS.db.previousRXPDiscard[key].value
            BS.db.previousRXPDiscard[key] = nil
        end
        if not BS.rxpProfileHooked and rxp.settings.RefreshProfile and hooksecurefunc then
            BS.rxpProfileHooked = true
            hooksecurefunc(rxp.settings,"RefreshProfile",BS.TakeReviewBinding)
        end
    end
end

function BS.SetupGuidance()
    BS.TakeReviewBinding()
    local events = CreateFrame("Frame")
    for _,name in ipairs({"LOOT_OPENED","LOOT_CLOSED","PLAYER_REGEN_ENABLED","UPDATE_BINDINGS","PLAYER_ENTERING_WORLD"}) do
        events:RegisterEvent(name)
    end
    events:SetScript("OnEvent",function(_,event)
        if event=="LOOT_OPENED" then
            BS.guidanceDismissed=false
            if BS.loot then BS.loot.target=nil end
        elseif event=="LOOT_CLOSED" then BS.guidanceManual=false; BS.guidanceDismissed=false
        else BS.TakeReviewBinding() end
        BS.QueueScan()
    end)
end

local previousToggle = BS.ToggleReview
function BS.ToggleReview()
    if BS.loot and BS.loot:IsShown() then BS.loot:Hide() else BS.OpenGuidance() end
end
BS.ToggleFullReview = previousToggle
