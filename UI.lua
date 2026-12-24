local _, BS = ...
local rowHeight, pageSize, maxRows = 29, 7, 12
local filters = {"All", "Triage keeps", "Vendor", "Discard", "AH", "DE", "Keep", "Bank", "Send to alt", "Manual", "Review", "Quest leftovers"}
local fonts = {
    GameFontNormalLarge={"head","TITLE"}, GameFontNormal={"body","TITLE"},
    GameFontNormalSmall={"small","LABEL"}, GameFontHighlight={"body","TEXT"},
    GameFontHighlightSmall={"body","TEXT"}, GameFontDisableSmall={"small","OFF"},
}
local function Text(parent, font, x, y, width, text, size)
    local api=DaylightUI and DaylightUI.API
    local spec=fonts[font] or fonts.GameFontNormal
    local t=api and api.Text and api.Text(parent,size or spec[1],"LEFT")
    if t then
        local colors=api.Colors and api.Colors()
        if colors and colors[spec[2]] then t:SetTextColor(unpack(colors[spec[2]])) end
    else
        t=parent:CreateFontString(nil,"OVERLAY",font or "GameFontNormal")
    end
    t:SetPoint("TOPLEFT", x, y); if width then t:SetWidth(width) end
    t:SetJustifyH("LEFT"); t:SetText(text or "")
    return t
end
local function Button(parent, text, width, x, y, fn)
    local api = DaylightUI and DaylightUI.API
    local b
    if api and api.Button then
        local ok, styled = pcall(api.Button,parent,text,24)
        if ok then
            b=styled
            -- Daylight owns the visible caption, including subsequent label changes.
            if b and type(b.text)=="table" and b.text.SetText then
                b.SetText=function(self,label) self.text:SetText(label) end
            end
        end
    end
    b = b or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24); b:SetPoint("TOPLEFT", x, y); b:SetText(text); b:SetScript("OnClick", fn)
    return b
end
local windows={}
local mouse=CreateFrame("Frame")
local secureDialog
local function focusAltWindow(front)
    local view=AltSteward and AltSteward.View
    if view and view.SetWindowFocus then view:SetWindowFocus(front) end
end
local function removeWindow(f)
    for i,window in ipairs(windows) do
        if window==f then table.remove(windows,i);return end
    end
end
local function stackWindows()
    -- Daylight shells extend below their owner, and their trim reaches ten
    -- levels above it. Give each visible window its own stretch of levels.
    for i,window in ipairs(windows) do
        if window:GetFrameLevel()~=i*32 then window:SetFrameLevel(i*32) end
    end
    if #windows>1 then mouse:RegisterEvent("GLOBAL_MOUSE_DOWN")
    else mouse:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
end
local function focusBagWindow(f)
    focusAltWindow(false)
    if f==secureDialog or windows[#windows]==f then return end
    removeWindow(f)
    windows[#windows+1]=f
    stackWindows()
end
mouse:SetScript("OnEvent",function()
    local foci=GetMouseFoci and GetMouseFoci()
    local hit=foci and foci[1] or (GetMouseFocus and GetMouseFocus())
    while hit and hit~=UIParent do
        if hit.IsForbidden and hit:IsForbidden() then return end
        if hit.bagStewardWindow==true then focusBagWindow(hit);return end
        hit=hit.GetParent and hit:GetParent()
    end
end)
local function windowHidden(f)
    removeWindow(f)
    stackWindows()
    if #windows==0 and not (secureDialog and secureDialog:IsShown()) then focusAltWindow(true) end
end
local function Window(name, title, width, height, template)
    local f = CreateFrame("Frame", name, UIParent, template or "BackdropTemplate")
    f.bagStewardWindow=true
    f:SetSize(width, height); f:SetFrameStrata("HIGH"); f:SetToplevel(true); f:SetClampedToScreen(true)
    if name=="BagStewardDisenchant" then
        secureDialog=f
        f:SetFrameLevel(160) -- above all four modeless windows, set only at creation
    else
        f:SetFrameLevel(32)
    end
    f:SetFixedFrameLevel(true)
    f:HookScript("OnShow",focusBagWindow)
    f:HookScript("OnHide",windowHidden)
    local api=DaylightUI and DaylightUI.API
    if api and api.Skin then
        api.Skin(f,{window="Bags"})
        if api.PaintAccent then
            local line=f:CreateTexture(nil,"ARTWORK")
            line:SetTexture("Interface\\Buttons\\WHITE8X8")
            line:SetPoint("TOPLEFT",6,-2);line:SetPoint("TOPRIGHT",-6,-2);line:SetHeight(2)
            local function paint() api.PaintAccent(line,.7) end
            paint()
            if api.On then api.On("StyleChanged",paint,"BagSteward") end
        end
    else
        f:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
        insets = {left = 4, right = 4, top = 4, bottom = 4}})
        f:SetBackdropColor(0.035, 0.045, 0.055, 0.98)
        f:SetBackdropBorderColor(0.28, 0.58, 0.76, 1)
        f.solid = f:CreateTexture(nil,"BACKGROUND",nil,-8)
        f.solid:SetPoint("TOPLEFT",4,-4); f.solid:SetPoint("BOTTOMRIGHT",-4,4)
        f.solid:SetColorTexture(0.035,0.045,0.055,0.98)
    end
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self == BS.review then
            local p, _, rp, x, y = self:GetPoint()
            BS.char.position = {p, rp, x, y}
        end
    end)
    f.title=Text(f, "GameFontNormalLarge", 18, -15, width-65, title,"title")
    local function closeWindow() f:Hide() end
    local close=api and api.Close and api.Close(f,closeWindow)
    if not close then
        close=CreateFrame("Button",nil,f,"UIPanelCloseButton")
        close:SetScript("OnClick",closeWindow)
    end
    close:SetPoint("TOPRIGHT", -3, -3)
    f:Hide()
    UISpecialFrames[#UISpecialFrames+1] = name
    return f
end

-- Use the real item tooltip, including installed item-tooltip addons.
function BS.Tooltip(row,owner)
    if not row then return end
    local t,i=GameTooltip,row.item
    t:SetOwner(owner,"ANCHOR_RIGHT")
    local raw=not row.absent and i.bag and i.bag>=0 and i.slot and
        C_Container.GetContainerItemInfo(i.bag,i.slot)
    local same=raw and raw.itemID==i.id and raw.hyperlink==i.link
    if same and i.guid and C_Item and C_Item.GetItemGUID and ItemLocation then
        same=C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(i.bag,i.slot))==i.guid
    end
    if same then t:SetBagItem(i.bag,i.slot)
    elseif i.link then t:SetHyperlink(i.link)
    elseif i.id then t:SetItemByID(i.id)
    else t:Hide();return end
    if not same or not BS.bagTooltipHooked or BS.db.showBagAdvice==false then
        BS.AddStackAdvice(t,row)
    end
    if not row.absent and i.bag~=nil and i.slot~=nil and BS.BankPlanner and BS.BankPlanner.StackStatus then
        t:AddLine(BS.BankPlanner.StackStatus(row),.7,.85,1,true)
    end
    t:Show()
end

function BS.DetailText(row)
    if not row then return "" end
    local planText=not row.absent and BS.BankPlanner and BS.BankPlanner.DecisionText and BS.BankPlanner.DecisionText(row,true,true)
    local providerText = BS.ProviderDetail and BS.ProviderDetail(row,planText)
    if providerText then return providerText end
    local i,q=row.item,row.quote or {}
    if row.absent then
        return (i.name or ("Item "..i.id)).."\n"..(row.reason or "Not currently carried.")..
            "\n\nAppraisal is available when a copy is in your bags."
    end
    local lines,t={},{}
    function t:AddLine(text,r,g,b)
        text=tostring(text or "")
        if r and g and b then
            text=string.format("|cff%02x%02x%02x%s|r",math.floor(r*255+.5),
                math.floor(g*255+.5),math.floor(b*255+.5),text)
        end
        lines[#lines+1]=text
    end
    function t:AddDoubleLine(left,right)
        lines[#lines+1]=tostring(left)..": |cffffffff"..tostring(right).."|r"
    end
    t:AddLine((i.name or "Item") .. " x" .. i.count, 1, 1, 1)
    t:AddLine(BS.Color(row.verdict, row.verdict) .. ": " .. row.reason, 1, 1, 1, true)
    if planText then t:AddLine(planText,.7,.85,1,true) end
    if BS.DecisionEvidence then t:AddLine(BS.DecisionEvidence(row),1,.85,.4,true) end
    if row.questClutter then t:AddLine(BS.QuestClutterDetail(row),1,.8,.3,true) end
    t:AddLine(" ")
    t:AddDoubleLine("Vendor, whole stack", BS.Money(row.vendor))
    t:AddDoubleLine("AH quote / unit", BS.Money(q.rawAH or q.ah))
    t:AddDoubleLine("AH expected net / stack", BS.Money(row.ah))
    if q.ah then
        t:AddLine("Source: " .. (q.source or "?"), 0.65, 0.8, 1, true)
        t:AddLine("Price age: " .. (q.age and string.format("%.1f days", q.age) or "unknown"), 0.8, 0.8, 0.8)
        if q.capped then t:AddLine("Model capped quote to 2x historical/regional reference.", 1, 0.75, 0.3, true) end
    end
    if row.ah and row.saleRate then
        t:AddLine(string.format("Model: %.0f%% quote allowance; %.0f%% per listing%s; %d tries.",
            (row.confidence or 0)*100, row.saleRate*100, row.assumedRate and " (assumed)" or " (regional proxy)", BS.db.attempts),
            0.8, 0.8, 0.8, true)
        t:AddLine(string.format("AH cut %.0f%%; deposit %s%s; deposit lost only if listing fails.",
            BS.db.ahCut*100, BS.Money(row.deposit), row.depositEstimated and " (estimate)" or " (game API)"),
            0.8, 0.8, 0.8, true)
        if row.depositUnaffordable then t:AddLine("Estimated deposit exceeds your current cash.", 1, 0.5, 0.2, true) end
    end
    if i.bound then t:AddLine("Soulbound: cannot auction this copy.", 1, 0.7, 0.4) end
    if i.quest then t:AddLine("Quest item: not modeled as auctionable.", 1, 0.7, 0.4) end
    if i.quest and BS.char.releasedQuestKeeps[i.id] then
        t:AddLine("You released the automatic quest keep for this item.", 1, 0.7, 0.4)
    end
    if i.questUse then
        t:AddLine("Quest reserve: "..BS.QuestAmount(i.questUse.required).." needed / "..i.questUse.total.." carried.",1,0.8,0.3,true)
        for _,need in ipairs(i.questUse.quests) do
            t:AddLine(need.title..": "..BS.QuestAmount(need.amount).." ("..need.source..")",1,0.8,0.3,true)
        end
        if i.questUse.blocked then
            t:AddLine("This whole stack is needed to preserve the reserve. Split off excess manually if desired.",1,0.8,0.3,true)
        else t:AddLine("This whole stack is surplus; enough remains for the known turn-ins.",0.6,1,0.6,true) end
    end
    if i.bound == nil then t:AddLine("Binding status unavailable: AH verdict withheld.", 1, 0.7, 0.4) end
    t:AddDoubleLine("DE expected gross / stack", BS.Money(row.grossDE))
    t:AddDoubleLine("DE modeled net / stack", BS.Money(row.de))
    if q.de then
        t:AddLine((q.deSource or "DE") .. "; materials price age unknown.", 0.8, 0.8, 0.8, true)
        t:AddLine(string.format("DE: %.0f%% material realization, AH cut and %.0fs cast time included.",
            BS.db.deRealization*100, BS.db.deSeconds), 0.8, 0.8, 0.8, true)
        t:AddLine((BS.context and BS.context.canDE) and "Disenchant known; check this item's eligibility and your skill." or
            "Disenchant not known; DE excluded from this character's verdict/drop value.", 1, 0.75, 0.3, true)
    end
    local auction = BS.AuctionContextText(row)
    if auction then t:AddLine(auction,.65,.8,1,true) end
    if row.de then t:AddDoubleLine("Minimum disenchant gain", BS.Money(math.ceil(row.deThreshold))) end
    t:AddDoubleLine("Time value", BS.Money(row.hourValue) .. "/hour" .. (BS.db.copperPerHour == 0 and " (level estimate)" or ""))
    if auction then t:AddDoubleLine("Bag holding cost", BS.Money(row.holdingCost)) end
    t:AddDoubleLine("Modeled loss if whole stack dropped", row.unknown and "Uncertain" or BS.Money(row.loss))
    if row.unknown then t:AddLine("Unknowns sort after known values, not as free items.", 1, 0.75, 0.3, true) end
    local flags = {}
    if i.bound then flags[#flags+1] = "Soulbound" end
    if i.quest then flags[#flags+1] = "Quest item" end
    if i.tool then flags[#flags+1] = "Profession tool" end
    if i.special then flags[#flags+1] = "Specialty bag: may not free a general slot" end
    if #flags > 0 then t:AddLine(table.concat(flags, " / "), 1, 0.7, 0.4, true) end
    t:AddLine("Economic advice only: check upgrades, crafting, quest and personal use.", 0.65, 0.85, 0.65, true)
    t:AddLine("Item " .. i.id .. " / bag " .. i.bag .. " slot " .. i.slot, 0.5, 0.5, 0.5)
    return table.concat(lines,"\n")
end

function BS.PlaceDetails(f, owner)
    f.returnSource = nil
    f:ClearAllPoints()
    f:SetScale(math.max(.55,math.min(1,(UIParent:GetWidth()-40)/470,(UIParent:GetHeight()-40)/450)))
    local baseScale=UIParent:GetEffectiveScale()
    local scale=f:GetEffectiveScale()/baseScale
    local width,height=f:GetWidth()*scale,f:GetHeight()*scale
    local screenW,screenH=UIParent:GetWidth(),UIParent:GetHeight()
    if owner and owner:IsShown() then
        local sourceScale=owner:GetEffectiveScale()/baseScale
        local left,right,top=owner:GetLeft(),owner:GetRight(),owner:GetTop()
        if left and right and top then
            left,right,top=left*sourceScale,right*sourceScale,top*sourceScale
            top=math.min(screenH-12,math.max(height+12,top))
            if screenW-right-22>=width then
                f:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",(right+10)/scale,top/scale)
                return
            elseif left-22>=width then
                f:SetPoint("TOPRIGHT",UIParent,"BOTTOMLEFT",(left-10)/scale,top/scale)
                return
            end
        end
        -- A narrow screen gets one readable panel at a time. Closing Details
        -- restores the exact review/loot visit, including its dismissal state.
        f.returnSource={frame=owner,manual=BS.guidanceManual,dismissed=BS.guidanceDismissed}
        owner:Hide()
    end
    f:SetPoint("CENTER",UIParent,"CENTER")
end

function BS.ShowDetails(row, owner)
    if not row then return end
    GameTooltip:Hide()
    local f=BS.details
    if not f then
        f=Window("BagStewardDetails","Bag Steward — item details",470,450)
        BS.details=f
        f.scroll=CreateFrame("ScrollFrame",nil,f,"UIPanelScrollFrameTemplate")
        f.scroll:SetPoint("TOPLEFT",18,-44)
        f.scroll:SetPoint("BOTTOMRIGHT",-34,44)
        f.content=CreateFrame("Frame",nil,f.scroll)
        f.content:SetSize(400,1)
        f.body=Text(f.content,"GameFontHighlight",0,0,400,"")
        f.body:SetSpacing(3)
        f.scroll:SetScrollChild(f.content)
        Text(f,"GameFontDisableSmall",18,-422,434,"Reopen this panel to refresh the appraisal.")
        f:SetScript("OnHide",function(self)
            local previous=self.returnSource
            self.returnSource=nil
            if not previous then return end
            if previous.frame==BS.loot then
                BS.guidanceManual,BS.guidanceDismissed=previous.manual,previous.dismissed
                BS.RefreshGuidance()
            elseif previous.frame==BS.review then
                if BS.autoOpened and ((BS.reviewContext=="vendor" and not BS.atVendor) or
                    (BS.reviewContext=="ah" and not BS.atAH)) then return end
                previous.frame:Show();BS.UpdateReview()
            end
        end)
    end
    if not owner then
        owner=BS.review and BS.review:IsShown() and BS.review or BS.loot and BS.loot:IsShown() and BS.loot
    end
    f.snapshot=BS.Copy(row)
    local explanation=BS.DetailText(f.snapshot)
    if row.provider=="practical" or row.provider=="itemtree" then
        local item=row.item
        explanation=(item.link or item.name or ("Item "..item.id)).." × "..row.count.." · "..row.verdict.."\n"..explanation
    end
    BS.PlaceDetails(f,owner)
    f.body:SetText(explanation)
    f.content:SetHeight(math.max(1,f.body:GetStringHeight()+12))
    f.scroll:SetVerticalScroll(0)
    f:Show();focusBagWindow(f)
end

function BS.ResetPosition()
    if not BS.review then return end
    local p = BS.char.position
    BS.review:ClearAllPoints()
    if type(p) == "table" and type(p[3]) == "number" and type(p[4]) == "number" then
        BS.review:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else BS.review:SetPoint("RIGHT", UIParent, "RIGHT", -25, 20) end
end

local function Selected()
    local old = BS.selected
    local row = old and BS.bySlot[old.bag .. ":" .. old.slot]
    if row and row.item.id == old.id and row.item.link == old.link and
        row.item.count == old.count and (not old.guid or old.guid == row.item.guid) then return row end
    BS.selected = nil
end

local function Value(row)
    if row.provider=="practical" or row.provider=="itemtree" then
        return not row.unknown and row.loss or nil
    end
    if row.verdict=="AH" then return row.ah end
    if row.verdict=="DE" then return row.de end
    return row.vendor
end
local sortLabels={name="Item",count="Qty",route="Route",vendor="Vendor / stack",ah="AH net / stack",
    de="DE net / stack",reason="Reason"}
local numericSort={count=true,vendor=true,ah=true,de=true}
function BS.SetReviewSort(key)
    if not sortLabels[key] then return end
    local old=BS.char.reviewSort
    local descending=old and old.key==key and not old.descending or nil
    if not old or old.key~=key then descending=numericSort[key]==true end
    BS.char.reviewSort={key=key,descending=descending==true}
    BS.page=1
    BS.selected,BS.absentSelected,BS.notice=nil,nil,nil
    BS.UpdateReview()
end
local function KeepReason(row)
    if row.ignored then return "Your keep" end
    if row.altMailExcluded then return "Kept here" end
    if row.questKeep then return "Quest" end
    if row.protectedTool then return "Profession tool" end
    if row.supplyReserve then return "Supplies" end
    return row.reason or "Keep"
end

local function SortValue(row,key)
    if key=="reason" and BS.filter=="Triage keeps" and not BS.char.expandedReview then return KeepReason(row):lower() end
    if key=="name" then return (row.item.name or ""):lower() end
    if key=="count" then return row.item.count or row.count or 0 end
    if key=="route" then return (row.verdict or ""):lower() end
    if key=="reason" then return (BS.filter=="Quest leftovers" and row.questClutter and row.questClutter.summary or row.reason or ""):lower() end
    if key=="vendor" and not BS.char.expandedReview then
        if BS.filter=="Send to alt" then
            local upgrade=BS.AltUpgrade(row)
            return upgrade and upgrade.name or "Keep here"
        end
        return Value(row)
    end
    return row[key]
end
function BS.VisibleRows()
    local rows = {}
    for _, row in ipairs(BS.rows) do
        if BS.filter == "All" or row.verdict == BS.filter or
            (BS.filter=="Triage keeps" and row.verdict=="Keep" and not BS.IsSpellTotem(row.item.id)) or
            (BS.filter=="Quest leftovers" and row.questClutter) or
            (BS.filter=="Keep" and BS.IsKept(row)) or
            (BS.filter=="Send to alt" and row.altMailExcluded) or
            (BS.filter=="Manual" and (BS.char.ignored[row.item.id] or BS.char.banked[row.item.id])) then rows[#rows+1] = row end
    end
    -- Keep filter also includes ignores whose items are not currently in bags.
    if BS.filter == "Keep" or BS.filter=="Manual" or BS.filter=="Bank" then
        local present = {}
        for _, row in ipairs(rows) do present[row.item.id] = true end
        for id, name in pairs(BS.filter~="Bank" and BS.char.ignored or {}) do
            if not present[id] then
                rows[#rows+1] = {item = {id=id, name=type(name)=="string" and name or ("Item "..id),
                    count=0, bag=-1, slot=id}, quote={}, verdict="Keep", ignored=true, absent=true,
                    reason="Marked Keep; not currently in your bags.", loss=0}
            end
        end
        for id,name in pairs(BS.char.banked) do
            if not present[id] then
                rows[#rows+1]={item={id=id,name=name,count=0,bag=-1,slot=id},quote={},verdict="Bank",
                    bankKeep=true,manualBank=true,absent=true,reason="Marked Keep in bank; not currently carried.",loss=0}
            end
        end
    end
    local first = BS.reviewContext == "ah" and "AH" or BS.reviewContext == "vendor" and "Vendor"
    local sort=BS.char.reviewSort
    if not (type(sort)=="table" and sortLabels[sort.key]) then sort=nil end
    table.sort(rows, function(a, b)
        if sort then
            local av,bv=SortValue(a,sort.key),SortValue(b,sort.key)
            if av==nil or bv==nil then
                if av~=bv then return av~=nil end -- Unknowns stay last in either direction.
            elseif av~=bv then
                if sort.descending then return av>bv else return av<bv end
            end
        else
            if first and (a.verdict == first) ~= (b.verdict == first) then return a.verdict == first end
            if a.verdict ~= b.verdict then return a.verdict < b.verdict end
            if (a.loss or 0)~=(b.loss or 0) then return (a.loss or 0)>(b.loss or 0) end
        end
        local an,bn=(a.item.name or ""):lower(),(b.item.name or ""):lower()
        if an~=bn then return an<bn end
        if a.item.id~=b.item.id then return a.item.id<b.item.id end
        if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
        return a.item.slot<b.item.slot
    end)
    return rows
end

local function FilterLabel(filter)
    return filter=="DE" and "Disenchant" or filter=="Keep" and "Kept items" or filter=="Bank" and "Bank / bank alt" or filter=="Manual" and "Your keeps" or filter
end
function BS.SetReviewFilter(filter)
    local valid=false
    for _,value in ipairs(filters) do if value==filter then valid=true end end
    if not valid then return end
    BS.filter,BS.page=filter,1
    BS.selected,BS.absentSelected,BS.notice=nil,nil,nil
    BS.ApplyReviewLayout()
end
function BS.SearchItem(row)
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    if not row or row.absent or not BS.atAH or not api or not api.MultiSearchExact then
        BS.Print("Open the auction house with Auctionator enabled to search."); return
    end
    local ok,err=pcall(api.MultiSearchExact,"BagSteward",{row.item.name})
    if not ok then BS.Print("Auctionator search unavailable: "..tostring(err)) end
end

local function DisarmDisenchant(button)
    button:SetAttribute("type1",nil)
    button:SetAttribute("spell1",nil)
    button:SetAttribute("target-bag",nil)
    button:SetAttribute("target-slot",nil)
end

function BS.ShowDisenchant(row)
    if InCombatLockdown() then BS.Print("Try again out of combat.");return false end
    local target=row and BS.Copy(row.item)
    local item,why=BS.ValidateTarget(target,false)
    if not item then BS.Print(why);return false end
    local eligible,reason=BS.CanDisenchant(item)
    if not eligible then BS.Print(reason);return false end
    if BS.pendingDisposal then BS.Print("Wait for the current item action to finish.");return false end
    local f=BS.disenchant
    if not f then
        f=Window("BagStewardDisenchant","Disenchant item",410,270,"BackdropTemplate,SecureHandlerStateTemplate")
        BS.disenchant=f;f:SetPoint("CENTER")
        f.icon=f:CreateTexture(nil,"ARTWORK");f.icon:SetSize(48,48);f.icon:SetPoint("TOPLEFT",20,-52)
        f.name=Text(f,"GameFontNormalLarge",82,-52,300)
        f.value=Text(f,"GameFontHighlightSmall",20,-112,370)
        f.warning=Text(f,"GameFontHighlightSmall",20,-161,370)
        f.warning:SetTextColor(1,.75,.35)
        -- The menu only prepares this frame. Blizzard's secure spell action
        -- targets this exact bag/slot on the user's separate physical click.
        local b=CreateFrame("Button",nil,f,"UIPanelButtonTemplate,SecureActionButtonTemplate")
        f.action=b;b:SetSize(180,28);b:SetPoint("BOTTOMLEFT",20,20);b:SetText("Disenchant item")
        b:RegisterForClicks("LeftButtonUp");b:SetAttribute("useOnKeyDown",false);b:SetAttribute("unit","none")
        b:SetScript("PreClick",function(self,button)
            if InCombatLockdown() then return end -- secure state handler has disarmed/hidden it
            DisarmDisenchant(self)
            if button~="LeftButton" then return end
            if SpellIsTargeting and SpellIsTargeting() then BS.Print("Finish or cancel your current spell target first.");return end
            if BS.pendingDisposal then BS.Print("Wait for the current item action to finish.");return end
            local fresh,errorText=BS.ValidateTarget(f.target,false)
            if not fresh then BS.Print(errorText);return end
            local canDE,whyNot=BS.CanDisenchant(fresh)
            if not canDE then BS.Print(whyNot);return end
            BS.BeginDisposal(fresh,false,"Disenchanted")
            self:SetAttribute("spell1",13262);self:SetAttribute("type1","spell")
            self:SetAttribute("target-bag",fresh.bag);self:SetAttribute("target-slot",fresh.slot)
        end)
        b:SetScript("PostClick",function(self)
            if not InCombatLockdown() then DisarmDisenchant(self);f:Hide() end
            BS.QueueScan()
        end)
        Button(f,"Cancel",100,270,-222,function()f:Hide()end)
        f:SetScript("OnHide",function()
            if not InCombatLockdown() then DisarmDisenchant(b) end
            f.target=nil
        end)
        f:SetFrameRef("action",b)
        f:SetAttribute("_onstate-combat",[[
            if newstate=="combat" then
                local b=self:GetFrameRef("action")
                b:SetAttribute("type1",nil);b:SetAttribute("spell1",nil)
                b:SetAttribute("target-bag",nil);b:SetAttribute("target-slot",nil)
                self:Hide()
            end
        ]])
        RegisterStateDriver(f,"combat","[combat] combat; peace")
    end
    DisarmDisenchant(f.action)
    f.target=BS.Copy(item)
    f.icon:SetTexture(item.icon);f.name:SetText(item.link or item.name)
    local q=BS.GetQuote(item)
    f.value:SetText("Expected materials: "..BS.Money(q and q.de).."\nVendor: "..BS.Money(row.vendor)..
        "\nMaterial prices are estimates. The game checks Enchanting skill and item eligibility.")
    f.warning:SetText("This destroys the named item to produce enchanting materials.")
    f:Show();return true
end

function BS.GetItemActions(row)
    if not row then return {} end
    -- Menu callbacks retain the named stack, not the recycled row button.
    local snap=BS.Copy(row)
    local kept=BS.char.ignored[snap.item.id] or BS.IsKept(snap)
    local actionable=not snap.absent
    local allCopies=BS.AltBagExclusionScope(snap.item)=="item"
    local noun=snap.item.classID==1 and "bag" or "item"
    local localLabel=(allCopies and "Keep all copies of this " or "Keep this ")..noun.." here"
    local restoreLabel=allCopies and ("Allow these "..noun.."s to be mailed to alts")
        or ("Allow this "..noun.." to be mailed to an alt")
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    return {
        details={label="Details",enabled=true,run=function()BS.ShowDetails(snap)end},
        altMail={label=snap.altMailExcluded and restoreLabel or localLabel,enabled=actionable,
            visible=snap.altMailExcluded==true or BS.AltUpgrade(snap)~=nil,
            run=function()BS.SetAltBagExcluded(snap,not snap.altMailExcluded)end},
        automatic={label="Use automatic advice",enabled=true,
            visible=not BS.char.banked[snap.item.id] and (BS.char.ignored[snap.item.id]~=nil
                or BS.char.releasedKeeps[snap.item.id]==true or BS.char.releasedQuestKeeps[snap.item.id]==true),
            run=function()BS.UseAutomaticAdvice(snap)end},
        keep={label=kept and "Stop keeping" or "Always keep all copies",enabled=not snap.altMailExcluded,
            run=function()BS.SetIgnored(snap,not kept)end},
        bank={label=snap.verdict=="Bank" and "Always keep all copies in bags" or "Mark as Bank",enabled=not snap.altMailExcluded,
            run=function()if snap.verdict=="Bank" then BS.SetIgnored(snap,true) else BS.SetBanked(snap) end end},
        sell={label="Sell stack",enabled=actionable and BS.atVendor==true and (snap.vendor or 0)>0,
            run=function()BS.RequestAction(snap,true)end},
        drop={label="Drop stack",enabled=actionable,
            run=function()BS.RequestAction(snap,false)end},
        disenchant={label="Disenchant item...",visible=BS.KnowsDisenchant(),
            enabled=actionable and BS.CanDisenchant(snap.item,snap.facts),run=function()BS.ShowDisenchant(snap)end},
        search={label="Search AH",enabled=not snap.absent and BS.atAH==true and api and api.MultiSearchExact~=nil,
            run=function()BS.SearchItem(snap)end},
    }
end
function BS.ShowItemMenu(row,owner)
    if not row then return end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then BS.Print("Item menus unavailable.");return end
    GameTooltip:Hide()
    local actions=BS.GetItemActions(row)
    MenuUtil.CreateContextMenu(owner,function(_,root)
        root:CreateTitle(row.item.name.." x"..row.item.count)
        root:CreateTitle(BS.Color(row.verdict,row.verdict).."  "..BS.Money(Value(row)))
        for _,id in ipairs({"details","altMail","automatic","keep","bank","sell","drop","disenchant","search"}) do
            local action=actions[id]
            if action.visible~=false then root:CreateButton(action.label,action.run):SetEnabled(not not action.enabled) end
        end
    end)
end
function BS.ShowTools(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then BS.OpenOptions();return end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(owner,function(_,root)
        root:CreateTitle("Bag Steward")
        root:CreateButton("Bank mail overrides",function()BS.ShowBankOverrides()end)
        root:CreateButton("Plan audit",function()BS.ShowPlanReport()end)
        root:CreateButton("Refresh prices",function()BS.ClearPrices();BS.Scan()end)
        root:CreateButton("Settings",function()BS.OpenOptions()end)
        root:CreateTitle("Mouse controls")
        root:CreateTitle("Ctrl-left: sell at vendor")
        root:CreateTitle("Ctrl-Shift-left: sell without prompting")
        root:CreateTitle("Shift-left: drop")
        root:CreateTitle("Right-click a row for all actions")
    end)
end
local function TriageAction(key)
    local row=Selected()
    if BS.filter~="Triage keeps" or not row or row.verdict~="Keep" then return end
    if key=="keep" and row.altMailExcluded then key="altMail" end
    local action=BS.GetItemActions(row)[key]
    if action.enabled and action.visible~=false then action.run() end
end

function BS.UpdateReview()
    local f=BS.review
    if not f or not f:IsShown() then return end
    local rows=BS.VisibleRows()
    local pages=math.max(1,math.ceil(#rows/pageSize))
    BS.page=math.max(1,math.min(BS.page or 1,pages))
    f.status:SetText(string.format("%d/%d stacks",#rows,#BS.rows))
    f.filterDropdown.refreshChoice()
    f.pager:SetText(string.format("Page %d / %d",BS.page,pages))
    local selected=Selected()
    local triage=BS.filter=="Triage keeps"
    local wide=BS.char.expandedReview
    if triage and selected then
        local onPage=false
        for i=(BS.page-1)*pageSize+1,math.min(BS.page*pageSize,#rows) do
            if rows[i]==selected then onPage=true;break end
        end
        if not onPage then BS.selected=nil;selected=nil end
    end
    f.triage:SetText(triage and "All items" or "Triage keeps")
    if triage then
        f.release:SetEnabled(selected~=nil)
        f.release:SetText(selected and selected.altMailExcluded and "Allow alt mail" or "Release keep")
        f.toBank:SetEnabled(selected~=nil and not selected.altMailExcluded)
        f.inspect:SetEnabled(selected~=nil)
        f.keepReason:SetText(selected and ((selected.item.name or "Item").."  ·  "..(selected.reason or "Keep"))
            or (#rows==0 and "No carried stacks are marked Keep." or "Select a stack to see why it is kept."))
    end
    local sort=BS.char.reviewSort
    for key,header in pairs(f.headers) do
        local label=sortLabels[key]
        if key=="name" and not wide then label="Item / stack" end
        if key=="vendor" and not wide then label=BS.filter=="Send to alt" and "Recipient" or "Value / stack" end
        if triage and not wide and key=="vendor" then label="Keep reason" end
        local sortKey=triage and not wide and key=="vendor" and "reason" or key
        header:SetText(label..(sort and sort.key==sortKey and (sort.descending and " v" or " ^") or ""))
    end
    for n,line in ipairs(f.lines) do
        local row=n<=pageSize and rows[(BS.page-1)*pageSize+n] or nil
        line.row=row
        if row then
            line:Show()
            line.icon:SetTexture(row.item.icon or 134400)
            line.name:SetText((row.item.name or "?")..(wide and "" or " |cffaaaaaax"..row.item.count.."|r"))
            line.count:SetText(row.item.count or 0)
            line.verdict:SetText(BS.Color(row.ignored and "Keep*" or row.verdict,row.verdict))
            line.badge:SetWidth((row.ignored or row.split) and 22 or 14)
            line.badge.label:SetText(BS.BadgeText(row))
            if triage and not wide then
                line.vendor:SetText(KeepReason(row))
            elseif not wide and BS.filter=="Send to alt" then
                local upgrade=BS.AltUpgrade(row)
                line.vendor:SetText(upgrade and upgrade.name or "Keep here")
            else line.vendor:SetText(BS.Money(wide and row.vendor or Value(row))) end
            line.ah:SetText(BS.Money(row.ah));line.de:SetText(BS.Money(row.de))
            line.reason:SetText(BS.filter=="Quest leftovers" and row.questClutter and row.questClutter.summary or row.reason)
            local chosen=selected==row or (BS.absentSelected==row.item.id and row.absent)
            line.highlight:SetColorTexture(.2,.4,.6,chosen and .5 or .04)
        else line:Hide() end
    end
    f.footer:SetText(BS.notice or (triage and (selected and selected.altMailExcluded and
        "Allow alt mail restores the previous mailing advice." or "Release and bank choices apply to all copies on this character.")) or (BS.filter=="Manual" and
        "K* = Always keep on this character.\nRight-click to use automatic advice again.") or (BS.filter=="Send to alt" and
        "Right-click an item to keep it here or allow it to be mailed again.") or (BS.filter=="Quest leftovers" and
        "X = obsolete quest item; normal selling / Make room advice applies.\nReview others in Details. Shift-left drops the selected stack.") or
        "Ctrl-left: sell · Ctrl-Shift-left: sell now · Shift-left: drop\nRight-click: item actions and keep choices")
end
local function Place(region,x,y,width)
    region:ClearAllPoints();region:SetPoint("TOPLEFT",x,y)
    if width then region:SetWidth(width) end
end
function BS.ApplyReviewLayout()
    local f=BS.review
    if not f then return end
    local wide=BS.char.expandedReview==true
    local first=((BS.page or 1)-1)*pageSize
    pageSize=wide and 12 or 7;BS.page=math.floor(first/pageSize)+1
    local width,height=wide and 1010 or 430,wide and 520 or 350
    local triage=BS.filter=="Triage keeps"
    if triage then height=height+82 end
    f:SetSize(width,height)
    f:SetScale(math.max(.55,math.min(1,(UIParent:GetWidth()-40)/width,(UIParent:GetHeight()-40)/height)))
    f.title:SetText("Bag Steward");f.title:SetWidth(width-285)
    Place(f.triage,width-257,-13,110)
    Place(f.expand,width-142,-13,100);f.expand:SetText(wide and "Compact" or "Expand")
    Place(f.filterDropdown,18,-43,150)
    Place(f.status,180,-51,width-250);f.status:SetWordWrap(false)
    Place(f.tools,width-62,-43,44)
    Place(f.headers.name,51,-75,wide and 218 or 236)
    Place(f.headers.count,278,-75,36)
    Place(f.headers.route,322,-75,75)
    Place(f.headers.vendor,wide and 402 or 296,-75,wide and 115 or 116)
    f.headers.vendor:SetText(wide and "Vendor / stack" or "Value / stack")
    for _,key in ipairs({"count","route","ah","de","reason"}) do
        if wide then f.headers[key]:Show() else f.headers[key]:Hide() end
    end
    for _,key in ipairs({"ah","de","reason"}) do
        local x=key=="ah" and 527 or key=="de" and 664 or 800
        Place(f.headers[key],x,-75,key=="reason" and 175 or 125)
    end
    for n,line in ipairs(f.lines) do
        Place(line,18,-95-(n-1)*(wide and 29 or 26),width-36)
        line:SetHeight(wide and 28 or 25)
        Place(line.name,33,-8,wide and 218 or 236)
        Place(line.count,260,-8,36)
        Place(line.verdict,304,-8,75)
        Place(line.vendor,wide and 384 or 278,-8,wide and 120 or 116)
        for _,key in ipairs({"count","verdict","ah","de","reason"}) do
            if wide then line[key]:Show() else line[key]:Hide() end
        end
        if wide then line.badge:Hide() else line.badge:Show() end
    end
    local pagerY=wide and -450 or -284
    Place(f.prev,18,pagerY,30);Place(f.pager,62,pagerY-7,width-130)
    Place(f.next,width-48,pagerY,30)
    local detailY=wide and -485 or -318
    for _,widget in ipairs({f.keepReason,f.release,f.toBank,f.inspect}) do widget:SetShown(triage) end
    if triage then
        Place(f.keepReason,18,detailY,width-36)
        f.keepReason:SetHeight(42)
        Place(f.release,18,detailY-47,120)
        Place(f.toBank,146,detailY-47,120)
        Place(f.inspect,274,detailY-47,90)
    end
    Place(f.footer,18,detailY-(triage and 82 or 0),width-36);f.footer:SetHeight(26)
    BS.UpdateReview()
end
function BS.OpenReview(context,auto)
    if not BS.review then return end
    if BS.details and BS.details:IsShown() then BS.details.returnSource=nil;BS.details:Hide() end
    if BS.loot and BS.loot:IsShown() then BS.loot:Hide() end
    BS.reviewContext,BS.autoOpened,BS.page=context or "manual",auto,1
    BS.filter=context=="vendor" and "Vendor" or context=="ah" and "AH" or "All"
    BS.selected,BS.absentSelected,BS.notice=nil,nil,nil
    if BS.review:IsShown() then focusBagWindow(BS.review) end
    BS.review:Show();BS.ApplyReviewLayout()
end
function BS.ToggleReview()
    if BS.review:IsShown() then BS.review:Hide()
    else BS.OpenReview(BS.atAH and "ah" or BS.atVendor and "vendor" or "manual",false) end
end
function BS.CloseContext(context)
    if BS.review and BS.autoOpened and BS.reviewContext==context then BS.review:Hide() end
end
local function picker(parent,width,keys,label,current,selectKey)
    local api=DaylightUI and DaylightUI.API
    if api and api.Button and api.Menu then
        local b=Button(parent,"",width,0,0,function(owner)
            local labels={}
            for _,key in ipairs(keys) do labels[key]=label(key) end
            api.Menu(owner,keys,labels,current(),selectKey,width)
        end)
        b:ClearAllPoints()
        if api.Icon then
            local chevron=api.Icon(b,"ui-chevron.png",10)
            chevron:SetPoint("RIGHT",-8,0)
        end
        b.refreshChoice=function() b:SetText(label(current())) end
        b.refreshChoice()
        return b
    end
    local b=CreateFrame("DropdownButton",nil,parent,"WowStyle1DropdownTemplate")
    b:SetSize(width,24)
    b:SetupMenu(function(_,root)
        for _,key in ipairs(keys) do
            local value=key
            root:CreateRadio(label(value),function() return current()==value end,function() selectKey(value) end)
        end
    end)
    b.refreshChoice=function() b:GenerateMenu() end
    return b
end
local function MakeReview()
    local f=Window("BagStewardReview","Bag Steward",430,350)
    BS.review=f;BS.filter="All";BS.ResetPosition()
    f.status=Text(f,"GameFontHighlightSmall",180,-51,180)
    f.filterDropdown=picker(f,150,filters,FilterLabel,function() return BS.filter end,BS.SetReviewFilter)
    f.tools=Button(f,"...",44,368,-43,function(self)BS.ShowTools(self)end)
    f.expand=Button(f,"Expand",100,288,-13,function()
        BS.char.expandedReview=not BS.char.expandedReview
        BS.selected,BS.absentSelected=nil,nil;BS.ApplyReviewLayout()
    end)
    f.triage=Button(f,"Triage keeps",110,173,-13,function()
        BS.SetReviewFilter(BS.filter=="Triage keeps" and "All" or "Triage keeps")
    end)
    f.keepReason=Text(f,"GameFontHighlightSmall",18,-318,394)
    f.keepReason:SetJustifyV("TOP")
    f.release=Button(f,"Release keep",120,18,0,function() TriageAction("keep") end)
    f.toBank=Button(f,"Mark as Bank",120,146,0,function() TriageAction("bank") end)
    f.inspect=Button(f,"Details",90,274,0,function() TriageAction("details") end)
    f.headers={}
    for key,label in pairs(sortLabels) do
        local column=key
        local header=CreateFrame("Button",nil,f)
        header:RegisterForClicks("LeftButtonUp")
        header:SetSize(100,18)
        header.label=Text(header,"GameFontNormalSmall",0,-4,100,label)
        header.label:ClearAllPoints();header.label:SetAllPoints();header.label:SetWordWrap(false)
        header.SetText=function(self,text) self.label:SetText(text) end
        header.highlight=header:CreateTexture(nil,"HIGHLIGHT");header.highlight:SetAllPoints()
        header.highlight:SetColorTexture(.25,.5,.7,.2)
        header:SetScript("OnClick",function()
            local compactReason=BS.filter=="Triage keeps" and not BS.char.expandedReview and column=="vendor"
            BS.SetReviewSort(compactReason and "reason" or column)
        end)
        f.headers[key]=header
    end
    f.headers.vendor.label:SetJustifyH("RIGHT")
    f.lines={}
    for n=1,maxRows do
        local b=CreateFrame("Button",nil,f)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b.highlight=b:CreateTexture(nil,"BACKGROUND");b.highlight:SetAllPoints()
        b.icon=b:CreateTexture(nil,"ARTWORK");b.icon:SetSize(23,23);b.icon:SetPoint("LEFT",3,0)
        b.name=Text(b,"GameFontHighlightSmall",33,-8,236)
        b.count=Text(b,"GameFontHighlightSmall",260,-8,36)
        b.verdict=Text(b,"GameFontHighlightSmall",304,-8,75)
        b.vendor=Text(b,"GameFontHighlightSmall",278,-8,116);b.vendor:SetJustifyH("RIGHT")
        b.ah=Text(b,"GameFontHighlightSmall",509,-8,130)
        b.de=Text(b,"GameFontHighlightSmall",646,-8,130)
        b.reason=Text(b,"GameFontHighlightSmall",782,-8,175)
        for _,text in ipairs({b.name,b.count,b.verdict,b.vendor,b.ah,b.de,b.reason})do text:SetWordWrap(false)end
        b.badge=CreateFrame("Frame",nil,b);b.badge:SetSize(14,14)
        b.badge:SetPoint("TOPLEFT",b.icon,"TOPLEFT",-2,2)
        b.badge.bg=b.badge:CreateTexture(nil,"BACKGROUND");b.badge.bg:SetAllPoints()
        b.badge.bg:SetColorTexture(0,0,0,.9)
        b.badge.label=Text(b.badge,"GameFontNormalSmall",0,0,nil,"");b.badge.label:ClearAllPoints()
        b.badge.label:SetAllPoints();b.badge.label:SetJustifyH("CENTER")
        b:SetScript("OnClick",function(self,button)
            if not self.row then return end
            if BS.QuickItemClick(self.row,button) then return end
            BS.notice=nil
            BS.absentSelected=self.row.absent and self.row.item.id or nil
            BS.selected=not self.row.absent and BS.Copy(self.row.item) or nil
            BS.UpdateReview()
            if button=="RightButton" then BS.ShowItemMenu(self.row,self) end
        end)
        b:SetScript("OnEnter",function(self)if self.row then BS.Tooltip(self.row,self) end end)
        b:SetScript("OnLeave",function()GameTooltip:Hide()end)
        f.lines[n]=b
    end
    f.prev=Button(f,"<",30,18,-284,function()BS.page=BS.page-1;BS.UpdateReview()end)
    f.pager=Text(f,"GameFontHighlightSmall",62,-291,300)
    f.next=Button(f,">",30,382,-284,function()BS.page=BS.page+1;BS.UpdateReview()end)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel",function(_,delta)BS.page=BS.page-(delta>0 and 1 or -1);BS.UpdateReview()end)
    f.footer=Text(f,"GameFontDisableSmall",18,-318,394,"")
    f.footer:SetJustifyV("TOP")
    BS.ApplyReviewLayout()
end

local checkOptions = {
    {"makeRoomHotkey", "Use Ctrl+D for Make room"},
    {"pauseRXPDiscard", "Pause RestedXP automatic discard"},
    {"autoVendor", "Open review at a vendor"},
    {"autoAH", "Open review at the auction house"},
    {"lootHelper", "Attach helper to loot frame when bags are full"},
    {"bagMarks", "Show Bag Steward action badges in Baganator"},
    {"daylightBagMarks", "Show Bag Steward action badges in Daylight bags"},
    {"showBagAdvice", "Show advice on bag tooltips"},
    {"confirmDrop", "Confirm stack drops"},
    {"confirmSell", "Confirm selling a stack"},
    {"minimapButton", "Show minimap button (LibDBIcon)"},
}
local numberOptions = {
    {"minGain", "Minimum extra return (copper)", 1, 0, 1000000},
    {"relativeGain", "Minimum relative extra return (%)", 100, 0, 1000},
    {"defaultSaleRate", "Sale chance/listing without data (%)", 100, 1, 100},
    {"attempts", "Listings before vendor fallback (1-5)", 1, 1, 5},
    {"duration", "Duration: 1=2h, 2=8h, 3=24h", 1, 1, 3},
    {"ahCut", "Assumed AH cut (%)", 100, 0, 30},
    {"copperPerHour", "Time value (copper/hour; 0=level estimate)", 1, 0, 100000000},
    {"secondsPerListing", "Handling time per listing (seconds)", 1, 0, 600},
    {"deRealization", "DE materials realization allowance (%)", 100, 0, 100},
    {"depositFloor", "Fallback deposit floor (copper)", 1, 0, 100000},
    {"maxAge", "Fresh Auctionator price age (days)", 1, 0, 21},
}
local function makeRulePanel()
    local api=DaylightUI and DaylightUI.API
    local rows=math.ceil(#BS.keepRules/2)
    local height=130+rows*48
    local f=Window("BagStewardKeepRules","Bag Steward — Keep rules",860,height)
    f:SetPoint("CENTER")
    f:SetScale(math.min(1,(UIParent:GetWidth()-24)/860,(UIParent:GetHeight()-24)/height))
    Text(f,"GameFontHighlightSmall",20,-48,820,
        "Practical rescans your bags when a rule changes. Manual keeps stay until you remove them.")
    f.checks={}
    local function refresh()
        for key,control in pairs(f.checks) do
            local enabled=BS.KeepEnabled(key)
            if control.SetOn then control.SetOn(enabled) else control:SetChecked(enabled) end
        end
    end
    for index,spec in ipairs(BS.keepRules) do
        local key=spec[1]
        local x=16+math.floor((index-1)/rows)*418
        local y=-78-((index-1)%rows)*48
        local c=api and api.Switch and api.Switch(f)
        local native=c~=nil
        if not c then c=CreateFrame("CheckButton",nil,f,"UICheckButtonTemplate") end
        c:SetPoint("TOPLEFT",x,y+(native and 0 or 6))
        Text(f,"GameFontNormal",x+48,y,360,spec[2])
        Text(f,"GameFontHighlightSmall",x+48,y-18,363,spec[3])
        c:SetScript("OnClick",function()
            BS.db[key]=not BS.KeepEnabled(key)
            refresh()
            BS.Scan()
        end)
        f.checks[key]=c
    end
    f.reset=Button(f,"Reset Keep rules",168,18,42-height,function()
        for _,spec in ipairs(BS.keepRules) do BS.db[spec[1]]=BS.defaults[spec[1]] end
        refresh()
        BS.Scan()
    end)
    Button(f,"Done",104,735,42-height,function() f:Hide() end)
    f:HookScript("OnShow",refresh)
    return f
end

local function MakeOptions()
    local f = Window("BagStewardOptions", "Bag Steward — settings", 910, 655)
    local api=DaylightUI and DaylightUI.API
    BS.options = f
    f:SetPoint("CENTER")
    if UIParent:GetWidth() < 1000 then f:SetScale(math.max(0.6, UIParent:GetWidth()/1000)) end
    f.checks, f.edits = {}, {}
    for n, spec in ipairs(checkOptions) do
        local key, label = spec[1], spec[2]
        local c=api and api.Switch and api.Switch(f)
        local native=c~=nil
        if not c then c=CreateFrame("CheckButton",nil,f,"UICheckButtonTemplate") end
        c:SetPoint("TOPLEFT", 15, (native and -55 or -48)-(n-1)*26)
        c.label=Text(c,"GameFontHighlightSmall",native and 45 or 33,native and -2 or -10,340,label)
        c:SetScript("OnClick", function(self)
            if native then
                BS.db[key]=not BS.db[key]
                self.SetOn(BS.db[key])
            else BS.db[key]=self:GetChecked() and true or false end
            if key == "makeRoomHotkey" or key == "pauseRXPDiscard" then BS.TakeReviewBinding() end
            if key == "minimapButton" then BS.UpdateMinimap() end
            BS.Scan()
        end)
        f.checks[key] = c
    end
    f.keepRules=Button(f,"Keep rules",172,21,-345,function()
        if not BS.rulePanel then BS.rulePanel=makeRulePanel() end
        BS.rulePanel:Show()
    end)
    Text(f,"GameFontNormal",21,-385,355,"One evaluator for bag letters and loot guidance")
    f.evaluator=picker(f,355,{"practical","itemtree","legacy"},function(id)
        return (BS.providers[id] or {}).label or "Evaluator unavailable"
    end,BS.ConfiguredEvaluator,function(id) BS.SelectEvaluator(id);f.evaluator.refreshChoice() end)
    f.evaluator:SetPoint("TOPLEFT",21,-407)
    Text(f,"GameFontHighlight",21,-448,355,
        "Practical checks your bags and prices first. ItemTree adds context about upgrades, recipes and other uses.\n\nEnable Ctrl+D above, or bind Make room in Key Bindings. Drop uses the displayed stack. Keep changes the drop order. You can still drop any stack.\n\nReview all bags for kept items and more choices.")
    f.description = Text(f, "GameFontDisableSmall", 466, -603, 412,
        "Press Enter or click away to save. Market returns may vary.")
    for n, spec in ipairs(numberOptions) do
        local key, label, scale, lo, hi = unpack(spec)
        Text(f, "GameFontHighlightSmall", 422, -51-(n-1)*48, 365, label)
        local e=api and api.Input and api.Input(f,{height=23}) or CreateFrame("EditBox",nil,f,"InputBoxTemplate")
        e:SetSize(95, 23); e:SetPoint("TOPLEFT", 795, -46-(n-1)*48); e:SetAutoFocus(false)
        e:HookScript("OnEditFocusGained", function(self) self.dirty = true end)
        local function Save(self)
            if not self.dirty then return end
            local v = tonumber(self:GetText())
            if v then
                v = math.max(lo, math.min(hi, v))
                if key == "duration" or key == "attempts" then v = math.floor(v) end
                BS.db[key] = v/scale
            end
            self.dirty = false; self:SetText(tostring(BS.db[key]*scale)); BS.ClearPrices(); BS.Scan()
        end
        e:HookScript("OnEditFocusLost", Save)
        e:SetScript("OnEnterPressed", function(self) Save(self); self:ClearFocus() end)
        e:SetScript("OnEscapePressed", function(self) self.dirty=false; self:SetText(tostring(BS.db[key]*scale)); self:ClearFocus() end)
        f.edits[key] = {edit=e, scale=scale}
    end
    f:SetScript("OnShow", function()
        f.evaluator.refreshChoice()
        for key,c in pairs(f.checks) do
            if c.SetOn then c.SetOn(BS.db[key]) else c:SetChecked(BS.db[key]) end
        end
        for key, data in pairs(f.edits) do data.edit:SetText(tostring(BS.db[key]*data.scale)) end
    end)
    f:SetScript("OnHide", function()
        if BS.rulePanel then BS.rulePanel:Hide() end
        for _, data in pairs(f.edits) do data.edit:ClearFocus() end
    end)
    Button(f, "Bank Plan", 136, 178, -609, function() BS.OpenBankPlan() end)
    if BS.ShowProfiles then Button(f,"Profiles",120,329,-609,BS.ShowProfiles) end
    Button(f, "Restore defaults", 142, 21, -609, function()
        for k, v in pairs(BS.defaults) do BS.db[k]=v end
        f:Hide(); f:Show(); BS.UpdateMinimap(); BS.ClearPrices(); BS.Scan()
    end)
    -- A discoverable standard Options > AddOns entry as well as slash/LDB.
    local panel = CreateFrame("Frame")
    panel.name = "Bag Steward"
    Text(panel, "GameFontNormalLarge", 16, -16, 600, "Bag Steward")
    Text(panel, "GameFontHighlight", 16, -55, 600,
        "Stack-value discard advice, vendor and AH review.\n\nOpen the settings window to configure automatic context panels, Baganator marks and valuation assumptions.\n\n/bstew (review), /bstew options, /bstew refresh, /bstew status.")
    Button(panel, "Open Bag Steward settings", 230, 16, -190, function() BS.OpenOptions() end)
    Button(panel, "Bank Plan", 140, 16, -225, function() BS.OpenBankPlan() end)
    if BS.ShowProfiles then Button(panel,"Profiles",120,262,-190,BS.ShowProfiles) end
    if BS.ShowWhatsNew then Button(panel,"What's New",120,168,-225,BS.ShowWhatsNew) end
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "Bag Steward")
        Settings.RegisterAddOnCategory(category); BS.settingsCategory = category
    elseif InterfaceOptions_AddCategory then InterfaceOptions_AddCategory(panel) end
end

BS.BankWidgets = {Text=Text, Button=Button, Window=Window}

function BS.OpenOptions()
    if BS.options then BS.options:Show(); focusBagWindow(BS.options) end
end

function BS.UpdateLoot()
    if BS.RefreshGuidance then BS.RefreshGuidance() end
end
function BS.CreateUI()
    MakeReview(); MakeOptions(); BS.CreateGuidance()
end

BS.GuidanceWindow, BS.GuidanceText, BS.GuidanceButton = Window, Text, Button
