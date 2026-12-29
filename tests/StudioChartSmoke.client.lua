--!nonstrict
-- Native Roblox Studio only. Insert as LocalScript in a disposable copy of the R13 place.
-- This checks wrapper constructors, bounded data and native geometry creation; no real service/game actions.
local RunService=game:GetService("RunService")
if not RunService:IsStudio() then return end
local VesperaUI=require(game:GetService("ReplicatedStorage"):WaitForChild("VesperaUI"))
local ChartModule=require(game:GetService("ReplicatedStorage").VesperaUI.components.charts)
local window=VesperaUI:CreateWindow({name="Chart smoke",sidebarLayout=false,configuration={autoSave=false,autoLoad=false}})
local tab=window:CreateTab({name="Chart smoke"})
window:Navigate(tab)
task.wait(2.8)
local count=0
for _,kind in ipairs(ChartModule.GetKinds()) do
 local data=if kind=="HeatmapChart" then {{1,2},{3,4}} elseif kind=="CandlestickChart" then {{label="A",open=1,high=4,low=0,close=3,volume=10}} elseif kind=="DepthChart" then {Bids={1,2},Asks={2,4}} else {{label="A",value=10},{label="B",value=20},{label="C",value=30}}
 local chart=tab:CreateChart(kind,{Title=kind,Height=240,Data=data})
 assert(chart and chart.Root and chart.Root.Parent,kind.." mount")
 task.wait(.12)
 assert(chart:SetData({}),kind.." empty update")
 assert(chart:SetData(data),kind.." valid update")
 assert(not chart:SetData({math.huge}),kind.." rejects non-finite")
 assert(chart:SetHeight(260),kind.." resize")
 task.wait(.12)
 assert(chart:GetSize().Y>=240,kind.." native layout")
 chart:InspectPoint(1);chart:HideHover()
 chart:Destroy();assert(not chart.Root.Parent,kind.." cleanup")
 count+=1
end
assert(count==12,"All twelve constructors")
print("[R13 Studio chart smoke] PASS",count,"native chart constructors and update/resize/cleanup; visual inspection still required")
window:Unload()
