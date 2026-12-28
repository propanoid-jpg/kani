# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Run in a fresh source directory. Keep downloaded archives between builds.
param([Parameter(Mandatory)][string]$Downloads)
$ErrorActionPreference = 'Stop'
function Expand-Source($Name, $Url, $Digest, [string[]]$Options = @()) {
    $file = Join-Path $Downloads $Name
    if (!(Test-Path -LiteralPath $file)) {
        curl.exe -fsSL --retry 3 $Url -o "$file.part"
        if ($LASTEXITCODE) { throw "Download failed for $Name" }
        Move-Item -LiteralPath "$file.part" -Destination $file
    }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $Digest) {
        throw "Unexpected digest for $file"
    }
    tar.exe -xf $file @Options
    if ($LASTEXITCODE) { throw "Cannot extract $Name" }
}

# The regression tree has Unix-specific files. Only the native tools are built.
Expand-Source cbmc-6.11.0.tar.gz https://codeload.github.com/diffblue/cbmc/tar.gz/refs/tags/cbmc-6.11.0 `
    217e5ed631bbd4b39659fde37a603482003605abd4cb2586b09c2da344d925db @('--exclude','*/regression/*','--exclude','*/jbmc/*','--exclude','*/doc/*')
Expand-Source minisat-2.2.1.tar.gz https://deb.debian.org/debian/pool/main/m/minisat2/minisat2_2.2.1.orig.tar.gz `
    e54afa3c192c1753bc8075c0c7e126d5c495d9066e3f90a2588091149ac9ca40
# src/configure is a symlink to the Unix configure script.
Expand-Source cadical-3.0.0.tar.gz https://codeload.github.com/arminbiere/cadical/tar.gz/refs/tags/rel-3.0.0 `
    282b1c9422fde8631cb721b86450ae94df4e8de0545c17a69a301aaa4bf92fcf @('--exclude','*/src/configure')
New-Item -ItemType Directory flex | Out-Null
Expand-Source winflexbison-2.5.26.zip https://github.com/lexxmark/winflexbison/releases/download/v2.5.26/win_flex_bison-2.5.26.zip `
    d6b348e63ef2a1101298ace92f70db4ce917af9ac85afd4e822bea9aa7f9e18a @('-C','flex')

$gitDir = Split-Path (Get-Command git.exe).Source
$patch = (Resolve-Path "$gitDir/../usr/bin/patch.exe").Path
function Apply-Patch($Directory, $File) {
    & $patch --batch --fuzz=0 -p1 -d $Directory -i (Resolve-Path $File).Path
    if ($LASTEXITCODE) { throw "Cannot apply $File" }
}
$cbmc = 'cbmc-cbmc-6.11.0'
$cadical = 'cadical-rel-3.0.0'
Apply-Patch $cbmc "$PSScriptRoot/cbmc.patch"
Apply-Patch minisat2-2.2.1 "$cbmc/scripts/minisat-2.2.1-patch"
Apply-Patch $cadical "$PSScriptRoot/cadical.patch"
Copy-Item "$cbmc/scripts/minisat2_CMakeLists.txt" minisat2-2.2.1/CMakeLists.txt
Copy-Item "$cbmc/scripts/cadical_CMakeLists.txt" "$cadical/CMakeLists.txt"
Copy-Item "$PSScriptRoot/compat.h","$PSScriptRoot/unistd.h" $cadical
Get-Content "$PSScriptRoot/msvc.cmake" | Add-Content "$cadical/CMakeLists.txt" -Encoding ascii
