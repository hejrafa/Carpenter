--[[ Carpenter - Config scroll bar ]]
-- The slim scroll bar between the settings list and the sidebar. Its track
-- is the line that divides them, brightest in the middle and fading at the
-- ends. Whenever the list is taller than the window, a thumb with round ends
-- rides it between two tiny arrows. Drag the thumb, press anywhere on the bar
-- to bring the thumb there and keep dragging, or press an arrow to step and
-- hold it to keep going. The mouse wheel works over it too. Under the mouse,
-- the thumb and arrows grow a little.
local addonName, ns = ...
ns.Private = ns.Private or {}

local ScrollBar = ns.Private.ConfigScrollBar or {}
ns.Private.ConfigScrollBar = ScrollBar

local WHITE = "Interface\\BUTTONS\\WHITE8X8"
local SHAPES = "Interface\\AddOns\\" .. (addonName or "Carpenter") .. "\\Art\\Shapes\\"
local CIRCLE = SHAPES .. "Circle"
local ARROW = SHAPES .. "Arrow" -- points up, twice as wide as tall

local HIT_WIDTH = 9
local THUMB_WIDTH, THUMB_HOVER_WIDTH = 3, 5
local ARROW_WIDTH, ARROW_HOVER_WIDTH = 6, 8
local ARROW_SPACE = 8 -- room at each end of the bar for its arrow
local MIN_THUMB_HEIGHT = 24
local GROW_TIME = 0.1
local STEP_REPEAT_DELAY = 0.35
local STEP_REPEAT_INTERVAL = 0.05
local TRACK_ALPHA = 0.1
local REST_ALPHA = 0.25
local HOVER_ALPHA = 0.45
local ACTIVE_ALPHA = 0.6

ScrollBar.MinThumbHeight = MIN_THUMB_HEIGHT
ScrollBar.ArrowSpace = ARROW_SPACE
ScrollBar.ThumbWidth, ScrollBar.ThumbHoverWidth = THUMB_WIDTH, THUMB_HOVER_WIDTH
ScrollBar.ArrowWidth, ScrollBar.ArrowHoverWidth = ARROW_WIDTH, ARROW_HOVER_WIDTH
ScrollBar.GrowTime = GROW_TIME
ScrollBar.StepRepeatDelay, ScrollBar.StepRepeatInterval = STEP_REPEAT_DELAY, STEP_REPEAT_INTERVAL

local function Clamp(value, minValue, maxValue)
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

-- Off the pixel grid, small shapes keep their form at any UI scale, and
-- pieces that meet do so without a gap.
local function Unsnap(texture)
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
end

-- The thumb's height and how far below the track's top it sits, or nil when
-- everything fits and there's nothing to scroll.
function ScrollBar.GetThumb(trackHeight, viewHeight, range, scroll)
    if not trackHeight or trackHeight <= 0 or not range or range <= 0 then return nil end
    viewHeight = viewHeight and viewHeight > 0 and viewHeight or trackHeight
    local height = Clamp(trackHeight * viewHeight / (viewHeight + range), math.min(MIN_THUMB_HEIGHT, trackHeight), trackHeight)
    local ratio = Clamp((scroll or 0) / range, 0, 1)
    return height, (trackHeight - height) * ratio
end

-- The scroll value that puts the thumb's top offset below the track's top.
function ScrollBar.GetScroll(trackHeight, thumbHeight, range, offset)
    local travel = trackHeight - thumbHeight
    if travel <= 0 or not range or range <= 0 then return 0 end
    return range * Clamp(offset, 0, travel) / travel
end

-- context.Parent holds the bar, context.ScrollFrame is the list it scrolls,
-- and context.Offset is where the bar's middle sits right of the list.
-- context.Inset keeps the bar clear of the header line and the frame's foot.
function ScrollBar.Create(context)
    context = context or {}
    local parent = context.Parent
    local scrollFrame = context.ScrollFrame
    local offset = context.Offset or 7.5
    local inset = context.Inset or 0

    local bar = CreateFrame("Frame", nil, parent)
    bar:SetWidth(HIT_WIDTH)
    bar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", offset - HIT_WIDTH / 2, -inset)
    bar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", offset - HIT_WIDTH / 2, inset)
    bar:SetFrameLevel((parent:GetFrameLevel() or 0) + 10)
    bar:EnableMouse(true)
    if bar.EnableMouseWheel then bar:EnableMouseWheel(true) end

    local trackTop = bar:CreateTexture(nil, "ARTWORK")
    trackTop:SetWidth(1)
    trackTop:SetPoint("TOP", bar, "TOP", 0, 0)
    trackTop:SetPoint("BOTTOM", bar, "CENTER", 0, 0)
    trackTop:SetTexture(WHITE)
    trackTop:SetGradient("VERTICAL", CreateColor(1, 1, 1, TRACK_ALPHA), CreateColor(1, 1, 1, 0))

    local trackBottom = bar:CreateTexture(nil, "ARTWORK")
    trackBottom:SetWidth(1)
    trackBottom:SetPoint("TOP", bar, "CENTER", 0, 0)
    trackBottom:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
    trackBottom:SetTexture(WHITE)
    trackBottom:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, TRACK_ALPHA))

    -- The thumb: a plain middle between the top and bottom halves of a
    -- circle as wide as the thumb, which round its ends off.
    local thumb = CreateFrame("Frame", nil, bar)
    thumb:SetWidth(THUMB_WIDTH)
    thumb:Hide()

    local function ThumbPiece(texture, top, bottom)
        local piece = thumb:CreateTexture(nil, "OVERLAY")
        piece:SetTexture(texture)
        if top then piece:SetTexCoord(0, 1, top, bottom) end
        Unsnap(piece)
        return piece
    end

    local topCap = ThumbPiece(CIRCLE, 0, 0.5)
    topCap:SetPoint("TOPLEFT", thumb, "TOPLEFT", 0, 0)
    topCap:SetPoint("TOPRIGHT", thumb, "TOPRIGHT", 0, 0)
    topCap:SetHeight(THUMB_WIDTH / 2)

    local bottomCap = ThumbPiece(CIRCLE, 0.5, 1)
    bottomCap:SetPoint("BOTTOMLEFT", thumb, "BOTTOMLEFT", 0, 0)
    bottomCap:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", 0, 0)
    bottomCap:SetHeight(THUMB_WIDTH / 2)

    local middle = ThumbPiece(WHITE)
    middle:SetPoint("TOPLEFT", topCap, "BOTTOMLEFT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", bottomCap, "TOPRIGHT", 0, 0)

    local dragging = false
    local grab = 0
    local pressedArrow
    local arrows = {}

    -- =========================
    -- Hover growth
    -- =========================
    -- growth runs from 0 (at rest) to 1 (under the mouse) over GROW_TIME.
    local growth, growTarget = 0, 0
    local grower = CreateFrame("Frame", nil, bar)

    local function ApplyGrowth()
        local thumbWidth = THUMB_WIDTH + (THUMB_HOVER_WIDTH - THUMB_WIDTH) * growth
        thumb:SetWidth(thumbWidth)
        topCap:SetHeight(thumbWidth / 2)
        bottomCap:SetHeight(thumbWidth / 2)
        local arrowWidth = ARROW_WIDTH + (ARROW_HOVER_WIDTH - ARROW_WIDTH) * growth
        for _, arrow in ipairs(arrows) do
            arrow.icon:SetSize(arrowWidth, arrowWidth / 2)
        end
    end

    local function Grow(_, elapsed)
        local step = (elapsed or 0) / GROW_TIME
        if growth < growTarget then
            growth = math.min(growTarget, growth + step)
        else
            growth = math.max(growTarget, growth - step)
        end
        ApplyGrowth()
        if growth == growTarget then grower:SetScript("OnUpdate", nil) end
    end

    local function SetGrowTarget(target)
        growTarget = target
        if growth == growTarget then return end
        if bar:IsVisible() then
            grower:SetScript("OnUpdate", Grow)
        else
            growth = growTarget
            ApplyGrowth()
        end
    end

    local function UpdateLook()
        local hovered = bar:IsMouseOver()
        local thumbAlpha = REST_ALPHA
        if dragging then
            thumbAlpha = ACTIVE_ALPHA
        elseif hovered or pressedArrow then
            thumbAlpha = HOVER_ALPHA
        end
        thumb:SetAlpha(thumbAlpha)
        for _, arrow in ipairs(arrows) do
            local arrowAlpha = REST_ALPHA
            if pressedArrow == arrow or (arrow:IsShown() and arrow:IsMouseOver()) then
                arrowAlpha = ACTIVE_ALPHA
            elseif hovered or dragging then
                arrowAlpha = HOVER_ALPHA
            end
            arrow:SetAlpha(arrowAlpha)
        end
        SetGrowTarget((hovered or dragging or pressedArrow) and 1 or 0)
    end

    -- =========================
    -- Thumb
    -- =========================
    -- The thumb travels between the arrows. Returns its height and offset
    -- below the travel's top, the travel's height and the scroll range.
    local function Measure(rangeOverride)
        local range = rangeOverride or scrollFrame:GetVerticalScrollRange() or 0
        local trackHeight = (bar:GetHeight() or 0) - 2 * ARROW_SPACE
        local height, thumbOffset = ScrollBar.GetThumb(trackHeight, scrollFrame:GetHeight(), range,
            scrollFrame:GetVerticalScroll())
        return height, thumbOffset, trackHeight, range
    end

    local function Update(rangeOverride)
        local height, thumbOffset = Measure(rangeOverride)
        if not height then
            thumb:Hide()
            for _, arrow in ipairs(arrows) do arrow:Hide() end
            return
        end
        thumb:SetHeight(height)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", bar, "TOP", 0, -(ARROW_SPACE + thumbOffset))
        thumb:Show()
        for _, arrow in ipairs(arrows) do arrow:Show() end
        UpdateLook()
    end

    -- How far below the travel's top the cursor is, in the bar's units.
    local function CursorOffset()
        local _, y = GetCursorPosition()
        local scale = bar:GetEffectiveScale()
        local top = bar:GetTop()
        if not y or not scale or scale <= 0 or not top then return nil end
        return top - y / scale - ARROW_SPACE
    end

    local function StopDrag()
        if not dragging then return end
        dragging = false
        bar:SetScript("OnUpdate", nil)
        UpdateLook()
    end

    local function Drag()
        if not IsMouseButtonDown("LeftButton") then
            StopDrag()
            return
        end
        local cursor = CursorOffset()
        local height, _, trackHeight, range = Measure()
        if not cursor or not height then return end
        scrollFrame:SetVerticalScroll(ScrollBar.GetScroll(trackHeight, height, range, cursor - grab))
    end

    local function Wheel(_, delta)
        local wheel = scrollFrame:GetScript("OnMouseWheel")
        if wheel then wheel(scrollFrame, delta) end
    end

    bar:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local cursor = CursorOffset()
        local height, thumbOffset = Measure()
        if not cursor or not height then return end
        -- Holding the thumb keeps it where it was grabbed; anywhere else on
        -- the bar brings its middle to the cursor.
        if cursor >= thumbOffset and cursor <= thumbOffset + height then
            grab = cursor - thumbOffset
        else
            grab = height / 2
        end
        dragging = true
        UpdateLook()
        bar:SetScript("OnUpdate", Drag)
        Drag()
    end)
    bar:SetScript("OnMouseUp", StopDrag)
    bar:SetScript("OnEnter", UpdateLook)
    bar:SetScript("OnLeave", UpdateLook)
    bar:SetScript("OnMouseWheel", Wheel)
    bar:SetScript("OnShow", function() Update() end)
    bar:SetScript("OnSizeChanged", function() Update() end)

    -- =========================
    -- Arrows
    -- =========================
    -- direction 1 is the top arrow, which scrolls up one wheel step; -1 the
    -- bottom one. Held down, it steps again after a moment and keeps going.
    local function CreateArrow(direction)
        local edge = direction > 0 and "TOP" or "BOTTOM"
        local arrow = CreateFrame("Frame", nil, bar)
        arrow:SetSize(HIT_WIDTH, ARROW_SPACE)
        arrow:SetPoint(edge, bar, edge, 0, 0)
        arrow:EnableMouse(true)
        if arrow.EnableMouseWheel then arrow:EnableMouseWheel(true) end
        arrow:Hide()

        local icon = arrow:CreateTexture(nil, "OVERLAY")
        icon:SetTexture(ARROW)
        if direction < 0 then icon:SetTexCoord(0, 1, 1, 0) end
        icon:SetPoint("CENTER", arrow, "CENTER", 0, 0)
        icon:SetSize(ARROW_WIDTH, ARROW_WIDTH / 2)
        Unsnap(icon)
        arrow.icon = icon

        local untilNextStep = 0

        local function StopStepping()
            if pressedArrow ~= arrow then return end
            pressedArrow = nil
            arrow:SetScript("OnUpdate", nil)
            UpdateLook()
        end

        local function KeepStepping(_, elapsed)
            if not IsMouseButtonDown("LeftButton") then
                StopStepping()
                return
            end
            untilNextStep = untilNextStep - (elapsed or 0)
            if untilNextStep <= 0 then
                Wheel(nil, direction)
                untilNextStep = STEP_REPEAT_INTERVAL
            end
        end

        arrow:SetScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" then return end
            pressedArrow = arrow
            Wheel(nil, direction)
            untilNextStep = STEP_REPEAT_DELAY
            arrow:SetScript("OnUpdate", KeepStepping)
            UpdateLook()
        end)
        arrow:SetScript("OnMouseUp", StopStepping)
        arrow:SetScript("OnHide", StopStepping)
        arrow:SetScript("OnEnter", UpdateLook)
        arrow:SetScript("OnLeave", UpdateLook)
        arrow:SetScript("OnMouseWheel", Wheel)

        arrows[#arrows + 1] = arrow
        return arrow
    end

    local upArrow = CreateArrow(1)
    local downArrow = CreateArrow(-1)

    -- Closing the settings ends any drag or press and puts the bar at rest.
    bar:SetScript("OnHide", function()
        StopDrag()
        growth, growTarget = 0, 0
        grower:SetScript("OnUpdate", nil)
        ApplyGrowth()
    end)

    scrollFrame:HookScript("OnVerticalScroll", function() Update() end)
    scrollFrame:HookScript("OnScrollRangeChanged", function(_, _, yRange) Update(yRange) end)
    scrollFrame:HookScript("OnSizeChanged", function() Update() end)

    Update()

    return {
        Frame = bar,
        Thumb = thumb,
        UpArrow = upArrow,
        DownArrow = downArrow,
        Update = Update,
    }
end
