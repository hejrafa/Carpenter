#!/usr/bin/env lua
-- Verifies the settings scroll bar: the thumb's size and place follow the
-- list, the wheel works over the bar, dragging the thumb and pressing the
-- track scroll the list, and the thumb hides when everything fits. Also
-- checks the settings window builds the bar where its divider was.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end

local H = dofile(repo .. "/tools/fixtures/fixture-harness.lua")(repo, "config-scroll-bar")
H.installCursor()

local function near(actual, expected, label)
    if type(actual) ~= "number" or math.abs(actual - expected) > 0.01 then
        H.fail(label .. " (expected " .. tostring(expected) .. ", got " .. tostring(actual) .. ")")
    end
end

CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end

local leftButtonDown = false
IsMouseButtonDown = function(button) return button == "LeftButton" and leftButtonDown end

local function AddTextures(frame)
    frame.textures = {}
    function frame:CreateTexture(_, layer)
        local texture = H.Frame({ layer = layer })
        function texture:SetTexture(path) self.texture = path end
        function texture:SetGradient(orientation, from, to) self.gradient = { orientation, from, to } end
        function texture:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
        function texture:SetTexCoord(left, right, top, bottom) self.texCoord = { left, right, top, bottom } end
        function texture:SetSnapToPixelGrid(snap) self.snap = snap end
        function texture:SetTexelSnappingBias(bias) self.texelBias = bias end
        self.textures[#self.textures + 1] = texture
        return texture
    end
    function frame:EnableMouseWheel(enabled) self.wheelEnabled = enabled end
end

CreateFrame = function(_, frameName, parent)
    local frame = H.Frame({ name = frameName, parent = parent })
    AddTextures(frame)
    return frame
end

local parent = H.Frame({ level = 4 })

-- The list: 400 tall, scrolled with the wheel 25 at a time like the settings.
local scrollFrame = H.Frame({ parent = parent, height = 400, width = 500 })
scrollFrame.range, scrollFrame.scroll = 0, 0
function scrollFrame:GetVerticalScrollRange() return self.range end
function scrollFrame:GetVerticalScroll() return self.scroll end
function scrollFrame:SetVerticalScroll(value)
    self.scroll = value
    local handler = self.scripts.OnVerticalScroll
    if handler then handler(self, value) end
end
scrollFrame:SetScript("OnMouseWheel", function(self, delta)
    local value = self.scroll - delta * 25
    if value < 0 then value = 0 end
    if value > self.range then value = self.range end
    self:SetVerticalScroll(value)
end)
local function SetRange(range)
    scrollFrame.range = range
    scrollFrame.scripts.OnScrollRangeChanged(scrollFrame, 0, range)
end

local ns = { Private = {} }
H.load("Settings/ConfigScrollBar.lua", ns)
local ScrollBar = ns.Private.ConfigScrollBar
H.assertTrue(ScrollBar and ScrollBar.Create, "the scroll bar module registers itself")

local api = ScrollBar.Create({ Parent = parent, ScrollFrame = scrollFrame, Offset = 7.5, Inset = 10 })
local bar, thumb = api.Frame, api.Thumb
H.assertTrue(bar and thumb, "Create hands back the bar and its thumb")
H.assertTrue(bar.mouseEnabled and bar.wheelEnabled, "the bar takes clicks and the wheel")
H.assertTrue(bar:GetFrameLevel() > parent:GetFrameLevel(), "the bar sits above the window")

-- The bar's middle is 7.5 right of the list, 10 in from its top and bottom.
local topLeft, bottomLeft = bar.points[1], bar.points[2]
H.assertEqual(topLeft[1], "TOPLEFT", "the bar hangs from the list's top right")
H.assertEqual(topLeft[3], "TOPRIGHT", "the bar hangs from the list's top right")
near(topLeft[4] + bar:GetWidth() / 2, 7.5, "the bar's middle is where the divider was")
near(topLeft[5], -10, "the bar starts 10 below the list's top")
near(bottomLeft[5], 10, "the bar ends 10 above the list's bottom")

-- The track is the divider line: one wide, brightest in the middle.
local tracks = bar.textures
H.assertEqual(#tracks, 2, "the track is two halves of a line")
for _, track in ipairs(tracks) do
    H.assertEqual(track:GetWidth(), 1, "the track is a one-wide line")
    H.assertEqual(track.gradient and track.gradient[1], "VERTICAL", "the track fades toward the ends")
end
H.assertEqual(tracks[1].gradient[2].a, 0.1, "the top half is brightest at the middle")
H.assertEqual(tracks[1].gradient[3].a, 0, "the top half fades out at the top")
H.assertEqual(tracks[2].gradient[2].a, 0, "the bottom half fades out at the bottom")
H.assertEqual(tracks[2].gradient[3].a, 0.1, "the bottom half is brightest at the middle")

-- The thumb's ends are the halves of a circle as wide as the thumb, with a
-- plain middle between them, all off the pixel grid so they meet cleanly.
H.assertEqual(thumb.parent, bar, "the thumb rides the bar")
H.assertTrue(not thumb.mouseEnabled, "the thumb leaves the clicks to the bar")
local topCap, bottomCap, middle = thumb.textures[1], thumb.textures[2], thumb.textures[3]
H.assertEqual(#thumb.textures, 3, "the thumb is two round ends and a middle")
local CIRCLE = "Interface\\AddOns\\Carpenter\\Art\\Shapes\\Circle"
H.assertEqual(topCap.texture, CIRCLE, "the top end is round")
H.assertEqual(bottomCap.texture, CIRCLE, "the bottom end is round")
H.assertEqual(middle.texture, "Interface\\BUTTONS\\WHITE8X8", "the middle is plain")
H.assertEqual(table.concat(topCap.texCoord, ","), "0,1,0,0.5", "the top end is the circle's top half")
H.assertEqual(table.concat(bottomCap.texCoord, ","), "0,1,0.5,1", "the bottom end is the circle's bottom half")
H.assertEqual(middle.texCoord, nil, "the middle isn't cut")
H.assertEqual(topCap:GetHeight(), 1.5, "a round end is half as tall as the thumb is wide")
H.assertEqual(bottomCap:GetHeight(), 1.5, "a round end is half as tall as the thumb is wide")
H.assertEqual(topCap.points[1][1], "TOPLEFT", "the top end sits at the thumb's top")
H.assertEqual(bottomCap.points[1][1], "BOTTOMLEFT", "the bottom end sits at the thumb's bottom")
H.assertEqual(middle.points[1][2], topCap, "the middle starts where the top end stops")
H.assertEqual(middle.points[2][2], bottomCap, "the middle stops where the bottom end starts")
for _, piece in ipairs(thumb.textures) do
    H.assertEqual(piece.snap, false, "the thumb's pieces aren't snapped to pixels")
    H.assertEqual(piece.texelBias, 0, "the thumb's pieces aren't snapped to texels")
end
local circle = assert(io.open(repo .. "/Art/Shapes/Circle.tga", "rb"))
local header = circle:read(18)
circle:close()
H.assertTrue(header and #header == 18, "the circle texture ships with the addon")
H.assertEqual(header:byte(3), 2, "the circle is an uncompressed TGA")
H.assertEqual(header:byte(13) + header:byte(14) * 256, 32, "the circle is 32 wide")
H.assertEqual(header:byte(15) + header:byte(16) * 256, 32, "the circle is 32 tall")
H.assertEqual(header:byte(17), 32, "the circle has an alpha channel")

-- The game sizes the bar from its anchors: 380 tall, its top at 390.
bar.height, bar.bottom = 380, 10
local BAR_TOP = 390
api.Update()
H.assertEqual(thumb:IsShown(), false, "nothing to scroll: no thumb, just the line")

local function ThumbOffset() return -select(5, thumb:GetPoint(1)) end

-- 400 of 900 shows: the thumb is 4/9 of the track.
SetRange(500)
H.assertEqual(thumb:IsShown(), true, "a list taller than the window gets a thumb")
local thumbHeight = 380 * 400 / 900
local travel = 380 - thumbHeight
near(thumb:GetHeight(), thumbHeight, "the thumb shows how much of the list fits")
near(ThumbOffset(), 0, "at the top, the thumb is at the top")
H.assertEqual(thumb:GetWidth(), 3, "the thumb is slim")
H.assertEqual(thumb.alpha, 0.25, "the thumb is faint at rest")

scrollFrame:SetVerticalScroll(250)
near(ThumbOffset(), travel / 2, "halfway down the list, the thumb is halfway down")

bar.scripts.OnMouseWheel(bar, -1)
H.assertEqual(scrollFrame.scroll, 275, "the wheel over the bar scrolls the list")
bar.scripts.OnMouseWheel(bar, 2)
H.assertEqual(scrollFrame.scroll, 225, "and back up")

bar.mouseOver = true
bar.scripts.OnEnter(bar)
H.assertEqual(thumb.alpha, 0.45, "the thumb brightens under the mouse")
bar.mouseOver = false
bar.scripts.OnLeave(bar)
H.assertEqual(thumb.alpha, 0.25, "and dims again")

-- Grab the thumb 10 below its top and drag.
scrollFrame:SetVerticalScroll(0)
leftButtonDown = true
H.setCursor(0, BAR_TOP - 10)
bar.scripts.OnMouseDown(bar, "LeftButton")
H.assertEqual(scrollFrame.scroll, 0, "grabbing the thumb doesn't move it")
H.assertTrue(bar.scripts.OnUpdate, "the drag follows the cursor")
H.assertEqual(thumb.alpha, 0.6, "the thumb is brightest while dragged")

H.setCursor(0, BAR_TOP - 10 - travel / 2)
bar.scripts.OnUpdate(bar, 0.01)
near(scrollFrame.scroll, 250, "dragging halfway scrolls halfway")
near(ThumbOffset(), travel / 2, "the thumb stays under the cursor")

H.setCursor(0, -200)
bar.scripts.OnUpdate(bar, 0.01)
near(scrollFrame.scroll, 500, "dragging past the bottom stops at the end")
H.setCursor(0, BAR_TOP + 200)
bar.scripts.OnUpdate(bar, 0.01)
near(scrollFrame.scroll, 0, "dragging past the top stops at the start")

bar.scripts.OnMouseUp(bar, "LeftButton")
leftButtonDown = false
H.assertEqual(bar.scripts.OnUpdate, nil, "letting go ends the drag")
H.assertEqual(thumb.alpha, 0.25, "the thumb dims after the drag")

-- Pressing the track brings the thumb's middle to the cursor.
leftButtonDown = true
H.setCursor(0, BAR_TOP - 200)
bar.scripts.OnMouseDown(bar, "LeftButton")
near(scrollFrame.scroll, 500 * (200 - thumbHeight / 2) / travel, "pressing the track jumps there")
H.setCursor(0, BAR_TOP - 320)
bar.scripts.OnUpdate(bar, 0.01)
near(scrollFrame.scroll, 500, "and the press keeps dragging")

-- Let go somewhere the bar doesn't hear the release.
leftButtonDown = false
bar.scripts.OnUpdate(bar, 0.01)
H.assertEqual(bar.scripts.OnUpdate, nil, "a release elsewhere ends the drag too")

leftButtonDown = true
bar.scripts.OnMouseDown(bar, "LeftButton")
bar.scripts.OnHide(bar)
H.assertEqual(bar.scripts.OnUpdate, nil, "closing the settings ends the drag")
leftButtonDown = false

scrollFrame:SetVerticalScroll(100)
bar.scripts.OnMouseDown(bar, "RightButton")
H.assertEqual(bar.scripts.OnUpdate, nil, "a right click doesn't drag")
H.assertEqual(scrollFrame.scroll, 100, "a right click doesn't scroll")

-- With UI scale, the cursor comes in screen pixels.
bar.scale = 2
scrollFrame:SetVerticalScroll(0)
leftButtonDown = true
H.setCursor(0, (BAR_TOP - 10) * 2)
bar.scripts.OnMouseDown(bar, "LeftButton")
H.setCursor(0, (BAR_TOP - 10 - travel / 2) * 2)
bar.scripts.OnUpdate(bar, 0.01)
near(scrollFrame.scroll, 250, "the drag follows the cursor at any UI scale")
bar.scripts.OnMouseUp(bar, "LeftButton")
leftButtonDown = false
bar.scale = nil

-- A very long list still leaves a thumb you can grab.
SetRange(100000)
near(thumb:GetHeight(), ScrollBar.MinThumbHeight, "the thumb never gets too small to grab")

-- Switching to a page that fits takes the thumb away again.
SetRange(0)
H.assertEqual(thumb:IsShown(), false, "a page that fits has no thumb")
scrollFrame:SetVerticalScroll(0)
bar.scripts.OnMouseDown(bar, "LeftButton")
H.assertEqual(bar.scripts.OnUpdate, nil, "with nothing to scroll, pressing the bar does nothing")

-- The thumb math on its own.
H.assertEqual(ScrollBar.GetThumb(0, 400, 500, 0), nil, "no track, no thumb")
H.assertEqual(ScrollBar.GetThumb(380, 400, 0, 0), nil, "no range, no thumb")
local _, overshoot = ScrollBar.GetThumb(380, 400, 500, 900)
near(overshoot, travel, "a scroll past the end keeps the thumb at the bottom")
H.assertEqual(ScrollBar.GetScroll(380, 380, 500, 50), 0, "a thumb as tall as the track scrolls nothing")

-- The settings window and every client load it.
local function read(path)
    local file = assert(io.open(repo .. "/" .. path, "r"))
    local text = file:read("*a")
    file:close()
    return text
end
local config = read("Settings/Config.lua")
H.assertContains(config, "ConfigScrollBar.Create({", "the settings window builds the scroll bar")
H.assertTrue(not config:find("vLineTop", 1, true), "the old divider lines are gone")
for _, toc in ipairs({ "Carpenter.toc", "Carpenter_Camelot.toc", "Carpenter_TBC.toc", "Carpenter_Vanilla.toc" }) do
    local text = read(toc)
    local bar = text:find("Settings\\ConfigScrollBar.lua", 1, true)
    local window = text:find("Settings\\Config.lua", 1, true)
    H.assertTrue(bar and window and bar < window, toc .. " should load the scroll bar before the settings window")
end

print("config-scroll-bar fixtures passed")
