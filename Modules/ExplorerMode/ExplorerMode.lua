--[[ Carpenter - Explorer Mode ]]
-- Decides when to fade or restore, and wires events, Edit Mode, and the feature.

local _, ns = ...
ns = ns or {}
ns.Private = ns.Private or {}

local Internal = ns.Private.ExplorerModeInternal
local S = Internal.State
local ACTION_BUTTON_REFRESH_THROTTLE_SECONDS = Internal.ACTION_BUTTON_REFRESH_THROTTLE_SECONDS
local EXPLORING_ALPHA = Internal.EXPLORING_ALPHA
local FEATURE_KEY = Internal.FEATURE_KEY
local FADE_OUT_DELAY_SECONDS = Internal.FADE_OUT_DELAY_SECONDS
local FADE_OUT_SECONDS = Internal.FADE_OUT_SECONDS
local HIDDEN_HEALTH_SETTLE_SECONDS = Internal.HIDDEN_HEALTH_SETTLE_SECONDS
local HOVER_FADE_IN_SECONDS = Internal.HOVER_FADE_IN_SECONDS
local VISIBLE_ALPHA = Internal.VISIBLE_ALPHA
local actionBarRefreshEvents = Internal.actionBarRefreshEvents
local registeredEvents = Internal.registeredEvents
local registeredUnitEvents = Internal.registeredUnitEvents
local IsEditModeSupportedClient = Internal.IsEditModeSupportedClient
local IsEnabled = Internal.IsEnabled
local IsGameEditModeActive = Internal.IsGameEditModeActive
local IsCombatRevealed = Internal.IsCombatRevealed
local IsFadedFight = Internal.IsFadedFight
local IsHurtRevealed = Internal.IsHurtRevealed
local IsInCombat = Internal.IsInCombat
local IsPlayerHealthSecret = Internal.IsPlayerHealthSecret
local SafeSetAlpha = Internal.SafeSetAlpha
local StaysFadedInCombat = Internal.StaysFadedInCombat
local HookActionButtonOverlayFunctions = Internal.HookActionButtonOverlayFunctions
local RestoreActionButtonCooldownDrawStates = Internal.RestoreActionButtonCooldownDrawStates
local ApplyTargetAlpha = Internal.ApplyTargetAlpha
local FadeActionButtonVisuals = Internal.FadeActionButtonVisuals
local RefreshExplorerTargets = Internal.RefreshExplorerTargets
local fadeDriver = Internal.fadeDriver
local hoverDriver = Internal.hoverDriver

local frame = CreateFrame("Frame")
local actionBarFrame = CreateFrame("Frame")
local actionButtonRefreshQueued = false
local lastActionButtonRefreshAt = 0
local editModeCallbacksRegistered = false
local editModeHooksInstalled = false

local function CancelScheduledRefresh()
    if Carpenter and Carpenter.Deferred then
        Carpenter.Deferred["ExplorerMode:refresh"] = nil
    end
end

local function CancelScheduledActionButtonRefresh()
    actionButtonRefreshQueued = false
    if Carpenter and Carpenter.Deferred then
        Carpenter.Deferred["ExplorerMode:actionButtons"] = nil
        Carpenter.Deferred["ExplorerMode:actionButtonsVerify"] = nil
    end
end

local function CancelScheduledFadeOut()
    if Carpenter and Carpenter.Deferred then
        Carpenter.Deferred["ExplorerMode:fadeOut"] = nil
    end
end

local function RestoreVisible(duration, forceApply)
    CancelScheduledRefresh()
    CancelScheduledActionButtonRefresh()
    CancelScheduledFadeOut()
    S.activeFades = {}
    fadeDriver:Hide()
    hoverDriver:Hide()
    S.hoverFadeOutAt = {}
    S.hudState = "revealed"

    if forceApply or not IsInCombat() then
        ApplyTargetAlpha(VISIBLE_ALPHA, duration or 0)
    end
end

local function RestoreManagedFrames()
    CancelScheduledRefresh()
    CancelScheduledActionButtonRefresh()
    CancelScheduledFadeOut()
    S.activeFades = {}
    fadeDriver:Hide()
    hoverDriver:Hide()

    for object, originalAlpha in pairs(S.managedAlphas) do
        SafeSetAlpha(object, originalAlpha or VISIBLE_ALPHA)
    end
    RestoreActionButtonCooldownDrawStates()
    S.managedFrames = {}
    S.managedAlphas = {}
    S.frameTargets = {}
    S.trackingBarHoverSources = setmetatable({}, { __mode = "k" })
    S.hoverFadeOutAt = {}
    S.actionButtonTargetAlpha = nil
    S.hudState = "idle"
end

local function ScheduleRefresh()
    local callback = function()
        if IsEnabled() and S.hudState == "faded" and not IsCombatRevealed() and not IsHurtRevealed() and not IsGameEditModeActive() then
            RefreshExplorerTargets()
        end
    end

    Carpenter:Defer("ExplorerMode:refresh", FADE_OUT_SECONDS + 0.2, callback)
end

local function ShouldRefreshActionButtons()
    if not (IsEnabled() and S.hudState == "faded" and not IsCombatRevealed() and not IsHurtRevealed() and not IsGameEditModeActive()) then
        return false
    end

    return true
end

local function ShouldQueueActionButtonRefresh()
    return IsEnabled() and S.hudState == "faded" and not IsCombatRevealed() and not IsGameEditModeActive()
end

local function RunActionButtonRefresh()
    actionButtonRefreshQueued = false
    lastActionButtonRefreshAt = GetTime and GetTime() or 0

    if not ShouldRefreshActionButtons() then
        return
    end

    local targetAlpha = S.actionButtonTargetAlpha or EXPLORING_ALPHA
    FadeActionButtonVisuals(targetAlpha, 0, true)

    local callback = function()
        if ShouldRefreshActionButtons() then
            FadeActionButtonVisuals(S.actionButtonTargetAlpha or targetAlpha, 0, true)
        end
    end

    Carpenter:Defer("ExplorerMode:actionButtonsVerify", 0.05, callback)
end

local function ScheduleActionButtonRefresh()
    if not ShouldQueueActionButtonRefresh() or actionButtonRefreshQueued then
        return
    end

    local now = GetTime and GetTime() or 0
    local elapsedSinceRefresh = now - (lastActionButtonRefreshAt or 0)
    local delay = math.max(0, ACTION_BUTTON_REFRESH_THROTTLE_SECONDS - elapsedSinceRefresh)

    actionButtonRefreshQueued = true

    if delay <= 0 then
        RunActionButtonRefresh()
        return
    end

    Carpenter:Defer("ExplorerMode:actionButtons", delay, RunActionButtonRefresh)
end

local function FadeOutForExploration()
    if not IsEnabled() or IsCombatRevealed() then
        return
    end
    if IsGameEditModeActive() then
        RestoreVisible(0, true)
        return
    end
    if IsHurtRevealed() then
        RestoreVisible(HOVER_FADE_IN_SECONDS)
        return
    end

    S.hudState = "faded"
    ApplyTargetAlpha(EXPLORING_ALPHA, FADE_OUT_SECONDS)
    hoverDriver:Show()
    ScheduleRefresh()
end

local function ScheduleFadeOut()
    CancelScheduledFadeOut()
    local delay = FADE_OUT_DELAY_SECONDS
    if IsPlayerHealthSecret() and not StaysFadedInCombat() then
        delay = HIDDEN_HEALTH_SETTLE_SECONDS
    end

    Carpenter:Defer("ExplorerMode:fadeOut", delay, FadeOutForExploration)
end

local function ApplyExplorerMode(forceVisible)
    if not IsEnabled() then
        RestoreManagedFrames()
        return
    end

    if forceVisible then
        RestoreVisible(0, true)
        return
    end

    if IsCombatRevealed() then
        RestoreVisible(0)
    elseif IsGameEditModeActive() then
        RestoreVisible(0, true)
    elseif IsHurtRevealed() then
        RestoreVisible(HOVER_FADE_IN_SECONDS)
    elseif S.hudState == "faded" then
        RefreshExplorerTargets()
        hoverDriver:Show()
        ScheduleRefresh()
    elseif IsFadedFight() then
        -- A fight that keeps the HUD faded fades it at once.
        CancelScheduledFadeOut()
        FadeOutForExploration()
    else
        ScheduleFadeOut()
    end
end

frame:SetScript("OnEvent", function(_, event, unit)
    if (event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE") and unit ~= "player" then
        return
    end
    if event == "UNIT_HEALTH" or event == "UNIT_HEALTH_FREQUENT" or event == "UNIT_MAXHEALTH" then
        -- With Stay Faded in Combat, missing health never brings the HUD back.
        if unit ~= "player" or StaysFadedInCombat() then
            return
        end
        if IsEnabled() and IsPlayerHealthSecret() and not IsInCombat() and not IsGameEditModeActive() then
            -- Hidden health could have dropped, so show the HUD and only fade
            -- again once regen stops changing it.
            RestoreVisible(HOVER_FADE_IN_SECONDS)
            ScheduleFadeOut()
            return
        end
    end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        HookActionButtonOverlayFunctions()
    end
    ApplyExplorerMode(event == "PLAYER_REGEN_DISABLED" and not IsFadedFight())
end)

actionBarFrame:SetScript("OnEvent", function()
    ScheduleActionButtonRefresh()
end)

local function OnEditModeEnter()
    if IsEnabled() then
        RestoreVisible(0, true)
    end
end

local function OnEditModeExit()
    if IsEnabled() then
        ApplyExplorerMode()
    end
end

local function RegisterEditModeCallbacks()
    if not IsEditModeSupportedClient() then
        return
    end

    if not editModeCallbacksRegistered and EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Enter", OnEditModeEnter, frame)
        EventRegistry:RegisterCallback("EditMode.Exit", OnEditModeExit, frame)
        editModeCallbacksRegistered = true
    end

    if not editModeHooksInstalled and _G.EditModeManagerFrame then
        local editMode = _G.EditModeManagerFrame
        Carpenter:SafeHook(editMode, "EnterEditMode", OnEditModeEnter)
        Carpenter:SafeHook(editMode, "ExitEditMode", OnEditModeExit)
        editModeHooksInstalled = true
    end
end

local feature = {}

function feature:Enable()
    for _, event in ipairs(registeredEvents) do
        Carpenter:SafeRegisterEvent(frame, event)
    end
    for event in pairs(actionBarRefreshEvents) do
        Carpenter:SafeRegisterEvent(actionBarFrame, event)
    end
    for _, event in ipairs(registeredUnitEvents) do
        Carpenter:SafeRegisterUnitEvent(frame, event, "player")
    end
    HookActionButtonOverlayFunctions()
    RegisterEditModeCallbacks()
    ApplyExplorerMode()
end

function feature:Disable()
    frame:UnregisterAllEvents()
    actionBarFrame:UnregisterAllEvents()
    RestoreManagedFrames()
end

if Carpenter and Carpenter.RegisterFeature then
    Carpenter:RegisterFeature("explorerModeEnabled", feature)
end

-- Bindings.xml calls this. A key press should answer right away, so unlike the
-- checkbox it skips the wait for hidden health to settle. If health does change,
-- the HUD comes back as usual.
function Carpenter_ToggleExplorerMode()
    Carpenter:ToggleOption(FEATURE_KEY)
    CancelScheduledFadeOut()
    FadeOutForExploration()
end

-- The Stay Faded in Combat checkbox applies at once, also mid-fight.
local ExplorerMode = ns.Private.ExplorerMode
if ExplorerMode then
    function ExplorerMode.Refresh()
        if IsEnabled() then
            ApplyExplorerMode(IsCombatRevealed())
        end
    end
end

Internal.RestoreVisible = RestoreVisible
