--[[ Carpenter - Forever craft amount ]]
-- WoW Forever's profession window hides the amount box and Create All for any
-- recipe that costs no reagents (ProfessionsCraftingPageMixin:ValidateControls
-- checks C_TradeSkillUI.HasNoReagentCost). With the Reagent Economy legacy
-- talent that is every poison, so each one had to be made on its own click.
-- Carpenter puts its own amount box, Create All and Create in their place:
-- Create makes the amount, Create All as many as the bags hold. The game's
-- Create is hidden while they show, not driven: its craft path also moves the
-- player cast bar, which addon code must not touch.

local function IsForever()
    return Carpenter and Carpenter.Client and Carpenter.Client.isForever
end

-- The amount box takes three digits.
local MAX_AMOUNT = 999

local page, controls

-- How many crafts fit in the bags: free slots of plain bags, and the room
-- left in stacks of the item already there.
local function GetBagRoom(itemID, perCraft)
    local maxStack = C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(itemID)
    if not maxStack or maxStack < 1 then maxStack = 1 end
    local room = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if family == 0 then
            room = room + (free or 0) * maxStack
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID == itemID and info.stackCount then
                    room = room + math.max(maxStack - info.stackCount, 0)
                end
            end
        end
    end
    return math.min(math.floor(room / math.max(perCraft or 1, 1)), MAX_AMOUNT)
end

local function GetRecipeInfo()
    return page.SchematicForm:GetRecipeInfo()
end

-- The recipe's schematic when it is one the game would let the player make
-- several of, but for costing no reagents. ValidateControls has just shown
-- the game's Create and hidden its Create All when that is so.
local function GetFreeRecipe()
    local recipeInfo = GetRecipeInfo()
    if not (recipeInfo and recipeInfo.recipeID and recipeInfo.canCreateMultiple) then return nil end
    if not page.CreateButton:IsShown() or page.CreateAllButton:IsShown() then return nil end
    if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return nil end
    if not C_TradeSkillUI.HasNoReagentCost(recipeInfo.recipeID) then return nil end
    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeInfo.recipeID, false)
    if not (schematic and schematic.outputItemID and schematic.recipeType == Enum.TradeskillRecipeType.Item) then
        return nil
    end
    return recipeInfo, schematic
end

local function Craft(count)
    local recipeInfo = GetRecipeInfo()
    if not (recipeInfo and recipeInfo.recipeID and count and count > 0) then return end
    controls.amount:ClearFocus()
    C_TradeSkillUI.CraftRecipe(recipeInfo.recipeID, count, nil, page.SchematicForm:GetCurrentRecipeLevel())
end

local function HideControls()
    controls.schematic = nil
    controls.amount:Hide()
    controls.createAll:Hide()
    controls.create:Hide()
end

local function Update()
    local recipeInfo, schematic = GetFreeRecipe()
    if not recipeInfo then
        HideControls()
        return
    end

    local count = GetBagRoom(schematic.outputItemID, schematic.quantityMin)
    local enabled = page.CreateButton:IsEnabled() and true or false
    -- The reason the game's Create can't be used, shown when hovering it.
    local tooltipText = page.CreateButton.tooltipText

    local amount = controls.amount
    if count > 0 then
        amount:SetMinMaxValues(1, count)
        amount:SetValue(math.max(amount:GetValue(), 1))
    else
        amount:SetMinMaxValues(0, 0)
        amount:SetValue(0)
    end
    amount:SetEnabled(enabled and count > 0)

    local createAll = controls.createAll
    createAll:SetWidth(80)
    local format = PROFESSIONS_CREATE_ALL_FORMAT or "%s [%d]"
    createAll:SetTextToFit(format:format(recipeInfo.abilityAllVerb or PROFESSIONS_CREATE_ALL or "Create All", count))
    createAll:SetEnabled(enabled and count > 0)
    createAll.tooltipText = tooltipText

    local create = controls.create
    create:SetText(page.CreateButton:GetText())
    create:SetEnabled(enabled)
    create.tooltipText = tooltipText

    -- Kept for the clicks: by then the game's Create is hidden.
    controls.schematic = schematic
    page.CreateButton:Hide()
    amount:Show()
    createAll:Show()
    create:Show()
end

local function SafeUpdate()
    if controls then pcall(Update) end
end

local function CreateControls()
    local template = page.GetButtonTemplate and page:GetButtonTemplate() or "SharedButtonSmallTemplate"

    local amount = CreateFrame("EditBox", nil, page, "NumericInputSpinnerTemplate")
    amount.clampIfInputExceedsRange = true
    amount.highlightIfInputExceedsRange = true
    amount:SetAllPoints(page.CreateMultipleInputBox)
    amount:SetValue(1)

    local createAll = CreateFrame("Button", nil, page, template)
    createAll:SetPoint("BOTTOMLEFT", page.CreateAllButton, "BOTTOMLEFT")
    createAll:SetHeight(page.CreateAllButton:GetHeight())
    createAll:SetScript("OnClick", function()
        local schematic = controls.schematic
        if schematic then Craft(GetBagRoom(schematic.outputItemID, schematic.quantityMin)) end
    end)

    local create = CreateFrame("Button", nil, page, template)
    create:SetAllPoints(page.CreateButton)
    create:SetScript("OnClick", function()
        if controls.schematic then Craft(math.max(amount:GetValue(), 1)) end
    end)

    return { amount = amount, createAll = createAll, create = create }
end

local function Install()
    if controls then return end
    page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if not (page and page.CreateButton and page.CreateAllButton and page.CreateMultipleInputBox and page.SchematicForm) then
        return
    end
    if not Carpenter:SafeHook(page, "ValidateControls", SafeUpdate) then return end
    controls = CreateControls()
    HideControls()
    -- The page validates on this event through a function it kept before the
    -- hook, so it runs unhooked; the next frame, it has run.
    if EventRegistry and C_Timer then
        EventRegistry:RegisterCallback("Professions.TransactionUpdated", function()
            C_Timer.After(0, SafeUpdate)
        end, controls)
    end
    SafeUpdate()
end

if IsForever() then
    local loadFrame = CreateFrame("Frame")
    loadFrame:RegisterEvent("ADDON_LOADED")
    loadFrame:SetScript("OnEvent", function(self, _, name)
        if name ~= "Blizzard_Professions" then return end
        self:UnregisterAllEvents()
        Install()
    end)
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_Professions") then
        loadFrame:UnregisterAllEvents()
        Install()
    end
end
