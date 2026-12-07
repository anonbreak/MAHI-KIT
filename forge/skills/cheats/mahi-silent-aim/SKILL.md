---
name: mahi-silent-aim
description: Silent aim that modifies bullet trajectory server-side without moving client crosshair.
tags: [cheats, silent-aim, bullet-redirect, server-side]
agent_created: true
---

# mahi-silent-aim

# Silent Aim

Modifies bullet destination server-side without moving the crosshair client-side. Requires internal cheat (DLL injection) to modify usercmd before it reaches the server.

## Implementation

```cpp
void SilentAim(CUserCmd* cmd) {
    Target target = GetBestTarget();
    if (!target.valid) return;
    QAngle aimAngle = CalcAngle(localPlayer->eyePos, target.bonePos);
    QAngle currentAngle = cmd->viewangles;
    cmd->viewangles = aimAngle;
    cmd->viewangles -= (aimAngle - currentAngle);
}
```

## Detection

- Server-side anti-cheat can detect impossible hit angles
- Use with moderation and FOV limits
- Combine with legit aim settings
