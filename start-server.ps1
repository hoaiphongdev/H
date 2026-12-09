# ============================================================
#  start-server.ps1 — Chạy llama-server trên máy chủ
#    - Chỉ nghe 127.0.0.1 (an toàn): ra ngoài qua expose.ps1
#    - Bắt buộc API key cho mọi request /v1/...
#    - Có sẵn giao diện chat web tại http://127.0.0.1:<port>
# ============================================================
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\config.ps1"

$serverExe = Join-Path $BinDir "llama-server.exe"
if (-not (Test-Path $serverExe)) { throw "Chưa có llama-server. Chạy .\setup.ps1 trước." }
if (-not (Test-Path $ApiKeyFile)) { throw "Chưa có API key. Chạy .\setup.ps1 trước." }
$apiKey = (Get-Content $ApiKeyFile -Raw).Trim()

$srvArgs = @(
    "-hf", $ModelRepo,
    "--alias", $AgentName,
    "--host", "127.0.0.1",
    "--port", $Port,
    "--api-key", $apiKey,
    "-c", $CtxSize,
    "-np", $Parallel,
    "-t", $Threads,
    "-ub", $BatchSize,
    "--load-mode", "none",   # llama.cpp khuyên dùng khi experts nằm ở RAM (thay vì mmap)
    # Không đặt -ngl: để --fit (mặc định) tự chia GPU/RAM, đẩy MoE experts ra RAM khi thiếu VRAM.
    "--jinja",          # chat template chuẩn -> tool calling cho OpenCode/agent
    "--metrics"
)
if ($NCpuMoe -ge 0)    { $srvArgs += @("--n-cpu-moe", $NCpuMoe) }
if (-not $EnableVision) { $srvArgs += "--no-mmproj" }

New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$log = Join-Path $LogDir ("server-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".log")

Write-Host "Agent   : $AgentName" -ForegroundColor Cyan
Write-Host "Model   : $ModelRepo" -ForegroundColor Cyan
Write-Host "Local   : http://127.0.0.1:$Port   (web chat + API /v1)" -ForegroundColor Cyan
Write-Host "Log     : $log"
Write-Host "Lần đầu sẽ tải model (~21GB) — chờ đến khi thấy 'server is listening'.`n"

# Ghi log ra file đồng thời hiện trên màn hình. Ctrl+C để dừng.
# (llama-server ghi log ra stderr; PowerShell 5.1 không được dừng vì việc đó)
$ErrorActionPreference = "Continue"
& $serverExe @srvArgs 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log
