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

## Known gaps

The upstream Linux and macOS release installer does not install this preview.
Kissat is not included. Tests using the Unix sysroot libc crate or POSIX APIs
are not portable as written. Win32 calls such as DeleteFileW lack models.
The SizeAndAlignOfDst/main_assert regression still reports a misaligned
reference through a mutex guard. Some contracts and formatter tests exceed
short timeouts. Do not treat a timeout or an unsupported call as a proof.
