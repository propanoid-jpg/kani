# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Compile and inspect a COFF object without requiring a cross linker.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
$env:RUSTUP_HOME = "$PWD\target\rustup"
$target = 'aarch64-pc-windows-msvc'
rustup target add $target
if ($LASTEXITCODE) { throw "Missing pinned Rust target $target" }
$obj = "$PWD\target\windows-arm64.obj"
rustc --edition 2024 --target $target --emit=obj tests/windows-arm64/abi.rs -o $obj
if ($LASTEXITCODE) { throw 'ARM64 ABI assertions or code generation failed' }
$bytes = [IO.File]::ReadAllBytes($obj)
if ([BitConverter]::ToUInt16($bytes, 0) -ne 0xaa64) { throw 'Expected an ARM64 COFF object' }
Write-Host "Verified $target ABI and ARM64 COFF generation"
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.ARM64 -property installationPath
    if ($vs) { Write-Host "ARM64 MSVC tools installed in $vs" }
    else { Write-Host 'ARM64 MSVC tools not detected' }
}
Write-Host 'Native ARM64 execution and model checking are outside this probe.'
