# ============================================================
#  monitor.ps1 — Dashboard theo dõi H (chart + cảnh báo), chạy trên MÁY CHỦ
#
#  Chạy:  powershell -ExecutionPolicy Bypass -File .\monitor.ps1
#  Mở:    http://localhost:8090   (tự mở trình duyệt)
#
#  Nguồn dữ liệu (mỗi 2 giây):
#    - llama-server /health, /metrics, /slots  (dùng API key trong .apikey)
#    - file log mới nhất trong logs\           (tốc độ từng request, cảnh báo, lỗi)
#    - Windows perf counters                    (GPU %, VRAM, RAM)
#  Chỉ nghe localhost — API key không bao giờ gửi ra trình duyệt.
# ============================================================
param(
    [int]$MonitorPort = 8090,
    [switch]$NoBrowser
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\config.ps1"

$ApiKey   = (Get-Content $ApiKeyFile -Raw).Trim()
$Base     = "http://127.0.0.1:$Port"
$AuthHdr  = @{ Authorization = "Bearer $ApiKey" }
$HtmlPath = Join-Path $PSScriptRoot "monitor\app.html"   # 1 trang: Tổng quan + API keys

# ---- Tổng VRAM: hỏi llama.cpp (registry Windows báo sai với card >8GB) ----
$VramTotalGB = 0
try {
    $dev = & (Join-Path $BinDir "llama-server.exe") --list-devices 2>&1 | Out-String
    if ($dev -match '\((\d+) MiB') { $VramTotalGB = [math]::Round([double]$matches[1] / 1024, 2) }
} catch {}

$S = @{
    file     = $null; pos = 0; start = $null; partial = ""
    tasks    = @{}
    requests = New-Object System.Collections.ArrayList
    live     = New-Object System.Collections.ArrayList
    events   = New-Object System.Collections.ArrayList
    samples  = New-Object System.Collections.ArrayList
    latest   = $null
}

function ConvertTo-Ms([datetime]$t) { ([DateTimeOffset]$t).ToUnixTimeMilliseconds() }

function Add-Capped($list, $item, [int]$cap) {
    [void]$list.Add($item)
    while ($list.Count -gt $cap) { $list.RemoveAt(0) }
}

# "8.22.221.043" -> giây kể từ lúc server khởi động (… giờ.phút.giây.ms.µs)
function ConvertFrom-Offset([string]$s) {
    $p = $s.Split('.')
    $sec = [double]$p[-2] / 1000 + [double]$p[-1] / 1000000
    $mult = 1
    for ($i = $p.Count - 3; $i -ge 0; $i--) { $sec += [double]$p[$i] * $mult; $mult *= 60 }
    return $sec
}

function Update-Log {
    $all = @(Get-ChildItem (Join-Path $LogDir "server-*.log") -ErrorAction SilentlyContinue | Sort-Object LastWriteTime)
    if (-not $all.Count) { return }
    $f = $all[-1]
    # Lần đầu: đọc tối đa 10 file log trước đó để chart còn lịch sử qua các lần khởi động lại server
    if (-not $S.file -and $all.Count -gt 1) {
        foreach ($old in ($all | Select-Object -SkipLast 1 | Select-Object -Last 10)) {
            $S.file = $old.FullName; $S.pos = 0; $S.partial = ""; $S.tasks = @{}
            try { $S.start = [datetime]::ParseExact($old.BaseName.Substring(7), "yyyyMMdd-HHmmss", $null) } catch { $S.start = $old.CreationTime }
            $lines = [IO.File]::ReadAllLines($old.FullName, [Text.Encoding]::UTF8)
            foreach ($l in $lines) { Read-LogLine $l }
        }
        $S.file = "(history)"
    }
    if ($f.FullName -ne $S.file) {
        $S.file = $f.FullName; $S.pos = 0; $S.partial = ""; $S.tasks = @{}
        try { $S.start = [datetime]::ParseExact($f.BaseName.Substring(7), "yyyyMMdd-HHmmss", $null) }
        catch { $S.start = $f.CreationTime }
    }
    $fs = [IO.File]::Open($S.file, 'Open', 'Read', 'ReadWrite,Delete')
    try {
        if ($fs.Length -lt $S.pos) { $S.pos = 0 }
        if ($fs.Length -eq $S.pos) { return }
        [void]$fs.Seek($S.pos, 'Begin')
        $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)
        $text = $S.partial + $sr.ReadToEnd()
        $S.pos = $fs.Length
    } finally { $fs.Close() }

    $lines = $text -split "`r?`n"
    $S.partial = $lines[-1]
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { Read-LogLine $lines[$i] }
}

function Read-LogLine([string]$line) {
    if ($line -notmatch '^(\d+(?:\.\d+){3,})\s+([IWE])\s+\S+\s+(.*)$') { return }
    $t = $S.start.AddSeconds((ConvertFrom-Offset $matches[1]))
    $lvl = $matches[2]; $msg = $matches[3].Trim()
    $ms = ConvertTo-Ms $t

    if ($lvl -ne 'I') {
        Add-Capped $S.events @{ t = $ms; level = $lvl; msg = ($msg -replace '^operator\(\):\s*', '') } 300
        return
    }
    if ($msg -match 'listening on') { Add-Capped $S.events @{ t = $ms; level = 'S'; msg = 'Server ready'; code = 'ready' } 300; return }
    if ($msg -match "load_model: loading model '([^']+)'") { Add-Capped $S.events @{ t = $ms; level = 'S'; msg = "Loading model $($matches[1])"; code = 'loading'; arg = $matches[1] } 300; return }
    if ($msg -match 'cleaning up before exit') { Add-Capped $S.events @{ t = $ms; level = 'S'; msg = 'Server stopped'; code = 'stopped' } 300; return }

    if ($msg -match 'launch_slot_: id\s+(\d+) \| task (\d+)') {
        $S.tasks[$matches[2]] = @{ slot = [int]$matches[1]; task = [int]$matches[2]; t = $ms }
        return
    }
    if ($msg -match 'id\s+(\d+) \| task (\d+) \| n_gen =\s+(\d+), tg =\s+([\d.]+) t/s, tg_3s =\s+([\d.]+)') {
        Add-Capped $S.live @{ t = $ms; slot = [int]$matches[1]; n = [int]$matches[3]; tg = [double]$matches[5] } 900
        return
    }
    if ($msg -match 'task (\d+) \| prompt eval time =\s+([\d.]+) ms /\s+(\d+) tokens.*?([\d.]+) tokens per second') {
        $k = $matches[1]; if (-not $S.tasks[$k]) { $S.tasks[$k] = @{ task = [int]$k; t = $ms } }
        $S.tasks[$k].promptMs = [double]$matches[2]; $S.tasks[$k].promptN = [int]$matches[3]; $S.tasks[$k].promptTps = [double]$matches[4]
        return
    }
    if ($msg -match 'task (\d+) \|\s+eval time =\s+([\d.]+) ms /\s+(\d+) tokens.*?([\d.]+) tokens per second') {
        $k = $matches[1]; if ($S.tasks[$k]) { $S.tasks[$k].genMs = [double]$matches[2]; $S.tasks[$k].genN = [int]$matches[3]; $S.tasks[$k].genTps = [double]$matches[4] }
        return
    }
    if ($msg -match 'task (\d+) \|\s+total time =\s+([\d.]+) ms') {
        $k = $matches[1]; if ($S.tasks[$k]) { $S.tasks[$k].totalMs = [double]$matches[2] }
        return
    }
    if ($msg -match 'release: id\s+(\d+) \| task (\d+) \| stop processing: n_tokens = (\d+), truncated = (\d+)') {
        $k = $matches[2]; $r = $S.tasks[$k]
        if ($r -and $r.ContainsKey('promptN')) {
            $r.slot = [int]$matches[1]; $r.end = $ms; $r.ctx = [int]$matches[3]; $r.truncated = ([int]$matches[4] -ne 0)
            if (-not $r.ContainsKey('genN')) { $r.genN = 0; $r.genTps = 0 }
            $r.cached = [math]::Max(0, $r.ctx - $r.promptN - $r.genN)
            Add-Capped $S.requests $r 500
        }
        $S.tasks.Remove($k)
    }
}

function Get-Gpu {
    $g = @{ util = $null; vramGB = $null; vramTotalGB = $VramTotalGB }
    try {
        $mem = Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory |
            Measure-Object DedicatedUsage -Maximum
        $g.vramGB = [math]::Round($mem.Maximum / 1GB, 2)
        $eng = Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine |
            Where-Object { $_.Name -match 'engtype_(3D|Compute)' }
        $best = 0
        foreach ($grp in ($eng | Group-Object { ($_.Name -split 'engtype_')[1] })) {
            $sum = ($grp.Group | Measure-Object UtilizationPercentage -Sum).Sum
            if ($sum -gt $best) { $best = $sum }
        }
        $g.util = [math]::Min(100, [math]::Round($best, 1))
    } catch {}
    return $g
}

function Update-Sample {
    $now = Get-Date
    $snap = @{ t = (ConvertTo-Ms $now); online = $false; metrics = @{}; slots = @() }
    try {
        $h = Invoke-RestMethod "$Base/health" -TimeoutSec 2
        $snap.online = ($h.status -eq 'ok')
    } catch {}
    if ($snap.online) {
        try {
            $txt = (Invoke-WebRequest "$Base/metrics" -Headers $AuthHdr -UseBasicParsing -TimeoutSec 2).Content
            foreach ($l in ($txt -split "`n")) {
                if ($l -match '^llamacpp:(\w+)\s+([-\d.eE+]+)') { $snap.metrics[$matches[1]] = [double]$matches[2] }
            }
        } catch {}
        try {
            $sl = Invoke-RestMethod "$Base/slots" -Headers $AuthHdr -TimeoutSec 2
            $snap.slots = @($sl | ForEach-Object {
                $dec = 0; if ($_.next_token) { $dec = [int]$_.next_token[0].n_decoded }
                @{ id = $_.id; nCtx = $_.n_ctx; busy = [bool]$_.is_processing; task = $_.id_task
                   prompt = [int]$_.n_prompt_tokens; decoded = $dec }
            })
        } catch {}
    }
    $gpu = Get-Gpu
    $os = Get-CimInstance Win32_OperatingSystem
    $proc = Get-Process llama-server -ErrorAction SilentlyContinue | Select-Object -First 1
    $snap.gpu = $gpu
    $snap.ram = @{
        totalGB  = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        usedGB   = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB, 1)
        serverGB = $(if ($proc) { [math]::Round($proc.WorkingSet64 / 1GB, 1) } else { 0 })
    }
    if ($proc) { $snap.serverStart = ConvertTo-Ms $proc.StartTime }
    # Cloudflare WARP (và VPN tương tự) làm Tailscale Funnel treo ở bước TLS -> cảnh báo
    $warp = Get-NetAdapter -Name 'CloudflareWARP' -ErrorAction SilentlyContinue
    $snap.warp = [bool]($warp -and $warp.Status -eq 'Up')
    $snap.expose = Get-ExposeMode
    $S.latest = $snap

    $busy = @($snap.slots | Where-Object { $_.busy }).Count
    Add-Capped $S.samples @{
        t = $snap.t; online = $snap.online; gpu = $gpu.util; vram = $gpu.vramGB
        ram = $snap.ram.usedGB; busy = $busy; deferred = $snap.metrics['requests_deferred']
    } 900   # 30 phút x 2 giây

    try { Update-Log } catch { Write-Warning "Đọc log lỗi: $_" }
}

# ================= API key management =================
#  keys.json  : [{id, name, key, created, enabled, system}]   (git-ignored)
#  .apikeys   : file passed to llama-server --api-key-file (generated)
#  llama-server reads keys only at startup -> changes need a restart.
$KeysFile    = Join-Path $PSScriptRoot "keys.json"
$KeyListFile = Join-Path $PSScriptRoot ".apikeys"

function New-KeyString {
    $b = New-Object byte[] 32
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
    "sk-local-" + (($b | ForEach-Object { $_.ToString("x2") }) -join "")
}

function Get-KeyStore {
    if (Test-Path $KeysFile) {
        # PS 5.1: ConvertFrom-Json trả mảng như 1 object -> duyệt foreach để lấy từng phần tử
        $parsed = (Get-Content $KeysFile -Raw -Encoding UTF8) | ConvertFrom-Json
        $arr = @(); foreach ($i in $parsed) { $arr += $i }
        return $arr
    }
    # lần đầu: key trong .apikey trở thành key "owner" (máy chủ dùng, không xóa được)
    $owner = [pscustomobject]@{ id = "owner"; name = "Server (owner)"; key = $ApiKey
        created = (Get-Date).ToString("o"); enabled = $true; system = $true }
    Save-KeyStore @($owner)
    return @($owner)
}

function Save-KeyStore($keys) {
    $json = ConvertTo-Json -InputObject @($keys) -Depth 4
    [IO.File]::WriteAllText($KeysFile, $json, (New-Object Text.UTF8Encoding($false)))
    # .apikeys chỉ do start-server.ps1 ghi -> nó luôn phản ánh đúng danh sách server đang dùng
}

function Get-TailnetUrl {
    try {
        $ts = "C:\Program Files\Tailscale\tailscale.exe"
        if (-not (Test-Path $ts)) { return $null }
        $st = & $ts status --json 2>$null | ConvertFrom-Json
        if ($st.Self.DNSName) { return "https://" + $st.Self.DNSName.TrimEnd('.') }
    } catch {}
    return $null
}
$TailnetUrl = Get-TailnetUrl

# Funnel (public) hay chỉ tailnet? Đọc cấu hình serve của Tailscale (cache 15 giây)
$script:ExposeCache = @{ t = [datetime]::MinValue; mode = "none" }
function Get-ExposeMode {
    if (((Get-Date) - $script:ExposeCache.t).TotalSeconds -lt 15) { return $script:ExposeCache.mode }
    $mode = "none"
    try {
        $ts = "C:\Program Files\Tailscale\tailscale.exe"
        $txt = (& $ts serve status --json 2>$null) -join "`n"
        if ($txt -match '"AllowFunnel"\s*:\s*\{[^}]*true') { $mode = "public" }
        elseif ($txt -match '"Web"') { $mode = "tailnet" }
    } catch {}
    $script:ExposeCache = @{ t = (Get-Date); mode = $mode }
    return $mode
}

function Get-KeyState {
    $keys = @(Get-KeyStore)   # @() để 1 key vẫn là mảng trong JSON
    $proc = Get-Process llama-server -ErrorAction SilentlyContinue | Select-Object -First 1
    $pending = $false
    if ($proc -and (Test-Path $KeysFile)) {
        # server đang chạy với danh sách key cũ (hoặc vẫn dùng --api-key đơn)?
        $cmd = (Get-CimInstance Win32_Process -Filter "ProcessId=$($proc.Id)").CommandLine
        $want = @($keys | Where-Object { $_.enabled } | ForEach-Object { $_.key } | Sort-Object)
        $have = @()
        if (Test-Path $KeyListFile) { $have = @(Get-Content $KeyListFile | Where-Object { $_ -and $_ -notmatch '^#' } | Sort-Object) }
        $pending = ($cmd -notmatch '--api-key-file') -or (($want -join ',') -ne ($have -join ','))
    }
    @{ keys = [object[]]$keys; pendingRestart = $pending; serverOnline = [bool]$proc
       serverStart = $(if ($proc) { ConvertTo-Ms $proc.StartTime } else { $null })
       url = $TailnetUrl; agent = $AgentName; expose = (Get-ExposeMode) }
}

function Read-JsonBody($ctx) {
    $sr = New-Object IO.StreamReader($ctx.Request.InputStream, [Text.Encoding]::UTF8)
    $txt = $sr.ReadToEnd(); $sr.Close()
    if ($txt) { return $txt | ConvertFrom-Json } else { return [pscustomobject]@{} }
}

function Send-Json($ctx, $obj, [int]$code = 200) {
    $json = ConvertTo-Json -InputObject $obj -Depth 6 -Compress
    Send-Response $ctx ([Text.Encoding]::UTF8.GetBytes($json)) "application/json; charset=utf-8" $code
}

function Restart-HServer {
    Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 800
    Start-Process powershell -WorkingDirectory $PSScriptRoot -ArgumentList @(
        "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", (Join-Path $PSScriptRoot "start-server.ps1"))
}

function Invoke-KeyRoute($ctx, [string]$path) {
    $req = $ctx.Request
    if ($req.HttpMethod -eq "GET") { Send-Json $ctx (Get-KeyState); return }
    # Chống CSRF: trang web lạ không gửi được header tuỳ chỉnh tới localhost (không có CORS)
    if ($req.Headers["X-H-Admin"] -ne "1") { Send-Json $ctx @{ error = "forbidden"; code = "forbidden" } 403; return }
    $b = Read-JsonBody $ctx
    $keys = [System.Collections.ArrayList]@(Get-KeyStore)
    switch ($path) {
        "/api/keys/create" {
            $name = ("" + $b.name).Trim()
            if (-not $name) { Send-Json $ctx @{ error = "Key name is required"; code = "name_required" } 400; return }
            if ($name.Length -gt 60) { $name = $name.Substring(0, 60) }
            $k = [pscustomobject]@{ id = ([guid]::NewGuid().ToString("N").Substring(0, 8)); name = $name
                key = (New-KeyString); created = (Get-Date).ToString("o"); enabled = $true; system = $false }
            [void]$keys.Add($k); Save-KeyStore $keys
            Send-Json $ctx @{ ok = $true; created = $k }
        }
        "/api/keys/rename" {
            $k = $keys | Where-Object { $_.id -eq $b.id } | Select-Object -First 1
            $name = ("" + $b.name).Trim()
            if (-not $k -or -not $name) { Send-Json $ctx @{ error = "Invalid request"; code = "invalid" } 400; return }
            $k.name = $name.Substring(0, [math]::Min(60, $name.Length)); Save-KeyStore $keys
            Send-Json $ctx @{ ok = $true }
        }
        "/api/keys/toggle" {
            $k = $keys | Where-Object { $_.id -eq $b.id } | Select-Object -First 1
            if (-not $k -or $k.system) { Send-Json $ctx @{ error = "The owner key cannot be disabled"; code = "owner_locked" } 400; return }
            $k.enabled = -not $k.enabled; Save-KeyStore $keys
            Send-Json $ctx @{ ok = $true }
        }
        "/api/keys/delete" {
            $k = $keys | Where-Object { $_.id -eq $b.id } | Select-Object -First 1
            if (-not $k -or $k.system) { Send-Json $ctx @{ error = "The owner key cannot be deleted"; code = "owner_locked" } 400; return }
            $keys.Remove($k); Save-KeyStore $keys
            Send-Json $ctx @{ ok = $true }
        }
        "/api/keys/apply" {
            Restart-HServer
            Send-Json $ctx @{ ok = $true }
        }
        default { Send-Json $ctx @{ error = "not found" } 404 }
    }
}

function Send-Response($ctx, [byte[]]$bytes, [string]$type, [int]$code = 200) {
    $res = $ctx.Response
    $res.StatusCode = $code; $res.ContentType = $type
    $res.Headers.Add("Cache-Control", "no-store")
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.Close()
}

function Invoke-Route($ctx) {
    $path = $ctx.Request.Url.AbsolutePath
    if ($path -eq "/" -or $path -eq "/index.html") {
        Send-Response $ctx ([IO.File]::ReadAllBytes($HtmlPath)) "text/html; charset=utf-8"
    } elseif ($path -eq "/keys") {
        $ctx.Response.Redirect("/#/keys"); $ctx.Response.Close()
    } elseif ($path -like "/api/keys*") {
        Invoke-KeyRoute $ctx $path
    } elseif ($path -eq "/api/stats") {
        $body = @{
            agent = $AgentName; model = $ModelRepo; port = $Port; parallel = $Parallel; ctxSize = $CtxSize
            logFile = $(if ($S.file) { Split-Path $S.file -Leaf } else { $null })
            latest = $S.latest; samples = $S.samples; requests = $S.requests; live = $S.live; events = $S.events
        } | ConvertTo-Json -Depth 6 -Compress
        Send-Response $ctx ([Text.Encoding]::UTF8.GetBytes($body)) "application/json; charset=utf-8"
    } else {
        Send-Response $ctx ([Text.Encoding]::UTF8.GetBytes("not found")) "text/plain" 404
    }
}

# ---------------- main loop ----------------
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$MonitorPort/")
$listener.Start()
Write-Host "H Control: http://localhost:$MonitorPort   (Overview + API keys · Ctrl+C to stop)" -ForegroundColor Cyan
Update-Sample
if (-not $NoBrowser) { Start-Process "http://localhost:$MonitorPort/" }

$pending = $listener.GetContextAsync()
$next = (Get-Date).AddSeconds(2)
try {
    while ($listener.IsListening) {
        if ((Get-Date) -ge $next) {
            try { Update-Sample } catch { Write-Warning $_ }
            $next = (Get-Date).AddSeconds(2)
        }
        if ($pending.Wait(200)) {
            $ctx = $pending.Result
            $pending = $listener.GetContextAsync()
            try { Invoke-Route $ctx } catch { Write-Warning "Route lỗi: $_"; try { Send-Json $ctx @{ error = "$_" } 500 } catch { try { $ctx.Response.Abort() } catch {} } }
        }
    }
} finally {
    $listener.Stop(); $listener.Close()
}
