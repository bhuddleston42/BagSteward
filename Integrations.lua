local _, BS = ...
BINDING_NAME_BAGSTEWARD_REVIEW = "Toggle bag / vendor / AH review"
BINDING_NAME_BAGSTEWARD_OPTIONS = "Open settings"

function BS.UpdateBroker()
    if not BS.broker then return end
    local row = BS.ranked[1]
    if row then
        BS.broker.icon = row.item.icon or 133784
        BS.broker.text = row.item.name .. " x" .. row.count .. " " ..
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
            if (row.letter or BS.marks[row.verdict])=="?" then return false end
            frame.label:SetText(BS.BadgeText(row))
            if frame.SetWidth then frame:SetWidth(row.split and 22 or 14) end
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

function BS.RegisterIntegrations()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if ldb then
        BS.broker = ldb:NewDataObject("Bag Steward", {
            type = "data source", label = "Bag Steward", text = "Scanning bags", icon = 133784,
            OnClick = function(_, button)
                if button=="LeftButton" and IsAltKeyDown() then BS.OpenBankPlan(); return end
                if BS.QuickItemClick(BS.ranked[1],button) then return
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
                t:AddLine(BS.BadgeSymbol("M").." Send to alt", 0.8,0.8,0.8)
                t:AddLine("Excluded: kept items" .. (BS.db.ignoreTools and " and profession tools." or "."), 0.8,0.8,0.8)
                t:AddLine("Unknowns sort last. Drag the minimap button to move it.", 0.8,0.8,0.8)
                t:AddLine("Ctrl+D or left click: Make room | Shift-left: confirmed drop", 0.6,1,0.6)
                t:AddLine("Right: settings  |  Ctrl-right: keep/unkeep candidate", 0.6,1,0.6)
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
