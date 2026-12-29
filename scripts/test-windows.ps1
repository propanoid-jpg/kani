# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Requires scripts/build-windows.ps1 and Git for Windows (sh.exe).
param(
    [string]$Suite = 'kani',
    [string]$Mode,
    [switch]$All,
    [switch]$Inventory,
    [ValidateRange(1, 2147483647)][int]$Timeout = 2400,
    [string[]]$Filter = @(),
    [string]$Bundle = "$PSScriptRoot\..\target\kani-windows",
    [switch]$SkipUnit
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
$env:RUSTUP_HOME = "$PWD\target\rustup"
$env:CARGO_PROFILE_DEV_DEBUG = '0'
$env:CARGO_INCREMENTAL = '0'
$env:RUSTC_BOOTSTRAP = '1'
$bundle = (Resolve-Path -LiteralPath $Bundle).Path
if (!(Test-Path "$bundle/bin/kani.exe")) { throw 'Run scripts/build-windows.ps1 first' }
if (!$env:RUST_TEST_THREADS) { $env:RUST_TEST_THREADS = '6' }
# Follow the suite/mode pairs in the upstream regression script.
$matrix = [ordered]@{ windows = 'kani' }
$block = [regex]::Match((Get-Content scripts/kani-regression.sh -Raw), '(?ms)^TESTS=\((.*?)^\)')
if (!$block.Success) { throw 'Missing upstream regression matrix' }
foreach ($line in $block.Groups[1].Value.Split([char]10)) {
    if ($line -match '^\s*(#.*)?$') { continue }
    if ($line -notmatch '^\s*"([\w-]+) ([\w-]+)"\s*$') { throw "Unexpected suite entry $line" }
    $matrix.Add($Matches[1], $Matches[2])
}
$llbc = (Test-Path "$bundle/build-info.json") -and (Get-Content "$bundle/build-info.json" -Raw | ConvertFrom-Json).llbc
if ($llbc) {
    $matrix.Add('llbc', 'expected')
    $matrix.Add('llbc-cargo', 'cargo-kani')
}
if ($matrix.Count -lt 2) { throw 'Empty upstream regression matrix' }
if ($Inventory -and $Filter) { throw 'Inventory lists whole suites, without filters' }
if ($All -and ($Filter -or $Mode -or $PSBoundParameters.ContainsKey('Suite'))) {
    throw '-All cannot be combined with -Suite, -Mode or -Filter'
}
if (!$All) {
    if ($Suite -notmatch '^[\w-]+$') { throw 'Invalid suite name' }
    if (!$Mode) { $Mode = $matrix[$Suite] }
    if (!$Mode) { throw "Supply -Mode for custom suite $Suite" }
    $matrix = [ordered]@{ $Suite = $Mode }
}

$env:KANI_FAIL_ON_UNEXPECTED_DESCRIPTION = 'true'
$runner = "$PWD\target\windows-tests"
New-Item -ItemType Directory -Force $runner | Out-Null
if (!$Inventory -and (!$SkipUnit -or $matrix.Values -contains 'exec' -or $matrix.Values -contains 'expected')) {
    if (!$env:KANI_TEST_BASH) {
        $gitDir = Split-Path (Get-Command git.exe).Source
        $env:KANI_TEST_BASH = (Resolve-Path "$gitDir\..\bin\bash.exe").Path
    }
    $env:Path = "$(Split-Path $env:KANI_TEST_BASH);$env:Path"
}
if (!$SkipUnit -and !$Inventory) {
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
    $savedFlags = $env:RUSTFLAGS
    try {
        $env:RUSTFLAGS = '--cfg=kani_sysroot'
        cargo test --locked -p kani_macros --features syn/extra-traits --lib
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
    } finally {
        $env:RUSTFLAGS = $savedFlags
    }
}
cargo build --locked -p compiletest -p kani-cov
if ($LASTEXITCODE) { exit $LASTEXITCODE }
# Keep the runner separate from the release proxies in target/debug.
Copy-Item target/debug/compiletest.exe,target/debug/kani-cov.exe $runner
$env:KANI_TEST_BUNDLE = $bundle
$env:Path = "$runner;$bundle/bin;$bundle/toolchain/bin;$env:Path"
if (!$Inventory -and $matrix.Values -contains 'exec') {
    # Scripts that copy the Rust library need the development toolchain's
    # sources. The verifier itself still resolves its private tools at startup.
    $rustc = rustup which rustc
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    $env:Path = "$(Split-Path $rustc);$env:Path"
    # Git Bash fixtures call python3. Avoid the Windows Store alias.
    python -c "import sys; assert sys.version_info.major == 3"
    if ($LASTEXITCODE) { throw 'Python 3 is required for shell fixtures' }
    [IO.File]::WriteAllText("$runner\python3", "#!/bin/sh`n" + 'exec python "$@"' + "`n")
}

$logs = if ($Inventory) { "$PWD\target\windows-inventory" } else { "$PWD\target\windows-results" }
New-Item -ItemType Directory -Force $logs | Out-Null
$results = @()
foreach ($entry in $matrix.GetEnumerator()) {
    $name = $entry.Key
    $options = @('--suite', $name, '--mode', $entry.Value, '--force-rerun')
    if ($name -in 'llbc','llbc-cargo') { $options += '--require-success' }
    if ($Inventory) { $options += '--dry-run' }
    else { $options += @('--timeout', $Timeout, '--no-fail-fast') }
    Write-Host "Running $name ($($entry.Value))"
    $out = "$logs\$name.out"
    $err = "$logs\$name.err"
    $timer = [Diagnostics.Stopwatch]::StartNew()
    # Windows PowerShell promotes redirected stderr to terminating errors.
    # Keep each child isolated so the next suite runs even after a failure.
    $arguments = @($options + $Filter | ForEach-Object {
        if ($_ -match '"') { throw 'Quotes are not supported in test filters' }
        '"' + ($_ -replace '(\\+)$', '$1$1') + '"'
    })
    $savedPath = $env:Path
    try {
        # The SMT error fixture invokes false.exe from Git for Windows.
        # Keep Unix tools such as link.exe out of Cargo and MSVC builds.
        if (!$Inventory -and $entry.Value -eq 'expected') {
            $gitTools = Join-Path (Split-Path $env:KANI_TEST_BASH) '..\usr\bin'
            $env:Path += ";$gitTools"
        }
        $process = Start-Process -FilePath "$runner\compiletest.exe" -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    } finally {
        $env:Path = $savedPath
    }
    $code = $process.ExitCode
    $text = Get-Content -LiteralPath $out -Raw -Encoding utf8
    $timeouts = @(Select-String -LiteralPath $err -Pattern '^compiletest timeout:').Count
    $status = 'runner-error'
    $passed = $failed = $ignored = $count = 0
    if ($Inventory -and $text -match 'Number of Tests: (\d+)') {
        $count = [int]$Matches[1]
        $ignored = [regex]::Matches($text, '(?m)\.\.\. ignore\r?$').Count
        if (!$code -and $count) { $status = 'discovered' }
    # Failed fixtures can print their own test summary before compiletest's.
    } elseif (!$Inventory -and $text -match '(?m)^test result: (?:ok|FAILED)\. (\d+) passed; (\d+) failed; (\d+) ignored;[^\r\n]*\s*\z') {
        $passed = [int]$Matches[1]
        $failed = [int]$Matches[2]
        $ignored = [int]$Matches[3]
        $count = $passed + $failed + $ignored
        if ($timeouts) { $status = 'timeout' }
        elseif ($failed) { $status = 'failed' }
        elseif (!$code -and $passed) { $status = 'passed' }
        elseif (!$code -and $ignored) { $status = 'all-ignored' }
    }
    $results += [pscustomobject]@{
        Suite=$name; Mode=$entry.Value; Status=$status; Total=$count; Passed=$passed
        Failed=$failed; Ignored=$ignored; Timeouts=$timeouts; ExitCode=$code
        Seconds=[math]::Round($timer.Elapsed.TotalSeconds, 1)
    }
    $results | Export-Csv "$logs\summary.csv" -NoTypeInformation -Encoding utf8
    Write-Host "$name $status ($count tests, $failed failures, $timeouts timeouts)"
    if ($status -notin 'passed','discovered') {
        Get-Content $out -Tail 12 -Encoding utf8
        Get-Content $err -Tail 5 -Encoding utf8
    }
}
if (!$Inventory -and !$Filter -and $matrix.Contains('windows')) {
    & "$PSScriptRoot/test-windows-negative.ps1" -Bundle $bundle
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}
# Both upstream firecracker fixtures are explicitly marked ignore. Keep
# that visible without treating it as either a proof or a runner failure.
foreach ($result in $results) {
    if ($All -and $result.Suite -eq 'firecracker' -and $result.Status -eq 'all-ignored') { continue }
    if ($result.Status -notin 'passed','discovered') { exit 1 }
}
exit 0
