<p align="center">
  <img src="assets/vespera-hero-telescope.png" alt="Vespera UI — original Vespera UI atmospheric artwork" width="100%" />
</p>

<h1 align="center">Vespera UI</h1>
<p align="center"><strong>Native Luau UI toolkit for Roblox Studio.</strong></p>

<p align="center">
  <a href="https://github.com/jsean1/vespera-ui/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/jsean1/vespera-ui/actions/workflows/ci.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="Core license MPL-2.0" src="https://img.shields.io/badge/core-MPL--2.0-blue"></a>
  <a href="CHANGELOG.md"><img alt="Version 0.1.0" src="https://img.shields.io/badge/version-0.1.0-blueviolet"></a>
  <a href="https://luau.org/"><img alt="Luau" src="https://img.shields.io/badge/language-Luau-00A2FF"></a>
  <a href="https://create.roblox.com/docs/studio"><img alt="Roblox Studio" src="https://img.shields.io/badge/platform-Roblox%20Studio-335FFF"></a>
</p>
<p align="center">
  <a href="docs/api.md"><img alt="12 native chart types" src="https://img.shields.io/badge/charts-12-0891B2"></a>
  <a href="docs/PERFORMANCE.md"><img alt="Performance benchmarks" src="https://img.shields.io/badge/performance-benchmarks-10B981"></a>
  <a href="https://github.com/SiriusSoftwareLtd/rayfield-gen2"><img alt="Adapted from Rayfield Gen2" src="https://img.shields.io/badge/derived%20from-Rayfield%20Gen2-475569"></a>
  <a href="https://github.com/jsean1/rblx-ethereal-ui"><img alt="Charts from Ethereal V15" src="https://img.shields.io/badge/chart%20credit-Ethereal%20V15-7C3AED"></a>
  <a href="licenses/ETHEREAL-CHART-MIT.txt"><img alt="Chart source MIT attribution" src="https://img.shields.io/badge/chart%20source-MIT-64748B"></a>
</p>

## Interface preview

<p align="center">
  <img src="assets/vespera-ui-telescope.png" alt="Illustrative Vespera UI interface preview" width="100%" />
</p>

*Illustrative interface preview (AI-generated; not a Roblox Studio screenshot).*

Studio-client UI library derived from Rayfield Gen2 with Ethereal V15 charts. No executor, remote code loader, telemetry or live gameplay automation.

## Features

- **Native controls:** buttons, toggles, numeric/string-choice sliders, color pickers, dropdowns, text inputs, keybinds, statistics and progress.
- **Layout:** resizable windows, responsive columns, grouped tabs, theme switching, search palette and accessible keyboard navigation.
- **Workflow:** data-driven node/edge canvas, staged progress, optional active-stage ring, caller-controlled floating activity and workflow monitor.
- **Charts:** Area, Bar, Line, Donut, Radial, Heatmap, Candlestick, Depth, Radar, Funnel, Gauge and Treemap. Native axes, legends, tooltips, selection, timeframes and real caller-driven data updates.
- **Customization:** profile detail rows, custom Roblox artwork references, header/profile avatar sizing and styling, optional info popovers, explicit chart colors and dimensions.
- **Lifecycle:** event-driven interactions, scoped tweens and cleanup, reduced-motion support. Paired structural benchmarks and renderer invariants are documented in [performance](docs/PERFORMANCE.md); native engine performance is not claimed.

## Quick start

### Open the Studio showcase

Build with [Rojo](https://rojo.space/):

```sh
git clone https://github.com/jsean1/vespera-ui.git
cd vespera-ui
rojo build default.project.json -o Vespera-UI.rbxlx
```

Open the place in Studio and press **Play**. Minimal example:

```sh
rojo build quickstart.project.json -o Vespera-QuickStart.rbxlx
```

Rojo maps the package to `ReplicatedStorage.VesperaUI`. Studio client Play only.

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

[API](docs/api.md) · [Architecture](docs/architecture.md) · [Examples](examples/studio/) · [Tests](docs/testing.md) · [Performance](docs/PERFORMANCE.md)

## Repository structure

```text
vespera-ui/
├── packages/
│   └── vespera-ui/
│       └── src/                  Native UI core and modules
├── examples/studio/              Quick start and full showcase
├── docs/                         API, architecture, testing, media guide
├── assets/                       Hero artwork and interface illustration
├── tests/                        Structural chart harness and Studio smoke fixture
├── licenses/                     Separate MIT renderer attribution
├── scripts/                      Local verification
├── .github/workflows/            Compile and structural smoke CI
├── default.project.json         Full Studio showcase (Rojo)
└── quickstart.project.json      Minimal Studio project (Rojo)
```

Repository layout inspired by [xyflow](https://github.com/xyflow/xyflow); native Luau implementation.

## Verify and contribute

Use the pinned official [Luau 0.751 tools](https://github.com/luau-lang/luau/releases/tag/0.751):

```sh
python scripts/check.py /path/to/luau-tools
```

Compiles the source, examples and native fixtures; executes structural chart and performance tests. Studio rendering/input tests are separate.

[Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

## License and attribution

[![Core MPL-2.0](https://img.shields.io/badge/core-MPL--2.0-blue)](LICENSE)
[![Chart source MIT](https://img.shields.io/badge/chart%20source-MIT-64748B)](licenses/ETHEREAL-CHART-MIT.txt)
[![Rayfield Gen2](https://img.shields.io/badge/source-Rayfield%20Gen2-475569)](https://github.com/SiriusSoftwareLtd/rayfield-gen2)
[![Ethereal V15](https://img.shields.io/badge/chart%20credit-Ethereal%20V15-7C3AED)](https://github.com/jsean1/rblx-ethereal-ui)

Rayfield-derived core: MPL-2.0. Ethereal V15 chart renderer: MIT. Original notices preserved. Independent adaptation, not endorsed by upstream projects. Noncommercial Nebula icon pack excluded.

See [LICENSE](LICENSE), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [SOURCE_MANIFEST.json](SOURCE_MANIFEST.json) for precise provenance.
