---
name: mahi-skin-changer
description: Client-side skin changer — modifying weapon and knife skins without server verification.
tags: [cheats, skin-changer, cosmetic, client-side]
agent_created: true
---

# mahi-skin-changer

# Skin Changer

Modifies weapon skins client-side. Other players see default skins unless server validates (which most don't for cosmetics). Works by changing item definition index and paint kit.

## Implementation

```cpp
void ApplySkin(Weapon* weapon, int paintKit, int seed, float wear) {
    weapon->fallbackPaintKit = paintKit;
    weapon->fallbackSeed = seed;
    weapon->fallbackWear = wear;
    weapon->itemDefinitionIndex = desiredWeaponId;
    weapon->accountId = localPlayer->info.xuidLow;
    weapon->itemIdHigh = -1;
}
```

## Notes

- Only visible to you (client-side)
- Some servers validate and kick
- StatTrak and stickers can also be modified
- Knife changes require animation fix
