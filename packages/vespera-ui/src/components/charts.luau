--!nonstrict
-- Copyright (c) 2026 Corridon Capital (Rayfield-compatible Studio adapter), MPL-2.0.
-- Chart renderer copied from user's jsean1/rblx-ethereal-ui V15, MIT attribution in ETHEREAL_CHART_NOTICE.
-- Native local presentation only. No game data, HTTP, executor, remote service or polling.
local Source=require(script.Parent.etherealChartSource)
local TS=game:GetService("TweenService")
local Chart={}
local kinds={"AreaChart","BarChart","LineChart","DonutChart","RadialChart","HeatmapChart","CandlestickChart","DepthChart","RadarChart","FunnelChart","GaugeChart","TreemapChart"}
local kindSet={};for _,k in ipairs(kinds) do kindSet[k]=true end
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function safeText(v,max)
 if type(v)~="string" or not utf8.len(v) then return nil end
 local i=utf8.offset(v,max+1);return if i then v:sub(1,i-1) else v
end
-- Bounded independent data snapshot; reject malformed/non-finite records rather than touching caller tables.
local function copyData(v,depth,seen)
 local t=typeof(v)
 if t=="number" then if finite(v) and math.abs(v)<=1e18 then return v,true end;return nil,false end
 if t=="string" then local text=safeText(v,160);return text,text~=nil end
 if t=="Color3" or t=="boolean" then return v,true end
 if t~="table" or depth>=5 or seen[v] then return nil,false end
 seen[v]=true
 local result,count={},0
 local n=#v;if n>128 then n=128 end
 for i=1,n do
  local item,ok=copyData(v[i],depth+1,seen)
  if not ok then seen[v]=nil;return nil,false end;result[i]=item
 end
 for k,item in pairs(v) do
  if type(k)=="string" then
   count+=1;if count>32 then break end
   local c,ok=copyData(item,depth+1,seen);if not ok then seen[v]=nil;return nil,false end
   result[k]=c
  elseif type(k)~="number" or not finite(k) or k%1~=0 or k<1 or (k>#v and k<=128) then seen[v]=nil;return nil,false end
 end
 seen[v]=nil;return result,true
end
local function dataOf(kind,data)
 if data==nil then return {},true end
 if finite(data) then data={data} end
 if type(data)~="table" then return nil,false end
 local d,ok=copyData(data,0,{})
 if not ok then return nil,false end
 local series=d.Series or d.series
 if series~=nil then
  if type(series)~="table" then return nil,false end
  local valid={}
  for i=1,math.min(#series,4) do
   local se=series[i]
   if type(se)~="table" then return nil,false end
   local values=se.Data or se.data or se.Values or se.values or {}
   if type(values)~="table" then return nil,false end
   while #values>36 do table.remove(values) end
   if #values>0 then se.Data=values;table.insert(valid,se) end
  end
  d.Series=if #valid>0 then valid else nil;d.series=nil
 end
 if kind=="DepthChart" then
  if d.Bids~=nil and type(d.Bids)~="table" then return nil,false end
  if d.Asks~=nil and type(d.Asks)~="table" then return nil,false end
  for _,side in ipairs({"Bids","Asks"}) do local rows=d[side];if rows then while #rows>36 do table.remove(rows) end end end
  if d.Bids and #d.Bids==0 and d.Asks and #d.Asks==0 then d.Bids=nil;d.Asks=nil end
 end
 if kind~="HeatmapChart" then while #d>48 do table.remove(d)end end
 return d,true
end
local function set(obj,props)for k,v in pairs(props or {}) do obj[k]=v end end
local function context(window,control,ownerTab,options)
 local ctx={tokens={},bindings=setmetatable({},{__mode="k"}),fonts=setmetatable({},{__mode="k"}),tweens={},connections={},observers={},alive=true,_themeWrites=0}
 local function currentTheme()return window.theme end
 local function ink(bg,wanted)
  local function lum(c)
   local function ch(x)return if x<=.04045 then x/12.92 else ((x+.055)/1.055)^2.4 end
   return .2126*ch(c.R)+.7152*ch(c.G)+.0722*ch(c.B)
  end
  local a,b=lum(bg),lum(wanted)
  if (math.max(a,b)+.05)/(math.min(a,b)+.05)>=4.5 then return wanted end
  return if a>.179 then Color3.new(0,0,0) else Color3.new(1,1,1)
 end
 function ctx:refresh(theme)
  if not self.alive then return end
  local rgb=Color3.fromRGB;local surface=theme.StatBackground
  local palette={Background=surface:Lerp(theme.ContentColor,.035),Surface=surface,Elevated=theme.NeutralButton,
   Border=theme.ElementStroke,Text=ink(surface,theme.ContentColor),Muted=ink(surface,theme.ContentColor:Lerp(surface,.35)),
   Subtle=ink(surface,theme.ContentColor:Lerp(surface,.4)),Primary=rgb(59,130,246),PrimaryText=rgb(255,255,255),
   Secondary=theme.NeutralButton,Accent=theme.AccentColor,Success=rgb(16,185,129),Warning=rgb(245,158,11),
   Danger=rgb(244,63,94),Hover=theme.NeutralButtonHover,Popover=theme.NeutralButton,Sidebar=surface,
   SecondaryText=theme.ContentColor,CardText=theme.ContentColor,Chart1=rgb(59,130,246),Chart2=rgb(139,92,246),
   Chart3=rgb(16,185,129),Chart4=rgb(245,158,11),Chart5=rgb(244,63,94),InputBorder=theme.SurfaceStroke,
   ActiveBackground=theme.NeutralButton}
  local overrides=options.Palette or options.palette
  if type(overrides)=="table" then for k,v in pairs(overrides) do if palette[k] and typeof(v)=="Color3" then palette[k]=v end end end
  local changed={}
  for k,v in pairs(palette) do if self.tokens[k]~=v then self.tokens[k]=v;changed[#changed+1]=k end end
  -- Compare final values, not just token names: explicit caller mutations still recover.
  for obj,props in pairs(self.bindings) do
   if obj.Parent then
    for prop,token in pairs(props) do
     local desired=self.tokens[token] or self.tokens.Primary
     if obj[prop]~=desired then obj[prop]=desired;self._themeWrites+=1 end
    end
   else
    self.bindings[obj]=nil
   end
  end
  for obj,weight in pairs(self.fonts) do
   if obj.Parent then
    local font=if weight then theme.TitleFont else theme.Font
    if obj.FontFace~=font then obj.FontFace=font end
   else
    self.fonts[obj]=nil
   end
  end
  if #changed>0 then for _,fn in pairs(self.observers) do fn(self,changed) end end
 end
 function ctx:create(class,parent,props)
  local obj=Instance.new(class)
  if obj:IsA("GuiObject") then obj.BorderSizePixel=0 end
  if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
   obj.FontFace=currentTheme().Font;self.fonts[obj]=false
  end
  for k,v in pairs(props or {}) do if k~="Parent" and k~="Font" then obj[k]=v end end
  if parent then obj.Parent=parent end;return obj
 end
 function ctx:bind(obj,property,token)
  local props=self.bindings[obj] or {};self.bindings[obj]=props;props[property]=token
  obj[property]=self.tokens[token] or self.tokens.Primary;self._themeWrites+=1;return obj
 end
 function ctx:frame(parent,props,token)
  -- Configure and color while detached; only the final geometry enters the layout tree.
  local b=self:create("Frame",nil,{Size=UDim2.fromScale(1,1),BorderSizePixel=0})
  set(b,props)
  if token or not (props and props.BackgroundColor3) then self:bind(b,"BackgroundColor3",token or "Surface") end
  b.Parent=parent
  return b
 end
 function ctx:text(parent,text,props,token)
  local b=self:create("TextLabel",nil,{BorderSizePixel=0,BackgroundTransparency=1,Text=tostring(text or ""),Size=UDim2.new(1,0,0,22),TextSize=14,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Center,TextTruncate=Enum.TextTruncate.AtEnd})
  set(b,props)
  if token or not (props and props.TextColor3) then self:bind(b,"TextColor3",token or "Text") end
  b.Parent=parent
  return b
 end
 function ctx:button(parent,text,props,token)
  local b=self:create("TextButton",nil,{Text=tostring(text or ""),Size=UDim2.new(1,0,0,32),AutoButtonColor=false,Active=true,Selectable=true,TextSize=13,TextTruncate=Enum.TextTruncate.AtEnd})
  set(b,props)
  self:bind(b,"BackgroundColor3",token or "Secondary")
  self:bind(b,"TextColor3","Text")
  self:font(b,"Medium")
  b.Parent=parent
  return b
 end
 function ctx:font(obj,weight)
  local bold=weight=="SemiBold" or weight=="Bold"
  self.fonts[obj]=bold;obj.FontFace=if bold then currentTheme().TitleFont else currentTheme().Font;return obj
 end
 function ctx:radius(parent,n)
  local corner=parent:FindFirstChildOfClass("UICorner") or self:create("UICorner",parent)
  corner.CornerRadius=UDim.new(0,math.round(n or 8));return corner
 end
 function ctx:stroke(parent,token)
  local stroke=parent:FindFirstChildOfClass("UIStroke") or self:create("UIStroke",parent,{Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
  self:bind(stroke,"Color",token or "Border");return stroke
 end
 function ctx:pad(parent,n)
  local pad=parent:FindFirstChildOfClass("UIPadding") or self:create("UIPadding",parent)
  local u=UDim.new(0,n or 8);pad.PaddingLeft=u;pad.PaddingRight=u;pad.PaddingTop=u;pad.PaddingBottom=u;return pad
 end
 function ctx:connect(_,signal,fn)
  local conn=signal:Connect(fn);table.insert(self.connections,conn);return conn
 end
 function ctx:emit(fn,...)
  if type(fn)=="function" and self.alive and not control._destroyed and not control.locked and not ownerTab.locked then
   local ok,err=pcall(fn,...);if not ok then warn("Chart callback:",err) end
  end
 end
 function ctx:ObservePaletteChanged(root,fn)
  local key={};self.observers[key]=fn
  return function()self.observers[key]=nil end
 end
 function ctx:cancel(obj)
  local tween=self.tweens[obj];self.tweens[obj]=nil
  if tween then tween:Cancel();tween:Destroy() end
 end
 function ctx:Tween(obj,props,duration)
  if not self.alive then return end
  self:cancel(obj)
  if window.settings.reducedMotion or duration<=0 then set(obj,props);return end
  local tween=TS:Create(obj,TweenInfo.new(math.clamp(duration,.03,.6),Enum.EasingStyle.Quad,Enum.EasingDirection.Out),props)
  self.tweens[obj]=tween
  tween.Completed:Once(function()if self.tweens[obj]==tween then self.tweens[obj]=nil;tween:Destroy()end end)
  tween:Play();return tween
 end
 function ctx:destroy(obj)
  for _,child in ipairs(obj:GetDescendants()) do self:cancel(child);self.bindings[child]=nil;self.fonts[child]=nil end
  self:cancel(obj);self.bindings[obj]=nil;self.fonts[obj]=nil;obj:Destroy()
 end
 function ctx:dispose()
  if not self.alive then return end;self.alive=false
  for obj in pairs(self.tweens) do self:cancel(obj) end
  for _,conn in ipairs(self.connections) do conn:Disconnect() end
  table.clear(self.connections);table.clear(self.observers);table.clear(self.fonts);table.clear(self.bindings)
 end
 ctx:refresh(currentTheme())
 return ctx
end
function Chart.mount(host,window,kind,options)
 assert(kindSet[kind],"Unknown chart type")
 options=if type(options)=="table" then table.clone(options) else {}
 local data,ok=dataOf(kind,options.Data or options.data or (if kind=="GaugeChart" then options.Value or options.value else nil))
 assert(ok,"Invalid chart dataset")
 if options.Series~=nil then local d,valid=dataOf(kind,{Series=options.Series});assert(valid,"Invalid comparative series");data.Series=d.Series;options.Series=nil end
 local frames=options.Timeframes or options.timeframes
 if frames~=nil then
  assert(type(frames)=="table","Invalid timeframes")
  local safe={};local count=0
  for key,value in pairs(frames) do if type(key)=="string" and count<16 then
   local snapshot,valid=dataOf(kind,value);if valid then safe[key]=snapshot;count+=1 end
  end end
  options.Timeframes=safe;options.timeframes=nil
 end
 options.Data=data;options.data=nil
 local userTimeframeCallback=options.OnTimeframeChanged
 options.OnTimeframeChanged=function(key)
  if options.Timeframes and options.Timeframes[key] then data=options.Timeframes[key] end
  if type(userTimeframeCallback)=="function" then userTimeframeCallback(key)end
 end
 local height=if finite(options.Height or options.height) then math.clamp(options.Height or options.height,100,600) else 270
 local width=options.Width or options.width
 if not finite(width) or width<=0 then width=nil end
 local ownerTab=host;while ownerTab.__type=="Group" do ownerTab=ownerTab.tab end
 local ctx,raw,widget;local alive=true
 local function live()return alive and raw and widget and not widget._destroyed and not window.unloaded end
 local function visible()
  if not raw or not widget or not alive then return false end
  if window.hidden or window.minimised or window.selectedTab~=ownerTab or not widget.main.Visible or not window.main.Visible or not window.elements.Visible then return false end
  local node=widget.main
  while node and node~=ownerTab.tabPage do if node:IsA("GuiObject") and not node.Visible then return false end;node=node.Parent end
  return true
 end
 local function syncVisible()
  if not raw or not widget or not raw.Root.Parent then return end
  local show=visible()
  if raw.Root.Visible~=show then
   raw.Root.Visible=show
   if not show then raw:HideHover() end
  end
 end
 widget=host:CreateCustom({name=options.Title or options.title or kind,value=0,forgetState=true,height=height,width=width,
  render=function(frame,control)
   ctx=context(window,control,ownerTab,options)
   raw=Source[kind](ctx,frame,options)
   raw.Root.Size=UDim2.fromScale(1,1);raw.Root.Visible=false
   local visibilityPending=false
   local function refreshVisibility()
    if visibilityPending or not alive then return end
    visibilityPending=true
    task.defer(function()
     visibilityPending=false
     if alive then syncVisible() end
    end)
   end
   for _,obj in ipairs({frame,ownerTab.tabPage,window.main,window.elements}) do
    ctx:connect(raw.Root,obj:GetPropertyChangedSignal("Visible"),refreshVisibility)
   end
   ctx:connect(raw.Root,ownerTab.tabPage:GetPropertyChangedSignal("AbsolutePosition"),refreshVisibility)
   if window.elementsLayout then ctx:connect(raw.Root,window.elementsLayout:GetPropertyChangedSignal("CurrentPage"),refreshVisibility)end
   if host~=ownerTab then ctx:connect(raw.Root,host.main:GetPropertyChangedSignal("Visible"),refreshVisibility)end
   return function()alive=false;raw:Destroy();ctx:dispose()end
  end,update=function(_,_,theme)if ctx then ctx:refresh(theme)end end})
 local handle={Root=raw.Root,Widget=widget,Kind=kind}
 local current=raw:GetTimeframe()
 if current and options.Timeframes and options.Timeframes[current] then data=options.Timeframes[current] end
 function handle:GetData()
  local copied=copyData(data,0,{});return copied
 end
 function handle:SetData(nextData)
  if not live() then return false end
  local snapshot,valid=dataOf(kind,nextData);if not valid then return false end
  data=snapshot;raw:SetData(snapshot);return true
 end
 function handle:AppendData(item,seriesOrSide)
  if not live() or (type(item)~="number" and type(item)~="table") then return false end
  local new=self:GetData();local v,valid=copyData(item,0,{})
  if not valid then return false end
  local target=new;local limit=if kind=="HeatmapChart" then 128 else 48
  if new.Series then
   local idx=if finite(seriesOrSide) then math.clamp(math.floor(seriesOrSide),1,#new.Series) else 1
   target=new.Series[idx].Data;limit=36
  elseif kind=="DepthChart" and (new.Bids or new.Asks) then
   local side=if seriesOrSide=="Asks" then "Asks" else "Bids";new[side]=new[side] or {};target=new[side];limit=36
  end
  table.insert(target,v);while #target>limit do table.remove(target,1) end
  return self:SetData(new)
 end
 function handle:SetTimeframe(key)
  if not live() or type(key)~="string" or not options.Timeframes or not options.Timeframes[key] then return false end
  if not raw:SetTimeframe(key) then return false end;data=options.Timeframes[key];return true
 end
 function handle:GetTimeframe()return if live() then raw:GetTimeframe() else nil end
 function handle:HoverAt(x,y)return live() and finite(x) and finite(y) and raw:HoverAt(x,y) or false end
 function handle:InspectPoint(i,j)return live() and finite(i) and (j==nil or finite(j)) and raw:InspectPoint(i,j) or false end
 function handle:SelectPoint(i,j)return live() and finite(i) and (j==nil or finite(j)) and raw:SelectPoint(i,j) or false end
 function handle:HideHover()if live()then raw:HideHover()end end
 function handle:GetHover()return if live() then raw:GetHover() else nil end
 function handle:SetSize(w,h)
  if not live() or (w~=nil and (not finite(w) or w<=0)) or (h~=nil and (not finite(h) or h<=0)) then return false end
  return widget:SetSize(if w then math.clamp(w,140,1200) else nil,if h then math.clamp(h,100,600) else height)
 end
 function handle:SetWidth(w)return self:SetSize(w,widget._requestedHeight)end
 function handle:SetHeight(h)return self:SetSize(widget._requestedWidth,h)end
 function handle:GetSize()return widget:GetSize()end
 function handle:Destroy()if live()then widget:Destroy()end end
 task.defer(syncVisible)
 return handle
end
function Chart.GetKinds()return table.clone(kinds)end
for _,kind in ipairs(kinds) do local name=kind;Chart[name]=function(host,window,options)return Chart.mount(host,window,name,options)end end
return Chart
