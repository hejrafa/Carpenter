--[[ Carpenter - Farm List ]]
-- A fun extra on the hidden settings page. A list of what you're farming,
-- one mob per line, shows in the quest tracker below its last section and is
-- kept account-wide. Click a name, or use the Target Farm Mob key binding, to
-- target the nearest living one and put a skull on it. Their tooltips say
-- what you farm them for where the game lets addons read mob names: on
-- Retail and Forever, not in fights or dungeons. A "#" line names the list,
-- and the "+" on its header adds your target. Clients without the sectioned
-- tracker get a list of its own that you drag by its title.
local _, ns = ...
ns.Private = ns.Private or {}
local L = (Carpenter and Carpenter.L) or (ns and ns.L) or {}

local FarmList = ns.Private.FarmList or {}
ns.Private.FarmList = FarmList

-- Before the list lived in Carpenter, it was this account-wide macro.
local MACRO_NAME = "Farm"

-- The first list: the mobs in Uldaman that drop the Ginn-su Sword, in the
-- client's language. Italian has no names of its own on these clients and
-- uses English.
local SEED_ITEM_ID = 9424
local SEED_MOBS = {
    enUS = { "Stonevault Brawler", "Stonevault Mauler", "Shadowforge Geologist", "Earthen Sculptor", "Stonevault Geomancer", "Stone Steward", "Shrike Bat" },
    deDE = { "Muskelprotz der Steingrufttroggs", "Raufer der Steingrufttroggs", "Geologe der Schattenschmiede", "Irdener Bildhauer", "Geomant der Steingrufttroggs", "Steinbehüter", "Würgerfledermaus" },
    esES = { "Camorrista Grutacanto", "Destructor Grutacanto", "Geólogo Forjatiniebla", "Escultor de tierra", "Geomántico Grutacanto", "Asistente de piedra", "Alcaudociélago" },
    frFR = { "Bagarreur Cavepierre", "Marteleur Cavepierre", "Géologue Ombreforge", "Sculpteur terrestre", "Géomancien Cavepierre", "Régisseur des pierres", "Chauve-souris hurlante" },
    koKR = { "바위동굴일족 투사", "바위동굴일족 싸움꾼", "어둠괴철로단 지질학자", "토석인 조각사", "바위동굴일족 흙점쟁이", "바위 청지기", "무덤박쥐" },
    ptBR = { "Brigão da Abóbada de Pedra", "Esmagador da Abóbada de Pedra", "Geólogo de Umbraforja", "Escultor Terrano", "Geomante da Abóbada de Pedra", "Mordomo de Pedra", "Morcego Corvoide" },
    ruRU = { "Буян из племени Каменного Свода", "Изверг из племени Каменного Свода", "Тенегорнский геолог", "Глиняный скульптор", "Геомант из племени Каменного Свода", "Каменный распорядитель", "Крылан-охотник" },
    zhCN = { "石窟争斗者", "石窟虐待者", "暗炉地质学家", "土灵雕刻者", "石窟地占师", "石头管理者", "利齿蝙蝠" },
    zhTW = { "石窟爭鬥者", "石窟虐待者", "暗爐地質學家", "土靈雕刻者", "石窟地占師", "石頭管理者", "利齒蝙蝠" },
}
SEED_MOBS.esMX = SEED_MOBS.esES
FarmList.SeedMobs = SEED_MOBS

-- Slash commands that target a unit by name. A plain line is a /target one.
local TARGET_COMMANDS = { tar = true, target = true, targetexact = true }
local TARGET_SLASH = SLASH_TARGET1 or "/target"

-- Since 11.0 the game runs no more than 255 bytes of macro text from one
-- button press, the same as a macro, so the macros here use each command's
-- shortest name.
local MACRO_LIMIT = 255
local function ShortestSlash(key, fallback)
    local shortest = fallback
    local index = 1
    local command = _G["SLASH_" .. key .. index]
    while type(command) == "string" do
        if #command < #shortest then shortest = command end
        index = index + 1
        command = _G["SLASH_" .. key .. index]
    end
    return shortest
end
local MACRO_TARGET = ShortestSlash("TARGET", "/target")
local MACRO_TARGET_EXACT = ShortestSlash("TARGET_EXACT", "/targetexact")

-- A click, and the key binding, mark what they targeted with a skull: only a
-- living enemy, and a skull that's already there stays. Setting it on
-- another mob moves it there. On Retail and Forever only secure code may set
-- a marker. /tm isn't enough: the game runs it through the chat box's own
-- handling first, which other addons can taint, and then the marker is
-- refused. /click is a secure command, and the button it presses sets the
-- marker with the secure "raidtarget" action, made for this.
local SKULL = 8
local SKULL_BUTTON_NAME = "CP_FarmSkull"
-- The skull button turns a click on an enemy into this button. Only it has
-- an action, so nothing else gets the skull.
local SKULL_ON_ENEMY = "skull"
local MARK_COMMAND = ShortestSlash("CLICK", "/click") .. " " .. SKULL_BUTTON_NAME
-- How Farm macros Carpenter made used to set it.
local OLD_MARK_COMMAND = (SLASH_TARGET_MARKER1 or "/tm") .. " [@target,harm,nodead] !" .. SKULL
-- /tar takes the nearest mob with the name, a corpse too, and keeps a target
-- that already has the name. So the target is let go first, and a corpse is
-- let go at the end.
local CLEAR_COMMAND = ShortestSlash("CLEARTARGET", "/cleartarget")
local CLEAR_DEAD_COMMAND = CLEAR_COMMAND .. " [dead]"
-- The same lines as Farm macros Carpenter made had them.
local OLD_CLEAR_COMMAND = SLASH_CLEARTARGET1 or "/cleartarget"
local OLD_CLEAR_DEAD_COMMAND = OLD_CLEAR_COMMAND .. " [dead]"
-- Macro conditions test the target you have, not the one /tar finds. After
-- the first name, a /tar only runs while that target is dead or no enemy, so
-- the first name whose nearest mob lives wins.
local UNLESS_FOUND = "[dead][noharm]"
-- The key binding presses this button. A macro can't: the game won't let a
-- macro run another macro, through /click either. The key's press runs one
-- macro and its release a second, so the binding has twice the room.
local TARGET_BUTTON_NAME = "CarpenterFarmTarget"
local PRESS = "press"
FarmList.BindingName = "CLICK " .. TARGET_BUTTON_NAME .. ":LeftButton"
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

-- Drop macro conditions like [nodead] in front of a name.
local function StripConditions(text)
    repeat
        local stripped = text:gsub("^%[.-%]%s*", "", 1)
        local changed = stripped ~= text
        text = stripped
    until not changed
    return Trim(text)
end

-- The list in its text: its title from the first "#" line that isn't #show or
-- #showtooltip, and one entry per name. A line is a name, or a line that
-- targets by name, as an old Farm macro had them; other slash commands are
-- skipped.
function FarmList.Parse(text)
    local title
    local entries = {}
    if type(text) ~= "string" then return nil, entries end

    for line in text:gmatch("[^\r\n]+") do
        line = Trim(line)
        local comment = line:match("^#%s*(.-)$")
        if comment then
            local keyword = (comment:match("^(%S+)") or ""):lower()
            if not title and comment ~= "" and keyword ~= "show" and keyword ~= "showtooltip" then
                title = comment
            end
        elseif line:sub(1, 1) == "/" then
            local command, rest = line:match("^/(%a+)%s+(.+)$")
            if command and TARGET_COMMANDS[command:lower()] then
                local name = StripConditions(rest)
                if name ~= "" then
                    local exact = command:lower() == "targetexact"
                    entries[#entries + 1] = { name = name, slash = exact and "/" .. command or TARGET_SLASH, exact = exact }
                end
            end
        else
            local name = StripConditions(line)
            if name ~= "" then
                entries[#entries + 1] = { name = name, slash = TARGET_SLASH, exact = false }
            end
        end
    end
    return title, entries
end

-- The list's text from a title and entries: a name per line, the whole-name
-- ones as /targetexact lines.
function FarmList.Format(title, found)
    local lines = {}
    if title then lines[1] = "#" .. title end
    for _, entry in ipairs(found) do
        lines[#lines + 1] = entry.exact and (entry.slash .. " " .. entry.name) or entry.name
    end
    return table.concat(lines, "\n")
end

local function GetItemName(itemID)
    if C_Item and C_Item.GetItemNameByID then
        local name = C_Item.GetItemNameByID(itemID)
        if name then return name end
    end
    local GetInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    return GetInfo and GetInfo(itemID) or nil
end

-- Ask for the seed item early so its name is there when the list is made.
if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, SEED_ITEM_ID)
end

-- The list you start with: the seed item's name as its title when the game
-- knows it, and its mobs.
function FarmList.BuildSeedText(locale, itemName)
    locale = locale or (GetLocale and GetLocale()) or "enUS"
    if itemName == nil then itemName = GetItemName(SEED_ITEM_ID) end
    local title = type(itemName) == "string" and itemName ~= "" and itemName or nil
    local found = {}
    for _, mob in ipairs(SEED_MOBS[locale] or SEED_MOBS.enUS) do
        found[#found + 1] = { name = mob }
    end
    return FarmList.Format(title, found)
end

-- A line that targets the nearest mob with the entry's name. With check,
-- only while no living enemy is targeted.
local function TargetLine(entry, check)
    local slash = entry.exact and MACRO_TARGET_EXACT or MACRO_TARGET
    return slash .. " " .. (check and UNLESS_FOUND .. " " or "") .. entry.name
end

local function TextSize(lines)
    local size = #lines - 1
    for _, line in ipairs(lines) do size = size + #line end
    return size
end

-- What the key binding runs: the target let go, the names from the top, each
-- after the first only while no living enemy is targeted, a corpse let go,
-- then the skull. A name on the list twice is tried once. Returns the macro
-- for the key's press and, when it doesn't all fit in one, the macro for its
-- release: more names, the corpse and the skull. Names past both are left to
-- clicks.
function FarmList.BuildTargetText(found)
    local names, seen = {}, {}
    for _, entry in ipairs(found) do
        local key = entry.name:lower()
        if not seen[key] then
            seen[key] = true
            names[#names + 1] = TargetLine(entry, #names > 0)
        end
    end

    local press = { CLEAR_COMMAND }
    for _, line in ipairs(names) do press[#press + 1] = line end
    press[#press + 1] = CLEAR_DEAD_COMMAND
    press[#press + 1] = MARK_COMMAND
    if TextSize(press) <= MACRO_LIMIT then return table.concat(press, "\n") end

    press = { CLEAR_COMMAND }
    local index = 1
    while names[index] and TextSize(press) + 1 + #names[index] <= MACRO_LIMIT do
        press[#press + 1] = names[index]
        index = index + 1
    end
    local release = { CLEAR_DEAD_COMMAND, MARK_COMMAND }
    while names[index] and TextSize(release) + 1 + #names[index] <= MACRO_LIMIT do
        table.insert(release, #release - 1, names[index])
        index = index + 1
    end
    return table.concat(press, "\n"), table.concat(release, "\n")
end

-- What a click on a name runs: the nearest mob with that name, never a
-- corpse, and the skull.
local function BuildClickText(entry)
    return table.concat({ CLEAR_COMMAND, TargetLine(entry), CLEAR_DEAD_COMMAND, MARK_COMMAND }, "\n")
end

-- =========================
-- The saved list
-- =========================
-- CarpenterDB.farmList: whether the list shows, and its text. Unchecking the
-- list keeps the text for next time.
local changeCallback

local function GetSaved()
    local saved = CarpenterDB and CarpenterDB.farmList
    if type(saved) == "table" then return saved end
end

local function GetOrCreateSaved()
    if not CarpenterDB then return nil end
    local saved = GetSaved()
    if not saved then
        saved = {}
        CarpenterDB.farmList = saved
    end
    return saved
end

function FarmList.IsEnabled()
    local saved = GetSaved()
    return saved ~= nil and saved.enabled == true
end

function FarmList.GetText()
    local saved = GetSaved()
    return saved and type(saved.text) == "string" and saved.text or ""
end

-- The settings page's text box follows changes made elsewhere, like the "+".
function FarmList.SetChangeCallback(callback)
    changeCallback = callback
end

local function Changed()
    if FarmList.Refresh then FarmList.Refresh() end
    if changeCallback then changeCallback() end
end

-- The first time, the list starts with the seed.
function FarmList.SetEnabled(enabled)
    local saved = GetOrCreateSaved()
    if not saved then return end
    saved.enabled = enabled == true
    if saved.enabled and type(saved.text) ~= "string" then
        saved.text = FarmList.BuildSeedText()
    end
    Changed()
end

function FarmList.SetText(text, quiet)
    local saved = GetOrCreateSaved()
    if not saved or type(text) ~= "string" then return end
    saved.text = text
    if quiet then
        -- The text box is typing it: no need to hand the text back.
        if FarmList.Refresh then FarmList.Refresh() end
        return
    end
    Changed()
end

-- =========================
-- The old Farm macro
-- =========================
local function ReadMacroBody()
    if type(GetMacroIndexByName) ~= "function" then return nil end
    local index = GetMacroIndexByName(MACRO_NAME)
    if not index or index == 0 then return nil end
    if type(GetMacroBody) == "function" then return GetMacroBody(index), index end
    if type(GetMacroInfo) == "function" then
        local _, _, body = GetMacroInfo(index)
        return body, index
    end
    return nil
end

-- Whether Carpenter made a macro: it ends with the skull or the click older
-- versions added. And whether it holds only lines Carpenter put there: a
-- title, names, and those.
local CLICK_COMMAND = (SLASH_CLICK1 or "/click") .. " " .. TARGET_BUTTON_NAME

local function ReadFarmMacro(body)
    local made, only = false, true
    for line in body:gmatch("[^\r\n]+") do
        line = Trim(line)
        local command = line:match("^/(%a+)")
        if line == OLD_MARK_COMMAND or line == CLICK_COMMAND then
            made = true
        elseif not (line:sub(1, 1) == "#" or (command and TARGET_COMMANDS[command:lower()])
            or line == OLD_CLEAR_COMMAND or line == OLD_CLEAR_DEAD_COMMAND) then
            only = false
        end
    end
    return made, only
end

-- A Farm macro Carpenter made before the list lived in Carpenter becomes the
-- list, once. The macro goes, unless you wrote other lines into it. Out of
-- combat only, like any macro edit.
local function ImportMacro()
    if not CarpenterDB or GetSaved() then return end
    local body, index = ReadMacroBody()
    if type(body) ~= "string" then return end
    local made, only = ReadFarmMacro(body)
    local title, found = FarmList.Parse(body)
    if not made or #found == 0 then return end
    CarpenterDB.farmList = { enabled = true, text = FarmList.Format(title, found) }
    if only and type(DeleteMacro) == "function" then
        pcall(DeleteMacro, index)
    end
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
local skullButton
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

-- Whether a name is on a list the way /tar finds it: the whole name, or for
-- /tar and /target its start.
local function IsOnList(unitName, found)
    local lowered = unitName:lower()
    for _, entry in ipairs(found or entries) do
        local name = entry.name:lower()
        if lowered == name or (not entry.exact and lowered:sub(1, #name) == name) then
            return true
        end
    end
    return false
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

-- The name of your target, when it's a mob that isn't on the list yet and the
-- game lets addons read its name: on Retail and Forever, not in fights or
-- dungeons.
local function GetTargetToAdd()
    if not (UnitExists and UnitExists("target")) or ReadableBool(UnitIsPlayer, "target") ~= false then
        return nil
    end
    local name = ReadableString((UnitName("target")))
    if not name or name == "" or IsOnList(name, select(2, FarmList.Parse(FarmList.GetText()))) then
        return nil
    end
    return name
end

local function UpdateAddButton()
    local button = list and list.Header.AddButton
    if not button then return end
    button.unitName = FarmList.IsEnabled() and GetTargetToAdd() or nil
    if button.unitName then button:Show() else button:Hide() end
end

function FarmList.AddName(name)
    if type(name) ~= "string" or name == "" then return end
    local text = FarmList.GetText()
    if IsOnList(name, select(2, FarmList.Parse(text))) then return end
    if text ~= "" and text:sub(-1) ~= "\n" then text = text .. "\n" end
    FarmList.SetText(text .. name)
    UpdateAddButton()
end

-- The "+" on the header adds your target. It only shows when there's one to
-- add.
local ADD_TEXTURE = "Interface\\Buttons\\UI-PlusButton-"

local function CreateAddButton(header)
    local button = CreateFrame("Button", nil, header)
    button:SetSize(16, 16)
    if header.MinimizeButton then
        button:SetPoint("RIGHT", header.MinimizeButton, "LEFT", -4, 0)
    else
        button:SetPoint("RIGHT", header, "RIGHT", -2, 0)
    end
    button:SetNormalTexture(ADD_TEXTURE .. "Up")
    button:SetPushedTexture(ADD_TEXTURE .. "Down")
    button:SetHighlightTexture(ADD_TEXTURE .. "Hilight", "ADD")
    button:SetScript("OnClick", function(self)
        if self.unitName then FarmList.AddName(self.unitName) end
    end)
    button:SetScript("OnEnter", function(self)
        if not self.unitName or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(string.format(L.FARM_LIST_ADD or "Add %s", self.unitName))
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    button:Hide()
    header.AddButton = button
end

-- The tracker's own section header where the client has one; its minimize
-- button calls the list's ToggleCollapsed.
local function CreateHeader()
    if inTracker and HasTemplate("ObjectiveTrackerModuleHeaderTemplate") then
        local header = CreateFrame("Frame", nil, list, "ObjectiveTrackerModuleHeaderTemplate")
        header:SetPoint("TOPLEFT")
        CreateAddButton(header)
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
    CreateAddButton(header)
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

-- The button the mark line presses: the skull on your target, if it's an
-- enemy. /click presses it with a mouse button's release, so it acts on that,
-- whatever ActionButtonUseKeyDown says. With Ctrl or Shift held, the game only
-- reads "*" attributes for a turned button, hence "*type-skull".
local function CreateSkullButton()
    if skullButton then return end
    skullButton = CreateFrame("Button", SKULL_BUTTON_NAME, nil, "SecureActionButtonTemplate")
    skullButton:RegisterForClicks("AnyUp")
    skullButton:SetAttribute("useOnKeyDown", false)
    skullButton:SetAttribute("unit", "target")
    skullButton:SetAttribute("harmbutton", SKULL_ON_ENEMY)
    skullButton:SetAttribute("*type-" .. SKULL_ON_ENEMY, "raidtarget")
    skullButton:SetAttribute("marker", SKULL)
    skullButton:SetAttribute("action", "set")
end

-- The button the key binding presses. It's never shown: a key binding
-- presses it wherever it is, also in combat. The key's press runs the first
-- macro and its release the second, the way action buttons run spells you
-- hold down: the press is turned into the "press" button, whose macro is
-- "*macrotext-press".
local function SetTargetText(found)
    if not targetButton then
        if #found == 0 then return end
        targetButton = CreateFrame("Button", TARGET_BUTTON_NAME, nil, "SecureActionButtonTemplate")
        targetButton:RegisterForClicks("AnyUp", "AnyDown")
        targetButton:SetAttribute("pressAndHoldAction", true)
        targetButton:SetAttribute("downbutton", PRESS)
        targetButton:SetAttribute("type", "macro")
        targetButton:SetAttribute("typerelease", "macro")
    end
    local press, release
    if #found > 0 then press, release = FarmList.BuildTargetText(found) end
    targetButton:SetAttribute("*macrotext-" .. PRESS, press)
    targetButton:SetAttribute("macrotext", release)
end

-- Show the list, or hide it when it's off or there's nothing to farm. Waits
-- for the end of combat, where the buttons can't change.
function FarmList.Refresh()
    if InCombat() then
        if Carpenter and Carpenter.AfterCombat then
            Carpenter:AfterCombat("FarmList", FarmList.Refresh)
        end
        return
    end

    ImportMacro()
    local title, found = FarmList.Parse(FarmList.IsEnabled() and FarmList.GetText() or nil)
    entries = found
    listTitle = title
    if #found > 0 then CreateSkullButton() end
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
    UpdateAddButton()
    if watcher then watcher:Show() end
end

function FarmList.GetFrame()
    return list
end

-- =========================
-- Tooltips
-- =========================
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
    -- Macros load after the world: an old Farm macro is read once they do.
    events:RegisterEvent("UPDATE_MACROS")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    -- The last moment to move the buttons before a fight, and the first after.
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            lastRect = nil
            Watch()
            UpdateAddButton()
            return
        end
        if event == "PLAYER_TARGET_CHANGED" then
            UpdateAddButton()
            return
        end
        if event == "UPDATE_MACROS" and GetSaved() then return end
        FarmList.Refresh()
    end)
end
