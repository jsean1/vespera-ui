--!nonstrict

-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.

local Slider = {}
Slider.__index = Slider
Slider.__type = "Slider"

-- Utility
local utility = script.Parent.Parent.utility
local valueEvents = require(utility.valueEvents)

-- Variables
local variables = require(utility.variables)
local pointerDrag = require(utility.pointerDrag)
local functions = require(utility.functions)
local odometer = require(utility.odometer)
local moveable = require(utility.moveable)
local lockable = require(utility.lockable)
local locale = require(utility.locale)
local hapticEngine = require(utility.HapticEngine)

-- Decimal places implied by an increment (0.1 -> 1, 0.25 -> 2, 1 -> 0). Used so
-- the readout formats mid-roll floats to the same precision as landed values.
-- Checks against the nearest whole number at each scale so float error can't
-- inflate the count (0.07 * 10 is 0.7000000000000001, still 2 decimals).
local function decimalsOf(step)
    local decimals = 0
    while decimals < 6 do
        local scaled = step * 10 ^ decimals
        if math.abs(scaled - math.round(scaled)) < 1e-9 then
            break
        end
        decimals += 1
    end
    return decimals
end

-- snap onto the increment grid anchored at range[1], so both endpoints stay reachable
-- (a zero-anchored grid cant express range = {0.5, 2.5} with increment 1)
local function snapTo(range, increment, value)
    local snapped = range[1] + math.round((value - range[1]) / increment) * increment
    return math.clamp(snapped, range[1], range[2])
end

local function finite(v) return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function choicesOf(input)
 if input==nil then return nil,nil end
 assert(type(input)=="table" and #input>=2 and #input<=64,"values must contain 2–64 unique strings")
 local choices,index={},{};local count=0
 for k in pairs(input) do assert(type(k)=="number" and k%1==0 and k>=1 and k<=#input,"values must be dense");count+=1 end
 assert(count==#input,"values must be dense")
 for i,v in ipairs(input) do assert(type(v)=="string" and v~="" and #v<=128 and utf8.len(v) and not index[v],"values must be unique strings");choices[i]=v;index[v]=i end
 return choices,index
end
local function stopsOf(input)
 if input==nil then return nil end
 if typeof(input)=="ColorSequence" then
  local a={};for _,k in ipairs(input.Keypoints) do a[#a+1]={at=k.Time,color=k.Value} end;return a
 end
 assert(type(input)=="table" and #input>=2 and #input<=18,"colorStops must contain 2–18 stops")
 local a={};local count=0
 for k in pairs(input) do assert(type(k)=="number" and k%1==0 and k>=1 and k<=#input,"colorStops must be dense");count+=1 end
 assert(count==#input,"colorStops must be dense")
 for i,v in ipairs(input) do
  assert(type(v)=="table" and finite(v.at) and v.at>=0 and v.at<=1 and typeof(v.color)=="Color3","Expected {at=0..1,color=Color3}")
  assert(i==1 or v.at>a[i-1].at,"colorStops must be strictly increasing")
  a[i]={at=v.at,color=v.color}
 end
 assert(a[1].at==0 and a[#a].at==1,"colorStops require endpoints 0 and 1")
 return a
end
local function tintAt(stops,t)
 for i=2,#stops do local a,b=stops[i-1],stops[i];if t<=b.at then return a.color:Lerp(b.color,math.clamp((t-a.at)/(b.at-a.at),0,1)) end end
 return stops[#stops].color
end
local tweenInfo = TweenInfo.new(0.45, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local heldInfo = TweenInfo.new(0.3, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local followInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

-- Below this element width we reflow to the stacked layout (title/value on top, full-width
-- track under it) so the slider stays usable in a narrow column or small window instead of
-- overlapping. Sits well below a full-width slider (~435) - including the slightly narrower
-- width it has before the window's intro grow finishes - and well above a grid column (~180),
-- so those two cases land cleanly on either side and open/close transients never straddle it.
local narrowWidth = 300

-- The pill's two sizes: at rest, and while it's held. Where the pill sits depends on how wide it
-- currently is, so the sizes live next to the geometry that reads them.
local handleRest = Vector2.new(35, 20)
local handleHeld = Vector2.new(41, 22)

-- Native fill remains value-proportional. The thumb center uses a separate inset travel
-- so its white pill stays horizontally within the track at both endpoints.
local function fillSize(ratio: number): UDim2
    return UDim2.new(ratio, 0, 1, 0)
end

local function ratioFromPointer(x: number, left: number, travel: number): number
    return math.clamp((x - left) / travel, 0, 1)
end

function Slider.new(tab, properties)
    properties = if typeof(properties) == "table" then properties else {}

    local self = setmetatable({
        tab = assert(tab, "Missing argument #1 (Tab expected)"),
        window = tab.window,
        name = properties.name or properties.Name or "Slider",
        icon = properties.icon or properties.Icon,
        description = properties.description or properties.Description,
        forgetState = properties.forgetState or properties.ForgetState or tab.forgetState,

        range = properties.range or properties.Range or { 0, 100 },
        increment = properties.increment or properties.Increment or 1,
        suffix = properties.suffix or properties.Suffix or "",

        callback = properties.callback or properties.Callback or function() end,

        dragging = false,
        minimal = properties.minimal or properties.Minimal or false, -- track only, no name/value

        -- Where the pill is headed, which is where it already sits outside a drag
        _handleWidth = handleRest.X,
    }, Slider)

    self._choices,self._choiceIndex=choicesOf(properties.values or properties.Values)
    self._colorStops=stopsOf(properties.colorStops or properties.ColorStops or properties.colorSequence)
    self._numericInput=(properties.numericInput==true or properties.NumericInput==true) and not self._choices and not self.minimal
    if self._choices then self.range={1,#self._choices};self.increment=1 end
    -- catch a malformed range up front, before the clamp/snap math throws something cryptic
    assert(
        typeof(self.range)=="table" and finite(self.range[1]) and finite(self.range[2]),
        "A slider range needs two numbers, like { 0, 100 }."
    )

    -- keep range ascending and increment positive so the clamp/snap math stays sane
    if self.range[1] > self.range[2] then
        self.range = { self.range[2], self.range[1] }
    end
    if not finite(self.increment) or self.increment <= 0 then
        self.increment = 1
    end

    self.value = if (properties.value or properties.Value) ~= nil
        then (properties.value or properties.Value)
        elseif (properties.currentValue or properties.CurrentValue) ~= nil then (
            properties.currentValue or properties.CurrentValue
        )
        else self.range[1]

    -- snap + clamp the starting value the same way Set does, so the stored value
    -- and the bar never disagree (and a bad initial value can't be saved)
    if self._choices then
        self._index=self._choiceIndex[self.value] or 1;self.value=self._choices[self._index]
    else
        if not finite(self.value) then self.value=self.range[1] end
        self.value=snapTo(self.range,self.increment,self.value)
    end

    self._decimals = decimalsOf(self.increment)

    self.flag = properties.flag
        or properties.Flag
        or (not self.forgetState and functions.deriveFlagFromName(self.name) or nil)
    self.window:_registerControl(self)

    self.main = self.window:Create("Frame", {
        Size = UDim2.new(1, -20, 0, 65),
        BorderSizePixel = 0,
        Name = self.name,
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),

        BackgroundTransparency = 1,

        Parent = self.tab.tabPage,
    }, { BackgroundTransparency = "ElementTransparency" })

    self.stroke = self.window:StyleElementBody(self.main)
    self._lastValue = self:_numberValue()

    -- minimal is just the track (built below); skip the whole title/value block
    if not self.minimal then
        self:_buildLabel()
    end

    -- Right: the track
    self.track = self.window:Create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -15, 0.5, 0),
        Size = UDim2.fromOffset(222, 14),
        BorderSizePixel = 0,
        BackgroundTransparency = 1, -- In = 0

        Parent = self.main,
    }, { BackgroundColor3 = "SliderBackground" })

    self.window:Create("UICorner", {
        CornerRadius = UDim.new(0, 13),

        Parent = self.track,
    })

    self.progress = self.window:Create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        ZIndex = 2,
        BackgroundTransparency = 1, -- In = 0

        Parent = self.track,
    })

    self.window:Create("UICorner", {
        CornerRadius = UDim.new(0, 13),

        Parent = self.progress,
    })

    self.progressGradient=self.window:Create("UIGradient", {
        Offset = Vector2.new(0, 0.5),
        Rotation = 2,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.85),
            NumberSequenceKeypoint.new(1, 0),
        }),

        Parent = self.progress,
    }, { Color = { "SliderProgress", functions.toColorSequence } })

    -- Green glow behind the filled progress (revealed on show)
    self.progressGlow = self.window:CreateGlow(self.progress, "AccentColor", 20, 1)
    if self._colorStops then
        self.window.themeProperties[self.progressGradient]=nil
        self.window.themeProperties[self.progressGlow]=nil
    end

    -- Handle blob: solid white at rest, ghosts + grows a stroke while held
    self.handle = self.window:Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), -- set from clamped travel after layout
        Size = UDim2.fromOffset(handleRest.X, handleRest.Y),
        BorderSizePixel = 0,
        ZIndex = 50,
        BackgroundTransparency = 1, -- In = 0

        Parent = self.track,
    }, { BackgroundColor3 = "SliderHandle" })

    self.window:Create("UICorner", {
        CornerRadius = UDim.new(1, 0),

        Parent = self.handle,
    })

    -- White glow behind the drag handle (revealed on show)
    self.handleGlow = self.window:CreateGlow(self.handle, Color3.fromRGB(255, 255, 255), 10, 1)

    self.handleStroke = self.window:Create("UIStroke", {
        Transparency = 1, -- 0.6 while held

        Parent = self.handle,
    }, { Color = "SliderStroke" })

    self.interact = self.window:Create("TextButton", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Text = "",
        TextTransparency = 1,
        ZIndex = 10,

        Parent = self.track,
    })

    -- Subtle hover on the slider track itself, not the whole element row
    self.window:ConnectFor(self, self.main.MouseEnter, function()
        if not self.window:_interactive() then
            return -- window still revealing/hiding: dont light up mid-animation
        end
        variables.tweenService
            :Create(self.track, tweenInfo, { BackgroundColor3 = self.window.theme.SliderBackgroundHover })
            :Play()
    end)

    self.window:ConnectFor(self, self.main.MouseLeave, function()
        variables.tweenService
            :Create(self.track, tweenInfo, { BackgroundColor3 = self.window.theme.SliderBackground })
            :Play()
    end)

    self.window:ConnectFor(self, self.interact.InputBegan, function(input)
        if self.dragging or (self._numericInput and self.valueLabel and self.valueLabel:IsFocused()) then
            return
        end
        if
            input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
        then
            hapticEngine.click()
            self.dragging = true
            self:_setHeld(true)
            pointerDrag(self, input, Slider._updateFromPointer)
        end
    end)

    if self.description and not self.minimal then
        self.descriptor = require(script.Parent.descriptor).new(self.tab, { description = self.description })
    end

    -- pick wide vs stacked from the real width, and keep it in sync if that width changes
    -- (column resolves its size a frame after we build, and windows can be small)
    self.window:ConnectFor(self, self.main:GetPropertyChangedSignal("AbsoluteSize"), function()
        -- Ignore the transient widths the window sweeps through as it collapses/grows on
        -- hide/show/minimise, so the slider just keeps the mode it settled on while visible.
        -- The one time we DO want a hidden-window reflow is the initial layout pass before the
        -- first open (the element sizes to its real/column width while the window's still
        -- hidden) - so only block hidden reflows once the window has been shown at least once.
        if self.window.animating or (self.window.hidden and self.window.hasShownOnce) then
            return
        end
        self:_applyLayout()
    end)
    self.window:ConnectFor(self,self.track:GetPropertyChangedSignal("AbsoluteSize"),function()
        if not self._destroyed then self:_fitPill();self:_renderProgress() end
    end)
    self:_applyLayout()

    if self.minimal then
        -- bare: no title/value, keep the compact 41px height so it lines up with
        -- buttons/toggles/stats, and let the track fill the bar
        self.main.Size = UDim2.new(1, -20, 0, 41)
        self.track.AnchorPoint = Vector2.new(0.5, 0.5)
        self.track.Position = UDim2.new(0.5, 0, 0.5, 0)
        self.track.Size = UDim2.new(1, -30, 0, 14)
    end

    self:_fitPill();self:_renderProgress()

    return self
end

-- The title + value block: the left column in the wide layout, the top row in the narrow
-- one. A minimal slider skips this entirely and shows only the track.
function Slider:_buildLabel()
    -- Left: title (+ icon) stacked over the value
    self.container = self.window:Create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 20, 0.5, 0),
        Size = UDim2.fromOffset(170, 33),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 5,

        Parent = self.main,
    })

    self.containerLayout = self.window:Create("UIListLayout", {
        Padding = UDim.new(0, 2),
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,

        Parent = self.container,
    })

    self.titleContainer = self.window:Create("Frame", {
        Size = UDim2.new(1, 0, 0, 16),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 5,

        Parent = self.container,
    })

    self.window:Create("UIListLayout", {
        Padding = UDim.new(0, 5),
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,

        Parent = self.titleContainer,
    })

    -- narrow layout puts title + value on one row; this fills the title so the value
    -- gets pushed to the right. wide layout sets it back to None (title over value).
    self.titleFlex = self.window:Create("UIFlexItem", {
        FlexMode = Enum.UIFlexMode.None,
        Parent = self.titleContainer,
    })

    if self.icon then
        self.iconLabel = self.window:Create("ImageLabel", {
            Image = self.icon,
            Size = UDim2.fromOffset(16, 16),
            BorderSizePixel = 0,
            BackgroundTransparency = 1,
            ZIndex = 5,

            -- Animation
            ImageTransparency = 1, -- In = 0

            Parent = self.titleContainer,
        }, { ImageColor3 = "ContentColor" })
    end

    self.title = self.window:Create("TextLabel", {
        Text = locale.t(self.name),
        Size = UDim2.new(1, 0, 0, 16),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        TextSize = 16,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, -- ellipsize instead of wrapping when the column's tight
        RichText = true,
        LayoutOrder = 1,
        ZIndex = 5,

        -- Animation
        TextTransparency = 1, -- In = 0

        Parent = self.titleContainer,
    }, { TextColor3 = "ContentColor", FontFace = "Font" })

    -- shrink to share the title row with the icon when space is tight
    self.window:Create("UIFlexItem", {
        FlexMode = Enum.UIFlexMode.Shrink,
        Parent = self.title,
    })

    -- Odometer readout: host frame in place of the old label; the odometer lays
    -- its per-digit reels out inside it, left-aligned under the title.
    self.valueHost = self.window:Create("Frame", {
        Size = UDim2.new(1, 0, 0, 16),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 6,
        LayoutOrder = 1, -- sits under the title (wide) / right of it (narrow)

        Parent = self.container,
    })

    if self._choices or self._numericInput then
        self.valueLabel=self.window:Create(if self._numericInput then "TextBox" else "TextLabel",{
            Size=UDim2.new(1,0,1,0),Text=self:_format(self.value),BackgroundTransparency=1,BorderSizePixel=0,
            TextSize=15,TextXAlignment=Enum.TextXAlignment.Left,TextTransparency=1,ZIndex=12,Parent=self.valueHost,
        },{TextColor3="ContentColor",FontFace="Font"})
        if self._numericInput then
            self.valueLabel.ClearTextOnFocus=false
            self.window:ConnectFor(self,self.valueLabel.Focused,function()self.valueLabel.Text=self:_format(self.value,true)end)
            self.window:ConnectFor(self,self.valueLabel.FocusLost,function(enter)
                local v=tonumber(self.valueLabel.Text)
                if enter and finite(v) and not self.window.hidden and not self.locked and not self.tab.locked and not self._destroyed then
                    self:Set(v)
                end
                if not self._destroyed then self.valueLabel.Text=self:_format(self.value) end
            end)
        else self.valueLabel.TextTruncate=Enum.TextTruncate.AtEnd end
        return
    end
    self.valueOdo = odometer.new(self.window, self.valueHost, {
        textSize = 15,
        alignment = Enum.HorizontalAlignment.Left,
        transparency = 1, -- revealed to 0.3 on show
        duration = 0.28, -- snappy roll on :Set; drag snaps instead (stays glued to the handle)
    })
    self.valueOdo:snap(self:_format(self.value))
end

-- Set the element height, keeping the width alone when a horizontal group owns it
-- (_widthManaged): there the stack freezes us to _minWidth and wraps, so we must not
-- stomp the X it set. Standalone we take the usual full width.
function Slider:_setMainHeight(height)
    if self._widthManaged then
        self.main.Size = UDim2.new(self.main.Size.X.Scale, self.main.Size.X.Offset, 0, height)
    else
        self.main.Size = UDim2.new(1, -20, 0, height)
    end
end

-- wide: title over value on the left, fixed track on the right.
-- narrow: title + value share the top row (value pushed right), full-width track below.
-- Chosen from the slider's real width, so a slider in a narrow column (a grid) stacks while a
-- full-width one stays wide. The AbsoluteSize handler that calls this ignores the transient
-- widths the window sweeps through as it opens/closes, so this only ever runs on a settled
-- width (see the guard where it's connected).
function Slider:_applyLayout()
    if self.minimal then
        return -- bare mode has a fixed slim layout, nothing to reflow
    end
    local width = self.main.AbsoluteSize.X
    local mode = if width > 0 and width < narrowWidth then "narrow" else "wide"
    if self._layoutMode == mode then
        return
    end
    self._layoutMode = mode

    if mode == "narrow" then
        self:_setMainHeight(70)

        self.container.AnchorPoint = Vector2.new(0, 0)
        self.container.Position = UDim2.new(0, 20, 0, 14)
        self.container.Size = UDim2.new(1, -40, 0, 16)
        self.containerLayout.FillDirection = Enum.FillDirection.Horizontal
        self.titleFlex.FlexMode = Enum.UIFlexMode.Fill -- title grows, value hugs the right
        if self.valueLabel then
            self.valueHost.AutomaticSize=Enum.AutomaticSize.None
            local width=functions.textWidth(self.window.theme.Font,15,self:_format(self.value))
            if self._choices then for _,choice in ipairs(self._choices) do width=math.max(width,functions.textWidth(self.window.theme.Font,15,choice)) end end
            self.valueHost.Size=UDim2.fromOffset(math.clamp(width+12,42,90),16)
        else self.valueHost.AutomaticSize=Enum.AutomaticSize.X;self.valueHost.Size=UDim2.new(0,0,0,16) end

        self.track.AnchorPoint = Vector2.new(0.5, 1)
        self.track.Position = UDim2.new(0.5, 0, 1, -14)
        self.track.Size = UDim2.new(1, -30, 0, 14)
    else
        self:_setMainHeight(65)

        self.container.AnchorPoint = Vector2.new(0, 0.5)
        self.container.Position = UDim2.new(0, 20, 0.5, 0)
        self.container.Size = UDim2.new(0, 170, 0, 33)
        self.containerLayout.FillDirection = Enum.FillDirection.Vertical
        self.titleFlex.FlexMode = Enum.UIFlexMode.None
        self.valueHost.AutomaticSize = Enum.AutomaticSize.None
        self.valueHost.Size = UDim2.new(1, 0, 0, 16)

        self.track.AnchorPoint = Vector2.new(1, 0.5)
        self.track.Position = UDim2.new(1, -15, 0.5, 0)
        self.track.Size = UDim2.new(0, 222, 0, 14)
    end
end

function Slider:_numberValue() return if self._choices then self._index else self.value end
function Slider:_format(value,plain)
    if self._choices then return value end
    local text = string.format("%." .. self._decimals .. "f", value)
    if not plain and self.suffix ~= "" then
        return text .. " " .. self.suffix
    end
    return text
end

-- Use the larger live/target width during a native held tween so neither edge crosses.
function Slider:_pillTravel()
    local width=math.max(0,self.track.AbsoluteSize.X)
    local live=self.handle.AbsoluteSize.X
    local effective=math.min(width,math.max(self._handleWidth or handleRest.X,live))
    local inset=math.min(width/2,math.ceil(effective/2))
    return math.max(0,width-2*inset),inset,width
end

function Slider:_fitPill()
    local width=math.max(0,self.track.AbsoluteSize.X)
    local target=if self.dragging then handleHeld else handleRest
    self._handleWidth=math.min(target.X,math.max(1,math.floor(width)))
    if self._heldTween then self._heldTween:Cancel();self._heldTween:Destroy();self._heldTween=nil end
    self.handle.Size=UDim2.fromOffset(self._handleWidth,target.Y)
end

function Slider:_renderProgress(info)
    if self._fillTween then self._fillTween:Cancel();self._fillTween:Destroy();self._fillTween=nil end
    if self._positionTween then self._positionTween:Cancel();self._positionTween:Destroy();self._positionTween=nil end
    local span=self.range[2]-self.range[1]
    local ratio=if span~=0 then math.clamp((self:_numberValue()-self.range[1])/span,0,1) else 0
    if self._colorStops then
        local stops=self._colorStops;local endpoint=tintAt(stops,ratio)
        local keypoints={ColorSequenceKeypoint.new(0,stops[1].color)}
        if ratio>0 then for _,stop in ipairs(stops) do if stop.at>0 and stop.at<ratio then keypoints[#keypoints+1]=ColorSequenceKeypoint.new(stop.at/ratio,stop.color) end end end
        keypoints[#keypoints+1]=ColorSequenceKeypoint.new(1,endpoint)
        self.progressGradient.Color=ColorSequence.new(keypoints);self.progressGlow.Color=endpoint
    end
    local travel,inset,width=self:_pillTravel()
    local position=if width>0 then UDim2.new(0,math.floor(inset+ratio*travel+.5),.5,0) else UDim2.fromScale(.5,.5)
    local size=fillSize(ratio)
    if info then
        self._fillTween=variables.tweenService:Create(self.progress,info,{Size=size});self._fillTween:Play()
        self._positionTween=variables.tweenService:Create(self.handle,info,{Position=position});self._positionTween:Play()
    else self.progress.Size=size;self.handle.Position=position end
end

function Slider:_updateFromPointer(touchPosition)
    local travel,inset = self:_pillTravel()
    if travel <= 0 then
        return
    end

    local position = touchPosition or variables.userInputService:GetMouseLocation()
    local ratio = ratioFromPointer(position.X, self.track.AbsolutePosition.X+inset, travel)
    local value = snapTo(self.range, self.increment, self.range[1] + ratio * (self.range[2] - self.range[1]))

    if value ~= self:_numberValue() then
        if self._choices then self._index=value;self.value=self._choices[value] else self.value=value end
        if self.valueLabel and (not self._numericInput or not self.valueLabel:IsFocused()) then self.valueLabel.Text=self:_format(self.value) end
        if self.valueOdo then
            self.valueOdo:snap(self:_format(self.value)) -- glued to the handle: no roll mid-drag
        end
        self._lastValue = value
        self:_renderProgress(followInfo)
        valueEvents.changed(self)
        self:_fireCallback(self.value)
    end
end

-- shared release path: InputEnded and window focus loss both land here
function Slider:_endDrag()
    if not self.dragging then
        return
    end
    self.dragging = false
    self:_setHeld(false)

    if self._dragConnection then
        self._dragConnection:Disconnect()
        self._dragConnection = nil
    end

    local span = self.range[2] - self.range[1]
    self.window:_siaUsed(self, "set", if span > 0 then (self:_numberValue() - self.range[1]) / span else 0)
    self.window:_persist(self)
end

-- Two tweens run over the pill during a drag: this one growing it, and the one _renderProgress
-- starts to follow the value. Roblox cancels an earlier tween when a later one takes the same
-- property, so if both wrote Position the first drag update would kill the grow halfway and leave
-- the pill at an in-between size. They're split by property instead: the held state owns Size and
-- the transparencies, _renderProgress owns Position and the fill. Handing the move over here keeps
-- that true while still putting the pill where its new width wants it.
function Slider:_setHeld(held)
    -- the press already fires with dragging true (the flag is set before the value lands), so
    -- only the release needs a call of its own: it's the one that says the gesture is over.
    -- _endDrag guards on self.dragging, so this can only follow a real drag.
    if not held then
        self:_fireCallback(self.value)
    end

    local target = if held then handleHeld else handleRest
    self._handleWidth=math.min(target.X,math.max(1,math.floor(self.track.AbsoluteSize.X)))
    if self._heldTween then self._heldTween:Cancel();self._heldTween:Destroy() end
    self._heldEpoch=(self._heldEpoch or 0)+1
    local epoch=self._heldEpoch
    self._heldTween=variables.tweenService:Create(self.handle,heldInfo,{
        Size=UDim2.fromOffset(self._handleWidth,target.Y),BackgroundTransparency=if held then .7 else 0,
    })
    self._heldTween:Play()
    variables.tweenService:Create(self.handleStroke, heldInfo, { Transparency = if held then 0.6 else 1 }):Play()
    self:_renderProgress(heldInfo)
    task.delay(heldInfo.Time+.02,function()
        if not self._destroyed and not self.window.unloaded and self._heldEpoch==epoch then self:_renderProgress(heldInfo) end
    end)
end

-- pcall + debounced error-flash via Window:_runGuarded (fires every drag frame). The second
-- argument says whether the handle is still down, so a callback can show a preview while the
-- value is moving and commit once it settles.
function Slider:_fireCallback(value)
    self.window:_runGuarded(self, self.callback, value, self.dragging == true)
end

function Slider:Set(value, skipCallback)
    if self._destroyed or self.window.unloaded then return false end
    if self._choices then
        if type(value)~="string" then return false end
        local i=self._choiceIndex[value];if not i then return false end
        self._index=i;self.value=self._choices[i];value=i
    else
        if not finite(value) then return false end
        value=snapTo(self.range,self.increment,value);self.value=value
    end
    if self.valueLabel and (not self._numericInput or not self.valueLabel:IsFocused()) then self.valueLabel.Text=self:_format(self.value) end
    if self.valueOdo then
        self.valueOdo:to(self:_format(self.value), value >= (self._lastValue or value))
    end
    self._lastValue = value
    self:_renderProgress(tweenInfo)

    valueEvents.changed(self, skipCallback)
    if not skipCallback then
        self:_fireCallback(self.value)
        self.window:_persist(self)
    end
    return true
end

-- glows delayed so they don't float in before the bar during the window-open fade
local sliderGlowReveal = TweenInfo.new(0.4, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out, 0, false, 0.35)

function Slider:_setShown(shown, animate)
    local w = self.window
    if shown then
        w:_revealCommon(self, animate)
        w:_reveal(self.track, { BackgroundTransparency = 0 }, animate)
        w:_reveal(self.progress, { BackgroundTransparency = 0 }, animate)
        w:_reveal(self.handle, { BackgroundTransparency = 0 }, animate)
        if self.valueOdo then
            self.valueOdo:reveal(0.3, animate)
        end
        if self.valueLabel then w:_reveal(self.valueLabel,{TextTransparency=.3},animate) end
        -- soften the accent bloom on light themes (AccentGlow) but never below the default 0.55
        w:_reveal(self.progressGlow, { Transparency = math.max(0.55, w.theme.AccentGlow) }, animate, sliderGlowReveal)
        w:_reveal(self.handleGlow, { Transparency = 0.8 }, animate, sliderGlowReveal)
    else
        w:_hideCommon(self, animate)
        w:_reveal(self.track, { BackgroundTransparency = 1 }, animate)
        w:_reveal(self.progress, { BackgroundTransparency = 1 }, animate)
        w:_reveal(self.handle, { BackgroundTransparency = 1 }, animate)
        if self.valueOdo then
            self.valueOdo:reveal(1, animate)
        end
        if self._numericInput and self.valueLabel:IsFocused() then self.valueLabel:ReleaseFocus(false) end
        if self.valueLabel then w:_reveal(self.valueLabel,{TextTransparency=1},animate) end
        w:_reveal(self.progressGlow, { Transparency = 1 }, animate, sliderGlowReveal)
        w:_reveal(self.handleGlow, { Transparency = 1 }, animate, sliderGlowReveal)
    end
end

-- Re-apply the accent glow strength on a runtime ChangeTheme (fill/handle/track ride
-- themeProperties). Called on the visible tab only.
function Slider:_refreshTheme()
    if self._colorStops then self:_renderProgress() end
    variables.tweenService
        :Create(
            self.progressGlow,
            TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { Transparency = math.max(0.55, self.window.theme.AccentGlow) }
        )
        :Play()
end

-- Room the slider needs in a row: its narrow layout puts title + value on the top row,
-- so that has to fit, and we floor it so the track underneath stays draggable.
function Slider:_minWidth()
    if self.minimal then
        return 100 -- a slim bar: side padding + a usable minimum track
    end
    local w = 40 -- container inset, 20 each side
    if self.icon then
        w += 22 -- 16 icon + 6 gap
    end
    -- measure what actually renders: the title shows the translated string
    w += functions.textWidth(self.window.theme.Font, 16, locale.resolve(self.name))
    w += 12 -- gap before the value
    local valueWidth=functions.textWidth(self.window.theme.Font,15,self:_format(self.value))
    if self._choices then for _,choice in ipairs(self._choices) do valueWidth=math.max(valueWidth,functions.textWidth(self.window.theme.Font,15,choice)) end end
    w += if self.valueLabel then math.clamp(valueWidth+12,42,90) else valueWidth
    return math.max(w, 160)
end

moveable(Slider)
lockable(Slider)

return Slider
