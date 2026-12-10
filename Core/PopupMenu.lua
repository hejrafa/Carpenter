--[[ Carpenter - Popup menu ]]
-- Dropdown menus built from Carpenter's own frames, in the game's menu art.
--
-- The game's menus (DropdownButton, MenuUtil) are not used. They keep their
-- frames in pools that every menu shares, and a frame the pool creates while
-- an addon opens a menu keeps that addon's taint for the rest of the session.
-- When a unit frame's right-click menu is later built on such a frame, the
-- whole menu runs tainted: WoW Forever blocks its range checks
-- (CheckInteractDistance) and refuses its target markers, and blames the
-- addon. These menus never touch those pools.
--
-- A generator fills a description, as the game's DropdownButton:SetupMenu
-- takes one:
--   description:CreateButton(text[, callback]) adds a row and returns it; a
--     row with rows of its own opens them as a submenu.
--   description:CreateRadio(text, isSelected, setSelected, data)
--   description:CreateDivider()

Carpenter = Carpenter or {}

local PopupMenu = {}
Carpenter.PopupMenu = PopupMenu

-- The game's own menu look: Blizzard_Menu's MenuStyle1Mixin and MenuVariants.
local BACKGROUND_ATLAS = "common-dropdown-bg"
local BACKGROUND_ALPHA = 0.925
local BACKGROUND_OUTSET_X, BACKGROUND_OUTSET_Y = 10, 3
local INSET_LEFT, INSET_TOP, INSET_RIGHT, INSET_BOTTOM = 8, 8, 8, 15
-- Added to the widest row, as the game pads its menus.
local ROW_PADDING = 20
local MIN_ROW_WIDTH = 50
local ROW_HEIGHT = 20
local DIVIDER_HEIGHT = 13
local DIVIDER_TEXTURE = "Interface\\Common\\UI-TooltipDivider-Transparent"
local RADIO_ATLAS = "common-dropdown-tickradial"
local RADIO_SELECTED_ATLAS = "common-dropdown-icon-radialtick-yellow"
local RADIO_SIZE = 16
local HIGHLIGHT_TEXTURE = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
local ARROW_TEXTURE = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local ARROW_SIZE = 16
local FONT_OBJECT = "GameFontHighlight"
local STRATA = "FULLSCREEN_DIALOG"
local LEVEL_STEP = 20

-- =========================
-- Descriptions
-- =========================
local Description = {}
Description.__index = Description

local function NewItem(kind, fields)
    local item = setmetatable(fields or {}, Description)
    item.kind = kind
    item.items = {}
    return item
end

local function Add(description, item)
    description.items[#description.items + 1] = item
    return item
end

function Description:CreateButton(text, callback)
    return Add(self, NewItem("button", { text = text, callback = callback }))
end

function Description:CreateRadio(text, isSelected, setSelected, data)
    return Add(self, NewItem("radio", { text = text, isSelected = isSelected, setSelected = setSelected, data = data }))
end

function Description:CreateDivider()
    return Add(self, NewItem("divider"))
end

-- The rows a generator gives for owner.
function PopupMenu.Build(generator, owner)
    local root = NewItem("root")
    generator(owner, root)
    return root
end

-- =========================
-- State
-- =========================
local attached = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
-- Menu frames by depth, 1 being the root menu.
local menus = {}
local openOwner = nil
local eventFrame = nil

local function PlayMenuSound(on)
    local kits = _G.SOUNDKIT
    if not (PlaySound and kits) then return end
    local kit = on and kits.IG_MAINMENU_OPTION_CHECKBOX_ON or kits.IG_MAINMENU_OPTION_CHECKBOX_OFF
    if kit then PlaySound(kit) end
end

local function HideFrom(level)
    for index = level, #menus do
        menus[index]:Hide()
    end
end

function PopupMenu.IsOpen(owner)
    return owner ~= nil and openOwner == owner
end

function PopupMenu.Close()
    if not openOwner then return end
    openOwner = nil
    HideFrom(1)
    if eventFrame then eventFrame:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
    PlayMenuSound(false)
end

-- =========================
-- Rows
-- =========================
local ShowMenu

local function HasSubmenu(item)
    return item.kind == "button" and item.items[1] ~= nil
end

local function TextWidth(fontString)
    if fontString.GetUnboundedStringWidth then return fontString:GetUnboundedStringWidth() or 0 end
    return fontString:GetStringWidth() or 0
end

local function OnRowEnter(row)
    local item = row.item
    if not item then return end
    row.highlight:Show()
    local level = row.menu.depth
    if HasSubmenu(item) then
        ShowMenu(level + 1, item, function(menu)
            -- Its first row level with this one, its art clear of the menu's.
            menu:SetPoint("TOPLEFT", row, "TOPRIGHT", INSET_RIGHT + BACKGROUND_OUTSET_X, INSET_TOP)
        end)
    else
        HideFrom(level + 1)
    end
end

local function OnRowLeave(row)
    row.highlight:Hide()
end

-- A pick closes the menus first, so a failing action can't leave one open.
local function OnRowClick(row)
    local item = row.item
    if not item then return end
    if item.kind == "radio" then
        PlayMenuSound(true)
        PopupMenu.Close()
        if item.setSelected then item.setSelected(item.data) end
    elseif item.kind == "button" and item.callback then
        PlayMenuSound(true)
        PopupMenu.Close()
        item.callback()
    end
end

local function CreateRow(menu)
    local row = CreateFrame("Button", nil, menu)
    row.menu = menu

    local highlight = row:CreateTexture(nil, "BACKGROUND")
    highlight:SetAllPoints()
    highlight:SetTexture(HIGHLIGHT_TEXTURE)
    highlight:SetBlendMode("ADD")
    highlight:Hide()
    row.highlight = highlight

    row.radio = row:CreateTexture(nil, "ARTWORK")
    row.check = row:CreateTexture(nil, "OVERLAY")

    local arrow = row:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(ARROW_TEXTURE)
    arrow:SetSize(ARROW_SIZE, ARROW_SIZE)
    arrow:SetPoint("RIGHT")
    row.arrow = arrow

    local divider = row:CreateTexture(nil, "ARTWORK")
    divider:SetTexture(DIVIDER_TEXTURE)
    divider:SetPoint("LEFT")
    divider:SetPoint("RIGHT")
    divider:SetHeight(DIVIDER_HEIGHT)
    row.divider = divider

    local text = row:CreateFontString(nil, "ARTWORK")
    text:SetFontObject(FONT_OBJECT)
    text:SetJustifyH("LEFT")
    text:SetHeight(ROW_HEIGHT)
    row.text = text

    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", OnRowLeave)
    row:SetScript("OnClick", OnRowClick)
    return row
end

-- Draws item on row; returns the width its content needs and its height.
local function LayoutRow(row, item)
    row.item = item
    row.highlight:Hide()
    row.radio:Hide()
    row.check:Hide()
    row.arrow:Hide()
    row.divider:Hide()
    row.text:Hide()

    if item.kind == "divider" then
        row:EnableMouse(false)
        row.divider:Show()
        return 0, DIVIDER_HEIGHT
    end

    row:EnableMouse(true)
    local text = row.text
    text:ClearAllPoints()
    text:SetText(item.text or "")
    text:Show()
    local width = TextWidth(text)

    if item.kind == "radio" then
        local radio = row.radio
        radio:SetAtlas(RADIO_ATLAS, true)
        radio:ClearAllPoints()
        radio:SetPoint("LEFT", -3, 0)
        radio:Show()
        if item.isSelected and item.isSelected(item.data) then
            row.check:SetAtlas(RADIO_SELECTED_ATLAS, true)
            row.check:ClearAllPoints()
            row.check:SetPoint("TOPLEFT", radio, "TOPLEFT")
            row.check:Show()
        end
        text:SetPoint("LEFT", radio, "RIGHT", 1, 0)
        width = width + (radio:GetWidth() or RADIO_SIZE) - 3 + 1
    else
        text:SetPoint("LEFT")
        if HasSubmenu(item) then
            row.arrow:Show()
            width = width + ARROW_SIZE
        end
    end
    return width, ROW_HEIGHT
end

-- =========================
-- Menus
-- =========================
local function GetMenu(level)
    local menu = menus[level]
    if menu then return menu end
    menu = CreateFrame("Frame", nil, UIParent)
    menu:Hide()
    menu.depth = level
    menu.rows = {}
    menu:SetFrameStrata(STRATA)
    menu:SetFrameLevel(level * LEVEL_STEP)
    menu:SetClampedToScreen(true)
    -- Clicks on its padding stay in the menu.
    menu:EnableMouse(true)

    local background = menu:CreateTexture(nil, "BACKGROUND")
    background:SetAtlas(BACKGROUND_ATLAS)
    background:SetPoint("TOPLEFT", -BACKGROUND_OUTSET_X, BACKGROUND_OUTSET_Y)
    background:SetPoint("BOTTOMRIGHT", BACKGROUND_OUTSET_X, -BACKGROUND_OUTSET_Y)
    background:SetAlpha(BACKGROUND_ALPHA)
    menu.background = background

    menus[level] = menu
    return menu
end

function ShowMenu(level, description, place)
    HideFrom(level)
    local menu = GetMenu(level)
    local rows, heights = menu.rows, {}
    local widest = MIN_ROW_WIDTH
    for index, item in ipairs(description.items) do
        local row = rows[index] or CreateRow(menu)
        rows[index] = row
        local width, height = LayoutRow(row, item)
        heights[index] = height
        if width > widest then widest = width end
    end

    local rowWidth = widest + ROW_PADDING
    local y = INSET_TOP
    for index = 1, #description.items do
        local row = rows[index]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", INSET_LEFT, -y)
        row:SetSize(rowWidth, heights[index])
        row:Show()
        y = y + heights[index]
    end
    for index = #description.items + 1, #rows do
        rows[index].item = nil
        rows[index]:Hide()
    end

    menu:SetSize(INSET_LEFT + rowWidth + INSET_RIGHT, y + INSET_BOTTOM)
    menu:ClearAllPoints()
    place(menu)
    menu:Show()
    return menu
end

-- A click anywhere but the menus or their button closes them.
local function OnGlobalMouseDown()
    if not openOwner then return end
    if openOwner:IsMouseOver() then return end
    for _, menu in ipairs(menus) do
        if menu:IsShown() and menu:IsMouseOver() then return end
    end
    PopupMenu.Close()
end

local function GetEventFrame()
    if not eventFrame then
        eventFrame = CreateFrame("Frame")
        eventFrame:SetScript("OnEvent", OnGlobalMouseDown)
    end
    return eventFrame
end

-- The rows owner's generator gives, without opening them.
function PopupMenu.Describe(owner)
    local entry = attached[owner]
    if not entry then return nil end
    return PopupMenu.Build(entry.generator, owner)
end

function PopupMenu.Open(owner)
    local entry = attached[owner]
    if not entry then return end
    if openOwner then
        openOwner = nil
        HideFrom(1)
    end
    -- Built fresh each time, so the marks show the current choices.
    local root = PopupMenu.Build(entry.generator, owner)
    if root.items[1] == nil then return end
    openOwner = owner
    ShowMenu(1, root, function(menu)
        menu:SetPoint(entry.point, owner, entry.relativePoint, entry.x, entry.y)
    end)
    GetEventFrame():RegisterEvent("GLOBAL_MOUSE_DOWN")
    PlayMenuSound(true)
end

-- owner's left button opens and closes its menu, with menu's point on the
-- owner's relativePoint; hiding owner closes it.
function PopupMenu.Attach(owner, generator, point, relativePoint, x, y)
    attached[owner] = {
        generator = generator,
        point = point or "TOPLEFT",
        relativePoint = relativePoint or "BOTTOMLEFT",
        x = x or 0,
        y = y or 0,
    }
    if hooked[owner] then return end
    hooked[owner] = true
    owner:HookScript("OnMouseDown", function(self, mouseButton)
        if mouseButton ~= "LeftButton" then return end
        if PopupMenu.IsOpen(self) then
            PopupMenu.Close()
        else
            PopupMenu.Open(self)
        end
    end)
    owner:HookScript("OnHide", function(self)
        if PopupMenu.IsOpen(self) then PopupMenu.Close() end
    end)
end
