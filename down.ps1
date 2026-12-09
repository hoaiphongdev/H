# ============================================================
#  down.ps1 — Tắt server H và dashboard  (just down)
# ============================================================
$srv = Get-Process llama-server -ErrorAction SilentlyContinue
if ($srv) { $srv | Stop-Process -Force; Write-Host "Đã tắt server H." -ForegroundColor Yellow }
else { Write-Host "Server H không chạy." }

$mon = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -match 'monitor\.ps1|up\.ps1' -and $_.ProcessId -ne $PID }
if ($mon) { $mon | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }; Write-Host "Đã tắt dashboard." -ForegroundColor Yellow }
else { Write-Host "Dashboard không chạy." }
