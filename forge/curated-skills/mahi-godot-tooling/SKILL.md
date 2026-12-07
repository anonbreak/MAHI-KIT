---
name: mahi-godot-tooling
description: "Creates Godot editor plugins, local debug scenes, and transparent exporters for owned offline projects. Use for inspector tools, gizmos, reversible practice settings, input diagnostics, and reproducible scene-level tests."
---

# Mahi Godot Tooling

## Purpose and boundary
- Mahi bench standard: scene ownership, explicit editor execution, reversible edits.
- Work with owned local projects or a documented, permitted mod interface for offline play.
- Use Godot APIs and intentionally exported state; do not instrument unrelated processes.
- Keep competitive online deployment and changes to platform security controls outside this workflow.

## Required inputs
- Inspect `project.godot`, enabled plugins, export presets, and extension dependency metadata.
- Record actual engine version, renderer, scripting language, physics settings, and target platform.
- Distinguish editor scripts, tool scripts, game runtime scripts, and native GDExtension code.
- Define whether each operation changes a scene, a shared resource, or temporary runtime state.

## Version and source verification
- Confirm the engine binary with `--version` and compare it with project/plugin requirements.
- Select version-specific documentation; Godot 3 and Godot 4 APIs are not interchangeable.
- Plugin reference: https://docs.godotengine.org/en/stable/tutorials/plugins/editor/making_plugins.html
- Tool-script reference: https://docs.godotengine.org/en/stable/tutorials/plugins/running_code_in_the_editor.html
- Movement reference: https://docs.godotengine.org/en/stable/classes/class_characterbody2d.html
- Command-line reference: https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.
- The movement example below is Godot 4 API usage; verify it against the installed minor version.

## Concrete workflow
1. Create a minimal scene fixture and a disposable copy of any resource the tool will edit.
2. Place editor plugin assets under a named project addon and declare the plugin explicitly.
3. Separate editor-only work from runtime behavior; use `Engine.is_editor_hint()` where appropriate.
4. Register docks, inspector plugins, and signals on plugin entry; unregister them on plugin exit.
5. Use the editor's undo/redo manager for persistent scene/resource changes and verify redo symmetry.
6. Validate selection types and object lifetimes before applying changes to the edited scene.
7. Set scene ownership deliberately when adding nodes that should serialize into the scene.
8. Gate practice controls with explicit local debug opt-in and restore them on scene/tool teardown.
9. Run physics-owned changes in the physics step; keep the editor scene tree on its owning thread.
10. Export bounded immutable snapshots with scene/build/schema IDs, tick, units, and stable IDs.
11. Test plugin disable/re-enable, scene switching, editor restart, and a clean exported game.
12. Measure callback cost and allocations; throttle diagnostics rather than rebuilding every editor frame.

## Technical example: Godot 4 movement units
- A `CharacterBody2D` velocity is measured in pixels per second for a pixel-based 2D scene.
- Set `velocity` to the intended rate and call `move_and_slide()` from `_physics_process(delta)`.
- Do not pre-multiply that velocity by delta; `move_and_slide()` handles the physics time step.
- In an unobstructed fixture at 240 px/s and 60 physics ticks/s, displacement is 4 px per tick.
- After 120 ticks, expected displacement is 480 px within the chosen collision/timing tolerance.
- For manual `Node2D` position integration instead, use `delta_position = velocity * delta` once.
- Declare world units independently for 3D; a meter convention is a project choice, not an asset guarantee.
- Traversing n registered diagnostic nodes costs O(n); a fixed snapshot pool keeps storage O(n).

## Editor lifecycle rules
- A tool script executes inside the editor and can mutate real project resources immediately.
- Do not free editor-owned nodes or invoke scene changes as a side effect of drawing a panel.
- Disconnect signals before releasing dock controls; cancel queued callbacks that retain freed targets.
- Duplicating a node does not necessarily make its referenced resources unique.
- Keep temporary debug state out of resource serialization unless the operator explicitly applies it.

## Test matrix
| Fixture | Expected evidence |
|---|---|
| Movement example without collisions | 480 px after 120 ticks at declared settings |
| Undo then redo a scene edit | Node/resource state returns exactly |
| Added persistent child node | Owner set correctly; survives save/reopen |
| Two scenes sharing a resource | Editing one does not unintentionally change the other |
| Disable/re-enable plugin repeatedly | No orphan docks or duplicate signal callbacks |
| Scene closed during export | No access to freed objects or stale scene IDs |
| Editor versus exported release | Editor tooling absent and runtime debug gates respected |
| Headless fixture where supported | Deterministic exit status and machine-readable assertions |

## Domain-specific pitfalls
- Mixing legacy `KinematicBody2D` recipes with `CharacterBody2D` produces incorrect signatures and timing.
- `queue_free()` is deferred; callbacks can still reference an object scheduled for deletion.
- Inspector repaint is not a safe place for persistent resource mutation.
- GDExtension compatibility must match the engine and target ABI, not just the plugin folder name.
- Renderer differences can alter visual fixtures; keep physics and screenshot assertions separate.

## Deliverables
- A complete plugin or runtime module with declared dependencies and a minimal scene fixture.
- Exact engine/export commands, a version/source ledger, and a stable snapshot schema where needed.
- Undo/lifecycle/export test results plus measured callback and memory overhead.
