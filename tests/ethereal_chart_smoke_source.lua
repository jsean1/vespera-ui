math.clamp=function(x,l,h) return math.min(math.max(x,l),h) end
math.atan2=math.atan
typeof=function(x) if type(x)=="table" and x._Color then return "Color3" else return type(x) end end
Color3={}
function Color3.new(r,g,b)
 assert(r>=0 and r<=1 and g>=0 and g<=1 and b>=0 and b<=1)
 return {_Color=true,R=r,G=g,B=b,Lerp=function(a,c,t)return Color3.new(a.R+(c.R-a.R)*t,a.G+(c.G-a.G)*t,a.B+(c.B-a.B)*t)end}
end
ColorSequence={new=function(a,b)return {a,b}end}
NumberSequence={new=function(...) return {...} end}
table.clear=function(t) for k in pairs(t)do t[k]=nil end end
UDim2={fromOffset=function(x,y) assert(x==x and y==y,"non-finite geometry");return {x,y} end,new=function(...) return {...} end,fromScale=function(...) return {...} end}
Enum={TextXAlignment={Left=1},TextTruncate={AtEnd=1},UserInputType={MouseMovement=1,Touch=2,MouseButton1=3}}
task={defer=function(f) f() end}
local source=assert(io.open("Charts.luau")):read("*a")
local M=assert(load(source))()
local curve=assert(load(source:gsub("return M%s*$","return curve")))()
local count=0
math.randomseed(123)
for i=1,2000 do
 local a,b,c,d=math.random(-100,100),math.random(-100,100),math.random(-100,100),math.random(-100,100)
 assert(curve(a,b,c,d,0)==b and curve(a,b,c,d,1)==c)
 local previous=b
 for j=1,100 do
  local actual=curve(a,b,c,d,j/100)
  assert(actual>=math.min(b,c)-1e-8 and actual<=math.max(b,c)+1e-8)
  assert((c>=b and actual>=previous-1e-8) or (c<b and actual<=previous+1e-8))
  previous=actual; count=count+1
 end
end
print("PASS "..count.." interior curve checks across 2,000 randomized intervals (endpoints, monotonicity and bounds)")
local ctx={tokens={Primary=true,Accent=true,Success=true,Border=true,Surface=Color3.new(.10,.10,.11),Chart1=Color3.new(.20,.50,.94)}}
local n=0
local gradients,geometry={},{}
local mockWidth,mockHeight=410,170
function ctx:create(c,p,g) n=n+1; if c=="UIGradient" and g.Color then table.insert(gradients,g.Color);table.insert(geometry,p) end; return setmetatable({AbsoluteSize={X=mockWidth,Y=mockHeight},AbsolutePosition={X=0,Y=0},Destroy=function() end,GetPropertyChangedSignal=function()return {}end},{__index=g})end
function ctx:frame(p,g,t)return self:create('Frame',p,g)end
function ctx:text(p,s,g,t)return self:create('TextLabel',p,g)end
function ctx:connect(...)end
function ctx:button(p,s,g,t)return self:create("TextButton",p,g)end
function ctx:emit(fn,...) if fn then fn(...) end end
function ctx:radius(...)end
function ctx:stroke(...)end
function ctx:bind(...)end
local tested=0
for name,fn in pairs(M) do
 local t={{label='A',value=1.1,open=1,close=1.5,high=2,low=1},{label='B',value=2},{label='C',value=0}}
 local h=fn(ctx,{}, {Data=t});h:SetData({});h:SetData({0,-1,-2});h:SetData({1,2,3})
 if name=='HeatmapChart' then h:SetData({{1,2},{3,4}})end
 h:Destroy();tested=tested+1
end
for _,name in ipairs({"LineChart","BarChart","DepthChart","RadarChart","AreaChart"}) do M[name](ctx,{}, {Data={Series={{Name="CPU",Data={1,2,3}},{Name="MEM",Data={3,2,1}}}}}):Destroy() end
local sel
local a=M.AreaChart(ctx,{}, {Data={1},Timeframes={["7D"]={2},["30D"]={3,4}},OnTimeframeChanged=function(k)sel=k end})
a:SetTimeframe("30D");assert(sel=="30D");a:Destroy()
M.DepthChart(ctx,{}, {Data={Bids={1,2},Asks={2,4}}}):Destroy()
M.CandlestickChart(ctx,{}, {Data={{open=1,close=2,high=3,low=0,volume=10}}}):Destroy()
assert(tested==12)
mockWidth,mockHeight=160,100
local narrow=M.AreaChart(ctx,{}, {Data={1},Title="Long narrow heading with timeframe controls",Timeframes={["7D"]={1},["30D"]={2}}})
narrow:SetTimeframe("30D");narrow:Destroy()
mockWidth,mockHeight=410,170
local big={}
for i=1,48 do big[i]=50+30*math.sin(i*.4) end
local start=n;gradients,geometry={},{}; local t=os.clock()
local bigChart=M.AreaChart(ctx,{}, {Data=big})
local created=n-start
bigChart:Destroy()
assert(created<600,created)
assert(#gradients>0,"native ColorSequence gradient path untested")
for i,g in ipairs(geometry) do
 assert(g.BackgroundTransparency==0,"fill should be opaque")
 for _,channel in ipairs({"R","G","B"}) do
  local last=gradients[i][2][channel]*g.BackgroundColor3[channel]
  assert(math.abs(last-ctx.tokens.Surface[channel])<1e-7,"gradient must end at backing color")
 end
 if i>1 then
  local old=geometry[i-1]
  assert(g.Position[1]>=old.Position[1]+old.Size[1]-.21,"adjacent fills overlap too far")
 end
end
print("PASS "..#gradients.." opaque gradient columns: color endpoints match Surface, adjacent columns overlap by at most .21px")
print(string.format("AreaChart 48 samples: %d mock allocations in %.3f ms (Lua CPU, not Roblox)",created,(os.clock()-t)*1000))
print('PASS '..tested..' native chart constructors (table, empty, nonpositive, numeric updates), including nested heatmap, comparative series, bid/ask, timeframe and OHLCV; '..n..' mock instances allocated in total')
