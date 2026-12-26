
# WallpaperRotator - Installer and Controller
$ErrorActionPreference = "Stop"

$ZipUrl = "https://raw.githubusercontent.com/glitchbruxo/jesus/main/wall.zip"
$TaskName = "WallpaperRotator"
$InstallDir = Join-Path $env:LOCALAPPDATA "WallpaperRotator"
$ScriptDest = Join-Path $InstallDir "WallpaperRotator.ps1"
$Policy = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"

function Set-Lock {
    New-Item -Path $Policy -Force | Out-Null
    New-ItemProperty -Path $Policy `
        -Name "NoChangingWallPaper" `
        -Value 1 -PropertyType DWord -Force | Out-Null
    Write-Host "Bloqueio ativado."
}

function Remove-Lock {
    if (Test-Path $Policy) {
        Remove-ItemProperty -Path $Policy `
            -Name "NoChangingWallPaper" `
            -ErrorAction SilentlyContinue
    }
    Write-Host "Bloqueio desativado."
}

function Install-Rotator {
    Write-Host "Baixando wallpapers..."

    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

    $Zip = Join-Path $env:TEMP "wall.zip"
    Invoke-WebRequest -Uri $ZipUrl -OutFile $Zip

    Expand-Archive -Path $Zip -DestinationPath $InstallDir -Force
    Remove-Item $Zip -Force

    $W1 = Join-Path $InstallDir "wall1.png"
    $W2 = Join-Path $InstallDir "wall2.png"

    if (!(Test-Path $W1) -or !(Test-Path $W2)) {
        throw "wall.zip precisa conter wall1.png e wall2.png na raiz."
    }

    Copy-Item -LiteralPath $PSCommandPath -Destination $ScriptDest -Force

    $Identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name

    $Action = New-ScheduledTaskAction `
        -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
        -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ScriptDest`" -Run"

    $Trigger = New-ScheduledTaskTrigger -AtLogOn -User $Identity

    $Principal = New-ScheduledTaskPrincipal `
        -UserId $Identity -LogonType Interactive -RunLevel Limited

    $Settings = New-ScheduledTaskSettingsSet `
        -ExecutionTimeLimit ([TimeSpan]::Zero) `
        -MultipleInstances IgnoreNew

    Register-ScheduledTask -TaskName $TaskName `
        -Action $Action -Trigger $Trigger `
        -Principal $Principal -Settings $Settings `
        -Description "Wallpaper Rotator - 15 minute interval" `
        -Force | Out-Null

    Start-ScheduledTask -TaskName $TaskName

    Write-Host "Instalacao concluida!"
}

function Show-Menu {
    while ($true) {
        Write-Host "`n================================"
        Write-Host "       WALLPAPER ROTATOR"
        Write-Host "================================"
        Write-Host "1 - Ativar rotacao"
        Write-Host "2 - Desativar rotacao"
        Write-Host "3 - Bloquear alteracoes"
        Write-Host "4 - Liberar alteracoes"
        Write-Host "5 - Ativar tudo"
        Write-Host "6 - Desativar tudo"
        Write-Host "7 - Desinstalar"
        Write-Host "0 - Sair"

        $Choice = Read-Host "`nEscolha"

        switch ($Choice) {
            "1" {
                Enable-ScheduledTask -TaskName $TaskName -ErrorAction Stop
                Start-ScheduledTask -TaskName $TaskName
                Write-Host "Rotacao ativada."
            }
            "2" {
                Disable-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Write-Host "Rotacao desativada."
            }
            "3" { Set-Lock }
            "4" { Remove-Lock }
            "5" {
                Set-Lock
                Enable-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Start-ScheduledTask -TaskName $TaskName
            }
            "6" {
                Disable-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Remove-Lock
            }
            "7" {
                Disable-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
                Remove-Lock
                Write-Host "Tarefa removida. Os arquivos permanecem em $InstallDir"
                break
            }
            "0" { return }
            default { Write-Host "Opcao invalida." }
        }
    }
}

param([switch]$Run)

if ($Run) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;

public class WallpaperAPI {
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(
        int action, int param, string path, int flags
    );
}
'@

    $Images = @(
        (Join-Path $PSScriptRoot "wall1.png"),
        (Join-Path $PSScriptRoot "wall2.png")
    )

    $Index = 0

    while ($true) {
        $Path = $Images[$Index]

        if (Test-Path $Path) {
            [WallpaperAPI]::SystemParametersInfo(20, 0, $Path, 3) | Out-Null
        }

        $Index = 1 - $Index
        Start-Sleep -Seconds 900
    }
}

if (!(Test-Path $ScriptDest)) {
    Install-Rotator
}

Show-Menu
