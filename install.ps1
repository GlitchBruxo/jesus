
param(
    [switch]$Run,
    [switch]$Install
)

$ErrorActionPreference = "Stop"

# ============================================
# JESUS WALLPAPER GUARDIAN
# Windows PowerShell 5.1 / Windows 10
# ============================================

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = "https://raw.githubusercontent.com/GlitchBruxo/jesus/main"
$ZipUrl = "$Repo/wall.zip"

$TaskName = "JesusWallpaperGuardian"
$InstallDir = Join-Path $env:LOCALAPPDATA "JesusWallpaperGuardian"

$ScriptPath = Join-Path $InstallDir "install.ps1"
$Image1 = Join-Path $InstallDir "wall1.png"
$Image2 = Join-Path $InstallDir "wall2.png"

$PassFile = Join-Path $InstallDir "pass.cfg"
$WebFile = Join-Path $InstallDir "web.cfg"
$StateFile = Join-Path $InstallDir "enabled.cfg"
$LogFile = Join-Path $InstallDir "guardian.log"

$Policy = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"

# ============================================
# LOG
# ============================================

function Write-Log {
    param([string]$Message)

    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Message"

    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}

# ============================================
# PASSWORD - BASE64
# ============================================

function Setup-Password {

    if (Test-Path $PassFile) {
        return
    }

    Write-Host ""
    Write-Host "=== CONFIGURAR SENHA ===" -ForegroundColor Cyan

    $s1 = Read-Host "Crie sua senha (minimo 10 caracteres)" -AsSecureString
    $s2 = Read-Host "Confirme sua senha" -AsSecureString

    $b1 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s1)
    $b2 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s2)

    try {
        $p1 = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b1)
        $p2 = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b2)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b1)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b2)
    }

    if ($p1.Length -lt 10 -or $p1 -cne $p2) {
        throw "Senhas diferentes ou com menos de 10 caracteres."
    }

    $encoded = [Convert]::ToBase64String(
        [Text.Encoding]::UTF8.GetBytes($p1)
    )

    @(
        "encoding=base64"
        "password=$encoded"
    ) | Set-Content -LiteralPath $PassFile -Encoding ASCII

    $p1 = $null
    $p2 = $null

    Write-Host "Senha criada com sucesso!" -ForegroundColor Green
}

function Check-Password {

    if (!(Test-Path $PassFile)) {
        throw "Arquivo de senha nao encontrado."
    }

    $cfg = @{}

    Get-Content -LiteralPath $PassFile | ForEach-Object {
        if ($_ -match "^([^=]+)=(.*)$") {
            $cfg[$matches[1]] = $matches[2]
        }
    }

    if (!$cfg.ContainsKey("password")) {
        throw "Arquivo pass.cfg invalido."
    }

    $secure = Read-Host "Digite sua senha" -AsSecureString

    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)

    try {
        $inputPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    }

    try {
        $storedPassword = [Text.Encoding]::UTF8.GetString(
            [Convert]::FromBase64String($cfg["password"])
        )
    }
    catch {
        throw "Senha armazenada invalida."
    }

    return ($inputPassword -ceq $storedPassword)
}

function Require-Password {

    if (!(Check-Password)) {
        throw "Senha incorreta."
    }
}

# ============================================
# DISCORD WEBHOOK
# ============================================

function Setup-Webhook {

    if (Test-Path $WebFile) {
        return
    }

    Write-Host ""
    Write-Host "=== DISCORD WEBHOOK ===" -ForegroundColor Cyan

    $hook = Read-Host "Cole a URL do Discord Webhook"

    if ($hook -and $hook -notmatch '^https://discord(app)?\.com/api/webhooks/') {
        throw "URL de Discord Webhook invalida."
    }

    Set-Content -LiteralPath $WebFile -Value $hook -Encoding ASCII

    Write-Host "Webhook configurado." -ForegroundColor Green
}

function Send-Discord {

    param(
        [string]$Status,
        [string]$Detail
    )

    if (!(Test-Path $WebFile)) {
        return
    }

    $hook = (Get-Content -LiteralPath $WebFile -Raw).Trim()

    if ([string]::IsNullOrWhiteSpace($hook)) {
        return
    }

    $body = @{
        username = "Jesus Wallpaper Guardian"
        content = "**$Status** | PC: $env:COMPUTERNAME | Usuario: $env:USERNAME | $Detail | $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    } | ConvertTo-Json -Depth 4

    try {
        Invoke-RestMethod `
            -Uri $hook `
            -Method Post `
            -ContentType "application/json" `
            -Body $body `
            -TimeoutSec 15 | Out-Null
    }
    catch {
        Write-Log "Discord error: $($_.Exception.Message)"
    }
}

# ============================================
# WALLPAPER API
# ============================================

function Initialize-WallpaperAPI {

    if (!("JWGWallpaperAPI" -as [type])) {

        Add-Type @'
using System;
using System.Runtime.InteropServices;

public class JWGWallpaperAPI {

    [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    public static extern bool SystemParametersInfo(
        int action,
        int param,
        string path,
        int flags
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

    $result = [JWGWallpaperAPI]::SystemParametersInfo(
        20, 0, $Path, 3
    )

    if (!$result) {
        throw "Erro ao aplicar wallpaper."
    }
}

function Get-CurrentWallpaper {

    try {
        return [Environment]::ExpandEnvironmentVariables(
            (Get-ItemProperty "HKCU:\Control Panel\Desktop" -Name Wallpaper).Wallpaper
        )
    }
    catch {
        return ""
    }
}

# ============================================
# LOCK / UNLOCK
# ============================================

function Lock-Wallpaper {

    New-Item -Path $Policy -Force | Out-Null

    New-ItemProperty `
        -Path $Policy `
        -Name "NoChangingWallPaper" `
        -Value 1 `
        -PropertyType DWord `
        -Force | Out-Null

    Write-Log "Wallpaper lock enabled"

    Write-Host "Bloqueio ativado." -ForegroundColor Green
}

function Unlock-Wallpaper {

    if (Test-Path $Policy) {

        Remove-ItemProperty `
            -Path $Policy `
            -Name "NoChangingWallPaper" `
            -ErrorAction SilentlyContinue
    }

    Write-Log "Wallpaper lock disabled"

    Write-Host "Bloqueio desativado." -ForegroundColor Yellow
}

# ============================================
# DOWNLOAD WALLPAPERS
# ============================================

function Download-Wallpapers {

    $zip = Join-Path $env:TEMP "jwg-wall.zip"
    $localZip = Join-Path $PSScriptRoot "wall.zip"

    $downloaded = $false

    Write-Host "Conectando ao GitHub..." -ForegroundColor Cyan

    try {

        Invoke-WebRequest `
            -Uri $ZipUrl `
            -OutFile $zip `
            -UseBasicParsing `
            -TimeoutSec 30

        if ((Get-Item $zip).Length -gt 100) {
            $downloaded = $true
        }
    }
    catch {

        Write-Log "GitHub download error: $($_.Exception.Message)"
    }

    if (!$downloaded -and (Test-Path $localZip)) {

        Copy-Item $localZip $zip -Force
        $downloaded = $true
    }

    if (!$downloaded) {

        throw "Download falhou. Coloque wall.zip ao lado do install.ps1."
    }

    $extract = Join-Path $env:TEMP "jwg-extract"

    Remove-Item $extract -Recurse -Force -ErrorAction SilentlyContinue

    Expand-Archive `
        -LiteralPath $zip `
        -DestinationPath $extract `
        -Force

    $one = Get-ChildItem $extract -Filter "wall1.png" -File -Recurse |
        Select-Object -First 1

    $two = Get-ChildItem $extract -Filter "wall2.png" -File -Recurse |
        Select-Object -First 1

    if (!$one -or !$two) {
        throw "wall.zip precisa conter wall1.png e wall2.png."
    }

    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

    Copy-Item $one.FullName $Image1 -Force
    Copy-Item $two.FullName $Image2 -Force

    Remove-Item $extract -Recurse -Force
    Remove-Item $zip -Force -ErrorAction SilentlyContinue

    Write-Log "Wallpapers downloaded"
}

# ============================================
# INSTALL
# ============================================

function Install-Guardian {

    Write-Host ""
    Write-Host "=== JESUS WALLPAPER GUARDIAN ===" -ForegroundColor Cyan

    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

    Download-Wallpapers

    if ($PSCommandPath -ne $ScriptPath) {

        Copy-Item `
            -LiteralPath $PSCommandPath `
            -Destination $ScriptPath `
            -Force
    }

    Setup-Password
    Setup-Webhook

    Set-Content -LiteralPath $StateFile -Value "enabled" -Encoding ASCII

    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name

    $action = New-ScheduledTaskAction `
        -Execute "powershell.exe" `
        -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ScriptPath`" -Run"

    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user

    $principal = New-ScheduledTaskPrincipal `
        -UserId $user `
        -LogonType Interactive `
        -RunLevel Limited

    $settings = New-ScheduledTaskSettingsSet `
        -ExecutionTimeLimit ([TimeSpan]::Zero) `
        -MultipleInstances IgnoreNew `
        -RestartCount 5 `
        -RestartInterval (New-TimeSpan -Minutes 1)

    Register-ScheduledTask `
        -TaskName $TaskName `
        -Action $action `
        -Trigger $trigger `
        -Principal $principal `
        -Settings $settings `
        -Description "Jesus Wallpaper Guardian" `
        -Force | Out-Null

    Lock-Wallpaper

    Start-ScheduledTask -TaskName $TaskName

    Write-Host ""
    Write-Host "INSTALACAO CONCLUIDA!" -ForegroundColor Green
}

# ============================================
# ROTATION ENGINE
# ============================================

if ($Run) {

    if ((Get-Content $StateFile -ErrorAction SilentlyContinue | Select-Object -First 1) -ne "enabled") {
        exit
    }

    if (!(Test-Path $Image1) -or !(Test-Path $Image2)) {
        exit 2
    }

    $images = @($Image1, $Image2)

    $index = 0
    $expected = ""
    $lastRotation = [DateTime]::MinValue
    $lastHeartbeat = [DateTime]::MinValue
    $started = Get-Date

    Initialize-WallpaperAPI

    Write-Log "Guardian runtime started"

    Send-Discord "ACTIVE" "Guardian iniciado"

    while ($true) {

        try {

            $state = Get-Content $StateFile -ErrorAction SilentlyContinue |
                Select-Object -First 1

            if ($state -ne "enabled") {

                Write-Log "Rotation paused"
                exit
            }

            $now = Get-Date
            $current = Get-CurrentWallpaper

            # Alterna a cada 5 minutos

            if (($now - $lastRotation).TotalSeconds -ge 300 -or !$expected) {

                Set-Wallpaper $images[$index]

                $expected = $images[$index]

                $index = 1 - $index

                $lastRotation = $now

                Write-Log "Wallpaper changed: $expected"
            }

            # Detecta alteracoes externas

            elseif ($current -and $expected -and $current -ine $expected) {

                Set-Wallpaper $expected

                Write-Log "External change detected and restored"
            }

            # Heartbeat a cada 5 minutos

            if (($now - $lastHeartbeat).TotalSeconds -ge 300) {

                $uptime = [int]($now - $started).TotalMinutes

                Send-Discord "ACTIVE" "Uptime: $uptime minutos | Wallpaper: $(Split-Path $expected -Leaf)"

                $lastHeartbeat = $now
            }
        }
        catch {

            Write-Log "Runtime error: $($_.Exception.Message)"

            Send-Discord "ERROR" $_.Exception.Message
        }

        Start-Sleep -Seconds 5
    }
}

# ============================================
# INSTALL MODE
# ============================================

if ($Install) {

    Install-Guardian
}

# ============================================
# ADMIN MENU
# ============================================

if (!(Test-Path $ScriptPath)) {

    Install-Guardian
}

while ($true) {

    Write-Host ""
    Write-Host "======================================"
    Write-Host "       JESUS WALLPAPER GUARDIAN"
    Write-Host "======================================"
    Write-Host "1 - Status"
    Write-Host "2 - Pausar rotacao"
    Write-Host "3 - Retomar rotacao"
    Write-Host "4 - Bloquear alteracoes"
    Write-Host "5 - Liberar alteracoes"
    Write-Host "6 - Alterar Discord Webhook"
    Write-Host "7 - Atualizar wallpapers"
    Write-Host "8 - Desinstalar"
    Write-Host "0 - Sair"
    Write-Host "======================================"

    $choice = Read-Host "Escolha"

    try {

        switch ($choice) {

            "1" {

                $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue

                $state = Get-Content $StateFile -Raw -ErrorAction SilentlyContinue

                Write-Host "Tarefa: $($task.State)"
                Write-Host "Estado desejado: $state"
                Write-Host "Instalacao: $InstallDir"
                Write-Host "Wallpaper: $(Get-CurrentWallpaper)"
            }

            "2" {

                Require-Password

                Set-Content $StateFile "disabled" -Encoding ASCII

                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue

                Write-Host "Rotacao pausada."
            }

            "3" {

                Require-Password

                Set-Content $StateFile "enabled" -Encoding ASCII

                Enable-ScheduledTask -TaskName $TaskName

                Start-ScheduledTask -TaskName $TaskName

                Write-Host "Rotacao retomada."
            }

            "4" {

                Require-Password

                Lock-Wallpaper
            }

            "5" {

                Require-Password

                Unlock-Wallpaper
            }

            "6" {

                Require-Password

                $hook = Read-Host "Nova URL Discord (ENTER remove)"

                if ($hook -and $hook -notmatch '^https://discord(app)?\.com/api/webhooks/') {

                    Write-Host "URL invalida."

                    break
                }

                Set-Content -LiteralPath $WebFile -Value $hook -Encoding ASCII

                Write-Host "Webhook atualizado."
            }

            "7" {

                Require-Password

                Download-Wallpapers

                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue

                Start-ScheduledTask -TaskName $TaskName

                Send-Discord "UPDATED" "Wallpapers atualizados"

                Write-Host "Atualizacao concluida."
            }

            "8" {

                Require-Password

                $confirm = Read-Host "Digite DESINSTALAR para confirmar"

                if ($confirm -ne "DESINSTALAR") {
                    Write-Host "Cancelado."
                    break
                }

                Set-Content $StateFile "disabled" -Encoding ASCII

                Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue

                Unregister-ScheduledTask `
                    -TaskName $TaskName `
                    -Confirm:$false `
                    -ErrorAction SilentlyContinue

                Unlock-Wallpaper

                Send-Discord "UNINSTALLED" "Desinstalacao solicitada pelo usuario"

                Remove-Item $InstallDir -Recurse -Force -ErrorAction SilentlyContinue

                Write-Host "Desinstalacao concluida."

                break
            }

            "0" {

                break
            }

            default {

                Write-Host "Opcao invalida."
            }
        }
    }
    catch {

        Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
    }
}
