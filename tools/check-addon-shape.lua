#!/usr/bin/env lua
-- Checks cross-file addon metadata that is easy to drift during maintenance.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then
    repo = repo:sub(1, -2)
end

local tocs = { "Carpenter.toc", "Carpenter_Camelot.toc", "Carpenter_TBC.toc", "Carpenter_Vanilla.toc" }

-- Feature manifest client keys, by the TOC each client loads.
local tocByClient = {
    retail = "Carpenter.toc",
    forever = "Carpenter_Camelot.toc",
    tbc = "Carpenter_TBC.toc",
    vanilla = "Carpenter_Vanilla.toc",
}

-- Saved state tables that intentionally live inside CarpenterDB but are not
-- settings toggles.
local stateKeys = {
    auctionPrices = true,
    autoCarrotWorn = true,
    autoTrackQuestWatches = true,
    blankLuaErrorTraceLog = true,
    blockedActionLog = true,
    cooldownViewerTaintLog = true,
    damageMeterTabAlpha = true,
    damageMeterTabNumbers = true,
    damageMeterTabSession = true,
    damageMeterTabType = true,
    explorerModeChatWindowRepairVersion = true,
    farmList = true,
    farmListPosition = true,
    foreverDefaultsResetVersion = true,
    noObjectiveQuestWatches = true,
    smartMacroLastItems = true,
    trinketDrawerSlots = true,
    vendorPrices = true,
}

-- Kept in defaults/settings definitions for history, but currently hidden by
-- feature support.
local dormantOptionKeys = {}

-- Removed settings that survive only in the upgrade migration, which clears
-- them from saved variables. They intentionally have no defaults entry.
local removedOptionKeys = {
    backSheathOneHandWeaponsEnabled = true,
    buffTimerProbeLog = true, -- a debug log, not a setting, but cleared the same way
    chatGlossaryEnabled = true,
    chatGroupProbeLog = true, -- a debug log, not a setting, but cleared the same way
    chatHiddenChatProbe = true, -- a debug log, not a setting, but cleared the same way
    chatQueueProbeLog = true, -- a debug log, not a setting, but cleared the same way
    damageMeterTabProbe = true, -- a debug log, not a setting, but cleared the same way
    enhanceTooltipProbeLog = true, -- a debug log, not a setting, but cleared the same way
    classicSettingsPresetEnabled = true,
    hideErrorProbeLog = true, -- a debug log, not a setting, but cleared the same way
    hideGroupIndicatorEnabled = true,
    hideShouldersEnabled = true,
    nameplateCastNamesEnabled = true,
    nameplateClassHealthEnabled = true,
    raidTargetIconAlignedEnabled = true,
    settingsPresetBackup = true, -- the removed keybinds checkbox's backup, cleared the same way
    targetHealthPercentEnabled = true,
    trinketDrawerHidden = true, -- shared by both slots before release; moved per slot the same way
    trinketDrawerOrder = true, -- shared by both slots before release; moved per slot the same way
    writMapMarkersEnabled = true,
    writMapMarkersProbeLog = true, -- a debug log, not a setting, but cleared the same way
}

local failures = {}

local function fail(message)
    failures[#failures + 1] = message
end

local function shellQuote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function readFile(path)
    local file, err = io.open(path, "rb")
    if not file then error(err) end
    local text = file:read("*a")
    file:close()
    return text
end

local function fileExists(path)
    local file = io.open(path, "rb")
    if file then
        file:close()
        return true
    end
    return false
end

local function relative(path)
    local prefix = repo .. "/"
    if path:sub(1, #prefix) == prefix then
        return path:sub(#prefix + 1)
    end
    return path
end

local function normalize(path)
    return (path:gsub("\\", "/"))
end

local function countKeys(map)
    local count = 0
    for _ in pairs(map) do
        count = count + 1
    end
    return count
end

local function addKey(map, key, source, duplicates)
    if map[key] and duplicates then
        duplicates[#duplicates + 1] = source .. " duplicates key: " .. key
    end
    map[key] = true
end

local function collectFiles(command)
    local files = {}
    local pipe = assert(io.popen(command, "r"))
    for path in pipe:lines() do
        files[#files + 1] = path
    end
    pipe:close()
    table.sort(files)
    return files
end

local function collectRuntimeFiles()
    local files = {}
    local function add(path)
        files[normalize(relative(path))] = true
    end

    for _, dir in ipairs({ "Core", "Settings", "Modules", "Localization" }) do
        local command = "find " .. shellQuote(repo .. "/" .. dir) .. " -type f \\( -name '*.lua' -o -name '*.xml' \\) -print"
        for _, path in ipairs(collectFiles(command)) do
            add(path)
        end
    end

    return files
end

local function collectTocReferences()
    local expectedVersion
    local references = {}
    local referencesByToc = {}

    for _, toc in ipairs(tocs) do
        local path = repo .. "/" .. toc
        local text = readFile(path)
        local versions = {}
        local interfaces = {}
        local seenInToc = {}
        referencesByToc[toc] = seenInToc

        for rawLine in (text .. "\n"):gmatch("([^\n]*)\n") do
            local line = rawLine:gsub("\r", ""):match("^%s*(.-)%s*$")

            local version = line:match("^## Version:%s*(.-)%s*$")
            if version then
                versions[#versions + 1] = version
            end

            local interface = line:match("^## Interface:%s*(.-)%s*$")
            if interface then
                interfaces[#interfaces + 1] = interface
            end

            if line ~= "" and line:sub(1, 1) ~= "#" then
                local runtimePath = normalize(line)
                if seenInToc[runtimePath] then
                    fail(toc .. " lists " .. runtimePath .. " more than once")
                end
                seenInToc[runtimePath] = true

                if not fileExists(repo .. "/" .. runtimePath) then
                    fail(toc .. " references missing file: " .. runtimePath)
                end
                references[runtimePath] = true
            end
        end

        if #versions ~= 1 then
            fail(toc .. " must declare exactly one ## Version")
        elseif not versions[1]:match("^%d+%.%d+%.%d+$") then
            fail(toc .. " version must use MAJOR.MINOR.PATCH: " .. versions[1])
        elseif expectedVersion and versions[1] ~= expectedVersion then
            fail(toc .. " version is " .. versions[1] .. ", expected " .. expectedVersion)
        else
            expectedVersion = expectedVersion or versions[1]
        end

        if #interfaces ~= 1 then
            fail(toc .. " must declare exactly one ## Interface")
        end
    end

    return references, referencesByToc
end

local function collectDefaults()
    local text = readFile(repo .. "/Core/Carpenter.lua")
    local block = text:match("local%s+defaults%s*=%s*(%b{})")
    local keys = {}
    local duplicates = {}

    if not block then
        fail("Core/Carpenter.lua does not expose a local defaults table")
        return keys
    end

    for key in block:gmatch("([%a_][%w_]*)%s*=") do
        addKey(keys, key, "Core/Carpenter.lua defaults", duplicates)
    end

    for _, message in ipairs(duplicates) do
        fail(message)
    end

    return keys
end

local function collectConfigOptionKeys()
    local text = readFile(repo .. "/Settings/ConfigOptions.lua")
    local keys = {}
    local duplicates = {}

    for key in text:gmatch("key%s*=%s*[\"']([%a_][%w_]*)[\"']") do
        addKey(keys, key, "Settings/ConfigOptions.lua", duplicates)
    end

    for _, message in ipairs(duplicates) do
        fail(message)
    end

    return keys
end

-- Runs Core/Compatibility.lua with just enough of the game API to build
-- Carpenter.FeatureManifest.
local function loadFeatureManifest()
    local env = setmetatable({
        GetBuildInfo = function() return "", "", "", 120007 end,
        Carpenter = {},
    }, { __index = _G })
    -- Lua 5.1 (CI, WoW) sets environments with setfenv; 5.2+ passes one to loadfile.
    local chunk
    if setfenv then
        chunk = assert(loadfile(repo .. "/Core/Compatibility.lua"))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(repo .. "/Core/Compatibility.lua", "t", env))
    end
    chunk("Carpenter", {})
    local manifest = env.Carpenter.FeatureManifest
    if type(manifest) ~= "table" then
        fail("Core/Compatibility.lua does not expose Carpenter.FeatureManifest")
        return {}
    end
    return manifest
end

-- Every client a feature is offered on must load its implementation files,
-- and a client that loads a feature's files must either offer it or say why
-- not in notOn. This catches options that do nothing on a client and
-- features that silently vanish from one.
local function checkFeatureManifest(manifest, referencesByToc)
    for configKey, implementations in pairs(manifest) do
        local offeredOn = {}

        for index, implementation in ipairs(implementations) do
            local label = configKey .. " implementation " .. index
            if type(implementation.clients) ~= "string" or type(implementation.files) ~= "table" or #implementation.files == 0 then
                fail(label .. " needs a clients string and at least one file")
            else
                for client in implementation.clients:gmatch("%S+") do
                    local toc = tocByClient[client]
                    if not toc then
                        fail(label .. " names unknown client: " .. client)
                    else
                        offeredOn[client] = true
                        for _, file in ipairs(implementation.files) do
                            if not referencesByToc[toc][file] then
                                fail(configKey .. " is offered on " .. client .. " but " .. toc .. " does not load " .. file)
                            end
                        end
                    end
                end
            end
        end

        local notOn = implementations.notOn or {}
        for client, toc in pairs(tocByClient) do
            if offeredOn[client] then
                if notOn[client] then
                    fail(configKey .. " is offered on " .. client .. " but also lists it in notOn")
                end
            elseif not notOn[client] then
                for _, implementation in ipairs(implementations) do
                    local loadsAll = type(implementation.files) == "table" and #implementation.files > 0
                    for _, file in ipairs(implementation.files or {}) do
                        if not referencesByToc[toc][file] then loadsAll = false end
                    end
                    if loadsAll then
                        fail(toc .. " loads " .. table.concat(implementation.files, ", ") .. " but " .. configKey
                            .. " is not offered on " .. client .. "; add the client or a notOn reason")
                        break
                    end
                end
            end
        end
    end
end

local function collectLuaRuntimeText()
    local chunks = {}
    for runtimePath in pairs(collectRuntimeFiles()) do
        if runtimePath:match("%.lua$") then
            chunks[#chunks + 1] = readFile(repo .. "/" .. runtimePath)
        end
    end
    return table.concat(chunks, "\n")
end

-- Modules commonly hold their key in a local, as in
-- `local FEATURE_KEY = "..."` followed by `Carpenter:IsEnabled(FEATURE_KEY)`.
-- Resolve that per file so those options are not mistaken for unread ones.
local function collectIndirectlyConsumedKeys()
    local keys = {}
    for runtimePath in pairs(collectRuntimeFiles()) do
        if runtimePath:match("%.lua$") then
            local text = readFile(repo .. "/" .. runtimePath)
            for name, key in text:gmatch("local%s+([%a_][%w_]*)%s*=%s*[\"']([%a_][%w_]*)[\"']") do
                if text:match(":IsEnabled%s*%(%s*" .. name .. "%s*[,%)]")
                    or text:match("RegisterFeature%s*%(%s*" .. name .. "%s*,") then
                    keys[key] = true
                end
            end
        end
    end
    return keys
end

local function collectPatternKeys(text, pattern)
    local keys = {}
    for key in text:gmatch(pattern) do
        keys[key] = true
    end
    return keys
end

local function mergeKeys(target, source)
    for key in pairs(source) do
        target[key] = true
    end
end

local function requireKnownKeys(label, keys, known, allowlist)
    local unknown = {}
    allowlist = allowlist or {}
    for key in pairs(keys) do
        if not known[key] and not allowlist[key] then
            unknown[#unknown + 1] = key
        end
    end
    table.sort(unknown)
    if #unknown > 0 then
        fail(label .. " references keys without defaults: " .. table.concat(unknown, ", "))
    end
end

local tocReferences, tocReferencesByToc = collectTocReferences()
local runtimeFiles = collectRuntimeFiles()

-- Addon code lives in those folders only, so none of it escapes these checks.
for _, path in ipairs(collectFiles("find " .. shellQuote(repo) .. " -maxdepth 1 -type f -name '*.lua' -print")) do
    fail("Lua file outside Core, Settings, Modules or Localization: " .. normalize(relative(path)))
end
local defaults = collectDefaults()
local optionKeys = collectConfigOptionKeys()
local featureManifest = loadFeatureManifest()
local featureSupportKeys = {}
for configKey in pairs(featureManifest) do
    featureSupportKeys[configKey] = true
end
local runtimeText = collectLuaRuntimeText()

local registeredFeatureKeys = collectPatternKeys(runtimeText, "Carpenter:RegisterFeature%s*%(%s*[\"']([%a_][%w_]*)[\"']")
-- Modules that keep their key in `local FEATURE_KEY = "..."` and register it.
for runtimePath in pairs(collectRuntimeFiles()) do
    if runtimePath:match("%.lua$") then
        local text = readFile(repo .. "/" .. runtimePath)
        local featureKey = text:match("local%s+FEATURE_KEY%s*=%s*[\"']([%a_][%w_]*)[\"']")
        if featureKey and text:find("RegisterFeature%s*%(%s*FEATURE_KEY") then
            registeredFeatureKeys[featureKey] = true
        end
    end
end
local isEnabledKeys = collectPatternKeys(runtimeText, ":IsEnabled%s*%(%s*[\"']([%a_][%w_]*)[\"']")
local savedVariableKeys = collectPatternKeys(runtimeText, "CarpenterDB%.([%a_][%w_]*)")
mergeKeys(savedVariableKeys, collectPatternKeys(runtimeText, "CarpenterDB%[%s*[\"']([%a_][%w_]*)[\"']%s*%]"))

for runtimePath in pairs(runtimeFiles) do
    if not tocReferences[runtimePath] then
        fail("runtime file is not referenced by any TOC: " .. runtimePath)
    end
end

-- Secret values are checked in one place, so every module reads them the
-- same way.
for runtimePath in pairs(runtimeFiles) do
    if runtimePath:match("%.lua$") and runtimePath ~= "Core/Secret.lua"
        and readFile(repo .. "/" .. runtimePath):find("issecretvalue", 1, true) then
        fail(runtimePath .. " calls issecretvalue; use Carpenter.Secret from Core/Secret.lua")
    end
end

-- A settings option nothing reads is a dead checkbox: it saves a value and
-- changes nothing, which is invisible until someone toggles it in game.
local consumedOptionKeys = {}
mergeKeys(consumedOptionKeys, isEnabledKeys)
mergeKeys(consumedOptionKeys, registeredFeatureKeys)
mergeKeys(consumedOptionKeys, savedVariableKeys)
mergeKeys(consumedOptionKeys, collectIndirectlyConsumedKeys())

local unreadOptions = {}
for key in pairs(optionKeys) do
    if not consumedOptionKeys[key] then
        unreadOptions[#unreadOptions + 1] = key
    end
end
table.sort(unreadOptions)
if #unreadOptions > 0 then
    fail("config options are never read by a module: " .. table.concat(unreadOptions, ", "))
end

checkFeatureManifest(featureManifest, tocReferencesByToc)

requireKnownKeys("config options", optionKeys, defaults)
requireKnownKeys("feature support", featureSupportKeys, defaults)
requireKnownKeys("registered features", registeredFeatureKeys, defaults)
requireKnownKeys("IsEnabled calls", isEnabledKeys, defaults)
local savedVariableAllowlist = {}
mergeKeys(savedVariableAllowlist, stateKeys)
mergeKeys(savedVariableAllowlist, removedOptionKeys)
requireKnownKeys("saved-variable reads/writes", savedVariableKeys, defaults, savedVariableAllowlist)

local unsupportedOptions = {}
for key in pairs(optionKeys) do
    if not featureSupportKeys[key] and not dormantOptionKeys[key] then
        unsupportedOptions[#unsupportedOptions + 1] = key
    end
end
table.sort(unsupportedOptions)
if #unsupportedOptions > 0 then
    fail("config options have no feature-support entry: " .. table.concat(unsupportedOptions, ", "))
end

-- Every settings option turns on and off through a registered feature, so
-- toggling it in the settings panel takes effect without hidden side paths.
local unregisteredOptions = {}
for key in pairs(optionKeys) do
    if not registeredFeatureKeys[key] then
        unregisteredOptions[#unregisteredOptions + 1] = key
    end
end
table.sort(unregisteredOptions)
if #unregisteredOptions > 0 then
    fail("config options have no Carpenter:RegisterFeature module: " .. table.concat(unregisteredOptions, ", "))
end

if readFile(repo .. "/Settings/ConfigOptions.lua"):find("onToggle", 1, true) then
    fail("Settings/ConfigOptions.lua uses onToggle; register a feature in the module instead")
end

local unsupportedRegistrations = {}
for key in pairs(registeredFeatureKeys) do
    if not featureSupportKeys[key] then
        unsupportedRegistrations[#unsupportedRegistrations + 1] = key
    end
end
table.sort(unsupportedRegistrations)
if #unsupportedRegistrations > 0 then
    fail("registered features have no feature-support entry: " .. table.concat(unsupportedRegistrations, ", "))
end

if #failures > 0 then
    table.sort(failures)
    io.stderr:write(table.concat(failures, "\n") .. "\n")
    os.exit(1)
end

print(
    "addon shape: " ..
    tostring(#tocs) .. " TOCs, " ..
    tostring(countKeys(runtimeFiles)) .. " runtime files, " ..
    tostring(countKeys(defaults)) .. " defaults, " ..
    tostring(countKeys(optionKeys)) .. " settings options"
)
