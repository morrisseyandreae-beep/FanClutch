[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$FlutterArgs
)

# FanClutch Windows development launcher.
# A crashed fanclutch.exe may remain as a zombie process and keep the Debug
# output folder locked, causing the next `flutter run` to fail with MSB3073.
# Move the locked folder aside so Flutter can create a fresh build directory.

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $projectRoot

$debugDir = Join-Path $projectRoot 'build\windows\x64\runner\Debug'
$staleRoot = Join-Path $projectRoot 'build\runtime-stale'

# Refuse to start a second instance while a healthy app is still open.
$live = Get-Process -Name fanclutch -ErrorAction SilentlyContinue | Where-Object { $_.Threads.Count -gt 0 }
if ($live) {
    Write-Host "[run] fanclutch.exe is still running (PID $($live[0].Id)). Exit it from the tray first."
    exit 1
}

function Test-FileLocked {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    try {
        $stream = [System.IO.File]::Open($Path, 'Open', 'ReadWrite', 'None')
        $stream.Close()
        return $false
    } catch {
        return $true
    }
}

$locked = (Test-FileLocked (Join-Path $debugDir 'cnativeapi.dll')) -or
          (Test-FileLocked (Join-Path $debugDir 'fanclutch.exe'))

if ($locked) {
    New-Item -ItemType Directory -Force -Path $staleRoot | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $target = Join-Path $staleRoot ('Debug-' + $stamp)
    try {
        Move-Item -LiteralPath $debugDir -Destination $target
        Write-Host "[run] Locked Debug folder detected; moved to build\runtime-stale\Debug-$stamp"
    } catch {
        Write-Host "[run] Could not move locked Debug folder: $($_.Exception.Message)"
        exit 1
    }
}

# Remove stale folders left by earlier runs when possible.
if (Test-Path -LiteralPath $staleRoot) {
    Get-ChildItem -LiteralPath $staleRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
        } catch {
            # Still locked by a stale process; ignore.
        }
    }
}

& flutter run -d windows @FlutterArgs
exit $LASTEXITCODE
