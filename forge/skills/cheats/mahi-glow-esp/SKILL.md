---
name: mahi-glow-esp
description: Glow ESP using game-native glow system — no external rendering needed.
tags: [cheats, glow, esp, native]
agent_created: true
---

# mahi-glow-esp

# Glow ESP

Uses the game's native glow system (if available) to highlight enemies. In Source engine games, this is done by setting glow properties on entity objects.

## Implementation

```cpp
struct GlowObject {
    Entity* entity;
    float r, g, b, a;
    bool renderWhenOccluded;
    bool renderWhenUnoccluded;
};
void SetGlow(int glowIndex, bool enemy, bool visible) {
    GlowObject* glow = glowObjectManager->objects + glowIndex;
    if (enemy) {
        glow->r = visible ? 1.0f : 0.8f;
        glow->g = visible ? 0.0f : 0.0f;
        glow->b = visible ? 0.0f : 0.8f;
        glow->a = 0.8f;
    } else {
        glow->r = 0.0f; glow->g = 1.0f; glow->b = 0.0f; glow->a = 0.6f;
    }
    glow->renderWhenOccluded = true;
    glow->renderWhenUnoccluded = true;
}
```

## Advantages

- No external overlay needed
- Uses game's own rendering
- Very hard to screenshot-detect
