#!/usr/bin/env lua
-- Offline checks for the Farm List: reading the list, the seed list in every
-- language, the list kept in Carpenter and an old Farm macro taken in once,
-- the key binding's button, the "+" that adds your target, the list in the
-- quest tracker and on its own, the secure buttons that target by name, mark
-- with a skull and only move out of combat, and the tooltip line.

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
SLASH_TARGET_MARKER1 = "/tm"
-- The game's names for the commands. Macros use the shortest; a list line
-- reads as /target.
SLASH_TARGET1, SLASH_TARGET2, SLASH_TARGET3 = "/target", "/tar", "/zielen"
SLASH_TARGET_EXACT1 = "/targetexact"
SLASH_CLEARTARGET1 = "/cleartarget"
SLASH_CLICK1 = "/click"
-- One press runs no more than 255 bytes of macro text.
local MACRO_LIMIT = 255
-- The skull: a secure /click on the button whose raidtarget action sets it.
-- /tm runs through the chat box's handling, which other addons can taint.
local MARK_LINE = "/click CP_FarmSkull"
local MARK = "\n" .. MARK_LINE
-- How Farm macros Carpenter made used to set it.
local OLD_MARK_LINE = "/tm [@target,harm,nodead] !8"
local OLD_MARK = "\n" .. OLD_MARK_LINE
local CLEAR_LINE = "/cleartarget [dead]"
local CLEAR = CLEAR_LINE .. "\n"
local CHECK = "[dead][noharm] "
-- What an earlier Farm macro ended with; the game doesn't run it from a macro.
local CLICK_LINE = "/click CarpenterFarmTarget"
-- Macros target with /tar, the shortest name for /target.
local function Short(line) return (line:gsub("^/target ", "/tar ")) end
-- A click on a name: the target let go, its name, a corpse let go, the skull.
local function RowText(line) return "/cleartarget\n" .. Short(line) .. "\n" .. CLEAR_LINE .. MARK end
-- The key binding's names: the first, then the rest only while no living
-- enemy is targeted.
local function NameLines(lines)
    local out = {}
    for index, line in ipairs(lines) do
        line = Short(line)
        out[index] = index > 1 and line:gsub("^(%S+) ", "%1 " .. CHECK, 1) or line
    end
    return out
end
-- The key binding when it all fits in one macro: the target let go, the
-- names, a corpse let go, the skull.
local function TargetText(lines)
    return "/cleartarget\n" .. table.concat(NameLines(lines), "\n") .. "\n" .. CLEAR_LINE .. MARK
end
-- The key binding when it doesn't: the press lets go of the target and tries
-- the first names, the release tries the rest, lets go of a corpse and sets
-- the skull.
local function SplitText(lines, pressCount)
    local press, release = { "/cleartarget" }, {}
    for index, line in ipairs(NameLines(lines)) do
        if index <= pressCount then press[#press + 1] = line else release[#release + 1] = line end
    end
    release[#release + 1] = CLEAR_LINE
    release[#release + 1] = MARK_LINE
    return table.concat(press, "\n"), table.concat(release, "\n")
end
-- The game's lookup of a secure button's attribute, as SecureTemplates.lua
-- describes it: modifiers-name-button, then *name-button, modifiers-name*,
-- *name*, and the name alone. Ctrl+Shift held makes the prefix "ctrl-shift-".
local function Modified(button, name, mouseButton, prefix)
    local suffix = mouseButton == "LeftButton" and "1" or "-" .. mouseButton
    local attributes = button.attributes
    return attributes[prefix .. name .. suffix] or attributes["*" .. name .. suffix]
        or attributes[prefix .. name .. "*"] or attributes["*" .. name .. "*"] or attributes[name]
end
-- What a key press and its release run, the way SecureActionButton_OnClick
-- does for a button with pressAndHoldAction: the press is turned by
-- downbutton and runs "type", the release runs "typerelease".
local function KeyRuns(button, prefix)
    prefix = prefix or ""
    local pressButton = Modified(button, "downbutton", "LeftButton", prefix) or "LeftButton"
    local press = Modified(button, "type", pressButton, prefix) == "macro"
        and Modified(button, "macrotext", pressButton, prefix) or nil
    local release = Modified(button, "typerelease", "LeftButton", prefix) == "macro"
        and Modified(button, "macrotext", "LeftButton", prefix) or nil
    return press, release
end
-- Whether the skull button, clicked by /click, sets the skull: an enemy turns
-- the click into its harmbutton, which needs a type.
local function SkullAction(button, enemy, prefix)
    prefix = prefix or ""
    local mouseButton = enemy and Modified(button, "harmbutton", "LeftButton", prefix) or "LeftButton"
    return Modified(button, "type", mouseButton, prefix), Modified(button, "unit", mouseButton, prefix),
        Modified(button, "marker", mouseButton, prefix), Modified(button, "action", mouseButton, prefix)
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
-- Your target, for the "+".
local targetName
UnitExists = function(unit) return unit == "target" and targetName ~= nil end
UnitName = function(unit) if unit == "target" then return targetName end end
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
    Hide = function() end,
    SetOwner = function(self, owner) self.owner = owner end,
    SetText = function(self, text) self.text = text end,
}

-- Macros: account-wide ones from 1 up, as the game numbers them. The list
-- reads an old Farm macro once and may delete it; it never makes or edits one.
local macros = {}
GetMacroIndexByName = function(name)
    for index, macro in ipairs(macros) do
        if macro.name == name then return index end
    end
    return 0
end
GetMacroBody = function(index) return macros[index] and macros[index].body end
CreateMacro = function() error("the Farm List never makes a macro") end
EditMacro = function() error("the Farm List never edits a macro") end
DeleteMacro = function(index)
    assertTrue(not inCombat, "macros can't be deleted in combat")
    table.remove(macros, index)
end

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
    assert(loadfile(repo .. "/Modules/FarmList.lua"))("Carpenter", ns)
    local client = {
        FarmList = assert(ns.Private.FarmList, "Farm List module did not load"),
        created = created,
    }
    for _, widget in ipairs(created) do
        if widget.events.UPDATE_MACROS then client.events = widget end
        if widget.scripts.OnUpdate then client.watcher = widget end
    end
    assertTrue(client.events and client.events.events.PLAYER_ENTERING_WORLD,
        "the list should load with the world and read an old Farm macro once macros load")
    assertTrue(client.events.events.PLAYER_TARGET_CHANGED, "the + should follow your target")
    assertTrue(client.events.events.PLAYER_REGEN_DISABLED and client.events.events.PLAYER_REGEN_ENABLED,
        "the buttons should catch up around every fight")
    assertTrue(client.watcher ~= nil, "the list needs a watcher to keep its buttons in place")
    function client.fire(event) client.events.scripts.OnEvent(client.events, event) end
    function client.tick() client.watcher.scripts.OnUpdate(client.watcher, 0.2) end
    -- The secure buttons over the names, in row order, and the ones you can
    -- click; the key binding's button apart.
    function client.clickers()
        local list = {}
        for _, widget in ipairs(created) do
            if widget.template == "SecureActionButtonTemplate" and widget.name == nil then list[#list + 1] = widget end
        end
        return list
    end
    function client.named(name)
        for _, widget in ipairs(created) do
            if widget.name == name then return widget end
        end
    end
    function client.targetButton() return client.named("CarpenterFarmTarget") end
    function client.skullButton() return client.named("CP_FarmSkull") end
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
local FarmList = classic.FarmList
local fire, tick = classic.fire, classic.tick
assertEqual(requestedItems[1], 9424, "the seed item should load early so the list gets its name")

-- Parse: a name per line, or a line that targets by name as an old Farm macro
-- had them.
local title, entries = FarmList.Parse(table.concat({
    "#showtooltip",
    "# Ginn-su Sword ",
    "  Stonevault Brawler  ",
    "/target [nodead] Shrike Bat",
    "/targetexact [harm][nodead] Stone Steward",
    "/TAR Earthen Sculptor",
    "/cast Fireball",
    "/tar ",
    "/tar [nodead]",
    "[nodead]",
    "   ",
    "#Second title",
}, "\r\n"))
assertEqual(title, "Ginn-su Sword", "the first # line names the list")
assertEqual(#entries, 4, "only names are listed")
assertEqual(entries[1].name, "Stonevault Brawler", "a line is a name")
assertEqual(entries[2].name, "Shrike Bat", "/target drops its conditions from the name")
assertEqual(entries[3].name, "Stone Steward", "/targetexact drops every condition")
assertTrue(entries[3].exact and not entries[1].exact and not entries[2].exact, "only /targetexact needs the whole name")
assertEqual(entries[4].name, "Earthen Sculptor", "commands are case-insensitive")
assertTrue(entries[1].slash == "/target" and entries[4].slash == "/target", "names and /tar lines target with /target")
assertEqual(entries[3].slash, "/targetexact", "a /targetexact line keeps its command")
assertEqual((FarmList.Parse("#show\n#showtooltip Hearthstone\nBat")), nil, "#show lines don't name the list")
local noTitle, none = FarmList.Parse(nil)
assertTrue(noTitle == nil and #none == 0, "no text, no list")

-- Format writes the list back as you'd type it.
local formatted = FarmList.Format(title, entries)
assertEqual(formatted, "#Ginn-su Sword\nStonevault Brawler\nShrike Bat\n/targetexact Stone Steward\nEarthen Sculptor",
    "a name per line, the whole-name ones as /targetexact")
local againTitle, again = FarmList.Parse(formatted)
assertEqual(againTitle, title, "the title comes back")
for index, entry in ipairs(entries) do
    assertTrue(again[index].name == entry.name and again[index].exact == entry.exact and again[index].slash == entry.slash,
        "entry " .. index .. " comes back")
end
assertEqual(FarmList.Format(nil, {}), "", "an empty list is empty text")

-- The key binding's macro: every name, the first living one wins.
local shortPress, shortRelease = FarmList.BuildTargetText(entries)
assertEqual(shortPress, TargetText({
    "/target Stonevault Brawler", "/target Shrike Bat", "/targetexact Stone Steward", "/target Earthen Sculptor",
}), "the binding lets go of the target, skips corpses, stops at the first living mob and marks it")
assertEqual(shortRelease, nil, "a short list fits in the press")
local twice = FarmList.BuildTargetText((select(2, FarmList.Parse("Stone Steward\nShrike Bat\nstone steward"))))
assertEqual(twice, TargetText({ "/target Stone Steward", "/target Shrike Bat" }), "a name on the list twice is tried once")
-- A long list: the press and the release each stay within a macro, the
-- release ends with the skull, and names past both are left to clicks.
local many = {}
for index = 1, 60 do many[index] = { name = "Stonevault Mob " .. index, slash = "/target" } end
local manyPress, manyRelease = FarmList.BuildTargetText(many)
assertTrue(#manyPress <= MACRO_LIMIT and #manyRelease <= MACRO_LIMIT, "neither half runs past what the game runs")
assertTrue(#manyPress > MACRO_LIMIT - 40 and #manyRelease > MACRO_LIMIT - 40, "both halves are filled")
assertTrue(manyPress:find("^/cleartarget\n/tar Stonevault Mob 1\n/tar %[dead%]%[noharm%] Stonevault Mob 2\n") ~= nil,
    "the press starts with the top of the list")
local TAIL = "\n" .. CLEAR_LINE .. MARK
assertEqual(manyRelease:sub(-#TAIL), TAIL, "the release always ends with the skull")
assertTrue(not manyPress:find(MARK_LINE, 1, true), "the press doesn't mark yet")
local lastPress = tonumber(manyPress:match("Stonevault Mob (%d+)$"))
local firstRelease = tonumber(manyRelease:match("^/tar %[dead%]%[noharm%] Stonevault Mob (%d+)\n"))
assertEqual(firstRelease, lastPress + 1, "the release goes on where the press stopped")
assertTrue(not manyRelease:find("Stonevault Mob 60", 1, true), "names past both macros are left out")

-- The seed list, in every language, with every name.
local seedLocales = { "itIT" }
for code in pairs(FarmList.SeedMobs) do seedLocales[#seedLocales + 1] = code end
for _, code in ipairs(seedLocales) do
    local mobs = FarmList.SeedMobs[code] or FarmList.SeedMobs.enUS
    assertEqual(#mobs, 7, code .. " seed has all seven mobs")
    for _, name in ipairs({ "", "Ginn-su Sword", "Меч Гинн-су из Ульдамана" }) do
        local seedTitle, seeded = FarmList.Parse(FarmList.BuildSeedText(code, name))
        assertEqual(seedTitle, name ~= "" and name or nil, code .. " seed title")
        assertEqual(#seeded, #mobs, code .. " seed lists every mob")
        for index = 1, #mobs do
            assertEqual(seeded[index].name, mobs[index], code .. " seed mob " .. index)
        end
    end
end
assertEqual(FarmList.BuildSeedText("itIT", ""), FarmList.BuildSeedText("enUS", ""), "Italian falls back to English names")
assertEqual(FarmList.BuildSeedText("esMX", ""), FarmList.BuildSeedText("esES", ""), "Latin American Spanish uses the Spanish names")
assertEqual(FarmList.BuildSeedText("enUS"), "#Ginn-su Sword\n" .. FarmList.BuildSeedText("enUS", ""), "the item's name goes on top")
assertEqual(FarmList.SeedMobs.ruRU[1], "Буян из племени Каменного Свода", "Russian keeps the whole names")

-- Nothing to farm yet: no list, no button for the binding, nothing saved.
fire("PLAYER_ENTERING_WORLD")
fire("UPDATE_MACROS")
assertEqual(FarmList.GetFrame(), nil, "no list until you check it")
assertEqual(classic.targetButton(), nil, "no binding button without names")
assertEqual(classic.skullButton(), nil, "no skull button without names")
assertEqual(CarpenterDB.farmList, nil, "nothing is saved until you check the list")
assertTrue(not FarmList.IsEnabled() and FarmList.GetText() == "", "the list starts off and empty")

-- Checking the list starts it with the seed, account-wide in CarpenterDB.
local changes = 0
FarmList.SetChangeCallback(function() changes = changes + 1 end)
FarmList.SetEnabled(true)
assertEqual(changes, 1, "the settings page hears of the change")
local seededText = table.concat({
    "#Ginn-su Sword",
    "Stonevault Brawler", "Stonevault Mauler", "Shadowforge Geologist", "Earthen Sculptor",
    "Stonevault Geomancer", "Stone Steward", "Shrike Bat",
}, "\n")
assertTrue(CarpenterDB.farmList and CarpenterDB.farmList.enabled == true, "the list is saved as on")
assertEqual(CarpenterDB.farmList.text, seededText, "a new list starts with the seed")
assertEqual(FarmList.GetText(), seededText, "the text box shows the list")
local SEED_COUNT = 7
local SEED_LINES = {}
for index, mob in ipairs(FarmList.SeedMobs.enUS) do SEED_LINES[index] = "/target " .. mob end
-- The seven seed mobs don't fit in one macro: six go with the press, the
-- seventh with the release.
local SEED_PRESS, SEED_RELEASE = SplitText(SEED_LINES, 6)
assertTrue(#SEED_PRESS <= MACRO_LIMIT and #SEED_RELEASE <= MACRO_LIMIT and #TargetText(SEED_LINES) > MACRO_LIMIT,
    "the seed needs both macros")

-- The key binding presses a hidden button that runs the whole list.
assertEqual(FarmList.BindingName, "CLICK CarpenterFarmTarget:LeftButton", "the binding clicks the list's button")
local binding = assert(classic.targetButton(), "the list needs a button for the binding")
assertEqual(_G.CarpenterFarmTarget, binding, "a binding finds its button by name")
assertTrue(binding.parent == nil and binding.template == "SecureActionButtonTemplate", "a secure button of its own")
assertTrue(binding.attributes.type == "macro" and binding.attributes.typerelease == "macro", "the binding runs macros")
assertEqual(binding.attributes.pressAndHoldAction, true, "the key's press and its release each run one")
assertTrue(binding.clicks and binding.clicks[1] == "AnyUp" and binding.clicks[2] == "AnyDown",
    "the binding hears the key's press and release")
for _, prefix in ipairs({ "", "ctrl-shift-", "alt-" }) do
    local press, release = KeyRuns(binding, prefix)
    assertEqual(press, SEED_PRESS, "the press runs the top of the list, modifiers '" .. prefix .. "'")
    assertEqual(release, SEED_RELEASE, "the release runs the rest and the skull, modifiers '" .. prefix .. "'")
end

-- The skull: the mark line clicks a secure button that sets it.
local skull = assert(classic.skullButton(), "the mark line needs its button")
assertEqual(_G.CP_FarmSkull, skull, "/click finds the button by name")
assertTrue(skull.parent == nil and skull.template == "SecureActionButtonTemplate", "a secure button of its own")
for _, prefix in ipairs({ "", "ctrl-shift-", "shift-" }) do
    local actionType, unit, marker, action = SkullAction(skull, true, prefix)
    assertEqual(actionType, "raidtarget", "it marks an enemy through the secure raidtarget action, modifiers '" .. prefix .. "'")
    assertTrue(unit == "target" and marker == 8 and action == "set",
        "your target, with the skull, never taking one off, modifiers '" .. prefix .. "'")
    assertEqual((SkullAction(skull, false, prefix)), nil, "anything but an enemy gets nothing, modifiers '" .. prefix .. "'")
end
assertTrue(skull.attributes.useOnKeyDown == false and skull.clicks and skull.clicks[1] == "AnyUp",
    "/click presses it with a release, so it acts on that")
assertTrue(not (SEED_PRESS .. SEED_RELEASE):find("/tm", 1, true), "no /tm, which other addons can taint")

local list = assert(FarmList.GetFrame(), "checking the list should bring it up")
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
assertEqual(#rows, SEED_COUNT, "one row per mob")
local clickers = classic.clickers()
for index, row in ipairs(rows) do
    local mob = FarmList.SeedMobs.enUS[index]
    assertEqual(row.Text.text, mob, "row " .. index .. " name")
    assertTrue(row.template == nil, "row " .. index .. " is plain, so it can follow the tracker")
    local clicker = assert(clickers[index], "row " .. index .. " needs a button")
    assertEqual(clicker.parent, UIParent, "row " .. index .. "'s button stays out of the list")
    assertEqual(clicker.attributes.type, "macro", "row " .. index .. " runs a macro")
    assertEqual(clicker.attributes.macrotext, RowText("/target " .. mob), "row " .. index .. " targets its mob, never a corpse, and marks it")
    assertEqual(clicker.attributes.useOnKeyDown, false, "row " .. index .. " targets once, on mouse up")
    assertEqual(clicker.clicks and clicker.clicks[1], "LeftButtonUp", "row " .. index .. " answers left clicks")
end
assertEqual(list.height, 26 + 10 + SEED_COUNT * 12 + (SEED_COUNT - 1) * 4, "the list is as tall as the tracker would draw it")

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
assertEqual(#classic.shownClickers(), SEED_COUNT, "a button over every name")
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
assertEqual(list.height, 26 + 10 + SEED_COUNT * 12 + (SEED_COUNT - 1) * 4, "hidden text heights lay out as one line each")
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
    FarmList.Refresh()
    assertEqual(#classic.shownClickers(), 0, "no buttons while the game hides " .. what)
    tick()
    target[method] = original
    tick()
    assertEqual(#classic.shownClickers(), SEED_COUNT, "the buttons come back once it shows " .. what)
end

-- Your edits: a new list, fewer mobs. Typing in the text box changes the list
-- as you go; the box doesn't hear its own typing back.
changes = 0
FarmList.SetText("#Felcloth\nJadefire Rogue\n/cast Fireball\n/tar [nodead] Jadefire Felsworn", true)
assertEqual(changes, 0, "the text box isn't handed back what it typed")
rows = rowsShown()
assertEqual(list.Header.Text.text, "Felcloth", "the header follows the text")
assertEqual(#rows, 2, "rows for removed mobs hide")
assertEqual(#classic.shownClickers(), 2, "buttons for removed mobs hide")
assertEqual(rows[2].Text.text, "Jadefire Felsworn", "rows follow the text")
assertEqual(clickers[2].attributes.macrotext, RowText("/target Jadefire Felsworn"),
    "a click targets its name whatever conditions its line had")
assertEqual(KeyRuns(binding), TargetText({ "/target Jadefire Rogue", "/target Jadefire Felsworn" }),
    "the binding follows the text")
assertEqual(select(2, KeyRuns(binding)), nil, "and a short list leaves the release nothing")

-- Unchecking keeps the text for next time, and checking brings it back as it was.
FarmList.SetEnabled(false)
assertTrue(not list.shown and #classic.shownClickers() == 0, "an unchecked list hides with its buttons")
assertTrue(KeyRuns(binding) == nil and select(2, KeyRuns(binding)) == nil, "the binding does nothing while the list is off")
assertTrue(CarpenterDB.farmList.enabled == false and CarpenterDB.farmList.text:find("Felcloth", 1, true) ~= nil,
    "the text is kept")
FarmList.SetEnabled(true)
assertEqual(list.Header.Text.text, "Felcloth", "checking again keeps your list, never the seed")
assertEqual(#rowsShown(), 2, "with its names")

FarmList.SetText("Jadefire Rogue")
assertEqual(list.Header.Text.text, "Farming", "a list without a # line gets a plain name")
assertEqual(FarmList.GetTooltipLine("Jadefire Rogue"), SKULL_ICON .. "On your farm list", "a list without a name still says so")

FarmList.SetText("#Felcloth\nJadefire\n/targetexact Xorothian")
assertTrue(FarmList.GetTooltipLine("Jadefire Shadowstalker") ~= nil, "a name finds a mob by its start, like /tar")
assertEqual(FarmList.GetTooltipLine("Xorothian Dreadsteed"), nil, "/targetexact needs the whole name")
assertTrue(FarmList.GetTooltipLine("Xorothian") ~= nil, "/targetexact finds the whole name")
assertEqual(clickers[2].attributes.macrotext, RowText("/targetexact Xorothian"), "a click keeps its name's command")
assertEqual(FarmList.GetTooltipLine("Fel Jadefire"), nil, "a name only matches from its start")

FarmList.SetText("")
assertTrue(not list.shown and #classic.shownClickers() == 0, "an empty list hides")
assertTrue(KeyRuns(binding) == nil and select(2, KeyRuns(binding)) == nil, "and the binding does nothing")
FarmList.SetText("Jadefire Rogue")
assertTrue(list.shown, "a name brings it back")

-- The "+" on the header adds your target: a mob whose name the game shows.
local add = assert(list.Header.AddButton, "the header needs a + button")
assertTrue(add.parent == list.Header and add.template == nil, "the + is a plain button on the header")
local function targetChanged(name, player)
    targetName, players.target = name, player
    fire("PLAYER_TARGET_CHANGED")
    return add.shown
end
assertTrue(not targetChanged(nil), "no target, no +")
assertTrue(targetChanged("Kobold Tunneler", false), "a mob that isn't on the list gets a +")
assertEqual(add.unitName, "Kobold Tunneler", "the + knows whom it adds")
add.scripts.OnEnter(add)
assertTrue(GameTooltip.owner == add and GameTooltip.text == "Add Kobold Tunneler", "its tooltip says whom it adds")
add.scripts.OnLeave(add)
assertTrue(not targetChanged("Jadefire Rogue", false), "a mob already on the list gets no +")
assertTrue(not targetChanged("jadefire rogue scout", false), "nor one the list finds by its start")
assertTrue(not targetChanged("Kobold Tunneler", true), "players get no +")
assertTrue(not targetChanged("Kobold Tunneler", SECRET), "nor a target the game won't say is a player")
assertTrue(not targetChanged(SECRET, false), "nor a mob whose name the game hides")
assertTrue(targetChanged("Kobold Tunneler", false), "the + comes back")
changes = 0
add.scripts.OnClick(add)
assertEqual(FarmList.GetText(), "Jadefire Rogue\nKobold Tunneler", "the + adds a line with the name")
assertEqual(changes, 1, "the text box hears of it")
assertEqual(#rowsShown(), 2, "the new name shows on the list")
assertEqual(clickers[2].attributes.macrotext, RowText("/target Kobold Tunneler"), "and gets a button")
assertTrue(not add.shown, "a name that's on the list now gets no +")
FarmList.AddName("Kobold Tunneler")
assertEqual(FarmList.GetText(), "Jadefire Rogue\nKobold Tunneler", "a name is never added twice")
FarmList.SetText("Jadefire Rogue\n")
FarmList.AddName("Kobold Tunneler")
assertEqual(FarmList.GetText(), "Jadefire Rogue\nKobold Tunneler", "a trailing line break isn't doubled")
FarmList.SetText("Jadefire Rogue")
assertTrue(targetChanged("Kobold Tunneler", false), "the + is back for a name taken off")
inCombat = true
fire("PLAYER_REGEN_DISABLED")
targetName = SECRET
fire("PLAYER_TARGET_CHANGED")
assertTrue(not add.shown, "a fight that hides names hides the +")
inCombat = false
targetChanged(nil)

-- Combat
inCombat = true
FarmList.SetText("#Runecloth\nWinterfall Shaman")
assertEqual(list.Header.Text.text, "Farming", "the list can't change in combat")
assertEqual(KeyRuns(binding), TargetText({ "/target Jadefire Rogue" }), "nor the binding")
assertTrue(Carpenter.AfterCombatQueue.FarmList ~= nil, "the list should catch up after combat")
inCombat = false
Carpenter:RunAfterCombatQueue()
assertEqual(list.Header.Text.text, "Runecloth", "the list catches up after combat")
assertEqual(clickers[1].attributes.macrotext, RowText("/target Winterfall Shaman"), "buttons catch up after combat")
assertEqual(KeyRuns(binding), TargetText({ "/target Winterfall Shaman" }), "the binding catches up after combat")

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

-- Unchecking the list hides it.
FarmList.SetEnabled(false)
assertTrue(not list.shown, "an unchecked list hides")
assertEqual(#classic.shownClickers(), 0, "its buttons go with it")
targetName = "Kobold Tunneler"
fire("PLAYER_TARGET_CHANGED")
assertTrue(not add.shown, "an unchecked list offers no +")
targetName = nil

-- =========================
-- A Farm macro from before the list lived in Carpenter
-- =========================
-- Macros load after the world. A Farm macro Carpenter made becomes the list
-- once; the macro goes unless you wrote other lines into it.
local SEED_BODY_LINES = { "#Ginn-su Sword" }
for _, line in ipairs(SEED_LINES) do SEED_BODY_LINES[#SEED_BODY_LINES + 1] = line:gsub("^/target", "/tar") end
local function OldMacro(before, after)
    local lines = {}
    for _, line in ipairs(before or {}) do lines[#lines + 1] = line end
    lines[#lines + 1] = SEED_BODY_LINES[1]
    for index = 2, #SEED_BODY_LINES do lines[#lines + 1] = SEED_BODY_LINES[index] end
    for _, line in ipairs(after or {}) do lines[#lines + 1] = line end
    return table.concat(lines, "\n")
end
local function Import(body)
    CarpenterDB = {}
    macros = {}
    local client = LoadClient()
    client.fire("PLAYER_ENTERING_WORLD")
    macros = { { name = "Dance", body = "/dance" }, { name = "Farm", body = body }, { name = "Fish", body = "/cast Fishing" } }
    client.fire("UPDATE_MACROS")
    return client
end
local function macroNames()
    local names = {}
    for _, macro in ipairs(macros) do names[#names + 1] = macro.name end
    return table.concat(names, ",")
end

-- As 2690c9a made it: each name after the first only while no living enemy
-- is targeted.
local function CheckedMacro(clearDead)
    local lines = { "#Ginn-su Sword", "/cleartarget", SEED_BODY_LINES[2] }
    for index = 3, #SEED_BODY_LINES do lines[#lines + 1] = (SEED_BODY_LINES[index]:gsub("^/tar ", "/tar " .. CHECK)) end
    if clearDead then lines[#lines + 1] = CLEAR_LINE end
    lines[#lines + 1] = OLD_MARK_LINE
    return table.concat(lines, "\n")
end
local imported = {
    { "with the click", OldMacro(nil, { CLICK_LINE }) },
    { "with the click and Windows line breaks", (OldMacro(nil, { CLICK_LINE }):gsub("\n", "\r\n")) },
    { "with the skull", "#Ginn-su Sword\n" .. CLEAR .. table.concat(SEED_BODY_LINES, "\n", 2) .. OLD_MARK },
    { "with the check on each name", CheckedMacro(false) },
    { "that lets go of corpses", CheckedMacro(true) },
}
for _, case in ipairs(imported) do
    local client = Import(case[2])
    local saved = CarpenterDB.farmList
    assertTrue(saved and saved.enabled == true, "a Farm macro " .. case[1] .. " becomes a checked list")
    assertEqual(saved.text, seededText, "a Farm macro " .. case[1] .. " keeps its title and names")
    assertEqual(macroNames(), "Dance,Fish", "a Farm macro " .. case[1] .. " goes, and only it")
    assertTrue(client.FarmList.GetFrame() and client.FarmList.GetFrame().shown, "the list shows right away")
    local press, release = KeyRuns(client.targetButton())
    assertTrue(press == SEED_PRESS and release == SEED_RELEASE, "and the binding runs it")
end

-- One you wrote other lines into becomes the list and stays.
local yours = OldMacro(nil, { "/cast Fireball", OLD_MARK_LINE })
local client = Import(yours)
assertEqual(CarpenterDB.farmList.text, seededText, "a Farm macro with your lines becomes the list")
assertEqual(macroNames(), "Dance,Farm,Fish", "and stays")
assertEqual(macros[2].body, yours, "as you wrote it")
-- Once: the list is yours from then on.
client.FarmList.SetText("Kobold Tunneler")
client.fire("UPDATE_MACROS")
client.fire("PLAYER_ENTERING_WORLD")
assertEqual(CarpenterDB.farmList.text, "Kobold Tunneler", "a Farm macro is only read once")
client.FarmList.SetEnabled(false)
client.fire("UPDATE_MACROS")
assertTrue(not client.FarmList.IsEnabled(), "an unchecked list stays unchecked")

-- A Farm macro Carpenter didn't make is yours alone.
for _, body in ipairs({ OldMacro(), "#Ore\n/cast Find Minerals" }) do
    Import(body)
    assertEqual(CarpenterDB.farmList, nil, "a Farm macro without the skull or click isn't read")
    assertEqual(macroNames(), "Dance,Farm,Fish", "and stays")
end

-- In combat the macro waits.
CarpenterDB = {}
macros = {}
client = LoadClient()
macros = { { name = "Farm", body = OldMacro(nil, { CLICK_LINE }) } }
inCombat = true
client.fire("UPDATE_MACROS")
assertTrue(CarpenterDB.farmList == nil and #macros == 1, "a Farm macro is read after combat")
inCombat = false
Carpenter:RunAfterCombatQueue()
assertTrue(CarpenterDB.farmList ~= nil and #macros == 0, "and then it becomes the list")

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
CarpenterDB = {}
macros = {}
retail.fire("PLAYER_ENTERING_WORLD")
retail.FarmList.SetEnabled(true)
local section = assert(retail.FarmList.GetFrame(), "checking the list should bring up the section")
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
tooltipName, tooltipUnit = "Stonevault Geomancer", "mouseover"
postCalls[1].callback(GameTooltip)
assertEqual(tooltipLines[1] and tooltipLines[1].text, SKULL_ICON .. "Farming for Ginn-su Sword", "unit tooltips get the line")
ClearTooltip()
-- A unit frame's tooltip in combat, where the game hides the name.
tooltipName, tooltipUnit = SECRET, "target"
postCalls[1].callback(GameTooltip)
assertEqual(#tooltipLines, 0, "a hidden name on a unit frame's tooltip gets nothing")
ClearTooltip()
assertEqual(retail.clickers()[5].attributes.macrotext, RowText("/target Stonevault Geomancer"), "a click targets and marks with a skull")
local retailPress, retailRelease = KeyRuns(retail.targetButton(), "ctrl-shift-")
assertTrue(retailPress == SEED_PRESS and retailRelease == SEED_RELEASE, "the binding runs the whole list")
assertEqual((SkullAction(retail.skullButton(), true, "ctrl-shift-")), "raidtarget", "the skull goes through the secure action here too")
local sectionAdd = assert(section.Header.AddButton, "the tracker's header gets the + too")
assertEqual(sectionAdd.points[1][2], section.Header.MinimizeButton, "the + sits next to the minimize button")
targetName, players.target = "Kobold Tunneler", false
retail.fire("PLAYER_TARGET_CHANGED")
assertTrue(sectionAdd.shown, "the + shows for a mob in the tracker too")
targetName = nil
retail.fire("PLAYER_TARGET_CHANGED")
for _, clicker in ipairs(retail.clickers()) do
    assertEqual(clicker.parent, UIParent, "buttons stay out of the tracker, so it never turns protected")
end

-- Buttons follow the section as the tracker grows and shrinks, out of combat.
section.rect = { 1000, 100, 260, 150 }
retail.tick()
local retailClickers = retail.clickers()
assertEqual(#retail.shownClickers(), SEED_COUNT, "a button over every name")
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
assertEqual(#retail.shownClickers(), SEED_COUNT, "with its buttons")
inCombat = true
tracker.collapsed = true
retail.tick()
assertTrue(not section.shown, "the section hides with the tracker in combat too")
assertEqual(#retail.shownClickers(), SEED_COUNT, "buttons wait for the fight to end")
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
assertEqual(section.height, 26 + 10 + SEED_COUNT * 16 + (SEED_COUNT - 1) * 4, "bigger text, taller section")
lineHeight = 12
retail.tick()
inCombat = true
lineHeight = 16
retail.tick()
assertEqual(section.height, 26 + 10 + SEED_COUNT * 16 + (SEED_COUNT - 1) * 4, "the section lays out again in combat")
assertEqual(retailClickers[1].height, 12, "but its buttons wait for the fight to end")
inCombat = false
retail.fire("PLAYER_REGEN_ENABLED")
assertEqual(retailClickers[1].height, 16, "then catch up")
lineHeight = 12
retail.tick()
assertTrue(not touchedTracker(), "the tracker itself is never moved or changed")

-- Unchecked, no section, no buttons.
retail.FarmList.SetEnabled(false)
assertTrue(not section.shown, "the section goes when the list is unchecked")
assertEqual(#retail.shownClickers(), 0, "and its buttons")
retail.tick()
assertTrue(not section.shown, "and doesn't come back on its own")

-- =========================
-- Hidden page and strings
-- =========================
local config = read("Settings/Config.lua")
assertTrue(not config:find("FarmList.Macros", 1, true), "the hidden page makes no Farm macro")
assertContains(config, 'name = "CP_FarmListCheck"', "Farming section checkbox")
assertContains(config, "isChecked = function() return FarmList.IsEnabled() end", "the checkbox shows whether the list is on")
assertContains(config, "FarmList.SetEnabled(checked)", "the checkbox turns the list on and off")
-- The text box sits in the sidebar where an option's picture goes: a plain
-- box filled like the settings' search box, without a scroll bar, the
-- description below it.
assertContains(config, 'local box = CreateFrame("Frame", "CP_FarmListBox", sidebar)', "the text box lives in the sidebar")
assertContains(config, "ShowHiddenItemSidebar(FarmList, description, nil)", "the Farm List has no picture")
assertContains(config, "if farmListBox and ShowSidebarPanel then ShowSidebarPanel(farmListBox) end",
    "its text box takes the picture's place")
local editorSource = config:match("local function CreateFarmListEditor%(%)(.-)\nend\n")
assertTrue(editorSource ~= nil, "the text box has its own function")
assertTrue(not editorSource:find("ConfigScrollBar", 1, true), "the text box has no scroll bar")
assertContains(editorSource, "SetSearchBoxFill(background)", "it's filled like the search box")
assertContains(config, 'local SEARCH_BOX_ATLAS = "common-search-border-middle"', "with the search box's own art")
assertTrue(not config:find("TooltipBackdropTemplate", 1, true) and not config:find("Common-Input-Border", 1, true),
    "and none of the game's input box art")
assertContains(config, "if userInput then FarmList.SetText(self:GetText(), true) end", "typing changes the list")
assertContains(config, "FarmList.SetChangeCallback(", "the text box follows the +")
assertContains(config, 'box:SetScript("OnHide", function() edit:ClearFocus() end)', "a hidden text box stops taking keys")
assertContains(config, "ShowHiddenPageSidebar = ShowFarmListSidebar",
    "leaving the list keeps the Farm List up, so the mouse can reach its text box")
assertTrue(not config:find("GetBindingKey(FarmList.BindingName)", 1, true) and not config:find("GetBindingText", 1, true),
    "the sidebar never names the key someone bound")
assertContains(config, 'local bindingName = L.FARM_LIST_BINDING or "Target Farm Mob"', "it names the binding instead")
assertTrue(not config:find("farmlist.png", 1, true), "the Farm List has no preview image")
assertTrue(io.open(repo .. "/Art/Settings/Forever/farmlist.png", "rb") == nil, "nor its file")
local sidebarSource = read("Settings/ConfigSidebar.lua")
assertContains(sidebarSource, "ShowPanel = ShowSidePanel", "the sidebar takes a panel in the picture's place")
for _, reset in ipairs({ "local function SetSidebarDefault()\n        HideSidePanel()",
    "local function ToggleSideImage(path)\n        HideSidePanel()" }) do
    assertContains(sidebarSource, reset, "any other sidebar puts the panel away")
end
assertContains(read("Bindings.xml"), '<Binding name="' .. FarmList.BindingName .. '" category="BINDING_HEADER_CARPENTER"/>',
    "the binding is under Key Bindings, Carpenter")
assertContains(read("Core/Carpenter.lua"), '_G["BINDING_NAME_' .. FarmList.BindingName .. '"] = L.FARM_LIST_BINDING',
    "the binding has a name")
for _, code in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
    local strings = read("Localization/" .. code .. ".lua")
    for _, key in ipairs({ "SECTION_FARMING", "FARM_LIST_NAME", "FARM_LIST_DESCRIPTION", "FARM_LIST_TOOLTIP",
        "FARM_LIST_TOOLTIP_NO_TITLE", "FARM_LIST_BINDING", "FARM_LIST_ADD" }) do
        assertContains(strings, "L." .. key .. " = ", code .. " " .. key)
    end
    local description = strings:match('L%.FARM_LIST_DESCRIPTION = "(.-)"\n')
    for _, needle in ipairs({ "{key}", "{hl}#{/hl}", "{hl}+{/hl}" }) do
        assertContains(description, needle, code .. " FARM_LIST_DESCRIPTION " .. needle)
    end
    for _, gone in ipairs({ "{name}", "{body}", "/tar" }) do
        assertTrue(not description:find(gone, 1, true), code .. " FARM_LIST_DESCRIPTION no longer has " .. gone)
    end
    -- The sidebar has room for a short text under the preview.
    local characters = select(2, description:gsub("[^\128-\191]", ""))
    assertTrue(characters <= 450, code .. " FARM_LIST_DESCRIPTION fits the sidebar (" .. characters .. " characters)")
    for _, key in ipairs({ "FARM_LIST_TOOLTIP", "FARM_LIST_ADD" }) do
        local text = strings:match("L%." .. key .. ' = "(.-)"\n')
        local _, placeholders = text:gsub("%%s", "")
        assertEqual(placeholders, 1, code .. " " .. key .. " takes a name once")
    end
end

print("farm-list fixtures ok")
