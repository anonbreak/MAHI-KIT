---
name: mahi-spread-reduction
description: Reducing weapon spread and inaccuracy — nospread techniques and seed prediction.
tags: [cheats, spread, nospread, accuracy]
agent_created: true
---

# mahi-spread-reduction

# Spread Reduction

Reduces or eliminates weapon spread and inaccuracy. Methods include nospread (zeroing spread) and spread compensation (countering spread direction).

## Nospread

```cpp
void NoSpread(CUserCmd* cmd, Weapon* weapon) {
    int seed = MD5_PseudoRandom(cmd->command_number) & 0x7FFFFFFF;
    RandomSeed(seed);
    float spreadX = RandomFloat(-0.5f, 0.5f) + RandomFloat(-0.5f, 0.5f);
    float spreadY = RandomFloat(-0.5f, 0.5f) + RandomFloat(-0.5f, 0.5f);
    cmd->viewangles.pitch -= spreadX;
    cmd->viewangles.yaw -= spreadY;
}
```

## Notes

- Nospread is heavily detected server-side
- Spread compensation is safer but less effective
- Some games have server-side spread validation
