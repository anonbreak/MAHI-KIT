---
name: mahi-bunnyhop
description: Automated bunny hopping — perfect jump timing, strafe optimization, and speed gain.
tags: [cheats, bunnyhop, movement, auto-jump]
agent_created: true
---

# mahi-bunnyhop

# Bunnyhop

Automates the bunny hop technique: jumping on exact tick when hitting ground, combined with strafe movement for speed gain. In Source engine, this can exceed normal run speed.

## Implementation

```cpp
void BunnyHop() {
    if (GetAsyncKeyState(VK_SPACE)) {
        if (localPlayer->flags & FL_ONGROUND) {
            cmd->buttons |= IN_JUMP;
        } else {
            cmd->buttons &= ~IN_JUMP;
        }
    }
}
```

## Strafe Optimization

- Air strafe: hold A/D and move mouse in same direction
- Angle calculation: optimal yaw change = velocity-dependent
- Speed gain: up to 1.1x per hop in Source engine
