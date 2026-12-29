# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Run this in a fresh PowerShell process. Do not rely on the developer PATH.
param(
    [string]$Archive = "$PSScriptRoot\..\target\kani-windows-x64.zip",
    [string]$Revision = (git rev-parse HEAD)
)
$ErrorActionPreference = 'Stop'
$Archive = (Resolve-Path -LiteralPath $Archive).Path
$digest = (Get-FileHash -LiteralPath $Archive).Hash
$record = Get-Content -Raw -LiteralPath "$Archive.sha256"
if ($record.Trim() -ne "$digest  kani-windows-x64.zip") { throw 'Archive checksum mismatch' }
$root = Join-Path $env:TEMP ("kani check " + [char]0x0416 + " " + [guid]::NewGuid())
New-Item -ItemType Directory -Path $root | Out-Null
Write-Host "Testing $Archive in $root"
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::ExtractToDirectory($Archive, $root)
$install = "$root\kani-windows"
$bin = "$install\bin"
foreach ($dir in $bin,"$install/toolchain/bin") {
    foreach ($dll in 'vcruntime140.dll','vcruntime140_1.dll','msvcp140.dll') {
        if (!(Test-Path "$dir/$dll")) { throw "Missing app-local runtime $dir/$dll" }
    }
}
$info = Get-Content "$install\build-info.json" -Raw | ConvertFrom-Json
if ($info.profile -ne 'release' -or $info.target -ne 'x86_64-pc-windows-msvc' -or $info.revision -ne $Revision) {
    throw "Unexpected build metadata $info"
}
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\test-windows-portable.ps1" -Install $install
if ($LASTEXITCODE) { throw 'Portable proof checks failed' }
# Windows PowerShell 5.1 cannot create paths past MAX_PATH. Use Python for
# fixture setup and cleanup only. It will not be on the verifier's PATH.
$python = (Get-Command python.exe).Source
$long = "$root\" + ('a' * 100) + '\' + ('b' * 100) + '\abi.rs'
if ($long.Length -le 260) { throw 'Long path fixture too short' }
& $python -c 'import pathlib, shutil, sys; p = pathlib.Path(sys.argv[1]); p.parent.mkdir(parents=True); shutil.copyfile(sys.argv[2], p)' $long "$PSScriptRoot\..\tests\windows\abi.rs"
if ($LASTEXITCODE) { throw 'Cannot create long path fixture' }
$env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
$env:RUSTUP_HOME = "$root\rustup"
$env:CARGO_HOME = "$root\cargo"
$env:CARGO_NET_OFFLINE = 'true'
foreach ($key in 'RUSTUP_TOOLCHAIN','RUSTC','RUSTFLAGS','RUSTC_BOOTSTRAP','CARGO_ENCODED_RUSTFLAGS','CARGO_TARGET_DIR','KANI_HOME','RUSTC_WRAPPER','RUSTC_WORKSPACE_WRAPPER','CARGO') {
    [Environment]::SetEnvironmentVariable($key, $null, 'Process')
}
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
function Test-Invocation([string]$Tool, [string[]]$Arguments, [int]$Code, [string]$Pattern) {
    Write-Host "Checking $Tool $Arguments"
    $ErrorActionPreference = 'Continue'
    $messages = & "$bin\$Tool.exe" @Arguments 2>&1
    $actual = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $output = ($messages | ForEach-Object { "$_" }) -join [Environment]::NewLine
    if ($actual -ne $Code -or $output -notmatch $Pattern -or $output -match 'Failed to rustfmt|internal compiler error') {
        throw "$Tool exit $actual, expected $Code and $Pattern. Output $output"
    }
}
$repo = Split-Path $PSScriptRoot
Set-Location $root
Test-Invocation kani @($long,'--output-format','terse') 0 'Complete - 1 successfully verified harnesses'
foreach ($case in 'abi','heap') {
    Copy-Item "$repo\tests\windows\$case.rs" .
    Test-Invocation kani @("$case.rs",'--output-format','terse') 0 'Complete - [12] successfully verified harnesses, 0 failures'
}
# Also require the failure branches to be reachable in the shipped models.
foreach ($case in 'process_heap','handles','last_error') {
    Copy-Item "$repo\tests\windows\$case.rs" .
}
Test-Invocation kani @('process_heap.rs','--harness','resize_process_block') 0 '3 of 3 cover properties satisfied'
Test-Invocation kani @('process_heap.rs','--harness','private_heap_lifetime') 0 '1 of 1 cover properties satisfied'
Test-Invocation kani @('handles.rs','--harness','duplicate_and_drop') 0 '2 of 2 cover properties satisfied'
Test-Invocation kani @('handles.rs','--harness','close_source_on_failure_too') 0 '1 of 1 cover properties satisfied'
Test-Invocation kani @('last_error.rs','--output-format','terse') 0 'Complete - 1 successfully verified harnesses'
Copy-Item "$repo\tests\kani\Slice\pathbuf.rs" .
Test-Invocation kani @('pathbuf.rs','--output-format','terse') 0 'Complete - 1 successfully verified harnesses'
Copy-Item "$repo\tests\windows\files.rs" .
Test-Invocation kani @('files.rs','--harness','duplicated_cursor') 0 '1 of 1 cover properties satisfied'
foreach ($case in 'events','tls','locks') {
    Copy-Item "$repo\tests\windows\$case.rs" .
}
Test-Invocation kani @('events.rs','--harness','event_transitions') 0 '2 of 2 cover properties satisfied'
Test-Invocation kani @('tls.rs') 0 '2 of 2 cover properties satisfied'
Test-Invocation kani @('locks.rs','--jobs','2','--output-format','terse') 0 'Complete - 3 successfully verified harnesses, 0 failures, 3 total'
if ($info.llbc) {
    Copy-Item "$repo/tests/llbc/basic0/test.rs" .
    Test-Invocation kani @('test.rs','-Zlean','--print-llbc') 0 'pub fn is_zero'
    if (!(Get-ChildItem -Filter 'test*.llbc' | Where-Object Length)) { throw 'No LLBC artifact' }
}
# Fail any attempt to preprocess a missing math model at proof time.
Copy-Item "$repo\tests\windows\math.rs" .
$savedCl = $env:CL
try {
    $env:CL = '/FIkani_missing_model_guard.h'
    Test-Invocation kani @('math.rs','-Zunstable-options','--harness-timeout','60s') 0 'Solving with CaDiCaL 3\.0\.0[\s\S]*VERIFICATION:- SUCCESSFUL'
} finally {
    $env:CL = $savedCl
}
Copy-Item "$repo\tests\coverage\assert_eq\test.rs" ./coverage.rs
Test-Invocation kani @('coverage.rs','--coverage','-Zsource-coverage') 0 'VERIFICATION:- SUCCESSFUL'
$map = Get-ChildItem -Recurse -Filter '*_kanimap.json' | Select-Object -First 1
$raw = Get-ChildItem -Recurse -Filter '*_kaniraw.json' | Select-Object -First 1
if (!$map -or !$raw) { throw 'Missing coverage results' }
Test-Invocation kani-cov @('merge',$raw.FullName,'--output','profile.json') 0 '.*'
Test-Invocation kani-cov @('report',$map.FullName,'--profile','profile.json') 0 '\|\s*1\|\s*fn main'
@"
#[kani::proof]
fn counterexample() {
    let x: u8 = kani::any();
    assert!(x != 42);
}
"@ | Set-Content proof.rs -Encoding ascii
Test-Invocation kissat @('--version') 0 '^4\.0\.1'
foreach ($solver in 'minisat','cadical','kissat') {
    $name = @{ minisat='MiniSAT'; cadical='CaDiCaL'; kissat='External SAT solver' }[$solver]
    $prefix = "Solving with $name[\s\S]*"
    Test-Invocation kani @('heap.rs','--harness','heap_round_trip','--solver',$solver,'-Zexport-json','--export-json',"$solver.json") 0 ($prefix + 'VERIFICATION:- SUCCESSFUL')
    $report = Get-Content "$solver.json" -Raw | ConvertFrom-Json
    if ($report.harnesses.Count -ne 1 -or $report.harnesses[0].resolved_solver -ne $solver) {
        throw "Incorrect solver reported for $solver"
    }
    Test-Invocation kani @('proof.rs','--solver',$solver) 1 ($prefix + 'assertion failed: x != 42')
}
# Exercise real SARIF locations, including URI escaping for editor navigation.
$sourceDir = 'source #' + [char]0x0416
New-Item -ItemType Directory $sourceDir | Out-Null
Copy-Item proof.rs "$sourceDir/proof.rs"
Test-Invocation kani @("$sourceDir/proof.rs",'--sarif','result.sarif') 1 'assertion failed: x != 42'
$sarif = Get-Content result.sarif -Raw -Encoding utf8 | ConvertFrom-Json
$locations = $sarif.runs[0].results.locations.physicalLocation
if (!($locations | Where-Object {
    $_.artifactLocation.uri -ceq 'source%20%23%D0%96/proof.rs' -and $_.region.startLine -eq 4
})) { throw 'Expected an encoded, source-relative SARIF location' }
$before = Get-Content proof.rs -Raw
Test-Invocation kani @('proof.rs','-Zconcrete-playback','--concrete-playback','inplace') 1 'assertion failed: x != 42'
$after = Get-Content proof.rs -Raw
if (!$after.StartsWith($before) -or $after -notmatch 'kani_concrete_playback_counterexample_' -or $after -notmatch 'vec!\[42\]') {
    throw 'Playback modified the original text or failed to recover 42'
}
Test-Invocation kani @('playback','-Zconcrete-playback','proof.rs') 1 'test result: FAILED. 0 passed; 1 failed'
New-Item -ItemType Directory src | Out-Null
@"
[package]
name = "zip_check"
version = "0.1.0"
edition = "2024"
"@ | Set-Content Cargo.toml -Encoding ascii
@"
[workspace]
members = ["helper"]

[dependencies]
helper = { path = "helper" }
"@ | Add-Content Cargo.toml -Encoding ascii
New-Item -ItemType Directory helper/src | Out-Null
@"
[package]
name = "helper"
version = "0.1.0"
edition = "2024"
"@ | Set-Content helper/Cargo.toml -Encoding ascii
'pub fn widen(x: u8) -> u16 { u16::from(x) }' | Set-Content helper/src/lib.rs -Encoding ascii
'fn main() { println!("cargo:rustc-env=KANI_BUILD_PROBE=ok"); }' | Set-Content build.rs -Encoding ascii
@"
const _: &str = env!("KANI_BUILD_PROBE");
pub fn bounded(x: u8) -> u16 { helper::widen(x) + 1 }
#[cfg(kani)]
#[kani::proof]
fn check_bounds() { assert!(bounded(kani::any()) <= 256); }
"@ | Set-Content src/lib.rs -Encoding ascii
Test-Invocation cargo-kani @('kani','--lib') 0 'Complete - 1 successfully verified harnesses'
Test-Invocation cargo-kani @('list','--format','json') 0 'Wrote list results'
if ((Get-Content target/kani/kani-list.json -Raw) -notmatch 'check_bounds') { throw 'Missing harness in list output' }
Test-Invocation cargo-kani @('autoharness','-Zautoharness','--include-pattern','bounded','--output-format','regular') 0 'VERIFICATION:- SUCCESSFUL'
Set-Location $repo
if ((Split-Path (Resolve-Path -LiteralPath $root).Path) -ne (Resolve-Path $env:TEMP).Path) {
    throw 'Unexpected temporary installation path'
}
& $python -c 'import shutil, sys; shutil.rmtree(sys.argv[1])' $root
if ($LASTEXITCODE) { throw 'Cannot remove temporary installation' }
Write-Host "Verified Windows release $Revision ($digest)"
