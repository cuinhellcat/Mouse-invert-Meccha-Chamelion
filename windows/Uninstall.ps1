<#
    MECCHA CHAMELEON - remove the mouse Y invert mod (Windows).
    Deletes the three added files. The game itself is left untouched.
#>
#Requires -Version 5.1
[CmdletBinding()]
param([string]$GameDir)

$ErrorActionPreference = 'Stop'
$ModName = 'pakchunk99-Windows_P'
$Marker  = 'Chameleon\Content\Paks\Chameleon-Windows.utoc'

function Get-SteamLibraries {
    $libs = @()
    try { $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath }
    catch { $steam = $null }
    if (-not $steam) {
        foreach ($p in @("${env:ProgramFiles(x86)}\Steam", "$env:ProgramFiles\Steam")) {
            if (Test-Path $p) { $steam = $p; break }
        }
    }
    if ($steam) {
        $libs += $steam
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            foreach ($m in ([regex]'"path"\s+"([^"]+)"').Matches((Get-Content $vdf -Raw))) {
                $libs += $m.Groups[1].Value -replace '\\\\', '\'
            }
        }
    }
    return $libs
}

function Find-Game {
    param([string]$Hint)
    if ($Hint -and (Test-Path (Join-Path $Hint $Marker))) { return (Resolve-Path $Hint).Path }
    $up = Join-Path $PSScriptRoot '..'
    if (Test-Path (Join-Path $up $Marker)) { return (Resolve-Path $up).Path }
    foreach ($lib in (Get-SteamLibraries)) {
        $c = Join-Path $lib 'steamapps\common\MECCHA CHAMELEON'
        if (Test-Path (Join-Path $c $Marker)) { return (Resolve-Path $c).Path }
    }
    return $null
}

Write-Host ''
Write-Host '  MECCHA CHAMELEON - remove mod' -ForegroundColor Cyan
Write-Host ''

$game = Find-Game -Hint $GameDir
if (-not $game) {
    $typed = (Read-Host '  Game folder path').Trim('"')
    $game = Find-Game -Hint $typed
    if (-not $game) {
        Write-Host "`n  Game folder not found.`n" -ForegroundColor Red
        Read-Host 'Press Enter to close'; exit 1
    }
}

$paks  = Join-Path $game 'Chameleon\Content\Paks'
$found = $false
foreach ($ext in 'utoc', 'ucas', 'pak') {
    $f = Join-Path $paks "$ModName.$ext"
    if (Test-Path $f) {
        Remove-Item $f -Force
        Write-Host "  - $ModName.$ext removed" -ForegroundColor Green
        $found = $true
    }
}

Write-Host ''
if ($found) { Write-Host '  Done. Controls are back to their original state.' }
else        { Write-Host '  Nothing found - the mod is not installed.' }
Write-Host ''
Read-Host 'Press Enter to close'
