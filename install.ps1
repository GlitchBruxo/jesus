
param(
    [switch]$Run
)

$ErrorActionPreference = "Stop"

# Compatibilidade TLS com Windows antigo
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12


# CONFIGURATION
$Repo = "https://raw.githubusercontent.com/GlitchBruxo/jesus/main"
$ZipUrl = "$Repo/wall.zip"

$TaskName = "WallpaperRotator"
$InstallDir = Join-Path $env:LOCALAPPDATA "WallpaperRotator"
$ScriptDest = Join-Path $InstallDir "WallpaperRotator.ps1"
$ZipPath = Join-Path $env:TEMP "WallpaperRotator.zip"

$Policy = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"

# WALLPAPER API
function Initialize-WallpaperAPI {
    if (-not ("WallpaperAPI" -as [type])) {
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
    }
}

function Set-Wallpaper {
    param([string]$Path)

    if (!(Test-Path -LiteralPath $Path)) {
        throw "Wallpaper nao encontrado: $Path"
    }

    Initialize-WallpaperAPI

    $Result = [WallpaperAPI]::SystemParametersInfo(
        20, 0, $Path, 3
    )

    if (!$Result) {
        throw "Falha ao aplicar wallpaper."
    }
}

# LOCK CONTROL
function Set-Lock {
    New-Item -Path $Policy -Force | Out-Null

    New-ItemProperty -Path $Policy `
        -Name "NoChangingWallPaper" `
        -Value 1 `
        -PropertyType DWord `
        -Force | Out-Null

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

# INSTALLATION
function Install-Rotator {

    Write-Host "`nBaixando wallpapers..."

    New-Item -ItemType Directory `
        -Path $InstallDir -Force | Out-Null

Write-Host "Conectando ao GitHub..."

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

Invoke-WebRequest `
    -Uri $ZipUrl `
    -OutFile $ZipPath `
    -UseBasicParsing `
    -ErrorAction Stop

    Write-Host "Extraindo arquivos..."

    Expand-Archive `
        -Path $ZipPath `
        -DestinationPath $InstallDir `
        -Force

    Remove-Item $ZipPath -Force

    $W1 = Join-Path $InstallDir "wall1.png"
    $W2 = Join-Path $InstallDir "wall2.png"

    if (!(Test-Path $W1) -or !(Test-Path $W2)) {
        throw "ZIP invalido: precisa conter wall1.png e wall2.png na raiz."
    }

    if ($PSCommandPath -ne $ScriptDest) {
        Copy-Item -LiteralPath $PSCommandPath `
            -Destination $ScriptDest -Force
    }

    $Identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name

    $Action = New-ScheduledTaskAction `
        -Execute "powershell.exe" `
        -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ScriptDest`" -Run"

    $Trigger = New-ScheduledTaskTrigger -AtLogOn -User $Identity

    $Principal = New-ScheduledTaskPrincipal `
        -UserId $Identity `
        -LogonType Interactive `
        -RunLevel Limited

    $Settings = New-ScheduledTaskSettingsSet `
        -ExecutionTimeLimit ([TimeSpan]::Zero) `
        -MultipleInstances IgnoreNew

    Register-ScheduledTask `
        -TaskName $TaskName `
        -Action $Action `
        -Trigger $Trigger `
        -Principal $Principal `
        -Settings $Settings `
        -Description "Wallpaper Rotator - 15 minutes" `
        -Force | Out-Null

    Write-Host "`nInstalacao concluida!"
}

# ROTATION ENGINE
if ($Run) {

    $W1 = Join-Path $PSScriptRoot "wall1.png"
    $W2 = Join-Path $PSScriptRoot "wall2.png"

    if (!(Test-Path $W1) -or !(Test-Path $W2)) {
        exit 1
    }

    $Images = @($W1, $W2)
    $Index = 0

    while ($true) {
        try {
            Set-Wallpaper -Path $Images[$Index]
        }
        catch {
            Write-Error $_
        }

        $Index = 1 - $Index

        Start-Sleep -Seconds 900
    }
}

# CONTROLLER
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
        Write-Host "7 - Atualizar wallpapers do GitHub"
        Write-Host "8 - Desinstalar"
        Write-Host "0 - Sair"

        $Choice = Read-Host "`nEscolha"

        switch ($Choice) {

            "1" {
                Enable-ScheduledTask -TaskName $TaskName
                Start-ScheduledTask -TaskName $TaskName
                Write-Host "Rotacao ativada."
            }

            "2" {
                Disable-ScheduledTask -TaskName $TaskName
                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Write-Host "Rotacao desativada."
            }

            "3" {
                Set-Lock
            }

            "4" {
                Remove-Lock
            }

            "5" {
                Set-Lock
                Enable-ScheduledTask -TaskName $TaskName
                Start-ScheduledTask -TaskName $TaskName
                Write-Host "Tudo ativado."
            }

            "6" {
                Disable-ScheduledTask -TaskName $TaskName
                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Remove-Lock
                Write-Host "Tudo desativado."
            }

            "7" {
                Write-Host "Atualizando wallpapers..."
                Invoke-WebRequest -Uri $ZipUrl -OutFile $ZipPath -UseBasicParsing

                $TempDir = Join-Path $env:TEMP "WallpaperRotatorUpdate"
                Remove-Item $TempDir -Recurse -Force -ErrorAction SilentlyContinue
                Expand-Archive -Path $ZipPath -DestinationPath $TempDir -Force

                foreach ($Name in @("wall1.png", "wall2.png")) {
                    $Source = Join-Path $TempDir $Name
                    if (!(Test-Path $Source)) {
                        throw "Arquivo ausente: $Name"
                    }
                }

                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue

                Copy-Item "$TempDir\wall1.png" $InstallDir -Force
                Copy-Item "$TempDir\wall2.png" $InstallDir -Force

                Remove-Item $ZipPath -Force
                Remove-Item $TempDir -Recurse -Force

                Start-ScheduledTask -TaskName $TaskName
                Write-Host "Wallpapers atualizados."
            }

            "8" {
                Disable-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue

                Unregister-ScheduledTask `
                    -TaskName $TaskName `
                    -Confirm:$false `
                    -ErrorAction SilentlyContinue

                Remove-Lock

                Remove-Item $InstallDir -Recurse -Force -ErrorAction SilentlyContinue

                Write-Host "Desinstalacao concluida."
                return
            }

            "0" {
                return
            }

            default {
                Write-Host "Opcao invalida."
            }
        }
    }
}

# MAIN
if (!(Test-Path $ScriptDest)) {
    Install-Rotator
}

Show-Menu
