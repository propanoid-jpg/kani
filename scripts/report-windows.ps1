# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Suggest follow-up areas without altering any compiletest result.
param([string]$Logs = "$PSScriptRoot\..\target\windows-results")
$ErrorActionPreference = 'Stop'

function Get-FollowUp([string]$Case) {
    switch -Regex ($Case) {
        '^kani/LibC/(posix_memalign|sysconf)\.rs$' { return 'POSIX libc (stage 7)' }
        '^kani/Slice/pathbuf\.rs$' { return 'DeleteFileW (stage 5)' }
        '^cargo-kani/libc/check_create\.expected$' { return 'pthread TLS (stage 6)' }
        '^(ui/(solver-option/(bin|kissat|cadical)|solver-attribute/cadical|loop-contracts-synthesis/main_unsigned)/|cargo-kani/simple-kissat/|json-handler/live-configuration$)' {
            return 'Check SAT solver availability (stage 3)'
        }
        '^(expected/shadow/slices/slice_split/|script-based-pre/cargo_autoharness_(bounds|multichareq_searcher|slices)$)' {
            return 'Check timeout and verifier performance'
        }
        default { return 'Investigate' }
    }
}

$rows = foreach ($suite in (Import-Csv "$Logs\summary.csv")) {
    if ($suite.Status -in 'passed','all-ignored','discovered') { continue }
    $hits = @(Select-String -LiteralPath "$Logs\$($suite.Suite).out" -Encoding utf8 -Pattern '^test \[[^]]+\] (.+) \.\.\. FAILED$')
    foreach ($hit in $hits) {
        $case = $hit.Matches[0].Groups[1].Value.Replace('\','/')
        [pscustomobject]@{ Suite=$suite.Suite; Case=$case; FollowUp=(Get-FollowUp $case) }
    }
    if (!$hits.Count -or $hits.Count -ne [int]$suite.Failed -or $suite.Status -eq 'runner-error') {
        [pscustomobject]@{ Suite=$suite.Suite; Case='(suite)'; FollowUp='Inspect runner output' }
    }
}
@($rows) | Export-Csv "$Logs\failures.csv" -NoTypeInformation -Encoding utf8
$rows | Format-Table -AutoSize | Out-String -Width 200
