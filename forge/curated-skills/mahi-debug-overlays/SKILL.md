---
name: mahi-debug-overlays
description: "Builds visible diagnostic viewers from exported game snapshots or replays. Use for local scene labels, trajectory displays, entity inspectors, and performance HUDs in normal desktop windows without process interception."
---

# Mahi Debug Overlays

## Purpose and boundary
- Mahi bench standard: provenance on screen, ordinary windows, no hidden data channel.
- Consume snapshots or replay exports intentionally produced by an owned local game or permitted mod.
- Render annotations inside a normal visible viewer window, optionally over an exported image.
- Do not attach to game memory, inject render hooks, hide from capture, or use exclusive overlays.
- Keep competitive online deployment and unrelated process instrumentation outside this lane.

## Required inputs
- Obtain a sample export with schema version, build ID, session ID, tick, and coordinate conventions.
- Require explicit export permissions and an agreed maximum entity count and payload size.
- Record camera matrices, viewport rectangle, source image dimensions, and snapshot timestamp together.
- Decide whether missing data freezes visibly, clears immediately, or produces a stale-data banner.

## Version and source verification
- Match the export schema to producer source and pin the viewer toolkit and renderer versions.
- Check platform windowing, DPI, and rendering APIs against the installed toolkit headers.
- SDL reference: https://wiki.libsdl.org/SDL3/FrontPage
- GLFW reference: https://www.glfw.org/docs/latest/
- Dear ImGui reference: https://github.com/ocornut/imgui/tree/master/docs
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.
- Record which toolkit major version actually compiled; do not mix SDL2 and SDL3 signatures.

## Concrete workflow
1. Define a read-only snapshot schema; reject unsupported versions before allocating entity arrays.
2. Validate lengths, finite coordinates, unique entity-generation IDs, and the declared matrix layout.
3. Parse on a worker into an immutable snapshot and atomically hand the completed object to the UI.
4. Bound the queue; for live exports, drop older complete snapshots instead of delaying the producer.
5. Open a titled, resizable, closable window with visible source, build, tick, and pause controls.
6. Convert source coordinates to the displayed content rectangle; never assume desktop and image pixels match.
7. Draw only from one coherent snapshot; synchronize its image and camera by the same frame identifier.
8. Cull outside the frustum, clip geometry, and limit labels or aggregate dense groups.
9. Display stale status, dropped-frame counts, schema errors, and missing entities explicitly.
10. Provide replay scrubbing and source selection without writing commands back to the game.
11. Measure parse time, UI frame time, and memory at the maximum configured export size.
12. Close cleanly, release renderer resources, and leave the producer and its save data unchanged.

## Technical example: image-to-window mapping
- Let the source image be `Ws x Hs` and available content area be `Wc x Hc` logical pixels.
- Preserve aspect ratio with `s = min(Wc/Ws, Hc/Hs)`.
- Center using `ox=(Wc-s*Ws)/2` and `oy=(Hc-s*Hs)/2` relative to the content origin.
- A source point maps to `(ox+s*x, oy+s*y)`; apply framebuffer scaling only at the renderer boundary.
- For source `1920x1080` inside `1000x700`, `s=0.52083333` and `oy=68.75`.
- The source center `(960,540)` maps to content center `(500,350)`.
- With a latest-only handoff, retained snapshot memory is O(n); never retain an unbounded frame history.
- Simple culling and drawing are O(n); sorting labels is O(n log n) when explicitly requested.

## Snapshot lifecycle rules
- Clear interpolation history when session IDs change or entity generations are reused.
- Derive stale age from a comparable clock; otherwise use local receipt age and label it accordingly.
- File exporters should publish complete files through atomic rename; readers reject partial records.
- Treat labels as text, not formatting directives or executable markup.
- Missing depth means no claim about occlusion; label the view as a geometric annotation.

## Test matrix
| Case | Expected evidence |
|---|---|
| Given letterbox example | Center marker at `(500,350)` |
| Resize and 100/150/200 percent DPI | Stable alignment in the content rectangle |
| Partial file or unsupported schema | Error banner; no half-rendered snapshot |
| Producer stops exporting | Visible stale state according to configured policy |
| Session reset or entity reuse | No ghost labels or cross-session interpolation |
| Maximum export plus burst arrival | Bounded memory and reported drop count |
| Normal screenshot/window capture | Viewer and its annotations remain visible |
| Close while parsing | Worker stops and producer continues unaffected |

## Domain-specific pitfalls
- Camera and entities from different ticks create apparent projection bugs.
- Logical window coordinates differ from framebuffer pixels on scaled monitors.
- Unbounded label overlap can dominate rendering even when entity processing is cheap.
- Extrapolated positions must be labeled and time-bounded, not presented as exported truth.

## Deliverables
- A complete read-only viewer, schema contract, and small deterministic snapshot/replay fixture.
- Exact build/run instructions, visible screenshots, and parser/resize/stale-data test results.
- CPU/memory measurements, version/source ledger, and documented queue and shutdown policies.
