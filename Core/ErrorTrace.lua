--[[ Carpenter - blank Lua error tracer ]]
local MAX_LOG_ENTRIES = 8
local installed = false
local previousHandler
local handling = false
local lastNoticeAt = 0
local MAX_BLOCKED_ACTION_ENTRIES = 8

local function IsEnabled()
    return CarpenterDB and CarpenterDB.blankLuaErrorTraceEnabled == true
end

local function IsBlankMessage(message)
    if message == nil then return true end
    return type(message) == "string" and message:gsub("%s+", "") == ""
end

local function AddLogEntry(message, stack)
    CarpenterDB.blankLuaErrorTraceLog = CarpenterDB.blankLuaErrorTraceLog or {}
    local log = CarpenterDB.blankLuaErrorTraceLog

    log[#log + 1] = {
        time = date and date("%Y-%m-%d %H:%M:%S") or tostring(GetTime and GetTime() or ""),
        message = tostring(message or ""),
        stack = stack or "",
    }

    while #log > MAX_LOG_ENTRIES do
        table.remove(log, 1)
    end
end

local function PrintNotice()
    local now = GetTime and GetTime() or 0
    if now > 0 and (now - lastNoticeAt) < 5 then return end
    lastNoticeAt = now

    print("|cffffd200Carpenter:|r captured a blank Lua error. Run |cff80d0ff/cpblank|r to print the latest trace.")
end

local function BuildAnnotatedMessage(stack)
    return "Carpenter captured a blank Lua error.\n\n" ..
        "Run /cpblank to print the latest captured stack in chat.\n\n" ..
        (stack or "No debug stack was available.")
end

local function ErrorTraceHandler(message)
    if handling then
        if previousHandler then
            return previousHandler(message)
        end
        return
    end

    if not IsEnabled() or not IsBlankMessage(message) then
        if previousHandler then
            return previousHandler(message)
        end
        return
    end

    handling = true
    local stack = debugstack and debugstack(3, 18, 18) or "debugstack unavailable"
    AddLogEntry(message, stack)
    PrintNotice()

    local annotatedMessage = BuildAnnotatedMessage(stack)
    if previousHandler then
        local ok = pcall(previousHandler, annotatedMessage)
        handling = false
        if ok then return end
    end

    handling = false
    print(annotatedMessage)
end

local function Install()
    if installed or type(geterrorhandler) ~= "function" or type(seterrorhandler) ~= "function" then
        return false
    end

    previousHandler = geterrorhandler()
    if previousHandler == ErrorTraceHandler then
        installed = true
        return true
    end

    seterrorhandler(ErrorTraceHandler)
    installed = true
    return true
end

local function SetEnabled(enabled)
    CarpenterDB.blankLuaErrorTraceEnabled = enabled == true
    if CarpenterDB.blankLuaErrorTraceEnabled then
        Install()
        print("|cffffd200Carpenter:|r blank Lua error tracing enabled.")
    else
        print("|cffffd200Carpenter:|r blank Lua error tracing disabled.")
    end
end

local function PrintLatestTrace()
    local log = CarpenterDB and CarpenterDB.blankLuaErrorTraceLog
    local entry = log and log[#log]
    if not entry then
        print("|cffffd200Carpenter:|r no blank Lua error trace captured yet. Use |cff80d0ff/cpblank on|r before reproducing it.")
        return
    end

    print("|cffffd200Carpenter blank Lua error|r " .. (entry.time or ""))
    print(entry.stack or "No debug stack was available.")
end

SLASH_CARPENTERBLANKERROR1 = "/cpblank"
SlashCmdList["CARPENTERBLANKERROR"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")

    if msg == "on" or msg == "start" then
        SetEnabled(true)
    elseif msg == "off" or msg == "stop" then
        SetEnabled(false)
    elseif msg == "clear" or msg == "reset" then
        CarpenterDB.blankLuaErrorTraceLog = {}
        print("|cffffd200Carpenter:|r blank Lua error trace log cleared.")
    else
        PrintLatestTrace()
    end
end

if IsEnabled() then
    Install()
end

-- The game blames a blocked action on the last addon whose writes its own
-- code read on the way there. So each entry also keeps the way there (the
-- call stack, which the event is sent from) and every variable of the game's
-- that Carpenter's code wrote last: the reason is among those writes.
local MAX_STACK_LENGTH = 3000
local MAX_TAINTED_NAMES = 60

-- The game's tables whose fields its unit frames, menus, tooltips, popups
-- and chat read.
local SCANNED_TABLES = {
    "TargetFrame", "FocusFrame", "PlayerFrame", "PartyFrame", "GameTooltip", "UIParent", "WorldFrame",
    "UnitPopupManager", "UnitPopupMenus", "UnitPopupSharedUtil", "Menu", "MenuUtil", "EventRegistry",
    "EditModeManagerFrame", "StaticPopupDialogs", "SlashCmdList", "ChatFrame1", "GeneralDockManager",
}

-- Names and keys Carpenter owns: writing them can't taint the game's code.
local function IsOwnName(name)
    if type(name) ~= "string" then return false end
    return name:find("^_?Carpenter") ~= nil or name:find("^_?CP_") ~= nil or name:find("^I?s?CP[A-Z]") ~= nil
        or name:find("CARPENTER") ~= nil
end

local function IsCarpenterTaint(taint, addonName)
    return taint == addonName or taint == "Carpenter"
end

local function FindTaintedState(addonName)
    if type(issecurevariable) ~= "function" then return nil end
    local found = {}
    local function Add(name)
        if #found < MAX_TAINTED_NAMES then found[#found + 1] = name end
    end
    for name in pairs(_G) do
        if type(name) == "string" and not IsOwnName(name) then
            local ok, secure, taint = pcall(issecurevariable, name)
            if ok and not secure and IsCarpenterTaint(taint, addonName) then Add(name) end
        end
    end
    for _, tableName in ipairs(SCANNED_TABLES) do
        local tbl = rawget(_G, tableName)
        if type(tbl) == "table" then
            for key in pairs(tbl) do
                if type(key) == "string" and not IsOwnName(key) then
                    local ok, secure, taint = pcall(issecurevariable, tbl, key)
                    if ok and not secure and IsCarpenterTaint(taint, addonName) then Add(tableName .. "." .. key) end
                end
            end
        end
    end
    return found
end

local function CaptureStack()
    if type(debugstack) ~= "function" then return nil end
    local ok, stack = pcall(debugstack, 3)
    if not ok or type(stack) ~= "string" then return nil end
    return stack:sub(1, MAX_STACK_LENGTH)
end

local function AddBlockedAction(event, action, addonName)
    if not CarpenterDB then return end
    CarpenterDB.blockedActionLog = CarpenterDB.blockedActionLog or {}
    local log = CarpenterDB.blockedActionLog
    local okTainted, tainted = pcall(FindTaintedState, addonName)
    log[#log + 1] = {
        time = date and date("%Y-%m-%d %H:%M:%S") or tostring(GetTime and GetTime() or ""),
        event = event,
        action = tostring(action or "unknown"),
        stack = CaptureStack(),
        tainted = okTainted and tainted or nil,
    }
    while #log > MAX_BLOCKED_ACTION_ENTRIES do
        table.remove(log, 1)
    end
end

local blockedActionFrame = CreateFrame("Frame")
blockedActionFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
blockedActionFrame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blockedActionFrame:SetScript("OnEvent", function(_, event, addon, action)
    local addonName = Carpenter and Carpenter.AddonName or "Carpenter"
    if addon ~= addonName and addon ~= "Carpenter" then return end
    AddBlockedAction(event, action, addonName)
end)

SLASH_CARPENTERBLOCKEDACTION1 = "/cpblocked"
SlashCmdList["CARPENTERBLOCKEDACTION"] = function()
    local log = CarpenterDB and CarpenterDB.blockedActionLog
    local entry = log and log[#log]
    if not entry then
        print("|cffffd200Carpenter:|r no blocked action has been captured this session.")
        return
    end
    print(string.format("|cffffd200Carpenter blocked action|r %s: %s (%s)",
        entry.time or "", entry.action or "unknown", entry.event or "unknown"))
end

-- =========================
-- Cooldown Viewer taint trace
-- =========================
-- The game's Cooldown Viewer stops on secret values once its own state holds
-- a value Carpenter's code wrote, and its errors show only where that state
-- was read, not where it was written. After each of the viewers' updates this
-- checks the state they share for Carpenter's writes, and the first time one
-- turns up it keeps the call stack and every tainted field it can name.
local MAX_VIEWER_TAINT_ENTRIES = 12
local MAX_VIEWER_TAINT_FIELDS = 80
local VIEWER_NAMES = { "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer", "BuffBarCooldownViewer" }
local PROVIDER_KEYS = { "displayData", "displayDataDirty", "layoutManager" }
local LAYOUT_MANAGER_KEYS = { "notifying", "needsNotificationAfterUnlock", "notificationsCompletelyDisabled", "layouts" }
local ICON_KEYS = { "cooldownID", "cooldownInfo", "viewerFrame" }
local MAX_CHECKED_ICONS = 3

local viewerTaintHooked = {}
local reportedViewerTaint = {}
local viewerTaintEntriesThisSession = 0

local function AddonNameForTaint()
    return Carpenter and Carpenter.AddonName or "Carpenter"
end

local function IsTaintedKey(tbl, key, addonName)
    local ok, secure, taint = pcall(issecurevariable, tbl, key)
    return ok and not secure and IsCarpenterTaint(taint, addonName)
end

local function GetDataProvider()
    local settings = rawget(_G, "CooldownViewerSettings")
    if type(settings) ~= "table" or type(settings.GetDataProvider) ~= "function" then return nil end
    local ok, provider = pcall(settings.GetDataProvider, settings)
    return ok and type(provider) == "table" and provider or nil
end

local function GetBottomContainer()
    if type(GetBottomManagedFrameContainer) ~= "function" then return nil end
    local ok, container = pcall(GetBottomManagedFrameContainer)
    return ok and type(container) == "table" and container or nil
end

local function ForEachViewer(callback)
    for _, name in ipairs(VIEWER_NAMES) do
        local viewer = rawget(_G, name)
        if type(viewer) == "table" then callback(name, viewer) end
    end
end

local function ForEachActiveIcon(viewer, callback)
    local pool = rawget(viewer, "itemFramePool")
    local active = type(pool) == "table" and rawget(pool, "activeObjects")
    if type(active) ~= "table" then return end
    local count = 0
    for icon in pairs(active) do
        if type(icon) == "table" then
            count = count + 1
            callback(count, icon)
            if count >= MAX_CHECKED_ICONS then return end
        end
    end
end

-- The few fields every update writes, checked cheaply after each update.
local function CollectSentinels(addonName, found)
    ForEachViewer(function(name, viewer)
        local pool = rawget(viewer, "itemFramePool")
        if type(pool) == "table" then
            for key in pairs(pool) do
                if type(key) == "string" and IsTaintedKey(pool, key, addonName) then
                    found[#found + 1] = name .. ".itemFramePool." .. key
                end
            end
        end
        ForEachActiveIcon(viewer, function(index, icon)
            for _, key in ipairs(ICON_KEYS) do
                if IsTaintedKey(icon, key, addonName) then
                    found[#found + 1] = name .. ".icon" .. index .. "." .. key
                end
            end
        end)
    end)

    local provider = GetDataProvider()
    if provider then
        for _, key in ipairs(PROVIDER_KEYS) do
            if IsTaintedKey(provider, key, addonName) then found[#found + 1] = "dataProvider." .. key end
        end
        local manager = rawget(provider, "layoutManager")
        if type(manager) == "table" then
            for _, key in ipairs(LAYOUT_MANAGER_KEYS) do
                if IsTaintedKey(manager, key, addonName) then found[#found + 1] = "layoutManager." .. key end
            end
        end
    end

    local container = GetBottomContainer()
    local showing = container and rawget(container, "showingFrames")
    if type(showing) == "table" then
        ForEachViewer(function(name, viewer)
            if IsTaintedKey(showing, viewer, addonName) then
                found[#found + 1] = "BottomManagedFrameContainer.showingFrames[" .. name .. "]"
            end
        end)
    end
end

-- Every string key of a table that Carpenter's code wrote last.
local function AddTaintedKeys(tbl, label, addonName, fields)
    if type(tbl) ~= "table" then return end
    for key in pairs(tbl) do
        if #fields >= MAX_VIEWER_TAINT_FIELDS then return end
        if type(key) == "string" and not IsOwnName(key) and IsTaintedKey(tbl, key, addonName) then
            fields[#fields + 1] = label .. "." .. key
        end
    end
end

local function CollectTaintedFields(addonName)
    local fields = {}
    ForEachViewer(function(name, viewer)
        AddTaintedKeys(viewer, name, addonName, fields)
        AddTaintedKeys(rawget(viewer, "itemFramePool"), name .. ".itemFramePool", addonName, fields)
        ForEachActiveIcon(viewer, function(index, icon)
            AddTaintedKeys(icon, name .. ".icon" .. index, addonName, fields)
            AddTaintedKeys(rawget(icon, "cooldownInfo"), name .. ".icon" .. index .. ".cooldownInfo", addonName, fields)
        end)
    end)
    local provider = GetDataProvider()
    if provider then
        AddTaintedKeys(provider, "dataProvider", addonName, fields)
        AddTaintedKeys(rawget(provider, "layoutManager"), "layoutManager", addonName, fields)
    end
    local container = GetBottomContainer()
    AddTaintedKeys(container, "BottomManagedFrameContainer", addonName, fields)
    AddTaintedKeys(container and rawget(container, "BottomManagedLayoutContainer"), "BottomManagedLayoutContainer", addonName, fields)
    for _, name in ipairs({ "CooldownViewerSettings", "ObjectiveTrackerFrame", "EditModeManagerFrame", "GameTooltip", "CVarCallbackRegistry" }) do
        AddTaintedKeys(rawget(_G, name), name, addonName, fields)
    end
    return fields
end

local function AddViewerTaintEntry(source, newlyTainted, addonName)
    if not CarpenterDB then return end
    CarpenterDB.cooldownViewerTaintLog = CarpenterDB.cooldownViewerTaintLog or {}
    local log = CarpenterDB.cooldownViewerTaintLog
    viewerTaintEntriesThisSession = viewerTaintEntriesThisSession + 1
    local okFields, fields = pcall(CollectTaintedFields, addonName)
    local okGlobals, globals = pcall(FindTaintedState, addonName)
    log[#log + 1] = {
        time = date and date("%Y-%m-%d %H:%M:%S") or tostring(GetTime and GetTime() or ""),
        source = source,
        inCombat = InCombatLockdown and InCombatLockdown() or false,
        newlyTainted = newlyTainted,
        stack = CaptureStack(),
        fields = okFields and fields or nil,
        globals = okGlobals and globals or nil,
    }
    while #log > MAX_VIEWER_TAINT_ENTRIES do
        table.remove(log, 1)
    end
end

local function CheckViewerTaint(source)
    if not CarpenterDB or type(issecurevariable) ~= "function" then return end
    if viewerTaintEntriesThisSession >= MAX_VIEWER_TAINT_ENTRIES then return end
    local addonName = AddonNameForTaint()
    local found = {}
    if not pcall(CollectSentinels, addonName, found) then return end
    local newlyTainted
    for _, name in ipairs(found) do
        if not reportedViewerTaint[name] then
            reportedViewerTaint[name] = true
            newlyTainted = newlyTainted or {}
            newlyTainted[#newlyTainted + 1] = name
        end
    end
    if newlyTainted then AddViewerTaintEntry(source, newlyTainted, addonName) end
end

local function HookViewerMethod(object, label, method)
    local key = tostring(object) .. method
    if viewerTaintHooked[key] or type(object[method]) ~= "function" then return end
    viewerTaintHooked[key] = true
    hooksecurefunc(object, method, function() CheckViewerTaint(label .. ":" .. method) end)
end

local function HookViewerScript(frame, label, script)
    local key = tostring(frame) .. script
    if viewerTaintHooked[key] or not frame.HookScript then return end
    viewerTaintHooked[key] = true
    frame:HookScript(script, function() CheckViewerTaint(label .. ":" .. script) end)
end

local function InstallViewerTaintTrace()
    if type(hooksecurefunc) ~= "function" or type(issecurevariable) ~= "function" then return end
    ForEachViewer(function(name, viewer)
        for _, method in ipairs({ "RefreshLayout", "RefreshData", "OnCooldownDataChanged", "UpdateShownState" }) do
            HookViewerMethod(viewer, name, method)
        end
        HookViewerScript(viewer, name, "OnShow")
        HookViewerScript(viewer, name, "OnHide")
    end)
    local provider = GetDataProvider()
    if provider then
        -- Read on every lookup, so only its own result is checked here.
        if not viewerTaintHooked.provider and type(provider.CheckBuildDisplayData) == "function" then
            viewerTaintHooked.provider = true
            hooksecurefunc(provider, "CheckBuildDisplayData", function(self)
                if reportedViewerTaint["dataProvider.displayData"] then return end
                if IsTaintedKey(self, "displayData", AddonNameForTaint()) then
                    CheckViewerTaint("dataProvider:CheckBuildDisplayData")
                end
            end)
        end
        local manager = rawget(provider, "layoutManager")
        if type(manager) == "table" then HookViewerMethod(manager, "layoutManager", "NotifyListeners") end
    end
    local container = GetBottomContainer()
    if container then
        HookViewerMethod(container, "BottomManagedFrameContainer", "AddManagedFrame")
        HookViewerMethod(container, "BottomManagedFrameContainer", "RemoveManagedFrame")
    end
end

local viewerTaintFrame = CreateFrame("Frame")
viewerTaintFrame:RegisterEvent("PLAYER_LOGIN")
viewerTaintFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
viewerTaintFrame:RegisterEvent("ADDON_LOADED")
-- The settings' data provider is set up after the viewers load, so each of
-- these tries again; a hook already in place is left alone.
viewerTaintFrame:SetScript("OnEvent", function(_, event, loadedAddon)
    if event == "ADDON_LOADED" and loadedAddon ~= "Blizzard_CooldownViewer" then return end
    pcall(InstallViewerTaintTrace)
end)
