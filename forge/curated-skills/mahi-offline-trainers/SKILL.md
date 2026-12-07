---
name: mahi-offline-trainers
description: "Builds reversible training controls for offline games using in-engine debug commands or explicitly enabled local debug IPC. Use for owner-authored practice modes, resource toggles, checkpoints, and documented single-player mod controls."
---

# Mahi Offline Trainers

## Purpose and boundary
- Mahi bench standard: visible controls, version-bound values, reversible changes.
- Work only in local/offline fixtures or documented, permitted single-player mod interfaces.
- Use an in-engine command dispatcher or a deliberately implemented local debug endpoint.
- Do not discover another process through memory scans, patch binaries, or conceal the tool.
- Keep competitive online sessions and changes to platform security controls outside this workflow.

## Required inputs
- Obtain the project/build identity, supported mod API, and explicit debug-mode enable switch.
- Inventory mutable fields with types, units, valid ranges, ownership, and reset semantics.
- Identify ephemeral state separately from save data; use a disposable save slot for tests.
- Record threading rules, session identity, and whether ordinary gameplay also writes each field.

## Version and source verification
- Bind the command schema and field definitions to an exact build ID or content hash.
- Read definitions from project source or documented mod metadata; never guess offsets or constants.
- Compare the running endpoint handshake against that identity before enabling controls.
- Unity reference: https://docs.unity3d.com/ScriptReference/Debug.html
- Unreal reference: https://dev.epicgames.com/documentation/en-us/unreal-engine/console-variables-in-cplusplus-in-unreal-engine
- Godot reference: https://docs.godotengine.org/en/stable/classes/class_os.html
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.

## Concrete workflow
1. Add a development-only command registry with an explicit allowlist and typed argument validation.
2. Prefer direct engine calls; for external UI, use a user-restricted local pipe or Unix-domain socket.
3. If using loopback TCP, require a fresh session secret, origin checks where applicable, and no wildcard bind.
4. Require explicit startup opt-in, a visible active indicator, and an idle timeout for external control.
5. Negotiate build ID, schema version, session ID, and supported commands before any mutation.
6. Bound message length, queue depth, request rate, and deadlines; reject nonfinite numeric arguments.
7. Validate field ranges and expected state revision; enqueue changes onto the game thread.
8. Capture original state once per toggle activation and record the authoritative post-change revision.
9. Implement toggles as removable modifiers when possible; recompute derived values instead of overwriting bases.
10. Acknowledge with request ID, old/new values, revision, and a clear error on stale or unknown commands.
11. Make retries idempotent with a bounded per-session request-ID cache; do not execute a duplicate twice.
12. Restore modifiers on disable, disconnect, scene exit, or lease expiry; expose a global reset button.
13. For raw values, restore only when the revision still matches; report conflicting gameplay changes.
14. Verify a release build excludes the endpoint and an ordinary launch leaves debug controls disabled.

## Technical example: owned IPC contract
This is an example application-defined protocol, not an engine-provided API.
```json
{"schema":1,"buildId":"garden-debug-41","sessionId":"local-7","requestId":"req-12","expectedRevision":8,"command":"setResource","resource":"stamina","value":40}
```
- The real build manifest supplies identities; the literal example IDs are not production defaults.
- If stamina is declared in points with range `[0, 100]`, reject `-1`, `101`, NaN, and strings.
- Given base speed `v` and enabled modifiers `m_i`, compute `effective_speed = v * product(m_i)`.
- A base of 4 m/s with a 1.5 practice modifier yields 6 m/s; removing it yields the current base.
- Allowlist and request-ID lookups are expected O(1); cap the queue/cache at configured capacities.
- Never accept script text, executable paths, arbitrary property names, or filesystem commands through IPC.

## Test matrix
| Case | Expected evidence |
|---|---|
| Exact build/schema and valid range | One acknowledged game-thread update |
| Wrong build or stale revision | No mutation and explicit mismatch |
| Duplicate request ID | Same cached result; no repeated effect |
| Disable/re-enable toggle | Original base is not recaptured from modified state |
| Scene change or client crash | Modifier removed at lifecycle boundary or lease expiry |
| Gameplay changes a raw value | Restore conflict shown; no silent overwrite |
| Oversized message or full queue | Bounded rejection without frame stall |
| Release or non-opt-in launch | No debug endpoint accepting commands |

## Domain-specific pitfalls
- Pausing simulation must not pause the real-time lease/watchdog that restores temporary settings.
- Repeated multiplication compounds a toggle; use named modifiers rather than per-frame scaling.
- Reused entity IDs across scene loads need a generation/session component.
- Checkpoint restoration must include RNG and dependent state or explicitly promise only a partial reset.
- A disconnected UI cannot guarantee restoration; enforcement belongs inside the game process.

## Deliverables
- A version-bound command/field manifest and visibly enabled trainer UI or in-engine console.
- Complete implementation, exact build/run commands, and a fixture using a disposable save.
- Passing mutation/reversal tests, a command audit sample without secrets, and a shutdown/reset procedure.
- A source/version ledger with checked evidence and unresolved `UNVERIFIED` claims.
