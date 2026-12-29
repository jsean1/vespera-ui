--!nonstrict
-- Local comparative Vespera Studio benchmark. Separate test place ONLY.
-- Install the exact R13 baseline as ReplicatedStorage.VesperaBaseline and the
-- optimized package as ReplicatedStorage.VesperaOptimized. No external services.
local RunService=game:GetService("RunService")
if not RunService:IsStudio() or not RunService:IsClient() then return end
local Players=game:GetService("Players")
local Storage=game:GetService("ReplicatedStorage")
local HttpService=game:GetService("HttpService")
local player=Players.LocalPlayer
local playerGui=player:WaitForChild("PlayerGui")
local baseline=Storage:FindFirstChild("VesperaBaseline")
local optimized=Storage:FindFirstChild("VesperaOptimized")
assert(baseline and optimized,"Use the separate compare place with both native ModuleScripts")
local versions={{name="R13 baseline",module=baseline,api=require(baseline)},{name="Vespera optimized",module=optimized,api=require(optimized)}}
local WARMUPS=math.clamp(tonumber(script:GetAttribute("Warmups")) or 2,1,5)
local SAMPLES=math.clamp(tonumber(script:GetAttribute("Samples")) or 7,3,25)
local function clock()return os.clock()*1000 end
local function settle()
 RunService.Heartbeat:Wait();RunService.Heartbeat:Wait()
end
local function waitShown(w)
 local deadline=os.clock()+5
 repeat RunService.Heartbeat:Wait() until (w.hasShownOnce and not w.animating) or os.clock()>deadline
 assert(w.hasShownOnce and not w.animating,"Window did not settle")
 settle()
end
local function descendants()return #playerGui:GetDescendants()end
local function idleFrames()
 local values={}
 for _=1,30 do values[#values+1]=RunService.Heartbeat:Wait()*1000 end
 table.sort(values)
 return values[math.ceil(#values*.5)],values[math.ceil(#values*.95)]
end
local function sampleData(kind,phase)
 if kind=="HeatmapChart" then
  local rows={};for y=1,8 do rows[y]={};for x=1,16 do rows[y][x]=(x*11+y*7+phase)%31 end end;return rows
 elseif kind=="CandlestickChart" then
  local rows={};for i=1,48 do local v=30+(i%17)+phase;rows[i]={label=tostring(i),open=v,high=v+8,low=v-2,close=v+4,volume=50+i}end;return rows
 elseif kind=="DepthChart" then
  local a,b={},{};for i=1,36 do a[i]={label=tostring(100-i),value=i*2+phase};b[i]={label=tostring(100+i),value=i*3+phase}end
  return {Bids=a,Asks=b}
 elseif kind=="AreaChart" or kind=="LineChart" or kind=="BarChart" or kind=="RadarChart" then
  local series={};for j=1,4 do local rows={};for i=1,36 do rows[i]=(i*7+j*13+phase)%67 end;series[j]={Name="Series "..j,Data=rows,Color="Chart"..j}end;return {Series=series}
 elseif kind=="GaugeChart" then return {{label="Value",value=50+phase}}
 else
  local rows={};local n=if kind=="DonutChart" then 6 elseif kind=="RadialChart" then 5 else 12
  for i=1,n do rows[i]={label="Sample "..i,value=i*3+phase}end;return rows
 end
end
local kinds={"AreaChart","BarChart","LineChart","DonutChart","RadialChart","HeatmapChart","CandlestickChart","DepthChart","RadarChart","FunnelChart","GaugeChart","TreemapChart"}
local function trial(version,workload)
 local first=descendants()
 local mem=gcinfo()
 local start=clock()
 local w=version.api:CreateWindow({name="Local benchmark",subtitle=version.name,configuration={autoSave=false,autoLoad=false}})
 w.settings.reducedMotion=true;w:_applyMotion()
 local chartHandles={}
 if workload=="12 charts" then
  local tab=w:CreateTab({name="Charts"})
  local Chart=require(version.module.components.charts)
  for _,kind in ipairs(kinds)do
   chartHandles[#chartHandles+1]=Chart.mount(tab,w,kind,{Title=kind,Data=sampleData(kind,0),Height=200})
  end
  w:Navigate(tab)
 else
  local count=tonumber(workload)
  local tabs={}
  for i=1,5 do tabs[i]=w:CreateTab({name="Tab "..i})end
  for i=1,count do
   local tab=tabs[1+(i-1)%5];local kind=i%5;local name="Sample "..i
   if kind==0 then tab:CreateToggle({name=name,value=false,forgetState=true})
   elseif kind==1 then tab:CreateSlider({name=name,range={0,100},value=i%100,forgetState=true})
   elseif kind==2 then tab:CreateDropdown({name=name,options={"A","B","C"},value="A",forgetState=true})
   elseif kind==3 then tab:CreateInput({name=name,value="Local preview",forgetState=true})
   else tab:CreateButton({name=name,callback=function()end})end
  end
  w:Navigate(tabs[1])
 end
 local build=clock()-start
 start=clock();waitShown(w);local firstLayout=clock()-start
 local peak=descendants()
 start=clock()
 if workload=="12 charts" then
  for i,h in ipairs(chartHandles)do assert(h:SetData(sampleData(kinds[i],5)))end
 else
  local Search=require(version.module.components.search)
  Search.open(w);if w.searchInput then w.searchInput.Text="Sample 4" end
  settle();Search.close(w,{animate=false})
 end
 local update=clock()-start
 start=clock();settle();local settled=clock()-start
 peak=math.max(peak,descendants())
 local idleP50,idleP95=idleFrames()
 start=clock();w:Unload();local unload=clock()-start
 settle();local after=descendants()
 return {buildMs=build,firstLayoutMs=firstLayout,updateMs=update,settledMs=settled,unloadMs=unload,
  guiDeltaPeak=peak-first,guiDeltaAfter=after-first,luaKBDiff=gcinfo()-mem,idleFrameP50Ms=idleP50,idleFrameP95Ms=idleP95}
end
local function percentile(values,p)
 table.sort(values);return values[math.max(1,math.ceil(#values*p))]
end
local function summarize(rows)
 local result={}
 for key in pairs(rows[1])do
  local values={};for _,row in ipairs(rows)do values[#values+1]=row[key]end
  result[key]={p50=percentile(values,.5),p95=percentile(values,.95)}
 end
 return result
end
print("[Vespera native benchmark] Studio client; Lua CPU and GUI descendants, Heartbeat intervals not GPU FPS.")
local idleP50,idleP95=idleFrames()
print("[Vespera native benchmark] no-window idle",HttpService:JSONEncode({p50=idleP50,p95=idleP95}))
for _,workload in ipairs({"100","500","12 charts"})do
 local results={{},{}}
 for i=1,WARMUPS+SAMPLES do
  -- Alternate order to reduce systematic warm-cache bias.
  local order=if i%2==1 then {1,2} else {2,1}
  for _,index in ipairs(order)do
   local result=trial(versions[index],workload)
   if i>WARMUPS then table.insert(results[index],result)end
  end
 end
 for i,version in ipairs(versions)do
  print("[Vespera native benchmark]",HttpService:JSONEncode({version=version.name,workload=workload,warmups=WARMUPS,samples=SAMPLES,results=summarize(results[i])}))
 end
end
print("[Vespera native benchmark] COMPLETE")
