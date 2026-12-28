# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Build the native CBMC tools independently of Rust and Kani.
param([ValidateRange(1,64)][int]$Jobs = [Math]::Min(12, [Environment]::ProcessorCount))
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
$inputs = "$PSScriptRoot/windows-cbmc"
$dest = "$PWD/target/cbmc-msvc"
$downloads = New-Item -ItemType Directory -Force "$PWD/target/cbmc-downloads"
$tools = @('cbmc.exe','goto-cl.exe','goto-analyzer.exe','goto-instrument.exe','goto-synthesizer.exe')
$files = $tools + @('LICENSE-CBMC','LICENSE-CaDiCaL','LICENSE-MiniSAT')
$recipe = (@($PSCommandPath) + @(Get-ChildItem $inputs -File | Sort-Object Name | ForEach-Object FullName) |
    ForEach-Object { (Get-FileHash -LiteralPath $_).Hash }) -join '-'
if ((Test-Path "$dest/recipe") -and (Get-Content "$dest/recipe") -eq $recipe -and
    !($files | Where-Object { !(Test-Path "$dest/$_") })) {
    Write-Host 'Reusing native CBMC with MiniSAT and CaDiCaL'
    return
}
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Install the MSVC x64 C++ build tools and Windows SDK' }
    & "$vs\Common7\Tools\Launch-VsDevShell.ps1" -Arch amd64 -SkipAutomaticLocation
}
$work = New-Item -ItemType Directory ("target/cb-" + [guid]::NewGuid().ToString('N').Substring(0,8))
Push-Location $work
try {
    & "$inputs/prepare.ps1" $downloads.FullName
    $env:Path = "$PWD\flex;$env:Path"
    cmake -S cbmc-cbmc-6.11.0 -B build -G Ninja -DCMAKE_BUILD_TYPE=Release `
        '-Dsat_impl=minisat2;cadical' -DWITH_JBMC=OFF -Denable_cbmc_tests=OFF
    if ($LASTEXITCODE) { throw 'Cannot configure CBMC' }
    cmake --build build --parallel $Jobs --target cbmc goto-cc goto-instrument goto-analyzer goto-synthesizer
    if ($LASTEXITCODE) { throw 'Cannot build CBMC' }
    New-Item -ItemType Directory -Force $dest | Out-Null
    foreach ($tool in $tools) { Copy-Item "build/bin/$tool" $dest -Force }
    Copy-Item cbmc-cbmc-6.11.0/LICENSE "$dest/LICENSE-CBMC"
    Copy-Item cadical-rel-3.0.0/LICENSE "$dest/LICENSE-CaDiCaL"
    Copy-Item minisat2-2.2.1/LICENSE "$dest/LICENSE-MiniSAT"
    $recipe | Set-Content "$dest/recipe" -Encoding ascii
} finally {
    Pop-Location
}
