#!/usr/bin/env lua
-- Offline fixture checks for Chat Cleaner formatting.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then
    repo = repo:sub(1, -2)
end

unpack = unpack or table.unpack
floor = math.floor

local ns = { Private = {} }
-- Core's palette (Core/Carpenter.lua), which Chat Cleaner reads at load.
ns.Private.Colors = {
    gray = { colorCode = "|cffc8c8c8" },
    white = { colorCode = "|cffffffff" },
    palered = { colorCode = "|cffd97a5c" },
}
Carpenter = {
    L = {},
    Client = { isMainline = false },
    -- Retail's and Forever's atlas markup, so every money line tests the whole
    -- chat pipeline with it. tools/fixtures/money-icons-fixtures.lua pins which client gets
    -- which icons.
    MoneyIcons = {
        Gold = "|A:coin-gold:10:10:2:0|a",
        Silver = "|A:coin-silver:10:10:2:0|a",
        Copper = "|A:coin-copper:10:10:2:0|a",
    },
    MinusSign = "\226\136\146",
    -- Core's money formatter (Core/Carpenter.lua), which Chat Cleaner uses.
    FormatMoney = function(self, amount, amountColor)
        amountColor = amountColor or "|cffffffff"
        local gold, silver, copper = math.floor(amount / 10000), math.floor((amount % 10000) / 100), amount % 100
        local text = ""
        if gold > 0 then text = text .. amountColor .. gold .. "|r" .. self.MoneyIcons.Gold .. " " end
        if silver > 0 or gold > 0 then text = text .. amountColor .. silver .. "|r" .. self.MoneyIcons.Silver .. " " end
        return text .. amountColor .. copper .. "|r" .. self.MoneyIcons.Copper
    end,
    MerchantState = {},
    IsEnabled = function(_, key) return key == "chatCleanerEnabled" end,
    RegisterFeature = function(_, key, feature)
        registeredChatFeatures = registeredChatFeatures or {}
        table.insert(registeredChatFeatures, { key = key, feature = feature })
    end,
    Profile = function(_, _, callback, ...)
        return callback(...)
    end,
}

RAID_CLASS_COLORS = {
    WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
    MAGE = { r = 0.25, g = 0.78, b = 0.92 },
    ROGUE = { r = 1.00, g = 0.96, b = 0.41 },
    PRIEST = { r = 1.00, g = 1.00, b = 1.00 },
}
ITEM_QUALITY_COLORS = {
    [0] = { r = 0.62, g = 0.62, b = 0.62 },
    [1] = { r = 1.00, g = 1.00, b = 1.00 },
    [2] = { r = 0.12, g = 1.00, b = 0.00 },
    [3] = { r = 0.00, g = 0.44, b = 0.87 },
    [4] = { r = 0.64, g = 0.21, b = 0.93 },
}
ChatTypeInfo = {
    PARTY = { r = 0.67, g = 0.67, b = 1 },
    RAID = { r = 1, g = 0.50, b = 0 },
    GUILD = { r = 64 / 255, g = 1, b = 64 / 255 },
}

CHAT_PARTY_LEADER_GET = "[Party Leader] %s: "
CHAT_PARTY_GET = "[Party] %s: "
CHAT_RAID_LEADER_GET = "[Raid Leader] %s: "
CHAT_RAID_GET = "[Raid] %s: "
CHAT_INSTANCE_CHAT_LEADER_GET = "[Instance Leader] %s: "
CHAT_INSTANCE_CHAT_GET = "[Instance] %s: "
CHAT_GUILD_GET = "[Guild] %s: "
CHAT_OFFICER_GET = "[Officer] %s: "
CHAT_RAID_WARNING_GET = "[Raid Warning] %s: "

LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
LOOT_ITEM_PUSHED = "%s receives item: %s."
LOOT_ITEM_PUSHED_MULTIPLE = "%s receives item: %sx%d."
LOOT_ITEM_BONUS_ROLL = "%s receives bonus loot: %s."
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
LOOT_ITEM_CREATED_SELF = "You create: %s."
LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d."
CREATED_ITEM = "%s creates: %s."
CREATED_ITEM_MULTIPLE = "%s creates: %sx%d."
LOOT_ROLL_NEED = "%s has selected Need for: %s"
LOOT_ROLL_GREED = "%s has selected Greed for: %s"
LOOT_ROLL_DISENCHANT = "%s has selected Disenchant for: %s"
LOOT_ROLL_WON = "%s won: %s"
CHAT_FLAG_AFK = "<Away>"
CHAT_FLAG_DND = "<Busy>"
ITEM_QUALITY2_DESC = "Uncommon"
ITEM_QUALITY4_DESC = "Epic"
UNKNOWNOBJECT = "Unknown"

NUM_CHAT_WINDOWS = 1
_G.ChatFrame1 = { AddMessage = function() end }
_G.ChatFrame1EditBox = {
    GetRegions = function() end,
}

local now = 1000
local currentMoney = 0
local groupMembers = 0
local inRaid = false
local inCombatLockdown = false
local fixtureGuildMembers = {
    { name = "Wightwalker", className = "Rogue", classFileName = "ROGUE", online = false },
}
function GetTime() return now end
function GetMoney() return currentMoney end
function GetLocale() return "enUS" end
function IsInRaid() return inRaid end
function GetNumGroupMembers() return groupMembers end
function InCombatLockdown() return inCombatLockdown end
function GetNumGuildMembers() return #fixtureGuildMembers end
function GetGuildRosterInfo(index)
    local member = fixtureGuildMembers[index]
    if not member then return nil end
    return member.name, "Member", 0, 60, member.className, "Stormwind", "", "", member.online, nil, member.classFileName
end
function UnitName(unit)
    if unit == "player" then return "Tester" end
    return nil
end
function UnitClass(unit)
    if unit == "player" then return "Warrior", "WARRIOR" end
    return nil, nil
end
-- Items the client knows by name alone, as a bare "Loot: <name>" needs.
local itemQualityByName = { ["Sealed Artisan's Writ"] = 3 }
function GetItemInfo(item)
    if type(item) == "string" then
        local name = item:match("|h%[(.-)%]|h") or item:match("%[(.-)%]")
        if name then return name, item, 2 end
        if itemQualityByName[item] then return item, nil, itemQualityByName[item] end
    end
    return nil, nil, nil
end
local createdFrames = {}
function CreateFrame()
    local frame = { _scripts = {}, _events = {} }
    createdFrames[#createdFrames + 1] = frame
    function frame:RegisterEvent(event) self._events[event] = true end
    function frame:RegisterUnitEvent() end
    function frame:UnregisterAllEvents() end
    function frame:SetScript(script, handler) self._scripts[script] = handler end
    function frame:Hide() self.hidden = true end
    function frame:Show() self.hidden = false end
    function frame:IsShown() return not self.hidden end
    return frame
end
function ChatFrame_AddMessageEventFilter() end
function ChatFrame_RemoveMessageEventFilter() end

C_Timer = {
    After = function(_, callback) callback() end,
}

local function loadAddonFile(path)
    local chunk, err = loadfile(repo .. "/" .. path)
    if not chunk then error(err) end
    return chunk("Carpenter", ns)
end

loadAddonFile("Localization/enUS.lua")
loadAddonFile("Core/Secret.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerUtils.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerLoot.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerSessions.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerSystem.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerRewards.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerSocial.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerPostProcess.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerLifecycle.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleanerHiddenLines.lua")
loadAddonFile("Modules/ChatCleaner/ChatCleaner.lua")

local filter = ns.Private.ChatCleaner and ns.Private.ChatCleaner.FilterImpl
assert(type(filter) == "function", "ChatCleaner filter was not exposed")
local postProcessor = ns.Private.ChatCleaner and ns.Private.ChatCleaner.PostProcessor
assert(type(postProcessor) == "table" and type(postProcessor.ProcessMessage) == "function", "ChatCleaner post-processor was not exposed")

local function plain(text)
    if not text then return text end
    return text
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|cn[^:|]*:", "")
        :gsub("|r", "")
        :gsub("|H.-|h(.-)|h", "%1")
        :gsub("|T.-|t", "")
        :gsub("|A.-|a", "")
        :gsub("%s+", " ")
        :gsub("^%s+", "")
        :gsub("%s+$", "")
end

local fixtures = {
    {
        name = "fatigue death",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "Lionginas died of fatigue in The Merchant Coast! They were level 32",
        expectPlain = "Lionginas died from fatigue! Level 32",
    },
    {
        name = "lava crisp death",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "Duckboisolo was burnt to a crisp by lava in Ragefire Chasm! They were level 14",
        expectPlain = "Duckboisolo burned! Level 14",
    },
    {
        name = "slain death keeps killer",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "Hulksmash was slain by Baron Silverlaine in Shadowfang Keep! They were level 25",
        expectPlain = "Hulksmash was slain by Baron Silverlaine! Level 25",
    },
    -- Blizzard batches battleground joins and leaves at the start and prints
    -- them straight to the chat frame, past every chat filter.
    {
        name = "batched battleground joins",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "3 players have joined the battle: Muhlixier Naturebro, Xarodas Schwarzhuf, Peti Lucko",
        expectPlain = "Muhlixier Naturebro, Xarodas Schwarzhuf, Peti Lucko joined",
    },
    {
        name = "batched battleground leave",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "Gorb Garnsson has left the battle.",
        expectPlain = "Gorb Garnsson left",
        requireColor = "|cffff4040",
    },
    {
        name = "batched battleground leaves list",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "2 players have left the battle: Gorb Garnsson, Peti Lucko",
        expectPlain = "Gorb Garnsson, Peti Lucko left",
        requireColor = "|cffff4040",
    },
    {
        name = "batched battleground leave count",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "5 players have left the battle.",
        expectPlain = "5 players left",
        requireColor = "|cffff4040",
    },
    {
        name = "player links keep original color",
        path = "post",
        event = "CHAT_MSG_CHANNEL",
        message = "|Hplayer:Tester|h[Tester]|h says hi",
        expectPlain = "Tester says hi",
        rejectColor = "|cffc69b6d",
    },
    {
        name = "channel line keeps the number and the sender",
        path = "post",
        event = "CHAT_MSG_CHANNEL",
        message = "|Hchannel:channel:1|h[1. General - Mulgore]|h |Hplayer:Bob:1:CHANNEL:1|h[Bob]|h: hello",
        expectPlain = "1. Bob: hello",
    },
    {
        name = "channel line with no sender drops the colon",
        path = "post",
        event = "CHAT_MSG_CHANNEL",
        message = "|Hchannel:channel:3|h[3. LocalDefense - Mulgore]|h : Thunder Bluff is under attack!",
        expectPlain = "3. Thunder Bluff is under attack!",
    },
    {
        name = "channel line keeps a colon the sender typed",
        path = "post",
        event = "CHAT_MSG_CHANNEL",
        message = "|Hchannel:channel:1|h[1. General - Mulgore]|h |Hplayer:Bob:1:CHANNEL:1|h[Bob]|h:  : hello",
        expectPlain = "1. Bob: : hello",
    },
    {
        name = "story mode say lost in battle passes",
        event = "CHAT_MSG_SAY",
        author = "Kohji",
        message = "[Kohji] says: [Gutterspeak] [Story Mode: Lost in Battle]",
        expectPlain = "[Kohji] says: [Gutterspeak] [Story Mode: Lost in Battle]",
    },
    {
        name = "story mode say arugal passes",
        event = "CHAT_MSG_SAY",
        author = "Kohji",
        message = "[Kohji] says: [Gutterspeak] [Story Mode: Arugal and Shadowfang Keep]",
        expectPlain = "[Kohji] says: [Gutterspeak] [Story Mode: Arugal and Shadowfang Keep]",
    },
    {
        name = "system battle loss stays hidden",
        event = "CHAT_MSG_SYSTEM",
        message = "Your team lost the battle.",
        expectHidden = true,
    },
    {
        -- Read with the game's own loot strings, which a locale words its own way.
        name = "a loot addon's yell of your own bonus roll is hidden",
        event = "CHAT_MSG_YELL",
        message = "Tester receives bonus loot: [Ruby].",
        author = "Tester",
        expectHidden = true,
    },
    {
        name = "left channel hidden",
        event = "CHAT_MSG_SYSTEM",
        message = "Left Channel: 1. General - Elwynn Forest",
        expectHidden = true,
    },
    {
        name = "monster emote placeholders are escaped",
        event = "CHAT_MSG_MONSTER_EMOTE",
        author = "Defias Thief",
        message = "%s points at %o target.",
        expectPlain = "Defias Thief points at Defias Thief target.",
    },
    {
        name = "invited a player",
        event = "CHAT_MSG_SYSTEM",
        message = "You have invited Vispera Maur to join your group.",
        expectPlain = "Invited Vispera Maur",
        requireColor = "|cff00ff00",
    },
    {
        name = "suggested a player reads like an invite",
        event = "CHAT_MSG_SYSTEM",
        message = "You have suggested that Vispera Maur join your group.",
        expectPlain = "Suggested Vispera Maur",
        requireColor = "|cff00ff00",
    },
    {
        name = "feel rested",
        event = "CHAT_MSG_SYSTEM",
        message = "You feel rested.",
        expectPlain = "Rested",
    },
    {
        name = "feel normal",
        event = "CHAT_MSG_SYSTEM",
        message = "You feel normal.",
        expectPlain = "Normal",
    },
    {
        name = "Forever no longer rested reads like feel normal",
        event = "CHAT_MSG_SYSTEM",
        message = "You are no longer rested.",
        expectPlain = "Normal",
    },
    -- The link keeps its brackets at this stage; the post-processor drops them.
    {
        name = "learned spell",
        event = "CHAT_MSG_SYSTEM",
        message = "You have learned a new spell: |cff71d5ff|Hspell:2983|h[Sprint]|h|r.",
        expectPlain = "+ Learned: [Sprint]",
        requireColors = { "|cffffffffLearned:" },
    },
    {
        name = "learned passive effect reads like a learned spell",
        event = "CHAT_MSG_SYSTEM",
        message = "You have learned a new passive effect: |cff71d5ff|Hspell:3127|h[Parry (Passive)]|h|r.",
        expectPlain = "+ Learned: [Parry (Passive)]",
        requireColors = { "|cffffffffLearned:" },
    },
    {
        name = "loot roll range",
        event = "CHAT_MSG_LOOT",
        message = "Yantiparazi rolls 40 (1-100)",
        expectPlain = "Yantiparazi rolls 40 (1-100)",
        rejectColor = "|cffc69b6d",
    },
    {
        name = "loot prefix self item",
        event = "CHAT_MSG_LOOT",
        message = "Loot: Sentry's Gloves of the Monkey",
        expectPlain = "Loot + Sentry's Gloves of the Monkey",
        requireColors = { "|cffffffffLoot|r", "|cff00ff00Sentry's Gloves of the Monkey|r" },
    },
    {
        name = "bare loot prefix item",
        event = "CHAT_MSG_SYSTEM",
        message = "Loot: Malachite",
        expectPlain = "Loot + Malachite",
        requireColors = { "|cffffffffLoot|r", "|cff00ff00Malachite|r" },
    },
    {
        name = "group bare loot prefix item uses party color",
        event = "CHAT_MSG_LOOT",
        groupMembers = 2,
        message = "Loot: Malachite",
        expectPlain = "Loot + Malachite",
        requireColors = { "|cffaaaaffLoot|r", "|cff00ff00Malachite|r" },
    },
    {
        name = "bare loot post-process item",
        path = "post",
        event = "CHAT_MSG_LOOT",
        message = "Loot: Disciple's Robe of the Eagle",
        expectPlain = "Loot + Disciple's Robe of the Eagle",
        requireColors = { "|cffffffffLoot|r", "|cff00ff00Disciple's Robe of the Eagle|r" },
    },
    {
        name = "group bare loot post-process item uses party color",
        path = "post",
        event = "CHAT_MSG_LOOT",
        groupMembers = 2,
        message = "|cff00ff00Loot:|r Disciple's Robe of the Eagle",
        expectPlain = "Loot + Disciple's Robe of the Eagle",
        requireColors = { "|cffaaaaffLoot|r", "|cff00ff00Disciple's Robe of the Eagle|r" },
    },
    {
        name = "raid bare loot post-process item uses raid color",
        path = "post",
        event = "CHAT_MSG_LOOT",
        groupMembers = 10,
        inRaid = true,
        message = "|cff00ff00Loot:|r Disciple's Robe of the Eagle",
        expectPlain = "Loot + Disciple's Robe of the Eagle",
        requireColors = { "|cffff7f00Loot|r", "|cff00ff00Disciple's Robe of the Eagle|r" },
    },
    {
        name = "roll start keeps the item's link in its quality's color",
        path = "post",
        event = "CHAT_MSG_LOOT",
        -- LOOT_ROLL_STARTED, "|HlootHistory:%d|h[Loot]|h: %s", with a rare item.
        message = "|HlootHistory:12|h[Loot]|h: |cff0070dd|Hitem:999::::::::60:::::|h[Sealed Artisan's Writ]|h|r",
        expectPlain = "Loot + Sealed Artisan's Writ",
        requireColor = "|cff0070dd|Hitem:999::::::::60:::::|hSealed Artisan's Writ|h|r",
    },
    {
        name = "roll start keeps a link colored by its quality code",
        path = "post",
        event = "CHAT_MSG_LOOT",
        -- Forever writes an item's color as its quality, "|cnIQ3:".
        message = "|HlootHistory:12|h[Loot]|h: |cnIQ3:|Hitem:998::::::::60:::::|h[Sealed Tailor's Writ]|h|r",
        expectPlain = "Loot + Sealed Tailor's Writ",
        requireColor = "|cnIQ3:|Hitem:998::::::::60:::::|hSealed Tailor's Writ|h|r",
    },
    {
        name = "bare loot item takes the quality the client knows for it",
        path = "post",
        event = "CHAT_MSG_LOOT",
        message = "Loot: Sealed Artisan's Writ",
        expectPlain = "Loot + Sealed Artisan's Writ",
        requireColor = "|cff0070ddSealed Artisan's Writ|r",
    },
    {
        name = "bare loot filter item takes the quality the client knows for it",
        event = "CHAT_MSG_LOOT",
        message = "Loot: Sealed Artisan's Writ",
        expectPlain = "Loot + Sealed Artisan's Writ",
        requireColor = "|cff0070ddSealed Artisan's Writ|r",
    },
    {
        name = "colored bare loot post-process item",
        path = "post",
        event = "CHAT_MSG_LOOT",
        message = "|cff00ff00Loot:|r Disciple's Robe of the Eagle",
        expectPlain = "Loot + Disciple's Robe of the Eagle",
        requireColors = { "|cffffffffLoot|r", "|cff00ff00Disciple's Robe of the Eagle|r" },
    },
    {
        name = "colored bare loot post-process line",
        path = "post",
        event = "CHAT_MSG_LOOT",
        message = "|cff00ff00Loot: Disciple's Robe of the Eagle|r",
        expectPlain = "Loot + Disciple's Robe of the Eagle",
        requireColors = { "|cffffffffLoot|r", "|cff00ff00Disciple's Robe of the Eagle|r" },
    },
    {
        name = "combat item link filter keeps styling",
        event = "CHAT_MSG_LOOT",
        inCombatLockdown = true,
        message = "You receive loot: |cff1eff00|Hitem:774::::::::|h[Malachite]|h|r.",
        expectPlain = "+ [Malachite]",
        requireColors = { "|cffc8c8c8+|r", "|Hitem:774::::::::|h" },
    },
    {
        name = "combat item link post-process keeps styling",
        path = "post",
        event = "CHAT_MSG_LOOT",
        inCombatLockdown = true,
        message = "Loot: |cff1eff00|Hitem:774::::::::|h[Malachite]|h|r",
        expectPlain = "Loot + Malachite",
        requireColors = { "|cffffffffLoot|r", "|cffc8c8c8+|r", "|Hitem:774::::::::|h" },
    },
    {
        name = "group loot channel uses party color",
        event = "CHAT_MSG_LOOT",
        groupMembers = 2,
        message = "Malagas receives loot: Ruined Leather Scraps.",
        expectPlain = "Malagas + Ruined Leather Scraps",
        requireColor = "|cffaaaaffMalagas ",
    },
    {
        name = "raid loot channel uses raid color",
        event = "CHAT_MSG_LOOT",
        groupMembers = 10,
        inRaid = true,
        message = "Malagas receives loot: Ruined Leather Scraps.",
        expectPlain = "Malagas + Ruined Leather Scraps",
        requireColor = "|cffff7f00Malagas ",
    },
    {
        name = "party loot uses party color",
        event = "CHAT_MSG_PARTY",
        author = "Mirella",
        message = "Mirella receives loot: Medium Leather.",
        expectPlain = "Mirella + Medium Leather",
        requireColor = "|cffaaaaffMirella ",
    },
    {
        name = "raid loot uses raid color",
        event = "CHAT_MSG_RAID",
        author = "Mirella",
        message = "Mirella receives loot: Medium Leather.",
        expectPlain = "Mirella + Medium Leather",
        requireColor = "|cffff7f00Mirella ",
    },
    {
        name = "loot roll selected compact",
        event = "CHAT_MSG_LOOT",
        message = "Loot: You have selected Greed for: Sentry's Gloves of the Monkey",
        expectPlain = "You Greed Sentry's Gloves of the Monkey",
        rejectPlain = "selected",
    },
    {
        name = "group loot roll selected uses party color",
        event = "CHAT_MSG_LOOT",
        groupMembers = 2,
        message = "Loot: You have selected Greed for: Malachite",
        expectPlain = "You Greed Malachite",
        requireColor = "|cffaaaaffYou|r |cffaaaaffGreed|r",
    },
    {
        name = "raid loot roll selected uses raid color",
        event = "CHAT_MSG_LOOT",
        groupMembers = 10,
        inRaid = true,
        message = "Loot: You have selected Greed for: Malachite",
        expectPlain = "You Greed Malachite",
        requireColor = "|cffff7f00You|r |cffff7f00Greed|r",
    },
    {
        name = "group loot roll item uses party color",
        event = "CHAT_MSG_LOOT",
        groupMembers = 2,
        message = "You rolls 80: Malachite",
        expectPlain = "You roll 80 Malachite",
        requireColor = "|cffaaaaffYou|r |cffaaaaffroll 80|r",
    },
    {
        name = "loot roll won compact",
        event = "CHAT_MSG_LOOT",
        message = "Loot: You won: Sentry's Gloves of the Monkey",
        expectPlain = "You won Sentry's Gloves of the Monkey",
    },
    {
        name = "loot roll won strips leading semicolon",
        event = "CHAT_MSG_LOOT",
        message = "Loot: ; You won: Sentry's Gloves of the Monkey",
        expectPlain = "You won Sentry's Gloves of the Monkey",
        rejectPlain = ";",
    },
    {
        name = "self level up capitalization",
        event = "CHAT_MSG_SYSTEM",
        message = "Reached level 24.",
        expectPlain = "Reached level 24",
        rejectColor = "|cffc69b6d",
    },
    {
        name = "retail plain appearance collection",
        event = "CHAT_MSG_SYSTEM",
        isMainline = true,
        message = "Ragged Leather Bracers has been added to your appearance collection.",
        expectPlain = "+ Appearance: Ragged Leather Bracers",
        requireColors = { "|cffc8c8c8+|r", "|cffffffffAppearance: |r", "|cffff80ffRagged Leather Bracers|r" },
    },
    {
        name = "forever linked appearance collection",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        isMainline = true,
        message = "|cff1eff00|Hitem:1418::::::::|h[Ragged Leather Bracers]|h|r has been added to your appearance collection.",
        expectPlain = "+ Appearance: Ragged Leather Bracers",
        requireColors = { "|cffc8c8c8+|r", "|cffffffffAppearance: |r", "|cffff80ff|Hitem:1418::::::::|hRagged Leather Bracers|h|r" },
    },
    {
        name = "classic appearance collection remains unchanged",
        event = "CHAT_MSG_SYSTEM",
        message = "Ragged Leather Bracers has been added to your appearance collection.",
        expectPlain = "Ragged Leather Bracers has been added to your appearance collection.",
    },
    {
        name = "other player level up keeps name",
        event = "CHAT_MSG_SYSTEM",
        message = "Mirella has reached level 13.",
        expectPlain = "Mirella reached level 13",
    },
    {
        name = "guild chat level mention keeps channel color",
        path = "post",
        event = "CHAT_MSG_GUILD",
        message = "|cff40ff40G Durlock: Durlock the Warlock reached level 10|r",
        expectPlain = "G Durlock: Durlock the Warlock reached level 10",
        requireColor = "|cff40ff40",
        rejectColor = "|cffffffff",
    },
    {
        name = "guild prefix post-process compact",
        path = "post",
        event = "CHAT_MSG_GUILD",
        message = "|cff40ff40[Guild] Tester: looking for mats|r",
        expectPlain = "[G] Tester: looking for mats",
        requireColor = "|cff40ff40",
        rejectPlain = "[Guild]",
    },
    {
        name = "an AFK sender's flag is shortened before the name",
        path = "post",
        event = "CHAT_MSG_GUILD",
        message = "|cff40ff40|Hchannel:GUILD|h[Guild]|h <Away>|Hplayer:Bob:1:GUILD|h[Bob]|h: brb|r",
        expectPlain = "G AFK Bob: brb",
    },
    {
        name = "your level-up line",
        event = "CHAT_MSG_SYSTEM",
        message = "Congratulations, you have reached level 12!",
        expectPlain = "Reached level 12",
    },
    {
        name = "another player's level-up congratulation",
        event = "CHAT_MSG_SYSTEM",
        message = "Congratulations to Durlock on reaching level 20!",
        expectPlain = "Durlock reached level 20",
    },
    {
        name = "hit points and mana on level up",
        event = "CHAT_MSG_SYSTEM",
        message = "You have gained 30 hit points and 45 mana.",
        expectPlain = "+ 30 Hit Points, + 45 Mana",
    },
    {
        name = "a reputation loss loses its brackets too",
        event = "CHAT_MSG_COMBAT_FACTION_CHANGE",
        message = "Your reputation with [Booty Bay] has decreased by 25.",
        expectPlain = "\226\136\146 25 Reputation: Booty Bay",
    },
    {
        name = "a battle about to begin isn't a result",
        event = "CHAT_MSG_SYSTEM",
        message = "The battle for Wintergrasp is about to begin!",
        expectPlain = "The battle for Wintergrasp is about to begin!",
    },
    {
        name = "combat guild prefix post-process compact",
        path = "post",
        event = "CHAT_MSG_GUILD",
        inCombatLockdown = true,
        message = "|cff40ff40[Guild] Tester: still cleaning|r",
        expectPlain = "[G] Tester: still cleaning",
        requireColor = "|cff40ff40",
        rejectPlain = "[Guild]",
    },
    {
        name = "possessive reputation loss",
        event = "CHAT_MSG_COMBAT_FACTION_CHANGE",
        message = "Your Bloodsail Buccaneers reputation has decreased by 125.",
        expectPlain = "\226\136\146 125 Reputation: Bloodsail Buccaneers",
    },
    {
        name = "nameless level up stays unchanged",
        event = "CHAT_MSG_SYSTEM",
        message = "has reached level 13.",
        expectPlain = "has reached level 13.",
    },
    {
        name = "guild join",
        event = "CHAT_MSG_SYSTEM",
        message = "Uzaemon has joined the guild.",
        expectPlain = "Uzaemon joined the guild",
    },
    {
        name = "guild leave",
        event = "CHAT_MSG_SYSTEM",
        message = "Uzaemon has left the guild.",
        expectPlain = "Uzaemon left the guild",
    },
    {
        name = "friend online notice",
        event = "CHAT_MSG_SYSTEM",
        message = "Dreadwarden has come online.",
        expectPlain = "Dreadwarden came online",
        requireColor = "|cffffd200Dreadwarden came online|r",
    },
    {
        name = "friend offline notice",
        event = "CHAT_MSG_SYSTEM",
        message = "Dreadwarden has gone offline.",
        expectPlain = "Dreadwarden went offline",
        requireColor = "|cffffd200Dreadwarden went offline|r",
    },
    {
        name = "guild online notice",
        event = "CHAT_MSG_SYSTEM",
        message = "Wightwalker has come online.",
        expectPlain = "Wightwalker came online",
        requireColor = "|cff40ff40Wightwalker came online|r",
    },
    {
        name = "guild offline notice",
        event = "CHAT_MSG_SYSTEM",
        message = "Wightwalker has gone offline.",
        expectPlain = "Wightwalker went offline",
        requireColor = "|cff40ff40Wightwalker went offline|r",
    },
    {
        name = "loot method keeps display casing",
        event = "CHAT_MSG_SYSTEM",
        groupMembers = 2,
        message = "Looting changed to free-for-all.",
        expectPlain = "Loot Method: Free for all",
        requireColors = { "|cffffffffLoot Method: |r", "|cffaaaaffFree for all|r" },
    },
    {
        name = "quest accepted",
        event = "CHAT_MSG_SYSTEM",
        message = "Quest accepted: The Missing Diplomat",
        expectPlain = "+ Accepted: The Missing Diplomat",
    },
    {
        name = "quest completed keeps explicit title",
        event = "CHAT_MSG_SYSTEM",
        message = "Quest Completed: The Missing Diplomat",
        expectPlain = "+ Completed: The Missing Diplomat",
    },
    {
        name = "already completed quest stays as written",
        event = "CHAT_MSG_SYSTEM",
        message = "You have completed that quest.",
        expectPlain = "You have completed that quest.",
    },
    {
        name = "quest share of a completed quest stays as written",
        event = "CHAT_MSG_SYSTEM",
        message = "Daddy Zugzug's attempt to share quest \"Amongst the Ruins\" failed. You have completed that quest.",
        expectPlain = "Daddy Zugzug's attempt to share quest \"Amongst the Ruins\" failed. You have completed that quest.",
    },
    {
        name = "completed daily quest stays as written",
        event = "CHAT_MSG_SYSTEM",
        message = "You have completed that daily quest today.",
        expectPlain = "You have completed that daily quest today.",
    },
    {
        name = "missing required quest stays as written",
        event = "CHAT_MSG_SYSTEM",
        message = "You have not completed the required quest.",
        expectPlain = "You have not completed the required quest.",
    },
    {
        name = "retail completed transmog set drops the set",
        event = "CHAT_MSG_SYSTEM",
        isMainline = true,
        message = "You've completed the set |cffff80ff|Htransmogset:4321|h[Head Chef's Uniform (Black)]|h|r.",
        expectPlain = "+ Completed: Head Chef's Uniform (Black)",
        rejectPlain = "the set",
        requireColors = { "|cffffffffCompleted: |r", "|cffff80ff|Htransmogset:4321|hHead Chef's Uniform (Black)|h|r" },
    },
    {
        name = "plain completed transmog set drops the set",
        event = "CHAT_MSG_SYSTEM",
        message = "You've completed the set Head Chef's Uniform (Black).",
        expectPlain = "+ Completed: Head Chef's Uniform (Black)",
        rejectPlain = "the set",
        requireColor = "|cffff80ffHead Chef's Uniform (Black)|r",
    },
    {
        name = "ready check initiated strips realm",
        event = "CHAT_MSG_SYSTEM",
        message = "Mirella-Grobbulus has initiated a ready check.",
        expectPlain = "Mirella initiated ready check",
    },
    {
        name = "not ready strips realm",
        event = "CHAT_MSG_SYSTEM",
        message = "Mirella-Grobbulus is not ready.",
        expectPlain = "Mirella not ready",
    },
    {
        name = "trade request strips realm",
        event = "CHAT_MSG_SYSTEM",
        message = "You have requested to trade with Mirella-Grobbulus.",
        expectPlain = "Requested to trade with Mirella",
    },
    {
        name = "retail money gain post-process hidden",
        path = "post",
        event = "CHAT_MSG_SYSTEM",
        message = "You gained: 1 Gold 23 Silver 45 Copper.",
        expectHidden = true,
    },
    {
        name = "money loot uses the client's coin icon",
        event = "CHAT_MSG_MONEY",
        message = "You loot 5 Copper",
        expectPlain = "+ 5",
        requireColors = { "5|r|A:coin-copper:10:10:2:0|a" },
    },
    {
        name = "money loot shows every coin",
        event = "CHAT_MSG_MONEY",
        message = "You loot 1 Gold, 23 Silver, 45 Copper",
        expectPlain = "+ 1 23 45",
        requireColors = { "1|r|A:coin-gold:10:10:2:0|a ", "23|r|A:coin-silver:10:10:2:0|a ", "45|r|A:coin-copper:10:10:2:0|a" },
    },
    {
        name = "money line survives the post-processor",
        path = "post",
        event = "CHAT_MSG_MONEY",
        message = "+ 5|A:coin-copper:10:10:2:0|a",
        expectPlain = "+ 5",
        requireColors = { "5|A:coin-copper:10:10:2:0|a" },
    },
    {
        name = "money loss uses the minus sign",
        event = "CHAT_MSG_MONEY",
        message = "You paid 5 Copper",
        expectPlain = "\226\136\146 5",
    },
    {
        name = "repair cost uses the minus sign",
        event = "CHAT_MSG_MONEY",
        message = "You paid 7 Copper to repair your items",
        expectPlain = "\226\136\146 7",
    },
    {
        name = "auctionator hidden",
        event = "CHAT_MSG_SYSTEM",
        message = "Auctionator: scan complete",
        expectHidden = true,
    },
    {
        name = "a colored Auctionator line is hidden too",
        event = "CHAT_MSG_SYSTEM",
        message = "|cff00ccffAuctionator: scan complete|r",
        expectHidden = true,
    },
    {
        name = "notify system notice hidden",
        event = "CHAT_MSG_SYSTEM",
        message = "Notify system has been enabled.",
        expectHidden = true,
    },
    {
        name = "joined the queue names the battleground",
        event = "CHAT_MSG_SYSTEM",
        message = "You have joined the queue for Warsong Gulch.",
        expectPlain = "+ Joined the queue: Warsong Gulch",
        requireColor = "|cff4e96f7Warsong Gulch|r",
    },
    {
        name = "joined the queue names a battleground the old list didn't know",
        event = "CHAT_MSG_SYSTEM",
        message = "You have joined the queue for Darkspear Islands.",
        expectPlain = "+ Joined the queue: Darkspear Islands",
    },
    {
        name = "a group joining the queue reads the same",
        event = "CHAT_MSG_SYSTEM",
        message = "Your group has joined the queue for Arathi Basin.",
        expectPlain = "+ Joined the queue: Arathi Basin",
    },
    {
        name = "joining the queue with a role names the battleground only",
        event = "CHAT_MSG_SYSTEM",
        message = "You have joined the queue for Alterac Valley as Healer.",
        expectPlain = "+ Joined the queue: Alterac Valley",
    },
    {
        name = "your death reads like other deaths and keeps the recap link",
        event = "CHAT_MSG_SYSTEM",
        message = "|cff71d5ff|Hdeath:42|h[You died.]|h",
        expectPlain = "You died",
        requireColor = "|cffff4040|Hdeath:42|hYou died|h|r",
    },
    {
        name = "a new raid keeps its line",
        event = "CHAT_MSG_SYSTEM",
        message = "Party converted to Raid",
        expectPlain = "Party converted to Raid",
    },
    {
        name = "the loot method set on a new group",
        event = "CHAT_MSG_SYSTEM",
        message = "Looting set to Group Loot.",
        expectPlain = "Loot Method: Group Loot",
    },
    {
        name = "another loot method",
        event = "CHAT_MSG_SYSTEM",
        message = "Looting set to Need Before Greed.",
        expectPlain = "Loot Method: Need Before Greed",
    },
    {
        name = "the loot threshold in its quality's color",
        event = "CHAT_MSG_SYSTEM",
        message = "Loot threshold set to Uncommon.",
        expectPlain = "Loot Threshold: Uncommon",
        requireColor = "|cff1eff00Uncommon|r",
    },
    {
        name = "a higher loot threshold",
        event = "CHAT_MSG_SYSTEM",
        message = "Loot threshold set to Epic.",
        expectPlain = "Loot Threshold: Epic",
        requireColor = "|cffa335edEpic|r",
    },
    {
        name = "the dungeon difficulty reads like the loot settings",
        event = "CHAT_MSG_SYSTEM",
        groupMembers = 2,
        message = "Dungeon Difficulty set to Normal.",
        expectPlain = "Dungeon Difficulty: Normal",
        requireColors = { "|cffffffffDungeon Difficulty: |r", "|cffaaaaffNormal|r" },
    },
    {
        name = "a heroic dungeon difficulty",
        event = "CHAT_MSG_SYSTEM",
        groupMembers = 2,
        message = "Dungeon Difficulty set to Heroic.",
        expectPlain = "Dungeon Difficulty: Heroic",
        requireColors = { "|cffffffffDungeon Difficulty: |r", "|cffff8000Heroic|r" },
    },
    {
        name = "left the queue uses the minus sign",
        event = "CHAT_MSG_SYSTEM",
        message = "You are no longer queued.",
        expectPlain = "\226\136\146 Left the queue",
    },
    {
        name = "battle countdown: Warsong Gulch",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The battle for Warsong Gulch begins in 1 minute.",
        expectPlain = "Warsong Gulch begins in 1 minute",
        requireColor = "|cff4e96f7Warsong Gulch|r",
    },
    {
        name = "battle countdown: the last seconds drop the war cry",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The battle for Warsong Gulch begins in 30 seconds.  Prepare yourselves!",
        expectPlain = "Warsong Gulch begins in 30 seconds",
    },
    {
        name = "battle countdown: Arathi Basin's wording",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The Battle for Arathi Basin will begin in 1 minute.",
        expectPlain = "Arathi Basin begins in 1 minute",
    },
    {
        name = "battle countdown: Alterac Valley's wording",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "2 minutes until the battle for Alterac Valley begins.",
        expectPlain = "Alterac Valley begins in 2 minutes",
    },
    {
        name = "battle start: Warsong Gulch",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "Let the battle for Warsong Gulch begin!",
        expectPlain = "Warsong Gulch has begun",
    },
    {
        name = "battle start: Arathi Basin",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The Battle for Arathi Basin has begun!",
        expectPlain = "Arathi Basin has begun",
    },
    {
        name = "battle start: a battleground that doesn't name itself",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "Let the battle begin!",
        expectPlain = "The battle has begun",
    },
    {
        name = "battle countdown: a battleground that doesn't name itself",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The battle begins in 2 minutes!",
        expectPlain = "Battle begins in 2 minutes",
    },
    {
        name = "battle countdown: Strand of the Ancients' second round",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "Round 2 of the Battle for the Strand of the Ancients begins in 1 minute.",
        expectPlain = "Round 2 begins in 1 minute",
    },
    {
        name = "battle countdown: the second round's last seconds",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "Round 2 begins in 30 seconds.  Prepare yourselves!",
        expectPlain = "Round 2 begins in 30 seconds",
    },
    {
        name = "flag: taken, Forever and Eye of the Storm",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "Tynande Timpa has taken the flag!",
        expectPlain = "Tynande Timpa took the flag",
        -- No color of its own: the line keeps the announcer's for that side.
        rejectColor = "|c",
    },
    {
        name = "flag: taken by the Horde, in Chat Cleaner's red",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "Tynande Timpa has taken the flag!",
        expectPlain = "Tynande Timpa took the flag",
        -- The Horde announcer's red is a shade off the yell red the rest of
        -- Chat Cleaner's red lines use, so it takes that one.
        requireColor = "|cffff4040Tynande Timpa took the flag|r",
    },
    {
        name = "flag: dropped, Forever and Eye of the Storm",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "The flag has been dropped!",
        expectPlain = "Flag dropped",
    },
    {
        name = "flag: captured by a player, Forever",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "Tynande Timpa has captured the flag!",
        expectPlain = "Tynande Timpa captured the flag",
    },
    {
        name = "flag: captured by a side, Eye of the Storm",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "The Alliance have captured the flag!",
        expectPlain = "Alliance captured the flag",
    },
    {
        name = "flag: picked up, Warsong Gulch",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "The Horde Flag was picked up by Koji-Draenor!",
        expectPlain = "Koji took the Horde flag",
    },
    {
        name = "flag: dropped by a player, Warsong Gulch",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "The Alliance Flag was dropped by Koji!",
        expectPlain = "Koji dropped the Alliance flag",
    },
    {
        name = "flag: returned, Warsong Gulch",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "The Horde Flag was returned to its base by Koji!",
        expectPlain = "Koji returned the Horde flag",
    },
    {
        name = "flag: captured, Warsong Gulch",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "Koji captured the Horde Flag!",
        expectPlain = "Koji captured the Horde flag",
    },
    {
        name = "flag: both back, Warsong Gulch",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The flags are now placed at their bases.",
        expectPlain = "Flags back at their bases",
    },
    {
        name = "base: assaulted, Arathi Basin",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "Koji has assaulted the stables!",
        expectPlain = "Koji assaulted the stables",
    },
    {
        name = "base: defended, Arathi Basin",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "Koji has defended the farm!",
        expectPlain = "Koji defended the farm",
    },
    {
        name = "base: claimed, without the warning after it",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "Koji claims the mine!  If left unchallenged, the Horde will control it in 1 minute!",
        expectPlain = "Koji claimed the mine",
    },
    {
        name = "base: taken by a side, Arathi Basin",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "The Alliance has taken the blacksmith!",
        expectPlain = "Alliance took the blacksmith",
    },
    {
        name = "base: taken, Eye of the Storm",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "The Horde has taken control of the Mage Tower!",
        expectPlain = "Horde took the Mage Tower",
    },
    {
        name = "base: lost, Eye of the Storm",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "The Alliance has lost control of the Draenei Ruins!",
        expectPlain = "Alliance lost the Draenei Ruins",
    },
    {
        name = "score: near victory",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The Horde has gathered 1600 resources, and is near victory!",
        expectPlain = "Horde is near victory: 1600 resources",
    },
    {
        name = "score: Alterac Valley's reinforcements",
        event = "CHAT_MSG_BG_SYSTEM_ALLIANCE",
        message = "The Alliance team is running out of reinforcements!",
        expectPlain = "Alliance is running out of reinforcements",
    },
    {
        name = "score: the winner",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The Horde wins!",
        expectPlain = "Horde wins",
    },
    {
        name = "gate destroyed, Isle of Conquest",
        event = "CHAT_MSG_BG_SYSTEM_NEUTRAL",
        message = "The front gate of the Alliance keep has been destroyed!",
        expectPlain = "Front gate of the Alliance keep destroyed",
    },
    {
        name = "titan portal, Strand of the Ancients",
        event = "CHAT_MSG_BG_SYSTEM_HORDE",
        message = "The Horde captured the titan portal!",
        expectPlain = "Horde captured the titan portal",
    },
    {
        name = "flag: a player saying it isn't the announcer",
        event = "CHAT_MSG_SAY",
        message = "Koji has taken the flag!",
        expectPlain = "Koji has taken the flag!",
    },
    {
        name = "battle start: only the announcer is restyled",
        event = "CHAT_MSG_SAY",
        message = "Let the battle for Warsong Gulch begin!",
        expectPlain = "Let the battle for Warsong Gulch begin!",
    },
    {
        name = "generic reward: Forever's rank points arrive as a reputation line",
        event = "CHAT_MSG_COMBAT_FACTION_CHANGE",
        message = "You gain 100 Rank Points.",
        expectPlain = "+ 100 Rank Points",
    },
    {
        name = "experience lines keep their own styling",
        event = "CHAT_MSG_COMBAT_XP_GAIN",
        message = "You gain 250 experience.",
        expectPlain = "+ 250 EXP",
    },
    {
        name = "generic reward: arena points",
        event = "CHAT_MSG_COMBAT_HONOR_GAIN",
        message = "You have been awarded 5 arena points.",
        expectPlain = "+ 5 arena points",
        requireColor = "|cff00aeef",
    },
    {
        name = "generic reward: a server's own reward line",
        event = "CHAT_MSG_SYSTEM",
        message = "You have received 5 Bonus Tokens.",
        expectPlain = "+ 5 Bonus Tokens",
    },
    {
        name = "generic reward: a name with honor in it is not honor points",
        event = "CHAT_MSG_SYSTEM",
        message = "You have received 5 Honor Hold Favors.",
        expectPlain = "+ 5 Honor Hold Favors",
    },
    {
        name = "generic reward: players saying it stays chat",
        event = "CHAT_MSG_SAY",
        message = "You receive 5 tokens",
        expectPlain = "You receive 5 tokens",
    },
    {
        name = "a linked stack you loot keeps its count",
        event = "CHAT_MSG_LOOT",
        message = "You receive loot: |cffffffff|Hitem:2589::::::::1:::::::|h[Linen Cloth]|h|rx5.",
        expectPlain = "+ [Linen Cloth] (5)",
    },
    {
        name = "a scroll in a loot line isn't a roll",
        event = "CHAT_MSG_LOOT",
        message = "Loot: Scroll of Agility",
        expectPlain = "Loot + Scroll of Agility",
    },
    {
        name = "group loot leaves the realm off",
        event = "CHAT_MSG_LOOT",
        message = "Malagas-Grobbulus receives loot: Linen Clothx5.",
        expectPlain = "Malagas + Linen Cloth (5)",
    },
    {
        name = "a currency in the money receipt's wording isn't money",
        event = "CHAT_MSG_CURRENCY",
        message = "You gained: Honor x5",
        expectPlain = "+ Honor x5",
    },
    {
        name = "a money receipt with a thousands separator",
        event = "CHAT_MSG_CURRENCY",
        message = "You gained: 1,234 gold",
        expectPlain = "+ 1234 0 0",
    },
    {
        name = "a refund names the item and count",
        event = "CHAT_MSG_SYSTEM",
        message = "You are refunded: Badge of Justice x10.",
        expectPlain = "Refunded: Badge of Justice (10)",
    },
    {
        name = "a word starting with a coin name isn't money",
        event = "CHAT_MSG_SYSTEM",
        message = "You have received 5 Golden Tokens.",
        expectPlain = "+ 5 Golden Tokens",
    },
    {
        name = "linked arena points get their own line",
        event = "CHAT_MSG_CURRENCY",
        message = "You receive currency: |cffa335ee|Hcurrency:1900:0|h[Arena Points]|h|r x5",
        expectPlain = "+ Arena Points: 5",
    },
    {
        name = "a cancelled auction's label is white",
        event = "CHAT_MSG_SYSTEM",
        message = "Auction cancelled: Linen Cloth",
        expectPlain = "\226\136\146 Auction cancelled: Linen Cloth",
        requireColor = "|cffffffffAuction cancelled:",
    },
    {
        name = "player chat that reads like a group notice stays chat",
        event = "CHAT_MSG_SAY",
        message = "Party converted to Raid",
        expectPlain = "Party converted to Raid",
        rejectColor = "|cff",
    },
    {
        name = "player chat that reads like a hidden notice still shows",
        event = "CHAT_MSG_GUILD",
        message = "Joined Channel: lol",
        expectPlain = "Joined Channel: lol",
    },
    {
        name = "player chat keeps its spacing and percent signs",
        event = "CHAT_MSG_WHISPER",
        message = "need 2x5 linen, 100%s sure",
        expectPlain = "need 2x5 linen, 100%s sure",
    },
    {
        name = "generic reward: party chat stays chat",
        event = "CHAT_MSG_PARTY",
        message = "You have been awarded 5 tokens",
        expectPlain = "You have been awarded 5 tokens",
    },
    {
        name = "generic reward: whispers stay chat",
        event = "CHAT_MSG_WHISPER",
        message = "You gain 5 levels",
        expectPlain = "You gain 5 levels",
    },
    {
        name = "generic reward: only from the start of the line",
        event = "CHAT_MSG_SYSTEM",
        message = "Koji says You receive 5 tokens",
        expectPlain = "Koji says You receive 5 tokens",
    },
    {
        name = "generic reward: a number and earned somewhere in a line is no reward",
        event = "CHAT_MSG_SYSTEM",
        message = "At least 3 out of 5 players in your group are members of Foo. Guild achievements can be earned.",
        expectPlain = "At least 3 out of 5 players in your group are members of Foo. Guild achievements can be earned.",
    },
}

local failures = {}
local additionalChecks = 0

for _, fixture in ipairs(fixtures) do
    local hidden, out
    groupMembers = fixture.groupMembers or 0
    inRaid = fixture.inRaid or false
    inCombatLockdown = fixture.inCombatLockdown == true
    Carpenter.Client.isMainline = fixture.isMainline == true
    if fixture.path == "post" then
        local frame = {}
        local captured = nil
        local function originalAddMessage(_, message)
            captured = message
        end
        postProcessor.ProcessMessage(frame, originalAddMessage, fixture.message, {})
        hidden = captured == nil
        out = captured
    else
        hidden, out = filter(nil, fixture.event, fixture.message, fixture.author or "")
    end
    local outPlain = plain(out)

    if fixture.expectHidden then
        if hidden ~= true then
            failures[#failures + 1] = fixture.name .. ": expected hidden"
        end
    elseif hidden == true then
        failures[#failures + 1] = fixture.name .. ": unexpectedly hidden"
    elseif outPlain ~= fixture.expectPlain then
        failures[#failures + 1] = fixture.name .. ": expected [" .. fixture.expectPlain .. "] got [" .. tostring(outPlain) .. "]"
    elseif fixture.rejectPlain and outPlain and outPlain:find(fixture.rejectPlain, 1, true) then
        failures[#failures + 1] = fixture.name .. ": output used rejected text " .. fixture.rejectPlain
    elseif fixture.requireColor and (not out or not out:find(fixture.requireColor, 1, true)) then
        failures[#failures + 1] = fixture.name .. ": output did not include required color " .. fixture.requireColor
    elseif fixture.requireColors then
        for _, requiredColor in ipairs(fixture.requireColors) do
            if not out or not out:find(requiredColor, 1, true) then
                failures[#failures + 1] = fixture.name .. ": output did not include required color " .. requiredColor
                break
            end
        end
    elseif fixture.rejectColor and out and out:find(fixture.rejectColor, 1, true) then
        failures[#failures + 1] = fixture.name .. ": output used rejected color " .. fixture.rejectColor
    end
end
inCombatLockdown = false
Carpenter.Client.isMainline = false

-- A profession rank teaches two spells with one name, and the game announces
-- both: the second line is dropped, per chat frame and only for a moment.
do
    local frameA, frameB = {}, {}
    local first = "You have learned a new spell: |cff71d5ff|Hspell:7731|h[Fishing]|h|r."
    local second = "You have learned a new spell: |cff71d5ff|Hspell:7733|h[Fishing]|h|r."
    local function Learn(frame, message)
        local hidden, out = filter(frame, "CHAT_MSG_SYSTEM", message, "")
        additionalChecks = additionalChecks + 1
        return hidden, plain(out)
    end
    local function expectShown(label, hidden, out, expected)
        if hidden == true or out ~= expected then
            failures[#failures + 1] = "learned twice: " .. label .. ", got hidden=" .. tostring(hidden) .. " [" .. tostring(out) .. "]"
        end
    end

    now = now + 100
    local hidden, out = Learn(frameA, first)
    expectShown("the first line should show", hidden, out, "+ Learned: [Fishing]")
    -- The same message reaches every chat frame showing system messages.
    hidden, out = Learn(frameB, first)
    expectShown("another chat frame should show its own copy", hidden, out, "+ Learned: [Fishing]")
    hidden = Learn(frameA, second)
    if hidden ~= true then
        failures[#failures + 1] = "learned twice: the same name again should be dropped"
    end
    hidden, out = Learn(frameA, "You have learned a new spell: |cff71d5ff|Hspell:45694|h[Fish Bowl]|h|r.")
    expectShown("a different name should show", hidden, out, "+ Learned: [Fish Bowl]")
    now = now + 10
    hidden, out = Learn(frameA, first)
    expectShown("the same name later should show again", hidden, out, "+ Learned: [Fishing]")

    -- The ranked line shows and the bare name that follows it is dropped.
    now = now + 100
    hidden, out = Learn(frameA, "You have learned a new spell: |cff71d5ff|Hspell:3102|h[Cooking (Journeyman)]|h|r.")
    expectShown("the ranked line should show", hidden, out, "+ Learned: [Cooking (Journeyman)]")
    hidden = Learn(frameA, "You have learned a new spell: |cff71d5ff|Hspell:3413|h[Cooking]|h|r.")
    if hidden ~= true then
        failures[#failures + 1] = "learned twice: the bare name after its ranked line should be dropped"
    end

    -- Two ranks of one spell are separate lessons.
    now = now + 100
    hidden, out = Learn(frameA, "You have learned a new spell: |cff71d5ff|Hspell:1757|h[Sinister Strike (Rank 2)]|h|r.")
    expectShown("rank 2 should show", hidden, out, "+ Learned: [Sinister Strike (Rank 2)]")
    hidden, out = Learn(frameA, "You have learned a new spell: |cff71d5ff|Hspell:1758|h[Sinister Strike (Rank 3)]|h|r.")
    expectShown("rank 3 right after rank 2 should show", hidden, out, "+ Learned: [Sinister Strike (Rank 3)]")
    now = now + 100
end

do
    local emoteSenders = {
        { "You bow before Toxic Masculnity.", "T", "" },
        { "You bow before Holy Capone.", "T", "T" },
        { "Merrek Grimaldus salutes you with respect.", "Merrek Grimaldus", "Merrek Grimaldus" },
        { "Merrek salutes you with respect.", "Merrek", "Merrek" },
        { "Ann waves at Anneliese.", "Ann", "Ann" },
        { "Anneliese waves at you.", "Ann", "" },
    }
    for _, case in ipairs(emoteSenders) do
        local hidden, out, author = filter(nil, "CHAT_MSG_TEXT_EMOTE", case[1], case[2])
        if hidden == true or out ~= case[1] then
            failures[#failures + 1] = "text emote must pass through unchanged: " .. case[1]
        elseif author ~= case[3] then
            failures[#failures + 1] = "text emote sender for [" .. case[1] .. "] expected [" .. case[3] .. "] got [" .. tostring(author) .. "]"
        end
    end
end

do
    local keys = {
        "LOOT_ITEM",
        "LOOT_ITEM_MULTIPLE",
        "LOOT_ITEM_PUSHED",
        "LOOT_ITEM_PUSHED_MULTIPLE",
        "LOOT_ITEM_SELF",
        "LOOT_ITEM_SELF_MULTIPLE",
        "LOOT_ITEM_PUSHED_SELF",
        "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
        "LOOT_ITEM_CREATED_SELF",
        "LOOT_ITEM_CREATED_SELF_MULTIPLE",
        "CREATED_ITEM",
        "CREATED_ITEM_MULTIPLE",
    }
    local saved = {}
    for _, key in ipairs(keys) do
        saved[key] = _G[key]
        _G[key] = nil
    end

    LOOT_ITEM = "Beute: %2$s fuer %1$s."
    LOOT_ITEM_MULTIPLE = "Beute: %2$sx%3$d fuer %1$s."
    LOOT_ITEM_SELF = "Erhalten: %s."
    LOOT_ITEM_SELF_MULTIPLE = "Erhalten: %sx%d."

    local loot = ns.Private.ChatCleanerLoot
    local countColor = "|cffc8c8c8"
    local localizedFormatter = loot.Create()

    local groupOut = localizedFormatter.FormatGroupLootMessage("CHAT_MSG_LOOT", "Beute: Seidenstoff fuer Malagas.", "")
    additionalChecks = additionalChecks + 1
    if plain(groupOut) ~= "Malagas + Seidenstoff" then
        failures[#failures + 1] = "localized group loot format: expected [Malagas + Seidenstoff] got [" .. tostring(plain(groupOut)) .. "]"
    end

    local groupStackOut = localizedFormatter.FormatGroupLootMessage("CHAT_MSG_LOOT", "Beute: Seidenstoffx3 fuer Malagas.", "")
    additionalChecks = additionalChecks + 1
    if plain(groupStackOut) ~= "Malagas + Seidenstoff (3)" then
        failures[#failures + 1] = "localized group loot stack format: expected [Malagas + Seidenstoff (3)] got [" .. tostring(plain(groupStackOut)) .. "]"
    end

    local selfOut = localizedFormatter.FormatSelfLootMessage("CHAT_MSG_LOOT", "Erhalten: Malachitx3.")
    additionalChecks = additionalChecks + 1
    if plain(selfOut) ~= "+ Malachit (3)" then
        failures[#failures + 1] = "localized self loot stack format: expected [+ Malachit (3)] got [" .. tostring(plain(selfOut)) .. "]"
    end

    for _, key in ipairs(keys) do
        _G[key] = saved[key]
    end
end

-- "You have selected" is a roll only when a roll type follows; the mount
-- journal's line once came out as "You CHAT_ROLL_NO this area".
do
    local message = "You have selected no favorite mounts appropriate for this area."
    local hide, out = filter(nil, "CHAT_MSG_SYSTEM", message, "", "", "", "", "", 0, 0, "", 0, 1, "")
    additionalChecks = additionalChecks + 1
    if hide or out ~= message then
        failures[#failures + 1] = "selected without a roll type: expected the line untouched, got [" .. tostring(out) .. "]"
    end
end

-- Roll results on other clients take their type from Blizzard's global, not
-- from English words in the message.
do
    local keys = { "LOOT_ROLL_NEED", "LOOT_ROLL_GREED", "LOOT_ROLL_DISENCHANT", "LOOT_ROLL_WON" }
    local saved = {}
    for _, key in ipairs(keys) do saved[key] = _G[key] end

    LOOT_ROLL_NEED = "%s hat 'Bedarf' für: %s ausgewählt"
    LOOT_ROLL_GREED = "%s hat 'Gier' für: %s ausgewählt"
    LOOT_ROLL_DISENCHANT = "%s hat 'Entzauberung' für: %s ausgewählt"
    LOOT_ROLL_WON = "%s gewinnt: %s"

    local loot = ns.Private.ChatCleanerLoot
    local localizedFormatter = loot.Create()

    local cases = {
        { "Malagas hat 'Bedarf' für: [Seidenstoff] ausgewählt", "Malagas Need Seidenstoff" },
        { "Malagas hat 'Entzauberung' für: [Seidenstoff] ausgewählt", "Malagas Disenchant Seidenstoff" },
        { "Malagas gewinnt: [Seidenstoff]", "Malagas won Seidenstoff" },
    }
    for _, case in ipairs(cases) do
        local out = localizedFormatter.FormatLootRollMessage("CHAT_MSG_LOOT", case[1])
        additionalChecks = additionalChecks + 1
        if plain(out) ~= case[2] then
            failures[#failures + 1] = "localized roll: expected [" .. case[2] .. "] got [" .. tostring(plain(out)) .. "]"
        end
    end

    for _, key in ipairs(keys) do _G[key] = saved[key] end
end

do
    local hookCalls = 0
    local restoreCalls = 0
    _G.ChatFrame1._fixtureHooked = nil

    local lifecycle = ns.Private.ChatCleanerLifecycle.Create({
        FilterImpl = function() return false, "", "" end,
        HookChatFrameAddMessage = function(frame)
            if frame ~= _G.ChatFrame1 or frame._fixtureHooked then return end
            frame._fixtureHooked = true
            hookCalls = hookCalls + 1
        end,
        RestoreChatFrameAddMessage = function(frame)
            if frame ~= _G.ChatFrame1 then return end
            frame._fixtureHooked = false
            restoreCalls = restoreCalls + 1
        end,
    })

    inCombatLockdown = true
    lifecycle.Enable()
    additionalChecks = additionalChecks + 1
    if hookCalls ~= 1 then
        failures[#failures + 1] = "chat cleaner lifecycle: expected post-process hook while in combat"
    end

    lifecycle.Disable()
    inCombatLockdown = false
    additionalChecks = additionalChecks + 1
    if restoreCalls ~= 1 then
        failures[#failures + 1] = "chat cleaner lifecycle: expected post-process restore on disable"
    end
end

do
    local originalChatFrame = _G.ChatFrame1
    local captured = {}
    local frame = {
        AddMessage = function(_, message)
            captured[#captured + 1] = message
        end,
    }
    _G.ChatFrame1 = frame

    local lifecycle = ns.Private.ChatCleanerLifecycle.Create({
        FilterImpl = function() return false, "", "" end,
        HookChatFrameAddMessage = postProcessor.HookChatFrameAddMessage,
        RestoreChatFrameAddMessage = postProcessor.RestoreChatFrameAddMessage,
    })

    inCombatLockdown = true
    lifecycle.Enable()
    frame:AddMessage("|cff40ff40[Guild] Tester: still cleaning|r")
    frame:AddMessage("Lionginas died of fatigue in The Merchant Coast! They were level 32")
    lifecycle.Disable()
    inCombatLockdown = false
    _G.ChatFrame1 = originalChatFrame

    additionalChecks = additionalChecks + 1
    if plain(captured[1]) ~= "[G] Tester: still cleaning" then
        failures[#failures + 1] = "chat cleaner lifecycle combat guild: expected compact guild prefix got [" .. tostring(plain(captured[1])) .. "]"
    end

    additionalChecks = additionalChecks + 1
    if plain(captured[2]) ~= "Lionginas died from fatigue! Level 32" then
        failures[#failures + 1] = "chat cleaner lifecycle combat death: expected formatted death got [" .. tostring(plain(captured[2])) .. "]"
    end
end

do
    local calls = 0
    local original = function() calls = calls + 1 end
    local frame = { AddMessage = original }

    postProcessor.HookChatFrameAddMessage(frame)
    additionalChecks = additionalChecks + 1
    if frame.AddMessage == original or frame._CP_AddMessageHooked ~= true then
        failures[#failures + 1] = "post-process hook restore: expected hook to install"
    end

    postProcessor.RestoreChatFrameAddMessage(frame)
    additionalChecks = additionalChecks + 1
    if frame.AddMessage ~= original or frame._CP_AddMessageHooked ~= false then
        failures[#failures + 1] = "post-process hook restore: expected original AddMessage to be restored"
    end

    postProcessor.HookChatFrameAddMessage(frame)
    postProcessor.RestoreChatFrameAddMessage(frame)
    additionalChecks = additionalChecks + 1
    if frame.AddMessage ~= original or calls ~= 0 then
        failures[#failures + 1] = "post-process hook restore: expected rehook to keep original AddMessage"
    end
end

do
    local printed = {}
    local originalPrint = print
    print = function(message)
        printed[#printed + 1] = tostring(message)
    end

    local session = ns.Private.ChatCleanerSessions.Create()
    local onMerchantEvent = session.merchantFrame._scripts.OnEvent
    if type(onMerchantEvent) == "function" then
        currentMoney = 10000
        onMerchantEvent(session.merchantFrame, "MERCHANT_SHOW")
        currentMoney = 12500
        onMerchantEvent(session.merchantFrame, "PLAYER_ENTERING_WORLD")
        onMerchantEvent(session.merchantFrame, "MERCHANT_CLOSED")
    else
        failures[#failures + 1] = "merchant zoning guard: merchant session event handler was not registered"
    end

    print = originalPrint

    additionalChecks = additionalChecks + 1
    if type(onMerchantEvent) == "function" and #printed ~= 0 then
        failures[#failures + 1] = "merchant zoning guard: expected no summary got " .. tostring(#printed)
    end
end

do
    local printed = {}
    local originalPrint = print
    print = function(message)
        printed[#printed + 1] = tostring(message)
    end

    local session = ns.Private.ChatCleanerSessions.Create()
    local onMerchantEvent = session.merchantFrame._scripts.OnEvent
    if type(onMerchantEvent) == "function" then
        currentMoney = 10000
        onMerchantEvent(session.merchantFrame, "MERCHANT_SHOW")
        currentMoney = 12500
        onMerchantEvent(session.merchantFrame, "MERCHANT_CLOSED")
        onMerchantEvent(session.merchantFrame, "MERCHANT_CLOSED")
    else
        failures[#failures + 1] = "merchant double close: merchant session event handler was not registered"
    end

    print = originalPrint

    additionalChecks = additionalChecks + 1
    if type(onMerchantEvent) == "function" and #printed ~= 1 then
        failures[#failures + 1] = "merchant double close: expected 1 summary got " .. tostring(#printed)
    elseif type(onMerchantEvent) == "function" and plain(printed[1]) ~= "+ 25 0" then
        failures[#failures + 1] = "merchant double close: expected [+ 25 0] got [" .. tostring(plain(printed[1])) .. "]"
    end
end

-- Sales and repairs pay out a moment after they're asked for, sometimes
-- after the merchant has closed. The summary waits for them, so junk money
-- still on its way never reads as money spent, and a repair still being
-- charged never reads as money made.
do
    local printed = {}
    local originalPrint = print
    print = function(message) printed[#printed + 1] = plain(tostring(message)) end
    local realTimer = C_Timer
    local timers = {}
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    local function RunTimers()
        local pending = timers
        timers = {}
        for _, callback in ipairs(pending) do callback() end
    end
    local function Check(label, expected)
        additionalChecks = additionalChecks + 1
        local got = table.concat(printed, " / ")
        if got ~= expected then
            failures[#failures + 1] = "merchant settling, " .. label .. ": expected [" .. expected .. "] got [" .. got .. "]"
        end
    end

    local session = ns.Private.ChatCleanerSessions.Create()
    local frame = session.merchantFrame
    local onEvent = frame._scripts.OnEvent
    local state = Carpenter.MerchantState

    -- Closed before the junk money came: nothing until it does, then nothing
    -- to add, since Sell Junk already said it.
    currentMoney = 10000
    onEvent(frame, "MERCHANT_SHOW")
    state.autoSoldJunk, state.autoSoldAmount = true, 5960
    onEvent(frame, "MERCHANT_CLOSED")
    Check("junk money not in yet", "")
    currentMoney = 15960
    onEvent(frame, "PLAYER_MONEY")
    Check("junk money arrives after closing", "")
    RunTimers()
    Check("the wait runs out after it arrived", "")

    -- The money never comes (a sale the server refused): still no minus.
    printed = {}
    RunTimers()
    currentMoney = 10000
    onEvent(frame, "MERCHANT_SHOW")
    state.autoSoldJunk, state.autoSoldAmount = true, 5960
    onEvent(frame, "MERCHANT_CLOSED")
    RunTimers()
    Check("junk money that never comes", "")

    -- A real purchase still shows, with the junk money already in.
    printed = {}
    currentMoney = 10000
    onEvent(frame, "MERCHANT_SHOW")
    state.autoSoldJunk, state.autoSoldAmount = true, 5960
    currentMoney = 15960
    onEvent(frame, "PLAYER_MONEY")
    currentMoney = 13960
    onEvent(frame, "PLAYER_MONEY")
    onEvent(frame, "MERCHANT_CLOSED")
    Check("a purchase beside the junk sale", "\226\136\146 20 0")
    RunTimers()

    -- A purchase while the junk money is still on its way.
    printed = {}
    currentMoney = 10000
    onEvent(frame, "MERCHANT_SHOW")
    state.autoSoldJunk, state.autoSoldAmount = true, 5960
    currentMoney = 8000
    onEvent(frame, "PLAYER_MONEY")
    onEvent(frame, "MERCHANT_CLOSED")
    Check("waiting with a purchase made", "")
    currentMoney = 13960
    onEvent(frame, "PLAYER_MONEY")
    Check("the purchase once the junk money is in", "\226\136\146 20 0")
    RunTimers()

    -- A repair charged after closing isn't money made.
    printed = {}
    currentMoney = 10000
    onEvent(frame, "MERCHANT_SHOW")
    state.autoRepaired, state.autoRepairAmount = true, -1000
    onEvent(frame, "MERCHANT_CLOSED")
    Check("repair not charged yet", "")
    currentMoney = 9000
    onEvent(frame, "PLAYER_MONEY")
    Check("repair charged after closing", "")
    RunTimers()

    -- Opening another merchant while one still waits sums the first one up.
    printed = {}
    currentMoney = 10000
    onEvent(frame, "MERCHANT_SHOW")
    state.autoSoldJunk, state.autoSoldAmount = true, 5960
    currentMoney = 7000
    onEvent(frame, "PLAYER_MONEY")
    onEvent(frame, "MERCHANT_CLOSED")
    onEvent(frame, "MERCHANT_SHOW")
    Check("the next merchant sums up the waiting one", "\226\136\146 30 0")
    onEvent(frame, "MERCHANT_CLOSED")
    RunTimers()
    Check("and the next visit stands on its own", "\226\136\146 30 0")

    C_Timer = realTimer
    print = originalPrint
end

-- A big purchase gets its summary too (spending more than you have left
-- used to print nothing), and the mailbox sums up what you took from it.
do
    local printed = {}
    local originalPrint = print
    print = function(message) printed[#printed + 1] = plain(tostring(message)) end

    local session = ns.Private.ChatCleanerSessions.Create()
    local onMerchantEvent = session.merchantFrame._scripts.OnEvent
    currentMoney = 10000
    onMerchantEvent(session.merchantFrame, "MERCHANT_SHOW")
    currentMoney = 4000
    onMerchantEvent(session.merchantFrame, "MERCHANT_CLOSED")

    local onMailEvent = session.mailTracker._scripts.OnEvent
    onMailEvent(session.mailTracker, "MAIL_SHOW")
    currentMoney = 4500
    onMailEvent(session.mailTracker, "PLAYER_MONEY")
    currentMoney = 4700
    onMailEvent(session.mailTracker, "PLAYER_MONEY")
    onMailEvent(session.mailTracker, "MAIL_CLOSED")
    onMailEvent(session.mailTracker, "MAIL_CLOSED")
    print = originalPrint

    additionalChecks = additionalChecks + 1
    if table.concat(printed, " / ") ~= "\226\136\146 60 0 / + 7 0" then
        failures[#failures + 1] = "sessions: expected [\226\136\146 60 0 / + 7 0] got [" .. table.concat(printed, " / ") .. "]"
    end
end

-- Retail and Forever open the mailbox through the interaction manager and
-- never send MAIL_SHOW, so the money taken from Forever's auction mail went
-- unsummed. Only the mailbox's interaction counts. TBC Anniversary doesn't
-- always send MAIL_CLOSED, so the mail window closing sums up too.
do
    local printed = {}
    local originalPrint = print
    print = function(message) printed[#printed + 1] = plain(tostring(message)) end
    local realEnum, realMailFrame = Enum, MailFrame
    local MAIL, MERCHANT = 17, 5
    Enum = { PlayerInteractionType = { MailInfo = MAIL, Merchant = MERCHANT } }
    MailFrame = nil

    local session = ns.Private.ChatCleanerSessions.Create()
    session:Enable()
    local tracker = session.mailTracker
    local onMail = tracker._scripts.OnEvent
    additionalChecks = additionalChecks + 1
    if not (tracker._events.PLAYER_INTERACTION_MANAGER_FRAME_SHOW and tracker._events.PLAYER_INTERACTION_MANAGER_FRAME_HIDE) then
        failures[#failures + 1] = "mail sessions: the interaction manager's mailbox should be watched"
    end
    currentMoney = 10000
    onMail(tracker, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", MERCHANT)
    currentMoney = 10500
    onMail(tracker, "PLAYER_MONEY")
    onMail(tracker, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", MAIL)
    currentMoney = 60500
    onMail(tracker, "PLAYER_MONEY")
    onMail(tracker, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", MERCHANT)
    onMail(tracker, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", MAIL)
    onMail(tracker, "MAIL_CLOSED")

    -- Classic: MAIL_SHOW, then the mail window closes with no MAIL_CLOSED.
    local onHide = {}
    MailFrame = { HookScript = function(_, script, handler) onHide[#onHide + 1] = script == "OnHide" and handler end }
    Enum = nil
    local classic = ns.Private.ChatCleanerSessions.Create()
    classic:Enable()
    local classicTracker = classic.mailTracker
    local onClassicMail = classicTracker._scripts.OnEvent
    additionalChecks = additionalChecks + 1
    if classicTracker._events.PLAYER_INTERACTION_MANAGER_FRAME_SHOW then
        failures[#failures + 1] = "mail sessions: a client without the interaction manager should not watch it"
    end
    for visit, taken in ipairs({ 300, 100 }) do
        onClassicMail(classicTracker, "MAIL_SHOW")
        currentMoney = currentMoney + taken
        onClassicMail(classicTracker, "PLAYER_MONEY")
        for _, handler in ipairs(onHide) do handler(MailFrame) end
        if visit == 1 then onClassicMail(classicTracker, "MAIL_CLOSED") end
    end

    print = originalPrint
    Enum, MailFrame = realEnum, realMailFrame
    additionalChecks = additionalChecks + 2
    if table.concat(printed, " / ") ~= "+ 5 0 0 / + 3 0 / + 1 0" then
        failures[#failures + 1] = "mail sessions: expected [+ 5 0 0 / + 3 0 / + 1 0] got [" .. table.concat(printed, " / ") .. "]"
    end
    if #onHide ~= 1 then
        failures[#failures + 1] = "mail sessions: the mail window should be hooked once, got " .. #onHide
    end
end

do
    -- Turning Chat Cleaner off restores everything it changed.
    local originalEditBox = _G.ChatFrame1EditBox
    local region = {
        texture = "Interface\\ChatFrame\\UI-ChatInputBorder-Left",
        alpha = 0.8,
        coords = { 0, 1, 0, 1, 0.25, 1, 0.25, 0 },
    }
    function region:IsObjectType(objectType) return objectType == "Texture" end
    function region:GetTexture() return self.texture end
    function region:SetTexture(texture) self.texture = texture end
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(alpha) self.alpha = alpha end
    function region:GetTexCoord() return unpack(self.coords) end
    function region:SetTexCoord(...) self.coords = { ... } end
    _G.ChatFrame1EditBox = { GetRegions = function() return region end }

    local blizzardLevelUp = "Congratulations, you have reached level %d!"
    _G.LEVEL_UP = blizzardLevelUp
    _G.CHAT_FLAG_AFK = "<Away>"
    _G.CHAT_FLAG_DND = "<Busy>"

    local lifecycle = ns.Private.ChatCleanerLifecycle.Create({
        FilterImpl = function() return false, "", "" end,
    })

    -- Blizzard's own strings are never rewritten: its chat formatter reads
    -- them, and on Retail and Forever that would taint it.
    lifecycle.Enable()
    additionalChecks = additionalChecks + 1
    if region.texture ~= nil or region.alpha ~= 0 then
        failures[#failures + 1] = "chat cleaner revert: expected enable to restyle the edit box"
    end
    additionalChecks = additionalChecks + 1
    if _G.LEVEL_UP ~= blizzardLevelUp or _G.CHAT_FLAG_AFK ~= "<Away>" or _G.CHAT_FLAG_DND ~= "<Busy>" then
        failures[#failures + 1] = "chat cleaner revert: enable rewrote Blizzard's level-up or AFK/DND strings"
    end

    region.coords = { 0, 0, 0, 0, 0, 0, 0, 0 }
    lifecycle.Disable()
    additionalChecks = additionalChecks + 1
    if region.texture ~= "Interface\\ChatFrame\\UI-ChatInputBorder-Left" or region.alpha ~= 0.8 or region.coords[5] ~= 0.25 then
        failures[#failures + 1] = "chat cleaner revert: expected edit box texture, alpha and coords restored"
    end

    _G.ChatFrame1EditBox = originalEditBox
end

do
    -- Show Input Box Texture keeps the edit box as Blizzard drew it, and
    -- switching it while Chat Cleaner is on applies right away.
    local originalEditBox = _G.ChatFrame1EditBox
    local blizzardTexture = "Interface\\ChatFrame\\UI-ChatInputBorder-Left"
    local region = { texture = blizzardTexture, alpha = 1, coords = { 0, 1, 0, 1, 0, 1, 0, 1 } }
    function region:IsObjectType(objectType) return objectType == "Texture" end
    function region:GetTexture() return self.texture end
    function region:SetTexture(texture) self.texture = texture end
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(alpha) self.alpha = alpha end
    function region:GetTexCoord() return unpack(self.coords) end
    function region:SetTexCoord(...) self.coords = { ... } end
    _G.ChatFrame1EditBox = { GetRegions = function() return region end }

    CarpenterDB = { chatEditBoxTextureEnabled = true }
    local lifecycle = ns.Private.ChatCleanerLifecycle.Create({
        FilterImpl = function() return false, "", "" end,
    })

    lifecycle.ApplyEditBox()
    additionalChecks = additionalChecks + 1
    if region.texture ~= blizzardTexture or region.alpha ~= 1 then
        failures[#failures + 1] = "edit box texture: switching the option before Chat Cleaner is on should change nothing"
    end

    lifecycle.Enable()
    additionalChecks = additionalChecks + 1
    if region.texture ~= blizzardTexture or region.alpha ~= 1 then
        failures[#failures + 1] = "edit box texture: expected the texture kept when the option is on"
    end

    CarpenterDB.chatEditBoxTextureEnabled = false
    lifecycle.ApplyEditBox()
    additionalChecks = additionalChecks + 1
    if region.texture ~= nil or region.alpha ~= 0 then
        failures[#failures + 1] = "edit box texture: expected the texture hidden once the option is off"
    end

    CarpenterDB.chatEditBoxTextureEnabled = true
    lifecycle.ApplyEditBox()
    additionalChecks = additionalChecks + 1
    if region.texture ~= blizzardTexture or region.alpha ~= 1 then
        failures[#failures + 1] = "edit box texture: expected the texture back once the option is on again"
    end

    lifecycle.Disable()
    CarpenterDB = nil
    _G.ChatFrame1EditBox = originalEditBox
end

-- The post-processor leaves players' words alone: only the prefix, the link
-- brackets and the AFK flag. A party line from a cross-realm player saying
-- "I roll 100" kept being read as a roll and broke the player's link. The
-- game colors chat lines through AddMessage, so the text has no color code.
do
    local realPartyID = ChatTypeInfo.PARTY.id
    ChatTypeInfo.PARTY.id = 2
    ChatTypeInfo.TEXT_EMOTE = { r = 1, g = 0.5, b = 0.25, id = 13 }
    local captured
    postProcessor.ProcessMessage({}, function(_, text) captured = text end,
        "|Hchannel:PARTY|h[Party]|h |Hplayer:Bob-Realm:5:PARTY|h[Bob-Realm]|h: I roll 100",
        { n = 4, 0.67, 0.67, 1, 2 })
    additionalChecks = additionalChecks + 1
    if plain(captured) ~= "P Bob-Realm: I roll 100" or not tostring(captured):find("|Hplayer:Bob-Realm:5:PARTY|h", 1, true) then
        failures[#failures + 1] = "post-process: a player's party line should keep its words and link, got [" .. tostring(captured) .. "]"
    end

    -- Senders take their class color from their chat line, whatever the
    -- game's chat settings say; a name the game colored keeps its color.
    C_ChatInfo = { GetChatLineSenderGUID = function(lineID)
        return ({ [5] = "Player-1-BOB", [6] = "Player-1-STRANGER" })[lineID]
    end }
    GetPlayerInfoByGUID = function(guid)
        if guid == "Player-1-BOB" then return "Mage", "MAGE" end
    end
    local mage = "|cff3fc6ea"
    local function PlayerLine(text, typeID)
        local out
        postProcessor.ProcessMessage({}, function(_, line) out = line end, text, { n = 4, 1, 1, 1, typeID })
        return out
    end
    local senderChecks = {
        { "|Hchannel:PARTY|h[Party]|h |Hplayer:Bob-Realm:5:PARTY|h[Bob-Realm]|h: inc",
            "|Hplayer:Bob-Realm:5:PARTY|h" .. mage .. "Bob-Realm|r|h: inc", "a party sender in class color" },
        { "|Hplayer:Bob:5:TEXT_EMOTE|hBob|h cheers at Friday!", "|Hplayer:Bob:5:TEXT_EMOTE|h" .. mage .. "Bob|r|h cheers",
            "a text emote's sender in class color", 13 },
        { "|Hplayer:Bob:5:PARTY|h[|cffaabbccBob|r]|h: hi", "|Hplayer:Bob:5:PARTY|h|cffaabbccBob|r|h: hi",
            "a name the game colored keeps its color" },
        { "|Hplayer:Odd:6:PARTY|h[Odd]|h: hi", "|Hplayer:Odd:6:PARTY|hOdd|h: hi", "a sender with no known class stays" },
    }
    for _, check in ipairs(senderChecks) do
        local out = PlayerLine(check[1], check[4] or 2)
        additionalChecks = additionalChecks + 1
        if not tostring(out):find(check[2], 1, true) then
            failures[#failures + 1] = "post-process: " .. check[3] .. ", got [" .. tostring(out) .. "]"
        end
    end
    C_ChatInfo, GetPlayerInfoByGUID, ChatTypeInfo.TEXT_EMOTE = nil, nil, nil
    ChatTypeInfo.PARTY.id = realPartyID

    -- Each chat window shows a battleground join once, in its own copy.
    local windowA, windowB = {}, {}
    local shown = {}
    local function Show(window, text)
        local out
        postProcessor.ProcessMessage(window, function(_, line) out = line end, text, {})
        shown[#shown + 1] = out and plain(out) or "<dropped>"
    end
    now = now + 60
    Show(windowA, "Bob has joined the battle.")
    Show(windowB, "Bob has joined the battle.")
    Show(windowA, "Bob joined")
    additionalChecks = additionalChecks + 1
    if table.concat(shown, " / ") ~= "Bob joined / Bob joined / <dropped>" then
        failures[#failures + 1] = "post-process: a join should show once in each window, got [" .. table.concat(shown, " / ") .. "]"
    end
end

-- The filter wrapper hands the filter's answer to the chat frame as it came:
-- a nil among the values stays nil (it used to become ""), a hidden line is
-- hidden, and an error shows the line untouched.
do
    local registered = {}
    local realAdd, realRemove = ChatFrame_AddMessageEventFilter, ChatFrame_RemoveMessageEventFilter
    ChatFrame_AddMessageEventFilter = function(event, filterFunc) registered[event] = filterFunc end
    ChatFrame_RemoveMessageEventFilter = function() end
    local answer
    local lifecycle = ns.Private.ChatCleanerLifecycle.Create({ FilterImpl = function() return answer() end })
    lifecycle.Enable()
    local chatFilter = registered.CHAT_MSG_SYSTEM

    answer = function() return false, "text", nil, "language" end
    local hide, text, second, third = chatFilter({}, "CHAT_MSG_SYSTEM", "text", nil, "language")
    additionalChecks = additionalChecks + 1
    if hide ~= false or text ~= "text" or second ~= nil or third ~= "language" then
        failures[#failures + 1] = "filter wrapper: values should pass through, nils included"
    end

    answer = function() return true end
    additionalChecks = additionalChecks + 1
    if chatFilter({}, "CHAT_MSG_SYSTEM", "text") ~= true then
        failures[#failures + 1] = "filter wrapper: a hidden line should stay hidden"
    end

    answer = function() error("boom") end
    additionalChecks = additionalChecks + 1
    if select("#", chatFilter({}, "CHAT_MSG_SYSTEM", "text")) ~= 1 then
        failures[#failures + 1] = "filter wrapper: an error should show the line untouched"
    end

    lifecycle.Disable()
    ChatFrame_AddMessageEventFilter, ChatFrame_RemoveMessageEventFilter = realAdd, realRemove
end

-- A monster emote with no sender keeps its placeholder: the language that
-- follows the sender among the event's values isn't a name.
do
    local _, out = filter(nil, "CHAT_MSG_MONSTER_EMOTE", "%s roars!", "", "Orcish")
    additionalChecks = additionalChecks + 1
    if tostring(out):find("Orcish", 1, true) then
        failures[#failures + 1] = "monster emote: the language was taken for the sender, got [" .. tostring(out) .. "]"
    end
end

-- A chat window's history as ScrollingMessageFrame keeps it: entries with the
-- message, color, chat type id and time, rewritten in place by
-- TransformMessages.
local function NewHistoryChatFrame()
    local frame = { _CP_AddMessagePostHooked = true, _CP_AddMessageHooked = true, historyBuffer = { elements = {} } }
    function frame:Add(message, typeID)
        local entry = { message = message, r = 1, g = 1, b = 0, extraData = { typeID or 1, n = 1 }, timestamp = now }
        table.insert(self.historyBuffer.elements, entry)
        return entry
    end
    -- A chat line keeps its event and values, as Blizzard's chat handler
    -- adds it: AddMessage(text, r, g, b, id, accessID, typeID, event, eventArgs, formatter).
    function frame:AddChat(message, event, args)
        local entry = {
            message = message, r = 0.25, g = 1, b = 0.25, timestamp = now,
            extraData = { 4, 0, 0, event, args, function() end, n = 6 },
        }
        table.insert(self.historyBuffer.elements, entry)
        return entry
    end
    function frame:Text(entry)
        for _, current in ipairs(self.historyBuffer.elements) do
            if current == entry then return current.message end
        end
        -- A rewritten line is a new entry in the same place.
        for index, current in ipairs(self.historyBuffer.elements) do
            if current.replaced == entry then return current.message end
        end
    end
    function frame:TransformMessages(predicate, transform)
        for index, entry in ipairs(self.historyBuffer.elements) do
            local extra = entry.extraData
            if predicate(entry.message, entry.r, entry.g, entry.b, unpack(extra, 1, extra.n)) then
                local message, r, g, b, typeID = transform(entry.message, entry.r, entry.g, entry.b, unpack(extra, 1, extra.n))
                self.historyBuffer.elements[index] = {
                    message = message, r = r, g = g, b = b, extraData = { typeID, n = 1 },
                    timestamp = now, replaced = entry,
                }
            end
        end
    end
    return frame
end

-- Group lines hidden during chat lockdown never reach addon filters on
-- Forever; they are found in the chat history and rewritten from the roster,
-- deaths, and battleground timing. Times follow two real battleground logs.
do
    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    local inLockdown = true
    C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
    Carpenter.Client.isForever = true
    local realSystemInfo = ChatTypeInfo.SYSTEM
    ChatTypeInfo.SYSTEM = { r = 1, g = 1, b = 0, id = 1 }
    local MISC_ID = 3
    ChatTypeInfo.COMBAT_MISC_INFO = { r = 0.5, g = 0.5, b = 1, id = MISC_ID }

    local frame1, frame2 = NewHistoryChatFrame(), NewHistoryChatFrame()
    local realChatFrame1, realChatFrame2, realWindows = ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = frame1, frame2, 2

    -- A hidden system line reaches both windows, which show system messages.
    local function Hidden()
        return { frame1:Add(HIDDEN), frame2:Add(HIDDEN) }
    end
    local function Shown(line, frame)
        local text = (frame or frame1):Text(line[frame == frame2 and 2 or 1])
        if text == HIDDEN then return "<hidden>" end
        return plain(text)
    end
    local function Expect(line, expected, label)
        additionalChecks = additionalChecks + 1
        local got = Shown(line)
        if got ~= expected then
            failures[#failures + 1] = "hidden lines: " .. label .. ": expected [" .. expected .. "] got [" .. tostring(got) .. "]"
        end
    end

    local members = {}
    local dead = {}
    local realUnitName = UnitName
    UnitName = function(unit)
        local member = members[unit]
        if member then return member[1], member[2] end
        return realUnitName(unit)
    end
    UnitIsUnit = function(a, b) return a == b or (a == "raid1" and b == "player") end
    UnitIsDeadOrGhost = function(unit) return dead[unit] == true end
    -- Battleground queue slots: status and battleground name.
    local queues = { { "none", "" }, { "none", "" } }
    GetMaxBattlefieldID = function() return #queues end
    GetBattlefieldStatus = function(index) return queues[index][1], queues[index][2] end
    -- The group's loot settings, as Retail-based clients give them.
    local realEnum = Enum
    Enum = { LootMethod = { Freeforall = 0, Roundrobin = 1, Masterlooter = 2, Group = 3, Needbeforegreed = 4, Personal = 5 } }
    local lootMethod, lootThreshold = 3, 2
    C_PartyInfo = { GetLootMethod = function() return lootMethod end }
    GetLootThreshold = function() return lootThreshold end

    local feature = registeredChatFeatures[#registeredChatFeatures].feature
    feature.Enable()
    local social = ns.Private.ChatCleaner.SocialFormatter
    local hiddenLines = ns.Private.ChatCleaner.HiddenLines
    local eventFrame
    for _, created in ipairs(createdFrames) do
        if created._events.PLAYER_ENTERING_BATTLEGROUND and created._events.UNIT_HEALTH then
            eventFrame = created
        end
    end
    additionalChecks = additionalChecks + 1
    if not (hiddenLines and eventFrame) then
        failures[#failures + 1] = "hidden lines: the matcher and its events should be set up"
    else
        local function Fire(event, ...) eventFrame._scripts.OnEvent(eventFrame, event, ...) end
        local base = 5000
        local function At(seconds) now = base + seconds end

        -- Zoning in with a party: the first hidden line is "Notify system has
        -- been disabled".
        At(0)
        members.party1 = { "Fufel", "Shmerz" }
        inRaid, groupMembers = false, 2
        Fire("PLAYER_ENTERING_WORLD")
        Fire("PLAYER_ENTERING_BATTLEGROUND")
        local notifyOff = Hidden()
        -- The battleground raid replaces the party at once, with its own lines;
        -- that's no one joining. "Party converted to Raid", the loot method and
        -- the loot threshold come just before GROUP_JOINED (a probe's log).
        At(0.37)
        members.party1 = nil
        members.raid1, members.raid2, members.raid3, members.raid4 =
            { "Tester", "" }, { "Tahlya", "Dawnsorrow" }, { "Fufel", "Shmerz" }, { "Gorb", "Garnsson" }
        inRaid, groupMembers = true, 4
        local formed, formedLoot, formedThreshold = Hidden(), Hidden(), Hidden()
        Fire("GROUP_JOINED")
        Fire("GROUP_ROSTER_UPDATE")
        hiddenLines.Update()
        Expect(notifyOff, "", "the notify line on zoning in is emptied")
        Expect(formed, "Party converted to Raid", "the raid forming names its line")
        Expect(formedLoot, "Loot Method: Group Loot", "the group's loot method names its line")
        Expect(formedThreshold, "Loot Threshold: Uncommon", "the group's loot threshold names its line")

        -- A join under a second later takes its own line, not the burst's
        -- (seen in game: the name landed on a burst line).
        At(1.28)
        local firstJoin = Hidden()
        members.raid5 = { "Damoz", "Lifesong" }
        groupMembers = 5
        Fire("GROUP_ROSTER_UPDATE")
        hiddenLines.Update()
        Expect(firstJoin, "Damoz Lifesong joined", "a join right after zoning in gets its own line")
        Expect(formed, "Party converted to Raid", "a join right after zoning in leaves the burst alone")

        -- A join: the line comes a moment before the roster has the player.
        At(2.69)
        local joined = Hidden()
        hiddenLines.Update()
        Expect(joined, "<hidden>", "a line waits for its roster change")
        At(2.79)
        members.raid6 = { "Peti", "Lucko" }
        groupMembers = 6
        Fire("GROUP_ROSTER_UPDATE")
        hiddenLines.Update()
        Expect(joined, "Peti Lucko joined", "a join is named from the roster")
        additionalChecks = additionalChecks + 1
        if Shown(joined, frame2) ~= "Peti Lucko joined" then
            failures[#failures + 1] = "hidden lines: every window showing the line gets it rewritten"
        end

        -- Blizzard's batched repeat of the join, 30 s in.
        -- Blizzard's batches print to the main window only. With the call
        -- stack hidden, a batch line falls back to the timing rule.
        local realDebugstack = debugstack
        debugstack = function() return HIDDEN end
        At(30.01)
        local batch = { frame1:Add(HIDDEN) }
        hiddenLines.OnHiddenLineAdded(frame1)
        Expect(batch, "<hidden>", "a batch line with a hidden stack isn't emptied as it's added")
        hiddenLines.Update()
        Expect(batch, "<hidden>", "a batched line waits for a join to claim it")
        -- A join right after the batch line takes its own line, the nearest
        -- (seen in game: the name landed on the batch line).
        At(30.16)
        local batchJoin = Hidden()
        members.raid7 = { "Rathica", "Cryptmender" }
        groupMembers = 7
        Fire("GROUP_ROSTER_UPDATE")
        hiddenLines.Update()
        Expect(batchJoin, "Rathica Cryptmender joined", "a join beside a batch line gets its own line")
        At(30.7)
        hiddenLines.Update()
        Expect(batch, "", "a batched join line is emptied")

        -- A batch line from Blizzard's battleground chat filter is emptied as
        -- it's added, before the window redraws.
        debugstack = function()
            return "[string \"@Interface/AddOns/Blizzard_ChatFrame/Mainline/BattlegroundChatFilters.lua\"]:120: in function <...>"
        end
        At(35.02)
        local quickBatch = { frame1:Add(HIDDEN) }
        hiddenLines.OnHiddenLineAdded(frame1)
        Expect(quickBatch, "", "a batch line is emptied as it's added")
        debugstack = realDebugstack

        -- "Notify system has been enabled" follows the start by a few seconds,
        -- but only once no roster change claims it.
        At(112.70)
        Fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", "Let the battle for Warsong Gulch begin!")
        additionalChecks = additionalChecks + 1
        if not social.IsBattleStartAnnouncement("Let the battle begin!") then
            failures[#failures + 1] = "hidden lines: a start that doesn't name the battleground still starts it"
        end
        At(115.34)
        local notifyOn = Hidden()
        hiddenLines.Update()
        Expect(notifyOn, "<hidden>", "the start notice waits a moment")
        At(116.0)
        hiddenLines.Update()
        Expect(notifyOn, "", "the notify line after the start is emptied")

        -- After the first minute a departure sends two lines: one says who.
        At(134.73)
        local left = Hidden()
        At(134.98)
        local leftAgain = Hidden()
        members.raid4, members.raid5, members.raid6, members.raid7 = members.raid5, members.raid6, members.raid7, nil
        groupMembers = 6
        Fire("GROUP_ROSTER_UPDATE")
        hiddenLines.Update()
        Expect(leftAgain, "Gorb Garnsson left", "a departure is named on the line nearest the change")
        Expect(left, "", "the other line of a departure is emptied")

        -- A death, by first name.
        At(150.0)
        dead.raid2 = true
        Fire("UNIT_HEALTH", "raid2")
        At(150.1)
        local died = Hidden()
        hiddenLines.Update()
        Expect(died, "Tahlya died", "a death is named")

        -- Two deaths and two lines at once: no telling which is which.
        At(170.0)
        dead.raid3, dead.raid4 = true, true
        Fire("UNIT_HEALTH", "raid3")
        Fire("UNIT_HEALTH", "raid4")
        At(170.05)
        local deathA, deathB = Hidden(), Hidden()
        hiddenLines.Update()
        Expect(deathA, "<hidden>", "two deaths at once leave the first line alone")
        Expect(deathB, "<hidden>", "two deaths at once leave the second line alone")

        -- A player who joins before the game has their name: the roster says
        -- "Unknown" until the name comes with UNIT_NAME_UPDATE (seen in game:
        -- both lines stayed as written).
        At(180.0)
        local joinBattle, joinGroup = Hidden(), Hidden()
        At(180.1)
        members.raid7 = { UNKNOWNOBJECT, "" }
        groupMembers = 7
        Fire("GROUP_ROSTER_UPDATE")
        Expect(joinBattle, "<hidden>", "a join without a name waits for it")
        At(180.8)
        members.raid7 = { "Jet", "Killer" }
        Fire("UNIT_NAME_UPDATE", "raid7")
        Expect(joinBattle, "Jet Killer joined", "a join is named once the name comes")
        Expect(joinGroup, "", "the other line of a join that waited for its name is emptied")

        -- A name that comes only with the next change, a departure, joins
        -- too late to have lines; the departure keeps both of its own (seen
        -- in game: the late join took the departure's line).
        At(185.0)
        local lateJoin = Hidden()
        At(185.1)
        members.raid8 = { UNKNOWNOBJECT, "" }
        groupMembers = 8
        Fire("GROUP_ROSTER_UPDATE")
        At(190.0)
        local departed, departedAgain = Hidden(), Hidden()
        members.raid7, members.raid8 = { "Ani", "Raache" }, nil
        groupMembers = 7
        Fire("GROUP_ROSTER_UPDATE")
        Expect(departed, "Jet Killer left", "a departure keeps its line from a join named late")
        Expect(departedAgain, "", "a departure keeps its second line from a join named late")
        Expect(lateJoin, "<hidden>", "a join named too late leaves its old line alone")
        At(195)
        members.raid7 = nil
        groupMembers = 6
        Fire("GROUP_ROSTER_UPDATE")

        -- A line with no known cause stays as the game wrote it.
        At(200)
        local unknown = Hidden()
        hiddenLines.Update()
        At(204)
        hiddenLines.Update()
        Expect(unknown, "<hidden>", "an unexplained line stays")

        -- Queueing for another battleground from inside one (seen in game:
        -- "You have joined the queue for Warsong Gulch." stayed as written).
        -- The game sends the line, then the queue.
        At(205)
        local queuedGulch = Hidden()
        queues[1] = { "queued", "Warsong Gulch" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        Expect(queuedGulch, "+ Joined the queue: Warsong Gulch", "a queue line is named from the queue")

        -- A queue that shows a moment after its line still names it.
        At(207)
        local queuedIslands = Hidden()
        hiddenLines.Update()
        Expect(queuedIslands, "<hidden>", "a queue line waits for its queue")
        At(207.1)
        queues[2] = { "queued", "Darkspear Islands" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 2)
        Expect(queuedIslands, "+ Joined the queue: Darkspear Islands", "a queue that shows a moment later names its line")

        -- Leaving a queue as a player joins: each keeps its own line. The
        -- queue goes about a quarter second after its line (a probe's log).
        At(209)
        local leftQueue = Hidden()
        hiddenLines.Update()
        At(209.28)
        queues[1] = { "none", "" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        local joinedThen = Hidden()
        members.raid7 = { "Quill", "Ashmantle" }
        groupMembers = 7
        Fire("GROUP_ROSTER_UPDATE")
        Expect(leftQueue, "\226\136\146 Left the queue: Warsong Gulch", "leaving a queue names its line")
        Expect(joinedThen, "Quill Ashmantle joined", "a join right after a queue line keeps its own line")

        -- A queue that pops isn't left.
        At(211)
        queues[2] = { "confirm", "Darkspear Islands" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 2)
        At(211.2)
        local popped = Hidden()
        hiddenLines.Update()
        At(215)
        hiddenLines.Update()
        Expect(popped, "<hidden>", "a queue that pops doesn't name a line")

        -- Entering a battleground while queued for another, as a probe logged
        -- it: the notify line on zoning in; a moment later the game drops
        -- both queues with no line, then sends the raid and loot lines and
        -- "You have joined the queue for Darkspear Islands." just before that
        -- queue comes back.
        At(215.5)
        queues[1] = { "queued", "Darkspear Islands" }
        queues[2] = { "confirm", "Arathi Basin" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        At(216)
        Fire("PLAYER_ENTERING_WORLD")
        Fire("PLAYER_ENTERING_BATTLEGROUND")
        -- The window adds the line after Carpenter hears of it, so it's first
        -- looked at with the next line, when the queues drop.
        local enterNotify = Hidden()
        At(216.31)
        queues[1] = { "none", "" }
        queues[2] = { "none", "" }
        hiddenLines.Update()
        local converted, looting, threshold = Hidden(), Hidden(), Hidden()
        hiddenLines.Update()
        Fire("GROUP_JOINED")
        local requeued = Hidden()
        queues[1] = { "queued", "Darkspear Islands" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        queues[2] = { "active", "Arathi Basin" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 2)
        At(216.7)
        hiddenLines.Update()
        Expect(enterNotify, "", "the notify line on entering isn't taken for a dropped queue")
        Expect(converted, "Party converted to Raid", "the raid line on entering is named")
        Expect(looting, "Loot Method: Group Loot", "the loot method line on entering is named")
        Expect(threshold, "Loot Threshold: Uncommon", "the loot threshold line on entering is named")
        Expect(requeued, "+ Joined the queue: Darkspear Islands", "a queue added back on entering names its own line")

        -- Entering solo, as a probe logged it: no notify line, and a third of a
        -- second after the loading screen the group's three lines, each first
        -- looked at as the next comes, then GROUP_JOINED. The first isn't
        -- taken for the notify line.
        At(218)
        Fire("PLAYER_ENTERING_WORLD")
        Fire("PLAYER_ENTERING_BATTLEGROUND")
        At(218.31)
        local soloRaid = Hidden()
        hiddenLines.Update()
        local soloLoot = Hidden()
        hiddenLines.Update()
        local soloThreshold = Hidden()
        hiddenLines.Update()
        Fire("GROUP_JOINED")
        At(219)
        hiddenLines.Update()
        Expect(soloRaid, "Party converted to Raid", "entering solo, the raid line isn't taken for the notify line")
        Expect(soloLoot, "Loot Method: Group Loot", "entering solo, the loot method line is named")
        Expect(soloThreshold, "Loot Threshold: Uncommon", "entering solo, the loot threshold line is named")

        -- With fewer lines than the group sends when GROUP_JOINED comes, none
        -- are named, and a line after it isn't taken for one.
        At(219.2)
        Fire("PLAYER_ENTERING_WORLD")
        Fire("PLAYER_ENTERING_BATTLEGROUND")
        At(219.5)
        local _, shortLoot = Hidden(), Hidden()
        hiddenLines.Update()
        Fire("GROUP_JOINED")
        local afterJoined = Hidden()
        hiddenLines.Update()
        Expect(shortLoot, "<hidden>", "too few group lines are left alone")
        Expect(afterJoined, "<hidden>", "a line after GROUP_JOINED isn't taken for the group's")

        -- Out of lockdown, nothing is touched.
        inLockdown = false
        At(220)
        local outside = Hidden()
        members.raid7 = { "Ward", "Ender" }
        groupMembers = 7
        Fire("GROUP_ROSTER_UPDATE")
        hiddenLines.Update()
        Expect(outside, "<hidden>", "nothing changes outside lockdown")

        -- Out of a battleground "You are no longer queued." is shown as the
        -- chat filter styles it, and doesn't say which queue.
        local function ShowSystem(text)
            local _, styled = filter(nil, "CHAT_MSG_SYSTEM", text, "", "", "", "", "", 0, 0, "", 0, 3001)
            return { frame1:Add(styled), frame2:Add(styled) }
        end
        local function ExpectBoth(line, expected, label)
            for _, frame in ipairs({ frame1, frame2 }) do
                additionalChecks = additionalChecks + 1
                local got = Shown(line, frame)
                if got ~= expected then
                    failures[#failures + 1] = "queue lines: " .. label .. ": expected [" .. expected .. "] got [" .. tostring(got) .. "]"
                end
            end
        end
        At(230)
        queues[1] = { "queued", "Darkspear Islands" }
        queues[2] = { "queued", "Warsong Gulch" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 2)

        -- The line comes first, and the queue goes about a quarter second
        -- later (a probe's log): the shown line gets its name.
        At(232)
        local leftFirst = ShowSystem("You are no longer queued.")
        ExpectBoth(leftFirst, "\226\136\146 Left the queue", "a leave line waits for its queue")
        At(232.28)
        queues[2] = { "none", "" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 2)
        ExpectBoth(leftFirst, "\226\136\146 Left the queue: Warsong Gulch", "a shown leave line is named once its queue goes")

        -- The queue goes first: the line is named as it's shown.
        At(235)
        queues[1] = { "none", "" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        local leftAfter = ShowSystem("You are no longer queued.")
        ExpectBoth(leftAfter, "\226\136\146 Left the queue: Darkspear Islands", "a leave line after its queue went is named")

        -- Leaving two queues quickly: the first line is the first queue's.
        At(237)
        queues[1] = { "queued", "Arathi Basin" }
        queues[2] = { "queued", "Warsong Gulch" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 2)
        At(238)
        local leftBasin = ShowSystem("You are no longer queued.")
        At(238.1)
        local leftGulch = ShowSystem("You are no longer queued.")
        At(238.3)
        queues[1] = { "none", "" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        At(238.4)
        queues[2] = { "none", "" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 2)
        ExpectBoth(leftBasin, "\226\136\146 Left the queue: Arathi Basin", "the first of two leave lines is the first queue's")
        ExpectBoth(leftGulch, "\226\136\146 Left the queue: Warsong Gulch", "the second of two leave lines is the second queue's")

        -- A leave line from earlier isn't renamed by a later queue.
        At(240)
        local earlier = ShowSystem("You are no longer queued.")
        At(241)
        queues[1] = { "queued", "Arathi Basin" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        At(243.5)
        queues[1] = { "none", "" }
        Fire("UPDATE_BATTLEFIELD_STATUS", 1)
        ExpectBoth(earlier, "\226\136\146 Left the queue", "an earlier leave line keeps its text")

        -- Your own death: the game's hidden "[You died.]" Death Recap link,
        -- matched to PLAYER_DEAD, keeps the latest recap's link.
        inLockdown = true
        hiddenLines.LeftBattleground()
        C_DeathRecap = { GetRecapLink = function() return "|cff71d5ff|Hdeath:7|h[You died.]|h" end }
        At(250)
        Fire("PLAYER_DEAD")
        local diedInfo = { frame1:Add(HIDDEN, MISC_ID), frame2:Add(HIDDEN, MISC_ID) }
        hiddenLines.Update()
        ExpectBoth(diedInfo, "You died", "your death on a combat info line is named")
        additionalChecks = additionalChecks + 1
        if not tostring(frame1:Text(diedInfo[1])):find("|Hdeath:7|h", 1, true) then
            failures[#failures + 1] = "hidden lines: your death keeps the recap link, got [" .. tostring(frame1:Text(diedInfo[1])) .. "]"
        end

        -- On a system line, a moment after PLAYER_DEAD.
        At(254)
        Fire("PLAYER_DEAD")
        At(254.1)
        local diedSystem = Hidden()
        hiddenLines.Update()
        ExpectBoth(diedSystem, "You died", "your death on a system line is named")

        -- Two lines by your death: no telling which.
        At(258)
        Fire("PLAYER_DEAD")
        local nearA, nearB = Hidden(), Hidden()
        hiddenLines.Update()
        At(259)
        hiddenLines.Update()
        ExpectBoth(nearA, "<hidden>", "with two lines by your death the first stays")
        ExpectBoth(nearB, "<hidden>", "with two lines by your death the second stays")
        C_DeathRecap = nil

        -- Hidden player chat is rebuilt from the event and values its window
        -- keeps: the short channel tag, the sender as a player link, the words.
        local realGuildGet, realInstanceLeaderGet = CHAT_GUILD_GET, CHAT_INSTANCE_CHAT_LEADER_GET
        CHAT_GUILD_GET = "|Hchannel:GUILD|h[Guild]|h %s: "
        CHAT_INSTANCE_CHAT_LEADER_GET = "|Hchannel:INSTANCE_CHAT|h[Instance Leader]|h %s: "
        local function ChatArgs(text, author, lineID)
            local args = { text, author, n = 17 }
            args[11], args[12] = lineID, "Player-1-00000001"
            return args
        end
        local function ChatText(entry)
            local text = frame1:Text(entry)
            if text == HIDDEN then return "<hidden>" end
            return text
        end
        local function ExpectChat(entry, expectedPlain, label, rawPart)
            additionalChecks = additionalChecks + 1
            local raw = ChatText(entry)
            local got = raw == "<hidden>" and raw or plain(raw)
            if got ~= expectedPlain or (rawPart and not tostring(raw):find(rawPart, 1, true)) then
                failures[#failures + 1] = "hidden chat: " .. label .. ": expected [" .. expectedPlain .. "] got [" .. tostring(raw) .. "]"
            end
        end
        At(270)
        local guildLine = frame1:AddChat(HIDDEN, "CHAT_MSG_GUILD", ChatArgs("can someone inv me pls", "Sufur", 7))
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(guildLine, "G Sufur: can someone inv me pls", "a hidden guild line is rebuilt as it's added",
            "|Hchannel:GUILD|hG|h |Hplayer:Sufur:7:GUILD|hSufur|h: ")

        -- The sender in their class color, from their hidden ID.
        UnitClassFromGUID = function() return "Mage", "MAGE", 8 end
        RAID_CLASS_COLORS.MAGE.colorStr = "ff3fc7eb"
        local leaderLine = frame1:AddChat(HIDDEN, "CHAT_MSG_INSTANCE_CHAT_LEADER", ChatArgs("the tunnel", "Brick", 8))
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(leaderLine, "IL Brick: the tunnel", "a hidden instance leader line names the sender in class color",
            "|Hplayer:Brick:8:INSTANCE_CHAT|h|cff3fc7ebBrick|r|h")

        -- Also when the game's chat settings leave names uncolored, as they
        -- do by default on Forever and the classic clients.
        ChatFrameUtil = { ShouldColorChatByClass = function() return false end }
        local realInstanceGet = CHAT_INSTANCE_CHAT_GET
        CHAT_INSTANCE_CHAT_GET = "|Hchannel:INSTANCE_CHAT|h[Instance]|h %s: "
        ChatTypeInfo.INSTANCE_CHAT = { r = 1, g = 0.5, b = 0, id = 63 }
        local plainNameLine = frame1:AddChat(HIDDEN, "CHAT_MSG_INSTANCE_CHAT", ChatArgs("ok", "Brick", 11))
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(plainNameLine, "I Brick: ok", "class color even when the chat settings don't color names",
            "|Hplayer:Brick:11:INSTANCE_CHAT|h|cff3fc7ebBrick|r|h")
        ChatFrameUtil, UnitClassFromGUID, RAID_CLASS_COLORS.MAGE.colorStr = nil, nil, nil
        CHAT_INSTANCE_CHAT_GET, ChatTypeInfo.INSTANCE_CHAT = realInstanceGet, nil

        -- A sender with no known class keeps the chat's color.
        local unknownLine = frame1:AddChat(HIDDEN, "CHAT_MSG_GUILD", ChatArgs("brb", "Sufur", 13))
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(unknownLine, "G Sufur: brb", "a sender with no known class stays uncolored",
            "|Hplayer:Sufur:13:GUILD|hSufur|h")

        -- The chat line knows its sender's class, though the ID is hidden.
        PlayerLocation = { CreateFromChatLineID = function(_, lineID) return { lineID = lineID } end }
        C_PlayerInfo = { GetClass = function(location)
            if location.lineID == 14 then return "Mage", "MAGE", 8 end
        end }
        local lineArgs = ChatArgs("on it", "Brick", 14)
        lineArgs[12] = HIDDEN
        local chatLineLine = frame1:AddChat(HIDDEN, "CHAT_MSG_GUILD", lineArgs)
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(chatLineLine, "G Brick: on it", "a hidden sender's class comes from their chat line",
            "|Hplayer:Brick:14:GUILD|h|cff3fc6eaBrick|r|h")
        PlayerLocation, C_PlayerInfo = nil, nil

        -- In battlegrounds the class comes back hidden too. The game's own
        -- class color and markup take it and give back hidden text, which
        -- joins the hidden line.
        local realIsSecret = issecretvalue
        issecretvalue = function(value)
            return value == HIDDEN or (type(value) == "string" and value:find("^SECRET") ~= nil)
        end
        UnitClassFromGUID = function(guid) if guid == HIDDEN then return HIDDEN, HIDDEN, HIDDEN end end
        C_ClassColor = { GetClassColor = function(classFile) if classFile == HIDDEN then return { hidden = true } end end }
        C_ColorUtil = { WrapTextInColor = function(text, color)
            if color and color.hidden then return "SECRET:" .. text end
        end }
        local hiddenClassArgs = ChatArgs("go flag", "Brick", 15)
        hiddenClassArgs[12] = HIDDEN
        local hiddenClassLine = frame1:AddChat(HIDDEN, "CHAT_MSG_GUILD", hiddenClassArgs)
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(hiddenClassLine, "G SECRET:Brick: go flag", "a hidden class colors a hidden sender",
            "|Hplayer:Brick:15:GUILD|hSECRET:Brick|h")

        -- A line addons can read never takes hidden text.
        local captured
        C_ChatInfo.GetChatLineSenderGUID = function() return HIDDEN end
        postProcessor.ProcessMessage({}, function(_, text) captured = text end,
            "|Hplayer:Brick:16:PARTY|h[Brick]|h: hi", { n = 4, 1, 1, 1, 2 })
        additionalChecks = additionalChecks + 1
        if not tostring(captured):find("|Hplayer:Brick:16:PARTY|hBrick|h: hi", 1, true) then
            failures[#failures + 1] = "hidden chat: a readable line took a hidden class color, got [" .. tostring(captured) .. "]"
        end
        C_ChatInfo.GetChatLineSenderGUID = nil
        issecretvalue, UnitClassFromGUID, C_ClassColor, C_ColorUtil = realIsSecret, nil, nil, nil

        -- Found by the next pass when not as it's added.
        local warningLine = frame1:AddChat(HIDDEN, "CHAT_MSG_RAID_WARNING", ChatArgs("inc mid", "Brick", 9))
        hiddenLines.Update()
        ExpectChat(warningLine, "! Brick: inc mid", "a hidden raid warning is rebuilt", "|cffff4040!|r ")

        -- With chat timestamps on, the line starts with one, as the game's do.
        ChatFrameUtil = { GetTimestampFormat = function() return "%H:%M " end }
        TimeUtil = { BetterDate = function() return "21:07 " end }
        local stampedLine = frame1:AddChat(HIDDEN, "CHAT_MSG_GUILD", ChatArgs("gg", "Sufur", 10))
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(stampedLine, "21:07 G Sufur: gg", "a hidden chat line keeps the chat timestamp")
        ChatFrameUtil, TimeUtil = nil, nil

        -- Without its values the line stays as the game wrote it.
        local bareLine = frame1:AddChat(HIDDEN, "CHAT_MSG_GUILD", nil)
        hiddenLines.OnHiddenLineAdded(frame1)
        ExpectChat(bareLine, "<hidden>", "a hidden chat line without values stays")

        -- Whispers, say, yell, emotes and channels are rebuilt the same way.
        local realChatGets = {
            CHAT_WHISPER_GET, CHAT_WHISPER_INFORM_GET, CHAT_SAY_GET, CHAT_EMOTE_GET, CHAT_CHANNEL_GET,
        }
        CHAT_WHISPER_GET, CHAT_WHISPER_INFORM_GET = "%s whispers: ", "To %s: "
        CHAT_SAY_GET, CHAT_EMOTE_GET, CHAT_CHANNEL_GET = "%s says: ", "%s ", "%s: "
        GetDefaultLanguage = function() return "Orcish" end
        GetAlternativeDefaultLanguage = function() return "Orcish" end
        local function AddHiddenChat(event, text, extra)
            local args = ChatArgs(text, "Brick", 12)
            for index, value in pairs(extra or {}) do args[index] = value end
            local line = frame1:AddChat(HIDDEN, event, args)
            hiddenLines.OnHiddenLineAdded(frame1)
            return line
        end
        ExpectChat(AddHiddenChat("CHAT_MSG_WHISPER", "you there?"), "Brick whispers: you there?",
            "a hidden whisper is rebuilt", "|Hplayer:Brick:12:WHISPER|hBrick|h whispers: ")
        ExpectChat(AddHiddenChat("CHAT_MSG_WHISPER_INFORM", "yes"), "To Brick: yes",
            "a hidden whisper you sent is rebuilt")
        ExpectChat(AddHiddenChat("CHAT_MSG_SAY", "for the horde", { [3] = "Orcish" }), "Brick says: for the horde",
            "hidden say in your own language has no language tag")
        ExpectChat(AddHiddenChat("CHAT_MSG_SAY", "Lo ver nud", { [3] = "Common" }), "Brick says: [Common] Lo ver nud",
            "hidden say in another language is tagged with it")
        ExpectChat(AddHiddenChat("CHAT_MSG_SAY", "Lo ver nud", { [3] = HIDDEN }), "<hidden>",
            "hidden say whose language is hidden too stays as written")
        ExpectChat(AddHiddenChat("CHAT_MSG_GUILD", "back", { [3] = HIDDEN }), "G Brick: back",
            "a guild line whose language is hidden is still rebuilt")
        ExpectChat(AddHiddenChat("CHAT_MSG_EMOTE", "waves at the gate"), "Brick waves at the gate",
            "a hidden emote is rebuilt")
        ExpectChat(AddHiddenChat("CHAT_MSG_CHANNEL", "lfg deadmines", { [8] = 2 }), "2. Brick: lfg deadmines",
            "a hidden channel line is rebuilt with the channel's number", "|Hchannel:channel:2|h2.|h ")
        ExpectChat(AddHiddenChat("CHAT_MSG_CHANNEL", "lfg", { [8] = HIDDEN }), "<hidden>",
            "a hidden channel line whose number is hidden stays")
        CHAT_WHISPER_GET, CHAT_WHISPER_INFORM_GET = realChatGets[1], realChatGets[2]
        CHAT_SAY_GET, CHAT_EMOTE_GET, CHAT_CHANNEL_GET = realChatGets[3], realChatGets[4], realChatGets[5]
        GetDefaultLanguage, GetAlternativeDefaultLanguage = nil, nil
        CHAT_GUILD_GET, CHAT_INSTANCE_CHAT_LEADER_GET = realGuildGet, realInstanceLeaderGet

        -- A far-off member's health comes less often, so their death is seen
        -- after its line (seen in game: "Pivo has died." stayed as written).
        -- A near death in between keeps its own line.
        At(300)
        local farDeath = Hidden()
        hiddenLines.Update()
        At(301.5)
        dead.raid5 = true
        Fire("UNIT_HEALTH", "raid5")
        At(301.6)
        local nearDeath = Hidden()
        hiddenLines.Update()
        Expect(nearDeath, "Peti died", "a near death keeps its own line beside a waiting one")
        Expect(farDeath, "<hidden>", "a line waits for a far-off death")
        At(302.0)
        dead.raid6 = true
        Fire("UNIT_HEALTH", "raid6")
        Expect(farDeath, "<hidden>", "a late death waits until its own line would have come")
        At(303.1)
        hiddenLines.Update()
        Expect(farDeath, "Rathica died", "a death seen late names the line waiting from before it")

        -- A new leader names the one line that comes with it.
        local leaderUnit = "raid2"
        UnitIsGroupLeader = function(unit)
            return unit == leaderUnit or (unit == "player" and leaderUnit == "raid1")
        end
        At(310)
        Fire("GROUP_ROSTER_UPDATE")
        At(312)
        local newLeader = Hidden()
        leaderUnit = "raid5"
        Fire("PARTY_LEADER_CHANGED")
        Expect(newLeader, "Peti Lucko is now group leader", "a new leader names its line")
        At(314)
        local youLead = Hidden()
        leaderUnit = "raid1"
        Fire("PARTY_LEADER_CHANGED")
        Expect(youLead, "You are now group leader", "becoming the leader names its line")
        UnitIsGroupLeader = nil
        inLockdown = false
    end

    feature.Disable()
    inRaid, groupMembers = false, 0
    GetMaxBattlefieldID, GetBattlefieldStatus = nil, nil
    Enum, C_PartyInfo, GetLootThreshold = realEnum, nil, nil
    ChatTypeInfo.COMBAT_MISC_INFO = nil
    UnitName, UnitIsUnit, UnitIsDeadOrGhost = realUnitName, nil, nil
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = realChatFrame1, realChatFrame2, realWindows
    ChatTypeInfo.SYSTEM = realSystemInfo
    C_ChatInfo = nil
    Carpenter.Client.isForever = nil
    issecretvalue = nil
end

-- Matching rules for hidden group lines: two joins at once each name their
-- own line; outside a battleground a roster change has one line, so the
-- next one isn't emptied; your death takes no line from before it.
do
    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    C_ChatInfo = { InChatMessagingLockdown = function() return true end }
    Carpenter.Client.isForever = true
    local realSystemInfo = ChatTypeInfo.SYSTEM
    ChatTypeInfo.SYSTEM = { r = 1, g = 1, b = 0, id = 1 }
    local window = NewHistoryChatFrame()
    local realChatFrame1, realChatFrame2, realWindows = ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS
    ChatFrame1, NUM_CHAT_WINDOWS = window, 1

    local members = {}
    local realUnitName = UnitName
    UnitName = function(unit)
        local member = members[unit]
        if member then return member[1], member[2] end
        return realUnitName(unit)
    end
    UnitIsUnit = function(a, b) return a == b or (a == "raid1" and b == "player") end
    UnitIsDeadOrGhost = function() return false end

    local feature = registeredChatFeatures[#registeredChatFeatures].feature
    feature.Enable()
    local hiddenLines = ns.Private.ChatCleaner.HiddenLines
    local eventFrame
    for _, created in ipairs(createdFrames) do
        if created._events.PLAYER_ENTERING_BATTLEGROUND and created._events.UNIT_HEALTH then eventFrame = created end
    end
    local function Fire(event, ...) eventFrame._scripts.OnEvent(eventFrame, event, ...) end
    local function Hidden() return window:Add(HIDDEN) end
    local function Expect(entry, expected, label)
        additionalChecks = additionalChecks + 1
        local text = window:Text(entry)
        local got = text == HIDDEN and "<hidden>" or plain(text)
        if got ~= expected then
            failures[#failures + 1] = "hidden line rules: " .. label .. ": expected [" .. expected .. "] got [" .. tostring(got) .. "]"
        end
    end
    local base = 9000
    local function At(seconds) now = base + seconds end

    At(0)
    members.raid1, members.raid2 = { "Tester", "" }, { "Ann", "Ash" }
    inRaid, groupMembers = true, 2
    Fire("PLAYER_ENTERING_WORLD")
    Fire("PLAYER_ENTERING_BATTLEGROUND")
    At(70)
    local joinA, joinB = Hidden(), Hidden()
    members.raid3, members.raid4 = { "Bea", "Birch" }, { "Cy", "Cole" }
    groupMembers = 4
    Fire("GROUP_ROSTER_UPDATE")
    Expect(joinA, "Bea Birch joined", "the first of two joins at once")
    Expect(joinB, "Cy Cole joined", "the second of two joins at once")

    -- Out of the battleground, in a fight in a dungeon.
    At(100)
    Fire("PLAYER_ENTERING_WORLD")
    At(110)
    local leftLine, leaderLine = Hidden(), Hidden()
    members.raid4 = nil
    groupMembers = 3
    Fire("GROUP_ROSTER_UPDATE")
    Expect(leftLine, "Cy Cole left", "a departure outside a battleground")
    Expect(leaderLine, "<hidden>", "the next line after a departure outside a battleground")

    -- A line waiting for its cause when you die isn't your death's.
    At(120)
    local earlier = Hidden()
    At(120.5)
    Fire("PLAYER_DEAD")
    At(120.6)
    local deathLine = Hidden()
    hiddenLines.Update()
    Expect(earlier, "<hidden>", "a line from before your death")
    Expect(deathLine, "You died", "your death's own line")

    feature.Disable()
    inRaid, groupMembers = false, 0
    UnitName, UnitIsUnit, UnitIsDeadOrGhost = realUnitName, nil, nil
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = realChatFrame1, realChatFrame2, realWindows
    ChatTypeInfo.SYSTEM = realSystemInfo
    C_ChatInfo = nil
    Carpenter.Client.isForever = nil
    issecretvalue = nil
end

-- WoW Forever hides skill-ups during chat lockdown too, and they never reach
-- addon filters either. Each is rewritten in the chat history from the skill
-- rank that rose within a moment of it.
do
    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    local inLockdown = true
    C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
    local realSystemInfo, realSkillInfo = ChatTypeInfo.SYSTEM, ChatTypeInfo.SKILL
    local SKILL_ID = 2
    ChatTypeInfo.SYSTEM = { r = 1, g = 1, b = 0, id = 1 }
    ChatTypeInfo.SKILL = { r = 0.33, g = 0.33, b = 1, id = SKILL_ID }
    local skills = {
        { skillID = 162, name = "Unarmed", rank = 34 },
        { skillID = 95, name = "Defense", rank = 110 },
    }
    C_SkillInfo = {
        GetNumSkillLines = function() return #skills end,
        GetSkillLineInfo = function(index) return skills[index] end,
    }
    -- Timers wait here until a check runs them.
    local realTimer = C_Timer
    local timers = {}
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    local function RunTimers()
        local due = timers
        timers = {}
        for _, callback in ipairs(due) do callback() end
    end

    local frame1, frame2 = NewHistoryChatFrame(), NewHistoryChatFrame()
    local realChatFrame1, realChatFrame2, realWindows = ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = frame1, frame2, 2

    local feature = registeredChatFeatures[#registeredChatFeatures].feature
    feature.Enable()
    local hiddenLines = ns.Private.ChatCleaner.HiddenLines
    local skillFrame
    for _, created in ipairs(createdFrames) do
        if created._events.SKILL_LINES_CHANGED and created._events.CHAT_MSG_SKILL then
            skillFrame = created
        end
    end
    additionalChecks = additionalChecks + 1
    if not (hiddenLines and skillFrame) then
        failures[#failures + 1] = "hidden skill-up: the matcher and its events should be set up"
    else
        local function Fire(event, ...) skillFrame._scripts.OnEvent(skillFrame, event, ...) end
        local function RanksChanged() Fire("SKILL_LINES_CHANGED") end
        -- The game adds the hidden line to both windows, then tells addons.
        local function SkillUp()
            local line = { frame1:Add(HIDDEN, SKILL_ID), frame2:Add(HIDDEN, SKILL_ID) }
            Fire("CHAT_MSG_SKILL", HIDDEN)
            return line
        end
        local function Shown(line, index)
            local frame = index == 2 and frame2 or frame1
            local text = frame:Text(line[index or 1])
            if text == HIDDEN then return "<hidden>" end
            return plain(text)
        end
        local function Expect(line, expected, label)
            for index = 1, 2 do
                additionalChecks = additionalChecks + 1
                local got = Shown(line, index)
                if got ~= expected then
                    failures[#failures + 1] = "hidden skill-up: " .. label .. " (window " .. index .. "): expected [" ..
                        expected .. "] got [" .. tostring(got) .. "]"
                end
            end
        end
        local base = 8000
        local function At(seconds) now = base + seconds end

        -- The rank goes up a moment before the line.
        At(0)
        skills[1].rank = 35
        RanksChanged()
        At(0.02)
        Expect(SkillUp(), "+ 35 Skill: Unarmed", "a rank reported just before the line styles it")

        -- The line comes first and waits for its rank.
        At(5)
        local early = SkillUp()
        Expect(early, "<hidden>", "a line waits for its rank")
        At(5.03)
        skills[2].rank = 111
        RanksChanged()
        Expect(early, "+ 111 Skill: Defense", "a rank reported just after the line styles it")

        -- Two skills rising together: each line takes one.
        At(10)
        skills[1].rank, skills[2].rank = 36, 112
        RanksChanged()
        local a, b = SkillUp(), SkillUp()
        for index = 1, 2 do
            local shownA, shownB = Shown(a, index), Shown(b, index)
            additionalChecks = additionalChecks + 1
            if not ((shownA == "+ 36 Skill: Unarmed" and shownB == "+ 112 Skill: Defense")
                or (shownA == "+ 112 Skill: Defense" and shownB == "+ 36 Skill: Unarmed")) then
                failures[#failures + 1] = "hidden skill-up: two at once (window " .. index ..
                    "), expected one line per skill, got [" .. tostring(shownA) .. "] and [" .. tostring(shownB) .. "]"
            end
        end

        -- A rank that changes without SKILL_LINES_CHANGED is found by the
        -- late pass.
        At(15)
        local quiet = SkillUp()
        skills[1].rank = 37
        Expect(quiet, "<hidden>", "a line waits while the rank hasn't changed")
        At(15.5)
        RunTimers()
        Expect(quiet, "+ 37 Skill: Unarmed", "the late pass finds a rank that changed quietly")

        -- A skill-up shown readably (just before lockdown) claims its rise, so
        -- a hidden line right after doesn't repeat it.
        At(20)
        skills[1].rank = 38
        RanksChanged()
        filter(nil, "CHAT_MSG_SKILL", "Your skill in Unarmed has increased to 38.", "", "", "", "", "", 0, 0, "", 0, 2001)
        At(20.5)
        local afterShown = SkillUp()
        At(24)
        hiddenLines.Update()
        Expect(afterShown, "<hidden>", "a skill-up shown readably isn't repeated on a hidden line")

        -- A rise no line claimed doesn't land on a line much later, and a new
        -- rise isn't held up behind it.
        At(30)
        skills[2].rank = 113
        RanksChanged()
        At(40)
        local late = SkillUp()
        At(44)
        hiddenLines.Update()
        Expect(late, "<hidden>", "an old rise doesn't style a later line")
        At(50)
        skills[1].rank = 39
        RanksChanged()
        Expect(SkillUp(), "+ 39 Skill: Unarmed", "a new rise isn't held up by an old one")

        -- Right after entering a battleground, a skill-up isn't taken for the
        -- "Notify system" line, and a skill rank never names a join.
        Carpenter.Client.isForever = true
        At(60)
        hiddenLines.EnteredBattleground()
        At(60.1)
        local inBattle = SkillUp()
        hiddenLines.Update()
        Expect(inBattle, "<hidden>", "a skill-up isn't emptied as a battleground notice")
        At(60.2)
        skills[2].rank = 114
        RanksChanged()
        Expect(inBattle, "+ 114 Skill: Defense", "a skill-up in a battleground still gets its rank")
        hiddenLines.LeftBattleground()
        Carpenter.Client.isForever = nil

        -- Out of lockdown, nothing is touched.
        inLockdown = false
        At(70)
        skills[1].rank = 40
        RanksChanged()
        Expect(SkillUp(), "<hidden>", "nothing changes outside lockdown")
    end

    feature.Disable()
    C_Timer = realTimer
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = realChatFrame1, realChatFrame2, realWindows
    ChatTypeInfo.SYSTEM, ChatTypeInfo.SKILL = realSystemInfo, realSkillInfo
    C_ChatInfo, C_SkillInfo = nil, nil
    issecretvalue = nil
end

-- Inside battlegrounds WoW Forever hides "You are now Friendly with
-- Frostwolf Clan." as well. Each is rewritten in the chat history from the
-- faction whose standing changed within a moment of it.
do
    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    local inLockdown = true
    C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
    local realSystemInfo = ChatTypeInfo.SYSTEM
    ChatTypeInfo.SYSTEM = { r = 1, g = 1, b = 0, id = 1 }
    local labels = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
    for standing, label in ipairs(labels) do
        _G["FACTION_STANDING_LABEL" .. standing] = label
    end
    FACTION_STANDING_LABEL6_FEMALE = "Honored (her)"
    local sex = 2
    UnitSex = function() return sex end
    -- The reputation list as it shows: a collapsed header hides its factions.
    local factions = {
        { factionID = 67, name = "Horde", isHeader = true, reaction = 4 },
        { factionID = 729, name = "Frostwolf Clan", reaction = 4, isChild = true },
        { factionID = 87, name = "Bloodsail Buccaneers", reaction = 4 },
        { factionID = 169, name = "Steamwheedle Cartel", isHeader = true, isHeaderWithRep = true, reaction = 5 },
        { factionID = 21, name = "Booty Bay", reaction = 5, isChild = true },
    }
    local collapsed = {}
    local function Listed()
        local listed, under = {}, nil
        for _, faction in ipairs(factions) do
            if faction.isHeader then under = faction.factionID end
            if faction.isHeader or not faction.isChild or not collapsed[under] then listed[#listed + 1] = faction end
        end
        return listed
    end
    local function Data(faction)
        local data = {}
        for key, value in pairs(faction) do data[key] = value end
        return data
    end
    C_Reputation = {
        GetNumFactions = function() return #Listed() end,
        GetFactionDataByIndex = function(index)
            local faction = Listed()[index]
            return faction and Data(faction)
        end,
        GetFactionDataByID = function(factionID)
            for _, faction in ipairs(factions) do
                if faction.factionID == factionID then return Data(faction) end
            end
        end,
    }
    local function Faction(name)
        for _, faction in ipairs(factions) do
            if faction.name == name then return faction end
        end
    end
    local realTimer = C_Timer
    local timers = {}
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    local function RunTimers()
        local due = timers
        timers = {}
        for _, callback in ipairs(due) do callback() end
    end

    local frame1, frame2 = NewHistoryChatFrame(), NewHistoryChatFrame()
    local realChatFrame1, realChatFrame2, realWindows = ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = frame1, frame2, 2

    local base = 9000
    local function At(seconds) now = base + seconds end
    At(0)
    local feature = registeredChatFeatures[#registeredChatFeatures].feature
    feature.Enable()
    local hiddenLines = ns.Private.ChatCleaner.HiddenLines
    local standingFrame, noticeFrame
    for _, created in ipairs(createdFrames) do
        if created._events.UPDATE_FACTION then standingFrame = created end
        if created._events.PLAYER_ENTERING_BATTLEGROUND and created._events.UNIT_HEALTH then noticeFrame = created end
    end
    additionalChecks = additionalChecks + 1
    if not (hiddenLines and standingFrame and noticeFrame) then
        failures[#failures + 1] = "hidden standing: the matcher and its events should be set up"
    else
        local function StandingsChanged() standingFrame._scripts.OnEvent(standingFrame, "UPDATE_FACTION") end
        -- The game adds the hidden line to both windows, then tells addons.
        local function StandingLine()
            local line = { frame1:Add(HIDDEN), frame2:Add(HIDDEN) }
            noticeFrame._scripts.OnEvent(noticeFrame, "CHAT_MSG_SYSTEM", HIDDEN)
            return line
        end
        local function Shown(line, index)
            local frame = index == 2 and frame2 or frame1
            local text = frame:Text(line[index or 1])
            if text == HIDDEN then return "<hidden>" end
            return plain(text)
        end
        local function Expect(line, expected, label)
            for index = 1, 2 do
                additionalChecks = additionalChecks + 1
                local got = Shown(line, index)
                if got ~= expected then
                    failures[#failures + 1] = "hidden standing: " .. label .. " (window " .. index .. "): expected [" ..
                        expected .. "] got [" .. tostring(got) .. "]"
                end
            end
        end
        local MINUS = "\226\136\146"

        -- The standing changes a moment before the line, as reputation
        -- arrives.
        At(1)
        Faction("Frostwolf Clan").reaction = 5
        StandingsChanged()
        At(1.02)
        Expect(StandingLine(), "+ Friendly: Frostwolf Clan", "a standing reported just before the line styles it")

        -- The line comes first and waits for its standing.
        At(5)
        local early = StandingLine()
        Expect(early, "<hidden>", "a line waits for its standing")
        At(5.03)
        Faction("Frostwolf Clan").reaction = 6
        StandingsChanged()
        Expect(early, "+ Honored: Frostwolf Clan", "a standing reported just after the line styles it")

        -- A standing that changes without UPDATE_FACTION is found by the
        -- system line's late pass.
        At(10)
        local quiet = StandingLine()
        Faction("Bloodsail Buccaneers").reaction = 3
        Expect(quiet, "<hidden>", "a line waits while no standing has changed")
        At(10.4)
        RunTimers()
        Expect(quiet, MINUS .. " Unfriendly: Bloodsail Buccaneers", "a fallen standing gets a minus")

        -- A faction under a collapsed header is still read by its id.
        At(15)
        collapsed[67] = true
        StandingsChanged()
        Faction("Frostwolf Clan").reaction = 7
        StandingsChanged()
        Expect(StandingLine(), "+ Revered: Frostwolf Clan", "a faction under a collapsed header")
        collapsed[67] = nil

        -- The player's sex picks the label.
        At(20)
        sex = 3
        Faction("Booty Bay").reaction = 6
        StandingsChanged()
        Expect(StandingLine(), "+ Honored (her): Booty Bay", "a female character's label")
        sex = 2

        -- A standing line shown readably claims its change, before or after
        -- the game reports it, so a hidden line right after doesn't repeat it.
        At(25)
        Faction("Bloodsail Buccaneers").reaction = 2
        StandingsChanged()
        local _, readable = filter(nil, "CHAT_MSG_SYSTEM", "You are now Hostile with Bloodsail Buccaneers.", "")
        additionalChecks = additionalChecks + 1
        if plain(readable) ~= MINUS .. " Hostile: Bloodsail Buccaneers" then
            failures[#failures + 1] = "hidden standing: a readable line knows the standing fell, got [" .. tostring(plain(readable)) .. "]"
        end
        At(25.3)
        local afterShown = StandingLine()
        At(30)
        hiddenLines.Update()
        Expect(afterShown, "<hidden>", "a standing shown readably isn't repeated on a hidden line")

        At(35)
        filter(nil, "CHAT_MSG_SYSTEM", "You are now Exalted with Frostwolf Clan.", "")
        At(35.1)
        Faction("Frostwolf Clan").reaction = 8
        StandingsChanged()
        local afterEarlyShown = StandingLine()
        At(40)
        hiddenLines.Update()
        Expect(afterEarlyShown, "<hidden>", "a readable line before its standing still claims it")

        -- A change no line claimed doesn't land on a line much later.
        At(45)
        Faction("Bloodsail Buccaneers").reaction = 3
        StandingsChanged()
        At(50)
        local late = StandingLine()
        At(54)
        hiddenLines.Update()
        Expect(late, "<hidden>", "an old change doesn't style a later line")

        -- Out of lockdown, nothing is touched.
        inLockdown = false
        At(60)
        Faction("Bloodsail Buccaneers").reaction = 4
        StandingsChanged()
        Expect(StandingLine(), "<hidden>", "nothing changes outside lockdown")
    end

    feature.Disable()
    C_Timer = realTimer
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = realChatFrame1, realChatFrame2, realWindows
    ChatTypeInfo.SYSTEM = realSystemInfo
    C_ChatInfo, C_Reputation, UnitSex = nil, nil, nil
    for standing in ipairs(labels) do
        _G["FACTION_STANDING_LABEL" .. standing] = nil
    end
    FACTION_STANDING_LABEL6_FEMALE = nil
    issecretvalue = nil
end

-- "You have reached Rank 5." on WoW Forever, readable and hidden. The server
-- sends its wording, so other languages are told by the rank it names.
do
    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    local inLockdown = false
    C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
    local realSystemInfo, realFaction = ChatTypeInfo.SYSTEM, UnitFactionGroup
    ChatTypeInfo.SYSTEM = { r = 1, g = 1, b = 0, id = 1 }
    local rankStrings = {
        PVP_RANK_NUMBER = "Rank %d", PVP_RANK_9_0 = "First Sergeant", PVP_RANK_9_1 = "Sergeant Major",
        PVP_RANK_10_0 = "Stone Guard", PVP_RANK_10_0_FEMALE = "Stone Guard (her)", PVP_RANK_11_0 = "Blood Guard",
    }
    for key, text in pairs(rankStrings) do _G[key] = text end
    local side, sex, rank = "Horde", 2, 4
    UnitFactionGroup = function() return side end
    UnitSex = function() return sex end
    C_MajorFactions = {
        GetMajorFactionProgressionInfo = function(factionID)
            if factionID == 2800 and rank then return { renownLevel = rank } end
        end,
    }
    local realTimer = C_Timer
    local timers = {}
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    local function RunTimers()
        local due = timers
        timers = {}
        for _, callback in ipairs(due) do callback() end
    end
    local frame1, frame2 = NewHistoryChatFrame(), NewHistoryChatFrame()
    local realChatFrame1, realChatFrame2, realWindows = ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = frame1, frame2, 2
    local base = 9200
    local function At(seconds) now = base + seconds end
    At(0)
    local feature = registeredChatFeatures[#registeredChatFeatures].feature
    feature.Enable()
    local hiddenLines = ns.Private.ChatCleaner.HiddenLines
    local standingFrame, noticeFrame
    for _, created in ipairs(createdFrames) do
        if created._events.UPDATE_FACTION then standingFrame = created end
        if created._events.PLAYER_ENTERING_BATTLEGROUND and created._events.UNIT_HEALTH then noticeFrame = created end
    end

    local function Check(got, expected, label)
        additionalChecks = additionalChecks + 1
        if got ~= expected then
            failures[#failures + 1] = "rank: " .. label .. ": expected [" .. tostring(expected) .. "] got [" .. tostring(got) .. "]"
        end
    end
    local function Filtered(message, event)
        local _, text = filter(nil, event or "CHAT_MSG_SYSTEM", message, "")
        return plain(text)
    end
    local function FactionsChanged(event) standingFrame._scripts.OnEvent(standingFrame, event or "UPDATE_FACTION") end
    local function HiddenLine()
        local line = { frame1:Add(HIDDEN), frame2:Add(HIDDEN) }
        noticeFrame._scripts.OnEvent(noticeFrame, "CHAT_MSG_SYSTEM", HIDDEN)
        return line
    end
    local function ExpectHidden(line, expected, label)
        for index, frame in ipairs({ frame1, frame2 }) do
            local text = frame:Text(line[index])
            Check(text == HIDDEN and "<hidden>" or plain(text), expected, label .. " (window " .. index .. ")")
        end
    end

    -- The line as it came, before the game reports the new rank.
    At(1)
    Check(Filtered("You have reached Rank 5."), "+ Rank 5: First Sergeant", "the line names the rank's title")
    Check(Filtered("You have reached Rank 5."), "+ Rank 5: First Sergeant", "a second chat window shows the same")
    Check(Filtered("You have reached Rank 5.", "CHAT_MSG_SAY"), "You have reached Rank 5.", "a player saying it keeps their words")
    side = "Alliance"
    Check(Filtered("You have reached Rank 5."), "+ Rank 5: Sergeant Major", "the Alliance has its own titles")
    side = "Horde"
    PVP_RANK_9_0 = nil
    Check(Filtered("You have reached Rank 5."), "+ Rank 5", "a rank without a title")
    PVP_RANK_9_0 = rankStrings.PVP_RANK_9_0

    -- Its rank, reported late and in a battleground, isn't named again.
    inLockdown = true
    At(1.2)
    rank = 5
    FactionsChanged()
    local afterShown = HiddenLine()
    At(1.7)
    RunTimers()
    ExpectHidden(afterShown, "<hidden>", "a rank shown readably isn't repeated on a hidden line")

    -- Hidden in a battleground: the rank rises just before the line, or is
    -- found by the line's late pass.
    At(10)
    rank, sex = 6, 3
    FactionsChanged()
    At(10.05)
    ExpectHidden(HiddenLine(), "+ Rank 6: Stone Guard (her)", "a rank reported just before the line")
    sex = 2
    At(20)
    local waiting = HiddenLine()
    ExpectHidden(waiting, "<hidden>", "a line waits while the rank hasn't risen")
    rank = 7
    At(20.4)
    RunTimers()
    ExpectHidden(waiting, "+ Rank 7: Blood Guard", "a rank found by the late pass")

    -- Data arriving late, or a new season's lower rank, is no rise.
    At(30)
    rank = nil
    FactionsChanged("PLAYER_ENTERING_WORLD")
    rank = 7
    FactionsChanged()
    rank = 0
    FactionsChanged("PLAYER_ENTERING_WORLD")
    rank = 7
    FactionsChanged()
    local settled = HiddenLine()
    At(34)
    hiddenLines.Update()
    ExpectHidden(settled, "<hidden>", "a loading screen brings no rise")

    -- Another language: the rank just reached, or the next one when the game
    -- reports it after the line.
    inLockdown = false
    PVP_RANK_NUMBER = "Rang %d"
    At(40)
    Check(Filtered("Ihr habt Rang 8 erreicht."), "+ Rang 8", "the next rank's name tells the line")
    Check(Filtered("Ihr habt Rang 8 erreicht."), "+ Rang 8", "the second window's, too")
    At(50)
    rank = 9
    FactionsChanged()
    Check(Filtered("Ihr habt Rang 9 erreicht."), "+ Rang 9", "a rank reported before the line")
    At(60)
    Check(Filtered("Ihr habt Rang 9 erwähnt."), "Ihr habt Rang 9 erwähnt.", "a rank reached long ago isn't news")
    Check(Filtered("Ihr habt Rang 100 erreicht."), "Ihr habt Rang 100 erreicht.", "part of a longer number is no rank")
    Check(Filtered("Erlernt: |Hspell:1|h[Finsterer Stoß (Rang 10)]|h"):find("^%+ Rang") == nil, true, "a linked spell's rank isn't the player's")

    feature.Disable()
    C_Timer = realTimer
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = realChatFrame1, realChatFrame2, realWindows
    ChatTypeInfo.SYSTEM, UnitFactionGroup = realSystemInfo, realFaction
    C_ChatInfo, C_MajorFactions, UnitSex = nil, nil, nil
    for key in pairs(rankStrings) do _G[key] = nil end
    issecretvalue = nil
end

-- Changing talents inside a battleground brings a "You have learned ..." or
-- "You have unlearned ..." line for each spell, which WoW Forever hides as
-- well. Each is rewritten in the chat history from the spell that joined or
-- left the spellbook within a moment of it.
do
    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    local inLockdown = true
    C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
    local realSystemInfo = ChatTypeInfo.SYSTEM
    ChatTypeInfo.SYSTEM = { r = 1, g = 1, b = 0, id = 1 }
    local realEnum = Enum
    local SPELL, FUTURE_SPELL = 1, 2
    Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 }, SpellBookItemType = { Spell = SPELL, FutureSpell = FUTURE_SPELL } }
    local spells = {
        [6603] = { name = "Attack" },
        [3127] = { name = "Parry", subtext = "Passive" },
        [1752] = { name = "Sinister Strike" },
        [14251] = { name = "Riposte" },
        [16511] = { name = "Hemorrhage" },
        [14183] = { name = "Premeditation" },
        [14076] = { name = "Dirty Tricks" },
        [90001] = { name = "Death Mark", subtext = "Rank 2" },
        [90002] = { name = "Death Mark", subtext = "Rank 3" },
        [3128] = { name = "Dodge", subtext = "Passive" },
        [2983] = { name = "Sprint" },
        [5171] = { name = "Slice and Dice" },
        [1784] = { name = "Stealth" },
        [23451] = { name = "Speed" },
    }
    C_Spell = {
        GetSpellName = function(spellID) return spells[spellID] and spells[spellID].name end,
        GetSpellSubtext = function(spellID) return spells[spellID] and (spells[spellID].subtext or "") end,
    }
    -- The book's skill lines and their items: an id, or { id, future = true }
    -- for a spell not learned yet, or { id, offSpec = true }.
    local book = {
        { items = { 6603, 3127 } },
        { items = { 1752, 14251 } },
        { items = { 5171 }, offSpecID = 260 },
        { items = { 1784 }, shouldHide = true },
    }
    local function Item(slot)
        local first = 0
        for _, line in ipairs(book) do
            if slot <= first + #line.items then
                local item = line.items[slot - first]
                if type(item) ~= "table" then item = { item } end
                return {
                    actionID = item[1], spellID = item[1], name = spells[item[1]].name, subName = "",
                    itemType = item.future and FUTURE_SPELL or SPELL, isPassive = false, isOffSpec = item.offSpec == true,
                }
            end
            first = first + #line.items
        end
    end
    C_SpellBook = {
        GetNumSpellBookSkillLines = function() return #book end,
        GetSpellBookSkillLineInfo = function(index)
            local first = 0
            for i = 1, index - 1 do first = first + #book[i].items end
            local line = book[index]
            return line and {
                name = "Line " .. index, iconID = 0, itemIndexOffset = first, numSpellBookItems = #line.items,
                isGuild = false, shouldHide = line.shouldHide == true, offSpecID = line.offSpecID,
            }
        end,
        GetSpellBookItemInfo = function(slot, bank)
            if bank ~= Enum.SpellBookSpellBank.Player then return nil end
            return Item(slot)
        end,
    }
    local realTimer = C_Timer
    local timers = {}
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    local function RunTimers()
        local due = timers
        timers = {}
        for _, callback in ipairs(due) do callback() end
    end

    local frame1, frame2 = NewHistoryChatFrame(), NewHistoryChatFrame()
    local realChatFrame1, realChatFrame2, realWindows = ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = frame1, frame2, 2

    local base = 10000
    local function At(seconds) now = base + seconds end
    At(0)
    local feature = registeredChatFeatures[#registeredChatFeatures].feature
    feature.Enable()
    local hiddenLines = ns.Private.ChatCleaner.HiddenLines
    local spellFrame, noticeFrame
    for _, created in ipairs(createdFrames) do
        if created._events.SPELLS_CHANGED then spellFrame = created end
        if created._events.PLAYER_ENTERING_BATTLEGROUND and created._events.UNIT_HEALTH then noticeFrame = created end
    end
    additionalChecks = additionalChecks + 1
    if not (hiddenLines and spellFrame and noticeFrame) then
        failures[#failures + 1] = "hidden spells: the matcher and its events should be set up"
    else
        local function SpellsChanged() spellFrame._scripts.OnEvent(spellFrame, "SPELLS_CHANGED") end
        -- The game adds the hidden line to both windows, then tells addons.
        local function SpellLine()
            local line = { frame1:Add(HIDDEN), frame2:Add(HIDDEN) }
            noticeFrame._scripts.OnEvent(noticeFrame, "CHAT_MSG_SYSTEM", HIDDEN)
            return line
        end
        local function Shown(line, index)
            local frame = index == 2 and frame2 or frame1
            local text = frame:Text(line[index or 1])
            if text == HIDDEN then return "<hidden>" end
            return plain(text)
        end
        local function Expect(line, expected, label)
            for index = 1, 2 do
                additionalChecks = additionalChecks + 1
                local got = Shown(line, index)
                if got ~= expected then
                    failures[#failures + 1] = "hidden spells: " .. label .. " (window " .. index .. "): expected [" ..
                        expected .. "] got [" .. tostring(got) .. "]"
                end
            end
        end
        local MINUS = "\226\136\146"

        -- A talent change: the lines come first, then the book changes. Each
        -- spell names a line, unlearned ones first.
        At(1)
        local respec = { SpellLine(), SpellLine(), SpellLine(), SpellLine() }
        Expect(respec[1], "<hidden>", "a line waits for its spell")
        At(1.02)
        book[2].items = { 1752, 16511, 14183, 14076 }
        SpellsChanged()
        Expect(respec[1], MINUS .. " Unlearned: [Riposte]", "a spell that left the book")
        Expect(respec[2], "+ Learned: [Hemorrhage]", "the first spell that joined the book")
        Expect(respec[3], "+ Learned: [Premeditation]", "the second spell that joined the book")
        Expect(respec[4], "+ Learned: [Dirty Tricks]", "the third spell that joined the book")

        -- The book changes first; the line names the spell with its rank.
        At(5)
        book[2].items = { 1752, 16511, 14183, 14076, 90001 }
        SpellsChanged()
        At(5.02)
        Expect(SpellLine(), "+ Learned: [Death Mark (Rank 2)]", "a spell's rank, from a change just before the line")

        -- A higher rank taking a lower one's place is one line, not two.
        At(10)
        book[2].items = { 1752, 16511, 14183, 14076, 90002 }
        SpellsChanged()
        local upgraded = SpellLine()
        At(10.05)
        local other = SpellLine()
        Expect(upgraded, "+ Learned: [Death Mark (Rank 3)]", "a higher rank")
        Expect(other, "<hidden>", "the lower rank it replaced takes no line")

        -- A passive keeps its subtext, as the game links it.
        At(15)
        book[1].items = { 6603, 3127, 3128 }
        SpellsChanged()
        Expect(SpellLine(), "+ Learned: [Dodge (Passive)]", "a passive's subtext")

        -- A spell that leaves the book without SPELLS_CHANGED is found by the
        -- line's late pass.
        At(20)
        local quiet = SpellLine()
        book[2].items = { 1752, 16511, 14183, 90002 }
        Expect(quiet, "<hidden>", "a line waits while the book hasn't changed")
        At(20.4)
        RunTimers()
        Expect(quiet, MINUS .. " Unlearned: [Dirty Tricks]", "a spell found by the late pass")

        -- Off-spec spells, hidden skill lines and spells not learned yet
        -- aren't lessons; a spell not learned yet is one once it's learned.
        At(25)
        book[2].items = { 1752, 16511, 14183, 90002, { 2983, future = true }, { 1784, offSpec = true } }
        book[3].items = { 5171, 1784 }
        book[4].items = { 1784, 23451 }
        SpellsChanged()
        local nothing = SpellLine()
        hiddenLines.Update()
        Expect(nothing, "<hidden>", "off-spec, hidden and future spells name no line")
        At(30)
        book[2].items = { 1752, 16511, 14183, 90002, 2983, { 1784, offSpec = true } }
        SpellsChanged()
        Expect(SpellLine(), "+ Learned: [Sprint]", "a future spell once it's learned")

        -- After a loading screen the book settles: a battleground's own spell
        -- joining it names no line, such as the battleground's notices.
        At(35)
        spellFrame._scripts.OnEvent(spellFrame, "PLAYER_ENTERING_WORLD")
        At(36)
        book[1].items = { 6603, 3127, 3128, 23451 }
        SpellsChanged()
        At(36.1)
        local notice = SpellLine()
        hiddenLines.Update()
        Expect(notice, "<hidden>", "a spell added as the book settles names no line")
        At(45)
        book[1].items = { 6603, 3127, 3128 }
        SpellsChanged()
        Expect(SpellLine(), MINUS .. " Unlearned: [Speed]", "a change once the book has settled")

        -- A change no line claimed doesn't land on a line much later.
        At(50)
        book[1].items = { 6603, 3127 }
        SpellsChanged()
        At(55)
        local late = SpellLine()
        hiddenLines.Update()
        Expect(late, "<hidden>", "an old change doesn't style a later line")

        -- A change outside lockdown has a readable line of its own.
        At(60)
        inLockdown = false
        book[1].items = { 6603, 3127, 3128 }
        SpellsChanged()
        inLockdown = true
        At(60.5)
        local afterReadable = SpellLine()
        hiddenLines.Update()
        Expect(afterReadable, "<hidden>", "a change outside lockdown names no hidden line")
    end

    feature.Disable()
    C_Timer = realTimer
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = realChatFrame1, realChatFrame2, realWindows
    ChatTypeInfo.SYSTEM = realSystemInfo
    C_ChatInfo, C_SpellBook, C_Spell = nil, nil, nil
    Enum = realEnum
    issecretvalue = nil
end

-- Guild joins, departures and kicks: styled when readable, and inside
-- battlegrounds, where WoW Forever hides them, named from the guild's event
-- log, which is asked for when a hidden line nothing else explains waits.
do
    local function ExpectReadable(message, expected, label)
        additionalChecks = additionalChecks + 1
        local _, out = filter(nil, "CHAT_MSG_SYSTEM", message, "")
        if plain(out) ~= expected then
            failures[#failures + 1] = "guild lines: " .. label .. ": expected [" .. expected .. "] got [" .. tostring(plain(out)) .. "]"
        end
    end
    ExpectReadable("Viper-II has been kicked out of the guild by Aerwryn Nightshade.",
        "Viper was kicked from the guild by Aerwryn Nightshade", "a kick names who kicked")
    ExpectReadable("Viper has joined the guild.", "Viper joined the guild", "a join")
    ExpectReadable("Viper has left the guild.", "Viper left the guild", "a departure")

    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    local inLockdown = true
    C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
    local realSystemInfo = ChatTypeInfo.SYSTEM
    ChatTypeInfo.SYSTEM = { r = 1, g = 1, b = 0, id = 1 }
    local inGuild = true
    local log = {
        { "invite", "Aerwryn Nightshade", "Viper-II" },
        { "join", "Viper-II" },
    }
    local asks = 0
    IsInGuild = function() return inGuild end
    QueryGuildEventLog = function() asks = asks + 1 end
    GetNumGuildEvents = function() return #log end
    GetGuildEventInfo = function(index)
        local entry = log[index]
        return entry[1], entry[2], entry[3], entry[4], 0, 0, 0, 1
    end
    local realTimer = C_Timer
    local timers = {}
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    local function RunTimers()
        local due = timers
        timers = {}
        for _, callback in ipairs(due) do callback() end
    end

    local frame1, frame2 = NewHistoryChatFrame(), NewHistoryChatFrame()
    local realChatFrame1, realChatFrame2, realWindows = ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = frame1, frame2, 2

    local base = 11000
    local function At(seconds) now = base + seconds end
    At(0)
    local feature = registeredChatFeatures[#registeredChatFeatures].feature
    feature.Enable()
    local noticeFrame
    for _, created in ipairs(createdFrames) do
        if created._events.PLAYER_ENTERING_BATTLEGROUND and created._events.GUILD_EVENT_LOG_UPDATE then
            noticeFrame = created
        end
    end
    additionalChecks = additionalChecks + 1
    if not noticeFrame then
        failures[#failures + 1] = "hidden guild lines: the guild log event should be watched"
    else
        local function Fire(event, ...) noticeFrame._scripts.OnEvent(noticeFrame, event, ...) end
        local function GuildLine()
            local line = { frame1:Add(HIDDEN), frame2:Add(HIDDEN) }
            Fire("CHAT_MSG_SYSTEM", HIDDEN)
            return line
        end
        local function Shown(line, index)
            local frame = index == 2 and frame2 or frame1
            local text = frame:Text(line[index or 1])
            if text == HIDDEN then return "<hidden>" end
            return plain(text)
        end
        local function Expect(line, expected, label)
            for index = 1, 2 do
                additionalChecks = additionalChecks + 1
                local got = Shown(line, index)
                if got ~= expected then
                    failures[#failures + 1] = "hidden guild lines: " .. label .. " (window " .. index .. "): expected [" ..
                        expected .. "] got [" .. tostring(got) .. "]"
                end
            end
        end
        local function ExpectAsks(expected, label)
            additionalChecks = additionalChecks + 1
            if asks ~= expected then
                failures[#failures + 1] = "hidden guild lines: " .. label .. ": expected " .. expected ..
                    " log requests, got " .. asks
            end
        end

        -- A loading screen reads the log, so only what happens after counts.
        Fire("PLAYER_ENTERING_WORLD")
        ExpectAsks(1, "a loading screen reads the log")
        At(0.2)
        Fire("GUILD_EVENT_LOG_UPDATE")

        -- A kick: the line waits through the late pass, then asks for the log.
        At(5)
        local kick = GuildLine()
        ExpectAsks(1, "a new line doesn't ask at once")
        At(5.4)
        RunTimers()
        ExpectAsks(2, "a line still waiting after the late pass asks for the log")
        Expect(kick, "<hidden>", "a line waits for the log")
        log[#log + 1] = { "remove", "Aerwryn Nightshade", "Viper-II" }
        At(5.6)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(kick, "Viper was kicked from the guild by Aerwryn Nightshade", "a kick from the log")

        At(10)
        local join = GuildLine()
        At(10.4)
        RunTimers()
        log[#log + 1] = { "join", "Newbie" }
        At(10.5)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(join, "Newbie joined the guild", "a join from the log")

        At(15)
        local quit = GuildLine()
        At(15.4)
        RunTimers()
        log[#log + 1] = { "quit", "Oldtimer" }
        At(15.5)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(quit, "Oldtimer left the guild", "a departure from the log")

        -- The same entry again is new too: someone who rejoins.
        At(20)
        local rejoin = GuildLine()
        At(20.4)
        RunTimers()
        log[#log + 1] = { "join", "Newbie" }
        At(20.5)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(rejoin, "Newbie joined the guild", "the same entry twice")

        -- The log read for another reason, as when the guild log is opened,
        -- names nothing; what it read then doesn't count later.
        At(25)
        local other = GuildLine()
        log[#log + 1] = { "join", "Stranger" }
        At(25.1)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(other, "<hidden>", "a log the line didn't ask for")
        At(25.4)
        RunTimers()
        At(25.5)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(other, "<hidden>", "an entry read before the ask")

        -- An answer that comes too late names nothing.
        At(30)
        local slow = GuildLine()
        At(30.4)
        RunTimers()
        log[#log + 1] = { "quit", "Stranger" }
        At(34)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(slow, "<hidden>", "a late answer")

        -- A guild line shown readably reads the log again, so its entry isn't
        -- taken for a hidden line later.
        At(40)
        local before = asks
        ExpectReadable("Oldtimer has joined the guild.", "Oldtimer joined the guild", "a readable join")
        ExpectAsks(before + 1, "a readable guild line reads the log")
        log[#log + 1] = { "join", "Oldtimer" }
        At(40.2)
        Fire("GUILD_EVENT_LOG_UPDATE")
        At(45)
        local unrelated = GuildLine()
        At(45.4)
        RunTimers()
        At(45.5)
        Fire("GUILD_EVENT_LOG_UPDATE")
        Expect(unrelated, "<hidden>", "a readable line's entry isn't reused")

        -- Outside a guild, nothing is asked.
        inGuild = false
        At(50)
        before = asks
        GuildLine()
        At(50.4)
        RunTimers()
        ExpectAsks(before, "no guild, no request")
        inGuild = true

        -- Out of lockdown, nothing is touched or asked.
        inLockdown = false
        At(55)
        before = asks
        local outside = GuildLine()
        At(55.4)
        RunTimers()
        ExpectAsks(before, "no request outside lockdown")
        Expect(outside, "<hidden>", "nothing changes outside lockdown")
    end

    feature.Disable()
    C_Timer = realTimer
    ChatFrame1, ChatFrame2, NUM_CHAT_WINDOWS = realChatFrame1, realChatFrame2, realWindows
    ChatTypeInfo.SYSTEM = realSystemInfo
    C_ChatInfo, IsInGuild, QueryGuildEventLog, GetNumGuildEvents, GetGuildEventInfo = nil, nil, nil, nil, nil
    issecretvalue = nil
end

-- Retail and Forever: Blizzard code prints through AddMessage and keeps
-- running, so the line is edited after it is added rather than replacing
-- AddMessage, which would taint that code.
do
    local HIDDEN = {}
    issecretvalue = function(value) return value == HIDDEN end
    local realHook = hooksecurefunc
    hooksecurefunc = function(target, method, hook)
        local original = target[method]
        target[method] = function(...)
            original(...)
            hook(...)
        end
    end

    local frame = { lines = {} }
    local function original(self, message, r, g, b)
        table.insert(self.lines, { message, r, g, b })
    end
    frame.AddMessage = original
    function frame:TransformMessages(predicate, transform)
        for i, line in ipairs(self.lines) do
            if predicate(line[1], line[2], line[3], line[4]) then
                self.lines[i] = { transform(line[1], line[2], line[3], line[4]) }
            end
        end
    end
    -- Removing a line rebuilds Blizzard's chat history from the addon's
    -- answer, which taints it for every later AddMessage.
    local removals = 0
    function frame:RemoveMessagesByPredicate()
        removals = removals + 1
    end

    postProcessor.HookChatFrameAddMessage(frame)
    additionalChecks = additionalChecks + 1
    if frame._CP_AddMessagePostHooked ~= true or frame._CP_OriginalAddMessage ~= nil then
        failures[#failures + 1] = "post-hook: expected a secure post-hook instead of a replaced AddMessage"
    end

    frame:AddMessage("Gorb Garnsson has left the battle.", 1, 1, 0)
    additionalChecks = additionalChecks + 1
    local last = frame.lines[#frame.lines]
    if not last or plain(last[1]) ~= "Gorb Garnsson left" or last[2] ~= 1 then
        failures[#failures + 1] = "post-hook: expected the added line restyled with its color kept, got [" .. tostring(last and last[1]) .. "]"
    end

    -- Hidden lines are left alone. A line the post-processor always hides is
    -- emptied, never removed.
    local handledFrame
    postProcessor.SetHiddenLineHandler(function(hiddenFrame) handledFrame = hiddenFrame end)
    frame:AddMessage(HIDDEN, 1, 1, 0)
    additionalChecks = additionalChecks + 1
    if handledFrame ~= frame then
        failures[#failures + 1] = "post-hook: a hidden line should go to the hidden line handler"
    end
    postProcessor.SetHiddenLineHandler(ns.Private.ChatCleaner.HiddenLines.OnHiddenLineAdded)
    frame:AddMessage("Auctionator: scan complete", 1, 1, 1)
    additionalChecks = additionalChecks + 1
    if #frame.lines ~= 3 or frame.lines[2][1] ~= HIDDEN or frame.lines[3][1] ~= "" or removals ~= 0 then
        failures[#failures + 1] = "post-hook: expected the hidden line kept and the Auctionator line emptied, got "
            .. #frame.lines .. " lines, " .. removals .. " removals"
    end

    -- Blizzard's money receipt after a merchant or mailbox repeats Chat
    -- Cleaner's own money line, so it is emptied too.
    frame:AddMessage("You gained: |cffffffff28|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 68|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t|r", 1, 1, 0)
    additionalChecks = additionalChecks + 1
    if #frame.lines ~= 4 or frame.lines[4][1] ~= "" or frame.lines[4][2] ~= 1 then
        failures[#failures + 1] = "post-hook: expected the money receipt emptied, got [" .. tostring(frame.lines[#frame.lines][1]) .. "]"
    end

    -- The chat filter drops those lines before they are added: the in-game
    -- path through the real filters.
    local registered = {}
    local realAddFilter, realRemoveFilter = ChatFrame_AddMessageEventFilter, ChatFrame_RemoveMessageEventFilter
    ChatFrame_AddMessageEventFilter = function(event, callback) registered[event] = callback end
    ChatFrame_RemoveMessageEventFilter = function(event) registered[event] = nil end
    local lifecycle = ns.Private.ChatCleanerLifecycle.Create({
        FilterImpl = filter,
        ShouldDropBeforeAdd = postProcessor.ShouldDropBeforeAdd,
        ShouldDropChannelNotice = postProcessor.ShouldDropChannelNotice,
    })
    lifecycle.Enable()

    local function Deliver(event, message)
        local results = { registered[event](frame, event, message, "") }
        if results[1] then return end
        frame:AddMessage(results[2], 1, 1, 0)
    end

    additionalChecks = additionalChecks + 1
    if registered.CHAT_MSG_CHANNEL_NOTICE(frame, "CHAT_MSG_CHANNEL_NOTICE", "YOU_CHANGED") ~= true
        or registered.CHAT_MSG_CHANNEL_NOTICE(frame, "CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT") ~= true
        or registered.CHAT_MSG_CHANNEL_NOTICE(frame, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED") ~= false then
        failures[#failures + 1] = "post-hook: expected changed and left channel notices dropped before they are added"
    end

    -- A Forever honor gain prints twice: the first line is restyled, the second never added.
    local linesBefore = #frame.lines
    Deliver("CHAT_MSG_CURRENCY", "You receive currency: |cnIQ1:|Hcurrency:1901:0|h[Honor Points]|h|rx4")
    Deliver("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 4 Honor.")
    additionalChecks = additionalChecks + 1
    if #frame.lines ~= linesBefore + 1 or plain(frame.lines[#frame.lines][1]) ~= "+ 4 Honor Points" then
        failures[#failures + 1] = "post-hook: expected one honor line, got " .. (#frame.lines - linesBefore)
            .. " ending in [" .. tostring(plain(frame.lines[#frame.lines][1])) .. "]"
    end

    -- Two gains of one kind are two lines.
    linesBefore = #frame.lines
    Deliver("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 5 Honor.")
    Deliver("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 5 Honor.")
    additionalChecks = additionalChecks + 1
    if #frame.lines ~= linesBefore + 2 then
        failures[#failures + 1] = "post-hook: expected two honor lines for two gains, got " .. (#frame.lines - linesBefore)
    end

    -- A player's words are never dropped, even when they read like a dropped line.
    linesBefore = #frame.lines
    Deliver("CHAT_MSG_GUILD", "+ Honor Points x5")
    additionalChecks = additionalChecks + 1
    if #frame.lines ~= linesBefore + 1 or removals ~= 0 then
        failures[#failures + 1] = "post-hook: expected guild chat kept and nothing removed"
    end

    lifecycle.Disable()
    ChatFrame_AddMessageEventFilter, ChatFrame_RemoveMessageEventFilter = realAddFilter, realRemoveFilter

    -- Turning Chat Cleaner off leaves later lines untouched.
    postProcessor.RestoreChatFrameAddMessage(frame)
    frame:AddMessage("Gorb Garnsson has left the battle.", 1, 1, 0)
    additionalChecks = additionalChecks + 1
    if frame.lines[#frame.lines][1] ~= "Gorb Garnsson has left the battle." then
        failures[#failures + 1] = "post-hook: expected no edits once restored"
    end

    hooksecurefunc = realHook
    issecretvalue = nil
end

-- The chat filter's own lines pass the chat frame's post-processor as they
-- are: it restyles lines the filter never saw. "Loot: Group Loot" once came
-- out as an item looted, "Loot + Group Loot".
do
    groupMembers = 2
    local lines = {
        "Looting set to Group Loot.",
        "Looting changed to free-for-all.",
        "Loot threshold set to Uncommon.",
        "Dungeon Difficulty set to Heroic.",
        "You won an auction for Malachite",
    }
    for _, message in ipairs(lines) do
        now = now + 60
        local hidden, filtered = filter(nil, "CHAT_MSG_SYSTEM", message, "")
        local captured
        if not hidden and filtered then
            postProcessor.ProcessMessage({}, function(_, text) captured = text end, filtered, {})
        end
        additionalChecks = additionalChecks + 1
        if not filtered or filtered == message then
            failures[#failures + 1] = "filter then post: the filter should style [" .. message .. "]"
        elseif captured ~= filtered then
            failures[#failures + 1] = "filter then post: [" .. plain(filtered) .. "] became [" .. tostring(plain(captured)) .. "]"
        end
    end
    groupMembers = 0
end

-- /roll results: the roller's name takes their class color, found on a
-- visible unit or remembered from their chat messages.
do
    -- The in-game path: the chat filter formats the line, then the chat
    -- frame's AddMessage hook post-processes it.
    local function Roll(message)
        local _, filtered = filter(nil, "CHAT_MSG_SYSTEM", message, "")
        local captured
        postProcessor.ProcessMessage({}, function(_, text) captured = text end, filtered, {})
        return captured
    end
    local warriorColor, mageColor = "|cffc69b6d", "|cff3fc6ea"

    -- Your own roll reads "You roll", which keeps the plain roll color.
    local out = Roll("Tester rolls 29 (1-100)")
    additionalChecks = additionalChecks + 1
    if plain(out) ~= "You roll 29 (1-100)" or out:find(warriorColor, 1, true) then
        failures[#failures + 1] = "roll: your own roll should read You without a class color, got [" .. tostring(out) .. "]"
    end

    out = Roll("Koji Kurosawa rolls 77 (1-100)")
    additionalChecks = additionalChecks + 1
    if plain(out) ~= "Koji Kurosawa rolls 77 (1-100)" or out:find(warriorColor, 1, true) or out:find(mageColor, 1, true) then
        failures[#failures + 1] = "roll: an unknown roller should keep the plain color, got [" .. tostring(out) .. "]"
    end

    -- WoW Forever: UnitName returns the surname separately, while the roll
    -- line names the player in full.
    local realUnitName, realUnitClass = UnitName, UnitClass
    Carpenter.Client.isForever = true
    UnitName = function(unit)
        if unit == "player" then return "Koji", "Kurosawa" end
        if unit == "party1" then return "Merrek", "Grimaldus" end
    end
    UnitClass = function(unit)
        if unit == "player" then return "Rogue", "ROGUE" end
        if unit == "party1" then return "Priest", "PRIEST" end
        return nil, nil
    end
    out = Roll("Koji Kurosawa rolls 29 (1-100)")
    additionalChecks = additionalChecks + 1
    if plain(out) ~= "Koji Kurosawa rolls 29 (1-100)" or not out:find("|cfffff468Koji Kurosawa|r", 1, true) then
        failures[#failures + 1] = "roll: Forever surnames should still find your class, got [" .. tostring(out) .. "]"
    end
    -- The class lookup itself also finds party members by their full name.
    groupMembers = 1
    local social = ns.Private.ChatCleanerSocial.Create()
    additionalChecks = additionalChecks + 1
    if social.GetPlayerClassColor("Merrek Grimaldus") ~= "|cffffffff" then
        failures[#failures + 1] = "roll: Forever surnames should find a party member's class, got " .. tostring(social.GetPlayerClassColor("Merrek Grimaldus"))
    end
    groupMembers = 0

    -- Being removed from a group is red, like leaving one or a disband.
    for _, line in ipairs({ "You have been removed from the group.", "You have been removed from the raid." }) do
        local removed = social.FormatSystemSocialMessage(line)
        additionalChecks = additionalChecks + 1
        if removed ~= "|cffff4040Removed from the group|r" then
            failures[#failures + 1] = "group: being removed should be red, got [" .. tostring(removed) .. "]"
        end
    end

    -- In a party or raid the roll keeps that chat's color, not the class color.
    groupMembers = 2
    out = Roll("Koji Kurosawa rolls 29 (1-100)")
    additionalChecks = additionalChecks + 1
    if not out or out:find("|cfffff468", 1, true) or not out:find("|cffaaaaffKoji Kurosawa|r", 1, true) then
        failures[#failures + 1] = "roll: in a party the roller should use the party color, got [" .. tostring(out) .. "]"
    end
    inRaid = true
    out = Roll("Koji Kurosawa rolls 29 (1-100)")
    additionalChecks = additionalChecks + 1
    if not out or out:find("|cfffff468", 1, true) or not out:find("|cffff7f00Koji Kurosawa|r", 1, true) then
        failures[#failures + 1] = "roll: in a raid the roller should use the raid color, got [" .. tostring(out) .. "]"
    end
    inRaid = false
    groupMembers = 0
    Carpenter.Client.isForever = nil
    UnitName, UnitClass = realUnitName, realUnitClass

    GetPlayerInfoByGUID = function(guid)
        if guid == "Player-1-0000KOJI" then return "Mage", "MAGE" end
    end
    filter(nil, "CHAT_MSG_SAY", "1v1", "Koji Kurosawa", "Common", "", "", "", 0, 0, "", 7, 1, "Player-1-0000KOJI")
    out = Roll("Koji Kurosawa rolls 77 (1-100)")
    additionalChecks = additionalChecks + 1
    if plain(out) ~= "Koji Kurosawa rolls 77 (1-100)" or not out:find(mageColor .. "Koji Kurosawa|r", 1, true) then
        failures[#failures + 1] = "roll: a roller seen in chat should use their class color, got [" .. tostring(out) .. "]"
    end
    GetPlayerInfoByGUID = nil
end

-- Honor lines keep the amount the game gave, and only the game's own lines count.
do
    -- The in-game path. Each line is a new gain, past the duplicate window.
    local function Honor(event, message)
        now = now + 60
        local hidden, filtered = filter(nil, event, message, "")
        if hidden then return nil end
        local captured
        postProcessor.ProcessMessage({}, function(_, text) captured = text end, filtered or message, {})
        return captured
    end

    -- Each client's own wording, from its COMBATLOG_HONOR* and CURRENCY_GAINED* strings.
    local amounts = {
        -- Forever and Retail
        { "CHAT_MSG_CURRENCY", "You receive currency: |cnIQ1:|Hcurrency:1901:0|h[Honor Points]|h|rx4", "4" },
        { "CHAT_MSG_CURRENCY", "You receive currency: |cffffffff|Hcurrency:1901:0|h[Honor Points]|h|rx4", "4" },
        { "CHAT_MSG_CURRENCY", "You receive currency: |cnIQ1:|Hcurrency:1792:0|h[Honor]|h|rx4", "4" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 4 Honor.", "4" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies (Honorable Kill). You gain 4 Honor.", "4" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies (Honorable Kill: Private). You gain 4 Honor.", "4" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies (Honorable Kill: Private). You gain 4 Honor (2 Rested bonus).", "4" },
        -- Classic
        { "CHAT_MSG_CURRENCY", "You receive currency: |cffffffff|Hcurrency:1901:0|h[Honor Points]|h|r x3.", "3" },
        { "CHAT_MSG_CURRENCY", "You receive currency: |cffe6cc80|Hcurrency:392:0|h[Honor Points]|h|r x12.", "12" },
        { "CHAT_MSG_SYSTEM", "You have been awarded 3 honor points.", "3" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 3 honor points.", "3" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies, honorable kill Rank: Private (Estimated Honor Points: 3)", "3" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies, honorable kill Rank: Private (3 Honor Points)", "3" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies, honorable kill Rank: Private (3 Honor Points, +2 Rested)", "3" },
        { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies, honorable kill (3 Honor Points)", "3" },
    }
    for _, case in ipairs(amounts) do
        local out = Honor(case[1], case[2])
        additionalChecks = additionalChecks + 1
        if plain(out) ~= "+ " .. case[3] .. " Honor Points" then
            failures[#failures + 1] = "honor: [" .. case[2] .. "] should read + " .. case[3] .. " Honor Points, got [" .. tostring(plain(out)) .. "]"
        end
    end

    -- One gain prints a currency line and an award or kill line, in either order.
    -- What reaches a chat frame, oldest first, with the clock moved by "wait".
    local CURRENCY_4 = { "CHAT_MSG_CURRENCY", "You receive currency: |cnIQ1:|Hcurrency:1901:0|h[Honor Points]|h|rx4" }
    local CURRENCY_5 = { "CHAT_MSG_CURRENCY", "You receive currency: |cnIQ1:|Hcurrency:1901:0|h[Honor Points]|h|rx5" }
    local AWARD_4 = { "CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 4 Honor." }
    local AWARD_5 = { "CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 5 Honor." }
    local KILL_4 = { "CHAT_MSG_COMBAT_HONOR_GAIN", "Koji Kurosawa dies (Honorable Kill). You gain 4 Honor." }
    local WAIT = { wait = 4 }

    local function Shown(frame, lines)
        local shown = {}
        for _, line in ipairs(lines) do
            if line.wait then
                now = now + line.wait
            else
                local _, filtered = filter(nil, line[1], line[2], "")
                postProcessor.ProcessMessage(frame, function(_, text)
                    shown[#shown + 1] = plain(text)
                end, filtered or line[2], {})
            end
        end
        now = now + 60
        return table.concat(shown, " / ")
    end

    local gains = {
        { "a currency line then its award", { CURRENCY_4, AWARD_4 }, "+ 4 Honor Points" },
        { "an award then its currency line", { AWARD_4, CURRENCY_4 }, "+ 4 Honor Points" },
        { "a currency line then its kill", { CURRENCY_4, KILL_4 }, "+ 4 Honor Points" },
        { "two gains in a row", { CURRENCY_4, AWARD_4, CURRENCY_4, AWARD_4 }, "+ 4 Honor Points / + 4 Honor Points" },
        { "two gains of different amounts", { CURRENCY_4, AWARD_4, CURRENCY_5, AWARD_5 }, "+ 4 Honor Points / + 5 Honor Points" },
        { "two currency lines", { CURRENCY_4, CURRENCY_4 }, "+ 4 Honor Points / + 4 Honor Points" },
        { "two kills", { KILL_4, KILL_4 }, "+ 4 Honor Points / + 4 Honor Points" },
        { "an award of another amount", { CURRENCY_4, AWARD_5 }, "+ 4 Honor Points / + 5 Honor Points" },
        { "an award after the window", { CURRENCY_4, WAIT, AWARD_4 }, "+ 4 Honor Points / + 4 Honor Points" },
    }
    for _, gain in ipairs(gains) do
        local got = Shown({}, gain[2])
        additionalChecks = additionalChecks + 1
        if got ~= gain[3] then
            failures[#failures + 1] = "honor: " .. gain[1] .. " should show [" .. gain[3] .. "], got [" .. got .. "]"
        end
    end

    -- Every chat frame showing these lines gets one line of its own.
    local generalFrame, lootFrame = {}, {}
    local general, loot = {}, {}
    for _, line in ipairs({ CURRENCY_4, AWARD_4 }) do
        local _, filtered = filter(nil, line[1], line[2], "")
        postProcessor.ProcessMessage(generalFrame, function(_, text) general[#general + 1] = plain(text) end, filtered or line[2], {})
        postProcessor.ProcessMessage(lootFrame, function(_, text) loot[#loot + 1] = plain(text) end, filtered or line[2], {})
    end
    now = now + 60
    additionalChecks = additionalChecks + 1
    if table.concat(general, " / ") ~= "+ 4 Honor Points" or table.concat(loot, " / ") ~= "+ 4 Honor Points" then
        failures[#failures + 1] = "honor: each chat frame should show the gain once, got ["
            .. table.concat(general, " / ") .. "] and [" .. table.concat(loot, " / ") .. "]"
    end

    -- Chat goes straight to the chat frame, so these skip the filter. Guild color
    -- first: its digits used to end up as the amount.
    local chatLines = {
        "|cff40ff40|Hchannel:GUILD|h[Guild]|h |Hplayer:Bob:1:GUILD|h[Bob]|h: honor points are capped at 75000|r",
        "|cffaaaaff|Hchannel:PARTY|h[Party]|h |Hplayer:Bob:2:PARTY|h[Bob]|h: I have 20 honor points|r",
        "|cffffffff|Hplayer:Bob:3:SAY|h[Bob]|h says: anyone got 20 honor?|r",
        "|cffff80ff|Hplayer:Bob:4:WHISPER|h[Bob]|h whispers: I need 1500 Honor Points for the shoulders|r",
        "|cffff80ff|HBNplayer:Bob:5:6:BN_WHISPER:Bob|h[Bob]|h whispers: 3 honor points left|r",
        "|cffff4040Herald yells: The victors earn 300 Honor Points!|r",
        "|cffffffff|Hplayer:Bob:7:SAY|h[Bob]|h says: Foo dies, honorable kill (3 Honor Points)|r",
    }
    for _, line in ipairs(chatLines) do
        now = now + 60
        local captured
        postProcessor.ProcessMessage({}, function(_, text) captured = text end, line, {})
        local message = plain(line):gsub("^.-: ", "", 1):gsub("^.- yells: ", "", 1)
        additionalChecks = additionalChecks + 1
        if not captured or not captured:find(message, 1, true) then
            failures[#failures + 1] = "honor: chat should stay as written [" .. line .. "], got [" .. tostring(captured) .. "]"
        end
    end

    -- Other lines that only mention honor stay as the filter styled them.
    local others = {
        { "CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Honor Hold increased by 50.", "+ 50 Reputation: Honor Hold" },
        { "CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:20560:0|h[Alterac Valley Mark of Honor]|h|rx3.", "Alterac Valley Mark of Honor" },
        { "CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:24579:0|h[Mark of Honor Hold]|h|rx5.", "Mark of Honor Hold" },
        { "CHAT_MSG_SYSTEM", "Quest accepted: Honor the Dead", "+ Accepted: Honor the Dead" },
    }
    for _, case in ipairs(others) do
        local out = plain(Honor(case[1], case[2]))
        additionalChecks = additionalChecks + 1
        if not out or not out:find(case[3], 1, true) or out:find("Honor Points", 1, true) then
            failures[#failures + 1] = "honor: [" .. case[2] .. "] should not become an honor gain, got [" .. tostring(out) .. "]"
        end
    end
end

if #failures > 0 then
    io.stderr:write(table.concat(failures, "\n") .. "\n")
    os.exit(1)
end

print("chat-cleaner fixtures: " .. (#fixtures + additionalChecks) .. " passed")
