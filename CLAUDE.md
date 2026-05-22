# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A single PowerShell script (`shizuku-watch.ps1`) that monitors USB connections and automatically starts Shizuku on an Android phone via ADB. No build system, no tests, no dependencies beyond `adb.exe` in PATH.

## Running the Script

```powershell
# Run directly (foreground, with visible output)
powershell -ExecutionPolicy Bypass -File shizuku-watch.ps1

# Run in background (as it's meant to operate)
Start-Process powershell -ArgumentList "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PWD\shizuku-watch.ps1`""

# Check if running
Get-WmiObject Win32_Process | Where-Object { $_.CommandLine -match "shizuku-watch" }

# Kill all instances
Get-WmiObject Win32_Process | Where-Object { $_.CommandLine -match "shizuku-watch" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
```

## Key Constraints

- **Never zero `development_settings_enabled`** — disables Developer Options entirely, requires 7x Build Number tap to restore.
- **Never zero `adb_enabled` after starting Shizuku** — Shizuku 13+ monitors adbd and exits when adbd dies. There is no workaround.
- **Shizuku lib path is dynamic** — always resolve via `adb shell pm path moe.shizuku.privileged.api`, never hardcode. The path contains random hashes that change on every Shizuku reinstall/update.
- **Cable disconnect does not kill Shizuku** — as long as `adb_enabled=1`, adbd keeps running and Shizuku stays alive without a physical USB connection.

## Architecture

Single infinite polling loop:

```
while(true) {
  Get-ConnectedDevice        → adb devices (filtered by $DeviceSerial)
  if device found + cooldown expired:
    Get-ShizukuLibPath       → pm path → derive lib/arm64/libshizuku.so
    Start-Shizuku            → adb shell <libPath>, verify via ps -A | grep shizuku_server
  sleep $PollingIntervalSec
}
```

Parameters (all have defaults, no config file needed):
- `$DeviceSerial` — filter to specific phone; empty = any phone
- `$PollingIntervalSec` — default 3s
- `$CooldownSec` — default 60s, prevents re-triggering on the same connection

## Task Scheduler Integration

Two scheduled tasks (must be registered as Administrator):
- `ShizukuWatch` — AtLogon trigger, starts script at Windows login
- `ShizukuWatchdog` — repeats every 3 minutes, restarts script if not running

Log file: `shizuku-watch.log` in the script directory (gitignored).

## Target Environment

- Device: Pixel 8, serial `44111FDJG000E8`, Android 14/15
- Shizuku 13+
- BYOD setup with Intune work profile — `adb_enabled=1` causes Intune non-compliance (Teams/Outlook blocked), but Intune cannot force-set the flag on BYOD
