---
name: mahi-triggerbot
description: Auto-fire when crosshair is on target — delay tuning, hitbox validation, and anti-detection.
tags: [cheats, triggerbot, auto-fire, reaction-time]
agent_created: true
---

# mahi-triggerbot

# Triggerbot

Auto-fires when the crosshair is over an enemy hitbox. Key parameters: reaction delay (human reaction is 150-250ms), hitbox validation (head vs body), and overheat protection (prevents firing too fast).

## Key Parameters

- Reaction delay: 150-300ms (randomized)
- Hitbox priority: head > neck > chest
- Overheat protection: max 10 shots/second
- Friendly fire check: verify target is enemy

## Detection Evasion

- Randomize delay between 150-300ms
- Occasionally miss (don't fire on every valid target)
- Add micro-movement before firing
- Limit to specific weapons (snipers, pistols)
