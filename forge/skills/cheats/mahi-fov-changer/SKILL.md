---
name: mahi-fov-changer
description: Field of view modification — wider view angle for better awareness.
tags: [cheats, fov, view, awareness]
agent_created: true
---

# mahi-fov-changer

# FOV Changer

Modifies the field of view to see more of the surroundings. In most games, this is a simple memory write to the FOV variable.

## Implementation

```cpp
void SetFOV(float desiredFov) {
    if (engine->IsInGame()) {
        localPlayer->defaultFOV = desiredFov;
    }
}
```

## Limits

- Too high FOV causes distortion
- Some games enforce server-side FOV
- Competitive games may have FOV limits
