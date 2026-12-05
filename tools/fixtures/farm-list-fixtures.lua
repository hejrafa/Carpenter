#!/usr/bin/env lua
-- Offline checks for the Farm List: reading the Farm macro, the seed list in
-- every language, the hidden-page macro that never overwrites your edits, the
-- list in the quest tracker and on its own, the secure buttons that target by
-- name, mark with a skull and only move out of combat, and the tooltip line.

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
local unpack = unpack or table.unpack
SLASH_TARGET_MARKER1 = "/tm"
local MARK_LINE = "/tm [@target,harm,nodead] !8"
local MARK = "\n" .. MARK_LINE
local CLEAR_LINE = "/cleartarget [dead]"
local CLEAR = CLEAR_LINE .. "\n"
local CLICK_LINE = "/click CarpenterFarmTarget"
-- A click on a name: its own line, a corpse let go on both sides, then the skull.
local function RowText(line) return CLEAR .. line .. "\n" .. CLEAR_LINE .. MARK end
-- The Farm macro's click: the first name, the rest only until a living enemy
-- is found, a corpse let go on both sides, then the skull.
local function TargetText(...)
    local lines = { CLEAR_LINE }
    for index, line in ipairs({ ... }) do
        lines[#lines + 1] = index == 1 and line or line:gsub("^(/%a+) ", "%1 [dead][noharm] ")
    end
    return table.concat(lines, "\n") .. "\n" .. CLEAR_LINE .. MARK
end

-- Hidden values: only this sentinel is secret. Like the game's, it errors on
-- math, length, joining, ordering, indexing and method calls. Plain Lua can't
-- make == and ~= with a string fail, so those rest on the Readable helpers.
local function UseHidden() error("attempt to use a secret value", 2) end
local SECRET = setmetatable({}, {
    __tostring = function() return "<secret>" end,
    __index = UseHidden, __newindex = UseHidden, __call = UseHidden, __len = UseHidden,
    __concat = UseHidden, __lt = UseHidden, __le = UseHidden, __unm = UseHidden,
    __add = UseHidden, __sub = UseHidden, __mul = UseHidden, __div = UseHidden, __mod = UseHidden, __pow = UseHidden,
})
issecretvalue = function(value) return rawequal(value, SECRET) end

-- The game tooltip: the unit it shows, its lines, and the hook that fires
-- when it gets a unit on clients without tooltip data.
local players = {}
UnitIsPlayer = function(unit) return players[unit] end
local tooltipName, tooltipUnit
local tooltipLines = {}
local function ClearTooltip()
    for index = 1, #tooltipLines do _G["GameTooltipTextLeft" .. index] = nil end
    tooltipLines = {}
end
NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0 }
GameTooltip = {
    hooks = {},
    GetName = function() return "GameTooltip" end,
    HasScript = function(_, script) return script == "OnTooltipSetUnit" end,
    HookScript = function(self, script, handler) self.hooks[script] = handler end,
    GetUnit = function() return tooltipName, tooltipUnit end,
    NumLines = function() return #tooltipLines end,
    AddLine = function(_, text, r, g, b)
        tooltipLines[#tooltipLines + 1] = { text = text, r = r, g = g, b = b }
        _G["GameTooltipTextLeft" .. #tooltipLines] = { GetText = function() return text end }
    end,
    Show = function() end,
}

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

-- Widgets keep what the checks read; any other method is a no-op, except the
-- ones the module looks for before it calls them.
local created = {}
local lineHeight = 12
local Widget = {}
local PROBED = { SetCollapsed = true, PlayAddAnimation = true, ToggleCollapsed = true }
local function NewWidget(kind, parent, template, name)
    local widget = setmetatable({
        kind = kind, parent = parent, template = template, name = name, strata = parent and parent.strata or "MEDIUM",
        level = parent and (parent.level or 0) + 1 or 0,
        shown = true, attributes = {}, scripts = {}, events = {}, points = {},
    }, Widget)
    created[#created + 1] = widget
    return widget
end
Widget.__index = function(_, key)
    local method = rawget(Widget, key)
    if method or PROBED[key] or not key:match("^%u") then return method end
    return function() end
end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
    return self.shown and (self.parent == nil or self.parent:IsVisible())
end
function Widget:GetParent() return self.parent end
function Widget:SetParent(parent)
    self.parent = parent
    self.strata, self.level = parent.strata, (parent.level or 0) + 1
end
function Widget:SetAttribute(key, value) self.attributes[key] = value end
function Widget:GetAttribute(key) return self.attributes[key] end
function Widget:SetScript(event, handler) self.scripts[event] = handler end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:RegisterForClicks(...) self.clicks = { ... } end
function Widget:SetText(text) self.text = text end
function Widget:GetText() return self.text end
function Widget:SetTextColor(r, g, b) self.color = { r, g, b } end
function Widget:GetStringHeight() return lineHeight end
function Widget:SetHeight(height) self.height = height end
function Widget:SetSize(width, height) self.width, self.height = width, height end
function Widget:ClearAllPoints() self.points = {} end
function Widget:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Widget:GetPoint(index)
    local point = self.points[index or 1]
    if not point then return nil end
    return point[1], point[2], point[3], point[4], point[5]
end
-- A widget's rect is its own, else a line 20 in from its parent's left edge.
function Widget:GetRect()
    if self.rect then return self.rect[1], self.rect[2], self.rect[3], self.rect[4] end
    if self.parent then
        local left, bottom = self.parent:GetRect()
        if left then return left + 20, bottom, 240, lineHeight end
    end
end
function Widget:GetLeft() return self.left end
function Widget:GetWidth() return self.width end
function Widget:GetHeight() return self.height end
function Widget:GetScale() return 1 end
function Widget:GetEffectiveScale() return 1 end
function Widget:GetFrameStrata() return self.strata end
function Widget:SetFrameStrata(strata) self.strata = strata end
function Widget:GetFrameLevel() return self.level end
function Widget:SetFrameLevel(level) self.level = level end
function Widget:StartMoving() self.moving = true end
function Widget:StopMovingOrSizing() self.moving = false end
function Widget:SetNormalAtlas(atlas) self.normalAtlas = atlas end
function Widget:CreateTexture() return NewWidget("Texture", self) end
function Widget:CreateFontString() return NewWidget("FontString", self) end

-- The tracker's section header: text, a minimize button that asks its parent
-- to collapse, and the shine it plays when a section appears.
local function NewModuleHeader(parent)
    local header = NewWidget("Frame", parent, "ObjectiveTrackerModuleHeaderTemplate")
    header.Text = NewWidget("FontString", header)
    header.MinimizeButton = NewWidget("Button", header)
    header.MinimizeButton.scripts.OnClick = function() header:GetParent():ToggleCollapsed() end
    header.plays = 0
    header.SetCollapsed = function(self, collapsed) self.collapsedState = collapsed end
    header.PlayAddAnimation = function(self) self.plays = self.plays + 1 end
    return header
end

CreateFrame = function(kind, name, parent, template)
    if template == "ObjectiveTrackerModuleHeaderTemplate" then return NewModuleHeader(parent) end
    local widget = NewWidget(kind, parent, template, name)
    if name then _G[name] = widget end
    return widget
end
UIParent = NewWidget("Frame")
CarpenterDB = {}
Carpenter = dofile(repo .. "/tools/fixtures/fixture-carpenter.lua")(Carpenter)

-- Each load is a fresh client: its own module, list, and buttons.
local function LoadClient()
    created = { UIParent }
    local ns = { Private = {} }
    assert(loadfile(repo .. "/Modules/RPMacros.lua"))("Carpenter", ns)
    assert(loadfile(repo .. "/Modules/FarmList.lua"))("Carpenter", ns)
    local client = {
        RPMacros = assert(ns.Private.RPMacros, "RP macros module did not load"),
        FarmList = assert(ns.Private.FarmList, "Farm List module did not load"),
        created = created,
    }
    for _, widget in ipairs(created) do
        if widget.events.UPDATE_MACROS then client.events = widget end
        if widget.scripts.OnUpdate then client.watcher = widget end
    end
    assertTrue(client.events and client.events.events.PLAYER_ENTERING_WORLD,
        "the list should follow the macro and load with the world")
    assertTrue(client.events.events.PLAYER_REGEN_DISABLED and client.events.events.PLAYER_REGEN_ENABLED,
        "the buttons should catch up around every fight")
    assertTrue(client.watcher ~= nil, "the list needs a watcher to keep its buttons in place")
    function client.fire(event) client.events.scripts.OnEvent(client.events, event) end
    function client.tick() client.watcher.scripts.OnUpdate(client.watcher, 0.2) end
    -- The secure buttons over the names, in row order, and the ones you can
    -- click. The one the macro clicks has a name.
    function client.clickers()
        local list = {}
        for _, widget in ipairs(created) do
            if widget.template == "SecureActionButtonTemplate" and not widget.name then list[#list + 1] = widget end
        end
        return list
    end
    function client.targetButton()
        for _, widget in ipairs(created) do
            if widget.name == "CarpenterFarmTarget" then return widget end
        end
    end
    function client.shownClickers()
        local shown = {}
        for _, clicker in ipairs(client.clickers()) do
            if clicker.shown then shown[#shown + 1] = clicker end
        end
        return shown
    end
    return client
end

-- =========================
-- A client without the sectioned tracker: a list of its own
-- =========================
local classic = LoadClient()
local FarmList, RPMacros = classic.FarmList, classic.RPMacros
local fire, tick = classic.fire, classic.tick
assertEqual(requestedItems[1], 9424, "the seed item should load early so the macro gets its name")

-- Parse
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
assertTrue(entries[3].exact and not entries[1].exact and not entries[2].exact, "only /targetexact needs the whole name")
assertEqual(entries[4].name, "Earthen Sculptor", "commands are case-insensitive")
assertEqual((FarmList.Parse("#show\n#showtooltip Hearthstone\n/tar Bat")), nil, "#show lines don't name the list")
local noTitle, none = FarmList.Parse(nil)
assertTrue(noTitle == nil and #none == 0, "no macro, no list")

-- The seed list
local seedLocales = { "itIT" }
for code in pairs(FarmList.SeedMobs) do seedLocales[#seedLocales + 1] = code end
for _, code in ipairs(seedLocales) do
    local mobs = FarmList.SeedMobs[code] or FarmList.SeedMobs.enUS
    for _, name in ipairs({ "", "Ginn-su Sword", "Меч Гинн-су из Ульдамана" }) do
        local body = FarmList.BuildSeedBody(code, name)
        assertTrue(#body <= 255, code .. " seed must fit in a macro (" .. #body .. " bytes)")
        local seedTitle, seeded = FarmList.Parse(body)
        -- Every mob and the click first, then the title.
        local tarLines = {}
        for _, mob in ipairs(mobs) do tarLines[#tarLines + 1] = "/tar " .. mob end
        local core = #table.concat(tarLines, "\n") + 1 + #CLICK_LINE
        local roomForTitle = name ~= "" and core + #name + 2 <= 255
        assertEqual(seedTitle, roomForTitle and name or nil, code .. " seed title")
        assertEqual(body:sub(-#CLICK_LINE - 1), "\n" .. CLICK_LINE, code .. " seed ends with the click that skips corpses")
        assertTrue(not body:find(MARK_LINE, 1, true) and not body:find(CLEAR_LINE, 1, true), code .. " seed leaves corpses and the skull to the click")
        assertEqual(#seeded, #mobs, code .. " seed should list every mob")
        for index, mob in ipairs(mobs) do
            assertEqual(seeded[index].name, mob, code .. " seed mob " .. index)
        end
    end
end
-- Long names leave room for the click: a mob that would crowd it out is left off.
FarmList.SeedMobs.xxXX = { string.rep("a", 120), string.rep("b", 120) }
local crowded = FarmList.BuildSeedBody("xxXX", "")
FarmList.SeedMobs.xxXX = nil
assertEqual(crowded, "/tar " .. string.rep("a", 120) .. "\n" .. CLICK_LINE, "the click always fits")
assertEqual(FarmList.BuildSeedBody("itIT", ""), FarmList.BuildSeedBody("enUS", ""), "Italian falls back to English names")
assertEqual(FarmList.BuildSeedBody("esMX", ""), FarmList.BuildSeedBody("esES", ""), "Latin American Spanish uses the Spanish names")
assertEqual(FarmList.BuildSeedBody("enUS", "Ginn-su Sword"), "#Ginn-su Sword\n" .. FarmList.BuildSeedBody("enUS", ""), "the title goes on top")
-- The mobs come first: a title that doesn't fit is left off.
local long = FarmList.BuildSeedBody("enUS", string.rep("x", 200))
assertEqual(long, FarmList.BuildSeedBody("enUS", ""), "a title too long for the macro is left off")

-- The list follows the macro
fire("PLAYER_ENTERING_WORLD")
assertEqual(FarmList.GetFrame(), nil, "no Farm macro, no list")

local macro = assert(FarmList.Macros[1], "the hidden page needs the Farm macro")
assertEqual(macro.name, "Farm", "macro name")
assertTrue(#macro.name <= 16 and type(macro.icon) == "number", "macro name and icon")

local ok, result = RPMacros.Install(macro)
assertTrue(ok and result == "created", "checking the row should create the macro")
assertEqual(macros[1].body, FarmList.BuildSeedBody("enUS", "Ginn-su Sword"), "a new macro starts with the seed list")
local SEED_TARS = {
    "/tar Stonevault Brawler", "/tar Stonevault Mauler", "/tar Shadowforge Geologist", "/tar Earthen Sculptor",
    "/tar Stonevault Geomancer", "/tar Stone Steward", "/tar Shrike Bat",
}
assertEqual(macros[1].body, "#Ginn-su Sword\n" .. table.concat(SEED_TARS, "\n") .. "\n" .. CLICK_LINE,
    "the seed lists the mobs and clicks the button that skips corpses")
fire("UPDATE_MACROS")
local targetButton = assert(classic.targetButton(), "the macro needs its button")
assertEqual(_G.CarpenterFarmTarget, targetButton, "/click finds the button by its name")
assertEqual(targetButton.parent, nil, "the button is never on screen")
assertEqual(targetButton.attributes.type, "macro", "the button runs a macro")
assertEqual(targetButton.attributes.useOnKeyDown, false, "the button answers /click, which presses on the way up")
assertEqual(targetButton.clicks and targetButton.clicks[1], "LeftButtonUp", "the button takes /click's left button")
assertEqual(targetButton.attributes.macrotext, TargetText(unpack(SEED_TARS)),
    "the button stops at the first living mob and never ends on a corpse")

-- Farm macros older Carpenters made, still as they were made, get the new
-- lines; one you've edited stays as you wrote it.
assertEqual(FarmList.BuildSeedBody("enUS", "Ginn-su Sword", "skull"),
    "#Ginn-su Sword\n" .. CLEAR .. table.concat(SEED_TARS, "\n") .. MARK, "the macro with the skull, as it was made")
assertEqual(FarmList.BuildSeedBody("enUS", "Ginn-su Sword", "first"),
    "#Ginn-su Sword\n" .. table.concat(SEED_TARS, "\n"), "the first macro, as it was made")
local seeded = macros[1].body
for _, format in ipairs({ "first", "skull" }) do
    for _, old in ipairs({ { "enUS", "Ginn-su Sword" }, { "enUS", "" }, { "ruRU", "" }, { "deDE", "Ginn-su-Schwert" } }) do
        macros[1].body = FarmList.BuildSeedBody(old[1], old[2], format)
        local before = edits
        fire("UPDATE_MACROS")
        assertEqual(macros[1].body, FarmList.BuildSeedBody(old[1], old[2]), old[1] .. " " .. format .. " Farm macro gets the click")
        assertEqual(edits, before + 1, old[1] .. " " .. format .. " Farm macro is edited once")
        assertEqual(macros[1].name, "Farm", "the upgrade keeps the macro's name")
        fire("UPDATE_MACROS")
        assertEqual(edits, before + 1, old[1] .. " " .. format .. " an upgraded macro is left alone after")
    end
end
macros[1] = { name = "Farm", icon = 134400, body = FarmList.BuildSeedBody("enUS", "Ginn-su Sword", "skull") }
GetMacroInfo = function(index) return macros[index].name, macros[index].icon, macros[index].body end
fire("UPDATE_MACROS")
GetMacroInfo = nil
assertEqual(macros[1].icon, 134400, "the upgrade keeps an icon you picked")
local yours = FarmList.BuildSeedBody("enUS", "Ginn-su Sword", "skull") .. "\n/tar Kobold Tunneler"
macros[1].body = yours
local before = edits
fire("UPDATE_MACROS")
assertTrue(macros[1].body == yours and edits == before, "an old Farm macro you edited stays as you wrote it")
macros[1].body = seeded
edits = 0
fire("UPDATE_MACROS")
fire("UPDATE_MACROS")

local list = assert(FarmList.GetFrame(), "the macro should bring up the list")
assertTrue(list.shown and list.parent == UIParent, "the list should show on its own")
assertEqual(list.Header.Text.text, "Ginn-su Sword", "the header shows the list's name")
assertTrue(list.Header.template == nil, "without the sectioned tracker the list draws its own header")

local function rowsShown()
    local shown = {}
    for _, widget in ipairs(classic.created) do
        if widget.parent == list and widget.Text and widget ~= list.Header and widget.shown then
            shown[#shown + 1] = widget
        end
    end
    return shown
end
local rows = rowsShown()
assertEqual(#rows, 7, "one row per mob")
local clickers = classic.clickers()
for index, row in ipairs(rows) do
    local mob = FarmList.SeedMobs.enUS[index]
    assertEqual(row.Text.text, mob, "row " .. index .. " name")
    assertTrue(row.template == nil, "row " .. index .. " is plain, so it can follow the tracker")
    local clicker = assert(clickers[index], "row " .. index .. " needs a button")
    assertEqual(clicker.parent, UIParent, "row " .. index .. "'s button stays out of the list")
    assertEqual(clicker.attributes.type, "macro", "row " .. index .. " runs a macro")
    assertEqual(clicker.attributes.macrotext, RowText("/tar " .. mob), "row " .. index .. " targets its mob, never a corpse, and marks it")
    assertEqual(clicker.attributes.useOnKeyDown, false, "row " .. index .. " targets once, on mouse up")
    assertEqual(clicker.clicks and clicker.clicks[1], "LeftButtonUp", "row " .. index .. " answers left clicks")
end
assertEqual(list.height, 26 + 10 + 7 * 12 + 6 * 4, "the list is as tall as the tracker would draw it")

-- Tooltips: a mob on the list says what you farm it for.
local onTooltipSetUnit = assert(GameTooltip.hooks.OnTooltipSetUnit, "tooltips need a hook on clients without tooltip data")
local SKULL_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t "
local function hover(name, unit)
    ClearTooltip()
    tooltipName, tooltipUnit = name, unit
    onTooltipSetUnit(GameTooltip)
    return tooltipLines
end
local lines = hover("Stonevault Brawler", "mouseover")
assertEqual(#lines, 1, "a mob on the list gets one line")
assertEqual(lines[1].text, SKULL_ICON .. "Farming for Ginn-su Sword", "the line names the list")
assertTrue(lines[1].r == 1 and lines[1].g == 0.82, "the line is gold")
onTooltipSetUnit(GameTooltip)
assertEqual(#tooltipLines, 1, "the line is never added twice")
assertEqual(#hover("Kobold Tunneler", "mouseover"), 0, "mobs off the list get nothing")
players.mouseover = true
assertEqual(#hover("Stonevault Brawler", "mouseover"), 0, "players get nothing")
players.mouseover = SECRET
assertEqual(#hover("Stonevault Brawler", "mouseover"), 1, "a hidden player flag still lets a mob through")
players.mouseover = nil
assertEqual(#hover(SECRET, "mouseover"), 0, "a hidden name gets nothing")
assertEqual(#hover("Stonevault Brawler", SECRET), 1, "a hidden unit still lets a mob through")
assertEqual(#hover("stonevault brawler", nil), 1, "names match like /tar, in any case")
ClearTooltip()
GameTooltip:AddLine("Stonevault Brawler")
_G.GameTooltipTextLeft1.GetText = function() return SECRET end
tooltipName, tooltipUnit = "Stonevault Brawler", "mouseover"
onTooltipSetUnit(GameTooltip)
assertEqual(#tooltipLines, 2, "a hidden line is never taken for the farm line")
local numLines = GameTooltip.NumLines
GameTooltip.NumLines = function() return SECRET end
assertEqual(#hover("Stonevault Brawler", "mouseover"), 1, "a hidden line count still lets the line in")
GameTooltip.NumLines = numLines
ClearTooltip()
onTooltipSetUnit({ GetUnit = function() return "Stonevault Brawler", "mouseover" end })
assertEqual(#tooltipLines, 0, "only the game tooltip gets the line")
ClearTooltip()

-- The buttons lie over the names once the list has a place on screen.
assertEqual(#classic.shownClickers(), 0, "no buttons before the list has a place")
list.rect = { 800, 400, 260, 150 }
tick()
assertEqual(#classic.shownClickers(), 7, "a button over every name")
local first = clickers[1]
assertEqual(first.points[1][1], "BOTTOMLEFT", "buttons hang off UIParent")
assertTrue(first.points[1][2] == UIParent and first.points[1][4] == 820 and first.points[1][5] == 400,
    "the button lies over its name")
assertTrue(first.width == 240 and first.height == 12, "the button is as big as its name")
assertTrue(first.strata == list.strata and first.level > list.level, "the button sits just above the list")

-- Hovering a button lights its name.
assertEqual(rows[1].Text.color[1], 0.8, "names sit in the tracker's grey")
first.scripts.OnEnter(first)
assertEqual(rows[1].Text.color[1], 1, "hovering a button lights its name")
first.scripts.OnLeave(first)
assertEqual(rows[1].Text.color[1], 0.8, "and leaving dims it again")

-- Places, sizes, scales, strata and shown states the game hides count as
-- unknown, never as errors.
list.GetFrameStrata = function() return SECRET end
list.GetFrameLevel = function() return SECRET end
list.rect = { 810, 400, 260, 150 }
tick()
assertEqual(first.points[1][4], 830, "buttons follow a list whose strata and level are hidden")
assertTrue(first.strata == list.strata and first.level > list.level, "and keep the strata and level they had")
list.GetFrameStrata, list.GetFrameLevel = nil, nil

local stringHeight = Widget.GetStringHeight
Widget.GetStringHeight = function() return SECRET end
tick()
assertEqual(list.height, 26 + 10 + 7 * 12 + 6 * 4, "hidden text heights lay out as one line each")
tick()
Widget.GetStringHeight = stringHeight
tick()

local hiddenReads = {
    { Widget, "GetRect", "places", function() return SECRET, SECRET, 240, 12 end },
    { Widget, "GetRect", "sizes", function() return 820, 400, SECRET, SECRET end },
    { Widget, "GetEffectiveScale", "the list's scale", function(self) return self == UIParent and 1 or SECRET end },
    { Widget, "GetEffectiveScale", "the screen's scale", function(self) return self == UIParent and SECRET or 1 end },
    { list, "IsVisible", "whether the list shows", function() return SECRET end },
}
for _, read in ipairs(hiddenReads) do
    local target, method, what = read[1], read[2], read[3]
    local original = rawget(target, method)
    target[method] = read[4]
    fire("UPDATE_MACROS")
    assertEqual(#classic.shownClickers(), 0, "no buttons while the game hides " .. what)
    tick()
    target[method] = original
    tick()
    assertEqual(#classic.shownClickers(), 7, "the buttons come back once it shows " .. what)
end

-- Your edits: a new list, fewer mobs, and checking the row again keeps them.
macros[1].body = "#Felcloth\n/tar Jadefire Rogue\n/cast Fireball\n/tar [nodead] Jadefire Felsworn"
fire("UPDATE_MACROS")
rows = rowsShown()
assertEqual(list.Header.Text.text, "Felcloth", "the header follows the macro")
assertEqual(#rows, 2, "rows for removed mobs hide")
assertEqual(#classic.shownClickers(), 2, "buttons for removed mobs hide")
assertEqual(rows[2].Text.text, "Jadefire Felsworn", "rows follow the macro")
assertEqual(clickers[2].attributes.macrotext, RowText("/tar [nodead] Jadefire Felsworn"), "rows keep the macro's conditions")
assertEqual(targetButton.attributes.macrotext, TargetText("/tar Jadefire Rogue", "/tar Jadefire Felsworn"),
    "the macro's click follows the list, with its own check on each name")
ok, result = RPMacros.Install(macro)
assertTrue(ok and result == "updated" and edits == 0, "checking again must never rewrite the Farm macro")
assertTrue(macros[1].body:find("Felcloth", 1, true) ~= nil, "your Farm macro stays as you wrote it")

macros[1].body = "/tar Jadefire Rogue"
fire("UPDATE_MACROS")
assertEqual(list.Header.Text.text, "Farming", "a list without a # line gets a plain name")
assertEqual(FarmList.GetTooltipLine("Jadefire Rogue"), SKULL_ICON .. "On your farm list", "a list without a name still says so")

macros[1].body = "#Felcloth\n/tar Jadefire\n/targetexact Xorothian"
fire("UPDATE_MACROS")
assertTrue(FarmList.GetTooltipLine("Jadefire Shadowstalker") ~= nil, "/tar finds a name by its start")
assertEqual(FarmList.GetTooltipLine("Xorothian Dreadsteed"), nil, "/targetexact needs the whole name")
assertTrue(FarmList.GetTooltipLine("Xorothian") ~= nil, "/targetexact finds the whole name")
assertEqual(targetButton.attributes.macrotext, TargetText("/tar Jadefire", "/targetexact Xorothian"),
    "the macro's click keeps each name's command")
assertEqual(FarmList.GetTooltipLine("Fel Jadefire"), nil, "a name only matches from its start")
macros[1].body = "/tar Jadefire Rogue"
fire("UPDATE_MACROS")

-- Combat
inCombat = true
macros[1].body = "#Runecloth\n/tar Winterfall Shaman"
fire("UPDATE_MACROS")
assertEqual(list.Header.Text.text, "Farming", "the list can't change in combat")
assertTrue(Carpenter.AfterCombatQueue.FarmList ~= nil, "the list should catch up after combat")
inCombat = false
Carpenter:RunAfterCombatQueue()
assertEqual(list.Header.Text.text, "Runecloth", "the list catches up after combat")
assertEqual(clickers[1].attributes.macrotext, RowText("/tar Winterfall Shaman"), "buttons catch up after combat")
assertEqual(targetButton.attributes.macrotext, TargetText("/tar Winterfall Shaman"), "the macro's click catches up after combat")

-- Collapse, like the tracker's minimize button, only out of combat.
local minimize = assert(list.Header.MinimizeButton, "the header needs the tracker's minimize button")
inCombat = true
minimize.scripts.OnClick(minimize)
assertEqual(#rowsShown(), 1, "the list can't collapse in combat")
inCombat = false
minimize.scripts.OnClick(minimize)
assertEqual(#rowsShown(), 0, "the minimize button collapses the list")
assertEqual(#classic.shownClickers(), 0, "a collapsed list has no buttons")
assertEqual(list.height, 26, "a collapsed list is just its header")
assertEqual(minimize.normalAtlas, "ui-questtrackerbutton-secondary-expand", "a collapsed list offers to expand")
minimize.scripts.OnClick(minimize)
assertEqual(#rowsShown(), 1, "the minimize button expands the list again")
assertEqual(#classic.shownClickers(), 1, "an expanded list gets its buttons back")

-- Dragging by the header; the buttons follow, but not in a fight.
local header = list.Header
header.scripts.OnDragStart(header)
assertTrue(list.moving, "the header drags the list")
list.rect = { 600, 300, 260, 50 }
tick()
assertEqual(clickers[1].points[1][4], 620, "the buttons follow the list while it moves")
list.points = { { "CENTER", UIParent, "CENTER", 40, -30 } }
inCombat = true
header.scripts.OnDragStop(header)
assertTrue(list.moving and CarpenterDB.farmListPosition == nil, "a drop in combat waits")
list.rect = { 500, 300, 260, 50 }
tick()
assertEqual(clickers[1].points[1][4], 620, "buttons can't move in combat")
inCombat = false
Carpenter:RunAfterCombatQueue()
assertTrue(not list.moving, "the list drops after combat")
assertEqual(clickers[1].points[1][4], 520, "the buttons catch up with the drop")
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
assertEqual(#classic.shownClickers(), 0, "its buttons go with it")
assertEqual(targetButton.attributes.macrotext, nil, "the macro's button has nothing left to run")

-- =========================
-- Retail and Forever: a section at the bottom of the quest tracker
-- =========================
local tracker = NewWidget("Frame")
tracker.strata = "LOW"
tracker.left = 1000
tracker.rect = { 1000, 200, 260, 500 }
tracker.NineSlice = NewWidget("Frame", tracker)
tracker.NineSlice.left = 970
tracker.bottomModulePadding = 10
tracker.moduleSpacing = 10
tracker.topModulePadding = 38
tracker.IsCollapsed = function(self) return self.collapsed == true end
ObjectiveTrackerFrame = tracker
ObjectiveTrackerManager = {}
C_XMLUtil = { GetTemplateInfo = function(template)
    return template == "ObjectiveTrackerModuleHeaderTemplate" and { type = "Frame" } or nil
end }
local function touchedTracker()
    return #tracker.points > 0 or #tracker.NineSlice.points > 0 or tracker.modules ~= nil
end

local postCalls = {}
Enum = { TooltipDataType = { Unit = 2 } }
TooltipDataProcessor = { AddTooltipPostCall = function(dataType, callback)
    postCalls[#postCalls + 1] = { dataType = dataType, callback = callback }
end }
GameTooltip.hooks = {}

local retail = LoadClient()
assertEqual(#postCalls, 1, "tooltip data clients get one post call")
assertEqual(postCalls[1].dataType, Enum.TooltipDataType.Unit, "for unit tooltips")
assertEqual(GameTooltip.hooks.OnTooltipSetUnit, nil, "and no second hook")
macros = {}
assertTrue(retail.RPMacros.Install(retail.FarmList.Macros[1]), "the Farm macro installs")
retail.fire("UPDATE_MACROS")
local section = assert(retail.FarmList.GetFrame(), "the macro should bring up the section")
assertEqual(section.parent, tracker, "the section lives in the quest tracker")
local anchor = section.points[1]
assertTrue(anchor and anchor[1] == "TOPLEFT" and anchor[2] == tracker.NineSlice and anchor[3] == "BOTTOMLEFT",
    "the section hangs below the tracker's last section")
assertEqual(anchor[4], 30, "the section lines up with the tracker's sections")
assertEqual(anchor[5], 0, "the section keeps the tracker's spacing")
assertEqual(section.Header.template, "ObjectiveTrackerModuleHeaderTemplate", "the section uses the tracker's own header")
assertEqual(section.Header.Text.text, "Ginn-su Sword", "the header shows the list's name")
assertEqual(section.Header.plays, 1, "the header shines in like a new section")
assertTrue(not touchedTracker(), "the tracker itself is never moved or changed")
ClearTooltip()
tooltipName, tooltipUnit = "Shrike Bat", "mouseover"
postCalls[1].callback(GameTooltip)
assertEqual(tooltipLines[1] and tooltipLines[1].text, SKULL_ICON .. "Farming for Ginn-su Sword", "unit tooltips get the line")
ClearTooltip()
-- A unit frame's tooltip in combat, where the game hides the name.
tooltipName, tooltipUnit = SECRET, "target"
postCalls[1].callback(GameTooltip)
assertEqual(#tooltipLines, 0, "a hidden name on a unit frame's tooltip gets nothing")
ClearTooltip()
assertEqual(retail.clickers()[7].attributes.macrotext, RowText("/tar Shrike Bat"), "a click targets and marks with a skull")
assertEqual(retail.targetButton().attributes.macrotext, TargetText(unpack(SEED_TARS)), "the macro's click skips corpses here too")
for _, clicker in ipairs(retail.clickers()) do
    assertEqual(clicker.parent, UIParent, "buttons stay out of the tracker, so it never turns protected")
end

-- Buttons follow the section as the tracker grows and shrinks, out of combat.
section.rect = { 1000, 100, 260, 150 }
retail.tick()
local retailClickers = retail.clickers()
assertEqual(#retail.shownClickers(), 7, "a button over every name")
assertEqual(retailClickers[1].points[1][4], 1020, "the button lies over its name")
assertEqual(retailClickers[1].strata, "LOW", "the buttons share the tracker's strata, below open windows")
section.rect = { 1000, 60, 260, 150 }
inCombat = true
retail.tick()
assertEqual(retailClickers[1].points[1][5], 100, "buttons can't move in combat")
inCombat = false
retail.fire("PLAYER_REGEN_ENABLED")
assertEqual(retailClickers[1].points[1][5], 60, "buttons catch up as the fight ends")
-- The game turns on lockdown just after PLAYER_REGEN_DISABLED.
section.rect = { 1000, 80, 260, 150 }
retail.fire("PLAYER_REGEN_DISABLED")
assertEqual(retailClickers[1].points[1][5], 80, "buttons move one last time as a fight starts")

-- Collapsing the whole tracker hides the section too.
tracker.collapsed = true
retail.tick()
assertTrue(not section.shown, "a collapsed tracker hides the section")
assertEqual(#retail.shownClickers(), 0, "and its buttons")
tracker.collapsed = false
retail.tick()
assertTrue(section.shown and section.parent == tracker, "expanding the tracker brings the section back")
assertEqual(#retail.shownClickers(), 7, "with its buttons")
inCombat = true
tracker.collapsed = true
retail.tick()
assertTrue(not section.shown, "the section hides with the tracker in combat too")
assertEqual(#retail.shownClickers(), 7, "buttons wait for the fight to end")
inCombat = false
retail.fire("PLAYER_REGEN_ENABLED")
assertEqual(#retail.shownClickers(), 0, "then hide")
tracker.collapsed = false
retail.tick()

-- With nothing else to track, the tracker hides and the section takes its top.
tracker.shown = false
retail.tick()
assertTrue(section.shown and section.parent == UIParent, "the section stays when the tracker hides")
anchor = section.points[1]
assertTrue(anchor[1] == "TOPLEFT" and anchor[2] == tracker and anchor[5] == -38, "the section takes the tracker's top")
assertEqual(section.strata, "LOW", "the section keeps the tracker's strata on UIParent")
assertEqual(retailClickers[1].strata, "LOW", "and so do its buttons")
tracker.shown = true
retail.tick()
assertEqual(section.parent, tracker, "the section goes back in the tracker")

-- While the game hides whether the tracker shows, the section stays put; a
-- hidden strata falls back to the tracker's own.
tracker.IsShown = function() return SECRET end
tracker.shown = false
retail.tick()
assertEqual(section.parent, tracker, "the section stays put while the tracker's state is hidden")
tracker.IsShown = nil
tracker.GetFrameStrata = function() return SECRET end
retail.tick()
assertTrue(section.parent == UIParent and section.strata == "LOW", "a hidden tracker strata falls back to LOW")
tracker.GetFrameStrata = nil
tracker.shown = true
retail.tick()
assertEqual(section.parent, tracker, "the section goes back in the tracker")

-- In the column the game stacks below the minimap, the section takes the spot
-- the tracker would show in, not the one a hidden tracker kept from login.
local column = NewWidget("Frame")
local widgetBar = NewWidget("Frame", column)
widgetBar.layoutIndex, widgetBar.height, widgetBar.shown = 1, 40, false
local durability = NewWidget("Frame", column)
durability.layoutIndex, durability.height = 9, 75
local belowTracker = NewWidget("Frame", column)
belowTracker.layoutIndex, belowTracker.height = 500, 30
column.spacing = 10
column.GetChildren = function() return widgetBar, durability, tracker, belowTracker end
tracker.layoutParent, tracker.parent = column, column
tracker.layoutIndex, tracker.topPadding, tracker.width = 50, 15, 260
tracker.IsInDefaultPosition = function() return true end
tracker.shown = false
retail.tick()
anchor = section.points[1]
assertTrue(anchor[1] == "TOPLEFT" and anchor[2] == column and anchor[3] == "TOPRIGHT",
    "with the tracker hidden, the section hangs off the column, not the tracker's old spot")
assertEqual(anchor[4], -260, "the section lines up with the tracker's left edge")
assertEqual(anchor[5], -(75 + 10 + 15 + 38), "the section starts below the frames above the tracker")
durability.shown = false
retail.tick()
assertEqual(section.points[1][5], -(15 + 38), "the section moves up when a frame above the tracker goes")
durability.shown = true
durability.GetHeight = function() return SECRET end
retail.tick()
assertEqual(section.points[1][2], tracker, "a frame above it that can't be measured leaves the section on the tracker")
durability.GetHeight = nil
retail.tick()
assertEqual(section.points[1][2], column, "and it goes back to the column once it can")
durability.IsShown = function() return SECRET end
retail.tick()
assertEqual(section.points[1][2], tracker, "so does a frame above it whose shown state is hidden")
durability.IsShown = nil
retail.tick()
tracker.IsInDefaultPosition = function() return false end
retail.tick()
assertEqual(section.points[1][2], tracker, "a tracker moved in Edit Mode keeps the section on it")
tracker.IsInDefaultPosition = function() return true end
tracker.shown = true
retail.tick()
assertEqual(section.parent, tracker, "the section goes back in the tracker")

-- The section's own minimize button, through the tracker's header.
local sectionMinimize = section.Header.MinimizeButton
sectionMinimize.scripts.OnClick(sectionMinimize)
assertEqual(section.Header.collapsedState, true, "the header shows the section collapsed")
assertEqual(section.height, 26, "a collapsed section is just its header")
assertEqual(#retail.shownClickers(), 0, "a collapsed section has no buttons")
sectionMinimize.scripts.OnClick(sectionMinimize)
assertEqual(section.Header.collapsedState, false, "and expands again")

-- The tracker's text size: the section lays out again.
lineHeight = 16
retail.tick()
assertEqual(section.height, 26 + 10 + 7 * 16 + 6 * 4, "bigger text, taller section")
lineHeight = 12
retail.tick()
inCombat = true
lineHeight = 16
retail.tick()
assertEqual(section.height, 26 + 10 + 7 * 16 + 6 * 4, "the section lays out again in combat")
assertEqual(retailClickers[1].height, 12, "but its buttons wait for the fight to end")
inCombat = false
retail.fire("PLAYER_REGEN_ENABLED")
assertEqual(retailClickers[1].height, 16, "then catch up")
lineHeight = 12
retail.tick()
assertTrue(not touchedTracker(), "the tracker itself is never moved or changed")

-- No macro, no section, no buttons.
assertTrue(retail.RPMacros.Remove(retail.FarmList.Macros[1]), "the Farm macro removes")
retail.fire("UPDATE_MACROS")
assertTrue(not section.shown, "the section goes with the macro")
assertEqual(#retail.shownClickers(), 0, "and its buttons")
retail.tick()
assertTrue(not section.shown, "and doesn't come back on its own")

-- =========================
-- Hidden page and strings
-- =========================
local config = read("Settings/Config.lua")
assertContains(config, "macros = FarmList.Macros or {}", "Farming section on the hidden page")
assertContains(config, 'checkPrefix = "CP_FarmMacro_"', "Farming section checkboxes")
assertContains(config, 'image = GetSettingsImage(nil, "farmlist.png")', "Farming section preview")
assertContains(config, '["farmlist.png"] = true', "Farming preview listed for Forever")
assertTrue(io.open(repo .. "/Art/Settings/Forever/farmlist.png", "rb") ~= nil, "Farming preview image")
for _, code in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
    local strings = read("Localization/" .. code .. ".lua")
    for _, key in ipairs({ "SECTION_FARMING", "FARM_LIST_NAME", "FARM_LIST_DESCRIPTION", "FARM_LIST_TOOLTIP", "FARM_LIST_TOOLTIP_NO_TITLE" }) do
        assertContains(strings, "L." .. key .. " = ", code .. " " .. key)
    end
    local description = strings:match('L%.FARM_LIST_DESCRIPTION = "(.-)"\n')
    for _, needle in ipairs({ "{name}", "{hl}/tar{/hl}", "{hl}#{/hl}" }) do
        assertContains(description, needle, code .. " FARM_LIST_DESCRIPTION " .. needle)
    end
    -- The sidebar has room for a short text under the preview, not the
    -- whole macro.
    local characters = select(2, description:gsub("[^\128-\191]", ""))
    assertTrue(not description:find("{body}", 1, true) and characters <= 450,
        code .. " FARM_LIST_DESCRIPTION fits the sidebar (" .. characters .. " characters)")
    local tooltip = strings:match('L%.FARM_LIST_TOOLTIP = "(.-)"\n')
    local _, placeholders = tooltip:gsub("%%s", "")
    assertEqual(placeholders, 1, code .. " FARM_LIST_TOOLTIP takes the list's name once")
end

print("farm-list fixtures ok")
