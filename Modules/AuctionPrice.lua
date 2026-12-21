--[[ Carpenter - Auction Price ]]
-- Remembers what an item goes for at the auction house and adds it to the
-- item's tooltip, below the game's Sell Price. It never searches by itself:
--   Retail, Forever: the game lists an item's auctions when the player puts it
--     up for sale or opens it to buy. The lowest price listed is remembered, or
--     the player's own when they post something nobody else sells.
--   Classic: the old auction house lists nothing while selling, so there it's
--     the price the player posts at, or pays as a buyout.
-- The profession window adds up what a recipe's reagents cost and, when the
-- product has a price, what crafting it earns. As in Auctionator, a reagent a
-- merchant sells counts at the merchant's price, seen when the player opens
-- one, and any other at its auction price.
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
local UpdateCraftCosts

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
    UpdateCraftCosts()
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
            -- The buyout is one item's, whatever the quantity: the game's sell
            -- frame takes it as the price per item (AuctionHouseItemSellFrame).
            local price = auction.buyoutAmount
            if auction.itemLink then
                return GetKeyFromLink(auction.itemLink), price
            end
            return GetKey(itemKey.itemID), price
        end)
end

local function OnPosted(itemLocation, price)
    if not IsEnabled() or not price or not itemLocation then return end
    if not C_Item.DoesItemExist(itemLocation) then return end
    local key = GetKeyFromLink(C_Item.GetItemLink(itemLocation))
    -- The lowest auction is the price, the player's own included: posting
    -- below the others lowers it, posting above them keeps theirs.
    local lowest = key and lastListing[key]
    if not key or (lowest and lowest <= price) then return end
    lastListing[key] = price
    Remember(key, price)
    UpdateCraftCosts()
end

-- =========================
-- Merchants
-- =========================
-- What a merchant sells an item for, one item's worth, kept for every client
-- apart from the auction prices. Only what's for gold alone and never runs
-- out counts; an item a merchant stops selling that way is forgotten.
local function GetVendorPrices(create)
    local saved = CarpenterDB and CarpenterDB.vendorPrices
    if type(saved) ~= "table" then
        if not create or not CarpenterDB then return nil end
        saved = {}
        CarpenterDB.vendorPrices = saved
    end
    return saved
end

local function GetMerchantOffer(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        if not info then return nil end
        return info.name, info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
    end
    local name, _, price, stackCount, numAvailable, _, _, extendedCost = GetMerchantItemInfo(index)
    return name, price, stackCount, numAvailable, extendedCost
end

local function ReadMerchant()
    local saved = GetVendorPrices(true)
    if not saved then return end
    for index = 1, GetMerchantNumItems() or 0 do
        local name, price, stackCount, numAvailable, extendedCost = GetMerchantOffer(index)
        -- An item the game hasn't loaded yet has no link; reagents are known
        -- by their ID alone.
        local key = GetKeyFromLink(GetMerchantItemLink(index))
            or GetKey(GetMerchantItemID and GetMerchantItemID(index), name)
        if key then
            if price and price > 0 and numAvailable == -1 and not extendedCost then
                saved[key] = price / math.max(stackCount or 1, 1)
            else
                saved[key] = nil
            end
        end
    end
    UpdateCraftCosts()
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
        UpdateCraftCosts()
    end
end

local function OnClassicBid(listType, index, bid)
    if not IsEnabled() then return end
    local _, _, count, _, _, _, _, _, _, buyout = GetAuctionItemInfo(listType, index)
    if buyout and buyout > 0 and bid and bid >= buyout then
        Remember(GetKeyFromLink(GetAuctionItemLink(listType, index)), buyout / math.max(count or 1, 1))
        UpdateCraftCosts()
    end
end

-- =========================
-- Tooltip
-- =========================
-- The coins as the tooltip's own Sell Price draws them (MoneyFormatter.lua,
-- GameTooltipMoneyFormat), but only as tall as the text: the game's 14 px
-- coins stick out of the 12 px line, and a second line of them right below
-- the Sell Price leaves a wider gap than any other. The game's formatter
-- keeps settings it reads in a cache, which must not be filled from here.
local function GetCoinSize(font)
    if not (font and font.GetFont) then return 12 end
    local _, size = font:GetFont()
    return size and math.floor(size + 0.5) or 12
end

local function FormatPrice(money, coinSize)
    local useLetters = GetCVarBool("colorblindMode")
    local icon = ":" .. coinSize
    local parts = {}
    local function Add(amount, coin, letter, always)
        if amount == 0 and not always then return end
        parts[#parts + 1] = BreakUpLargeNumbers(amount)
            .. (useLetters and letter or "|A:coin-" .. coin .. icon .. icon .. ":2:0|a")
    end
    Add(math.floor(money / 10000), "gold", GOLD_AMOUNT_SYMBOL)
    Add(math.floor(money / 100) % 100, "silver", SILVER_AMOUNT_SYMBOL)
    Add(money % 100, "copper", COPPER_AMOUNT_SYMBOL, money == 0)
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

-- Holding Shift shows one item's prices instead of the stack's. Bag, bank and
-- merchant tooltips are rebuilt while they show (their buttons' UpdateTooltip),
-- so both lines follow Shift as it goes down and up.
local function AddPriceLine(tooltip, link, sellPrice, bag, slot)
    local prices = GetPrices()
    local key = prices and GetKeyFromLink(link)
    local price = key and prices[key]
    if not price then return false end
    local count = IsShiftKeyDown() and 1 or GetStackSize(link, sellPrice, bag, slot)
    local text = FormatPrice(price * count, GetCoinSize(GameTooltipText))
    -- Added like the Sell Price (GameTooltip_AddHighlightLine), wrapping.
    tooltip:AddLine(string.format(L.AUCTION_PRICE_LINE or "Auction Price: %s", text), 1, 1, 1, true)
    return true
end

-- The game writes the Sell Price as a line of text (GameTooltip_OnTooltipAddMoney),
-- so with Shift held that line is written again with one item's price, the
-- way the game formats it: GameTooltipMoneyFormat's coins are 14 px.
local SELL_PRICE_COIN_SIZE = 14

local function ShowOneSellPrice(tooltip, index, link, sellPrice)
    if not (index and link and sellPrice and IsShiftKeyDown()) then return false end
    local _, _, _, _, _, _, _, _, _, _, vendorPrice = GetItemInfo(link)
    if not vendorPrice or vendorPrice <= 0 or vendorPrice >= sellPrice then return false end
    local name = tooltip:GetName()
    local line = name and _G[name .. "TextLeft" .. index]
    if not line then return false end
    line:SetText(string.format("%s: %s", SELL_PRICE, FormatPrice(vendorPrice, SELL_PRICE_COIN_SIZE)))
    return true
end

-- The order the game itself looks in (TooltipUtil.GetDisplayedItem).
local function GetDataLink(data)
    if not data then return nil end
    local guid = ReadableString(data.guid)
    return ReadableString(guid and C_Item.GetItemLinkByGUID(guid) or data.hyperlink)
end

local function OnItemTooltip(tooltip, data)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if not IsEnabled() then return end
    local link = GetDataLink(data)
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

-- Runs after the game's own rule (TooltipDataRules.SellPrice) has added the
-- line, which it skips in shopping tooltips. A price range takes three lines.
local function OnSellPriceLine(tooltip, lineData)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if not IsEnabled() or tooltip.isShopping or not lineData then return end
    local maxPrice = ReadableNumber(lineData.maxPrice)
    if maxPrice and maxPrice >= 1 then return end
    local info = tooltip.GetProcessingTooltipInfo and tooltip:GetProcessingTooltipInfo()
    ShowOneSellPrice(tooltip, tooltip:NumLines(), GetDataLink(info and info.tooltipData),
        ReadableNumber(lineData.price))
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

    local sellPrice, sellLine
    tooltip:HookScript("OnTooltipCleared", function() sellPrice, sellLine = nil, nil end)
    tooltip:HookScript("OnTooltipAddMoney", function(self, cost, maxCost)
        sellPrice = cost
        -- One price is the line just added; a range takes three.
        sellLine = (not maxCost or maxCost < 1) and self:NumLines() or nil
    end)

    for _, setter in ipairs(CLASSIC_SETTERS) do
        Carpenter:SafeHook(tooltip, setter, function(self, bag, slot)
            -- Clicking a chat link again closes its tooltip.
            if not IsEnabled() or not self:IsShown() then return end
            local _, link = self:GetItem()
            if not link then return end
            if setter ~= "SetBagItem" then bag, slot = nil, nil end
            local oneSellPrice = ShowOneSellPrice(self, sellLine, link, sellPrice)
            if AddPriceLine(self, link, sellPrice, bag, slot) or oneSellPrice then
                self:Show()
            end
        end)
    end
end

-- =========================
-- Crafting cost
-- =========================
-- Below a recipe's reagents: what they cost and, when the product has an
-- auction price, what crafting it earns once the auction house keeps its 5%.
-- Worked out as Auctionator does: a reagent counts at a merchant's price, else
-- at its auction price, and the product at the fewest the recipe makes. A
-- reagent with neither price is named, and left out of both. The Sell Price
-- is what a vendor pays, not what anything costs, so it never counts.
local AUCTION_CUT = 0.05

local function Colored(color, text)
    if color and color.WrapTextInColorCode then return color:WrapTextInColorCode(text) end
    return text
end

-- Each reagent: { keys = { ... }, count = n, name = "..." }. Retail offers a
-- reagent in several qualities; the cheapest one known counts.
local function GetCraftText(coinSize, reagents, productKey, productCount)
    if #reagents == 0 then return nil end
    local prices, vendorPrices = GetPrices() or {}, GetVendorPrices() or {}

    local cost, priced, missing = 0, 0, {}
    for _, reagent in ipairs(reagents) do
        local price
        for _, key in ipairs(reagent.keys) do
            local option = vendorPrices[key] or prices[key]
            if option and (not price or option < price) then price = option end
        end
        if price then
            cost, priced = cost + price * reagent.count, priced + 1
        else
            missing[#missing + 1] = reagent.name or UNKNOWN or "?"
        end
    end
    cost = math.floor(cost + 0.5)
    local productPrice = productKey and prices[productKey]
    if priced == 0 and not productPrice then return nil end

    local lines = {}
    local function Add(line) lines[#lines + 1] = line end
    if priced > 0 then
        Add(string.format(L.CRAFT_COST_LINE or "Crafting Cost: %s",
            Colored(HIGHLIGHT_FONT_COLOR, FormatPrice(cost, coinSize))))
        if productPrice then
            local earned = math.floor(productPrice * (productCount or 1) * (1 - AUCTION_CUT) + 0.5)
            if earned >= cost then
                Add(string.format(L.CRAFT_PROFIT_LINE or "Profit: %s",
                    Colored(GREEN_FONT_COLOR, FormatPrice(earned - cost, coinSize))))
            else
                Add(string.format(L.CRAFT_LOSS_LINE or "Loss: %s",
                    Colored(RED_FONT_COLOR, FormatPrice(cost - earned, coinSize))))
            end
        end
    end
    if #missing > 0 then
        Add(Colored(GRAY_FONT_COLOR, string.format(L.CRAFT_NO_PRICE_LINE or "No price yet: %s",
            table.concat(missing, ", "))))
    end
    return lines
end

-- The lines sit in a frame of their own inside the profession window, so the
-- detail panels that scroll count them in. They're written as large as the
-- reagent names: Forever and Retail write those without a shadow
-- (ProfessionsReagentSlotTemplate), Classic with one (LargeItemButtonTemplate).
-- Each line is a font string of its own, like a tooltip's: in one string with
-- line spacing, the coins stay put while the text moves down by the spacing.
local CRAFT_LINE_GAP = 3

local function GetCraftLine(holder, index)
    local line = holder.lines[index]
    if line then return line end
    line = holder:CreateFontString(nil, "ARTWORK", holder.font)
    line:SetWidth(holder:GetWidth())
    line:SetJustifyH("LEFT")
    if index == 1 then
        line:SetPoint("TOPLEFT")
    else
        line:SetPoint("TOPLEFT", holder.lines[index - 1], "BOTTOMLEFT", 0, -CRAFT_LINE_GAP)
    end
    holder.lines[index] = line
    return line
end

local function CreateCraftText(parent, width, font)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 1)
    holder:Hide()
    holder.font = _G[font] and font or "GameFontNormal"
    holder.lines = {}
    holder.coinSize = GetCoinSize(GetCraftLine(holder, 1))
    return holder
end

local function ShowCraftText(holder, lines, anchor, x, y)
    if not lines or not anchor then
        holder:Hide()
        return
    end
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    local height = 0
    for index, text in ipairs(lines) do
        local line = GetCraftLine(holder, index)
        line:SetText(text)
        line:Show()
        height = height + (index > 1 and CRAFT_LINE_GAP or 0) + (line:GetStringHeight() or 0)
    end
    for index = #lines + 1, #holder.lines do
        holder.lines[index]:Hide()
    end
    holder:SetHeight(math.max(1, height))
    holder:Show()
end

-- Retail and Forever: the schematic form of the crafting page. Its Init runs
-- for every recipe the player selects and every time the page redraws.
local craftingForm, formText, formRecipe

local function GetSchematicReagents(schematic)
    local reagents = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        if slot.reagentType == Enum.CraftingReagentType.Basic and slot.required then
            local keys, name, isItem = {}, nil, false
            for _, option in ipairs(slot.reagents or {}) do
                if option.itemID then
                    isItem = true
                    keys[#keys + 1] = GetKey(option.itemID)
                    name = name or GetItemInfo(option.itemID)
                end
            end
            -- Currencies have no price at the auction house.
            if isItem then
                reagents[#reagents + 1] = { keys = keys, count = slot.quantityRequired or 1, name = name }
            end
        end
    end
    return reagents
end

local function GetSchematicProduct(recipeID, schematic)
    local itemID = schematic.outputItemID
    if not itemID then return nil end
    local output = C_TradeSkillUI.GetRecipeOutputItemData(recipeID)
    local key = GetKeyFromLink(ReadableString(output and output.hyperlink)) or GetKey(itemID)
    -- A recipe that may make more counts on the fewest.
    return key, schematic.quantityMin or 1
end

local function UpdateCraftingForm()
    if not formText then return end
    local form, recipe = craftingForm, formRecipe
    local minimized = ProfessionsUtil and ProfessionsUtil.IsCraftingMinimized and ProfessionsUtil.IsCraftingMinimized()
    -- Recrafting changes an item the player already has.
    if not IsEnabled() or not recipe or form.isRecraft or minimized or not form.Reagents:IsShown() then
        formText:Hide()
        return
    end

    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipe.recipeID, false)
    local text
    if schematic and schematic.recipeType ~= Enum.TradeskillRecipeType.Salvage then
        text = GetCraftText(formText.coinSize, GetSchematicReagents(schematic),
            GetSchematicProduct(recipe.recipeID, schematic))
    end
    -- Optional reagents, when a recipe has them, go below the basic ones.
    local anchor = form.OptionalReagents:IsShown() and form.OptionalReagents or form.Reagents
    ShowCraftText(formText, text, anchor, 0, -10)
end

local function InstallCraftingForm()
    if craftingForm then return end
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local form = page and page.SchematicForm
    if not form or not form.Reagents or not form.OptionalReagents then return end
    if not Carpenter:SafeHook(form, "Init", function(_, recipeInfo)
        formRecipe = recipeInfo
        UpdateCraftingForm()
    end) then return end
    craftingForm = form
    formText = CreateCraftText(form, 300, "GameFontNormal_NoShadow")
end

-- Classic: the trade skill window, and the craft window Enchanting uses.
-- Reagent buttons go two to a row; the lines go below the last row.
local CLASSIC_WINDOWS = {
    {
        hook = "TradeSkillFrame_SetSelection",
        parent = "TradeSkillDetailScrollChildFrame",
        scroll = "TradeSkillDetailScrollFrame",
        button = "TradeSkillReagent",
        IsHeader = function(id) return select(2, GetTradeSkillInfo(id)) == "header" end,
        GetSelection = function() return GetTradeSkillSelectionIndex() end,
        GetNumReagents = function(id) return GetTradeSkillNumReagents(id) end,
        GetReagent = function(id, index)
            local name, _, count = GetTradeSkillReagentInfo(id, index)
            return name, count, GetTradeSkillReagentItemLink(id, index)
        end,
        GetProduct = function(id) return GetTradeSkillItemLink(id), GetTradeSkillNumMade(id) end,
    },
    {
        hook = "CraftFrame_SetSelection",
        parent = "CraftDetailScrollChildFrame",
        scroll = "CraftDetailScrollFrame",
        button = "CraftReagent",
        IsHeader = function(id) return select(3, GetCraftInfo(id)) == "header" end,
        GetSelection = function() return GetCraftSelectionIndex() end,
        GetNumReagents = function(id) return GetCraftNumReagents(id) end,
        GetReagent = function(id, index)
            local name, _, count = GetCraftReagentInfo(id, index)
            return name, count, GetCraftReagentItemLink(id, index)
        end,
        -- Most crafts are enchantments, whose links aren't items.
        GetProduct = function(id)
            if not GetCraftNumMade then return GetCraftItemLink(id) end
            return GetCraftItemLink(id), GetCraftNumMade(id)
        end,
    },
}

local function UpdateClassicWindow(window, id)
    if not window.text then return end
    id = id or window.GetSelection()
    -- Clicking a header only folds the list; the recipe shown stays.
    if id and id > 0 and window.IsHeader(id) then return end

    local text, anchor
    if IsEnabled() and id and id > 0 then
        local reagents = {}
        local count = window.GetNumReagents(id) or 0
        for index = 1, count do
            local name, needed, link = window.GetReagent(id, index)
            reagents[#reagents + 1] = { keys = { GetKeyFromLink(link) }, count = needed or 1, name = name }
        end
        local link, minMade = window.GetProduct(id)
        text = GetCraftText(window.text.coinSize, reagents, GetKeyFromLink(link), minMade or 1)
        anchor = _G[window.button .. (count % 2 == 0 and count - 1 or count)]
    end
    ShowCraftText(window.text, text, anchor, 5, -4)
    local scroll = _G[window.scroll]
    if scroll and scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
end

local function InstallClassicWindows()
    for _, window in ipairs(CLASSIC_WINDOWS) do
        local parent = _G[window.parent]
        if not window.text and parent and Carpenter:SafeHook(window.hook, function(id)
            UpdateClassicWindow(window, id)
        end) then
            window.text = CreateCraftText(parent, 270, "GameFontNormal")
        end
    end
end

local function InstallProfessions()
    if client.isMainline then
        InstallCraftingForm()
    else
        InstallClassicWindows()
    end
end

-- Prices learned while the profession window is open show at once.
function UpdateCraftCosts()
    if client.isMainline then
        if craftingForm and craftingForm:IsShown() then UpdateCraftingForm() end
        return
    end
    for _, window in ipairs(CLASSIC_WINDOWS) do
        local parent = window.text and _G[window.parent]
        if parent and parent:IsVisible() then UpdateClassicWindow(window) end
    end
end

local function HideCraftCosts()
    if formText then formText:Hide() end
    for _, window in ipairs(CLASSIC_WINDOWS) do
        if window.text then window.text:Hide() end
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
EVENTS.MERCHANT_SHOW = ReadMerchant
EVENTS.MERCHANT_UPDATE = ReadMerchant
-- The profession windows load when first opened.
EVENTS.ADDON_LOADED = InstallProfessions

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
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.SellPrice, OnSellPriceLine)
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
    InstallProfessions()
    for event in pairs(EVENTS) do
        Carpenter:SafeRegisterEvent(eventFrame, event)
    end
    UpdateCraftCosts()
end

function feature:Disable()
    eventFrame:UnregisterAllEvents()
    HideCraftCosts()
end

Carpenter:RegisterFeature(FEATURE_KEY, feature)
