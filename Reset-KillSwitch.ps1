#Requires -RunAsAdministrator
# Clean recovery / uninstall for the Clean WireGuard Kill Switch
# Restores internet by removing rules and the tunnel. No nuclear resets.

$ErrorActionPreference = "Continue"
$InstallDir = "C:\WireGuard-Clean"
$TunnelName = "wgcf-clean"
$wgExe = "${env:ProgramFiles}\WireGuard\wireguard.exe"

Write-Host "Resetting Clean WireGuard Kill Switch..." -ForegroundColor Cyan

# 1. Remove scheduled task
Unregister-ScheduledTask -TaskName "CleanKS-Monitor" -Confirm:$false -ErrorAction SilentlyContinue
Write-Host "[OK] Monitor task removed" -ForegroundColor Green

# 2. Stop and uninstall tunnel
if (Test-Path $wgExe) {
    & $wgExe /uninstalltunnelservice $TunnelName 2>$null
    Write-Host "[OK] Tunnel service removed" -ForegroundColor Green
}

# 3. Remove firewall rules
Get-NetFirewallRule -DisplayName "CleanKS-*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
Write-Host "[OK] Firewall rules removed" -ForegroundColor Green

# 4. Optional: clean directory (comment out if you want to keep config)
# Remove-Item $InstallDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "Internet should be restored." -ForegroundColor Green
Write-Host "If it still feels stuck, reboot once." -ForegroundColor Yellow
Write-Host "Done." -ForegroundColor Cyan
