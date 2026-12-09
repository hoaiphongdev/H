# ============================================================
#  up.ps1 — Bật H + dashboard bằng một lệnh  (just up)
#    1. Nếu server chưa chạy: mở cửa sổ mới chạy start-server.ps1
#    2. Chờ server sẵn sàng (/health)
#    3. Chạy dashboard H Control ở cửa sổ hiện tại (tự mở trình duyệt)
# ============================================================
param([switch]$NoBrowser)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\config.ps1"

function Test-Health {
    try { return (Invoke-RestMethod "http://127.0.0.1:$Port/health" -TimeoutSec 2).status -eq 'ok' } catch { return $false }
}

if (Get-Process llama-server -ErrorAction SilentlyContinue) {
    Write-Host "Server H đang chạy." -ForegroundColor Green
} else {
    Write-Host "Khởi động server H trong cửa sổ mới..." -ForegroundColor Cyan
    Start-Process powershell -WorkingDirectory $PSScriptRoot -ArgumentList @(
        "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", (Join-Path $PSScriptRoot "start-server.ps1"))
}

Write-Host -NoNewline "Chờ server sẵn sàng"
$deadline = (Get-Date).AddMinutes(10)   # lần đầu có thể phải tải model ~20GB
while (-not (Test-Health)) {
    if ((Get-Date) -gt $deadline) { Write-Host ""; throw "Server không lên sau 10 phút — xem cửa sổ start-server." }
    Write-Host -NoNewline "."; Start-Sleep 2
}
Write-Host " OK" -ForegroundColor Green

# Dashboard đang chạy rồi thì chỉ mở trình duyệt
$monitorUp = $false
try { Invoke-WebRequest "http://localhost:8090/api/keys" -UseBasicParsing -TimeoutSec 2 | Out-Null; $monitorUp = $true } catch {}
if ($monitorUp) {
    Write-Host "Dashboard đang chạy: http://localhost:8090" -ForegroundColor Green
    if (-not $NoBrowser) { Start-Process "http://localhost:8090/" }
} else {
    $args2 = @(); if ($NoBrowser) { $args2 += "-NoBrowser" }
    & (Join-Path $PSScriptRoot "monitor.ps1") @args2
}
