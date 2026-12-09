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

# Nhiều key (quản lý ở http://localhost:8090/keys): keys.json -> .apikeys (mỗi dòng 1 key)
$keysJson = Join-Path $Root "keys.json"
$keyList  = Join-Path $Root ".apikeys"
$useKeyFile = $false
if (Test-Path $keysJson) {
    $parsed = (Get-Content $keysJson -Raw -Encoding UTF8) | ConvertFrom-Json
    $lines = foreach ($k in $parsed) { if ($k.enabled) { "# $($k.name -replace '[\r\n]', ' ')"; $k.key } }
    [IO.File]::WriteAllText($keyList, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
    $useKeyFile = $true
    Write-Host ("Keys    : {0} key đang bật (keys.json)" -f (@($parsed | Where-Object { $_.enabled }).Count)) -ForegroundColor Cyan
}

if ($P.Source[0] -eq "-m" -and -not (Test-Path $P.Source[1])) { throw "Không thấy file model: $($P.Source[1])" }
$srvArgs = $P.Source + @(
    "--alias", $AgentName,
    "--host", "127.0.0.1",
    "--port", $Port,
    "-c", $CtxSize,
    "-np", $Parallel,
    "-t", $Threads,
    "-ub", $BatchSize,
    "--load-mode", $P.LoadMode,   # theo profile: none (Qwen3.5, nhanh nhất) / mmap (Qwen4, engram trên SSD)
    # Không đặt -ngl: để --fit (mặc định) tự chia GPU/RAM, đẩy MoE experts ra RAM khi thiếu VRAM.
    "--jinja",          # chat template chuẩn -> tool calling cho OpenCode/agent
    "--metrics"
)
if ($useKeyFile)       { $srvArgs += @("--api-key-file", $keyList) }
else                   { $srvArgs += @("--api-key", $apiKey) }
if ($NCpuMoe -ge 0)    { $srvArgs += @("--n-cpu-moe", $NCpuMoe) }
$srvArgs += $P.Extra
if (-not $EnableVision) { $srvArgs += "--no-mmproj" }

New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$log = Join-Path $LogDir ("server-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".log")

Write-Host "Agent   : $AgentName" -ForegroundColor Cyan
Write-Host "Model   : $ModelRepo  (profile $ModelProfile · $Parallel slot · context $CtxSize)" -ForegroundColor Cyan
Write-Host "Local   : http://127.0.0.1:$Port   (web chat + API /v1)" -ForegroundColor Cyan
Write-Host "Log     : $log"
Write-Host "Lần đầu sẽ tải model (~21GB) — chờ đến khi thấy 'server is listening'.`n"

# Ghi log ra file đồng thời hiện trên màn hình. Ctrl+C để dừng.
# (llama-server ghi log ra stderr; PowerShell 5.1 không được dừng vì việc đó)
$ErrorActionPreference = "Continue"
& $serverExe @srvArgs 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log
