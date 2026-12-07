---
name: mahi-kernel-driver-cheats
description: Developing kernel-mode cheat drivers for Windows — bypassing all usermode anti-cheat protections.
tags: [cheats, kernel, driver, windows, rootkit, anti-cheat]
agent_created: true
---

# mahi-kernel-driver-cheats

## Overview

Kernel-mode cheat drivers operate at Ring 0, the highest CPU privilege level. This allows them to bypass all usermode anti-cheat protections, manipulate system structures directly, and hide from detection. This skill covers driver development, loading, and evasion techniques.

## Scope

- Windows driver architecture (WDM, KMDF)
- Driver loading methods (signed, test mode, BYOVD)
- Kernel memory read/write
- Process/thread manipulation from kernel
- SSDT (System Service Descriptor Table) hooking
- Inline hooking in kernel
- Callback registration (ObRegisterCallbacks, PsSetCreateProcessNotifyRoutine)
- PatchGuard bypass
- Driver signature enforcement bypass

## Key Techniques

### Basic Kernel Driver

```cpp
// driver.c
#include <ntddk.h>

DRIVER_INITIALIZE DriverEntry;

NTSTATUS DriverEntry(PDRIVER_OBJECT DriverObject, PUNICODE_STRING RegistryPath) {
    UNREFERENCED_PARAMETER(RegistryPath);

    DriverObject->DriverUnload = DriverUnload;

    DbgPrint("[MAHI] Driver loaded at Ring 0\n");

    // Your cheat logic here

    return STATUS_SUCCESS;
}

VOID DriverUnload(PDRIVER_OBJECT DriverObject) {
    UNREFERENCED_PARAMETER(DriverObject);
    DbgPrint("[MAHI] Driver unloaded\n");
}
```

### Kernel Memory Read/Write

```cpp
// Read memory from any process from kernel mode
NTSTATUS KernelReadMemory(PEPROCESS targetProcess, PVOID sourceAddr,
                          PVOID targetBuffer, SIZE_T size) {
    KAPC_STATE apcState;
    KeStackAttachProcess(targetProcess, &apcState);

    NTSTATUS status = STATUS_SUCCESS;
    __try {
        RtlCopyMemory(targetBuffer, sourceAddr, size);
    }
    __except (EXCEPTION_EXECUTE_HANDLER) {
        status = STATUS_ACCESS_VIOLATION;
    }

    KeUnstackDetachProcess(&apcState);
    return status;
}

// Write memory to any process from kernel mode
NTSTATUS KernelWriteMemory(PEPROCESS targetProcess, PVOID targetAddr,
                           PVOID sourceBuffer, SIZE_T size) {
    KAPC_STATE apcState;
    KeStackAttachProcess(targetProcess, &apcState);

    NTSTATUS status = STATUS_SUCCESS;
    __try {
        RtlCopyMemory(targetAddr, sourceBuffer, size);
    }
    __except (EXCEPTION_EXECUTE_HANDLER) {
        status = STATUS_ACCESS_VIOLATION;
    }

    KeUnstackDetachProcess(&apcState);
    return status;
}
```

### SSDT Hooking

```cpp
// Hook NtReadVirtualMemory in the SSDT
// This allows intercepting all memory read operations

typedef NTSTATUS(*NtReadVirtualMemory_t)(HANDLE, PVOID, PVOID, SIZE_T, PSIZE_T);
NtReadVirtualMemory_t oNtReadVirtualMemory = nullptr;

NTSTATUS hkNtReadVirtualMemory(HANDLE ProcessHandle, PVOID BaseAddress,
                               PVOID Buffer, SIZE_T BufferSize, PSIZE_T NumberOfBytesRead) {
    // Check if anti-cheat is reading our memory
    if (IsAntiCheatProcess(ProcessHandle)) {
        // Return fake data
        return STATUS_ACCESS_DENIED;
    }

    return oNtReadVirtualMemory(ProcessHandle, BaseAddress, Buffer, BufferSize, NumberOfBytesRead);
}

void HookSSDT() {
    // Find SSDT base
    ULONG_PTR ssdtBase = GetSSDTBase();

    // Find NtReadVirtualMemory index
    ULONG index = GetSyscallIndex("NtReadVirtualMemory");

    // Replace function pointer
    oNtReadVirtualMemory = (NtReadVirtualMemory_t)InterlockedExchangePointer(
        (PVOID*)(ssdtBase + index * sizeof(PVOID)), hkNtReadVirtualMemory);
}
```

### ObRegisterCallbacks (Handle Filtering)

```cpp
// Anti-cheat uses ObRegisterCallbacks to filter handle access
// We can register our own callback to allow access

OB_PREOP_CALLBACK_STATUS PreOperationCallback(PVOID RegistrationContext,
                                               POB_PRE_OPERATION_INFORMATION OperationInformation) {
    UNREFERENCED_PARAMETER(RegistrationContext);

    if (OperationInformation->ObjectType == *PsProcessType) {
        PEPROCESS process = (PEPROCESS)OperationInformation->Object;

        // If this is our cheat process, grant full access
        if (IsOurCheatProcess(process)) {
            if (OperationInformation->Operation == OB_OPERATION_HANDLE_CREATE) {
                OperationInformation->Parameters->CreateHandleInformation.DesiredAccess = PROCESS_ALL_ACCESS;
                OperationInformation->Parameters->CreateHandleInformation.OriginalDesiredAccess = PROCESS_ALL_ACCESS;
            }
        }
    }

    return OB_PREOP_SUCCESS;
}

void RegisterHandleCallback() {
    OB_OPERATION_REGISTRATION operations[] = {
        { PsProcessType, OB_OPERATION_HANDLE_CREATE | OB_OPERATION_HANDLE_DUPLICATE, PreOperationCallback, NULL },
        { PsThreadType, OB_OPERATION_HANDLE_CREATE | OB_OPERATION_HANDLE_DUPLICATE, PreOperationCallback, NULL }
    };

    OB_CALLBACK_REGISTRATION registration = {
        OB_FLT_REGISTRATION_VERSION,
        sizeof(registration),
        RTL_CONSTANT_STRING(L"12345"),
        NULL,
        sizeof(operations) / sizeof(operations[0]),
        operations
    };

    ObRegisterCallbacks(&registration, &g_CallbackHandle);
}
```

### PatchGuard Bypass

```cpp
// PatchGuard (Kernel Patch Protection) detects kernel modifications
// Bypassing it is required for persistent hooks

// Method 1: Trigger PatchGuard early, then hook before it re-enables
// Method 2: Use hypervisor to hide modifications from PatchGuard
// Method 3: Disable PatchGuard via boot configuration

// Disable PatchGuard via bcdedit (requires admin, reboot):
// bcdedit /set {current} disabledynamictick yes
// bcdedit /set {current} nx AlwaysOff
// bcdedit /set {current} pae ForceDisable
// bcdedit /set {current} disabledynamictick yes
// bcdedit /set {current} bootmenupolicy legacy
// bcdedit /set {current} recoveryenabled no
```

## Driver Loading Methods

| Method | Requirements | Detection Risk |
|---|---|---|
| Signed driver | EV code signing certificate | Low |
| Test mode | `bcdedit /set testsigning on` | Medium (flagged by some anti-cheat) |
| BYOVD | Vulnerable driver | Low (if driver is whitelisted) |
| DSE bypass | Disable Driver Signature Enforcement | High (requires PatchGuard bypass) |
| Windows Update | Exploit Windows Update to load driver | Very Low |

## Operational Notes

- **Blue screens are common:** Kernel development is unforgiving. One bad pointer = BSOD.
- **Debugging:** Use WinDbg with a second machine or VM for kernel debugging.
- **Anti-cheat kernel modules:** Modern anti-cheats also have kernel drivers. You're fighting at their level.
- **PatchGuard:** Windows actively tries to prevent kernel modifications. Bypassing it is a separate skill.
- **Driver signature:** Windows 10/11 requires signed drivers. Options: buy certificate, use test mode, BYOVD, or bypass DSE.

## Integration

- Combine with `mahi-dma-hardware-cheats` for hardware + kernel hybrid
- Combine with `mahi-eac-bypass` for EAC-specific kernel techniques
- Combine with `mahi-vanguard-bypass` for Vanguard kernel evasion

## References

- Windows Driver Kit (WDK) documentation
- Windows Internals by Mark Russinovich
- PatchGuard analysis by Skywing
- Kernel driver development tutorials
