---
name: mahi-vanguard-bypass
description: Bypassing Riot Vanguard — kernel-level anti-cheat with boot-time driver, TPM checks, and hypervisor-based detection.
tags: [cheats, vanguard, bypass, anti-cheat, kernel, hypervisor]
agent_created: true
---

# mahi-vanguard-bypass

## Overview

Riot Vanguard is one of the most invasive anti-cheat systems. It loads a kernel driver (`vgk.sys`) at boot time, uses TPM for hardware binding, and can detect hypervisors. Bypassing Vanguard requires kernel-level techniques and often hardware manipulation.

## Scope

- Vanguard architecture (vgk.sys, vgc.exe, TPM integration)
- Boot-time driver bypass
- TPM/Secure Boot evasion
- Hypervisor detection and evasion
- Memory integrity bypass
- DMA protection bypass
- Vanguard service manipulation

## Key Techniques

### Vanguard Driver Analysis

```cpp
// vgk.sys loads at boot via Early Launch Anti-Malware (ELAM)
// It hooks critical kernel functions:
// - NtReadVirtualMemory / NtWriteVirtualMemory
// - NtOpenProcess / NtTerminateProcess
// - ObRegisterCallbacks (process/thread handle filtering)
// - MmCopyVirtualMemory

// To bypass, we need to either:
// 1. Disable the hooks
// 2. Use unhooked syscalls
// 3. Operate below the hook level (DMA, hypervisor)
```

### Syscall Unhooking

```cpp
// Vanguard hooks NtReadVirtualMemory in the SSDT
// We can find the original syscall by reading ntoskrnl directly

uintptr_t GetUnhookedSyscall(const char* syscallName) {
    HMODULE hNtos = LoadLibraryA("ntoskrnl.exe");
    FARPROC proc = GetProcAddress(hNtos, syscallName);
    return (uintptr_t)proc;
}

// Then build syscall stub from the original bytes
// This bypasses usermode hooks but NOT kernel hooks
```

### Hypervisor Evasion

```cpp
// Vanguard detects hypervisors (VMware, VirtualBox, Hyper-V)
// It checks CPUID leaf 0x40000000 for hypervisor signature

// To evade, we can patch CPUID responses in our hypervisor
// Or use a bare-metal hypervisor that Vanguard can't detect

// Intel VT-x / AMD-V based hypervisor
// Intercept CPUID instructions and return non-hypervisor responses
```

### DMA Attack (Hardware Level)

```cpp
// Vanguard's kernel driver can't detect DMA attacks
// Because DMA operates below the OS entirely

// Requirements:
// - PCIe FPGA board (Screamer, LambdaConcept, etc.)
// - Or Thunderbolt DMA device
// - Or M.2 to PCIe adapter

// DMA reads physical memory directly, bypassing all OS protections
// Vanguard sees nothing because the CPU/OS is not involved
```

### TPM/Secure Boot Bypass

```cpp
// Vanguard uses TPM to bind to hardware
// Bypass methods:
// 1. Disable TPM in BIOS (may prevent game from running)
// 2. Use TPM emulator
// 3. Spoof TPM responses
// 4. Use motherboard with TPM header, disconnect it

// Secure Boot bypass:
// - Disable Secure Boot in UEFI
// - Or sign your own driver with custom PK
// - Or exploit UEFI vulnerabilities
```

## Vanguard Components

| Component | File | Privilege | Purpose |
|---|---|---|---|
| Vanguard kernel | vgk.sys | Kernel | Memory protection, hooks, scanning |
| Vanguard user | vgc.exe | User | Service, communication, updates |
| Vanguard tray | vgtray.exe | User | UI, notifications |
| TPM integration | tpm.sys | Kernel | Hardware binding |

## Operational Notes

- **Vanguard is the hardest:** It has the deepest system integration of any anti-cheat.
- **DMA is the most reliable:** Hardware-level attacks bypass everything Vanguard can do.
- **Kernel driver required:** Any usermode-only bypass will be detected quickly.
- **Hardware bans:** Vanguard uses TPM + motherboard serials. A ban can persist across reinstalls.
- **Test environment:** Use a separate machine or VM with GPU passthrough for testing.

## Integration

- Combine with `mahi-dma-hardware-cheats` for hardware-level bypass
- Combine with `mahi-kernel-driver-cheats` for kernel driver development
- Combine with `mahi-eac-bypass` for techniques that transfer between anti-cheats

## References

- Vanguard driver analysis (various security researchers)
- Intel VT-x/AMD-V programming manuals
- PCIe DMA attack frameworks (PCILeech, MemProcFS)
- TPM 2.0 specification
