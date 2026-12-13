--[[ Carpenter - SmartMacros ]]
-- Schedules consumable macro refreshes; scanner and builder logic lives in helper modules.

local _, ns = ...
local addonFrame = CreateFrame("Frame")

local Data = ns and ns.Private and ns.Private.SmartMacroData or {}
local Scanner = ns and ns.Private and ns.Private.SmartMacroScanner or {}
local Builder = ns and ns.Private and ns.Private.SmartMacroBuilder or {}

local function IsEnabled()
    return Carpenter and Carpenter:IsEnabled("smartMacrosEnabled")
end

local function UsesClassicMacros()
    return Data.UsesClassicMacros and Data.UsesClassicMacros()
end

local function GetActiveItems()
    return Data.GetActiveItems and Data.GetActiveItems() or {}
end

local lastBagFingerprint

-- The last item each macro used, per character and kept across sessions in
-- CarpenterDB.smartMacroLastItems[character GUID]. Once it runs out, the macro
-- keeps that item grayed out instead of switching to the default one.
local sessionLastItemIDs = {}

local function GetLastItemIDs()
    local guid = UnitGUID and UnitGUID("player")
    if type(CarpenterDB) ~= "table" or type(guid) ~= "string" then
        return sessionLastItemIDs
    end
    if type(CarpenterDB.smartMacroLastItems) ~= "table" then
        CarpenterDB.smartMacroLastItems = {}
    end
    local lastItemIDs = CarpenterDB.smartMacroLastItems[guid]
    if type(lastItemIDs) ~= "table" then
        lastItemIDs = {}
        CarpenterDB.smartMacroLastItems[guid] = lastItemIDs
    end
    return lastItemIDs
end

local function GetFallbackItem(key)
    local itemID = GetLastItemIDs()[key]
    -- An Arathi Basin ration from the last battleground doesn't work out here.
    if itemID and Data.IsUsableHere and not Data.IsUsableHere(itemID) then
        itemID = nil
    end
    itemID = itemID or (Data.FallbackItemIDs and Data.FallbackItemIDs[key])
    if not itemID then return nil end
    -- Item IDs work in macros even for items that aren't in the bags or cached.
    return { itemID = itemID, name = "item:" .. itemID }
end

local function RememberItem(key, item)
    if item and item.itemID then
        GetLastItemIDs()[key] = item.itemID
    end
end

local UpdateAfterCombat

local function ProcessUpdate(forceRescan)
    if not IsEnabled() then return end
    if InCombatLockdown() then
        Carpenter:AfterCombat("SmartMacros", UpdateAfterCombat)
        return
    end

    local bagFingerprint = Scanner.GetBagFingerprint and Scanner.GetBagFingerprint() or ""
    if not forceRescan and bagFingerprint == lastBagFingerprint then
        return
    end
    lastBagFingerprint = bagFingerprint

    local bestItems, needsItemInfoRetry = {}, false
    if Scanner.GetBestItems then
        bestItems, needsItemInfoRetry = Scanner.GetBestItems()
    end

    for key, config in pairs(GetActiveItems()) do
        local best = bestItems[key]
        local body
        if key == "Pot" and Builder.BuildHealthMacroBody then
            -- The health macro shows the healthstone first, then the potion.
            local healthstone = bestItems.Healthstone
            RememberItem(key, healthstone or best)
            if not healthstone and not best then
                best = GetFallbackItem(key)
            end
            body = Builder.BuildHealthMacroBody(best, healthstone)
        else
            RememberItem(key, best)
            body = Builder.BuildMacroBody and Builder.BuildMacroBody(best or GetFallbackItem(key)) or "#showtooltip\n"
        end

        if Builder.UpdateMacro then
            Builder.UpdateMacro(config.name, body, true)
            if config.legacyName then
                Builder.UpdateMacro(config.legacyName, body, false)
            end
        end
    end

    if not UsesClassicMacros() and Builder.DeleteMacroByName and Data.Items then
        Builder.DeleteMacroByName(Data.Items.Band.name)
        Builder.DeleteMacroByName(Data.Items.Band.legacyName)
    end

    if needsItemInfoRetry then
        addonFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    else
        addonFrame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    end
end

local isDirty = false
local forceNextUpdate = false
local updateScheduled = false
local lastUpdateTime = 0

local function RunScheduledUpdate()
    updateScheduled = false
    if not isDirty then return end
    if not IsEnabled() then
        isDirty = false
        return
    end
    if InCombatLockdown() then
        Carpenter:AfterCombat("SmartMacros", UpdateAfterCombat)
        return
    end

    local now = GetTime and GetTime() or 0
    if lastUpdateTime > 0 and now - lastUpdateTime < 2 then
        updateScheduled = true
        Carpenter:Defer("SmartMacros:update", 2 - (now - lastUpdateTime), RunScheduledUpdate)
        return
    end

    isDirty = false
    local forceRescan = forceNextUpdate
    forceNextUpdate = false
    lastUpdateTime = now
    if Carpenter and Carpenter.Profile then
        Carpenter:Profile("SmartMacros:ProcessUpdate", ProcessUpdate, forceRescan)
    else
        ProcessUpdate(forceRescan)
    end
end

local function MarkDirty(delay, forceRescan)
    if not IsEnabled() then return end
    isDirty = true
    forceNextUpdate = forceNextUpdate or forceRescan
    if updateScheduled then return end
    updateScheduled = true
    Carpenter:Defer("SmartMacros:update", delay or 0.75, RunScheduledUpdate)
end

-- Macros can't be edited in combat; this catches up once it ends.
function UpdateAfterCombat()
    MarkDirty(0.25)
end

addonFrame:SetScript("OnEvent", function(self, event, unit)
    if event == "PLAYER_ENTERING_WORLD" then
        MarkDirty(1.5, true)
    elseif event == "BAG_UPDATE" then
        MarkDirty(0.75, true)
    elseif event == "BAG_UPDATE_DELAYED" then
        MarkDirty(1.0)
    elseif event == "BAG_UPDATE_COOLDOWN" then
        MarkDirty(0.5, true)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- A new item's data arrived: it can go into the macros now.
        self:UnregisterEvent(event)
        MarkDirty(0.5, true)
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        MarkDirty(0.5, true)
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        -- Zone-only items (battleground rations) start or stop counting.
        MarkDirty(1.0, true)
    else
        -- Talents or the group role changed: Well Fed may want other stats.
        MarkDirty(1.0, true)
    end
end)

local ROLE_EVENTS = {
    "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_ROLES_ASSIGNED",
}

ns.UpdateSmartMacros = function()
    MarkDirty(0.25, true)
end

local feature = {}

function feature:Enable()
    addonFrame:RegisterEvent("BAG_UPDATE")
    addonFrame:RegisterEvent("BAG_UPDATE_DELAYED")
    addonFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
    addonFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    addonFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    addonFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    for _, event in ipairs(ROLE_EVENTS) do
        Carpenter:SafeRegisterEvent(addonFrame, event)
    end
    MarkDirty(1.5, true)
end

function feature:Disable()
    addonFrame:UnregisterAllEvents()
    Carpenter:CancelAfterCombat("SmartMacros")
    isDirty = false
    updateScheduled = false
    forceNextUpdate = false
end

if Carpenter and Carpenter.RegisterFeature then
    Carpenter:RegisterFeature("smartMacrosEnabled", feature)
end


SLASH_CARPENTERSMARTMACROS1 = "/cpmacros"
SlashCmdList["CARPENTERSMARTMACROS"] = function()
    if Scanner.GetBestItems then
        Scanner.GetBestItems(true)
    end
end
