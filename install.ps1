<#
.SYNOPSIS
    Install or restore mpv + Windows 11 HDR + LG TV Dynamic Tone Mapping automation.

.DESCRIPTION
    1. Compiles tools\win_hdr_ctl.cs using built-in Windows .NET Framework csc.exe into %APPDATA%\mpv\tools\win_hdr_ctl.exe.
    2. Deploys mpv.conf, scripts\lgtv_hdr_auto.lua, and script-opts\lgtv_hdr_auto.conf into %APPDATA%\mpv\.
    3. Optionally syncs the script & script-opts into additional portable mpv config directories (-ExtraMpvDirs).
    4. Runs a read-only self-check for HDR displays and LGTVcli.exe.

.EXAMPLE
    .\install.ps1

.EXAMPLE
    .\install.ps1 -ExtraMpvDirs "D:\etlp-mpv-py-embed-win64\mpv_embed\portable_config"

.EXAMPLE
    .\install.ps1 -SkipMpvConf
#>

[CmdletBinding()]
param(
    [string]$TargetMpvDir = (Join-Path $env:APPDATA "mpv"),
    [string[]]$ExtraMpvDirs = @(),
    [string]$VrrHotkey = "Ctrl+Alt+V",
    [switch]$SkipMpvConf,
    [switch]$SkipVrrHotkey,
    [switch]$OverwriteScriptOpts
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

function Copy-WithBackup {
    param(
        [string]$Source,
        [string]$Destination,
        [switch]$PreserveExisting
    )
    $destDir = Split-Path -Parent $Destination
    if (-not (Test-Path $destDir)) {
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
    }
    if (Test-Path $Destination) {
        if ($PreserveExisting) {
            Write-Host "[SKIP] Keeping existing user config: $Destination" -ForegroundColor Yellow
            return
        }
        $srcHash = (Get-FileHash -Path $Source -Algorithm SHA256).Hash
        $dstHash = (Get-FileHash -Path $Destination -Algorithm SHA256).Hash
        if ($srcHash -eq $dstHash) {
            Write-Host "[OK]   Up to date: $Destination" -ForegroundColor DarkGray
            return
        }
        $bak = "$Destination.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Copy-Item -Path $Destination -Destination $bak -Force
        Write-Host "[BAK]  Backed up existing file -> $bak" -ForegroundColor Yellow
    }
    Copy-Item -Path $Source -Destination $Destination -Force
    Write-Host "[COPY] $Destination" -ForegroundColor Green
}

Write-Host "=== mpv-lgtv-hdr Installer ===" -ForegroundColor Cyan

# 1. Compile win_hdr_ctl.cs -> %APPDATA%\mpv\tools\win_hdr_ctl.exe
$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) {
    throw "Could not find built-in 64-bit .NET csc.exe at: $csc"
}

$toolsDir = Join-Path $TargetMpvDir "tools"
if (-not (Test-Path $toolsDir)) {
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
}

$srcCs = Join-Path $RepoRoot "tools\win_hdr_ctl.cs"
$dstCs = Join-Path $toolsDir "win_hdr_ctl.cs"
$dstExe = Join-Path $toolsDir "win_hdr_ctl.exe"

Copy-Item -Path $srcCs -Destination $dstCs -Force
Write-Host "[BUILD] Compiling win_hdr_ctl.exe ..." -ForegroundColor Cyan
& $csc /nologo /optimize+ /platform:x64 /out:$dstExe $srcCs
if ($LASTEXITCODE -ne 0) {
    throw "Failed to compile win_hdr_ctl.cs (exit code $LASTEXITCODE)"
}
Write-Host "[OK]   Built: $dstExe" -ForegroundColor Green

$vrrSrcCs = Join-Path $RepoRoot "tools\lgtv_vrr_info.cs"
$vrrDstCs = Join-Path $toolsDir "lgtv_vrr_info.cs"
$vrrDstExe = Join-Path $toolsDir "lgtv_vrr_info.exe"
Copy-Item -Path $vrrSrcCs -Destination $vrrDstCs -Force
Write-Host "[BUILD] Compiling lgtv_vrr_info.exe (silent winexe) ..." -ForegroundColor Cyan
& $csc /nologo /optimize+ /platform:x64 /target:winexe /out:$vrrDstExe $vrrSrcCs
if ($LASTEXITCODE -ne 0) {
    throw "Failed to compile lgtv_vrr_info.cs (exit code $LASTEXITCODE)"
}
Write-Host "[OK]   Built: $vrrDstExe" -ForegroundColor Green

# 2. Deploy to primary %APPDATA%\mpv directory (Harbor standalone mpvWindow & standard mpv)
if (-not $SkipMpvConf) {
    Copy-WithBackup -Source (Join-Path $RepoRoot "mpv\mpv.conf") -Destination (Join-Path $TargetMpvDir "mpv.conf")
} else {
    Write-Host "[SKIP] Skipped mpv.conf (-SkipMpvConf specified)" -ForegroundColor Yellow
}

Copy-WithBackup -Source (Join-Path $RepoRoot "mpv\scripts\lgtv_hdr_auto.lua") -Destination (Join-Path $TargetMpvDir "scripts\lgtv_hdr_auto.lua")
Copy-WithBackup -Source (Join-Path $RepoRoot "mpv\script-opts\lgtv_hdr_auto.conf") -Destination (Join-Path $TargetMpvDir "script-opts\lgtv_hdr_auto.conf") -PreserveExisting:(-not $OverwriteScriptOpts)

# 3. Sync script & script-opts to any extra portable mpv config directories
foreach ($dir in $ExtraMpvDirs) {
    if ([string]::IsNullOrWhiteSpace($dir)) { continue }
    if (-not (Test-Path $dir)) {
        Write-Host "[WARN] Extra mpv config dir not found, skipping: $dir" -ForegroundColor Yellow
        continue
    }
    Write-Host "[SYNC] Extra mpv dir: $dir" -ForegroundColor Cyan
    Copy-WithBackup -Source (Join-Path $RepoRoot "mpv\scripts\lgtv_hdr_auto.lua") -Destination (Join-Path $dir "scripts\lgtv_hdr_auto.lua")
    Copy-WithBackup -Source (Join-Path $RepoRoot "mpv\script-opts\lgtv_hdr_auto.conf") -Destination (Join-Path $dir "script-opts\lgtv_hdr_auto.conf") -PreserveExisting:(-not $OverwriteScriptOpts)
}

# 4. Install global hotkey shortcut in Start Menu Programs for LGTV VRR Info panel
if (-not $SkipVrrHotkey) {
    $programsDir = [Environment]::GetFolderPath('Programs')
    $lnkPath = Join-Path $programsDir "LGTV VRR Info.lnk"
    $ws = New-Object -ComObject WScript.Shell
    $sc = $ws.CreateShortcut($lnkPath)
    $sc.TargetPath = $vrrDstExe
    $sc.WorkingDirectory = $toolsDir
    $sc.Description = "Show LG TV hidden VRR / FPS / HDR info panel via LGTV Companion"
    if (-not [string]::IsNullOrWhiteSpace($VrrHotkey)) {
        $sc.Hotkey = $VrrHotkey
    }
    $iconPath = "C:\Program Files\LGTV Companion\mainicon.ico"
    if (Test-Path $iconPath) {
        $sc.IconLocation = $iconPath
    }
    $sc.Save()
    Write-Host "[LINK] Global VRR Info shortcut: $lnkPath (Hotkey: $VrrHotkey)" -ForegroundColor Green
} else {
    Write-Host "[SKIP] Skipped global VRR Info shortcut (-SkipVrrHotkey specified)" -ForegroundColor Yellow
}

# 5. Read-only self-check
Write-Host "`n=== Self-Check ===" -ForegroundColor Cyan
Write-Host "Displays detected by win_hdr_ctl.exe:"
& $dstExe list

$lgtvCli = "C:\Program Files\LGTV Companion\LGTVcli.exe"
if (Test-Path $lgtvCli) {
    Write-Host "[OK]   LGTVcli.exe found: $lgtvCli" -ForegroundColor Green
} else {
    Write-Host "[WARN] LGTVcli.exe not found at default path: $lgtvCli" -ForegroundColor Yellow
    Write-Host "       Install LGTV Companion or edit lgtv_cli in: $(Join-Path $TargetMpvDir 'script-opts\lgtv_hdr_auto.conf')" -ForegroundColor Yellow
}

Write-Host "`nDone! Reminder for Harbor users:" -ForegroundColor Cyan
Write-Host "  1. Settings -> Playback -> Turn OFF 'Auto-enable Windows HDR' (avoid double toggling)"
Write-Host "  2. Settings -> Playback -> Set 'Video Output' to 'mpv Native Window' (recommended)"
