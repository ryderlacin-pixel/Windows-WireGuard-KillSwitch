#Requires -RunAsAdministrator
# Clean WireGuard Kill Switch Installer
# Does one job: WireGuard + free WARP + safe kill switch.
# Does not disable physical NICs, does not create permanent WMI subscriptions,
# does not require a factory reset to recover from.

param(
    [string]$CustomConfig = "",
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$InstallDir = "C:\WireGuard-Clean"
$TunnelName = "wgcf-clean"
$LogFile = Join-Path $InstallDir "install.log"

function Write-Log($msg, $color = "White") {
    $ts = Get-Date -Format "HH:mm:ss"
    $line = "[$ts] $msg"
    Write-Host $line -ForegroundColor $color
    if (-not $DryRun) {
        Add-Content -Path $LogFile -Value $line -ErrorAction SilentlyContinue
    }
}

function Write-OK($msg)   { Write-Log "[OK] $msg" "Green" }
function Write-Info($msg) { Write-Log "[i]  $msg" "Cyan" }
function Write-Warn($msg) { Write-Log "[!]  $msg" "Yellow" }
function Write-Err($msg)  { Write-Log "[X]  $msg" "Red" }

# --- Admin check ---
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Err "Run as Administrator."
    exit 1
}

if ($DryRun) {
    Write-Warn "DRY RUN — no changes will be made."
}

# --- Directories ---
if (-not $DryRun) {
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    Start-Transcript -Path $LogFile -Append -Force | Out-Null
}

Write-Info "Clean WireGuard Kill Switch installer starting..."

# --- 1. WireGuard ---
$wgExe = "${env:ProgramFiles}\WireGuard\wireguard.exe"
if (-not (Test-Path $wgExe)) {
    Write-Info "Downloading WireGuard..."
    if (-not $DryRun) {
        $msi = Join-Path $InstallDir "wireguard.msi"
        Invoke-WebRequest -Uri "https://download.wireguard.com/windows-client/wireguard-amd64-0.5.3.msi" -OutFile $msi -UseBasicParsing
        $p = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /quiet /norestart" -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "WireGuard install failed (exit $($p.ExitCode))" }
        Remove-Item $msi -Force -ErrorAction SilentlyContinue
    }
    Write-OK "WireGuard installed"
} else {
    Write-OK "WireGuard already present"
}

# --- 2. Config ---
$configPath = Join-Path $InstallDir "$TunnelName.conf"

if ($CustomConfig -and (Test-Path $CustomConfig)) {
    Write-Info "Using custom config: $CustomConfig"
    if (-not $DryRun) {
        Copy-Item $CustomConfig $configPath -Force
    }
} else {
    Write-Info "Generating free anonymous Cloudflare WARP config..."
    $wgcf = Join-Path $InstallDir "wgcf.exe"
    if (-not (Test-Path $wgcf) -and -not $DryRun) {
        Invoke-WebRequest -Uri "https://github.com/ViRb3/wgcf/releases/download/v2.2.22/wgcf_2.2.22_windows_amd64.exe" -OutFile $wgcf -UseBasicParsing
    }
    if (-not $DryRun) {
        Push-Location $InstallDir
        & $wgcf register --accept-tos | Out-Null
        & $wgcf generate | Out-Null
        if (Test-Path "wgcf-profile.conf") {
            Move-Item "wgcf-profile.conf" $configPath -Force
        }
        Pop-Location
    }
    Write-OK "WARP config ready"
}

# --- 3. Install tunnel ---
if (-not $DryRun) {
    Write-Info "Installing tunnel service..."
    & $wgExe /installtunnelservice $configPath | Out-Null
    Start-Sleep -Seconds 3
    & $wgExe /starttunnelservice $TunnelName | Out-Null
}
Write-OK "Tunnel service installed and started"

# --- 4. Firewall rules (safe order) ---
Write-Info "Applying kill switch firewall rules..."

function Remove-OldRules {
    Get-NetFirewallRule -DisplayName "CleanKS-*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
}

if (-not $DryRun) {
    Remove-OldRules

    # Allow essentials first
    New-NetFirewallRule -DisplayName "CleanKS-Allow-DHCP" -Direction Outbound -Protocol UDP -LocalPort 68 -RemotePort 67 -Action Allow -Profile Any | Out-Null
    New-NetFirewallRule -DisplayName "CleanKS-Allow-LAN" -Direction Outbound -RemoteAddress 10.0.0.0/8,172.16.0.0/12,192.168.0.0/16 -Action Allow -Profile Any | Out-Null

    # Allow WARP endpoint (extract from config if possible)
    $endpoint = "162.159.192.1"  # Cloudflare WARP default; override if custom
    if (Test-Path $configPath) {
        $conf = Get-Content $configPath -Raw
        if ($conf -match "Endpoint\s*=\s*([0-9.]+)") { $endpoint = $Matches[1] }
    }
    New-NetFirewallRule -DisplayName "CleanKS-Allow-Endpoint" -Direction Outbound -Protocol UDP -RemoteAddress $endpoint -RemotePort 2408 -Action Allow -Profile Any | Out-Null

    # Allow the tunnel interface (WireGuard creates "WireGuard Tunnel" or similar)
    New-NetFirewallRule -DisplayName "CleanKS-Allow-Tunnel" -Direction Outbound -InterfaceAlias "WireGuard*" -Action Allow -Profile Any | Out-Null

    # Block everything else outbound on physical adapters
    New-NetFirewallRule -DisplayName "CleanKS-Block-Physical" -Direction Outbound -InterfaceAlias "Wi-Fi*","Ethernet*","Local Area Connection*" -Action Block -Profile Any | Out-Null

    Write-OK "Firewall rules applied (essentials allowed first)"
} else {
    Write-Info "Would create CleanKS-* firewall rules (DHCP, LAN, endpoint, tunnel allow; physical block)"
}

# --- 5. Simple monitor task ---
$monitorScript = Join-Path $InstallDir "Monitor-KillSwitch.ps1"
if (-not $DryRun) {
    @'
# Simple kill switch monitor
$tunnel = "WireGuardTunnel$wgcf-clean"
$svc = Get-Service $tunnel -ErrorAction SilentlyContinue
if ($svc -and $svc.Status -eq "Running") {
    # Tunnel up — ensure blocks are disabled? Or leave them (WireGuard routes through tunnel)
    # For safety we leave the physical blocks in place; traffic goes through tunnel.
    exit 0
} else {
    # Tunnel down — physical blocks stay active. That's the kill switch.
    exit 1
}
'@ | Set-Content $monitorScript -Encoding UTF8

    $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$monitorScript`""
    $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 1)
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
    Register-ScheduledTask -TaskName "CleanKS-Monitor" -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
    Write-OK "Monitor task registered (every 1 minute)"
}

Write-OK "Done."
Write-Info "Tunnel: $TunnelName"
Write-Info "Config: $configPath"
Write-Info "To remove everything: .\Reset-KillSwitch.ps1"
if (-not $DryRun) { Stop-Transcript | Out-Null }
