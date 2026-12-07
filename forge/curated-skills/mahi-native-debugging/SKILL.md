---
name: mahi-native-debugging
description: "Diagnoses crashes, memory errors, and native lifecycle faults in owner-built local game fixtures using matching symbols and sanitizers. Use for reproducible C/C++ failures, stack analysis, race investigation, and verified regression fixes."
---

# Mahi Native Debugging

## Purpose and boundary
- Mahi bench standard: owned fixtures, matching symbols, first-fault evidence.
- Debug only owner-authored local executables, permitted native plugins, or supplied diagnostic dumps.
- Launch the fixture directly under its normal debugger; attachment requires an explicitly identified owned process.
- Do not bypass protective controls, conceal debugger presence, modify unrelated processes, or develop exploit chains.
- Use disposable local inputs and save data; capture only the diagnostic data necessary for the fault.

## Required inputs
- Obtain source, exact binary hash/build ID, compiler/linker versions, architecture, and dependencies.
- Record the triggering input, command line, working directory, seed, and expected behavior.
- Obtain matching PDB/DWARF files and the actual optimization/build configuration.
- Identify the supported OS/toolchain before choosing sanitizers or debugger commands.

## Version and source verification
- Verify symbol identity, not merely filename similarity; record PDB GUID/age or platform build IDs.
- Check sanitizer support and incompatible options for the installed compiler and target architecture.
- Clang ASan reference: https://clang.llvm.org/docs/AddressSanitizer.html
- Clang UBSan reference: https://clang.llvm.org/docs/UndefinedBehaviorSanitizer.html
- Clang TSan reference: https://clang.llvm.org/docs/ThreadSanitizer.html
- MSVC reference: https://learn.microsoft.com/en-us/cpp/sanitizers/asan
- GDB reference: https://sourceware.org/gdb/current/onlinedocs/gdb.html
- Official URLs are starting points; availability and version applicability are `UNVERIFIED` here.

## Concrete workflow
1. Reproduce the failure using the smallest owner-built fixture and an explicit timeout.
2. Record binary/input hashes and capture the first error before subsequent corruption obscures it.
3. Build a symbol-rich diagnostic configuration and retain a matching optimized reproduction where possible.
4. Run ASan for memory lifetime/bounds errors and UBSan where the compiler/target supports it.
5. Use TSan in a separate supported build for races; do not combine it with ASan.
6. Validate the diagnostic setup using a known failing local positive-control test and a clean negative control.
7. Load matching symbols; inspect exception/signal, stack, source line, thread, and object lifetime.
8. Trace the invalid value to its producing operation; distinguish root cause from the eventual crash site.
9. Minimize input and scheduling dependencies without suppressing the relevant sanitizer finding.
10. Fix ownership, bounds, synchronization, or API contract; do not merely swallow the exception.
11. Add a deterministic regression test and rerun diagnostic plus ordinary release configurations.
12. Document residual nondeterminism and unsupported configurations instead of claiming universal correctness.

## Technical example: reproducible diagnostic build
Given the supplied owner-authored `fixture.cpp`, use this on a supported Clang host target:
```bash
clang++ -std=c++20 -O1 -g -fno-omit-frame-pointer -fsanitize=address,undefined -Wall -Wextra fixture.cpp -o fixture
./fixture
```
- These commands compile and run the actual fixture; provide its complete source with the deliverable.
- On a supported MSVC target, use the corresponding compiler profile rather than copying Unix flags:
```powershell
cl /std:c++20 /EHsc /Zi /W4 /fsanitize=address fixture.cpp /Fe:fixture.exe /link /INCREMENTAL:NO
.\fixture.exe
```
- Inspect compiler output; sanitizer runtime availability and toolchain compatibility are not assumed.
- Normalize a crash address with `RVA = instruction_address - loaded_module_base`.
- Example: `0x140001230 - 0x140000000 = 0x1230`; resolve against the same binary and symbols.
- Hashing an input of B bytes costs O(B); streaming hash storage is O(1) beyond its read buffer.
- Sanitizer time/memory overhead is workload-dependent; measure it rather than assigning a universal factor.

## Test matrix
| Case | Expected evidence |
|---|---|
| Known failing positive control | Intended diagnostic fires with a symbolized stack |
| Clean negative control | Normal exit without that diagnostic |
| Minimized triggering input before fix | Reproduces the first fault within the timeout |
| Same input after fix | Regression passes under sanitizer and ordinary build |
| Wrong symbol identity | Mismatch reported; no misleading source attribution |
| Optimized build | Behavior checked despite inlining/elided locals |
| Race-sensitive case | Separate supported TSan run and repeatable schedule evidence |
| Plugin load/unload loop | No dangling callbacks or lifetime errors |

## Domain-specific pitfalls
- A crash dump may omit heap pages; missing data is not evidence of an empty or valid object.
- Optimized-out locals and inlined frames are expected; never fabricate their values.
- ASan success does not prove race freedom, logical correctness, or unexecuted-path safety.
- Debugger timing can hide races; preserve an uninstrumented comparison run.
- Do not upload dumps automatically; they can contain project data and unrelated sensitive material.

## Deliverables
- Complete minimal fixture, reproducer input, exact build/run commands, and matching symbol manifest.
- Before/after diagnostic output, causal explanation, fix, and automated regression evidence.
- Supported-target/version ledger, measured overhead, and explicitly unresolved cases.
