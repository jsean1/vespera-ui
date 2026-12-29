--!nonstrict

-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.

local Drag = {}
Drag.__index = Drag
Drag.__type = "Drag"

-- Utility
local utility = script.Parent.Parent.utility

-- Variables
local variables = require(utility.variables)
local constants = require(utility.constants)

function Drag.new(window, properties)
    properties = if typeof(properties) == "table" then properties else {}

    local self = setmetatable({
        window = assert(window, "Missing argument #1 (Window expected)"),
    }, Drag)

    -- Drag Point
    self.drag = self.window:Create("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(150, 20),
        AnchorPoint = Vector2.new(0.5, 0.5),
        -- hangs under the window's bottom edge; derived from the real size so it's right on the
        -- first open too (Show/minimise recompute the same way against self.size)
        Position = UDim2.new(0.5, 0, 0.5, self.window.size.Y.Offset / 2 + 15),
        ZIndex = constants.zIndex.drag,

        -- Animation
        Visible = false, -- In = true

        Parent = self.window.screenGui,
    })

    self.dragCosmetic = self.window:Create("Frame", {
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.3),
        ZIndex = constants.zIndex.drag,

        -- Animation
        BackgroundTransparency = 1, -- In = 0.7
        Size = UDim2.fromOffset(0, 4), -- In = 100, 4

        Parent = self.drag,
    })

    self.window:Create("UICorner", {
        CornerRadius = UDim.new(0, 20),

        Parent = self.dragCosmetic,
    })

    -- White glow behind the drag bar
    self.window:CreateGlow(self.dragCosmetic, Color3.fromRGB(255, 255, 255), 10, 0.5)

    self.dragInteract = self.window:Create("TextButton", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        TextTransparency = 1,
        ZIndex = constants.zIndex.drag,

        Parent = self.drag,
    })

    local dragging = nil
    local relative = nil
    local renderConnection,renderStep
    local function stopRender()
        if renderConnection then self.window:Disconnect(renderConnection);renderConnection=nil end
    end

    -- main.Position offsets live in a space shifted from AbsolutePosition by the gui inset,
    -- even though the ScreenGui ignores inset. so the drag target has to add the inset back
    -- or the window lands ~inset px too high (measured in play: without it, jumps up ~58px).
    local offset = Vector2.zero
    local screenGui = self.window.screenGui

    if screenGui and screenGui.IgnoreGuiInset then
        offset = variables.guiService:GetGuiInset()
    end

    local function pointerPosition()
        if dragging.UserInputType == Enum.UserInputType.Touch then
            local position = dragging.Position
            return Vector2.new(position.X, position.Y)
        end
        return variables.userInputService:GetMouseLocation()
    end

    -- main sits at the cursor target, the drag bar hangs under its bottom edge
    local function getTargets()
        local position = pointerPosition() + relative + offset
        local x, y = position.X, position.Y

        local safe=self.window:_safeCenter(Vector2.new(x,y),self.window.main.AbsoluteSize,not self.window.settings.keepOnScreen)
        x,y=safe.X,safe.Y

        local mainTarget = UDim2.fromOffset(x, y)
        local dragTarget = UDim2.fromOffset(x, y + (self.window.main.Size.Y.Offset / 2 + 15))
        return mainTarget, dragTarget
    end

    self.window:Connect(self.drag.MouseEnter, function()
        if not dragging and not self.window.hidden then
            self.window:_transition(
                self.dragCosmetic,
                TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
                { BackgroundTransparency = 0.5, Size = UDim2.new(0, 120, 0, 4) }
            )
        end
    end)

    self.window:Connect(self.drag.MouseLeave, function()
        if not dragging and not self.window.hidden then
            self.window:_transition(
                self.dragCosmetic,
                TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
                { BackgroundTransparency = 0.7, Size = UDim2.new(0, 100, 0, 4) }
            )
        end
    end)

    -- Letting go, however it happens: the button coming up, the client losing focus, or the
    -- window going away out from under the grab. Only settle the bar back into line when
    -- theres something to look at, otherwise theres a tween to fight.
    local function releaseDrag()
        if not dragging then
            stopRender()
            return
        end
        if not self.window:_interactive() then
            dragging = nil
            stopRender()
            if self.window._moving=="bar" then self.window._moving=nil end
            return
        end

        self.window:_transition(
            self.dragCosmetic,
            TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            { Size = UDim2.new(0, 100, 0, 4), BackgroundTransparency = 0.7 }
        )

        -- main lags while dragging, so settle both into line on release
        local settle = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
        local mainTarget, dragTarget = getTargets()
        dragging = nil
        stopRender()
        self.window._moving="barSettle"
        self.window:_transition(self.window.main, settle, { Position = mainTarget }, function()
            if self.window._moving=="barSettle" then self.window._moving=nil end
        end)
        self.window:_transition(self.drag, settle, { Position = dragTarget })
    end

    self.window:Connect(self.dragInteract.InputBegan, function(input, processed)
        if processed or dragging or self.window._searching or self.window._searchClosing or self.window._profileDetailOpen or self.window._workflowGesture or self.window._resizing or (self.window._moving and self.window._moving ~= "barSettle") then
            return
        end

        local inputType = input.UserInputType.Name
        if inputType == "MouseButton1" or inputType == "Touch" then
            -- a grab started mid-reveal would fight the tween thats still moving the window
            if not self.window:_interactive() then
                return
            end

            if self.window._infoManager then self.window._infoManager:Close(true) end
            dragging = input
            self.window._moving="bar"
            if not renderConnection then renderConnection=self.window:Connect(variables.runService.RenderStepped,renderStep) end

            -- refetch in case the inset changed (e.g. topbar toggled) since construction
            if screenGui and screenGui.IgnoreGuiInset then
                offset = variables.guiService:GetGuiInset()
            end

            relative = self.window.main.AbsolutePosition
                + self.window.main.AbsoluteSize * self.window.main.AnchorPoint
                - pointerPosition()
            if not self.window.hidden then
                self.window:_transition(
                    self.dragCosmetic,
                    TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
                    { Size = UDim2.new(0, 110, 0, 4), BackgroundTransparency = 0 }
                )
            end
        end
    end)

    self.window:Connect(variables.userInputService.InputEnded, function(input)
        if
            dragging
            and (
                input == dragging
                or (
                    dragging.UserInputType == Enum.UserInputType.MouseButton1
                    and input.UserInputType == Enum.UserInputType.MouseButton1
                )
            )
        then
            releaseDrag()
        end
    end)

    -- alt-tabbing with the button still down never delivers InputEnded, so without this the
    -- grab stays armed and the window snaps to the cursor the moment youre back
    self.window:Connect(variables.userInputService.WindowFocusReleased, releaseDrag)

    -- exponential smoothing per frame instead of a new tween each frame. constant is the
    -- fraction of the gap left after 1s, so smaller = snappier. main lags, the bar tracks tight
    local mainRemaining = 1e-7
    local barRemaining = 1e-60

    renderStep=function(dt)
        if not dragging then
            return
        end

        if
            dragging.UserInputState == Enum.UserInputState.Cancel
            or dragging.UserInputState == Enum.UserInputState.End
        then
            releaseDrag()
            return
        end

        -- hidden or mid-animation means the grab went stale under us, so drop it here rather
        -- than let it wake up later and yank the window to wherever the cursor drifted
        if not self.window:_interactive() then
            releaseDrag()
            return
        end

        local mainTarget, dragTarget = getTargets()

        if self.window.settings.reducedMotion then
            self.window.main.Position = mainTarget
            self.drag.Position = dragTarget
            return
        end

        local nextPosition=self.window.main.Position:Lerp(mainTarget,1-mainRemaining^dt)
        local screen=self.window.screenGui.AbsoluteSize
        local center=Vector2.new(nextPosition.X.Scale*screen.X+nextPosition.X.Offset,nextPosition.Y.Scale*screen.Y+nextPosition.Y.Offset)
        local safe=self.window:_safeCenter(center,self.window.main.AbsoluteSize,not self.window.settings.keepOnScreen)
        self.window.main.Position=UDim2.fromOffset(safe.X,safe.Y)
        self.drag.Position = self.drag.Position:Lerp(dragTarget, 1 - barRemaining ^ dt)
    end

    return self
end

return Drag
