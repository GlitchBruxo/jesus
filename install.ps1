
param(
    [switch]$Run
)

$ErrorActionPreference = "Stop"

# ==========================================
# WALLPAPER ROTATOR - WINDOWS 10 1709+
# ==========================================

$Repo = "https://raw.githubusercontent.com/GlitchBruxo/jesus/main"
$ZipUrl = "$Repo/wall.zip"

$TaskName = "WallpaperRotator"
$InstallDir = Join-Path $env:LOCALAPPDATA "WallpaperRotator"
$ScriptDest = Join-Path $InstallDir "WallpaperRotator.ps1"
$Policy = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"

$LocalZip = Join-Path $PSScriptRoot "wall.zip"
$TempZip = Join-Path $env:TEMP "WallpaperRotator.zip"

# ==========================================
# TLS 1.2 - COMPATIBILIDADE WINDOWS ANTIGO
# ==========================================

try {
    [Net.ServicePointManager]::SecurityProtocol =
        [Net.SecurityProtocolType]::Tls12

    [Net.ServicePointManager]::Expect100Continue = $false
}
catch {
    Write-Warning "Nao foi possivel configurar TLS 1.2."
}

# ==========================================
# DOWNLOAD COM FALLBACK LOCAL
# ==========================================

function Get-WallpaperZip {

    Write-Host "`nTentando conectar ao GitHub..." -ForegroundColor Cyan

    try {
        Invoke-WebRequest `
            -Uri $ZipUrl `
            -OutFile $TempZip `
            -UseBasicParsing `
            -TimeoutSec 30

        if (!(Test-Path $TempZip)) {
            throw "Download nao gerou arquivo."
        }

        if ((Get-Item $TempZip).Length -lt 100) {
            throw "Arquivo baixado muito pequeno."
        }

        Write-Host "Download concluido!" -ForegroundColor Green
        return $TempZip
    }
    catch {
        Write-Warning "Falha no HTTPS do PowerShell."
        Write-Warning $_.Exception.Message
    }

    # FALLBACK: ZIP BAIXADO PELO NAVEGADOR

    if (Test-Path $LocalZip) {

        Write-Host "Usando wall.zip local..." -ForegroundColor Yellow

        Copy-Item $LocalZip $TempZip -Force

        return $TempZip
    }

    throw @"
Nao foi possivel baixar o ZIP pelo PowerShell.

SOLUCAO:
1. Abra este endereco no navegador:
$ZipUrl

2. Salve o arquivo como wall.zip
3. Coloque wall.zip na mesma pasta do install.ps1
4. Execute novamente o instalador.

O Windows 1709 pode possuir certificados ou componentes TLS desatualizados.
"@
}

# ==========================================
# EXTRAIR E VALIDAR IMAGENS
# ==========================================

function Install-Wallpapers {

    param([string]$ZipFile)

    $ExtractDir = Join-Path $env:TEMP "WallpaperRotatorExtract"

    Remove-Item $ExtractDir -Recurse -Force -ErrorAction SilentlyContinue

    New-Item -ItemType Directory -Path $ExtractDir -Force | Out-Null

    Expand-Archive `
        -LiteralPath $ZipFile `
        -DestinationPath $ExtractDir `
        -Force

    $Image1 = Get-ChildItem $ExtractDir -Filter "wall1.png" -File -Recurse |
        Select-Object -First 1

    $Image2 = Get-ChildItem $ExtractDir -Filter "wall2.png" -File -Recurse |
        Select-Object -First 1

    if (!$Image1 -or !$Image2) {
        throw "ZIP invalido: wall1.png e wall2.png sao obrigatorios."
    }

    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

    Copy-Item $Image1.FullName `
        (Join-Path $InstallDir "wall1.png") -Force

    Copy-Item $Image2.FullName `
        (Join-Path $InstallDir "wall2.png") -Force

    Remove-Item $ExtractDir -Recurse -Force

    Write-Host "Wallpapers instalados!" -ForegroundColor Green
}

# ==========================================
# WALLPAPER API
# ==========================================

function Initialize-WallpaperAPI {

    if (!("WallpaperAPI" -as [type])) {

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

    if (!(Test-Path $Path)) {
        throw "Imagem nao encontrada: $Path"
    }

    Initialize-WallpaperAPI

    $Result = [WallpaperAPI]::SystemParametersInfo(
        20, 0, $Path, 3
    )

    if (!$Result) {
        throw "Erro ao alterar wallpaper."
    }
}

# ==========================================
# LOCK / UNLOCK
# ==========================================

function Set-Lock {

    New-Item -Path $Policy -Force | Out-Null

    New-ItemProperty `
        -Path $Policy `
        -Name "NoChangingWallPaper" `
        -Value 1 `
        -PropertyType DWord `
        -Force | Out-Null

    Write-Host "Bloqueio ativado!" -ForegroundColor Green
}

function Remove-Lock {

    if (Test-Path $Policy) {

        Remove-ItemProperty `
            -Path $Policy `
            -Name "NoChangingWallPaper" `
            -ErrorAction SilentlyContinue
    }

    Write-Host "Bloqueio desativado!" -ForegroundColor Green
}

# ==========================================
# INSTALACAO AUTOMATICA
# ==========================================

function Install-Rotator {

    Write-Host "`n================================"
    Write-Host "       INSTALANDO ROTATOR"
    Write-Host "================================"

    $Zip = Get-WallpaperZip

    Install-Wallpapers -ZipFile $Zip

    Remove-Item $Zip -Force -ErrorAction SilentlyContinue

    if ($PSCommandPath -ne $ScriptDest) {

        Copy-Item `
            -LiteralPath $PSCommandPath `
            -Destination $ScriptDest `
            -Force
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

    Write-Host "`nInstalacao concluida!" -ForegroundColor Green

    Start-ScheduledTask -TaskName $TaskName
}

# ==========================================
# ROTATION ENGINE
# ==========================================

if ($Run) {

    $Images = @(
        (Join-Path $PSScriptRoot "wall1.png"),
        (Join-Path $PSScriptRoot "wall2.png")
    )

    foreach ($Image in $Images) {
        if (!(Test-Path $Image)) {
            exit 1
        }
    }

    Initialize-WallpaperAPI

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

# ==========================================
# CONTROLLER MENU
# ==========================================

function Show-Menu {

    while ($true) {

        Write-Host "`n"
        Write-Host "======================================"
        Write-Host "          WALLPAPER ROTATOR"
        Write-Host "======================================"
        Write-Host "1 - Ativar rotacao"
        Write-Host "2 - Desativar rotacao"
        Write-Host "3 - Bloquear alteracoes"
        Write-Host "4 - Liberar alteracoes"
        Write-Host "5 - Ativar tudo"
        Write-Host "6 - Desativar tudo"
        Write-Host "7 - Atualizar wallpapers"
        Write-Host "8 - Desinstalar"
        Write-Host "0 - Sair"
        Write-Host "======================================"

        $Choice = Read-Host "Escolha"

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
                try {
                    $Zip = Get-WallpaperZip
                    Install-Wallpapers -ZipFile $Zip
                    Remove-Item $Zip -Force -ErrorAction SilentlyContinue

                    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
                    Start-ScheduledTask -TaskName $TaskName

                    Write-Host "Atualizacao concluida!"
                }
                catch {
                    Write-Host "Erro: $_" -ForegroundColor Red
                }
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

                Write-Host "Desinstalacao concluida!"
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

# ==========================================
# MAIN
# ==========================================

$TaskExists = Get-ScheduledTask `
    -TaskName $TaskName `
    -ErrorAction SilentlyContinue

if (!(Test-Path $ScriptDest) -or !$TaskExists) {

    Install-Rotator
}

Show-Menu
