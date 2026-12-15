--[[ Carpenter - Auction Price ]]
-- Remembers what an item goes for at the auction house and adds it to the
-- item's tooltip, below the game's Sell Price. It never searches by itself:
--   Retail, Forever: the game lists an item's auctions when the player puts it
--     up for sale or opens it to buy. The lowest price listed is remembered, or
--     the player's own when they post something nobody else sells.
--   Classic: the old auction house lists nothing while selling, so there it's
--     the price the player posts at, or pays as a buyout.
local _, ns = ...
local L = (ns and ns.L) or (Carpenter and Carpenter.L) or {}

local FEATURE_KEY = "auctionPriceEnabled"
local client = Carpenter.Client or {}
local ReadableString = Carpenter.Secret.ReadableString
local ReadableNumber = Carpenter.Secret.ReadableNumber

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant

local CLASS_WEAPON, CLASS_ARMOR = 2, 4

local eventFrame = CreateFrame("Frame")

local function IsEnabled()
    return Carpenter:IsEnabled(FEATURE_KEY)
end

-- =========================
-- Remembered prices
-- =========================
-- Forever has no lasting realms: GetRealmName names whichever server the
-- player landed on, or nothing. Its auction houses are shared by ruleset.
local function GetForeverRuleset()
    local rules = Enum and Enum.GameRule or {}
    local function IsActive(rule)
        return rule ~= nil and C_GameRules and C_GameRules.IsGameRuleActive(rule) == true
    end
    if IsActive(rules.HardcoreRuleset) then return "HC" end
    return (IsActive(rules.RPRuleset) and "RP" or "") .. (IsActive(rules.PvPRuleset) and "PvP" or "PvE")
end

-- The players who share an auction house. Only Retail's serves both factions.
local function GetMarket()
    if client.isRetail then return GetRealmName() end
    local place = client.isForever and GetForeverRuleset() or GetRealmName()
    return place .. " " .. (UnitFactionGroup("player") or "")
end

local function GetPrices(create)
    local market = GetMarket()
    local saved = CarpenterDB.auctionPrices
    if type(saved) ~= "table" then
        if not create then return nil end
        saved = {}
        CarpenterDB.auctionPrices = saved
    end
    if create and not saved[market] then saved[market] = {} end
    return saved[market]
end

local function Remember(key, price)
    if key and price and price > 0 then
        GetPrices(true)[key] = math.floor(price + 0.5)
    end
end

-- What a price is remembered under: the item's ID, and for weapons and armor
-- also the name, since "of the Bear" and "of the Owl" share an ID but not a
-- price. Retail sells the same item at many item levels, so it adds that too.
local function GetKey(itemID, name, link)
    itemID = tonumber(itemID)
    if not itemID then return nil end
    local _, _, _, _, _, classID = GetItemInfoInstant(itemID)
    if classID ~= CLASS_WEAPON and classID ~= CLASS_ARMOR then return itemID end
    if not name or name == "" then return nil end
    if client.isRetail then
        local level = link and C_Item.GetDetailedItemLevelInfo(link)
        return level and (itemID .. ":" .. level .. ":" .. name) or nil
    end
    return itemID .. ":" .. name
end

local function GetKeyFromLink(link)
    if not link then return nil end
    return GetKey(link:match("item:(%d+)"), link:match("|h%[(.-)%]|h"), link)
end

-- =========================
-- Retail and Forever: the listed auctions
-- =========================
-- The prices in the list read last, by key.
local lastListing = {}

-- getAuction(index) returns an auction's key and its price for one item, which
-- is nil for one that only takes bids.
local function ReadListing(count, hasAll, getAuction)
    local lowest, previous, byPrice = {}, 0, true
    for index = 1, count do
        local key, price = getAuction(index)
        if key and price and price > 0 then
            if price < previous then byPrice = false end
            previous = price
            lowest[key] = math.min(price, lowest[key] or price)
        end
    end

    lastListing = {}
    -- Long lists load in parts. Sorted any other way than from the lowest
    -- price up, the lowest may still be missing.
    if not byPrice and not hasAll then return end
    lastListing = lowest
    for key, price in pairs(lowest) do
        Remember(key, price)
    end
end

local function ReadCommodities(itemID)
    ReadListing(
        C_AuctionHouse.GetNumCommoditySearchResults(itemID),
        C_AuctionHouse.HasFullCommoditySearchResults(itemID),
        function(index)
            local auction = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, index)
            return itemID, auction and auction.unitPrice
        end)
end

local function ReadItems(itemKey)
    ReadListing(
        C_AuctionHouse.GetNumItemSearchResults(itemKey),
        C_AuctionHouse.HasFullItemSearchResults(itemKey),
        function(index)
            local auction = C_AuctionHouse.GetItemSearchResultInfo(itemKey, index)
            if not auction then return nil end
            if auction.itemLink then
                return GetKeyFromLink(auction.itemLink), auction.buyoutAmount
            end
            return GetKey(itemKey.itemID), auction.buyoutAmount
        end)
end

local function OnPosted(itemLocation, price)
    if not IsEnabled() or not price or not itemLocation then return end
    if not C_Item.DoesItemExist(itemLocation) then return end
    local key = GetKeyFromLink(C_Item.GetItemLink(itemLocation))
    -- With others selling it too, the lowest of them is the price.
    if key and not lastListing[key] then
        Remember(key, price)
    end
end

-- =========================
-- Classic: what the player posts at and pays
-- =========================
-- The item in the sell slot. Posting may empty the slot before the hook runs,
-- so the last one stays.
local sellKey

local function ReadSellSlot()
    local name, _, _, _, _, _, _, _, _, itemID = GetAuctionSellItemInfo()
    if name and itemID then
        sellKey = GetKey(itemID, name)
    end
end

local function OnClassicPosted(_, buyout, _, stackSize)
    if IsEnabled() and buyout then
        Remember(sellKey, buyout / math.max(stackSize or 1, 1))
    end
end

local function OnClassicBid(listType, index, bid)
    if not IsEnabled() then return end
    local _, _, count, _, _, _, _, _, _, buyout = GetAuctionItemInfo(listType, index)
    if buyout and buyout > 0 and bid and bid >= buyout then
        Remember(GetKeyFromLink(GetAuctionItemLink(listType, index)), buyout / math.max(count or 1, 1))
    end
end

-- =========================
-- Tooltip
-- =========================
-- The coins as the tooltip's own Sell Price draws them (MoneyFormatter.lua,
-- GameTooltipMoneyFormat). The game's formatter keeps settings it reads in a
-- cache, which must not be filled from here, so it isn't called.
local function FormatPrice(money)
    local useLetters = GetCVarBool("colorblindMode")
    local parts = {}
    local function Add(amount, coin, letter)
        if amount == 0 then return end
        parts[#parts + 1] = BreakUpLargeNumbers(amount)
            .. (useLetters and letter or "|A:coin-" .. coin .. ":14:14:2:0|a")
    end
    Add(math.floor(money / 10000), "gold", GOLD_AMOUNT_SYMBOL)
    Add(math.floor(money / 100) % 100, "silver", SILVER_AMOUNT_SYMBOL)
    Add(money % 100, "copper", COPPER_AMOUNT_SYMBOL)
    return table.concat(parts, " ")
end

-- The Sell Price in a tooltip is for the whole stack, so the auction price is
-- too. The stack's size shows in that price; an item vendors don't buy has
-- none, and then the bag slot knows.
local function GetStackSize(link, sellPrice, bag, slot)
    local _, _, _, _, _, _, _, _, _, _, vendorPrice = GetItemInfo(link)
    if sellPrice and vendorPrice and vendorPrice > 0 then
        return math.max(1, math.floor(sellPrice / vendorPrice + 0.5))
    end
    local info = bag and slot and C_Container and C_Container.GetContainerItemInfo(bag, slot)
    return info and info.stackCount or 1
end

local function AddPriceLine(tooltip, link, sellPrice, bag, slot)
    local prices = GetPrices()
    local key = prices and GetKeyFromLink(link)
    local price = key and prices[key]
    if not price then return false end
    local text = FormatPrice(price * GetStackSize(link, sellPrice, bag, slot))
    tooltip:AddLine(string.format(L.AUCTION_PRICE_LINE or "Auction Price: %s", text), 1, 1, 1)
    return true
end

local function OnItemTooltip(tooltip, data)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if not IsEnabled() or not data then return end

    -- The order the game itself looks in (TooltipUtil.GetDisplayedItem).
    local guid = ReadableString(data.guid)
    local link = ReadableString(guid and C_Item.GetItemLinkByGUID(guid) or data.hyperlink)
    if not link then return end

    local sellPrice
    for _, line in ipairs(data.lines or {}) do
        if ReadableNumber(line.type) == Enum.TooltipDataLineType.SellPrice then
            sellPrice = ReadableNumber(line.price)
        end
    end

    local info = tooltip.GetProcessingTooltipInfo and tooltip:GetProcessingTooltipInfo()
    local bagArgs = info and info.getterName == "GetBagItem" and info.getterArgs or {}
    AddPriceLine(tooltip, link, sellPrice, bagArgs[1], bagArgs[2])
end

-- Classic's tooltips don't go through TooltipDataProcessor, even on TBC where
-- it exists. OnTooltipSetItem runs twice for recipes, so the line goes in after
-- the calls that fill a tooltip.
local CLASSIC_SETTERS = {
    "SetBagItem", "SetInventoryItem", "SetHyperlink", "SetItemByID", "SetItemByGUID",
    "SetAuctionItem", "SetAuctionSellItem", "SetMerchantItem", "SetBuybackItem",
    "SetLootItem", "SetLootRollItem", "SetInboxItem", "SetSendMailItem", "SetGuildBankItem",
    "SetTradeSkillItem", "SetCraftItem", "SetQuestItem", "SetQuestLogItem",
    "SetTradePlayerItem", "SetTradeTargetItem",
}

local function HookClassicTooltip(tooltip)
    if not tooltip then return end

    local sellPrice
    tooltip:HookScript("OnTooltipCleared", function() sellPrice = nil end)
    tooltip:HookScript("OnTooltipAddMoney", function(_, cost) sellPrice = cost end)

    for _, setter in ipairs(CLASSIC_SETTERS) do
        Carpenter:SafeHook(tooltip, setter, function(self, bag, slot)
            -- Clicking a chat link again closes its tooltip.
            if not IsEnabled() or not self:IsShown() then return end
            local _, link = self:GetItem()
            if not link then return end
            if setter ~= "SetBagItem" then bag, slot = nil, nil end
            if AddPriceLine(self, link, sellPrice, bag, slot) then
                self:Show()
            end
        end)
    end
end

-- =========================
-- Feature
-- =========================
local EVENTS = client.isMainline and {
    COMMODITY_SEARCH_RESULTS_UPDATED = ReadCommodities,
    COMMODITY_SEARCH_RESULTS_ADDED = ReadCommodities,
    ITEM_SEARCH_RESULTS_UPDATED = ReadItems,
    ITEM_SEARCH_RESULTS_ADDED = ReadItems,
} or {
    NEW_AUCTION_UPDATE = ReadSellSlot,
}

eventFrame:SetScript("OnEvent", function(_, event, ...)
    EVENTS[event](...)
end)

local installed = false
local function Install()
    if installed then return end
    installed = true

    if client.isMainline then
        Carpenter:SafeHook(C_AuctionHouse, "PostCommodity", function(itemLocation, _, _, unitPrice)
            OnPosted(itemLocation, unitPrice)
        end)
        Carpenter:SafeHook(C_AuctionHouse, "PostItem", function(itemLocation, _, _, _, buyout)
            OnPosted(itemLocation, buyout)
        end)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
    else
        Carpenter:SafeHook("PostAuction", OnClassicPosted)
        Carpenter:SafeHook("PlaceAuctionBid", OnClassicBid)
        HookClassicTooltip(GameTooltip)
        HookClassicTooltip(ItemRefTooltip)
    end
end

local feature = {}

function feature:Enable()
    Install()
    for event in pairs(EVENTS) do
        Carpenter:SafeRegisterEvent(eventFrame, event)
    end
end

function feature:Disable()
    eventFrame:UnregisterAllEvents()
end

Carpenter:RegisterFeature(FEATURE_KEY, feature)
