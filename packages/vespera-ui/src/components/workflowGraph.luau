--!nonstrict
-- Copyright (c) 2026 Corridon Capital (Rayfield-compatible Studio addition).
-- This Source Code Form is subject to MPL-2.0: https://mozilla.org/MPL/2.0/
-- Independently implemented native node canvas inspired by React Flow (xyflow/xyflow, MIT).
-- Presentation/model editing only; no task execution, network, game actions or external loaders.
local Graph={}
local pointer=require(script.Parent.Parent.utility.pointer)
local UIS=game:GetService("UserInputService")
local MAX_NODES,MAX_EDGES,SEGMENTS=24,48,16
local DEFAULT_SIZE=Vector2.new(146,74)
local function assetUri(v)
    if type(v)=="number" and v>0 and v<math.huge and v%1==0 then return "rbxassetid://"..string.format("%.0f",v) end
    if type(v)=="string" and v:match("^rbxassetid://%d+$") and tonumber(v:sub(14)) and tonumber(v:sub(14))>0 then return v end
    return nil
end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function validVec(v) return typeof(v)=="Vector2" and finite(v.X) and finite(v.Y) end
local function bounded(v) return Vector2.new(math.clamp(v.X,-5000,5000),math.clamp(v.Y,-5000,5000)) end
local function cut(v,fallback)
    if type(v)~="string" then return fallback end
    local ok,index=pcall(utf8.offset,v,121)
    return if ok then (if index then string.sub(v,1,index-1) else v) else fallback
end
local function progress(v) return if finite(v) then math.clamp(v,0,1) else 0 end
local function dense(input,limit)
    if type(input)~="table" then return false end
    local n,count=#input,0
    if n>limit then return false end
    for k in pairs(input) do
        if not finite(k) or k%1~=0 or k<1 or k>n then return false end
        count+=1
    end
    return count==n
end
local function normalizeNodes(input)
    if not dense(input,MAX_NODES) then return nil end
    local nodes,byId={},{}
    for _,v in ipairs(input) do
        if type(v)~="table" or type(v.id)~="string" or #v.id==0 or #v.id>80 or byId[v.id] or not validVec(v.position) then return nil end
        local size=if validVec(v.size) then Vector2.new(math.clamp(v.size.X,112,260),math.clamp(v.size.Y,74,150)) else DEFAULT_SIZE
        local data=if type(v.data)=="table" then v.data else {}
        local metadata={};local count=0
        for k,value in pairs(data) do
            if count>=16 then break end
            if type(k)=="string" and #k<=80 and (type(value)=="string" or type(value)=="boolean" or finite(value)) then
                metadata[k]=if type(value)=="string" then cut(value,"") else value;count+=1
            end
        end
        local item={id=v.id,position=bounded(v.position),size=size,title=cut(v.title or data.title,v.id),
            status=cut(v.status or data.status,"Queued"),description=cut(v.description or data.description,""),
            progress=progress(v.progress),data=metadata,icon=if assetUri(v.icon or v.Icon) then v.icon or v.Icon else nil,image=assetUri(v.image or v.Image)}
        nodes[#nodes+1]=item;byId[item.id]=item
    end
    return nodes,byId
end
local function normalizeEdges(input,nodeMap)
    if not dense(input,MAX_EDGES) then return nil end
    local edges,byId,adj={},{},{}
    for id in pairs(nodeMap) do adj[id]={} end
    for _,v in ipairs(input) do
        if type(v)~="table" or type(v.id)~="string" or #v.id==0 or #v.id>80 or byId[v.id] or nodeMap[v.id]
            or type(v.source)~="string" or type(v.target)~="string" or not nodeMap[v.source] or not nodeMap[v.target] or v.source==v.target then return nil end
        local edge={id=v.id,source=v.source,target=v.target,progress=progress(v.progress),status=cut(v.status,"")}
        edges[#edges+1]=edge;byId[edge.id]=edge;adj[edge.source][edge.id]=true;adj[edge.target][edge.id]=true
    end
    return edges,byId,adj
end
local function make(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props) do o[k]=v end
    o.Parent=parent;return o
end
local function round(parent,radius) return make("UICorner",parent,{CornerRadius=UDim.new(0,radius)}) end
local function bezier(p0,p1,p2,p3,t)
    local u=1-t
    return p0*(u*u*u)+p1*(3*u*u*t)+p2*(3*u*t*t)+p3*(t*t*t)
end
local function statusColor(status,theme)
    local lower=string.lower(status)
    if lower=="complete" or lower=="done" then return Color3.fromRGB(23,153,110) end
    if lower=="active" or lower=="in progress" then return theme.AccentColor end
    if lower=="error" or lower=="blocked" then return theme.ErrorColor end
    return theme.ContentColor
end
function Graph.mount(tab,window,options)
    local ownerTab=tab;while ownerTab.__type=="Group" do ownerTab=ownerTab.tab end
    options=options or {}
    local outline=options.outline~=false
    local showGrid=options.showGrid==true
    local panEnabled=options.panEnabled==true
    local zoomEnabled=options.zoomEnabled==true
    local nodesDraggable=options.nodesDraggable==true
    local showControls=options.showControls==true
    local selectionEnabled=options.selectionEnabled==true
    local nodes,nodeMap=normalizeNodes(options.nodes or {})
    assert(nodes,"Invalid workflow graph nodes")
    local edges,edgeMap,adj=normalizeEdges(options.edges or {},nodeMap)
    assert(edges,"Invalid workflow graph edges")
    local nodeViews,edgeViews={},{}
    local viewport,layer,toolbar,zoomLabel,selectionLabel,canvas,owner,widget
    local theme=window.theme
    local offset,zoom=Vector2.new(0,0),1
    local selected,grab,origin,startOffset,startNode,dragId,savedScroll,grabState
    local fitMode=true
    local alive=true
    local gestureToken={}
    local lastSize
    local function screen(p) return p*zoom+offset end
    local function notify(kind,id)
        if type(options.onChanged)=="function" then
            local ok,err=pcall(options.onChanged,kind,id)
            if not ok then warn("WorkflowGraph onChanged:",err) end
        end
    end
    local function stop()
        if grabState then grabState:Disconnect();grabState=nil end
        grab=nil;dragId=nil
        if window._workflowGesture==gestureToken then
            window._workflowGesture=nil
            if window._moving=="graph" then window._moving=false end
        end
        if savedScroll~=nil and ownerTab.tabPage then ownerTab.tabPage.ScrollingEnabled=savedScroll end
        savedScroll=nil
    end
    local function usable()
        local ancestor=viewport
        while ancestor and ancestor~=ownerTab.tabPage do if ancestor:IsA("GuiObject") and not ancestor.Visible then return false end;ancestor=ancestor.Parent end
        return alive and not window.unloaded and not window.hidden and not window.minimised and window.selectedTab==ownerTab
         and viewport and viewport.Visible and (not window._moving or window._workflowGesture==gestureToken) and not window._resizing and not window._searching
         and not window._searchClosing and not window._profileDetailOpen and widget and not widget._destroyed
    end
    local function drawEdge(edge)
        local view=edgeViews[edge.id];if not view then return end
        local a,b=nodeMap[edge.source],nodeMap[edge.target];if not a or not b then return end
        local start=a.position+Vector2.new(a.size.X,a.size.Y/2)
        local finish=b.position+Vector2.new(0,b.size.Y/2)
        local d=math.clamp(math.abs(finish.X-start.X)*.5,28,150)
        local p1=start+Vector2.new(d,0);local p2=finish-Vector2.new(d,0)
        local p=screen(start)
        for i,f in ipairs(view) do
            local q=screen(bezier(start,p1,p2,finish,i/SEGMENTS))
            local delta=q-p;local len=delta.Magnitude;f.Visible=len>.001
            if f.Visible then
                local mid=(p+q)*.5
                f.Position=UDim2.fromOffset(mid.X,mid.Y)
                f.Size=UDim2.fromOffset(len+1,math.max(1.5,2.2*zoom))
                f.Rotation=math.deg(math.atan2(delta.Y,delta.X))
                f.BackgroundColor3=if i/SEGMENTS<=edge.progress then Color3.fromRGB(23,153,110) else theme.ContentColor
                f.BackgroundTransparency=if i/SEGMENTS<=edge.progress then 0 else .77
            end
            p=q
        end
        local mid=screen(bezier(start,p1,p2,finish,.5))
        local tag=view.label
        tag.Visible=edge.status~="" and zoom>=.45
        tag.Text=edge.status;tag.Position=UDim2.fromOffset(mid.X,mid.Y-9)
        tag.FontFace=theme.Font;tag.TextColor3=theme.ContentColor;tag.BackgroundColor3=theme.StatBackground
    end
    local function drawNode(node)
        local v=nodeViews[node.id];if not v then return end
        local p=screen(node.position)
        v.body.Position=UDim2.fromOffset(p.X,p.Y);v.body.Size=UDim2.fromOffset(node.size.X,node.size.Y)
        v.scale.Scale=zoom
        local tint=statusColor(node.status,theme)
        v.body.BackgroundColor3=theme.StatBackground
        v.rim.Enabled=outline
        v.rim.Color=if selected==node.id then theme.AccentColor else theme.ContentColor
        v.rim.Transparency=if selected==node.id then .14 else .76
        v.title.Text=node.title;v.title.TextColor3=theme.ContentColor;v.title.FontFace=theme.TitleFont
        v.sub.Text=if node.description~="" then node.description else node.status
        v.sub.TextColor3=theme.ContentColor;v.sub.FontFace=theme.Font
        v.status.Text=node.status;v.status.FontFace=theme.Font
        v.status.TextColor3=theme.ContentColor
        v.dot.BackgroundColor3=tint
        v.input.BackgroundColor3=tint;v.output.BackgroundColor3=tint
        v.meter.BackgroundColor3=theme.ContentColor
        v.fill.BackgroundColor3=tint;v.fill.Size=UDim2.fromScale(node.progress,1)
        local uri=node.image or assetUri(node.icon)
        v.icon.Image=uri or ""
        v.icon.ImageColor3=if node.image then Color3.new(1,1,1) else theme.ContentColor;v.icon.Visible=uri~=nil
        v.title.Position=UDim2.fromOffset(if uri then 29 else 10,8)
        v.title.Size=UDim2.new(1,if uri then -39 else -20,0,16)
    end
    local function draw()
        if not viewport or not alive then return end
        for _,n in ipairs(nodes) do drawNode(n) end
        for _,e in ipairs(edges) do drawEdge(e) end
        zoomLabel.Text=tostring(math.floor(zoom*100+.5)).."%"
        selectionLabel.Text=if selected and nodeMap[selected] then "Selected: "..nodeMap[selected].title else "Drag nodes • Pan canvas"
    end
    local function fit()
        if not viewport or viewport.AbsoluteSize.X<8 or viewport.AbsoluteSize.Y<8 then return end
        fitMode=true
        if #nodes==0 then offset=viewport.AbsoluteSize/2;zoom=1;draw();return end
        local min,max=nodes[1].position,nodes[1].position+nodes[1].size
        for _,n in ipairs(nodes) do
            local p,q=n.position,n.position+n.size
            min=Vector2.new(math.min(min.X,p.X),math.min(min.Y,p.Y));max=Vector2.new(math.max(max.X,q.X),math.max(max.Y,q.Y))
        end
        local extent=max-min;local view=viewport.AbsoluteSize
        zoom=math.clamp(math.min(math.max(1,view.X-36)/math.max(1,extent.X),math.max(1,view.Y-36)/math.max(1,extent.Y)),.02,1.8)
        offset=view/2-(min+max)/2*zoom
        draw()
    end
    local function zoomAt(newZoom,localPoint)
        if not viewport then return end
        local world=(localPoint-offset)/zoom
        zoom=math.clamp(newZoom,.02,2.2)
        offset=localPoint-world*zoom;fitMode=false;draw()
    end
    local function selectNode(id)
        if id~=nil and not nodeMap[id] then return false end
        if selected==id then return true end
        selected=id;draw()
        if type(options.onSelectionChanged)=="function" then
            local ok,err=pcall(options.onSelectionChanged,id)
            if not ok then warn("WorkflowGraph selection:",err) end
        end
        return true
    end
    local function buildViews()
        if not layer then return end
        layer:ClearAllChildren();table.clear(nodeViews);table.clear(edgeViews)
        for _,e in ipairs(edges) do
            local parts={}
            for i=1,SEGMENTS do
                parts[i]=make("Frame",layer,{Name="Edge_"..e.id,AnchorPoint=Vector2.new(.5,.5),BorderSizePixel=0,
                    BackgroundTransparency=.77,ZIndex=3})
                round(parts[i],2)
            end
            parts.label=make("TextLabel",layer,{Name="EdgeStatus_"..e.id,AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(80,15),
                TextSize=10,TextTruncate=Enum.TextTruncate.AtEnd,BackgroundTransparency=.08,BorderSizePixel=0,ZIndex=4,Visible=false})
            round(parts.label,5)
            edgeViews[e.id]=parts
        end
        for _,n in ipairs(nodes) do
            local body=make("Frame",layer,{Name="Node_"..n.id,BorderSizePixel=0,ZIndex=5})
            round(body,10)
            local rim=make("UIStroke",body,{Thickness=1.2,Transparency=.7,Enabled=outline})
            local scale=make("UIScale",body,{Scale=zoom})
            local title=make("TextLabel",body,{Name="Title",BackgroundTransparency=1,TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,
                TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=6})
            local icon=make("ImageLabel",body,{Position=UDim2.fromOffset(10,8),Size=UDim2.fromOffset(15,15),BackgroundTransparency=1,ZIndex=6})
            local sub=make("TextLabel",body,{Position=UDim2.fromOffset(10,27),Size=UDim2.new(1,-20,0,15),BackgroundTransparency=1,
                TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,TextTransparency=.15,ZIndex=6})
            local dot=make("Frame",body,{Position=UDim2.new(0,10,1,-24),Size=UDim2.fromOffset(7,7),BorderSizePixel=0,ZIndex=6});round(dot,4)
            local status=make("TextLabel",body,{Position=UDim2.new(0,21,1,-28),Size=UDim2.new(1,-30,0,14),BackgroundTransparency=1,TextSize=10,
                TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=6})
            local meter=make("Frame",body,{Position=UDim2.new(0,10,1,-9),Size=UDim2.new(1,-20,0,3),BorderSizePixel=0,
                BackgroundTransparency=.85,ZIndex=6});round(meter,2)
            local fill=make("Frame",meter,{BorderSizePixel=0,ZIndex=7});round(fill,2)
            local function handle(x)
                local f=make("Frame",body,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(x,.5),Size=UDim2.fromOffset(9,9),
                    BorderSizePixel=0,ZIndex=7});round(f,5);return f
            end
            nodeViews[n.id]={body=body,rim=rim,scale=scale,title=title,icon=icon,sub=sub,dot=dot,status=status,meter=meter,fill=fill,input=handle(0),output=handle(1)}
        end
        draw()
    end
    widget=tab:CreateCustom({
        name=options.name or "Workflow graph",value=0,forgetState=true,height=if finite(options.height) and options.height>0 then math.clamp(options.height,180,700) else 310,
        width=if finite(options.width) and options.width>0 then math.clamp(options.width,220,1200) else nil,
        render=function(frame,control)
            owner=control
            canvas=make("Frame",frame,{Name="GraphPanel",Size=UDim2.fromScale(1,1),BorderSizePixel=0,ZIndex=2})
            round(canvas,12)
            make("UIStroke",canvas,{Thickness=1,Transparency=.76,Enabled=outline})
            viewport=make("Frame",canvas,{Name="GraphViewport",Position=UDim2.fromOffset(8,8),Size=UDim2.new(1,-16,1,if showControls then -48 else -16),
                ClipsDescendants=true,BorderSizePixel=0,Active=panEnabled or nodesDraggable or selectionEnabled or zoomEnabled,ZIndex=2});round(viewport,9)
            -- Subtle, bounded native dot grid; visual only, no per-frame animation.
            if showGrid then for x=1,18 do for y=1,12 do
                local dot=make("Frame",viewport,{Name="GridDot",Position=UDim2.fromScale(x/19,y/13),Size=UDim2.fromOffset(2,2),
                    BorderSizePixel=0,ZIndex=2,BackgroundTransparency=.88})
                round(dot,1)
            end end end
            layer=make("Frame",viewport,{Name="World",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ZIndex=3})
            toolbar=make("Frame",canvas,{Name="ViewportControls",Position=UDim2.new(0,10,1,-34),Size=UDim2.new(1,-20,0,26),
                BackgroundTransparency=1,ZIndex=8,Visible=showControls})
            local function button(caption,x,w,callback)
                local b=make("TextButton",toolbar,{Text=caption,Position=UDim2.fromOffset(x,0),Size=UDim2.fromOffset(w,26),TextSize=12,
                    BorderSizePixel=0,AutoButtonColor=true,ZIndex=8,BackgroundTransparency=.88})
                round(b,7);control:Connect(b.Activated,callback);return b
            end
            button("−",0,29,function()if zoomEnabled then zoomAt(zoom/1.2,viewport.AbsoluteSize/2)end end).Visible=zoomEnabled
            button("+",34,29,function()if zoomEnabled then zoomAt(zoom*1.2,viewport.AbsoluteSize/2)end end).Visible=zoomEnabled
            button("Fit",68,44,fit)
            zoomLabel=make("TextLabel",toolbar,{Position=UDim2.fromOffset(118,0),Size=UDim2.fromOffset(44,26),
                BackgroundTransparency=1,TextSize=11,ZIndex=8})
            selectionLabel=make("TextLabel",toolbar,{Position=UDim2.fromOffset(166,0),Size=UDim2.new(1,-166,1,0),
                TextSize=11,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=Enum.TextXAlignment.Right,BackgroundTransparency=1,ZIndex=8})
            buildViews()
            lastSize=viewport.AbsoluteSize
            control:Connect(viewport:GetPropertyChangedSignal("AbsoluteSize"),function()
                stop()
                local size=viewport.AbsoluteSize
                if fitMode then fit()
                else if lastSize then offset+= (size-lastSize)/2 end;draw() end
                lastSize=size
            end)
            control:Connect(viewport.InputBegan,function(input)
                if not usable() or grab then return end
                local kind=input.UserInputType
                if kind~=Enum.UserInputType.MouseButton1 and kind~=Enum.UserInputType.Touch then return end
                local p=pointer.position(input)-viewport.AbsolutePosition
                local world=(p-offset)/zoom
                dragId=nil
                for i=#nodes,1,-1 do
                    local n=nodes[i];local r=n.position+n.size
                    if world.X>=n.position.X and world.X<=r.X and world.Y>=n.position.Y and world.Y<=r.Y then dragId=n.id;break end
                end
                if selectionEnabled then selectNode(dragId) end
                if (dragId and not nodesDraggable) or (not dragId and not panEnabled) then dragId=nil;return end
                grab=input;origin=pointer.position(input);startOffset=offset
                if dragId then startNode=nodeMap[dragId].position end
                savedScroll=ownerTab.tabPage.ScrollingEnabled;ownerTab.tabPage.ScrollingEnabled=false
                window._workflowGesture=gestureToken;window._moving="graph"
                grabState=input:GetPropertyChangedSignal("UserInputState"):Connect(function()
                    if input.UserInputState==Enum.UserInputState.Cancel then stop() end
                end)
            end)
            control:Connect(UIS.InputChanged,function(input)
                if zoomEnabled and input.UserInputType==Enum.UserInputType.MouseWheel and usable() and not grab
                    and (UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl)) then
                    local p=UIS:GetMouseLocation()-viewport.AbsolutePosition;local size=viewport.AbsoluteSize
                    if p.X>=0 and p.Y>=0 and p.X<=size.X and p.Y<=size.Y then zoomAt(zoom*(if input.Position.Z>0 then 1.15 else 1/1.15),p) end
                end
                if not grab then return end
                if not usable() or not pointer.held(grab) or grab.UserInputState==Enum.UserInputState.End then stop();return end
                local mouse=grab.UserInputType==Enum.UserInputType.MouseButton1
                if input~=grab and not (mouse and input.UserInputType==Enum.UserInputType.MouseMovement) then return end
                if mouse and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then stop();return end
                local delta=pointer.position(grab)-origin
                if dragId and nodeMap[dragId] then
                    local n=nodeMap[dragId];n.position=bounded(startNode+delta/zoom)
                    drawNode(n);for edgeId in pairs(adj[n.id] or {}) do drawEdge(edgeMap[edgeId]) end
                else offset=bounded(startOffset+delta);draw() end
                fitMode=false
            end)
            control:Connect(UIS.InputEnded,function(input)
                if grab and pointer.releases(grab,input) then local id=dragId;stop();if id then notify("position",id) end end
            end)
            control:Connect(UIS.WindowFocusReleased,stop)
            control:Connect(frame:GetPropertyChangedSignal("Visible"),function()if not frame.Visible then stop() end end)
            control:Connect(window.main:GetPropertyChangedSignal("Visible"),function()if not window.main.Visible then stop() end end)
            control:Connect(ownerTab.tabPage:GetPropertyChangedSignal("Visible"),function()if not ownerTab.tabPage.Visible then stop() end end)
            if tab~=ownerTab then control:Connect(tab.tabPage:GetPropertyChangedSignal("Visible"),function()if not tab.tabPage.Visible then stop() end end) end
            if window.elementsLayout then control:Connect(window.elementsLayout:GetPropertyChangedSignal("CurrentPage"),function()if window.selectedTab~=ownerTab then stop() end end) end
            task.defer(function()if alive then fit() end end)
            return function()alive=false;stop();table.clear(nodeViews);table.clear(edgeViews) end
        end,
        update=function(_,_,newTheme)
            theme=newTheme
            canvas.BackgroundColor3=theme.StatBackground
            local rim=canvas:FindFirstChildOfClass("UIStroke");if rim then rim.Color=theme.SurfaceStroke;rim.Enabled=outline end
            viewport.BackgroundColor3=theme.StatBackground:Lerp(theme.ContentColor,.035)
            for _,c in ipairs(viewport:GetChildren()) do if c.Name=="GridDot" then c.BackgroundColor3=theme.ContentColor end end
            for _,c in ipairs(toolbar:GetChildren()) do if c:IsA("TextButton") or c:IsA("TextLabel") then
                c.FontFace=theme.Font;c.TextColor3=theme.ContentColor
                if c:IsA("TextButton") then c.BackgroundColor3=theme.ContentColor end
            end end
            draw()
        end,
    })
    local handle={Widget=widget}
    function handle:GetOutline() return outline end
    function handle:SetOutline(enabled)
        if not alive or widget._destroyed or window.unloaded or type(enabled)~="boolean" then return false end
        outline=enabled
        local rim=canvas and canvas:FindFirstChildOfClass("UIStroke")
        if rim then rim.Enabled=outline end
        draw()
        return true
    end
    local function applyGraph(n,e)
        if not alive or widget._destroyed or window.unloaded then return false end
        local nextNodes,nextMap=normalizeNodes(n);if not nextNodes then return false end
        local nextEdges,nextEdgesMap,nextAdj=normalizeEdges(e,nextMap);if not nextEdges then return false end
        stop();nodes,nodeMap,edges,edgeMap,adj=nextNodes,nextMap,nextEdges,nextEdgesMap,nextAdj
        if selected and not nodeMap[selected] then selected=nil end
        buildViews();fit();notify("graph",nil);return true
    end
    function handle:SetGraph(n,e) return applyGraph(n,e) end
    function handle:SetNodes(n) return applyGraph(n,edges) end
    function handle:SetEdges(e) return applyGraph(nodes,e) end
    function handle:GetGraph()
        local n,e={},{}
        for i,item in ipairs(nodes) do n[i]=table.clone(item);n[i].data=table.clone(item.data) end
        for i,item in ipairs(edges) do e[i]=table.clone(item) end
        return n,e
    end
    function handle:UpdateNode(id,patch)
        if not alive or not nodeMap[id] or type(patch)~="table" then return false end
        if patch.position~=nil and grab then stop() end
        local n=table.clone(nodeMap[id]);for k,v in pairs(patch) do if k~="id" then n[k]=v end end
        if patch.image~=nil or patch.Image~=nil then n.image=patch.image or patch.Image end
        local list,newMap=normalizeNodes({n});if not list then return false end
        local replacement=newMap[id]
        for i,item in ipairs(nodes) do if item.id==id then nodes[i]=replacement;break end end
        nodeMap[id]=replacement;drawNode(replacement)
        for edgeId in pairs(adj[id]) do drawEdge(edgeMap[edgeId]) end
        notify("node",id);return true
    end
    function handle:SetProgress(id,value)
        if not alive or not finite(value) then return false end
        if edgeMap[id] then edgeMap[id].progress=progress(value);drawEdge(edgeMap[id]);notify("edge",id);return true end
        if nodeMap[id] then return self:UpdateNode(id,{progress=value}) end
        return false
    end
    function handle:SelectNode(id) return alive and selectNode(id) end
    local function sizeValue(v) return v==nil or (finite(v) and v>0) end
    function handle:SetSize(width,height)
        if not alive or widget._destroyed or window.unloaded or not sizeValue(width) or not sizeValue(height) then return false end
        stop()
        return widget:SetSize(if width then math.clamp(width,220,1200) else nil,if height then math.clamp(height,180,700) else 310)
    end
    function handle:SetHeight(height) return self:SetSize(widget._requestedWidth,height) end
    function handle:SetWidth(width) return self:SetSize(width,widget._requestedHeight) end
    function handle:GetSize() return widget:GetSize() end
    function handle:FitView() if alive then fit() end end
    function handle:SetViewport(newOffset,newZoom)
        if not alive or not validVec(newOffset) or not finite(newZoom) then return false end
        offset=bounded(newOffset);zoom=math.clamp(newZoom,.02,2.2);fitMode=false;draw();return true
    end
    return handle
end
return Graph
