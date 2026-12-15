#!/usr/bin/env lua
-- Offline fixture checks for Auction Price: the price an item goes for at the
-- auction house is remembered when the player sells or buys it, and shows in
-- its tooltip for as many items as the game's Sell Price counts.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end
local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "auction-price")
local assertEqual, assertTrue = H.assertEqual, H.assertTrue

H.installCreateFrame()
H.installHooks()

-- =========================
-- Game state
-- =========================
local SCALE, DUST, CLOAK = 15415, 16204, 6667
-- itemID -> vendor price, class. Vendors don't buy enchanting dust.
local items = {
    [SCALE] = { vendor = 500, class = 7 },
    [DUST] = { vendor = 0, class = 7 },
    [CLOAK] = { vendor = 900, class = 4 },
}
local realm, faction, level = "CAMWOW EU5 Realm 2 PvP", "Horde", 30
local activeRules = {}
local colorblind = false

local function Link(itemID, name)
    return "|cnIQ2:|Hitem:" .. itemID .. "::::::::60:::::|h[" .. name .. "]|h|r"
end
local function IDOf(link) return tonumber(link) or tonumber(link:match("item:(%d+)")) end

C_Item = {
    GetItemInfo = function(link)
        local item = items[IDOf(link)]
        return "Name", link, 2, level, 1, "Type", "SubType", 20, "", 1, item.vendor, item.class
    end,
    GetItemInfoInstant = function(item)
        return IDOf(item), "Type", "SubType", "", 1, items[IDOf(item)].class, 0
    end,
    GetDetailedItemLevelInfo = function() return level end,
    GetItemLinkByGUID = function(guid) return guid:match("^Item%-(.*)$") end,
    DoesItemExist = function(location) return location.link ~= nil end,
    GetItemLink = function(location) return location.link end,
}
GetRealmName = function() return realm end
UnitFactionGroup = function() return faction end
C_GameRules = { IsGameRuleActive = function(rule) return activeRules[rule] == true end }
GetCVarBool = function(name) return name == "colorblindMode" and colorblind end
BreakUpLargeNumbers = function(value) return (tostring(value):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse()) end
GOLD_AMOUNT_SYMBOL, SILVER_AMOUNT_SYMBOL, COPPER_AMOUNT_SYMBOL = "g", "s", "c"

local bagStacks = {}
C_Container = {
    GetContainerItemInfo = function(bag, slot)
        local count = bagStacks[bag .. ":" .. slot]
        return count and { stackCount = count } or nil
    end,
}

Enum = {
    GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 },
    TooltipDataType = { Item = 0 },
    TooltipDataLineType = { None = 0, SellPrice = 11 },
}

-- The coins as the game draws them in a tooltip.
local function Coins(text)
    return (text:gsub("g", "|A:coin-gold:14:14:2:0|a"):gsub("s", "|A:coin-silver:14:14:2:0|a")
        :gsub("c$", "|A:coin-copper:14:14:2:0|a"))
end
local function Line(text) return "Auction Price: " .. Coins(text) end

-- =========================
-- Retail and Forever
-- =========================
-- What the auction house lists, as the search results return it.
local commodities, auctions, hasAll, postCall = {}, {}, true, nil
local itemPostCall

local function InstallModern(client)
    CarpenterDB = { auctionPriceEnabled = true }
    commodities, auctions, hasAll, itemPostCall = {}, {}, true, nil
    C_AuctionHouse = {
        GetNumCommoditySearchResults = function(itemID) return #(commodities[itemID] or {}) end,
        HasFullCommoditySearchResults = function() return hasAll end,
        GetCommoditySearchResultInfo = function(itemID, index) return commodities[itemID][index] end,
        GetNumItemSearchResults = function(key) return #(auctions[key.itemID] or {}) end,
        HasFullItemSearchResults = function() return hasAll end,
        GetItemSearchResultInfo = function(key, index) return auctions[key.itemID][index] end,
        PostCommodity = function() postCall = "commodity"; return false end,
        PostItem = function() postCall = "item"; return false end,
    }
    TooltipDataProcessor = { AddTooltipPostCall = function(kind, callback)
        assertEqual(kind, Enum.TooltipDataType.Item, "only item tooltips get the line")
        itemPostCall = callback
    end }
    GameTooltip, ItemRefTooltip = H.Frame(), H.Frame()
    H.carpenter({
        Client = client,
        IsEnabled = function(_, key) return CarpenterDB[key] == true end,
        RegisterFeature = H.captureFeature("auctionPriceEnabled"),
    })
    H.load("Modules/AuctionPrice.lua")
    H.features.auctionPriceEnabled:Enable()
    return H.createdFrames[#H.createdFrames]
end

local function Fire(frame, event, ...)
    if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
end

-- Shows an item's tooltip and returns the line Carpenter added.
local function Show(tooltip, data, info)
    local added
    tooltip.AddLine = function(_, text, r, g, b)
        assertTrue(not added, "the line goes in once")
        assertTrue(r == 1 and g == 1 and b == 1, "the line is white like the Sell Price")
        added = text
    end
    tooltip.GetProcessingTooltipInfo = function() return info end
    itemPostCall(tooltip, data)
    return added
end

local function SellLine(price) return { type = Enum.TooltipDataLineType.SellPrice, price = price } end

local frame = InstallModern({ isMainline = true, isForever = true })
activeRules = { [Enum.GameRule.PvPRuleset] = true }

local function ScaleTip(count, tooltip)
    return Show(tooltip or GameTooltip, {
        hyperlink = Link(SCALE, "Blue Dragonscale"),
        lines = { { type = 0 }, SellLine(500 * count) },
    })
end
assertEqual(ScaleTip(1), nil, "an item never seen at the auction house has no line")

-- Putting it up for sale lists what the others ask.
commodities[SCALE] = { { unitPrice = 1694 }, { unitPrice = 1695 }, { unitPrice = 23264 } }
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", SCALE)
assertEqual(ScaleTip(1), Line("16s 94c"), "the lowest listed price shows")
assertEqual(ScaleTip(3), Line("50s 82c"), "a stack shows the price of the whole stack, like the Sell Price")
assertEqual(ScaleTip(1, ItemRefTooltip), Line("16s 94c"), "a clicked chat link shows it too")
assertEqual(ScaleTip(1, H.Frame()), nil, "other tooltips are left alone")

-- A bag item's link comes from its GUID, as the game's own lookup does it.
assertEqual(Show(GameTooltip, { guid = "Item-" .. Link(SCALE, "Blue Dragonscale"), lines = { SellLine(500) } }),
    Line("16s 94c"), "an item known by its GUID is recognized")

-- Posting above the others doesn't raise the price; being alone sets it.
C_AuctionHouse.PostCommodity({ link = Link(SCALE, "Blue Dragonscale") }, 1, 5, 9999)
assertEqual(postCall, "commodity", "the post itself still goes through")
assertEqual(ScaleTip(1), Line("16s 94c"), "posting above the lowest price keeps the lowest")
commodities[SCALE] = {}
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", SCALE)
assertEqual(ScaleTip(1), Line("16s 94c"), "an empty list keeps the last price")
C_AuctionHouse.PostCommodity({ link = Link(SCALE, "Blue Dragonscale") }, 1, 5, 20000)
assertEqual(ScaleTip(1), Line("2g"), "posting what nobody else sells remembers the player's price")

-- Sorted from the highest price down, the first part of a long list misses
-- the lowest price.
commodities[SCALE] = { { unitPrice = 90000 }, { unitPrice = 80000 } }
hasAll = false
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", SCALE)
assertEqual(ScaleTip(1), Line("2g"), "an unfinished list sorted the other way is not trusted")
commodities[SCALE][3] = { unitPrice = 1500 }
hasAll = true
Fire(frame, "COMMODITY_SEARCH_RESULTS_ADDED", SCALE)
assertEqual(ScaleTip(1), Line("15s"), "once it is complete its lowest price counts")

-- Vendors don't buy dust, so there is no Sell Price to read the stack from.
commodities[DUST] = { { unitPrice = 12345678 } }
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", DUST)
bagStacks["5:3"] = 2
assertEqual(Show(GameTooltip, { hyperlink = Link(DUST, "Illusion Dust"), lines = {} },
    { getterName = "GetBagItem", getterArgs = { 5, 3, n = 2 } }),
    Line("2,469g 13s 56c"), "the bag slot gives the stack's size")
assertEqual(Show(GameTooltip, { hyperlink = Link(DUST, "Illusion Dust"), lines = {} },
    { getterName = "GetHyperlink", getterArgs = { "item" } }),
    Line("1,234g 56s 78c"), "elsewhere it is one item's price")
colorblind = true
assertEqual(Show(GameTooltip, { hyperlink = Link(DUST, "Illusion Dust"), lines = {} }),
    "Auction Price: 1,234g 56s 78c", "colorblind mode gets letters, like the Sell Price")
colorblind = false

-- The same cloak with another suffix is another price. A bid-only auction has
-- no price.
auctions[CLOAK] = {
    { itemLink = Link(CLOAK, "Cloak of the Bear"), buyoutAmount = 5000 },
    { itemLink = Link(CLOAK, "Cloak of the Owl"), buyoutAmount = 8000 },
    { itemLink = Link(CLOAK, "Cloak of the Bear"), buyoutAmount = 9000 },
    { itemLink = Link(CLOAK, "Cloak of the Whale") },
}
Fire(frame, "ITEM_SEARCH_RESULTS_UPDATED", { itemID = CLOAK, itemLevel = 0, itemSuffix = 0 })
local function CloakTip(name)
    return Show(GameTooltip, { hyperlink = Link(CLOAK, name), lines = { SellLine(700) } })
end
assertEqual(CloakTip("Cloak of the Bear"), Line("50s"), "the Bear cloak has its own lowest price")
assertEqual(CloakTip("Cloak of the Owl"), Line("80s"), "the Owl cloak has its own price")
assertEqual(CloakTip("Cloak of the Whale"), nil, "a bid-only auction sets no price")
C_AuctionHouse.PostItem({ link = Link(CLOAK, "Cloak of the Whale") }, 1, 1, 100, nil)
assertEqual(CloakTip("Cloak of the Whale"), nil, "posting without a buyout sets no price")
C_AuctionHouse.PostItem({ link = Link(CLOAK, "Cloak of the Whale") }, 1, 1, nil, 30000)
assertEqual(CloakTip("Cloak of the Whale"), Line("3g"), "posting the only one of its kind sets its price")

-- Forever names another realm on each login; the auction house stays the same.
realm = ""
assertEqual(ScaleTip(1), Line("15s"), "a changed realm name keeps the prices")
faction = "Alliance"
assertEqual(ScaleTip(1), nil, "the other faction has its own auction house")
faction, activeRules = "Horde", { [Enum.GameRule.PvPRuleset] = true, [Enum.GameRule.RPRuleset] = true }
assertEqual(ScaleTip(1), nil, "another ruleset has its own auction house")
activeRules = { [Enum.GameRule.PvPRuleset] = true }

-- Text the game hides from addons is never read.
local secret = setmetatable({}, { __index = function() error("attempt to use a secret value") end })
issecretvalue = function(value) return value == secret end
assertEqual(Show(GameTooltip, { hyperlink = secret, lines = {} }), nil, "a hidden link gets no line")
issecretvalue = nil

-- Turned off, nothing is remembered or shown.
CarpenterDB.auctionPriceEnabled = false
H.features.auctionPriceEnabled:Disable()
commodities[SCALE] = { { unitPrice = 1 } }
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", SCALE)
C_AuctionHouse.PostCommodity({ link = Link(SCALE, "Blue Dragonscale") }, 1, 5, 2)
assertEqual(ScaleTip(1), nil, "turned off, tooltips have no line")
CarpenterDB.auctionPriceEnabled = true
H.features.auctionPriceEnabled:Enable()
assertEqual(ScaleTip(1), Line("15s"), "turned on again, the old prices are still there")

-- Retail: one auction house for both factions, and a price per item level.
realm, faction = "Draenor", "Horde"
frame = InstallModern({ isMainline = true, isRetail = true })
auctions[CLOAK] = { { itemLink = Link(CLOAK, "Cloak"), buyoutAmount = 5000 } }
Fire(frame, "ITEM_SEARCH_RESULTS_UPDATED", { itemID = CLOAK })
faction = "Alliance"
assertEqual(CloakTip("Cloak"), Line("50s"), "both factions share Retail's auction house")
level = 60
assertEqual(CloakTip("Cloak"), nil, "another item level is another price")
level = 30

-- =========================
-- Classic
-- =========================
realm, faction = "Firemaw", "Horde"
CarpenterDB = { auctionPriceEnabled = true }
-- TBC has the processor too, but its tooltips don't use it.
TooltipDataProcessor = { AddTooltipPostCall = function() H.fail("Classic tooltips don't use TooltipDataProcessor") end }
C_AuctionHouse = nil

local slotName, slotID
GetAuctionSellItemInfo = function()
    if not slotName then return nil end
    return slotName, 1, 5, 2, true, 0, 0, 5, 5, slotID
end
PostAuction = function() slotName, slotID = nil, nil; return true end
local listed = {}
GetAuctionItemInfo = function(_, index)
    local auction = listed[index]
    return "Name", 1, auction.count, 2, true, 1, "", 100, 5, auction.buyout
end
GetAuctionItemLink = function(_, index) return listed[index].link end
PlaceAuctionBid = function() end

local function ClassicTooltip()
    local tooltip = H.Frame({ shown = false })
    local function Fill(self, link, price)
        self.scripts.OnTooltipCleared(self)
        self.lines, self.link, self.shown = {}, link, true
        if price then self.scripts.OnTooltipAddMoney(self, price) end
    end
    function tooltip:SetBagItem(bag, slot) local item = bagStacks[bag .. "-" .. slot]; Fill(self, item.link, item.price) end
    function tooltip:SetHyperlink(link)
        if self.shown and self.link == link then self.shown = false return end
        Fill(self, link)
    end
    function tooltip:GetItem() return "Name", self.link end
    function tooltip:AddLine(text) self.lines[#self.lines + 1] = text end
    return tooltip
end
GameTooltip, ItemRefTooltip = ClassicTooltip(), ClassicTooltip()

H.carpenter({
    Client = { isVanilla = true, isClassic = true },
    IsEnabled = function(_, key) return CarpenterDB[key] == true end,
    RegisterFeature = H.captureFeature("auctionPriceEnabled"),
})
H.load("Modules/AuctionPrice.lua")
H.features.auctionPriceEnabled:Enable()
frame = H.createdFrames[#H.createdFrames]

bagStacks["0-1"] = { link = Link(SCALE, "Blue Dragonscale"), price = 1500 }
bagStacks["0-2"] = { link = Link(DUST, "Illusion Dust") }
bagStacks["0:2"] = 4

GameTooltip:SetBagItem(0, 1)
assertEqual(#GameTooltip.lines, 0, "nothing sold yet, no line")

slotName, slotID = "Blue Dragonscale", SCALE
Fire(frame, "NEW_AUCTION_UPDATE")
PostAuction(100, 10000, 2, 5, 1)
Fire(frame, "NEW_AUCTION_UPDATE")
GameTooltip:SetBagItem(0, 1)
assertEqual(#GameTooltip.lines, 1, "one line")
assertEqual(GameTooltip.lines[1], Line("60s"), "a stack of five at 1g is 20s each, so 60s for three")

listed[1] = { link = Link(DUST, "Illusion Dust"), count = 2, buyout = 6000 }
PlaceAuctionBid("list", 1, 200)
GameTooltip:SetBagItem(0, 2)
assertEqual(#GameTooltip.lines, 0, "a bid below the buyout sets no price")
PlaceAuctionBid("list", 1, 6000)
GameTooltip:SetBagItem(0, 2)
assertEqual(GameTooltip.lines[1], Line("1g 20s"), "a buyout sets it, and the bag slot gives the stack's size")

ItemRefTooltip:SetHyperlink(Link(SCALE, "Blue Dragonscale"))
assertEqual(ItemRefTooltip.lines[1], Line("20s"), "a clicked chat link shows one item's price")
ItemRefTooltip:SetHyperlink(Link(SCALE, "Blue Dragonscale"))
assertEqual(ItemRefTooltip.shown, false, "clicking the link again still closes its tooltip")

print("auction-price fixtures passed")
