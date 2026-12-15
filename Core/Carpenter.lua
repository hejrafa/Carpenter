local addonName, ns = ...
ns = ns or {}

Carpenter = Carpenter or {}
ns.Private = ns.Private or {}

CarpenterDB = CarpenterDB or {}

local L = ns.L or Carpenter.L or {}

local defaults = {
    -- Action Bars
    hideMacroNamesEnabled = false,
    hideKeybindsEnabled = false,
    shortKeybindsEnabled = false,
    actionBarFaderEnabled = false,
    actionBarRangeEnabled = false,
    procGlowEnabled = false,
    trinketDrawerEnabled = false,
    hideStanceBarEnabled = false,
    -- Interface
    smallerExpBarEnabled = false,
    minimapClutterEnabled = false,
    worldMapCleanupEnabled = false,
    worldMapPOIIconsEnabled = false,
    professionIconPortraitEnabled = false,
    talentIconPortraitEnabled = false,
    enhanceTooltipEnabled = false,
    auctionPriceEnabled = false,
    scaleExtraAbilityEnabled = false,
    hideQuestTrackerTitlesEnabled = false,
    hideBuffCollapseArrowEnabled = false,
    sortQuestsByLevelEnabled = false,
    -- Unit Frames
    classHealthColorsEnabled = false,
    threatIndicatorEnabled = false,
    unitFrameDebuffsEnabled = false,
    unitFrameBuffsEnabled = false,
    unitFrameClassIconEnabled = false,
    hideUnitFrameCombatTextEnabled = false,
    cleanUpUnitFramesEnabled = false,
    hideUnitFramePvPIconEnabled = false,
    hideUnitFramePowerBarEnabled = false,
    hideBossFramesEnabled = false,
    hideSurnamesEnabled = false,
    hideRestAnimationEnabled = false,
    hideHealthLossFxEnabled = false,
    hideRealmIndicatorEnabled = false,
    hidePlayerCornerIconEnabled = false,
    hidePartyFrameTitleEnabled = false,
    hideTargetReputationColorEnabled = false,
    -- Nameplates
    debuffTrackerEnabled = false,
    nameplateComboEnabled = false,
    -- Chat
    chatFilterEnabled = false,
    filterTradeBotsEnabled = false,
    filterGamblingEnabled = false,
    filterDuplicatesEnabled = false,
    chatCleanerEnabled = false,
    chatEditBoxTextureEnabled = false,
    hideChatButtonsEnabled = false,
    damageMeterTabEnabled = false,
    -- Automations
    autoCarrotEnabled = false,
    autoCarrotSlot = 14,
    smartMacrosEnabled = false,
    poisonMacrosEnabled = false,
    quickLockpickEnabled = false,
    autoTrackQuestsEnabled = false,
    autoSellGreys = false,
    autoRepair = false,
    autoRepairGuildFundsEnabled = false,
    -- Text
    enchantWarningEnabled = false,
    enchantWarningScrollingTextEnabled = false,
    hideErrorMessagesEnabled = false,
    -- Immersion
    actionCamEnabled = false,
    explorerModeEnabled = false,
    explorerModeCombatFadeEnabled = false,
    menuTransparencyEnabled = false,
    minimapFadeEnabled = false,
    chatFadeEnabled = false,
    -- Settings
    blankLuaErrorTraceEnabled = false,
}

local FOREVER_DEFAULTS_RESET_VERSION = 1

Carpenter.Defaults = defaults
Carpenter.MerchantState = _G["Carpenter_MerchantState"] or {}
_G["Carpenter_MerchantState"] = Carpenter.MerchantState
Carpenter.AddonName = addonName or "Carpenter"

local function GetMetadata(field)
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        return C_AddOns.GetAddOnMetadata(Carpenter.AddonName, field)
    end
    if GetAddOnMetadata then
        return GetAddOnMetadata(Carpenter.AddonName, field)
    end
    return nil
end

function Carpenter:GetVersion()
    return GetMetadata("Version")
end

-- Release builds carry the git commit count, which the packager fills in for
-- @project-revision@. A checkout straight from git has no build number.
function Carpenter:GetBuild()
    local build = GetMetadata("X-Build")
    return type(build) == "string" and build:match("^%d+$") or nil
end

ns.Private.Colors = ns.Private.Colors or {
    gray = { colorCode = "|cffc8c8c8" },
    white = { colorCode = "|cffffffff" },
    palered = { colorCode = "|cffd97a5c" },
    quality = {
        [0] = { colorCode = "|cff9d9d9d" },
    },
}

function Carpenter:IsEnabled(key, defaultWhenUnset)
    if Carpenter.IsFeatureAvailable and not Carpenter:IsFeatureAvailable(key) then
        return false
    end
    if not CarpenterDB then
        return defaultWhenUnset == true
    end
    if CarpenterDB[key] == nil then
        return defaultWhenUnset == true
    end
    return CarpenterDB[key] == true
end

function Carpenter:After(delay, callback)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, callback)
    elseif delay == 0 then
        callback()
    end
end

function Carpenter:SafeHook(target, method, handler)
    if type(target) == "string" and type(method) == "function" then
        if not hooksecurefunc then return false end
        if type(_G[target]) ~= "function" then return false end
        return pcall(hooksecurefunc, target, method) == true
    end

    if not hooksecurefunc or type(handler) ~= "function" then return false end
    if type(target) ~= "table" or type(method) ~= "string" then return false end
    if type(target[method]) ~= "function" then return false end
    return pcall(hooksecurefunc, target, method, handler) == true
end

function Carpenter:SafeRegisterEvent(frame, event)
    if not frame or not event or not frame.RegisterEvent then return false end
    return pcall(frame.RegisterEvent, frame, event) == true
end

function Carpenter:SafeRegisterUnitEvent(frame, event, ...)
    if not frame or not event or not frame.RegisterUnitEvent then return false end
    return pcall(frame.RegisterUnitEvent, frame, event, ...) == true
end

Carpenter.Features = Carpenter.Features or {}
Carpenter.Deferred = Carpenter.Deferred or {}
Carpenter.Tickers = Carpenter.Tickers or {}

-- Every settings option registers at least one module here; toggling the
-- option in the settings panel calls each module's Enable or Disable. Several
-- modules may share a key when one option drives more than one module.
function Carpenter:RegisterFeature(key, module)
    if not key or type(module) ~= "table" then return end
    module.key = key
    module.enabled = false
    local modules = self.Features[key]
    if not modules then
        modules = {}
        self.Features[key] = modules
    end
    modules[#modules + 1] = module
end

function Carpenter:SetFeatureEnabled(key, enabled)
    local modules = self.Features and self.Features[key]
    if not modules then return end
    enabled = enabled == true

    for _, module in ipairs(modules) do
        if module.enabled ~= enabled then
            module.enabled = enabled
            local callback = enabled and module.Enable or module.Disable
            if type(callback) == "function" then
                callback(module)
            end
        end
    end
end

function Carpenter:RefreshFeature(key)
    self:SetFeatureEnabled(key, self:IsEnabled(key))
end

function Carpenter:RefreshFeatures()
    if not self.Features then return end
    for key in pairs(self.Features) do
        self:RefreshFeature(key)
    end
end

-- Flips an option from outside the settings panel, as a keybinding does. An
-- open panel's checkbox follows along.
function Carpenter:ToggleOption(key)
    if not CarpenterDB or not self:IsFeatureAvailable(key) then return end
    CarpenterDB[key] = CarpenterDB[key] ~= true
    self:RefreshFeature(key)

    local checkbox = _G["CP_Check_" .. key]
    if checkbox then
        checkbox:SetChecked(CarpenterDB[key])
    end
end

function Carpenter:Defer(key, delay, callback)
    if not key or type(callback) ~= "function" then return end
    delay = delay or 0
    local token = {}
    self.Deferred[key] = token

    self:After(delay, function()
        if Carpenter.Deferred[key] ~= token then return end
        Carpenter.Deferred[key] = nil
        callback()
    end)
end

function Carpenter:DeferMany(key, delays, callback)
    if not key or type(delays) ~= "table" or type(callback) ~= "function" then return end
    local token = {}
    local remaining = #delays
    self.Deferred[key] = token

    for _, delay in ipairs(delays) do
        self:After(delay or 0, function()
            if Carpenter.Deferred[key] ~= token then return end
            remaining = remaining - 1
            if remaining <= 0 then
                Carpenter.Deferred[key] = nil
            end
            callback()
        end)
    end
end

-- Combat lockdown blocks some changes until combat ends. A module that hits
-- it queues the change here under its own key, and it runs once combat ends.
-- Queuing a key that is already waiting replaces its callback, so a burst of
-- updates during a fight runs once.
Carpenter.AfterCombatQueue = Carpenter.AfterCombatQueue or {}
local afterCombatFrame

function Carpenter:RunAfterCombatQueue()
    if afterCombatFrame then
        afterCombatFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
    local queue = self.AfterCombatQueue
    self.AfterCombatQueue = {}

    -- Each callback runs on its own, so one error doesn't stop the rest.
    local onError = geterrorhandler and geterrorhandler() or print
    for _, callback in pairs(queue) do
        xpcall(callback, onError)
    end
end

function Carpenter:AfterCombat(key, callback)
    if not key or type(callback) ~= "function" then return end
    self.AfterCombatQueue[key] = callback

    if not afterCombatFrame then
        afterCombatFrame = CreateFrame("Frame")
        afterCombatFrame:SetScript("OnEvent", function()
            Carpenter:RunAfterCombatQueue()
        end)
    end
    afterCombatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

function Carpenter:CancelAfterCombat(key)
    if key then self.AfterCombatQueue[key] = nil end
end

function Carpenter:RunStartupPasses(key, delays, callback)
    if type(callback) ~= "function" then return end
    if key and type(delays) == "table" and self.DeferMany then
        self:DeferMany(key, delays, callback)
        return
    end

    if type(delays) ~= "table" then
        callback()
        return
    end

    for _, delay in ipairs(delays) do
        self:After(delay or 0, callback)
    end
end

function Carpenter:StartTicker(key, interval, callback)
    if not key or type(callback) ~= "function" then return nil end
    interval = interval or 1

    self:StopTicker(key)

    if C_Timer and C_Timer.NewTicker then
        local ticker = C_Timer.NewTicker(interval, callback)
        self.Tickers[key] = ticker
        return ticker
    end

    local frame = CreateFrame("Frame")
    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= interval then
            elapsed = 0
            callback()
        end
    end)
    self.Tickers[key] = frame
    return frame
end

function Carpenter:StopTicker(key)
    if not key or not self.Tickers then return end
    local ticker = self.Tickers[key]
    if not ticker then return end

    if ticker.Cancel then
        ticker:Cancel()
    elseif ticker.SetScript then
        ticker:SetScript("OnUpdate", nil)
        if ticker.Hide then ticker:Hide() end
    end
    self.Tickers[key] = nil
end

-- A true minus sign is exactly as wide as "+" in the chat font, so text after the
-- two prefixes lines up; a hyphen is much narrower. The Korean and Chinese chat
-- fonts couldn't be checked for it, and a missing character would be worse than a
-- small misalignment, so those keep the hyphen.
local clientLocale = GetLocale and GetLocale()
if clientLocale == "koKR" or clientLocale == "zhCN" or clientLocale == "zhTW" then
    Carpenter.MinusSign = "-"
else
    Carpenter.MinusSign = "\226\136\146"
end

-- Retail's and Forever's money frames moved to newer coin art, so their money
-- lines match them. That art fills its whole box, so it's drawn smaller than the
-- older coins to sit at about the height of the digits, as it does in those frames.
if Carpenter.Client and Carpenter.Client.isMainline then
    Carpenter.MoneyIcons = {
        Gold = "|A:coin-gold:10:10:2:0|a",
        Silver = "|A:coin-silver:10:10:2:0|a",
        Copper = "|A:coin-copper:10:10:2:0|a",
    }
else
    Carpenter.MoneyIcons = {
        Gold = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t",
        Silver = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:2:0|t",
        Copper = "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:2:0|t",
    }
end

function Carpenter:FormatMoney(amount, amountColor)
    amountColor = amountColor or ns.Private.Colors.white.colorCode
    amount = amount or 0

    local gold = floor(amount / 10000)
    local silver = floor((amount % 10000) / 100)
    local copper = amount % 100
    local str = ""

    if gold > 0 then
        str = str .. amountColor .. gold .. "|r" .. self.MoneyIcons.Gold .. " "
    end
    if silver > 0 or gold > 0 then
        str = str .. amountColor .. silver .. "|r" .. self.MoneyIcons.Silver .. " "
    end

    return str .. amountColor .. copper .. "|r" .. self.MoneyIcons.Copper
end

function Carpenter:AddChatMessage(msg)
    local frame = DEFAULT_CHAT_FRAME
    if frame and frame.AddMessage then
        frame:AddMessage(msg, 1, 1, 1)
    else
        print(msg)
    end
end

function Carpenter_InitializeSettings()
    if type(CarpenterDB) ~= "table" then
        CarpenterDB = {}
    end

    CarpenterDB.hideShouldersEnabled = nil
    CarpenterDB.backSheathOneHandWeaponsEnabled = nil
    -- A weapon buff timer log from testing a fix, never released.
    CarpenterDB.buffTimerProbeLog = nil
    -- A Damage Meter Tab log from testing a fix, never released.
    CarpenterDB.damageMeterTabProbe = nil
    -- An Enhanced Tooltip log from testing a fix, never released.
    CarpenterDB.enhanceTooltipProbeLog = nil
    -- A Hide Error Messages log from testing a fix, never released.
    CarpenterDB.hideErrorProbeLog = nil
    -- A Chat Cleaner queue line log from testing a fix, never released.
    CarpenterDB.chatQueueProbeLog = nil
    -- Chat Cleaner logs from testing fixes, never released.
    CarpenterDB.chatHiddenChatProbe = nil
    CarpenterDB.chatGroupProbeLog = nil
    -- Writ map markers became an always-on Forever fix before release, so
    -- its setting and its test log are gone.
    CarpenterDB.writMapMarkersEnabled = nil
    CarpenterDB.writMapMarkersProbeLog = nil
    -- Before release, the Trinket Drawer kept one order and one hidden list
    -- for both trinket slots. Each slot starts from that shared list.
    local oldOrder, oldHidden = CarpenterDB.trinketDrawerOrder, CarpenterDB.trinketDrawerHidden
    if type(oldOrder) == "table" or type(oldHidden) == "table" then
        local slots = type(CarpenterDB.trinketDrawerSlots) == "table" and CarpenterDB.trinketDrawerSlots or {}
        for _, slot in ipairs({ 13, 14 }) do
            if type(slots[slot]) ~= "table" then
                local order, hidden = {}, {}
                if type(oldOrder) == "table" then
                    for index, itemID in ipairs(oldOrder) do order[index] = itemID end
                end
                if type(oldHidden) == "table" then
                    for itemID, value in pairs(oldHidden) do hidden[itemID] = value end
                end
                slots[slot] = { order = order, hidden = hidden }
            end
        end
        CarpenterDB.trinketDrawerSlots = slots
    end
    CarpenterDB.trinketDrawerOrder = nil
    CarpenterDB.trinketDrawerHidden = nil

    if CarpenterDB and Carpenter.Client and Carpenter.Client.isMainline and
        CarpenterDB.hideUnitFrameCombatTextEnabled == true and
        CarpenterDB.cleanUpUnitFramesEnabled ~= true then
        CarpenterDB.cleanUpUnitFramesEnabled = true
    end

    if CarpenterDB and CarpenterDB.cleanUpUnitFramesEnabled == nil then
        local legacyCleanUpKeys = {
            "hideUnitFramePvPIconEnabled",
            "hideRestAnimationEnabled",
            "hideHealthLossFxEnabled",
            "hideRealmIndicatorEnabled",
            "hidePlayerCornerIconEnabled",
            "hidePartyFrameTitleEnabled",
            "hideTargetReputationColorEnabled",
        }
        for _, key in ipairs(legacyCleanUpKeys) do
            if CarpenterDB[key] == true then
                CarpenterDB.cleanUpUnitFramesEnabled = true
                break
            end
        end
    end

    -- The removed nameplate cast bar suppressed Blizzard's enemy cast bars via
    -- CVar and never restored them, so hand them back to anyone who had it on.
    if CarpenterDB.nameplateCastNamesEnabled ~= nil then
        if CarpenterDB.nameplateCastNamesEnabled == true then
            pcall(SetCVar, "nameplateShowEnemyCastBars", "1")
        end
        CarpenterDB.nameplateCastNamesEnabled = nil
    end
    CarpenterDB.raidTargetIconAlignedEnabled = nil
    CarpenterDB.chatGlossaryEnabled = nil
    CarpenterDB.targetHealthPercentEnabled = nil
    CarpenterDB.classicSettingsPresetEnabled = nil
    -- The keybinds checkbox is gone, so nothing can put this backup back.
    CarpenterDB.settingsPresetBackup = nil
    CarpenterDB.hideGroupIndicatorEnabled = nil
    CarpenterDB.nameplateClassHealthEnabled = nil

    -- Older Forever builds could not restore SavedVariables, so Carpenter
    -- temporarily forced every usable boolean feature on after each load. Now
    -- that persistence works, clear the workaround-generated profile once and
    -- let subsequent user choices persist normally.
    if Carpenter.Client and Carpenter.Client.isForever
        and CarpenterDB.foreverDefaultsResetVersion ~= FOREVER_DEFAULTS_RESET_VERSION
    then
        for key, value in pairs(defaults) do
            if type(value) == "boolean" then
                CarpenterDB[key] = false
            end
        end
        CarpenterDB.foreverDefaultsResetVersion = FOREVER_DEFAULTS_RESET_VERSION
    end

    for key, value in pairs(defaults) do
        if CarpenterDB[key] == nil then
            CarpenterDB[key] = value
        end
    end
end

-- Names for Bindings.xml. The game's Keybindings list looks them up as globals.
BINDING_HEADER_CARPENTER = L.ADDON_NAME or "Carpenter"
BINDING_NAME_CARPENTER_EXPLORER_MODE = L.OPTION_EXPLORER_MODE or "Explorer Mode"
_G["BINDING_NAME_CLICK CarpenterFarmTarget:LeftButton"] = L.FARM_LIST_BINDING or "Target Farm Mob"

SLASH_CARPENTER1 = "/carpenter"
SLASH_CARPENTER2 = "/cp"
SlashCmdList["CARPENTER"] = function()
    if type(Carpenter_OpenConfig) == "function" then
        Carpenter_OpenConfig()
    else
        print("|cffff4040Carpenter:|r " .. (L.CONFIG_NOT_LOADED or "The settings window isn't ready yet. Try again in a moment."))
    end
end

SLASH_CARPENTERSTATE1 = "/cpstate"
SlashCmdList["CARPENTERSTATE"] = function()
    local client = Carpenter.Client or {}
    local tocInterface
    if C_AddOns and C_AddOns.GetAddOnInterfaceVersion then
        tocInterface = C_AddOns.GetAddOnInterfaceVersion(Carpenter.AddonName)
    elseif C_AddOns and C_AddOns.GetAddOnMetadata then
        tocInterface = C_AddOns.GetAddOnMetadata(Carpenter.AddonName, "Interface")
    elseif GetAddOnMetadata then
        tocInterface = GetAddOnMetadata(Carpenter.AddonName, "Interface")
    end

    print(string.format(
        "|cff00aaffCarpenter state|r build=%s toc=%s flavor=%s mainline=%s retail=%s forever=%s classic=%s db=%s variablesLoaded=%s",
        tostring(client.interfaceVersion),
        tostring(tocInterface),
        tostring(client.flavor),
        tostring(client.isMainline == true),
        tostring(client.isRetail == true),
        tostring(client.isForever == true),
        tostring(client.isClassic == true),
        tostring(type(CarpenterDB)),
        tostring(Carpenter.VariablesLoaded == true)
    ))

    for _, key in ipairs({ "hideStanceBarEnabled", "classHealthColorsEnabled" }) do
        local checkbox = _G["CP_Check_" .. key]
        local modules = Carpenter.Features and Carpenter.Features[key]
        local module = modules and modules[1]
        print(string.format(
            "%s: db=%s available=%s enabled=%s module=%s checkbox=%s",
            key,
            tostring(type(CarpenterDB) == "table" and CarpenterDB[key]),
            tostring(Carpenter.IsFeatureAvailable and Carpenter:IsFeatureAvailable(key)),
            tostring(Carpenter:IsEnabled(key)),
            tostring(module and module.enabled),
            tostring(checkbox and checkbox:GetChecked())
        ))
    end
end

Carpenter.Perf = Carpenter.Perf or {
    enabled = false,
    data = {},
    startedAt = nil,
}

function Carpenter:Profile(label, callback, ...)
    if not self.Perf or not self.Perf.enabled or type(callback) ~= "function" or not debugprofilestop then
        return callback(...)
    end

    local start = debugprofilestop()
    -- Packed with their count, so a nil among the results keeps the rest.
    local results = (function(...) return { n = select("#", ...), ... } end)(callback(...))
    local elapsed = debugprofilestop() - start
    local bucket = self.Perf.data[label]
    if not bucket then
        bucket = { calls = 0, total = 0, max = 0 }
        self.Perf.data[label] = bucket
    end
    bucket.calls = bucket.calls + 1
    bucket.total = bucket.total + elapsed
    if elapsed > bucket.max then bucket.max = elapsed end
    return unpack(results, 1, results.n)
end

local function ResetPerf()
    Carpenter.Perf.data = {}
    Carpenter.Perf.startedAt = debugprofilestop and debugprofilestop() or nil
end

local function PrintPerf()
    local rows = {}
    for label, bucket in pairs(Carpenter.Perf.data or {}) do
        rows[#rows + 1] = {
            label = label,
            calls = bucket.calls or 0,
            total = bucket.total or 0,
            max = bucket.max or 0,
        }
    end
    table.sort(rows, function(a, b) return a.total > b.total end)

    local window = Carpenter.Perf.startedAt and debugprofilestop and ((debugprofilestop() - Carpenter.Perf.startedAt) / 1000) or nil
    print("|cff00aaffCarpenter perf|r " .. (Carpenter.Perf.enabled and "enabled" or "disabled"))
    if window and window > 0 then
        local total = 0
        for _, bucket in pairs(Carpenter.Perf.data or {}) do
            total = total + (bucket.total or 0)
        end
        print(string.format("Sample window: %.1fs, measured Carpenter CPU: %.2fms (%.4f%% of wall time)", window, total, (total / (window * 1000)) * 100))
    end
    if #rows == 0 then
        print("No Carpenter samples yet.")
        return
    end
    for i = 1, math.min(#rows, 12) do
        local row = rows[i]
        local avg = row.calls > 0 and (row.total / row.calls) or 0
        print(string.format("%s: %.2fms total, %.2fms max, %.3fms avg, %d calls", row.label, row.total, row.max, avg, row.calls))
    end
end

SLASH_CARPENTERPERF1 = "/cpperf"
SlashCmdList["CARPENTERPERF"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "on" or msg == "start" then
        Carpenter.Perf.enabled = true
        ResetPerf()
        print("|cff00aaffCarpenter perf enabled.|r Fly around, then run /cpperf.")
    elseif msg == "off" or msg == "stop" then
        Carpenter.Perf.enabled = false
        PrintPerf()
    elseif msg == "reset" then
        ResetPerf()
        print("|cff00aaffCarpenter perf reset.|r")
    else
        PrintPerf()
    end
end

local addonLoaded = false
local variablesLoaded = false
local settingsInitialized = false

local function TryInitializeSettings()
    if settingsInitialized or not addonLoaded or not variablesLoaded then
        return
    end

    settingsInitialized = true
    Carpenter_InitializeSettings()
    Carpenter:RefreshFeatures()
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("VARIABLES_LOADED")
f:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= addonName then return end
        addonLoaded = true
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "VARIABLES_LOADED" then
        variablesLoaded = true
        Carpenter.VariablesLoaded = true
        self:UnregisterEvent("VARIABLES_LOADED")
    end

    TryInitializeSettings()
end)
