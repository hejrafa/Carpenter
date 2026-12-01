--[[ Carpenter - Trinket Drawer ]]
-- Swaps trinkets from the action bar. Two macros use the top and bottom
-- trinket slots (13 and 14), so a click or keybind uses whatever is worn
-- there. Hovering one on an action bar opens a drawer above the button with
-- the trinkets in your bags; clicking one equips it in that slot.
--
-- Any macro whose /use line names slot 13 or 14 opens the drawer, so macros
-- of your own work too. The drawer is the game's menu box holding buttons in
-- the action bar's own frame, but it is Carpenter's own frame: the action
-- buttons only get an OnEnter hook, and nothing is written to them. The game
-- refuses gear swaps in combat and while dead, so a pick made then waits and
-- goes on as soon as it can.
local _, ns = ...
ns = ns or {}
ns.Private = ns.Private or {}

local TrinketDrawer = {}
ns.Private.TrinketDrawer = TrinketDrawer

local FEATURE_KEY = "trinketDrawerEnabled"

local Secret = Carpenter and Carpenter.Secret or {}
local IsSecret = Secret.IsSecret or function() return false end
local ReadableNumber = Secret.ReadableNumber or function(value)
    if type(value) == "number" then return value end
end
local ReadableString = Secret.ReadableString or function(value)
    if type(value) == "string" and value ~= "" then return value end
end
local ReadableBool = Secret.ReadableBool or function(func, ...)
    if type(func) ~= "function" then return nil end
    local ok, value = pcall(func, ...)
    if not ok then return nil end
    return value == true
end

local TRINKET_SLOTS = { 13, 14 }
TrinketDrawer.Macros = {
    { name = "CarpenterTrink13", slot = 13 },
    { name = "CarpenterTrink14", slot = 14 },
}
-- The question mark lets the macro show the trinket it uses.
local MACRO_ICON = 134400

local MAX_ROWS = 6
local LEAVE_DELAY = 0.2
TrinketDrawer.MaxRows = MAX_ROWS
TrinketDrawer.LeaveDelay = LEAVE_DELAY

-- The drawer is the game's own menu box, the one its right-click menus use,
-- with the room Blizzard leaves around a menu's content (MenuTemplates.lua):
-- WoW Forever's dark box, or Classic's over a black fill.
local MENU_STYLES = {
    modern = {
        atlas = "common-dropdown-bg",
        alpha = 0.925,
        outset = { left = 10, top = 3, right = 10, bottom = 3 },
        inset = { left = 8, top = 8, right = 8, bottom = 15 },
    },
    classic = {
        atlas = "common-dropdown-classic-bg",
        fill = 0.8,
        fillInset = 6,
        outset = { left = 3, top = 3, right = 3, bottom = 4 },
        inset = { left = 8, top = 10, right = 8, bottom = 10 },
    },
}
TrinketDrawer.MenuStyles = MENU_STYLES

-- The buttons wear the action bar's own frame: WoW Forever's modern
-- atlases, or Classic's quickslot.
local MODERN_ART = {
    normal = "UI-HUD-ActionBar-IconFrame",
    pushed = "UI-HUD-ActionBar-IconFrame-Down",
    highlight = "UI-HUD-ActionBar-IconFrame-Mouseover",
    mask = "UI-HUD-ActionBar-IconFrame-Mask",
}
local CLASSIC_ART = {
    normal = "Interface\\Buttons\\UI-Quickslot2",
    pushed = "Interface\\Buttons\\UI-Quickslot-Depress",
    highlight = "Interface\\Buttons\\ButtonHilight-Square",
    checked = "Interface\\Buttons\\CheckButtonHilight",
}
local DEFAULT_SIZE = 36

local GetNumSlots = (C_Container and C_Container.GetContainerNumSlots) or _G.GetContainerNumSlots
local GetBagItemID = (C_Container and C_Container.GetContainerItemID) or _G.GetContainerItemID
local GetBagItemLink = (C_Container and C_Container.GetContainerItemLink) or _G.GetContainerItemLink
local GetBagItemCooldown = (C_Container and C_Container.GetContainerItemCooldown) or _G.GetContainerItemCooldown
local PickupBagItem = (C_Container and C_Container.PickupContainerItem) or _G.PickupContainerItem
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
local GetActionText = (C_ActionBar and C_ActionBar.GetActionText) or _G.GetActionText

local active = false
local drawer
local buttons = {}
local queued = {}
local hookedButtons = {}

local function IsModern()
    local client = Carpenter and Carpenter.Client
    return client and client.isMainline == true
end

local function MenuStyle()
    return IsModern() and MENU_STYLES.modern or MENU_STYLES.classic
end

-- =========================
-- Macros
-- =========================
-- /use and /cast both take an inventory slot, in any language.
local useCommands
local function UseCommands()
    if useCommands then return useCommands end
    useCommands = { ["/use"] = true, ["/cast"] = true }
    for _, prefix in ipairs({ "SLASH_USE", "SLASH_CAST" }) do
        for index = 1, 9 do
            local command = _G[prefix .. index]
            if type(command) == "string" then useCommands[command:lower()] = true end
        end
    end
    return useCommands
end

-- The trinket slot a macro uses: the first /use line that names 13 or 14,
-- with or without [conditions].
function TrinketDrawer.SlotFromMacroBody(body)
    if type(body) ~= "string" then return nil end
    local commands = UseCommands()
    for line in body:gmatch("[^\r\n]+") do
        local command, argument = line:match("^%s*(/%S+)%s*(.-)%s*$")
        if command and commands[command:lower()] then
            argument = (argument:gsub("%b[]", "")):match("^%s*(.-)%s*$")
            local slot = tonumber(argument)
            if slot == 13 or slot == 14 then return slot end
        end
    end
    return nil
end

function TrinketDrawer.MacroBody(slot)
    return "#showtooltip\n/use " .. slot
end

-- The trinket slot the action on a button uses, when it holds such a macro.
function TrinketDrawer.SlotForButton(button)
    local action = ReadableNumber(button and button.action)
    if not action or action <= 0 or type(GetActionInfo) ~= "function" then return nil end
    local ok, actionType = pcall(GetActionInfo, action)
    if not ok or IsSecret(actionType) or actionType ~= "macro" then return nil end
    if type(GetActionText) ~= "function" or type(GetMacroIndexByName) ~= "function" then return nil end
    local okText, name = pcall(GetActionText, action)
    name = okText and ReadableString(name)
    if not name then return nil end
    local index = GetMacroIndexByName(name)
    if not index or index == 0 or type(GetMacroInfo) ~= "function" then return nil end
    local _, _, body = GetMacroInfo(index)
    return TrinketDrawer.SlotFromMacroBody(ReadableString(body))
end

-- Account-wide, since every character's trinkets sit in the same slots. A
-- macro already there under the name is left as it is.
function TrinketDrawer.CreateMacros()
    if not active then return end
    if InCombatLockdown and InCombatLockdown() then
        Carpenter:AfterCombat("TrinketDrawerMacros", TrinketDrawer.CreateMacros)
        return
    end
    if type(GetMacroIndexByName) ~= "function" or type(CreateMacro) ~= "function" then return end
    for _, macro in ipairs(TrinketDrawer.Macros) do
        local index = GetMacroIndexByName(macro.name)
        if not index or index == 0 then
            local numAccount = type(GetNumMacros) == "function" and GetNumMacros()
            if numAccount and numAccount >= (MAX_ACCOUNT_MACROS or 36) then return end
            pcall(CreateMacro, macro.name, MACRO_ICON, TrinketDrawer.MacroBody(macro.slot), nil)
        end
    end
end

-- =========================
-- Trinkets
-- =========================
local function IsTrinket(itemID)
    if not itemID or not GetItemInfoInstant then return false end
    local _, _, _, equipLoc = GetItemInfoInstant(itemID)
    return equipLoc == "INVTYPE_TRINKET"
end

-- Too low a level to wear it, as far as the game has told us.
local function IsWearable(item)
    if not GetItemInfo then return true end
    local _, _, _, _, minLevel = GetItemInfo(item.link or item.itemID)
    if not minLevel or minLevel <= 0 or not UnitLevel then return true end
    return UnitLevel("player") >= minLevel
end

-- Every trinket in the bags, in bag order.
function TrinketDrawer.CollectTrinkets()
    local items = {}
    if not GetNumSlots or not GetBagItemID then return items end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, GetNumSlots(bag) or 0 do
            local itemID = GetBagItemID(bag, slot)
            if itemID and IsTrinket(itemID) then
                local _, _, _, _, icon = GetItemInfoInstant(itemID)
                items[#items + 1] = {
                    bag = bag,
                    slot = slot,
                    itemID = itemID,
                    link = GetBagItemLink and GetBagItemLink(bag, slot) or nil,
                    icon = icon,
                }
            end
        end
    end
    return items
end

local function SameItem(a, b)
    if not a or not b or a.itemID ~= b.itemID then return false end
    return a.link == nil or b.link == nil or a.link == b.link
end

-- Where a queued pick sits now: the exact copy first, else any of the item.
local function FindInBags(pick)
    local fallback
    for _, item in ipairs(TrinketDrawer.CollectTrinkets()) do
        if item.itemID == pick.itemID then
            if pick.link == nil or item.link == pick.link then return item end
            fallback = fallback or item
        end
    end
    return fallback
end

local function CanSwap()
    if InCombatLockdown and InCombatLockdown() then return false end
    if ReadableBool(UnitAffectingCombat, "player") then return false end
    if ReadableBool(UnitIsDeadOrGhost, "player") then return false end
    return true
end

-- The bag copy goes straight onto the slot, so a twin of the other trinket
-- never moves instead. A Bind on Equip trinket asks first, as on the
-- character sheet. Whatever the game refuses goes back to the bag.
function TrinketDrawer.Equip(slot, item)
    if not item or not PickupBagItem or type(EquipCursorItem) ~= "function" then return false end
    if type(CursorHasItem) == "function" and CursorHasItem() then return false end
    -- A swap puts the old trinket where the new one was, so a second click
    -- before the drawer catches up would put it straight back on.
    if not GetBagItemID or GetBagItemID(item.bag, item.slot) ~= item.itemID then return false end
    if item.link and GetBagItemLink and GetBagItemLink(item.bag, item.slot) ~= item.link then return false end
    PickupBagItem(item.bag, item.slot)
    if type(CursorHasItem) == "function" and not CursorHasItem() then return false end
    EquipCursorItem(slot)
    if type(CursorHasItem) == "function" and CursorHasItem() and type(ClearCursor) == "function" then
        ClearCursor()
    end
    return true
end

-- =========================
-- Waiting out combat and death
-- =========================
local waitFrame = CreateFrame("Frame")
local WAIT_EVENTS = { "PLAYER_REGEN_ENABLED", "PLAYER_ALIVE", "PLAYER_UNGHOST" }

local Refresh

function TrinketDrawer.IsQueued(slot, item)
    return SameItem(queued[slot], item)
end

function TrinketDrawer.GetQueued(slot)
    return queued[slot]
end

function TrinketDrawer.RunQueue()
    if not next(queued) then
        waitFrame:UnregisterAllEvents()
        return
    end
    if not CanSwap() then return end
    waitFrame:UnregisterAllEvents()
    for _, slot in ipairs(TRINKET_SLOTS) do
        local pick = queued[slot]
        queued[slot] = nil
        local item = pick and FindInBags(pick)
        if item then TrinketDrawer.Equip(slot, item) end
    end
    if Refresh then Refresh() end
end
waitFrame:SetScript("OnEvent", function() TrinketDrawer.RunQueue() end)

-- Equips now, or once combat or death allows it. Picking the waiting trinket
-- again takes it back.
function TrinketDrawer.Pick(slot, item)
    if not item then return end
    if SameItem(queued[slot], item) then
        queued[slot] = nil
    elseif CanSwap() then
        queued[slot] = nil
        TrinketDrawer.Equip(slot, item)
    else
        queued[slot] = { itemID = item.itemID, link = item.link }
        for _, event in ipairs(WAIT_EVENTS) do waitFrame:RegisterEvent(event) end
    end
    if not next(queued) then waitFrame:UnregisterAllEvents() end
    if Refresh then Refresh() end
end

-- =========================
-- Drawer
-- =========================
local function UpdateCooldown(button)
    local item = button.item
    local cooldown = button.Cooldown
    if not item or not cooldown then return end
    local start, duration, enable
    if GetBagItemCooldown then
        start, duration, enable = GetBagItemCooldown(item.bag, item.slot)
    end
    start, duration = ReadableNumber(start), ReadableNumber(duration)
    local running = not IsSecret(enable) and (enable == true or enable == 1)
    if running and start and duration and start > 0 and duration > 0 then
        cooldown:SetCooldown(start, duration)
    elseif cooldown.Clear then
        cooldown:Clear()
    else
        cooldown:SetCooldown(0, 0)
    end
end

local function OnSlotEnter(button)
    local item = button.item
    if not item or not GameTooltip then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(item.bag, item.slot)
    GameTooltip:Show()
end

local function OnSlotLeave()
    if GameTooltip then GameTooltip:Hide() end
end

local function OnSlotClick(button)
    local item = button.item
    if not item or not drawer or not drawer.slot then return end
    -- Shift-click links it, as in the bags.
    if item.link and type(HandleModifiedItemClick) == "function" and HandleModifiedItemClick(item.link) then return end
    TrinketDrawer.Pick(drawer.slot, item)
end

local function CreateSlotButton()
    local button = CreateFrame("Button", nil, drawer)
    button:RegisterForClicks("LeftButtonUp")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetAllPoints(button)
    button.Icon = icon

    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.Cooldown = cooldown

    -- Lit while the trinket waits for combat to end.
    local queuedGlow = button:CreateTexture(nil, "OVERLAY")
    queuedGlow:SetBlendMode("ADD")
    queuedGlow:Hide()
    button.QueuedGlow = queuedGlow

    button.modernArt = IsModern() and button.SetNormalAtlas ~= nil
    if button.modernArt then
        -- The mask keeps its own size, centred, as in ActionButtonTemplate:
        -- only its middle 40 of 64 pixels let the icon through.
        if button.CreateMaskTexture and icon.AddMaskTexture then
            local mask = button:CreateMaskTexture()
            mask:SetAtlas(MODERN_ART.mask)
            mask:SetPoint("CENTER", icon, "CENTER", 0, 0)
            icon:AddMaskTexture(mask)
            button.IconMask = mask
        end
        button:SetNormalAtlas(MODERN_ART.normal)
        button:SetPushedAtlas(MODERN_ART.pushed)
        button:SetHighlightAtlas(MODERN_ART.highlight, "ADD")
        queuedGlow:SetAtlas(MODERN_ART.highlight)
    else
        button:SetNormalTexture(CLASSIC_ART.normal)
        button:SetPushedTexture(CLASSIC_ART.pushed)
        button:SetHighlightTexture(CLASSIC_ART.highlight, "ADD")
        queuedGlow:SetTexture(CLASSIC_ART.checked)
        queuedGlow:SetAllPoints(button)
        cooldown:SetAllPoints(button)
    end

    button:SetScript("OnEnter", OnSlotEnter)
    button:SetScript("OnLeave", OnSlotLeave)
    button:SetScript("OnClick", OnSlotClick)
    return button
end

-- The frame art hangs a little past the icon, as on the bars.
local function SizeSlotButton(button, size)
    button:SetSize(size, size)
    if button.modernArt then
        local frameWidth = size * 46 / 45
        for _, texture in ipairs({ button:GetNormalTexture(), button:GetPushedTexture(), button:GetHighlightTexture(), button.QueuedGlow }) do
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
            texture:SetSize(frameWidth, size)
        end
        if button.IconMask then
            button.IconMask:SetSize(size * 64 / 45, size * 64 / 45)
        end
        local inset = size * 3 / 45
        button.Cooldown:ClearAllPoints()
        button.Cooldown:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
        button.Cooldown:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    else
        local normal = button:GetNormalTexture()
        normal:ClearAllPoints()
        normal:SetPoint("CENTER", button, "CENTER", 0, -size / 36)
        normal:SetSize(size * 66 / 36, size * 66 / 36)
    end
end

local function SetSlotItem(button, item, slot)
    button.item = item
    button.Icon:SetTexture(item.icon)
    if IsWearable(item) then
        button.Icon:SetVertexColor(1, 1, 1)
    else
        button.Icon:SetVertexColor(1, 0.25, 0.25)
    end
    button.QueuedGlow:SetShown(TrinketDrawer.IsQueued(slot, item))
    UpdateCooldown(button)
end

local function UpdateCooldowns()
    for _, button in ipairs(buttons) do
        if button:IsShown() then UpdateCooldown(button) end
    end
end

-- The menu box reaches past the drawer for its shadow and edge.
local function CreateBackground()
    local style = MenuStyle()
    local background = drawer:CreateTexture(nil, "BACKGROUND", nil, 1)
    background:SetAtlas(style.atlas)
    background:SetPoint("TOPLEFT", drawer, "TOPLEFT", -style.outset.left, style.outset.top)
    background:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", style.outset.right, -style.outset.bottom)
    if style.alpha then background:SetAlpha(style.alpha) end
    drawer.Background = background
    if style.fill then
        local fill = drawer:CreateTexture(nil, "BACKGROUND", nil, 0)
        fill:SetColorTexture(0, 0, 0, style.fill)
        fill:SetPoint("TOPLEFT", background, "TOPLEFT", style.fillInset, -style.fillInset)
        fill:SetPoint("BOTTOMRIGHT", background, "BOTTOMRIGHT", -style.fillInset, style.fillInset)
        drawer.Fill = fill
    end
end

-- Opens up unless the screen's top edge is too close, then down.
local function FitsAbove(owner, height)
    local top = owner:GetTop()
    local screenTop = UIParent:GetTop()
    if not top or not screenTop then return true end
    return (top + height) * owner:GetEffectiveScale() <= screenTop * UIParent:GetEffectiveScale()
end

local function Layout(owner, slot, items)
    -- The drawer takes the button's own size and scale, whatever bar it's on.
    drawer:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
    local size = owner:GetWidth()
    if not size or size <= 0 then size = DEFAULT_SIZE end
    local gap = math.max(2, math.floor(size / 10 + 0.5))
    local inset = MenuStyle().inset

    local count = #items
    local columns = math.ceil(count / MAX_ROWS)
    local rows = math.min(count, MAX_ROWS)
    local width = columns * size + (columns - 1) * gap + inset.left + inset.right
    local height = rows * size + (rows - 1) * gap + inset.top + inset.bottom
    drawer:SetSize(width, height)

    -- The first trinket sits right over the button, nearest to it.
    local up = FitsAbove(owner, height)
    drawer.up = up
    drawer:ClearAllPoints()
    if up then
        drawer:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", -inset.left, 0)
    else
        drawer:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", -inset.left, 0)
    end

    for index, item in ipairs(items) do
        local button = buttons[index]
        if not button then
            button = CreateSlotButton()
            buttons[index] = button
        end
        SizeSlotButton(button, size)
        local column = math.floor((index - 1) / MAX_ROWS)
        local row = (index - 1) % MAX_ROWS
        local x = inset.left + column * (size + gap)
        button:ClearAllPoints()
        if up then
            button:SetPoint("BOTTOMLEFT", drawer, "BOTTOMLEFT", x, inset.bottom + row * (size + gap))
        else
            button:SetPoint("TOPLEFT", drawer, "TOPLEFT", x, -(inset.top + row * (size + gap)))
        end
        SetSlotItem(button, item, slot)
        button:Show()
    end
    for index = count + 1, #buttons do
        buttons[index].item = nil
        buttons[index]:Hide()
    end
end

local function OnDrawerUpdate(self, elapsed)
    local owner = self.owner
    if not owner or not owner:IsVisible() then
        TrinketDrawer.Close()
        return
    end
    if self:IsMouseOver() or owner:IsMouseOver() then
        self.away = 0
        return
    end
    self.away = (self.away or 0) + (elapsed or 0)
    if self.away >= LEAVE_DELAY then TrinketDrawer.Close() end
end

local function OnDrawerEvent(_, event)
    if event == "BAG_UPDATE_COOLDOWN" then
        UpdateCooldowns()
    else
        Refresh()
    end
end

local function EnsureDrawer()
    if drawer then return drawer end
    drawer = CreateFrame("Frame", "CarpenterTrinketDrawer", UIParent)
    drawer:Hide()
    drawer:SetFrameStrata("DIALOG")
    drawer:SetClampedToScreen(true)
    drawer:EnableMouse(true)
    CreateBackground()
    drawer:SetScript("OnUpdate", OnDrawerUpdate)
    drawer:SetScript("OnEvent", OnDrawerEvent)
    drawer:SetScript("OnShow", function(self)
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("BAG_UPDATE_COOLDOWN")
    end)
    drawer:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self.owner, self.slot = nil, nil
    end)
    TrinketDrawer.Drawer = drawer
    TrinketDrawer.Buttons = buttons
    return drawer
end

function TrinketDrawer.Open(owner, slot)
    if not active or not owner or not slot then return end
    -- Not while something is being dragged onto the bars.
    if type(GetCursorInfo) == "function" and GetCursorInfo() then return end
    local items = TrinketDrawer.CollectTrinkets()
    if #items == 0 then
        TrinketDrawer.Close()
        return
    end
    EnsureDrawer()
    drawer.owner, drawer.slot, drawer.away = owner, slot, 0
    Layout(owner, slot, items)
    drawer:Show()
end

function TrinketDrawer.Close()
    if drawer and drawer:IsShown() then drawer:Hide() end
end

-- After a swap or a bag change, while the drawer is open.
Refresh = function()
    if not drawer or not drawer:IsShown() then return end
    TrinketDrawer.Open(drawer.owner, drawer.slot)
end
TrinketDrawer.Refresh = Refresh

-- =========================
-- Action buttons
-- =========================
local function OnActionButtonEnter(button)
    if not active then return end
    local slot = TrinketDrawer.SlotForButton(button)
    if slot then
        TrinketDrawer.Open(button, slot)
    elseif drawer and drawer:IsShown() and drawer.owner ~= button then
        TrinketDrawer.Close()
    end
end

-- Hooks are added out of combat, and once per button.
function TrinketDrawer.HookActionButtons()
    if InCombatLockdown and InCombatLockdown() then
        Carpenter:AfterCombat("TrinketDrawerHooks", TrinketDrawer.HookActionButtons)
        return
    end
    local registry = _G.ActionBarButtonEventsFrame
    local frames = type(registry) == "table" and registry.frames
    if type(frames) ~= "table" then return end
    for _, button in pairs(frames) do
        if type(button) == "table" and not hookedButtons[button] and button.HookScript then
            hookedButtons[button] = true
            button:HookScript("OnEnter", OnActionButtonEnter)
        end
    end
end

-- =========================
-- Feature
-- =========================
local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function()
    TrinketDrawer.HookActionButtons()
    -- Account macros load with the world; creating one before would make a
    -- second copy.
    Carpenter:Defer("TrinketDrawer:macros", 1.5, TrinketDrawer.CreateMacros)
end)

local feature = {}

function feature:Enable()
    active = true
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    if IsLoggedIn and IsLoggedIn() then
        TrinketDrawer.HookActionButtons()
        Carpenter:Defer("TrinketDrawer:macros", 0.5, TrinketDrawer.CreateMacros)
    end
end

function feature:Disable()
    active = false
    eventFrame:UnregisterAllEvents()
    waitFrame:UnregisterAllEvents()
    Carpenter:CancelAfterCombat("TrinketDrawerMacros")
    queued = {}
    TrinketDrawer.Close()
end

if Carpenter and Carpenter.RegisterFeature then
    Carpenter:RegisterFeature(FEATURE_KEY, feature)
end
