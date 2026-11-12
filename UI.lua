local _, BS = ...
local rowHeight, pageSize, maxRows = 29, 7, 12
local filters = {"All", "Vendor", "AH", "DE", "Keep", "Review"}
local function Text(parent, font, x, y, width, text)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    t:SetPoint("TOPLEFT", x, y); if width then t:SetWidth(width) end
    t:SetJustifyH("LEFT"); t:SetText(text or "")
    return t
end
local function Button(parent, text, width, x, y, fn)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24); b:SetPoint("TOPLEFT", x, y); b:SetText(text); b:SetScript("OnClick", fn)
    return b
end
local function Window(name, title, width, height)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true)
    f:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
        insets = {left = 4, right = 4, top = 4, bottom = 4}})
    f:SetBackdropColor(0.06, 0.07, 0.09, 0.98)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self == BS.review then
            local p, _, rp, x, y = self:GetPoint()
            BS.char.position = {p, rp, x, y}
        end
    end)
    f.title=Text(f, "GameFontNormalLarge", 18, -15, width-65, title)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetScript("OnClick", function() f:Hide() end)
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
    t:Show()
end

function BS.DetailText(row)
    if not row then return "" end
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
    t:AddLine(" ")
    t:AddDoubleLine("Vendor, whole stack", BS.Money(row.vendor))
    t:AddDoubleLine("AH quote / unit", BS.Money(q.rawAH or q.ah))
    t:AddDoubleLine("AH expected net / stack", BS.Money(row.ah))
    if q.ah then
        t:AddLine("Source: " .. (q.source or "?"), 0.65, 0.8, 1, true)
        t:AddLine("Price age: " .. (q.age and string.format("%.1f days", q.age) or "unknown"), 0.8, 0.8, 0.8)
        if q.capped then t:AddLine("Model capped quote to 2x historical/regional reference.", 1, 0.75, 0.3, true) end
    end
    if row.ah then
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
    t:AddDoubleLine("Extra return required over next route", BS.Money(row.threshold))
    t:AddDoubleLine("Time value", BS.Money(row.hourValue) .. "/hour" .. (BS.db.copperPerHour == 0 and " (level estimate)" or ""))
    t:AddDoubleLine("Full-bag holding cost", BS.Money(row.holdingCost))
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

function BS.ShowDetails(row)
    if not row then return end
    GameTooltip:Hide()
    local f=BS.details
    if not f then
        f=Window("BagStewardDetails","Bag Steward — item details",470,450)
        BS.details=f
        f:SetPoint("CENTER",UIParent,"CENTER")
        f:SetScale(math.max(.55,math.min(1,(UIParent:GetWidth()-40)/470,(UIParent:GetHeight()-40)/450)))
        f.scroll=CreateFrame("ScrollFrame",nil,f,"UIPanelScrollFrameTemplate")
        f.scroll:SetPoint("TOPLEFT",18,-44)
        f.scroll:SetPoint("BOTTOMRIGHT",-34,44)
        f.content=CreateFrame("Frame",nil,f.scroll)
        f.content:SetSize(400,1)
        f.body=Text(f.content,"GameFontHighlight",0,0,400,"")
        f.body:SetSpacing(3)
        f.scroll:SetScrollChild(f.content)
        Text(f,"GameFontDisableSmall",18,-422,434,"Reopen this panel to refresh the appraisal.")
    end
    f.snapshot=BS.Copy(row)
    f.body:SetText(BS.DetailText(f.snapshot))
    f.content:SetHeight(math.max(1,f.body:GetStringHeight()+12))
    f.scroll:SetVerticalScroll(0)
    f:Show();f:Raise()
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

function BS.VisibleRows()
    local rows = {}
    for _, row in ipairs(BS.rows) do
        if BS.filter == "All" or row.verdict == BS.filter then rows[#rows+1] = row end
    end
    -- Keep filter also includes ignores whose items are not currently in bags.
    if BS.filter == "Keep" then
        local present = {}
        for _, row in ipairs(rows) do present[row.item.id] = true end
        for id, name in pairs(BS.char.ignored) do
            if not present[id] then
                rows[#rows+1] = {item = {id=id, name=type(name)=="string" and name or ("Item "..id),
                    count=0, bag=-1, slot=id}, quote={}, verdict="Keep", ignored=true, absent=true,
                    reason="Marked Keep; not currently in your bags.", loss=0}
            end
        end
    end
    local first = BS.reviewContext == "ah" and "AH" or BS.reviewContext == "vendor" and "Vendor"
    table.sort(rows, function(a, b)
        if first and (a.verdict == first) ~= (b.verdict == first) then return a.verdict == first end
        if a.verdict ~= b.verdict then return a.verdict < b.verdict end
        if a.loss ~= b.loss then return a.loss > b.loss end
        return (a.item.name or "") < (b.item.name or "")
    end)
    return rows
end

local function FilterLabel(filter)
    return filter=="Keep" and "Kept items" or filter
end
local function Value(row)
    if row.verdict=="AH" then return row.ah end
    if row.verdict=="DE" then return row.de end
    return row.vendor
end
function BS.SetReviewFilter(filter)
    local valid=false
    for _,value in ipairs(filters) do if value==filter then valid=true end end
    if not valid then return end
    BS.filter,BS.page=filter,1
    BS.selected,BS.absentSelected,BS.notice=nil,nil,nil
    BS.UpdateReview()
end
function BS.SearchItem(row)
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    if not row or row.absent or not BS.atAH or not api or not api.MultiSearchExact then
        BS.Print("Open the auction house with Auctionator enabled to search."); return
    end
    local ok,err=pcall(api.MultiSearchExact,"BagSteward",{row.item.name})
    if not ok then BS.Print("Auctionator search unavailable: "..tostring(err)) end
end
function BS.GetItemActions(row)
    if not row then return {} end
    -- Menu callbacks retain the named stack, not the recycled row button.
    local snap=BS.Copy(row)
    local manual=BS.char.ignored[snap.item.id]~=nil
    local protected=BS.IsProtected(snap)
    local actionable=not snap.absent and not manual and not protected
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    return {
        details={label="Details",enabled=true,run=function()BS.ShowDetails(snap)end},
        keep={label=manual and "Stop keeping" or "Keep item",enabled=not protected or manual,
            run=function()BS.SetIgnored(snap,not manual)end},
        sell={label="Sell stack",enabled=actionable and BS.atVendor==true and (snap.vendor or 0)>0,
            run=function()BS.RequestAction(snap,true)end},
        drop={label="Drop stack",enabled=actionable,
            run=function()BS.RequestAction(snap,false)end},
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
        for _,id in ipairs({"details","keep","sell","drop","search"}) do
            local action=actions[id]
            root:CreateButton(action.label,action.run):SetEnabled(not not action.enabled)
        end
    end)
end
function BS.ShowTools(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then BS.OpenOptions();return end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(owner,function(_,root)
        root:CreateTitle("Bag Steward")
        root:CreateButton("Refresh prices",function()BS.ClearPrices();BS.Scan()end)
        root:CreateButton("Settings",function()BS.OpenOptions()end)
        root:CreateTitle("Mouse controls")
        root:CreateTitle("Ctrl-left: sell at vendor")
        root:CreateTitle("Ctrl-right: keep / Shift-left: drop")
        root:CreateTitle("Right-click a row for all actions")
    end)
end
function BS.UpdateReview()
    local f=BS.review
    if not f or not f:IsShown() then return end
    local rows=BS.VisibleRows()
    local pages=math.max(1,math.ceil(#rows/pageSize))
    BS.page=math.max(1,math.min(BS.page or 1,pages))
    f.status:SetText(string.format("%d/%d stacks",#rows,#BS.rows))
    f.filterDropdown:GenerateMenu()
    f.pager:SetText(string.format("Page %d / %d",BS.page,pages))
    local selected=Selected()
    local wide=BS.char.expandedReview
    for n,line in ipairs(f.lines) do
        local row=n<=pageSize and rows[(BS.page-1)*pageSize+n] or nil
        line.row=row
        if row then
            line:Show()
            line.icon:SetTexture(row.item.icon or 134400)
            line.name:SetText((row.item.name or "?").." |cffaaaaaax"..row.item.count.."|r")
            line.verdict:SetText(BS.Color(row.verdict,row.verdict))
            line.badge.label:SetText(BS.Color(BS.marks[row.verdict],row.verdict))
            line.vendor:SetText(BS.Money(wide and row.vendor or Value(row)))
            line.ah:SetText(BS.Money(row.ah));line.de:SetText(BS.Money(row.de))
            line.reason:SetText(row.reason)
            local chosen=selected==row or (BS.absentSelected==row.item.id and row.absent)
            line.highlight:SetColorTexture(.2,.4,.6,chosen and .5 or .04)
        else line:Hide() end
    end
    f.footer:SetText(BS.notice or
        "Ctrl-left: sell · Ctrl-right: keep · Shift-left: drop\nRight-click: actions · Wheel: page")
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
    f:SetSize(width,height)
    f:SetScale(math.max(.55,math.min(1,(UIParent:GetWidth()-40)/width,(UIParent:GetHeight()-40)/height)))
    f.title:SetText("Bag Steward");f.title:SetWidth(width-170)
    Place(f.expand,width-142,-13,100);f.expand:SetText(wide and "Compact" or "Expand")
    Place(f.filterDropdown,18,-43,150)
    Place(f.status,180,-51,width-250);f.status:SetWordWrap(false)
    Place(f.tools,width-62,-43,44)
    Place(f.headers.name,51,-79,wide and 260 or 236)
    Place(f.headers.route,322,-79,75)
    Place(f.headers.vendor,wide and 402 or 296,-79,wide and 115 or 116)
    f.headers.vendor:SetText(wide and "Vendor / stack" or "Value / stack")
    for _,key in ipairs({"route","ah","de","reason"}) do
        if wide then f.headers[key]:Show() else f.headers[key]:Hide() end
    end
    for _,key in ipairs({"ah","de","reason"}) do
        local x=key=="ah" and 527 or key=="de" and 664 or 800
        Place(f.headers[key],x,-79,key=="reason" and 175 or 125)
    end
    for n,line in ipairs(f.lines) do
        Place(line,18,-95-(n-1)*(wide and 29 or 26),width-36)
        line:SetHeight(wide and 28 or 25)
        Place(line.name,33,-8,wide and 260 or 236)
        Place(line.verdict,304,-8,75)
        Place(line.vendor,wide and 384 or 278,-8,wide and 120 or 116)
        for _,key in ipairs({"verdict","ah","de","reason"}) do
            if wide then line[key]:Show() else line[key]:Hide() end
        end
        if wide then line.badge:Hide() else line.badge:Show() end
    end
    local pagerY=wide and -450 or -284
    Place(f.prev,18,pagerY,30);Place(f.pager,62,pagerY-7,width-130)
    Place(f.next,width-48,pagerY,30)
    Place(f.footer,18,wide and -485 or -318,width-36);f.footer:SetHeight(26)
    BS.UpdateReview()
end
function BS.OpenReview(context,auto)
    if not BS.review then return end
    BS.reviewContext,BS.autoOpened,BS.page=context or "manual",auto,1
    BS.filter=context=="vendor" and "Vendor" or context=="ah" and "AH" or "All"
    BS.selected,BS.absentSelected,BS.notice=nil,nil,nil
    BS.review:Show();BS.UpdateReview()
end
function BS.ToggleReview()
    if BS.review:IsShown() then BS.review:Hide()
    else BS.OpenReview(BS.atAH and "ah" or BS.atVendor and "vendor" or "manual",false) end
end
function BS.CloseContext(context)
    if BS.review and BS.autoOpened and BS.reviewContext==context then BS.review:Hide() end
end
local function MakeReview()
    local f=Window("BagStewardReview","Bag Steward",430,350)
    BS.review=f;BS.filter="All";BS.ResetPosition()
    f.status=Text(f,"GameFontHighlightSmall",180,-51,180)
    f.filterDropdown=CreateFrame("DropdownButton",nil,f,"WowStyle1DropdownTemplate")
    f.filterDropdown:SetSize(150,24)
    f.filterDropdown:SetupMenu(function(_,root)
        for _,filter in ipairs(filters) do
            root:CreateRadio(FilterLabel(filter),function()return BS.filter==filter end,
                function()BS.SetReviewFilter(filter)end)
        end
    end)
    f.tools=Button(f,"...",44,368,-43,function(self)BS.ShowTools(self)end)
    f.expand=Button(f,"Expand",100,288,-13,function()
        BS.char.expandedReview=not BS.char.expandedReview
        BS.selected,BS.absentSelected=nil,nil;BS.ApplyReviewLayout()
    end)
    f.headers={
        name=Text(f,"GameFontNormalSmall",51,-79,236,"Item / stack"),
        route=Text(f,"GameFontNormalSmall",322,-79,75,"Route"),
        vendor=Text(f,"GameFontNormalSmall",296,-79,116,"Value / stack"),
        ah=Text(f,"GameFontNormalSmall",527,-79,125,"AH net / stack"),
        de=Text(f,"GameFontNormalSmall",664,-79,125,"DE net / stack"),
        reason=Text(f,"GameFontNormalSmall",800,-79,175,"Reason (Details in menu)"),
    }
    f.headers.vendor:SetJustifyH("RIGHT")
    f.lines={}
    for n=1,maxRows do
        local b=CreateFrame("Button",nil,f)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b.highlight=b:CreateTexture(nil,"BACKGROUND");b.highlight:SetAllPoints()
        b.icon=b:CreateTexture(nil,"ARTWORK");b.icon:SetSize(23,23);b.icon:SetPoint("LEFT",3,0)
        b.name=Text(b,"GameFontHighlightSmall",33,-8,236)
        b.verdict=Text(b,"GameFontHighlightSmall",304,-8,75)
        b.vendor=Text(b,"GameFontHighlightSmall",278,-8,116);b.vendor:SetJustifyH("RIGHT")
        b.ah=Text(b,"GameFontHighlightSmall",509,-8,130)
        b.de=Text(b,"GameFontHighlightSmall",646,-8,130)
        b.reason=Text(b,"GameFontHighlightSmall",782,-8,175)
        for _,text in ipairs({b.name,b.verdict,b.vendor,b.ah,b.de,b.reason})do text:SetWordWrap(false)end
        b.badge=CreateFrame("Frame",nil,b);b.badge:SetSize(14,14)
        b.badge:SetPoint("TOPLEFT",b.icon,"TOPLEFT",-2,2)
        b.badge.bg=b.badge:CreateTexture(nil,"BACKGROUND");b.badge.bg:SetAllPoints()
        b.badge.bg:SetColorTexture(0,0,0,.9)
        b.badge.label=b.badge:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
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
    {"autoVendor", "Open review at a vendor"},
    {"autoAH", "Open review at the auction house"},
    {"lootHelper", "Attach helper to loot frame when bags are full"},
    {"bagMarks", "Show Baganator route letters (A/V/D/K/?)"},
    {"confirmDrop", "Confirm destroying a whole stack"},
    {"confirmSell", "Confirm selling a stack"},
    {"minimapButton", "Show minimap button (LibDBIcon)"},
    {"ignoreQuest", "Ignore quest items (protect from drop / sell)"},
    {"ignoreTools", "Ignore profession tools (protect from drop / sell)"},
}
local numberOptions = {
    {"minGain", "Minimum extra return (copper)", 1, 0, 1000000},
    {"relativeGain", "Minimum relative extra return (%)", 100, 0, 1000},
    {"defaultSaleRate", "Sale chance/listing without data (%)", 100, 1, 100},
    {"attempts", "Listings before vendor fallback (1-5)", 1, 1, 5},
    {"duration", "Duration: 1=12h, 2=24h, 3=48h", 1, 1, 3},
    {"ahCut", "Assumed AH cut (%)", 100, 0, 30},
    {"copperPerHour", "Time value (copper/hour; 0=level estimate)", 1, 0, 100000000},
    {"secondsPerListing", "Handling time per listing (seconds)", 1, 0, 600},
    {"deRealization", "DE materials realization allowance (%)", 100, 0, 100},
    {"depositFloor", "Fallback deposit floor (copper)", 1, 0, 100000},
    {"maxAge", "Fresh Auctionator price age (days)", 1, 0, 21},
}
local function MakeOptions()
    local f = Window("BagStewardOptions", "Bag Steward — settings", 910, 655)
    BS.options = f
    f:SetPoint("CENTER")
    if UIParent:GetWidth() < 1000 then f:SetScale(math.max(0.6, UIParent:GetWidth()/1000)) end
    f.checks, f.edits = {}, {}
    for n, spec in ipairs(checkOptions) do
        local key, label = spec[1], spec[2]
        local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        c:SetPoint("TOPLEFT", 15, -48-(n-1)*29)
        c.label = Text(c, "GameFontHighlightSmall", 33, -10, 340, label)
        c:SetScript("OnClick", function(self)
            BS.db[key] = self:GetChecked() and true or false
            if key == "minimapButton" then BS.UpdateMinimap() end
            BS.Scan()
        end)
        f.checks[key] = c
    end
    Text(f, "GameFontHighlight", 21, -330, 355,
        "Quest items and profession tools are protected by default, with separate checkboxes. Other types stay eligible.\n\nCtrl-right-click a row to keep all copies on this character. Use its right-click menu to Stop keeping. Filters are in the dropdown.\n\nAH net includes failed listings, time and bag pressure. DE needs an eligibility check.\n\nRows: left selects; right opens actions.\nLDB: left opens review; right opens settings.\nBoth: Ctrl-left sells at a vendor.\nCtrl-right keeps; Shift-left drops.\nSell/drop use your confirmation settings.")
    f.description = Text(f, "GameFontDisableSmall", 423, -603, 455,
        "Numbers save on Enter or focus loss. Defaults are conservative assumptions, not market guarantees.")
    for n, spec in ipairs(numberOptions) do
        local key, label, scale, lo, hi = unpack(spec)
        Text(f, "GameFontHighlightSmall", 422, -51-(n-1)*48, 365, label)
        local e = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        e:SetSize(95, 23); e:SetPoint("TOPLEFT", 795, -46-(n-1)*48); e:SetAutoFocus(false)
        e:SetScript("OnEditFocusGained", function(self) self.dirty = true end)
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
        e:SetScript("OnEditFocusLost", Save)
        e:SetScript("OnEnterPressed", function(self) Save(self); self:ClearFocus() end)
        e:SetScript("OnEscapePressed", function(self) self.dirty=false; self:SetText(tostring(BS.db[key]*scale)); self:ClearFocus() end)
        f.edits[key] = {edit=e, scale=scale}
    end
    f:SetScript("OnShow", function()
        for key, c in pairs(f.checks) do c:SetChecked(BS.db[key]) end
        for key, data in pairs(f.edits) do data.edit:SetText(tostring(BS.db[key]*data.scale)) end
    end)
    f:SetScript("OnHide", function()
        for _, data in pairs(f.edits) do data.edit:ClearFocus() end
    end)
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
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "Bag Steward")
        Settings.RegisterAddOnCategory(category); BS.settingsCategory = category
    elseif InterfaceOptions_AddCategory then InterfaceOptions_AddCategory(panel) end
end

function BS.OpenOptions()
    if BS.options then BS.options:Show(); BS.options:Raise() end
end

local function MakeLoot()
    local f = Window("BagStewardLootHelper", "Bags full — free a slot", 336, 141)
    -- This is a contextual strip, never a persistent launcher.
    f:SetFrameStrata("DIALOG")
    BS.loot = f
    f.label = Text(f, "GameFontHighlightSmall", 14, -45, 308)
    f.label:SetHeight(43); f.label:SetJustifyV("TOP")
    Button(f, "Drop", 88, 14, -101, function() BS.RequestAction(BS.ranked[1], false) end)
    Button(f, "Keep", 88, 109, -101, function() BS.SetIgnored(BS.ranked[1], true) end)
    Button(f, "Review", 110, 204, -101, function() BS.OpenReview("loot", false) end)
    f:SetScript("OnEnter", function() BS.Tooltip(BS.ranked[1], f) end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
function BS.UpdateLoot()
    local f = BS.loot
    if not f then return end
    if not BS.db.lootHelper or not BS.lootOpen or ((BS.free or 1) > 0 and not BS.inventoryFull) then f:Hide(); return end
    f:ClearAllPoints()
    if LootFrame then f:SetPoint("TOPLEFT", LootFrame, "BOTTOMLEFT", 0, -5)
    else f:SetPoint("CENTER", UIParent, "CENTER", -250, 80) end
    local row = BS.ranked[1]
    f.label:SetText(row and ((row.item.link or row.item.name) .. " x" .. row.count .. "\n" ..
        (row.unknown and "Value uncertain — review first" or ("Modeled stack loss: " .. BS.Money(row.loss))) ..
        (row.item.special and "\nSpecialty bag: may not free a general slot." or "")) or
        "Every carried item is ignored, or no stacks were found.")
    f:Show()
end
function BS.CreateUI()
    MakeReview(); MakeOptions(); MakeLoot()
end
