<#
.SYNOPSIS
    Remove files installed by mpv-lgtv-hdr.

.EXAMPLE
    .\uninstall.ps1

.EXAMPLE
    .\uninstall.ps1 -RemoveMpvConf -ExtraMpvDirs "D:\etlp-mpv-py-embed-win64\mpv_embed\portable_config"
#>

[CmdletBinding()]
param(
    [string]$TargetMpvDir = (Join-Path $env:APPDATA "mpv"),
    [string[]]$ExtraMpvDirs = @(),
    [switch]$RemoveMpvConf
)

$ErrorActionPreference = "Stop"

function Remove-IfExists {
    param([string]$Path)
    if (Test-Path $Path) {
        Remove-Item -Path $Path -Force
        Write-Host "[DEL]  $Path" -ForegroundColor Yellow
    } else {
        Write-Host "[NONE] $Path" -ForegroundColor DarkGray
    }
}

Write-Host "=== mpv-lgtv-hdr Uninstaller ===" -ForegroundColor Cyan

Remove-IfExists (Join-Path $TargetMpvDir "scripts\lgtv_hdr_auto.lua")
Remove-IfExists (Join-Path $TargetMpvDir "script-opts\lgtv_hdr_auto.conf")
Remove-IfExists (Join-Path $TargetMpvDir "tools\win_hdr_ctl.exe")
Remove-IfExists (Join-Path $TargetMpvDir "tools\win_hdr_ctl.cs")
Remove-IfExists (Join-Path $TargetMpvDir "tools\lgtv_vrr_info.exe")
Remove-IfExists (Join-Path $TargetMpvDir "tools\lgtv_vrr_info.cs")
Remove-IfExists (Join-Path ([Environment]::GetFolderPath('Programs')) "LGTV VRR Info.lnk")

if ($RemoveMpvConf) {
    Remove-IfExists (Join-Path $TargetMpvDir "mpv.conf")
} else {
    Write-Host "[KEEP] Kept $(Join-Path $TargetMpvDir 'mpv.conf') (pass -RemoveMpvConf to delete it)" -ForegroundColor DarkGray
}

foreach ($dir in $ExtraMpvDirs) {
    if ([string]::IsNullOrWhiteSpace($dir)) { continue }
    Remove-IfExists (Join-Path $dir "scripts\lgtv_hdr_auto.lua")
    Remove-IfExists (Join-Path $dir "script-opts\lgtv_hdr_auto.conf")
}

Write-Host "Uninstall complete." -ForegroundColor Green
