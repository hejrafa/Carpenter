#!/usr/bin/env lua
-- Offline fixture checks for Carpenter's popup menus.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end
local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "popup-menu")
local fail, assertEqual, assertTrue = H.fail, H.assertEqual, H.assertTrue

-- =========================
-- Frames
-- =========================
local function Region(parent, objectType)
    local region = H.Frame({ parent = parent, objectType = objectType })
    function region:SetAllPoints(target) self.allPoints = target or self.parent end
    function region:SetTexture(file) self.file = file end
    function region:SetBlendMode(mode) self.blendMode = mode end
    function region:SetAtlas(atlas, useAtlasSize)
        self.atlas = atlas
        if useAtlasSize then self.width, self.height = 16, 16 end
    end
    function region:SetFontObject(object) self.fontObject = object end
    function region:SetJustifyH(justify) self.justifyH = justify end
    function region:SetText(text)
        if not self.fontObject then error("FontString:SetText(): Font not set") end
        self.text = text
    end
    function region:GetUnboundedStringWidth() return #(self.text or "") * 7 end
    return region
end

local function NewFrame(frameType, name, parent)
    local frame = H.Frame({ name = name, parent = parent, objectType = frameType or "Frame" })
    H.createdFrames[#H.createdFrames + 1] = frame
    function frame:CreateTexture() return Region(self, "Texture") end
    function frame:CreateFontString() return Region(self, "FontString") end
    function frame:SetClampedToScreen(clamped) self.clamped = clamped end
    local show, hide = frame.Show, frame.Hide
    function frame:Show()
        local wasShown = self.shown
        show(self)
        if not wasShown and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function frame:Hide()
        local wasShown = self.shown
        hide(self)
        if wasShown and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    return frame
end

-- The game's own menus taint the frames its unit menus are built from;
-- these menus must not reach them.
local function Forbidden(name)
    return setmetatable({}, { __index = function(_, key) fail(name .. "." .. tostring(key) .. " should not be used") end })
end
Menu = Forbidden("Menu")
MenuUtil = Forbidden("MenuUtil")
CreateFrame = function(frameType, name, parent, template)
    if frameType == "DropdownButton" then fail("popup menus should not create the game's dropdown buttons") end
    if template ~= nil then fail("popup menus should not inherit templates: " .. tostring(template)) end
    return NewFrame(frameType, name, parent)
end
UIParent = NewFrame("Frame", "UIParent")

local sounds = {}
SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 }
PlaySound = function(kit) sounds[#sounds + 1] = kit end

H.load("Core/PopupMenu.lua")
local PopupMenu = Carpenter.PopupMenu
if not PopupMenu then fail("the popup menu should be on Carpenter") end

-- =========================
-- A menu like the Damage Meter Tab's
-- =========================
local picked, resets = {}, 0
local choice = "b"
local function IsChosen(data) return choice == data end
local function Choose(data) choice = data; picked[#picked + 1] = data end
local function Generator(owner, root)
    local letters = root:CreateButton("Letters")
    letters:CreateRadio("Alpha", IsChosen, Choose, "a")
    letters:CreateRadio("Bravo", IsChosen, Choose, "b")
    root:CreateDivider()
    root:CreateRadio("Charlie", IsChosen, Choose, "c")
    root:CreateButton("Reset", function() resets = resets + 1 end)
end

local owner = NewFrame("Button", "Owner", UIParent)
PopupMenu.Attach(owner, Generator, "BOTTOMLEFT", "TOPRIGHT", 0, 0)

-- Its description holds the rows as the generator gave them.
local description = PopupMenu.Describe(owner)
assertEqual(#description.items, 4, "the description should keep the four top rows")
assertEqual(description.items[1].kind, "button", "a row with rows should be a button")
assertEqual(#description.items[1].items, 2, "the submenu should keep its two radios")
assertEqual(description.items[2].kind, "divider", "the divider should keep its place")
assertEqual(description.items[3].data, "c", "a radio should keep its data")
assertTrue(PopupMenu.Describe(NewFrame("Button")) == nil, "a button without a menu has nothing to describe")

-- A right click does nothing; a left click opens the menu.
owner.scripts.OnMouseDown(owner, "RightButton")
assertTrue(not PopupMenu.IsOpen(owner), "a right click should not open the menu")
owner.scripts.OnMouseDown(owner, "LeftButton")
assertTrue(PopupMenu.IsOpen(owner), "a left click should open the menu")
assertEqual(sounds[#sounds], 856, "opening should play the game's menu sound")

local function FindMenu(level)
    for _, frame in ipairs(UIParent.children) do
        if frame.depth == level and frame.rows then return frame end
    end
end
local root = FindMenu(1)
if not root then fail("the menu should be drawn") end
assertEqual(root.shown, true, "the menu should show")
assertEqual(root.strata, "FULLSCREEN_DIALOG", "the menu should sit over the interface as the game's menus do")
assertEqual(root.clamped, true, "the menu should stay on screen")
assertEqual(root.background.atlas, "common-dropdown-bg", "the menu should use the game's menu art")
local anchor = root.points[1]
assertEqual(anchor and anchor[1], "BOTTOMLEFT", "the menu should hang from its bottom left")
assertEqual(anchor and anchor[2], owner, "the menu should be placed on its button")
assertEqual(anchor and anchor[3], "TOPRIGHT", "the menu should open up and to the right")

local letters, divider, charlie, reset = root.rows[1], root.rows[2], root.rows[3], root.rows[4]
assertEqual(letters.text.text, "Letters", "the first row should read its text")
assertEqual(letters.arrow.shown, true, "a submenu row should show the game's arrow")
assertEqual(letters.arrow.file, "Interface\\ChatFrame\\ChatFrameExpandArrow", "the arrow should be the game's")
assertEqual(divider.divider.shown, true, "a divider should draw the game's divider")
assertEqual(divider.height, 13, "a divider should be as tall as the game's")
assertTrue(divider.mouseEnabled ~= true, "a divider should not take the mouse")
assertEqual(charlie.radio.atlas, "common-dropdown-tickradial", "a radio should draw the game's radio")
assertTrue(charlie.check.shown ~= true, "an unpicked radio should not be marked")
assertEqual(reset.arrow.shown, false, "a plain button should show no arrow")
-- Rows run down from the menu's inset; the widest sets the width.
assertEqual(letters.points[1][5], -8, "the first row should start below the inset")
assertEqual(divider.points[1][5], -28, "rows should stack under each other")
assertEqual(charlie.points[1][5], -41, "a divider should take its own height")
-- "Letters" and its arrow outrun "Charlie" and its radio.
local widest = math.max(#"Letters" * 7 + 16, #"Charlie" * 7 + 16 - 3 + 1)
assertEqual(charlie.width, math.max(50, widest) + 20, "rows should share the widest row's width plus padding")
assertEqual(root.width, charlie.width + 16, "the menu should add its insets to the rows")
assertEqual(root.height, 8 + 20 + 13 + 20 + 20 + 15, "the menu should fit its rows and insets")

-- Hovering a submenu row opens it beside the row; another row closes it.
letters.scripts.OnEnter(letters)
assertEqual(letters.highlight.shown, true, "a hovered row should light up")
local submenu = FindMenu(2)
if not submenu then fail("hovering a submenu row should open it") end
assertEqual(submenu.shown, true, "the submenu should show")
assertEqual(submenu.points[1][2], letters, "the submenu should sit beside its row")
assertTrue(submenu.level > root.level, "the submenu should sit above its menu")
local alpha, bravo = submenu.rows[1], submenu.rows[2]
assertTrue(alpha.check.shown ~= true, "Alpha should not be marked")
assertEqual(bravo.check.shown, true, "the current choice should be marked")
assertEqual(bravo.check.atlas, "common-dropdown-icon-radialtick-yellow", "the mark should be the game's")
letters.scripts.OnLeave(letters)
assertEqual(letters.highlight.shown, false, "a row should go dark when the mouse leaves")
charlie.scripts.OnEnter(charlie)
assertEqual(submenu.shown, false, "hovering another row should close the submenu")

-- Clicking a submenu row keeps the menu open.
letters.scripts.OnClick(letters)
assertTrue(PopupMenu.IsOpen(owner), "a submenu row's click should keep the menu open")

-- Picking a radio closes the menus, then sets the choice.
letters.scripts.OnEnter(letters)
alpha.scripts.OnClick(alpha)
assertEqual(picked[#picked], "a", "a picked radio should set its data")
assertTrue(not PopupMenu.IsOpen(owner), "a pick should close the menu")
assertEqual(root.shown, false, "a pick should hide the menu")
assertEqual(submenu.shown, false, "a pick should hide the submenu")
assertEqual(sounds[#sounds], 857, "closing should play the game's close sound")

-- The marks follow the choice the next time it opens.
PopupMenu.Open(owner)
letters.scripts.OnEnter(letters)
assertEqual(submenu.rows[1].check.shown, true, "the new choice should be marked")
assertTrue(submenu.rows[2].check.shown ~= true, "the old choice should lose its mark")

-- A button with an action runs it and closes the menu.
reset.scripts.OnClick(reset)
assertEqual(resets, 1, "the button should run its action")
assertTrue(not PopupMenu.IsOpen(owner), "the action should close the menu")

-- Its button closes it again.
owner.scripts.OnMouseDown(owner, "LeftButton")
assertTrue(PopupMenu.IsOpen(owner), "the button should open the menu again")
owner.scripts.OnMouseDown(owner, "LeftButton")
assertTrue(not PopupMenu.IsOpen(owner), "a second click on the button should close the menu")

-- A click elsewhere closes it; one on the menu or its button doesn't.
local events
for _, frame in ipairs(H.createdFrames) do
    if frame.scripts.OnEvent and frame.parent == nil and frame ~= UIParent then events = frame end
end
PopupMenu.Open(owner)
if not events then fail("the menu should listen for clicks") end
assertTrue(events.events.GLOBAL_MOUSE_DOWN, "an open menu should listen for clicks")
root.mouseOver = true
events.scripts.OnEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
assertTrue(PopupMenu.IsOpen(owner), "a click on the menu should keep it open")
root.mouseOver, owner.mouseOver = false, true
events.scripts.OnEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
assertTrue(PopupMenu.IsOpen(owner), "a click on its button is the button's own")
owner.mouseOver = false
events.scripts.OnEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
assertTrue(not PopupMenu.IsOpen(owner), "a click elsewhere should close the menu")
assertTrue(not events.events.GLOBAL_MOUSE_DOWN, "a closed menu should stop listening for clicks")

-- Hiding its button closes it.
PopupMenu.Open(owner)
owner:Hide()
assertTrue(not PopupMenu.IsOpen(owner), "hiding the button should close its menu")
owner:Show()

-- One menu at a time: another button's menu replaces it.
local other = NewFrame("Button", "Other", UIParent)
PopupMenu.Attach(other, function(_, rootDescription)
    rootDescription:CreateRadio("Delta", IsChosen, Choose, "d")
end, "TOPLEFT", "BOTTOMLEFT")
PopupMenu.Open(owner)
other.scripts.OnMouseDown(other, "LeftButton")
assertTrue(PopupMenu.IsOpen(other), "the other button should open its menu")
assertTrue(not PopupMenu.IsOpen(owner), "opening another menu should close the first")
assertEqual(root.rows[1].text.text, "Delta", "the menu should show the other button's rows")
assertEqual(root.rows[2].shown, false, "rows left over from the first menu should hide")
assertEqual(root.points[1][2], other, "the menu should move to the other button")
PopupMenu.Close()

-- A generator with nothing to offer opens nothing.
local empty = NewFrame("Button", "Empty", UIParent)
PopupMenu.Attach(empty, function() end)
empty.scripts.OnMouseDown(empty, "LeftButton")
assertTrue(not PopupMenu.IsOpen(empty), "an empty menu should not open")

print("popup-menu fixtures passed")
