#!/usr/bin/env lua
-- Offline fixture checks for the Forever craft amount: a recipe that costs no
-- reagents gets an amount box, Create All and Create back.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end
local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "forever-craft-amount")
local fail, assertEqual = H.fail, H.assertEqual

H.installCreateFrame()
H.installHooks()
H.installTimers("queue")

PROFESSIONS_CREATE_ALL_FORMAT = "%s [%d]"
PROFESSIONS_CREATE_ALL = "Create All"
NUM_BAG_SLOTS = 4
Enum = { TradeskillRecipeType = { Item = 1, Salvage = 2, Enchant = 3 } }

-- Widgets as their templates make them: buttons with text and an enabled
-- state, and the numeric spinner (NumericInputSpinnerMixin).
local function AddButtonMethods(frame)
    frame.enabled = true
    function frame:SetText(text) self.text = text end
    function frame:GetText() return self.text end
    function frame:SetTextToFit(text) self.text = text end
    function frame:SetEnabled(enabled) self.enabled = enabled and true or false end
    function frame:IsEnabled() return self.enabled end
    function frame:Click() self.scripts.OnClick(self) end
    function frame:SetAllPoints(other) self.allPoints = other end
    return frame
end

local function AddSpinnerMethods(frame)
    AddButtonMethods(frame)
    function frame:SetValue(value)
        local clamped = math.max(math.min(value, self.max or math.huge), self.min or -math.huge)
        self.currentValue = clamped
    end
    function frame:SetMinMaxValues(min, max)
        self.min, self.max = min, max
        self:SetValue(self:GetValue())
    end
    function frame:GetValue() return self.currentValue or self.min or 0 end
    function frame:ClearFocus() self.focused = false end
    return frame
end

local createFrame = CreateFrame
CreateFrame = function(frameType, name, parent, template)
    local frame = createFrame(frameType, name, parent)
    frame.template = template
    if template == "NumericInputSpinnerTemplate" then
        AddSpinnerMethods(frame)
    elseif frameType == "Button" then
        AddButtonMethods(frame)
    end
    return frame
end

-- Recipes, bags and the crafts asked for.
local recipes, crafts = {}, {}
local gamepad = false
InputUtil = { IsGamepadUIEnabled = function() return gamepad end }
C_TradeSkillUI = {
    HasNoReagentCost = function(recipeID) return recipes[recipeID].free == true end,
    GetRecipeSchematic = function(recipeID)
        local recipe = recipes[recipeID]
        return { outputItemID = recipe.itemID, quantityMin = recipe.makes or 1, recipeType = recipe.type or Enum.TradeskillRecipeType.Item }
    end,
    CraftRecipe = function(recipeID, count, reagents, level)
        crafts[#crafts + 1] = { recipeID = recipeID, count = count, reagents = reagents, level = level }
    end,
}
local stackSizes = { [43231] = 20 }
C_Item = { GetItemMaxStackSizeByID = function(itemID) return stackSizes[itemID] end }
-- bag = { family, free, slots = { [slot] = { itemID, stackCount } } }
local bags = {}
C_Container = {
    GetContainerNumFreeSlots = function(bag)
        local info = bags[bag]
        if not info then return 0, nil end
        return info.free, info.family
    end,
    GetContainerNumSlots = function(bag) return bags[bag] and bags[bag].size or 0 end,
    GetContainerItemInfo = function(bag, slot)
        return bags[bag] and bags[bag].slots[slot]
    end,
}

-- The crafting page, its controls and ValidateControls as far as they go.
local validateCalls = 0
local callbacks = {}
EventRegistry = {
    RegisterCallback = function(_, event, func, owner)
        callbacks[event] = callbacks[event] or {}
        table.insert(callbacks[event], { func = func, owner = owner })
    end,
}

local function NewPage()
    local page = H.Frame()
    page.CreateButton = AddButtonMethods(H.Frame({ parent = page, text = "Create" }))
    page.CreateAllButton = AddButtonMethods(H.Frame({ parent = page, height = 28 }))
    page.CreateMultipleInputBox = AddSpinnerMethods(H.Frame({ parent = page }))
    page.SchematicForm = H.Frame({ parent = page })
    function page.SchematicForm:GetRecipeInfo() return self.recipeInfo end
    function page.SchematicForm:GetCurrentRecipeLevel() return self.level end
    function page:GetButtonTemplate() return "SharedButtonSmallTemplate" end
    -- ProfessionsCraftingPageMixin:ValidateControls, Forever: no amount box
    -- or Create All for a recipe that costs no reagents.
    function page:ValidateControls()
        validateCalls = validateCalls + 1
        local recipeInfo = self.SchematicForm:GetRecipeInfo()
        if recipeInfo and recipeInfo.learned then
            self.CreateButton:Show()
            local canCreateMultiple = recipeInfo.canCreateMultiple
                and (self.multipleForFree or not recipes[recipeInfo.recipeID].free)
                and not self.recrafting
            self.CreateAllButton:SetShown(canCreateMultiple)
            self.CreateMultipleInputBox:SetShown(canCreateMultiple)
            self.CreateButton:SetEnabled(not self.disabledReason)
            self.CreateButton.tooltipText = self.disabledReason
        else
            self.CreateButton:Hide()
            self.CreateAllButton:Hide()
            self.CreateMultipleInputBox:Hide()
        end
    end
    -- The callback the page registers with the function it holds at load.
    local validate = page.ValidateControls
    EventRegistry:RegisterCallback("Professions.TransactionUpdated", validate, page)
    return page
end

local INSTANT, BLINDING, CLOAK, FLASK = 11343, 6510, 18560, 17635
recipes[INSTANT] = { free = true, itemID = 43231 }
recipes[FLASK] = { free = true, itemID = 43231, makes = 5 }
recipes[BLINDING] = { free = false, itemID = 5530 }
recipes[CLOAK] = { free = true, itemID = 43231, type = Enum.TradeskillRecipeType.Enchant }

local function Select(page, recipeID, fields)
    local info = { recipeID = recipeID, learned = true, canCreateMultiple = true }
    for key, value in pairs(fields or {}) do info[key] = value end
    page.SchematicForm.recipeInfo = info
    page:ValidateControls()
end

local function Controls(page)
    local amount, createAll, create
    for _, child in ipairs(page.children) do
        if child.template == "NumericInputSpinnerTemplate" then amount = child
        elseif child.template == "SharedButtonSmallTemplate" then
            if child.allPoints == page.CreateButton then create = child else createAll = child end
        end
    end
    return amount, createAll, create
end

local function Load(isForever, addOnLoaded)
    H.carpenter({ Client = { isForever = isForever, isMainline = true } })
    C_AddOns = { IsAddOnLoaded = function(name) return addOnLoaded and name == "Blizzard_Professions" end }
    H.load("Modules/ForeverCraftAmount.lua")
end

local function FireAddOnLoaded(name)
    for _, frame in ipairs(H.createdFrames) do
        if frame.events.ADDON_LOADED then frame.scripts.OnEvent(frame, "ADDON_LOADED", name) end
    end
end

-- =========================
-- WoW Forever
-- =========================
-- Backpack: 3 free slots and a stack of 15 poisons; a quiver's room doesn't
-- count. 3 * 20 + 5 = 65.
bags[0] = { family = 0, free = 3, size = 16, slots = { [1] = { itemID = 43231, stackCount = 15 }, [2] = { itemID = 5530, stackCount = 2 } } }
bags[1] = { family = 1, free = 10, size = 10, slots = {} }

ProfessionsFrame = nil
Load(true, false)
local page = NewPage()
ProfessionsFrame = { CraftingPage = page }
FireAddOnLoaded("Blizzard_Bank")
local amount = Controls(page)
assertEqual(amount, nil, "nothing is made before the profession window loads")
FireAddOnLoaded("Blizzard_Professions")
local createAll, create
amount, createAll, create = Controls(page)
if not (amount and createAll and create) then fail("the amount box, Create All and Create should be made") end
assertEqual(amount.allPoints, page.CreateMultipleInputBox, "the amount box sits where the game's does")
assertEqual(createAll.points[1][2], page.CreateAllButton, "Create All sits where the game's does")
assertEqual(amount.shown, false, "with no recipe chosen, nothing shows")

Select(page, INSTANT)
assertEqual(amount.shown and createAll.shown and create.shown, true, "a recipe with no reagents shows all three")
assertEqual(page.CreateButton.shown, false, "the game's Create gives way to Carpenter's")
assertEqual(page.CreateAllButton.shown, false, "the game's own Create All stays hidden")
assertEqual(createAll.text, "Create All [65]", "Create All makes what the plain bags hold")
assertEqual(create.text, "Create", "Create keeps the game's wording")
assertEqual(amount:GetValue(), 1, "the amount starts at one")
assertEqual(amount.max, 65, "the amount goes up to what the bags hold")

amount:SetValue(20)
create:Click()
assertEqual(crafts[1].recipeID, INSTANT, "Create makes the chosen recipe")
assertEqual(crafts[1].count, 20, "Create makes the amount")
createAll:Click()
assertEqual(crafts[2].count, 65, "Create All makes all the bags hold")

-- The amount stays from one poison to the next, within the bags' room.
Select(page, INSTANT, { level = 2 })
assertEqual(amount:GetValue(), 20, "the amount is kept")
bags[0].free = 0
page:ValidateControls()
assertEqual(amount:GetValue(), 5, "the amount is cut to what still fits")
assertEqual(createAll.text, "Create All [5]", "Create All counts what still fits")

-- A recipe that makes five at a time counts crafts, not items.
Select(page, FLASK)
assertEqual(createAll.text, "Create All [1]", "five poisons a craft fit once in five free spaces")
Select(page, INSTANT)

-- Full bags: one can still be tried, as with the game's Create.
bags[0].slots[1].stackCount = 20
page:ValidateControls()
assertEqual(amount.enabled, false, "full bags leave no amount to choose")
assertEqual(createAll.enabled, false, "full bags leave nothing for Create All")
assertEqual(create.enabled, true, "Create still works with full bags")
create:Click()
assertEqual(crafts[3] and crafts[3].count, 1, "with no amount, Create makes one")
bags[0].free, bags[0].slots[1].stackCount = 3, 15

-- A reason the game won't craft carries over, tooltip and all.
page.disabledReason = "Recipe on cooldown"
page:ValidateControls()
assertEqual(create.enabled, false, "the game's disabled Create disables Carpenter's")
assertEqual(createAll.enabled, false, "and Create All")
assertEqual(amount.enabled, false, "and the amount")
assertEqual(create.tooltipText, "Recipe on cooldown", "the game's reason shows on Create")
page.disabledReason = nil
page:ValidateControls()
assertEqual(create.enabled and createAll.enabled and amount.enabled, true, "enabled again with the game's Create")

-- Recipes the game handles itself are left to it.
Select(page, BLINDING)
assertEqual(amount.shown or createAll.shown or create.shown, false, "a recipe with reagents keeps the game's controls")
assertEqual(page.CreateButton.shown, true, "and the game's Create")
local craftCount = #crafts
create:Click()
createAll:Click()
assertEqual(#crafts, craftCount, "hidden buttons make nothing")
page.multipleForFree = true
Select(page, INSTANT)
assertEqual(amount.shown, false, "should the game show its own for free recipes, Carpenter's stay away")
assertEqual(page.CreateButton.shown, true, "and leave the game's Create")
page.multipleForFree = nil
page.recrafting = true
Select(page, BLINDING)
assertEqual(amount.shown, false, "a recipe whose reagents the game counts keeps the game's controls")
page.recrafting = nil
Select(page, INSTANT, { canCreateMultiple = false })
assertEqual(amount.shown, false, "a recipe the game makes one at a time gets no amount box")
Select(page, CLOAK)
assertEqual(amount.shown, false, "an enchant gets no amount box")
Select(page, INSTANT, { learned = false })
assertEqual(amount.shown or create.shown, false, "an unlearned recipe gets nothing")
assertEqual(page.CreateButton.shown, false, "and the game hides its own Create")
gamepad = true
Select(page, INSTANT)
assertEqual(amount.shown, false, "the gamepad interface keeps the game's controls")
gamepad = false

-- The amount box holds three digits.
bags[2] = { family = 0, free = 60, size = 60, slots = {} }
Select(page, INSTANT)
assertEqual(createAll.text, "Create All [999]", "Create All stops at what the amount box can hold")
bags[2] = nil

-- The page validates through a function it kept before the hook; the next
-- frame Carpenter's controls follow.
Select(page, INSTANT)
page.SchematicForm.recipeInfo = { recipeID = BLINDING, learned = true, canCreateMultiple = true }
local before = validateCalls
for _, entry in ipairs(callbacks["Professions.TransactionUpdated"]) do entry.func(entry.owner) end
assertEqual(validateCalls, before + 1, "the page's own callback validated")
assertEqual(amount.shown, true, "the controls wait for the next frame")
H.runTimers()
assertEqual(amount.shown, false, "the next frame the controls follow the page")

-- The profession window loaded before Carpenter.
local loadedPage = NewPage()
ProfessionsFrame = { CraftingPage = loadedPage }
Load(true, true)
Select(loadedPage, INSTANT)
local loadedAmount = Controls(loadedPage)
assertEqual(loadedAmount and loadedAmount.shown, true, "a window loaded first gets the controls at once")

-- =========================
-- Other clients
-- =========================
local retailPage = NewPage()
ProfessionsFrame = { CraftingPage = retailPage }
Load(false, true)
FireAddOnLoaded("Blizzard_Professions")
Select(retailPage, INSTANT)
assertEqual((Controls(retailPage)), nil, "other clients get nothing")
assertEqual(retailPage.CreateButton.shown, true, "other clients keep the game's Create")

print("forever-craft-amount fixtures passed")
