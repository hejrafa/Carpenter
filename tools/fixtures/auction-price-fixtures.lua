#!/usr/bin/env lua
-- Offline fixture checks for Auction Price: the price an item goes for at the
-- auction house is remembered when the player sells or buys it, and shows in
-- its tooltip for as many items as the game's Sell Price counts. The
-- profession window adds up a recipe's reagents and its profit at those prices.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end
local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "auction-price")
local assertEqual, assertTrue = H.assertEqual, H.assertTrue

H.installCreateFrame()
H.installHooks()

-- The crafting cost lines are a font string in a frame of Carpenter's own.
local NewFrame = CreateFrame
CreateFrame = function(...)
    local frame = NewFrame(...)
    function frame:CreateFontString(_, _, template)
        local text = H.Frame({ parent = self, template = template })
        function text:SetJustifyH() end
        function text:SetSpacing() H.fail("line spacing lifts inline coins above their text") end
        function text:SetText(value) self.text = value end
        function text:GetStringHeight() return self.text and 40 or 0 end
        function text:GetFont() return "Fonts\\FRIZQT__.TTF", 13.2 end
        return text
    end
    return frame
end

-- =========================
-- Game state
-- =========================
local SCALE, DUST, CLOAK = 15415, 16204, 6667
local RUGGED, DEVILSAUR, HIDE, THREAD, LEGGINGS = 8170, 15417, 15407, 14341, 15062
local QUALITY1, QUALITY2, POTION = 190311, 190312, 13446
-- itemID -> vendor price, class. Vendors don't buy enchanting dust.
local items = {
    [SCALE] = { vendor = 500, class = 7 },
    [DUST] = { vendor = 0, class = 7, name = "Illusion Dust" },
    [CLOAK] = { vendor = 900, class = 4 },
    [RUGGED] = { vendor = 250, class = 7, name = "Rugged Leather" },
    [DEVILSAUR] = { vendor = 500, class = 7, name = "Devilsaur Leather" },
    [HIDE] = { vendor = 0, class = 7, name = "Cured Rugged Hide" },
    [THREAD] = { vendor = 25, class = 7, name = "Rune Thread" },
    [LEGGINGS] = { vendor = 20000, class = 4, name = "Devilsaur Leggings" },
    [QUALITY1] = { vendor = 10, class = 7, name = "Ore" },
    [QUALITY2] = { vendor = 10, class = 7, name = "Ore" },
    [POTION] = { vendor = 100, class = 0, name = "Major Healing Potion" },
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
        return item.name or "Name", link, 2, level, 1, "Type", "SubType", 20, "", 1, item.vendor, item.class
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
    CraftingReagentType = { Modifying = 0, Basic = 1, Finishing = 2 },
    TradeskillRecipeType = { Item = 1, Salvage = 2, Enchant = 3, Recraft = 4 },
}

-- The coins as the game draws them in a tooltip, but as tall as its text.
local tooltipFontSize = 12
GameTooltipText = { GetFont = function() return "Fonts\\FRIZQT__.TTF", tooltipFontSize end }
local function Coins(text)
    local size = ":" .. tooltipFontSize .. ":" .. tooltipFontSize .. ":2:0|a"
    return (text:gsub("g", "|A:coin-gold" .. size):gsub("s", "|A:coin-silver" .. size)
        :gsub("c$", "|A:coin-copper" .. size))
end
local function Line(text) return "Auction Price: " .. Coins(text) end
-- The game's own Sell Price line, with its 14 px coins.
SELL_PRICE = "Sell Price"
local function SellText(text)
    local size = ":14:14:2:0|a"
    return "Sell Price: " .. (text:gsub("g", "|A:coin-gold" .. size):gsub("s", "|A:coin-silver" .. size)
        :gsub("c$", "|A:coin-copper" .. size))
end

shiftDown = false
IsShiftKeyDown = function() return shiftDown end
-- Tooltip lines the module rewrites when Shift changes, by global name.
local function TooltipLine(name)
    local line = { SetText = function(self, text) self.text = text end }
    _G[name] = line
    return line
end

-- The profession window's lines: coins as tall as their text (13.2 rounds
-- to 13), colored amounts.
local function Color(code)
    return { WrapTextInColorCode = function(_, text) return "|c" .. code .. text .. "|r" end }
end
HIGHLIGHT_FONT_COLOR, GREEN_FONT_COLOR = Color("ffffffff"), Color("ff20ff20")
RED_FONT_COLOR, GRAY_FONT_COLOR = Color("ffff2020"), Color("ff808080")
local function CraftCoins(text)
    return (text:gsub("g", "|A:coin-gold:13:13:2:0|a"):gsub("s", "|A:coin-silver:13:13:2:0|a")
        :gsub("c$", "|A:coin-copper:13:13:2:0|a"))
end
local function Cost(text) return "Crafting Cost: |cffffffff" .. CraftCoins(text) .. "|r" end
local function Profit(text) return "Profit: |cff20ff20" .. CraftCoins(text) .. "|r" end
local function Loss(text) return "Loss: |cffff2020" .. CraftCoins(text) .. "|r" end
local function NoPrice(names) return "|cff808080No price yet: " .. names .. "|r" end
local function Lines(...) return table.concat({ ... }, "\n") end
-- The cost lines a frame shows, one font string each.
local function Shown(holder)
    local texts = {}
    for _, line in ipairs(holder.lines) do
        if line.shown then texts[#texts + 1] = line.text end
    end
    return table.concat(texts, "\n")
end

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
    TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, callback)
            assertEqual(kind, Enum.TooltipDataType.Item, "only item tooltips get the line")
            itemPostCall = callback
        end,
        AddLinePostCall = function(kind, callback)
            assertEqual(kind, Enum.TooltipDataLineType.SellPrice, "only the Sell Price line is followed")
            sellPostCall = callback
        end,
    }
    GameTooltip, ItemRefTooltip = H.Frame(), H.Frame()
    H.carpenter({
        Client = client,
        IsEnabled = function(_, key) return CarpenterDB[key] == true end,
        RegisterFeature = H.captureFeature("auctionPriceEnabled"),
    })
    H.load("Modules/AuctionPrice.lua")
    local events = H.createdFrames[#H.createdFrames]
    H.features.auctionPriceEnabled:Enable()
    return events
end

local function Fire(frame, event, ...)
    if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
end

-- What the merchant the player opened sells. Forever and Retail read it
-- through C_MerchantFrame, Classic through GetMerchantItemInfo.
local merchant = {}
GetMerchantNumItems = function() return #merchant end
GetMerchantItemID = function(index) return merchant[index].itemID end
GetMerchantItemLink = function(index)
    local offer = merchant[index]
    if offer.loaded == false then return nil end
    return Link(offer.itemID, items[offer.itemID].name)
end
local function MerchantOffer(index)
    local offer = merchant[index]
    return offer.loaded ~= false and items[offer.itemID].name or nil, offer.price, offer.stack or 1,
        offer.available or -1, offer.extended or false
end
C_MerchantFrame = { GetItemInfo = function(index)
    local name, price, stackCount, numAvailable, hasExtendedCost = MerchantOffer(index)
    return { name = name, texture = 1, price = price, stackCount = stackCount, numAvailable = numAvailable,
        isPurchasable = true, isUsable = true, hasExtendedCost = hasExtendedCost }
end }
GetMerchantItemInfo = function() H.fail("Forever and Retail read merchants through C_MerchantFrame") end

-- Shows an item's tooltip and returns the line Carpenter added.
local function Show(tooltip, data, info)
    local added
    tooltip.AddLine = function(_, text, r, g, b, wrap)
        assertTrue(not added, "the line goes in once")
        assertTrue(r == 1 and g == 1 and b == 1, "the line is white like the Sell Price")
        assertEqual(wrap, true, "the line wraps like the Sell Price, so its coins keep the line height")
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
shiftDown = true
assertEqual(ScaleTip(3), Line("16s 94c"), "Shift shows one item's price")
shiftDown = false


-- The game's Sell Price line follows Shift too, rewritten where it was added.
local sellLine = TooltipLine("GameTooltipTextLeft2")
local function SellPriceLine(price, extra, tooltip)
    tooltip = tooltip or GameTooltip
    sellLine.text = nil
    tooltip.NumLines = function() return 2 end
    tooltip.GetProcessingTooltipInfo = function()
        return { tooltipData = { guid = "Item-" .. Link(SCALE, "Blue Dragonscale") } }
    end
    local lineData = SellLine(price)
    for key, value in pairs(extra or {}) do lineData[key] = value end
    sellPostCall(tooltip, lineData)
    return sellLine.text
end
GameTooltip.name = "GameTooltip"
assertEqual(SellPriceLine(1500), nil, "without Shift the game's Sell Price stays")
shiftDown = true
assertEqual(SellPriceLine(1500), SellText("5s"), "Shift shows one item's Sell Price, as the game writes it")
assertEqual(SellPriceLine(500), nil, "a single item's is left as it is")
assertEqual(SellPriceLine(1500, { maxPrice = 3000 }), nil, "a price range is left alone")
GameTooltip.isShopping = true
assertEqual(SellPriceLine(1500), nil, "shopping tooltips have no Sell Price line")
GameTooltip.isShopping = nil
assertEqual(SellPriceLine(1500, nil, H.Frame({ name = "GameTooltip" })), nil, "other tooltips are left alone")
CarpenterDB.auctionPriceEnabled = false
assertEqual(SellPriceLine(1500), nil, "nothing changes while the feature is off")
CarpenterDB.auctionPriceEnabled = true
shiftDown = false
GameTooltip.name = nil
assertEqual(ScaleTip(1, ItemRefTooltip), Line("16s 94c"), "a clicked chat link shows it too")
tooltipFontSize = 14
assertEqual(ScaleTip(1), Line("16s 94c"), "larger tooltip text gets larger coins")
tooltipFontSize = 12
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
-- The list for selling armor holds every suffix; posting under the others
-- of its own suffix lowers its price.
C_AuctionHouse.PostItem({ link = Link(CLOAK, "Cloak of the Bear") }, 1, 1, nil, 4000)
assertEqual(CloakTip("Cloak of the Bear"), Line("40s"), "posting below the lowest lowers the price")
C_AuctionHouse.PostItem({ link = Link(CLOAK, "Cloak of the Bear") }, 1, 1, nil, 4500)
assertEqual(CloakTip("Cloak of the Bear"), Line("40s"), "posting another above the player's own keeps the lower")
assertEqual(CloakTip("Cloak of the Owl"), Line("80s"), "another suffix keeps its price")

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

-- =========================
-- Forever's profession window
-- =========================
local function Slot(count, ...)
    local options = {}
    for _, itemID in ipairs({ ... }) do options[#options + 1] = { itemID = itemID } end
    return { reagentType = Enum.CraftingReagentType.Basic, required = true, quantityRequired = count, reagents = options }
end
local schematics = {
    -- Devilsaur Leggings
    [1] = { recipeType = Enum.TradeskillRecipeType.Item, outputItemID = LEGGINGS, quantityMin = 1, quantityMax = 1,
        reagentSlotSchematics = { Slot(30, RUGGED), Slot(14, DEVILSAUR), Slot(1, HIDE), Slot(1, THREAD) } },
    -- Any of two qualities of ore; a currency and an optional reagent don't count.
    [2] = { recipeType = Enum.TradeskillRecipeType.Item, outputItemID = POTION, quantityMin = 2, quantityMax = 4,
        reagentSlotSchematics = {
            Slot(2, QUALITY1, QUALITY2),
            { reagentType = Enum.CraftingReagentType.Basic, required = true, quantityRequired = 5, reagents = { { currencyID = 2245 } } },
            { reagentType = Enum.CraftingReagentType.Modifying, required = false, quantityRequired = 1, reagents = { { itemID = THREAD } } },
        } },
    [3] = { recipeType = Enum.TradeskillRecipeType.Enchant, reagentSlotSchematics = { Slot(1, 999001) } },
    [4] = { recipeType = Enum.TradeskillRecipeType.Salvage, reagentSlotSchematics = { Slot(5, RUGGED) } },
}
local outputs = { [1] = Link(LEGGINGS, "Devilsaur Leggings"), [2] = Link(POTION, "Major Healing Potion") }
items[999001] = { vendor = 0, class = 7, name = "Strange Dust" }
C_TradeSkillUI = {
    GetRecipeSchematic = function(recipeID) return schematics[recipeID] end,
    GetRecipeOutputItemData = function(recipeID) return { hyperlink = outputs[recipeID] } end,
}
local minimized = false
ProfessionsUtil = { IsCraftingMinimized = function() return minimized end }

-- The profession window loads when it first opens.
GameFontNormal_NoShadow = {}
local form = H.Frame({ Reagents = H.Frame(), OptionalReagents = H.Frame({ shown = false }) })
function form:Init(recipeInfo) self.isRecraft = recipeInfo and recipeInfo.isRecraft or false end
ProfessionsFrame = { CraftingPage = { SchematicForm = form } }
Fire(frame, "ADDON_LOADED", "Blizzard_Professions")
local cost = H.createdFrames[#H.createdFrames]
assertEqual(cost.parent, form, "the lines go in the crafting page's recipe panel")
assertEqual(cost.lines[1].template, "GameFontNormal_NoShadow", "they're written as large as the reagent names, in gold")

form:Init({ recipeID = 1 })
assertEqual(cost.shown, false, "a recipe with nothing priced shows no lines")
commodities[RUGGED], commodities[DEVILSAUR] = { { unitPrice = 300 } }, { { unitPrice = 20000 } }
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", RUGGED)
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", DEVILSAUR)
assertEqual(cost.shown, true, "a priced reagent shows the cost")
assertEqual(Shown(cost), Lines(Cost("28g 90s"), NoPrice("Cured Rugged Hide, Rune Thread")),
    "known reagents add up for the whole recipe; a Sell Price is no cost, so the others are named")
assertEqual(cost.points[1][2], form.Reagents, "the lines sit below the reagents")

-- A row of several items gives one item's buyout, as the game's list shows it.
auctions[THREAD] = { { itemLink = Link(THREAD, "Rune Thread"), quantity = 4, buyoutAmount = 4000 } }
Fire(frame, "ITEM_SEARCH_RESULTS_UPDATED", { itemID = THREAD })
assertEqual(Shown(cost), Lines(Cost("29g 30s"), NoPrice("Cured Rugged Hide")), "four threads listed at 40s are 40s each")

-- As in Auctionator, a merchant's price counts before the auction house's.
merchant = { { itemID = THREAD, price = 25000, stack = 5, loaded = false } }
Fire(frame, "MERCHANT_SHOW")
assertEqual(Shown(cost), Lines(Cost("29g 40s"), NoPrice("Cured Rugged Hide")),
    "a merchant's five threads for 2g 50c are 50s each, even before the game has loaded them")
merchant = { { itemID = THREAD, price = 25000, stack = 5, available = 3 }, { itemID = HIDE, price = 100, extended = true } }
Fire(frame, "MERCHANT_UPDATE")
assertEqual(Shown(cost), Lines(Cost("29g 30s"), NoPrice("Cured Rugged Hide")),
    "thread that runs out, or a hide that costs more than gold, sets no merchant's price")
merchant = { { itemID = THREAD, price = 5000 } }
Fire(frame, "MERCHANT_SHOW")

-- Prices learned with the window open show at once.
auctions[LEGGINGS] = { { itemLink = Link(LEGGINGS, "Devilsaur Leggings"), buyoutAmount = 400000 } }
Fire(frame, "ITEM_SEARCH_RESULTS_UPDATED", { itemID = LEGGINGS })
assertEqual(Shown(cost), Lines(Cost("29g 40s"), Profit("8g 60s"), NoPrice("Cured Rugged Hide")),
    "the profit is the sale after the auction house's 5%, less the reagents")
assertEqual(cost.lines[3].points[1][2], cost.lines[2], "each line sits below the one before")
assertEqual(cost.lines[3].points[1][5], -3, "with a small gap")
assertEqual(cost.height, 3 * 40 + 2 * 3, "the frame is as tall as its lines")
commodities[HIDE] = { { unitPrice = 500000 } }
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", HIDE)
assertEqual(Shown(cost), Lines(Cost("79g 40s"), Loss("41g 40s")),
    "costing more than it sells for is a loss")

-- Before the reagents and product are priced, there's nothing to show.
form:Init({ recipeID = 3 })
assertEqual(cost.shown, false, "a recipe with no price at all shows no lines")

commodities[QUALITY1], commodities[QUALITY2] = { { unitPrice = 500 } }, { { unitPrice = 300 } }
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", QUALITY1)
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", QUALITY2)
commodities[POTION] = { { unitPrice = 1000 } }
Fire(frame, "COMMODITY_SEARCH_RESULTS_UPDATED", POTION)
form.OptionalReagents:Show()
form:Init({ recipeID = 2 })
assertEqual(Shown(cost), Lines(Cost("6s"), Profit("13s")),
    "the cheaper quality counts, currencies and optional reagents don't, and so do the fewest potions it makes")
assertEqual(cost.points[1][2], form.OptionalReagents, "optional reagents push the lines down")
form.OptionalReagents:Hide()

form:Init({ recipeID = 1, isRecraft = true })
assertEqual(cost.shown, false, "recrafting an item shows no cost")
form:Init({ recipeID = 4 })
assertEqual(cost.shown, false, "salvaging shows no cost")
minimized = true
form:Init({ recipeID = 1 })
assertEqual(cost.shown, false, "the small crafting window has no room for the lines")
minimized = false
form:Init({ recipeID = 1 })
assertEqual(cost.shown, true, "the full window shows them again")

CarpenterDB.auctionPriceEnabled = false
H.features.auctionPriceEnabled:Disable()
assertEqual(cost.shown, false, "turning the option off hides the lines")
form:Init({ recipeID = 1 })
assertEqual(cost.shown, false, "and they stay hidden")
CarpenterDB.auctionPriceEnabled = true
H.features.auctionPriceEnabled:Enable()
assertEqual(cost.shown, true, "turning it on again brings them back")
ProfessionsFrame = nil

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
C_MerchantFrame = nil
GetMerchantItemInfo = function(index)
    local name, price, stackCount, numAvailable, extendedCost = MerchantOffer(index)
    return name, 1, price, stackCount, numAvailable, true, true, extendedCost
end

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
    -- The game's Sell Price is the first line; the module's own lines follow.
    local function Fill(self, link, price, maxPrice)
        self.scripts.OnTooltipCleared(self)
        self.lines, self.link, self.shown, self.moneyLines = {}, link, true, 0
        if price then
            self.moneyLines = maxPrice and 3 or 1
            self.scripts.OnTooltipAddMoney(self, price, maxPrice)
        end
    end
    function tooltip:NumLines() return self.moneyLines + #self.lines end
    function tooltip:SetBagItem(bag, slot)
        local item = bagStacks[bag .. "-" .. slot]
        Fill(self, item.link, item.price, item.maxPrice)
    end
    function tooltip:SetHyperlink(link)
        if self.shown and self.link == link then self.shown = false return end
        Fill(self, link)
    end
    function tooltip:GetItem() return "Name", self.link end
    function tooltip:AddLine(text, _, _, _, wrap)
        assertEqual(wrap, true, "Classic's line wraps like its Sell Price too")
        self.lines[#self.lines + 1] = text
    end
    return tooltip
end
GameTooltip, ItemRefTooltip = ClassicTooltip(), ClassicTooltip()

H.carpenter({
    Client = { isVanilla = true, isClassic = true },
    IsEnabled = function(_, key) return CarpenterDB[key] == true end,
    RegisterFeature = H.captureFeature("auctionPriceEnabled"),
})
H.load("Modules/AuctionPrice.lua")
frame = H.createdFrames[#H.createdFrames]
H.features.auctionPriceEnabled:Enable()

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
shiftDown = true
GameTooltip:SetBagItem(0, 2)
assertEqual(GameTooltip.lines[1], Line("30s"), "Shift shows one item's price on Classic too")

GameTooltip.name = "GameTooltip"
local classicSellLine = TooltipLine("GameTooltipTextLeft1")
GameTooltip:SetBagItem(0, 1)
assertEqual(classicSellLine.text, SellText("5s"), "and one item's Sell Price, where the game wrote it")
assertEqual(GameTooltip.lines[1], Line("20s"), "next to one item's Auction Price")
bagStacks["0-1"].maxPrice = 3000
classicSellLine.text = nil
local maximumLine = TooltipLine("GameTooltipTextLeft3")
GameTooltip:SetBagItem(0, 1)
assertEqual(classicSellLine.text, nil, "a price range is left alone")
assertEqual(maximumLine.text, nil, "including its Maximum line")
bagStacks["0-1"].maxPrice = nil
shiftDown = false
GameTooltip:SetBagItem(0, 1)
assertEqual(classicSellLine.text, nil, "without Shift the game's Sell Price stays")
GameTooltip.name = nil

ItemRefTooltip:SetHyperlink(Link(SCALE, "Blue Dragonscale"))
assertEqual(ItemRefTooltip.lines[1], Line("20s"), "a clicked chat link shows one item's price")
ItemRefTooltip:SetHyperlink(Link(SCALE, "Blue Dragonscale"))
assertEqual(ItemRefTooltip.shown, false, "clicking the link again still closes its tooltip")

-- =========================
-- Classic's trade skill and craft windows
-- =========================
local tradeSkills = {
    [1] = { header = true },
    [2] = { product = Link(LEGGINGS, "Devilsaur Gauntlets"), reagents = { { DEVILSAUR, "Devilsaur Leather", 8 }, { THREAD, "Rune Thread", 2 } } },
    [3] = { product = Link(SCALE, "Blue Dragonscale"), made = { 2, 4 },
        reagents = { { DUST, "Illusion Dust", 1 }, { THREAD, "Rune Thread", 1 }, { DEVILSAUR, "Devilsaur Leather", 1 } } },
}
local selectedTrade
GetTradeSkillInfo = function(id) return "Recipe", tradeSkills[id].header and "header" or "optimal" end
GetTradeSkillSelectionIndex = function() return selectedTrade end
GetTradeSkillNumReagents = function(id) return #(tradeSkills[id].reagents or {}) end
GetTradeSkillReagentInfo = function(id, index)
    local reagent = tradeSkills[id].reagents[index]
    return reagent[2], 133611, reagent[3], 0
end
GetTradeSkillReagentItemLink = function(id, index)
    local reagent = tradeSkills[id].reagents[index]
    return Link(reagent[1], reagent[2])
end
GetTradeSkillItemLink = function(id) return tradeSkills[id].product end
GetTradeSkillNumMade = function(id) local made = tradeSkills[id].made or { 1, 1 } return made[1], made[2] end
TradeSkillFrame_SetSelection = function(id) selectedTrade = id end

-- The trade skill window loads when it first opens.
local tradeDetail = H.NamedFrame("TradeSkillDetailScrollChildFrame")
local scrollUpdates = 0
H.NamedFrame("TradeSkillDetailScrollFrame").UpdateScrollChildRect = function() scrollUpdates = scrollUpdates + 1 end
for index = 1, 8 do H.NamedFrame("TradeSkillReagent" .. index) end
Fire(frame, "ADDON_LOADED", "Blizzard_TradeSkillUI")
local tradeCost = H.createdFrames[#H.createdFrames]
assertEqual(tradeCost.parent, tradeDetail, "the lines go in the trade skill's scrolling details")
assertEqual(tradeCost.lines[1].template, "GameFontNormal", "Classic's reagent names have a shadow, and so do the lines")

listed[2] = { link = Link(DEVILSAUR, "Devilsaur Leather"), count = 5, buyout = 100000 }
PlaceAuctionBid("list", 2, 100000)
TradeSkillFrame_SetSelection(2)
assertEqual(Shown(tradeCost), Lines(Cost("16g"), NoPrice("Rune Thread")), "the bought leather prices the recipe")
assertEqual(tradeCost.points[1][2], TradeSkillReagent1, "two reagents make one row")
assertTrue(scrollUpdates > 0, "the details scroll far enough to show the lines")

slotName, slotID = "Rune Thread", THREAD
Fire(frame, "NEW_AUCTION_UPDATE")
PostAuction(100, 5000, 2, 5, 1)
assertEqual(Shown(tradeCost), Cost("16g 20s"), "posting thread with the window open prices it at once")

TradeSkillFrame_SetSelection(3)
assertEqual(Shown(tradeCost), Lines(Cost("2g 40s"), Loss("2g 2s")),
    "two scales, the fewest the recipe makes, sell for less than their reagents cost")
assertEqual(tradeCost.points[1][2], TradeSkillReagent3, "the third reagent starts the last row")
TradeSkillFrame_SetSelection(1)
assertEqual(tradeCost.shown, true, "folding a header keeps the recipe's lines")
assertEqual(Shown(tradeCost), Lines(Cost("2g 40s"), Loss("2g 2s")), "folding a header keeps the recipe shown")
merchant = { { itemID = THREAD, price = 10000, stack = 3 } }
Fire(frame, "MERCHANT_SHOW")
TradeSkillFrame_SetSelection(2)
assertEqual(Shown(tradeCost), Cost("16g 66s 67c"),
    "Classic counts a merchant's thread before the posted one too, three for 1g rounded only in the total")

-- Enchanting has its own window, and enchantments aren't items. Classic Era
-- has no GetCraftNumMade.
local crafts = { [1] = { reagents = { { DUST, "Illusion Dust", 2 } } } }
GetCraftInfo = function() return "Enchant Bracer - Minor Health", "", "optimal" end
GetCraftSelectionIndex = function() return 1 end
GetCraftNumReagents = function(id) return #crafts[id].reagents end
GetCraftReagentInfo = function(id, index) local reagent = crafts[id].reagents[index] return reagent[2], 1, reagent[3], 0 end
GetCraftReagentItemLink = function(id, index) local reagent = crafts[id].reagents[index] return Link(reagent[1], reagent[2]) end
GetCraftItemLink = function() return "|cffffffff|Henchant:7418|h[Enchant Bracer - Minor Health]|h|r" end
CraftFrame_SetSelection = function() end
H.NamedFrame("CraftDetailScrollChildFrame")
H.NamedFrame("CraftDetailScrollFrame").UpdateScrollChildRect = function() end
for index = 1, 8 do H.NamedFrame("CraftReagent" .. index) end
Fire(frame, "ADDON_LOADED", "Blizzard_CraftUI")
local craftCost = H.createdFrames[#H.createdFrames]
assertTrue(craftCost ~= tradeCost, "the craft window gets lines of its own")
CraftFrame_SetSelection(1)
assertEqual(Shown(craftCost), Cost("60s"), "an enchantment shows what its reagents cost")
assertEqual(craftCost.points[1][2], CraftReagent1, "below its one reagent")

print("auction-price fixtures passed")
