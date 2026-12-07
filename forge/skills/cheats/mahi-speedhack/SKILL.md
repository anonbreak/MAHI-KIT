---
name: mahi-speedhack
description: Manipulating game time scale — host_timescale, memory patching, and networked speed.
tags: [cheats, speedhack, time-scale, memory]
agent_created: true
---

# mahi-speedhack

# Speedhack

Manipulates game time scale to move faster than normal. Methods: host_timescale CVAR (single-player), memory patching of tick rate (multiplayer risky), or packet manipulation.

## Methods

1. **host_timescale** — Single player only. Set to 2.0 for 2x speed.
2. **Tick rate patching** — Modify sv_cheats or tick interval in memory.
3. **Packet manipulation** — Send movement packets at higher rate (detected by server).

## Anti-Detection

- Speedhack is highly detectable server-side
- Only viable in client-authoritative games
- Use in moderation (1.1x - 1.3x) to avoid obvious detection
- Combine with lag compensation exploitation
