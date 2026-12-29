--!nonstrict

-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.

local utility = script.Parent.Parent.utility
local events = require(utility.valueEvents)
local lifecycle = require(script.Parent.element)

local Custom = {}
Custom.__index = Custom
Custom.__type = "Custom"

local function finitePositive(v)
    return type(v)=="number" and v==v and math.abs(v)<math.huge and v>0
end

function Custom:_applyRequestedSize()
    if self._destroyed or not self.main or not self.main.Parent then return end
    local width=self._requestedWidth
    local height=self._requestedHeight
    local host=self.tab.tabPage
    local available=if host:IsA("ScrollingFrame") then host.AbsoluteWindowSize.X else host.AbsoluteSize.X
    local size=if width and available>1 then UDim2.fromOffset(math.min(width,math.max(1,available-20)),height) else UDim2.new(1,-20,0,height)
    if self.main.Size~=size then self.main.Size=size end
end

function Custom:SetSize(width,height)
    if self._destroyed or self.window.unloaded then return false end
    if (width~=nil and not finitePositive(width)) or (height~=nil and not finitePositive(height)) then return false end
    self._requestedWidth=if width then math.clamp(width,100,1600) else nil
    self._requestedHeight=if height then math.clamp(height,40,1000) else self._defaultHeight
    if self._requestedWidth and not self._sizeConnection then
        local host=self.tab.tabPage
        self._sizeConnection=self.window:ConnectFor(self,host:GetPropertyChangedSignal(if host:IsA("ScrollingFrame") then "AbsoluteWindowSize" else "AbsoluteSize"),function()self:_applyRequestedSize()end)
    end
    self:_applyRequestedSize()
    return true
end

function Custom:SetHeight(height) return self:SetSize(self._requestedWidth,height) end
function Custom:SetWidth(width) return self:SetSize(width,self._requestedHeight) end
function Custom:GetSize() return if self.main and not self._destroyed then self.main.AbsoluteSize else Vector2.new(0,0) end


-- The frame belongs to the tab. The renderer owns its contents and may return
-- a cleanup function for resources outside that subtree.
function Custom.new(tab, props)
    assert(type(props.render) == "function", "Custom.render is required")
    local valueType = type(props.value)
    assert(
        valueType == "boolean" or valueType == "number" or valueType == "string",
        "Expected a boolean, number or string"
    )
    local self = setmetatable({
        tab = tab,
        window = tab.window,
        name = props.name or "Custom",
        flag = props.flag,
        forgetState = props.forgetState or tab.forgetState,
        value = props.value,
        callback = props.callback,
        update = props.update,
        _customShown = not tab.window.hidden and (not tab.window._revealing or tab.window._customContentReady == true),
        _defaultHeight=if finitePositive(props.height) then math.clamp(props.height,40,1000) else 40,
    }, Custom)
    self.main = self.window:Create("Frame", {
        Name = self.name,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -20, 0, self._defaultHeight),
        Visible = self._customShown,
        Parent = tab.tabPage,
    })
    self._requestedHeight=self._defaultHeight
    if finitePositive(props.width) then self:SetSize(props.width,self._defaultHeight) end
    local ok, err = pcall(function()
        local cleanup = props.render(self.main, self, self.window.theme)
        assert(cleanup == nil or type(cleanup) == "function", "Expected a cleanup function or nil")
        self._cleanup = cleanup
        self:_refreshTheme()
    end)
    if not ok then
        lifecycle.teardown(self.window, { self })
        self.window:DestroySubtree(self.main)
        error(err, 2)
    end
    self.window:_registerControl(self)
    return self
end

function Custom:Connect(signal, callback)
    return self.window:ConnectFor(self, signal, function(...)
        if not self.locked and not self.tab.locked and not self._destroyed then
            callback(...)
        end
    end)
end

function Custom:_refreshTheme()
    if self.update then
        self.update(self.main, self.value, self.window.theme)
    end
end

function Custom:Set(value, silent)
    if self._destroyed or type(value) ~= type(self.value) or value == self.value then
        return
    end
    self.value = value
    self:_refreshTheme()
    events.changed(self, silent)
    if not silent and self.callback then
        self.window:_runGuarded(self, self.callback, value)
    end
    if not silent then
        self.window:_persist(self)
    end
end

function Custom:_setShown(shown)
    shown = shown and (not self.window._revealing or self.window._customContentReady == true)
    self._customShown = shown
    self.main.Visible = shown and self._effectiveVisible ~= false
end

require(utility.lockable)(Custom)
require(utility.moveable)(Custom)
return Custom
