--[[ Carpenter - Trinket Drawer ]]
-- Swaps trinkets from the action bar. Two macros use the top and bottom
-- trinket slots (13 and 14), so a click or keybind uses whatever is worn
-- there. Hovering one on an action bar opens a drawer above the button with
-- the trinkets in your bags; clicking one equips it in that slot.
--
-- Any macro whose /use line names slot 13 or 14 opens the drawer, so macros
-- of your own work too. The drawer is built from the character sheet's
-- equipment flyout art, but it is Carpenter's own frame: the action buttons
-- only get an OnEnter hook, and nothing is written to them. The game refuses
-- gear swaps in combat and while dead, so a pick made then waits and goes on
-- as soon as it can.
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

-- The game's own gear picker: the character sheet's equipment flyout, with
-- its background and item buttons. Its sizes are EquipmentFlyout.lua's: 37
-- wide slots, 41 apart across and 42 down, the first 8 in and 7 down.
local FLYOUT_ART = "Interface\\PaperDollInfoFrame\\UI-GearManager-Flyout"
local SLOT_SIZE, SLOT_PITCH_X, SLOT_PITCH_Y = 37, 41, 42
local SLOT_LEFT, SLOT_TOP = 8, 7
TrinketDrawer.SlotSize = SLOT_SIZE
TrinketDrawer.SlotLeft = SLOT_LEFT
TrinketDrawer.SlotTop = SLOT_TOP

-- The background comes in rows of five. A column is cut from them the way
-- Blizzard cuts a single slot: the left half of the first slot meets the
-- right half of the last, and a middle strip spans one slot centre to the
-- next. One trinket gets Blizzard's own single slot.
local FLYOUT_COLUMNS = {
    left = { 0, 25 / 256, 25 },
    middle = { 25 / 256, 66 / 256, 41 },
    right = { 189 / 256, 214 / 256, 25 },
}
local FLYOUT_ROWS = {
    top = { 0, 0.19140625, 49 },
    middle = { 0.19140625, 0.35546875, 42 },
    bottom = { 0.35546875, 0.546875, 49 },
}
local FLYOUT_ONE_SLOT = {
    { 0, 0.09765625, 0.5546875, 0.77734375, 25, 54 },
    { 0.41796875, 0.51171875, 0.5546875, 0.77734375, 24, 54 },
}

-- ItemButton's art: the quickslot frame and the quality border. WoW
-- Forever's ItemButton also rounds the icon and frame with an icon mask.
local ITEM_ART = {
    normal = "Interface\\Buttons\\UI-Quickslot2",
    pushed = "Interface\\Buttons\\UI-Quickslot-Depress",
    highlight = "Interface\\Buttons\\ButtonHilight-Square",
    checked = "Interface\\Buttons\\CheckButtonHilight",
    border = "Interface\\Common\\WhiteIconFrame",
    mask = "Interface\\Common\\common-iconmask",
}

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

local backgroundPieces = {}

local function MasksIcons()
    local client = Carpenter and Carpenter.Client
    return client and client.isMainline == true
end

-- Uncommon and better get a coloured border, as in the bags.
local function QualityColor(quality)
    if not quality or quality < 2 then return nil end
    if ColorManager and ColorManager.GetColorDataForBagItemQuality then
        return ColorManager.GetColorDataForBagItemQuality(quality)
    end
    return (BAG_ITEM_QUALITY_COLORS and BAG_ITEM_QUALITY_COLORS[quality])
        or (ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality])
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
    button:SetSize(SLOT_SIZE, SLOT_SIZE)
    button:RegisterForClicks("LeftButtonUp")

    local icon = button:CreateTexture(nil, "BORDER")
    icon:SetAllPoints(button)
    button.Icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture(ITEM_ART.border)
    border:SetSize(SLOT_SIZE, SLOT_SIZE)
    border:SetPoint("CENTER", button, "CENTER", 0, 0)
    border:Hide()
    button.IconBorder = border

    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(button)
    button.Cooldown = cooldown

    -- Lit while the trinket waits for combat to end.
    local queuedGlow = button:CreateTexture(nil, "OVERLAY", nil, 1)
    queuedGlow:SetTexture(ITEM_ART.checked)
    queuedGlow:SetBlendMode("ADD")
    queuedGlow:SetAllPoints(button)
    queuedGlow:Hide()
    button.QueuedGlow = queuedGlow

    button:SetNormalTexture(ITEM_ART.normal)
    local normal = button:GetNormalTexture()
    normal:ClearAllPoints()
    normal:SetPoint("CENTER", button, "CENTER", 0, -1)
    normal:SetSize(64, 64)
    button:SetPushedTexture(ITEM_ART.pushed)
    button:SetHighlightTexture(ITEM_ART.highlight, "ADD")

    if MasksIcons() and button.CreateMaskTexture and icon.AddMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetTexture(ITEM_ART.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(button)
        icon:AddMaskTexture(mask)
        normal:AddMaskTexture(mask)
        button:GetPushedTexture():AddMaskTexture(mask)
    end

    button:SetScript("OnEnter", OnSlotEnter)
    button:SetScript("OnLeave", OnSlotLeave)
    button:SetScript("OnClick", OnSlotClick)
    return button
end

local function SetSlotItem(button, item, slot)
    button.item = item
    button.Icon:SetTexture(item.icon)
    local quality
    if GetItemInfo then
        local _, _, itemQuality = GetItemInfo(item.link or item.itemID)
        quality = itemQuality
    end
    local color = QualityColor(quality)
    if color then
        button.IconBorder:SetVertexColor(color.r, color.g, color.b)
        button.IconBorder:Show()
    else
        button.IconBorder:Hide()
    end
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

local function BackgroundPiece(index)
    local piece = backgroundPieces[index]
    if not piece then
        piece = drawer:CreateTexture(nil, "BACKGROUND")
        piece:SetTexture(FLYOUT_ART)
        backgroundPieces[index] = piece
    end
    piece:Show()
    return piece
end

-- Lays the flyout background out behind a grid of slots and returns its size.
local function LayoutBackground(columns, rows)
    local used = 0
    local function Place(x, y, width, height, left, right, top, bottom)
        used = used + 1
        local piece = BackgroundPiece(used)
        piece:ClearAllPoints()
        piece:SetPoint("TOPLEFT", drawer, "TOPLEFT", x, -y)
        piece:SetSize(width, height)
        piece:SetTexCoord(left, right, top, bottom)
    end

    local width, height = 0, 0
    if columns == 1 and rows == 1 then
        for _, part in ipairs(FLYOUT_ONE_SLOT) do
            Place(width, 0, part[5], part[6], part[1], part[2], part[3], part[4])
            width = width + part[5]
        end
        height = FLYOUT_ONE_SLOT[1][6]
    else
        local xs = { FLYOUT_COLUMNS.left }
        for _ = 2, columns do xs[#xs + 1] = FLYOUT_COLUMNS.middle end
        xs[#xs + 1] = FLYOUT_COLUMNS.right
        local ys = { FLYOUT_ROWS.top }
        for _ = 3, rows do ys[#ys + 1] = FLYOUT_ROWS.middle end
        ys[#ys + 1] = FLYOUT_ROWS.bottom
        for _, row in ipairs(ys) do
            local x = 0
            for _, column in ipairs(xs) do
                Place(x, height, column[3], row[3], column[1], column[2], row[1], row[2])
                x = x + column[3]
            end
            width = x
            height = height + row[3]
        end
    end
    for index = used + 1, #backgroundPieces do
        backgroundPieces[index]:Hide()
    end
    return width, height
end

-- Opens up unless the screen's top edge is too close, then down.
local function FitsAbove(owner, screenHeight)
    local top = owner:GetTop()
    local screenTop = UIParent:GetTop()
    if not top or not screenTop then return true end
    return top * owner:GetEffectiveScale() + screenHeight <= screenTop * UIParent:GetEffectiveScale()
end

local function Layout(owner, slot, items)
    -- Slots as big as the action button, whatever bar it's on.
    local ownerWidth = owner:GetWidth()
    if not ownerWidth or ownerWidth <= 0 then ownerWidth = SLOT_SIZE end
    local scale = owner:GetEffectiveScale() * ownerWidth / SLOT_SIZE
    drawer:SetScale(scale / UIParent:GetEffectiveScale())

    local count = #items
    local rows = math.min(count, MAX_ROWS)
    local columns = math.ceil(count / MAX_ROWS)
    local width, height = LayoutBackground(columns, rows)
    drawer:SetSize(width, height)

    -- The first slot sits right over the button, nearest to it.
    local up = FitsAbove(owner, height * scale)
    drawer.up = up
    drawer:ClearAllPoints()
    if up then
        drawer:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", -SLOT_LEFT, 0)
    else
        drawer:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", -SLOT_LEFT, 0)
    end

    for index, item in ipairs(items) do
        local button = buttons[index]
        if not button then
            button = CreateSlotButton()
            buttons[index] = button
        end
        local column = math.floor((index - 1) / rows)
        local fromOwner = (index - 1) % rows
        local row = up and (rows - 1 - fromOwner) or fromOwner
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", drawer, "TOPLEFT", SLOT_LEFT + column * SLOT_PITCH_X, -(SLOT_TOP + row * SLOT_PITCH_Y))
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
