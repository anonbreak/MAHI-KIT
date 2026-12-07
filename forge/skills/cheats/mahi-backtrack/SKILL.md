---
name: mahi-backtrack
description: Lag compensation exploitation — hitting enemies in their previous positions.
tags: [cheats, backtrack, lag-compensation, hitbox]
agent_created: true
---

# mahi-backtrack

# Backtrack

Exploits server lag compensation by shooting at enemy positions from previous ticks. The server rewinds hitboxes to match the client's ping, allowing hits on "ghost" positions.

## Implementation

```cpp
struct BacktrackRecord {
    Vector3 headPos;
    Vector3 origin;
    QAngle angles;
    float simTime;
};
std::deque<BacktrackRecord> backtrackRecords[64];
void UpdateBacktrack(int entityIndex, Entity* entity) {
    backtrackRecords[entityIndex].push_front({
        entity->GetBonePos(HEAD), entity->origin, entity->eyeAngles, entity->simulationTime
    });
    while (backtrackRecords[entityIndex].size() > 12) {
        backtrackRecords[entityIndex].pop_back();
    }
}
```

## Limits

- CS2: ~200ms backtrack window
- Depends on server sv_maxunlag setting
- Too old records are rejected by server
