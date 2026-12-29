# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Run in a fresh PowerShell process with an extracted Windows x64 package.
param([Parameter(Mandatory)][string]$Install)
$ErrorActionPreference = 'Stop'
$bin = Join-Path (Resolve-Path -LiteralPath $Install).Path 'bin'
$root = New-Item -ItemType Directory (Join-Path $env:TEMP "kani portable $([guid]::NewGuid())")
Push-Location -LiteralPath $root.FullName
try {
    $env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
    $env:CARGO_HOME = "$root\cargo"
    $env:RUSTUP_HOME = "$root\rustup"
    $env:CARGO_NET_OFFLINE = 'true'
    foreach ($key in 'RUSTUP_TOOLCHAIN','RUSTC','RUSTFLAGS','RUSTC_BOOTSTRAP','CARGO_ENCODED_RUSTFLAGS','CARGO_TARGET_DIR','KANI_HOME','RUSTC_WRAPPER','RUSTC_WORKSPACE_WRAPPER','CARGO','INCLUDE','LIB','LIBPATH') {
        [Environment]::SetEnvironmentVariable($key, $null, 'Process')
    }
    # The driver can discover Visual Studio even with a system-only PATH.
    # Make accidental C preprocessing and native linking fail on build hosts.
    $env:CL = '/FIkani_missing_portable_guard.h'
    $env:LINK = '/DEFAULTLIB:kani_missing_portable_guard.lib'
    @'
[package]
name = "portable_check"
version = "0.1.0"
edition = "2024"

[lib]
path = "proof.rs"
'@ | Set-Content Cargo.toml -Encoding ascii
    @'
#[kani::proof]
fn widen() { assert!(u16::from(kani::any::<u8>()) < 256); }
#[kani::proof]
fn round_trip() {
    let x = kani::any::<u8>();
    assert_eq!(u16::from(x) as u8, x);
}
'@ | Set-Content proof.rs -Encoding ascii
    foreach ($tool in 'kani','cargo-kani') {
        [string[]]$arguments = if ($tool -eq 'kani') { 'proof.rs' } else { 'kani','--lib' }
        $output = & "$bin\$tool.exe" @arguments --jobs 2 --output-format terse
        $output | Write-Host
        if ($LASTEXITCODE -or !($output -match 'Complete - 2 successfully verified harnesses, 0 failures, 2 total')) {
            throw "Portable check failed for $tool"
        }
    }
} finally {
    Pop-Location
    Remove-Item -LiteralPath $root.FullName -Recurse -Force
}
