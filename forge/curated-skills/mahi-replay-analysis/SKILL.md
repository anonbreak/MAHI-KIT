---
name: mahi-replay-analysis
description: "Analyzes exported local-game replays for timeline reconstruction, determinism, trajectories, and regression evidence. Use for offline playback tools, checkpoint seeking, state comparisons, and reproducible simulation diagnostics."
---

# Mahi Replay Analysis

## Purpose and boundary
- Mahi bench standard: immutable recordings, explicit clocks, reproducible comparisons.
- Analyze exports from owned local games or documented replay formats permitted for offline use.
- Keep recordings read-only; use separate derived outputs and disposable playback state.
- Do not reconstruct private live sessions, collect credentials, or deploy competitive online automation.

## Required inputs
- Obtain format/schema version, game build ID, content/mod hashes, tick rate, and coordinate units.
- Distinguish input/event replay from authoritative state snapshots; they have different fidelity limits.
- Record seed/RNG algorithm, physics configuration, platform, and any nondeterministic subsystems.
- Establish file-size, decompression, entity-count, and event-count limits before loading.

## Version and source verification
- Use the producer's schema or documented format; do not infer hidden fields from plausible values alone.
- Match replay build/content IDs to the playback implementation before claiming determinism.
- Unreal reference: https://dev.epicgames.com/documentation/en-us/unreal-engine/replay-system-in-unreal-engine
- Godot RNG reference: https://docs.godotengine.org/en/stable/classes/class_randomnumbergenerator.html
- JSON specification reference: https://www.rfc-editor.org/rfc/rfc8259
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.
- A shared seed does not establish identical RNG consumption order or cross-platform physics results.

## Concrete workflow
1. Hash the original recording and preserve its bytes; record provenance without unnecessary personal data.
2. Validate header, version, lengths, monotonic timestamps, checksum policy, and bounded decompression.
3. Parse as data only; never execute embedded scripts, commands, or object-deserialization hooks.
4. Normalize clocks into integer ticks or a rational time base while preserving original timestamps.
5. Build a sparse checkpoint index and a stable event order using tick plus sequence number.
6. Reconstruct from the nearest valid checkpoint; include RNG, entity generations, and pending events.
7. Apply events at declared tick phases so input-before-physics differs explicitly from input-after-physics.
8. Interpolate only continuous presentation fields; step discrete events and reset on teleport/spawn/despawn.
9. Compare runs using canonical state serialization and field-level differences at the first divergence.
10. Record exact versus tolerance-based comparisons separately; explain expected nondeterministic fields.
11. Verify random-access seeks against sequential playback at identical ticks.
12. Produce a visible timeline with provenance, gaps, selected tick, and playback-fidelity limitations.

## Technical example: tick-aligned interpolation
- At 60 ticks/s, tick 120 occurs at 2 seconds and tick 121 at 2.0166667 seconds.
- For display time 2.0083333 seconds, `alpha=(t-t0)/(t1-t0)` is approximately 0.5.
- Interpolate position with `p=(1-alpha)*p0+alpha*p1`; positions 4 m and 6 m yield 5 m.
- Clamp only for a documented display policy; do not silently extrapolate missing authoritative state.
- Use shortest-arc normalized quaternion interpolation for orientation, not component-wise Euler averaging.
- If `t1=t0`, use recorded sequence ordering rather than dividing by zero.
- Sequential parsing is O(E); an index with K checkpoints takes O(K) storage.
- Seeking costs O(log K + R), where R is the events replayed from the selected checkpoint.

## Canonical comparison contract
- Sort entities by stable identity and fields by schema order; exclude process addresses and padding.
- Fix byte order and float encoding; specify whether NaNs and signed zero are rejected or normalized.
- Hash exact canonical bytes for equality; use numeric field diffs for tolerance-based comparisons.
- Checkpoint contents must include all future-affecting state, not just visible transforms.
- A hash mismatch locates divergence; it does not identify the cause without field-level evidence.

## Test matrix
| Fixture | Expected evidence |
|---|---|
| Same build, inputs, content, and seed | Matching exact fields at every compared tick |
| Random seek versus sequential replay | Identical canonical state at the selected tick |
| Given midpoint sample | Approximately 5 m without altering source samples |
| Duplicate timestamp with sequence IDs | Deterministic event order; no zero division |
| Teleport, spawn, or despawn | Discontinuity respected; no interpolated ghost entity |
| Truncated/compressed oversized input | Bounded rejection and actionable error |
| Different build/schema | Explicit incompatibility or verified migration |
| Intentionally changed event | First divergence tick and changed fields identified |

## Domain-specific pitfalls
- Float accumulation drifts; derive time from integer ticks instead of repeated addition.
- File hashes identify content but do not establish its authenticity without a trusted producer.
- Presentation interpolation must not feed back into simulation or alter checkpoint data.
- Snapshot-only recordings cannot prove input causality or unrecorded internal state.
- Scrubbing must suppress audio/side effects or explicitly replay them in a disposable environment.

## Deliverables
- A bounded parser/indexer, documented schema, and visible offline timeline or analysis output.
- Deterministic fixtures, source hashes, seek/parsing tests, and first-divergence reports.
- Build/content/version ledger plus a precise statement of replay fidelity and unresolved claims.
