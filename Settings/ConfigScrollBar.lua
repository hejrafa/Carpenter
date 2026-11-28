--[[ Carpenter - Config scroll bar ]]
-- The slim scroll bar between the settings list and the sidebar. Its track
-- is the line that divides them, brightest in the middle and fading at the
-- ends, and a thumb rides it whenever the list is taller than the window. Drag the thumb, or press anywhere on the bar to
-- bring the thumb there and keep dragging. The mouse wheel works over it too.
local _, ns = ...
ns.Private = ns.Private or {}

local ScrollBar = ns.Private.ConfigScrollBar or {}
ns.Private.ConfigScrollBar = ScrollBar

local WHITE = "Interface\\BUTTONS\\WHITE8X8"
local HIT_WIDTH = 9
local THUMB_WIDTH = 3
local MIN_THUMB_HEIGHT = 24
local TRACK_ALPHA = 0.1
local THUMB_ALPHA = 0.25
local THUMB_HOVER_ALPHA = 0.45
local THUMB_DRAG_ALPHA = 0.6

ScrollBar.MinThumbHeight = MIN_THUMB_HEIGHT

local function Clamp(value, minValue, maxValue)
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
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
-- context.Inset keeps the track clear of the header line and the frame's foot.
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

    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetWidth(THUMB_WIDTH)
    thumb:Hide()

    local dragging = false
    local grab = 0

    local function UpdateAlpha()
        local alpha = THUMB_ALPHA
        if dragging then
            alpha = THUMB_DRAG_ALPHA
        elseif bar:IsMouseOver() then
            alpha = THUMB_HOVER_ALPHA
        end
        thumb:SetVertexColor(1, 1, 1, alpha)
    end

    -- The thumb as things stand: height, offset, track height and range.
    local function Measure(rangeOverride)
        local range = rangeOverride or scrollFrame:GetVerticalScrollRange() or 0
        local trackHeight = bar:GetHeight() or 0
        local height, thumbOffset = ScrollBar.GetThumb(trackHeight, scrollFrame:GetHeight(), range,
            scrollFrame:GetVerticalScroll())
        return height, thumbOffset, trackHeight, range
    end

    local function Update(rangeOverride)
        local height, thumbOffset = Measure(rangeOverride)
        if not height then
            thumb:Hide()
            return
        end
        thumb:SetHeight(height)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", bar, "TOP", 0, -thumbOffset)
        UpdateAlpha()
        thumb:Show()
    end

    -- How far below the bar's top the cursor is, in the bar's units.
    local function CursorOffset()
        local _, y = GetCursorPosition()
        local scale = bar:GetEffectiveScale()
        local top = bar:GetTop()
        if not y or not scale or scale <= 0 or not top then return nil end
        return top - y / scale
    end

    local function StopDrag()
        if not dragging then return end
        dragging = false
        bar:SetScript("OnUpdate", nil)
        UpdateAlpha()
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
        UpdateAlpha()
        bar:SetScript("OnUpdate", Drag)
        Drag()
    end)
    bar:SetScript("OnMouseUp", StopDrag)
    bar:SetScript("OnHide", StopDrag)
    bar:SetScript("OnEnter", UpdateAlpha)
    bar:SetScript("OnLeave", UpdateAlpha)
    bar:SetScript("OnMouseWheel", function(_, delta)
        local wheel = scrollFrame:GetScript("OnMouseWheel")
        if wheel then wheel(scrollFrame, delta) end
    end)
    bar:SetScript("OnShow", function() Update() end)
    bar:SetScript("OnSizeChanged", function() Update() end)

    scrollFrame:HookScript("OnVerticalScroll", function() Update() end)
    scrollFrame:HookScript("OnScrollRangeChanged", function(_, _, yRange) Update(yRange) end)
    scrollFrame:HookScript("OnSizeChanged", function() Update() end)

    Update()

    return {
        Frame = bar,
        Thumb = thumb,
        Update = Update,
    }
end
