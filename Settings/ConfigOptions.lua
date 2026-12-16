--[[ Carpenter - Config option definitions ]]
local _, ns = ...
ns.Private = ns.Private or {}

local Options = ns.Private.ConfigOptions or {}
ns.Private.ConfigOptions = Options

function Options.Create(context)
    context = context or {}
    local L = context.L or {}
    local LightGrey = context.LightGrey or "|cffaaaaaa"
    local LighterCream = context.LighterCream or "|cffffff99"
    local GetSettingsImage = context.GetSettingsImage or function() return nil end
    local SideLogic = context.SideLogic or {}
    local ShowFilterOptions = SideLogic.FilterOptions or context.ShowFilterOptions
    local ShowChatCleanerOptions = SideLogic.ChatCleanerOptions or context.ShowChatCleanerOptions
    local ShowPoisonWarningOptions = SideLogic.PoisonWarningOptions or context.ShowPoisonWarningOptions
    local ShowCarrotSlots = SideLogic.CarrotSlots or context.ShowCarrotSlots
    local ShowMacroPreviews = SideLogic.MacroPreviews or context.ShowMacroPreviews
    local ShowPoisonMacroPreviews = SideLogic.PoisonMacroPreviews or context.ShowPoisonMacroPreviews
    local ShowTrinketDrawerPreviews = SideLogic.TrinketDrawerPreviews or context.ShowTrinketDrawerPreviews
    local ShowSellJunkOptions = SideLogic.SellJunkOptions or context.ShowSellJunkOptions
    local ShowAutoRepairOptions = SideLogic.AutoRepairOptions or context.ShowAutoRepairOptions
    local ShowWorldMapOptions = SideLogic.WorldMapOptions or context.ShowWorldMapOptions
    local ShowExplorerModeOptions = SideLogic.ExplorerModeOptions or context.ShowExplorerModeOptions
    local ShowHideKeybindsOptions = SideLogic.HideKeybindsOptions or context.ShowHideKeybindsOptions

    local function Description(key)
        local text = L[key] or key
        text = text:gsub("{hl}", LighterCream):gsub("{/hl}", LightGrey)
        return LightGrey .. text
    end

    local function MountSpeedDescription()
        local client = Carpenter and Carpenter.Client
        if client and client.isForever then
            return Description("DESC_MOUNT_SPEED_TRINKET_FOREVER")
        end
        return Description(client and client.isVanilla and "DESC_MOUNT_SPEED_TRINKET_CLASSIC" or "DESC_MOUNT_SPEED_TRINKET")
    end

    -- Classic filters bot spam, gambling and duplicates, with a checkbox for
    -- each; Retail and Forever only hide WTS and WTB posts in General and yells.
    local function IsMainline()
        local client = Carpenter and Carpenter.Client
        return client and client.isMainline
    end

    local function ChatFilterDescription()
        return Description(IsMainline() and "DESC_CHAT_FILTER_GENERAL" or "DESC_CHAT_FILTER")
    end

    local function CleanUnitFramesDescription()
        local client = Carpenter and Carpenter.Client
        return Description(client and client.isForever and "DESC_CLEAN_UP_UNIT_FRAMES_FOREVER" or "DESC_CLEAN_UP_UNIT_FRAMES")
    end

    local function MinimapClutterDescription()
        local client = Carpenter and Carpenter.Client
        if client and client.isForever then
            return Description("DESC_MINIMAP_CLUTTER_FOREVER")
        end
        return Description(client and client.isMainline and "DESC_MINIMAP_CLUTTER_RETAIL" or "DESC_MINIMAP_CLUTTER")
    end

    local function NameplateDebuffsDescription()
        local client = Carpenter and Carpenter.Client
        return Description(client and client.isForever and "DESC_NAMEPLATE_DEBUFFS_FOREVER" or "DESC_NAMEPLATE_DEBUFFS")
    end

    local function UnitFrameDebuffsDescription()
        local client = Carpenter and Carpenter.Client
        return Description(client and client.isForever and "DESC_UNIT_FRAME_DEBUFFS_FOREVER" or "DESC_UNIT_FRAME_DEBUFFS")
    end

    local function WorldMapCleanupDescription()
        local client = Carpenter and Carpenter.Client
        return Description(client and client.isForever and "DESC_WORLD_MAP_CLEANUP_FOREVER" or "DESC_WORLD_MAP_CLEANUP")
    end

    local sections = {
        {
            title = L.SECTION_ACTION_BARS or "Action Bars",
            options = {
                {
                    key = "hideMacroNamesEnabled",
                    label = L.OPTION_HIDE_MACRO_NAMES or "Hide Macro Names",
                    description = Description("DESC_HIDE_MACRO_NAMES"),
                    image = GetSettingsImage("macrotext.png"),
                },
                {
                    key = "hideKeybindsEnabled",
                    label = L.OPTION_HIDE_KEYBINDS or "Hide Keybind Text",
                    description = Description("DESC_HIDE_KEYBINDS"),
                    sideLogic = ShowHideKeybindsOptions,
                    image = GetSettingsImage("keybind.png"),
                },
                {
                    key = "actionBarFaderEnabled",
                    label = L.OPTION_ACTION_BAR_FADER or "Fade Extra Action Bars",
                    description = Description("DESC_ACTION_BAR_FADER"),
                    image = GetSettingsImage("actionbar.png"),
                },
                {
                    key = "actionBarRangeEnabled",
                    label = L.OPTION_ACTION_BAR_RANGE or "Out of Range Tint",
                    description = Description("DESC_ACTION_BAR_RANGE"),
                    image = GetSettingsImage("range.png"),
                },
                {
                    key = "procGlowEnabled",
                    label = L.OPTION_PROC_GLOW or "Proc Glow",
                    description = Description("DESC_PROC_GLOW"),
                    image = GetSettingsImage("actionbar.png", "procglow.png"),
                },
                {
                    key = "trinketDrawerEnabled",
                    label = L.OPTION_TRINKET_DRAWER or "Trinket Drawer",
                    description = Description("DESC_TRINKET_DRAWER"),
                    sideLogic = ShowTrinketDrawerPreviews,
                    image = GetSettingsImage(nil, "trinketdrawer.png"),
                },
                {
                    key = "hideStanceBarEnabled",
                    label = L.OPTION_HIDE_STANCE_BAR or "Hide Stance Bar",
                    description = Description("DESC_HIDE_STANCE_BAR"),
                    image = GetSettingsImage("stance.png"),
                },
            },
        },
        {
            title = L.SECTION_INTERFACE or "Interface",
            options = {
                {
                    key = "smallerExpBarEnabled",
                    label = L.OPTION_SMALLER_EXP_BAR or "Fade Exp & Rep Bars",
                    description = Description("DESC_SMALLER_EXP_BAR"),
                    image = GetSettingsImage("repbar.png"),
                },
                {
                    key = "minimapClutterEnabled",
                    label = L.OPTION_MINIMAP_CLUTTER or "Remove Minimap Clutter",
                    description = MinimapClutterDescription(),
                    image = GetSettingsImage("minimapclutter.png"),
                },
                {
                    key = "hideQuestTrackerTitlesEnabled",
                    label = L.OPTION_HIDE_QUEST_TRACKER_TITLES or "Hide Quest Tracker Titles",
                    description = Description("DESC_HIDE_QUEST_TRACKER_TITLES"),
                    image = GetSettingsImage("questtrack.png", "hidequesttrack.png"),
                },
                {
                    key = "sortQuestsByLevelEnabled",
                    label = L.OPTION_SORT_QUESTS_BY_LEVEL or "Sort Quests by Level",
                    description = Description("DESC_SORT_QUESTS_BY_LEVEL"),
                    image = GetSettingsImage("questtrack.png", "sortquesttrack.png"),
                },
                {
                    key = "worldMapCleanupEnabled",
                    label = L.OPTION_WORLD_MAP_CLEANUP or "World Map Cleanup",
                    description = WorldMapCleanupDescription(),
                    sideLogic = not (Carpenter and Carpenter.Client and Carpenter.Client.isForever) and ShowWorldMapOptions or nil,
                    image = GetSettingsImage("map.png"),
                },
                {
                    key = "professionIconPortraitEnabled",
                    label = L.OPTION_PROFESSION_ICON_PORTRAIT or "Profession Icon Portrait",
                    description = Description("DESC_PROFESSION_ICON_PORTRAIT"),
                    image = GetSettingsImage("profession.png"),
                },
                {
                    key = "talentIconPortraitEnabled",
                    label = L.OPTION_TALENT_ICON_PORTRAIT or "Talent Icon Portrait",
                    description = Description("DESC_TALENT_ICON_PORTRAIT"),
                    image = GetSettingsImage("talents.png"),
                },
                {
                    key = "enhanceTooltipEnabled",
                    label = L.OPTION_ENHANCE_TOOLTIP or "Enhanced Tooltip",
                    description = Description("DESC_ENHANCE_TOOLTIP"),
                    image = GetSettingsImage("tooltip.png"),
                },
                {
                    key = "auctionPriceEnabled",
                    label = L.OPTION_AUCTION_PRICE or "Auction Price",
                    description = Description("DESC_AUCTION_PRICE"),
                    image = GetSettingsImage(nil, "auctionprice.png"),
                },
                {
                    key = "hideBuffCollapseArrowEnabled",
                    label = L.OPTION_HIDE_BUFF_COLLAPSE_ARROW or "Hide Buff Collapse Arrow",
                    description = Description("DESC_HIDE_BUFF_COLLAPSE_ARROW"),
                    image = GetSettingsImage(nil, "buffarrow.png"),
                },
                {
                    key = "scaleExtraAbilityEnabled",
                    label = L.OPTION_SCALE_EXTRA_ABILITY or "Scale Extra Ability",
                    description = Description("DESC_SCALE_EXTRA_ABILITY"),
                    image = GetSettingsImage("actionbar.png"),
                },
                {
                    key = "hideBossFramesEnabled",
                    label = L.OPTION_HIDE_BOSS_FRAMES or "Hide Boss Frames",
                    description = Description("DESC_HIDE_BOSS_FRAMES"),
                    image = GetSettingsImage("unitnumbers.png"),
                },
            },
        },
        {
            title = L.SECTION_UNIT_FRAMES or "Unit Frames",
            options = {
                {
                    key = "classHealthColorsEnabled",
                    label = L.OPTION_CLASS_HEALTH_COLORS or "Class Colored Health",
                    description = Description("DESC_CLASS_HEALTH_COLORS"),
                    image = GetSettingsImage("classhealthbar.png"),
                },
                {
                    key = "threatIndicatorEnabled",
                    label = L.OPTION_THREAT_INDICATOR or "Threat Percentage",
                    description = Description("DESC_THREAT_INDICATOR"),
                    image = GetSettingsImage("threat.png"),
                },
                {
                    key = "unitFrameDebuffsEnabled",
                    label = L.OPTION_DEBUFFS or "Debuffs",
                    description = UnitFrameDebuffsDescription(),
                    image = GetSettingsImage("unitdebuff.png"),
                },
                {
                    key = "unitFrameBuffsEnabled",
                    label = L.OPTION_UNIT_FRAME_BUFFS or "Buffs",
                    description = Description("DESC_UNIT_FRAME_BUFFS"),
                    image = GetSettingsImage("unitbuff.png"),
                },
                {
                    key = "unitFrameClassIconEnabled",
                    label = L.OPTION_CLASS_ICON_PORTRAIT or "Class Icon Portrait",
                    description = Description("DESC_CLASS_ICON_PORTRAIT"),
                    image = GetSettingsImage("classicon.png"),
                    requiresReload = true,
                },
                {
                    key = "hideUnitFrameCombatTextEnabled",
                    label = L.OPTION_HIDE_UNIT_FRAME_COMBAT_TEXT or "Hide Unit Frame Combat Text",
                    description = Description("DESC_HIDE_UNIT_FRAME_COMBAT_TEXT"),
                    image = GetSettingsImage("unitnumbers.png"),
                },
                {
                    key = "cleanUpUnitFramesEnabled",
                    label = L.OPTION_CLEAN_UP_UNIT_FRAMES or "Clean Unit Frame",
                    description = CleanUnitFramesDescription(),
                    image = GetSettingsImage("unitnumbers.png"),
                },
                {
                    key = "hideSurnamesEnabled",
                    label = L.OPTION_HIDE_SURNAMES or "Hide Secondary Names",
                    description = Description("DESC_HIDE_SURNAMES"),
                    image = GetSettingsImage(nil, "unitnumbers.png"),
                },
                {
                    key = "hideUnitFramePowerBarEnabled",
                    label = L.OPTION_HIDE_POWER_BAR or "Hide Combo/Power Bar",
                    description = Description("DESC_HIDE_POWER_BAR"),
                    image = GetSettingsImage("nameplatecombo.png"),
                },
            },
        },
        {
            title = L.SECTION_NAMEPLATES or "Nameplates",
            options = {
                {
                    key = "debuffTrackerEnabled",
                    label = L.OPTION_DEBUFFS or "Debuffs",
                    description = NameplateDebuffsDescription(),
                    image = GetSettingsImage("nameplatedebuff.png"),
                },
                {
                    key = "nameplateComboEnabled",
                    label = L.OPTION_COMBO_POINTS or "Combo Points",
                    description = Description("DESC_COMBO_POINTS"),
                    image = GetSettingsImage("nameplatecombo.png"),
                },
            },
        },
        {
            title = L.SECTION_CHAT or "Chat",
            options = {
                {
                    key = "chatFilterEnabled",
                    label = L.OPTION_CHAT_FILTER or "Filter",
                    description = ChatFilterDescription(),
                    sideLogic = not IsMainline() and ShowFilterOptions or nil,
                    image = not IsMainline() and GetSettingsImage("chatfilter.png") or nil,
                },
                {
                    key = "chatCleanerEnabled",
                    label = L.OPTION_CHAT_CLEANER or "Cleaner",
                    description = Description("DESC_CHAT_CLEANER"),
                    sideLogic = ShowChatCleanerOptions,
                    image = GetSettingsImage("chatcleaner.png"),
                },
                {
                    key = "hideChatButtonsEnabled",
                    label = L.OPTION_HIDE_CHAT_BUTTONS or "Hide Chat Buttons",
                    description = Description("DESC_HIDE_CHAT_BUTTONS"),
                    image = GetSettingsImage("chatbuttons.png"),
                },
                {
                    key = "damageMeterTabEnabled",
                    label = L.OPTION_DAMAGE_METER_TAB or "Damage Meter Tab",
                    description = Description("DESC_DAMAGE_METER_TAB"),
                    image = GetSettingsImage(nil, "damagemeter.png"),
                },
            },
        },
        {
            title = L.SECTION_AUTOMATIONS or "Automations",
            options = {
                {
                    key = "autoCarrotEnabled",
                    label = L.OPTION_MOUNT_SPEED_TRINKET or "Mount Speed Trinket",
                    description = MountSpeedDescription(),
                    sideLogic = ShowCarrotSlots,
                    image = GetSettingsImage("carrot.png"),
                },
                {
                    key = "smartMacrosEnabled",
                    label = L.OPTION_CONSUMABLE_MACROS or "Consumable Macros",
                    description = Description("DESC_CONSUMABLE_MACROS"),
                    sideLogic = ShowMacroPreviews,
                    image = GetSettingsImage("macro.png"),
                },
                {
                    key = "poisonMacrosEnabled",
                    class = "ROGUE",
                    label = L.OPTION_POISON_MACROS or "Rogue Macros",
                    description = Description("DESC_POISON_MACROS"),
                    sideLogic = ShowPoisonMacroPreviews,
                    image = GetSettingsImage("poisonmacro.png"),
                },
                {
                    key = "quickLockpickEnabled",
                    class = "ROGUE",
                    label = L.OPTION_QUICK_LOCKPICK or "Quick Lockpick",
                    description = Description("DESC_QUICK_LOCKPICK"),
                    image = GetSettingsImage(nil, "lockpick.png"),
                },
                {
                    key = "autoTrackQuestsEnabled",
                    label = L.OPTION_AUTO_TRACK_QUESTS or "Auto Track Quests",
                    description = Description("DESC_AUTO_TRACK_QUESTS"),
                    image = GetSettingsImage("questtrack.png"),
                    requiresReload = true,
                },
                {
                    key = "autoSellGreys",
                    label = L.OPTION_AUTO_SELL_JUNK or "Auto Sell Junk",
                    description = Description("DESC_AUTO_SELL_JUNK"),
                    sideLogic = ShowSellJunkOptions,
                    image = GetSettingsImage("selljunk.png"),
                },
                {
                    key = "autoRepair",
                    label = L.OPTION_AUTO_REPAIR or "Auto Repair",
                    description = Description("DESC_AUTO_REPAIR"),
                    -- Classic Era has no guild bank to pay from.
                    sideLogic = not (Carpenter and Carpenter.Client and Carpenter.Client.isVanilla) and ShowAutoRepairOptions or nil,
                    image = GetSettingsImage("repair.png"),
                },
            },
        },
        {
            title = L.SECTION_TEXT or "Text",
            options = {
                {
                    key = "enchantWarningEnabled",
                    label = L.OPTION_POISON_WARNING or "Poison Warning",
                    description = Description("DESC_POISON_WARNING"),
                    sideLogic = ShowPoisonWarningOptions,
                    image = GetSettingsImage("warning.png"),
                },
                {
                    key = "hideErrorMessagesEnabled",
                    label = L.OPTION_HIDE_ERROR_MESSAGES or "Hide Error Messages",
                    description = Description("DESC_HIDE_ERROR_MESSAGES"),
                    image = GetSettingsImage("error.png"),
                },
            },
        },
        {
            title = L.SECTION_IMMERSION or "Immersion",
            options = {
                {
                    key = "actionCamEnabled",
                    label = L.OPTION_ACTION_CAM or "Action Cam",
                    description = Description("DESC_ACTION_CAM"),
                    image = GetSettingsImage("actioncam.png"),
                },
                {
                    key = "explorerModeEnabled",
                    label = L.OPTION_EXPLORER_MODE or "Explorer Mode",
                    description = Description("DESC_EXPLORER_MODE"),
                    sideLogic = ShowExplorerModeOptions,
                    image = GetSettingsImage("explorer.png"),
                },
                {
                    key = "menuTransparencyEnabled",
                    label = L.OPTION_MENU_TRANSPARENCY or "Fade Micro Menu & Bags",
                    description = Description("DESC_MENU_TRANSPARENCY"),
                    image = GetSettingsImage("micromenu.png"),
                },
                {
                    key = "minimapFadeEnabled",
                    label = L.OPTION_MINIMAP_FADE or "Fade Minimap",
                    description = Description("DESC_MINIMAP_FADE"),
                    image = GetSettingsImage("minimapclutter.png"),
                },
                {
                    key = "chatFadeEnabled",
                    label = L.OPTION_CHAT_FADE or "Fade Chat",
                    description = Description("DESC_CHAT_FADE"),
                    image = GetSettingsImage("chatbuttons.png"),
                },
            },
        },
    }

    return sections
end
