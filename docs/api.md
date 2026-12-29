# API overview

Vespera UI preserves the native Rayfield-derived constructor and control contracts. Require the installed ModuleScript via ReplicatedStorage from a LocalScript during Studio Play. Source is Luau, not a remote loader. Public handles and option types are in the package's [types.luau](../packages/vespera-ui/src/types.luau).

## Window and layout

| API | Purpose |
|---|---|
| `VesperaUI:CreateWindow({name, subtitle, theme, sidebarLayout, configuration, titleImage})` | Create native window. Optional title artwork is a positive Roblox asset ID or rbxassetid URI. |
| `window:CreateTab({name, icon})` / `window:Navigate(tab)` | Create and select tabs. |
| `tab:CreateSection({name, collapsible})` | Section heading or collapsible group. |
| `tab:CreateColumns({minColumnWidth=220})` | Responsive independent Left and Right vertical Group handles. |
| `window:SetWindowSize(Vector2.new(w,h))` | Developer-requested dimensions, viewport bounded. |
| `window:Show()`, `window:Hide()`, `window:ToggleMinimise()`, `window:Unload()` | Native lifecycle. |
| `window:ChangeTheme("Default")` | Change a built-in theme or pass a compatible theme table. |
| `window:SetProfileDetails(rows)` | Caller-supplied label/value rows, optional Color3. |
| `window:SetHeaderAvatarSize(size)`, `window:SetProfileAvatarSize(size)` | Independent sizes, nil restores default. |
| `window:SetHeaderAvatarStyle(style)`, `window:SetProfileAvatarStyle(style)` | Optional `image`, `background`, `rim`, `tint`, `initialColor`; nil resets. |

The original window animation and restore pill are preserved. Default menu recovery key is K (configurable); free dragging may move the header offscreen; hide/reopen or minimize/restore recovers the closest full-window placement.

## Controls

```luau
local slider = tab:CreateSlider({
    name = "Quality", values = {"None", "Low", "Medium", "High"},
    value = "Medium",
    callback = function(value, dragging) print(value, dragging) end,
})
slider:Set("High", true) -- silent
local range = tab:CreateSlider({
    name = "Level", range = {0, 100}, increment = 5, numericInput = true,
    value = 50, colorStops = {
        {at=0,color=Color3.fromRGB(30,190,120)},
        {at=1,color=Color3.fromRGB(220,70,70)},
    },
})
local options = tab:CreateDropdown({
    name = "Display", multiSelect = true,
    options = {"Grid", "Labels", "Guides"}, value = {"Grid"},
})
```

Other native constructors include CreateButton, CreateToggle, CreateInput, CreateKeybind, CreateColorPicker, CreateStat, CreateProgress, CreateText, CreateDivider, CreateConsole and CreateCustom. Most mutable controls expose Set, Reset, OnChanged and Destroy; read `types.luau` for the precise signatures. Optional control metadata `info={title,summary,detail, image}`, `searchIcon`, `aliases` is supported; `SetInfo` and `SetSearchIcon` update metadata. The compact search palette matches names, descriptions, aliases and groups and navigates to a control without invoking its action.

## Charts

Use `tab:CreateChart(kind, options)` or one of the typed factories:

- CreateAreaChart, CreateBarChart, CreateLineChart
- CreateDonutChart, CreateRadialChart, CreateHeatmapChart
- CreateCandlestickChart, CreateDepthChart, CreateRadarChart
- CreateFunnelChart, CreateGaugeChart, CreateTreemapChart

The full original Ethereal native geometry source is retained, with a compatible Rayfield/Vespera host adapter. [Upstream chart documentation](ethereal-charts-upstream.md) provides details.

```luau
local chart = tab:CreateLineChart({
    Title = "Local trend", Subtitle = "Sample records",
    Data = {Series = {
        {Name="Current", Data={8, 12, 20}, Color="Chart1"},
        {Name="Previous", Data={6, 10, 15}, Color="Chart3"},
    }},
    Height = 300,
    OnSelect = function(record, value, label) print(label, value) end,
})
chart:SetData({10, 14, 19, 24})
chart:AppendData({label="Next", value=30})
chart:SetHeight(360)
local snapshot = chart:GetData()
chart:Destroy()
```

Chart handles expose Root and Widget, SetData/GetData, AppendData, SetSize/SetWidth/SetHeight/GetSize, SetTimeframe/GetTimeframe, HoverAt/InspectPoint/SelectPoint/GetHover/HideHover, Destroy. The Gauge displays the first input value, so update it using SetData with a single record. Existing bounds: 48 flat samples, 128 rendered heat cells, 4 comparative series × 36 records, 5 radial rings, up to four visible timeframe buttons. Caller data is local; no live feeds. The charts are native GUI approximation, not SVG or React.

## Workflows and floating activity

Use reusable native modules from the installed VesperaUI ModuleScript:

```luau
local VesperaModule = game:GetService("ReplicatedStorage").VesperaUI
local StageProgress = require(VesperaModule.components.stageProgress)
local stages = StageProgress.mount(tab, window, {
    title="Local progress",
    stages={{label="Plan"},{label="Build"},{label="Done"}},
    activeSpinner=true,
})
stages:SetStage(2)
stages:SetProgress(0.5)
stages:Complete()

local activity = window:ShowActivity({
    Title="Sample status", Status="Preparing preview", Progress=0.2,
})
activity:Update({Status="Review", Progress=0.7})
activity:Complete({Status="Ready"})
```

The graph canvas module `components.workflowGraph` supports caller-local nodes, edges, coordinates, statuses and progress. Its interactive editing options are opt-in; see the showcase for a static overview and data updates. StageProgress.mountWorkflow includes an optional Off/Automatic/Top/Bottom-right local monitor. Activity is caller-driven, expanded-only and draggable, with completion auto-dismiss; no work or task executes by itself.

## Studio compatibility

This distribution deliberately uses Studio client Play only. The upstream telemetry/network/filesystem compatibility modules are no-ops or in-memory; they do not execute remote code, contact services, or persist credentials. Standard Roblox artwork references are subject to platform permissions. No optional noncommercial Nebula pack is included.
