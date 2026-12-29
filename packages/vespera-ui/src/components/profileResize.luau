--!nonstrict
-- Copyright (c) 2026 Corridon Capital (upstream Rayfield integration).
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. https://mozilla.org/MPL/2.0/
-- Studio-only additions: local profile and bounded, event-driven resize.
local utility = script.Parent.Parent.utility
local variables = require(utility.variables)
local pointer = require(utility.pointer)
local image = require(utility.image)
local sizing = require(utility.windowSizing)
local profileResize = {}
local TweenService=game:GetService("TweenService")
local PROFILE_GROW=TweenInfo.new(.6,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
local PROFILE_SURFACE=TweenInfo.new(.4,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
local PROFILE_CONTENT=TweenInfo.new(.3,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)

local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end

function profileResize.fit(window)
    local requested = window._requestedSize
    if not requested then return nil end
    local screen = window.screenGui.AbsoluteSize
    if screen.X < 200 or screen.Y < 200 then return nil end
    local profile = sizing.profile(window.layout.mode)
    -- Reserve room for the original white drag bar and its glow below the window.
    local maxX, maxY = math.max(1, screen.X - 36), math.max(1, screen.Y - 88)
    local minX = math.min(profile.minSize.X, maxX)
    local minY = math.min(profile.minSize.Y, maxY)
    return UDim2.fromOffset(
        math.floor(math.clamp(requested.X, minX, maxX) + 0.5),
        math.floor(math.clamp(requested.Y, minY, maxY) + 0.5)
    )
end

function profileResize.setSize(window, size)
    if window.unloaded or typeof(size) ~= "Vector2" or not finite(size.X) or not finite(size.Y) then
        return false
    end
    window._requestedSize = size
    window:_applyWindowSize()
    return true
end


local function reflow(window)
    local avatar = window._topProfile
    if not avatar or window.unloaded then return end
    local top=window.topbar
    local width=top.AbsoluteSize.X
    local left=0
    for _,child in ipairs(window.topContainer:GetChildren()) do
        if child:IsA("GuiObject") and child.Visible then
            left=math.max(left,child.AbsolutePosition.X-top.AbsolutePosition.X+child.AbsoluteSize.X)
        end
    end
    local nativeWidth,count=0,0
    for _,child in ipairs(window.actionContainer:GetChildren()) do
        if child:IsA("Frame") and child.Visible then
            nativeWidth+=math.max(24,child.AbsoluteSize.X);count+=1
        end
    end
    nativeWidth+=math.max(0,count-1)*5
    local tag=window.tagContainer
    local rightTagWidth=if tag and tag.Parent==top and tag.Visible then tag.AbsoluteSize.X+8 else 0
    local show=window._profileResizeShown and window.settings.showProfile and not window.hidden
        and width>=left+8+nativeWidth+5+avatar.Size.X.Offset+20+rightTagWidth
    avatar.Visible = show == true
end

function profileResize.refresh(window)
    reflow(window)
end

function profileResize.setShown(window, shown)
    window._profileResizeShown = shown
    reflow(window)
    local visible = shown and not window.hidden and not window.minimised
    for _, grip in ipairs(window._resizeGrips or {}) do grip.Visible = visible end
    if not visible then
        if window._resizeStop then window._resizeStop() end
        if window._closeTopProfile then window._closeTopProfile() end
    end
end

local function mountAvatar(window, player)
    -- Native action orders are negative. Search=-4, Settings=-3, Minimise=-2, Close=-1.
    -- -5 places the avatar immediately LEFT of the existing icon cluster.
    local button=window:Create("TextButton",{
        Name="AccountAvatar",Text="",Size=UDim2.fromOffset(28,28),LayoutOrder=-5,
        BackgroundTransparency=1,AutoButtonColor=false,Active=true,Selectable=true,
        BorderSizePixel=0,ZIndex=12,Visible=false,Parent=window.actionContainer,
    })
    window._topProfile=button
    local plate=window:Create("Frame",{
        Size=UDim2.fromScale(1,1),BackgroundTransparency=.10,BorderSizePixel=0,ZIndex=12,
        Parent=button,
    },{BackgroundColor3="StatBackground"})
    window:Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=plate})
    local ring=window:Create("UIStroke",{Thickness=1,Transparency=.40,Parent=plate},{Color="SurfaceStroke"})
    window:Create("UIGradient",{
        Rotation=90,Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(1,.55)}),
        Parent=ring,
    })
    local initialIndex=utf8.offset(player.DisplayName,2)
    local initial=if initialIndex then string.sub(player.DisplayName,1,initialIndex-1) else player.DisplayName
    local headerInitial=window:Create("TextLabel",{
        Size=UDim2.fromScale(1,1),Text=if initial~="" then initial else "?",
        BackgroundTransparency=1,TextSize=13,ZIndex=13,Parent=plate,
    },{TextColor3="TitlingColor",FontFace="TitleFont"})
    local headerPhoto
    local normalHeader=if player.UserId>0 then image.avatar(player.UserId) else ""
    do
        local avatar=window:Create("ImageLabel",{
            Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Image=normalHeader,
            ZIndex=14,Parent=plate,
        })
        window:Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=avatar})
        headerPhoto=avatar
        avatar.ScaleType=Enum.ScaleType.Fit
        window:Connect(avatar:GetPropertyChangedSignal("IsLoaded"),function()headerInitial.Visible=not avatar.IsLoaded or avatar.Image==""end)
        headerInitial.Visible=not avatar.IsLoaded or avatar.Image==""
    end

    local backdrop=window:Create("TextButton",{
        Name="AccountBackdrop",Text="",Size=UDim2.fromScale(1,1),Visible=false,Active=true,Modal=true,
        AutoButtonColor=false,BackgroundColor3=Color3.new(0,0,0),BackgroundTransparency=.58,
        BorderSizePixel=0,ZIndex=2009,Parent=window.main,
    })
    window:Create("UICorner",{CornerRadius=UDim.new(0,20),Parent=backdrop})
    local panel=window:Create("Frame",{
        Name="AccountDetails",Size=UDim2.fromOffset(420,235),AnchorPoint=Vector2.new(.5,.5),
        Position=UDim2.fromScale(.5,.5),Visible=false,Active=true,
        BackgroundTransparency=0,BorderSizePixel=0,ClipsDescendants=true,ZIndex=2010,Parent=window.main,
    },{BackgroundColor3="StatBackground"})
    window._topProfilePopover=panel
    window:Create("UICorner",{CornerRadius=UDim.new(0,14),Parent=panel})
    local border=window:Create("UIStroke",{Thickness=1,Transparency=.30,Parent=panel},{Color="SurfaceStroke"})
    window:Create("UIGradient",{Rotation=90,Transparency=NumberSequence.new(0,.7),Parent=border})
    local function text(parent,name,value,pos,size,fontSize,transparency,font)
        return window:Create("TextLabel",{
            Name=name,Text=value,Position=pos,Size=size,TextSize=fontSize,
            TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,
            TextTransparency=transparency,BackgroundTransparency=1,ZIndex=2012,Parent=parent,
        },{TextColor3="ContentColor",FontFace=font})
    end
    text(panel,"AccountHeading","Profile",UDim2.fromOffset(15,10),UDim2.new(1,-50,0,21),14,0,"TitleFont")
    local dismiss=window:Create("TextButton",{
        Text="×",AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-10,0,9),Size=UDim2.fromOffset(24,24),
        TextSize=22,BackgroundTransparency=1,AutoButtonColor=false,ZIndex=2013,Parent=panel,
    },{TextColor3="ContentColor",FontFace="TitleFont"})
    local body=window:Create("ScrollingFrame",{
        Name="ProfileBody",Position=UDim2.fromOffset(14,38),Size=UDim2.new(1,-28,1,-48),
        CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.None,
        ScrollingDirection=Enum.ScrollingDirection.Y,ScrollBarThickness=3,
        BackgroundTransparency=1,BorderSizePixel=0,ZIndex=2011,Parent=panel,
    })
    local identity=window:Create("Frame",{
        BackgroundTransparency=1,Size=UDim2.new(1,-115,0,140),ZIndex=2012,Parent=body,
    })
    local display=text(identity,"DisplayName",player.DisplayName,UDim2.fromOffset(0,0),UDim2.new(1,0,0,25),19,0,"TitleFont")
    local username=text(identity,"Username","@"..player.Name,UDim2.fromOffset(0,27),UDim2.new(1,0,0,17),12,.2,"Font")
    local picture=window:Create("Frame",{
        Name="LargeAvatar",Size=UDim2.fromOffset(100,100),AnchorPoint=Vector2.new(1,0),
        Position=UDim2.new(1,-4,0,5),BackgroundTransparency=.9,BorderSizePixel=0,
        ZIndex=2012,ClipsDescendants=true,Parent=body,
    },{BackgroundColor3="ContentColor"})
    window:Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=picture})
    local detailRing=window:Create("UIStroke",{Thickness=1,Transparency=.45,Parent=picture},{Color="SurfaceStroke"})
    local initialLarge=text(picture,"AvatarFallback",if initial~="" then initial else "?",UDim2.new(),UDim2.fromScale(1,1),32,0,"TitleFont")
    initialLarge.TextXAlignment=Enum.TextXAlignment.Center
    local detailPhoto
    local normalDetail=if player.UserId>0 then "rbxthumb://type=AvatarHeadShot&id="..player.UserId.."&w=150&h=150" else ""
    do
        local avatar=window:Create("ImageLabel",{
            Name="LocalAvatar",Size=UDim2.fromScale(1,1),Image=normalDetail,
            BackgroundTransparency=1,ZIndex=2013,Parent=picture,
        })
        window:Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=avatar})
        detailPhoto=avatar
        avatar.ScaleType=Enum.ScaleType.Fit
        window:Connect(avatar:GetPropertyChangedSignal("IsLoaded"),function()initialLarge.Visible=not avatar.IsLoaded or avatar.Image==""end)
        initialLarge.Visible=not avatar.IsLoaded or avatar.Image==""
    end
    local function lum(c)
        local function ch(v) return if v<=.04045 then v/12.92 else ((v+.055)/1.055)^2.4 end
        return .2126*ch(c.R)+.7152*ch(c.G)+.0722*ch(c.B)
    end
    local function readable(bg,wanted,fallback)
        local function contrast(a,b)local x,y=lum(a),lum(b);return (math.max(x,y)+.05)/(math.min(x,y)+.05) end
        if contrast(bg,wanted)>=4.5 then return wanted end
        if contrast(bg,fallback)>=4.5 then return fallback end
        local black,white=Color3.new(0,0,0),Color3.new(1,1,1)
        return if contrast(bg,black)>contrast(bg,white) then black else white
    end
    local headerStyle,detailStyle={},{}
    local function styleFrom(style)
        if style==nil then return {} end
        if type(style)~="table" then return nil end
        local result={}
        local art=style.image or style.Image
        if art~=nil then
            if type(art)=="number" and finite(art) and art>0 and art%1==0 then art="rbxassetid://"..string.format("%.0f",art) end
            if type(art)~="string" or not art:match("^rbxassetid://%d+$") or not finite(tonumber(art:sub(14))) or tonumber(art:sub(14))<=0 then return nil end
            result.image=art
        end
        for _,key in ipairs({"background","rim","tint","initialColor"}) do
            if style[key]~=nil then
                if typeof(style[key])~="Color3" then return nil end
                result[key]=style[key]
            end
        end
        return result
    end
    local function headerInk(base)
        if not headerStyle.initialColor and not headerStyle.background then return base end
        return readable(headerStyle.background or window.theme.StatBackground,headerStyle.initialColor or base,base)
    end
    local function portraitInk(base)
        if not detailStyle.initialColor and not detailStyle.background then return base end
        local bg=window.theme.StatBackground:Lerp(detailStyle.background or window.theme.ContentColor,.1)
        return readable(bg,detailStyle.initialColor or base,base)
    end
    window.themeProperties[plate].BackgroundColor3={"StatBackground",function(base)return headerStyle.background or base end}
    window.themeProperties[ring].Color={"SurfaceStroke",function(base)return headerStyle.rim or base end}
    window.themeProperties[headerInitial].TextColor3={"TitlingColor",headerInk}
    window.themeProperties[picture].BackgroundColor3={"ContentColor",function(base)return detailStyle.background or base end}
    window.themeProperties[detailRing].Color={"SurfaceStroke",function(base)return detailStyle.rim or base end}
    window.themeProperties[initialLarge].TextColor3={"ContentColor",portraitInk}
    window._setHeaderAvatarStyle=function(style)
        local nextStyle=styleFrom(style);if not nextStyle then return false end
        headerStyle=nextStyle
        plate.BackgroundColor3=headerStyle.background or window.theme.StatBackground
        ring.Color=headerStyle.rim or window.theme.SurfaceStroke
        headerInitial.TextColor3=headerInk(window.theme.TitlingColor)
        if headerPhoto then headerPhoto.Image=headerStyle.image or normalHeader;headerPhoto.ImageColor3=headerStyle.tint or Color3.new(1,1,1) end
        return true
    end
    window._setProfileAvatarStyle=function(style)
        local nextStyle=styleFrom(style);if not nextStyle then return false end
        detailStyle=nextStyle
        picture.BackgroundColor3=detailStyle.background or window.theme.ContentColor
        detailRing.Color=detailStyle.rim or window.theme.SurfaceStroke
        initialLarge.TextColor3=portraitInk(window.theme.ContentColor)
        if detailPhoto then detailPhoto.Image=detailStyle.image or normalDetail;detailPhoto.ImageColor3=detailStyle.tint or Color3.new(1,1,1) end
        return true
    end
    window._setHeaderAvatarSize=function(size)
        if size~=nil and (not finite(size) or size<=0) then return false end
        local d=if size then math.clamp(size,20,math.max(20,math.min(40,window.layout.topbarHeight-12))) else 28
        d=math.floor(d+.5)
        button.Size=UDim2.fromOffset(d,d)
        headerInitial.TextSize=math.clamp(math.floor(d*.46+.5),10,18)
        reflow(window);return true
    end
    local function detailInk(entry,which,content)
        local bg=window.theme.StatBackground:Lerp(content,.06)
        local wanted=entry[which] or (if which=="labelColor" then content:Lerp(bg,.20) else content)
        return readable(bg,wanted,content)
    end
    local rowPool={}
    for i=1,24 do
        local row=window:Create("Frame",{
            Name="ProfileDetail"..i,Size=UDim2.new(1,0,0,25),Position=UDim2.fromOffset(0,54+(i-1)*28),
            BackgroundTransparency=.94,BorderSizePixel=0,ZIndex=2012,Visible=false,Parent=identity,
        },{BackgroundColor3="ContentColor"})
        window:Create("UICorner",{CornerRadius=UDim.new(0,6),Parent=row})
        local label=text(row,"Label","",UDim2.fromOffset(6,0),UDim2.new(.49,-8,1,0),12,0,"Font")
        local value=text(row,"Value","",UDim2.new(.49,0,0,0),UDim2.new(.51,-6,1,0),12,0,"Font")
        value.TextXAlignment=Enum.TextXAlignment.Right
        local entry={row=row,label=label,value=value}
        rowPool[i]=entry
        window.themeProperties[label].TextColor3={"ContentColor",function(content)return detailInk(entry,"labelColor",content)end}
        window.themeProperties[value].TextColor3={"ContentColor",function(content)return detailInk(entry,"valueColor",content)end}
    end
    local rows={}
    local opened=false
    local requestedWidth,requestedHeight,requestedAvatar
    local function validSize(v) return v==nil or (type(v)=="number" and v==v and math.abs(v)<math.huge and v>0) end
    local function position()
        if window.unloaded then return end
        local sz=window.main.AbsoluteSize
        local maxW,maxH=math.max(1,sz.X-28),math.max(1,sz.Y-28)
        local w=math.max(1,math.min(requestedWidth or (if #rows>10 then 720 else 430),maxW))
        local bodyW=math.max(1,w-28)
        local narrow=w<318
        local cols=if #rows>10 and not narrow and bodyW>=370 then 2 else 1
        local rowsPerCol=if cols==2 then math.max(10,math.ceil(#rows/2)) else math.max(1,#rows)
        local headerSize=math.min(requestedAvatar or 64,math.max(1,bodyW-185),92)
        local rowsTop=if cols==2 then math.max(54,headerSize+12) else 54
        local identityHeight=math.max(58,rowsTop+rowsPerCol*28)
        local firstCount=math.min(#rows,rowsPerCol)
        local contextCenter=rowsTop+firstCount*28/2
        local avatarSize
        local bodyHeight
        if narrow then
            avatarSize=math.max(1,math.min(requestedAvatar or 88,bodyW-12,108))
            bodyHeight=identityHeight+avatarSize+12
        elseif cols==2 then
            avatarSize=headerSize
            bodyHeight=math.max(identityHeight,headerSize+12)
        else
            local idealVisible=math.min(identityHeight,math.max(1,(requestedHeight or maxH)-48))
            avatarSize=math.max(1,math.min(requestedAvatar or math.clamp(math.floor(idealVisible*.43),64,160),math.max(1,bodyW-190),math.max(1,(requestedHeight or maxH)-48)))
            bodyHeight=math.max(identityHeight,contextCenter+avatarSize/2,avatarSize)
        end
        local h=math.max(1,math.min(requestedHeight or bodyHeight+48,maxH))
        local visibleHeight=math.max(1,h-48)
        panel.Size=UDim2.fromOffset(w,h)
        picture.Size=UDim2.fromOffset(avatarSize,avatarSize)
        display.Size=UDim2.new(1,0,0,25);username.Size=UDim2.new(1,0,0,17)
        if narrow then
            picture.Parent=body;picture.AnchorPoint=Vector2.new(.5,0);picture.Position=UDim2.new(.5,0,0,0)
            identity.Position=UDim2.fromOffset(0,avatarSize+12);identity.Size=UDim2.new(1,-6,0,identityHeight)
        elseif cols==2 then
            picture.Parent=body;picture.AnchorPoint=Vector2.new(0,0)
            identity.Position=UDim2.fromOffset(0,0);identity.Size=UDim2.new(1,-5,0,identityHeight)
            local textWidth=math.max(display.TextBounds.X,username.TextBounds.X)
            local portraitX=math.clamp(math.ceil(textWidth)+16,100,math.max(100,bodyW-avatarSize-42))
            picture.Position=UDim2.fromOffset(portraitX,0)
            display.Size=UDim2.fromOffset(portraitX-10,25);username.Size=UDim2.fromOffset(portraitX-10,17)
        else
            local portraitCenter=if bodyHeight>visibleHeight then math.min(contextCenter,visibleHeight/2) else contextCenter
            avatarSize=math.min(avatarSize,visibleHeight)
            portraitCenter=math.clamp(portraitCenter,avatarSize/2,math.max(avatarSize/2,visibleHeight-avatarSize/2))
            picture.Size=UDim2.fromOffset(avatarSize,avatarSize)
            picture.Parent=panel;picture.AnchorPoint=Vector2.new(1,.5)
            picture.Position=UDim2.new(1,-20,0,38+portraitCenter)
            identity.Position=UDim2.fromOffset(0,0);identity.Size=UDim2.new(1,-avatarSize-28,0,identityHeight)
        end
        for i,item in ipairs(rowPool) do
            if i<=#rows then
                local col=math.floor((i-1)/rowsPerCol)
                item.row.Position=UDim2.new(col/cols,if col>0 then 5 else 0,0,rowsTop+(i-1)%rowsPerCol*28)
                item.row.Size=UDim2.new(1/cols,if cols>1 then -6 else 0,0,25)
            end
        end
        body.CanvasSize=UDim2.fromOffset(0,bodyHeight)
        body.CanvasPosition=Vector2.new(0,math.clamp(body.CanvasPosition.Y,0,math.max(0,bodyHeight-math.max(0,h-48))))
    end
    window._setProfileSize=function(width,height)
        if not validSize(width) or not validSize(height) then return false end
        requestedWidth=if width then math.clamp(width,280,900) else nil
        requestedHeight=if height then math.clamp(height,150,850) else nil
        position();return true
    end
    window._setProfileAvatarSize=function(size)
        if not validSize(size) then return false end
        requestedAvatar=if size then math.clamp(size,48,180) else nil
        position();return true
    end
    window._setProfileDetails=function(items)
        if type(items)~="table" then return false end
        table.clear(rows)
        for i=1,math.min(#items,24) do
            local item=items[i]
            if type(item)=="table" and type(item.label)=="string" and (type(item.value)=="string" or type(item.value)=="number") then
                local function safeText(v,limit)
                    if not utf8.len(v) then return "" end
                    local index=utf8.offset(v,limit+1)
                    return if index then v:sub(1,index-1) else v
                end
                local common=if typeof(item.color)=="Color3" then item.color else nil
                table.insert(rows,{label=safeText(item.label,80),value=safeText(tostring(item.value),120),
                    labelColor=if typeof(item.labelColor)=="Color3" then item.labelColor else common,
                    valueColor=if typeof(item.valueColor)=="Color3" then item.valueColor else common})
            end
        end
        for i,row in ipairs(rowPool) do
            row.row.Visible=rows[i]~=nil
            row.labelColor=rows[i] and rows[i].labelColor or nil
            row.valueColor=rows[i] and rows[i].valueColor or nil
            if rows[i] then
                row.label.Text=rows[i].label;row.value.Text=rows[i].value
                row.label.TextColor3=detailInk(row,"labelColor",window.theme.ContentColor)
                row.value.TextColor3=detailInk(row,"valueColor",window.theme.ContentColor)
            end
        end
        position()
        return true
    end
    local scale=window:Create("UIScale",{Scale=1,Parent=panel})
    local baseline={}
    local function capture(object)
        if object:IsA("GuiObject") then
            local props={BackgroundTransparency=object.BackgroundTransparency}
            if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then props.TextTransparency=object.TextTransparency end
            if object:IsA("ImageLabel") or object:IsA("ImageButton") then props.ImageTransparency=object.ImageTransparency end
            baseline[object]=props
        elseif object:IsA("UIStroke") then baseline[object]={Transparency=object.Transparency} end
    end
    capture(panel);capture(backdrop)
    for _,object in ipairs(panel:GetDescendants()) do capture(object) end
    local tweens={}
    local epoch=0
    local closing=false
    local function cancel()
        epoch+=1
        for _,tween in ipairs(tweens) do tween:Cancel();tween:Destroy() end
        table.clear(tweens)
    end
    local function paint(show,animate)
        for object,props in pairs(baseline) do
            if object.Parent then
                local targets={}
                for key,value in pairs(props) do targets[key]=if show then value else 1 end
                local visible=true
                local cursor=object
                while cursor and cursor~=panel and cursor~=backdrop do
                    if cursor:IsA("GuiObject") and not cursor.Visible then visible=false;break end
                    cursor=cursor.Parent
                end
                if animate and visible then
                    local info=if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("ImageLabel") or object:IsA("ImageButton") then PROFILE_CONTENT else PROFILE_SURFACE
                    local tween=TweenService:Create(object,info,targets);table.insert(tweens,tween);tween:Play()
                else for key,value in pairs(targets) do object[key]=value end end
            end
        end
    end
    local function motion(show)
        local pos=UDim2.new(.5,0,.5,if show then 0 else 15)
        for _,pair in ipairs({{panel,{Position=pos}},{scale,{Scale=if show then 1 else .94}}}) do
            local tween=TweenService:Create(pair[1],PROFILE_GROW,pair[2]);table.insert(tweens,tween);tween:Play()
        end
    end
    local function finish()
        cancel();opened=false;closing=false;window._profileDetailOpen=false
        for _,grip in ipairs(window._resizeGrips or {}) do grip.ZIndex=130;grip.Size=UDim2.fromOffset(16,16) end
        if panel.Parent then
            panel.Visible=false;backdrop.Visible=false;paint(true,false)
            panel.Position=UDim2.fromScale(.5,.5);scale.Scale=1
        end
    end
    local function close(immediate)
        if not opened then return end
        if immediate or window.settings.reducedMotion or window.unloaded then finish();return end
        if closing then return end
        cancel();closing=true
        local token=epoch
        paint(false,true);motion(false)
        task.delay(.62,function()if token==epoch and closing and not window.unloaded then finish() end end)
    end
    window._closeTopProfile=function()close(true)end
    window._profileMotion=function()
        if closing then finish()
        elseif opened then cancel();paint(true,false);panel.Position=UDim2.fromScale(.5,.5);scale.Scale=1 end
    end
    window:Connect(dismiss.Activated,function()close(false)end)
    window:Connect(button.Activated,function()
        if opened then return
        elseif window:_interactive() and not window.minimised and not window.hidden then
            if window._infoManager then window._infoManager:Close(true) end
            if window._searching or window._searchClosing then require(script.Parent.search).close(window,{animate=false}) end
            cancel();opened=true;closing=false;window._profileDetailOpen=true;position()
            for _,grip in ipairs(window._resizeGrips or {}) do grip.ZIndex=2021;grip.Size=UDim2.fromOffset(12,12) end
            body.CanvasPosition=Vector2.new(0,0);backdrop.Visible=true;panel.Visible=true
            if window.settings.reducedMotion then
                paint(true,false);panel.Position=UDim2.fromScale(.5,.5);scale.Scale=1
            else
                paint(false,false);panel.Position=UDim2.new(.5,0,.5,15);scale.Scale=.94
                paint(true,true);motion(true)
            end
        end
    end)
    window:Connect(window.main:GetPropertyChangedSignal("AbsoluteSize"),function() reflow(window);if opened then position() end end)
    window:Connect(window.titleContainer:GetPropertyChangedSignal("AbsoluteSize"),function() reflow(window) end)
    window:Connect(window.tagContainer:GetPropertyChangedSignal("AbsoluteSize"),function() reflow(window) end)
    window:Connect(window.tagContainer:GetPropertyChangedSignal("Visible"),function() reflow(window) end)
    window:Connect(window.actionContainer:GetPropertyChangedSignal("AbsoluteSize"),function() reflow(window) end)

end

function profileResize.mount(window)
    window._profileResizeShown=false
    local player=variables.localPlayer
    if window.layout.mode=="top" and player then mountAvatar(window,player) end

    -- Invisible corner hit areas; the original visible white bottom drag bar is untouched.
    local inputService=variables.userInputService
    local grab, origin, originalSize, edgeX, topY, side, grabState
    local function stop()
        grab=nil
        window._resizing=false
        if grabState then window:Disconnect(grabState);grabState=nil end
    end
    window._resizeStop=stop
    local function makeGrip(left)
        local g=window:Create("TextButton", {
            Name=if left then "ResizeGripLeft" else "ResizeGrip", Text="", AutoButtonColor=false,
            BackgroundTransparency=1, BorderSizePixel=0, Active=true, Selectable=false,
            AnchorPoint=Vector2.new(if left then 0 else 1,1),
            Position=if left then UDim2.new(0,0,1,0) else UDim2.new(1,0,1,0),
            Size=UDim2.fromOffset(16,16), ZIndex=130, Visible=false, Parent=window.main,
        })
        window:Connect(g.InputBegan,function(input)
            local kind=input.UserInputType
            if grab and (not pointer.held(grab) or grab.UserInputState==Enum.UserInputState.End) then stop() end
            if grab or window._searching or window._searchClosing or window._moving or window.minimised or window.unloaded or not window:_interactive()
                or (kind~=Enum.UserInputType.MouseButton1 and kind~=Enum.UserInputType.Touch) then return end
            grab=input; side=if left then -1 else 1; window._resizing=true
            grabState=window:Connect(input:GetPropertyChangedSignal("UserInputState"),function()
                if input.UserInputState==Enum.UserInputState.Cancel or input.UserInputState==Enum.UserInputState.End then stop() end
            end)
            origin=pointer.position(input)
            originalSize=Vector2.new(window.size.X.Offset,window.size.Y.Offset)
            local p,screen=window.main.Position,window.screenGui.AbsoluteSize
            local center=Vector2.new(p.X.Scale*screen.X+p.X.Offset,p.Y.Scale*screen.Y+p.Y.Offset)
            edgeX=center.X-side*originalSize.X/2
            topY=center.Y-originalSize.Y/2
        end)
        return g
    end
    window._resizeGripLeft=makeGrip(true)
    window._resizeGrip=makeGrip(false)
    window._resizeGrips={window._resizeGripLeft,window._resizeGrip}
    window:Connect(inputService.InputChanged,function(input)
        if not grab then return end
        if window.unloaded or window.minimised or not window:_interactive() or not pointer.held(grab)
            or grab.UserInputState==Enum.UserInputState.End then stop();return end
        local mouse=grab.UserInputType==Enum.UserInputType.MouseButton1
        if input~=grab and not (mouse and input.UserInputType==Enum.UserInputType.MouseMovement) then return end
        if mouse and not inputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then stop();return end
        local delta=pointer.position(grab)-origin
        local screen=window.screenGui.AbsoluteSize
        if screen.X<200 or screen.Y<200 then stop();return end
        local profile=sizing.profile(window.layout.mode)
        local globalX,globalY=math.max(1,screen.X-36),math.max(1,screen.Y-88)
        local minX,minY=math.min(profile.minSize.X,globalX),math.min(profile.minSize.Y,globalY)
        local maxX=math.max(minX,math.min(globalX,if side==1 then screen.X-8-edgeX else edgeX-8))
        local maxY=math.max(minY,math.min(globalY,screen.Y-28-topY))
        local req=Vector2.new(math.clamp(originalSize.X+side*delta.X,minX,maxX),
            math.clamp(originalSize.Y+delta.Y,minY,maxY))
        if profileResize.setSize(window,req) then
            local actual=Vector2.new(window.size.X.Offset,window.size.Y.Offset)
            local safe=window:_safeCenter(Vector2.new(edgeX+side*actual.X/2,topY+actual.Y/2),actual)
            window.main.Position=UDim2.fromOffset(safe.X,safe.Y)
            window:_syncDragBar()
        end
    end)
    window:Connect(inputService.InputEnded,function(input)
        if grab and pointer.releases(grab,input) then stop() end
    end)
    window:Connect(inputService.WindowFocusReleased,stop)
    window:Connect(window.screenGui:GetPropertyChangedSignal("AbsoluteSize"),stop)
end
return profileResize
