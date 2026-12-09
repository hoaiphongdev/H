# ============================================================
#  ai-chat.ps1 — Tool chat với H cho máy KHÁCH chạy Windows (không cần cài gì)
#
#  Lần đầu:   powershell -ExecutionPolicy Bypass -File .\ai-chat.ps1 -Setup
#  Chat:      powershell -ExecutionPolicy Bypass -File .\ai-chat.ps1
#  Hỏi nhanh: .\ai-chat.ps1 "Giải thích Docker là gì"
#
#  Trong lúc chat:  /new  /think  /exit
# ============================================================
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Prompt,
    [switch]$Setup,
    [string]$System = "Bạn là H, trợ lý AI chạy local. Khi được hỏi tên, trả lời là H. Trả lời bằng ngôn ngữ của người dùng."
)
Add-Type -AssemblyName System.Net.Http
[Console]::OutputEncoding = [Text.Encoding]::UTF8
[Console]::InputEncoding  = [Text.Encoding]::UTF8
$ConfigPath = Join-Path $HOME ".local-ai-client.json"

function Save-ClientConfig {
    Write-Host "Nhập thông tin chủ server đưa cho bạn."
    $url = (Read-Host "URL server (vd https://may-chu.tailxxxx.ts.net)").Trim().TrimEnd('/')
    $key = (Read-Host "API key").Trim()
    $cfg = [pscustomobject]@{ url = $url; key = $key }
    $cfg | ConvertTo-Json | Set-Content $ConfigPath -Encoding utf8
    Write-Host "Đã lưu vào $ConfigPath"
    return $cfg
}

function Get-ClientConfig {
    if ($Setup -or -not (Test-Path $ConfigPath)) { return Save-ClientConfig }
    return Get-Content $ConfigPath -Raw | ConvertFrom-Json
}

function Test-Server($cfg) {
    try {
        $r = Invoke-RestMethod "$($cfg.url)/v1/models" -Headers @{ Authorization = "Bearer $($cfg.key)" } -TimeoutSec 15
        Write-Host ("Kết nối OK. Model: " + (($r.data | ForEach-Object { $_.id }) -join ", ")) -ForegroundColor Cyan
        return $true
    } catch {
        $code = $_.Exception.Response.StatusCode.value__
        if ($code -eq 401) { Write-Host "Sai API key." -ForegroundColor Red }
        else { Write-Host "Không kết nối được: $($_.Exception.Message)" -ForegroundColor Red }
        return $false
    }
}

$script:Http = New-Object System.Net.Http.HttpClient
$script:Http.Timeout = [TimeSpan]::FromMinutes(10)

function Invoke-ChatStream($cfg, $messages, [bool]$showThink) {
    $body = @{ model = "H"; messages = $messages; stream = $true } | ConvertTo-Json -Depth 10 -Compress
    $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, "$($cfg.url)/v1/chat/completions")
    $req.Headers.Add("Authorization", "Bearer $($cfg.key)")
    $req.Content = New-Object System.Net.Http.StringContent($body, [Text.Encoding]::UTF8, "application/json")
    try {
        $resp = $script:Http.SendAsync($req, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).Result
    } catch {
        Write-Host "Lỗi kết nối: $($_.Exception.InnerException.Message)" -ForegroundColor Red
        return $null
    }
    if (-not $resp.IsSuccessStatusCode) {
        Write-Host "Lỗi HTTP $([int]$resp.StatusCode): $($resp.Content.ReadAsStringAsync().Result)" -ForegroundColor Red
        return $null
    }
    $reader = New-Object System.IO.StreamReader($resp.Content.ReadAsStreamAsync().Result, [Text.Encoding]::UTF8)
    $answer = New-Object System.Text.StringBuilder
    $thinking = $false
    while (-not $reader.EndOfStream) {
        $line = $reader.ReadLine()
        if (-not $line.StartsWith("data:")) { continue }
        $payload = $line.Substring(5).Trim()
        if ($payload -eq "[DONE]") { break }
        $delta = ($payload | ConvertFrom-Json).choices[0].delta
        if ($delta.reasoning_content -and $showThink) {
            if (-not $thinking) { Write-Host "[suy nghĩ] " -NoNewline -ForegroundColor DarkGray; $thinking = $true }
            Write-Host $delta.reasoning_content -NoNewline -ForegroundColor DarkGray
        }
        if ($delta.content) {
            if ($thinking) { Write-Host "`n"; $thinking = $false }
            [void]$answer.Append($delta.content)
            Write-Host $delta.content -NoNewline
        }
    }
    $reader.Dispose()
    Write-Host ""
    return $answer.ToString()
}

# ---------------- main ----------------
$cfg = Get-ClientConfig
$sys = @{ role = "system"; content = $System }

if ($Prompt) {
    [void](Invoke-ChatStream $cfg @($sys, @{ role = "user"; content = ($Prompt -join " ") }) $false)
    return
}
if (-not (Test-Server $cfg)) { Write-Host "Chạy lại với -Setup để sửa URL/key."; return }

Write-Host "Gõ câu hỏi. /new = cuộc mới, /think = bật/tắt hiện suy nghĩ, /exit = thoát.`n"
$history = New-Object System.Collections.ArrayList
$showThink = $true
while ($true) {
    Write-Host "Bạn > " -NoNewline -ForegroundColor Cyan
    $user = [Console]::ReadLine()
    if ($null -eq $user) { break }
    $user = $user.Trim()
    if (-not $user) { continue }
    if ($user -in "/exit", "/quit") { break }
    if ($user -eq "/new") { $history.Clear(); Write-Host "(đã xóa lịch sử)"; continue }
    if ($user -eq "/think") { $showThink = -not $showThink; Write-Host "(hiện suy nghĩ: $showThink)"; continue }

    [void]$history.Add(@{ role = "user"; content = $user })
    Write-Host "H   > " -NoNewline -ForegroundColor Cyan
    $reply = Invoke-ChatStream $cfg (@($sys) + $history.ToArray()) $showThink
    if ($null -eq $reply) { $history.RemoveAt($history.Count - 1) }
    else { [void]$history.Add(@{ role = "assistant"; content = $reply }) }
}
