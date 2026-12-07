---
name: mahi-game-tooling-router
description: "Routes offline game development, legitimate modding, accessibility, and transparent diagnostics to one to three installed Mahi skills. Use when a local game tooling task spans engines, math, debugging, replays, UI, or performance."
---

# Mahi Game Tooling Router

## Purpose and boundary
- Mahi bench standard: explicit inputs, visible tools, reproducible results.
- Work on offline/local/self-authored games or documented, permitted modding interfaces.
- Establish the owned project, local fixture, or permitted mod surface before choosing tools.
- Use engine APIs, exported artifacts, and opt-in local diagnostics; never concealed instrumentation.
- Keep competitive online deployment, unrelated processes, and security-control bypass outside this lane.

## Required inputs
- Record the requested outcome, engine/build identity, operating system, and available source.
- Identify the data channel: in-engine state, explicit local debug IPC, snapshot, replay, or trace.
- Separate read-only observation from reversible state changes and persistent asset edits.
- Ask only for missing facts that change the route; do not invent ownership or engine versions.

## Installed skill map
All links target the installed OpenCode skills root, not this staging directory.
| Task signal | Installed skill |
|---|---|
| Reversible local debug commands and resource toggles | [mahi-offline-trainers](~/.config/opencode/skills/mahi-offline-trainers/SKILL.md) |
| Projection, transforms, interpolation, movement geometry | [mahi-game-math](~/.config/opencode/skills/mahi-game-math/SKILL.md) |
| Visible diagnostic windows over exported data | [mahi-debug-overlays](~/.config/opencode/skills/mahi-debug-overlays/SKILL.md) |
| Dear ImGui inspectors and tooling panels | [mahi-imgui-tools](~/.config/opencode/skills/mahi-imgui-tools/SKILL.md) |
| Unity editor extensions and development instrumentation | [mahi-unity-tooling](~/.config/opencode/skills/mahi-unity-tooling/SKILL.md) |
| Unreal editor tools and local debug facilities | [mahi-unreal-tooling](~/.config/opencode/skills/mahi-unreal-tooling/SKILL.md) |
| Godot editor plugins and local debug scenes | [mahi-godot-tooling](~/.config/opencode/skills/mahi-godot-tooling/SKILL.md) |
| Timeline reconstruction, deterministic replay comparisons | [mahi-replay-analysis](~/.config/opencode/skills/mahi-replay-analysis/SKILL.md) |
| Local native fixtures, symbols, crashes, sanitizers | [mahi-native-debugging](~/.config/opencode/skills/mahi-native-debugging/SKILL.md) |
| CPU/GPU frame-time and allocation investigations | [mahi-game-performance](~/.config/opencode/skills/mahi-game-performance/SKILL.md) |
| Opt-in controller curves and accessibility assistance | [mahi-controller-assistance](~/.config/opencode/skills/mahi-controller-assistance/SKILL.md) |

## Concrete workflow
1. Classify the primary deliverable, not every keyword: a replay viewer routes as replay analysis first.
2. Choose exactly one primary skill whose output matches that deliverable.
3. Add zero, one, or two supporting skills only for independently necessary capabilities.
4. Prefer an engine skill as primary for editor/plugin implementation; add math or UI as needed.
5. Expand `~` using the active account home and check each selected `SKILL.md` exists before loading.
6. Missing installation: report the exact missing path; do not silently substitute a different corpus.
7. Read only the selected skills and preserve this offline/local diagnostic boundary.
8. Record the interface contract, version checks, acceptance tests, and rollback before implementation.
9. Execute the smallest reproducible fixture; return measured evidence and unresolved constraints.
10. If more than three skills appear necessary, split the work into stages of one to three skills.

## Routing algorithm and example
- Use a fixed task-to-skill lookup plus an ordered, deduplicated list of supporting skills.
- Cost is O(k) in task signals with a fixed 11-entry map; selected-route storage is O(1).
- Example: a Unity editor trajectory inspector selects `mahi-unity-tooling` and `mahi-game-math`.
- Add `mahi-imgui-tools` only when Dear ImGui is explicitly required, not for normal Unity UI.
- Route invariant: `1 <= selected_count <= 3`; every selected name must occur in the map.

## Version and source verification
- Record engine patch, plugin tag/commit, compiler, graphics backend, and artifact schema as applicable.
- Resolve documentation to the matching installed version; never infer support from a current landing page.
- Official discovery reference: https://opencode.ai/docs/skills/
- Official engine starting points: https://docs.unity3d.com/Manual/ and https://dev.epicgames.com/documentation/en-us/unreal-engine/
- Official Godot starting point: https://docs.godotengine.org/en/stable/
- URL availability and version applicability are unverified here; label unchecked claims `UNVERIFIED`.

## Test matrix
| Input | Expected route or result |
|---|---|
| Local resource toggle through declared IPC | Offline trainers only |
| Snapshot viewer with a Dear ImGui panel | Debug overlays plus ImGui tools |
| Owner-built C++ fixture with heap corruption | Native debugging only |
| Godot controller response editor | Godot tooling plus controller assistance |
| Missing selected installed file | Exact missing path; no fallback installation |
| Four distinct deliverables | Multiple stages, each with at most three skills |
| No supported local data channel | Request an export/debug interface; no process probing |

## Pitfalls
- Engine names alone do not justify loading three skills or implementing three UI stacks.
- An existing overlay request does not authorize process attachment or render-hook installation.
- A staging file is not evidence that its installed counterpart exists.

## Deliverables
- A route of one to three names with one sentence explaining each selection.
- Checked installed paths, version/source ledger, fixture plan, and explicit acceptance criteria.
- Measured results, any `UNVERIFIED` items, and the next bounded stage if needed.
