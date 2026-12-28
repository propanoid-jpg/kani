# Native Windows x64 preview

This fork targets x86_64-pc-windows-msvc. It uses the Rust snapshot specified in
rust-toolchain.toml. The snapshot lives inside the package, so routine proof
runs do not require rustup or a nightly update.

## Run

Extract the ZIP and keep the directory structure intact. In PowerShell, put the
package bin directory first for the current session. For example, after extracting
under C:\Tools, run

    $env:Path = "C:\Tools\kani-windows\bin;$env:Path"
    kani .\proof.rs

In a Cargo project run cargo-kani.exe directly. With Cargo on PATH, cargo kani
also works. The package includes CBMC, cvc5 and Z3. The driver discovers an
installed x64 Visual C++ toolchain for C preprocessing. Function contracts,
some math models, C FFI, and projects with native build steps can require
Visual Studio C++ Build Tools and the Windows SDK.

## Build and test

Start from the repository root with Git for Windows, rustup, the MSVC x64
C++ build tools and the Windows SDK installed. Use a separate process for
each script so its environment changes stay local.

    powershell.exe -NoProfile -File scripts/build-windows.ps1
    powershell.exe -NoProfile -File scripts/test-windows.ps1
    powershell.exe -NoProfile -File scripts/test-windows.ps1 -SkipUnit -Filter Quantifiers
    powershell.exe -NoProfile -File scripts/build-windows.ps1 -Archive

The default build writes target/kani-windows. The archive build uses fresh
staging and writes target/kani-windows-x64.zip. Both build the development
profile. The local Rust installation is under target/rustup, so deleting
target also removes the compiler cache.

The test script runs the core Rust tests and the upstream kani suite.
Use -Suite expected -Mode expected to select a different suite. Some fixtures
need sh.exe from Git for Windows.

## Solver and layout details

The Windows CBMC 6.11.0 MSI falls back to MiniSAT when CaDiCaL is requested.
This build selects MiniSAT directly by default. For Windows function contracts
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
Kissat is not included. The SIMD bitmask equivalence test uses the built-in
solver on Windows. Two upstream POSIX tests require sysconf and posix_memalign
from a private libc crate absent on MSVC. The Slice/pathbuf test reaches the
unsupported Windows DeleteFileW call. These tests remain enabled so failures
are visible. Do not treat a timeout or an unsupported call as a proof.
