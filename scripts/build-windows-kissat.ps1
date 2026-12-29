# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
$inputs = "$PSScriptRoot/windows-kissat"
$dest = New-Item -ItemType Directory -Force target/kissat-msvc
$archive = "$dest/kissat-4.0.1.tar.gz"
if (!(Test-Path $archive)) {
    curl.exe -fsSL --retry 3 https://codeload.github.com/arminbiere/kissat/tar.gz/refs/tags/rel-4.0.1 -o $archive
    if ($LASTEXITCODE) { throw 'Kissat download failed' }
}
if ((Get-FileHash $archive).Hash -ne '4B41EDF12FFA5F8E8B1986E5AD3E0BEDB4D34B0ED3ECC7C13362BC7BA0ABA66B') {
    throw 'Unexpected Kissat archive digest'
}
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Install the MSVC x64 C++ build tools and Windows SDK' }
    & "$vs\Common7\Tools\Launch-VsDevShell.ps1" -Arch amd64 -SkipAutomaticLocation
}
$gitDir = Split-Path (Get-Command git.exe).Source
$patch = (Resolve-Path "$gitDir/../usr/bin/patch.exe").Path
Push-Location $dest
try {
    tar.exe -xf $archive --exclude '*/test/*' --exclude '*/src/configure'
    if ($LASTEXITCODE) { throw 'Cannot extract Kissat' }
    Set-Location kissat-rel-4.0.1
    & $patch --batch --fuzz=0 -p1 -i "$inputs/windows.patch"
    if ($LASTEXITCODE) { throw 'Cannot patch Kissat' }
    New-Item -ItemType Directory -Force msvc | Out-Null
    Copy-Item "$inputs/*.h" msvc
    Copy-Item "$inputs/windows.c","$inputs/CMakeLists.txt" .
    cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
    if ($LASTEXITCODE) { throw 'Cannot configure Kissat' }
    cmake --build build --parallel 6
    if ($LASTEXITCODE) { throw 'Cannot compile Kissat' }
    Copy-Item build/kissat.exe $dest
    Copy-Item LICENSE "$dest/LICENSE-Kissat"
} finally {
    Pop-Location
}
