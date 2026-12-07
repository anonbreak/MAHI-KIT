---
name: mahi-imgui-tools
description: "Builds Dear ImGui inspectors and diagnostic panels in owner-authored applications or normal local tool windows. Use for property editors, replay controls, frame-time plots, and visible development-only game tooling."
---

# Mahi ImGui Tools

## Purpose and boundary
- Mahi bench standard: stable IDs, visible state, predictable input ownership.
- Integrate directly into a self-authored/local application's render loop or a permitted plugin surface.
- A separate tool uses a normal visible window and exported data or explicitly enabled debug IPC.
- Do not intercept another program's renderer, conceal windows, or deploy competitive online tooling.

## Required inputs
- Record platform, graphics API, window toolkit, compiler, and exact Dear ImGui revision.
- Identify whether the panel observes snapshots or submits reversible local debug commands.
- Define update rates, table sizes, keyboard/controller navigation, and scaling requirements.
- Separate UI draft values, acknowledged game values, pending requests, and errors.

## Version and source verification
- Pin core files and platform/renderer backends to the same release tag or commit.
- Inspect `imgui.h`, backend headers, and the matching example before selecting entry points.
- Official repository: https://github.com/ocornut/imgui
- Official examples: https://github.com/ocornut/imgui/tree/master/examples
- Official backend guide: https://github.com/ocornut/imgui/blob/master/docs/BACKENDS.md
- Official FAQ: https://github.com/ocornut/imgui/blob/master/docs/FAQ.md
- URL availability and branch/version applicability are `UNVERIFIED` here; record checked revisions.
- Docking, font scaling, texture identifiers, and multi-viewport behavior require revision-specific checks.

## Concrete workflow
1. Start from the official example for the chosen window toolkit and renderer, retaining its license.
2. Own initialization, event forwarding, frame creation, rendering, and shutdown in the application.
3. Follow that backend's frame order; call widgets only between `NewFrame` and `Render`.
4. Feed input events to ImGui even when it captures them; gate application actions using capture flags.
5. Give repeated widgets stable object IDs; do not use changing list positions as identity.
6. Keep engine mutation out of draw code; enqueue validated commands and show acknowledgments.
7. Present pending edits separately and provide cancel/reset; read-only snapshots remain immutable.
8. Pair every `Begin` with `End`, including collapsed windows; honor table/child pairing contracts.
9. Bound log history and text lengths; clip large tables and reuse formatted data outside hot loops.
10. Test focus changes, resize, DPI migration, renderer recreation, and orderly shutdown.
11. Verify development-only integration is absent or explicitly disabled in release packages.

## Technical example: complete diagnostic widget
Call this function once per UI frame after initialization; it requires an active ImGui context.
```cpp
#include <cmath>
#include <imgui.h>
void DrawMahiFrameTime(float milliseconds) {
    if (ImGui::Begin("Mahi Frame Time")) {
        if (std::isfinite(milliseconds) && milliseconds >= 0.0f) {
            ImGui::Text("Frame time: %.2f ms", milliseconds);
        } else {
            ImGui::TextUnformatted("Frame time unavailable");
        }
    }
    ImGui::End();
}
```
- `End` remains unconditional because collapsing a window does not remove the pairing obligation.
- Use `TextUnformatted` for exported labels, rather than interpreting their contents as format strings.
- A history ring of capacity C has O(1) insertion and O(C) storage; rendering visible rows costs O(v).
- Frame budget in milliseconds is `1000 / target_fps`; 120 FPS gives approximately 8.3333 ms.

## Test matrix
| Case | Expected evidence |
|---|---|
| Collapse/reopen the sample window | No stack mismatch/assertion |
| NaN, infinity, or negative frame time | Explicit unavailable label |
| Duplicate labels on different objects | Independent controls with stable IDs |
| Text edit while game shortcut exists | Text input does not trigger game action |
| Controller navigation and keyboard-only use | Every action reachable with visible focus |
| Resize, minimize, monitor DPI change | Valid drawing and readable controls |
| IPC timeout during edit | Pending/error state; no false success |
| Large log/table and renderer restart | Bounded memory, recreated resources, no stale textures |

## Domain-specific pitfalls
- Background workers must not call ImGui APIs on the UI context; publish immutable results instead.
- Display labels are not stable identity; scoped IDs must survive sorting and filtering.
- Do not multiply font and coordinate scaling twice when a backend already handles framebuffer scale.
- Holding GPU texture handles after device recreation creates lifetime bugs unrelated to widget logic.

## Deliverables
- Complete application/plugin integration, pinned dependencies, and exact build/run instructions.
- Reusable panels, bounded history models, screenshots, and input/lifecycle test evidence.
- A version/source ledger and an explicit mapping from UI edits to validated local commands.
