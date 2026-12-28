# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Requires scripts/build-windows.ps1 and Git for Windows (sh.exe).
param(
    [string]$Suite = 'kani',
    [string]$Mode = 'kani',
    [int]$Timeout = 300,
    [string[]]$Filter = @(),
    [switch]$SkipUnit
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
$env:RUSTUP_HOME = "$PWD\target\rustup"
$env:CARGO_PROFILE_DEV_DEBUG = '0'
$env:CARGO_INCREMENTAL = '0'
$env:RUSTC_BOOTSTRAP = '1'
$bundle = "$PWD\target\kani-windows"
if (!(Test-Path "$bundle/bin/kani.exe")) { throw 'Run scripts/build-windows.ps1 first' }
if (!$env:RUST_TEST_THREADS) { $env:RUST_TEST_THREADS = '6' }
if (!$SkipUnit) {
    # Standalone test verification must leave adjacent user artifacts untouched.
    $scratch = New-Item -ItemType Directory "target/standalone-$([guid]::NewGuid())"
    Copy-Item tests/kani/Options/check_tests.rs $scratch
    $sentinels = @("$scratch/check_tests.exe", "$scratch/libcheck_tests.rlib")
    Set-Content -LiteralPath $sentinels -Value 'preserve' -Encoding ascii
    & "$bundle/bin/kani.exe" "$scratch/check_tests.rs" --tests --output-format terse
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    foreach ($file in $sentinels) {
        if ((Get-Content -LiteralPath $file -Raw).Trim() -ne 'preserve') {
            throw "Standalone verification replaced $file"
        }
    }
    cargo test --locked --no-fail-fast -p cprover_bindings -p kani-compiler -p kani-driver -p kani_metadata -p compiletest -p kani-cov
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    cargo test --locked -p kani --features concrete_playback
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}
cargo build --locked -p compiletest
if ($LASTEXITCODE) { exit $LASTEXITCODE }
# Windows searches the executable directory before PATH. Keep the runner
# separate from the release proxies in target/debug.
New-Item -ItemType Directory -Force target/windows-tests | Out-Null
Copy-Item target/debug/compiletest.exe target/windows-tests
$env:Path = "$bundle/bin;$bundle/toolchain/bin;$env:Path"
& target/windows-tests/compiletest.exe --suite $Suite --mode $Mode --timeout $Timeout --no-fail-fast --force-rerun @Filter
exit $LASTEXITCODE
