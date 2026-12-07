---
name: mahi-desync-chams
description: Visualizing desync angles with chams — showing real vs fake body positions.
tags: [cheats, desync, chams, anti-aim, visual]
agent_created: true
---

# mahi-desync-chams

# Desync Chams

Visualizes the difference between real and fake angles using chams. Shows where your real hitbox is vs where enemies see you.

## Implementation

```cpp
void DrawDesyncChams() {
    ApplyChams(localPlayer, realAngles, BLUE);  // Real body
    ApplyChams(localPlayer, fakeAngles, RED);   // Fake body
}
```

## Use Cases

- Verify anti-aim is working
- See exactly what enemies can hit
- Adjust desync angles for maximum protection
