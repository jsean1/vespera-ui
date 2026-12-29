--!nonstrict
-- Copyright (c) 2026 Corridon Capital (Rayfield-compatible Studio addition).
-- This Source Code Form is subject to MPL-2.0: https://mozilla.org/MPL/2.0/
-- Local presentation only; native Toast visual/motion tokens, persistent caller state.
local Activity={};Activity.__index=Activity;Activity.__type="Activity"
local utility=script.Parent.Parent.utility
local constants=require(utility.constants)
local functions=require(utility.functions)
local pointer=require(utility.pointer)
local TS=game:GetService("TweenService")
local UIS=game:GetService("UserInputService")
local GROW=TweenInfo.new(.6,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
local FADE=TweenInfo.new(.4,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
local SHORT=TweenInfo.new(.3,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
local SHRINK=TweenInfo.new(.6,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
local Z=2004
local function field(p,key) local v=p[key];if v==nil then v=p[key:sub(1,1):lower()..key:sub(2)] end;return v end
local function text(v,fallback)
    if type(v)~="string" or not utf8.len(v) then return fallback end
    local cut=utf8.offset(v,201);return if cut then v:sub(1,cut-1) else v
end
local function icon(v)
    if type(v)=="number" and v>0 and v<math.huge and v%1==0 then return "rbxassetid://"..string.format("%.0f",v) end
    if type(v)=="string" and v:match("^rbxassetid://%d+$") then return v end
    return ""
end
function Activity:_stopLayout()
    if self._layoutTween then self._layoutTween:Cancel();self._layoutTween:Destroy();self._layoutTween=nil end
end
function Activity:_stopFades()
    for _,tw in self._fadeTweens do tw:Cancel();tw:Destroy() end;table.clear(self._fadeTweens)
end
function Activity:_fade(show)
    self:_stopFades()
    local function target(obj,props,timing)
        if self.window.settings.reducedMotion then for key,value in props do obj[key]=value end
        else local tw=TS:Create(obj,timing or FADE,props);table.insert(self._fadeTweens,tw);tw:Play() end
    end
    target(self.main,{BackgroundTransparency=show and 0 or 1})
    target(self.stroke,{Transparency=show and .9 or 1})
    target(self.shadow,{Transparency=show and .6 or 1},SHORT)
    target(self.title,{TextTransparency=show and 0 or 1},SHORT)
    target(self.status,{TextTransparency=show and .13 or 1},SHORT)
    for _,im in {self.icon,self.close} do target(im,{ImageTransparency=show and 0 or 1},SHORT) end
end
function Activity.new(window,p)
    local self=setmetatable({window=window,_conns={},_dragConns={},_fadeTweens={},_dismissed=false,_height=49,_mode="TopCenter"},Activity)
    local function make(class,props,theme) return window:Create(class,props,theme) end
    local function round(parent,radius) return make("UICorner",{CornerRadius=radius,Parent=parent}) end
    local body=make("Frame",{Name="ActivityToast",AnchorPoint=Vector2.new(.5,0),Position=UDim2.new(.5,0,0,-60),Size=UDim2.fromOffset(280,49),
        BackgroundColor3=Color3.new(1,1,1),BackgroundTransparency=1,Active=true,BorderSizePixel=0,ZIndex=Z,Parent=window.screenGui});self.main=body
    make("UIGradient",{Rotation=270,Offset=Vector2.new(0,-.1),Parent=body},{Color={"WindowColor",functions.toColorSequence}})
    self.corner=round(body,UDim.new(1,0));self.stroke=make("UIStroke",{Transparency=1,Parent=body},{Color="SurfaceStroke"});self.shadow=window:CreateGlow(body,"ShadowColor",20,1)
    self.icon=make("ImageLabel",{Name="ActivityIcon",Position=UDim2.fromOffset(18,12),Size=UDim2.fromOffset(24,24),BackgroundTransparency=1,ImageTransparency=1,
        ZIndex=Z+1,Visible=false,Parent=body},{ImageColor3="ContentColor"});round(self.icon,UDim.new(1,0))
    window.themeProperties[self.icon].ImageColor3={"ContentColor",function(base)return if self._artImage then Color3.new(1,1,1) else base end}
    local function label(name,y,h,sz,font)
        return make("TextLabel",{Name=name,Position=UDim2.fromOffset(18,y),Size=UDim2.new(1,-96,0,h),BackgroundTransparency=1,Text="",TextSize=sz,
            TextTransparency=1,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=Z+1,Parent=body},{TextColor3="ContentColor",FontFace=font})
    end
    self.title=label("Title",9,17,16,"TitleFont");self.status=label("Status",27,15,14,"Font")
    self.track=make("Frame",{Position=UDim2.new(0,18,0,54),Size=UDim2.new(1,-36,0,4),BorderSizePixel=0,ZIndex=Z+1,Visible=false,Parent=body},{BackgroundColor3="SliderBackground"});round(self.track,UDim.new(1,0))
    self.fill=make("Frame",{Size=UDim2.fromScale(0,1),BorderSizePixel=0,ZIndex=Z+2,Parent=self.track},{BackgroundColor3="AccentColor"});round(self.fill,UDim.new(1,0))
    local function button(name,id,x)
        return make("ImageButton",{Name=name,Image=icon(id),ImageTransparency=1,BackgroundTransparency=1,AutoButtonColor=true,AnchorPoint=Vector2.new(1,0),
            Position=UDim2.new(1,x,0,12),Size=UDim2.fromOffset(24,24),ZIndex=Z+3,Parent=body},{ImageColor3="ActionColor"})
    end
    self.close=button("CloseActivity",constants.icons.close,-12)
    self.dragArea=make("TextButton",{Name="DragActivity",Text="",BackgroundTransparency=1,AutoButtonColor=false,Selectable=false,Size=UDim2.new(1,-44,0,49),ZIndex=Z+2,Parent=body})
    local function connect(signal,fn)table.insert(self._conns,signal:Connect(fn))end
    connect(self.close.Activated,function()
        if self._closing or self._dismissed then return end
        local cb=self._onCancel;self._onCancel=nil;self:Dismiss(true)
        if cb then local ok,err=pcall(cb);if not ok then warn("Activity OnCancel:",err) end end
    end)
    connect(self.dragArea.InputBegan,function(input)self:_beginDrag(input)end)
    connect(window.screenGui:GetPropertyChangedSignal("AbsoluteSize"),function() self:_endDrag();self:_place(false) end)
    self:Update(p or {})
    self:_place(false,true);self:_fade(true)
    return self
end
function Activity:_bindToast()
    local container=self.window._toastsTop;local layout=container and container:FindFirstChildOfClass("UIListLayout")
    if self._toastLayout==layout then return end
    if self._toastConnection then self._toastConnection:Disconnect();self._toastConnection=nil end
    self._toastLayout=layout
    if layout then self._toastConnection=layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()if not self._manual then self:_place(false) end end) end
end
function Activity:_dimensions()
    local screen=self.window.screenGui.AbsoluteSize
    local base=if self._progress~=nil then 70 else 49
    local w=math.max(1,math.min(self._requestedWidth or 352,screen.X-24))
    local h=math.max(base,math.min(math.max(base,self._requestedHeight or base),screen.Y-24))
    return screen,w,h
end
function Activity:_layoutContents(h)
    local base=if self._progress~=nil then 70 else 49
    local offset=math.floor((h-base)/2)
    local left=if self.icon.Visible then 54 else 18
    self.title.Position=UDim2.fromOffset(left,9+offset)
    self.title.Size=UDim2.new(1,-left-48,0,17)
    self.status.Position=UDim2.fromOffset(left,27+offset)
    self.status.Size=UDim2.new(1,-left-48,0,15)
    self.icon.Size=UDim2.fromOffset(24,24)
    self.icon.Position=UDim2.fromOffset(18,12+offset)
    self.close.Position=UDim2.new(1,-12,0,12+offset)
    self.track.Position=UDim2.new(0,18,0,h-16)
    self.track.Size=UDim2.new(1,-36,0,3)
    self.dragArea.Size=UDim2.new(1,-44,0,if self._progress~=nil then h-21 else h)
end
function Activity:_clamp(point,screen,w,h)
    return Vector2.new(math.clamp(point.X,w/2+8,math.max(w/2+8,screen.X-w/2-8)),math.clamp(point.Y,8,math.max(8,screen.Y-h-8)))
end
function Activity:_place(animate,enter)
    if self._dismissed or self._closing or not self.main.Parent then return end
    self:_bindToast();local screen,w,h=self:_dimensions();self._height=h;self._width=w;self:_layoutContents(h)
    local x=if self._mode=="TopRight" then screen.X-w/2-12 else screen.X/2
    local y=12
    if self._mode~="TopRight" or screen.X<w+360 then
        y=if self.window._collapsedShown then 82 else 12
        if self._toastLayout and self._toastLayout.AbsoluteContentSize.Y>0 then y+=self._toastLayout.AbsoluteContentSize.Y+8 end
    end
    local point=if self._manual then self:_clamp(self._manual,screen,w,h) else Vector2.new(x,y)
    if self._manual then self._manual=point end
    local target=UDim2.fromOffset(point.X,point.Y)
    self.main.Visible=w>=180 and screen.Y>=h+16 and point.Y+h<=screen.Y-8
    self.corner.CornerRadius=if self._progress~=nil then UDim.new(0,20) else UDim.new(1,0)
    self:_stopLayout()
    if enter and not self.window.settings.reducedMotion and self.main.Visible then
        self.main.Position=UDim2.fromOffset(point.X,point.Y-55);self.main.Size=UDim2.fromOffset(w,0);animate=true
    end
    if animate and not self.window.settings.reducedMotion and self.main.Visible and not self._grab then
        self._layoutTween=TS:Create(self.main,GROW,{Size=UDim2.fromOffset(w,h),Position=target});self._layoutTween:Play()
    else self.main.Size=UDim2.fromOffset(w,h);self.main.Position=target end
end
function Activity:_endDrag()
    self._grab=nil
    if self.window and self.window._moving=="activity" then self.window._moving=false end
    for _,c in self._dragConns do c:Disconnect() end;table.clear(self._dragConns)
end
function Activity:_beginDrag(input)
    if self._dismissed or self._closing or self._grab or not self.main.Visible or self.window._moving or self.window._resizing or self.window._workflowGesture then return end
    local touch=input.UserInputType==Enum.UserInputType.Touch
    if not touch and input.UserInputType~=Enum.UserInputType.MouseButton1 then return end
    self:_stopLayout();self._grab=input;self.window._moving="activity"
    local origin=pointer.position(input);local screen=self.window.screenGui.AbsoluteSize;local pos=self.main.Position
    local start=Vector2.new(pos.X.Scale*screen.X+pos.X.Offset,pos.Y.Scale*screen.Y+pos.Y.Offset)
    local function update(changed)
        if self._grab~=input then return end
        if input.UserInputState==Enum.UserInputState.Cancel or input.UserInputState==Enum.UserInputState.End then self:_endDrag();return end
        if (touch and changed~=input) or (not touch and changed.UserInputType~=Enum.UserInputType.MouseMovement) then return end
        local s,w,h=self:_dimensions();self._manual=self:_clamp(start+pointer.position(input)-origin,s,w,h);self.main.Position=UDim2.fromOffset(self._manual.X,self._manual.Y)
    end
    table.insert(self._dragConns,UIS.InputChanged:Connect(update))
    table.insert(self._dragConns,UIS.InputEnded:Connect(function(ended)if pointer.releases(input,ended)then self:_endDrag()end end))
    table.insert(self._dragConns,UIS.WindowFocusReleased:Connect(function()self:_endDrag()end))
    table.insert(self._dragConns,input:GetPropertyChangedSignal("UserInputState"):Connect(function()if input.UserInputState==Enum.UserInputState.Cancel or input.UserInputState==Enum.UserInputState.End then self:_endDrag()end end))
end
function Activity:Update(p)
    if self._dismissed or self._closing or self._completed or self.window.unloaded then return self end
    if type(p)~="table" then p={} end
    local prior=self._height;local priorWidth=self._width;local oldMode=self._mode
    local v=field(p,"Title");if v~=nil then self._title=text(v,"Activity") end
    v=field(p,"Status");if v~=nil then self._status=text(v,"") end
    v=field(p,"Progress");if v==false then self._progress=nil elseif type(v)=="number" and v==v and math.abs(v)<math.huge then self._progress=math.clamp(v,0,1) end
    v=field(p,"Image")
    if v~=nil then self._artImage=true;self.icon.Image=icon(v)
    else v=field(p,"Icon");if v~=nil then self._artImage=false;self.icon.Image=icon(v) end end
    self.icon.ImageColor3=if self._artImage then Color3.new(1,1,1) else self.window.theme.ContentColor
    -- Legacy Expanded is intentionally ignored: Activity always uses the approved expanded layout.
    v=field(p,"Position");if v=="TopCenter" or v=="TopRight" then self._mode=v;self._manual=nil end
    v=field(p,"OnCancel");if v==false then self._onCancel=nil elseif type(v)=="function" then self._onCancel=v end
    v=field(p,"Rate");if v==false then self._rate=nil elseif type(v)=="string" then self._rate=text(v,"") end
    v=field(p,"CompletionDelay");if type(v)=="number" and v==v and math.abs(v)<math.huge then self._completionDelay=math.clamp(v,0,10) end
    local width=field(p,"Width")
    if width==false then self._requestedWidth=nil elseif type(width)=="number" and width==width and math.abs(width)<math.huge and width>0 then self._requestedWidth=math.clamp(width,180,720) end
    local height=field(p,"Height")
    if height==false then self._requestedHeight=nil elseif type(height)=="number" and height==height and math.abs(height)<math.huge and height>0 then self._requestedHeight=math.clamp(height,49,220) end
    self.icon.Visible=self.icon.Image~=""
    local hasRate=self._rate~=nil and self._rate~=""
    local title=self._title or "Activity";local status=self._status or "";local suffix=if self._progress~=nil then string.format(" · %d%%",math.floor(self._progress*100+.5)) else ""
    self.title.Text=title
    self.status.Text=status..suffix..(if hasRate then " · "..self._rate else "")
    self.status.Visible=true
    self.status.TextSize=14
    self.track.Visible=self._progress~=nil
    local target=UDim2.fromScale(self._progress or 0,1)
    if self._lastFill~=self._progress or self.window.settings.reducedMotion then
        self._lastFill=self._progress
        if self._progressTween then self._progressTween:Cancel();self._progressTween:Destroy();self._progressTween=nil end
        if not self.window.settings.reducedMotion then
            self._progressTween=TS:Create(self.fill,FADE,{Size=target});self._progressTween:Play()
        else self.fill.Size=target end
    end
    local _,w,h=self:_dimensions()
    self:_layoutContents(h)
    if not self._placed or prior~=h or priorWidth~=w or oldMode~=self._mode or field(p,"Position")~=nil then
        if self._grab then self:_endDrag() end
        self._placed=true;self:_place(prior~=h or priorWidth~=w)
    end
    if field(p,"Done")==true then self:Complete() end
    return self
end
-- nil clears a requested dimension and restores the default, false also accepted by Update.
function Activity:SetSize(width,height)
    if self._dismissed or self._closing or self._completed or self.window.unloaded then return false end
    local function valid(v)return v==nil or (type(v)=="number" and v==v and math.abs(v)<math.huge and v>0)end
    if not valid(width) or not valid(height) then return false end
    self:Update({Width=width or false,Height=height or false})
    return true
end
function Activity:SetWidth(width) return self:SetSize(width,self._requestedHeight) end
function Activity:SetHeight(height) return self:SetSize(self._requestedWidth,height) end
function Activity:GetSize() return if self.main and not self._dismissed then self.main.AbsoluteSize else Vector2.new(0,0) end
function Activity:Complete(p,delaySeconds)
    if self._dismissed or self._closing or self._completed then return self end
    local status=if type(p)=="table" then text(field(p,"Status"),"Complete") else "Complete"
    self:Update({Status=status,Progress=1});self._completed=true
    local secs=if type(delaySeconds)=="number" and delaySeconds==delaySeconds and math.abs(delaySeconds)<math.huge then math.clamp(delaySeconds,0,10) else self._completionDelay or 1.2
    self._completion=task.delay(secs,function()self._completion=nil;if not self._dismissed and not self._closing then self:Dismiss(true)end end)
    return self
end
function Activity:Dismiss(animate)
    if self._dismissed then return end
    if animate==nil then animate=true end
    if animate and not self._closing and not self.window.settings.reducedMotion and self.main.Visible then
        self._closing=true;self:_endDrag();self:_stopLayout();self:_fade(false);self.track.Visible=false
        self.dragArea.Active=false;self.close.Active=false
        self._layoutTween=TS:Create(self.main,SHRINK,{Size=UDim2.fromOffset(math.max(0,self.main.Size.X.Offset-60),0)});self._layoutTween:Play()
        self._exitTimer=task.delay(.62,function()self._exitTimer=nil;self:Dismiss(false)end);return
    elseif animate and self._closing then return end
    self._dismissed=true;local window=self.window;self:_endDrag();self:_stopLayout();self:_stopFades()
    if self._progressTween then self._progressTween:Cancel();self._progressTween:Destroy();self._progressTween=nil end
    if self._completion then task.cancel(self._completion);self._completion=nil end
    if self._exitTimer then task.cancel(self._exitTimer);self._exitTimer=nil end
    if self._toastConnection then self._toastConnection:Disconnect();self._toastConnection=nil end
    for _,c in self._conns do c:Disconnect()end;table.clear(self._conns)
    self._onCancel=nil;if window._activity==self then window._activity=nil;window:_queueWorkflowMonitorReconcile() end
    if self.main then window:DestroySubtree(self.main)end
    for _,key in {"main","stroke","shadow","corner","icon","title","status","track","fill","close","dragArea","window","_toastLayout","_manual"}do self[key]=nil end
end
return Activity
