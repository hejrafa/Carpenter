--[[ Carpenter - Farm List ]]
-- A fun extra on the hidden settings page. The account-wide "Farm" macro holds
-- what you're farming, one /tar line per mob, and a list styled like the quest
-- tracker shows their names. Click a name to target the nearest one; press the
-- macro to target any of them. Edit the macro to farm something else, and a
-- "#" line names the list. The list shows while the macro exists.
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
                    entries[#entries + 1] = { name = name, command = line }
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
-- in a macro, under the seed item's name as its title when the game knows it
-- and there's room left.
function FarmList.BuildSeedBody(locale, itemName)
    locale = locale or (GetLocale and GetLocale()) or "enUS"
    local mobs = SEED_MOBS[locale] or SEED_MOBS.enUS
    if itemName == nil then itemName = GetItemName(SEED_ITEM_ID) end

    local lines = {}
    local size = 0
    for _, mob in ipairs(mobs) do
        local line = "/tar " .. mob
        local added = #line + (size > 0 and 1 or 0)
        if size + added > MAX_MACRO_BYTES then break end
        lines[#lines + 1] = line
        size = size + added
    end

    if type(itemName) == "string" and itemName ~= "" then
        local title = "#" .. itemName
        if size + #title + 1 <= MAX_MACRO_BYTES then table.insert(lines, 1, title) end
    end
    return table.concat(lines, "\n")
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
local list
local rows = {}
local entries = {}
local collapsed = false

local function SetRowHighlight(row, highlighted)
    local r, g, b = NORMAL_COLOR.r, NORMAL_COLOR.g, NORMAL_COLOR.b
    if highlighted then r, g, b = HighlightColor() end
    row.Dash:SetTextColor(r, g, b)
    row.Text:SetTextColor(r, g, b)
end

local function UpdateCollapseButton()
    local button = list and list.Header.MinimizeButton
    if not button then return end
    local atlas = collapsed and EXPAND_ATLAS or COLLAPSE_ATLAS
    if button.SetNormalAtlas then button:SetNormalAtlas(atlas) end
    if button.SetPushedAtlas then button:SetPushedAtlas(atlas .. "-pressed") end
end

-- Rows, the header and the list hold secure buttons, so they only move,
-- show or hide out of combat.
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
            local rowHeight = row.Text:GetStringHeight()
            if not rowHeight or rowHeight <= 0 then rowHeight = 12 end
            row:SetSize(FRAME_WIDTH - BLOCK_OFFSET_X, rowHeight)
            row:Show()
            height = height + rowHeight
            previous = row
        else
            row:Hide()
        end
    end
    list:SetHeight(height)
    UpdateCollapseButton()
end

local function SavePosition()
    if not CarpenterDB then return end
    local point, _, relativePoint, x, y = list:GetPoint(1)
    if not point then return end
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

    local tracker = _G.ObjectiveTrackerFrame or _G.QuestWatchFrame or _G.WatchFrame
    if tracker and UIParent then
        local ok, x, y = pcall(function()
            local scale = tracker:GetEffectiveScale() / UIParent:GetEffectiveScale()
            return tracker:GetLeft() * scale - 20, tracker:GetTop() * scale
        end)
        local Secret = Carpenter and Carpenter.Secret
        if ok and type(x) == "number" and type(y) == "number"
            and not (Secret and (Secret.IsSecret(x) or Secret.IsSecret(y))) then
            list:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x, y)
            return
        end
    end
    list:SetPoint("RIGHT", UIParent, "RIGHT", -320, 120)
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, list, "SecureActionButtonTemplate")
    -- Act on mouse up only, whatever ActionButtonUseKeyDown says, so a click
    -- targets once.
    row:RegisterForClicks("LeftButtonUp")
    row:SetAttribute("useOnKeyDown", false)
    row:SetAttribute("type", "macro")

    row.Dash = row:CreateFontString(nil, "ARTWORK", LineFont())
    row.Dash:SetPoint("TOPLEFT", 0, 1)
    row.Dash:SetText(QUEST_DASH or "- ")

    row.Text = row:CreateFontString(nil, "ARTWORK", LineFont())
    row.Text:SetPoint("TOP")
    row.Text:SetPoint("LEFT", row.Dash, "RIGHT")
    row.Text:SetPoint("RIGHT")
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)

    row:SetScript("OnEnter", function(self) SetRowHighlight(self, true) end)
    row:SetScript("OnLeave", function(self) SetRowHighlight(self, false) end)
    SetRowHighlight(row, false)

    rows[index] = row
    return row
end

local function CreateList()
    list = CreateFrame("Frame", nil, UIParent)
    list:SetSize(FRAME_WIDTH, HEADER_HEIGHT)
    list:SetMovable(true)
    list:SetClampedToScreen(true)
    list:Hide()

    local header = CreateFrame("Frame", nil, list)
    header:SetSize(FRAME_WIDTH, HEADER_HEIGHT)
    header:SetPoint("TOPLEFT")
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not InCombat() then list:StartMoving() end
    end)
    header:SetScript("OnDragStop", function()
        local function Drop()
            list:StopMovingOrSizing()
            SavePosition()
        end
        -- A fight that starts mid-drag drops the list once it ends.
        if InCombat() then
            if Carpenter and Carpenter.AfterCombat then Carpenter:AfterCombat("FarmList:drop", Drop) end
            return
        end
        Drop()
    end)
    list.Header = header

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
        button:SetScript("OnClick", function()
            if InCombat() then return end
            collapsed = not collapsed
            Layout()
        end)
        header.MinimizeButton = button
    end

    RestorePosition()
end

-- Read the macro and show its list, or hide the list when there's nothing to
-- farm. Waits for the end of combat, where the list can't change.
function FarmList.Refresh()
    if InCombat() then
        if Carpenter and Carpenter.AfterCombat then
            Carpenter:AfterCombat("FarmList", FarmList.Refresh)
        end
        return
    end

    local body = ReadMacroBody()
    local title, found = FarmList.Parse(body)
    entries = found
    if #found == 0 then
        if list then list:Hide() end
        return
    end

    if not list then CreateList() end
    list.Header.Text:SetText(title or L.SECTION_FARMING or "Farming")
    for index, entry in ipairs(found) do
        local row = rows[index] or CreateRow(index)
        row:SetAttribute("macrotext", entry.command)
        row.Text:SetText(entry.name)
    end
    Layout()
    list:Show()
end

function FarmList.GetFrame()
    return list
end

local events = CreateFrame and CreateFrame("Frame")
if events then
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("UPDATE_MACROS")
    events:SetScript("OnEvent", function() FarmList.Refresh() end)
end
