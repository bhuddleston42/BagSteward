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
        subClassID=data[13], requiredLevel=data[5], bound=data[14]==1 or data[14]==4,
        noValue=data[11]==0, equipLoc=data[9], tool=BS.IsProfessionTool(loot.id,data[12],data[13])}
    item.gear = BS.IsDisenchantGear(item)
    item.questUse = BS.GetQuestUse(item)
    item.quest = data[12]==12 or data[14]==4 or (item.questUse and item.questUse.blocked)
    return BS.EvaluateUsingProvider(item, BS.context, BS.db)
end

function BS.GuidanceAdvice(row, incoming, waiting)
    if not row then return "No eligible stack can free this slot.", "Review all bags", "neutral", "review" end
    if row.lastResort then
        return row.reason or "Only kept stacks can make room.",
            row.unknown and "Last resort · Value unknown" or "Last resort · Cheapest Keep", "caution", nil
    end
    if not incoming then
        if (BS.free or 0)>0 and not waiting then return "There is space in your bags.", "Review all bags", "neutral", "review" end
        if row.unknown or waiting then return "Inspect the item before giving up a stack.", "Check item details", "caution", "details" end
        return "Dropping the displayed stack frees one bag slot.", "Drop stack", "neutral", "drop"
    end
    if BS.IsKept(incoming) then return "The incoming item has a current use. Dropping the displayed stack makes room for it.", "Drop stack and loot", "positive", "drop" end
    if row.unknown or incoming.unknown then return "A value is unknown. Inspect the bag item and hover over the loot to compare.", "Check item details", "caution", "details" end
    local difference=incoming.loss-row.loss
    if difference<=0 then
        local why=difference==0 and "The two stacks have the same quoted value." or
            ("Your bag stack is worth "..BS.Money(-difference).." more.")
        return why, "Leave loot", "neutral", "leave"
    end
    return "The incoming stack is worth "..BS.Money(difference).." more.", "Drop stack and loot", "positive", "drop"
end

local tones={neutral={.38,.72,.94},positive={.35,.85,.59},caution={1,.72,.30}}
local routes={K="Keep in bags",V="Vendor",A="Auction",B="Keep in bank",D="Disenchant",X="Obsolete quest item",M="Send to alt"}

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
    c:SetScript("OnEnter",function(self)
        if not self.row then return end
        BS.Tooltip(self.row,self)
        if self.fullReason then
            GameTooltip:AddLine(self.fullReason,.76,.81,.85,true)
            GameTooltip:Show()
        end
    end)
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
    card.route:SetText(row and (BS.Color(BS.BadgeSymbol(row.letter or "?").."  "..(routes[row.letter] or row.verdict or "Review"),row.obsoleteQuest and "Obsolete" or row.verdict).."  ·  ×"..(row.count or item.count or 1)) or "")
    local known=row and not row.unknown and type(row.loss)=="number"
    card.price:SetText(known and (GetCoinTextureString and GetCoinTextureString(math.floor(row.loss+.5)) or BS.Money(row.loss)) or (row and "Value unknown" or ""))
    card.source:SetText(row and ("Whole stack · "..(row.priceSource or row.providerLabel or "Appraisal")) or "")
    local reason=row and row.reason~=row.verdict and row.reason or ""
    if row and row.auctionGain and row.auctionThreshold and not row.quoteStale and not row.depositUnaffordable
        and (row.letter=="V" or row.letter=="A") then
        reason="Auction gain after costs: "..BS.Money(row.auctionGain)..
            "\nMinimum gain: "..BS.Money(math.ceil(row.auctionThreshold))
    end
    card.fullReason=nil
    card.reason:SetText(reason)
    if card.reason.IsTruncated and card.reason:IsTruncated() then
        card.fullReason=row and row.reason or reason
        card.reason:SetText("Hover for the full appraisal.")
    end
    card.icon:SetDesaturated(not item)
end

local function Control(parent, caption, width, height, click, hint, font)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    b:SetSize(width,height)
    b:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    b.caption=BS.GuidanceText(b,font or "GameFontHighlightSmall",0,0,nil,caption)
    b.caption:ClearAllPoints();b.caption:SetPoint("CENTER")
    local hover=b:CreateTexture(nil,"HIGHLIGHT")
    hover:SetAllPoints();hover:SetColorTexture(1,1,1,.12)
    b:SetScript("OnClick",click)
    if hint then
        b:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:AddLine(hint,1,1,1,true);GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    return b
end

local function StyleControl(b,primary,quiet,enabled)
    b:SetEnabled(enabled)
    if primary and enabled then
        if primary == tones.caution then
            b:SetBackdropColor(.36,.23,.08,1)
        else
            b:SetBackdropColor(.09,.35,.29,1)
        end
        b:SetBackdropBorderColor(unpack(primary))
        b.caption:SetTextColor(1,1,1)
    elseif quiet then
        b:SetBackdropColor(0,0,0,0);b:SetBackdropBorderColor(0,0,0,0)
        b.caption:SetTextColor(.69,.81,.88)
    else
        b:SetBackdropColor(.14,.15,.17,1);b:SetBackdropBorderColor(.35,.37,.40,1)
        b.caption:SetTextColor(.94,.94,.93)
    end
    if not enabled then b.caption:SetTextColor(.46,.47,.49) end
end

local function Pager(card,kind,step)
    -- Only visible for multiple choices. Cyan echoes the loot heading and
    -- keeps the green recommendation distinct from navigation.
    local loot=kind=="loot"
    local function arrow(label,offset,delta,hint)
        local b=Control(card,label,23,24,function() step(delta) end,hint.." "..kind.." item",
            loot and "GameFontNormalLarge")
        b:SetPoint("TOPRIGHT",card,"TOPRIGHT",offset,-5)
        StyleControl(b,false,true,true)
        if loot then
            b:SetBackdropColor(.035,.19,.28,1)
            b:SetBackdropBorderColor(.27,.69,.91,1)
            b.caption:SetTextColor(.82,.96,1)
        end
        return b
    end
    card.prev=arrow("‹",-76,-1,"Previous")
    card.next=arrow("›",-6,1,"Next")
    card.position=BS.GuidanceText(card,loot and "GameFontNormal" or "GameFontDisableSmall",0,0)
    if loot then card.position:SetTextColor(.38,.76,.98) end
    card.position:ClearAllPoints();card.position:SetPoint("CENTER",card.next,"CENTER",-35,0)
end

local function PaintPager(card,index,total)
    local multiple=total>1
    card.prev:SetShown(multiple);card.next:SetShown(multiple);card.position:SetShown(multiple)
    if multiple then card.position:SetText(index.."/"..total) end
end

local function PaintGuidance(f,row,incoming,waiting)
    local comparing=incoming~=nil
    local width=comparing and 620 or 460
    local function hasReason(r)return r and r.reason and r.reason~="" and r.reason~=r.verdict end
    -- Keep the controls under the pointer as either comparison cycles.
    local cardHeight=(comparing or hasReason(row)) and 212 or 176
    local height=cardHeight+244
    f:SetSize(width,height)
    f:SetScale(math.min(1,(UIParent:GetWidth()-24)/width,(UIParent:GetHeight()-24)/height))
    local cardWidth=comparing and 286 or width-32
    f.carriedCard:SetHeight(cardHeight);f.incomingCard:SetHeight(cardHeight)
    PaintCard(f.carriedCard,row,cardWidth,"No eligible stack")
    f.carriedCard:Show()
    f.carriedCard:ClearAllPoints();f.carriedCard:SetPoint("TOPLEFT",16,-125)
    f.incomingCard:SetShown(comparing)
    PaintCard(f.incomingCard,incoming,cardWidth)
    f.incomingCard:ClearAllPoints();f.incomingCard:SetPoint("TOPLEFT",318,-125)
    local body,title,tone,action=BS.GuidanceAdvice(row,incoming,waiting)
    local canDrop=row~=nil and row.item.loaded and not InCombatLockdown() and not BS.pendingDisposal
    if action=="drop" and not canDrop then
        title=BS.pendingDisposal and "Waiting for the bag update" or "Drop unavailable"
        body=InCombatLockdown() and "You can review these items during combat." or "Bag Steward is waiting for the item details to update."
        action,tone=nil,"neutral"
    end
    -- Paging is an explicit alternative, not a claim that it is the cheapest.
    local alternative = f.candidateChosen and f.candidateIndex>1
    f.recommended=not alternative and action or nil
    f.advicePanel:SetWidth(width-32)
    f.advicePanel:SetBackdropColor(.09,.12,.13,1)
    f.adviceTitle:SetText(action and ((alternative and "Selected item · " or "Recommended · ")..title) or title)
    local accent = action=="leave" and tones.caution or tones.positive
    f.adviceTitle:SetTextColor(unpack(action and accent or tones[tone]))
    f.adviceTitle:SetWidth(width-56)
    f.advice:SetTextColor(unpack(tone=="caution" and tones.caution or { .94,.94,.93 }))
    f.advice:SetText(body);f.advice:SetWidth(width-56)
    f.drop.caption:SetText((comparing and "Drop stack and loot" or "Drop stack")..(BS.db.confirmDrop and "…" or ""))
    StyleControl(f.drop,action=="drop" and accent,false,canDrop)
    StyleControl(f.actions,false,false,row~=nil)
    StyleControl(f.leave,action=="leave" and accent,false,comparing and BS.lootOpen==true)
    StyleControl(f.detailsButton,action=="details" and accent,true,row~=nil)
    StyleControl(f.review,action=="review" and accent,true,true)
    f.status:SetWidth(width-32);f.history:SetWidth(width-32);f.evaluator:SetWidth(width-32)
    f.evaluator:SetText((BS.providers[BS.ActiveEvaluator()] or {}).label or "Evaluator unavailable")
end

function BS.GuidanceCandidates(need)
    if need then return BS.Rank(BS.rows, true, need) end
    return BS.ranked or {}
end

-- Work in UIParent units, including when the loot skin uses its own scale.
local function PlaceHelper(f)
    if f.dragging then return end
    local sw,sh=UIParent:GetWidth(),UIParent:GetHeight()
    local scale=f:GetEffectiveScale()/UIParent:GetEffectiveScale()
    local w,h=f:GetWidth()*scale,f:GetHeight()*scale
    local function clamp(n,limit) return math.max(0,math.min(n,limit)) end
    local function place(x,y)
        f:ClearAllPoints()
        f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",clamp(x,sw-w)/scale,clamp(y,sh-h)/scale)
    end
    local saved=BS.char.lootPosition
    if type(saved)=="table" and type(saved.x)=="number" and type(saved.y)=="number" then
        return place(saved.x*sw-w/2,saved.y*sh-h/2)
    end
    if BS.lootOpen and LootFrame and LootFrame:IsVisible() then
        local left,top=LootFrame:GetLeft(),LootFrame:GetTop()
        if left and top then
            local s=LootFrame:GetEffectiveScale()/UIParent:GetEffectiveScale()
            local l,t=left*s,top*s
            local r,b=l+LootFrame:GetWidth()*s,t-LootFrame:GetHeight()*s
            local best,x,y
            local function consider(px,py)
                px,py=clamp(px,sw-w),clamp(py,sh-h)
                local overlap=math.max(0,math.min(px+w,r+10)-math.max(px,l-10))
                            * math.max(0,math.min(py+h,t+10)-math.max(py,b-10))
                if not best or overlap<best then best,x,y=overlap,px,py end
            end
            consider(r+10,t-h)
            consider(l-w-10,t-h)
            consider(l,b-h-10)
            consider(l,t+10)
            return place(x,y)
        end
    end
    place((sw-w)/2+220,(sh-h)/2+30)
end

local function FinishDrag(f)
    if not f.dragging then return end
    f.dragging=nil
    f:StopMovingOrSizing()
    local left,top=f:GetLeft(),f:GetTop()
    if not left or not top then return end
    local scale=f:GetEffectiveScale()/UIParent:GetEffectiveScale()
    BS.char.lootPosition={x=(left+f:GetWidth()/2)*scale/UIParent:GetWidth(),
                          y=(top-f:GetHeight()/2)*scale/UIParent:GetHeight()}
    PlaceHelper(f)
end

-- A slot can unlock without a bag update. Only re-read the loot while
-- this visit is unresolved. Never retry a drop or pickup.
local function recheckLoot()
    if BS.lootRecheck then return end
    local visit = BS.lootSession
    local token = {}
    BS.lootRecheck = token
    for _,delay in ipairs({.2,.75,1.5}) do
        C_Timer.After(delay,function()
            if BS.lootRecheck==token and BS.lootOpen and BS.lootSession==visit
                and BS.db.lootHelper and not BS.guidanceDismissed then
                BS.RefreshGuidance()
            end
        end)
    end
end

function BS.RefreshGuidance(nextCandidate, nextLoot)
    local f = BS.loot
    if not f or not BS.initialized then return end
    local needs, waiting, unsettled, hasItem = BS.ReadBlockedLoot()
    if f.lootSession~=BS.lootSession then f.skipped={}; f.candidateChosen=nil end
    for n=#needs,1,-1 do
        if SameLoot(needs[n],f.skipped[needs[n].slot]) then table.remove(needs,n) end
    end
    local watching = BS.db.lootHelper and BS.lootOpen and not BS.guidanceDismissed
        and ((BS.free or 1)==0 or BS.inventoryFull)
    if watching and #needs==0 and (unsettled or waiting) then
        recheckLoot()
    else
        BS.lootRecheck=nil
    end
    -- A full-bag error can disagree with estimated stack space or arrive
    -- while a slot is locked. Offer the carried stack alone in that case.
    local rejected = BS.inventoryFull and hasItem and not next(f.skipped) and #needs==0
    local automatic = watching and (#needs>0 or waiting or rejected)
    if not BS.guidanceManual and not automatic then
        -- A deletion can briefly make every remaining drop fit. Let the
        -- next bag update reopen this visit once the pickup uses that slot.
        f.autoHiding=true
        f:Hide()
        f.autoHiding=nil
        return
    end
    local lootIndex = 1
    if f.lootSession == BS.lootSession and f.need then
        lootIndex = math.min(f.lootIndex or 1, math.max(1, #needs))
        for n,loot in ipairs(needs) do if SameLoot(f.need,loot) then lootIndex=n; break end end
    end
    if nextLoot and #needs>0 then lootIndex = (lootIndex-1+(nextLoot==-1 and -1 or 1)) % #needs + 1 end
    local need = needs[lootIndex]
    f.lootIndex, f.lootSession = lootIndex, BS.lootSession
    local candidates = BS.GuidanceCandidates(need)
    local index = 1
    -- Follow the current ranking unless the player deliberately paged to a
    -- particular stack. An automatic target must not pin an older recommendation
    -- when item data, prices or the bag contents change.
    if f.candidateChosen then
        local found
        for n,row in ipairs(candidates) do
            if Same(f.target,row.item) then index,found=n,true; break end
        end
        if not found then f.candidateChosen=nil end
    end
    if nextCandidate and #candidates>0 then
        index = (index-1+(nextCandidate==-1 and -1 or 1)) % #candidates + 1
        f.candidateChosen=true
    end
    f.candidateIndex=index
    local row = candidates[index]
    f.row, f.need, f.firstCandidate = row, need, candidates[1]
    f.target = row and BS.Copy(row.item) or nil
    local incoming = need and BS.LootAppraisal(need)
    PaintGuidance(f,row,incoming,waiting or rejected)
    if rejected then
        f.adviceTitle:SetText("Bags full")
        f.advice:SetText("WoW couldn't put the loot in your bags. If you drop a stack, click the loot again.")
    end
    PlaceHelper(f)
    if BS.lootOpen and not BS.char.lootPosition and (not f:IsShown() or f.placedSession~=BS.lootSession) then
        -- A skin may finish moving the loot frame after LOOT_OPENED.
        local session=BS.lootSession
        f.placedSession=session
        C_Timer.After(0,function()
            if f:IsShown() and BS.lootOpen and session==BS.lootSession then PlaceHelper(f) end
        end)
    end
    local free=BS.free or 0
    f.status:SetText(string.format("%s  ·  %d/%d general slots free",free==0 and "Bags full" or "Bag review",free,BS.total or 0))
    f.status:SetTextColor(unpack(free==0 and tones.caution or tones.neutral))
    PaintPager(f.carriedCard,index,#candidates)
    PaintPager(f.incomingCard,lootIndex,#needs)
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
    if BS.loot then BS.loot.skipped={}; BS.loot.target=nil; BS.loot.candidateChosen=nil end
    if BS.details and BS.details:IsShown() then BS.details.returnSource=nil;BS.details:Hide() end
    if BS.review and BS.review:IsShown() then BS.review:Hide() end
    BS.guidanceManual, BS.guidanceDismissed = true, false
    BS.Scan()
end

function BS.CreateGuidance()
    local f = BS.GuidanceWindow("BagStewardLootHelper", "Make room", 460, 468)
    BS.loot = f
    f:SetScript("OnDragStart",function(self) self.dragging=true;self:StartMoving() end)
    f:SetScript("OnDragStop",FinishDrag)
    local text = BS.GuidanceText
    f.skipped={}
    f.status = text(f,"GameFontHighlightSmall",16,-42,428)
    f.carriedCard=ItemCard(f,"IN YOUR BAGS",{1,.65,.35})
    f.incomingCard=ItemCard(f,"IN THE LOOT WINDOW",{.38,.76,.98})
    Pager(f.carriedCard,"bag",function(delta) BS.RefreshGuidance(delta) end)
    Pager(f.incomingCard,"loot",function(delta) BS.RefreshGuidance(false,delta) end)
    f.candidateOwner=f.carriedCard;f.incomingOwner=f.incomingCard
    f.candidate=f.carriedCard.name;f.incoming=f.incomingCard.name
    f.advicePanel=CreateFrame("Frame",nil,f,"BackdropTemplate")
    f.advicePanel:SetPoint("TOPLEFT",16,-63);f.advicePanel:SetHeight(54)
    f.advicePanel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8"})
    f.adviceTitle=text(f.advicePanel,"GameFontNormal",12,-8,404)
    f.advice = text(f.advicePanel,"GameFontHighlightSmall",12,-25,404); f.advice:SetHeight(24)
    f.advice:SetJustifyV("TOP")
    f.drop = Control(f.carriedCard,"Drop stack",153,27,function()
        -- Use the target that was actually displayed, not the new top of a rescan.
        if f.row and Same(f.target,f.row.item) then
            if IsShiftKeyDown() or not BS.db.confirmDrop then BS.QuickDropShown(f.target,f.need)
            else BS.RequestAction(f.row,false,f.need,f.need) end
        end
    end,"Discard the displayed whole stack. Shift-click skips the optional drop confirmation.")
    f.drop:SetPoint("BOTTOMLEFT",13,9)
    f.actions=Control(f.carriedCard,"Actions...",98,27,function(self)
        if f.row then BS.ShowItemMenu(f.row,self) end
    end,"Review actions for this stack, including permanent keep choices.")
    f.actions:SetPoint("LEFT",f.drop,"RIGHT",7,0)
    f.leave=Control(f.incomingCard,"Leave loot",153,27,function()
        local need=f.need
        if not need or not BS.LootVisitMatches(need) then BS.RefreshGuidance();return end
        local current,waiting=BS.ReadBlockedLoot()
        local found,others=false,false
        for _,item in ipairs(current) do
            if SameLoot(need,item) then found=true
            elseif not SameLoot(item,f.skipped[item.slot]) then others=true end
        end
        if not found then BS.RefreshGuidance();return end
        f.skipped[need.slot]=need
        if others or waiting then BS.RefreshGuidance();return end
        -- Leave any unreviewed, unblocked or locked slots in the native window.
        if #current==GetNumLootItems() then
            if CloseLoot then CloseLoot() end
            f:Hide()
            return
        end
        BS.guidanceManual=false
        BS.RefreshGuidance()
    end,"Leave the displayed item in the loot window.")
    f.leave:SetPoint("BOTTOMLEFT",13,9)
    f.detailsButton=Control(f,"Item details",93,23,function() if f.row then BS.ShowDetails(f.row,f) end end)
    f.detailsButton:SetPoint("TOPLEFT",f.carriedCard,"BOTTOMLEFT",0,-5)
    f.review=Control(f,"Review all bags",112,23,function() BS.OpenReview("manual",false) end)
    f.review:SetPoint("LEFT",f.detailsButton,"RIGHT",8,0)
    f.historyHeading=text(f,"GameFontDisableSmall",0,0,nil,"RECENT ACTIONS")
    f.historyHeading:ClearAllPoints();f.historyHeading:SetPoint("TOPLEFT",f.carriedCard,"BOTTOMLEFT",0,-37)
    f.history=text(f,"GameFontDisableSmall",0,0)
    f.history:ClearAllPoints();f.history:SetPoint("TOPLEFT",f.historyHeading,"BOTTOMLEFT",0,-2)
    f.history:SetHeight(40)
    f.history:SetJustifyV("TOP")
    f.history:SetTextColor(.55,.62,.68)
    f.evaluator=text(f,"GameFontDisableSmall",0,0);f.evaluator:ClearAllPoints();f.evaluator:SetPoint("BOTTOMLEFT",16,8);f.evaluator:SetTextColor(.45,.53,.59)
    f:SetScript("OnHide",function(self)
        FinishDrag(self)
        if not self.autoHiding then
            BS.guidanceManual=false
            BS.guidanceDismissed=true
        end
    end)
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
    for _,name in ipairs({"PLAYER_REGEN_ENABLED","UPDATE_BINDINGS","PLAYER_ENTERING_WORLD"}) do
        events:RegisterEvent(name)
    end
    events:SetScript("OnEvent",function()
        BS.TakeReviewBinding()
        BS.QueueScan()
    end)
end

local previousToggle = BS.ToggleReview
function BS.ToggleReview()
    if BS.loot and BS.loot:IsShown() then BS.loot:Hide() else BS.OpenGuidance() end
end
BS.ToggleFullReview = previousToggle
