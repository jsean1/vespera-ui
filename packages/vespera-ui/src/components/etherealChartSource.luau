-- User-owned Ethereal V15 native charts; upstream MIT notice in ETHEREAL_CHART_NOTICE.txt.
-- Source: https://github.com/jsean1/rblx-ethereal-ui/blob/main/versions/v15/Charts.luau
-- Native charts. All coordinates below are pixels in the current plot rectangle.
local M = {}
local pi, sin, cos, abs = math.pi, math.sin, math.cos, math.abs
local colors = {"Chart1","Chart2","Chart3","Chart4","Chart5","Secondary"}
local function num(v,d)
	return type(v)=="number" and v==v and abs(v)<math.huge and v or d
end
-- Uniform-spacing monotone cubic interpolation, with harmonic tangents.
-- Opposing secants imply an extremum and therefore zero tangent.
local function tangent(a,b)
	if a*b<=0 then return 0 end
	return 2*a*b/(a+b)
end
local function curve(y0,y1,y2,y3,t)
	local d=y2-y1
	local m1=tangent(y1-y0,d)
	local m2=tangent(d,y3-y2)
	local t2,t3=t*t,t*t*t
	local y=(2*t3-3*t2+1)*y1+(t3-2*t2+t)*m1+(-2*t3+3*t2)*y2+(t3-t2)*m2
	return math.clamp(y,math.min(y1,y2),math.max(y1,y2))
end

local function make(kind,ctx,parent,o)
	o=o or {}
	local root=ctx:frame(parent,{Name=kind,Size=UDim2.new(1,0,0,math.clamp(num(o.Height or o.height,270),100,600)),ClipsDescendants=true},"Surface")
	ctx:radius(root,12)
	ctx:stroke(root,"Border")
	local heading=ctx:text(root,tostring(o.Title or o.title or kind),{Name="ChartTitle",Position=UDim2.fromOffset(16,12),Size=UDim2.new(1,-32,0,20),TextSize=14,TextXAlignment=Enum.TextXAlignment.Left},"Text")
	if ctx.font then ctx:font(heading,"SemiBold") end
	local subtitle,metric,trend,trendText,gaugeStatus,gaugeStatusText
	if o.Subtitle then subtitle=ctx:text(root,tostring(o.Subtitle),{Name="ChartSubtitle",Position=UDim2.fromOffset(16,34),Size=UDim2.new(1,-32,0,18),TextSize=12,TextTruncate=Enum.TextTruncate.AtEnd},"Muted") end
	if o.Metric then
		metric=ctx:text(root,tostring(o.Metric),{Name="ChartMetric",Position=UDim2.fromOffset(16,52),Size=UDim2.fromOffset(142,32),TextSize=24,TextXAlignment=Enum.TextXAlignment.Left},"Text");if ctx.font then ctx:font(metric,"SemiBold") end
		if o.Trend then
			local tone=tostring(o.Trend):sub(1,1)=="-" and "Danger" or "Success"
			trend=ctx:frame(root,{Name="ChartTrend",Position=UDim2.fromOffset(161,57),Size=UDim2.fromOffset(70,20),BackgroundTransparency=.9},tone);ctx:radius(trend,10)
			trendText=ctx:text(trend,tostring(o.Trend),{Name="ChartTrendText",Size=UDim2.fromScale(1,1),TextSize=11,TextXAlignment=Enum.TextXAlignment.Center},tone);if ctx.font then ctx:font(trendText,Enum.Font.GothamMedium) end
		end
	end
	if kind=="GaugeChart" then
		gaugeStatus=ctx:frame(root,{Name="GaugeStatus",Position=UDim2.new(1,-108,0,13),Size=UDim2.fromOffset(92,20),BackgroundTransparency=.9,Visible=false},"Muted")
		ctx:radius(gaugeStatus,6)
		gaugeStatusText=ctx:text(gaugeStatus,"",{Name="GaugeStatusText",Size=UDim2.fromScale(1,1),TextSize=11,TextXAlignment=Enum.TextXAlignment.Center},"Muted")
	end
	local headerHeight=o.Metric and 94 or o.Subtitle and 61 or 46
	local hairline=ctx:frame(root,{Name="ChartHeaderRule",Position=UDim2.new(0,16,0,headerHeight-5),Size=UDim2.new(1,-32,0,1),BackgroundTransparency=.35,Visible=metric~=nil},"Border")
	local plot=ctx:frame(root,{Name="Plot",Position=UDim2.fromOffset(12,headerHeight),Size=UDim2.new(1,-24,1,-headerHeight-26),BackgroundTransparency=1,ClipsDescendants=true},"Surface")
	local tip=ctx:text(root,"",{Name="ChartReadout",Position=UDim2.new(0,16,1,-23),Size=UDim2.new(1,-32,0,18),TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd},"Muted")
	local h={Root=root}
	local data=o.Data or o.data or {}
	if kind=="GaugeChart" and type(data)=="table" and #data==0 then data={o.Value or o.value or 0} end
	local layer, hits, pending, dead=nil,{},false,false
 local revision,lastRevision,lastW,lastH=0,-1,nil,nil
	local cursor,marker,queue,center,hoverTip
	local centerCaption,centerDefault,captionDefault,specialHit,decorateHover,activeRow,idleReadout
	local discreteGroups,groupMeta,groupHitIndex
	local smoothChart=kind=="AreaChart" or kind=="LineChart"
	local continuous=smoothChart and o.HoverMode~="Nearest"
	local tracks,hoverSeries={},{}
	local hoverState={Active=false};local plotLeft,plotRight,plotTop,plotBottom=0,0,0,0
	local keyConnection,keyIndex;local tooltipW,tooltipH
	local function hideHover()
		hoverState.Active=false
		if center and center.Parent then center.Text=centerDefault or center.Text end
		if centerCaption and centerCaption.Parent then centerCaption.Text=captionDefault or centerCaption.Text end
		if decorateHover then decorateHover(nil) end
		if cursor and cursor.Parent then cursor.Visible=false end
		if marker and marker.Parent then marker.Visible=false end
		if hoverTip and hoverTip.Parent then hoverTip.Visible=false end
		if tip.Parent and tip.Text~="No data" then tip.Text=idleReadout or "" end
	end
	local function stopKeys() if keyConnection then keyConnection:Disconnect();keyConnection=nil end;keyIndex=nil end
	local timeframeCount=0
	local buttons,buttonOrder={},{};local currentTimeframe=o.DefaultTimeframe;local timeGroup
	local timeframes=o.Timeframes or o.timeframes
	if type(timeframes)=="table" then
		local keys={}
		for k in pairs(timeframes) do if type(k)=="string" and type(timeframes[k])=="table" then table.insert(keys,k) end end
		table.sort(keys,function(a,b) local x,y=tonumber(a:match("%d+")) or 0,tonumber(b:match("%d+")) or 0;if x==y then return a<b end;return x<y end)
		timeframeCount=math.min(4,#keys)
		if not currentTimeframe or not timeframes[currentTimeframe] then currentTimeframe=keys[1] end
		if currentTimeframe then data=timeframes[currentTimeframe] end
		local defaultIndex;for i,key in ipairs(keys) do if key==currentTimeframe then defaultIndex=i;break end end;if defaultIndex and defaultIndex>timeframeCount then keys[timeframeCount]=currentTimeframe end
		if timeframeCount>0 then
			timeGroup=ctx:frame(root,{Name="TimeframeGroup",Size=UDim2.fromOffset(timeframeCount*43+6,28)},"Background");ctx:radius(timeGroup,8);ctx:stroke(timeGroup,"Border")
		end
		for i=1,timeframeCount do
			local key=keys[i]
			local button=ctx:button(timeGroup,key,{Name="ChartTimeframe",Size=UDim2.fromOffset(41,22),Position=UDim2.fromOffset(3+(i-1)*43,3),TextSize=11,BackgroundTransparency=key==currentTimeframe and 0 or 1},key==currentTimeframe and "Secondary" or "Background")
			ctx:radius(button,5);buttons[key]=button;buttonOrder[i]=button;ctx:bind(button,"TextColor3",key==currentTimeframe and "Text" or "Muted")
			ctx:connect(root,button.Activated,function() h:SetTimeframe(key) end)
		end
	end
	local function layoutHeader()
		local w,ht=root.AbsoluteSize.X,root.AbsoluteSize.Y
		local groupW=math.min(timeframeCount*43+6,math.max(30,w-32))
		local compact=timeGroup~=nil and w>0 and w<groupW+168 and ht>=145
		local extra=compact and 31 or 0
		local gaugeVisible=gaugeStatus and not timeGroup and w>=230
		if gaugeStatus then gaugeStatus.Visible=gaugeVisible==true end
		local reserve=timeGroup and not compact and groupW+8 or gaugeVisible and 100 or 0
		heading.Size=UDim2.fromOffset(math.max(1,w-32-reserve),20)
		if timeGroup then
			timeGroup.Size=UDim2.fromOffset(groupW,28);timeGroup.Position=compact and UDim2.fromOffset(16,35) or UDim2.new(1,-16-groupW,0,10)
			local step=math.max(1,(groupW-6)/timeframeCount)
			for i,button in ipairs(buttonOrder) do
				local x=3+math.floor((i-1)*step+.5);local nextX=3+math.floor(i*step+.5)
				button.Position=UDim2.fromOffset(x,3);button.Size=UDim2.fromOffset(math.max(1,nextX-x-2),22)
			end
		end
		if subtitle then subtitle.Position=UDim2.fromOffset(16,34+extra) end
		local metricY=(subtitle and 54 or 36)+extra
		if metric then
			metric.Position=UDim2.fromOffset(16,metricY)
			local metricW=math.max(48,math.min(142,w-32-(trend and 78 or 0)));metric.Size=UDim2.fromOffset(metricW,32)
			if trend then trend.Position=UDim2.fromOffset(16+metricW+4,metricY+6) end
		end
		local target=(metric and (metricY+40) or (subtitle and 61+extra or 46+extra))
		-- Preserve at least a small plot when the caller deliberately requests a tiny chart.
		headerHeight=math.min(target,math.max(40,ht-55))
		if metric then metric.Visible=headerHeight>=metricY+32;if trend then trend.Visible=metric.Visible and w>=150 end end
		if subtitle then subtitle.Visible=headerHeight>=34+extra+18 end
		hairline.Visible=metric~=nil and metric.Visible;hairline.Position=UDim2.new(0,16,0,headerHeight-5)
		plot.Position=UDim2.fromOffset(12,headerHeight);plot.Size=UDim2.new(1,-24,1,-headerHeight-26)
	end
	layoutHeader()
	-- Inactive mounted tabs do not spend hundreds of GUI allocations while
	-- another tab's window is being resized. A visibility signal catches up once.
	local function visible()
		local node=root
		while node do
			if node.IsA and ((node:IsA("GuiObject") and node.Visible==false) or (node:IsA("ScreenGui") and node.Enabled==false)) then return false end
			node=node.Parent
		end
		return true
	end
	-- Derived area fill colors cannot be represented by a single semantic
	-- token. Keep one palette observer per rendered area chart; mutate the
	-- existing gradient strips in place instead of invalidating geometry.
	local derived,derivedTokens,unobserve={},{},nil
	local function sameColor(a,b)
		return a==b or (a and b and a.R==b.R and a.G==b.G and a.B==b.B)
	end
	local function seriesColor(color)
		return typeof(color)=="Color3" and color or ctx.tokens[color] or ctx.tokens.Chart1
	end
	local function areaColors(surface,color,strength)
		local from=surface:Lerp(seriesColor(color),strength)
		local base=Color3.new(math.max(from.R,surface.R),math.max(from.G,surface.G),math.max(from.B,surface.B))
		local function factor(value)
			return Color3.new(base.R>0 and value.R/base.R or 0,base.G>0 and value.G/base.G or 0,base.B>0 and value.B/base.B or 0)
		end
		return base,factor(from),factor(surface)
	end
	local function changedWrite()
		if type(ctx._themeWrites)=="number" then ctx._themeWrites+=1 end
	end
	local function observeDerived()
		if unobserve or not ctx.ObservePaletteChanged then return end
		unobserve=ctx:ObservePaletteChanged(root,function(_,changedTokens)
			if dead or not layer or not layer.Parent or #derived==0 then return end
			local changed,relevant={},false;for _,token in ipairs(changedTokens or {}) do changed[token]=true;if token=="Surface" or derivedTokens[token] then relevant=true end end
			if not relevant then return end
			local surface=ctx.tokens.Surface
			for _,strip in ipairs(derived) do
				-- An explicit Color3 series remains literal; its blend still
				-- depends on the surface. Named colors may be any valid token.
				local token
				if typeof(strip.Color)~="Color3" then token=ctx.tokens[strip.Color] and strip.Color or "Chart1" end
				if (changed.Surface or token and changed[token]) and strip.Frame.Parent==layer and strip.Gradient.Parent==strip.Frame then
					local base,a,b=areaColors(surface,strip.Color,strip.Strength)
					if not sameColor(base,strip.Base) then strip.Frame.BackgroundColor3=base;strip.Base=base;changedWrite() end
					if not sameColor(a,strip.From) or not sameColor(b,strip.To) then
						strip.Gradient.Color=ColorSequence.new(a,b);strip.From=a;strip.To=b;changedWrite()
					end
				end
			end
		end)
	end
	local function draw()
		if dead or not visible() then return end
		local w,ht=plot.AbsoluteSize.X,plot.AbsoluteSize.Y
		if w<2 or ht<2 then return end
		if w==lastW and ht==lastH and revision==lastRevision then return end
		lastW,lastH,lastRevision=w,ht,revision
		table.clear(derived);table.clear(derivedTokens)
		hideHover();if layer then if ctx.destroy then ctx:destroy(layer) else layer:Destroy() end end
		center=nil;centerCaption=nil;centerDefault=nil;captionDefault=nil;specialHit=nil;decorateHover=nil;activeRow=nil;idleReadout=nil;discreteGroups=nil;groupMeta=nil;groupHitIndex=nil;tracks={};hoverSeries={}
		layer=ctx:frame(plot,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1},"Surface")
		hits={}
		local rows={}
		local src=type(data)=="table" and data or {data}
		local series=src.Series or src.series or o.Series
		local acceptsSeries=kind=="AreaChart" or kind=="LineChart" or kind=="BarChart" or kind=="RadarChart" or kind=="DepthChart" or kind=="CandlestickChart"
		if not acceptsSeries or type(series)~="table" or #series==0 then series=nil end
		if kind=="DepthChart" and (src.Bids or src.Asks) then
			series={{Name="Bid",Data=src.Bids or {},Color="Success"},{Name="Ask",Data=src.Asks or {},Color="Danger"}}
		end
		local limit=kind=="HeatmapChart" and 128 or 48
		local function push(item,i)
			local t=type(item)=="table" and item or {}
			local v=num(t.value or t.Value,num(t.count or t.Count or t.totalVolume or t.TotalVolume or t.y or t.close or t.Close or item,0))
			local label=tostring(t.label or t.Label or t.name or t.Name or t.date or i)
			local c=t.color or t.Color or colors[1+(i-1)%#colors]
			table.insert(rows,{v=v,label=label,c=c,t=t})
		end
		if kind=="HeatmapChart" and type(src[1])=="table" and src[1][1]~=nil then
			for y,row in ipairs(src) do
				if #rows>=limit then break end
				if type(row)=="table" then for x,v in ipairs(row) do
					if #rows>=limit then break end
					push({label=tostring((o.RowLabels or {})[y] or y).." · "..tostring((o.ColumnLabels or {})[x] or x),value=v,x=x,yIndex=y},#rows+1)
				end end
			end
		else
			for i=1,math.min(#src,limit) do push(src[i],i) end
		end
		local n=#rows
		tip.Text=n==0 and not series and "No data" or ""
		if n==0 and not series then return end
		local function rect(x,y,a,b,col,rot,alpha,z)
			local custom=typeof(col)=="Color3"
			local token=type(col)=="string" and ctx.tokens[col] and col or "Primary"
			local props={BorderSizePixel=0,Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(math.max(1,a),math.max(1,b)),Rotation=rot or 0,BackgroundTransparency=alpha or 0,ZIndex=z or 1}
			if custom then props.BackgroundColor3=col;return ctx:create("Frame",layer,props) end
			return ctx:frame(layer,props,token)
		end
		local function line(x,y,X,Y,col,thick,z)
			local dx,dy=X-x,Y-y
			local len=math.sqrt(dx*dx+dy*dy)
			return rect((x+X-len)/2,(y+Y-thick)/2,len,thick,col,math.deg(math.atan2(dy,dx)),0,z)
		end
		local function hit(x,y,r,extra,a,b)
			table.insert(hits,{x=x,y=y,a=a,b=b,s=r.label..": "..(extra or tostring(r.v)),r=r})
		end
		local lo,hi=0,0
		for _,r in ipairs(rows) do lo=math.min(lo,r.v,num(r.t.low or r.t.Low,r.v)); hi=math.max(hi,r.v,num(r.t.high or r.t.High,r.v)) end
		if kind=="CandlestickChart" and n>0 then
			lo=math.huge;hi=-math.huge
			for _,r in ipairs(rows) do
				local t=r.t
				lo=math.min(lo,r.v,num(t.low or t.Low,r.v),num(t.open or t.Open,r.v))
				hi=math.max(hi,r.v,num(t.high or t.High,r.v),num(t.open or t.Open,r.v))
			end
			local span=math.max(1,hi-lo)*.05
			lo=lo-span;hi=hi+span
		end
		if hi==lo then hi=lo+1 end
		local left,right,top,bottom=0,w,3,ht-3
		local cartesian=kind=="AreaChart" or kind=="LineChart" or kind=="BarChart" or kind=="DepthChart" or kind=="CandlestickChart"
		if cartesian then left,right,top,bottom=math.min(48,w*.19),w-12,(series and 23 or 12),ht-23 end
		if bottom<top then bottom=top+1 end
		if right<left then right=left+1 end
		local pw=right-left
		plotLeft,plotRight,plotTop,plotBottom=left,right,top,bottom
		local function seriesX(i,count)
			if smoothChart then return count<=1 and left+pw/2 or left+(i-1)*pw/(count-1) end
			return left+(i-.5)*pw/math.max(1,count)
		end
		local function registerTrack(points,name,index)
			if #points==0 then return end
			tracks[#tracks+1]={Points=points,Name=tostring(name or "Value"),SeriesIndex=index}
			hoverSeries[#hoverSeries+1]={Name=tostring(name or "Value"),SeriesIndex=index}
		end
		local tickCount=4
		local function niceScale()
			local target=math.max(1e-12,hi-lo)/4
			local power=10^math.floor(math.log10(target))
			local ratio=target/power
			local step=power*(ratio<=1 and 1 or ratio<=2 and 2 or ratio<=2.5 and 2.5 or ratio<=5 and 5 or 10)
			lo=math.floor(lo/step)*step;hi=math.ceil(hi/step)*step
			if hi<=lo then hi=lo+step end
			tickCount=math.clamp(math.floor((hi-lo)/step+.5),1,6)
		end
		local function yy(v) return top+(bottom-top)*(1-(v-lo)/(hi-lo)) end
		local function label(value,x,y,width,height,align)
			local obj=ctx:text(layer,tostring(value),{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(width,height),TextSize=10,ZIndex=2,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=align or Enum.TextXAlignment.Center},"Muted")
			obj.BackgroundTransparency=1
			return obj
		end
		local function axisValue(v)
			if type(o.AxisFormatter)=="function" then local ok,result=pcall(o.AxisFormatter,v);if ok and result~=nil then return tostring(result) end end
			local mag=abs(v);local unit,div="",1
			if mag>=1e12 then unit,div="T",1e12 elseif mag>=1e9 then unit,div="B",1e9 elseif mag>=1e6 then unit,div="M",1e6 elseif mag>=1e3 then unit,div="k",1e3 end
			if div>1 then return (string.format("%.2f",v/div):gsub("0+$",""):gsub("%.$",""))..unit end
			return string.format("%.3g",v)
		end
		local function grid(records)
			for i=0,tickCount do
				local y=top+(bottom-top)*i/tickCount
				rect(left,y,pw,1,"Border",0,.42,2)
				local tick=label(axisValue(hi-(hi-lo)*i/tickCount),0,y-7,math.max(1,left-6),14,Enum.TextXAlignment.Right);tick.Name="YAxisLabel"
			end
			local count=#records
			local ticks=math.min(10,count,math.max(1,math.floor(pw/76)))
			for j=1,ticks do
				local i=math.floor(1+(count-1)*(j-1)/math.max(1,ticks-1)+.5)
				local xx=seriesX(i,count)
				local t=records[i].t
				local value=t.label or t.Label or t.date or i
				local tw=math.min(76,pw/math.max(1,ticks));local tick=label(value,math.clamp(xx-tw/2,0,math.max(0,w-tw)),bottom+6,tw,14);tick.Name="XAxisLabel"
			end
		end
		-- Each interval is subdivided into 2–10 monotone microsegments. Limit
		-- total to 160 per series (and overall 640) even for very large plots.
		local function smooth(points,c,fill,dash)
			if #points==1 then ctx:radius(rect(points[1].x-3,points[1].y-3,6,6,c,0,0,3),3);return end
			if #points<2 then return end
			local segments=math.clamp(math.floor(160/(#points-1)),2,10)
			for i=1,#points-1 do
				local a,b=points[i],points[i+1]
				local py=points[math.max(1,i-1)].y
				local ny=points[math.min(#points,i+2)].y
				local per=math.min(segments,math.max(2,math.ceil(abs(b.x-a.x)/4)))
				local prevX,prevY=a.x,a.y
				for j=1,per do
					local f=j/per
					local x=a.x+(b.x-a.x)*f
					local y=curve(py,a.y,b.y,ny,f)
					if fill then
						local z=yy(0)
						local my=(prevY+y)*.5
						-- Adjacent opaque, pre-blended gradient strips avoid the dark/bright seams
						-- of overlapping alpha-composited frames. Use a common horizontal pixel
						-- partition; both the fill and its baseline have identical backing colors.
						local sx,ex=math.floor(prevX+.5),math.floor(x+.5)
						if ex>sx then
							local surface=ctx.tokens.Surface
							if typeof(surface)=="Color3" and typeof(seriesColor(c))=="Color3" and ColorSequence then
								local strength=.12+.15*math.clamp(abs(z-my)/math.max(1,bottom-top),0,1)
								-- UIGradient multiplies its background. Component-wise max
								-- lets both preblended endpoints be represented exactly.
								local base,a,b=areaColors(surface,c,strength)
								local col=rect(sx,math.min(z,my),ex-sx+.2,abs(z-my),base,0,0,1);col.Name="AreaFillStrip"
								local gradient=ctx:create("UIGradient",col,{Name="AreaFillGradient",Rotation=my<z and 90 or -90,Color=ColorSequence.new(a,b)})
								derived[#derived+1]={Frame=col,Gradient=gradient,Color=c,Strength=strength,Base=base,From=a,To=b}
								if typeof(c)~="Color3" then derivedTokens[ctx.tokens[c] and c or "Chart1"]=true end
								observeDerived()
							else
								local col=rect(sx,math.min(z,my),ex-sx,abs(z-my),c,0,.76,1)
								if NumberSequence then ctx:create("UIGradient",col,{Rotation=my<z and 90 or -90,Transparency=NumberSequence.new(0,1)}) end
							end
						end
					end
					if not dash or j%4<=1 then
						local dx,dy=x-prevX,y-prevY;local len=math.sqrt(dx*dx+dy*dy)
						if len>.001 then
							-- Half-pixel overlap eliminates joins without a UICorner per segment.
							rect((prevX+x-len-1)/2,(prevY+y-2.5)/2,len+1,2.5,c,math.deg(math.atan2(dy,dx)),0,3)
						end
					end
					prevX,prevY=x,y
				end
			end
		end
		local cx,cy,rr=w/2,ht/2,math.min(w,ht)*0.43
		if kind=="DonutChart" or kind=="RadialChart" then
			-- Same measured source structure as Ethereal: circular readout and
			-- compact legend at wide widths; centered ring with legend below
			-- on sufficiently tall narrow charts. No ambiguous hover in hole.
			local donut=kind=="DonutChart"
			local prefix=donut and "Donut" or "Radial"
			local count=math.min(n,donut and 6 or 5)
			local total=0
			for _,r in ipairs(rows) do total+=math.max(0,r.v) end
			local max=math.max(1e-9,num(o.Max,100))
			local side=w>=330 and ht>=94
			local below=not side and ht>=150 and w>=118
			local legendCount=count
			if below then legendCount=math.min(count,math.max(1,math.floor((ht-90)/25))) end
			local ringH=below and ht-legendCount*25-8 or ht
			local ringW=side and math.max(108,math.min(w*.48,w-144)) or w
			local outer=math.max(1,math.min(82,ringW/2-9,ringH/2-6))
			cx=side and math.floor(ringW/2) or math.floor(w/2);cy=math.floor(ringH/2)
			local thickness=donut and math.max(2,outer*.24) or math.max(1,math.min(10,outer*.50/math.max(1,count)))
			rr=outer-thickness/2
			if rr<5 then tip.Text="Expand chart to view ring";return end
			local function display(v)
				local formatted
				if type(o.ValueFormatter)=="function" then local ok,result=pcall(o.ValueFormatter,v);if ok and result~=nil then formatted=tostring(result) end end
				if not formatted then
					if abs(v)<1e12 and v%1==0 then
						local raw=string.format("%.0f",v);local rev=raw:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""):gsub("^-,","-");formatted=rev
					else formatted=string.format("%.4g",v) end
				end
				return formatted..tostring(o.Unit or "")
			end
			local function share(v) return total>0 and math.max(0,v)/total*100 or 0 end
			local function percent(v) return string.format("%.1f%%",v):gsub("%.0%%","%%") end
			local shareMode=donut and o.CenterMode=="Share"
			local inner=donut and rr-thickness/2 or rr-(count-1)*(thickness+math.max(2,outer*.04))-thickness/2
			local textW=math.max(1,math.floor(math.min(2*inner*.82,ringW-12)))
			local centerHolder=ctx:frame(layer,{Name="RingCenter",BackgroundTransparency=1,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromOffset(cx,cy),Size=UDim2.fromOffset(textW,math.max(1,math.min(42,inner*1.2))),ZIndex=3,Active=false},"Surface")
			centerDefault=if donut then (shareMode and percent(total>0 and 100 or 0) or display(total)) else display(rows[1].v)
			captionDefault=if donut then (o.CenterLabel or (shareMode and "Total share" or "Total")) else (o.CenterLabel or ("/ "..string.format("%g",max)))
			local captionH=inner>=18 and 12 or 0
			center=ctx:text(centerHolder,centerDefault,{Name=prefix.."CenterValue",Position=UDim2.fromScale(0,0),Size=UDim2.new(1,0,1,-captionH),TextScaled=true,TextXAlignment=Enum.TextXAlignment.Center,TextYAlignment=Enum.TextYAlignment.Center,ZIndex=4},"Text")
			ctx:create("UITextSizeConstraint",center,{MinTextSize=7,MaxTextSize=24});if ctx.font then ctx:font(center,"SemiBold") end
			centerCaption=ctx:text(centerHolder,captionDefault,{Name=prefix.."CenterCaption",Position=UDim2.new(0,0,1,-captionH),Size=UDim2.new(1,0,0,captionH),Visible=captionH>0,TextSize=10,TextXAlignment=Enum.TextXAlignment.Center,ZIndex=4},"Muted")
			local entries,legendRows={},{}
			local function arc(radius,thick,a,span,col,steps)
				if span<=0 then return end
				for j=1,steps do
					local theta=a+(j-.5)*span/steps
					local x,y=cx+radius*cos(theta),cy+radius*sin(theta)
					local len=2*(radius+thick/2)*math.tan(span/steps/2)+.45
					local seg=rect(x-len/2,y-thick/2,len,thick,col,math.deg(theta)+90);seg.Name=prefix.."Arc"
				end
			end
			if donut then
				if total<=0 then arc(rr,thickness,-pi/2,2*pi,"Border",64) end
				local begin=0
				for i,r in ipairs(rows) do
					local fraction=share(r.v)/100;local sweep=fraction*2*pi
					if fraction>0 then arc(rr,thickness,-pi/2+begin,sweep,r.c,math.clamp(math.ceil(fraction*math.min(144,math.ceil(rr*2*pi/3))),1,144)) end
					local theta=-pi/2+begin+sweep/2
					hit(cx+rr*cos(theta),cy+rr*sin(theta),r,display(r.v).." · "..percent(fraction*100))
					entries[#entries+1]={index=#hits,start=begin,finish=begin+sweep,row=r}
					begin+=sweep
				end
			else
				for i=1,count do
					local r=rows[i];local radius=rr-(i-1)*(thickness+math.max(2,outer*.04))
					local f=math.clamp(r.v/max,0,1);local sweep=f*2*pi
					if radius>=2 then
						-- Draw disjoint active and inactive arcs; no duplicate track objects.
						local samples=math.clamp(math.ceil(2*pi*radius/4.5),24,72)
						arc(radius,thickness,-pi/2,sweep,r.c,math.max(1,math.ceil(f*samples)))
						arc(radius,thickness,-pi/2+sweep,2*pi-sweep,"Border",math.max(1,math.ceil((1-f)*samples)))
						hit(cx+radius,cy,r,display(r.v).." · "..percent(f*100))
						entries[#entries+1]={index=#hits,radius=radius,row=r}
					end
				end
			end
			local legendX=side and ringW+6 or 8
			local legendW=math.min(285,math.max(1,w-legendX-6))
			if side then legendX=math.floor(ringW+(w-ringW-legendW)/2) elseif below then legendX=math.floor((w-legendW)/2) end
			local actualCount=side and math.min(count,math.max(1,math.floor((ht-2)/28))) or legendCount
			if side or below then
				local rowH=side and 28 or 25
				local y0=side and math.max(1,math.floor((ht-actualCount*rowH)/2)) or ringH+4
				for i=1,actualCount do
					local r=rows[i];local y=y0+(i-1)*rowH
					local row=ctx:frame(layer,{Name=prefix.."LegendRow",Position=UDim2.fromOffset(legendX,y),Size=UDim2.fromOffset(legendW,rowH-3),BackgroundTransparency=.88},"Secondary")
					ctx:radius(row,6)
					local dotProps={Name=prefix.."LegendDot",Position=UDim2.fromOffset(8,7),Size=UDim2.fromOffset(8,8)}
					local dot
					if typeof(r.c)=="Color3" then dotProps.BackgroundColor3=r.c;dot=ctx:create("Frame",row,dotProps);dot.BorderSizePixel=0
					else dot=ctx:frame(row,dotProps,ctx.tokens[r.c] and r.c or "Primary") end
					ctx:radius(dot,4)
					local valueW=math.min(92,math.max(1,math.floor(legendW*.39)))
					local name=ctx:text(row,r.label,{Name=prefix.."LegendLabel",Position=UDim2.fromOffset(22,2),Size=UDim2.new(1,-30-valueW,0,18),TextSize=11},"Muted")
					local val=ctx:text(row,donut and (shareMode and percent(share(r.v)) or display(r.v)) or percent(math.clamp(r.v/max,0,1)*100),{Name=prefix.."LegendValue",Position=UDim2.new(1,-valueW-7,0,2),Size=UDim2.fromOffset(valueW,18),TextSize=11,TextXAlignment=Enum.TextXAlignment.Right},"Text")
					if ctx.font then ctx:font(val,"SemiBold") end
					if not donut and rowH>=25 then
						local base=ctx:frame(row,{Position=UDim2.new(0,22,1,-4),Size=UDim2.new(1,-30,0,2)},"Border")
						local fillProps={Name="RadialLegendFill",Size=UDim2.fromScale(math.clamp(r.v/max,0,1),1)}
						if typeof(r.c)=="Color3" then fillProps.BackgroundColor3=r.c;fillProps.BorderSizePixel=0;ctx:create("Frame",base,fillProps)
						else ctx:frame(base,fillProps,type(r.c)=="string" and ctx.tokens[r.c] and r.c or "Primary") end
					end
					for _,entry in ipairs(entries) do if entry.row==r then legendRows[entry.index]={node=row,x=legendX,y=y,w=legendW,h=rowH-3};break end end
				end
			end
			specialHit=function(x,y)
				for i,lr in pairs(legendRows) do if x>=lr.x and x<=lr.x+lr.w and y>=lr.y and y<=lr.y+lr.h then return hits[i],i end end
				local dx,dy=x-cx,y-cy;local radius=math.sqrt(dx*dx+dy*dy)
				if donut then
					if abs(radius-rr)>thickness/2+2 then return nil end
					local a=(math.atan2(dy,dx)+pi/2)%(2*pi)
					for _,entry in ipairs(entries) do if a>=entry.start and a<entry.finish then return hits[entry.index],entry.index end end
				else for _,entry in ipairs(entries) do if abs(radius-entry.radius)<=thickness/2+1 then return hits[entry.index],entry.index end end end
			end
			decorateHover=function(index)
				if activeRow==index then return end
				if activeRow and legendRows[activeRow] then local node=legendRows[activeRow].node;if ctx.Tween then ctx:Tween(node,{BackgroundTransparency=.88},0) else node.BackgroundTransparency=.88 end end
				activeRow=index
				if index then
					local r=hits[index].r
					if legendRows[index] then local node=legendRows[index].node;if ctx.Tween then ctx:Tween(node,{BackgroundTransparency=.28},.12) else node.BackgroundTransparency=.28 end end
					if center then center.Text=donut and (shareMode and percent(share(r.v)) or display(r.v)) or display(r.v) end
					if centerCaption then centerCaption.Text=r.label end
				end
			end
		elseif kind=="GaugeChart" then
			-- Allocate the baseline and value inside the plot. No rotated arc or tick
			-- is allowed to consume the footer or extend outside the plot bounds.
			if w<48 or ht<36 then tip.Text="Expand chart to view gauge";return end
			local min,max=num(o.Min or o.min,0),num(o.Max or o.max,100)
			if max<=min then max=min+1 end
			local value=rows[1].v
			local fraction=math.clamp((value-min)/(max-min),0,1)
			local detailed=w>=180 and ht>=100
			local gutter=detailed and 24 or 10
			local footer=detailed and 36 or 20
			local outer=math.min(94,w/2-gutter,ht-footer-gutter-2)
			if outer<5 then tip.Text="Expand chart to view gauge";return end
			local cy=math.floor((ht-footer+outer+gutter)/2)
			local thickness=math.clamp(outer*.16,2,14)
			local rr=outer-thickness/2-2
			local steps=math.clamp(math.ceil(rr*math.pi/3),24,80)
			local thresholds=o.Thresholds or {.6,.8}
			local low=math.clamp(num(thresholds[1],.6),0,1)
			local high=math.clamp(num(thresholds[2],.85),low,1)
			if gaugeStatus then local tone=fraction<low and "Success" or fraction<high and "Warning" or "Danger"
				gaugeStatusText.Text=tostring(o.StatusLabel or (fraction<low and "Normal" or fraction<high and "Elevated" or "Critical"));ctx:bind(gaugeStatus,"BackgroundColor3",tone);ctx:bind(gaugeStatusText,"TextColor3",tone)
			end
			for j=1,steps do
				local f=(j-.5)/steps
				local a=pi+pi*f
				local x,y=cx+rr*cos(a),cy+rr*sin(a)
				local color=f<low and "Success" or f<high and "Warning" or "Danger"
				local arc=(rr+thickness/2)*pi/steps+.75
				local segment=rect(x-arc/2,y-thickness/2,arc,thickness,color,math.deg(a)+90,if f<=fraction then .05 else .58,2)
				segment.Name="GaugeArc"
			end
			local count=detailed and 4 or 2
			for j=0,count do
				local f=j/count;local a=pi+pi*f
				local ux,uy=cos(a),sin(a)
				local tickR=outer+2
				local tickEnd=outer+(detailed and 5 or 3)
				local dx,dy=(tickEnd-tickR)*ux,(tickEnd-tickR)*uy
				local tick=rect(cx+(tickR+tickEnd)*ux/2-math.sqrt(dx*dx+dy*dy)/2,cy+(tickR+tickEnd)*uy/2-.5,math.sqrt(dx*dx+dy*dy),1,"Muted",math.deg(a),.25,2)
				tick.Name="GaugeTick"
				if detailed or j==0 or j==count then
					local tw=detailed and 38 or 22
					local tx=cx+(outer+10)*ux-tw/2
					local ty=cy+(outer+10)*uy-6
					local scale=label(string.format("%.3g",min+(max-min)*f),math.clamp(tx,0,w-tw),math.clamp(ty,0,ht-12),tw,12)
					scale.Name="GaugeScale"
				end
			end
			local a=pi+pi*fraction
			local ux,uy=cos(a),sin(a)
			local dx,dy=ux*rr*.76,uy*rr*.76
			local len=math.sqrt(dx*dx+dy*dy)
			local needle=rect(cx+dx/2-len/2,cy+dy/2-1,len,2,"Text",math.deg(a),0,3)
			needle.Name="GaugeNeedle"
			local arrow=math.min(7,rr*.18)
			for _,side in ipairs({-1,1}) do
				local x,y=cx+dx,cy+dy
				local ex,ey=x-arrow*ux+side*arrow*.55*(-uy),y-arrow*uy+side*arrow*.55*ux
				local ax,ay=ex-x,ey-y
				local length=math.sqrt(ax*ax+ay*ay)
				local head=rect((x+ex-length)/2,(y+ey-2)/2,length,2,"Text",math.deg(math.atan2(ay,ax)),0,3)
				head.Name="GaugeNeedle"
			end
			local pivot=rect(cx-4,cy-4,8,8,"Text",0,0,4);pivot.Name="GaugePivot";ctx:radius(pivot,4)
			local valueW=math.min(w-4,128)
			local valueH=detailed and 23 or 15
			local txt=ctx:text(layer,tostring(o.DisplayValue or rows[1].t.DisplayValue or string.format("%g",value))..tostring(o.Unit or ""),{Position=UDim2.fromOffset(cx-valueW/2,math.min(ht-valueH,cy+5)),Size=UDim2.fromOffset(valueW,valueH),TextSize=detailed and 19 or 12,TextXAlignment=Enum.TextXAlignment.Center,ZIndex=4},"Text")
			txt.Name="GaugeValue";if ctx.font then ctx:font(txt,"SemiBold") end
			if ht>=150 and cy+valueH+19<=ht then
				local l=label(o.ValueCaption or "Current reading",cx-valueW/2,cy+valueH+6,valueW,12);l.Name="GaugeCaption"
			end
			hit(cx+dx,cy+dy,rows[1],tostring(value)..tostring(o.Unit or ""))
			specialHit=function(x,y)
				local rx,ry=x-cx,y-cy
				if (ry<=5 and math.sqrt(rx*rx+ry*ry)<=outer+8) or (abs(rx)<=valueW/2 and ry>=0 and ry<=valueH+17) then return hits[1],1 end
			end
		elseif kind=="RadarChart" then
			-- Shared axes and 0-to-Max scale across all series (not independently
			-- normalized), 5 concentric polygons and data-driven point labels.
			local axes=o.Axes or o.AxisLabels or {}
			local sets={}
			if series then
				for j=1,math.min(4,#series) do
					local se=series[j];local values=se.Data or se.data or se.Values or se.values or {};local sr={}
					for i=1,math.min(12,#values) do
						local item=values[i];local t=type(item)=="table" and item or {};local v=num(t.value or t.Value or item,0)
						sr[i]={v=v,label=tostring(se.Name or se.name or j).." · "..tostring(axes[i] or t.label or t.Label or i),c=se.Color or se.color or colors[j],t=t}
					end
					sets[#sets+1]={Name=tostring(se.Name or se.name or j),Rows=sr,Color=se.Color or se.color or colors[j]}
				end
			else sets[1]={Name=o.SeriesName or "Value",Rows=rows,Color=o.Color or "Chart1"} end
			local count=math.min(12,#axes)
			for _,set in ipairs(sets) do count=math.max(count,math.min(12,#set.Rows)) end
			if count<3 then tip.Text="Radar requires at least 3 axes";return end
			local max=math.max(1e-9,num(o.Max,100));local min=num(o.Min,0);if max<=min then max=min+1 end
			local legendH=ht>=100 and 20 or 0
			local plotH=ht-legendH
			cx,cy=math.floor(w/2),math.floor(plotH/2)
			rr=math.min(115,w/2-42,plotH/2-21)
			if rr<5 then tip.Text="Expand chart to view radar";return end
			local function polar(i,rad) local a=-pi/2+2*pi*(i-1)/count;return cx+rad*cos(a),cy+rad*sin(a) end
			for level=1,5 do
				for i=1,count do
					local x,y=polar(i,rr*level/5);local X,Y=polar(i%count+1,rr*level/5)
					local seg=line(x,y,X,Y,"Border",1);seg.Name="RadarGridLine";seg.BackgroundTransparency=.25
				end
			end
			for i=1,count do
				local x,y=polar(i,rr);local spoke=line(cx,cy,x,y,"Border",1);spoke.Name="RadarSpoke"
				local xx,yy=polar(i,rr+13);local tw=math.min(80,math.max(28,w*.27))
				local axis=axes[i] or (not series and rows[i] and rows[i].label) or i
				local l=label(axis,math.clamp(xx-tw/2,0,math.max(0,w-tw)),math.clamp(yy-6,0,plotH-12),tw,12);l.Name="RadarAxisLabel"
			end
			local function fillPolygon(points,col)
				-- Bounded scanline fill (<=24 rows) is a light native
				-- approximation of the reference's 20% SVG polygon fill.
				local ymin,ymax=math.huge,-math.huge
				for _,p in ipairs(points) do ymin=math.min(ymin,p.y);ymax=math.max(ymax,p.y) end
				local steps=math.max(1,math.min(24,math.ceil((ymax-ymin)/4)));local dy=(ymax-ymin)/steps
				if dy<.1 then return end
				for j=1,steps do
					local y=ymin+(j-.5)*dy;local crossings={}
					for i,p in ipairs(points) do local q=points[i%#points+1];if (p.y<=y and y<q.y) or (q.y<=y and y<p.y) then crossings[#crossings+1]=p.x+(y-p.y)/(q.y-p.y)*(q.x-p.x) end end
					table.sort(crossings)
					for i=1,#crossings-1,2 do local x,X=crossings[i],crossings[i+1];if X>x then local f=rect(x,y-dy/2,X-x,dy+.15,col,0,.84,2);f.Name="RadarFill" end end
				end
			end
			for j,set in ipairs(sets) do
				local points={}
				for i,r in ipairs(set.Rows) do if i<=count then local x,y=polar(i,rr*math.clamp((r.v-min)/(max-min),0,1));points[#points+1]={x=x,y=y,r=r} end end
				if #points==count then fillPolygon(points,set.Color) end
				for i,p in ipairs(points) do
					local q=points[i+1] or (#points==count and points[1])
					if q then local seg=line(p.x,p.y,q.x,q.y,set.Color,2,3);seg.Name="RadarSeriesLine" end
					local dot=rect(p.x-3,p.y-3,6,6,set.Color,0,0,4);dot.Name="RadarPoint";ctx:radius(dot,3);hit(p.x,p.y,p.r)
				end
			end
			if legendH>0 then
				local step=math.min(128,(w-8)/math.max(1,#sets));local lx=(w-step*#sets)/2
				for i,set in ipairs(sets) do
					local x=lx+(i-1)*step;local dot=rect(x+3,ht-12,7,7,set.Color);dot.Name="RadarLegendDot";ctx:radius(dot,3.5)
					local l=label(set.Name,x+14,ht-17,math.max(1,step-18),16,Enum.TextXAlignment.Left);l.Name="RadarLegendLabel"
				end
			end
		elseif kind=="TreemapChart" then
			-- Ranked, weight-preserving binary partitions. The full leaf rectangle
			-- represents the value; a <=1px inset separates colors visually.
			local positive={}
			local total=0
			for i,r in ipairs(rows) do if r.v>0 then r.order=i;table.insert(positive,r);total=total+r.v end end
			table.sort(positive,function(a,b) if a.v==b.v then return a.order<b.order end return a.v>b.v end)
			local function compactValue(v)
				if v>=1e12 then return string.format("%.3gT",v/1e12) elseif v>=1e9 then return string.format("%.3gB",v/1e9) elseif v>=1e6 then return string.format("%.3gM",v/1e6) elseif v>=1e3 then return string.format("%.3gK",v/1e3) end
				return string.format("%.3g",v)
			end
			local function split(a,b,x,y,width,height,sum)
				if a==b then
					local r=positive[a]
					if width<1 or height<1 then return end
					local tileProps={Name="TreemapTile",Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(width,height),BackgroundTransparency=.77,ClipsDescendants=true}
					local tile
					if typeof(r.c)=="Color3" then tileProps.BackgroundColor3=r.c;tileProps.BorderSizePixel=0;tile=ctx:create("Frame",layer,tileProps)
					else tile=ctx:frame(layer,tileProps,type(r.c)=="string" and ctx.tokens[r.c] and r.c or "Primary") end
					ctx:stroke(tile,"Surface")
					-- Small blocks remain represented and inspectable but omit labels
					-- rather than overlap adjacent areas or distort their weights.
					local inset=width>=120 and 8 or 4
					local labelW=width-inset*2
					local display=tostring(r.t.DisplayValue or r.t.displayValue or (compactValue(r.v)..tostring(o.Unit or "")))
					if width>=46 and height>=inset+14 then
						local name=ctx:text(tile,r.label,{Name="TreemapLabel",Position=UDim2.fromOffset(inset,inset),Size=UDim2.fromOffset(labelW,14),TextSize=width>=140 and 12 or 10,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=Enum.TextXAlignment.Left},"Text")
						if ctx.font then ctx:font(name,Enum.Font.GothamMedium) end
					end
					if width>=48 and height>=inset+33 then
						local val=ctx:text(tile,display,{Name="TreemapValue",Position=UDim2.fromOffset(inset,inset+15),Size=UDim2.fromOffset(labelW,18),TextSize=width>=140 and 16 or 11,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=Enum.TextXAlignment.Left},"Text")
						if ctx.font then ctx:font(val,Enum.Font.GothamMedium) end
					end
					if width>=100 and height>=inset+48 then ctx:text(tile,string.format("%.1f%% of total",r.v/total*100),{Position=UDim2.fromOffset(inset,inset+34),Size=UDim2.fromOffset(labelW,14),TextSize=10,TextXAlignment=Enum.TextXAlignment.Left},"Muted") end
					hit(x+width/2,y+height/2,r,display..string.format(" (%.1f%%)",r.v/total*100),width/2,height/2)
					return
				end
				local k,part=a,positive[a].v
				while k<b-1 and abs(part+positive[k+1].v-sum/2)<abs(part-sum/2) do k=k+1;part+=positive[k].v end
				local other=sum-part
				if other<=0 then return end
				local f=part/sum
				if width>=height then split(a,k,x,y,width*f,height,part);split(k+1,b,x+width*f,y,width*(1-f),height,other)
				else split(a,k,x,y,width,height*f,part);split(k+1,b,x,y+height*f,width,height*(1-f),other) end
			end
			if #positive>0 then split(1,#positive,0,0,w,ht,total) end
		elseif kind=="HeatmapChart" then
			local cols=math.clamp(math.floor(num(o.Columns or o.columns,math.ceil(math.sqrt(n*w/ht)))),1,128)
			if rows[1].t.yIndex then cols=0;for _,r in ipairs(rows) do cols=math.max(cols,r.t.x) end end
			local nr=math.ceil(n/cols)
			for _,r in ipairs(rows) do nr=math.max(nr,r.t.yIndex or 1) end
			local rowLabels=o.RowLabels or {};local colLabels=o.ColumnLabels or {}
			local gutter=(#rowLabels>0 and w>=150) and 35 or 0
			local header=(#colLabels>0 and ht>=80) and 16 or 0
			local footer=ht>=70 and w>=126 and 22 or 0
			local availableW,availableH=w-gutter-4,ht-header-footer-4
			local cw=math.min(46,availableW/cols)
			local ch=math.min(22,availableH/nr)
			if cw<2 or ch<2 then tip.Text="Expand chart to view heatmap";return end
			local startX=gutter+math.max(0,(availableW-cols*cw)/2)+2
			local startY=header+math.max(0,(availableH-nr*ch)/2)+2
			local low=num(o.Min,lo);local high=num(o.Max,hi);if high<=low then high=low+1 end
			local function shade(v)
				local f=math.clamp((v-low)/(high-low),0,1);local level=math.floor(f*4+.5)
				if level==0 then return "Secondary",.18 end
				return "Chart1",({.78,.48,.17,0})[level]
			end
			local cellNodes={};local total=0
			for i,r in ipairs(rows) do
				total+=r.v
				local col=(r.t.yIndex and r.t.x-1) or ((i-1)%cols)
				local row=(r.t.yIndex and r.t.yIndex-1) or math.floor((i-1)/cols)
				local x=startX+col*cw;local y=startY+row*ch
				local gap=math.min(3,math.floor(math.min(cw,ch)/4))
				local token,alpha=shade(r.v)
				local cell=rect(x+gap/2,y+gap/2,cw-gap,ch-gap,token,0,alpha);cell.Name="HeatmapCell";ctx:radius(cell,math.min(3,math.floor((ch-gap)/2)))
				local name=r.t.yIndex and r.label or ((#rowLabels>0 or #colLabels>0) and tostring(rowLabels[row+1] or row+1).." · "..tostring(colLabels[col+1] or col+1) or r.label)
				r.label=name
				hit(x+cw/2,y+ch/2,r,tostring(r.v)..tostring(o.Unit or ""),cw/2,ch/2)
				cellNodes[#hits]={node=cell,alpha=alpha}
			end
			idleReadout=string.format("%g",total)..tostring(o.Unit or "").." total";tip.Text=idleReadout
			if gutter>0 then local skip=math.max(1,math.ceil(13/ch));for i=1,math.min(nr,#rowLabels),skip do local l=label(rowLabels[i],math.max(0,startX-gutter),startY+(i-1)*ch+(ch-12)/2,gutter-5,12,Enum.TextXAlignment.Right);l.Name="HeatmapRowLabel" end end
			if header>0 then local skip=math.max(1,math.ceil(26/cw));for i=1,math.min(cols,#colLabels),skip do local l=label(colLabels[i],startX+(i-1)*cw,math.max(0,startY-15),math.min(cw*skip,w-startX-(i-1)*cw),13);l.Name="HeatmapColumnLabel" end end
			if footer>0 then
				local sw=math.max(6,math.min(10,(w-64)/5));local lx=math.max(0,w-(5*(sw+3)+54));local y=ht-15
				local less=label("Less",lx,y-2,26,13);less.Name="HeatmapLegendLess"
				for i=0,4 do local token,alpha=shade(low+(high-low)*i/4);local tile=rect(lx+28+i*(sw+3),y,sw,10,token,0,alpha);tile.Name="HeatmapLegendSwatch";ctx:radius(tile,2) end
				local more=label("More",lx+28+5*(sw+3),y-2,25,13);more.Name="HeatmapLegendMore"
			end
			specialHit=function(x,y)
				for i,h in ipairs(hits) do if abs(x-h.x)<=h.a and abs(y-h.y)<=h.b then return h,i end end
			end
			decorateHover=function(index)
				if activeRow==index then return end
				if activeRow and cellNodes[activeRow] then local prior=cellNodes[activeRow];if ctx.Tween then ctx:Tween(prior.node,{BackgroundTransparency=prior.alpha},0) else prior.node.BackgroundTransparency=prior.alpha end end
				activeRow=index
				if index and cellNodes[index] then local item=cellNodes[index];if ctx.Tween then ctx:Tween(item.node,{BackgroundTransparency=math.max(0,item.alpha-.15)},.10) else item.node.BackgroundTransparency=math.max(0,item.alpha-.15) end end
			end
		elseif kind=="BarChart" then
			-- Reference cohort bars: compact columns grouped by category,
			-- stable per-series colors and a real comparative tooltip.
			local sets={};local count=0
			if series then
				for j=1,math.min(4,#series) do
					local se=series[j];local values=se.Data or se.data or {};local sr={}
					for i=1,math.min(36,#values) do
						local item=values[i];local t=type(item)=="table" and item or {};local v=num(t.value or t.Value or item,0)
						sr[i]={v=v,label=tostring(t.label or t.Label or i),c=se.Color or se.color or colors[j],t=t,Series=j,Category=i};lo=math.min(lo,v);hi=math.max(hi,v)
					end
					sets[#sets+1]={Name=tostring(se.Name or se.name or j),Rows=sr,Color=se.Color or se.color or colors[j]};count=math.max(count,#sr)
				end
			else
				for i,r in ipairs(rows) do r.Series=1;r.Category=i;r.c=r.t.color or r.t.Color or o.Color or "Chart1" end
				sets[1]={Name=o.SeriesName or "Value",Rows=rows,Color=o.Color or "Chart1"};count=#rows
			end
			if count==0 then tip.Text="No data";return end
			niceScale()
			local longest=sets[1].Rows;for _,set in ipairs(sets) do if #set.Rows>#longest then longest=set.Rows end end
			grid(longest)
			if #sets>1 then
				local step=math.min(132,(right-left)/#sets)
				for j,set in ipairs(sets) do local x=left+(j-1)*step
					local dot=rect(x+2,5,8,8,set.Color);dot.Name="ChartLegendDot";ctx:radius(dot,2)
					local name=label(set.Name,x+15,1,math.max(1,step-17),15,Enum.TextXAlignment.Left);name.Name="ChartLegendLabel"
				end
			end
			local step=pw/count;local groupWidth=math.min(step*.8,#sets*22+(#sets-1)*4)
			local gap=math.min(4,groupWidth/(math.max(1,#sets)*5));local bw=math.max(1,(groupWidth-gap*(#sets-1))/#sets)
			local zero=yy(0);local base=rect(left,math.clamp(zero,top,bottom),pw,1,"Border");base.Name="BarBaseline"
			local nodes={};discreteGroups={};groupMeta={};groupHitIndex={}
			for i=1,count do discreteGroups[i]={};groupMeta[i]=longest[i] and longest[i].label or tostring(i) end
			for j,set in ipairs(sets) do
				groupHitIndex[j]={}
				for i,r in ipairs(set.Rows) do
					local mid=left+(i-.5)*step
					local x=mid-groupWidth/2+(j-1)*(bw+gap)+bw/2
					local y=yy(r.v);local h=math.max(1,abs(zero-y));local y0=math.min(y,zero);if y0+h>bottom then y0=bottom-h end
					local bar=rect(x-bw/2,y0,bw,h,r.c);bar.Name="BarColumn";ctx:radius(bar,math.min(3,bw/2))
					hit(x,y,r,tostring(r.v)..tostring(o.Unit or ""))
					local idx=#hits;hits[idx].series=j;hits[idx].category=i;hits[idx].name=set.Name
					nodes[idx]={node=bar,base=0};groupHitIndex[j][i]=idx
					discreteGroups[i][#discreteGroups[i]+1]=idx
				end
			end
			specialHit=function(x,y)
				if x<left or x>right or y<top or y>bottom then return nil end
				local category=math.clamp(math.floor((x-left)/step)+1,1,count)
				local best,dist
				for _,idx in ipairs(discreteGroups[category]) do local d=abs(x-hits[idx].x);if not dist or d<dist then best,dist=idx,d end end
				if best then return hits[best],best end
			end
			decorateHover=function(index)
				if activeRow==index then return end
				if activeRow and nodes[activeRow] then local node=nodes[activeRow].node;if ctx.Tween then ctx:Tween(node,{BackgroundTransparency=0},0) else node.BackgroundTransparency=0 end end
				activeRow=index
				if index and nodes[index] then local node=nodes[index].node;if ctx.Tween then ctx:Tween(node,{BackgroundTransparency=.14},.10) else node.BackgroundTransparency=.14 end end
			end
		elseif kind=="DepthChart" and series then
			-- Price levels are ordered nearest mid first. Bids extend left,
			-- asks right, each from the same zero-volume mid reference.
			local sides={};local half=pw/2;local mid=left+half
			lo,hi=0,0
			for j=1,math.min(2,#series) do
				local se=series[j];local sr={};local values=se.Data or se.data or {}
				for i=1,math.min(36,#values) do
					local item=values[i];local t=type(item)=="table" and item or {};local v=math.max(0,num(t.totalVolume or t.TotalVolume or t.value or t.Value or item,0))
					local price=num(t.price or t.Price or tonumber(t.label or t.Label),nil)
					sr[#sr+1]={v=v,label=tostring(t.label or t.Label or price or i),c=j==1 and "Success" or "Danger",t=t,price=price,order=i,Series=j};hi=math.max(hi,v)
				end
				local allPrice=#sr>0;for _,r in ipairs(sr) do if not r.price then allPrice=false end end
				if allPrice then table.sort(sr,function(a,b) if a.price==b.price then return a.order<b.order end;return j==1 and a.price>b.price or j~=1 and a.price<b.price end) end
				sides[j]=sr
			end
			if hi<=0 then hi=1 end;niceScale()
			for i=0,tickCount do
				local y=top+(bottom-top)*i/tickCount
				rect(left,y,pw,1,"Border",0,.42,2)
				local tick=label(axisValue(hi-(hi-lo)*i/tickCount),0,y-7,math.max(1,left-6),14,Enum.TextXAlignment.Right);tick.Name="YAxisLabel"
			end
			local divider=rect(mid-.5,top,1,bottom-top,"Muted",0,.4,2);divider.Name="DepthMidline"
			local labels={"Bids (buy)","Asks (sell)"}
			groupHitIndex={};local sideIndices={}
			for j,sr in ipairs(sides) do
				local token=j==1 and "Success" or "Danger";local dir=j==1 and -1 or 1
				local l=label(labels[j],j==1 and left or mid,0,half,16);l.Name="DepthSideLabel";ctx:bind(l,"TextColor3",token)
				local px,py=mid,bottom;local side={};sideIndices[j]=side;groupHitIndex[j]={}
				for i,r in ipairs(sr) do
					local x=mid+dir*half*i/#sr;local y=yy(r.v)
					-- Fill from the previously supplied level to this level;
					-- horizontal steps have exact cumulative values.
					local lx,segW=math.min(px,x),abs(x-px)
					local fillY=y
					if segW>=1 and bottom-fillY>=1 then local fill=rect(lx,fillY,segW,bottom-fillY,token,0,.83);fill.Name="DepthFill"
						if NumberSequence then ctx:create("UIGradient",fill,{Rotation=90,Transparency=NumberSequence.new(0,.82)}) end
					end
					local vertical=line(px,py,px,y,token,2,3);vertical.Name="DepthStep"
					local horizontal=line(px,y,x,y,token,2,3);horizontal.Name="DepthStep"
					hit(x,y,r,labels[j].." · "..r.label.." · "..tostring(r.v)..tostring(o.Unit or ""))
					local idx=#hits;hits[idx].series=j;hits[idx].name=labels[j];side[#side+1]=idx;groupHitIndex[j][i]=idx;px,py=x,y
				end
				if #sr>0 then
					for _,i in ipairs(#sr>1 and {1,#sr} or {1}) do
						local x=mid+dir*half*i/#sr;local tw=math.min(76,half*.48)
						local lbl=label(sr[i].label,math.clamp(x-tw/2,left,right-tw),bottom+6,tw,14);lbl.Name="XAxisLabel"
					end
				end
			end
			specialHit=function(x,y)
				if x<left or x>right or y<top or y>bottom then return nil end
				local j=x<mid and 1 or 2;local list=sideIndices[j]
				if not list or #list==0 then return nil end
				local i=math.clamp(math.ceil(abs(x-mid)/half*#list),1,#list);local idx=list[i];return hits[idx],idx
			end
			local firstBid=sides[1] and sides[1][1];local firstAsk=sides[2] and sides[2][1]
			if firstBid and firstAsk and firstBid.price and firstAsk.price then local spread=firstAsk.price-firstBid.price;idleReadout=string.format("Mid %g  ·  Spread %g", (firstAsk.price+firstBid.price)/2,spread);tip.Text=idleReadout end
		elseif kind=="FunnelChart" then
			-- Ethereal's funnel is a stack of progress-card rows rather than
			-- a tapered silhouette. Preserve exact supplied counts/ratios.
			local first=math.max(0,rows[1].v);local overall=first>0 and rows[n].v/first*100 or 0
			idleReadout=string.format("Overall conversion · %.1f%%",overall);tip.Text=idleReadout
			local rowsShown=math.min(n,math.max(1,math.floor(ht/27)))
			local step=math.min(52,ht/rowsShown);local topY=(ht-step*rowsShown)/2
			if rowsShown<n then idleReadout=idleReadout..string.format(" · %d of %d stages shown",rowsShown,n);tip.Text=idleReadout end
			local rowNodes={}
			for i=1,rowsShown do
				local r=rows[i];local fraction=first>0 and math.max(0,r.v)/first or 0
				local y=topY+(i-1)*step;local rowH=step-4;local width=w-4
				local card=ctx:frame(layer,{Name="FunnelStage",Position=UDim2.fromOffset(2,y),Size=UDim2.fromOffset(width,rowH),BackgroundTransparency=.2,ClipsDescendants=true},"Elevated");ctx:radius(card,6);ctx:stroke(card,"Border")
				local valueText=string.format("%g · %.1f%%",r.v,fraction*100)
				local prev=rows[i-1] and rows[i-1].v
				if width>=290 and prev and prev>0 then valueText=valueText..string.format(" · %.0f%% drop",(prev-r.v)/prev*100) end
				local tw=math.min(width*.53,math.max(58,#valueText*6+10))
				local text=ctx:text(card,tostring(i)..". "..r.label,{Name="FunnelStageLabel",Position=UDim2.fromOffset(8,1),Size=UDim2.new(1,-tw-16,0,18),TextSize=11},"Text");if ctx.font then ctx:font(text,"SemiBold") end
				ctx:text(card,valueText,{Name="FunnelStageValue",Position=UDim2.new(1,-tw-8,0,1),Size=UDim2.fromOffset(tw,18),TextSize=11,TextXAlignment=Enum.TextXAlignment.Right},"Muted")
				local track=ctx:frame(card,{Name="FunnelTrack",Position=UDim2.new(0,8,1,-8),Size=UDim2.new(1,-16,0,5)},"Border");ctx:radius(track,2.5)
				local fill=ctx:frame(track,{Name="FunnelProgress",Size=UDim2.fromScale(math.clamp(fraction,0,1),1)},"Chart1");ctx:radius(fill,2.5)
				local extra=r.t.DisplayValue or r.t.displayValue or (type(r.t.value)=="string" and r.t.value)
				hit(w/2,y+rowH/2,r,string.format("%g · %.1f%% of first stage",r.v,fraction*100)..(extra and " · "..tostring(extra) or ""),width/2,rowH/2);rowNodes[#hits]=card
			end
			specialHit=function(x,y) for i,h in ipairs(hits) do if abs(x-h.x)<=h.a and abs(y-h.y)<=h.b then return h,i end end end
			decorateHover=function(index)
				if activeRow==index then return end
				if activeRow and rowNodes[activeRow] then local node=rowNodes[activeRow];if ctx.Tween then ctx:Tween(node,{BackgroundTransparency=.2},0) else node.BackgroundTransparency=.2 end end
				activeRow=index
				if index and rowNodes[index] then local node=rowNodes[index];if ctx.Tween then ctx:Tween(node,{BackgroundTransparency=0},.10) else node.BackgroundTransparency=0 end end
			end

		else
			local lx,ly=nil,nil
			if series then
				local list={}
				local count=math.min(4,#series)
				local maxn=0
				for j=1,count do
					local se=series[j]
					local vals=se.Data or se.data or {}
					local c=se.Color or se.color or colors[j]
					local label=se.Name or se.name or tostring(j)
					local sr={}
					for k=1,math.min(36,#vals) do
						local item=vals[k]
						local t=type(item)=="table" and item or {}
						local v=num(t.value or t.Value or t.y or item,0)
						lo=math.min(lo,v);hi=math.max(hi,v)
						table.insert(sr,{v=v,label=label.." / "..tostring(t.label or t.Label or k),c=c,t=t})
					end
					maxn=math.max(#sr,maxn);table.insert(list,sr)
				end
				if cartesian then
					niceScale()
					local longest=list[1] or {}
					for _,sr in ipairs(list) do if #sr>#longest then longest=sr end end
					grid(longest)
					local legendX=left+5
					for j,sr in ipairs(list) do
						local se=series[j]
						if sr[1] and legendX+60<right then
							local title=tostring(se.Name or se.name or j)
							local tw=math.min(130,math.max(46,#title*8+10),right-legendX-20)
							local dot=rect(legendX,4,8,8,sr[1].c);dot.Name="ChartLegendDot";ctx:radius(dot,4)
							local name=label(title,legendX+13,0,tw,16,Enum.TextXAlignment.Left);name.Name="ChartLegendLabel";name.TextSize=11
							legendX=legendX+tw+23
						end
					end
				end
				for j,sr in ipairs(list) do
					local points={}
					local lx,ly=nil,nil
					for i,r in ipairs(sr) do
						local step=pw/math.max(1,maxn)
						local x=seriesX(i,maxn)
						local y=yy(r.v);local zero=yy(0)
						if kind=="DepthChart" then
							x=j==1 and left+pw*.5*i/math.max(1,#sr) or left+pw*.5+pw*.5*(i-1)/math.max(1,#sr)
						end
						if kind=="RadarChart" then
							local a=-pi/2+2*pi*(i-1)/#sr
							local rad=rr*(r.v-lo)/(hi-lo)
							x=cx+rad*cos(a); y=cy+rad*sin(a)
						elseif kind=="BarChart" then
							local bw=step*.8/count
							x=x-step*.4+(j-.5)*bw
							ctx:radius(rect(x-bw*.43,math.min(y,zero),bw*.86,abs(zero-y),r.c),3)
						end
						table.insert(points,{x=x,y=y,r=r});
						if kind~="BarChart" and kind~="AreaChart" and kind~="LineChart" and lx then
							if kind=="DepthChart" then line(lx,ly,x,ly,r.c,2);line(x,ly,x,y,r.c,2) else line(lx,ly,x,y,r.c,2) end
						end
						if kind=="RadarChart" then ctx:radius(rect(x-2,y-2,4,4,r.c),2) end
						hit(x,y,r);lx,ly=x,y
					end
					if smoothChart then smooth(points,sr[1] and sr[1].c or "Chart1",kind=="AreaChart" and j==1,j>1 and kind=="AreaChart");registerTrack(points,series[j].Name or series[j].name or j,j) end
					if kind=="RadarChart" and #sr>2 then local rad=rr*(sr[1].v-lo)/(hi-lo);line(lx,ly,cx,cy-rad,sr[1].c,2) end
				end
			else
			niceScale();grid(rows)
			local zero=kind=="CandlestickChart" and bottom or yy(0);rect(left,math.clamp(zero,top,bottom),pw,1,"Border")
			local points={}
			local maxvol=0
			if kind=="CandlestickChart" then for _,r in ipairs(rows) do maxvol=math.max(maxvol,num(r.t.volume or r.t.Volume,0)) end end
			for i,r in ipairs(rows) do
				local step=pw/n;local x=seriesX(i,n);local y=yy(r.v);table.insert(points,{x=x,y=y,r=r})
				if kind=="BarChart" then ctx:radius(rect(x-step*.35,math.min(zero,y),step*.7,abs(zero-y),r.c),3)
				elseif kind=="CandlestickChart" then
					local t=r.t
					local op=num(t.open or t.Open,r.v);local cl=num(t.close or t.Close,r.v)
					local hh=yy(num(t.high or t.High,math.max(op,cl)));local ll=yy(num(t.low or t.Low,math.min(op,cl)))
					local cc=cl>=op and "Success" or "Danger"
					if maxvol>0 then local vh=math.max(0,num(t.volume or t.Volume,0))*ht*.2/maxvol;rect(x-step*.27,bottom-vh,step*.54,vh,cc,0,.75) end
					rect(x-.5,math.min(hh,ll),1,abs(hh-ll),cc);rect(x-step*.27,math.min(yy(op),yy(cl)),step*.54,abs(yy(op)-yy(cl)),cc)
					hit(x,y,r,string.format("O %g  H %g  L %g  C %g",op,num(t.high or t.High,math.max(op,cl)),num(t.low or t.Low,math.min(op,cl)),cl))
				else
					if kind=="DepthChart" and lx then line(lx,ly,x,ly,"Success",2);line(x,ly,x,y,"Success",2) end
				end
				if kind~="CandlestickChart" then hit(x,y,r) end
				lx,ly=x,y
			end
			if smoothChart then smooth(points,"Chart1",kind=="AreaChart",false);registerTrack(points,o.SeriesName or o.Title or "Value",1) end
			end
		end
		-- Keep pointer widgets outside the rebuilt geometry layer: zero
		-- creations on pointer movement and the same instances across redraws.
		if not cursor then
			cursor=ctx:frame(plot,{Name="ChartCrosshair",Size=UDim2.fromOffset(1,1),BackgroundTransparency=.55,ZIndex=4,Visible=false,Active=false},"Muted")
			marker=ctx:frame(plot,{Name="ChartHoverMarker",Size=UDim2.fromOffset(8,8),ZIndex=4,Visible=false,Active=false},"Primary");ctx:radius(marker,4);ctx:stroke(marker,"Text")
			hoverTip=ctx:text(plot,"",{Name="ChartHoverTooltip",Position=UDim2.fromOffset(0,0),Size=UDim2.fromOffset(118,28),TextSize=11,TextWrapped=true,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=Enum.TextXAlignment.Left,BackgroundTransparency=0,ZIndex=5,Active=false,Visible=false},"Text")
			ctx:bind(hoverTip,"BackgroundColor3","Elevated");ctx:radius(hoverTip,6);ctx:stroke(hoverTip,"Border");if ctx.pad then ctx:pad(hoverTip,6) end
		end
		cursor.Size=UDim2.fromOffset(1,math.max(1,plotBottom-plotTop))
	end
	queue=function()
		if pending or dead then return end
		pending=true;task.defer(function() pending=false;if not dead then draw() end end)
	end
	local function fmt(value,interpolated)
		if type(o.HoverFormatter)=="function" then local ok,result=pcall(o.HoverFormatter,value,interpolated);if ok and result~=nil then return tostring(result) end end
		if interpolated then return (string.format("%.2f",value):gsub("0+$",""):gsub("%.$","")) end
		return tostring(value)
	end
	local function pointLabel(point,index) local r=point.r;return tostring(r.t.label or r.t.Label or r.t.date or index) end
	-- Uniformly spaced data means direct indexing, not a linear nearest-point
	-- search on every motion event. The y and value interpolation use the same
	-- monotone Hermite function as smooth(), so affine y scaling agrees.
	local function evaluate(track,x)
		local pts=track.Points;local n=#pts;local first,last=pts[1],pts[n]
		if n==1 or x<=first.x then return first.x,first.y,first.r.v,1,1,1,false,pointLabel(first,1) end
		if x>=last.x then return last.x,last.y,last.r.v,n,n,n,false,pointLabel(last,n) end
		local u=(x-first.x)/(last.x-first.x)*(n-1);local index=math.min(n-1,math.floor(u)+1);local f=u-(index-1)
		local a,b=pts[index],pts[index+1]
		if f<1e-8 then return a.x,a.y,a.r.v,index,index,index,false,pointLabel(a,index) end
		if 1-f<1e-8 then return b.x,b.y,b.r.v,index+1,index+1,index+1,false,pointLabel(b,index+1) end
		local p,q=pts[math.max(1,index-1)],pts[math.min(n,index+2)]
		local y=curve(p.y,a.y,b.y,q.y,f);local value=curve(p.r.v,a.r.v,b.r.v,q.r.v,f)
		return x,y,value,f<.5 and index or index+1,index,index+1,true,pointLabel(a,index).." – "..pointLabel(b,index+1)
	end
	local function renderHover(x,markerX,y,text,readout,lineCount,showCursor,showMarker)
		if not cursor or not marker or not hoverTip then return false end
		local w,ht=plot.AbsoluteSize.X,plot.AbsoluteSize.Y
		cursor.Position=UDim2.fromOffset(x,plotTop);cursor.Visible=showCursor
		marker.Position=UDim2.fromOffset(markerX-4,y-4);marker.Visible=showMarker
		local tw=math.min(lineCount>1 and 218 or 180,w);local th=math.min(24+lineCount*16,ht)
		local tx=x+12;if tx+tw>w then tx=x-tw-12 end
		local ty=y-th-7;if ty<0 then ty=y+10 end
		if tooltipW~=tw or tooltipH~=th then tooltipW,tooltipH=tw,th;hoverTip.Size=UDim2.fromOffset(tw,th) end;hoverTip.Position=UDim2.fromOffset(math.clamp(tx,0,math.max(0,w-tw)),math.clamp(ty,0,math.max(0,ht-th)))
		if hoverTip.Text~=text then hoverTip.Text=text end;if not hoverTip.Visible then hoverTip.Visible=true end;if tip.Text~=readout then tip.Text=readout end
		return true
	end
	local function setState(x,y,value,index,leftIndex,rightIndex,interpolated,seriesIndex,label)
		hoverState.Active=true;hoverState.X=x;hoverState.Y=y;hoverState.Value=value;hoverState.Index=index;hoverState.LeftIndex=leftIndex;hoverState.RightIndex=rightIndex;hoverState.Interpolated=interpolated;hoverState.SeriesIndex=seriesIndex;hoverState.Label=label
	end
	local function nearest(x,y)
		if specialHit then return specialHit(x,y) end
		local best,bestIndex,dist=nil,nil,math.huge
		for i,p in ipairs(hits) do
			local dx,dy=x-p.x,y-p.y
			if p.a and abs(dx)<=p.a and abs(dy)<=p.b then return p,i end
			local d=dx*dx+dy*dy;if d<dist then best,bestIndex,dist=p,i,d end
		end
		return best,bestIndex
	end
	local function comparative(p,index)
		local text=p.s;local readout=p.s;local count=1
		if discreteGroups and p.category then
			local title=groupMeta[p.category] or p.r.label
			text=title;readout=title;count=0
			for _,idx in ipairs(discreteGroups[p.category]) do
				local item=hits[idx];local val=fmt(item.r.v,false)..tostring(o.Unit or "")
				count+=1;local row=hoverSeries[count] or {};hoverSeries[count]=row
				row.Name=item.name;row.Value=item.r.v;row.SeriesIndex=item.series;row.Interpolated=false;row.Boundary=false
				local part=item.name..": "..val;text=text.."\n"..part;readout=readout.."  |  "..part
			end
			hoverState.Count=count
		elseif p.name then text=p.name.."\n"..p.r.label.." · "..fmt(p.r.v,false)..tostring(o.Unit or "");readout=p.s end
		return text,readout,count
	end
	local function inspectDiscrete(index,seriesIndex,selectIt)
		if dead or not visible() then return false end
		local p,track
		if smoothChart then
			if seriesIndex==nil then track=tracks[1] else for _,candidate in ipairs(tracks) do if candidate.SeriesIndex==seriesIndex then track=candidate;break end end end
			p=track and track.Points[index]
		else
			if seriesIndex and groupHitIndex then index=groupHitIndex[seriesIndex] and groupHitIndex[seriesIndex][index] or 0 end
			p=hits[index]
		end
		if not p then return false end
		local raw=p.r;local label=track and pointLabel(p,index) or raw.label
		local text=(track and (track.Name..": ") or "")..fmt(raw.v,false)
		setState(p.x,p.y,raw.v,index,index,index,false,track and track.SeriesIndex or p.series or 1,label)
		hoverState.Discrete=true;hoverState.Count=0;hoverState.Boundary=false
		if decorateHover then decorateHover(index) end
		local hoverText,readout,lines=comparative(p,index)
		if kind=="FunnelChart" then tip.Text=p.s elseif kind=="DonutChart" or kind=="RadialChart" then tip.Text=label.." · "..text else renderHover(p.x,p.x,p.y,track and (label.."\n"..text) or hoverText,track and (label.." · "..text) or readout,lines,smoothChart or kind=="BarChart" or kind=="DepthChart" or kind=="CandlestickChart",kind~="TreemapChart" and kind~="GaugeChart" and kind~="DonutChart" and kind~="RadialChart" and kind~="HeatmapChart") end
		if selectIt then ctx:emit(o.OnSelect or o.onSelect,raw.t,raw.v,raw.label) end
		return true
	end
	function h:InspectPoint(index,seriesIndex) return inspectDiscrete(math.floor(num(index,0)),seriesIndex,false) end
	function h:SelectPoint(index,seriesIndex) return inspectDiscrete(math.floor(num(index,0)),seriesIndex,true) end
	function h:HideHover() hideHover() end
	function h:GetHover()
		if not hoverState.Active then return nil end
		local out=table.clone(hoverState);out.Series={}
		for i=1,hoverState.Count or 0 do out.Series[i]=table.clone(hoverSeries[i]) end
		return out
	end
	function h:HoverAt(x,y)
		if dead or not visible() or not num(x,nil) or not num(y,nil) then return false end
		if continuous and tracks[1] then
			x=math.clamp(x,plotLeft,plotRight)
			if hoverState.Active and not hoverState.Discrete and hoverState.X==x then return true end
			local px,py,value,index,li,ri,approx,label=evaluate(tracks[1],x)
			setState(x,py,value,index,li,ri,approx,tracks[1].SeriesIndex,label);hoverState.Discrete=false;hoverState.Count=#tracks;hoverState.Boundary=abs(px-x)>1e-6
			local header=(approx and "Interpolated · " or hoverState.Boundary and "Boundary sample · " or "")..label
			local text=header;local readout=header
			for j,track in ipairs(tracks) do
				local v,est,sampleX
				if j==1 then v,est,sampleX=value,approx,px else local sx,_,v2,_,_,_,est2=evaluate(track,x);v,est,sampleX=v2,est2,sx end
				local row=hoverSeries[j];row.Value=v;row.Interpolated=est;row.Boundary=abs(sampleX-x)>1e-6
				local line=track.Name..": "..(est and "≈ " or "")..fmt(v,est)..(row.Boundary and " (boundary)" or "")
				text=text.."\n"..line;readout=readout.."  |  "..line
			end
			return renderHover(x,px,py,text,readout,#tracks,true,true)
		end
		local best,index=nearest(x,y);if not best then hideHover();return false end
		-- Discrete pointer movement within the same supplied record is a no-op.
		if hoverState.Active and hoverState.Discrete and hoverState.Index==index and hoverState.X==best.x and hoverState.Y==best.y then return true end
		setState(best.x,best.y,best.r.v,index,index,index,false,best.series or 1,best.r.label)
		hoverState.Discrete=true;hoverState.Count=0;hoverState.Boundary=false
		if decorateHover then decorateHover(index) end
		if kind=="DonutChart" or kind=="RadialChart" or kind=="FunnelChart" then tip.Text=best.s;return true end
		local hoverText,readout,lines=comparative(best,index)
		return renderHover(best.x,best.x,best.y,hoverText,readout,lines,smoothChart or kind=="BarChart" or kind=="DepthChart" or kind=="CandlestickChart",kind~="TreemapChart" and kind~="GaugeChart" and kind~="DonutChart" and kind~="RadialChart" and kind~="HeatmapChart")
	end
	local function point(input,selectIt)
		if not input.Position then return end
		local x=input.Position.X-plot.AbsolutePosition.X;local y=input.Position.Y-plot.AbsolutePosition.Y
		if not h:HoverAt(x,y) then return end
		-- Clicking reports an actual supplied record, even while the displayed
		-- hover point between records is an interpolated estimate.
		if selectIt then local best=nearest(x,y);if best then ctx:emit(o.OnSelect or o.onSelect,best.r.t,best.r.v,best.r.label) end end
	end
	plot.Active=true;plot.Selectable=true
	ctx:connect(root,plot.MouseLeave,hideHover)
	ctx:connect(root,plot.InputChanged,function(i) if i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch then point(i,false) end end)
	ctx:connect(root,plot.InputBegan,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then point(i,true) end end)
	-- Keyboard/gamepad focus owns one temporary input connection, no idle
	-- global listener or per-frame loop. Exact supplied points are selected.
	ctx:connect(root,plot.SelectionGained,function()
		stopKeys();if not visible() then return end
		keyIndex=1;h:InspectPoint(keyIndex)
		local service=game:GetService("UserInputService")
		keyConnection=service.InputBegan:Connect(function(input,processed)
			if not visible() or dead then stopKeys();hideHover();return end
			if processed or service:GetFocusedTextBox() then return end
			local count=smoothChart and tracks[1] and #tracks[1].Points or #hits;if count<=0 then return end
			local key=input.KeyCode
			if key==Enum.KeyCode.Left or key==Enum.KeyCode.DPadLeft then keyIndex=math.max(1,keyIndex-1);h:InspectPoint(keyIndex)
			elseif key==Enum.KeyCode.Right or key==Enum.KeyCode.DPadRight then keyIndex=math.min(count,keyIndex+1);h:InspectPoint(keyIndex)
			elseif key==Enum.KeyCode.Return or key==Enum.KeyCode.ButtonA then h:SelectPoint(keyIndex) end
		end)
	end)
	ctx:connect(root,plot.SelectionLost,function() stopKeys();hideHover() end)
	ctx:connect(root,plot:GetPropertyChangedSignal("AbsoluteSize"),queue)
	ctx:connect(root,root:GetPropertyChangedSignal("AbsoluteSize"),function() layoutHeader();queue() end)
	local ancestor=root
	while ancestor do
		if ancestor.IsA then
			if ancestor:IsA("GuiObject") then ctx:connect(root,ancestor:GetPropertyChangedSignal("Visible"),function() if not visible() then stopKeys();hideHover() end;queue() end) end
			if ancestor:IsA("ScreenGui") then ctx:connect(root,ancestor:GetPropertyChangedSignal("Enabled"),function() if not visible() then stopKeys();hideHover() end;queue() end) end
		end
		ancestor=ancestor.Parent
	end
	-- Palette-only changes never schedule a geometry redraw or clear hover.
	local function cleanup()
		dead=true;stopKeys();hideHover();table.clear(hits);table.clear(tracks);table.clear(derived);table.clear(derivedTokens)
		if unobserve then unobserve();unobserve=nil end
	end
	ctx:connect(root,root.Destroying,cleanup)
	function h:SetData(d) data=d;revision+=1;queue() end
	function h:GetTimeframe() return currentTimeframe end
	function h:SetTimeframe(key)
		if not timeframes or not timeframes[key] then return false end
		if currentTimeframe==key and data==timeframes[key] then return true end
		currentTimeframe=key;data=timeframes[key];revision+=1
		for k,b in pairs(buttons) do b.BackgroundTransparency=k==key and 0 or 1;ctx:bind(b,"BackgroundColor3",k==key and "Secondary" or "Background");ctx:bind(b,"TextColor3",k==key and "Text" or "Muted") end
		queue();ctx:emit(o.OnTimeframeChanged,key);return true
	end
	function h:Destroy() if dead then return end;cleanup();root:Destroy() end
	queue();return h
end
for _,k in ipairs({"AreaChart","BarChart","LineChart","DonutChart","RadialChart","HeatmapChart","CandlestickChart","DepthChart","RadarChart","FunnelChart","GaugeChart","TreemapChart"}) do
	local name=k
	M[name]=function(ctx,parent,opts) return make(name,ctx,parent,opts) end
end
return M
