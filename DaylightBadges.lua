local _, BS = ...
local bags
local active = false
local companionYielded = false

-- The compatibility release calls this before its ADDON_LOADED event.
function BS.UseDaylightBadges()
    companionYielded = true
end

local colors = {
    K = { 0.55, 0.95, 0.55 },
    V = { 1, 0.82, 0.25 },
    A = { 0.40, 0.86, 1 },
    B = { 0.78, 0.64, 1 },
    D = { 0.88, 0.45, 1 },
    X = { 1, 0.50, 0.35 },
    M = { 1, 1, 1 },
}

-- Daylight calls this painter on every slot fill and when ItemTree revises a
-- verdict. Its Facts reader supplies the same cached result and excludes alts.
-- Hooking the dot here also covers the bank and slots recycled for other items.
local badges = setmetatable({}, { __mode = "k" })
local records = setmetatable({}, { __mode = "k" })
local function paint(button, info, bag)
    if not active then return end
    local parts = bags.Items.Parts(button)
    if not parts then return end
    records[button] = {info = info, bag = bag}
    -- Daylight also accepts Bag Steward's Baganator corner widget. This
    -- renderer owns the route letter on these slots. Real Baganator is
    -- unaffected, and its account-wide badge preference stays enabled.
    local plugins = bags.Plugins
    local duplicate = plugins and plugins.Widget and plugins.Widget(button, "bagsteward_route")
    if duplicate then duplicate:Hide() end
    local letter,split
    local showBadges = not BS.db or BS.db.daylightBagMarks ~= false
    if showBadges and info and not bags.Saved.Is(bag)
        and bags.Setting("itemTreeMarks") ~= false then
        local facts = bags.ItemTree.Facts(info.itemID, info.hyperlink, bag)
        letter,split = BS.BadgeLetter(facts, info, bag, button:GetID(), true)
    end

    -- Only the built-in ItemTree dot is replaced. Its separate protection in
    -- Daylight's junk seller and other plugins' corner widgets use other paths.
    if showBadges then
        if parts.itDot then parts.itDot:Hide() end
        if parts.itGlow then parts.itGlow:Hide() end
    elseif parts.itOn and parts.itDot then
        -- Daylight skips Show when the cached verdict has not changed.
        parts.itDot:Show()
        if parts.itGlow then parts.itGlow:Show() end
    end
    local badge = badges[button]
    if not colors[letter] then
        if badge then badge:Hide() end
        return
    end
    if not badge then
        badge = CreateFrame("Frame", nil, button)
        badges[button] = badge
        badge:SetSize(13, 13)
        badge:SetFrameLevel(button:GetFrameLevel() + 3)
        badge:EnableMouse(false)
        local back = badge:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.035, 0.045, 0.055, 0.9)
        badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badge.text:SetPoint("CENTER", badge, "CENTER")
        badge.text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    end
    local occupied = (parts.lock and parts.lock:IsShown()) or (parts.set and parts.set:IsShown()) or false
    if badge.occupied ~= occupied then
        badge.occupied = occupied
        badge:ClearAllPoints()
        if occupied then
            badge:SetPoint("RIGHT", button, "RIGHT", -2, 0)
        else
            badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
        end
    end
    local manual = BS.char and BS.char.ignored and BS.char.ignored[info.itemID]
    local symbol = BS.BadgeSymbol(letter,manual)..(split and "+" or "")
    if badge.symbol ~= symbol then
        badge.symbol = symbol
        badge.text:SetText(symbol)
        badge:SetWidth(math.max(13, math.ceil(badge.text:GetStringWidth()) + 4))
        badge.text:SetTextColor(unpack(colors[letter]))
    end
    badge:Show()
end
local function refreshVisible()
    if not active then return end
    for button, record in pairs(records) do
        if button:IsShown() then bags.ItemTree.Paint(button, record.info, record.bag) end
    end
end

local function selectRenderer()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not companionYielded and loaded and loaded("DaylightItemTreeKVA") then
        if active then
            active = false
            for _, badge in pairs(badges) do badge:Hide() end
            bags.ItemTree.Refresh()
        end
        return
    end
    if active then return end
    local mod = DaylightUI and DaylightUI.GetModule and DaylightUI:GetModule("Bags")
    local host = mod and mod.ns
    if not (host and host.ItemTree and host.ItemTree.Paint and host.ItemTree.Refresh and host.ItemTree.Facts
        and host.Items and host.Items.Parts and host.Setting and host.Saved and host.Saved.Is) then return end

    bags = host
    active = true
    hooksecurefunc(bags.ItemTree, "Paint", paint)
    if bags.Plugins and bags.Plugins.Paint then hooksecurefunc(bags.Plugins, "Paint", paint) end
    BS.OnDecisionsChanged(refreshVisible)
    bags.ItemTree.Refresh()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" or (IsLoggedIn() and
        (name == "BagSteward" or name == "DaylightUI_Bags" or name == "DaylightItemTreeKVA")) then
        selectRenderer()
    end
end)
