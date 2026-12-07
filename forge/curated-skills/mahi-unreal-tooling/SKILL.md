---
name: mahi-unreal-tooling
description: "Creates Unreal editor utilities, local development controls, and transparent instrumentation for owned offline projects. Use for Slate inspectors, debug drawing, snapshot exporters, automation fixtures, and Unreal Insights investigations."
---

# Mahi Unreal Tooling

## Purpose and boundary
- Mahi bench standard: module separation, valid world context, measured instrumentation.
- Use owned local Unreal projects or documented mod/plugin interfaces with permission.
- Prefer engine subsystems, editor modules, and explicit debug commands over external process access.
- Keep competitive online deployment, concealed hooks, and security-control bypass outside this lane.

## Required inputs
- Inspect the `.uproject`, relevant `.uplugin`, target files, module rules, and engine association.
- Resolve association to the actual engine build; record exact version/changelist and source provenance.
- Identify editor, PIE, standalone, and packaged runtime requirements separately.
- Record target platform, RHI, input framework, world scale, and relevant plugin revisions.

## Version and source verification
- Check installed headers and matching engine documentation for symbols and module dependencies.
- Confirm whether a console/debug facility exists in the requested build configuration.
- Plugin reference: https://dev.epicgames.com/documentation/en-us/unreal-engine/plugins-in-unreal-engine
- Console reference: https://dev.epicgames.com/documentation/en-us/unreal-engine/console-variables-in-cplusplus-in-unreal-engine
- Profiling reference: https://dev.epicgames.com/documentation/en-us/unreal-engine/unreal-insights-in-unreal-engine
- Test reference: https://dev.epicgames.com/documentation/en-us/unreal-engine/automation-test-framework-in-unreal-engine
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.

## Concrete workflow
1. Create a minimal local map with known scale, a camera, and a small set of diagnostic actors.
2. Split editor UI from runtime instrumentation; declare only the module dependencies actually needed.
3. Choose Slate/editor utilities for editor workflows and development-only runtime widgets for play.
4. Resolve the intended world from the owning context; never select the first global world blindly.
5. Register commands/delegates during module or subsystem startup and unregister during shutdown.
6. Validate command arguments and restrict state changes to the game thread and an opted-in local session.
7. Store non-owning object references as appropriate weak references and check validity before use.
8. Apply editor mutations through transactions; restore runtime practice modifiers at session teardown.
9. Export snapshots with build/schema IDs, world identity, tick, transforms, and declared units.
10. Use Insights/stat captures for measurements and compare instrumentation enabled versus disabled.
11. Test PIE restart, map travel, editor module reload, standalone, and packaged development builds.
12. Verify Shipping configuration removes or disables the intended diagnostic and mutation surfaces.

## Technical example: unit-safe local telemetry
- Unreal projects commonly use centimeters; verify project conventions rather than assuming all assets agree.
- With a confirmed centimeter convention, `distance_m = |position_b-position_a| / 100`.
- Positions `(0,0,0)` and `(300,400,0)` centimeters are 500 centimeters or 5 meters apart.
- A measured displacement of 120 centimeters over 0.02 seconds is 6000 cm/s or 60 m/s.
- Reject nonpositive/nonfinite time intervals rather than generating infinite speed labels.
- Label rotation units explicitly when converting an `FRotator` or quaternion for a replay schema.
- Exporting n actors once per tick is O(n); a fixed history of h ticks uses O(n*h) storage.
- Subscribe to actor lifecycle events or use a maintained registry instead of scanning the world per widget.

## Debug drawing and state rules
- Use owned debug drawing facilities with explicit lifetime and category filtering.
- Avoid persistent debug primitives by default; clear them on map/session boundaries.
- Keep editor transactions separate from runtime rollback; undo history is not a gameplay reset system.
- Distinguish game-thread, render-thread, and GPU measurements; do not simply add overlapping times.
- Trace channels and capture settings belong in the reproducibility record, not implicit console history.

## Test matrix
| Fixture | Expected evidence |
|---|---|
| Given 3-4-5 displacement | Exactly 5 meters in the declared convention |
| Two PIE worlds | Controls affect only the selected local world |
| Actor destroyed while inspector open | Invalid reference handled without dereference |
| Undo/redo editor property edit | Transaction restores intended object state |
| Restart PIE repeatedly | No accumulated delegate or command registrations |
| Map travel during export | New world identity; no stale actor records |
| Development versus Shipping build | Diagnostic gates match documented expectations |
| Identical Insights capture with tool on/off | Quantified overhead, not an unsupported performance claim |

## Domain-specific pitfalls
- Raw object pointers retained by asynchronous work can outlive garbage collection or world teardown.
- Live Coding success does not prove a clean packaged build or reflected-layout compatibility.
- Editor-only modules leaking into runtime dependencies cause packaging failures.
- A configurable world-to-meters scale affects XR interpretation and must be recorded separately.
- Debug draw persistence and noisy logging can create the hitch being investigated.

## Deliverables
- Complete plugin/modules, a fixture map, and exact engine/build configuration instructions.
- Verified API/module ledger, reversible command definitions, and an exported snapshot sample.
- Automation/lifecycle/packaging results and Insights evidence showing instrumentation overhead.
