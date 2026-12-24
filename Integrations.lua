local _, BS = ...
BINDING_NAME_BAGSTEWARD_REVIEW = "Toggle bag / vendor / AH review"
BINDING_NAME_BAGSTEWARD_OPTIONS = "Open settings"

function BS.UpdateBroker()
    if not BS.broker then return end
    local row = BS.ranked[1]
    if row then
        BS.broker.icon = row.item.icon or 133784
        BS.broker.text = (row.lastResort and "Keep · " or "") .. row.item.name .. " x" .. row.count .. " " ..
            (row.unknown and "?" or BS.Money(row.loss)) .. (row.item.special and " (specialty slot)" or "")
    else
        BS.broker.icon = 133784
        BS.broker.text = #BS.rows > 0 and "All kept" or "No items"
    end
end

function BS.RegisterBaganator()
    if BS.bagRegistered or not Baganator or not Baganator.API or not Baganator.API.RegisterCornerWidget then return end
    Baganator.API.RegisterCornerWidget("Bag Steward: AH / vendor / DE", "bagsteward_route",
        function(frame, details)
            if not BS.initialized or not BS.db.bagMarks then return false end
            local loc = details.itemLocation
            if not loc then return false end
            local bag, slot = loc.bagID, loc.slotIndex
            if not bag and loc.GetBagAndSlot then bag, slot = loc:GetBagAndSlot() end
            if bag == nil or slot == nil then return false end
            if not details.itemID or BS.IsSpellTotem(details.itemID) then return false end
            local count = details.stackCount or details.itemCount
            local row = BS.Decision(bag,slot,details.itemID,details.itemLink,count,details.guid)
            -- Syndicator caches display links and can group several stacks under
            -- one displayed count. Resolve a mismatch only for the same live GUID.
            if not row and details.guid and C_Item and C_Item.GetItemGUID and C_Container and C_Container.GetContainerItemInfo then
                local live = C_Container.GetContainerItemInfo(bag, slot)
                if live and live.itemID == details.itemID and C_Item.GetItemGUID(loc) == details.guid then
                    row = BS.Decision(bag,slot,details.itemID,live.hyperlink or details.itemLink,live.stackCount or 1,details.guid)
                end
            end
            if not row then return false end
            if (row.letter or BS.marks[row.verdict])=="?" and not BS.IsCrateReview(row) then return false end
            frame.label:SetText(BS.BadgeText(row))
            if frame.SetWidth then frame:SetWidth((row.split or row.ignored) and 22 or 14) end
            return true
        end,
        function(parent)
            local f = CreateFrame("Frame", nil, parent)
            f:SetSize(14,14); f.padding = 0.1
            f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints()
            f.bg:SetColorTexture(0,0,0,0.85)
            f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            f.label:SetAllPoints(); f.label:SetJustifyH("CENTER")
            return f
        end, {corner = "top_left", priority = 1}, true)
    BS.bagRegistered = true
end

function BS.UpdateMinimap()
    local icon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not icon or not BS.broker or not BS.initialized then return end
    BS.char.minimap.hide = not BS.db.minimapButton
    if not icon:IsRegistered("Bag Steward") then icon:Register("Bag Steward", BS.broker, BS.char.minimap)
    else icon:Refresh("Bag Steward", BS.char.minimap) end
end

-- Only count a bank-alt override once the game confirms that particular send.
-- Preserve the original allocation while attachments leave their bag slots.
local function recipient(name)
    if type(name)~="string" then return end
    local base,realm=name:match("^%s*([^%-]+)%-(.+)$")
    if realm then
        local localRealm=GetRealmName and GetRealmName()
        local function key(s) return s:lower():gsub("[%s%-']","") end
        if not localRealm or key(realm)~=key(localRealm) then return end
        name=base
    end
    name=name:gsub("%s+"," "):match("^%s*(.-)%s*$"):lower()
    if name~="" then return name end
end

local function signature(link,count)
    local item=type(link)=="string" and link:match("item:[^|]+")
    if item and type(count)=="number" and count>0 then return item.."#"..count end
end

local function snapshot()
    local index={}
    for _,row in ipairs(BS.rows or {}) do
        local i=row.item
        local key=signature(i.link,i.count)
        if key then
            local first=row.allocations and row.allocations[1]
            local claim=first and first.claim
            local code=row.letter or BS.marks[row.verdict]
            local prior=index[key]
            -- Identical stacks can have different destinations. Don't guess
            -- when the composer cannot identify the physical source.
            if not code or code=="?" or code=="B" or BS.IsSpellTotem(i.id)
                or (row.bankUnits or 0)>0 or prior==false or prior and
                (prior.badge~=code or prior.reason~=row.reason or prior.manual~=row.ignored) then
                index[key]=false
            else
                index[key]={id=i.id,name=i.name or tostring(i.id),count=i.count,badge=code,verdict=row.verdict,
                    reason=row.reason,rule=claim and claim.kind or "sale",provider=row.provider,
                    manual=row.ignored,split=row.split,kept=row.localKeep,
                    classID=i.classID,subClassID=i.subClassID,quality=i.quality,
                    level=UnitLevel("player"),source=claim and type(claim.source)=="string" and claim.source or nil}
            end
        end
    end
    return index
end

function BS.WatchBankMail()
    if BS.mailObserver or not (hooksecurefunc and SendMail and GetSendMailItem and GetSendMailItemLink) then return end
    local f=CreateFrame("Frame")
    BS.mailObserver=f
    local recent,previous,attached,pending
    local function observe()
        if not recent then return end
        local now={}
        for slot=1,ATTACHMENTS_MAX_SEND or 12 do
            local name,_,_,count=GetSendMailItem(slot)
            if name then
                local key=signature(GetSendMailItemLink(slot),count)
                if key then
                    local old=attached[slot]
                    local record=recent[key]
                    if record==nil then record=previous[key] end
                    if old and old.key==key then record=old.record end
                    now[slot]={key=key,record=record}
                end
            end
        end
        attached=now
    end
    BS.OnDecisionsChanged(function()
        if recent then
            observe()
            previous,recent=recent,snapshot()
        end
    end)
    local function dispatch(to)
        if not recent then return end
        local api=MailStewardOrderAPI
        local address=recipient(to)
        if not address or not api or not api.MaterialStatus then return end
        local status=api.MaterialStatus()
        if not status or recipient(status.bankName)~=address then return end
        observe()
        local rows={}
        for _,part in pairs(attached) do
            if part.record then rows[#rows+1]=part.record end
        end
        if #rows>0 then pending=rows end
    end
    hooksecurefunc("SendMail",function(to)
        pending=nil
        pcall(dispatch,to)
    end)
    for _,event in ipairs({"MAIL_SHOW","MAIL_SEND_INFO_UPDATE","MAIL_SEND_SUCCESS","MAIL_FAILED",
        "SECURE_TRANSFER_CANCEL","MAIL_CLOSED"}) do f:RegisterEvent(event) end
    f:SetScript("OnEvent",function(_,event)
        if event=="MAIL_SHOW" then
            pending,attached,previous,recent=nil,{},{},snapshot()
        elseif event=="MAIL_SEND_INFO_UPDATE" then
            observe()
        elseif event=="MAIL_CLOSED" then
            recent,previous,attached,pending=nil,nil,nil,nil
        elseif event=="MAIL_SEND_SUCCESS" then
            local confirmed=pending
            pending=nil
            attached={}
            if not confirmed then return end
            local log=BS.char.bankOverrides or {}
            BS.char.bankOverrides=log
            local at=time()
            for _,record in ipairs(confirmed) do
                local entry=BS.Copy(record)
                entry.at=at
                table.insert(log,1,entry)
            end
            while #log>300 do table.remove(log) end
        else pending=nil end
    end)
end

function BS.RegisterIntegrations()
    BS.WatchBankMail()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if ldb then
        BS.broker = ldb:NewDataObject("Bag Steward", {
            type = "data source", label = "Bag Steward", text = "Scanning bags", icon = 133784,
            OnClick = function(_, button)
                if button=="LeftButton" and IsAltKeyDown() then BS.OpenBankPlan(); return end
                local row=BS.ranked[1]
                if BS.QuickItemClick(row,button) then return
                elseif button == "RightButton" then BS.OpenOptions()
                elseif button == "LeftButton" then BS.ToggleReview() end
            end,
            OnTooltipShow = function(t)
                t:AddLine("Bag Steward - Make room", 0.5, 0.8, 1)
                t:AddLine("Evaluator: " .. (BS.providers[BS.ActiveEvaluator()] or {}).label, 1,1,1)
                t:AddLine(string.format("%d/%d general slots free. Ranked by whole-stack value.",
                    BS.free or 0, BS.total or 0), 1,1,1)
                for n = 1, math.min(8, #BS.ranked) do
                    local row = BS.ranked[n]
                    t:AddDoubleLine(n .. ". " .. row.item.name .. " x" .. row.count,
                        (row.unknown and "Uncertain" or BS.Money(row.loss)) .. "  " ..
                        BS.BadgeText(row))
                end
                t:AddLine("K keep · B bank · V vendor · A auction · D disenchant · X obsolete quest item", 0.8,0.8,0.8)
                t:AddLine("K* Always keep on this character. Right-click in Your keeps for automatic advice.", 0.8,0.8,0.8)
                t:AddLine(BS.BadgeSymbol("M").." Send to alt", 0.8,0.8,0.8)
                if BS.ranked[1] and BS.ranked[1].lastResort then
                    t:AddLine("Last resort · "..BS.ranked[1].reason,1,.8,.3,true)
                else
                    t:AddLine("Keeps appear only as a last resort.",.8,.8,.8)
                end
                t:AddLine("Unknowns sort last. Drag the minimap button to move it.", 0.8,0.8,0.8)
                t:AddLine("Ctrl+D or left click: Make room | Shift-left: drop stack", 0.6,1,0.6)
                t:AddLine("Right-click: settings", 0.6,1,0.6)
                t:AddLine("Ctrl-left: sell at vendor | Ctrl-Shift-left: sell without prompting",0.6,1,0.6)
                t:AddLine("Alt-left: Bank Plan  |  /bstew bank",0.6,1,0.6)
                t:AddLine("Enable text in your LDB display for candidate and stack value.", 0.8,0.8,0.8)
            end,
        })
    end
    BS.UpdateMinimap()
    BS.RegisterBaganator()
    BS.UpdateBroker()
end
