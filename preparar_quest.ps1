# =============================================================
#  Prepara una Meta Quest nueva e instala toda la configuracion
#  (Vim + Neovim + Nerd Font + Oh my tmux) en su Termux.
#
#  Antes, en la Quest (dentro de Termux):
#      pkg install openssh
#      passwd        (pon una contrasena)
#      whoami        (anota el usuario, ej. u0_a123)
#      sshd
#  y conecta la Quest al PC por USB con el modo desarrollador activado.
#
#  Uso (PowerShell, en esta carpeta):
#      powershell -ExecutionPolicy Bypass -File .\preparar_quest.ps1 -Ip <IP_DE_LA_QUEST> -Usuario <USUARIO_TERMUX>
# =============================================================

param(
    [Parameter(Mandatory = $true)][string]$Ip,
    [Parameter(Mandatory = $true)][string]$Usuario,
    [int]$Puerto = 8022
)

$ErrorActionPreference = 'Stop'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Destino = "$Usuario@$Ip"

function Ok($m)   { Write-Host "[ OK ] $m" -ForegroundColor Green }
function Info($m) { Write-Host "[>>>] $m" -ForegroundColor Cyan }
function Warn($m) { Write-Host "[ !! ] $m" -ForegroundColor Yellow }
function Fail($m) { Write-Host "[FAIL] $m" -ForegroundColor Red; exit 1 }

foreach ($p in 'vimconfig', 'lazyconfig', 'install_quest.sh') {
    if (-not (Test-Path (Join-Path $Here $p))) { Fail "No encuentro $p en $Here" }
}

# ---------- 1. adb: desactivar el phantom process killer ----------
$Adb = $null
$cmd = Get-Command adb -ErrorAction SilentlyContinue
if ($cmd) { $Adb = $cmd.Source }
elseif (Test-Path "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe") {
    $Adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
}

$AdbOk = $false
if ($Adb) {
    $devs = & $Adb devices | Select-String -Pattern "`tdevice$"
    if ($devs) {
        $AdbOk = $true
        Info "Desactivando el phantom process killer de Android..."
        & $Adb shell settings put global settings_enable_monitor_phantom_procs false
        & $Adb shell device_config set_sync_disabled_for_tests persistent
        & $Adb shell device_config put activity_manager max_phantom_processes 2147483647
        Ok "Termux ya no se cerrara con 'signal 9'"
        # Que la Quest no se suspenda aunque no la lleves puesta
        & $Adb shell am broadcast -a com.oculus.vrpowermanager.prox_close | Out-Null
        Ok "Quest en modo 'puesta' durante la instalacion"
    } else {
        Warn "adb no ve ninguna Quest autorizada (conecta el USB y acepta 'Permitir depuracion USB')."
    }
} else {
    Warn "No encuentro adb.exe."
}
if (-not $AdbOk) {
    $r = Read-Host "Sin adb, Android puede matar Termux a mitad de la instalacion. Seguir igualmente? (s/N)"
    if ($r -ne 's') { exit 1 }
}

# ---------- 2. Llave SSH (para no escribir la contrasena cada vez) ----------
$Key = "$env:USERPROFILE\.ssh\id_ed25519"
if (-not (Test-Path "$Key.pub")) {
    Info "Creando llave SSH..."
    New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh" | Out-Null
    ssh-keygen -t ed25519 -N '""' -f $Key | Out-Null
}
Info "Copiando la llave a la Quest (te pedira la contrasena de Termux una vez)..."
Get-Content "$Key.pub" | ssh -p $Puerto -o StrictHostKeyChecking=accept-new $Destino "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && sort -u -o ~/.ssh/authorized_keys ~/.ssh/authorized_keys && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys"
if ($LASTEXITCODE -ne 0) { Fail "No pude conectar por SSH. Esta 'sshd' corriendo en la Quest?" }
Ok "Llave copiada"

# ---------- 3. Copiar la configuracion ----------
Info "Copiando la configuracion a la Quest..."
ssh -p $Puerto $Destino "mkdir -p ~/miconfiguracionvim"
scp -q -P $Puerto -r "$Here\vimconfig" "$Here\lazyconfig" "$Here\install_quest.sh" "${Destino}:~/miconfiguracionvim/"
if ($LASTEXITCODE -ne 0) { Fail "Fallo la copia con scp" }
# Por si el .sh se guardo con saltos de linea de Windows
ssh -p $Puerto $Destino "sed -i 's/\r$//' ~/miconfiguracionvim/install_quest.sh"
Ok "Configuracion copiada en ~/miconfiguracionvim"

# ---------- 4. Ejecutar el instalador ----------
Info "Ejecutando el instalador en la Quest (tarda varios minutos)..."
ssh -t -o ServerAliveInterval=15 -p $Puerto $Destino "bash ~/miconfiguracionvim/install_quest.sh"
$Res = $LASTEXITCODE

# ---------- 5. Dejar el sensor de proximidad normal ----------
if ($AdbOk) { & $Adb shell am broadcast -a com.oculus.vrpowermanager.automation_disable | Out-Null }

if ($Res -eq 0) { Ok "Listo. En la Quest: vim, nvim y tmux configurados." }
else { Fail "El instalador fallo (codigo $Res). Puedes volver a lanzar este script: se salta lo ya hecho." }
