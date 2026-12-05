--[[ Carpenter - Farm List ]]
-- A fun extra on the hidden settings page. The account-wide "Farm" macro holds
-- what you're farming, one /tar line per mob, and a list shows their names in
-- the quest tracker, below its last section. Click a name to target the
-- nearest one and put a skull on it; press the macro to do that for the first
-- name with a living mob near. Corpses never keep the target or get the skull.
-- Their tooltips say what you farm them for where the game lets addons read
-- mob names: on Retail and Forever, not in fights or dungeons. Edit the macro
-- to farm something else, and a "#" line names the list. The list shows while
-- the macro exists. Clients without the sectioned tracker get a list of its
-- own that you drag by its title.
local _, ns = ...
ns.Private = ns.Private or {}
local L = (Carpenter and Carpenter.L) or (ns and ns.L) or {}

local FarmList = ns.Private.FarmList or {}
ns.Private.FarmList = FarmList

local MACRO_NAME = "Farm"
local MACRO_ICON = 132212 -- Ability_Hunter_SniperShot (Hunter's Mark)
local MAX_MACRO_BYTES = 255

-- The first list a new macro gets: the mobs in Uldaman that drop the Ginn-su
-- Sword, in the client's language. Italian has no names of its own on these
-- clients and uses English. The Russian tribe names are too long for one
-- macro, so they keep their first word: /tar matches the start of a name.
local SEED_ITEM_ID = 9424
local SEED_MOBS = {
    enUS = { "Stonevault Brawler", "Stonevault Mauler", "Shadowforge Geologist", "Earthen Sculptor", "Stonevault Geomancer", "Stone Steward", "Shrike Bat" },
    deDE = { "Muskelprotz der Steingrufttroggs", "Raufer der Steingrufttroggs", "Geologe der Schattenschmiede", "Irdener Bildhauer", "Geomant der Steingrufttroggs", "Steinbehüter", "Würgerfledermaus" },
    esES = { "Camorrista Grutacanto", "Destructor Grutacanto", "Geólogo Forjatiniebla", "Escultor de tierra", "Geomántico Grutacanto", "Asistente de piedra", "Alcaudociélago" },
    frFR = { "Bagarreur Cavepierre", "Marteleur Cavepierre", "Géologue Ombreforge", "Sculpteur terrestre", "Géomancien Cavepierre", "Régisseur des pierres", "Chauve-souris hurlante" },
    koKR = { "바위동굴일족 투사", "바위동굴일족 싸움꾼", "어둠괴철로단 지질학자", "토석인 조각사", "바위동굴일족 흙점쟁이", "바위 청지기", "무덤박쥐" },
    ptBR = { "Brigão da Abóbada de Pedra", "Esmagador da Abóbada de Pedra", "Geólogo de Umbraforja", "Escultor Terrano", "Geomante da Abóbada de Pedra", "Mordomo de Pedra", "Morcego Corvoide" },
    ruRU = { "Буян", "Изверг", "Тенегорнский геолог", "Глиняный скульптор", "Геомант", "Каменный распорядитель", "Крылан-охотник" },
    zhCN = { "石窟争斗者", "石窟虐待者", "暗炉地质学家", "土灵雕刻者", "石窟地占师", "石头管理者", "利齿蝙蝠" },
    zhTW = { "石窟爭鬥者", "石窟虐待者", "暗爐地質學家", "土靈雕刻者", "石窟地占師", "石頭管理者", "利齒蝙蝠" },
}
SEED_MOBS.esMX = SEED_MOBS.esES
FarmList.SeedMobs = SEED_MOBS

-- Slash commands that target a unit by name.
local TARGET_COMMANDS = { tar = true, target = true, targetexact = true }

-- A click, and the Farm macro, mark what they targeted with a skull through a
-- macro line: addons can't set raid markers on Retail and Forever. Only a
-- living enemy, and "!" keeps a skull that's already there instead of taking
-- it off. Setting it on another mob moves it there.
local SKULL = 8
local MARK_COMMAND = (SLASH_TARGET_MARKER1 or "/tm") .. " [@target,harm,nodead] !" .. SKULL
-- /tar takes the nearest mob with the name, a corpse too, and keeps a target
-- that already has the name. So a dead target is let go before a /tar, and
-- after it, so a corpse is never what's left.
local CLEAR_DEAD_COMMAND = (SLASH_CLEARTARGET1 or "/cleartarget") .. " [dead]"
-- Macro conditions test the target you have, not the one /tar finds. After
-- the first name, a /tar only runs while that target is dead or no enemy, so
-- the first name whose nearest mob lives wins. Plain /tar lines would end on
-- the last name found, a corpse too.
local UNLESS_FOUND = "[dead][noharm]"
-- Those lines don't fit in a macro, so the Farm macro ends by clicking a
-- button that runs them.
local TARGET_BUTTON_NAME = "CarpenterFarmTarget"
local CLICK_COMMAND = (SLASH_CLICK1 or "/click") .. " " .. TARGET_BUTTON_NAME
local SKULL_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. SKULL .. ":0|t"

-- Tracker look, from Blizzard_ObjectiveTracker: module header, block indent,
-- spacing, and line colors.
local FRAME_WIDTH = 260
local HEADER_HEIGHT = 26
local FROM_HEADER_OFFSET_Y = 10
local BLOCK_OFFSET_X = 20
local LINE_SPACING = 4
local HEADER_ATLAS = "UI-QuestTracker-Secondary-Objective-Header"
local COLLAPSE_ATLAS = "ui-questtrackerbutton-secondary-collapse"
local EXPAND_ATLAS = "ui-questtrackerbutton-secondary-expand"
local BUTTON_HIGHLIGHT_ATLAS = "ui-questtrackerbutton-yellow-highlight"
local NORMAL_COLOR = { r = 0.8, g = 0.8, b = 0.8 }

local function Trim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The list in a macro body: its title from the first "#" line that isn't
-- #show or #showtooltip, and one entry per line that targets by name. Each
-- entry keeps its line, so a click runs exactly what the macro would.
function FarmList.Parse(body)
    local title
    local entries = {}
    if type(body) ~= "string" then return nil, entries end

    for line in body:gmatch("[^\r\n]+") do
        line = Trim(line)
        local comment = line:match("^#%s*(.-)$")
        if comment then
            local keyword = (comment:match("^(%S+)") or ""):lower()
            if not title and comment ~= "" and keyword ~= "show" and keyword ~= "showtooltip" then
                title = comment
            end
        else
            local command, rest = line:match("^/(%a+)%s+(.+)$")
            if command and TARGET_COMMANDS[command:lower()] then
                -- Drop macro conditions like [nodead] in front of the name.
                local name = rest
                repeat
                    local stripped = name:gsub("^%[.-%]%s*", "", 1)
                    local changed = stripped ~= name
                    name = stripped
                until not changed
                name = Trim(name)
                if name ~= "" then
                    entries[#entries + 1] = {
                        name = name, command = line, slash = "/" .. command, exact = command:lower() == "targetexact",
                    }
                end
            end
        end
    end
    return title, entries
end

local function GetItemName(itemID)
    if C_Item and C_Item.GetItemNameByID then
        local name = C_Item.GetItemNameByID(itemID)
        if name then return name end
    end
    local GetInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    return GetInfo and GetInfo(itemID) or nil
end

-- Ask for the seed item early so its name is there when the macro is built.
if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, SEED_ITEM_ID)
end

-- The body a new Farm macro starts with: a /tar line per mob, as many as fit
-- in a macro, and the click that runs them so corpses are skipped. Then the
-- seed item's name as its title, when the game knows it and there's room.
-- Older Carpenters made other bodies, and "format" builds those, to tell an
-- untouched old macro from your edits: "first" had only the mobs and the
-- title, and "skull" let go of a dead target and set the skull itself.
function FarmList.BuildSeedBody(locale, itemName, format)
    locale = locale or (GetLocale and GetLocale()) or "enUS"
    local mobs = SEED_MOBS[locale] or SEED_MOBS.enUS
    if itemName == nil then itemName = GetItemName(SEED_ITEM_ID) end

    local lines = {}
    local size = 0
    local function Fits(line, room)
        return size + #line + (size > 0 and 1 or 0) <= MAX_MACRO_BYTES - (room or 0)
    end
    local function Add(line, first)
        size = size + #line + (size > 0 and 1 or 0)
        if first then table.insert(lines, 1, line) else lines[#lines + 1] = line end
    end

    local last = CLICK_COMMAND
    if format == "first" then
        last = nil
    elseif format == "skull" then
        last = MARK_COMMAND
    end
    local room = last and #last + 1 or 0
    for _, mob in ipairs(mobs) do
        local line = "/tar " .. mob
        if not Fits(line, room) then break end
        Add(line)
    end
    if last then Add(last) end

    if type(itemName) == "string" and itemName ~= "" then
        local title = "#" .. itemName
        if Fits(title) then Add(title, true) end
    end
    if format == "skull" and Fits(CLEAR_DEAD_COMMAND) then
        -- Below the title, which names the list from the first line.
        table.insert(lines, lines[1] and lines[1]:sub(1, 1) == "#" and 2 or 1, CLEAR_DEAD_COMMAND)
    end
    return table.concat(lines, "\n")
end

local OLD_SEED_FORMATS = { "first", "skull" }

local function IsOldSeed(body, title)
    for locale in pairs(SEED_MOBS) do
        for _, format in ipairs(OLD_SEED_FORMATS) do
            if body == FarmList.BuildSeedBody(locale, title, format) then return locale end
        end
    end
end

-- A Farm macro that's still exactly as an older Carpenter made it, in any
-- language, gets the lines a new one starts with. One you've edited stays
-- as you wrote it. Out of combat only, like any macro edit.
local function UpgradeSeedBody(body)
    if type(body) ~= "string" or type(EditMacro) ~= "function" or type(GetMacroIndexByName) ~= "function" then
        return body
    end
    local title = FarmList.Parse(body) or ""
    local locale = IsOldSeed(body, title)
    if not locale then return body end

    local index = GetMacroIndexByName(MACRO_NAME)
    if not index or index == 0 then return body end
    local icon = MACRO_ICON
    if type(GetMacroInfo) == "function" then
        local _, currentIcon = GetMacroInfo(index)
        icon = currentIcon or icon
    end
    local upgraded = FarmList.BuildSeedBody(locale, title)
    if pcall(EditMacro, index, MACRO_NAME, icon, upgraded) then return upgraded end
    return body
end

-- The hidden page's row. A seed macro is created once and then left as you
-- edit it: checking the row never rewrites an existing Farm macro.
FarmList.Macros = {
    {
        name = MACRO_NAME,
        label = L.FARM_LIST_NAME or "Farm List",
        icon = MACRO_ICON,
        seed = function() return FarmList.BuildSeedBody() end,
    },
}
FarmList.MacroName = MACRO_NAME

-- What the Farm macro's click runs: every name on the list in order, each
-- only while no living enemy is targeted yet, then the skull.
function FarmList.BuildTargetText(found)
    local lines = { CLEAR_DEAD_COMMAND }
    for index, entry in ipairs(found) do
        local check = index > 1 and UNLESS_FOUND .. " " or ""
        lines[#lines + 1] = entry.slash .. " " .. check .. entry.name
    end
    lines[#lines + 1] = CLEAR_DEAD_COMMAND
    lines[#lines + 1] = MARK_COMMAND
    return table.concat(lines, "\n")
end

-- What a click on a name runs: the macro's own line for it, with a corpse
-- let go on both sides, then the skull.
local function BuildClickText(entry)
    return table.concat({ CLEAR_DEAD_COMMAND, entry.command, CLEAR_DEAD_COMMAND, MARK_COMMAND }, "\n")
end

local function ReadMacroBody()
    if type(GetMacroIndexByName) ~= "function" then return nil end
    local index = GetMacroIndexByName(MACRO_NAME)
    if not index or index == 0 then return nil end
    if type(GetMacroBody) == "function" then return GetMacroBody(index) end
    if type(GetMacroInfo) == "function" then
        local _, _, body = GetMacroInfo(index)
        return body
    end
    return nil
end

local function InCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

local function HasAtlas(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil or false
end

-- The tracker's own fonts where the client has them (Retail, Forever),
-- else the classic quest watch's.
local function HeaderFont()
    return _G.ObjectiveTrackerHeaderFont and "ObjectiveTrackerHeaderFont" or "GameFontNormal"
end

local function LineFont()
    return _G.ObjectiveTrackerLineFont and "ObjectiveTrackerLineFont" or "GameFontHighlight"
end

local function HighlightColor()
    local color = HIGHLIGHT_FONT_COLOR
    if color then return color.r, color.g, color.b end
    return 1, 1, 1
end

-- =========================
-- The list
-- =========================
-- What you see is plain frames, so it can sit in the tracker and follow it in
-- combat. Targeting needs secure buttons, and those stay on UIParent, laid
-- over the names out of combat: inside the tracker they would make its own
-- frames protected and break its updates in combat. A section of the
-- tracker's own would taint every quest it updates after it.
local list
local rows = {}
local clickers = {}
local targetButton
local entries = {}
local listTitle
local collapsed = false
local inTracker = false
local placement
local lastRect
local laidOutLineHeight

-- Retail and Forever can hide a frame's size, place, scale, strata or whether
-- it shows, and a unit's name. Comparing or doing math with a hidden value is
-- an error, so every read goes through these, and a hidden one counts as
-- unknown.
local Secret = Carpenter.Secret
local ReadableBool = Secret.ReadableBool
local ReadableNumber = Secret.ReadableNumber
local ReadableString = Secret.ReadableString

-- Whether a frame shows: true or false, or nil when the game won't say.
local function Shows(frame, method)
    return ReadableBool(frame[method], frame)
end

local function HasTemplate(template)
    return C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo(template) ~= nil or false
end

-- Retail and Forever's tracker: sections stacked inside one container.
local function GetModuleTracker()
    local tracker = _G.ObjectiveTrackerFrame
    if _G.ObjectiveTrackerManager and tracker and tracker.NineSlice and type(tracker.IsCollapsed) == "function" then
        return tracker
    end
end

local function SetRowHighlight(row, highlighted)
    local r, g, b = NORMAL_COLOR.r, NORMAL_COLOR.g, NORMAL_COLOR.b
    if highlighted then r, g, b = HighlightColor() end
    row.Dash:SetTextColor(r, g, b)
    row.Text:SetTextColor(r, g, b)
end

local function UpdateCollapseButton()
    local header = list.Header
    if header.SetCollapsed then
        header:SetCollapsed(collapsed)
        return
    end
    local button = header.MinimizeButton
    if not button then return end
    local atlas = collapsed and EXPAND_ATLAS or COLLAPSE_ATLAS
    if button.SetNormalAtlas then button:SetNormalAtlas(atlas) end
    if button.SetPushedAtlas then button:SetPushedAtlas(atlas .. "-pressed") end
end

-- A region's rect in UIParent's units, or nil when it can't be read.
local function GetScreenRect(region)
    local ok, left, bottom, width, height = pcall(region.GetRect, region)
    if not ok then return end
    left, bottom = ReadableNumber(left), ReadableNumber(bottom)
    width, height = ReadableNumber(width), ReadableNumber(height)
    local regionScale = ReadableNumber(region:GetEffectiveScale())
    local screenScale = ReadableNumber(UIParent:GetEffectiveScale())
    if not (left and bottom and width and height and regionScale and screenScale) or screenScale <= 0 then return end
    local scale = regionScale / screenScale
    return left * scale, bottom * scale, width * scale, height * scale
end

-- Lay each secure button over its name. Out of combat only: the game locks
-- secure buttons in place during a fight.
local function SyncClickers()
    if InCombat() then return end
    local listShown = list and Shows(list, "IsVisible")
    for index, clicker in ipairs(clickers) do
        local row = rows[index]
        local left, bottom, width, height
        if listShown and entries[index] and Shows(row, "IsShown") then
            left, bottom, width, height = GetScreenRect(row)
        end
        if left then
            clicker:ClearAllPoints()
            clicker:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
            clicker:SetSize(width, height)
            -- The list's own strata, so windows above the tracker stay on top.
            local strata = ReadableString(list:GetFrameStrata())
            if strata then clicker:SetFrameStrata(strata) end
            local level = ReadableNumber(list:GetFrameLevel())
            if level then clicker:SetFrameLevel(level + 10) end
            clicker:Show()
        else
            clicker:Hide()
        end
    end
end

-- Where the list is on screen, to tell when the buttons need to follow.
local function GetListRect()
    local shown = Shows(list, "IsVisible")
    if shown == nil then return nil end
    if not shown then return "hidden" end
    local left, bottom, width, height = GetScreenRect(list)
    if not left then return nil end
    return string.format("%.1f:%.1f:%.1f:%.1f", left, bottom, width, height)
end

local function Layout()
    local height = HEADER_HEIGHT
    local previous
    for index, row in ipairs(rows) do
        if entries[index] and not collapsed then
            row:ClearAllPoints()
            if previous then
                row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -LINE_SPACING)
                height = height + LINE_SPACING
            else
                row:SetPoint("TOPLEFT", list, "TOPLEFT", BLOCK_OFFSET_X, -(HEADER_HEIGHT + FROM_HEADER_OFFSET_Y))
                height = height + FROM_HEADER_OFFSET_Y
            end
            local rowHeight = ReadableNumber(row.Text:GetStringHeight())
            if not rowHeight or rowHeight <= 0 then rowHeight = 12 end
            row:SetSize(FRAME_WIDTH - BLOCK_OFFSET_X, rowHeight)
            row:Show()
            height = height + rowHeight
            previous = row
        else
            row:Hide()
        end
    end
    laidOutLineHeight = rows[1] and ReadableNumber(rows[1].Text:GetStringHeight())
    list:SetHeight(height)
    UpdateCollapseButton()
    SyncClickers()
    lastRect = not InCombat() and GetListRect() or nil
end

-- How far the tracker's background reaches left of the tracker.
local function GetBackgroundInset(tracker)
    local ok, trackerLeft, backgroundLeft = pcall(function()
        return tracker:GetLeft(), tracker.NineSlice:GetLeft()
    end)
    trackerLeft, backgroundLeft = ReadableNumber(trackerLeft), ReadableNumber(backgroundLeft)
    if ok and trackerLeft and backgroundLeft then
        return trackerLeft - backgroundLeft
    end
    return 30 -- Blizzard_ObjectiveTrackerContainer.xml
end

-- A frame's height and padding as the right-hand column counts them. A
-- column inside the column pads itself.
local function GetColumnSpan(child)
    local height = ReadableNumber(child:GetHeight())
    local scale = ReadableNumber(child:GetScale())
    if not height or not scale then return nil end
    local padding = (child.topPadding or 0) + (child.bottomPadding or 0)
    if child.IsLayoutFrame and child:IsLayoutFrame() and not child:IgnoreLayoutIndex() then padding = 0 end
    return height * scale + padding
end

-- Where the tracker's first section would start if the tracker showed, from
-- the top right of the column the game stacks it in below the minimap. A
-- hidden tracker keeps the place it last had: at login that is below frames,
-- like the durability figure, that have gone since. Nil when the tracker isn't
-- in that column or a frame above it can't be measured.
local function GetTrackerSlot(tracker)
    local column = tracker.layoutParent
    if not column or tracker:GetParent() ~= column or ReadableBool(tracker.IsInDefaultPosition, tracker) ~= true then
        return nil
    end
    local index = tracker.layoutIndex
    if type(index) ~= "number" then return nil end

    local top = column.topPadding or 0
    local spacing = column.spacing or 0
    for _, child in ipairs({ column:GetChildren() }) do
        local childIndex = child.layoutIndex
        if child ~= tracker and type(childIndex) == "number" and childIndex < index and not child.ignoreInLayout then
            local shown = Shows(child, "IsShown")
            if shown == nil then return nil end
            if shown or child.includeAsLayoutChildWhenHidden then
                local span = GetColumnSpan(child)
                if not span then return nil end
                top = top + span + spacing
            end
        end
    end

    local scale = ReadableNumber(tracker:GetScale()) or 1
    local width = ReadableNumber(tracker:GetWidth()) or FRAME_WIDTH
    local right = (column.rightPadding or 0) + (tracker.rightPadding or 0)
    top = top + (tracker.topPadding or 0) + (tracker.topModulePadding or 0) * scale
    return column, -(right + width * scale), -top
end

-- In the tracker, the list sits where its next section would: below the last
-- one, which the tracker's background ends at. Anchored there, it follows the
-- tracker by itself, in combat too, and nothing here touches the tracker.
local function Place()
    local tracker = inTracker and GetModuleTracker()
    if not tracker or #entries == 0 then return end

    local where, column, x, y = "collapsed"
    if not tracker:IsCollapsed() then
        -- Until the game says whether the tracker shows, the list stays put.
        local shown = Shows(tracker, "IsShown")
        if shown == nil then return end
        if shown then
            where = "tracker"
        else
            -- Frames above the tracker come and go, so the spot is part of
            -- the placement.
            column, x, y = GetTrackerSlot(tracker)
            where = column and string.format("alone:%.1f:%.1f", x, y) or "alone"
        end
    end
    if where == placement then return end
    placement = where

    if where == "collapsed" then
        list:Hide()
        return
    end
    list:ClearAllPoints()
    if where == "tracker" then
        list:SetParent(tracker)
        -- The background ends a little below the last section and reaches past
        -- the tracker's left edge; the list lines up with the sections.
        local spacing = (tracker.bottomModulePadding or 10) - (tracker.moduleSpacing or 10)
        list:SetPoint("TOPLEFT", tracker.NineSlice, "BOTTOMLEFT", GetBackgroundInset(tracker), spacing)
    else
        -- With nothing else to track, the tracker hides; the list takes the
        -- top of its first section.
        list:SetParent(UIParent)
        if column then
            list:SetPoint("TOPLEFT", column, "TOPRIGHT", x, y)
        else
            list:SetPoint("TOPLEFT", tracker, "TOPLEFT", 0, -(tracker.topModulePadding or 0))
        end
    end
    -- The tracker's strata wherever the list sits, so windows stay above it.
    -- After the new parent, which hands down its own.
    list:SetFrameStrata(ReadableString(tracker:GetFrameStrata()) or "LOW")
    list:Show()
end

local function Watch()
    if not list or #entries == 0 then return end
    Place()
    if rows[1] and ReadableNumber(rows[1].Text:GetStringHeight()) ~= laidOutLineHeight then
        -- The tracker's text size changed.
        Layout()
        return
    end
    if InCombat() then return end
    local rect = GetListRect()
    if rect and rect ~= lastRect then
        lastRect = rect
        SyncClickers()
    end
end

local WATCH_INTERVAL = 0.1
local watcher = CreateFrame and CreateFrame("Frame")
if watcher then
    local sinceWatch = 0
    watcher:Hide()
    watcher:SetScript("OnUpdate", function(_, elapsed)
        sinceWatch = sinceWatch + elapsed
        if sinceWatch < WATCH_INTERVAL then return end
        sinceWatch = 0
        Watch()
    end)
end

local function SavePosition()
    if not CarpenterDB then return end
    local point, _, relativePoint, x, y = list:GetPoint(1)
    point, relativePoint = ReadableString(point), ReadableString(relativePoint)
    x, y = ReadableNumber(x), ReadableNumber(y)
    if not (point and x and y) then return end
    CarpenterDB.farmListPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
end

-- Where you dragged it, else left of the quest tracker and level with its top.
local function RestorePosition()
    list:ClearAllPoints()
    local saved = CarpenterDB and CarpenterDB.farmListPosition
    if type(saved) == "table" and type(saved.point) == "string" and tonumber(saved.x) and tonumber(saved.y) then
        list:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, saved.x, saved.y)
        return
    end

    local tracker = _G.QuestWatchFrame or _G.WatchFrame or _G.ObjectiveTrackerFrame
    if tracker and UIParent then
        local ok, x, y = pcall(function()
            local scale = tracker:GetEffectiveScale() / UIParent:GetEffectiveScale()
            return tracker:GetLeft() * scale - 20, tracker:GetTop() * scale
        end)
        if ok and ReadableNumber(x) and ReadableNumber(y) then
            list:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x, y)
            return
        end
    end
    list:SetPoint("RIGHT", UIParent, "RIGHT", -320, 120)
end

local function CreateRow(index)
    local row = CreateFrame("Frame", nil, list)
    row.Dash = row:CreateFontString(nil, "ARTWORK", LineFont())
    row.Dash:SetPoint("TOPLEFT", 0, 1)
    row.Dash:SetText(QUEST_DASH or "- ")

    row.Text = row:CreateFontString(nil, "ARTWORK", LineFont())
    row.Text:SetPoint("TOP")
    row.Text:SetPoint("LEFT", row.Dash, "RIGHT")
    row.Text:SetPoint("RIGHT")
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
    SetRowHighlight(row, false)
    rows[index] = row

    local clicker = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    -- Act on mouse up only, whatever ActionButtonUseKeyDown says, so a click
    -- targets once.
    clicker:RegisterForClicks("LeftButtonUp")
    clicker:SetAttribute("useOnKeyDown", false)
    clicker:SetAttribute("type", "macro")
    clicker:SetScript("OnEnter", function() SetRowHighlight(row, true) end)
    clicker:SetScript("OnLeave", function() SetRowHighlight(row, false) end)
    clicker:Hide()
    clickers[index] = clicker
    return row
end

-- The tracker's own section header where the client has one; its minimize
-- button calls the list's ToggleCollapsed.
local function CreateHeader()
    if inTracker and HasTemplate("ObjectiveTrackerModuleHeaderTemplate") then
        local header = CreateFrame("Frame", nil, list, "ObjectiveTrackerModuleHeaderTemplate")
        header:SetPoint("TOPLEFT")
        return header
    end

    local header = CreateFrame("Frame", nil, list)
    header:SetSize(FRAME_WIDTH, HEADER_HEIGHT)
    header:SetPoint("TOPLEFT")
    if HasAtlas(HEADER_ATLAS) then
        local background = header:CreateTexture(nil, "BACKGROUND")
        background:SetAtlas(HEADER_ATLAS, true)
        background:SetPoint("CENTER")
    end

    local text = header:CreateFontString(nil, "ARTWORK", HeaderFont())
    text:SetPoint("LEFT", 7, 0)
    text:SetWidth(200)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    header.Text = text

    if HasAtlas(COLLAPSE_ATLAS) and HasAtlas(EXPAND_ATLAS) then
        local button = CreateFrame("Button", nil, header)
        button:SetSize(16, 16)
        button:SetPoint("RIGHT", 1, 0)
        if button.SetHighlightAtlas then button:SetHighlightAtlas(BUTTON_HIGHLIGHT_ATLAS, "ADD") end
        button:SetScript("OnClick", function() list:ToggleCollapsed() end)
        header.MinimizeButton = button
    end
    return header
end

-- A list of its own, dragged by its title out of combat.
local function MakeMovable()
    list:SetMovable(true)
    local header = list.Header
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not InCombat() then list:StartMoving() end
    end)
    header:SetScript("OnDragStop", function()
        local function Drop()
            list:StopMovingOrSizing()
            SavePosition()
            SyncClickers()
        end
        -- A fight that starts mid-drag drops the list once it ends.
        if InCombat() then
            if Carpenter and Carpenter.AfterCombat then Carpenter:AfterCombat("FarmList:drop", Drop) end
            return
        end
        Drop()
    end)
    RestorePosition()
end

local function CreateList()
    inTracker = GetModuleTracker() ~= nil
    list = CreateFrame("Frame", nil, UIParent)
    list:SetSize(FRAME_WIDTH, HEADER_HEIGHT)
    list:SetClampedToScreen(true)
    list:Hide()

    -- Collapsing hides names, and their buttons can only hide out of combat.
    function list:ToggleCollapsed()
        if InCombat() then return end
        collapsed = not collapsed
        Layout()
    end

    list.Header = CreateHeader()
    if not inTracker then MakeMovable() end
end

-- The button the Farm macro clicks. It's never shown: /click presses it
-- wherever it is, also in combat.
local function SetTargetText(found)
    if not targetButton then
        if #found == 0 then return end
        targetButton = CreateFrame("Button", TARGET_BUTTON_NAME, nil, "SecureActionButtonTemplate")
        -- /click presses with the left button, on the way up.
        targetButton:RegisterForClicks("LeftButtonUp")
        targetButton:SetAttribute("useOnKeyDown", false)
        targetButton:SetAttribute("type", "macro")
    end
    targetButton:SetAttribute("macrotext", #found > 0 and FarmList.BuildTargetText(found) or nil)
end

-- Read the macro and show its list, or hide the list when there's nothing to
-- farm. Waits for the end of combat, where the buttons can't change.
function FarmList.Refresh()
    if InCombat() then
        if Carpenter and Carpenter.AfterCombat then
            Carpenter:AfterCombat("FarmList", FarmList.Refresh)
        end
        return
    end

    local body = UpgradeSeedBody(ReadMacroBody())
    local title, found = FarmList.Parse(body)
    entries = found
    listTitle = title
    SetTargetText(found)
    if #found == 0 then
        if list then
            list:Hide()
            placement = nil
            SyncClickers()
        end
        if watcher then watcher:Hide() end
        return
    end

    if not list then CreateList() end
    local wasShown = Shows(list, "IsShown")
    list.Header.Text:SetText(title or L.SECTION_FARMING or "Farming")
    for index, entry in ipairs(found) do
        local row = rows[index] or CreateRow(index)
        clickers[index]:SetAttribute("macrotext", BuildClickText(entry))
        row.Text:SetText(entry.name)
    end
    if inTracker then
        Place()
    else
        list:Show()
    end
    Layout()
    if wasShown == false and Shows(list, "IsShown") and list.Header.PlayAddAnimation then
        list.Header:PlayAddAnimation()
    end
    if watcher then watcher:Show() end
end

function FarmList.GetFrame()
    return list
end

-- =========================
-- Tooltips
-- =========================
-- Whether a name is on the list the way /tar finds it: the whole name, or for
-- /tar and /target its start.
local function IsOnList(unitName)
    local lowered = unitName:lower()
    for _, entry in ipairs(entries) do
        local name = entry.name:lower()
        if lowered == name or (not entry.exact and lowered:sub(1, #name) == name) then
            return true
        end
    end
    return false
end

local function IsPlayerUnit(unit)
    if not unit then return false end
    return ReadableBool(UnitIsPlayer, unit) == true
end

local function HasLine(tooltip, text)
    local name = ReadableString(tooltip.GetName and tooltip:GetName())
    local count = ReadableNumber(tooltip:NumLines())
    if not name or not count then return false end
    for index = 1, count do
        local line = _G[name .. "TextLeft" .. index]
        if line and ReadableString(line:GetText()) == text then return true end
    end
    return false
end

-- A mob on the list says what you farm it for. Retail and Forever hide the
-- names of mobs from addons in fights and on dungeon and raid maps; a hidden
-- name can't be matched, so it gets nothing.
function FarmList.GetTooltipLine(unitName)
    local name = ReadableString(unitName)
    if #entries == 0 or not name or not IsOnList(name) then return nil end
    if listTitle then
        return SKULL_ICON .. " " .. string.format(L.FARM_LIST_TOOLTIP or "Farming for %s", listTitle)
    end
    return SKULL_ICON .. " " .. (L.FARM_LIST_TOOLTIP_NO_TITLE or "On your farm list")
end

local function AddTooltipLine(tooltip)
    if tooltip ~= GameTooltip or not tooltip.GetUnit then return end
    local ok, name, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok or IsPlayerUnit(unit) then return end
    local text = FarmList.GetTooltipLine(name)
    if not text or HasLine(tooltip, text) then return end
    local color = NORMAL_FONT_COLOR or { r = 1, g = 0.82, b = 0 }
    tooltip:AddLine(text, color.r, color.g, color.b)
    tooltip:Show()
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, AddTooltipLine)
elseif GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetUnit") then
    GameTooltip:HookScript("OnTooltipSetUnit", AddTooltipLine)
end

local events = CreateFrame and CreateFrame("Frame")
if events then
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("UPDATE_MACROS")
    -- The last moment to move the buttons before a fight, and the first after.
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            lastRect = nil
            Watch()
            return
        end
        FarmList.Refresh()
    end)
end
