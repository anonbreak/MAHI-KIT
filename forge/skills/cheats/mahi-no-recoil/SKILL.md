---
name: mahi-no-recoil
description: Recoil control systems — pattern-based compensation, randomized smoothing, and anti-detection techniques.
tags: [cheats, recoil, no-recoil, rcs, aimbot, smoothing]
agent_created: true
---

# mahi-no-recoil

## Overview

No-recoil (or Recoil Control System - RCS) compensates for weapon recoil by automatically moving the mouse in the opposite direction of the recoil pattern. This skill covers pattern-based compensation, spray transfer, and anti-detection.

## Scope

- Recoil pattern analysis and recording
- Pattern-based compensation
- Spray transfer (moving between targets while compensating)
- Randomized compensation (legit mode)
- Weapon-specific profiles
- RCS integration with aimbot
- Anti-detection: humanization curves

## Key Techniques

### Recoil Pattern Recording

```cpp
struct RecoilPattern {
    std::vector<Vector2> points;  // Offset from first shot
    int shotCount;
    float interval;  // Time between shots
};

RecoilPattern RecordPattern() {
    RecoilPattern pattern;
    POINT startPos;
    GetCursorPos(&startPos);

    for (int i = 0; i < 30; i++) {  // Record 30 shots
        // Wait for shot
        while (!IsMouseDown(VK_LBUTTON)) Sleep(1);
        while (IsMouseDown(VK_LBUTTON)) Sleep(1);

        POINT currentPos;
        GetCursorPos(&currentPos);

        pattern.points.push_back({
            (float)(currentPos.x - startPos.x),
            (float)(currentPos.y - startPos.y)
        });
    }

    return pattern;
}
```

### Pattern Compensation

```cpp
class RecoilControl {
    std::map<std::string, RecoilPattern> weaponPatterns;
    int currentShot = 0;
    DWORD lastShotTime = 0;

public:
    void Compensate(const std::string& weaponName, float sensitivity) {
        auto it = weaponPatterns.find(weaponName);
        if (it == weaponPatterns.end()) return;

        const RecoilPattern& pattern = it->second;
        if (currentShot >= pattern.points.size()) return;

        Vector2 targetOffset = pattern.points[currentShot];

        // Apply smoothing
        Vector2 currentMouse = GetMousePosition();
        Vector2 smoothed = Smooth(currentMouse, currentMouse - targetOffset, 0.3f);

        // Move mouse
        mouse_event(MOUSEEVENTF_MOVE,
                    (long)((smoothed.x - currentMouse.x) / sensitivity),
                    (long)((smoothed.y - currentMouse.y) / sensitivity),
                    0, 0);

        currentShot++;
        lastShotTime = GetTickCount();
    }

    void Reset() { currentShot = 0; }

    Vector2 Smooth(Vector2 current, Vector2 target, float factor) {
        return current + (target - current) * factor;
    }
};
```

### Legit Mode (Randomized)

```cpp
class LegitRCS {
    float humanizationFactor = 0.15f;  // 0 = perfect, 1 = no help
    float reactionDelay = 50.0f;       // ms delay before compensation

public:
    void CompensateLegit(const RecoilPattern& pattern, int shot, float sens) {
        if (shot >= pattern.points.size()) return;

        // Add reaction delay
        Sleep((DWORD)(reactionDelay + RandomFloat(-10, 10)));

        Vector2 target = pattern.points[shot];

        // Add humanization error
        target.x += RandomFloat(-humanizationFactor * 2, humanizationFactor * 2);
        target.y += RandomFloat(-humanizationFactor * 2, humanizationFactor * 2);

        // Incomplete compensation (80-95%)
        float compensationRate = RandomFloat(0.8f, 0.95f);
        target = target * compensationRate;

        // Smooth movement
        Vector2 current = GetMousePosition();
        Vector2 delta = target - current;

        // Bezier curve movement
        for (float t = 0; t <= 1.0f; t += 0.1f) {
            Vector2 pos = Bezier(current, current + delta * 0.3f, target, t);
            mouse_event(MOUSEEVENTF_MOVE,
                        (long)((pos.x - current.x) / sens),
                        (long)((pos.y - current.y) / sens),
                        0, 0);
            current = pos;
            Sleep((DWORD)RandomFloat(1, 3));
        }
    }
};
```

### Spray Transfer

```cpp
void SprayTransfer(const std::vector<Target>& targets, const RecoilPattern& pattern) {
    int shot = 0;
    for (const auto& target : targets) {
        // Aim at target
        AimAt(target.position);

        // Fire and compensate for this segment
        int shotsForTarget = target.health / damagePerShot;
        for (int i = 0; i < shotsForTarget && shot < pattern.points.size(); i++) {
            rcs.Compensate(pattern, shot, sensitivity);
            shot++;
            Sleep((DWORD)fireInterval);
        }
    }
}
```

## Weapon Profiles (CS2 Examples)

| Weapon | Pattern | Shots | Notes |
|---|---|---|---|
| AK-47 | Pulls up and left | 30 | Strong vertical, moderate horizontal |
| M4A4 | Pulls up and right | 30 | Moderate vertical, slight horizontal |
| M4A1-S | Pulls up slightly | 20 | Low recoil, easy to control |
| SG553 | Pulls up and right | 30 | Scope reduces recoil |
| AUG | Pulls up slightly | 30 | Scope reduces recoil |

## Operational Notes

- **Perfect RCS is detectable:** Always use legit mode with humanization
- **Reaction delay:** Real humans have 50-150ms delay before compensating
- **Incomplete compensation:** No human compensates 100% perfectly
- **Micro-corrections:** Add small over/under corrections
- **Weapon switching:** Reset shot counter when switching weapons
- **Standing vs moving:** Recoil is worse when moving; account for this

## Integration

- Combine with `mahi-aimbot-engineering` for RCS + aimbot combo
- Combine with `mahi-triggerbot` for tap-fire weapons
- Combine with `mahi-esp-wallhack` for spray transfer target selection

## References

- CS2 recoil pattern data (community databases)
- Mouse movement psychology research
- Anti-cheat RCS detection methods
