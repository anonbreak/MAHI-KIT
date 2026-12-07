---
name: mahi-aimbot-engineering
description: Engineering precision aimbot systems with smoothing, FOV constraints, bone targeting, and humanization curves.
tags: [cheats, aimbot, game-hacking, memory, injection]
agent_created: true
---

# mahi-aimbot-engineering

## Overview

Aimbot engineering covers the full pipeline from memory reading enemy positions to calculating the exact mouse movement needed to place crosshair on target. This skill covers internal (DLL injected) and external (separate process) implementations.

## Scope

- World-to-screen coordinate transformation
- Bone matrix reading and target selection
- Smoothing algorithms (linear, exponential, bezier curves)
- FOV (Field of View) cone filtering
- RCS (Recoil Control System) integration
- Humanization: micro-jitter, reaction delay, overshoot correction
- Silent aim vs standard aim
- Visibility checks (raycast, occlusion testing)

## Key Techniques

### World-to-Screen

```cpp
bool WorldToScreen(const Vector3& worldPos, Vector2& screenPos, const float* viewMatrix, int screenW, int screenH) {
    Vector4 clip;
    clip.x = worldPos.x * viewMatrix[0] + worldPos.y * viewMatrix[4] + worldPos.z * viewMatrix[8] + viewMatrix[12];
    clip.y = worldPos.x * viewMatrix[1] + worldPos.y * viewMatrix[5] + worldPos.z * viewMatrix[9] + viewMatrix[13];
    clip.z = worldPos.x * viewMatrix[2] + worldPos.y * viewMatrix[6] + worldPos.z * viewMatrix[10] + viewMatrix[14];
    clip.w = worldPos.x * viewMatrix[3] + worldPos.y * viewMatrix[7] + worldPos.z * viewMatrix[11] + viewMatrix[15];

    if (clip.w < 0.1f) return false;

    Vector3 NDC;
    NDC.x = clip.x / clip.w;
    NDC.y = clip.y / clip.w;
    NDC.z = clip.z / clip.w;

    screenPos.x = (screenW / 2 * NDC.x) + (NDC.x + screenW / 2);
    screenPos.y = -(screenH / 2 * NDC.y) + (NDC.y + screenH / 2);
    return true;
}
```

### Smoothing with Bezier Curves

```cpp
Vector2 BezierSmooth(Vector2 current, Vector2 target, float t) {
    // Cubic bezier: P0=current, P1=current+(target-current)*0.3, P2=target, P3=target
    Vector2 p1 = current + (target - current) * 0.3f;
    Vector2 p2 = target;
    float u = 1 - t;
    float tt = t * t;
    float uu = u * u;
    float uuu = uu * u;
    float ttt = tt * t;
    return (current * uuu) + (p1 * 3 * uu * t) + (p2 * 3 * u * tt) + (target * ttt);
}
```

### Bone Targeting Priority

1. Head (highest damage, hardest to hit)
2. Neck (compromise between head and body)
3. Upper chest (consistent damage, larger hitbox)
4. Pelvis (leg shots, lowest priority)

### FOV Cone Filtering

```cpp
bool InFov(Vector2 screenPos, Vector2 screenCenter, float fovRadius) {
    float dist = sqrt(pow(screenPos.x - screenCenter.x, 2) + pow(screenPos.y - screenCenter.y, 2));
    return dist <= fovRadius;
}
```

## Operational Notes

- **Internal:** DLL injected into game process. Direct memory access, can write to game memory for silent aim. Risk: detected by integrity checks.
- **External:** Separate process reading game memory via ReadProcessMemory. Safer but slower, cannot silent aim (must use mouse input).
- **Humanization:** Add random micro-delays (50-200ms), slight overshoot then correction, variable smoothing factor based on distance.
- **Visibility:** Always check if target is visible before aiming. Raycast from local eye position to target bone.

## Integration

- Combine with `mahi-memory-scanning` for entity list pointers
- Combine with `mahi-no-recoil` for RCS integration
- Combine with `mahi-esp-wallhack` for visibility data

## References

- Source engine view matrix documentation
- DirectX world transformation pipeline
- Human aim curve research (psychology of mouse movement)
