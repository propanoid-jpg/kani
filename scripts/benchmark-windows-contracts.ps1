# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
param(
    [string]$Bundle = "$PSScriptRoot/../target/kani-windows",
    [ValidateRange(1,3600)][int]$Timeout = 180,
    [ValidateRange(1,20)][int]$Runs = 1
)
$ErrorActionPreference = 'Stop'
$kani = (Resolve-Path "$Bundle/bin/kani.exe").Path
$root = Split-Path $PSScriptRoot
$bench = New-Item -ItemType Directory "$root/target/contracts-$([guid]::NewGuid())"
Copy-Item "$root/tests/script-based-pre/only_instrument/contracts.rs" $bench
Copy-Item "$root/tests/kani/FunctionContracts/modify_slice_elem.rs" $bench
Write-Host "Benchmark logs in $bench"
Push-Location $bench
try {
    $results = @()
    foreach ($run in 1..$Runs) {
        foreach ($bits in 12,16) {
            foreach ($case in 'check_increment','check_increment_and_reset','verify::check_modify_slice') {
                $source = if ($case.StartsWith('verify::')) { 'modify_slice_elem.rs' } else { 'contracts.rs' }
                $log = "$run-$bits-$case.log".Replace('::','-')
                $timer = [Diagnostics.Stopwatch]::StartNew()
                $ErrorActionPreference = 'Continue'
                & $kani $source -Zfunction-contracts -Zunstable-options --solver cadical `
                    --harness $case --exact --harness-timeout "${Timeout}s" --cbmc-args --object-bits $bits *> $log
                $code = $LASTEXITCODE
                $ErrorActionPreference = 'Stop'
                $text = Get-Content $log -Raw
                $status = 'error'
                if ($text -match 'TIMEOUT|timed out') { $status = 'timeout' }
                elseif ($case -ne 'check_increment_and_reset' -and !$code -and $text -match 'VERIFICATION:- SUCCESSFUL') { $status = 'proved' }
                elseif ($case -eq 'check_increment_and_reset' -and $code -eq 1 -and $text -match 'Failed Checks:.*assign') { $status = 'counterexample' }
                if ($text -notmatch "Running with $bits object bits" -or $text -notmatch 'Solving with CaDiCaL') {
                    if ($status -ne 'timeout') { $status = 'error' }
                }
                $results += [pscustomobject]@{
                    Run=$run; Bits=$bits; Case=$case; Status=$status; Seconds=[math]::Round($timer.Elapsed.TotalSeconds,2)
                }
                $results | Export-Csv results.csv -NoTypeInformation
                Write-Host "$bits $case $status ($($results[-1].Seconds)s)"
            }
        }
    }
    if ($results.Status -contains 'error' -or $results.Status -contains 'timeout') { exit 1 }
} finally {
    Pop-Location
}
