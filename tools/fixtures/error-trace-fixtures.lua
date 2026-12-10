#!/usr/bin/env lua
-- Offline fixture checks for the blocked action log.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end
local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "error-trace")
local assertEqual, assertTrue = H.assertEqual, H.assertTrue

H.installCreateFrame()
SlashCmdList = { RELOAD = function() end }
date = function() return "2026-11-19 22:00:00" end
debugstack = function() return "[C]: in function 'SetRaidTarget'\nTargetFrame.lua:698: in function 'SetRaidTargetIcon'" end

-- Who wrote each variable last, as the game tracks it.
local taintOf = {}
issecurevariable = function(tbl, key)
    local taint
    if key == nil then
        taint = taintOf[tbl]
    else
        taint = taintOf[tbl] and taintOf[tbl][key]
    end
    return taint == nil, taint
end

-- The game's own variables: one Carpenter wrote, one another addon wrote,
-- one the game wrote, and Carpenter's own.
StaticPopupDialogs = { CONFIRM = {} }
TargetFrame = { unit = "target", menuMixin = {}, _CarpenterHooked = true }
GameTooltip = { shoppingTooltips = {} }
SOUNDKIT = {}
CarpenterDB = {}
taintOf.StaticPopupDialogs = "Carpenter"
taintOf.SOUNDKIT = "OtherAddon"
taintOf.CarpenterDB = "Carpenter"
taintOf.SLASH_CARPENTER1 = "Carpenter"
taintOf[TargetFrame] = { menuMixin = "Carpenter", _CarpenterHooked = "Carpenter" }

H.carpenter({ AddonName = "Carpenter" })
H.load("Core/ErrorTrace.lua", { Private = {} })

local frame
for _, created in ipairs(H.createdFrames) do
    if created.events.ADDON_ACTION_FORBIDDEN then frame = created end
end
assertTrue(frame ~= nil, "the log should listen for blocked actions")

frame.scripts.OnEvent(frame, "ADDON_ACTION_FORBIDDEN", "OtherAddon", "SetRaidTarget()")
assertEqual(CarpenterDB.blockedActionLog, nil, "another addon's blocked action should not be logged")

frame.scripts.OnEvent(frame, "ADDON_ACTION_FORBIDDEN", "Carpenter", "SetRaidTarget()")
local entry = CarpenterDB.blockedActionLog and CarpenterDB.blockedActionLog[1]
assertTrue(entry ~= nil, "Carpenter's blocked action should be logged")
assertEqual(entry.action, "SetRaidTarget()", "the entry should name the blocked function")
assertTrue(entry.stack and entry.stack:find("SetRaidTargetIcon", 1, true) ~= nil, "the entry should keep the way to the blocked call")

local tainted = {}
for _, name in ipairs(entry.tainted or {}) do tainted[name] = true end
assertTrue(tainted.StaticPopupDialogs, "a game global Carpenter wrote should be listed")
assertTrue(tainted["TargetFrame.menuMixin"], "a game field Carpenter wrote should be listed")
assertTrue(not tainted.SOUNDKIT, "another addon's write should not be listed")
assertTrue(not tainted.CarpenterDB, "Carpenter's own globals should not be listed")
assertTrue(not tainted.SLASH_CARPENTER1, "Carpenter's slash command should not be listed")
assertTrue(not tainted["TargetFrame._CarpenterHooked"], "Carpenter's own keys should not be listed")

-- The log keeps the latest few.
for _ = 1, 10 do
    frame.scripts.OnEvent(frame, "ADDON_ACTION_BLOCKED", "Carpenter", "UNKNOWN()")
end
assertEqual(#CarpenterDB.blockedActionLog, 8, "the log should keep the latest eight")

-- =========================
-- Cooldown Viewer taint trace
-- =========================
H.installHooks()

local function Viewer(name)
    local pool = { activeObjects = {}, activeObjectCount = 1 }
    local icon = { cooldownID = 200251, cooldownInfo = { spellID = 14177 } }
    pool.activeObjects[icon] = true
    local viewer = H.NamedFrame(name, { itemFramePool = pool })
    for _, method in ipairs({ "RefreshLayout", "RefreshData", "OnCooldownDataChanged", "UpdateShownState" }) do
        viewer[method] = function() end
    end
    return viewer, pool, icon
end

local essential, essentialPool, essentialIcon = Viewer("EssentialCooldownViewer")
local buffIcon = Viewer("BuffIconCooldownViewer")
local layoutManager = { notifying = false, NotifyListeners = function() end }
local provider = { displayData = {}, displayDataDirty = false, layoutManager = layoutManager, CheckBuildDisplayData = function() end }
CooldownViewerSettings = { GetDataProvider = function() return provider end }
local container = { showingFrames = {}, AddManagedFrame = function() end, RemoveManagedFrame = function() end }
GetBottomManagedFrameContainer = function() return container end

local traceFrame
for _, created in ipairs(H.createdFrames) do
    if created.events.PLAYER_ENTERING_WORLD then traceFrame = created end
end
assertTrue(traceFrame ~= nil, "the viewer trace should install once the world loads")
traceFrame.scripts.OnEvent(traceFrame, "PLAYER_ENTERING_WORLD")
traceFrame.scripts.OnEvent(traceFrame, "PLAYER_ENTERING_WORLD")

essential:RefreshLayout()
provider:CheckBuildDisplayData()
assertEqual(CarpenterDB.cooldownViewerTaintLog, nil, "viewers holding nothing of Carpenter's should log nothing")

-- An update that leaves Carpenter's write in a viewer's pool is logged once,
-- with the way there and the field.
taintOf[essentialPool] = { activeObjectCount = "Carpenter" }
essential:RefreshLayout()
local viewerLog = CarpenterDB.cooldownViewerTaintLog
assertEqual(viewerLog and #viewerLog, 1, "Carpenter's write in a viewer's pool should be logged")
local viewerEntry = viewerLog[1]
assertEqual(viewerEntry.source, "EssentialCooldownViewer:RefreshLayout", "the entry should name the update that found it")
assertTrue(viewerEntry.stack ~= nil, "the entry should keep the way to the update")
local function Names(list)
    local names = {}
    for _, name in ipairs(list or {}) do names[name] = true end
    return names
end
assertTrue(Names(viewerEntry.newlyTainted)["EssentialCooldownViewer.itemFramePool.activeObjectCount"], "the entry should name the pool field")
assertTrue(Names(viewerEntry.fields)["EssentialCooldownViewer.itemFramePool.activeObjectCount"], "the field list should name the pool field")
essential:RefreshData()
assertEqual(#viewerLog, 1, "a field already logged should not be logged again")

-- The container's entry for a viewer and the shared data provider count too.
taintOf[container.showingFrames] = { [buffIcon] = "Carpenter" }
taintOf[provider] = { displayData = "Carpenter" }
buffIcon.scripts.OnShow(buffIcon)
assertEqual(#viewerLog, 2, "a newly tainted shared field should be logged")
local sharedNames = Names(viewerLog[2].newlyTainted)
assertTrue(sharedNames["BottomManagedFrameContainer.showingFrames[BuffIconCooldownViewer]"], "the container's entry for the viewer should be named")
assertTrue(sharedNames["dataProvider.displayData"], "the data provider's display data should be named")
assertEqual(viewerLog[2].source, "BuffIconCooldownViewer:OnShow", "a show should be named as the update")

-- Another addon's write is not Carpenter's.
taintOf[essentialIcon] = { cooldownID = "OtherAddon" }
essential:RefreshData()
assertEqual(#viewerLog, 2, "another addon's write should not be logged")

print("error-trace fixtures passed")
