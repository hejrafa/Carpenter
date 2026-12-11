--[[ Carpenter - HideUIElements ]]
local _, ns = ...
ns = ns or {}
ns.Private = ns.Private or {}

local f = CreateFrame("Frame")

-- Register events to catch the bars during login, spec changes, or stance swaps
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
f:RegisterEvent("PLAYER_TALENT_UPDATE")
f:RegisterEvent("PLAYER_REGEN_ENABLED")

-- The game writes an action button's keybind text only when the button loads
-- and on these events (ActionBarActionButtonMixin:UpdateHotkeys on Classic Era,
-- TBC and Forever). Short keybinds are written back after them.
local BINDING_EVENTS = { UPDATE_BINDINGS = true, GAME_PAD_ACTIVE_CHANGED = true }
for event in pairs(BINDING_EVENTS) do
    pcall(f.RegisterEvent, f, event)
end

local STANCE_BAR_FRAMES = { "StanceBar", "StanceBarFrame", "ShapeshiftBarFrame" }
local hiddenStanceFrames = setmetatable({}, { __mode = "k" })
local hiddenHotkeys = setmetatable({}, { __mode = "k" })
local shortenedHotkeys = setmetatable({}, { __mode = "k" })
local hiddenMacroNames = setmetatable({}, { __mode = "k" })
local secureCallFunction = securecallfunction

local function IsStanceBarEnabled()
    return Carpenter and Carpenter:IsEnabled("hideStanceBarEnabled")
end

local function IsKeybindsEnabled()
    return Carpenter and Carpenter:IsEnabled("hideKeybindsEnabled")
end

-- Hide Keybind Text's side-panel choice: shorten the text instead of hiding it.
local function IsShortKeybindsEnabled()
    return IsKeybindsEnabled() and CarpenterDB and CarpenterDB.shortKeybindsEnabled == true
end

local function IsMacroNamesEnabled()
    return Carpenter and Carpenter:IsEnabled("hideMacroNamesEnabled")
end

local function CanSecurelyStyleActionButtonText()
    local client = Carpenter and Carpenter.Client
    return client and client.isMainline and type(secureCallFunction) == "function"
end

local function CallActionButtonTextMethod(region, methodName, value)
    local method = region and region[methodName]
    if type(method) ~= "function" then return false end

    if CanSecurelyStyleActionButtonText() then
        -- FontString widget methods are provided through the UI object's
        -- metatable. securecallmethod uses raw lookup and therefore cannot find
        -- them here; pass the resolved native method to the secure barrier.
        secureCallFunction(method, region, value)
    else
        method(region, value)
    end
    return true
end

local function SetActionButtonTextAlpha(region, alpha)
    return CallActionButtonTextMethod(region, "SetAlpha", alpha)
end

-- Short keybinds. The game's own text, GetBindingText(key, 1) on every client,
-- only cuts the modifiers down to "s-", "c-", "a-" and "m-" and spells out keys
-- like "Mouse Button 4" or "Num Pad 1", which the button then truncates. These
-- rules read the binding itself, so the short form is the same in every
-- language: modifiers become one capital letter each, in the binding's order.
local SHORT_MODIFIERS = {
    ALT = "A", LALT = "A", RALT = "A",
    CTRL = "C", LCTRL = "C", RCTRL = "C",
    SHIFT = "S", LSHIFT = "S", RSHIFT = "S",
    -- Meta is the Mac's Command key.
    META = "M", LMETA = "M", RMETA = "M",
}

-- Named keys keep a lowercase letter, so they never read as a modifier plus a
-- letter key: the spacebar is "Sp", Shift-P is "SP".
local SHORT_KEYS = {
    MOUSEWHEELUP = "WU",
    MOUSEWHEELDOWN = "WD",
    SPACE = "Sp",
    BACKSPACE = "BS",
    DELETE = "Del",
    INSERT = "Ins",
    HOME = "Hm",
    END = "End",
    PAGEUP = "PU",
    PAGEDOWN = "PD",
    ESCAPE = "Esc",
    TAB = "Tab",
    ENTER = "Ent",
    CAPSLOCK = "Cap",
    NUMLOCK = "NL",
    SCROLLLOCK = "Scr",
    PRINTSCREEN = "PS",
    PAUSE = "Pau",
    UP = "Up",
    DOWN = "Dn",
    LEFT = "Lt",
    RIGHT = "Rt",
    MINUS = "-",
    PLUS = "+",
}

local SHORT_NUMPAD_KEYS = {
    DECIMAL = ".",
    DIVIDE = "/",
    MINUS = "-",
    MULTIPLY = "*",
    PLUS = "+",
    EQUALS = "=",
    ENTER = "Ent",
}

-- A word's first character, whole when it takes more than one byte.
local function FirstCharacter(word)
    return word:match("^[\1-\127\194-\244][\128-\191]*") or ""
end

-- A key with no short form above: the game's name for it, cut to the initials
-- of its words when it has several, with a number kept whole.
local function ShortKeyName(key)
    local name = type(GetBindingText) == "function" and GetBindingText(key) or nil
    if type(name) ~= "string" or name == "" then
        return key
    end
    if not name:find("%s") then
        return name
    end

    local short = ""
    for word in name:gmatch("%S+") do
        short = short .. (word:match("^%d+$") or FirstCharacter(word))
    end
    return short ~= "" and short or key
end

local function ShortenBindingKey(key)
    if type(key) ~= "string" or key == "" then return nil end

    local modifiers = ""
    local rest = key
    while true do
        local modifier, remainder = rest:match("^(%u+)%-(.+)$")
        local short = modifier and SHORT_MODIFIERS[modifier]
        if not short then break end
        modifiers = modifiers .. short
        rest = remainder
    end

    local mouseButton = rest:match("^BUTTON(%d+)$")
    local numPadKey = rest:match("^NUMPAD(.+)$")
    local shortKey
    if mouseButton then
        shortKey = "MB" .. mouseButton
    elseif numPadKey then
        shortKey = "N" .. (SHORT_NUMPAD_KEYS[numPadKey] or numPadKey)
    elseif SHORT_KEYS[rest] then
        shortKey = SHORT_KEYS[rest]
    elseif #rest > 1 then
        shortKey = ShortKeyName(rest)
    else
        shortKey = rest
    end
    return modifiers .. shortKey
end

-- The key a button shows, found the way UpdateHotkeys finds it.
local function GetButtonBindingKey(btn)
    local key = btn.bindingAction and GetBindingKey(btn.bindingAction)
    if not key and btn.GetName then
        local name = btn:GetName()
        key = name and GetBindingKey("CLICK " .. name .. ":LeftButton")
    end
    return key
end

-- Short text for a button, or nil to keep the game's: an unbound button holds
-- the range dot there, and a gamepad binding is drawn as the pad's buttons.
local function GetShortHotkeyText(btn)
    local key = GetButtonBindingKey(btn)
    if not key then return nil end
    if type(IsBindingForGamePad) == "function" and IsBindingForGamePad(key) then
        return nil
    end
    return ShortenBindingKey(key)
end

-- Puts back the text UpdateHotkeys writes, without calling it: it stores the
-- binding on the protected button, which Carpenter must not do.
local function RestoreHotkeyText(btn, hotkey)
    shortenedHotkeys[hotkey] = nil
    local key = GetButtonBindingKey(btn)
    local text = key and type(GetBindingText) == "function" and GetBindingText(key, 1)
    if type(text) == "string" and text ~= "" then
        CallActionButtonTextMethod(hotkey, "SetText", text)
    end
end

local function ApplyStanceBarHide()
    if not IsStanceBarEnabled() then return end
    if InCombatLockdown() then return end

    for _, name in ipairs(STANCE_BAR_FRAMES) do
        local frame = _G[name]
        if frame and frame.SetAlpha then
            if hiddenStanceFrames[frame] == nil then
                hiddenStanceFrames[frame] = frame.GetAlpha and frame:GetAlpha() or 1
            end
            -- Stance bars are protected and share Blizzard's combat visibility
            -- controller with the other action bars. Parenting or hiding one of
            -- them taints that controller; alpha is visual-only and leaves its
            -- secure ownership and visibility state intact.
            frame:SetAlpha(0)
        end
    end
end

local function RestoreStanceBar()
    if IsStanceBarEnabled() then return end
    if InCombatLockdown() then return end

    for frame, originalAlpha in pairs(hiddenStanceFrames) do
        if frame and frame.SetAlpha then
            frame:SetAlpha(originalAlpha or 1)
        end
        hiddenStanceFrames[frame] = nil
    end
end

local function UpdateActionBars()
    -- Ensure database is initialized
    if not CarpenterDB then return end

    -- Blizzard updates protected action buttons while combat state changes. Even
    -- visual writes to their child regions from that call path can taint the
    -- remaining secure update and make entire bars fail to show. The regen event
    -- below reapplies pending visual changes once combat ends.
    if InCombatLockdown and InCombatLockdown() then return end

    local hideStanceBar = IsStanceBarEnabled()
    local hideKeybinds = IsKeybindsEnabled()
    local shortKeybinds = IsShortKeybindsEnabled()
    local hideMacroNames = IsMacroNamesEnabled()
    local hasModifiedFrames = next(hiddenStanceFrames) ~= nil or next(hiddenHotkeys) ~= nil
        or next(shortenedHotkeys) ~= nil or next(hiddenMacroNames) ~= nil

    -- Do not touch protected action-button descendants when every related
    -- setting is off. Forever can otherwise mark Blizzard's cooldown path as
    -- tainted even though Carpenter has no active action-bar feature.
    if not hideStanceBar and not hideKeybinds and not hideMacroNames and not hasModifiedFrames then
        return
    end

    -- 1. STANCE BAR LOGIC (combat-safe: no protected frame changes during combat)
    if hideStanceBar then
        ApplyStanceBarHide()
    else
        RestoreStanceBar()
    end

    -- Retail-style restricted clients associate action-button child regions with
    -- the protected button's execution context. Use securecallfunction as a secure
    -- barrier for the visual write; never fall back to a normal SetAlpha call on
    -- those clients because it can taint secret cooldown updates.
    if Carpenter and Carpenter.Client and Carpenter.Client.isMainline
        and not CanSecurelyStyleActionButtonText()
    then
        return
    end

    -- 2. MACRO NAMES & KEYBIND TEXT LOGIC
    for i = 1, 12 do
        local buttons = {
            _G["ActionButton" .. i],
            _G["MultiBarBottomLeftButton" .. i],
            _G["MultiBarBottomRightButton" .. i],
            _G["MultiBarLeftButton" .. i],
            _G["MultiBarRightButton" .. i],
            _G["MultiBar5Button" .. i],
            _G["MultiBar6Button" .. i],
            _G["MultiBar7Button" .. i],
        }

        for _, btn in ipairs(buttons) do
            if btn then
                -- Modern templates keep the hotkey in a TextOverlayContainer
                -- child and expose it as button.HotKey.
                local hotkey = btn.HotKey or _G[btn:GetName() .. "HotKey"]
                local name = btn.Name or _G[btn:GetName() .. "Name"]

                -- Handle Keybinds (HotKey)
                if hotkey then
                    if hideKeybinds and not shortKeybinds then
                        if shortenedHotkeys[hotkey] then
                            RestoreHotkeyText(btn, hotkey)
                        end
                        SetActionButtonTextAlpha(hotkey, 0)
                        hiddenHotkeys[hotkey] = true
                    else
                        if hiddenHotkeys[hotkey] then
                            SetActionButtonTextAlpha(hotkey, 1)
                            hiddenHotkeys[hotkey] = nil
                        end

                        local shortText = shortKeybinds and GetShortHotkeyText(btn)
                        if shortText then
                            CallActionButtonTextMethod(hotkey, "SetText", shortText)
                            shortenedHotkeys[hotkey] = true
                        elseif shortenedHotkeys[hotkey] then
                            RestoreHotkeyText(btn, hotkey)
                        end
                    end
                end

                -- Handle Macro Names (Name)
                if name then
                    if hideMacroNames then
                        SetActionButtonTextAlpha(name, 0)
                        hiddenMacroNames[name] = true
                    elseif hiddenMacroNames[name] then
                        SetActionButtonTextAlpha(name, 1)
                        hiddenMacroNames[name] = nil
                    end
                end
            end
        end
    end
end

f:SetScript("OnEvent", function(_, event)
    if BINDING_EVENTS[event] then
        -- The game's own handler writes the full text on this event. Shorten it
        -- again a frame later, once that handler has run; in combat the regen
        -- event does it when the fight ends.
        if (IsShortKeybindsEnabled() or next(shortenedHotkeys) ~= nil)
            and Carpenter and Carpenter.Defer
        then
            Carpenter:Defer("shortKeybinds", 0, UpdateActionBars)
        end
        return
    end
    UpdateActionBars()
end)

ns.Private.HideUIElements = {
    Refresh = UpdateActionBars,
    ShortenBindingKey = ShortenBindingKey,
}

-- Apply settings changes right away; combat changes wait for PLAYER_REGEN_ENABLED.
if Carpenter and Carpenter.RegisterFeature then
    Carpenter:RegisterFeature("hideStanceBarEnabled", { Enable = UpdateActionBars, Disable = UpdateActionBars })
    Carpenter:RegisterFeature("hideKeybindsEnabled", { Enable = UpdateActionBars, Disable = UpdateActionBars })
    Carpenter:RegisterFeature("hideMacroNamesEnabled", { Enable = UpdateActionBars, Disable = UpdateActionBars })
end
