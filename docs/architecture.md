# Architecture

Vespera UI follows a package/examples/docs separation inspired by xyflow's repository organization, while remaining a native Roblox Luau project.

- **Package entry** — `packages/vespera-ui/src/init.luau` exposes window creation and public Luau types.
- **Components** — native UI instances, window/tab/group management and controls. Developer-specific widgets (StageProgress, WorkflowGraph, Activity, InfoTip, Charts) live below `components/`, reusing the same theme and lifecycle.
- **Theme** — shared semantic tokens and fonts; the copied Ethereal V15 chart renderer is wrapped using Rayfield/Vespera theme colors and font roles.
- **Utility** — pointer ownership, input, sizing, locale, lifecycle, memory-only configuration and event/state helpers. Network and executor-specific functionality from upstream are neutralized for Studio.
- **Custom host** — chart, graph and progress widgets mount in native Custom rows, allowing responsive Groups/Columns and native resizing without changing the control model.
- **Chart engine** — copied user-supplied Ethereal V15 Luau geometry with a separate adapter. Redraws coalesce on data/dimension changes; actual marks, hover and selection remain native. Hidden charts skip geometry work. See MIT notice.
- **Examples and Rojo** — full showcase and quick start are separate from the package, using deterministic fictional local data.
- **Tests** — structural native chart source mock under official Luau CLI plus a disposable Studio smoke fixture. No claims about live engine benchmarks without Studio measurements.

No runtime code is loaded from GitHub or other external servers. Explicit Roblox asset identifiers are resolved by the native renderer. This is a Studio-only preview package, not an executor script or a live-game automation tool.
