# Native Windows x64 preview

This fork targets x86_64-pc-windows-msvc. It uses the Rust snapshot specified in
rust-toolchain.toml. The snapshot lives inside the package, so routine proof
runs do not require rustup or a nightly update.

## Run

Download kani-windows-x64.zip and its .sha256 file from the same Windows
preview. In PowerShell, verify the checksum and extract to a new directory.
Keep the package structure intact.

    $zip = "kani-windows-x64.zip"
    $digest = (Get-FileHash $zip -Algorithm SHA256).Hash
    if ((Get-Content "$zip.sha256" -Raw).Trim() -ne "$digest  $zip") { throw "Checksum mismatch" }
    $dest = Join-Path $env:LOCALAPPDATA "Kani\preview-3"
    if (Test-Path $dest) { throw "Choose an unused destination" }
    New-Item -ItemType Directory -Path $dest | Out-Null
    tar.exe -xf $zip -C $dest
    if ($LASTEXITCODE) { throw "Extraction failed" }
    $env:Path = "$dest\kani-windows\bin;$env:Path"

For updates, choose a new directory and repeat in a fresh shell. Close that
shell to restore PATH. Delete the extracted directory to uninstall. Neither
operation changes the default rustup toolchain. Inspect kani-windows/build-info.json
for the source revision and tool versions. To check a standalone proof, run

    kani .\proof.rs

To check independent proof harnesses in parallel, set the worker count
and select terse output.

    kani .\proof.rs --jobs 2 --output-format terse
    cargo-kani.exe kani --lib --jobs 2 --output-format terse

Each harness still models sequential execution. Parallel verification
does not explore thread schedules or detect data races.

In a Cargo project run cargo-kani.exe directly. With Cargo on PATH, cargo kani
also works. The package includes CBMC, CaDiCaL, MiniSAT, Kissat, cvc5, Z3 and the
app-local Visual C++ runtime. The driver discovers an
installed x64 Visual C++ toolchain for C preprocessing. Function contracts,
some math models, C FFI, and projects with native build steps can require
Visual Studio C++ Build Tools and the Windows SDK.

## Build and test

Start from the repository root with Git for Windows, rustup, the MSVC x64
C++ build tools, CMake, Ninja, the x64 VC redistributable files and the Windows SDK installed. Use a separate process for
each script so its environment changes stay local.

    powershell.exe -NoProfile -File scripts/build-windows.ps1
    powershell.exe -NoProfile -File scripts/test-windows.ps1
    powershell.exe -NoProfile -File scripts/test-windows.ps1 -SkipUnit -Filter Quantifiers
    powershell.exe -NoProfile -File scripts/build-windows.ps1 -Archive -Llbc
    powershell.exe -NoProfile -File scripts/test-windows-archive.ps1

The default build writes target/kani-windows in the development profile.
Use -Release for target/kani-windows-release or -Archive for an optimized
target/kani-windows-x64.zip with its SHA-256 file. Both include kani-cov and
rustfmt. Deleting target removes the local compiler cache in target/rustup.
The archive check needs Python 3 for long path setup and cleanup. It runs the
extracted tools offline with only Windows system directories on PATH.

To test an extracted package on a machine without developer tools, copy
`scripts/test-windows-portable.ps1` to that machine and run it in a fresh
PowerShell process. The script needs only the package and Windows PowerShell.

    powershell.exe -NoProfile -File .\test-windows-portable.ps1 -Install "$dest\kani-windows"

It checks a standalone file and an offline Cargo library with two workers.
The archive test also runs this script with invalid MSVC compiler and linker
inputs to expose accidental dependencies on the build host. Native playback
and Cargo build scripts are tested separately on a host with Build Tools.

## Manual checks on this fork

Select the windows-msvc branch in Actions when starting a check. Pushes,
pull requests, schedules and tags do not launch checks on main or
windows-msvc. The upstream workflows and preview publisher are stored in
`.github/inactive-workflows`. Creating a tag alone does not publish a release.

The default Windows job checks runner tools and parses PowerShell scripts.
Choose smoke to also build the verifier and run unit tests, Windows proofs,
the ARM64 probe and manifest checks. Choose full for the entire matrix.

    gh workflow run windows-msvc.yml --ref windows-msvc -f suite=preflight

Cargo Deny and Kani Format Check are independent manual workflows.

## Win32 verification models

The windows-msvc branch models the following native x64 system imports without
`-Zc-ffi`. Preview 3 includes these models. They run inside the verifier
and do not call the host APIs. They apply to matching symbol names and ABI
signatures. Keep unrelated DLL exports with identical signatures out of scope.

| API | Model |
| --- | --- |
| GetLastError, SetLastError | A thread-local error slot. Its initial value is unspecified. An explicit write persists across reads. Execution is still sequential. |
| GetProcessHeap, HeapCreate, HeapDestroy | One process heap and up to four growable private heaps per proof. Destroying a private heap releases its remaining blocks. |
| HeapAlloc, HeapReAlloc, HeapFree, HeapSize | Up to eight simultaneous live blocks across all heaps. Invalid bases and ownership violations fail verification. A valid free succeeds. |
| GetCurrentProcess, DuplicateHandle, CloseHandle | Duplicate the current-process pseudo-handle or another owned duplicate with DUPLICATE_SAME_ACCESS. DUPLICATE_CLOSE_SOURCE consumes an unprotected owned source even on failure. |
| GetHandleInformation, SetHandleInformation | Independent inherit and protect-from-close flags for each duplicate. Querying a closed handle fails with ERROR_INVALID_HANDLE. |

Allocation and reallocation can return null even with CBMC's ordinary
malloc failures disabled. A failed resize leaves the old block live. A
successful resize copies the common prefix and honors HEAP_ZERO_MEMORY
for newly allocated bytes. The model uses the requested size, without
allocator rounding. Size changes use a fresh CBMC object. Do not use this
model to prove that the address must change on Windows. An in-place-only
size change fails explicitly. Serialized heaps with default flags are
supported. Heap exceptions and fixed-size heaps are outside this model.

The model uses eight fresh process-handle identities per proof, without
numeric reuse. It checks ownership misuse, including double close, as
a verification failure. It does not prove properties about actual handle
values or reuse. It requires a non-null output pointer and current-process
pseudo-handles as the source and target processes. Access checks, external
processes and other kernel object types are outside this model. Resource
failure codes represent examples, not an exhaustive list of OS errors.
Exceeding a model bound triggers a check. The bounds do not limit ordinary
Rust allocations that bypass the Win32 imports.

See Microsoft's [heap functions](https://learn.microsoft.com/en-us/windows/win32/api/heapapi/),
[handle functions](https://learn.microsoft.com/en-us/windows/win32/api/handleapi/)
and [last-error semantics](https://learn.microsoft.com/en-us/windows/win32/api/errhandlingapi/nf-errhandlingapi-setlasterror).

## Windows file model

The development branch starts each proof with an empty private filesystem.
Modeled calls never access host files. Relative paths resolve under the
root of drive C. The model compares UTF-16 code units, folds ASCII case
and accepts ordinary drive and UNC paths, verbatim drive and UNC prefixes
and the NT drive prefix. Unpaired surrogates remain distinct from the
replacement character. Use simple regular-file names. Directory traversal,
reserved devices, dot components and Unicode case folding are out of scope.

- GetFullPathNameW models buffer sizing and the last path component.
  DeleteFileW on an empty name returns ERROR_PATH_NOT_FOUND. Deleting
  a missing ordinary file returns ERROR_FILE_NOT_FOUND.
- CreateFileW models all five creation dispositions, generic read/write,
  Rust append access and sharing conflicts. OPEN_ALWAYS and CREATE_ALWAYS
  report whether the file existed. SetFileInformationByHandle supports
  truncation via FileAllocationInfo and FileEndOfFileInfo.
- ReadFile and WriteFile share state with synchronous NtReadFile and
  NtWriteFile. The latter update the x64 IO_STATUS_BLOCK. Reads stop at EOF.
  Each open has its own position. DuplicateHandle shares the position and
  pending deletion completes only after the final close.
- Bounds are four named files, 32 normalized UTF-16 units per path,
  64 bytes per file and eight issued handles shared with process duplicates.
  Exceeding a bound fails verification. The model excludes resource
  exhaustion, sparse writes, short writes, security descriptors, reparse
  behavior and asynchronous I/O.

Tests exercise Win32 directly and std::fs::File read/write via owned handles.
Large combined Rust I/O proofs can spend substantial time in error cleanup.
Keep unwinding assertions enabled when selecting loop and recursion bounds.

See Microsoft's [CreateFileW](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-createfilew)
and [DeleteFileW](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-deletefilew)
documentation for the native sharing and deletion rules.

## Synchronization and TLS

The verifier executes a single thread. It checks SRW shared and exclusive
state, recursive critical sections (four slots), and eight TLS keys without
reuse. Invalid releases and access through a freed key fail verification.
Unnamed events support manual and automatic reset. Duplicate handles share
the event state. A finite wait can time out. A blocked infinite wait that
requires another thread fails verification. WaitOnAddress permits spurious
wakeups. No scheduler, thread creation, interleavings or race checks are
provided. GetSystemInfo constrains the x64 architecture, page size and
allocation granularity. Other fields are symbolic.

## Windows regression

See [the roadmap](WINDOWS-PLAN.md) for the current scope. The default run
checks the Rust packages and the upstream kani suite. The windows suite
is a short native smoke test with an ABI check, heap reallocation and a
negative control. It also checks native math, process and private heaps,
handle ownership and last error. An unfiltered run verifies each expected
failure in tests/windows-negative against the exported JSON. Inspect
target/windows-results/negative-* for the diagnostics. The full run reads the suite/mode pairs from the upstream
regression script and adds windows. Bundles built with -Llbc also run
llbc and llbc-cargo and require successful translation. Git for Windows and Python 3 are required
for shell fixtures. Run the full suite with the default development build. The codegen cache
fixture needs debug assertions to report hit rates.
Set KANI_TEST_BASH to the full path of Git Bash if
the Git installation is outside the standard layout.

    powershell.exe -NoProfile -File scripts/test-windows.ps1 -Suite windows
    powershell.exe -NoProfile -File scripts/test-windows.ps1 -All -Inventory
    powershell.exe -NoProfile -File scripts/test-windows.ps1 -All
    powershell.exe -NoProfile -File scripts/test-windows.ps1 -SkipUnit -Suite cargo-ui
    powershell.exe -NoProfile -File scripts/test-windows.ps1 -SkipUnit -Suite json-handler -Filter basic-export

Discovery writes target/windows-inventory/summary.csv. Actual runs write
target/windows-results/summary.csv and one pair of stdout/stderr files per
suite. The CI summary step runs scripts/report-windows.ps1 to write
failures.csv. Follow-up areas are suggestions based on case names. Check
the corresponding log before assigning a cause. The summary CSV describes the latest invocation. Fixture discovery includes
ignored cases, and kani-fixme scans the same files as kani. Do not sum those
counts as distinct proofs. Both upstream Firecracker fixtures are ignored.
Building the external Linux Firecracker submodule remains separate.

The default per-process timeout is 2400 seconds. Override it with -Timeout
and set RUST_TEST_THREADS to limit parallelism. A failure, timeout or empty
selection returns a nonzero status. The full run continues after individual
suite failures. Use a clean checkout because the shell fixtures can write
into their own directories.

The Windows MSVC regression workflow runs on pushes and pull requests to
windows-msvc. It checks the build, unit tests, Windows proofs and an explicit
Cargo manifest before the full matrix. Download the windows-regression
artifact for the detailed logs, including on failed runs.

## Solver and layout details

Preview 2 uses CaDiCaL 3.0.0 by default. Select a solver with
`--solver cadical`, `--solver minisat` or `--solver kissat`. Kissat 4.0.1 runs
as a separate process. The MSVC build of CaDiCaL disables congruence closure
because incremental XOR gate rewriting could crash. Unsupported built-in
SAT solvers fail explicitly. Preview 1 used an MSI that could silently
substitute MiniSAT.

The build scripts verify hashes before extracting source archives. Run
scripts/build-windows-cbmc.ps1 separately to populate target/cbmc-msvc.
The cache key covers the build script, patches and compiler compatibility
headers. GitHub Actions caches these binaries within its ref scope. Changing
Rust or Kani alone does not invalidate the native build recipe.

Common f32 and f64 rounding, square root and absolute value models are
linked at package time. The archive check forces cl.exe to reject fresh
preprocessing during this proof. Contracts, C FFI and other C models can
still need the SDK.

For Windows function contracts
the default object identifier width is 12 bits. The contract instrumentation
uses tables indexed by object ID. At 16 bits the conversion of these tables
can take minutes. If CBMC reports object exhaustion, increase the width, e.g.

    kani proof.rs -Zfunction-contracts -Zunstable-options --cbmc-args --object-bits 16

Other proofs keep 16 bits. Reducing the width limits the number of distinct
objects represented in a proof. Exhaustion is an error.

The compiler uses vtable alignment for nested trait-object tails, including
the checked size calculation and projection of fields. Standalone test
verification does not require a Cargo metadata stub next to the input file.

## Known gaps

The upstream Linux and macOS release installer does not install this preview.
The Windows fixtures use GetSystemInfo and aligned System allocations for
the POSIX page-size and allocation cases. The pthread fixture checks an
unsupported foreign call. The native TLS suite tests the Windows API.

The optional LLBC backend is experimental. Translation tests do not verify
proofs in an external backend. Run scripts/test-windows-arm64.ps1 to check
Rust layouts and ARM64 COFF generation with the private toolchain. Native
ARM64 execution and verification remain unsupported.
