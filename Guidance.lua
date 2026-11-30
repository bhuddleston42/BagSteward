local _, BS = ...

local function Same(a, b)
    return a and b and a.id == b.id and a.link == b.link and a.count == b.count and
        a.bag == b.bag and a.slot == b.slot and (not a.guid or a.guid == b.guid)
end

local function SameLoot(a, b)
    return a and b and a.session == b.session and a.slot == b.slot and
        a.id == b.id and a.link == b.link and a.quantity == b.quantity and a.sourceKey == b.sourceKey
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

function BS.BeginDisposal(item, selling, action)
    if BS.pendingDisposal then BS.CancelDisposal("No confirmed bag change before the next action") end
    local row = BS.EvaluateUsingProvider(item, BS.context, BS.db)
    local entry = {id=item.id, link=item.link, name=item.name, icon=item.icon, count=item.count,
        guid=item.guid, before=BagCount(item.id), revision=BS.bagRevision,
        action=action or (selling and "Sold" or "Deleted"), status="Requested", at=time(),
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
    if entry then entry.status, entry.note, entry.lootAfterDrop = "Not confirmed", reason, nil end
    BS.pendingDisposal = nil
    BS.RefreshGuidance()
end

function BS.CheckDisposal()
    local entry = BS.pendingDisposal
    if not entry or BS.bagRevision <= entry.revision then return end
    if entry.action=="Disenchanted" and not entry.spellSucceeded then return end
    if GetCursorInfo() ~= nil then entry.lootAfterDrop = nil; return end
    local total, guidFound = BagCount(entry.id, entry.guid)
    if entry.before - total == entry.count and not guidFound then
        entry.status = entry.action
        BS.pendingDisposal = nil
        BS.Print(entry.action .. " " .. (entry.link or entry.name) .. " x" .. entry.count ..
            (entry.value and (" (stack value " .. BS.Money(entry.value) .. ").") or " (value unknown)."))
        if BS.TryLootAfterDrop then BS.TryLootAfterDrop(entry) end
        BS.RefreshGuidance()
    end
end

function BS.LootAppraisal(loot)
    if not loot then return end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local data = {getInfo(loot.link)}
    local item = {id=loot.id, link=loot.link, name=loot.name, count=loot.quantity, incoming=true,
        loaded=data[1]~=nil, icon=loot.icon or data[10], vendor=data[11], quality=data[3], classID=data[12],
        subClassID=data[13], requiredLevel=data[5], bound=data[14]==1,
        noValue=data[11]==0, equipLoc=data[9], tool=BS.IsProfessionTool(loot.id,data[12],data[13])}
    item.gear = BS.IsDisenchantGear(item)
    item.questUse = BS.GetQuestUse(item)
    item.quest = data[12]==12 or data[14]==4 or (item.questUse and item.questUse.blocked)
    return BS.EvaluateUsingProvider(item, BS.context, BS.db)
end

function BS.GuidanceAdvice(row, incoming)
    if not row then return "Review kept items, visit a vendor, or use a mailbox.", "No unkept stack to suggest", "caution" end
    if not incoming then return BS.db.confirmDrop and "Click Drop to confirm, or Shift-click to discard this stack now." or
        "Dropping this whole stack frees one bag slot.", "One stack, one free slot", "neutral" end
    if BS.IsKept(incoming) then return "The incoming item has a current use. This unkept stack can make room.", "Make room for useful loot", "positive" end
    if row.unknown or incoming.unknown then return "A value is unknown. Compare the items before giving up a stack.", "Check both items first", "caution" end
    if incoming.loss <= row.loss then return "Leave this loot: the carried stack is worth at least as much.", "Keep what you have", "caution" end
    return "The loot has the higher quoted value. Review both stacks before dropping.", "The incoming loot is worth more", "positive"
end

local tones={neutral={.38,.72,.94},positive={.35,.85,.59},caution={1,.72,.30}}
local routes={K="Keep in bags",V="Vendor",A="Auction",B="Keep in bank",D="Disenchant"}

local function ItemCard(parent, heading, color)
    local c=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    c:SetHeight(178)
    c:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    c:SetBackdropColor(.065,.08,.095,1);c:SetBackdropBorderColor(color[1]*.5,color[2]*.5,color[3]*.5,1)
    c.accent=c:CreateTexture(nil,"ARTWORK");c.accent:SetPoint("TOPLEFT",1,-1);c.accent:SetPoint("BOTTOMLEFT",1,1)
    c.accent:SetWidth(3);c.accent:SetColorTexture(color[1],color[2],color[3],1)
    local text=BS.GuidanceText
    c.heading=text(c,"GameFontNormalSmall",13,-12,nil,heading);c.heading:SetTextColor(unpack(color))
    c.icon=c:CreateTexture(nil,"ARTWORK");c.icon:SetPoint("TOPLEFT",13,-36);c.icon:SetSize(48,48)
    c.count=c:CreateFontString(nil,"OVERLAY","NumberFontNormal")
    c.count:SetPoint("BOTTOMRIGHT",c.icon,"BOTTOMRIGHT",-2,2)
    c.name=text(c,"GameFontNormalLarge",73,-35,180);c.name:SetHeight(36);c.name:SetJustifyV("TOP");c.name:SetTextColor(.95,.97,1)
    c.route=text(c,"GameFontHighlightSmall",73,-75,180)
    c.price=text(c,"GameFontNormalLarge",13,-99,230);c.price:SetTextColor(1,.83,.38)
    c.source=text(c,"GameFontDisableSmall",13,-122,230)
    c.reason=text(c,"GameFontHighlightSmall",13,-140,230);c.reason:SetHeight(30)
    c.reason:SetJustifyV("TOP");c.reason:SetTextColor(.76,.81,.85)
    c:EnableMouse(true)
    c:SetScript("OnEnter",function(self) if self.row then BS.Tooltip(self.row,self) end end)
    c:SetScript("OnLeave",function()GameTooltip:Hide()end)
    return c
end

local function PaintCard(card,row,width,empty)
    card:SetWidth(width)
    card.name:SetWidth(width-86);card.route:SetWidth(width-86)
    for _,field in ipairs({"price","source","reason"})do card[field]:SetWidth(width-26)end
    card.row=row
    local item=row and row.item
    card.icon:SetTexture(item and item.icon or 134400)
    card.count:SetText(row and (row.count or item.count or 1)>1 and tostring(row.count or item.count) or "")
    card.name:SetText(item and (item.link or item.name) or empty or "No item")
    card.route:SetText(row and (BS.Color((row.letter or "?").."  "..(routes[row.letter] or row.verdict or "Review"),row.verdict).."  ·  ×"..(row.count or item.count or 1)) or "")
    local known=row and not row.unknown and type(row.loss)=="number"
    card.price:SetText(known and (GetCoinTextureString and GetCoinTextureString(math.floor(row.loss+.5)) or BS.Money(row.loss)) or (row and "Value unknown" or ""))
    card.source:SetText(row and ("Whole stack · "..(row.priceSource or row.providerLabel or "Appraisal")) or "")
    card.reason:SetText(row and row.reason~=row.verdict and row.reason or "")
    card.icon:SetDesaturated(not item)
end

local function PaintGuidance(f,row,incoming,waiting)
    local comparing=incoming~=nil
    local width=comparing and 620 or 460
    local function hasReason(r)return r and r.reason and r.reason~="" and r.reason~=r.verdict end
    local cardHeight=(hasReason(row) or hasReason(incoming)) and 178 or 142
    local shift=178-cardHeight
    f:SetSize(width,468-shift)
    f:SetScale(math.min(1,(UIParent:GetWidth()-24)/width,(UIParent:GetHeight()-24)/(468-shift)))
    local cardWidth=comparing and 286 or width-32
    f.carriedCard:SetHeight(cardHeight);f.incomingCard:SetHeight(cardHeight)
    PaintCard(f.carriedCard,row,cardWidth,"No unkept stack")
    f.carriedCard:Show()
    f.carriedCard:ClearAllPoints();f.carriedCard:SetPoint("TOPLEFT",16,-79)
    f.incomingCard:SetShown(comparing)
    if comparing then
        PaintCard(f.incomingCard,incoming,cardWidth)
        f.incomingCard:ClearAllPoints();f.incomingCard:SetPoint("TOPLEFT",318,-79)
    else
        -- A closed/changed loot visit cannot retain a previous loot tooltip.
        PaintCard(f.incomingCard,nil,cardWidth)
    end
    f.subtitle:SetWidth(width-32)
    f.subtitle:SetText(BS.db.confirmDrop and "Drop asks for confirmation; Shift-click skips it." or
        (comparing and "Drop this stack and loot the item shown beside it." or
        (waiting and "Waiting for loot details. Review your carried items meanwhile." or "Drop discards the displayed stack without confirmation.")))
    local body,title,tone=BS.GuidanceAdvice(row,incoming)
    if tone=="positive" and incoming and not BS.IsKept(incoming) and not row.unknown and not incoming.unknown
        and type(row.loss)=="number" and type(incoming.loss)=="number" then
        title=title.." · +"..BS.Money(incoming.loss-row.loss).." quoted"
    end
    local color=tones[tone]
    f.advicePanel:SetWidth(width-32)
    f.advicePanel:ClearAllPoints();f.advicePanel:SetPoint("TOPLEFT",16,-267+shift)
    f.advicePanel:SetBackdropColor(color[1]*.10,color[2]*.10,color[3]*.10,1)
    f.adviceTitle:SetText(title);f.adviceTitle:SetTextColor(unpack(color));f.adviceTitle:SetWidth(width-56)
    f.advice:SetText(body);f.advice:SetWidth(width-56)
    local buttonWidth=(width-44)/3
    for n,b in ipairs({f.drop,f.keep,f.next,f.leave,f.review,f.detailsButton})do
        b:ClearAllPoints();b:SetWidth(buttonWidth)
        b:SetPoint("TOPLEFT",16+((n-1)%3)*(buttonWidth+6),(n<=3 and -330 or -360)+shift)
    end
    for _,p in ipairs({{f.historyHeading,-395},{f.history,-410},{f.evaluator,-450}})do
        p[1]:ClearAllPoints();p[1]:SetPoint("TOPLEFT",16,p[2]+shift)
    end
    f.status:SetWidth(width-32);f.history:SetWidth(width-32);f.evaluator:SetWidth(width-32)
    f.evaluator:SetText((BS.providers[BS.ActiveEvaluator()] or {}).label or "Evaluator unavailable")
end

function BS.GuidanceCandidates(need)
    local rows = {}
    for _, row in ipairs(BS.ranked or {}) do
        if not need or BS.LootDropHelps(row.item, need) then rows[#rows+1] = row end
    end
    return rows
end

function BS.RefreshGuidance(nextCandidate, nextLoot)
    local f = BS.loot
    if not f or not BS.initialized then return end
    local needs, waiting = BS.ReadBlockedLoot()
    local automatic = BS.db.lootHelper and BS.lootOpen and not BS.guidanceDismissed and
        ((BS.free or 1)==0 or BS.inventoryFull) and (#needs>0 or waiting)
    if not BS.guidanceManual and not automatic then f:Hide(); return end
    local lootIndex = 1
    if f.lootSession == BS.lootSession and f.need then
        lootIndex = math.min(f.lootIndex or 1, math.max(1, #needs))
        for n,loot in ipairs(needs) do if SameLoot(f.need,loot) then lootIndex=n; break end end
    end
    if nextLoot and #needs>0 then lootIndex = lootIndex % #needs + 1 end
    local need = needs[lootIndex]
    f.lootIndex, f.lootSession = lootIndex, BS.lootSession
    local candidates = BS.GuidanceCandidates(need)
    local index = 1
    for n,row in ipairs(candidates) do if Same(f.target,row.item) then index=n; break end end
    if nextCandidate and #candidates>0 then index = index % #candidates + 1 end
    local row = candidates[index]
    f.row, f.need = row, need
    f.target = row and BS.Copy(row.item) or nil
    local incoming = need and BS.LootAppraisal(need)
    PaintGuidance(f,row,incoming,waiting)
    f:ClearAllPoints()
    if BS.lootOpen and LootFrame and LootFrame:IsShown() then
        f:SetPoint("TOPLEFT",LootFrame,"BOTTOMLEFT",0,-5)
    else
        f:SetPoint("CENTER",UIParent,"CENTER",220,30)
    end
    local free=BS.free or 0
    f.status:SetText(string.format("%s  ·  %d/%d general slots free",free==0 and "Bags full" or "Bag review",free,BS.total or 0))
    f.status:SetTextColor(unpack(free==0 and tones.caution or tones.neutral))
    f.drop:SetEnabled(row~=nil and row.item.loaded and not BS.IsKept(row) and not InCombatLockdown() and not BS.pendingDisposal)
    f.drop:SetText(BS.db.confirmDrop and "Drop stack…" or "Drop stack")
    f.keep:SetEnabled(row~=nil)
    f.next:SetEnabled(#candidates>1)
    f.next:SetText(#candidates>0 and ("Next drop (" .. index .. "/" .. #candidates .. ")") or "Next drop")
    f.nextLoot:SetShown(need~=nil)
    f.nextLoot:SetEnabled(#needs>1)
    f.nextLoot:SetText(#needs>0 and ("Next loot " .. lootIndex .. "/" .. #needs) or "Next loot")
    f.leave:SetEnabled(BS.lootOpen==true)
    local history = {}
    for n=1,math.min(3,#BS.char.history) do
        local entry = BS.char.history[n]
        local color=entry.status=="Deleted" and "ffffa08a" or entry.status=="Sold" and "ffffd166" or entry.status=="Requested" and "ffffc46b" or "ff9aa7b0"
        history[#history+1] = "|c"..color..entry.status.."|r  " .. (entry.link or entry.name) .. " ×" .. entry.count
    end
    f.history:SetText(#history>0 and table.concat(history,"\n") or "Nothing dropped or sold by Bag Steward yet.")
    f:Show()
end

function BS.OpenGuidance()
    if BS.details and BS.details:IsShown() then BS.details.returnSource=nil;BS.details:Hide() end
    if BS.review and BS.review:IsShown() then BS.review:Hide() end
    BS.guidanceManual, BS.guidanceDismissed = true, false
    BS.Scan()
end

function BS.CreateGuidance()
    local f = BS.GuidanceWindow("BagStewardLootHelper", "Make room", 460, 468)
    BS.loot = f
    local text,button = BS.GuidanceText,BS.GuidanceButton
    f.status = text(f,"GameFontHighlightSmall",16,-42,428)
    f.subtitle=text(f,"GameFontDisableSmall",16,-61,428)
    f.carriedCard=ItemCard(f,"IN YOUR BAGS · DROP CANDIDATE",{1,.65,.35})
    f.incomingCard=ItemCard(f,"IN THE LOOT WINDOW",{.38,.76,.98})
    f.nextLoot=button(f.incomingCard,"Next loot",118,0,0,function() BS.RefreshGuidance(false,true) end)
    f.nextLoot:ClearAllPoints();f.nextLoot:SetPoint("TOPRIGHT",f.incomingCard,"TOPRIGHT",-8,-5)
    f.incomingCard.heading:SetWidth(142)
    f.candidateOwner=f.carriedCard;f.incomingOwner=f.incomingCard
    f.candidate=f.carriedCard.name;f.incoming=f.incomingCard.name
    f.advicePanel=CreateFrame("Frame",nil,f,"BackdropTemplate")
    f.advicePanel:SetPoint("TOPLEFT",16,-267);f.advicePanel:SetHeight(53)
    f.advicePanel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8"})
    f.adviceTitle=text(f.advicePanel,"GameFontNormal",12,-8,404)
    f.advice = text(f.advicePanel,"GameFontHighlightSmall",12,-25,404); f.advice:SetHeight(24)
    f.advice:SetJustifyV("TOP")
    f.drop = button(f,"Drop stack…",145,16,-330,function()
        -- Use the target that was actually displayed, not the new top of a rescan.
        if f.row and Same(f.target,f.row.item) then
            if IsShiftKeyDown() or not BS.db.confirmDrop then BS.QuickDropShown(f.target,f.need)
            else BS.RequestAction(f.row,false,f.need,nil,f.need) end
        end
    end)
    f.keep = button(f,"Keep item",112,166,-246,function() if f.row then BS.SetIgnored(f.row,true) end end)
    if f.drop.GetFontString and f.drop:GetFontString() then f.drop:GetFontString():SetTextColor(1,.62,.42) end
    if f.keep.GetFontString and f.keep:GetFontString() then f.keep:GetFontString():SetTextColor(.45,.9,.62) end
    f.next = button(f,"Next drop",126,284,-246,function() BS.RefreshGuidance(true) end)
    f.leave = button(f,"Leave loot",130,15,-276,function()
        BS.guidanceManual, BS.guidanceDismissed = false, true
        if CloseLoot and BS.lootOpen then CloseLoot() end
        f:Hide()
    end)
    f.review=button(f,"Review all bags",130,151,-276,function() BS.OpenReview("manual",false) end)
    f.detailsButton=button(f,"Details",124,287,-276,function() if f.row then BS.ShowDetails(f.row,f) end end)
    f.historyHeading=text(f,"GameFontDisableSmall",16,-395,428,"RECENT ACTIONS")
    f.history = text(f,"GameFontDisableSmall",16,-410,428); f.history:SetHeight(36)
    f.history:SetJustifyV("TOP")
    f.history:SetTextColor(.55,.62,.68)
    f.evaluator=text(f,"GameFontDisableSmall",16,-450,428);f.evaluator:SetTextColor(.45,.53,.59)
    f:SetScript("OnHide",function() BS.guidanceManual=false; BS.guidanceDismissed=true end)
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
