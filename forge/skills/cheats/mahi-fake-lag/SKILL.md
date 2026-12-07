---
name: mahi-fake-lag
description: Artificial lag creation — choking packets to create peeker's advantage or desync.
tags: [cheats, fake-lag, networking, desync]
agent_created: true
---

# mahi-fake-lag

# Fake Lag

Chokes network packets to create artificial lag. This creates desynchronization between client and server, enabling peeker's advantage and breaking enemy aimbot prediction.

## Implementation

```cpp
void ChokePackets(int chokeAmount) {
    static int choked = 0;
    if (choked < chokeAmount) {
        *bSendPacket = false;
        choked++;
    } else {
        *bSendPacket = true;
        choked = 0;
    }
}
```

## Uses

- Peeker's advantage: see enemies before they see you
- Break aimbot prediction: desync makes prediction impossible
- Anti-backtrack: old records don't match current position

## Limits

- Too much choking = server timeout
- Most games limit to ~14 choked packets
- Obvious if used excessively
