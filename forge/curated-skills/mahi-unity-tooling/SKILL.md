---
name: mahi-unity-tooling
description: "Creates Unity editor extensions, development diagnostics, and documented local mod tools. Use for inspectors, gizmos, reversible practice controls, snapshot exporters, and reproducible profiling in owned offline Unity projects."
---

# Mahi Unity Tooling

## Purpose and boundary
- Mahi bench standard: serialized edits, explicit lifecycle, isolated development tooling.
- Work from an owned local project or an explicitly supported mod SDK for offline play.
- Use editor APIs, project scripts, and opt-in exports; do not patch protected players or inspect unrelated processes.
- Keep competitive online deployment and security-control bypass outside this skill.

## Required inputs
- Read `ProjectSettings/ProjectVersion.txt`, package manifests/lockfiles, and relevant assembly definitions.
- Record scripting backend, API compatibility level, render pipeline, input package, and target platform.
- Identify Edit Mode versus Play Mode behavior and the domain/scene reload settings.
- Specify whether changes affect assets, scene objects, temporary runtime state, or exported observations.

## Version and source verification
- Select documentation for the exact editor version and installed package revision.
- Verify APIs with project compilation rather than assuming the newest manual matches the project.
- EditorWindow reference: https://docs.unity3d.com/ScriptReference/EditorWindow.html
- Serialization reference: https://docs.unity3d.com/ScriptReference/SerializedObject.html
- Undo reference: https://docs.unity3d.com/ScriptReference/Undo.RecordObject.html
- Projection reference: https://docs.unity3d.com/ScriptReference/Camera.WorldToScreenPoint.html
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.

## Concrete workflow
1. Build a minimal scene containing one camera, one controllable object, and a disposable data asset.
2. Put editor code in an Editor-only assembly; keep shared serializable data in a runtime assembly.
3. Choose UI Toolkit or IMGUI using verified project support, rather than adding an unrelated UI stack.
4. Bind editor fields with `SerializedObject` and `SerializedProperty` where appropriate.
5. Use `Update` before serialized reads and `ApplyModifiedProperties` after edits; test undo and prefab behavior.
6. For direct object edits, record undo before mutation and record prefab modifications where required.
7. Keep runtime controls behind a development build gate plus an explicit opt-in setting.
8. Apply gameplay state on the main thread; use physics-step callbacks for physics-owned changes.
9. Export immutable snapshots with build/schema IDs, a shared tick, units, and stable entity identifiers.
10. Subscribe on enable and unsubscribe on disable; clear static caches when reload settings require it.
11. Measure instrumentation allocations; avoid scene-wide searches and string formatting every frame.
12. Test Edit Mode, Play Mode, domain reload variants, and a standalone player before shipping.
13. Confirm release packaging excludes editor assemblies and unwanted debug endpoints.

## Technical example: projection and viewport mapping
- Unity camera screen coordinates use a bottom-left origin; a top-left viewer requires a y conversion.
- Prefer `Camera.WorldToViewportPoint` when displaying the camera's own normalized viewport.
- For returned viewport `(u,v,z)`, require `z > 0` before considering the point in front.
- Check `0 <= u,v <= 1` separately; positive z alone does not imply visibility or lack of occlusion.
- In a top-left viewer content rectangle, use `x=x0+u*W` and `y=y0+(1-v)*H`.
- Example: `(u,v)=(0.25,0.75)` in an `800x600` rectangle at `(10,20)` maps to `(210,170)`.
- Use the same camera frame for projection and entity data; split-screen cameras need separate rectangles.
- Exporting n tracked transforms is O(n); reuse buffers so steady-state managed allocations stay bounded.

## Lifecycle and reversibility
- Runtime practice modifiers should disappear on disable, scene unload, and exit from Play Mode.
- Asset edits require explicit apply and undo; do not turn an inspection repaint into a disk write.
- Validate missing/destroyed object references before callbacks, including after assembly reload.
- Rebuild registrations when Enter Play Mode options preserve static fields.
- Treat prefab stages and additive scenes as distinct ownership contexts.

## Test matrix
| Fixture | Expected evidence |
|---|---|
| Serialized property edit then undo/redo | Value and dirty state follow editor expectations |
| Prefab instance property change | Intended override persists; unrelated properties untouched |
| Domain reload disabled | One subscription, no duplicate commands or stale caches |
| Scene unload with inspector open | No missing-reference exception or unintended recreation |
| Given viewport example | Marker at `(210,170)` |
| Development versus release player | Controls available only under intended gates |
| Mono versus IL2CPP when both supported | Equivalent serialized/exported behavior |
| Sustained export at target rate | Measured GC allocations and bounded queue size |

## Domain-specific pitfalls
- `UnityEditor` references in runtime assemblies break player builds.
- Physics state altered from a render callback produces timing-dependent behavior.
- Saving during Play Mode can persist debug changes to assets unexpectedly.
- Editor frame timings include editor overhead; validate performance in a standalone build.
- Instance IDs are not durable replay identities across launches; export project-owned identifiers.

## Deliverables
- Complete editor/runtime components, required assembly definitions, and a local fixture scene.
- Exact Unity/package versions, reproducible build/run steps, and source/API verification evidence.
- Undo/lifecycle/player tests, a snapshot sample, and measured instrumentation overhead.
