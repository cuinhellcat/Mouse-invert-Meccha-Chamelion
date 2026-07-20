<#
    MECCHA CHAMELEON - invert mouse Y axis (Windows)

    Rebuilds the mod from your own game files. No Python required.
    Run via Install.bat, or directly:
        powershell -ExecutionPolicy Bypass -File Install.ps1
#>
#Requires -Version 5.1
[CmdletBinding()]
param([string]$GameDir)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$ModName  = 'pakchunk99-Windows_P'
$RetocUrl = 'https://github.com/trumank/retoc/releases/download/v0.1.5/retoc_cli-x86_64-pc-windows-msvc.zip'
$Marker   = 'Chameleon\Content\Paks\Chameleon-Windows.utoc'

function Write-Step { param($m) Write-Host "`n$m" -ForegroundColor White }
function Write-Ok   { param($m) Write-Host "  + $m" -ForegroundColor Green }
function Write-Warn { param($m) Write-Host "  ! $m" -ForegroundColor Yellow }
function Stop-Here  { param($m) Write-Host "`nAborted: $m`n" -ForegroundColor Red
                      Read-Host 'Press Enter to close'; exit 1 }

# --- locate the game ---------------------------------------------------------
function Get-SteamLibraries {
    $libs = @()
    try {
        $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
    } catch { $steam = $null }
    if (-not $steam) {
        foreach ($p in @("${env:ProgramFiles(x86)}\Steam", "$env:ProgramFiles\Steam")) {
            if (Test-Path $p) { $steam = $p; break }
        }
    }
    if ($steam) {
        $libs += $steam
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            # entries look like:   "path"  "D:\\SteamLibrary"
            foreach ($m in ([regex]'"path"\s+"([^"]+)"').Matches((Get-Content $vdf -Raw))) {
                $libs += $m.Groups[1].Value -replace '\\\\', '\'
            }
        }
    }
    return $libs
}

function Find-Game {
    param([string]$Hint)

    if ($Hint -and (Test-Path (Join-Path $Hint $Marker))) {
        return (Resolve-Path $Hint).Path
    }
    # repo unpacked inside the game folder?
    $up = Join-Path $PSScriptRoot '..'
    if (Test-Path (Join-Path $up $Marker)) { return (Resolve-Path $up).Path }

    # proper way: ask Steam where its libraries are
    foreach ($lib in (Get-SteamLibraries)) {
        $c = Join-Path $lib 'steamapps\common\MECCHA CHAMELEON'
        if (Test-Path (Join-Path $c $Marker)) { return (Resolve-Path $c).Path }
    }
    # fallback: the usual suspects
    foreach ($d in [IO.DriveInfo]::GetDrives()) {
        if (-not $d.IsReady) { continue }
        foreach ($p in @(
            'Program Files (x86)\Steam\steamapps\common\MECCHA CHAMELEON',
            'Program Files\Steam\steamapps\common\MECCHA CHAMELEON',
            'SteamLibrary\steamapps\common\MECCHA CHAMELEON',
            'Steam\steamapps\common\MECCHA CHAMELEON',
            'Games\Steam\steamapps\common\MECCHA CHAMELEON')) {
            $c = Join-Path $d.RootDirectory.FullName $p
            if (Test-Path (Join-Path $c $Marker)) { return (Resolve-Path $c).Path }
        }
    }
    return $null
}

# --- byte helpers ------------------------------------------------------------
function Find-Pattern {
    param([byte[]]$Haystack, [byte[]]$Needle)
    $hits = @()
    $last = $Haystack.Length - $Needle.Length
    for ($i = 0; $i -le $last; $i++) {
        $match = $true
        for ($j = 0; $j -lt $Needle.Length; $j++) {
            if ($Haystack[$i + $j] -ne $Needle[$j]) { $match = $false; break }
        }
        if ($match) { $hits += $i }
    }
    return ,$hits
}

<#
    The modifier is stored with unversioned property serialization:
      80 02 81 03 03  ->  bX=false, bY=true (default), bZ=false   (Y mirrored)
      80 02 80 03 03  ->  bX=false, bY=false, bZ=true (default)   (Y not mirrored)
    Only SkipNum in the second fragment changes, so bY is serialized instead
    of bZ. bZ is irrelevant for 2D mouse input and the export keeps its size.
    The pattern is unique inside this ~2.4 KB file; we insist on that.
#>
function Invoke-Patch {
    param([string]$UexpPath)
    $bytes    = [IO.File]::ReadAllBytes($UexpPath)
    $original = [byte[]](0x80, 0x02, 0x81, 0x03, 0x03)
    $patched  = [byte[]](0x80, 0x02, 0x80, 0x03, 0x03)

    $hitsOrig = Find-Pattern $bytes $original
    $hitsDone = Find-Pattern $bytes $patched

    if ($hitsOrig.Count -eq 0 -and $hitsDone.Count -ge 1) {
        Write-Ok 'already patched - nothing to do'
        return
    }
    if ($hitsOrig.Count -ne 1) {
        Stop-Here "expected exactly 1 matching modifier, found $($hitsOrig.Count). The game was probably updated and the asset changed."
    }

    $at = $hitsOrig[0]
    [Array]::Copy($patched, 0, $bytes, $at, $patched.Length)
    [IO.File]::WriteAllBytes($UexpPath, $bytes)
    Write-Ok "bY set to false at offset $at (Y axis inverted)"
}

# --- main --------------------------------------------------------------------
Write-Host ''
Write-Host '  ============================================' -ForegroundColor Cyan
Write-Host '   MECCHA CHAMELEON - invert mouse Y axis' -ForegroundColor Cyan
Write-Host '  ============================================' -ForegroundColor Cyan

$game = Find-Game -Hint $GameDir
if (-not $game) {
    Write-Host ''
    Write-Host '  The game was not found automatically.'
    Write-Host ''
    Write-Host '  In Steam: right click MECCHA CHAMELEON'
    Write-Host '            -> Manage -> Browse local files'
    Write-Host ''
    $typed = Read-Host '  Paste the folder path here'
    $typed = $typed.Trim('"')
    $game = Find-Game -Hint $typed
    if (-not $game) { Stop-Here 'the game is not in that folder.' }
}
$paks = Join-Path $game 'Chameleon\Content\Paks'
Write-Ok "game found: $game"

# tools live outside the script folder so the repo stays clean
$toolsDir = Join-Path $env:LOCALAPPDATA 'meccha-invert-y\tools'
$retoc    = Join-Path $toolsDir 'retoc.exe'

if (-not (Test-Path $retoc)) {
    Write-Step 'Downloading retoc (one time only)'
    New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
    $zip = Join-Path $toolsDir 'retoc.zip'
    try {
        Invoke-WebRequest -Uri $RetocUrl -OutFile $zip -UseBasicParsing
        Invoke-WebRequest -Uri "$RetocUrl.sha256" -OutFile "$zip.sha256" -UseBasicParsing
    } catch { Stop-Here "download failed - no internet? ($_)" }

    $want = ((Get-Content "$zip.sha256" -Raw).Trim() -split '\s+')[0]
    $have = (Get-FileHash $zip -Algorithm SHA256).Hash
    if ($want -ne $have) { Stop-Here 'checksum mismatch - download corrupted.' }
    Write-Ok 'checksum verified'

    $ex = Join-Path $toolsDir 'unpacked'
    if (Test-Path $ex) { Remove-Item $ex -Recurse -Force }
    Expand-Archive -Path $zip -DestinationPath $ex -Force
    $found = Get-ChildItem $ex -Recurse -Filter 'retoc.exe' | Select-Object -First 1
    if (-not $found) { Stop-Here 'retoc.exe not found inside the archive.' }
    Copy-Item $found.FullName $retoc -Force
    Write-Ok 'retoc ready'
} else {
    Write-Ok 'retoc already present'
}

# Remove a previous build first - retoc reads the whole folder and would
# otherwise pick up the patched mod instead of the pristine original.
foreach ($ext in 'utoc', 'ucas', 'pak') {
    $f = Join-Path $paks "$ModName.$ext"
    if (Test-Path $f) { Remove-Item $f -Force; Write-Warn "removed previous build $ModName.$ext" }
}

$work = Join-Path ([IO.Path]::GetTempPath()) ("meccha-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path "$work\extract", "$work\out" | Out-Null

try {
    Write-Step 'Extracting asset from the game'
    # whole Paks folder, not a single .utoc - script objects live in global.utoc
    & $retoc to-legacy -f IMC_Default_FirstPerson --no-shaders --version UE5_6 `
        $paks "$work\extract" *> $null
    $asset = "$work\extract\Chameleon\Content\FirstPerson\Input\IMC_Default_FirstPerson"
    if (-not (Test-Path "$asset.uexp")) { Stop-Here 'asset not found - different game version?' }
    Write-Ok 'IMC_Default_FirstPerson extracted'

    Write-Step 'Flipping the Y axis'
    Invoke-Patch -UexpPath "$asset.uexp"

    Write-Step 'Building mod container'
    & $retoc to-zen --version UE5_6 "$work\extract" "$work\out\$ModName.utoc" *> $null
    if (-not (Test-Path "$work\out\$ModName.utoc")) { Stop-Here 'container was not created.' }
    Write-Ok 'container built'

    Write-Step 'Installing'
    foreach ($ext in 'utoc', 'ucas', 'pak') {
        $src = "$work\out\$ModName.$ext"
        if (Test-Path $src) {
            try { Copy-Item $src $paks -Force }
            catch { Stop-Here "cannot write to the game folder. Try running this as administrator. ($_)" }
            Write-Ok "$ModName.$ext"
        }
    }
} finally {
    if (Test-Path $work) { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Host ''
Write-Host '  ============================================' -ForegroundColor Green
Write-Host '   Done. The mouse Y axis is now inverted.' -ForegroundColor Green
Write-Host '  ============================================' -ForegroundColor Green
Write-Host ''
Write-Host '  To undo:  Uninstall.bat'
Write-Host '  After a game update or "Verify integrity of game files",'
Write-Host '  simply run this again.'
Write-Host ''
Read-Host 'Press Enter to close'
