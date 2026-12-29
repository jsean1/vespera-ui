# Performance

Vespera UI 0.1.0 includes targeted, measured structural optimizations relative to its verified Rayfield Gen2-derived R13 baseline. This is not a claim that Vespera is the fastest possible Roblox UI framework, nor a native frame-rate benchmark. Public source remains readable and editable; there is no minification or obfuscation.

## What changed

| Area | Baseline behavior | Optimized behavior |
|---|---|---|
| Chart object construction | Parent into the UI tree, then write geometry/theme properties | Configure detached, then parent final geometry once |
| Chart palette refresh | Rewrite every bound property/font even when unchanged | Write only values whose current state differs; original geometry/source retained |
| Chart visibility | Queue a deferred reconciliation for each visibility/position signal | One scheduled reconciliation per task turn, hide hover only on actual transition |
| Command search | Lowercase label and allocate fuzzy characters for every failed candidate | Pre-normalized labels and per-query word/character records; scoring/ranking exactly the same |
| Tracked GUI removal | Repeated array removals and shifts | Existing linear stable batch-compaction routine |
| Control teardown | Disconnect individual connections with repeated registry search | Existing batch disconnect routine |
| Window registration | Keep unloaded handles until the same configuration/name is reclaimed | Release registration when the window unloads |
| Drag lifecycle | Three always-connected RenderStepped callbacks per window, early-return when idle | Attach only during a successful header/middle, white-bar or collapsed-pill gesture; disconnect on release/cancel/focus loss |
| Info geometry | Reposition on every title opacity sample during reveal | Reposition only when the visibility threshold changes; other geometry signals unchanged |
| Delayed motion cleanup | A delayed UI completion could outlive Unload | Guard stale callbacks; destroy completed transition Tweens |

The existing viewport reconciliation Heartbeat remains as a correctness backstop; the original native motion, palette, chart geometry, controls and approved feature layout are unchanged. Native chart hover marks already reuse instances, and the original chart renderer coalesces size/data changes. We deliberately do not introduce unverified geometry pooling or a global theme rewrite.

## Measured structural results

Executed the exact R13 baseline function bodies saved under `tests/baselines/` and the actual optimized bodies from the package using the official **Luau CLI 0.751** on the attached cloud execution environment. Each workload alternates baseline and optimized execution order; **3 warmups, 9 measured trials** per version. Median and nearest-rank p95 are CPU timing of the structural model, not Roblox native engine time. The benchmark asserts state/output equivalence and actual operation counts. Raw output: [performance-structural-results.txt](performance-structural-results.txt).

| Workload | Baseline p50 / p95 | Optimized p50 / p95 | Notes |
|---|---:|---:|---|
| Chart construction, 1,000 objects | 3.883 / 9.143 ms | 3.785 / 5.280 ms | Mock CPU; detached property writes are the primary deterministic result |
| Same-theme refresh, 1,000 objects (per refresh) | 0.411 / 0.575 ms | 0.439 / 0.523 ms | Median slightly slower in Lua mock due to comparisons; fewer actual writes |
| Changed-theme refresh | 0.334 / 0.985 ms | 0.406 / 0.553 ms | Median slightly slower in mock; fewer actual writes |
| Search, 100 records (per query) | 0.353 / 0.421 ms | 0.264 / 0.299 ms | Same query and exact score parity |
| Search, 500 records (per query) | 2.033 / 3.079 ms | 1.522 / 2.076 ms | ~25% lower observed median for this synthetic workload |
| Remove 3,000 interleaved nodes from 6,000 tracked records | 4.372 / 5.430 ms | 0.770 / 1.031 ms | Correct survivor order/registry parity; ~82% lower observed median |

Deterministic operation counts:

- Chart construction: attached-property writes **2,900 → 0**.
- Eight unchanged palette refreshes: property writes **10,000 → 0**.
- One changed palette refresh: property writes **1,250 → 400**.
- Search 100 records / 48 queries: fuzzy character arrays **2,632 → 80**.
- Search 500 records / 48 queries: fuzzy character arrays **13,144 → 80**.
- Source inspection: unconditional idle RenderStepped subscriptions associated with native window drags **3 → 0**. An active drag still receives the same per-frame smoothing; one viewport Heartbeat backstop remains. This is a structural connection count, not a measured native FPS result.

These mock property writes and temporary arrays are directly counted by the harness. The mock does not simulate Roblox's native property invalidation, scheduler, layout, tween cost, device performance, GPU, or garbage collection behavior. The timing improvements are specific to the tested synthetic workload and machine; do not extrapolate universal speedups. In particular, the mock's palette comparison overhead makes some medians slower despite eliminating native writes.

## Reproduce

```sh
python scripts/check.py /path/to/luau-tools
python tests/run_performance.py /path/to/luau
```

The first command compiles package/examples and optional native fixtures, then runs actual V15 structural chart checks (12 types, 200,000 curve checks, gradient seam invariants) and paired performance invariant checks. The second repeats just the paired performance benchmark. Timing is informational, not a CI threshold.

## Native Studio comparative fixture

`tests/StudioPerformance.client.lua` is an optional test-only LocalScript. Use the separate benchmark place containing exact R13 baseline and optimized modules under `ReplicatedStorage.VesperaBaseline` and `ReplicatedStorage.VesperaOptimized` (not the regular Showcase). Client Play runs identical 100-control and 500-control workloads across five tabs and all twelve native chart types. Default **2 warmups + 7 measured trials** per version/workload, alternating order; attributes Warmups/Samples can configure the counts. It logs p50/p95 milliseconds of native construction, first settled layout, search/chart update, settle and unload; also peak/after GUI descendant counts, approximate Lua KB delta and 30-Heartbeat frame interval samples with/no window. This is still not a GPU benchmark.

Native Studio results are **not yet available**. The fixture was compiled but not executed. Use Studio Output JSON records for later measured results. For physical interaction validation, the normal showcase also needs direct input checks, especially drag cancel/release, palette transitions, dropdown selection, monitor and chart hover/resize/destroy. No automatic gameplay or remote services are involved.
