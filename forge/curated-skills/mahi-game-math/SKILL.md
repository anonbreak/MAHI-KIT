---
name: mahi-game-math
description: "Implements and tests transforms, projection, interpolation, and movement geometry for offline games and exported diagnostic data. Use for camera gizmos, local trajectory previews, replay visualization, and controller response math."
---

# Mahi Game Math

## Purpose and boundary
- Mahi bench standard: declare conventions, derive units, test known points.
- Work inside self-authored/local game projects or with explicitly exported snapshots and replays.
- Apply geometry to documented modding, visible diagnostics, and local accessibility features.
- Do not obtain coordinates from unrelated process memory or deploy competitive online targeting.

## Required inputs
- Record handedness, up/forward axes, distance units, angle units, and transform space.
- Specify row versus column vectors separately from matrix storage order.
- Record viewport dimensions, origin, pixel density, clip-depth convention, and camera timestamp.
- Identify fixed simulation time versus render time and whether scales may be nonuniform.

## Version and source verification
- Match math-library and engine versions to the actual build manifest and compiler flags.
- Verify matrix order and clip-space behavior using the engine reference and a rendered fixture.
- Microsoft reference: https://learn.microsoft.com/en-us/windows/win32/direct3d9/projection-transform
- Khronos reference: https://www.khronos.org/opengl/wiki/Vertex_Post-Processing
- Godot reference: https://docs.godotengine.org/en/stable/tutorials/math/vector_math.html
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.
- Never extrapolate one graphics API's depth interval or reversed-depth settings to another backend.

## Concrete workflow
1. Write a convention table before implementing any transform or projection.
2. Build pure functions for space conversion, clipping, interpolation, and finite-value validation.
3. Use typed vectors/transforms or explicit names to prevent world/local and degree/radian confusion.
4. Compute camera matrices once per snapshot, not independently for every displayed point.
5. Transform into homogeneous clip space; clip lines/polygons before the perspective divide.
6. Handle behind-camera, zero-length, singular-transform, and nonfinite cases explicitly.
7. Convert normalized coordinates to the actual viewport rectangle, including letterboxing.
8. Use fixed-step integration for simulation previews and interpolation for displayed snapshots.
9. Compare results against engine-projected landmarks and numerical test fixtures.
10. Record tolerance, input units, and deterministic seeds with each measured result.

## Technical example: column-vector projection
- For column vectors, compute `c = P * V * M * [x, y, z, 1]^T`.
- Storage order does not change this algebra; the host library determines indexing and upload rules.
- In a conventional positive-w visible frustum, reject `c.w <= epsilon` before division.
- Test x/y against `-w <= x,y <= w`; use the backend's declared z clip interval.
- Then `n = c.xyz / c.w`; do not confuse a valid divide with visibility.
- With a top-left viewport origin: `px = x0 + (n.x + 1) * W / 2`.
- The matching y conversion is `py = y0 + (1 - n.y) * H / 2`.
- For `n=(0.5,-0.5,0.5)`, a 1280 by 720 viewport at `(0,0)` gives `(960,540)`.
- A different camera w convention needs its own visibility test, not an unexplained sign flip.

## Technical example: time-aware smoothing
- For response rate `lambda > 0`, compute `alpha = 1 - exp(-lambda * dt)`.
- Update `x_next = x + alpha * (target - x)` for a target held constant during the interval.
- With `lambda=8 s^-1` and `dt=0.016 s`, `alpha` is approximately 0.12014662.
- Negative/nonfinite dt is invalid; handle discontinuities with a documented reset policy.
- For a ballistic preview without drag, `p(t)=p0+v0*t+0.5*g*t^2` with consistent units.
- Projecting n points is O(n); auxiliary storage is O(1) when streaming results, O(n) if retained.

## Test matrix
| Fixture | Expected result |
|---|---|
| Identity transforms, center point | Viewport center within stated tolerance |
| Given normalized example | Exactly `(960,540)` before pixel rounding |
| Near-plane crossing line | Clipped segment, no explosive coordinates |
| Zero vector normalization | Explicit invalid result or documented zero fallback |
| Nonuniformly scaled mesh normal | Inverse-transpose normal transform, then normalize |
| Equal elapsed time at 30/60/144 Hz | Matching smoothing for a constant target |
| Quaternion q and -q | Same orientation; shortest-arc interpolation |
| Singular matrix or NaN snapshot | Rejected data, no propagated invalid draw calls |

## Domain-specific pitfalls
- Euler-angle interpolation wraps at 360 degrees and can introduce axis-order errors.
- Quaternion interpolation needs normalized inputs and a consistent shortest-path convention.
- A projected center inside the viewport does not prove its bounding geometry is fully visible.
- Reversed depth changes depth handling, not the meaning of pixel-space y by itself.
- Floating-point epsilon must match units and error budgets; it is not a universal magic constant.

## Deliverables
- A convention table, pure math module, and runnable numeric regression tests.
- Golden landmark inputs/outputs, tolerances, and screenshots from the local diagnostic fixture.
- Complexity measurements for the expected entity count and a source/version verification ledger.
