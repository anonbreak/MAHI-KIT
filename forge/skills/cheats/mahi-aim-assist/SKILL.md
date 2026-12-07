---
name: mahi-aim-assist
description: Soft aim assist for controllers — magnetic aim, slowdown, and rotation assist.
tags: [cheats, aim-assist, controller, console]
agent_created: true
---

# mahi-aim-assist

# Aim Assist

Controller-specific aim assistance. Mimics built-in console aim assist but stronger. Uses stick input modification.

## Types

- **Magnetic:** Pulls crosshair toward target when near
- **Slowdown:** Reduces sensitivity when over target
- **Rotation:** Automatically rotates toward target

## Implementation

```cpp
Vector2 ApplyAimAssist(Vector2 stickInput, Entity* target) {
    if (!target) return stickInput;
    Vector2 targetScreen = WorldToScreen(target->GetBonePos(HEAD));
    Vector2 screenCenter = GetScreenCenter();
    Vector2 delta = targetScreen - screenCenter;
    float dist = delta.Length();
    float assistRadius = 100.0f;
    if (dist < assistRadius) {
        float strength = 1.0f - (dist / assistRadius);
        stickInput.x += delta.x * strength * 0.01f;
        stickInput.y += delta.y * strength * 0.01f;
    }
    return stickInput;
}
```
