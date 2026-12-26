param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$AppDir  = Join-Path $env:LOCALAPPDATA 'Programs\GuardianMaster'
$DataDir = Join-Path $env:LOCALAPPDATA 'GuardianMaster'
$Exe     = Join-Path $AppDir 'GuardianMaster.exe'
$Link    = Join-Path ([Environment]::GetFolderPath('Programs')) 'GuardianMaster.lnk'

Get-Process GuardianMaster -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 2

if ($Uninstall) {
    Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name GuardianMaster -ErrorAction SilentlyContinue
    Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop' -Name NoChangingWallPaper -ErrorAction SilentlyContinue
    Remove-Item $Link, $AppDir, $DataDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host 'Desinstalado.'
    return
}

New-Item -ItemType Directory -Path $AppDir -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'GuardianMaster.exe') $Exe -Force
$shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($Link)
$shortcut.TargetPath = $Exe
$shortcut.Save()
Start-Process $Exe
Write-Host "Instalado em $AppDir"
