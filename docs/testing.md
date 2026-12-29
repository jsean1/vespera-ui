# Testing

## Static and structural checks

Install the official Luau 0.751 tools and run:

```sh
python scripts/check.py /path/to/luau-tools
```

The script compiles all package/example .luau files and the optional native Studio fixture, then runs the actual Ethereal V15 structural chart-source harness with a native-like mock. It checks all 12 constructors, empty/nonpositive/numeric datasets, comparative series, nested heatmap, OHLCV and depth, timeframes, 200,000 sampled monotone-curve checks, and gradient alignment. The R13 structural result is preserved in [r13-chart-structural-report.txt](r13-chart-structural-report.txt).

A compile/structural pass is not actual Roblox rendering, interaction or performance verification.

## Native Studio

Build or open the full Studio showcase and press Play. Check normal controls, theme, search, Info, profile, draggable window bounds, workflow monitor, all 12 charts, chart height, pointer/tooltips/keyboard, update/reset and cleanup. The [native test plan](native-studio-test-plan.md) gives explicit cases from the R13 baseline.

For an isolated automated native chart smoke, place [StudioChartSmoke.client.lua](../tests/StudioChartSmoke.client.lua) into StarterPlayerScripts of a disposable copy with the VesperaUI module installed; disable other example scripts first. Play and check Studio Output. This fixture is compiled but not yet reported as native-executed in this release.

Performance comparisons need deliberate paired Studio measurements; the structural mock's CPU timing is not an engine FPS benchmark.
