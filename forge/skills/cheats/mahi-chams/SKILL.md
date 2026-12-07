---
name: mahi-chams
description: Chams (material modification) — making enemies visible through walls with colored materials.
tags: [cheats, chams, material, wallhack]
agent_created: true
---

# mahi-chams

# Chams

Modifies entity materials to make them visible through walls. In Source engine, this is done by overriding the material used for player models.

## Implementation

```cpp
void ApplyChams(Entity* entity, bool visible) {
    IMaterial* material = visible ? visibleMaterial : occludedMaterial;
    material->SetMaterialVarFlag(MATERIAL_VAR_IGNOREZ, !visible);
    material->ColorModulate(visible ? 0.0f : 1.0f, visible ? 1.0f : 0.0f, 0.0f);
    material->AlphaModulate(0.8f);
    modelRender->ForcedMaterialOverride(material);
    entity->DrawModel(0x1, 255);
    modelRender->ForcedMaterialOverride(NULL);
}
```

## Material Types

- Flat: solid color, no shading
- Wireframe: see-through lines
- Reflective: shiny surface
- Animated: pulsing/glowing effect
