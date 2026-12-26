
#requires -Version 5.1

[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Run
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# ============================================================
# CONFIGURAÇÕES
# ============================================================

$RepoBase = 'https://raw.githubusercontent.com/GlitchBruxo/jesus/main'

$TaskName = 'JesusWallpaperGuardian'

$InstallDir = Join-Path $env:LOCALAPPDATA 'JesusWallpaperGuardian'
$WallpaperDir = Join-Path $InstallDir 'wallpapers'

$InstalledScript = Join-Path $InstallDir 'install.ps1'
$WebhookFile = Join-Path $InstallDir 'web.cfg'
$StateFile = Join-Path $InstallDir 'state.cfg'
$LogFile = Join-Path $InstallDir 'guardian.log'
$ZipFile = Join-Path $InstallDir 'wall.zip'

$PasswordUrl = "$RepoBase/pass.cfg"
$WallpaperZipUrl = "$RepoBase/wall.zip"

$RotationSeconds = 300
$MonitorSeconds = 5

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ============================================================
# DIRETÓRIOS E LOG
# ============================================================

function Ensure-Directories {
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    New-Item -ItemType Directory -Path $WallpaperDir -Force | Out-Null
}

function Write-Log {
    param([string]$Message)

    try {
        Ensure-Directories

        $line = '[{0}] {1}' -f (
            Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        ), $Message

        Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
    }
    catch {
        Write-Warning 'Não foi possível gravar o log.'
    }
}

# ============================================================
# SENHA REMOTA DO GITHUB
# ============================================================

function Get-RemotePassword {
    try {
        $response = Invoke-WebRequest `
            -Uri $PasswordUrl `
            -UseBasicParsing `
            -TimeoutSec 15

        $encoded = $response.Content.Trim()

        if ([string]::IsNullOrWhiteSpace($encoded)) {
            throw 'pass.cfg está vazio.'
        }

        # Valida o Base64 e o conteúdo UTF-8.
        $bytes = [Convert]::FromBase64String($encoded)
        $password = [Text.Encoding]::UTF8.GetString($bytes)

        if ([string]::IsNullOrWhiteSpace($password)) {
            throw 'A senha remota está vazia.'
        }

        return $password
    }
    catch {
        throw 'Não foi possível obter ou interpretar pass.cfg no GitHub.'
    }
}

function Read-PasswordText {
    param([Security.SecureString]$Secure)

    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)

    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    }
}

function Test-Password {
    try {
        $stored = Get-RemotePassword

        $secure = Read-Host 'Digite sua senha' -AsSecureString
        $entered = Read-PasswordText $secure

        $candidate = [Convert]::ToBase64String(
            [Text.Encoding]::UTF8.GetBytes($entered)
        )

        $entered = $null

        if ($candidate -ceq (ConvertTo-Base64 $stored)) {
            return $true
        }

        Write-Host 'Senha incorreta.' -ForegroundColor Red
        return $false
    }
    catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
        return $false
    }
}

function ConvertTo-Base64 {
    param([string]$Text)

    return [Convert]::ToBase64String(
        [Text.Encoding]::UTF8.GetBytes($Text)
    )
}

# ============================================================
# WEBHOOK DISCORD
# ============================================================

function Initialize-Webhook {
    if (Test-Path -LiteralPath $WebhookFile) {
        return
    }

    Write-Host ''
    Write-Host 'Configuração do Discord (opcional)' -ForegroundColor Cyan

    $url = Read-Host 'Webhook do Discord (ENTER para ignorar)'

    if ([string]::IsNullOrWhiteSpace($url)) {
        [IO.File]::WriteAllText(
            $WebhookFile,
            '',
            [Text.Encoding]::UTF8
        )
        return
    }

    if ($url -notmatch '^https://(discord\.com|discordapp\.com)/api/webhooks/\d+/[A-Za-z0-9_\-\.]+/?$') {
        Write-Host 'Webhook inválido.' -ForegroundColor Yellow

        [IO.File]::WriteAllText(
            $WebhookFile,
            '',
            [Text.Encoding]::UTF8
        )
        return
    }

    [IO.File]::WriteAllText(
        $WebhookFile,
        $url.Trim(),
        [Text.Encoding]::UTF8
    )
}

function Send-Discord {
    param([string]$Message)

    try {
        if (-not (Test-Path -LiteralPath $WebhookFile)) {
            return
        }

        $url = (Get-Content -LiteralPath $WebhookFile -Raw).Trim()

        if ([string]::IsNullOrWhiteSpace($url)) {
            return
        }

        $payload = @{
            content = $Message
        } | ConvertTo-Json -Compress

        Invoke-RestMethod `
            -Uri $url `
            -Method Post `
            -ContentType 'application/json' `
            -Body ([Text.Encoding]::UTF8.GetBytes($payload)) `
            -TimeoutSec 10 | Out-Null
    }
    catch {
        Write-Log 'Falha ao enviar mensagem ao Discord.'
    }
}

# ============================================================
# WALLPAPERS
# ============================================================

function Get-Wallpapers {
    if (-not (Test-Path -LiteralPath $WallpaperDir)) {
        return ,@()
    }

    $files = @(
        Get-ChildItem -LiteralPath $WallpaperDir -File |
        Where-Object {
            $_.Name -in @('wall1.png', 'wall2.png')
        } |
        Sort-Object Name
    )

    return ,$files
}

function Download-Wallpapers {
    Ensure-Directories

    Write-Host 'Baixando wallpapers do GitHub...' -ForegroundColor Cyan

    Invoke-WebRequest `
        -Uri $WallpaperZipUrl `
        -OutFile $ZipFile `
        -UseBasicParsing `
        -TimeoutSec 30

    $tempDir = Join-Path $InstallDir (
        'extract_' + [Guid]::NewGuid().ToString('N')
    )

    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

    try {
        Expand-Archive `
            -LiteralPath $ZipFile `
            -DestinationPath $tempDir `
            -Force

        $found = @(
            Get-ChildItem -LiteralPath $tempDir -Recurse -File
        )

        foreach ($required in @('wall1.png', 'wall2.png')) {
            $match = $found |
                Where-Object { $_.Name -eq $required } |
                Select-Object -First 1

            if (-not $match) {
                throw "Arquivo $required não encontrado em wall.zip."
            }

            Copy-Item `
                -LiteralPath $match.FullName `
                -Destination (Join-Path $WallpaperDir $required) `
                -Force
        }

        Write-Log 'Wallpapers baixados ou atualizados.'
    }
    finally {
        Remove-Item `
            -LiteralPath $tempDir `
            -Recurse `
            -Force `
            -ErrorAction SilentlyContinue
    }
}

# ============================================================
# APLICAÇÃO DO WALLPAPER
# ============================================================

function Get-CurrentWallpaper {
    try {
        return (
            Get-ItemProperty `
                -Path 'HKCU:\Control Panel\Desktop' `
                -Name Wallpaper
        ).Wallpaper
    }
    catch {
        return ''
    }
}

function Set-Wallpaper {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Imagem não encontrada: $Path"
    }

    if (-not ('WallpaperNative' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class WallpaperNative {
    [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
    public static extern int SystemParametersInfo(
        int uAction,
        int uParam,
        string lpvParam,
        int fuWinIni
    );
}
'@
    }

    $result = [WallpaperNative]::SystemParametersInfo(
        20,
        0,
        $Path,
        3
    )

    if ($result -eq 0) {
        throw 'O Windows não conseguiu aplicar o wallpaper.'
    }
}

# ============================================================
# ESTADO
# ============================================================

function Get-State {
    if (-not (Test-Path -LiteralPath $StateFile)) {
        return 'RUNNING'
    }

    $value = (
        Get-Content -LiteralPath $StateFile -Raw
    ).Trim().ToUpperInvariant()

    if ($value -in @('RUNNING', 'PAUSED')) {
        return $value
    }

    return 'RUNNING'
}

function Set-State {
    param(
        [ValidateSet('RUNNING', 'PAUSED')]
        [string]$Value
    )

    [IO.File]::WriteAllText(
        $StateFile,
        $Value,
        [Text.Encoding]::ASCII
    )

    Write-Log "Estado alterado: $Value"
}

# ============================================================
# BLOQUEIO DE ALTERAÇÃO DO WALLPAPER
# ============================================================

function Set-WallpaperLock {
    param([bool]$Locked)

    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop'

    if ($Locked) {
        if (-not (Test-Path $key)) {
            New-Item -Path $key -Force | Out-Null
        }

        New-ItemProperty `
            -Path $key `
            -Name 'NoChangingWallPaper' `
            -PropertyType DWord `
            -Value 1 `
            -Force | Out-Null

        Write-Log 'Bloqueio de alteração ativado.'
    }
    else {
        if (Test-Path $key) {
            Remove-ItemProperty `
                -Path $key `
                -Name 'NoChangingWallPaper' `
                -ErrorAction SilentlyContinue
        }

        Write-Log 'Bloqueio de alteração desativado.'
    }
}

# ============================================================
# AGENDADOR DE TAREFAS
# ============================================================

function Get-TaskStatus {
    try {
        $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
        return [string]$task.State
    }
    catch {
        return 'Não instalada'
    }
}

function Register-GuardianTask {
    $psExe = Join-Path $PSHOME 'powershell.exe'
    $userId = "$env:USERDOMAIN\$env:USERNAME"

    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Run' -f $InstalledScript

    $action = New-ScheduledTaskAction `
        -Execute $psExe `
        -Argument $arguments

    $trigger = New-ScheduledTaskTrigger `
        -AtLogOn `
        -User $userId

    $principal = New-ScheduledTaskPrincipal `
        -UserId $userId `
        -LogonType Interactive `
        -RunLevel Limited

    $settings = New-ScheduledTaskSettingsSet `
        -StartWhenAvailable `
        -RestartCount 3 `
        -RestartInterval (New-TimeSpan -Minutes 1) `
        -ExecutionTimeLimit ([TimeSpan]::Zero)

    Register-ScheduledTask `
        -TaskName $TaskName `
        -Action $action `
        -Trigger $trigger `
        -Principal $principal `
        -Settings $settings `
        -Description 'Alterna wallpapers configurados pelo usuário.' `
        -Force | Out-Null
}

# ============================================================
# INSTALAÇÃO
# ============================================================

function Install-Guardian {
    Ensure-Directories

    $source = $PSCommandPath

    if ([string]::IsNullOrWhiteSpace($source) -or
        -not (Test-Path -LiteralPath $source)) {
        throw 'Não foi possível localizar o script original.'
    }

    if ([IO.Path]::GetFullPath($source) -ne
        [IO.Path]::GetFullPath($InstalledScript)) {

        Copy-Item `
            -LiteralPath $source `
            -Destination $InstalledScript `
            -Force
    }

    Initialize-Webhook

$images = @(Get-Wallpapers)

if (@($images).Count -lt 2) {
    Download-Wallpapers
}

    Register-GuardianTask

    Start-ScheduledTask -TaskName $TaskName

    Write-Log 'Instalação concluída.'

    Send-Discord '🟢 Jesus Wallpaper Guardian instalado e iniciado.'

    Write-Host ''
    Write-Host 'Instalação concluída!' -ForegroundColor Green
    Write-Host "Local: $InstallDir"
}

# ============================================================
# STATUS
# ============================================================

function Show-Status {
    $images = Get-Wallpapers

    Write-Host ''
    Write-Host '========== STATUS ==========' -ForegroundColor Cyan

    Write-Host "Tarefa:       $(Get-TaskStatus)"
    Write-Host "Execução:     $(Get-State)"
    Write-Host "Imagens:      $($images.Count)"
    Write-Host "Wallpaper:    $(Get-CurrentWallpaper)"
    Write-Host "Log:          $LogFile"

    Write-Host '============================'
}

# ============================================================
# ALTERAR WEBHOOK
# ============================================================

function Change-Webhook {
    $url = Read-Host 'Nova URL do webhook (ENTER remove)'

    if ([string]::IsNullOrWhiteSpace($url)) {
        [IO.File]::WriteAllText(
            $WebhookFile,
            '',
            [Text.Encoding]::UTF8
        )

        Write-Host 'Webhook desativado.' -ForegroundColor Yellow
        return
    }

    if ($url -notmatch '^https://(discord\.com|discordapp\.com)/api/webhooks/\d+/[A-Za-z0-9_\-\.]+/?$') {
        Write-Host 'Webhook inválido.' -ForegroundColor Red
        return
    }

    [IO.File]::WriteAllText(
        $WebhookFile,
        $url.Trim(),
        [Text.Encoding]::UTF8
    )

    Write-Host 'Webhook atualizado.' -ForegroundColor Green
}

# ============================================================
# ATUALIZAÇÃO
# ============================================================

function Update-Guardian {
    Download-Wallpapers

    Write-Host 'Wallpapers atualizados!' -ForegroundColor Green

    Send-Discord '🔄 Wallpapers atualizados.'
}

# ============================================================
# DESINSTALAÇÃO
# ============================================================

function Uninstall-Guardian {
    Write-Host ''
    Write-Host 'Você está prestes a desinstalar o programa.' -ForegroundColor Yellow

    $confirmation = Read-Host 'Digite DESINSTALAR para confirmar'

    if ($confirmation -cne 'DESINSTALAR') {
        Write-Host 'Operação cancelada.'
        return $false
    }

    try {
        Stop-ScheduledTask `
            -TaskName $TaskName `
            -ErrorAction SilentlyContinue
    }
    catch {}

    try {
        Unregister-ScheduledTask `
            -TaskName $TaskName `
            -Confirm:$false `
            -ErrorAction SilentlyContinue
    }
    catch {}

    Set-WallpaperLock -Locked:$false

    Send-Discord '🔴 Jesus Wallpaper Guardian desinstalado.'

    Start-Sleep -Milliseconds 500

    Remove-Item `
        -LiteralPath $InstallDir `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue

    Write-Host 'Desinstalação concluída.' -ForegroundColor Green

    return $true
}

# ============================================================
# MENU ADMINISTRATIVO
# ============================================================

function Show-Menu {
    while ($true) {
        Write-Host ''
        Write-Host '====================================' -ForegroundColor Cyan
        Write-Host '       JESUS WALLPAPER GUARDIAN'
        Write-Host '====================================' -ForegroundColor Cyan

        Write-Host '1. Ver status'
        Write-Host '2. Pausar monitoramento'
        Write-Host '3. Retomar monitoramento'
        Write-Host '4. Bloquear alteração do wallpaper'
        Write-Host '5. Desbloquear alteração do wallpaper'
        Write-Host '6. Alterar webhook Discord'
        Write-Host '7. Atualizar wallpapers'
        Write-Host '8. Desinstalar'
        Write-Host '0. Sair'

        $choice = Read-Host 'Escolha'

        if ($choice -eq '0') {
            return
        }

        if ($choice -notin @('1','2','3','4','5','6','7','8')) {
            Write-Host 'Opção inválida.' -ForegroundColor Yellow
            continue
        }

        if (-not (Test-Password)) {
            continue
        }

        switch ($choice) {
            '1' {
                Show-Status
            }

            '2' {
                Set-State -Value 'PAUSED'
                Write-Host 'Monitoramento pausado.' -ForegroundColor Yellow
            }

            '3' {
                Set-State -Value 'RUNNING'
                Write-Host 'Monitoramento retomado.' -ForegroundColor Green
            }

            '4' {
                Set-WallpaperLock -Locked $true
                Write-Host 'Bloqueio ativado.' -ForegroundColor Green
            }

            '5' {
                Set-WallpaperLock -Locked $false
                Write-Host 'Bloqueio desativado.' -ForegroundColor Green
            }

            '6' {
                Change-Webhook
            }

            '7' {
                try {
                    Update-Guardian
                }
                catch {
                    Write-Host $_.Exception.Message -ForegroundColor Red
                    Write-Log 'Erro ao atualizar wallpapers.'
                }
            }

            '8' {
                $removed = Uninstall-Guardian

                if ($removed) {
                    return
                }
            }
        }
    }
}

# ============================================================
# PROCESSO DE MONITORAMENTO
# ============================================================

function Start-GuardianRuntime {
    Ensure-Directories

    Write-Log 'Monitoramento iniciado.'

    Send-Discord '🟢 Jesus Wallpaper Guardian iniciou no Windows.'

    $lastRotation = Get-Date
    $currentIndex = -1
    $lastApplied = ''

    while ($true) {
        try {
            if ((Get-State) -eq 'RUNNING') {
                $images = @(Get-Wallpapers)

                if ($images.Count -lt 2) {
                    Write-Log 'Wallpapers ausentes. Tentando baixar novamente.'

                    Download-Wallpapers
                    $images = @(Get-Wallpapers)
                }

                if ($images.Count -ge 2) {
                    $current = Get-CurrentWallpaper

                    $rotationDue = (
                        (Get-Date) - $lastRotation
                    ).TotalSeconds -ge $RotationSeconds

                    $changedExternally = (
                        -not [string]::IsNullOrWhiteSpace($lastApplied) -and
                        -not [string]::IsNullOrWhiteSpace($current) -and
                        $current -ne $lastApplied
                    )

                    if ($rotationDue) {
                        $currentIndex = ($currentIndex + 1) % $images.Count

                        $target = $images[$currentIndex].FullName

                        Set-Wallpaper -Path $target

                        $lastApplied = $target
                        $lastRotation = Get-Date

                        Write-Log "Wallpaper aplicado: $($images[$currentIndex].Name)"
                    }
                    elseif ($changedExternally -and
                        (Test-Path -LiteralPath $lastApplied)) {

                        Set-Wallpaper -Path $lastApplied

                        Write-Log 'Alteração externa detectada; wallpaper restaurado.'
                    }
                }
            }
        }
        catch {
            Write-Log "Erro no monitoramento: $($_.Exception.Message)"

            Send-Discord '⚠️ Erro no monitoramento. Consulte guardian.log.'
        }

        Start-Sleep -Seconds $MonitorSeconds
    }
}

# ============================================================
# EXECUÇÃO PRINCIPAL
# ============================================================

try {
    Ensure-Directories

    if ($Run) {
        Start-GuardianRuntime
        exit
    }

    if ($Install) {
        Install-Guardian
        Show-Menu
        exit
    }

    if (-not (Test-Path -LiteralPath $InstalledScript)) {
        Install-Guardian
    }
    else {
        Initialize-Webhook
    }

    Show-Menu
}
catch {
    Write-Log "Erro fatal: $($_.Exception.Message)"

    Write-Host "Erro: $($_.Exception.Message)" -ForegroundColor Red

    Send-Discord '❌ Jesus Wallpaper Guardian encontrou um erro fatal.'

    Read-Host 'Pressione ENTER para sair'
}
