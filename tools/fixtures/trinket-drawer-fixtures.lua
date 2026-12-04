#!/usr/bin/env lua
-- Verifies the Trinket Drawer: which macros open it, the two macros it
-- creates, the drawer that hovering one opens (bag trinkets only, a column
-- of buttons a little smaller than the button, up or down), equipping a
-- pick, waiting out combat, closing once the mouse leaves, and the action
-- button art per client.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end

local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "trinket-drawer")
local fail, expect, assertTrue = H.fail, H.assertEqual, H.assertTrue

local function readFile(path)
    local file = assert(io.open(repo .. "/" .. path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

-- =========================
-- Frames with textures
-- =========================
local createdFrames = {}

local function Center(self)
    if not self.left or not self.width then return nil end
    return self.left + self.width / 2, (self.bottom or 0) + (self.height or 0) / 2
end

local function Texture(owner)
    local texture = { points = {}, shown = true, owner = owner, masks = {} }
    function texture:SetTexture(file) self.file = file; self.atlas = nil end
    function texture:SetAtlas(atlas) self.atlas = atlas; self.file = nil end
    function texture:SetColorTexture(...) self.colorTexture = { ... } end
    function texture:SetAlpha(alpha) self.alpha = alpha end
    function texture:SetDesaturated(desaturated) self.desaturated = desaturated end
    function texture:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
    function texture:SetTexCoord(...) self.coords = { ... } end
    function texture:SetBlendMode(mode) self.blend = mode end
    function texture:SetAllPoints(target) self.points = { { "ALL", target or self.owner } } end
    function texture:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function texture:ClearAllPoints() self.points = {} end
    function texture:SetSize(width, height) self.width, self.height = width, height end
    function texture:Show() self.shown = true end
    function texture:Hide() self.shown = false end
    function texture:SetShown(shown) self.shown = shown and true or false end
    function texture:IsShown() return self.shown end
    function texture:AddMaskTexture(mask) self.masks[#self.masks + 1] = mask end
    function texture:SetSnapToPixelGrid(snap) self.snap = snap end
    function texture:SetTexelSnappingBias(bias) self.bias = bias end
    return texture
end

local function StateTexture(frame, key, file, isAtlas, blend)
    local texture = frame[key] or Texture(frame)
    frame[key] = texture
    if isAtlas then texture:SetAtlas(file) else texture:SetTexture(file) end
    texture.blend = blend
    texture:SetAllPoints(frame)
end

CreateFrame = function(frameType, frameName, parent, template)
    local frame = H.Frame({ name = frameName, parent = parent, objectType = frameType, template = template })
    frame.textures = {}
    function frame:CreateTexture(_, layer)
        local texture = Texture(self)
        texture.layer = layer
        self.textures[#self.textures + 1] = texture
        return texture
    end
    function frame:CreateMaskTexture()
        return Texture(self)
    end
    function frame:SetClampedToScreen(clamped) self.clamped = clamped end
    frame.GetCenter = Center
    function frame:RegisterForDrag(...) self.drags = { ... } end
    function frame:SetMovable(movable) self.movable = movable end
    function frame:StartMoving()
        if not self.movable then error("frame is not movable") end
        self.moving = true
    end
    function frame:StopMovingOrSizing() self.moving = false end
    function frame:Raise() self.raised = true end
    function frame:SetAllPoints(target) self.points = { { "ALL", target } } end
    function frame:RegisterForClicks(...) self.clicks = { ... } end
    function frame:SetNormalTexture(file) StateTexture(self, "normalTexture", file) end
    function frame:SetPushedTexture(file) StateTexture(self, "pushedTexture", file) end
    function frame:SetHighlightTexture(file, blend) StateTexture(self, "highlightTexture", file, false, blend) end
    function frame:SetNormalAtlas(atlas) StateTexture(self, "normalTexture", atlas, true) end
    function frame:SetPushedAtlas(atlas) StateTexture(self, "pushedTexture", atlas, true) end
    function frame:SetHighlightAtlas(atlas, blend) StateTexture(self, "highlightTexture", atlas, true, blend) end
    function frame:GetNormalTexture() return self.normalTexture end
    function frame:GetPushedTexture() return self.pushedTexture end
    function frame:GetHighlightTexture() return self.highlightTexture end
    function frame:SetCooldown(start, duration) self.cooldown = { start, duration } end
    function frame:Clear() self.cooldown = nil end
    if frameName then _G[frameName] = frame end
    createdFrames[#createdFrames + 1] = frame
    return frame
end

-- =========================
-- Game state
-- =========================
local UIParentFrame = H.installUIParent(1920, 1080)
H.installCursor()
UIParentFrame.GetCenter = Center
UIParentFrame.scale = 0.8
H.installHooks()
H.installTimers("immediate")

NUM_BAG_SLOTS = 4
MAX_ACCOUNT_MACROS = 120
SLASH_USE1, SLASH_USE2 = "/use", "/benutzen"
SLASH_CAST1 = "/cast"

local TRINKET_A, TRINKET_B, TRINKET_C, SWORD = 1001, 1002, 1003, 2001
local WORN_13, WORN_14 = 1010, 1011
local ITEMS = {
    [TRINKET_A] = { equipLoc = "INVTYPE_TRINKET", icon = "iconA", minLevel = 10 },
    [TRINKET_B] = { equipLoc = "INVTYPE_TRINKET", icon = "iconB", minLevel = 0 },
    [TRINKET_C] = { equipLoc = "INVTYPE_TRINKET", icon = "iconC", minLevel = 60 },
    [SWORD] = { equipLoc = "INVTYPE_WEAPON", icon = "iconSword" },
    [WORN_13] = { equipLoc = "INVTYPE_TRINKET", icon = "icon13" },
    [WORN_14] = { equipLoc = "INVTYPE_TRINKET", icon = "icon14" },
}
local function Link(itemID) return itemID and ("|Hitem:" .. itemID .. "|h[" .. itemID .. "]|h") end
local function ItemIDFromLink(link) return tonumber(tostring(link):match("item:(%d+)")) end

local bags, equipped, cursor, combat, dead
local equips, clears, pickups

local function ResetGame()
    bags = {
        [0] = { size = 4, [1] = TRINKET_A, [2] = SWORD, [3] = TRINKET_B },
        [1] = { size = 2, [1] = TRINKET_C },
    }
    equipped = { [13] = WORN_13, [14] = WORN_14 }
    cursor, combat, dead = nil, false, false
    equips, clears, pickups = {}, 0, 0
end
ResetGame()

C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and bags[bag].size or 0 end,
    GetContainerItemID = function(bag, slot) return bags[bag] and bags[bag][slot] end,
    GetContainerItemLink = function(bag, slot) return Link(bags[bag] and bags[bag][slot]) end,
    GetContainerItemCooldown = function(bag, slot)
        if bags[bag] and bags[bag][slot] == TRINKET_B then return 100, 30, 1 end
        return 0, 0, 1
    end,
    PickupContainerItem = function(bag, slot)
        pickups = pickups + 1
        if not cursor and bags[bag] and bags[bag][slot] then
            cursor = { bag = bag, slot = slot, itemID = bags[bag][slot] }
        end
    end,
}
C_Item = {
    GetItemInfoInstant = function(itemID)
        local item = ITEMS[itemID]
        if not item then return nil end
        return itemID, "Armor", "Misc", item.equipLoc, item.icon
    end,
    GetItemInfo = function(itemOrLink)
        local itemID = type(itemOrLink) == "number" and itemOrLink or ItemIDFromLink(itemOrLink)
        local item = ITEMS[itemID]
        if not item then return nil end
        return tostring(itemID), Link(itemID), 3, 60, item.minLevel
    end,
}

local refuseEquip = false
function CursorHasItem() return cursor ~= nil end
function GetCursorInfo() return cursor and "item" or nil end
function ClearCursor() cursor = nil; clears = clears + 1 end
function EquipCursorItem(slot)
    if not cursor or refuseEquip then return end
    equips[#equips + 1] = { slot = slot, itemID = cursor.itemID }
    bags[cursor.bag][cursor.slot] = equipped[slot]
    equipped[slot] = cursor.itemID
    cursor = nil
end
function GetInventoryItemID(_, slot) return equipped[slot] end

function InCombatLockdown() return combat end
function UnitAffectingCombat() return combat end
function UnitIsDeadOrGhost() return dead end
function UnitLevel() return 20 end
function IsLoggedIn() return true end
function HandleModifiedItemClick() return false end
local shiftDown = false
function IsShiftKeyDown() return shiftDown end
CarpenterDB = {}

local tooltip = { shown = false }
function tooltip:SetOwner(owner, anchor) self.owner, self.anchor = owner, anchor end
function tooltip:ClearAllPoints() self.points = {} end
function tooltip:SetPoint(...) self.points[#self.points + 1] = { ... } end
function tooltip:GetEffectiveScale() return 0.8 end
function tooltip:SetBagItem(bag, slot) self.bag, self.slot = bag, slot end
function tooltip:Show() self.shown = true end
function tooltip:Hide() self.shown = false end
GameTooltip = tooltip

-- Macros: CarpenterTrink14 is already there (the player's own copy).
local macros = {
    { name = "CarpenterTrink14", body = "/use 14\n/s mine" },
    { name = "MyFireball", body = "#showtooltip\n/cast Fireball" },
    { name = "MyCombat14", body = "#showtooltip\n/use [combat] 14" },
}
local createdMacros = {}
function GetMacroIndexByName(name)
    for index, macro in ipairs(macros) do
        if macro.name == name then return index end
    end
    return 0
end
function GetMacroInfo(index)
    local macro = macros[index]
    if macro then return macro.name, macro.icon, macro.body end
end
function GetNumMacros() return #macros, 0 end
function CreateMacro(name, icon, body, perCharacter)
    macros[#macros + 1] = { name = name, icon = icon, body = body }
    createdMacros[#createdMacros + 1] = { name = name, icon = icon, body = body, perCharacter = perCharacter }
    return #macros
end

-- Action slots: 1 the new top macro, 2 a spell, 3 another macro, 4 the
-- player's own slot 14 macro.
local actions = {
    [1] = { type = "macro", name = "CarpenterTrink13" },
    [2] = { type = "spell" },
    [3] = { type = "macro", name = "MyFireball" },
    [4] = { type = "macro", name = "MyCombat14" },
}
function GetActionInfo(action) return actions[action] and actions[action].type end
C_ActionBar = { GetActionText = function(action) return actions[action] and actions[action].name end }

local function ActionButton(action, left, bottom)
    return H.Frame({ action = action, left = left, bottom = bottom, width = 45, height = 45, scale = 0.6, mouseOver = false, strata = "MEDIUM", level = 10 })
end
local trinketButton = ActionButton(1, 500, 100)
local spellButton = ActionButton(2, 550, 100)
local fireballButton = ActionButton(3, 600, 100)
local ownMacroButton = ActionButton(4, 650, 100)
ActionBarButtonEventsFrame = { frames = { trinketButton, spellButton, fireballButton, ownMacroButton } }

-- =========================
-- Load
-- =========================
local client = { isMainline = true, isForever = true }
H.carpenter({
    Client = client,
    IsEnabled = function() return true end,
    RegisterFeature = H.captureFeature("trinketDrawerEnabled"),
})
H.load("Core/Secret.lua")
local ns = { Private = {} }
H.load("Modules/TrinketDrawer.lua", ns)
local Drawer = ns.Private.TrinketDrawer
local feature = H.features.trinketDrawerEnabled
assertTrue(Drawer and feature, "the module registers trinketDrawerEnabled and exposes its helpers")

-- =========================
-- Which macros open the drawer
-- =========================
local Slot = Drawer.SlotFromMacroBody
expect(Slot("#showtooltip\n/use 13"), 13, "the top trinket macro")
expect(Slot("/use 14"), 14, "a bare /use 14")
expect(Slot("/use [mod:shift] 14"), 14, "conditions before the slot")
expect(Slot("/cast 13"), 13, "/cast takes a slot too")
expect(Slot("/USE 13  "), 13, "case and trailing spaces")
expect(Slot("/benutzen 14"), 14, "the client's own /use word")
expect(Slot("#showtooltip 14\n/cast Blood Fury\n/use 13"), 13, "the first /use line decides, not #showtooltip")
expect(Slot("/use 13\n/use 14"), 13, "two trinkets: the first one")
expect(Slot("/use Hearthstone"), nil, "an item by name")
expect(Slot("/use 16"), nil, "another inventory slot")
expect(Slot("/castsequence 13, 14"), nil, "a cast sequence")
expect(Slot("/use [mod] 13; 14"), nil, "a choice between slots")
expect(Slot(nil), nil, "no body")
expect(Drawer.MacroBody(13), "#showtooltip\n/use 13", "the macro shows and uses its slot")

-- =========================
-- Enabling: hooks and macros
-- =========================
feature:Enable()
expect(#createdMacros, 1, "only the missing macro is created")
expect(createdMacros[1].name, "CarpenterTrink13", "the top macro is created")
expect(createdMacros[1].body, "#showtooltip\n/use 13", "with its slot")
expect(createdMacros[1].icon, 134400, "and the question mark, so it shows the trinket")
expect(createdMacros[1].perCharacter, nil, "account-wide")
expect(macros[1].body, "/use 14\n/s mine", "the player's own CarpenterTrink14 is left alone")
feature:Disable()
feature:Enable()
expect(#createdMacros, 1, "enabling again creates nothing new")

combat = true
Drawer.CreateMacros()
combat = false
assertTrue(Carpenter.AfterCombatQueue.TrinketDrawerMacros, "macros wait out combat")
Carpenter.AfterCombatQueue.TrinketDrawerMacros = nil

expect(Drawer.SlotForButton(trinketButton), 13, "the button with the new macro uses slot 13")
expect(Drawer.SlotForButton(spellButton), nil, "a spell button")
expect(Drawer.SlotForButton(fireballButton), nil, "a macro that uses no trinket")
expect(Drawer.SlotForButton(ownMacroButton), 14, "a macro of the player's own")

-- =========================
-- Hovering opens the drawer
-- =========================
-- Runs the drawer's animations to their end, with the mouse kept on it.
local function Settle()
    local d = Drawer.Drawer
    if not d or not d:IsShown() then return end
    local wasOver = d.mouseOver
    d.mouseOver = true
    for _ = 1, 60 do d:GetScript("OnUpdate")(d, 0.05) end
    d.mouseOver = wasOver
end

-- The mouse moves onto one action button, and so off the others.
local function Hover(button)
    local onEnter = button:GetScript("OnEnter")
    assertTrue(onEnter, "the action button is hooked")
    for _, other in ipairs(ActionBarButtonEventsFrame.frames) do other.mouseOver = false end
    button.mouseOver = true
    onEnter(button)
    Settle()
end

Hover(trinketButton)
local drawer = Drawer.Drawer
assertTrue(drawer and drawer:IsShown(), "hovering the macro opens the drawer")
expect(drawer.owner, trinketButton, "for the hovered button")
expect(drawer.slot, 13, "and its slot")
expect(drawer.strata, "LOW", "one layer behind the action bar")
expect(drawer.clamped, true, "kept on screen")
expect(drawer.scale, 0.6 / 0.8 * Drawer.Scale, "a little smaller than the button")

local buttons = Drawer.Buttons
local shown = {}
for _, button in ipairs(buttons) do
    if button:IsShown() then shown[#shown + 1] = button end
end
expect(#shown, 3, "every bag trinket, and nothing else")
expect(shown[1].item.itemID, TRINKET_A, "in bag order")
expect(shown[2].item.itemID, TRINKET_B, "second trinket")
expect(shown[3].item.itemID, TRINKET_C, "third trinket")
expect(shown[1].Icon.file, "iconA", "with the trinket's icon")
expect(shown[3].Icon.color[2], 0.25, "a trinket above your level is tinted red")
expect(shown[1].Icon.color[2], 1, "one you can wear is not")
expect(shown[2].Cooldown.cooldown and shown[2].Cooldown.cooldown[2], 30, "a trinket's cooldown shows")
expect(shown[1].Cooldown.cooldown, nil, "no cooldown when there's none")

-- Just the buttons: no box behind them.
for _, texture in ipairs(drawer.textures) do
    if texture.shown then fail("the drawer draws nothing but its buttons") end
end

-- Layout: one column going up from the button, close together.
local GAP, SPACING = Drawer.Gap, Drawer.Spacing
expect(shown[1].width, 45, "drawer buttons take the action button's size before scaling")
local anchor = drawer.points[1]
expect(anchor[1], "BOTTOM", "the drawer opens up")
expect(anchor[2], trinketButton, "from the button")
expect(anchor[3], "TOP", "centred on its top")
expect(drawer.width, 45, "one column")
expect(drawer.height, SPACING + 3 * 45 + 2 * GAP, "three rows, a step above the button")
expect(shown[1].points[1][1], "BOTTOMLEFT", "the first trinket sits nearest the button")
expect(shown[1].points[1][4], 0, "in the column")
expect(shown[1].points[1][5], SPACING, "a step up")
expect(shown[3].points[1][5], SPACING + 2 * (45 + GAP), "the third on top")

-- Action button art, as WoW Forever's bars draw it.
local art = shown[1]
expect(art.normalTexture.atlas, "UI-HUD-ActionBar-IconFrame", "Forever's button frame")
expect(art.pushedTexture.atlas, "UI-HUD-ActionBar-IconFrame-Down", "pressed")
expect(art.highlightTexture.atlas, "UI-HUD-ActionBar-IconFrame-Mouseover", "hovered")
expect(art.highlightTexture.blend, "ADD", "added like the template's highlight")
expect(art.normalTexture.width, 46, "the frame art is a pixel wider than the icon")
expect(#art.Icon.masks, 1, "the icon is masked to the frame")
local mask = art.Icon.masks[1]
expect(mask.atlas, "UI-HUD-ActionBar-IconFrame-Mask", "by the action bar's mask")
expect(mask.width, 64, "at its own size, as the template leaves it")
expect(mask.points[1][1], "CENTER", "centred on the icon")

-- The tooltip is the bag item's.
shown[2]:GetScript("OnEnter")(shown[2])
expect(tooltip.bag, 0, "tooltip from the bag")
expect(tooltip.slot, 3, "and the slot")
shown[2]:GetScript("OnLeave")(shown[2])
expect(tooltip.shown, false, "and goes when the mouse does")

-- =========================
-- Picking a trinket
-- =========================
shown[1]:GetScript("OnClick")(shown[1])
expect(#equips, 1, "clicking a trinket equips it")
expect(equips[1].slot, 13, "in the macro's slot")
expect(equips[1].itemID, TRINKET_A, "the picked trinket")
expect(bags[0][1], WORN_13, "the old trinket takes its bag slot")
expect(cursor, nil, "nothing stays on the cursor")
expect(drawer:IsShown(), true, "the drawer stays open")
expect(Drawer.Buttons[1].item.itemID, WORN_13, "and now offers the trinket that came off")

-- A second click on stale data doesn't put the old trinket back.
local stale = { bag = 0, slot = 1, itemID = TRINKET_A, link = Link(TRINKET_A) }
expect(Drawer.Equip(13, stale), false, "a bag slot that changed is left alone")
expect(#equips, 1, "nothing more is equipped")

-- The game refuses: the trinket goes back to the bag.
refuseEquip = true
local refused = { bag = 0, slot = 3, itemID = TRINKET_B, link = Link(TRINKET_B) }
Drawer.Equip(14, refused)
expect(clears, 1, "a refused trinket is put back")
expect(cursor, nil, "the cursor is clear again")
refuseEquip = false

-- Something already on the cursor stays there.
cursor = { bag = 1, slot = 2, itemID = SWORD }
local before = pickups
Drawer.Equip(14, refused)
expect(pickups, before, "an item on the cursor isn't dropped")
cursor = nil

-- =========================
-- Combat
-- =========================
ResetGame()
Drawer.Refresh()
combat = true
local function ShownButton(itemID)
    for _, button in ipairs(Drawer.Buttons) do
        if button:IsShown() and button.item.itemID == itemID then return button end
    end
end
ShownButton(TRINKET_B):GetScript("OnClick")(ShownButton(TRINKET_B))
expect(#equips, 0, "nothing is equipped in combat")
expect(Drawer.GetQueued(13).itemID, TRINKET_B, "the pick waits")
expect(ShownButton(TRINKET_B).QueuedGlow:IsShown(), true, "and is lit in the drawer")
expect(ShownButton(TRINKET_A).QueuedGlow:IsShown(), false, "others aren't")

local waitFrame
for _, frame in ipairs(createdFrames) do
    if frame:IsEventRegistered("PLAYER_REGEN_ENABLED") then waitFrame = frame end
end
assertTrue(waitFrame, "the pick listens for combat ending")
assertTrue(waitFrame:IsEventRegistered("PLAYER_UNGHOST"), "and for coming back to life")

-- Picking it again takes it back; another pick replaces it.
ShownButton(TRINKET_B):GetScript("OnClick")(ShownButton(TRINKET_B))
expect(Drawer.GetQueued(13), nil, "picking the waiting trinket again cancels it")
expect(waitFrame:IsEventRegistered("PLAYER_REGEN_ENABLED"), false, "and stops listening")
ShownButton(TRINKET_A):GetScript("OnClick")(ShownButton(TRINKET_A))
ShownButton(TRINKET_B):GetScript("OnClick")(ShownButton(TRINKET_B))
expect(Drawer.GetQueued(13).itemID, TRINKET_B, "the latest pick wins")

-- Bags shuffle during the fight; the pick follows its trinket.
bags[0][3], bags[0][4] = nil, TRINKET_B
waitFrame:GetScript("OnEvent")(waitFrame, "PLAYER_REGEN_ENABLED")
expect(#equips, 0, "still in combat: still waiting")
combat = false
waitFrame:GetScript("OnEvent")(waitFrame, "PLAYER_REGEN_ENABLED")
expect(#equips, 1, "once combat ends the pick goes on")
expect(equips[1].itemID, TRINKET_B, "the picked trinket")
expect(equips[1].slot, 13, "in its slot")
expect(Drawer.GetQueued(13), nil, "and the wait is over")

-- Dead: the same wait.
dead = true
ShownButton(TRINKET_A):GetScript("OnClick")(ShownButton(TRINKET_A))
expect(#equips, 1, "nothing is equipped while dead")
dead = false
waitFrame:GetScript("OnEvent")(waitFrame, "PLAYER_UNGHOST")
expect(#equips, 2, "the pick goes on when you're back")

-- =========================
-- Leaving and other buttons
-- =========================
ResetGame()
Hover(trinketButton)
local onUpdate = drawer:GetScript("OnUpdate")
drawer.mouseOver, trinketButton.mouseOver = true, false
onUpdate(drawer, 1)
expect(drawer:IsShown(), true, "the drawer stays while the mouse is on it")
drawer.mouseOver = false
onUpdate(drawer, 0.15)
expect(drawer:IsShown(), true, "a moment's gap doesn't close it")
expect(drawer.closing, nil, "or start to")
onUpdate(drawer, 0.15)
local sinking = Drawer.Buttons[1]
expect(drawer.closing, true, "once the mouse has left both, the trinkets head back")
expect(sinking.targetY, -45, "into the button")
expect(sinking.targetX, 0, "centred on it")
expect(sinking.fadeTarget, 0, "fading out")
onUpdate(drawer, Drawer.FadeTime / 3)
assertTrue(sinking.posY < Drawer.Spacing and sinking.posY > -45, "they sink")
assertTrue(sinking.alpha > 0 and sinking.alpha < 1, "and fade")
expect(drawer:IsShown(), true, "the drawer stays until they're in")
Drawer.Refresh()
expect(drawer.closing, true, "a bag change doesn't bring them back out")
sinking:GetScript("OnClick")(sinking, "LeftButton")
expect(#equips, 0, "a sinking trinket can't be clicked")

-- Back on the button half way: they head out again from where they are.
local midway = sinking.posY
trinketButton.mouseOver = true
onUpdate(drawer, 0.01)
expect(drawer.closing, nil, "back on the button it opens again")
expect(sinking.targetY, Drawer.Spacing, "the trinkets head out again")
expect(sinking.fadeTarget, 1, "fading in")
assertTrue(sinking.posY > midway, "from where they were, not from the button")
Settle()
expect(sinking.alpha, 1, "all the way")

-- Leaving for good: they sink back in and the drawer hides.
trinketButton.mouseOver = false
onUpdate(drawer, 0.3)
for _ = 1, 10 do onUpdate(drawer, 0.05) end
expect(drawer:IsShown(), false, "it hides once they're back in the button")
expect(drawer.closing, nil, "and is ready to open again")

Hover(trinketButton)
spellButton.mouseOver = true
trinketButton.mouseOver = false
spellButton:GetScript("OnEnter")(spellButton)
expect(drawer.closing, true, "moving on to another button sends them back in")
Settle()
expect(drawer:IsShown(), false, "and closes it")
Hover(fireballButton)
expect(drawer:IsShown(), false, "a macro without a trinket opens nothing")
Hover(ownMacroButton)
expect(drawer:IsShown(), true, "the player's own /use 14 macro opens it")
expect(drawer.slot, 14, "for slot 14")

cursor = { bag = 0, slot = 2, itemID = SWORD }
Drawer.Close()
Hover(trinketButton)
expect(drawer:IsShown(), false, "not while something is being dragged")
cursor = nil

-- No trinkets in the bags: nothing to show.
bags = { [0] = { size = 1, [1] = SWORD } }
Hover(trinketButton)
expect(drawer:IsShown(), false, "an empty drawer stays shut")
ResetGame()

-- =========================
-- Reordering and hiding
-- =========================
local function ShownIDs()
    local ids = {}
    for _, button in ipairs(Drawer.Buttons) do
        if button:IsShown() then ids[#ids + 1] = button.item.itemID end
    end
    return table.concat(ids, ",")
end
local A, B, C = tostring(TRINKET_A), tostring(TRINKET_B), tostring(TRINKET_C)

Hover(trinketButton)
expect(ShownIDs(), A .. "," .. B .. "," .. C, "bag order to start")
local first = Drawer.Buttons[1]
assertTrue(first.drags and first.drags[1] == "LeftButton", "trinkets can be dragged")
expect(first.clicks[2], "RightButtonUp", "and right-clicked")

-- The drawer's place on screen, for the cursor: 100 across and 200 up in
-- its own units, at its scale.
drawer.left, drawer.bottom = 100, 200
local function CursorAt(index)
    local x = drawer.left + 10
    local y = drawer.bottom + Drawer.Spacing + (index - 1) * (45 + Drawer.Gap) + 20
    H.setCursor(x * drawer.scale, y * drawer.scale)
end
local function DragTo(button, index)
    button:GetScript("OnDragStart")(button)
    if index then CursorAt(index) else H.setCursor(5000, 5000) end
    drawer:GetScript("OnUpdate")(drawer, 0.01)
end
local function Drop(button)
    button:GetScript("OnDragStop")(button)
    Settle()
end
local SLOT1, SLOT2, SLOT3 = Drawer.Spacing, Drawer.Spacing + 45 + Drawer.Gap, Drawer.Spacing + 2 * (45 + Drawer.Gap)

-- Drag the first trinket onto the third: the others slide down to make room.
local secondButton, thirdButton = Drawer.Buttons[2], Drawer.Buttons[3]
DragTo(first, 3)
expect(first.moving, true, "the dragged trinket follows the mouse")
expect(secondButton.targetY, SLOT1, "the second slides into the first place")
expect(thirdButton.targetY, SLOT2, "the third into the second")
assertTrue(secondButton.posY > SLOT1 and secondButton.posY < SLOT2, "and they glide there rather than jump")
Settle()
expect(secondButton.posY, SLOT1, "until they arrive")
CursorAt(1)
drawer:GetScript("OnUpdate")(drawer, 0.01)
expect(secondButton.targetY, SLOT2, "moving back over the first place sends them back")
CursorAt(3)
drawer:GetScript("OnUpdate")(drawer, 0.01)
drawer.mouseOver, trinketButton.mouseOver = false, false
drawer:GetScript("OnUpdate")(drawer, 1)
expect(drawer:IsShown(), true, "the drawer stays open while dragging, wherever the mouse goes")
Hover(spellButton)
expect(drawer:IsShown(), true, "even over another action button")
spellButton.mouseOver = false
first:GetScript("OnEnter")(first)
expect(tooltip.owner == first, false, "no tooltip while dragging")
first:GetScript("OnDragStop")(first)
expect(first.moving, false, "dropped")
expect(ShownIDs(), B .. "," .. C .. "," .. A, "it takes the third place")
expect(Drawer.Buttons[3], first, "the same button carries it")
expect(first.targetY, SLOT3, "and settles into the third place")
assertTrue(first.posY ~= SLOT3, "from where it was dropped")
Settle()
expect(first.posY, SLOT3, "until it arrives")
local function Saved(slot) return CarpenterDB.trinketDrawerSlots[slot] end
expect(table.concat(Saved(13).order, ","), B .. "," .. C .. "," .. A, "and the order is saved for slot 13")

-- Dropping it far from the drawer puts it back.
local second = Drawer.Buttons[2]
DragTo(second, nil)
Drop(second)
expect(ShownIDs(), B .. "," .. C .. "," .. A, "a drop away from the drawer changes nothing")
expect(second.posY, SLOT2, "and it goes back to its place")

-- The saved order holds across openings, a new trinket goes last, and a
-- trinket you've stopped carrying keeps its place.
Drawer.Close()
bags[1][2] = WORN_14
Hover(trinketButton)
expect(ShownIDs(), B .. "," .. C .. "," .. A .. "," .. WORN_14, "a trinket without a place comes last")
bags[1][2] = nil
local leader = Drawer.Buttons[1]
DragTo(leader, 2)
Drop(leader)
expect(ShownIDs(), C .. "," .. B .. "," .. A, "swapping the first two")
expect(table.concat(Saved(13).order, ","), C .. "," .. B .. "," .. A .. "," .. WORN_14, "keeps the absent trinket's place after them")

-- Tooltips sit beside the drawer, on the side facing the screen's middle.
local hovered = Drawer.Buttons[2]
hovered:GetScript("OnEnter")(hovered)
expect(tooltip.anchor, "ANCHOR_NONE", "the tooltip is placed by hand")
expect(table.concat({ tooltip.points[1][1], tooltip.points[1][3], tooltip.points[1][4] }, ","), "BOTTOMLEFT,BOTTOMRIGHT,4", "right of a drawer on the left half")
expect(tooltip.points[1][2], drawer, "beside the drawer, not the button")
expect(tooltip.bag ~= nil, true, "showing the trinket")
drawer.left = 1500
hovered:GetScript("OnEnter")(hovered)
expect(table.concat({ tooltip.points[1][1], tooltip.points[1][3], tooltip.points[1][4] }, ","), "BOTTOMRIGHT,BOTTOMLEFT,-4", "left of a drawer on the right half")
hovered:GetScript("OnLeave")(hovered)
drawer.left = 100

-- Right-click hides a trinket.
local function ButtonFor(itemID)
    for _, button in ipairs(Drawer.Buttons) do
        if button:IsShown() and button.item.itemID == itemID then return button end
    end
end
ButtonFor(TRINKET_B):GetScript("OnClick")(ButtonFor(TRINKET_B), "RightButton")
expect(ShownIDs(), C .. "," .. A, "right-click hides it")
expect(Saved(13).hidden[TRINKET_B], true, "and remembers it for slot 13")
expect(#equips, 0, "without equipping anything")

-- Shift shows hidden ones, greyed out; right-click brings one back.
shiftDown = true
Drawer.OnModifierChanged()
expect(ShownIDs(), C .. "," .. B .. "," .. A, "holding Shift shows the hidden trinket in its place")
local hiddenButton = ButtonFor(TRINKET_B)
expect(hiddenButton.alpha, 0.5, "faded")
expect(hiddenButton.Icon.desaturated, true, "and grey")
expect(ButtonFor(TRINKET_C).alpha, 1, "the others look as usual")
hiddenButton:GetScript("OnClick")(hiddenButton, "RightButton")
expect(Saved(13).hidden[TRINKET_B], nil, "right-click brings it back")
shiftDown = false
Drawer.OnModifierChanged()
expect(ShownIDs(), C .. "," .. B .. "," .. A, "and it stays when Shift is let go")
expect(ButtonFor(TRINKET_B).alpha, 1, "looking as usual")

-- With everything hidden, Shift over the button still opens the drawer.
for _, itemID in ipairs({ TRINKET_A, TRINKET_B, TRINKET_C }) do
    Saved(13).hidden[itemID] = true
end
Drawer.Refresh()
expect(drawer:IsShown(), false, "nothing left to show: the drawer closes")
Hover(trinketButton)
expect(drawer:IsShown(), false, "and hovering opens nothing")
shiftDown = true
Drawer.OnModifierChanged()
expect(drawer:IsShown(), true, "holding Shift over the button opens it with the hidden trinkets")
expect(ShownIDs(), C .. "," .. B .. "," .. A, "all of them")
shiftDown = false
trinketButton.mouseOver = false
Drawer.Close()
Drawer.OnModifierChanged()
expect(drawer:IsShown(), false, "Shift away from the button opens nothing")

-- Slot 14 keeps its own order and hidden trinkets.
Hover(ownMacroButton)
expect(drawer.slot, 14, "the slot 14 drawer")
expect(ShownIDs(), A .. "," .. B .. "," .. C, "untouched by slot 13: bag order, nothing hidden")
ButtonFor(TRINKET_A):GetScript("OnClick")(ButtonFor(TRINKET_A), "RightButton")
expect(ShownIDs(), B .. "," .. C, "hiding one on slot 14")
expect(Saved(14).hidden[TRINKET_A], true, "is saved for slot 14")
local lead14 = Drawer.Buttons[1]
DragTo(lead14, 2)
Drop(lead14)
expect(ShownIDs(), C .. "," .. B, "and reordering there")
expect(table.concat(Saved(14).order, ","), C .. "," .. B, "is saved for slot 14")
expect(Saved(13).hidden[TRINKET_A], true, "slot 13 keeps its own hidden trinkets")
expect(table.concat(Saved(13).order, ","), C .. "," .. B .. "," .. A .. "," .. WORN_14, "and its own order")

-- A slot falls back on the first trinket of its drawer that can be worn:
-- not a hidden one, one too high to wear, or one the caller skips.
expect(Drawer.FirstChoice(14), TRINKET_B, "slot 14 falls back on its first wearable trinket")
expect(Drawer.FirstChoice(14, function(itemID) return itemID == TRINKET_B end), nil, "unless it is skipped")
expect(Drawer.FirstChoice(13), nil, "with every trinket hidden, slot 13 has none")
ownMacroButton.mouseOver = false
Drawer.Close()
CarpenterDB.trinketDrawerSlots = nil
ResetGame()
expect(Drawer.FirstChoice(13), TRINKET_A, "without an order, the first wearable one in the bags")
expect(CarpenterDB.trinketDrawerSlots, nil, "and asking saves nothing")

-- A button on the lowest layer: the drawer sits under it within that layer.
local groundButton = ActionButton(1, 500, 100)
groundButton.strata = "BACKGROUND"
Drawer.Open(groundButton, 13)
expect(drawer.strata, "BACKGROUND", "on the button's own layer")
expect(drawer.level, 7, "three levels under it, below its trinkets' cooldowns")
Drawer.Close()
Drawer.Open(trinketButton, 13)
expect(drawer.strata, "LOW", "back behind a MEDIUM bar")
Drawer.Close()

-- Near the top of the screen it opens downward.
local highButton = ActionButton(1, 500, 1300)
Drawer.Open(highButton, 13)
Settle()
expect(drawer.points[1][1], "TOP", "too close to the top: it opens down")
expect(drawer.points[1][3], "BOTTOM", "below the button")
expect(Drawer.Buttons[1].points[1][1], "TOPLEFT", "the first trinket nearest the button")
expect(Drawer.Buttons[1].points[1][5], -SPACING, "a step below the button")

-- More trinkets than rows: a second column beside the first.
bags = { [0] = { size = 8 } }
for slot = 1, 8 do bags[0][slot] = TRINKET_B end
Drawer.Open(trinketButton, 13)
Settle()
expect(drawer.width, 2 * 45 + GAP, "two columns")
expect(drawer.height, SPACING + 6 * 45 + 5 * GAP, "six rows")
expect(Drawer.Buttons[7].points[1][4], 45 + GAP, "the seventh starts the second column")
expect(Drawer.Buttons[7].points[1][5], SPACING, "next to the button")
ResetGame()

-- A fresh drawer slides up out of the button and fades in.
Drawer.Close()
Drawer.Open(trinketButton, 13)
local rising = Drawer.Buttons[1]
expect(rising.posY, -45, "trinkets start on the button")
expect(rising.posX, 0, "centred on it")
expect(rising.alpha, 0, "unseen")
expect(Drawer.Buttons[3].targetY, Drawer.Spacing + 2 * (45 + Drawer.Gap), "heading for their places")
drawer:GetScript("OnUpdate")(drawer, Drawer.FadeTime / 3)
assertTrue(rising.posY > -45 and rising.posY < Drawer.Spacing, "they rise")
assertTrue(rising.alpha > 0 and rising.alpha < 1, "and fade in")
Settle()
expect(rising.posY, Drawer.Spacing, "until they're in place")
expect(rising.alpha, 1, "fully shown")
Drawer.Refresh()
expect(rising.posY, Drawer.Spacing, "a refresh doesn't replay the slide")
Drawer.Open(ownMacroButton, 14)
expect(rising.posY, -45, "opening over another button does")
Settle()

-- Off: hovering does nothing.
feature:Disable()
expect(drawer:IsShown(), false, "turning it off closes the drawer")
Hover(trinketButton)
expect(drawer:IsShown(), false, "and hovering opens nothing")

-- =========================
-- Classic art
-- =========================
H.carpenter({
    Client = { isClassic = true, isVanilla = true },
    IsEnabled = function() return true end,
    RegisterFeature = H.captureFeature("trinketDrawerEnabled"),
})
H.load("Core/Secret.lua")
local classicNs = { Private = {} }
H.load("Modules/TrinketDrawer.lua", classicNs)
H.features.trinketDrawerEnabled:Enable()
local classicButton = ActionButton(1, 500, 100)
classicButton.width, classicButton.height = 36, 36
classicNs.Private.TrinketDrawer.Open(classicButton, 13)
local classic = classicNs.Private.TrinketDrawer.Buttons[1]
expect(classic.normalTexture.file, "Interface\\Buttons\\UI-Quickslot2", "Classic's quickslot frame")
expect(classic.normalTexture.width, 66, "at the size Classic's bars draw it")
expect(classic.highlightTexture.blend, "ADD", "with an added highlight")
expect(#classic.Icon.masks, 0, "and no mask")
expect(classicNs.Private.TrinketDrawer.Drawer.scale, 0.6 / 0.8 * Drawer.Scale, "a little smaller than Classic's buttons too")

-- =========================
-- Upgrading the shared lists
-- =========================
do
    local savedCarpenter = Carpenter
    SlashCmdList = SlashCmdList or {}
    floor = floor or math.floor
    Carpenter = { Client = { isClassic = true, isVanilla = true } }
    CarpenterDB = {
        trinketDrawerOrder = { TRINKET_B, TRINKET_A },
        trinketDrawerHidden = { [TRINKET_C] = true },
    }
    assert(loadfile(repo .. "/Core/Carpenter.lua"))("Carpenter", { Private = {} })
    Carpenter_InitializeSettings()
    local slots = CarpenterDB.trinketDrawerSlots
    for _, slot in ipairs({ 13, 14 }) do
        expect(table.concat(slots[slot].order, ","), TRINKET_B .. "," .. TRINKET_A, "slot " .. slot .. " starts from the shared order")
        expect(slots[slot].hidden[TRINKET_C], true, "and the shared hidden trinkets")
    end
    slots[13].order[1] = TRINKET_C
    expect(slots[14].order[1], TRINKET_B, "as copies of their own")
    expect(CarpenterDB.trinketDrawerOrder, nil, "the shared order is gone")
    expect(CarpenterDB.trinketDrawerHidden, nil, "and so is the shared hidden list")
    Carpenter_InitializeSettings()
    expect(slots[13].order[1], TRINKET_C, "a later load leaves the slots alone")
    Carpenter = savedCarpenter
end

-- =========================
-- Wiring
-- =========================
for _, toc in ipairs({ "Carpenter_Camelot.toc", "Carpenter_TBC.toc", "Carpenter_Vanilla.toc" }) do
    assertTrue(readFile(toc):find("Modules\\TrinketDrawer.lua", 1, true), toc .. " loads the drawer")
end
assertTrue(not readFile("Carpenter.toc"):find("TrinketDrawer", 1, true), "Retail doesn't load it")
assertTrue(readFile("Core/Compatibility.lua"):find('trinketDrawerEnabled = { { clients = "vanilla tbc forever"', 1, true), "the manifest offers it on Classic and Forever")
assertTrue(readFile("Core/Carpenter.lua"):find("trinketDrawerEnabled = false", 1, true), "it starts off")
local options = readFile("Settings/ConfigOptions.lua")
assertTrue(options:find('key = "trinketDrawerEnabled"', 1, true), "the option is in the settings")
assertTrue(options:find("sideLogic = ShowTrinketDrawerPreviews", 1, true), "with its draggable macros")
local sidebar = readFile("Settings/ConfigSidebar.lua")
assertTrue(sidebar:find('macro = "CarpenterTrink13"', 1, true) and sidebar:find('macro = "CarpenterTrink14"', 1, true), "the previews drag the module's macros")

print("trinket-drawer fixtures passed")
