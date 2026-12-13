local _, BS = ...
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and type(value) == "number" and value == value and value >= 0 and value < 1e13 then return value end
end

local function TSM(source, key)
    if TSM_API and TSM_API.GetCustomPriceValue then
        -- Public API requires a TSM i:... string, not a hyperlink/item:... string.
        local ok, itemString
        if TSM_API.ToItemString then ok, itemString = pcall(TSM_API.ToItemString, key) end
        if ok and itemString then return Call(TSM_API.GetCustomPriceValue, source, itemString) end
    end
end
local function Positive(value) if value and value > 0 then return value end end

function BS.ClearPrices()
    BS.priceCache = {}
end

function BS.GetQuote(item)
    BS.priceCache = BS.priceCache or {}
    local key = item.link or ("item:" .. item.id)
    local now = GetTime()
    local cached = BS.priceCache[key]
    if not cached or now - cached.time > 30 or cached.itemLoaded ~= item.loaded then
        local q = {time = now, itemLoaded = item.loaded}
        local api = Auctionator and Auctionator.API and Auctionator.API.v1
        local ap = api and Call(api.GetAuctionPriceByItemLink, "BagSteward", key)
        local age = api and Call(api.GetAuctionAgeByItemLink, "BagSteward", key)
        local recent, market = Positive(TSM("DBRecent", key)), Positive(TSM("DBMarket", key))
        local reference = Positive(TSM("DBRegionSaleAvg", key)) or Positive(TSM("DBHistorical", key))
        if ap and ap > 0 and age and age <= BS.db.maxAge then
            q.ah, q.source, q.age, q.confidence = ap, "Auctionator", age, 1
        elseif recent or market then
            q.ah, q.source, q.confidence = recent or market, recent and "TSM DBRecent" or "TSM DBMarket", 0.8
        elseif ap and ap > 0 then
            q.ah, q.source, q.age, q.confidence = ap, "Auctionator (old/unknown age)", age, 0.6
        elseif reference and reference > 0 then
            q.ah, q.source, q.confidence = reference, "TSM regional/historical fallback", 0.6
        end
        -- Low-level green listings can be fanciful. Keep the raw quote visible
        -- and cap only its modeled value against a historical reference.
        if q.ah and reference and reference > 0 and q.ah > reference * 2 then
            q.rawAH, q.ah, q.capped = q.ah, reference * 2, true
        end
        q.saleRate = TSM("DBRegionSaleRate", key)
        if q.saleRate and q.saleRate > 1 then q.saleRate = nil end
        if item.gear then
            local de = api and Call(api.GetDisenchantPriceByItemLink, "BagSteward", key)
            q.de = de or TSM("destroy", key)
            q.deSource = de and "Auctionator expected materials" or (q.de and "TSM destroy (gear)")
        end
        BS.priceCache[key] = q
        cached = q
    end
    local q = BS.Copy(cached)
    -- A deposit is slot/count specific: do NOT cache it by item link.
    if item.bag~=nil and item.slot~=nil and not item.bound and BS.atAH and C_AuctionHouse and ItemLocation then
        local location = ItemLocation:CreateFromBagAndSlot(item.bag, item.slot)
        local commodity = C_AuctionHouse.GetItemCommodityStatus and
            Call(C_AuctionHouse.GetItemCommodityStatus, location)
        if Enum and Enum.ItemCommodityStatus and commodity == Enum.ItemCommodityStatus.Commodity then
            q.deposit = Call(C_AuctionHouse.CalculateCommodityDeposit, item.id, BS.db.duration, item.count)
        else
            q.deposit = Call(C_AuctionHouse.CalculateItemDeposit, location, BS.db.duration, item.count)
        end
    end
    return q
end
