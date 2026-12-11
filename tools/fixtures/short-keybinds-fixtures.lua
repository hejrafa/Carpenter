#!/usr/bin/env lua
-- Verifies Hide Keybind Text's short form: the binding rules, and that the
-- short text stays on action buttons through rebinding, combat and settings
-- changes on Classic Era/TBC and WoW Forever, without hooks or fields written
-- on the game's buttons.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then
    repo = repo:sub(1, -2)
end

local function readFile(path)
    local file = assert(io.open(repo .. "/" .. path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

local RANGE_INDICATOR_TEXT = "\226\151\143"
RANGE_INDICATOR = RANGE_INDICATOR_TEXT

-- The game's own names (GlobalStrings KEY_*, the same on every client) and its
-- abbreviated modifiers (SHIFT_KEY_TEXT_ABBR and friends).
local KEY_NAMES = {
    BUTTON3 = "Middle Mouse",
    BUTTON4 = "Mouse Button 4",
    BUTTON5 = "Mouse Button 5",
    MOUSEWHEELUP = "Mouse Wheel Up",
    NUMPAD1 = "Num Pad 1",
    NUMPAD2 = "Num Pad 2",
    SPACE = "Spacebar",
    PAGEDOWN = "Page Down",
    PADLSHOULDER = "Left Shoulder",
    PRINTSCREEN = "Print Screen",
    BROWSERBACK = "Browser Back",
    UNICODEKEY = "\195\150mega Taste 12",
}
local GAME_MODIFIERS = { ALT = "a", CTRL = "c", SHIFT = "s", META = "m" }

function GetBindingText(key, abbreviate)
    if not key or key == "" then return "" end
    local prefix = ""
    local rest = key
    while true do
        local modifier, remainder = rest:match("^(%u+)%-(.+)$")
        if not modifier or not GAME_MODIFIERS[modifier] then break end
        prefix = prefix .. (abbreviate and (GAME_MODIFIERS[modifier] .. "-") or (modifier .. "-"))
        rest = remainder
    end
    return prefix .. (KEY_NAMES[rest] or rest)
end

function IsBindingForGamePad(key)
    return key:find("PAD", 1, true) == 1 or key:find("-PAD", 1, true) ~= nil
end

local bindings = {}
function GetBindingKey(action)
    return bindings[action]
end

local inCombat = false
function InCombatLockdown()
    return inCombat
end

local hookCount = 0
function hooksecurefunc()
    hookCount = hookCount + 1
end

local secureCallCount = 0
function securecallfunction(method, object, ...)
    secureCallCount = secureCallCount + 1
    return method(object, ...)
end

local timers = {}
C_Timer = {
    After = function(_, callback)
        timers[#timers + 1] = callback
    end,
}

local function RunTimers()
    local pending = timers
    timers = {}
    for _, callback in ipairs(pending) do
        callback()
    end
end

-- Game regions keep their state out of reach of Lua fields, and refuse any
-- field Carpenter would write on them.
local regionState = setmetatable({}, { __mode = "k" })
local textWrites = 0

local function Seal(object)
    return setmetatable(object, {
        __newindex = function(_, key)
            error("Carpenter must not write field " .. tostring(key) .. " on a game object", 2)
        end,
    })
end

local function NewTextRegion()
    local region = {}
    regionState[region] = { alpha = 1, text = "" }
    region.SetAlpha = function(self, alpha) regionState[self].alpha = alpha end
    region.SetText = function(self, text)
        textWrites = textWrites + 1
        regionState[self].text = text
    end
    region.GetText = function(self) return regionState[self].text end
    region.Show = function(self) regionState[self].shown = true end
    region.Hide = function(self) regionState[self].shown = false end
    return Seal(region)
end

local function Text(region) return regionState[region].text end
local function Alpha(region) return regionState[region].alpha end

local buttons = {}

-- name, bindingAction, and whether the hotkey sits on button.HotKey (the
-- modern TextOverlayContainer template) or in a global.
local function NewButton(name, bindingAction, overlayHotkey)
    local hotkey = NewTextRegion()
    local button = {
        bindingAction = bindingAction,
        GetName = function() return name end,
    }
    if overlayHotkey then
        button.HotKey = hotkey
    else
        _G[name .. "HotKey"] = hotkey
    end
    _G[name] = Seal(button)
    buttons[#buttons + 1] = { button = _G[name], hotkey = hotkey }
    return _G[name], hotkey
end

-- ActionBarActionButtonMixin:UpdateHotkeys, as every client runs it on load
-- and on UPDATE_BINDINGS.
local function GameUpdateHotkeys()
    for _, entry in ipairs(buttons) do
        local button, hotkey = entry.button, entry.hotkey
        local key = GetBindingKey(button.bindingAction)
            or GetBindingKey("CLICK " .. button:GetName() .. ":LeftButton")
        local text = GetBindingText(key, 1)
        if text == "" then
            hotkey:SetText(RANGE_INDICATOR)
            hotkey:Hide()
        else
            hotkey:SetText(text)
            hotkey:Show()
        end
    end
end

local enabled = {}
local eventFrame

function CreateFrame()
    eventFrame = { events = {} }
    function eventFrame:RegisterEvent(event) self.events[event] = true end
    function eventFrame:SetScript(_, handler) self.OnEvent = handler end
    return eventFrame
end

local function Fire(event)
    eventFrame.OnEvent(eventFrame, event)
end

local function LoadModule(client, overlayHotkeys)
    for _, entry in ipairs(buttons) do
        _G[entry.button:GetName()] = nil
        _G[entry.button:GetName() .. "HotKey"] = nil
    end
    buttons = {}
    timers = {}
    secureCallCount = 0
    inCombat = false

    bindings = {
        ACTIONBUTTON1 = "SHIFT-E",
        ACTIONBUTTON2 = "BUTTON4",
        ACTIONBUTTON3 = "CTRL-NUMPAD1",
        ACTIONBUTTON4 = nil,
        ACTIONBUTTON5 = "PADLSHOULDER",
        ["CLICK MultiBarBottomLeftButton1:LeftButton"] = "ALT-MOUSEWHEELUP",
    }

    local function Button(name, action) return NewButton(name, action, overlayHotkeys) end
    local shiftE = select(2, Button("ActionButton1", "ACTIONBUTTON1"))
    local mouse4 = select(2, Button("ActionButton2", "ACTIONBUTTON2"))
    local numPad = select(2, Button("ActionButton3", "ACTIONBUTTON3"))
    local unbound = select(2, Button("ActionButton4", "ACTIONBUTTON4"))
    local gamePad = select(2, Button("ActionButton5", "ACTIONBUTTON5"))
    local clickBound = select(2, Button("MultiBarBottomLeftButton1", "MULTIACTIONBAR1BUTTON1"))
    GameUpdateHotkeys()

    CarpenterDB = { shortKeybindsEnabled = true }
    enabled = { hideKeybindsEnabled = true }
    Carpenter = {
        Client = client,
        IsEnabled = function(_, key) return enabled[key] == true end,
    }
    Carpenter = dofile(repo .. "/tools/fixtures/fixture-carpenter.lua")(Carpenter)

    local ns = {}
    local chunk = assert(loadfile(repo .. "/Modules/HideUIElements.lua"))
    chunk("Carpenter", ns)
    assert(eventFrame.events.UPDATE_BINDINGS, "short keybinds must listen for binding changes")
    assert(eventFrame.events.GAME_PAD_ACTIVE_CHANGED, "short keybinds must listen for the gamepad taking over")

    return ns.Private.HideUIElements, {
        shiftE = shiftE,
        mouse4 = mouse4,
        numPad = numPad,
        unbound = unbound,
        gamePad = gamePad,
        clickBound = clickBound,
    }
end

-- 1. The rules, on the binding itself.
local module = LoadModule({ isMainline = false, isClassic = true })
local Shorten = module.ShortenBindingKey
local expectations = {
    { "SHIFT-E", "SE" },
    { "BUTTON4", "MB4" },
    { "BUTTON3", "MB3" },
    { "CTRL-SHIFT-1", "CS1" },
    { "ALT-CTRL-SHIFT-META-K", "ACSMK" },
    { "LSHIFT-E", "SE" },
    { "META-Q", "MQ" },
    { "META-BUTTON4", "MMB4" },
    { "ALT-BUTTON5", "AMB5" },
    { "MOUSEWHEELUP", "WU" },
    { "SHIFT-MOUSEWHEELDOWN", "SWD" },
    { "NUMPAD5", "N5" },
    { "CTRL-NUMPADPLUS", "CN+" },
    { "NUMPADDECIMAL", "N." },
    { "NUMPADDIVIDE", "N/" },
    { "NUMPADMULTIPLY", "N*" },
    { "NUMPADMINUS", "N-" },
    { "SPACE", "Sp" },
    { "SHIFT-P", "SP" },
    { "SHIFT-SPACE", "SSp" },
    { "BACKSPACE", "BS" },
    { "DELETE", "Del" },
    { "INSERT", "Ins" },
    { "HOME", "Hm" },
    { "END", "End" },
    { "PAGEUP", "PU" },
    { "PAGEDOWN", "PD" },
    { "ESCAPE", "Esc" },
    { "TAB", "Tab" },
    { "ENTER", "Ent" },
    { "CAPSLOCK", "Cap" },
    { "SCROLLLOCK", "Scr" },
    { "PRINTSCREEN", "PS" },
    { "UP", "Up" },
    { "CTRL-DOWN", "CDn" },
    { "SHIFT-MINUS", "S-" },
    { "F12", "F12" },
    { "E", "E" },
    { "`", "`" },
    -- No rule of its own: the game's name, cut to its initials.
    { "BROWSERBACK", "BB" },
    { "UNICODEKEY", "\195\150T12" },
}
for _, case in ipairs(expectations) do
    local got = Shorten(case[1])
    assert(got == case[2], ("%s should shorten to %s, got %s"):format(case[1], case[2], tostring(got)))
end
assert(Shorten(nil) == nil and Shorten("") == nil, "a missing binding has no short form")

-- 2. Classic Era and TBC: short text on load, game text where it must stay.
local hotkeys
module, hotkeys = LoadModule({ isMainline = false, isClassic = true })
Fire("PLAYER_ENTERING_WORLD")
assert(Text(hotkeys.shiftE) == "SE", "Shift-E should read SE")
assert(Text(hotkeys.mouse4) == "MB4", "Mouse Button 4 should read MB4")
assert(Text(hotkeys.numPad) == "CN1", "Ctrl-Num Pad 1 should read CN1")
assert(Text(hotkeys.clickBound) == "AWU", "a button bound by its click binding should be shortened too")
assert(Text(hotkeys.unbound) == RANGE_INDICATOR_TEXT, "an unbound button keeps the game's range dot")
assert(Text(hotkeys.gamePad) == "Left Shoulder", "a gamepad binding keeps the game's text")
assert(Alpha(hotkeys.shiftE) == 1, "short keybinds stay visible")
assert(secureCallCount == 0, "Classic writes the text directly")
assert(hookCount == 0, "short keybinds must not hook the game's buttons")

-- Rebinding: the game writes its full text first, then Carpenter shortens it
-- again a frame later.
bindings.ACTIONBUTTON1 = "CTRL-SHIFT-BUTTON5"
bindings.ACTIONBUTTON4 = "PAGEDOWN"
bindings.ACTIONBUTTON2 = nil
GameUpdateHotkeys()
Fire("UPDATE_BINDINGS")
assert(Text(hotkeys.shiftE) == "c-s-Mouse Button 5", "the game's handler runs first on UPDATE_BINDINGS")
assert(#timers == 1, "the binding event should wait a frame for the game's handler")
RunTimers()
assert(Text(hotkeys.shiftE) == "CSMB5", "a rebound button should be shortened again")
assert(Text(hotkeys.unbound) == "PD", "a newly bound button should be shortened")
assert(Text(hotkeys.mouse4) == RANGE_INDICATOR_TEXT, "an unbound button keeps the game's range dot")

-- The gamepad taking over rewrites the text the same way.
GameUpdateHotkeys()
Fire("GAME_PAD_ACTIVE_CHANGED")
RunTimers()
assert(Text(hotkeys.shiftE) == "CSMB5", "the gamepad event should not bring the game's text back")

-- Combat: nothing on the buttons changes until the fight ends.
inCombat = true
bindings.ACTIONBUTTON3 = "SHIFT-NUMPAD2"
GameUpdateHotkeys()
local writesBeforeCombat = textWrites
Fire("UPDATE_BINDINGS")
RunTimers()
assert(textWrites == writesBeforeCombat, "action-button text must not change in combat")
inCombat = false
Fire("PLAYER_REGEN_ENABLED")
assert(Text(hotkeys.numPad) == "SN2", "short keybinds should return when combat ends")
assert(Text(hotkeys.shiftE) == "CSMB5", "every button should be shortened again after combat")

-- Turning the short form off hides the game's own text again.
CarpenterDB.shortKeybindsEnabled = false
module.Refresh()
assert(Alpha(hotkeys.shiftE) == 0, "without the short form the keybind is hidden")
assert(Text(hotkeys.shiftE) == "c-s-Mouse Button 5", "hiding should put the game's text back underneath")

-- And back on: visible and short.
CarpenterDB.shortKeybindsEnabled = true
module.Refresh()
assert(Alpha(hotkeys.shiftE) == 1, "the short form should show the keybind again")
assert(Text(hotkeys.shiftE) == "CSMB5", "the short form should come back")

-- Hide Keybind Text off: the game's own text, and no more binding passes.
enabled.hideKeybindsEnabled = false
module.Refresh()
assert(Alpha(hotkeys.shiftE) == 1, "turning the option off should leave the keybind visible")
assert(Text(hotkeys.shiftE) == "c-s-Mouse Button 5", "turning the option off should restore the game's text")
assert(Text(hotkeys.unbound) == "Page Down", "turning the option off should restore every shortened button")
assert(Text(hotkeys.numPad) == "s-Num Pad 2", "turning the option off should restore the game's text")
GameUpdateHotkeys()
Fire("UPDATE_BINDINGS")
assert(#timers == 0, "with the option off, binding changes are left to the game")

-- 3. WoW Forever: the same through securecallfunction, on button.HotKey.
module, hotkeys = LoadModule({ isMainline = true, isForever = true }, true)
Fire("PLAYER_ENTERING_WORLD")
assert(Text(hotkeys.shiftE) == "SE", "Forever should shorten Shift-E to SE")
assert(Text(hotkeys.mouse4) == "MB4", "Forever should shorten Mouse Button 4 to MB4")
assert(Text(hotkeys.gamePad) == "Left Shoulder", "Forever keeps gamepad bindings as the game draws them")
assert(secureCallCount > 0, "Forever action-button text writes must use securecallfunction")
local secureCallsBefore = secureCallCount
bindings.ACTIONBUTTON2 = "SHIFT-BUTTON4"
GameUpdateHotkeys()
Fire("UPDATE_BINDINGS")
RunTimers()
assert(Text(hotkeys.mouse4) == "SMB4", "Forever should shorten a rebound button again")
assert(secureCallCount > secureCallsBefore, "Forever rebinding writes must use securecallfunction")
enabled.hideKeybindsEnabled = false
module.Refresh()
assert(Text(hotkeys.mouse4) == "s-Mouse Button 4", "Forever should restore the game's text")
assert(hookCount == 0, "short keybinds must not hook the game's buttons")

-- 4. Settings: off by default, a side-panel checkbox under Hide Keybind Text
-- that applies at once, and text that names no key.
assert(readFile("Core/Carpenter.lua"):find("shortKeybindsEnabled = false", 1, true), "the short form should default to off")
local sidebar = readFile("Settings/ConfigSidebar.lua")
assert(sidebar:find("CarpenterDB.shortKeybindsEnabled = self:GetChecked()", 1, true), "the checkbox should save the option")
assert(sidebar:find("hideUIElements.Refresh()", 1, true), "the checkbox should apply at once")
assert(sidebar:find('_G["CP_HideKeybinds_Short"]:Hide()', 1, true), "other options' side panels should put the checkbox away")
assert(readFile("Settings/ConfigOptions.lua"):find("sideLogic = ShowHideKeybindsOptions", 1, true), "Hide Keybind Text should show the checkbox")

local locales = { "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
for _, locale in ipairs(locales) do
    local source = readFile("Localization/" .. locale .. ".lua")
    for _, key in ipairs({ "OPTION_HIDE_KEYBINDS_SHORT", "DESC_HIDE_KEYBINDS" }) do
        local value = source:match("\nL%." .. key .. '%s*=%s*"(.-)"\n')
        assert(value, locale .. " should define " .. key)
        local lower = value:lower()
        for _, modifier in ipairs({ "shift", "ctrl", "alt", "cmd", "meta", "strg", "maj" }) do
            assert(not lower:find("%f[%a]" .. modifier .. "%s*[%-%+]"), locale .. " " .. key .. " must not name a key chord")
        end
        assert(not value:find("MB%d"), locale .. " " .. key .. " must not name a mouse button")
    end
end

print("short-keybinds fixtures: passed")
