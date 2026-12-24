#Requires -Version 7.4
param(
    [ValidateSet('all', 'build', 'package')]
    [string]$Target = 'all'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$PSNativeCommandUseErrorActionPreference = $true

$repository = Split-Path -Parent $PSScriptRoot
$cache = Join-Path $repository '.build/windows'
$depot = Join-Path $cache 'depot_tools'
$source = Join-Path $cache 'angle'
$out = 'out/windows-x64'
$gnArgs = Join-Path $repository 'args.windows.x64.gn'
$stamp = Join-Path $cache 'build.json'

# Several upstream depot_tools batch files invoke Python without quoting its path.
if ($cache -match '\s') { throw 'Use a short repository path without spaces, e.g. C:\src\angle-build.' }

# Apply Git settings to this build and its child processes only.
$env:GIT_CONFIG_COUNT = '2'
$env:GIT_CONFIG_KEY_0 = 'core.autocrlf'
$env:GIT_CONFIG_VALUE_0 = 'false'
$env:GIT_CONFIG_KEY_1 = 'core.longpaths'
$env:GIT_CONFIG_VALUE_1 = 'true'
$env:DEPOT_TOOLS_WIN_TOOLCHAIN = '0'
$env:GYP_MSVS_VERSION = '2022'

if ((Test-Path "$source/.git") -and (git -C $source status --porcelain --untracked-files=no --ignore-submodules)) {
    throw "Save local changes in $source before building or packaging."
}

if ($Target -ne 'package') {
    if (!$env:ANGLE_REF) { $env:ANGLE_REF = 'chromium/7499' }
    if (!$env:ANGLE_REPO) { $env:ANGLE_REPO = 'https://chromium.googlesource.com/angle/angle.git' }
    if (!$env:DEPOT_TOOLS_REPO) { $env:DEPOT_TOOLS_REPO = 'https://chromium.googlesource.com/chromium/tools/depot_tools.git' }
    if (!$env:JOBS) { $env:JOBS = '4' }
    if ($env:JOBS -notmatch '^[1-9][0-9]*$') { throw 'JOBS must be a positive integer.' }

    Write-Host "Preparing ANGLE $env:ANGLE_REF for Windows x64"
    New-Item -ItemType Directory -Force $cache | Out-Null
    Set-Location $cache
    # Only a successful build can be reused by the package command.
    if (Test-Path $stamp) { Remove-Item $stamp }
    if (!(Test-Path "$depot/.git")) {
        git clone --depth 1 -- $env:DEPOT_TOOLS_REPO $depot
    } else {
        git -C $depot remote set-url origin $env:DEPOT_TOOLS_REPO
    }
    $env:PATH = "$depot$([IO.Path]::PathSeparator)$env:PATH"
    # Initialize CIPD and Python before disabling gclient's automatic updates.
    $env:DEPOT_TOOLS_UPDATE = '1'
    & "$depot/update_depot_tools.bat"
    $env:DEPOT_TOOLS_UPDATE = '0'
    if (!(Test-Path "$depot/python3_bin_reldir.txt")) { throw 'depot_tools Python bootstrap failed.' }
    & "$depot/python-bin/python3.bat" --version
    & "$depot/gclient.bat" --version

    if (!(Test-Path "$source/.git")) {
        git init -q $source
        git -C $source remote add origin $env:ANGLE_REPO
    } else {
        git -C $source remote set-url origin $env:ANGLE_REPO
    }
    # Pass user-selected refs directly to Git, avoiding the depot_tools git.bat wrapper.
    git.exe -C $source fetch --depth 1 --no-tags -- origin $env:ANGLE_REF
    git -C $source checkout --detach FETCH_HEAD
    & "$depot/gclient.bat" config --unmanaged --name angle $env:ANGLE_REPO
    Add-Content .gclient 'target_os = ["win"]'
    & "$depot/gclient.bat" sync -D --no-history

    Set-Location $source
    New-Item -ItemType Directory -Force $out | Out-Null
    Copy-Item $gnArgs "$out/args.gn"
    & "$depot/gn.bat" gen $out --fail-on-unused-args
    & "$depot/autoninja.bat" -C $out libEGL libGLESv2 copy_compiler_dll -j $env:JOBS
    & "$depot/gn.bat" args $out --list | Set-Content "$out/args.full.txt"
    @{
        ref = $env:ANGLE_REF
        commit = git rev-parse HEAD
        depot = git -C $depot rev-parse HEAD
    } | ConvertTo-Json | Set-Content $stamp
    Write-Host "Built $source/$out"
}

if ($Target -ne 'build') {
    if (!(Test-Path $stamp)) { throw 'Run build-windows.bat build first.' }
    $built = Get-Content -Raw $stamp | ConvertFrom-Json
    if ($built.commit -ne (git -C $source rev-parse HEAD) -or
        $built.depot -ne (git -C $depot rev-parse HEAD) -or
        (Get-FileHash $gnArgs).Hash -ne (Get-FileHash "$source/$out/args.gn").Hash) {
        throw 'The checkout or GN arguments changed. Run build-windows.bat build again.'
    }
    $env:ANGLE_REF = $built.ref
    & "$PSScriptRoot/package-windows.ps1" -AngleSource $source -DepotTools $depot
}
