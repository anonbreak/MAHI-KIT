---
name: mahi-localplayer-manipulation
description: Manipulating local player properties — speed, gravity, jump height, and movement flags.
tags: [cheats, localplayer, movement, properties]
agent_created: true
---

# mahi-localplayer-manipulation

# LocalPlayer Manipulation

Modifies local player properties for various advantages: speed, gravity, jump height, no fall damage, etc.

## Common Modifications

```cpp
// Speed
localPlayer->velocity *= speedMultiplier;
// Gravity
localPlayer->gravity = 0.5f;
// Jump height
localPlayer->jumpForce = 300.0f;
// No fall damage
localPlayer->fallVelocity = 0.0f;
// Infinite stamina
localPlayer->stamina = 100.0f;
// No clip
localPlayer->movetype = MOVETYPE_NOCLIP;
```

## Detection

- Server-side validation catches extreme values
- Use moderate values (1.1x speed, not 10x)
- Some properties are server-authoritative
