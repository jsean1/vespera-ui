--!nonstrict
-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.
-- Modified for this Studio-only visual preview: no host/executor/network access.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VesperaUI = require(ReplicatedStorage.VesperaUI)

-- Let the viewport settle before opening, so the window fits to the full screen size.
task.wait(2)

-- Localization. Keys are the English source strings exactly as they read in the UI. A partial table
-- is fine, anything left out stays in English. German is added at runtime to show that path too.
local translations = {
    fr = {
        ["Preview"] = "Jeu",
        ["Interface"] = "Interface",
        ["Auto Advance"] = "Preview shortcut auto",
        ["Reduced Motion"] = "Animations réduites",
        ["View angle"] = "Champ de vision",
        ["Display Name"] = "Nom du joueur",
    },
    es = {
        ["Preview"] = "Juego",
        ["Interface"] = "Interfaz",
        ["Auto Advance"] = "Preview shortcut automático",
        ["Reduced Motion"] = "Movimiento reducido",
        ["View angle"] = "Campo de visión",
        ["Display Name"] = "Nombre del jugador",
    },
}

local window = VesperaUI:CreateWindow({
    name = "Vespera UI",
    subtitle = "Studio showcase",
    titleImage = "rbxassetid://125823673784681", -- existing native sample icon, optional title artwork
    translations = translations,
    sidebarLayout = false, -- official top-tab layout, matching the reference
    configuration = {
        autoSave = true,
        autoLoad = true,
        fileName = "VesperaShowcase",
    },
})

-- Optional avatar presentation APIs; nil restores native defaults. No account data changes.
window:SetHeaderAvatarSize(30)
window:SetHeaderAvatarStyle({image="rbxassetid://125823673784681",rim=Color3.fromRGB(150,150,150)})
-- window:SetProfileAvatarSize(76)
window:SetProfileAvatarStyle({image="rbxassetid://125823673784681",rim=Color3.fromRGB(150,150,150)})
-- Explicitly fictional local presentation data, never player/game stats.
window:SetProfileDetails({
    { label = "Sample balance", value = "$12,400" },
    { label = "Demo level", value = "08" },
    { label = "Session", value = "Studio preview" },
    { label = "Sample points", value = "240" },
    { label = "Demo rank", value = "Silver" },
    { label = "Sample tasks", value = "4" },
    { label = "Local theme", value = "Default" },
    { label = "Demo badge", value = "Preview" },
    { label = "Mock streak", value = "03" },
    { label = "Sample region", value = "Local" },
    { label = "Demo mode", value = "Practice" },
    { label = "Sample status", value = "Ready" },
})

-- Rail sections group the tabs under them. Sidebar layout only - on the top strip they do
-- nothing. This one heads the list, so it carries no space above it.
window:CreateSection({ name = "General" })

-- Home ----------------------------------------------------------------------
local home = window:CreateTab({ name = "Home", icon = 93364949241311 })

-- Developer-only examples are opt-in in this reference-matched preview.
if script:GetAttribute("DeveloperControls") == true then
    window:CreateTab({ name = "Locked", locked = "This tab is locked" })
    home:CreateSection({ name = "Audio", collapsible = true, flag = "AudioCollapsed" })
    local music = home:CreateToggle({ name = "Music", value = true })
    local volume = home:CreateInput({ name = "Volume", value = "80", min = 0, max = 100, visibleWhen = music })
    volume:OnChanged(function(value)
        print("Volume", value)
    end)
    home:CreateButton({
        name = "Reset volume",
        enabledWhen = music,
        callback = function()
            volume:Reset()
        end,
    })

    local demo = window:CreateTab({ name = "Developer", icon = 100604009889706 })
    demo:CreateSection({ name = "Custom control" })
    local counterButton
    local counter = demo:CreateCustom({
        name = "Counter",
        value = 0,
        flag = "DemoCounter",
        height = 42,
        render = function(frame, control)
            counterButton = Instance.new("TextButton")
            counterButton.Size = UDim2.fromScale(1, 1)
            counterButton.TextSize = 16
            counterButton.Parent = frame
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 16)
            corner.Parent = counterButton
            control:Connect(counterButton.Activated, function()
                control:Set(control.value + 1)
            end)
            return nil
        end,
        update = function(_, value, theme)
            counterButton.Text = "Count  ·  " .. tostring(value)
            counterButton.FontFace = theme.Font
            counterButton.TextColor3 = theme.ContentColor
            counterButton.BackgroundColor3 = theme.StatBackground
        end,
    })
    demo:CreateButton({
        name = "Reset counter",
        callback = function()
            counter:Reset()
        end,
    })
    demo:CreateSection({ name = "Element updates" })
    local sample
    local function createSample()
        sample = demo:CreateToggle({ name = "Sample toggle", description = "Original description", forgetState = true })
    end
    demo:CreateButton({
        name = "Update label and icon",
        callback = function()
            if sample then
                sample:SetName("Updated toggle")
                sample:SetDescription("Updated description")
                sample:SetIcon(93364949241311)
            end
        end,
    })
    demo:CreateButton({
        name = "Remove sample",
        callback = function()
            if sample then
                sample:Destroy()
                sample = nil
            end
        end,
    })
    demo:CreateButton({
        name = "Restore sample",
        callback = function()
            if not sample then
                createSample()
            end
        end,
    })
    createSample()
end

home:CreateSection({ name = "Preview" })

home:CreateToggle({
    name = "Auto Advance",
    description = "Automatically advances a preview preference (demo only; no game action).",
    value = true,
    info={title="Local preview toggle",summary="This is a presentation-only sample control.",detail="Changing it updates a local mock preference and prints its value. No real gameplay action runs."},
    searchIcon="rbxassetid://125823673784681",
    callback = function(value)
        print("Auto Advance:", value)
    end,
})

home:CreateToggle({
    name = "Reduced Motion",
    description = "Disables screen shake and camera effects for a smoother experience.",
    callback = function(value)
        print("Reduced Motion:", value)
    end,
})

home:CreateSlider({
    name = "View angle",
    numericInput = true,
    aliases = { "FOV", "Camera zoom" },
    range = { 70, 120 },
    increment = 1,
    value = 90,
    suffix = "°",
    callback = function(value)
        print("Mock View angle:", value)
    end,
})

home:CreateSection({ name = "Interface" })

home:CreateToggle({ name = "Show FPS Counter" })

home:CreateDropdown({
    name = "Quality",
    options = { "Low", "Medium", "High", "Ultra" },
    value = "High",
    callback = function(value)
        print("Quality:", value)
    end,
})

home:CreateDropdown({
    name = "Display Options",
    description = "Select any combination of local display preferences.",
    multiSelect = true,
    options = { "Grid", "Labels", "Guides", "Tooltips" },
    value = { "Grid", "Labels" },
    placeholder = "None selected",
    flag = "demo_display_options",
    callback = function(selected)
        print("Display Options:", table.concat(selected, ", "))
    end,
})

home:CreateSection({ name = "Feedback" })

home:CreateButton({
    name = "Send Notification",
    icon = 93364949241311,
    callback = function()
        window:Notify({
            title = "Auto-saved",
            content = "Your configuration was saved.",
            icon = 125823673784681,
        })
    end,
})

home:CreateButton({
    name = "Send Toast",
    icon = 125823673784681,
    callback = function()
        window:Toast({ title = "Saved", icon = 125823673784681 })
    end,
})

home:CreateButton({
    name = "Open Popup",
    icon = 83277910885129,
    callback = function()
        window:Popup({
            title = "Reset everything?",
            content = "This clears every saved value and puts the menu back to its defaults. You can't undo it.",
            icon = 83277910885129,
            options = {
                { text = "Cancel" },
                { text = "Reset", style = "danger" },
            },
        })
    end,
})

-- Independent responsive native columns. At narrow widths they stack without moving content.
home:CreateSection({name="Responsive columns"})
local columns=home:CreateColumns({minColumnWidth=220})
columns.Left:CreateSection({name="Local functions"})
columns.Right:CreateSection({name="Sample infographic"})
local sampleStat=columns.Right:CreateStat({name="Sample score",value=25})
local sampleProgress=columns.Right:CreateProgress({name="Demo completion",steps=4,value=1})
columns.Left:CreateToggle({name="Preview option",value=false,
    info={title="Preview option",summary="A local display preference used only in this example."}})
columns.Left:CreateButton({name="Advance sample",callback=function()sampleStat:Set(50);sampleProgress:Set(2)end})
columns.Left:CreateButton({name="Reset sample",callback=function()sampleStat:Set(25);sampleProgress:Set(1)end})

-- Controls --------------------------------------------------------------------
local controls = window:CreateTab({ name = "Controls", icon = 84750991656135 })

controls:CreateSection({ name = "Display" })

controls:CreateToggle({ name = "Guides", value = true })

controls:CreateSlider({ name = "Smoothness", range = { 0, 100 }, value = 40, suffix = "%" })

controls:CreateDropdown({
    name = "Modules",
    description = "Pick any combination of local display preferences.",
    multiSelect = true,
    options = { "Guides", "Indicators", "Highlights", "Panels" },
    value = { "Indicators" },
    placeholder = "None selected",
})

-- Fields --------------------------------------------------------------------
local fields = window:CreateTab({ name = "Fields", icon = 100604009889706 })

fields:CreateSection({ name = "Setup" })
fields:CreateSlider({name="Preview quality",description="Discrete local display levels.",values={"None","Low","Medium","High"},value="Medium",forgetState=true})
fields:CreateSlider({name="Sample intensity",description="Numeric input and native green-to-red value fill.",range={0,100},increment=5,value=35,numericInput=true,
    colorStops={{at=0,color=Color3.fromRGB(26,190,120)},{at=.5,color=Color3.fromRGB(235,190,55)},{at=1,color=Color3.fromRGB(225,70,70)}},forgetState=true})

fields:CreateInput({ name = "Display Name", placeholder = "Enter a name" })

fields:CreateInput({
    name = "Sample Capacity",
    description = "Numeric only, commits when you click away or press enter.",
    numeric = true,
    value = "16",
})

fields:CreateKeybind({ name = "Preview shortcut", value = Enum.KeyCode.LeftShift })

fields:CreateKeybind({
    name = "Zoom",
    description = "Hold mode: fires true once held, false on release.",
    value = Enum.KeyCode.C,
    hold = true,
    callback = function(holding)
        print("Zoom:", holding)
    end,
})

fields:CreateColorPicker({ name = "Highlight", color = Color3.fromRGB(96, 205, 255) })

-- Stats ---------------------------------------------------------------------
local stats = window:CreateTab({ name = "Stats", icon = 85925158736685 })
stats:CreateSection({ name = "Session" })
local revenue = stats:CreateStat({ name = "Revenue", prefix = "$", value = 12400 })
local completed = stats:CreateStat({ name = "Completed", value = 128 })
local rounds = 0
stats:CreateSection({ name = "Round simulator" })
local progress = stats:CreateProgress({
    name = "Session goal", description = "Five fictional rounds complete the local session milestone.",
    steps = 5, value = 0,
})
local last = stats:CreateText({ name = "Last round", text = "Ready • Local demo data only." })
stats:CreateButton({
    name = "Simulate Round",
    description = "Generate one fictional result and update the live stats.",
    callback = function()
        local earned, scored = math.random(500, 3000), math.random(1, 20)
        rounds += 1
        revenue:Set(revenue.value + earned)
        completed:Set(completed.value + scored)
        progress:Set(math.min(rounds, 5))
        last:Set(string.format("Round %02d • +$%s revenue • +%d score", rounds, tostring(earned), scored))
        if rounds == 5 then window:Toast({ title = "Session milestone complete" }) end
    end,
})
stats:CreateButton({
    name = "Reset Session",
    description = "Restore the original fictional totals.",
    callback = function()
        rounds = 0
        revenue:Set(12400)
        completed:Set(128)
        progress:Set(0)
        last:Set("Ready • Local demo data only.")
    end,
})

-- Workflow ------------------------------------------------------------------
local workflow = window:CreateTab({ name = "Workflow", icon = 100604009889706 })
workflow:CreateSection({ name = "Workflow overview" })
local StageProgress = require(ReplicatedStorage.VesperaUI.components.stageProgress)
local Graph = require(ReplicatedStorage.VesperaUI.components.workflowGraph)
local graph = Graph.mount(workflow,window,{
    showGrid=false,panEnabled=false,zoomEnabled=false,nodesDraggable=false,showControls=false,selectionEnabled=false,
    nodes={
        {id="plan",title="Plan",position=Vector2.new(0,0),status="Active",description="Local scope",icon=100604009889706},
        {id="build",title="Build",position=Vector2.new(165,0),status="Queued",description="Mock preview",icon=84750991656135},
        {id="review",title="Review",position=Vector2.new(165,110),status="Queued",description="Visual checks",icon=85925158736685},
        {id="done",title="Done",position=Vector2.new(330,110),status="Queued",description="Sample complete",icon=125823673784681},
    },
    edges={{id="plan-build",source="plan",target="build"},{id="build-review",source="build",target="review"},
        {id="review-done",source="review",target="done"}},
})
workflow:CreateSection({name="Local progress"})
StageProgress.mountWorkflow(workflow,window,{activeSpinner=true,onOutlineChanged=function(enabled)graph:SetOutline(enabled)end,onStageChanged=function(checkpoint)
    local stage=math.max(1,checkpoint-1)
    local ids={"plan","build","review","done"}
    local connections={"plan-build","build-review","review-done"}
    for i,id in ipairs(ids) do
        local complete=i<stage or stage==4
        graph:UpdateNode(id,{status=if complete then "Complete" elseif i==stage then "Active" else "Queued",progress=if complete then 1 elseif i==stage then .25 else 0})
    end
    for i,id in ipairs(connections) do graph:SetProgress(id,if i<stage then 1 else 0) end
end})

-- Generic local activity preview; buttons only change mock presentation state.
workflow:CreateSection({ name = "Floating activity" })
local demoActivity
workflow:CreateButton({ name = "Show activity", callback = function()
    local handle=window:ShowActivity({Title="Local preview",Status="Preparing sample",Progress=.1,Rate="Mock 1.25 steps/s",Icon=100604009889706,CompletionDelay=1.4})
    demoActivity=handle
    -- Finite mock presentation steps only; never starts real work.
    task.delay(.8,function() if demoActivity==handle and not window.unloaded then handle:Update({Status="Reviewing preview",Progress=.55}) end end)
    task.delay(1.6,function() if demoActivity==handle and not window.unloaded then handle:Update({Status="Finalizing sample",Progress=.85}) end end)
    task.delay(2.4,function() if demoActivity==handle and not window.unloaded then handle:Complete({Status="Sample ready"}) end end)
end })
workflow:CreateButton({ name = "Update activity", callback = function()
    if demoActivity then demoActivity:Complete({Status="Sample ready"}) end
end })
workflow:CreateButton({ name = "Dismiss activity", callback = function()
    if demoActivity then demoActivity:Dismiss();demoActivity=nil end
end })

-- Layout --------------------------------------------------------------------
local layout = window:CreateTab({ name = "Layout", icon = 84750991656135 })

layout:CreateSection({ name = "Layout options" })

local grid = layout:CreateGroup()

local leftColumn = grid:CreateGroup({ direction = "column" })
-- own flag: "Guides" is taken by the Controls toggle and derived flags must stay unique
leftColumn:CreateToggle({ name = "Guides", flag = "Layout optionsGuides", value = true })
leftColumn:CreateToggle({ name = "Highlights" })

local rightColumn = grid:CreateGroup({ direction = "column" })
rightColumn:CreateToggle({ name = "Indicators", value = true })
rightColumn:CreateToggle({ name = "Outlines" })

-- Text ----------------------------------------------------------------------
-- this one follows tabs, so it sits with a gap above it
window:CreateSection({ name = "Reference" })

local text = window:CreateTab({ name = "Text", icon = 100604009889706 })

text:CreateSection({ name = "Text" })

-- a title and a body, the usual shape
text:CreateText({
    name = "Read this first",
    text = "Text carries a title, a body, or both. Either half can be left out and the card closes up around what's left.",
})

-- title only, for a heading that isn't a section
text:CreateText({ name = "Heading on its own" })

-- body only, evenly padded with no room held for the missing title
text:CreateText({
    text = "Body on its own, for a note that doesn't need a heading over it.",
})

-- with an icon beside the title
text:CreateText({
    name = "Worth knowing",
    text = "An icon sits to the left of the title.",
    icon = 93364949241311,
})

local live = text:CreateText({ name = "Changes at runtime", text = "Waiting." })

text:CreateButton({
    name = "Rewrite the body",
    callback = function()
        live:Set("Rewritten at " .. os.date("%H:%M:%S") .. ".")
    end,
})

text:CreateButton({
    name = "Rewrite the title",
    callback = function()
        live:SetTitle("Retitled")
    end,
})

text:CreateSection({ name = "Dividers" })

text:CreateText({ text = "A plain rule, with the default room around it." })
text:CreateDivider()

text:CreateText({ text = "A rule with a word in the middle." })
text:CreateDivider({ text = "or" })

text:CreateText({ text = "More room above and below." })
text:CreateDivider({ text = "spaced", spacing = 24 })

text:CreateText({ text = "No rule at all, just the room. A spacer." })
text:CreateDivider({ line = false, spacing = 20 })

text:CreateText({ text = "The one below starts bare and gains a word." })
local divider = text:CreateDivider()

text:CreateButton({
    name = "Give the divider a word",
    callback = function()
        divider:Set("added later")
    end,
})

text:CreateButton({
    name = "Take it back off",
    callback = function()
        divider:Set("")
    end,
})

-- Language ------------------------------------------------------------------
local language = window:CreateTab({ name = "Language", icon = 100604009889706 })

language:CreateSection({ name = "Localization" })

local localeIds = { English = "en", ["Français"] = "fr", ["Español"] = "es", ["Deutsch"] = "de" }

language:CreateDropdown({
    name = "Language",
    description = "Switches every localized label in place. Untranslated strings stay in English.",
    options = { "English", "Français", "Español", "Deutsch" },
    value = "English",
    forgetState = true,
    callback = function(value)
        if value == "Deutsch" then
            window:RegisterTranslations({
                de = {
                    ["Preview"] = "Spiel",
                    ["Interface"] = "Benutzeroberfläche",
                    ["Auto Advance"] = "Auto-Preview shortcut",
                    ["View angle"] = "Sichtfeld",
                    ["Display Name"] = "Spielername",
                },
            })
        end
        window:SetLocale(localeIds[value] or "en")
    end,
})

-- What's new -----------------------------------------------------------------
local whatsNew = window:CreateTab({ name = "What's New", icon = 93364949241311 })

whatsNew:CreateSection({ name = "Progress" })

local download = whatsNew:CreateProgress({
    name = "Download",
    description = "Takes a range like a slider does. The readout is a percentage unless you give it a line of your own.",
    range = { 0, 100 },
    value = 35,
    format = function(value, _, max)
        return string.format("%d of %d MB", value, max)
    end,
})

whatsNew:CreateProgress({
    name = "Setup",
    description = "A stepped bar counts stages instead of distance.",
    steps = 5,
    value = 2,
})

whatsNew:CreateProgress({
    name = "Syncing",
    text = "Please wait",
    indeterminate = true, -- a sweep, for work with no known length
})

whatsNew:CreateSlider({
    name = "Download progress",
    description = "Drives the bar above. The slider now tells its callback whether you are still dragging.",
    range = { 0, 100 },
    value = 35,
    suffix = "%",
    forgetState = true,
    callback = function(value, dragging)
        download:Set(value)
        download:SetText(if dragging then "Downloading" else nil)
    end,
})

whatsNew:CreateSection({ name = "Output" })

local console = whatsNew:CreateConsole({
    name = "Console",
    text = "-- output lands here",
    height = 130,
    follow = true, -- pins itself to the newest line
    maxLines = 50, -- past this the oldest roll off the top
})

whatsNew:CreateButton({
    name = "Log a line",
    description = "The block holds its height and scrolls inside itself, so the page never grows.",
    callback = function()
        console:Append(string.format("[%s] local preview event", os.date("%H:%M:%S")))
    end,
})

local group = whatsNew:CreateGroup()

group:CreateButton({
    name = "Copy",
    callback = function()
        window:Notify({
            title = if console:Copy() then "Copied" else "No clipboard here",
            content = "Clipboard copy is unavailable in this native Studio preview.",
        })
    end,
})

group:CreateButton({
    name = "Clear",
    callback = function()
        console:Clear()
    end,
})

whatsNew:CreateSection({ name = "Locking" })

local lockable = whatsNew:CreateToggle({
    name = "Auto Farm",
    description = "Lock this and it dims, stops taking input, and never fires its callback.",
    value = false,
    forgetState = true,
    callback = function(state)
        print("this never runs while the toggle is locked", state)
    end,
})

whatsNew:CreateToggle({
    name = "Lock Auto Farm",
    description = "Locking is what a key check or a missing dependency should do to an element.",
    value = false,
    forgetState = true,
    callback = function(state)
        if state then
            lockable:Lock("Needs a premium key")
        else
            lockable:Unlock()
        end
    end,
})

-- Charts: all twelve existing Ethereal V15 native renderer types; one live preview at a time.
local chartsTab=window:CreateTab({name="Charts",icon=85925158736685})
chartsTab:CreateSection({name="Interactive local chart preview"})
local ChartModule=require(ReplicatedStorage.VesperaUI.components.charts)
local kinds=ChartModule.GetKinds()
local samples={
    AreaChart={Title="Revenue growth",Subtitle="Fictional local sample · thousands",Metric="$92k",Trend="+12%",
        Data={12,20,17,27,35,48,44,60},Timeframes={["7D"]={12,20,17,27,35,48,44,60},["30D"]={10,25,23,39,45,61,72,92}},DefaultTimeframe="7D"},
    BarChart={Title="Revenue by month",Subtitle="Local actual vs target",Data={Series={{Name="Actual",Data={12,18,16,24},Color="Chart1"},{Name="Target",Data={14,15,20,21},Color="Chart3"}}}},
    LineChart={Title="Active users",Subtitle="Fictional local sample",Data={Series={{Name="Current",Data={10,13,12,18,22,26},Color="Chart1"},{Name="Previous",Data={8,11,10,14,17,19},Color="Chart3"}}}},
    DonutChart={Title="Channel mix",Data={{label="Direct",value=42,Color="Chart1"},{label="Search",value=28,Color="Chart2"},{label="Referral",value=18,Color="Chart3"},{label="Other",value=12,Color="Chart4"}}},
    RadialChart={Title="Team targets",Max=100,Unit="%",Data={{label="Design",value=82},{label="Build",value=64},{label="Review",value=47}}},
    HeatmapChart={Title="Weekly sample activity",Columns=7,Data={{1,3,9,15,18,10,3},{2,5,12,14,20,13,5},{3,6,14,23,21,8,4},{0,2,4,8,6,4,1}}},
    CandlestickChart={Title="Mock range activity",Data={{label="Mon",open=30,high=38,low=25,close=35,volume=90},{label="Tue",open=35,high=42,low=29,close=32,volume=110},{label="Wed",open=32,high=47,low=29,close=45,volume=140}}},
    DepthChart={Title="Fictional order depth",Data={Bids={{label="99.50",value=132},{label="99.75",value=64},{label="100.00",value=23}},Asks={{label="100.10",value=18},{label="100.50",value=53},{label="100.75",value=135}}}},
    RadarChart={Title="Team performance",Min=0,Max=100,Axes={"Design","Speed","Quality","Reliability","Efficiency"},Data={Series={{Name="Current",Data={75,85,90,80,64},Color="Chart1"},{Name="Target",Data={82,80,84,88,78},Color="Chart2"}}}},
    FunnelChart={Title="Conversion funnel",Data={{label="Visitors",value=100},{label="Trials",value=68},{label="Qualified",value=45},{label="Paid",value=24}}},
    GaugeChart={Title="Sample capacity",Min=0,Max=100,Unit="%",Data={{label="Capacity",value=74}},Thresholds={.6,.8}},
    TreemapChart={Title="Local sample resource allocation",Data={{label="Design",value=55},{label="Build",value=23},{label="Review",value=12},{label="Other",value=10}}},
}
local currentChart,chartSelector,chartStatus,chartHeight= nil,nil,nil,330
local currentKind
local function mountChart(kind, force)
    if not samples[kind] or (not force and currentKind==kind and currentChart) then return end
    currentKind=kind
    if currentChart then currentChart:Destroy();currentChart=nil end
    local opts=table.clone(samples[kind]);opts.Height=chartHeight
    opts.OnSelect=function(_,value,label)if chartStatus then chartStatus:Set(tostring(label).." · "..tostring(value).." (local sample)")end end
    opts.OnTimeframeChanged=function(key)if chartStatus then chartStatus:Set("Timeframe: "..key)end end
    currentChart=chartsTab:CreateChart(kind,opts)
    if chartStatus then chartStatus:Set("Hover or tap a data point.")end
end
chartSelector=chartsTab:CreateDropdown({name="Chart type",options=kinds,value="AreaChart",forgetState=true,callback=function()mountChart(chartSelector.value[1])end})
chartStatus=chartsTab:CreateText({name="Chart inspection",text="Hover or tap any mark to inspect its supplied local data."})
chartsTab:CreateSlider({name="Chart height",range={160,580},increment=10,value=330,numericInput=true,forgetState=true,
    callback=function(v)chartHeight=v;if currentChart then currentChart:SetHeight(v)end end})
chartsTab:CreateButton({name="Append sample",callback=function()
    if not currentChart then return end
    local kind=currentChart.Kind;local sample=if kind=="HeatmapChart" then {1,7,8,12,5,9,3} elseif kind=="CandlestickChart" then {label="Next",open=43,high=51,low=39,close=48,volume=115} else {label="Next",value=32}
    if currentChart:AppendData(sample) then chartStatus:Set("Added one caller-supplied sample.")end
end})
chartsTab:CreateButton({name="Reset chart data",callback=function()if currentChart then mountChart(currentChart.Kind,true)end end})
mountChart("AreaChart")
window:Navigate(home)
