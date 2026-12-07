---
name: mahi-eac-bypass
description: Bypassing Easy Anti-Cheat (EAC) — integrity checks, driver detection, usermode hooks, and memory scanning evasion.
tags: [cheats, eac, bypass, anti-cheat, kernel, usermode]
agent_created: true
---

# mahi-eac-bypass

## Overview

Easy Anti-Cheat (EAC) by Epic Games is one of the most widely deployed anti-cheat systems. It operates in both usermode and kernel mode. This skill covers the full attack surface: bypassing integrity checks, evading driver detection, and maintaining stealth against EAC's multi-layered protection.

## Scope

- EAC architecture and components
- Integrity check bypass (code section hashing)
- Driver detection evasion
- Hook detection bypass
- Memory scanning evasion
- Handle enumeration bypass
- Thread hiding
- Module hiding (PEB unlinking)
- Syscall hooking for stealth

## Key Techniques

### PEB Module Unlinking

```cpp
void UnlinkModuleFromPEB(HMODULE hModule) {
    PPEB peb = (PPEB)__readgsqword(0x60); // x64
    PPEB_LDR_DATA ldr = peb->Ldr;

    LIST_ENTRY* moduleList = &ldr->InMemoryOrderModuleList;
    LIST_ENTRY* current = moduleList->Flink;

    while (current != moduleList) {
        PLDR_DATA_TABLE_ENTRY entry = CONTAINING_RECORD(current, LDR_DATA_TABLE_ENTRY, InMemoryOrderLinks);
        if (entry->DllBase == hModule) {
            // Unlink from all three lists
            entry->InLoadOrderLinks.Blink->Flink = entry->InLoadOrderLinks.Flink;
            entry->InLoadOrderLinks.Flink->Blink = entry->InLoadOrderLinks.Blink;

            entry->InMemoryOrderLinks.Blink->Flink = entry->InMemoryOrderLinks.Flink;
            entry->InMemoryOrderLinks.Flink->Blink = entry->InMemoryOrderLinks.Blink;

            entry->InInitializationOrderLinks.Blink->Flink = entry->InInitializationOrderLinks.Flink;
            entry->InInitializationOrderLinks.Flink->Blink = entry->InInitializationOrderLinks.Blink;
            break;
        }
        current = current->Flink;
    }
}
```

### Syscall Direct Invocation

```cpp
// Bypass usermode hooks by calling syscalls directly
extern "C" NTSTATUS NtReadVirtualMemory(HANDLE ProcessHandle, PVOID BaseAddress,
    PVOID Buffer, SIZE_T BufferSize, PSIZE_T NumberOfBytesRead);

// Syscall numbers vary by Windows version
// Windows 10 20H2: NtReadVirtualMemory = 0x3F
// Windows 11 22H2: NtReadVirtualMemory = 0x50

__declspec(naked) NTSTATUS NtReadVirtualMemory_Hooked(HANDLE ProcessHandle, PVOID BaseAddress,
    PVOID Buffer, SIZE_T BufferSize, PSIZE_T NumberOfBytesRead) {
    __asm {
        mov r10, rcx
        mov eax, 0x50  // syscall number (update for your Windows version)
        syscall
        ret
    }
}
```

### Handle Enumeration Evasion

```cpp
// EAC enumerates handles to detect memory reading
// Solution: Duplicate handle with different access rights

HANDLE DuplicateHandleStealth(HANDLE hProcess, HANDLE hTarget) {
    HANDLE hDup = NULL;
    DuplicateHandle(hProcess, hTarget, GetCurrentProcess(), &hDup,
                    PROCESS_VM_READ | PROCESS_QUERY_INFORMATION, FALSE, 0);
    return hDup;
}
```

### Memory Allocation Stealth

```cpp
// Instead of RWX pages, use RW then change to RX after writing
LPVOID stealthAlloc = VirtualAlloc(NULL, size, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
// Write shellcode...
DWORD oldProtect;
VirtualProtect(stealthAlloc, size, PAGE_EXECUTE_READ, &oldProtect);
```

## EAC Components

| Component | Mode | Detection Method |
|---|---|---|
| EasyAntiCheat.exe | Usermode | Process monitoring, window checks |
| EasyAntiCheat.sys | Kernel | Driver loaded, memory scanning |
| Game overlay | Usermode | Integrity checks, code hashing |
| Network validation | Remote | Server-side replay analysis |

## Operational Notes

- **Kernel driver is the weak point:** EAC's kernel driver runs at highest privilege. Bypassing it requires either a vulnerable driver exploit or disabling PatchGuard.
- **Usermode is easier:** Most EAC detections are usermode. A well-crafted manual map + PEB unlink + direct syscalls can evade usermode detection.
- **Network side:** EAC sends telemetry to servers. Even if local bypass works, statistical anomalies can trigger bans.
- **Update frequency:** EAC updates frequently. Signatures and detection methods change with patches.

## Integration

- Combine with `mahi-kernel-driver-cheats` for kernel-level evasion
- Combine with `mahi-dll-injection` for stealth injection methods
- Combine with `mahi-memory-scanning` for safe memory reading

## References

- EAC driver analysis (various reversing forums)
- Windows syscall tables by version
- PEB structure documentation
- PatchGuard bypass techniques
