---
name: mahi-game-performance
description: "Measures and improves CPU, GPU, memory, and frame pacing in owned local games using reproducible workloads and official profilers. Use for hitch diagnosis, allocation analysis, rendering bottlenecks, and evidence-backed performance regressions."
---

# Mahi Game Performance

## Purpose and boundary
- Mahi bench standard: stable workloads, raw measurements, one change at a time.
- Profile owner-authored/local builds or documented mod instrumentation with permission.
- Use engine profilers and visible diagnostic tools; leave OS security and unrelated processes unchanged.
- Keep competitive online automation and concealed instrumentation outside this workflow.

## Required inputs
- Record build/content hashes, compiler optimization, engine version, and enabled diagnostic features.
- Record CPU/GPU, driver, OS, display mode, resolution, quality settings, and power/thermal state.
- Declare target frame budget, memory budget, workload duration, warmup, repetitions, and acceptance margin.
- Identify editor versus packaged runtime and whether VSync, frame caps, or dynamic resolution are enabled.

## Version and source verification
- Match profiler and engine versions; verify each metric's units and sampling semantics.
- Check GPU timestamp/capture support for the actual graphics backend and driver.
- Unity reference: https://docs.unity3d.com/Manual/Profiler.html
- Unreal reference: https://dev.epicgames.com/documentation/en-us/unreal-engine/unreal-insights-in-unreal-engine
- Godot reference: https://docs.godotengine.org/en/stable/tutorials/scripting/debug/the_profiler.html
- PIX reference: https://devblogs.microsoft.com/pix/documentation/
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.

## Concrete workflow
1. Create a deterministic local workload with fixed scene, seed, camera path, and scripted inputs.
2. Define separate cold-start, warm steady-state, and transition scenarios rather than mixing samples.
3. Capture an instrumentation-off baseline and measure the profiler's own overhead.
4. Warm until the declared steady-state condition, then capture the same duration across repeated runs.
5. Alternate or randomize baseline/candidate run order to reduce thermal and background-activity bias.
6. Separate CPU game-thread, render-thread, GPU, present wait, I/O, and allocation measurements.
7. Locate the critical path using traces; high utilization alone does not identify a bottleneck.
8. Form one measurable hypothesis, change one mechanism, and preserve an easy rollback.
9. Re-run identical workloads and compare distributions, raw traces, memory, and visual/behavioral parity.
10. Validate the apparent win without heavy profiling and in a packaged build.
11. Check the improvement at multiple representative scenes and target hardware configurations.
12. Report uncertainty and regressions; keep an optimization only when it meets the declared criteria.

## Technical example: frame-time statistics
- Budget is `B_ms = 1000 / target_fps`; 60 FPS allows about 16.6667 ms and 120 allows 8.3333 ms.
- For positive frame durations `d_i` in milliseconds, aggregate FPS is `1000*n / sum(d_i)`.
- Do not average per-frame `1000/d_i`; that overweights short frames.
- Using nearest-rank percentiles, sort durations and take `p99 = sorted[ceil(0.99*n)-1]`.
- For n=1000, p99 is zero-based element 989; include the percentile definition with results.
- Reducing p99 from 20 ms to 18 ms is `(20-18)/20*100 = 10 percent` lower tail frame time.
- That improvement does not establish 60 FPS compliance because 18 ms still exceeds the 60 FPS budget.
- Label `1000/p99_ms` as a reciprocal percentile, not an undefined universal one-percent-low metric.
- Exact sorting costs O(n log n) time and O(n) retained samples; streaming mean needs O(1) state.
- Use a bounded histogram or documented quantile sketch if the capture cannot retain all samples.

## Capture contract
- Keep raw durations and run-level summaries; report spread across runs rather than one best run.
- Define the hitch threshold in milliseconds or budget multiples before looking at candidate results.
- State whether startup/loading samples are included and report excluded intervals explicitly.
- Associate allocations and object counts with gameplay markers to distinguish leaks from warm caches.
- GPU work overlaps CPU work; adding every subsystem duration overstates the frame critical path.
- Distinguish throughput improvements from input-to-present latency improvements.

## Test matrix
| Scenario | Expected evidence |
|---|---|
| Identical baseline repeated | Variability measured before claiming a small gain |
| Instrumentation on versus off | Profiler/tool overhead quantified |
| Deliberate allocation spike | Hitch correlates with allocation/collection trace |
| CPU-limited versus GPU-limited scene | Bottleneck classification matches trace evidence |
| VSync/cap changed intentionally | Waiting separated from useful computation |
| Cold and warm shader/cache states | Separate distributions, not mixed conclusions |
| Long scene-transition loop | Stable memory plateau or identified retained growth |
| Candidate with equal visual settings | Performance gain without hidden quality reduction |

## Domain-specific pitfalls
- Editor improvements may vanish in packaged builds and vice versa.
- Dynamic resolution can hide GPU regressions by silently reducing image quality.
- A faster average can coexist with worse p99 hitches or increased latency.
- CPU timing around asynchronous GPU submission measures submission, not GPU completion.
- Thermal throttling, shader compilation, and asset streaming require explicit capture labels.

## Deliverables
- Reproducible workload, capture commands/settings, raw measurements, and baseline/candidate summaries.
- A causal hypothesis, bounded implementation change, rollback, and behavioral/visual parity tests.
- Version/source ledger, hardware context, overhead measurements, and an acceptance decision backed by data.
