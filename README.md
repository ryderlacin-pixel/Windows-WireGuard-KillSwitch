# Clean WireGuard Kill Switch (Windows)

A minimal, safe, and readable PowerShell setup for WireGuard + free Cloudflare WARP with a proper kill switch.

**No 9 recovery layers. No WMI permanent subscriptions. No factory-reset energy.**

## What it does

1. Installs WireGuard if missing
2. Generates a free anonymous Cloudflare WARP config with `wgcf`
3. Installs the tunnel
4. Applies careful Windows Firewall rules that block traffic when the tunnel is down
5. Sets up one simple scheduled task monitor

## Safety design

- Never touches physical NIC bindings or disables adapters
- Always allows DHCP, the WARP endpoint, and LAN traffic **before** any blocks
- Fail-open by default (if something goes wrong, internet stays open)
- Easy one-command reset
- Dry-run mode that changes nothing

## Usage

Run PowerShell as Administrator:

```powershell
# Preview only (changes nothing)
.\Install-CleanWGKillSwitch.ps1 -DryRun

# Full install
.\Install-CleanWGKillSwitch.ps1

# Custom config instead of WARP
.\Install-CleanWGKillSwitch.ps1 -CustomConfig "C:\path\to\config.conf"
```

## Reset / Uninstall

```powershell
.\Reset-KillSwitch.ps1
```

This removes the firewall rules, stops the monitor task, and uninstalls the tunnel. Your internet comes back.

## Files

- `Install-CleanWGKillSwitch.ps1` — main installer
- `Monitor-KillSwitch.ps1` — simple status checker (run by scheduled task)
- `Reset-KillSwitch.ps1` — clean recovery

## Requirements

- Windows 10/11
- PowerShell 5.1+ (built-in)
- Administrator rights

---

This is the version that doesn't try to become sentient.  
Test in a VM first if you're paranoid. Or don't. It won't vanish your network adapters.
