--!nonstrict
-- Copyright (c) 2026 Corridon Capital (Rayfield-compatible Studio addition).
-- This Source Code Form is subject to MPL-2.0: https://mozilla.org/MPL/2.0/
-- Original native stage-progress presentation, inspired by the user's visual reference.
-- Caller-provided local UI state only. No automation, network, game inspection or external work.
local StageProgress={}
local TS=game:GetService("TweenService")
local valueEvents=require(script.Parent.Parent.utility.valueEvents)
local function assetUri(v)
    if type(v)=="number" and v>0 and v<math.huge and v%1==0 then return "rbxassetid://"..string.format("%.0f",v) end
    if type(v)=="string" and v:match("^rbxassetid://%d+$") and tonumber(v:sub(14)) and tonumber(v:sub(14))>0 then return v end
    return nil
end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function cut(v,fallback)
    if type(v)~="string" or not utf8.len(v) then return fallback end
    local index=utf8.offset(v,81)
    return if index then v:sub(1,index-1) else v
end
local function luminance(c)
    local function ch(x) return if x<=.04045 then x/12.92 else ((x+.055)/1.055)^2.4 end
    return .2126*ch(c.R)+.7152*ch(c.G)+.0722*ch(c.B)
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
local function make(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props) do o[k]=v end
    o.Parent=parent
    return o
end
local function round(parent,radius) return make("UICorner",parent,{CornerRadius=radius}) end
local function line(parent,segments,x1,y1,x2,y2,thickness,z)
    local d=Vector2.new(x2-x1,y2-y1)
    local f=make("Frame",parent,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromOffset((x1+x2)/2,(y1+y2)/2),
        Size=UDim2.fromOffset(d.Magnitude,thickness),Rotation=math.deg(math.atan2(d.Y,d.X)),BorderSizePixel=0,ZIndex=z})
    round(f,UDim.new(1,0));table.insert(segments,{object=f,property="BackgroundColor3"})
end
local function circle(parent,segments,x,y,w,z)
    local f=make("Frame",parent,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,w),BackgroundTransparency=1,ZIndex=z})
    round(f,UDim.new(1,0))
    local s=make("UIStroke",f,{Thickness=1.5,Transparency=0})
    table.insert(segments,{object=s,property="Color"})
end
local function glyph(parent,kind,z)
    local parts={}
    local function l(x1,y1,x2,y2)line(parent,parts,x1,y1,x2,y2,1.5,z)end
    if kind=="ready" then circle(parent,parts,3,3,12,z);circle(parent,parts,7,7,4,z)
    elseif kind=="plan" then
        for i=0,2 do l(3,4+i*5,5,4+i*5);l(8,4+i*5,15,4+i*5) end
    elseif kind=="build" then
        l(3,3,15,3);l(15,3,15,15);l(15,15,3,15);l(3,15,3,3);l(3,9,15,9);l(9,3,9,15)
    elseif kind=="review" then circle(parent,parts,2,2,10,z);l(11,11,16,16)
    elseif kind=="done" then l(3,10,7,14);l(7,14,16,4)
    else circle(parent,parts,3,3,12,z);l(9,6,9,12) end
    return parts
end
local defaults={
    {label="Ready",glyph="ready"},{label="Plan",glyph="plan"},{label="Build",glyph="build"},
    {label="Review",glyph="review"},{label="Done",glyph="done"},
}
local function stagesFrom(input)
    if input==nil then input=defaults end
    if type(input)~="table" or #input<1 or #input>8 then return nil end
    local count=0
    for k in pairs(input) do if not finite(k) or k%1~=0 or k<1 or k>#input then return nil end;count+=1 end
    if count~=#input then return nil end
    local result={}
    for i,v in ipairs(input) do
        if type(v)=="string" then v={label=v} end
        if type(v)~="table" or type(v.label)~="string" or v.label=="" then return nil end
        result[i]={label=cut(v.label,"Stage "..i),glyph=if type(v.glyph)=="string" then v.glyph else "dot",
            icon=assetUri(v.image or v.Image or v.icon or v.Icon),art=assetUri(v.image or v.Image)~=nil,
            color=if typeof(v.color)=="Color3" then v.color else nil}
    end
    return result
end
function StageProgress.mount(tab,window,options)
    local ownerTab=tab;while ownerTab.__type=="Group" do ownerTab=ownerTab.tab end
    options=if type(options)=="table" then options else {}
    local stages=stagesFrom(options.stages)
    assert(stages,"StageProgress expects 1 to 8 dense caller-defined stages")
    local count=#stages
    local active=1
    local fraction=0
    local state="ready"
    local pace=1
    local outline=options.outline~=false
    local spinnerEnabled=options.activeSpinner==true
    local spinnerPrimary=if typeof(options.spinnerColor)=="Color3" then options.spinnerColor else nil
    local spinnerSecondary=if typeof(options.spinnerSecondaryColor)=="Color3" then options.spinnerSecondaryColor else nil
    local spinnerTween,spinnerNode
    local connector=if typeof(options.connectorColor)=="Color3" then options.connectorColor else nil
    local nodes={}
    local panel,rim,header,track,fill,headerParts,frameRef,controlRef,widget
    local theme=window.theme
    local alive=true
    local tweens={}
    local fillTween
    local motionToken={}
    local lastVisible
    local function cancelFill()
        if fillTween then fillTween:Cancel();fillTween:Destroy();fillTween=nil end
    end
    local function cancel()
        cancelFill()
        for _,t in ipairs(tweens) do t:Cancel();t:Destroy() end
        table.clear(tweens)
    end
    local function tween(obj,props,time,animate)
        if not animate then for k,v in pairs(props) do obj[k]=v end;return end
        local t=TS:Create(obj,TweenInfo.new(time/pace,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out),props)
        table.insert(tweens,t);t:Play()
    end
    local function visible()
        if not alive or not frameRef or not frameRef.Parent or window.unloaded or window.hidden or window.minimised
            or not window.main.Visible or window.selectedTab~=ownerTab or not frameRef.Visible or not window.elements.Visible or not ownerTab.tabPage.Visible then return false end
        local ancestor=frameRef.Parent
        while ancestor and ancestor~=ownerTab.tabPage do if ancestor:IsA("GuiObject") and not ancestor.Visible then return false end;ancestor=ancestor.Parent end
        local layout=window.elementsLayout
        if layout and layout.CurrentPage~=ownerTab.tabPage then return false end
        local top=ownerTab.tabPage.AbsolutePosition.Y;local bottom=top+ownerTab.tabPage.AbsoluteWindowSize.Y
        local y=frameRef.AbsolutePosition.Y
        return y<bottom and y+frameRef.AbsoluteSize.Y>top
    end
    local function stopSpinner()
        if spinnerTween then spinnerTween:Cancel();spinnerTween:Destroy();spinnerTween=nil end
        if spinnerNode and spinnerNode.spinnerGradient then spinnerNode.spinnerGradient.Rotation=0 end
        spinnerNode=nil
    end
    local function syncSpinner()
        local nextNode=if spinnerEnabled and state=="active" and visible() then nodes[active] else nil
        local moving=nextNode~=nil and not window.settings.reducedMotion
        if spinnerNode~=nextNode or (spinnerTween~=nil and not moving) then stopSpinner() end
        for _,node in ipairs(nodes) do node.spinner.Visible=node==nextNode end
        if not nextNode then return end
        local color=spinnerPrimary or stages[active].color or connector or theme.AccentColor
        local secondary=spinnerSecondary or color:Lerp(theme.ContentColor,.3)
        nextNode.spinnerGradient.Color=ColorSequence.new(color,secondary)
        if moving and not spinnerTween then
            spinnerNode=nextNode;nextNode.spinnerGradient.Rotation=0
            spinnerTween=TS:Create(nextNode.spinnerGradient,TweenInfo.new(1,Enum.EasingStyle.Linear,Enum.EasingDirection.InOut,-1,false),{Rotation=360})
            spinnerTween:Play()
        elseif not moving then nextNode.spinnerGradient.Rotation=0 end
    end
    local function ratio()
        if count==1 then return if state=="complete" then 1 else fraction end
        return math.clamp((active-1+(if active<count then fraction else 0))/(count-1),0,1)
    end
    local function paintFill(animate)
        if not fill or not alive then return end
        cancelFill()
        local size=UDim2.fromScale(ratio(),1)
        if animate and visible() and not window.settings.reducedMotion then
            fillTween=TS:Create(fill,TweenInfo.new(.30/pace,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out),{Size=size})
            fillTween:Play()
        else fill.Size=size end
    end
    local function reflow()
        if not panel then return end
        local width=panel.AbsoluteSize.X
        local dy=math.max(0,panel.AbsoluteSize.Y-138)/2
        if width<4 then return end
        local diameter=if width<280 then 28 elseif width<340 then 34 else 38
        if count>5 or width<180 then diameter=math.min(diameter,math.max(8,math.floor(width/count)-5)) end
        local margin=if width<280 then math.min(27,math.max(diameter/2+3,width/(2*count))) elseif count==5 and width>=340 then math.clamp(width*.135,36,55) else 36
        margin=math.min(margin,width/2)
        if count==1 then margin=width/2 else diameter=math.min(diameter,math.max(4,(width-2*margin)/(count-1)-4)) end
        track.Position=UDim2.new(0,margin,0,80+dy)
        track.Size=UDim2.new(1,-2*margin,0,2)
        track.Visible=count>1
        for i,node in ipairs(nodes) do
            local t=if count==1 then .5 else (i-1)/(count-1)
            local pos=UDim2.new(t,if count==1 then 0 else margin*(1-2*t),0,80+dy)
            node.circle.Position=pos
            node.circle.Size=UDim2.fromOffset(diameter,diameter)
            node.glyphScale.Scale=diameter/38
            node.label.Position=UDim2.new(t,if count==1 then 0 else margin*(1-2*t),0,106+dy)
            local available=if count==1 then width-24 else math.min((width-2*margin)/(count-1)-4,2*margin-4)
            node.label.Size=UDim2.fromOffset(math.max(4,available),20)
            node.label.TextSize=if width<280 or count>5 then 11 else 12
        end
    end
    local function render(animate,pop)
        if not panel or not alive then return end
        cancel()
        animate=animate==true and visible() and not window.settings.reducedMotion
        local panelFill=theme.StatBackground
        local content=ink(panelFill,theme.ContentColor)
        local muted=ink(panelFill,content:Lerp(panelFill,.42))
        local accent=connector or theme.AccentColor
        panel.BackgroundColor3=panelFill;rim.Color=theme.SurfaceStroke;rim.Enabled=outline
        header.TextColor3=content;header.FontFace=theme.TitleFont
        for _,p in ipairs(headerParts) do p.object[p.property]=content end
        track.BackgroundColor3=content:Lerp(panelFill,.82)
        fill.BackgroundColor3=accent
        paintFill(animate)
        for i,node in ipairs(nodes) do
            local done=i<active or (i==active and state=="complete")
            local current=i==active and state~="ready" and state~="complete"
            local tint=if current and state=="error" then theme.ErrorColor elseif done then accent elseif current then stages[i].color or accent else muted
            local surface=panelFill:Lerp(tint,if current then .18 elseif done then .10 else .035)
            local glyphInk=ink(surface,if current or done then tint else muted)
            node.label.TextColor3=if current or done then ink(panelFill,tint) else muted
            node.label.FontFace=theme.Font
            node.rim.Enabled=outline
            tween(node.circle,{BackgroundColor3=surface},.22,animate)
            tween(node.rim,{Color=tint,Transparency=if current then .06 elseif done then .24 else .66},.22,animate)
            for _,p in ipairs(node.parts) do p.object[p.property]=glyphInk end
            if node.image then node.image.ImageColor3=if stages[i].art then Color3.new(1,1,1) else glyphInk;node.fallback.Visible=not node.image.IsLoaded end
            node.scale.Scale=1
            if animate and pop and i==active then
                node.scale.Scale=.88
                tween(node.scale,{Scale=1},.24,true)
            end
        end
        syncSpinner()
    end
    local function visibilityChanged()
        local now=visible()
        if lastVisible~=now then
            lastVisible=now
            render(false,false)
        end
        -- Page-away monitor is independent of whether the card was already scrolled offscreen.
        if type(options.onVisibilityChanged)=="function" then
            local ok,err=pcall(options.onVisibilityChanged,now)
            if not ok then warn("StageProgress visibility:",err) end
        end
    end
    widget=tab:CreateCustom({
        name=cut(options.title,"Stage progress"),value=1,forgetState=true,
        height=if finite(options.height) and options.height>0 then math.clamp(options.height,138,320) else 138,
        width=if finite(options.width) and options.width>0 then math.clamp(options.width,180,1200) else nil,
        render=function(frame,control)
            frameRef=frame;controlRef=control
            local z=math.max(frame.ZIndex,1)
            panel=make("Frame",frame,{Name="StageProgressCard",Size=UDim2.fromScale(1,1),BorderSizePixel=0,ZIndex=z+1})
            round(panel,UDim.new(0,12))
            rim=make("UIStroke",panel,{Thickness=1,Transparency=.80})
            local pulse=make("Frame",panel,{Position=UDim2.fromOffset(16,19),Size=UDim2.fromOffset(18,16),BackgroundTransparency=1,ZIndex=z+2})
            headerParts={}
            local points={{0,8},{4,8},{7,3},{10,13},{13,8},{18,8}}
            for i=1,#points-1 do line(pulse,headerParts,points[i][1],points[i][2],points[i+1][1],points[i+1][2],1.5,z+3) end
            header=make("TextLabel",panel,{Position=UDim2.fromOffset(40,16),Size=UDim2.new(1,-56,0,20),BackgroundTransparency=1,
                Text=cut(options.title,"Stage progress"),TextSize=15,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=z+2})
            track=make("Frame",panel,{Name="ContinuousTrack",AnchorPoint=Vector2.new(0,.5),BorderSizePixel=0,ZIndex=z+2})
            round(track,UDim.new(1,0))
            fill=make("Frame",track,{Name="CompletedTrack",Size=UDim2.fromScale(0,1),BorderSizePixel=0,ZIndex=z+3})
            round(fill,UDim.new(1,0))
            for i,stage in ipairs(stages) do
                local c=make("Frame",panel,{Name="Stage"..i,AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(38,38),
                    BorderSizePixel=0,ZIndex=z+4})
                round(c,UDim.new(1,0))
                local stroke=make("UIStroke",c,{Thickness=1.3,Transparency=.7})
                local scale=make("UIScale",c,{Scale=1})
                local art=make("Frame",c,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(18,18),BackgroundTransparency=1,ZIndex=z+5})
                local spinner=make("Frame",c,{Name="ActiveStageSpinner",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
                    Size=UDim2.new(1,-6,1,-6),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=z+8,Visible=false})
                round(spinner,UDim.new(1,0))
                local spinnerStroke=make("UIStroke",spinner,{Thickness=1.6,Color=Color3.new(1,1,1),Transparency=0})
                local spinnerGradient=make("UIGradient",spinnerStroke,{Transparency=NumberSequence.new({
                    NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.35,1),NumberSequenceKeypoint.new(.55,0),NumberSequenceKeypoint.new(1,0)})})
                local glyphScale=make("UIScale",art,{Scale=1})
                local fallback=make("Frame",art,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ZIndex=z+5})
                local parts=glyph(fallback,stage.glyph,z+6)
                local img
                if stage.icon then
                    img=make("ImageLabel",art,{Size=UDim2.fromScale(1,1),Image=stage.icon,BackgroundTransparency=1,ZIndex=z+7})
                    control:Connect(img:GetPropertyChangedSignal("IsLoaded"),function()fallback.Visible=not img.IsLoaded end)
                end
                local label=make("TextLabel",panel,{Name="StageLabel"..i,AnchorPoint=Vector2.new(.5,0),BackgroundTransparency=1,Text=stage.label,
                    TextSize=12,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=z+4})
                nodes[i]={circle=c,rim=stroke,scale=scale,glyphScale=glyphScale,label=label,parts=parts,image=img,fallback=fallback,spinner=spinner,spinnerGradient=spinnerGradient}
            end
            control:Connect(panel:GetPropertyChangedSignal("AbsoluteSize"),reflow)
            window:ConnectFor(control,frame:GetPropertyChangedSignal("Visible"),visibilityChanged)
            window:ConnectFor(control,frame:GetPropertyChangedSignal("AbsolutePosition"),visibilityChanged)
            if tab~=ownerTab then window:ConnectFor(control,tab.tabPage:GetPropertyChangedSignal("Visible"),visibilityChanged) end
            window:ConnectFor(control,ownerTab.tabPage:GetPropertyChangedSignal("Visible"),visibilityChanged)
            window:ConnectFor(control,ownerTab.tabPage:GetPropertyChangedSignal("CanvasPosition"),visibilityChanged)
            window:ConnectFor(control,ownerTab.tabPage:GetPropertyChangedSignal("AbsoluteWindowSize"),visibilityChanged)
            window:ConnectFor(control,window.main:GetPropertyChangedSignal("Visible"),visibilityChanged)
            window:ConnectFor(control,window.elements:GetPropertyChangedSignal("Visible"),visibilityChanged)
            if window.elementsLayout then window:ConnectFor(control,window.elementsLayout:GetPropertyChangedSignal("CurrentPage"),visibilityChanged) end
            window._stageProgressMotions=window._stageProgressMotions or {}
            window._stageProgressMotions[motionToken]=function()render(false,false);visibilityChanged()end
            reflow()
            return function()
                alive=false;cancel();stopSpinner()
                if window._stageProgressMotions then window._stageProgressMotions[motionToken]=nil end
                if type(options.onDestroy)=="function" then pcall(options.onDestroy) end
            end
        end,
        update=function(_,_,newTheme) theme=newTheme;render(false,false) end,
    })
    local handle={Widget=widget}
    local function valid() return alive and not widget._destroyed and not window.unloaded end
    local function changed()
        if type(options.onChanged)=="function" then
            local ok,err=pcall(options.onChanged,active,fraction,state,ratio())
            if not ok then warn("StageProgress onChanged:",err) end
        end
    end
    function handle:SetStage(index,part)
        if not valid() or not finite(index) or (part~=nil and not finite(part)) then return false end
        local old,oldState,oldFraction=active,state,fraction
        active=math.clamp(math.floor(index),1,count)
        fraction=if part~=nil then math.clamp(part,0,1) else 0
        state=if active==count and fraction==1 then "complete" elseif active==1 and fraction==0 then "ready" else "active"
        if active==old and state==oldState then
            if oldFraction==fraction then return true end
            paintFill(true)
        else render(true,active~=old) end
        changed();return true
    end
    function handle:SetProgress(part)
        if not valid() or not finite(part) or state=="complete" then return false end
        local old,stateBefore=fraction,state
        fraction=math.clamp(part,0,1)
        if active==count and fraction==1 then state="complete"
        elseif state=="ready" and fraction>0 then state="active" end
        if state~=stateBefore then render(true,false)
        elseif old~=fraction then paintFill(true)
        else return true end
        changed();return true
    end
    function handle:SetStatus(status)
        if not valid() or (status~="ready" and status~="active" and status~="complete" and status~="error") then return false end
        if status=="complete" then return self:Complete() end
        if status=="ready" then return self:Reset() end
        if state=="complete" then return false end
        state=status;render(true,false);changed();return true
    end
    function handle:GetStage() return active end
    function handle:Get() return {stage=active,progress=fraction,status=state,completion=ratio(),label=stages[active].label} end
    function handle:Reset() return self:SetStage(1,0) end
    function handle:Complete()
        if not valid() then return false end
        if active==count and fraction==1 and state=="complete" then return true end
        local old=active;active=count;fraction=1;state="complete";render(true,active~=old);changed();return true
    end
    function handle:SetStageColors(colors)
        if not valid() or type(colors)~="table" then return false end
        for i=1,count do if typeof(colors[i])~="Color3" then return false end end
        for i=1,count do stages[i].color=colors[i] end
        render(false,false);return true
    end
    function handle:SetConnectorColor(color)
        if not valid() or typeof(color)~="Color3" then return false end
        connector=color;render(false,false);return true
    end
    function handle:SetOutline(enabled)
        if not valid() or type(enabled)~="boolean" then return false end
        outline=enabled;render(false,false);return true
    end
    function handle:GetOutline() return outline end
    function handle:SetSpinner(enabled,color,secondary)
        if not valid() or type(enabled)~="boolean" or (color~=nil and typeof(color)~="Color3") or (secondary~=nil and typeof(secondary)~="Color3") then return false end
        spinnerEnabled=enabled;spinnerPrimary=color;spinnerSecondary=secondary;syncSpinner();return true
    end
    function handle:SetPace(value)
        if not valid() or not finite(value) then return false end
        pace=math.clamp(value,.5,3);return true
    end
    local function sizeValue(v) return v==nil or (finite(v) and v>0) end
    function handle:SetSize(width,height)
        if not valid() or not sizeValue(width) or not sizeValue(height) then return false end
        return widget:SetSize(if width then math.clamp(width,180,1200) else nil,if height then math.clamp(height,138,320) else 138)
    end
    function handle:SetHeight(height) return self:SetSize(widget._requestedWidth,height) end
    function handle:SetWidth(width) return self:SetSize(width,widget._requestedHeight) end
    function handle:GetSize() return widget:GetSize() end
    function handle:Destroy() if valid() then widget:Destroy() end end
    return handle
end

-- The approved R7 local monitor semantics remain: Off default, Top activity or owned
-- Bottom-right notification when away, no displacement of unrelated Activity; no polling.
function StageProgress.mountWorkflow(tab,window,options)
    local ownerTab=tab;while ownerTab.__type=="Group" do ownerTab=ownerTab.tab end
    options=options or {}
    local monitorMode=if options.monitor=="Top" or options.monitor=="Automatic" or options.monitor=="Bottom-right" then options.monitor else "Off"
    local monitorToken={};local monitorControl
    local active,part,state,pct=1,0,"ready",0
    local topHandle,bottomHandle,lastTopStage,lastTopPct,lastNotified,suppressed
    local status,handle
    local customDetail
    local labels={"Ready","Plan","Build","Review","Done"}
    local function dismissTop()
        if topHandle then topHandle:Dismiss(false);topHandle=nil end
        lastTopStage=nil;lastTopPct=nil
    end
    local function dismissBottom()
        local owned=bottomHandle;bottomHandle=nil
        if owned and not owned._dismissed and not window.unloaded then
            task.spawn(function()if not window.unloaded and not owned._dismissed then owned:_dismiss() end end)
        end
    end
    local function dismiss() dismissTop();dismissBottom() end
    local function syncMonitor()
        if window.unloaded or not handle or handle.Widget._destroyed then dismiss();return end
        if not window.hasShownOnce then return end
        local away=window.hidden or window.minimised or window.selectedTab~=ownerTab
        if not away then lastNotified=nil;suppressed=false;dismiss();return end
        if monitorMode=="Off" or suppressed then dismiss();return end
        local label=labels[active]
        if monitorMode=="Top" or monitorMode=="Automatic" then
            dismissBottom()
            if topHandle and (topHandle._dismissed or topHandle._closing) then topHandle=nil;lastTopStage=nil;lastTopPct=nil end
            if window._activity and window._activity~=topHandle then return end
            if topHandle then
                if lastTopStage~=active or lastTopPct~=pct then topHandle:Update({Title="Local workflow",Status=label,Progress=pct}) end
            else topHandle=window:ShowActivity({Title="Local workflow",Status=label,Progress=pct,Expanded=false,
                OnCancel=function()suppressed=true;topHandle=nil;lastTopStage=nil;lastTopPct=nil end}) end
            lastTopStage=active;lastTopPct=pct
        elseif monitorMode=="Bottom-right" then
            dismissTop()
            if lastNotified~=active then
                dismissBottom();lastNotified=active
                bottomHandle=window:Notify({title="Local workflow",content=label.." · "..math.floor(pct*100+.5).."%",duration=4})
            end
        end
    end
    local function updateStatus()
        if status then status:Set(customDetail or (labels[active].." • "..(if state=="ready" then "Ready" elseif state=="complete" then "Complete" elseif state=="error" then "Error" else "In progress"))) end
    end
    handle=StageProgress.mount(tab,window,{title="Workflow progress",stages=defaults,outline=options.outline,width=options.width,height=options.height,
        onChanged=function(index,value,newState,completion)
            active,part,state,pct=index,value,newState,completion
            updateStatus();syncMonitor()
            if type(options.onStageChanged)=="function" then pcall(options.onStageChanged,index) end
        end,
        onVisibilityChanged=function()window:_queueWorkflowMonitorReconcile()end,onDestroy=function()if window._workflowMonitorHooks then window._workflowMonitorHooks[monitorToken]=nil end;dismiss()end,activeSpinner=options.activeSpinner,spinnerColor=options.spinnerColor,spinnerSecondaryColor=options.spinnerSecondaryColor,
    })
    window._workflowMonitorHooks=window._workflowMonitorHooks or {}
    window._workflowMonitorHooks[monitorToken]=syncMonitor
    window:_queueWorkflowMonitorReconcile()
    status=tab:CreateText({name="Current stage",text="Ready • Ready"})
    tab:CreateButton({name="Advance checkpoint",callback=function()
        local nextStage=math.min(handle:GetStage()+1,5)
        if nextStage==5 then handle:Complete() else handle:SetStage(nextStage) end
    end})
    tab:CreateButton({name="Reset workflow",callback=function()handle:Reset()end})
    tab:CreateSlider({name="Demo pace",range={1,3},increment=1,value=1,description="Local visual transition speed only.",callback=function(v)handle:SetPace(v)end})
    local outlineControl=tab:CreateToggle({name="Workflow outline",value=handle:GetOutline(),description="Show subtle card and stage outlines.",forgetState=true})
    handle.OutlineControl=outlineControl
    local setOutline=handle.SetOutline
    function handle:SetOutline(enabled)
        local changed=self:GetOutline()~=enabled
        if not setOutline(self,enabled) then return false end
        if outlineControl and not outlineControl._destroyed and outlineControl.value~=enabled then outlineControl:Set(enabled,true) end
        if changed and type(options.onOutlineChanged)=="function" then
            local ok,err=pcall(options.onOutlineChanged,enabled)
            if not ok then warn("Workflow outline:",err) end
        end
        return true
    end
    -- Observer runs synchronously on both silent and normal value changes. No async callback can
    -- overwrite a newer setting; the current instance is the only authority.
    if outlineControl then
        outlineControl._dependencies=outlineControl._dependencies or {}
        table.insert(outlineControl._dependencies,valueEvents.observe(outlineControl,function(value)
            if handle:GetOutline()~=value then handle:SetOutline(value) end
        end))
    end
    function handle:SetDetail(value)
        if self.Widget._destroyed or type(value)~="string" then return false end
        customDetail=cut(value,"");updateStatus();return true
    end
    function handle:SetMonitor(mode)
        if self.Widget._destroyed or window.unloaded or (mode~="Top" and mode~="Automatic" and mode~="Bottom-right" and mode~="Off") then return false end
        if mode~=monitorMode then
            monitorMode=mode;suppressed=false;lastNotified=nil;dismiss()
            if monitorControl and not monitorControl._destroyed and monitorControl.value[1]~=mode then monitorControl:Set(mode,true) end
        end
        window:_queueWorkflowMonitorReconcile();return true
    end
    function handle:GetMonitor()return monitorMode end
    monitorControl=tab:CreateDropdown({name="Workflow monitor",options={"Off","Automatic","Top","Bottom-right"},value=monitorMode,forgetState=true,
        description="Local status while another tab is selected or this window is hidden. Automatic waits for a free top activity slot."})
    handle.MonitorControl=monitorControl
    if monitorControl then
        monitorControl._dependencies=monitorControl._dependencies or {}
        table.insert(monitorControl._dependencies,valueEvents.observe(monitorControl,function(mode)if mode~=monitorMode then handle:SetMonitor(mode)end end))
    end
    return handle
end
return StageProgress
