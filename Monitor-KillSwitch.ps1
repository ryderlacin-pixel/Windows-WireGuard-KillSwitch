# Simple monitor (called by scheduled task)
# The kill switch is primarily the firewall rules.
# This script just logs status. The blocks stay in place when the tunnel is down.

$Log = "C:\WireGuard-Clean\monitor.log"
$ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$tunnel = "WireGuardTunnel`$wgcf-clean"

$svc = Get-Service $tunnel -ErrorAction SilentlyContinue
$status = if ($svc) { $svc.Status } else { "NotInstalled" }

Add-Content -Path $Log -Value "[$ts] Tunnel status: $status"

# Optional: if tunnel is down for a long time you could re-apply rules here,
# but the firewall rules already enforce the kill switch independently.
exit 0
