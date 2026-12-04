--[[ Carpenter - Trinket Drawer ]]
-- Swaps trinkets from the action bar. Two macros use the top and bottom
-- trinket slots (13 and 14), so a click or keybind uses whatever is worn
-- there. Hovering one on an action bar opens a drawer above the button with
-- the trinkets in your bags; clicking one equips it in that slot. Drag a
-- trinket to reorder the drawer, right-click it to hide it, and hold Shift to
-- see hidden ones (right-click brings one back). Each slot keeps its own
-- order and hidden trinkets.
--
-- Any macro whose /use line names slot 13 or 14 opens the drawer, so macros
-- of your own work too. The drawer is a column of buttons in the action
-- bar's own frame, but it is Carpenter's own frame: the action buttons only
-- get an OnEnter hook, and nothing is written to them. The game refuses gear
-- swaps in combat and while dead, so a pick made then waits and goes on as
-- soon as it can.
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

-- As big as the bar's own buttons, close together, and a short step up from
-- the button they open from.
local SCALE = 1
local GAP = 2
local SPACING = 4
TrinketDrawer.Scale = SCALE
TrinketDrawer.Gap = GAP
TrinketDrawer.Spacing = SPACING

-- Trinkets ease toward their places (about 95% of the way in a sixth of a
-- second), fading in as they slide out of the button and out as they slide
-- back in.
local MOVE_SPEED = 18
local FADE_TIME = 0.15
local TOOLTIP_GAP = 4
TrinketDrawer.FadeTime = FADE_TIME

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
local dragging
-- The trinket macro button under the mouse, so holding Shift there opens a
-- drawer whose trinkets are all hidden.
local hoverOwner, hoverSlot

local function IsModern()
    local client = Carpenter and Carpenter.Client
    return client and client.isMainline == true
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

-- Saved for the account, for each trinket slot on its own and by item: the
-- order you dragged trinkets into, and the ones you hid.
local function SlotState(slot)
    if type(CarpenterDB) ~= "table" then return { order = {}, hidden = {} } end
    local slots = CarpenterDB.trinketDrawerSlots
    if type(slots) ~= "table" then
        slots = {}
        CarpenterDB.trinketDrawerSlots = slots
    end
    local state = slots[slot]
    if type(state) ~= "table" then
        state = {}
        slots[slot] = state
    end
    if type(state.order) ~= "table" then state.order = {} end
    if type(state.hidden) ~= "table" then state.hidden = {} end
    return state
end

-- The same, only read: a slot nobody has sorted stays unsaved.
local NOTHING = {}
local function SavedState(slot)
    local slots = type(CarpenterDB) == "table" and CarpenterDB.trinketDrawerSlots
    local state = type(slots) == "table" and slots[slot]
    if type(state) ~= "table" then return NOTHING, NOTHING end
    return type(state.order) == "table" and state.order or NOTHING,
        type(state.hidden) == "table" and state.hidden or NOTHING
end

local function ShowsHidden()
    return type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true
end

-- A slot's trinkets in the order you gave them there, the rest in bag order
-- after. Hidden ones only with showHidden.
local function SortedTrinkets(slot, showHidden)
    local order, hidden = SavedState(slot)
    local rank = {}
    for index, itemID in ipairs(order) do
        if rank[itemID] == nil then rank[itemID] = index end
    end
    local items = {}
    for index, item in ipairs(TrinketDrawer.CollectTrinkets()) do
        item.hidden = hidden[item.itemID] == true
        item.bagOrder = index
        if showHidden or not item.hidden then items[#items + 1] = item end
    end
    table.sort(items, function(a, b)
        local rankA, rankB = rank[a.itemID], rank[b.itemID]
        if rankA ~= rankB then
            if not rankA then return false end
            if not rankB then return true end
            return rankA < rankB
        end
        return a.bagOrder < b.bagOrder
    end)
    return items
end

-- A slot's drawer. Hidden trinkets only while Shift is held.
function TrinketDrawer.DrawerItems(slot)
    return SortedTrinkets(slot, ShowsHidden())
end

-- The trinket a slot goes back to when nothing tells which one it wore: the
-- first in its drawer that can be worn, leaving out hidden ones and any the
-- caller skips. Mount Speed Trinket takes it off the mount.
function TrinketDrawer.FirstChoice(slot, skip)
    for _, item in ipairs(SortedTrinkets(slot, false)) do
        if not (skip and skip(item.itemID)) and IsWearable(item) then return item.itemID end
    end
    return nil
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

-- Beside the drawer, level with the trinket, on the side facing the middle
-- of the screen, so it covers neither the drawer nor the bar.
local function OnSlotEnter(button)
    local item = button.item
    if dragging or not item or not GameTooltip or not drawer or drawer.closing then return end
    GameTooltip:SetOwner(button, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    local drawerX = drawer:GetCenter()
    local screenX = UIParent:GetCenter()
    local right = not (drawerX and screenX)
        or drawerX * drawer:GetEffectiveScale() < screenX * UIParent:GetEffectiveScale()
    local edge, tooltipEdge = right and "RIGHT" or "LEFT", right and "LEFT" or "RIGHT"
    local x = right and TOOLTIP_GAP or -TOOLTIP_GAP
    local ratio = drawer:GetEffectiveScale() / GameTooltip:GetEffectiveScale()
    if drawer.up then
        local y = ((button:GetBottom() or 0) - (drawer:GetBottom() or 0)) * ratio
        GameTooltip:SetPoint("BOTTOM" .. tooltipEdge, drawer, "BOTTOM" .. edge, x, y)
    else
        local y = ((button:GetTop() or 0) - (drawer:GetTop() or 0)) * ratio
        GameTooltip:SetPoint("TOP" .. tooltipEdge, drawer, "TOP" .. edge, x, y)
    end
    GameTooltip:SetBagItem(item.bag, item.slot)
    GameTooltip:Show()
end

local function OnSlotLeave()
    if GameTooltip then GameTooltip:Hide() end
end

-- Moves the trinket at one place in the drawer to another and keeps that
-- order for the drawer's slot, followed by the saved order of trinkets not
-- in the bags now.
function TrinketDrawer.Move(from, to)
    local items = drawer and drawer.items
    if not items or not items[from] or not items[to] or from == to or not drawer.slot then return end
    local state = SlotState(drawer.slot)
    table.insert(items, to, table.remove(items, from))
    local order, seen = {}, {}
    local function Add(itemID)
        if itemID and not seen[itemID] then
            seen[itemID] = true
            order[#order + 1] = itemID
        end
    end
    for _, item in ipairs(items) do Add(item.itemID) end
    for _, itemID in ipairs(state.order) do Add(itemID) end
    state.order = order
end

-- Hides a trinket from the open drawer's slot, or brings it back there.
function TrinketDrawer.ToggleHidden(item)
    if not item or not drawer or not drawer.slot then return end
    local hidden = SlotState(drawer.slot).hidden
    hidden[item.itemID] = (not hidden[item.itemID]) or nil
    if Refresh then Refresh() end
end

local function OnSlotClick(button, mouseButton)
    local item = button.item
    if not item or not drawer or not drawer.slot or drawer.closing then return end
    -- Right-click hides it, or brings a hidden one back.
    if mouseButton == "RightButton" then
        TrinketDrawer.ToggleHidden(item)
        return
    end
    -- Shift-click links it, as in the bags.
    if item.link and type(HandleModifiedItemClick) == "function" and HandleModifiedItemClick(item.link) then return end
    TrinketDrawer.Pick(drawer.slot, item)
end

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- Where a place in the drawer sits, from the drawer's edge by the button.
local function SlotPosition(index)
    local size = drawer.size
    local column = math.floor((index - 1) / MAX_ROWS)
    local row = (index - 1) % MAX_ROWS
    return column * (size + GAP), SPACING + row * (size + GAP)
end

local function PlaceButton(button)
    local point = drawer.up and "BOTTOMLEFT" or "TOPLEFT"
    button:ClearAllPoints()
    button:SetPoint(point, drawer, point, button.posX, drawer.up and button.posY or -button.posY)
end

local function ApplyAlpha(button)
    local hidden = button.item and button.item.hidden
    button:SetAlpha((hidden and 0.5 or 1) * (button.fade or 1))
end

-- The place the dragged trinket would drop into: the one under the mouse,
-- or back where it came from when the mouse is well away from the drawer.
local function DragTarget()
    local from = dragging.index
    local count = drawer.items and #drawer.items or 0
    local left, bottom, right, top = drawer:GetLeft(), drawer:GetBottom(), drawer:GetRight(), drawer:GetTop()
    if not left or not bottom or type(GetCursorPosition) ~= "function" or count == 0 then return from end
    local scale = drawer:GetEffectiveScale()
    local x, y = GetCursorPosition()
    x, y = x / scale, y / scale
    local size = drawer.size
    if x < left - size or x > right + size or y < bottom - size or y > top + size then return from end
    local pitch = size + GAP
    local column = Clamp(math.floor((x - left) / pitch), 0, drawer.columns - 1)
    local fromEdge = drawer.up and (y - bottom) or (top - y)
    local row = Clamp(math.floor((fromEdge - SPACING) / pitch), 0, drawer.rows - 1)
    return Clamp(column * MAX_ROWS + row + 1, 1, count)
end

-- Makes room for the dragged trinket at its target: the others slide over.
local function PreviewDrag(target)
    local order = {}
    for index = 1, #drawer.items do
        if buttons[index] ~= dragging then order[#order + 1] = buttons[index] end
    end
    table.insert(order, Clamp(target, 1, #order + 1), dragging)
    for index, button in ipairs(order) do
        if button ~= dragging then
            button.targetX, button.targetY = SlotPosition(index)
        end
    end
end

-- Dragging a trinket carries it along while the others make room; dropping
-- it keeps the new order and it settles into its place.
local function OnSlotDragStart(button)
    if not button.item or not drawer or drawer.closing then return end
    dragging = button
    drawer.dragTarget = button.index
    if GameTooltip then GameTooltip:Hide() end
    if button.Raise then button:Raise() end
    button:StartMoving()
end

local function OnSlotDragStop(button)
    if dragging ~= button then return end
    local target = DragTarget()
    button:StopMovingOrSizing()
    local left, drawerLeft = button:GetLeft(), drawer:GetLeft()
    if left and drawerLeft then
        button.posX = left - drawerLeft
        if drawer.up then
            button.posY = (button:GetBottom() or 0) - (drawer:GetBottom() or 0)
        else
            button.posY = (drawer:GetTop() or 0) - (button:GetTop() or 0)
        end
    end
    dragging, drawer.dragTarget = nil, nil
    local from = button.index
    if from and target ~= from then
        TrinketDrawer.Move(from, target)
        table.insert(buttons, target, table.remove(buttons, from))
    end
    if Refresh then Refresh() end
end

local function CreateSlotButton()
    local button = CreateFrame("Button", nil, drawer)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetMovable(true)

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
    button:SetScript("OnDragStart", OnSlotDragStart)
    button:SetScript("OnDragStop", OnSlotDragStop)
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
    -- A hidden trinket, shown while Shift is held, is greyed out.
    if button.Icon.SetDesaturated then button.Icon:SetDesaturated(item.hidden == true) end
    ApplyAlpha(button)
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

-- The drawer sits one layer below the button's, so its trinkets slide out
-- from behind the bar and back in behind it. On the lowest layer it sits
-- under the button within it, deep enough for its buttons' cooldowns too.
local STRATA_BELOW = {
    LOW = "BACKGROUND",
    MEDIUM = "LOW",
    HIGH = "MEDIUM",
    DIALOG = "HIGH",
    FULLSCREEN = "DIALOG",
    FULLSCREEN_DIALOG = "FULLSCREEN",
    TOOLTIP = "FULLSCREEN_DIALOG",
}

local function PlaceBehind(owner)
    local strata = owner.GetFrameStrata and owner:GetFrameStrata()
    local below = strata and STRATA_BELOW[strata]
    if below then
        drawer:SetFrameStrata(below)
    else
        drawer:SetFrameStrata(strata or "BACKGROUND")
        drawer:SetFrameLevel(math.max(0, (owner:GetFrameLevel() or 0) - 3))
    end
end

-- Opens up unless the screen's top edge is too close, then down.
local function FitsAbove(owner, height)
    local top = owner:GetTop()
    local screenTop = UIParent:GetTop()
    if not top or not screenTop then return true end
    return (top + height * SCALE) * owner:GetEffectiveScale() <= screenTop * UIParent:GetEffectiveScale()
end

local function Layout(owner, slot, items, intro)
    -- The drawer follows the button's own size and scale, whatever bar it's on.
    drawer:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale() * SCALE)
    PlaceBehind(owner)
    local size = owner:GetWidth()
    if not size or size <= 0 then size = DEFAULT_SIZE end

    local count = #items
    local columns = math.ceil(count / MAX_ROWS)
    local rows = math.min(count, MAX_ROWS)
    local width = columns * size + (columns - 1) * GAP
    local height = SPACING + rows * size + (rows - 1) * GAP
    drawer:SetSize(width, height)
    drawer.size, drawer.columns, drawer.rows = size, columns, rows

    -- Centred on the button, the first trinket nearest to it. The step
    -- between them is part of the drawer, so the mouse never leaves both.
    local up = FitsAbove(owner, height)
    local flipped = drawer.up ~= up
    drawer.up = up
    drawer:ClearAllPoints()
    if up then
        drawer:SetPoint("BOTTOM", owner, "TOP", 0, 0)
    else
        drawer:SetPoint("TOP", owner, "BOTTOM", 0, 0)
    end

    -- A fresh drawer slides out of the button: every trinket starts on it
    -- and fades in on its way to its place. Otherwise trinkets glide from
    -- where they are.
    drawer.items = items
    drawer.closing = nil
    local startX, startY = (width - size) / 2, -size / SCALE
    drawer.startX, drawer.startY = startX, startY
    for index, item in ipairs(items) do
        local button = buttons[index]
        if not button then
            button = CreateSlotButton()
            buttons[index] = button
        end
        button.index = index
        SizeSlotButton(button, size)
        button.targetX, button.targetY = SlotPosition(index)
        if intro then
            button.posX, button.posY, button.fade = startX, startY, 0
        elseif flipped or not button.posX or not button:IsShown() then
            button.posX, button.posY, button.fade = button.targetX, button.targetY, 1
        end
        button.fadeTarget = 1
        PlaceButton(button)
        SetSlotItem(button, item, slot)
        button:Show()
    end
    for index = count + 1, #buttons do
        buttons[index].item = nil
        buttons[index]:Hide()
    end
end

-- Eases every trinket toward its place and fades it toward shown, or hidden
-- while the drawer closes. The dragged one follows the mouse instead.
local function Animate(elapsed)
    local step = 1 - math.exp(-elapsed * MOVE_SPEED)
    for _, button in ipairs(buttons) do
        if button:IsShown() and button ~= dragging and button.targetX then
            local dx, dy = button.targetX - button.posX, button.targetY - button.posY
            if dx ~= 0 or dy ~= 0 then
                if math.abs(dx) < 0.1 and math.abs(dy) < 0.1 then
                    button.posX, button.posY = button.targetX, button.targetY
                else
                    button.posX, button.posY = button.posX + dx * step, button.posY + dy * step
                end
                PlaceButton(button)
            end
            local fade, fadeTarget = button.fade or 1, button.fadeTarget or 1
            if fade ~= fadeTarget then
                local step = elapsed / FADE_TIME
                if fadeTarget > fade then
                    button.fade = math.min(fadeTarget, fade + step)
                else
                    button.fade = math.max(fadeTarget, fade - step)
                end
                ApplyAlpha(button)
            end
        end
    end
end

-- True once every trinket has faded out on its way back into the button.
local function FadedOut()
    for index = 1, drawer.items and #drawer.items or 0 do
        if (buttons[index].fade or 1) > 0 then return false end
    end
    return true
end

local function OnDrawerUpdate(self, elapsed)
    elapsed = elapsed or 0
    local owner = self.owner
    if not owner or not owner:IsVisible() then
        TrinketDrawer.Close()
        return
    end
    -- Sliding back in. Back on the button, it opens again from where the
    -- trinkets are.
    if self.closing then
        if owner:IsMouseOver() then
            TrinketDrawer.Open(owner, self.slot)
        else
            Animate(elapsed)
            if FadedOut() then TrinketDrawer.Close() end
            return
        end
    end
    if dragging then
        local target = DragTarget()
        if target ~= self.dragTarget then
            self.dragTarget = target
            PreviewDrag(target)
        end
    end
    Animate(elapsed)
    if dragging or self:IsMouseOver() or owner:IsMouseOver() then
        self.away = 0
        return
    end
    self.away = (self.away or 0) + elapsed
    if self.away >= LEAVE_DELAY then TrinketDrawer.Close(true) end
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
    drawer:SetFrameStrata("LOW")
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
    local items = TrinketDrawer.DrawerItems(slot)
    if #items == 0 then
        TrinketDrawer.Close()
        return
    end
    EnsureDrawer()
    local intro = not drawer:IsShown() or drawer.owner ~= owner
    drawer.owner, drawer.slot, drawer.away = owner, slot, 0
    Layout(owner, slot, items, intro)
    drawer:Show()
end

-- Closes at once, or with animated set, slides the trinkets back into the
-- button and fades them out first.
function TrinketDrawer.Close(animated)
    if dragging then
        dragging:StopMovingOrSizing()
        dragging = nil
    end
    if not drawer then return end
    drawer.dragTarget = nil
    if not drawer:IsShown() then return end
    if animated then
        if not drawer.closing then
            drawer.closing = true
            for index = 1, drawer.items and #drawer.items or 0 do
                local button = buttons[index]
                button.targetX, button.targetY = drawer.startX, drawer.startY
                button.fadeTarget = 0
            end
        end
        return
    end
    drawer.closing = nil
    drawer:Hide()
end

-- After a swap, a bag change or a new order, while the drawer is open; not
-- while a trinket is being dragged or the drawer is closing.
Refresh = function()
    if dragging or not drawer or not drawer:IsShown() or drawer.closing then return end
    TrinketDrawer.Open(drawer.owner, drawer.slot)
end
TrinketDrawer.Refresh = Refresh

-- =========================
-- Action buttons
-- =========================
local function OnActionButtonEnter(button)
    if not active or dragging then return end
    local slot = TrinketDrawer.SlotForButton(button)
    hoverOwner, hoverSlot = slot and button or nil, slot
    if slot then
        TrinketDrawer.Open(button, slot)
    elseif drawer and drawer:IsShown() and drawer.owner ~= button then
        TrinketDrawer.Close(true)
    end
end

-- Shift shows the hidden trinkets in an open drawer, or opens one over the
-- button under the mouse.
function TrinketDrawer.OnModifierChanged()
    if not active then return end
    if drawer and drawer:IsShown() then
        Refresh()
    elseif hoverOwner and hoverOwner:IsVisible() and hoverOwner:IsMouseOver() then
        TrinketDrawer.Open(hoverOwner, hoverSlot)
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
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "MODIFIER_STATE_CHANGED" then
        TrinketDrawer.OnModifierChanged()
        return
    end
    TrinketDrawer.HookActionButtons()
    -- Account macros load with the world; creating one before would make a
    -- second copy.
    Carpenter:Defer("TrinketDrawer:macros", 1.5, TrinketDrawer.CreateMacros)
end)

local feature = {}

function feature:Enable()
    active = true
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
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
    hoverOwner, hoverSlot = nil, nil
    TrinketDrawer.Close()
end

if Carpenter and Carpenter.RegisterFeature then
    Carpenter:RegisterFeature(FEATURE_KEY, feature)
end
