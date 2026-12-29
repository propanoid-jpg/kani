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
    $dest = Join-Path $env:LOCALAPPDATA "Kani\preview-1"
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
    powershell.exe -NoProfile -File scripts/build-windows.ps1 -Archive
    powershell.exe -NoProfile -File scripts/test-windows-archive.ps1

The default build writes target/kani-windows in the development profile.
Use -Release for target/kani-windows-release or -Archive for an optimized
target/kani-windows-x64.zip with its SHA-256 file. Both include kani-cov and
rustfmt. Deleting target removes the local compiler cache in target/rustup.
The archive check needs Python 3 for long path setup and cleanup. It runs the
extracted tools offline with only Windows system directories on PATH.

A windows-v* tag pointing into windows-msvc history triggers the Windows
preview workflow. It tests the optimized archive and runs Rust tests and
native smoke proofs before publishing a GitHub prerelease. Full regression
results are tracked independently on the branch.

## Windows regression

See [the roadmap](WINDOWS-PLAN.md) for the current scope. The default run
checks the Rust packages and the upstream kani suite. The windows suite
is a short native smoke test with an ABI check, heap reallocation and a
negative control. The full run reads the suite/mode pairs from the upstream
regression script and adds windows. Git for Windows and Python 3 are required
for shell fixtures. The compiler defaults fixture also needs jq on PATH.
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
Two upstream POSIX tests require sysconf and posix_memalign
from a private libc crate absent on MSVC. The Slice/pathbuf test reaches the
unsupported Windows DeleteFileW call. These tests remain enabled so failures
are visible. Do not treat a timeout or an unsupported call as a proof.
