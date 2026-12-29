--!nonstrict
-- Copyright (c) 2026 Corridon Capital (Rayfield-compatible Studio addition).
-- This Source Code Form is subject to MPL-2.0: https://mozilla.org/MPL/2.0/
-- Native optional plain-text info popover. Interaction inspiration: user's Ethereal V15 InfoTip.
local Info={}
local utility=script.Parent.Parent.utility
local variables=require(utility.variables)
local TS=game:GetService("TweenService")
local UIS=game:GetService("UserInputService")
local IN=TweenInfo.new(.30,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
local OUT=TweenInfo.new(.20,Enum.EasingStyle.Quint,Enum.EasingDirection.Out)
local Z=1700
local function cut(v,limit,fallback)
    if type(v)~="string" or not utf8.len(v) then return fallback end
    local ix=utf8.offset(v,limit+1)
    return if ix then string.sub(v,1,ix-1) else v
end
local function uri(v)
    if type(v)=="number" and v>0 and v<math.huge and v%1==0 then return "rbxassetid://"..string.format("%.0f",v) end
    if type(v)=="string" and v:match("^rbxassetid://%d+$") then return v end
    return ""
end
local function safeColor(v) return if typeof(v)=="Color3" then v else nil end
local function lum(c)
    local function ch(x) return if x<=.04045 then x/12.92 else ((x+.055)/1.055)^2.4 end
    return .2126*ch(c.R)+.7152*ch(c.G)+.0722*ch(c.B)
end
local function contrast(a,b) local x,y=lum(a),lum(b);return (math.max(x,y)+.05)/(math.min(x,y)+.05) end
local function ink(bg,wanted)
    if contrast(bg,wanted)>=4.5 then return wanted end
    local black,white=Color3.new(),Color3.new(1,1,1)
    return if contrast(bg,black)>contrast(bg,white) then black else white
end
local function normalize(v,title)
    if type(v)=="string" then v={summary=v} end
    if type(v)~="table" then return nil end
    local summary=cut(v.summary or v.Summary or v.text or v.Text,280,"")
    local detail=cut(v.detail or v.Detail or v.details or v.Details,600,"")
    if summary=="" and detail=="" then return nil end
    return {title=cut(v.title or v.Title,80,if type(title)=="string" then title else "Information"),summary=summary,detail=detail,icon=uri(v.image or v.Image or v.icon or v.Icon),art=uri(v.image or v.Image)~="",iconColor=safeColor(v.iconColor or v.IconColor),accentColor=safeColor(v.accentColor or v.AccentColor)}
end
local function contains(obj,p)
    local a,b=obj.AbsolutePosition,obj.AbsoluteSize
    return p.X>=a.X and p.Y>=a.Y and p.X<=a.X+b.X and p.Y<=a.Y+b.Y
end
local function rootTab(control)
    local tab=control.tab
    while tab and tab.__type=="Group" do tab=tab.tab end
    return tab
end
local function visible(control,anchor)
    if not control or control._destroyed or not anchor or not anchor.Parent or not anchor.Visible then return false end
    local w=control.window;local tab=rootTab(control)
    if w.unloaded or w.hidden or w.minimised or w._searching or w._searchClosing or w._profileDetailOpen or not tab or w.selectedTab~=tab then return false end
    local root=anchor
    while root and root~=w.main do
        if root:IsA("GuiObject") and not root.Visible then return false end
        root=root.Parent
    end
    local page=tab.tabPage
    local a,b=anchor.AbsolutePosition,anchor.AbsoluteSize
    local p,q=page.AbsolutePosition,page.AbsoluteWindowSize
    return a.Y+b.Y>p.Y and a.Y<p.Y+q.Y and a.X+b.X>p.X and a.X<p.X+q.X
end
local function manager(window)
    if window._infoManager then return window._infoManager end
    local self={window=window,epoch=0,tweens={},pinned=false,hoverAnchor=false,hoverPanel=false}
    window._infoManager=self
    local card=window:Create("Frame",{Name="ControlInfoPopover",Visible=false,Active=true,ClipsDescendants=true,BorderSizePixel=0,
        Size=UDim2.fromOffset(260,174),Position=UDim2.fromOffset(0,0),BackgroundTransparency=0,ZIndex=Z,Parent=window.main},{BackgroundColor3="StatBackground"})
    self.card=card
    window:Create("UICorner",{CornerRadius=UDim.new(0,12),Parent=card})
    local stroke=window:Create("UIStroke",{Thickness=1,Transparency=.55,Parent=card},{Color="SurfaceStroke"})
    window:Create("UIGradient",{Rotation=90,Transparency=NumberSequence.new(0,.65),Parent=stroke})
    window.themeProperties[stroke].Color={"SurfaceStroke",function(base) local data=self.owner and self.owner._infoSpec;return if data and data.accentColor then ink(window.theme.StatBackground,data.accentColor) else base end}
    local scale=window:Create("UIScale",{Scale=1,Parent=card})
    local sheen=window:Create("Frame",{Position=UDim2.fromOffset(16,2),Size=UDim2.new(1,-32,0,1),BorderSizePixel=0,
        BackgroundTransparency=.8,ZIndex=Z+1,Parent=card},{BackgroundColor3="ContentColor"})
    window:Create("UIGradient",{Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.5,.15),NumberSequenceKeypoint.new(1,1)}),Parent=sheen})
    local image=window:Create("ImageLabel",{Position=UDim2.fromOffset(12,12),Size=UDim2.fromOffset(22,22),BackgroundTransparency=1,
        ZIndex=Z+1,Visible=false,Parent=card},{ImageColor3="ContentColor"})
    window.themeProperties[image].ImageColor3={"ContentColor",function(base)local data=self.owner and self.owner._infoSpec;return if data and data.art then Color3.new(1,1,1) else base end}
    local title=window:Create("TextLabel",{Position=UDim2.fromOffset(12,12),Size=UDim2.new(1,-24,0,20),BackgroundTransparency=1,
       Text="",TextSize=14,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=Z+1,Parent=card},{TextColor3="ContentColor",FontFace="TitleFont"})
    local body=window:Create("ScrollingFrame",{Position=UDim2.fromOffset(12,38),Size=UDim2.new(1,-24,1,-49),BackgroundTransparency=1,
        BorderSizePixel=0,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),ScrollBarThickness=3,
        ScrollingDirection=Enum.ScrollingDirection.Y,ZIndex=Z+1,Parent=card})
    window:Create("UIListLayout",{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder,Parent=body})
    local function label(order,sz,font)
        return window:Create("TextLabel",{Size=UDim2.new(1,-6,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,Text="",
            TextSize=sz,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,
            LayoutOrder=order,ZIndex=Z+2,Parent=body},{TextColor3="ContentColor",FontFace=font})
    end
    local summary=label(1,12,"Font")
    local divider=window:Create("Frame",{Size=UDim2.new(1,-6,0,1),BackgroundTransparency=.88,BorderSizePixel=0,LayoutOrder=2,ZIndex=Z+2,Parent=body},{BackgroundColor3="ContentColor"})
    local details=label(3,12,"Font")
    local function cancel()
        self.epoch+=1
        for _,t in ipairs(self.tweens) do t:Cancel();t:Destroy() end;table.clear(self.tweens)
    end
    local function paint(show,animate)
        local function set(o,props)
            if animate then local tween=TS:Create(o,if show then IN else OUT,props);table.insert(self.tweens,tween);tween:Play()
            else for k,v in pairs(props) do o[k]=v end end
        end
        set(card,{BackgroundTransparency=if show then 0 else 1})
        set(stroke,{Transparency=if show then .55 else 1})
        set(title,{TextTransparency=if show then 0 else 1})
        set(summary,{TextTransparency=if show then 0 else 1})
        set(details,{TextTransparency=if show then 0 else 1})
        set(image,{ImageTransparency=if show then 0 else 1})
        set(divider,{BackgroundTransparency=if show then .88 else 1})
        set(sheen,{BackgroundTransparency=if show then .80 else 1})
        set(scale,{Scale=if show then 1 else .96})
    end
    local function finish()
        cancel();self.owner=nil;self.anchor=nil;self.pinned=false;self.hoverAnchor=false;self.hoverPanel=false;self.closing=false
        card.Visible=false;paint(true,false)
    end
    function self:Close(immediate)
        if not self.owner and not card.Visible then return end
        if immediate or window.settings.reducedMotion or window.unloaded then finish();return end
        if self.closing then return end
        cancel();self.closing=true;local epoch=self.epoch
        paint(false,true)
        task.delay(.21,function()if not window.unloaded and epoch==self.epoch and self.closing then finish() end end)
    end
    function self:Reflow()
        if self.closing or not self.owner then return false end
        if not visible(self.owner,self.anchor) then self:Close(true);return false end
        local main=window.main;local size=main.AbsoluteSize;local pos=main.AbsolutePosition
        local a=self.anchor.AbsolutePosition-pos;local b=self.anchor.AbsoluteSize
        local row=self.owner.main.AbsolutePosition-pos;local rowSize=self.owner.main.AbsoluteSize
        local w=math.min(260,size.X-16)
        local h=math.min(if details.Visible then 174 else 112,size.Y-16)
        if w<120 or h<70 then self:Close(true);return false end
        local x,y
        if a.X+b.X+8+w<=size.X-8 then x=a.X+b.X+8;y=a.Y+b.Y/2-h/2
        elseif row.X-8-w>=8 then x=row.X-8-w;y=a.Y+b.Y/2-h/2
        elseif row.Y+rowSize.Y+8+h<=size.Y-8 then x=a.X;y=row.Y+rowSize.Y+8
        elseif row.Y-8-h>=8 then x=a.X;y=row.Y-8-h
        else self:Close(true);return false end
        card.Size=UDim2.fromOffset(w,h);card.Position=UDim2.fromOffset(math.clamp(x,8,math.max(8,size.X-w-8)),math.clamp(y,8,math.max(8,size.Y-h-8)))
        return true
    end
    function self:Open(control,anchor,pin)
        if not visible(control,anchor) or not control._infoSpec then return end
        cancel();self.closing=false;self.owner=control;self.anchor=anchor;self.pinned=pin==true;self.hoverAnchor=true;self.hoverPanel=false
        local data=control._infoSpec
        stroke.Color=if data.accentColor then ink(window.theme.StatBackground,data.accentColor) else window.theme.SurfaceStroke
        title.Text=data.title;summary.Text=data.summary;summary.Visible=data.summary~=""
        details.Text=data.detail;details.Visible=data.detail~="";divider.Visible=summary.Visible and details.Visible
        image.Image=data.icon;image.Visible=data.icon~="";image.ImageColor3=if data.art then Color3.new(1,1,1) else window.theme.ContentColor
        local left=if image.Visible then 43 else 12
        title.Position=UDim2.fromOffset(left,12);title.Size=UDim2.new(1,-left-12,0,20)
        body.CanvasPosition=Vector2.new(0,0)
        if not self:Reflow() then return end
        card.Visible=true
        if window.settings.reducedMotion then paint(true,false) else paint(false,false);paint(true,true) end
    end
    function self:Grace()
        local epoch=self.epoch
        task.delay(.18,function()if epoch==self.epoch and not self.pinned and not self.hoverAnchor and not self.hoverPanel then self:Close(false) end end)
    end
    window:Connect(card.MouseEnter,function()self.hoverPanel=true end)
    window:Connect(card.MouseLeave,function()self.hoverPanel=false;self:Grace()end)
    window:Connect(UIS.InputBegan,function(input)
        if not self.owner or self.closing then return end
        if input.KeyCode==Enum.KeyCode.Escape then self:Close(false);return end
        local kind=input.UserInputType
        if kind==Enum.UserInputType.MouseButton1 or kind==Enum.UserInputType.Touch then
            local p=Vector2.new(input.Position.X,input.Position.Y)
            if not contains(card,p) and not contains(self.anchor,p) then self:Close(false) end
        end
    end)
    window:Connect(window.main:GetPropertyChangedSignal("AbsoluteSize"),function()if self.owner then self:Reflow() end end)
    window:Connect(window.main:GetPropertyChangedSignal("Visible"),function()if not window.main.Visible then self:Close(true)end end)
    return self
end
function Info.attach(control,value)
    local spec=normalize(value,control.name)
    if not spec then
        control._infoSpec=nil
        if control._infoTitleOriginal and control.title then
            for key,val in pairs(control._infoTitleOriginal) do control.title[key]=val end
            control._infoTitleOriginal=nil
        end
        if control._infoButton then control._infoButton.Visible=false end
        local m=control.window._infoManager
        if m and m.owner==control then m:Close(true) end
        return value==nil or value==false
    end
    -- Compact leaf rows have a native root UIListLayout; adding an overlay child there
    -- would consume native layout space. Full tab/column controls support this affordance.
    if not control.title or not control.main or control.main:FindFirstChildOfClass("UIListLayout") then return false end
    control._infoSpec=spec
    local w=control.window
    if not control._infoButton then
        local button=w:Create("TextButton",{Name="ControlInfo",Text="",BackgroundTransparency=1,AutoButtonColor=false,Selectable=true,
            Size=UDim2.fromOffset(20,24),AnchorPoint=Vector2.new(0,.5),Visible=false,ZIndex=40,Parent=control.main})
        control._infoButton=button
        local ring=w:Create("Frame",{Name="InfoGlyph",BackgroundTransparency=1,Size=UDim2.fromOffset(14,14),
            AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),ZIndex=41,Parent=button})
        w:Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=ring})
        local glyphStroke=w:Create("UIStroke",{Thickness=1.2,Transparency=.12,Parent=ring},{Color="ContentColor"})
        local function glyphInk(base)
            local data=control._infoSpec
            if not data or not data.iconColor then return base end
            local gradient=w.theme.ElementGradient
            local bg=if typeof(gradient)=="ColorSequence" then gradient.Keypoints[1].Value else w.theme.StatBackground
            return ink(bg,data.iconColor)
        end
        w.themeProperties[glyphStroke].Color={"ContentColor",glyphInk}
        local glyphParts={}
        for _,p in ipairs({{6,3,2,2},{6,6,2,5}}) do
            local shape=w:Create("Frame",{Position=UDim2.fromOffset(p[1],p[2]),Size=UDim2.fromOffset(p[3],p[4]),BorderSizePixel=0,ZIndex=42,Parent=ring},{BackgroundColor3="ContentColor"})
            w:Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=shape})
            table.insert(glyphParts,shape);w.themeProperties[shape].BackgroundColor3={"ContentColor",glyphInk}
        end
        control._infoPaint=function() local color=glyphInk(w.theme.ContentColor);glyphStroke.Color=color;for _,shape in ipairs(glyphParts) do shape.BackgroundColor3=color end end
        local hoverEpoch=0
        local function place()
            if control._destroyed or not control.title.Parent then return end
            local pos=control.title.AbsolutePosition-control.main.AbsolutePosition
            local textWidth=math.min(control.title.AbsoluteSize.X,control.title.TextBounds.X)
            local y=pos.Y+control.title.AbsoluteSize.Y/2
            local available=control.main.AbsoluteSize.X
            local right=available-14
            local candidates={control.functionContainer,control.box,control.selectedLabel,control.input,control.track,control.valueHost,control.preview,control.chevron}
            for _,object in pairs(candidates) do
                if typeof(object)=="Instance" and object:IsA("GuiObject") and object.Visible then
                    local point=object.AbsolutePosition-control.main.AbsolutePosition;local size=object.AbsoluteSize
                    if point.X>pos.X+4 and y>=point.Y-2 and y<=point.Y+size.Y+2 then right=math.min(right,point.X-4) end
                end
            end
            local cap=right-pos.X-28
            if control._infoSpec and cap>=24 and (control.title.AutomaticSize==Enum.AutomaticSize.X or control._infoTitleOriginal)
                and (textWidth>cap or control._infoTitleOriginal) then
                if not control._infoTitleOriginal then control._infoTitleOriginal={
                    AutomaticSize=control.title.AutomaticSize,Size=control.title.Size,TextWrapped=control.title.TextWrapped,TextTruncate=control.title.TextTruncate,
                } end
                control.title.AutomaticSize=Enum.AutomaticSize.None
                control.title.TextWrapped=false;control.title.TextTruncate=Enum.TextTruncate.AtEnd
                local target=UDim2.fromOffset(math.floor(cap),math.max(16,control.title.AbsoluteSize.Y))
                if control.title.Size~=target then control.title.Size=target end
                textWidth=math.min(textWidth,cap)
            end
            local x=pos.X+textWidth+3
            button.Visible=control._infoSpec~=nil and x+20<=right and available>0 and control.title.TextTransparency<.95
            button.Position=UDim2.fromOffset(x,y)
            local m=w._infoManager
            if m and m.owner==control then if button.Visible then m:Reflow() else m:Close(true) end end
        end
        control._infoPlace=place
        w:ConnectFor(control,control.title:GetPropertyChangedSignal("AbsolutePosition"),place)
        w:ConnectFor(control,control.title:GetPropertyChangedSignal("AbsoluteSize"),place)
        w:ConnectFor(control,control.title:GetPropertyChangedSignal("TextBounds"),place)
        local titleVisible=control.title.TextTransparency<.95
        w:ConnectFor(control,control.title:GetPropertyChangedSignal("TextTransparency"),function()
            local now=control.title.TextTransparency<.95
            if now~=titleVisible then titleVisible=now;place() end
        end)
        w:ConnectFor(control,control.main:GetPropertyChangedSignal("AbsoluteSize"),place)
        for _,object in pairs({control.functionContainer,control.box,control.selectedLabel,control.input,control.track,control.valueHost,control.preview,control.chevron}) do
            if typeof(object)=="Instance" and object:IsA("GuiObject") then
                w:ConnectFor(control,object:GetPropertyChangedSignal("AbsolutePosition"),place)
                w:ConnectFor(control,object:GetPropertyChangedSignal("AbsoluteSize"),place)
            end
        end
        w:ConnectFor(control,control.main:GetPropertyChangedSignal("Visible"),function()
            if not control.main.Visible then local m=w._infoManager;if m and m.owner==control then m:Close(true) end end
        end)
        w:ConnectFor(control,button.MouseEnter,function()
            hoverEpoch+=1;local token=hoverEpoch
            local m=w._infoManager;if m and m.owner==control then m.hoverAnchor=true;return end
            task.delay(.25,function()if token==hoverEpoch and visible(control,button) then manager(w):Open(control,button,false) end end)
        end)
        w:ConnectFor(control,button.MouseLeave,function()
            hoverEpoch+=1;local m=w._infoManager
            if m and m.owner==control then m.hoverAnchor=false;m:Grace() end
        end)
        w:ConnectFor(control,button.Activated,function()
            hoverEpoch+=1
            local m=manager(w)
            if m.owner==control and not m.closing then
                if m.pinned then m:Close(false) else m.pinned=true end
            else m:Open(control,button,true) end
        end)
    end
    control._infoPlace();if control._infoPaint then control._infoPaint() end
    local m=w._infoManager
    if m and m.owner==control then m:Open(control,control._infoButton,m.pinned)end
    return true
end
return Info
