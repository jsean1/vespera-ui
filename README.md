<p align="center">
  <img src="assets/vespera-hero.png" alt="Vespera UI — original Vespera UI atmospheric artwork" width="100%" />
</p>

<h1 align="center">Vespera UI</h1>
<p align="center"><strong>A refined, native UI toolkit for Roblox Studio.</strong></p>
<p align="center">Compose interfaces, visualize data, and build interactive workflows with Luau.</p>

<p align="center">
  <a href="https://github.com/jsean1/vespera-ui/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/jsean1/vespera-ui/actions/workflows/ci.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="Core license MPL-2.0" src="https://img.shields.io/badge/core-MPL--2.0-blue"></a>
  <img alt="Version 0.1.0" src="https://img.shields.io/badge/version-0.1.0-violet">
</p>

## Interface preview

*Actual Roblox Studio screenshots and a recorded preview will be added after capture. The hero above is original project artwork.*

<!-- SCREENSHOT_SLOT: Insert an actual, privacy-checked Roblox Studio screenshot here after capture. -->
<!-- VIDEO_SLOT: Insert an actual recorded Studio preview/link here after capture; no placeholder clips. -->

Vespera UI is an independent Studio-native adaptation of Rayfield Gen2, extended with a responsive interface, workflow and progress components, profile customization, grouped search, and all twelve native Ethereal V15 chart types. It is intended for **local Roblox Studio UI development and prototyping**; no executor, remote code loader, telemetry, or live game automation is included.

## Features

- **Native controls:** buttons, toggles, numeric/string-choice sliders, color pickers, dropdowns, text inputs, keybinds, statistics and progress.
- **Layout:** resizable windows, responsive columns, grouped tabs, theme switching, search palette and accessible keyboard navigation.
- **Workflow:** data-driven node/edge canvas, staged progress, optional active-stage ring, caller-controlled floating activity and workflow monitor.
- **Charts:** Area, Bar, Line, Donut, Radial, Heatmap, Candlestick, Depth, Radar, Funnel, Gauge and Treemap. Native axes, legends, tooltips, selection, timeframes and real caller-driven data updates.
- **Customization:** profile detail rows, custom Roblox artwork references, header/profile avatar sizing and styling, optional info popovers, explicit chart colors and dimensions.
- **Lifecycle:** event-driven interactions, scoped tweens and cleanup, reduced-motion support. Paired structural benchmarks and renderer invariants are documented in [performance](docs/PERFORMANCE.md); native engine performance is not claimed.

## Quick start

### Open the Studio showcase

Download the release place when published, or build it locally with [Rojo](https://rojo.space/):

```sh
git clone https://github.com/jsean1/vespera-ui.git
cd vespera-ui
rojo build default.project.json -o Vespera-UI.rbxlx
```

Open the generated place in Roblox Studio and press **Play**. The default project mounts the complete interactive showcase. To build the smaller quick-start example:

```sh
rojo build quickstart.project.json -o Vespera-QuickStart.rbxlx
```

The project maps `packages/vespera-ui/src` to a ModuleScript named `VesperaUI` in ReplicatedStorage. It is a Studio-client package; requiring it in a live experience or a server Script is intentionally unsupported.

### Create your own interface

Use a LocalScript in StarterPlayerScripts while Studio Play is running.

```luau
local VesperaUI = require(game:GetService("ReplicatedStorage"):WaitForChild("VesperaUI"))

local window = VesperaUI:CreateWindow({
    name = "My workspace",
    subtitle = "Local preview",
    sidebarLayout = false,
    configuration = { autoSave = false, autoLoad = false },
})

local home = window:CreateTab({ name = "Home" })
home:CreateSection({ name = "Controls" })

home:CreateToggle({
    name = "Preview mode",
    value = false,
    callback = function(enabled)
        print("Preview mode:", enabled)
    end,
})

home:CreateSlider({
    name = "Intensity", range = {0, 100}, increment = 5,
    value = 35, numericInput = true,
})

local trend = home:CreateAreaChart({
    Title = "Sample trend",
    Data = {8, 12, 10, 18, 23, 28},
    Height = 250,
})

home:CreateButton({
    name = "Append sample",
    callback = function()
        trend:AppendData({label = "Next", value = 32})
    end,
})

window:Navigate(home)
```

Explore the [API overview](docs/api.md), [architecture](docs/architecture.md), [Studio examples](examples/studio/) and [testing guide](docs/testing.md) and [performance results](docs/PERFORMANCE.md).

## Repository structure

```text
vespera-ui/
├── packages/
│   └── vespera-ui/
│       └── src/                  Native UI core and modules
├── examples/studio/              Quick start and full showcase
├── docs/                         API, architecture, testing, media guide
├── assets/                       Original project artwork and real screenshots
├── tests/                        Structural chart harness and Studio smoke fixture
├── licenses/                     Separate MIT renderer attribution
├── scripts/                      Local verification
├── .github/workflows/            Compile and structural smoke CI
├── default.project.json         Full Studio showcase (Rojo)
└── quickstart.project.json      Minimal Studio project (Rojo)
```

The package/examples/docs separation is inspired by the organization of [xyflow](https://github.com/xyflow/xyflow), not a direct React/TypeScript port.

## Verify and contribute

Use the pinned official [Luau 0.751 tools](https://github.com/luau-lang/luau/releases/tag/0.751):

```sh
python scripts/check.py /path/to/luau-tools
```

The check compiles the core and examples plus the optional Studio smoke fixture, then runs the chart structural test. Studio rendering and physical input must be tested separately; see [testing](docs/testing.md).

Feedback and contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) and [CHANGELOG.md](CHANGELOG.md).

## License and attribution

The Rayfield-derived core is covered by the **Mozilla Public License 2.0**, with original notices preserved. The separately identified Ethereal V15 chart renderer retains its MIT attribution. Vespera UI is an independent adaptation, not affiliated with or endorsed by the upstream projects. The optional noncommercial Nebula icon reference pack is **not included** in this repository or core place.

See [LICENSE](LICENSE), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [SOURCE_MANIFEST.json](SOURCE_MANIFEST.json) for precise provenance.
