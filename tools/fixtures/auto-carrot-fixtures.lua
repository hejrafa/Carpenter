#!/usr/bin/env lua
-- Verifies Mount Speed Trinket: mounting equips the best mount speed trinket
-- for the client and zone, and dismounting brings the previous trinket back.
-- WoW Forever prefers The Desert Rose in desert zones and swaps between it
-- and Carrot on a Stick while riding across a zone border. Classic Era only
-- uses Carrot; TBC prefers a soulbound Riding Crop. What was worn before
-- mounting survives a reload, and with nothing to put back the slot gets the
-- first trinket of its Trinket Drawer. Only Carpenter's own swap is undone:
-- a mount speed trinket put on by hand stays, and a slot changed by hand
-- during a ride is left alone until the dismount.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end

local CARROT, CROP, ROSE, BADGE, TOKEN = 11122, 25653, 274648, 1001, 1002
local SPARE, FAVORITE = 1003, 1004

local function fail(message)
    io.stderr:write("auto-carrot fixture failed: " .. message .. "\n")
    os.exit(1)
end
local function expect(actual, expected, label)
    if actual ~= expected then
        fail(label .. " (expected " .. tostring(expected) .. ", got " .. tostring(actual) .. ")")
    end
end

-- World state the game functions read.
local world

local AREA_NAMES = {
    [440] = "Tanaris", [400] = "Thousand Needles", [1377] = "Silithus", [4] = "Blasted Lands",
    [16115] = "Blasted Lands", [3] = "Badlands", [17] = "The Barrens", [405] = "Desolace",
    [16017] = "Desolace", [3428] = "Ahn'Qiraj", [3478] = "Gates of Ahn'Qiraj",
    [3429] = "Ruins of Ahn'Qiraj", [16076] = "Temple of Ahn'Qiraj", [14] = "Durotar",
    [1637] = "Orgrimmar", [1337] = "Uldaman", [1176] = "Zul'Farrak",
}

-- Loads the module afresh. With keep, the world and saved variables stay as
-- they are, as through a reload.
local function Load(clientFlags, options)
    options = options or {}
    if not options.keep then
        world = {
            level = 60, mounted = false, combat = false, time = 100, zone = "Elwynn Forest",
            equipped = { [13] = BADGE, [14] = TOKEN }, guid = "Player-1-00000001",
            bags = {}, soulbound = {}, cursor = nil, timers = {}, events = {}, equips = 0,
        }
        CarpenterDB = { autoCarrotSlot = 14 }
    end

    local feature
    Carpenter = {
        Client = clientFlags,
        IsEnabled = function(_, key) return key == "autoCarrotEnabled" end,
        RegisterFeature = function(_, key, registered)
            if key == "autoCarrotEnabled" then feature = registered end
        end,
    }

    function CreateFrame()
        local frame = {}
        function frame:SetScript(_, handler) self.OnEvent = handler end
        function frame:RegisterEvent(event) world.events[event] = true end
        function frame:RegisterUnitEvent(event) world.events[event] = true end
        function frame:UnregisterAllEvents() world.events = {} end
        world.frame = frame
        return frame
    end

    C_Timer = { After = function(delay, callback) world.timers[#world.timers + 1] = callback end }
    C_Map = { GetAreaInfo = function(areaID) return AREA_NAMES[areaID] end }
    C_Item = {
        GetItemInfo = function(itemID)
            local reqLevel = itemID == CROP and 69 or 0
            local equipLoc = (itemID == BADGE or itemID == TOKEN or itemID == CARROT or itemID == CROP or itemID == ROSE
                or itemID == SPARE or itemID == FAVORITE) and "INVTYPE_TRINKET" or "INVTYPE_HEAD"
            return "item", nil, nil, nil, reqLevel, nil, nil, nil, equipLoc
        end,
    }
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
        GetContainerItemID = function(bag, slot) return bag == 0 and world.bags[slot] or nil end,
        PickupContainerItem = function(bag, slot)
            world.cursor = { bag = bag, slot = slot }
        end,
    }
    function EquipCursorItem(invSlot)
        local from = world.cursor
        if not from then fail("EquipCursorItem without an item on the cursor") end
        world.cursor = nil
        -- The game turned it down: the item goes back to its bag.
        if world.refuseEquips then return end
        local incoming = world.bags[from.slot]
        world.bags[from.slot] = world.equipped[invSlot]
        world.equipped[invSlot] = incoming
        world.equips = world.equips + 1
        if world.frame and world.frame.OnEvent then
            world.frame:OnEvent("PLAYER_EQUIPMENT_CHANGED", invSlot)
        end
    end
    function GetInventoryItemID(_, invSlot) return world.equipped[invSlot] end
    function GetRealZoneText() return world.zone end
    function UnitLevel() return world.level end
    function UnitIsDeadOrGhost() return false end
    function InCombatLockdown() return world.combat end
    function IsMounted() return world.mounted end
    function IsFlyableArea() return false end
    function IsFlying() return false end
    function UnitOnTaxi() return false end
    function GetTime() return world.time end
    function IsLoggedIn() return true end
    function UnitGUID(unit) return unit == "player" and world.guid or nil end

    -- The soulbound check reads the bag item's tooltip.
    ITEM_SOULBOUND = "Soulbound"
    local tooltipSlot
    GameTooltip = {
        GetOwner = function() return nil end,
        SetOwner = function() end,
        ClearLines = function() tooltipSlot = nil end,
        SetBagItem = function(_, _, slot) tooltipSlot = slot end,
        NumLines = function() return 1 end,
        GetRegions = function() return end,
        Hide = function() end,
    }
    GameTooltipTextLeft1 = {
        GetText = function() return tooltipSlot and world.soulbound[tooltipSlot] and "Soulbound" or "Binds when picked up" end,
    }
    GameTooltipTextRight1 = { GetText = function() return nil end }
    UIParent = {}

    assert(loadfile(repo .. "/Modules/AutoCarrot.lua"))("Carpenter", options.ns or {})
    if not feature then fail("feature was not registered") end
    local equipsBefore = world.equips
    feature:Enable()
    -- Turned on while logged in, it looks once right away, which changes
    -- nothing when the right trinket is already on.
    local due = world.timers
    world.timers = {}
    for _, callback in ipairs(due) do callback() end
    if world.equips ~= equipsBefore then fail("loading shouldn't swap by itself") end
    return feature
end

-- Runs every pending timer, letting time pass so throttled swaps go through.
local function Settle()
    for _ = 1, 10 do
        local due = world.timers
        if #due == 0 then return end
        world.timers = {}
        world.time = world.time + 1
        for _, callback in ipairs(due) do callback() end
    end
    fail("timers never settled")
end

local function Fire(event, unit)
    world.frame:OnEvent(event, unit)
    Settle()
end
local function Mount() world.mounted = true; Fire("PLAYER_MOUNT_DISPLAY_CHANGED") end
local function Dismount() world.mounted = false; Fire("PLAYER_MOUNT_DISPLAY_CHANGED") end
local function Travel(zone) world.zone = zone; Fire("ZONE_CHANGED_NEW_AREA") end

-- =========================
-- WoW Forever
-- =========================
Load({ isForever = true, isMainline = true })
if not world.events.ZONE_CHANGED_NEW_AREA then fail("zone changes should be watched") end

-- Outside the desert, Carrot goes into the chosen slot.
world.bags = { [1] = CARROT, [2] = ROSE }
Mount()
expect(world.equipped[14], CARROT, "Forever outside the desert equips Carrot")
expect(world.equipped[13], BADGE, "the other trinket slot stays as it was")

-- Riding into Tanaris swaps the worn Carrot for The Desert Rose.
Travel("Tanaris")
expect(world.equipped[14], ROSE, "entering a desert swaps in The Desert Rose")

-- Riding on through another desert zone changes nothing.
local equips = world.equips
Travel("Durotar")
expect(world.equips, equips, "a desert-to-desert ride doesn't swap")

-- Leaving the desert brings Carrot back.
Travel("Ashenvale")
expect(world.equipped[14], CARROT, "leaving the desert swaps Carrot back in")

-- Dismounting returns the trinket worn before mounting, not Carrot or the Rose.
Travel("Orgrimmar")
expect(world.equipped[14], ROSE, "Orgrimmar counts as desert")
Dismount()
expect(world.equipped[14], TOKEN, "dismount returns the original trinket after zone swaps")

-- Mounting inside a desert goes straight to The Desert Rose.
Mount()
expect(world.equipped[14], ROSE, "mounting in a desert equips The Desert Rose")
Dismount()
expect(world.equipped[14], TOKEN, "dismount returns the original trinket")

-- Without the Rose, Carrot works in the desert too.
world.bags = { [1] = CARROT }
Mount()
expect(world.equipped[14], CARROT, "desert without the Rose falls back to Carrot")
Dismount()

-- The Rose alone does nothing outside a desert, so it stays in the bags.
world.bags = { [1] = ROSE }
Travel("Elwynn Forest")
Mount()
expect(world.equipped[14], TOKEN, "the Rose isn't equipped outside a desert")
-- Leaving the desert with the Rose on and no Carrot keeps it until dismount.
Travel("Silithus")
expect(world.equipped[14], ROSE, "entering a desert while mounted equips the Rose")
Travel("Feralas")
expect(world.equipped[14], ROSE, "with no Carrot, the Rose stays on until dismount")
Dismount()
expect(world.equipped[14], TOKEN, "dismount returns the original trinket")

-- A swap right after another still happens once the throttle has passed.
world.bags = { [1] = CARROT, [2] = ROSE }
world.zone = "Feralas"
world.mounted = true
world.time = world.time + 5
world.frame:OnEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
local due = world.timers
world.timers = {}
for _, callback in ipairs(due) do callback() end
expect(world.equipped[14], CARROT, "mount swap without letting time pass")
world.zone = "Tanaris"
world.frame:OnEvent("ZONE_CHANGED_NEW_AREA")
due = world.timers
world.timers = {}
for _, callback in ipairs(due) do callback() end
expect(world.equipped[14], CARROT, "a swap inside the throttle waits")
Settle()
expect(world.equipped[14], ROSE, "the throttled swap runs afterwards")
Dismount()
expect(world.equipped[14], TOKEN, "dismount after a throttled swap")

-- In combat nothing moves; the swap back waits for combat to end.
Mount()
world.combat = true
world.mounted = false
Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
expect(world.equipped[14], ROSE, "no swap in combat")
world.combat = false
Fire("PLAYER_REGEN_ENABLED")
expect(world.equipped[14], TOKEN, "swap back after combat")

-- A fight that starts at the dismount, before combat shows here: the game
-- turns the swap down, and it goes through once the fight is over.
Mount()
world.refuseEquips = true
Dismount()
expect(world.equipped[14], ROSE, "the swap the game turned down left the Rose on")
expect(CarpenterDB.autoCarrotWorn and CarpenterDB.autoCarrotWorn[world.guid], TOKEN, "and the trinket from before is still remembered")
world.combat = true
Fire("UNIT_MODEL_CHANGED", "player")
world.combat, world.refuseEquips = false, false
Fire("PLAYER_REGEN_ENABLED")
expect(world.equipped[14], TOKEN, "after the fight the trinket from before goes back on")
expect(CarpenterDB.autoCarrotWorn, nil, "and the ride is forgotten")

-- =========================
-- Putting the right trinket back
-- =========================
-- A reload in the saddle keeps what was worn before mounting, for this
-- character only.
Load({ isForever = true, isMainline = true })
world.bags = { [1] = CARROT, [2] = SPARE }
Mount()
expect(world.equipped[14], CARROT, "mounted with Carrot")
expect(CarpenterDB.autoCarrotWorn[world.guid], TOKEN, "the trinket from before is saved for this character")
Load({ isForever = true, isMainline = true }, { keep = true })
Dismount()
expect(world.equipped[14], TOKEN, "after a reload, dismounting still brings it back, not the first in the bags")
expect(CarpenterDB.autoCarrotWorn, nil, "and it's forgotten once it's back")

-- Another character's saved trinket isn't this one's.
world.bags = { [1] = SPARE, [2] = CARROT }
Mount()
world.guid = "Player-1-00000002"
Load({ isForever = true, isMainline = true }, { keep = true })
Dismount()
expect(world.equipped[14], CARROT, "a different character doesn't take the first one's trinket: with no ride of its own, Carrot is its own pick")

-- The slot's Trinket Drawer says what goes on when nothing was worn before.
local asked
local drawerNs = { Private = { TrinketDrawer = {
    FirstChoice = function(slot, skip)
        asked = slot
        if skip(CARROT) and skip(ROSE) and not skip(FAVORITE) then return FAVORITE end
    end,
} } }
Load({ isForever = true, isMainline = true }, { ns = drawerNs })
world.equipped[14] = nil
world.bags = { [1] = CARROT, [2] = SPARE, [3] = FAVORITE }
Mount()
expect(world.equipped[14], CARROT, "mounted with an empty slot")
Dismount()
expect(asked, 14, "the drawer is asked about the Carrot's slot")
expect(world.equipped[14], FAVORITE, "its first trinket goes on, not the first in the bags")

-- So it does when the trinket from before has left the bags.
world.equipped[14] = TOKEN
world.bags = { [1] = CARROT, [2] = SPARE, [3] = FAVORITE }
Mount()
world.equipped[13] = world.bags[1]
world.bags[1] = nil
Dismount()
expect(world.equipped[14], FAVORITE, "a trinket moved to the other slot meanwhile leaves the drawer's pick")

-- Taking Carrot off by hand ends the ride's memory, so a Carrot put on
-- later doesn't bring back a trinket from long ago, or take itself off.
world.equipped[13], world.equipped[14] = BADGE, TOKEN
world.bags = { [1] = CARROT, [2] = SPARE, [3] = FAVORITE }
Mount()
world.equipped[14], world.bags[2] = SPARE, CARROT
world.bags[1] = TOKEN
Dismount()
expect(world.equipped[14], SPARE, "a trinket put on while riding stays")
expect(CarpenterDB.autoCarrotWorn, nil, "and the ride is forgotten")
world.equipped[14], world.bags[2] = CARROT, SPARE
Fire("UNIT_MODEL_CHANGED", "player")
expect(world.equipped[14], CARROT, "a Carrot put on by hand off the mount stays")

-- A mount speed trinket put on by hand is the player's: no ride, dismount
-- or reload takes it off.
Load({ isForever = true, isMainline = true }, { ns = drawerNs })
world.bags = { [1] = TOKEN, [2] = SPARE, [3] = FAVORITE }
world.equipped[14] = CARROT
Fire("PLAYER_EQUIPMENT_CHANGED", 14)
expect(world.equipped[14], CARROT, "a Carrot put on by hand on foot stays")
Load({ isForever = true, isMainline = true }, { keep = true, ns = drawerNs })
Fire("UNIT_MODEL_CHANGED", "player")
expect(world.equipped[14], CARROT, "and through a reload")
Mount()
Dismount()
expect(world.equipped[14], CARROT, "and through a ride")
expect(CarpenterDB.autoCarrotWorn, nil, "with nothing remembered for it")
world.bags[4], world.equipped[14] = CARROT, ROSE
world.zone = "Tanaris"
Mount()
Travel("Un'Goro Crater")
Dismount()
expect(world.equipped[14], ROSE, "the Desert Rose put on by hand stays outside the desert too")

-- Changing the slot by hand during a ride leaves it to the player: Carpenter
-- doesn't put its trinket back on, and the dismount keeps their pick.
Load({ isForever = true, isMainline = true }, { ns = drawerNs })
world.bags = { [1] = CARROT, [2] = SPARE, [3] = ROSE }
Mount()
Fire("PLAYER_EQUIPMENT_CHANGED", 14)
expect(world.equipped[14], CARROT, "riding with Carrot")
world.equipped[14], world.bags[2] = SPARE, CARROT
Fire("PLAYER_EQUIPMENT_CHANGED", 14)
expect(world.equipped[14], SPARE, "a trinket put on by hand while riding stays on")
Fire("UNIT_MODEL_CHANGED", "player")
Travel("Tanaris")
expect(world.equipped[14], SPARE, "through later events and a desert")
Load({ isForever = true, isMainline = true }, { keep = true, ns = drawerNs })
Fire("UNIT_MODEL_CHANGED", "player")
expect(world.equipped[14], SPARE, "and a reload in the saddle")
Dismount()
expect(world.equipped[14], SPARE, "the dismount keeps it")
expect(CarpenterDB.autoCarrotWorn, nil, "and the ride is forgotten")
world.zone = "Un'Goro Crater"
Mount()
expect(world.equipped[14], CARROT, "the next ride equips Carrot again")
Dismount()
expect(world.equipped[14], SPARE, "and puts the hand pick back")

-- Without the Trinket Drawer, the first other trinket in the bags.
Load({ isForever = true, isMainline = true })
world.equipped[14] = nil
world.bags = { [1] = CARROT, [2] = SPARE, [3] = FAVORITE }
Mount()
Dismount()
expect(world.equipped[14], SPARE, "no drawer: the first other trinket in the bags")

-- =========================
-- Classic Era
-- =========================
Load({ isVanilla = true, isClassic = true })
world.bags = { [1] = ROSE, [2] = CARROT }
world.zone = "Tanaris"
Mount()
expect(world.equipped[14], CARROT, "Classic Era ignores The Desert Rose")
Dismount()
expect(world.equipped[14], TOKEN, "Classic Era dismount")

-- =========================
-- TBC
-- =========================
Load({ isTBC = true, isClassic = true })
world.level = 70
world.bags = { [1] = CROP, [2] = CARROT }
Mount()
expect(world.equipped[14], CARROT, "a tradeable Riding Crop is skipped")
Dismount()
world.soulbound[1] = true
Mount()
expect(world.equipped[14], CROP, "a soulbound Riding Crop wins over Carrot")
Dismount()
expect(world.equipped[14], TOKEN, "TBC dismount")
world.level = 60
Mount()
expect(world.equipped[14], CARROT, "below the Crop's level, Carrot is used")
Dismount()

print("auto-carrot fixtures passed")
