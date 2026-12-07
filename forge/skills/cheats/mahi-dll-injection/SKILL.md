---
name: mahi-dll-injection
description: DLL injection techniques including LoadLibrary, manual map, thread hijacking, and APC injection.
tags: [cheats, injection, dll, windows, kernel]
agent_created: true
---

# mahi-dll-injection

## Overview

DLL injection is the primary method for loading internal cheats into a game process. This skill covers all major injection techniques from simple LoadLibrary to advanced manual mapping and kernel-level injection.

## Scope

- LoadLibrary injection
- Manual map injection (reflective DLL)
- Thread hijacking
- APC (Asynchronous Procedure Call) injection
- SetWindowsHookEx injection
- Process Hollowing
- Kernel driver injection
- DLL hijacking

## Key Techniques

### LoadLibrary Injection

```cpp
bool InjectDLL(DWORD pid, const char* dllPath) {
    HANDLE hProcess = OpenProcess(PROCESS_ALL_ACCESS, FALSE, pid);
    if (!hProcess) return false;

    LPVOID allocMem = VirtualAllocEx(hProcess, NULL, strlen(dllPath) + 1,
                                     MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (!allocMem) { CloseHandle(hProcess); return false; }

    WriteProcessMemory(hProcess, allocMem, dllPath, strlen(dllPath) + 1, NULL);

    HANDLE hThread = CreateRemoteThread(hProcess, NULL, 0,
        (LPTHREAD_START_ROUTINE)GetProcAddress(GetModuleHandleA("kernel32"), "LoadLibraryA"),
        allocMem, 0, NULL);

    if (hThread) {
        WaitForSingleObject(hThread, INFINITE);
        CloseHandle(hThread);
    }

    VirtualFreeEx(hProcess, allocMem, 0, MEM_RELEASE);
    CloseHandle(hProcess);
    return hThread != NULL;
}
```

### Manual Map (Reflective DLL)

```cpp
bool ManualMap(HANDLE hProcess, const char* dllPath) {
    // 1. Read DLL into local memory
    std::ifstream file(dllPath, std::ios::binary);
    std::vector<BYTE> dllData((std::istreambuf_iterator<char>(file)),
                               std::istreambuf_iterator<char>());

    PIMAGE_DOS_HEADER dosHeader = (PIMAGE_DOS_HEADER)dllData.data();
    PIMAGE_NT_HEADERS ntHeaders = (PIMAGE_NT_HEADERS)(dllData.data() + dosHeader->e_lfanew);

    // 2. Allocate memory in target process
    LPVOID remoteBase = VirtualAllocEx(hProcess, NULL, ntHeaders->OptionalHeader.SizeOfImage,
                                       MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!remoteBase) return false;

    // 3. Map headers and sections
    WriteProcessMemory(hProcess, remoteBase, dllData.data(),
                       ntHeaders->OptionalHeader.SizeOfHeaders, NULL);

    PIMAGE_SECTION_HEADER section = IMAGE_FIRST_SECTION(ntHeaders);
    for (WORD i = 0; i < ntHeaders->FileHeader.NumberOfSections; i++) {
        WriteProcessMemory(hProcess, (LPVOID)((uintptr_t)remoteBase + section[i].VirtualAddress),
                           dllData.data() + section[i].PointerToRawData,
                           section[i].SizeOfRawData, NULL);
    }

    // 4. Process relocations
    // 5. Resolve imports
    // 6. Call DllMain with DLL_PROCESS_ATTACH
    // (Full implementation requires relocation and import table processing)

    return true;
}
```

### APC Injection

```cpp
bool APCInject(DWORD pid, const char* dllPath) {
    HANDLE hProcess = OpenProcess(PROCESS_ALL_ACCESS, FALSE, pid);
    LPVOID allocMem = VirtualAllocEx(hProcess, NULL, strlen(dllPath) + 1,
                                     MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    WriteProcessMemory(hProcess, allocMem, dllPath, strlen(dllPath) + 1, NULL);

    // Enumerate threads and queue APC
    HANDLE hSnap = CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
    THREADENTRY32 te = { sizeof(THREADENTRY32) };

    if (Thread32First(hSnap, &te)) {
        do {
            if (te.th32OwnerProcessID == pid) {
                HANDLE hThread = OpenThread(THREAD_ALL_ACCESS, FALSE, te.th32ThreadID);
                if (hThread) {
                    QueueUserAPC((PAPCFUNC)GetProcAddress(GetModuleHandleA("kernel32"), "LoadLibraryA"),
                                 hThread, (ULONG_PTR)allocMem);
                    CloseHandle(hThread);
                }
            }
        } while (Thread32Next(hSnap, &te));
    }
    CloseHandle(hSnap);
    CloseHandle(hProcess);
    return true;
}
```

## Operational Notes

- **LoadLibrary:** Simplest but most detected. Anti-cheats monitor LoadLibrary calls.
- **Manual Map:** Harder to detect since no module appears in PEB. Requires handling relocations and imports.
- **APC:** Good for injecting into threads that enter alertable wait state.
- **Thread Hijacking:** Suspend thread, modify context to point to shellcode, resume. Very stealthy.
- **Kernel Driver:** Most stealthy. Bypasses all usermode anti-cheat. Requires vulnerable driver or test signing.

## Detection Vectors

- PEB module enumeration (LoadLibrary)
- Memory allocation patterns (RWX pages)
- Thread creation monitoring
- APC queue inspection
- DLL load callbacks (LdrRegisterDllNotification)

## Integration

- Combine with `mahi-kernel-driver-cheats` for kernel-level injection
- Combine with `mahi-eac-bypass` for EAC-specific evasion
- Combine with `mahi-battleye-bypass` for BE-specific evasion

## References

- Windows DLL injection techniques (various security papers)
- Reflective DLL injection by Stephen Fewer
- Manual mapping guides
