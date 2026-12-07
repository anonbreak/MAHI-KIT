---
name: mahi-memory-scanning
description: Pattern scanning, signature detection, and pointer chain resolution in game process memory.
tags: [cheats, memory, scanning, pattern, reverse-engineering]
agent_created: true
---

# mahi-memory-scanning

## Overview

Memory scanning is the foundation of external cheats. It involves finding static pointers, pattern scanning for code signatures, and resolving multi-level pointer chains to reach dynamic data like entity lists, local player info, and view matrices.

## Scope

- Pattern scanning (AOB — Array of Bytes)
- Signature creation from assembly
- Pointer chain resolution
- Memory region enumeration
- Module base address retrieval
- Offset dumping from debug symbols
- Cheat Engine integration

## Key Techniques

### Pattern Scanner

```cpp
uintptr_t FindPattern(HMODULE module, const char* pattern, const char* mask) {
    PIMAGE_DOS_HEADER dosHeader = (PIMAGE_DOS_HEADER)module;
    PIMAGE_NT_HEADERS ntHeaders = (PIMAGE_NT_HEADERS)((BYTE*)module + dosHeader->e_lfanew);
    DWORD moduleSize = ntHeaders->OptionalHeader.SizeOfImage;

    BYTE* base = (BYTE*)module;
    size_t patternLen = strlen(mask);

    for (size_t i = 0; i < moduleSize - patternLen; i++) {
        bool found = true;
        for (size_t j = 0; j < patternLen; j++) {
            if (mask[j] == 'x' && base[i + j] != (BYTE)pattern[j]) {
                found = false;
                break;
            }
        }
        if (found) return (uintptr_t)(base + i);
    }
    return 0;
}
```

### IDA-Style Signature

```cpp
// From disassembly:
// 48 89 5C 24 ? 48 89 74 24 ? 57 48 83 EC 20 48 8B F9 48 8B DA 48 8B 49 08
// Becomes:
// "\x48\x89\x5C\x24\x00\x48\x89\x74\x24\x00\x57\x48\x83\xEC\x20\x48\x8B\xF9\x48\x8B\xDA\x48\x8B\x49\x08"
// Mask: "xxx?xxx?xxxxxxxxxxxxxxxxx"
```

### Pointer Chain Resolver

```cpp
template<typename T>
T ReadChain(HANDLE process, uintptr_t base, const std::vector<unsigned int>& offsets) {
    uintptr_t addr = base;
    for (size_t i = 0; i < offsets.size() - 1; i++) {
        ReadProcessMemory(process, (LPCVOID)addr, &addr, sizeof(addr), NULL);
        addr += offsets[i];
    }
    T value;
    ReadProcessMemory(process, (LPCVOID)(addr + offsets.back()), &value, sizeof(T), NULL);
    return value;
}

// Usage: ReadChain<int>(hProcess, moduleBase, {0x10, 0x28, 0x0, 0x2C4});
```

### Module Base from External Process

```cpp
uintptr_t GetModuleBase(DWORD pid, const wchar_t* moduleName) {
    HANDLE hSnap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32, pid);
    MODULEENTRY32W modEntry = { sizeof(MODULEENTRY32W) };

    if (Module32FirstW(hSnap, &modEntry)) {
        do {
            if (_wcsicmp(modEntry.szModule, moduleName) == 0) {
                CloseHandle(hSnap);
                return (uintptr_t)modEntry.modBaseAddr;
            }
        } while (Module32NextW(hSnap, &modEntry));
    }
    CloseHandle(hSnap);
    return 0;
}
```

## Operational Notes

- **Cheat Engine:** Use CE to find pointers, then export pointer maps
- **ReClass.NET:** For visualizing class structures in memory
- **x64dbg:** For finding patterns in assembly
- **IDA/Ghidra:** For reverse engineering and signature generation
- **Update resilience:** Patterns with wildcards (`?`) survive minor patches better than exact matches

## Integration

- Combine with `mahi-pattern-scanning` for advanced scanning
- Combine with `mahi-reverse-engineering` for finding signatures
- Combine with `mahi-dll-injection` for internal access

## References

- Windows API: ReadProcessMemory, WriteProcessMemory, VirtualQueryEx
- PE format documentation for module parsing
- Cheat Engine pointer scan methodology
