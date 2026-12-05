#!/usr/bin/env lua
-- Pins Explorer Mode's fading behavior: fade out after the delay, hover
-- reveal, combat and Edit Mode restores, hidden-health waiting, Stay Faded in
-- Combat, and restoring original alphas when turned off. Drives the module through events, timers,
-- and OnUpdate only, so it holds across internal restructuring.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then
    repo = repo:sub(1, -2)
end

local unpackValues = table.unpack or unpack

local failures = {}
local function check(condition, message)
    if not condition then failures[#failures + 1] = message end
end

-- =========================
-- Game stubs
-- =========================
local now = 0
local inCombat = false
-- The player's combat flag, set just before the lockdown starts.
local fighting = false
local healthSecret = false
local playerHealth = 100
local mouseOver = {}
local cursorX = 0
local editModeActive = false
local createdFrames = {}
local timers = {}

function GetTime() return now end
function InCombatLockdown() return inCombat end
function UnitAffectingCombat(unit) return unit == "player" and fighting end
function UnitHealth()
    if healthSecret then error("secret health") end
    return playerHealth
end
function UnitHealthMax()
    if healthSecret then error("secret health") end
    return 100
end
function MouseIsOver(frameObject) return mouseOver[frameObject] == true end
function GetCursorPosition() return cursorX, 0 end
function hooksecurefunc() end

local function NewFrame(name, parent)
    local frameObject = {
        name = name, parent = parent, alpha = 1, shown = true,
        children = {}, regions = {}, scripts = {}, events = {},
    }
    function frameObject:GetName() return self.name end
    function frameObject:GetParent() return self.parent end
    function frameObject:SetAlpha(alpha) self.alpha = alpha end
    function frameObject:GetAlpha() return self.alpha end
    function frameObject:IsShown() return self.shown end
    function frameObject:Show() self.shown = true end
    function frameObject:Hide() self.shown = false end
    function frameObject:IsForbidden() return false end
    function frameObject:SetScript(script, handler) self.scripts[script] = handler end
    function frameObject:GetScript(script) return self.scripts[script] end
    function frameObject:HookScript() end
    function frameObject:RegisterEvent(event) self.events[event] = true end
    function frameObject:RegisterUnitEvent(event) self.events[event] = true end
    function frameObject:UnregisterEvent(event) self.events[event] = nil end
    function frameObject:UnregisterAllEvents() self.events = {} end
    function frameObject:GetRegions() return unpackValues(self.regions) end
    function frameObject:GetChildren() return unpackValues(self.children) end
    function frameObject:GetNumChildren() return #self.children end
    if parent then parent.children[#parent.children + 1] = frameObject end
    if name then _G[name] = frameObject end
    return frameObject
end

function CreateFrame(_, name, parent)
    local frameObject = NewFrame(name, parent)
    createdFrames[#createdFrames + 1] = frameObject
    return frameObject
end

UIParent = NewFrame("UIParent")
UIParent.GetEffectiveScale = function() return 1 end

local function NewCooldown(name, parent)
    local cooldown = NewFrame(name, parent)
    cooldown.draw = { SetDrawSwipe = true, SetDrawBling = true, SetDrawEdge = true }
    function cooldown:SetCooldown() end
    function cooldown:GetDrawSwipe() return self.draw.SetDrawSwipe end
    function cooldown:SetDrawSwipe(value) self.draw.SetDrawSwipe = value end
    function cooldown:GetDrawBling() return self.draw.SetDrawBling end
    function cooldown:SetDrawBling(value) self.draw.SetDrawBling = value end
    function cooldown:GetDrawEdge() return self.draw.SetDrawEdge end
    function cooldown:SetDrawEdge(value) self.draw.SetDrawEdge = value end
    return cooldown
end

local playerFrame = NewFrame("PlayerFrame", UIParent)
local playerTexture = { alpha = 1, SetAlpha = function(self, a) self.alpha = a end, GetAlpha = function(self) return self.alpha end }
playerFrame.regions = { playerTexture }
local targetFrame = NewFrame("TargetFrame", UIParent)
targetFrame.alpha = 0.8
-- An aura button as AuraContainer makes them on Retail and Forever: it
-- refuses addons while auras are secret, as in a fight, though IsForbidden
-- stays false.
local buffFrame = NewFrame("BuffFrame", UIParent)
local auraButton = NewFrame(nil, buffFrame)
local auraIcon = { alpha = 1, SetAlpha = function(self, a) self.alpha = a end, GetAlpha = function(self) return self.alpha end }
auraButton.regions = { auraIcon }
for _, method in ipairs({ "GetRegions", "GetChildren", "GetNumChildren", "SetAlpha", "GetAlpha" }) do
    local original = auraButton[method]
    auraButton[method] = function(self, ...)
        if fighting then error("Attempt to access forbidden object from code tainted by an AddOn") end
        return original(self, ...)
    end
end
function auraButton:CanBeAccessedInContext() return not fighting end
function auraButton:HasAccessConstraints() return true end
local mainMenuBar = NewFrame("MainMenuBar", UIParent)
local actionButton = NewFrame("ActionButton1", mainMenuBar)
local cooldown = NewCooldown("ActionButton1Cooldown", actionButton)
actionButton.cooldown = cooldown
Minimap = NewFrame("Minimap", UIParent)

EditModeManagerFrame = { IsEditModeActive = function() return editModeActive end }

CarpenterDB = { explorerModeEnabled = true, explorerModeChatWindowRepairVersion = 1 }
local feature
Carpenter = {
    Client = { isTBC = true, isClassic = true },
    Deferred = {},
    IsEnabled = function(_, key) return CarpenterDB[key] == true end,
    ToggleOption = function(_, key)
        CarpenterDB[key] = CarpenterDB[key] ~= true
        if CarpenterDB[key] then feature:Enable() else feature:Disable() end
    end,
    Defer = function(self, key, delay, callback) self.Deferred[key] = { at = now + delay, callback = callback } end,
    After = function(_, delay, callback) timers[#timers + 1] = { at = now + delay, callback = callback } end,
    SafeRegisterEvent = function(_, frameObject, event) frameObject:RegisterEvent(event) return true end,
    SafeRegisterUnitEvent = function(_, frameObject, event) frameObject:RegisterUnitEvent(event) return true end,
    RegisterFeature = function(_, key, registered)
        assert(key == "explorerModeEnabled", "unexpected feature key " .. tostring(key))
        feature = registered
    end,
}

local ns = { Private = {} }
local function Load(path)
    Carpenter = dofile(repo .. "/tools/fixtures/fixture-carpenter.lua")(Carpenter)
    assert(loadfile(repo .. "/" .. path))("Carpenter", ns)
end

-- Load Explorer Mode the way the TOCs do: the module file or its folder.
local function LoadExplorerMode()
    local toc = io.open(repo .. "/Carpenter_TBC.toc"):read("*a")
    for line in toc:gmatch("[^\r\n]+") do
        local path = line:gsub("\\", "/")
        if path:find("ExplorerMode", 1, true) and path:match("%.lua$") then
            Load(path)
        end
    end
end
LoadExplorerMode()
assert(feature, "Explorer Mode should register its feature")
local ExplorerMode = ns.Private.ExplorerMode

-- =========================
-- Drivers
-- =========================
local function RunDue()
    local due = {}
    for key, entry in pairs(Carpenter.Deferred) do
        if entry.at <= now then due[#due + 1] = key end
    end
    for _, key in ipairs(due) do
        local entry = Carpenter.Deferred[key]
        if entry and entry.at <= now then
            Carpenter.Deferred[key] = nil
            entry.callback()
        end
    end
    local pending = timers
    timers = {}
    for _, timer in ipairs(pending) do
        if timer.at <= now then timer.callback() else timers[#timers + 1] = timer end
    end
end

local function Tick(seconds)
    local step = 0.05
    local steps = math.floor(seconds / step + 0.5)
    for _ = 1, steps do
        now = now + step
        cursorX = cursorX + 1
        RunDue()
        for _, frameObject in ipairs(createdFrames) do
            local onUpdate = frameObject.scripts.OnUpdate
            if onUpdate and frameObject.shown then
                onUpdate(frameObject, step)
            end
        end
    end
end

local function Fire(event, unit)
    for _, frameObject in ipairs(createdFrames) do
        if frameObject.events[event] and frameObject.scripts.OnEvent then
            frameObject.scripts.OnEvent(frameObject, event, unit)
        end
    end
end

local function Faded(frameObject) return frameObject.alpha < 0.01 end
local function Visible(frameObject) return frameObject.alpha > 0.99 end

-- =========================
-- Scenarios
-- =========================

-- 1. Turning it on fades the HUD out after the delay; the minimap stays.
feature:Enable()
Tick(0.5)
check(Visible(playerFrame), "HUD should stay visible during the fade-out delay")
check(not ExplorerMode.IsHUDRevealed(), "the HUD left up after login should not count as revealed")
Tick(5)
check(Faded(playerFrame) and Faded(targetFrame) and playerTexture.alpha < 0.01, "unit frames should fade out")
check(Faded(actionButton), "action buttons should fade out")
check(cooldown.draw.SetDrawSwipe == false, "cooldown swipes should hide while faded on Classic")
check(Visible(Minimap), "the minimap should never fade")
check(Faded(buffFrame) and Visible(auraButton) and auraIcon.alpha > 0.99, "aura buttons should fade through their parent, not on their own")
check(ExplorerMode.IsFaded(), "IsFaded should report the faded state")
check(not ExplorerMode.IsHUDRevealed(), "a faded HUD should not count as revealed")

-- 2. Hovering a frame brings it back, and it fades again after leaving.
mouseOver[playerFrame] = true
Tick(1)
check(Visible(playerFrame), "hovering should reveal the frame")
check(Faded(targetFrame), "hovering one frame should not reveal others")
mouseOver[playerFrame] = nil
Tick(3)
check(Faded(playerFrame), "the frame should fade again after the mouse leaves")

-- 3. Hovering an action button reveals the action bar cluster.
mouseOver[actionButton] = true
Tick(1)
check(Visible(actionButton), "hovering an action button should reveal the action bar")
check(cooldown.draw.SetDrawSwipe == true, "revealed buttons should show cooldown swipes again")
mouseOver[actionButton] = nil
Tick(3)
check(Faded(actionButton), "the action bar should fade again after the mouse leaves")

-- 4. Entering combat restores everything at once; leaving fades again.
inCombat = true
Fire("PLAYER_REGEN_DISABLED")
check(Visible(playerFrame) and Visible(actionButton), "combat should restore the HUD immediately")
check(cooldown.draw.SetDrawSwipe == true, "combat should restore cooldown swipes")
check(not ExplorerMode.IsFaded(), "combat should clear the faded state")
check(ExplorerMode.IsHUDRevealed(), "combat should report the HUD as revealed")
inCombat = false
Fire("PLAYER_REGEN_ENABLED")
Tick(0.5)
check(ExplorerMode.IsHUDRevealed(), "the HUD should stay revealed until it fades after combat")
Tick(5.5)
check(Faded(playerFrame), "leaving combat should fade the HUD again")
check(not ExplorerMode.IsHUDRevealed(), "fading after combat should end the reveal")

-- 4b. Missing health brings the HUD back until it is full again.
playerHealth = 60
Fire("UNIT_HEALTH", "player")
Tick(1)
check(Visible(playerFrame), "missing health should bring the HUD back")
check(ExplorerMode.IsHUDRevealed(), "missing health should report the HUD as revealed")
playerHealth = 100
Fire("UNIT_HEALTH", "player")
Tick(6)
check(Faded(playerFrame), "full health should fade the HUD again")
check(not ExplorerMode.IsHUDRevealed(), "full health should end the reveal")

-- 5. Edit Mode while faded restores the HUD.
editModeActive = true
local ok, err = pcall(Tick, 1)
check(ok, "hover driver errored in Edit Mode: " .. tostring(err))
check(Visible(playerFrame), "Edit Mode should restore the HUD")
editModeActive = false
Fire("PLAYER_TARGET_CHANGED")
Tick(6)
check(Faded(playerFrame), "leaving Edit Mode should fade the HUD again")

-- 6. Hidden health (Retail and Forever) waits for health to settle.
Carpenter.Client = { isMainline = true, isForever = true }
healthSecret = true
inCombat = true
Fire("PLAYER_REGEN_DISABLED")
inCombat = false
Fire("PLAYER_REGEN_ENABLED")
Tick(3)
check(Visible(playerFrame), "hidden health should hold the fade until health settles")
Tick(5)
check(Faded(playerFrame), "hidden health should fade once health has settled")
Fire("UNIT_HEALTH", "player")
Tick(1)
check(Visible(playerFrame), "a hidden health change should bring the HUD back")
check(ExplorerMode.IsHUDRevealed(), "a hidden health change should report the HUD as revealed")
Tick(7)
check(Faded(playerFrame), "the HUD should fade again after hidden health settles")

-- 7. Turning it off restores every frame's original alpha.
CarpenterDB.explorerModeEnabled = false
feature:Disable()
check(Visible(playerFrame) and playerTexture.alpha > 0.99, "turning off should restore the player frame")
check(math.abs(targetFrame.alpha - 0.8) < 0.001, "turning off should restore the original alpha")
check(Visible(actionButton), "turning off should restore action buttons")
check(not ExplorerMode.IsFaded(), "turning off should clear the faded state")
check(not ExplorerMode.IsHUDRevealed(), "turning off should clear the reveal")

-- 8. The keybinding turns it on without waiting for hidden health to settle,
-- and a health change still brings the HUD back.
Carpenter_ToggleExplorerMode()
check(CarpenterDB.explorerModeEnabled == true, "the key should turn Explorer Mode on")
check(not Carpenter.Deferred["ExplorerMode:fadeOut"], "the key should not leave a delayed fade behind")
Tick(3)
check(Faded(playerFrame), "the key should fade the HUD without waiting for hidden health")
Fire("UNIT_HEALTH", "player")
Tick(1)
check(Visible(playerFrame), "a hidden health change should still bring the HUD back after the key")
Tick(7)
check(Faded(playerFrame), "the HUD should fade again once hidden health settles after the key")

-- 8b. Pressing it again restores the HUD at once.
Carpenter_ToggleExplorerMode()
check(CarpenterDB.explorerModeEnabled == false, "the key should turn Explorer Mode off")
check(Visible(playerFrame) and Visible(actionButton), "the key should restore the HUD at once")

-- 8c. It won't fade the HUD in combat, but fades it once combat ends.
inCombat = true
Carpenter_ToggleExplorerMode()
Tick(3)
check(CarpenterDB.explorerModeEnabled == true, "the key should turn Explorer Mode on in combat")
check(Visible(playerFrame), "the key should not fade the HUD in combat")
inCombat = false
Fire("PLAYER_REGEN_ENABLED")
Tick(8)
check(Faded(playerFrame), "the HUD should fade once combat ends after the key")

-- 8d. Turning it off in combat stays off after combat.
inCombat = true
Fire("PLAYER_REGEN_DISABLED")
Carpenter_ToggleExplorerMode()
check(Visible(playerFrame), "the key should leave the HUD up when turned off in combat")
inCombat = false
Fire("PLAYER_REGEN_ENABLED")
Tick(8)
check(Visible(playerFrame), "the HUD should stay up after combat once the key turned it off")

-- 8e. It won't fade the HUD while the player is known to be hurt.
healthSecret = false
playerHealth = 60
Carpenter_ToggleExplorerMode()
Tick(3)
check(Visible(playerFrame), "the key should not fade the HUD while hurt")
playerHealth = 100
Fire("UNIT_HEALTH", "player")
Tick(5)
check(Faded(playerFrame), "the HUD should fade once health is full after the key")
Carpenter_ToggleExplorerMode()

-- 9. Stay Faded in Combat keeps the HUD faded through a fight, also when
-- PLAYER_REGEN_DISABLED fires before the lockdown starts. Missing health
-- doesn't bring it back; hovering still does.
CarpenterDB.explorerModeCombatFadeEnabled = true
Carpenter_ToggleExplorerMode()
Tick(4)
check(Faded(playerFrame), "the HUD should fade before the fight")
fighting = true
Fire("PLAYER_REGEN_DISABLED")
check(Faded(playerFrame) and Faded(actionButton), "a fight should keep the HUD faded")
check(not ExplorerMode.IsHUDRevealed(), "a fight that keeps the HUD faded should not count as revealed")
inCombat = true
playerHealth = 40
Fire("UNIT_HEALTH", "player")
local refreshed, refreshError = pcall(function()
    Fire("PLAYER_TARGET_CHANGED")
    Tick(2)
end)
check(refreshed, "refreshing in a fight should leave locked aura buttons alone: " .. tostring(refreshError))
check(Faded(playerFrame), "health lost in a fight should not bring the HUD back")
mouseOver[buffFrame] = true
Tick(1)
check(Visible(buffFrame) and Visible(auraButton), "hovering the buffs in a fight should show them")
mouseOver[buffFrame] = nil
Tick(3)
check(Faded(buffFrame), "the buffs should fade again after hovering them in a fight")
mouseOver[playerFrame] = true
Tick(1)
check(Visible(playerFrame), "hovering should show a frame in a fight")
mouseOver[playerFrame] = nil
Tick(3)
check(Faded(playerFrame), "a frame should fade again after hovering it in a fight")
mouseOver[actionButton] = true
Tick(1)
check(Visible(actionButton), "hovering an action button should show the action bar in a fight")
mouseOver[actionButton] = nil
Tick(3)
check(Faded(actionButton), "the action bar should fade again after hovering it in a fight")

-- 9b. Missing health doesn't bring the HUD back after the fight either.
inCombat = false
fighting = false
Fire("PLAYER_REGEN_ENABLED")
Tick(3)
check(Faded(playerFrame) and Faded(actionButton), "missing health should not bring the HUD back after the fight")
check(not ExplorerMode.IsHUDRevealed(), "missing health after the fight should not count as revealed")
playerHealth = 70
Fire("UNIT_HEALTH", "player")
Tick(3)
check(Faded(playerFrame), "health changes after the fight should keep the HUD faded")

-- 9c. Hidden health (Retail and Forever) doesn't hold the HUD up either: a
-- health change keeps it faded, and turning on fades without the wait.
healthSecret = true
Fire("UNIT_HEALTH", "player")
Tick(1)
check(Faded(playerFrame), "a hidden health change should keep the HUD faded")
CarpenterDB.explorerModeEnabled = false
feature:Disable()
check(Visible(playerFrame), "turning off should restore the HUD")
CarpenterDB.explorerModeEnabled = true
feature:Enable()
Tick(4)
check(Faded(playerFrame), "turning on should fade without waiting for hidden health to settle")
healthSecret = false

-- 9d. Turning the option on while missing health holds the HUD up fades it.
CarpenterDB.explorerModeCombatFadeEnabled = false
ExplorerMode.Refresh()
Tick(1)
check(Visible(playerFrame), "missing health should bring the HUD back without the option")
CarpenterDB.explorerModeCombatFadeEnabled = true
ExplorerMode.Refresh()
Tick(4)
check(Faded(playerFrame) and Faded(actionButton), "turning the option on should fade a HUD that missing health held up")

-- 9e. Turning the option off mid-fight brings the HUD back at once, and
-- turning it on again fades it.
fighting = true
Fire("PLAYER_REGEN_DISABLED")
inCombat = true
Tick(1)
check(Faded(playerFrame), "the HUD should stay faded as the next fight starts")
CarpenterDB.explorerModeCombatFadeEnabled = false
ExplorerMode.Refresh()
check(Visible(playerFrame) and Visible(actionButton), "turning the option off mid-fight should bring the HUD back")
check(ExplorerMode.IsHUDRevealed(), "turning the option off mid-fight should report the HUD as revealed")
CarpenterDB.explorerModeCombatFadeEnabled = true
ExplorerMode.Refresh()
Tick(4)
check(Faded(playerFrame), "turning the option on mid-fight should fade the HUD")
inCombat = false
fighting = false
playerHealth = 100
Fire("PLAYER_REGEN_ENABLED")
Tick(6)
check(Faded(playerFrame), "the HUD should stay faded after the fight at full health")

-- 9f. Without the option, a fight brings the HUD back before the lockdown starts.
CarpenterDB.explorerModeCombatFadeEnabled = false
fighting = true
Fire("PLAYER_REGEN_DISABLED")
check(Visible(playerFrame) and Visible(actionButton), "a fight should bring the HUD back without the option")
inCombat = true
Tick(2)
check(Visible(playerFrame), "the HUD should stay up through the fight without the option")
inCombat = false
fighting = false
Fire("PLAYER_REGEN_ENABLED")
Tick(6)
check(Faded(playerFrame), "the HUD should fade after the fight without the option")
Carpenter_ToggleExplorerMode()

if #failures > 0 then
    io.stderr:write(table.concat(failures, "\n") .. "\n")
    os.exit(1)
end

print("explorer mode fixtures passed")
