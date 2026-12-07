---
name: mahi-esp-wallhack
description: Building ESP (Extra Sensory Perception) overlays showing player positions, health, weapons, and distance through walls.
tags: [cheats, esp, wallhack, overlay, rendering]
agent_created: true
---

# mahi-esp-wallhack

## Overview

ESP renders game entity information as an overlay on top of the game window. This includes player boxes, health bars, weapon names, distance, and skeleton lines. Works by reading entity data from game memory and rendering via DirectX/OpenGL hook or external overlay.

## Scope

- Entity enumeration and data extraction
- Box ESP (2D bounding boxes)
- Health ESP (bars, numbers, color-coded)
- Weapon ESP (current weapon name/icon)
- Distance ESP (meters/feet to target)
- Skeleton ESP (bone lines)
- Head dot / cross
- Snaplines (lines from screen center to target)
- Color coding by team/visibility

## Key Techniques

### 2D Box ESP

```cpp
void DrawBox(Vector2 topLeft, Vector2 bottomRight, ImColor color, float thickness = 1.0f) {
    ImGui::GetBackgroundDrawList()->AddRect(
        ImVec2(topLeft.x, topLeft.y),
        ImVec2(bottomRight.x, bottomRight.y),
        color, 0, 0, thickness
    );
}

void DrawFilledBox(Vector2 topLeft, Vector2 bottomRight, ImColor color, float alpha = 0.3f) {
    color.Value.w = alpha;
    ImGui::GetBackgroundDrawList()->AddRectFilled(
        ImVec2(topLeft.x, topLeft.y),
        ImVec2(bottomRight.x, bottomRight.y),
        color
    );
}
```

### Health Bar

```cpp
void DrawHealthBar(Vector2 topLeft, Vector2 bottomRight, int health, int maxHealth) {
    float height = bottomRight.y - topLeft.y;
    float healthPct = (float)health / maxHealth;
    float barHeight = height * healthPct;

    ImColor color = health > 75 ? IM_COL32(0, 255, 0, 255) :
                    health > 40 ? IM_COL32(255, 255, 0, 255) :
                                  IM_COL32(255, 0, 0, 255);

    // Background
    ImGui::GetBackgroundDrawList()->AddRectFilled(
        ImVec2(topLeft.x - 6, topLeft.y),
        ImVec2(topLeft.x - 2, bottomRight.y),
        IM_COL32(0, 0, 0, 180)
    );

    // Health fill
    ImGui::GetBackgroundDrawList()->AddRectFilled(
        ImVec2(topLeft.x - 6, bottomRight.y - barHeight),
        ImVec2(topLeft.x - 2, bottomRight.y),
        color
    );
}
```

### Skeleton ESP

```cpp
void DrawSkeleton(uintptr_t entity, const BoneMatrix& bones, ImColor color) {
    // Common bone connections
    const int connections[][2] = {
        {HEAD, NECK}, {NECK, SPINE},
        {SPINE, LEFT_SHOULDER}, {LEFT_SHOULDER, LEFT_ELBOW}, {LEFT_ELBOW, LEFT_HAND},
        {SPINE, RIGHT_SHOULDER}, {RIGHT_SHOULDER, RIGHT_ELBOW}, {RIGHT_ELBOW, RIGHT_HAND},
        {SPINE, LEFT_HIP}, {LEFT_HIP, LEFT_KNEE}, {LEFT_KNEE, LEFT_FOOT},
        {SPINE, RIGHT_HIP}, {RIGHT_HIP, RIGHT_KNEE}, {RIGHT_KNEE, RIGHT_FOOT}
    };

    for (auto& conn : connections) {
        Vector2 screenStart, screenEnd;
        if (WorldToScreen(bones[conn[0]].pos, screenStart) &&
            WorldToScreen(bones[conn[1]].pos, screenEnd)) {
            ImGui::GetBackgroundDrawList()->AddLine(
                ImVec2(screenStart.x, screenStart.y),
                ImVec2(screenEnd.x, screenEnd.y),
                color, 1.0f
            );
        }
    }
}
```

## Operational Notes

- **Rendering methods:**
  - DirectX hook (EndScene/Present) — internal, most performant
  - OpenGL hook (SwapBuffers) — for OpenGL games
  - External overlay (ImGui + transparent window) — safer, works on any renderer
  - GDI overlay — legacy, CPU-based
- **Visibility checks:** Only render ESP for visible entities or color-code by visibility
- **Performance:** Batch draw calls, only update entity data every N frames
- **Anti-detection:** Randomize draw order, add slight jitter to box positions

## Integration

- Combine with `mahi-d3d-overlay` or `mahi-opengl-overlay` for rendering
- Combine with `mahi-memory-scanning` for entity data
- Combine with `mahi-aimbot-engineering` for target prioritization

## References

- ImGui rendering documentation
- DirectX 9/11/12 hooking techniques
- OpenGL context management
