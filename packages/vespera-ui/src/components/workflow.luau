--!nonstrict
-- Copyright (c) 2026 Corridon Capital (Rayfield-compatible Studio addition).
-- This Source Code Form is subject to MPL-2.0: https://mozilla.org/MPL/2.0/
-- Original responsive infographic; native local UI state only, no external work.
local Workflow={}
local TweenService=game:GetService("TweenService")
local valueEvents=require(script.Parent.Parent.utility.valueEvents)
local function assetUri(v)
    if type(v)=="number" and v>0 and v<math.huge and v%1==0 then return "rbxassetid://"..string.format("%.0f",v) end
    if type(v)=="string" and v:match("^rbxassetid://%d+$") and tonumber(v:sub(14)) and tonumber(v:sub(14))>0 then return v end
    return nil
end
local function luminance(c)
    local function channel(x) return if x<=.04045 then x/12.92 else ((x+.055)/1.055)^2.4 end
    return .2126*channel(c.R)+.7152*channel(c.G)+.0722*channel(c.B)
end
local function contrast(a,b)
    local x,y=luminance(a),luminance(b)
    return (math.max(x,y)+.05)/(math.min(x,y)+.05)
end
local function ink(bg,wanted)
    if contrast(bg,wanted)>=4.5 then return wanted end
    local black,white=Color3.new(0,0,0),Color3.new(1,1,1)
    return if contrast(bg,black)>contrast(bg,white) then black else white
end
local labels={"Plan","Build","Review","Done"}
local accents={
    Color3.fromRGB(117,164,206), Color3.fromRGB(123,201,201),
    Color3.fromRGB(224,138,175), Color3.fromRGB(23,153,110),
}
local icons={100604009889706,84750991656135,85925158736685,125823673784681}
local function make(class, parent, props)
    local object=Instance.new(class)
    for k,v in pairs(props) do object[k]=v end
    object.Parent=parent
    return object
end

function Workflow.mount(tab, window, options)
    local ownerTab=tab;while ownerTab.__type=="Group" do ownerTab=ownerTab.tab end
    options=options or {}
    local stageIcons=table.clone(icons)
    if type(options.icons)=="table" then for i=1,4 do stageIcons[i]=assetUri(options.icons[i]) or stageIcons[i] end end
    local nodes,strokes,titles,glyphs,borders,links,grads,metricValues={},{},{},{},{},{},{},{}
    local metricHeads={}
    local stageColors=table.clone(accents)
    local function setColors(values)
        if type(values)~="table" then return false end
        for i=1,4 do if typeof(values[i])~="Color3" then return false end end
        for i=1,4 do stageColors[i]=values[i] end
        return true
    end
    if options.stageColors then setColors(options.stageColors) end
    local outlineEnabled=options.outline~=false
    local details=if type(options.details)=="table" then options.details else {"Plan local sample steps.","Build a local mock preview.","Review the sample state and progress.","All sample checkpoints completed."}
    local connectorColor=if typeof(options.connectorColor)=="Color3" then options.connectorColor else Color3.fromRGB(23,153,110)
    local detailOverride=if type(options.detail)=="string" then options.detail else nil
    local detailLabel
    local fills,nodeScales={},{}
    local linkTween,popTween,transitionGeneration=nil,nil,0
    local function cancelTransition(snap,stage)
        transitionGeneration+=1
        if linkTween then linkTween:Cancel();linkTween:Destroy();linkTween=nil end
        if popTween then popTween:Cancel();popTween:Destroy();popTween=nil end
        for _,scale in ipairs(nodeScales) do scale.Scale=1 end
        if snap then for i,fill in ipairs(fills) do fill.Size=UDim2.fromScale(if i<stage then 1 else 0,1) end end
    end
    local progress,status
    local rings,ringStrokes,ringGradients={},{},{}
    local pace,activeStage=1,1
    local activeTween,stageTween
    local ringKey
    local syncRing, syncMonitor
    local previousStage
    local monitorMode=if options.monitor=="Top" or options.monitor=="Automatic" or options.monitor=="Bottom-right" then options.monitor else "Off"
    local monitorToken={};local monitorControl
    local monitorHandle,monitorSuppressed,lastNotified,lastTopStage,bottomHandle
    local function dismissTop()
        if monitorHandle then monitorHandle:Dismiss(false);monitorHandle=nil end
        lastTopStage=nil
    end
    local function dismissBottom()
        local owned=bottomHandle
        bottomHandle=nil
        if owned and not owned._dismissed and not window.unloaded then
            task.spawn(function() if not window.unloaded and not owned._dismissed then owned:_dismiss() end end)
        end
    end
    local function dismissMonitor()
        dismissTop();dismissBottom()
    end
    local function cancelRing()
        if activeTween then activeTween:Cancel();activeTween:Destroy();activeTween=nil end
    end
    local function cancelStage()
        if stageTween then stageTween:Cancel();stageTween:Destroy();stageTween=nil end
    end
    local widget=tab:CreateCustom({
        name=options.name or "Workflow infographic", value=1, forgetState=true, height=if type(options.height)=="number" and options.height==options.height and options.height>0 and options.height<math.huge then math.clamp(options.height,220,620) else 220,
        width=if type(options.width)=="number" and options.width==options.width and options.width>0 and options.width<math.huge then math.clamp(options.width,220,1200) else nil,
        render=function(frame,control)
            local z=math.max(frame.ZIndex,1)
            local panel=make("Frame",frame,{
                Name="WorkflowInfographic",Size=UDim2.fromScale(1,1),BorderSizePixel=0,
                BackgroundTransparency=0,ZIndex=z+1,
            })
            make("UICorner",panel,{CornerRadius=UDim.new(0,12)})
            local rim=make("UIStroke",panel,{Thickness=1,Transparency=.48})
            make("UIGradient",rim,{
                Rotation=90,Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.1),NumberSequenceKeypoint.new(1,.8)}),
            })
            local sheen=make("Frame",panel,{
                Name="GlassSheen",Position=UDim2.fromOffset(12,8),Size=UDim2.new(1,-24,0,1),
                BackgroundColor3=Color3.new(1,1,1),BackgroundTransparency=.58,BorderSizePixel=0,ZIndex=z+2,
            })
            make("UIGradient",sheen,{
                Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.5,.1),NumberSequenceKeypoint.new(1,1)}),
            })
            for i=1,3 do
                local x=(i-1)/3
                local tile=make("Frame",panel,{
                    Position=UDim2.new(x,8,0,14),Size=UDim2.new(1/3,-16,0,44),
                    BackgroundTransparency=0,BorderSizePixel=0,ZIndex=z+2,
                })
                make("UICorner",tile,{CornerRadius=UDim.new(0,8)})
                metricHeads[i]=make("TextLabel",tile,{
                    Text=({"STAGE","COMPLETE","STATUS"})[i],Position=UDim2.fromOffset(6,3),
                    Size=UDim2.new(1,-12,0,13),TextSize=9,TextXAlignment=Enum.TextXAlignment.Left,
                    TextTruncate=Enum.TextTruncate.AtEnd,BackgroundTransparency=1,ZIndex=z+3,
                })
                metricValues[i]=make("TextLabel",tile,{
                    Text="",Position=UDim2.fromOffset(6,17),Size=UDim2.new(1,-12,0,19),
                    TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,
                    BackgroundTransparency=1,ZIndex=z+3,
                })
            end
            -- Links behind nodes; proportional width avoids negative offsets on mobile.
            for i=1,3 do
                local x=(i-1)/3*.78+.11
                links[i]=make("Frame",panel,{
                    Name="WorkflowLink"..i,Position=UDim2.new(x,0,0,90),
                    Size=UDim2.new(.78/3,0,0,4),BackgroundColor3=Color3.new(1,1,1),
                    BorderSizePixel=0,ZIndex=z+2,
                })
                make("UICorner",links[i],{CornerRadius=UDim.new(1,0)})
                fills[i]=make("Frame",links[i],{Name="CompletedFill",Size=UDim2.fromScale(0,1),
                    BackgroundColor3=Color3.new(1,1,1),BorderSizePixel=0,ZIndex=z+3})
                make("UICorner",fills[i],{CornerRadius=UDim.new(1,0)})
                grads[i]=make("UIGradient",fills[i],{Color=ColorSequence.new(stageColors[i],stageColors[i+1])})
            end
            for i=1,4 do
                local x=(i-1)/3*.78+.11
                nodes[i]=make("Frame",panel,{
                    Name=labels[i],AnchorPoint=Vector2.new(.5,0),Position=UDim2.new(x,0,0,73),
                    Size=UDim2.fromOffset(37,37),BackgroundTransparency=.04,BorderSizePixel=0,ZIndex=z+3,
                })
                make("UICorner",nodes[i],{CornerRadius=UDim.new(0,11)})
                nodeScales[i]=make("UIScale",nodes[i],{Scale=1})
                strokes[i]=make("UIStroke",nodes[i],{Thickness=1,Transparency=.38})
                borders[i]=make("UIGradient",nodes[i],{Rotation=90})
                glyphs[i]=make("TextLabel",nodes[i],{
                    Text=tostring(i),Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
                    TextSize=13,ZIndex=z+4,
                })
                local art=make("ImageLabel",nodes[i],{
                    Name="StageIcon",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
                    Size=UDim2.fromOffset(19,19),Image=assetUri(stageIcons[i]) or "",
                    BackgroundTransparency=1,ZIndex=z+5,
                })
                titles[i]=make("TextLabel",panel,{
                    Text=labels[i],AnchorPoint=Vector2.new(.5,0),Position=UDim2.new(x,0,0,119),
                    Size=UDim2.new(.22,0,0,19),BackgroundTransparency=1,TextSize=11,
                    TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=z+3,
                })
                rings[i]=make("Frame",nodes[i],{
                    Name="ActiveRing",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
                    Size=UDim2.fromOffset(29,29),BackgroundTransparency=1,ZIndex=z+6,Visible=false,
                })
                make("UICorner",rings[i],{CornerRadius=UDim.new(1,0)})
                ringStrokes[i]=make("UIStroke",rings[i],{Thickness=1.6})
                ringGradients[i]=make("UIGradient",ringStrokes[i],{
                    Transparency=NumberSequence.new({
                        NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.4,1),
                        NumberSequenceKeypoint.new(.65,0),NumberSequenceKeypoint.new(1,0),
                    })
                })
                -- Use the native numeric glyph as fallback until the Roblox asset becomes available.
                local function imageReady()
                    glyphs[i].Visible=not art.IsLoaded
                end
                imageReady()
                control:Connect(art:GetPropertyChangedSignal("IsLoaded"),imageReady)
            end
            detailLabel=make("TextLabel",panel,{
                Name="WorkflowDetail",Position=UDim2.fromOffset(12,145),Size=UDim2.new(1,-24,0,43),
                BackgroundTransparency=1,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,
                TextYAlignment=Enum.TextYAlignment.Top,TextSize=12,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=z+3,
            })
            local meter=make("Frame",panel,{
                Name="PaceMeter",Position=UDim2.new(0,12,1,-20),Size=UDim2.new(1,-24,0,7),
                BorderSizePixel=0,ZIndex=z+2,
            })
            make("UICorner",meter,{CornerRadius=UDim.new(1,0)})
            local fill=make("Frame",meter,{Name="Fill",Size=UDim2.new(1/3,0,1,0),BorderSizePixel=0,ZIndex=z+3})
            make("UICorner",fill,{CornerRadius=UDim.new(1,0)})
            syncRing=function()
                if not frame.Parent or not ownerTab.tabPage then cancelRing();return false end
                local page=ownerTab.tabPage
                local layout=window.elementsLayout
                local selectedPage=if layout then layout.CurrentPage==page else page.Visible
                local top=page.AbsolutePosition.Y
                local bottom=top+page.AbsoluteWindowSize.Y
                local rowTop=frame.AbsolutePosition.Y
                local show=not window.unloaded and not window.hidden and not window.minimised
                    and window.selectedTab==ownerTab and selectedPage and page.Visible and window.elements.Visible
                    and frame.Visible and window.main.Visible and rowTop<bottom and rowTop+frame.AbsoluteSize.Y>top
                local key=if show then tostring(activeStage)..":"..tostring(pace)..":"..tostring(window.settings.reducedMotion) else "hidden"
                if key~=ringKey then
                    ringKey=key
                    cancelRing()
                    for i=1,4 do
                        rings[i].Visible=show and i==activeStage and i<4
                        ringGradients[i].Rotation=0
                    end
                    if show and activeStage<4 and not window.settings.reducedMotion then
                        activeTween=TweenService:Create(ringGradients[activeStage],
                            TweenInfo.new(1.6/pace,Enum.EasingStyle.Linear,Enum.EasingDirection.Out,-1),{Rotation=360})
                        activeTween:Play()
                    end
                end
                if not show then
                    cancelStage();cancelTransition(true,activeStage)
                    metricValues[1].Position=UDim2.fromOffset(6,17)
                    metricValues[1].TextTransparency=0
                end
                fill.Size=UDim2.new(pace/3,0,1,0)
                if syncMonitor then window:_queueWorkflowMonitorReconcile() end
                return show
            end
            if window.elementsLayout then
                control:Connect(window.elementsLayout:GetPropertyChangedSignal("CurrentPage"),syncRing)
            end
            control:Connect(ownerTab.tabPage:GetPropertyChangedSignal("Visible"),syncRing)
            control:Connect(ownerTab.tabPage:GetPropertyChangedSignal("CanvasPosition"),syncRing)
            control:Connect(ownerTab.tabPage:GetPropertyChangedSignal("AbsoluteWindowSize"),syncRing)
            control:Connect(window.elements:GetPropertyChangedSignal("Visible"),syncRing)
            control:Connect(frame:GetPropertyChangedSignal("Visible"),syncRing)
            control:Connect(frame:GetPropertyChangedSignal("AbsolutePosition"),syncRing)
            control:Connect(window.main:GetPropertyChangedSignal("Visible"),syncRing)
            local motionHook=function()
                if window.settings.reducedMotion then
                    cancelTransition(true,activeStage)
                    cancelStage()
                    metricValues[1].Position=UDim2.fromOffset(6,17)
                    metricValues[1].TextTransparency=0
                end
                syncRing()
            end
            window._workflowMotion=motionHook
            return function()
                if window._workflowMonitorHooks then window._workflowMonitorHooks[monitorToken]=nil end;dismissMonitor();cancelRing();cancelStage();cancelTransition(false,activeStage)
                if window._workflowMotion==motionHook then window._workflowMotion=nil end
            end

        end,
        update=function(frame,v,theme)
            local panel=frame:FindFirstChild("WorkflowInfographic")
            local panelFill=theme.StatBackground
            panel.BackgroundColor3=panelFill
            local tileFill=panelFill:Lerp(theme.ContentColor,.07)
            local titleInk=ink(panelFill,theme.ContentColor)
            local meter=panel:FindFirstChild("PaceMeter")
            meter.BackgroundColor3=panelFill:Lerp(titleInk,.12)
            meter.Fill.BackgroundColor3=stageColors[math.clamp(math.floor(v),1,4)]
            local rim=panel:FindFirstChildOfClass("UIStroke")
            if rim then rim.Color=theme.SurfaceStroke;rim.Enabled=outlineEnabled end
            v=math.clamp(math.floor(v),1,4)
            detailLabel.FontFace=theme.Font;detailLabel.TextColor3=titleInk
            detailLabel.Text=string.sub(detailOverride or tostring(details[v] or ""),1,200)
            local values={labels[v], tostring(math.floor((v-1)*100/3+.5)).."%", if v==4 then "Complete" else "Active"}
            for i=1,3 do
                metricHeads[i].FontFace=theme.Font;metricHeads[i].TextColor3=ink(tileFill,theme.ContentColor:Lerp(tileFill,.20))
                metricHeads[i].TextTransparency=0
                metricHeads[i].Parent.BackgroundColor3=tileFill
                metricValues[i].FontFace=theme.TitleFont;metricValues[i].TextColor3=ink(tileFill,theme.ContentColor)
                metricValues[i].Text=values[i]
            end
            for i=1,4 do
                local done=i<v or v==4
                local active=i==v and v<4
                local tint=if done or active then stageColors[i] else theme.NeutralButton
                local hi=panelFill:Lerp(tint,if active then .27 elseif done then .15 else .08)
                local nodeInk=ink(panelFill,theme.ContentColor)
                if contrast(hi,nodeInk)<4.5 then hi=panelFill end
                nodes[i].BackgroundColor3=Color3.new(1,1,1)
                nodes[i].BackgroundTransparency=0
                borders[i].Color=ColorSequence.new(hi,panelFill)
                ringStrokes[i].Color=ink(hi,tint)
                strokes[i].Enabled=outlineEnabled;strokes[i].Color=tint;strokes[i].Transparency=if active then .14 elseif done then .38 else .75
                glyphs[i].FontFace=theme.TitleFont;glyphs[i].TextColor3=nodeInk
                local art=nodes[i]:FindFirstChild("StageIcon")
                if art then art.ImageColor3=if type(options.icons)=="table" and assetUri(options.icons[i]) then Color3.new(1,1,1) else nodeInk;glyphs[i].Visible=not art.IsLoaded end
                titles[i].FontFace=theme.Font;titles[i].TextColor3=ink(panelFill,if i>v then titleInk:Lerp(panelFill,.20) else titleInk)
                titles[i].TextTransparency=0
                if i<4 then
                    links[i].BackgroundColor3=panelFill:Lerp(titleInk,.16)
                    links[i].BackgroundTransparency=0
                    grads[i].Color=ColorSequence.new(stageColors[i]:Lerp(connectorColor,.55),connectorColor)
                end
            end
            activeStage=v
            local shown=syncRing and syncRing()
            if previousStage==nil then
                cancelTransition(true,v)
            elseif previousStage~=v then
                local old=previousStage
                cancelTransition(true,old)
                if shown and not window.settings.reducedMotion and v==old+1 then
                    local generation=transitionGeneration
                    linkTween=TweenService:Create(fills[old],TweenInfo.new(.28,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{Size=UDim2.fromScale(1,1)})
                    linkTween:Play()
                    task.delay(.29,function()
                        if generation~=transitionGeneration or not frame.Parent or window.unloaded or window.settings.reducedMotion then return end
                        nodeScales[v].Scale=.88
                        popTween=TweenService:Create(nodeScales[v],TweenInfo.new(.20,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),{Scale=1})
                        popTween:Play()
                    end)
                else cancelTransition(true,v) end
            end
            if previousStage and previousStage~=v then
                cancelStage()
                local metric=metricValues[1]
                metric.Position=UDim2.fromOffset(6,17)
                metric.TextTransparency=0
                if shown and not window.settings.reducedMotion then
                    metric.Position=UDim2.fromOffset(6,21)
                    metric.TextTransparency=.25
                    stageTween=TweenService:Create(metric,TweenInfo.new(.16,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),
                        {Position=UDim2.fromOffset(6,17),TextTransparency=0})
                    stageTween:Play()
                end
            end
            previousStage=v
        end,
    })
    progress=tab:CreateProgress({
        name="Workflow completion",steps=3,value=0,
        description="Fictional workflow; manually advance each checkpoint.",
    })
    tab:CreateSlider({name="Demo pace",range={1,3},increment=1,value=1,
        description="Visual mock pace only; changes indicator speed.",callback=function(v)
            pace=math.clamp(v,1,3)
            if syncRing then syncRing() end
        end})
    status=tab:CreateText({name="Current stage",text="Plan • Ready"})
    local function setStage(v)
        if widget._destroyed or window.unloaded then return false end
        if type(v)~="number" or v~=v or math.abs(v)==math.huge then return false end
        v=math.clamp(math.floor(v),1,4)
        widget:Set(v);progress:Set(v-1)
        status:Set(labels[v]..(if v==1 then " • Ready" elseif v==4 then " • Complete" else " • In progress"))
        if type(options.onStageChanged)=="function" then
            local ok,err=pcall(options.onStageChanged,v)
            if not ok then warn("Workflow stage callback:",err) end
        end
        return true
    end
    tab:CreateButton({name="Advance checkpoint",callback=function()setStage(math.min(widget.value+1,4))end})
    tab:CreateButton({name="Reset workflow",callback=function()setStage(1)end})
    syncMonitor=function()
        if window.unloaded or widget._destroyed then dismissMonitor();return end
        if not window.hasShownOnce then return end
        local away=window.hidden or window.minimised or window.selectedTab~=ownerTab
        if not away then lastNotified=nil;monitorSuppressed=false;dismissMonitor();return end
        if monitorMode=="Off" or monitorSuppressed then dismissMonitor();return end
        local title="Local workflow"
        local stage=labels[activeStage]
        local pct=(activeStage-1)/3
        if monitorMode=="Top" or monitorMode=="Automatic" then
            dismissBottom()
            if monitorHandle and (monitorHandle._dismissed or monitorHandle._closing) then monitorHandle=nil;lastTopStage=nil end
            -- Never displace unrelated caller activity.
            if window._activity and window._activity~=monitorHandle then return end
            if monitorHandle then
                if lastTopStage~=activeStage then monitorHandle:Update({Title=title,Status=stage,Progress=pct});lastTopStage=activeStage end
            else
                monitorHandle=window:ShowActivity({Title=title,Status=stage,Progress=pct,
                    Expanded=false,OnCancel=function() monitorSuppressed=true;monitorHandle=nil;lastTopStage=nil end})
                lastTopStage=activeStage
            end
        elseif monitorMode=="Bottom-right" then
            dismissTop()
            if lastNotified~=activeStage then
                dismissBottom();lastNotified=activeStage
                bottomHandle=window:Notify({title=title,content=stage.." · "..math.floor(pct*100+.5).."%",duration=4})
            end
        end
    end
    window._workflowMonitorHooks=window._workflowMonitorHooks or {}
    window._workflowMonitorHooks[monitorToken]=syncMonitor
    window:_queueWorkflowMonitorReconcile()
    local handle={Widget=widget}
    local function sizeValue(v) return v==nil or (type(v)=="number" and v==v and math.abs(v)<math.huge and v>0) end
    function handle:SetSize(width,height)
        if widget._destroyed or window.unloaded or not sizeValue(width) or not sizeValue(height) then return false end
        return widget:SetSize(if width then math.clamp(width,220,1200) else nil,if height then math.clamp(height,220,620) else 220)
    end
    function handle:SetHeight(height) return self:SetSize(widget._requestedWidth,height) end
    function handle:SetWidth(width) return self:SetSize(width,widget._requestedHeight) end
    function handle:GetSize() return widget:GetSize() end
    function handle:SetStage(v) return setStage(v) end
    function handle:GetStage() return widget.value end
    function handle:SetStageColors(colors)
        if widget._destroyed or window.unloaded or not setColors(colors) then return false end
        widget:_refreshTheme();return true
    end
    function handle:SetOutline(enabled)
        if type(enabled)~="boolean" or widget._destroyed then return false end
        outlineEnabled=enabled;widget:_refreshTheme();return true
    end
    function handle:GetOutline() return outlineEnabled
    end
    function handle:SetMonitor(mode)
        if widget._destroyed or window.unloaded then return false end
        if mode~="Top" and mode~="Automatic" and mode~="Bottom-right" and mode~="Off" then return false end
        if monitorMode~=mode then
            monitorMode=mode;monitorSuppressed=false;lastNotified=nil;dismissMonitor()
            if monitorControl and not monitorControl._destroyed and monitorControl.value[1]~=mode then monitorControl:Set(mode,true) end
        end
        window:_queueWorkflowMonitorReconcile();return true
    end
    function handle:SetConnectorColor(color)
        if typeof(color)~="Color3" or widget._destroyed or window.unloaded then return false end
        connectorColor=color;widget:_refreshTheme();return true
    end
    function handle:SetDetail(text)
        if type(text)~="string" or widget._destroyed then return false end
        detailOverride=string.sub(text,1,200);widget:_refreshTheme();return true
    end
    local outlineControl=tab:CreateToggle({name="Workflow outline",value=outlineEnabled,description="Show subtle card and stage outlines.",forgetState=true})
    handle.OutlineControl=outlineControl
    local setOutline=handle.SetOutline
    function handle:SetOutline(enabled)
        local changed=self:GetOutline()~=enabled
        if not setOutline(self,enabled) then return false end
        if outlineControl and not outlineControl._destroyed and outlineControl.value~=enabled then outlineControl:Set(enabled,true) end
        if changed and type(options.onOutlineChanged)=="function" then pcall(options.onOutlineChanged,enabled) end
        return true
    end
    if outlineControl then
        outlineControl._dependencies=outlineControl._dependencies or {}
        table.insert(outlineControl._dependencies,valueEvents.observe(outlineControl,function(value)
            if handle:GetOutline()~=value then handle:SetOutline(value) end
        end))
    end
    function handle:GetMonitor()return monitorMode end
    monitorControl=tab:CreateDropdown({name="Workflow monitor",options={"Off","Automatic","Top","Bottom-right"},value=monitorMode,forgetState=true,
        description="Local status while another tab is selected or this window is hidden."})
    handle.MonitorControl=monitorControl
    if monitorControl then
        monitorControl._dependencies=monitorControl._dependencies or {}
        table.insert(monitorControl._dependencies,valueEvents.observe(monitorControl,function(mode)if mode~=monitorMode then handle:SetMonitor(mode)end end))
    end
    return handle
end
return Workflow
