#!/usr/bin/env lua
-- Offline checks for the Farm List: reading the Farm macro, the seed list in
-- every language, the secure rows that target by name, combat, and the
-- hidden-page macro that never overwrites your edits.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end
local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "farm-list")
local assertEqual, assertTrue, assertContains = H.assertEqual, H.assertTrue, H.assertContains

local function read(path)
    local file = assert(io.open(repo .. "/" .. path, "rb"))
    local source = file:read("*a")
    file:close()
    return source
end

-- =========================
-- Game mocks
-- =========================
local locale = "enUS"
GetLocale = function() return locale end

local itemName = "Ginn-su Sword"
local requestedItems = {}
C_Item = {
    GetItemNameByID = function(itemID) return itemID == 9424 and itemName or nil end,
    RequestLoadItemDataByID = function(itemID) requestedItems[#requestedItems + 1] = itemID end,
}
C_Texture = { GetAtlasInfo = function() return {} end }
QUEST_DASH = "- "
HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1 }
ObjectiveTrackerHeaderFont = {}
ObjectiveTrackerLineFont = {}

local inCombat = false
InCombatLockdown = function() return inCombat end

-- Macros: account-wide ones from 1 up, as the game numbers them.
local macros = {}
local edits = 0
MAX_ACCOUNT_MACROS = 120
GetNumMacros = function() return #macros, 0 end
GetMacroIndexByName = function(name)
    for index, macro in ipairs(macros) do
        if macro.name == name then return index end
    end
    return 0
end
GetMacroBody = function(index) return macros[index] and macros[index].body end
CreateMacro = function(name, icon, body, perCharacter)
    assertTrue(perCharacter == nil, "the Farm macro must be account-wide")
    assertTrue(#body <= 255, "a new Farm macro must fit in a macro")
    macros[#macros + 1] = { name = name, icon = icon, body = body }
    return #macros
end
EditMacro = function(index, name, icon, body)
    edits = edits + 1
    macros[index] = { name = name, icon = icon, body = body }
    return index
end
DeleteMacro = function(index) table.remove(macros, index) end

-- Widgets keep what the checks read; every other method is a no-op.
local created = {}
local Widget = {}
local function NewWidget(kind, parent, template)
    local widget = setmetatable({
        kind = kind, parent = parent, template = template,
        shown = true, attributes = {}, scripts = {}, events = {}, points = {},
    }, Widget)
    created[#created + 1] = widget
    return widget
end
Widget.__index = function(self, key)
    local method = rawget(Widget, key)
    if method then return method end
    return function() end
end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:IsShown() return self.shown end
function Widget:SetAttribute(key, value) self.attributes[key] = value end
function Widget:GetAttribute(key) return self.attributes[key] end
function Widget:SetScript(event, handler) self.scripts[event] = handler end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:RegisterForClicks(...) self.clicks = { ... } end
function Widget:SetText(text) self.text = text end
function Widget:GetText() return self.text end
function Widget:GetStringHeight() return 12 end
function Widget:SetHeight(height) self.height = height end
function Widget:SetSize(width, height) self.width, self.height = width, height end
function Widget:ClearAllPoints() self.points = {} end
function Widget:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Widget:GetPoint(index)
    local point = self.points[index or 1]
    if not point then return nil end
    return point[1], point[2], point[3], point[4], point[5]
end
function Widget:StartMoving() self.moving = true end
function Widget:StopMovingOrSizing()
    self.moving = false
    if self.dropAt then self.points = { self.dropAt } end
end
function Widget:SetNormalAtlas(atlas) self.normalAtlas = atlas end
function Widget:CreateTexture() return NewWidget("Texture", self) end
function Widget:CreateFontString() return NewWidget("FontString", self) end
function Widget:GetEffectiveScale() return 1 end

CreateFrame = function(kind, _, parent, template) return NewWidget(kind, parent, template) end
UIParent = NewWidget("Frame")

-- =========================
-- Load
-- =========================
CarpenterDB = {}
local ns = { Private = {} }
Carpenter = dofile(repo .. "/tools/fixtures/fixture-carpenter.lua")(Carpenter)
assert(loadfile(repo .. "/Modules/RPMacros.lua"))("Carpenter", ns)
assert(loadfile(repo .. "/Modules/FarmList.lua"))("Carpenter", ns)

local RPMacros = assert(ns.Private.RPMacros, "RP macros module did not load")
local FarmList = assert(ns.Private.FarmList, "Farm List module did not load")
assertEqual(requestedItems[1], 9424, "the seed item should load early so the macro gets its name")

local events
for _, widget in ipairs(created) do
    if widget.events.UPDATE_MACROS then events = widget end
end
assertTrue(events and events.events.UPDATE_MACROS and events.events.PLAYER_ENTERING_WORLD,
    "the list should follow the macro and load with the world")
local function fire(event) events.scripts.OnEvent(events, event) end

-- =========================
-- Parse
-- =========================
local title, entries = FarmList.Parse(table.concat({
    "#showtooltip",
    "# Ginn-su Sword ",
    "/tar Stonevault Brawler",
    "/target [nodead] Shrike Bat",
    "/targetexact [harm][nodead] Stone Steward",
    "/TAR Earthen Sculptor",
    "/cast Fireball",
    "/tar ",
    "/tar [nodead]",
    "#Second title",
}, "\n"))
assertEqual(title, "Ginn-su Sword", "the first # line names the list")
assertEqual(#entries, 4, "only lines that target by name are listed")
assertEqual(entries[1].name, "Stonevault Brawler", "/tar line")
assertEqual(entries[2].name, "Shrike Bat", "/target drops its conditions from the name")
assertEqual(entries[2].command, "/target [nodead] Shrike Bat", "a row runs its line as written")
assertEqual(entries[3].name, "Stone Steward", "/targetexact drops every condition")
assertEqual(entries[4].name, "Earthen Sculptor", "commands are case-insensitive")
assertEqual((FarmList.Parse("#show\n#showtooltip Hearthstone\n/tar Bat")), nil, "#show lines don't name the list")
local noTitle, none = FarmList.Parse(nil)
assertTrue(noTitle == nil and #none == 0, "no macro, no list")

-- =========================
-- The seed list
-- =========================
local seedLocales = { "itIT" }
for code in pairs(FarmList.SeedMobs) do seedLocales[#seedLocales + 1] = code end
for _, code in ipairs(seedLocales) do
    local mobs = FarmList.SeedMobs[code] or FarmList.SeedMobs.enUS
    for _, name in ipairs({ "", "Ginn-su Sword", "Меч Гинн-су из Ульдамана" }) do
        local body = FarmList.BuildSeedBody(code, name)
        assertTrue(#body <= 255, code .. " seed must fit in a macro (" .. #body .. " bytes)")
        local seedTitle, seeded = FarmList.Parse(body)
        local roomForTitle = #FarmList.BuildSeedBody(code, "") + #name + 2 <= 255
        assertEqual(seedTitle, (name ~= "" and roomForTitle) and name or nil, code .. " seed title")
        assertEqual(#seeded, #mobs, code .. " seed should list every mob")
        for index, mob in ipairs(mobs) do
            assertEqual(seeded[index].name, mob, code .. " seed mob " .. index)
        end
    end
end
assertEqual(FarmList.BuildSeedBody("itIT", ""), FarmList.BuildSeedBody("enUS", ""), "Italian falls back to English names")
assertEqual(FarmList.BuildSeedBody("esMX", ""), FarmList.BuildSeedBody("esES", ""), "Latin American Spanish uses the Spanish names")
assertEqual(FarmList.BuildSeedBody("enUS", "Ginn-su Sword"), "#Ginn-su Sword\n" .. FarmList.BuildSeedBody("enUS", ""), "the title goes on top")
-- The mobs come first: a title that doesn't fit is left off.
local long = FarmList.BuildSeedBody("enUS", string.rep("x", 200))
assertEqual(long, FarmList.BuildSeedBody("enUS", ""), "a title too long for the macro is left off")

-- =========================
-- The list follows the macro
-- =========================
fire("PLAYER_ENTERING_WORLD")
assertEqual(FarmList.GetFrame(), nil, "no Farm macro, no list")

local macro = assert(FarmList.Macros[1], "the hidden page needs the Farm macro")
assertEqual(macro.name, "Farm", "macro name")
assertTrue(#macro.name <= 16 and type(macro.icon) == "number", "macro name and icon")

local ok, result = RPMacros.Install(macro)
assertTrue(ok and result == "created", "checking the row should create the macro")
assertEqual(macros[1].body, FarmList.BuildSeedBody("enUS", "Ginn-su Sword"), "a new macro starts with the seed list")
fire("UPDATE_MACROS")

local list = assert(FarmList.GetFrame(), "the macro should bring up the list")
assertTrue(list.shown, "the list should show")
assertEqual(list.Header.Text.text, "Ginn-su Sword", "the header shows the list's name")

local function rowsShown()
    local shown = {}
    for _, widget in ipairs(created) do
        if widget.template == "SecureActionButtonTemplate" and widget.shown then
            shown[#shown + 1] = widget
        end
    end
    return shown
end
local rows = rowsShown()
assertEqual(#rows, 7, "one row per mob")
for index, row in ipairs(rows) do
    local mob = FarmList.SeedMobs.enUS[index]
    assertEqual(row.Text.text, mob, "row " .. index .. " name")
    assertEqual(row.attributes.type, "macro", "row " .. index .. " runs a macro")
    assertEqual(row.attributes.macrotext, "/tar " .. mob, "row " .. index .. " targets its mob")
    assertEqual(row.attributes.useOnKeyDown, false, "row " .. index .. " targets once, on mouse up")
    assertEqual(row.clicks and row.clicks[1], "LeftButtonUp", "row " .. index .. " answers left clicks")
end
assertEqual(list.height, 26 + 10 + 7 * 12 + 6 * 4, "the list is as tall as the tracker would draw it")

-- Your edits: a new list, fewer mobs, and checking the row again keeps them.
macros[1].body = "#Felcloth\n/tar Jadefire Rogue\n/cast Fireball\n/tar [nodead] Jadefire Felsworn"
fire("UPDATE_MACROS")
rows = rowsShown()
assertEqual(list.Header.Text.text, "Felcloth", "the header follows the macro")
assertEqual(#rows, 2, "rows for removed mobs hide")
assertEqual(rows[2].Text.text, "Jadefire Felsworn", "rows follow the macro")
assertEqual(rows[2].attributes.macrotext, "/tar [nodead] Jadefire Felsworn", "rows keep the macro's conditions")
ok, result = RPMacros.Install(macro)
assertTrue(ok and result == "updated" and edits == 0, "checking again must never rewrite the Farm macro")
assertTrue(macros[1].body:find("Felcloth", 1, true) ~= nil, "your Farm macro stays as you wrote it")

macros[1].body = "/tar Jadefire Rogue"
fire("UPDATE_MACROS")
assertEqual(list.Header.Text.text, "Farming", "a list without a # line gets a plain name")

-- =========================
-- Combat
-- =========================
inCombat = true
macros[1].body = "#Runecloth\n/tar Winterfall Shaman"
fire("UPDATE_MACROS")
assertEqual(list.Header.Text.text, "Farming", "the list can't change in combat")
assertTrue(Carpenter.AfterCombatQueue.FarmList ~= nil, "the list should catch up after combat")
inCombat = false
Carpenter:RunAfterCombatQueue()
assertEqual(list.Header.Text.text, "Runecloth", "the list catches up after combat")
assertEqual(rowsShown()[1].attributes.macrotext, "/tar Winterfall Shaman", "rows catch up after combat")

-- Collapse, like the tracker's minimize button, only out of combat.
local minimize = assert(list.Header.MinimizeButton, "the header needs the tracker's minimize button")
inCombat = true
minimize.scripts.OnClick(minimize)
assertEqual(#rowsShown(), 1, "the list can't collapse in combat")
inCombat = false
minimize.scripts.OnClick(minimize)
assertEqual(#rowsShown(), 0, "the minimize button collapses the list")
assertEqual(list.height, 26, "a collapsed list is just its header")
assertEqual(minimize.normalAtlas, "ui-questtrackerbutton-secondary-expand", "a collapsed list offers to expand")
minimize.scripts.OnClick(minimize)
assertEqual(#rowsShown(), 1, "the minimize button expands the list again")

-- Dragging by the header, and a fight that starts mid-drag.
local header = list.Header
header.scripts.OnDragStart(header)
assertTrue(list.moving, "the header drags the list")
list.dropAt = { "CENTER", UIParent, "CENTER", 40, -30 }
inCombat = true
header.scripts.OnDragStop(header)
assertTrue(list.moving and CarpenterDB.farmListPosition == nil, "a drop in combat waits")
inCombat = false
Carpenter:RunAfterCombatQueue()
assertTrue(not list.moving, "the list drops after combat")
local saved = CarpenterDB.farmListPosition
assertTrue(saved and saved.point == "CENTER" and saved.x == 40 and saved.y == -30, "the drop is saved")
inCombat = true
list.moving = false
header.scripts.OnDragStart(header)
assertTrue(not list.moving, "the list can't start moving in combat")
inCombat = false

-- Unchecking the row removes the macro, and the list goes with it.
ok, result = RPMacros.Remove(macro)
assertTrue(ok and result == "removed", "unchecking should remove the macro")
fire("UPDATE_MACROS")
assertTrue(not list.shown, "the list hides without the macro")

-- =========================
-- Hidden page and strings
-- =========================
local config = read("Settings/Config.lua")
assertContains(config, "macros = FarmList.Macros or {}", "Farming section on the hidden page")
assertContains(config, 'checkPrefix = "CP_FarmMacro_"', "Farming section checkboxes")
for _, code in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
    local strings = read("Localization/" .. code .. ".lua")
    for _, key in ipairs({ "SECTION_FARMING", "FARM_LIST_NAME", "FARM_LIST_DESCRIPTION" }) do
        assertContains(strings, "L." .. key .. " = ", code .. " " .. key)
    end
    local description = strings:match('L%.FARM_LIST_DESCRIPTION = "(.-)"\n')
    for _, needle in ipairs({ "{name}", "{body}", "{hl}/tar{/hl}", "{hl}#{/hl}" }) do
        assertContains(description, needle, code .. " FARM_LIST_DESCRIPTION " .. needle)
    end
end

print("farm-list fixtures ok")
