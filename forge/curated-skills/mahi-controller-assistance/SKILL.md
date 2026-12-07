---
name: mahi-controller-assistance
description: "Builds opt-in controller accessibility and calibration inside owned offline games using documented input APIs. Use for remapping, radial deadzones, response curves, hold/toggle options, camera smoothing, and visible input diagnostics."
---

# Mahi Controller Assistance

## Purpose and boundary
- Mahi bench standard: player control first, visible settings, reversible assistance.
- Implement inside a self-authored local game or an explicitly permitted mod input interface.
- Support calibration, remapping, sensitivity, one-handed layouts, and reduced sustained-button effort.
- Do not inject input into unrelated applications, read other processes, or deploy competitive online automation.
- Keep assistance opt-in, clearly labeled, and immediately disableable; preserve normal manual control.
- Do not add concealed target acquisition, automatic firing, or security-control bypasses.

## Required inputs
- Record game/build ID, engine/input-library version, platform, device model, and input backend.
- Obtain action mappings, raw axis ranges, axis polarity, trigger representation, and sampling/update rates.
- Agree on the accessibility goal with the player; do not infer ability or preferred settings from telemetry.
- Define allowed gameplay contexts, player/device pairing, latency budget, and reset behavior.
- Identify existing engine deadzones/processors before adding another processing stage.

## Version and source verification
- Inspect installed SDK headers, engine packages, and device mappings; pin the actual library revision.
- Verify disconnect events, focus behavior, axis ranges, and rumble support on the specific backend.
- SDL3 reference: https://wiki.libsdl.org/SDL3/CategoryGamepad
- XInput reference: https://learn.microsoft.com/en-us/windows/win32/xinput/getting-started-with-xinput
- Unity input reference: https://docs.unity3d.com/Packages/com.unity.inputsystem@1.11/manual/Gamepad.html
- Godot input reference: https://docs.godotengine.org/en/stable/tutorials/inputs/controllers_gamepads_joysticks.html
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.
- The Unity URL names a documentation version, not a claim that the project uses or supports it.

## Concrete workflow
1. Build a local calibration scene showing raw axes, processed axes, active device, and assistance state.
2. Route documented device events through the game's action system; preserve button press/release edges.
3. Normalize axes with declared backend ranges and polarity; reject nonfinite samples and invalid profiles.
4. Measure neutral drift and comfortable travel with consent; let the player approve per-device settings.
5. Apply calibration, one radial deadzone, one response curve, then optional time-aware smoothing.
6. Implement remapping and hold/toggle choices per action, resolving conflicts without blocking menu navigation.
7. Keep movement, camera, and menu settings separate; integrate rates using simulation time exactly once.
8. Define a manual override that immediately bypasses smoothing, clears its history, and disables assistance.
9. On focus loss, pause, or disconnect, release held actions, clear toggle/filter state, and stop rumble.
10. On reconnect, require a fresh neutral/released sample before enabling actions; retain approved settings only.
11. Save a schema-versioned local profile with explicit confirmation, previous settings, and restore-defaults.
12. Measure input-to-action delay, compare against unassisted controls, and test the agreed accessibility task.

## Technical example: radial deadzone and response curve
- For calibrated `v=(x,y)` with components in `[-1,1]`, set `r=sqrt(x*x+y*y)`.
- Validate `0 <= d < 1` and `gamma > 0`; return `(0,0)` when `r <= d`.
- Otherwise compute `m=clamp((r-d)/(1-d),0,1)` and `output=(v/r)*pow(m,gamma)`.
- With `v=(0.3,0.4)`, `d=0.2`, and `gamma=2`, `r=0.5` and `m=0.375`.
- Output is `(0.084375,0.1125)` with magnitude `0.140625`, preserving the original direction.
- Clamp magnitude, not each output component independently; diagonal inputs must not exceed unit length.
- The zero branch precedes normalization, avoiding division by zero for a centered stick.
- Optional smoothing uses `alpha=1-exp(-dt/tau)` and `s_next=s+alpha*(output-s)` for `tau>0`.
- For `dt=0.01 s` and `tau=0.05 s`, `alpha` is approximately `0.18126925`; `tau=0` disables smoothing.
- Reject negative/nonfinite time intervals; reset instead of integrating an unbounded suspend/resume gap.
- Per-axis processing takes O(1) time and state; processing D paired devices takes O(D).

## Test matrix
| Fixture | Expected evidence |
|---|---|
| Center and measured neutral drift | Zero processed output inside the approved deadzone |
| Given radial sample | Output matches `(0.084375,0.1125)` within declared float tolerance |
| Cardinal and diagonal full travel | Magnitude at most one; direction preserved |
| `d=1`, negative gamma, or NaN sample | Invalid input rejected without generating actions |
| Equal elapsed time at different sample rates | Constant-input smoothing agrees within numeric tolerance |
| Immediate manual override | Direct normal control that frame; filter history cleared |
| Focus loss/disconnect during held or toggled action | Action released and rumble stopped; no stuck state |
| Reconnect while a button remains held | No action until the neutral/released rearm condition |
| Two local players and device reassignment | Only the explicitly paired player's actions change |
| Profile reset, migration, and menu navigation | Reversible settings; usable escape and confirmation controls |

## Domain-specific pitfalls
- Stacking built-in and custom deadzones destroys fine control; log the full processor chain.
- Signed 16-bit axes may span -32768 to 32767; normalize negative and positive halves separately.
- Triggers may be unipolar rather than centered axes; never apply a stick deadzone blindly.
- A device enumeration index is not a durable identity; prompt when pairing or profile identity is ambiguous.
- Low-pass filtering adds latency and can retain motion after release; expose it and measure the tradeoff.
- Do not smooth digital button edges or apply camera-rate settings to menu repeat timing.
- Synthetic input fixtures validate processing but do not replace consenting player usability tests.

## Deliverables
- Complete in-engine action processors, visible calibration/settings UI, and reversible local profiles.
- Numeric fixtures, lifecycle/pairing tests, latency measurements, and explicit manual-override behavior.
- Version/source ledger, supported device matrix, player-approved defaults, and unresolved usability limits.
