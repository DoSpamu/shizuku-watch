# shizuku-watch.ps1
# Automatycznie startuje Shizuku przez ADB gdy telefon zostanie podlaczony przez USB.
#
# WYMAGANIA:
#   - adb.exe dostepne w PATH (Android Platform Tools)
#   - RSA fingerprint PC zaakceptowany wczesniej na telefonie
#   - USB Debugging wlaczone na telefonie (developer options)

param(
    [int]$PollingIntervalSec = 3,
    [int]$CooldownSec = 60,
    [string]$DeviceSerial = "44111FDJG000E8"
)

$LogFile = Join-Path $PSScriptRoot "shizuku-watch.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$timestamp] [$Level] $Message"
    Write-Host $line
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
}

function Get-ConnectedDevice {
    $output = & adb devices 2>$null
    $allDevices = $output | Select-String "^\S+\s+device$"

    if (-not $allDevices) {
        return $null
    }

    if ($DeviceSerial -ne "") {
        $matched = $allDevices | Where-Object { $_ -match "^$DeviceSerial\s+device$" }
        return $matched
    }

    return $allDevices | Select-Object -First 1
}

function Invoke-Adb {
    param([string[]]$Arguments)
    if ($DeviceSerial -ne "") {
        return & adb -s $DeviceSerial @Arguments 2>$null
    }
    return & adb @Arguments 2>$null
}

function Get-ShizukuLibPath {
    $pmOut = Invoke-Adb @("shell", "pm", "path", "moe.shizuku.privileged.api")
    if (-not $pmOut) {
        Write-Log "pm path nie zwrocil wyniku - czy Shizuku jest zainstalowane?" "ERROR"
        return $null
    }
    # "package:/data/app/~~.../base.apk" -> "/data/app/~~.../lib/arm64/libshizuku.so"
    $apkPath = ($pmOut -replace "package:", "").Trim()
    return $apkPath -replace "base\.apk", "lib/arm64/libshizuku.so"
}

function Start-Shizuku {
    $libPath = Get-ShizukuLibPath
    if (-not $libPath) { return $false }

    Write-Log "Uruchamiam Shizuku: $libPath"
    Invoke-Adb @("shell", $libPath) | Out-Null
    Start-Sleep -Seconds 2

    # weryfikacja: czy proces shizuku_server istnieje
    $check = Invoke-Adb @("shell", "ps", "-A")
    if ($check -match "shizuku_server") {
        Write-Log "Shizuku uruchomiony i odpowiada."
        return $true
    }
    Write-Log "Shizuku nie odpowiada po starcie." "WARN"
    return $false
}

# --- START ---

Write-Log "=== shizuku-watch uruchomiony ==="

if ($DeviceSerial -ne "") {
    Write-Log "Filtrowanie po serialu: $DeviceSerial (inne telefony ignorowane)"
} else {
    Write-Log "UWAGA: brak serialu - skrypt reaguje na kazdy podlaczony telefon"
}

Write-Log "Czekam na podlaczenie telefonu przez USB..."

$lastRunTime = [DateTime]::MinValue

while ($true) {
    $device = Get-ConnectedDevice

    if ($device) {
        $secondsSinceLastRun = ([DateTime]::Now - $lastRunTime).TotalSeconds

        if ($secondsSinceLastRun -gt $CooldownSec) {
            Write-Log "Telefon wykryty: $device"

            $shizukuOk = Start-Shizuku

            if ($shizukuOk) {
                Write-Log "Gotowe. Shizuku aktywny - Skvalex moze nagrywa."
            } else {
                Write-Log "Shizuku nie startowal - sprawdz czy USB Debugging jest wlaczone na telefonie." "ERROR"
            }

            $lastRunTime = [DateTime]::Now
        }
    }

    Start-Sleep -Seconds $PollingIntervalSec
}

# --- AUTOSTART (uruchom ponizsze komendy raz w PowerShell jako Administrator) ---
#
# $action  = New-ScheduledTaskAction -Execute "powershell.exe" `
#                -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`""
# $trigger = New-ScheduledTaskTrigger -AtLogOn
# $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 0)
# Register-ScheduledTask -TaskName "ShizukuWatch" -Action $action -Trigger $trigger `
#                         -Settings $settings -RunLevel Highest -Force
# Write-Host "Zadanie dodane do autostartu."
