---
name: mahi-dma-hardware-cheats
description: DMA (Direct Memory Access) hardware cheats using PCIe FPGA boards — completely undetectable by software anti-cheat.
tags: [cheats, dma, hardware, fpga, pcie, undetectable]
agent_created: true
---

# mahi-dma-hardware-cheats

## Overview

DMA cheats operate at the hardware level, reading game memory directly via PCIe without CPU involvement. This makes them completely invisible to software anti-cheat (EAC, BattlEye, Vanguard, Ricochet). The cheat runs on a separate machine or FPGA board.

## Scope

- DMA hardware options (FPGA boards, Thunderbolt devices)
- PCIe configuration and setup
- Memory reading via DMA
- Scatter-gather DMA for efficiency
- DMA firmware development
- Second PC setup (dual-PC DMA)
- DMA detection (and why it's impossible for software)

## Key Techniques

### DMA Hardware Options

| Device | Interface | Price | Notes |
|---|---|---|---|
| Screamer PCIe Squirrel | PCIe x1 | ~$300 | Most popular, open source firmware |
| LambdaConcept PCIe Screamer | PCIe x1 | ~$350 | Improved version |
| Enigma X1 | PCIe x4 | ~$500 | Higher bandwidth |
| Thunderbolt DMA | Thunderbolt 3 | ~$200 | Laptop compatible |
| M.2 to PCIe adapter | M.2 | ~$50 | Budget option |

### Basic DMA Read

```cpp
// Using PCILeech library for DMA operations
#include <leechcore.h>

bool DMARead(HANDLE hDevice, uint64_t physicalAddr, void* buffer, size_t size) {
    ULONG cbRead = 0;
    return LC_Read(hDevice, physicalAddr, (DWORD)size, (PBYTE)buffer, &cbRead);
}

// Physical address must be translated from virtual
// Use page tables or known physical mappings
```

### Scatter-Gather DMA

```cpp
// For reading scattered memory regions efficiently
struct DMAScatterEntry {
    uint64_t addr;
    uint32_t size;
};

bool DMAReadScatter(HANDLE hDevice, const std::vector<DMAScatterEntry>& entries,
                    std::vector<std::vector<BYTE>>& buffers) {
    for (size_t i = 0; i < entries.size(); i++) {
        buffers[i].resize(entries[i].size);
        if (!DMARead(hDevice, entries[i].addr, buffers[i].data(), entries[i].size)) {
            return false;
        }
    }
    return true;
}

// Typical scatter entries for a game:
// - Entity list header
// - Local player data
// - View matrix
// - Bone matrices for visible players
```

### Physical Address Translation

```cpp
// Convert virtual address to physical address
// Requires kernel driver or known physical mapping

uint64_t VirtualToPhysical(HANDLE hDevice, uint64_t cr3, uint64_t virtualAddr) {
    // Walk page tables
    uint64_t pml4 = (virtualAddr >> 39) & 0x1FF;
    uint64_t pdpt = (virtualAddr >> 30) & 0x1FF;
    uint64_t pd = (virtualAddr >> 21) & 0x1FF;
    uint64_t pt = (virtualAddr >> 12) & 0x1FF;

    uint64_t pml4e = cr3 + pml4 * 8;
    uint64_t pdptBase = DMAReadU64(hDevice, pml4e) & 0xFFFFFFFFFF000;

    uint64_t pdpte = pdptBase + pdpt * 8;
    uint64_t pdBase = DMAReadU64(hDevice, pdpte) & 0xFFFFFFFFFF000;

    uint64_t pde = pdBase + pd * 8;
    uint64_t ptBase = DMAReadU64(hDevice, pde) & 0xFFFFFFFFFF000;

    uint64_t pte = ptBase + pt * 8;
    uint64_t pageFrame = DMAReadU64(hDevice, pte) & 0xFFFFFFFFFF000;

    return pageFrame + (virtualAddr & 0xFFF);
}
```

### Dual-PC Setup

```
Gaming PC                    Cheat PC
+----------+                 +----------+
| Game     |                 | DMA      |
| Process  |                 | Software |
+----------+                 +----------+
     |                            |
     | PCIe DMA                   | Reads memory
     |<---------------------------| via DMA card
     |                            |
     |                            | Renders ESP
     |                            | on separate monitor
     |                            | or captures via HDMI
```

## Operational Notes

- **Completely undetectable:** Software anti-cheat cannot see DMA operations
- **Requires hardware:** FPGA board or second PC with DMA capability
- **Physical access required:** Must open case to install PCIe card
- **Firmware matters:** Open source firmware (PCILeech) is available
- **Bandwidth limitations:** PCIe x1 = ~500MB/s, enough for game memory reading
- **Latency:** ~1-5ms per read, acceptable for ESP, marginal for aimbot

## DMA Detection (Why It's Impossible)

Software anti-cheat cannot detect DMA because:
1. DMA operates at the PCIe bus level, below the OS
2. No CPU instructions are executed during DMA transfers
3. The OS memory management unit is bypassed
4. Anti-cheat drivers run on the CPU, not the PCIe bus

The only way to detect DMA is:
- Hardware-level PCIe scanning (not implemented in consumer anti-cheat)
- Behavioral analysis (unusual memory access patterns)
- Physical inspection (opening the case)

## Integration

- Combine with `mahi-esp-wallhack` for rendering on second PC
- Combine with `mahi-aimbot-engineering` for aimbot on second PC
- Combine with `mahi-memory-scanning` for finding addresses to read

## References

- PCILeech by Ulf Frisk
- PCIe specification
- FPGA development (Xilinx Vivado)
- DMA attack research papers
