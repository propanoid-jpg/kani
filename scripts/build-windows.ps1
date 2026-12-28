# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
# Run in a fresh PowerShell process. All tools stay under target.
param([switch]$Archive, [switch]$Release)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
$target = 'x86_64-pc-windows-msvc'
$env:RUSTUP_HOME = "$PWD\target\rustup"
$env:CARGO_PROFILE_DEV_DEBUG = '0'
$env:CARGO_INCREMENTAL = '0'
$channel = (Select-String '^channel = "([^"]+)"' rust-toolchain.toml).Matches[0].Groups[1].Value
$env:RUSTUP_TOOLCHAIN = "$channel-$target"
$tc = "$env:RUSTUP_HOME\toolchains\$env:RUSTUP_TOOLCHAIN"
function Confirm-ExitCode {
    if ($LASTEXITCODE -ne 0) { throw "Command failed with exit code $LASTEXITCODE" }
}

if (!(Test-Path charon/charon/Cargo.toml)) {
    git submodule update --init --depth 1 charon
    Confirm-ExitCode
}
if (!(Test-Path "$tc/bin/rustc.exe")) {
    rustup toolchain install $env:RUSTUP_TOOLCHAIN --profile minimal --component rustc-dev,rust-src,llvm-tools,rustfmt --no-self-update
    Confirm-ExitCode
}
$profile = 'debug'
$sysroot = "$PWD\target\kani"
if ($Release -or $Archive) {
    $profile = 'release'
    $sysroot = "$PWD\target\release-sysroot"
    $env:KANI_SYSROOT = $sysroot
    cargo build-dev -- --release --locked
    Confirm-ExitCode
    cargo build --release --locked -p kani-cov
} else {
    cargo build-dev -- --locked
    Confirm-ExitCode
    cargo build --locked -p kani-cov
}
Confirm-ExitCode

$msi = "$PWD\target\cbmc-6.11.0-win64.msi"
if (!(Test-Path $msi)) {
    curl.exe -fLsS https://github.com/diffblue/cbmc/releases/download/cbmc-6.11.0/cbmc-6.11.0-win64.msi -o $msi
    Confirm-ExitCode
}
if ((Get-FileHash $msi).Hash -ne '8DCB29C2E91329898ECDE5B79198DAD2F4B5EBC5CB6B7D15E892C4FE26C6EA53') {
    throw 'Unexpected CBMC MSI digest'
}
$extract = "$PWD\target\cbmc-win64"
$arguments = '/a "{0}" /qn TARGETDIR="{1}"' -f $msi, $extract
$process = Start-Process msiexec.exe -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
if ($process.ExitCode) { throw "CBMC extraction failed ($($process.ExitCode))" }
$cbmc = "$extract\cbmc\bin"

$out = "$PWD\target\kani-windows"
if ($Release) { $out = "$PWD\target\kani-windows-release" }
if ($Archive) {
    $out = "$PWD\target\package-$([guid]::NewGuid())\kani-windows"
}
foreach ($sub in 'bin','library/kani','toolchain/bin') {
    New-Item -ItemType Directory -Force "$out/$sub" | Out-Null
}
foreach ($name in 'cbmc','goto-instrument','goto-analyzer','goto-cl','goto-synthesizer') {
    Copy-Item "$cbmc/$name.exe" "$out/bin"
}
# CBMC selects its command-line dialect by executable name.
Copy-Item "$cbmc/goto-cl.exe" "$out/bin/goto-cc.exe"
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Install the MSVC x64 C++ build tools and Windows SDK' }
    & "$vs\Common7\Tools\Launch-VsDevShell.ps1" -Arch amd64 -SkipAutomaticLocation
}
# CBMC converts Windows arguments to UTF-8, but its narrow file APIs otherwise
# resolve them in the system code page. Preserve the upstream execution level.
$mt = (Get-Command mt.exe).Source
foreach ($file in 'goto-cc','goto-cl','goto-instrument','goto-analyzer','goto-synthesizer','cbmc') {
    $exe = "$out\bin\$file.exe"
    & $mt -nologo "-inputresource:$exe;#1" -out:target/cbmc-original.manifest
    Confirm-ExitCode
    & $mt -nologo -manifest target/cbmc-original.manifest scripts/cbmc-windows.manifest "-outputresource:$exe;#1"
    Confirm-ExitCode
}
& "$out/bin/goto-cl.exe" /c /Fotarget\models.obj library\kani\windows_models.c
Confirm-ExitCode
& "$out/bin/goto-cc.exe" target/models.obj --function kani_windows_link_models -o target/shim.gb
Confirm-ExitCode
& "$out/bin/goto-instrument.exe" --add-library --no-malloc-may-fail target/shim.gb "$out/library/kani/kani_lib.obj"
Confirm-ExitCode
$models = & "$out/bin/goto-instrument.exe" --show-goto-functions "$out/library/kani/kani_lib.obj"
Confirm-ExitCode
foreach ($name in 'malloc','free','calloc','memcmp','memcpy','memmove','memset') {
    if (!($models -match "^$name ")) { throw "Missing model for $name" }
}

Copy-Item "$sysroot/bin/kani-compiler.exe","target/$profile/kani-cov.exe" "$out/bin"
foreach ($name in 'kani','cargo-kani') {
    Copy-Item "$sysroot/bin/kani-driver.exe" "$out/bin/$name.exe"
}
foreach ($name in 'lib','no_core','playback') {
    Copy-Item "$sysroot/$name" $out -Recurse -Force
}
foreach ($name in 'cargo','rustc','rustdoc','rustfmt') {
    Copy-Item "$tc/bin/$name.exe" "$out/toolchain/bin"
}
Copy-Item "$tc/bin/*.dll" "$out/toolchain/bin"
# Host build scripts and proc macros need the original standard library.
$lib = "lib/rustlib/$target/lib"
New-Item -ItemType Directory -Force "$out/toolchain/$lib" | Out-Null
Get-Content "$tc/lib/rustlib/manifest-rust-std-$target" |
    Where-Object { $_ -like "file:$lib/*" -and $_ -notlike '*.pdb' } |
    ForEach-Object { Copy-Item "$tc/$($_.Substring(5))" "$out/toolchain/$lib" }
$solverZip = "$PWD\target\cvc5-Win64-x86_64-static.zip"
if (!(Test-Path $solverZip)) {
    curl.exe -fLsS https://github.com/cvc5/cvc5/releases/download/cvc5-1.5.0/cvc5-Win64-x86_64-static.zip -o $solverZip
}
if ((Get-FileHash $solverZip).Hash -ne '0a7a62acbe96f09834ff1b537594a7d459ad96db0cd722eaf85456515ad80043') {
    throw 'Unexpected cvc5 archive digest'
}
Expand-Archive -Path $solverZip -DestinationPath target/cvc5 -Force
Copy-Item target/cvc5/cvc5-Win64-x86_64-static/bin/cvc5.exe "$out/bin"
Copy-Item target/cvc5/cvc5-Win64-x86_64-static/COPYING "$out/COPYING-cvc5"
Copy-Item target/cvc5/cvc5-Win64-x86_64-static/licenses "$out/cvc5-licenses" -Recurse -Force
$z3Zip = "$PWD\target\z3-5.5.0-x64-win.zip"
if (!(Test-Path $z3Zip)) {
    curl.exe -fLsS https://github.com/Z3Prover/z3/releases/download/z3-5.5.0/z3-5.5.0-x64-win.zip -o $z3Zip
}
if ((Get-FileHash $z3Zip).Hash -ne '973a2821a7df4e4f2df78ca689f8380cad98a7a119f4449f80aa141d6001ee5a') {
    throw 'Unexpected Z3 archive digest'
}
tar.exe -xf $z3Zip -C target z3-5.5.0-x64-win/bin/z3.exe z3-5.5.0-x64-win/LICENSE.txt
Confirm-ExitCode
Copy-Item target/z3-5.5.0-x64-win/bin/z3.exe "$out/bin"
Copy-Item target/z3-5.5.0-x64-win/LICENSE.txt "$out/LICENSE-Z3.txt"
Copy-Item LICENSE-*,WINDOWS.md,WINDOWS-PLAN.md $out
$rustc = & "$tc/bin/rustc.exe" --version
Confirm-ExitCode
$revision = git rev-parse HEAD
Confirm-ExitCode
$version = (Select-String '^version = "([^"]+)"' Cargo.toml | Select-Object -First 1).Matches[0].Groups[1].Value
$env:RUSTUP_TOOLCHAIN | Set-Content "$out/rust-toolchain-version" -Encoding ascii -NoNewline
$rustc | Set-Content "$out/rustc-version" -Encoding ascii -NoNewline
[ordered]@{
    kani = $version
    revision = $revision
    profile = $profile
    target = $target
    toolchain = $env:RUSTUP_TOOLCHAIN
    rustc = $rustc
    cbmc = '6.11.0'
    cvc5 = '1.5.0'
    z3 = '5.5.0'
} | ConvertTo-Json | Set-Content "$out/build-info.json" -Encoding ascii
curl.exe -fLsS https://raw.githubusercontent.com/diffblue/cbmc/cbmc-6.11.0/LICENSE -o "$out/LICENSE-CBMC"
Confirm-ExitCode
New-Item -ItemType Directory -Force "$out/toolchain/doc" | Out-Null
Copy-Item "$tc/share/doc/rust" "$out/toolchain/doc" -Recurse -Force
Write-Host "Windows binaries are ready in $out\bin"
if ($Archive) {
    tar.exe -a -cf target/kani-windows-x64.zip -C (Split-Path $out) kani-windows
    Confirm-ExitCode
    $hash = (Get-FileHash target/kani-windows-x64.zip).Hash.ToLowerInvariant()
    "$hash  kani-windows-x64.zip" | Set-Content target/kani-windows-x64.zip.sha256 -Encoding ascii
    Write-Host "SHA256 $hash"
}
