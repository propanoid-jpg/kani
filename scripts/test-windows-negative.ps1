# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# A compiler or solver error must never count as the expected counterexample.
param([string]$Bundle = "$PSScriptRoot/../target/kani-windows")
$ErrorActionPreference = 'Stop'
$kani = (Resolve-Path "$Bundle/bin/kani.exe").Path
$repo = Split-Path $PSScriptRoot
$dir = New-Item -ItemType Directory "$repo/target/windows-results/negative-$([guid]::NewGuid())"
Copy-Item "$repo/tests/windows-negative/misuse.rs" $dir
$freed = 'dereference failure: deallocated dynamic object'
$expected = @{
    recursive_srw = 'exclusive SRW acquisition would block'
    wrong_release = 'SRW lock is not shared'
    delete_busy_section = 'cannot delete a held critical section'
    stale_tls_key = 'Win32 expected a live TLS key'
    wait_on_self = 'infinite wait requires another thread'
    stale_file_write = '"write through closed file was rejected"'
    incompatible_delete = '"exclusive file blocked deletion"'
    oversized_file = 'Win32 file byte model bound exceeded'
    double_free = 'Win32 expected a live heap block at its base address'
    wrong_heap = 'Win32 heap block belongs to another heap'
    destroyed_heap = 'Win32 expected a live private heap'
    released_by_destroy = $freed
    out_of_bounds = 'dereference failure: pointer outside object bounds'
    use_after_free = $freed
    stale_after_resize = $freed
    double_close = 'CloseHandle called on an already closed handle'
    close_borrowed_heap = 'CloseHandle requires an owned Win32 handle'
    stale_handle = '"stale handle was rejected"'
}
Push-Location $dir
try {
    $ErrorActionPreference = 'Continue'
    & $kani misuse.rs -Zexport-json --export-json misuse.json --output-format terse *> misuse.log
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 1 -or !(Test-Path misuse.json)) { throw "Unexpected result ($code) in $dir" }
    $report = Get-Content misuse.json -Raw -Encoding utf8 | ConvertFrom-Json
    if ($report.run_state -ne 'COMPLETE' -or $report.harnesses.Count -ne $expected.Count) {
        throw "Incomplete negative control run in $dir"
    }
    foreach ($h in $report.harnesses) {
        if (!$expected.ContainsKey($h.name) -or $h.outcome.kind -ne 'COMPLETED' -or
            $h.outcome.verdict -ne 'FAILURE' -or $h.failed_properties.Count -ne 1 -or
            $h.failed_properties[0].description -cne $expected[$h.name]) {
            throw "Unexpected result for $($h.name) in $dir"
        }
        $expected.Remove($h.name)
    }
    Write-Host "Confirmed $($report.harnesses.Count) Windows counterexamples in $dir"
} finally {
    Pop-Location
}
exit 0
