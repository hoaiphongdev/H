# ============================================================
#  expose.ps1 — Cho máy khác (khác wifi) truy cập server
#
#  .\expose.ps1 tailscale   (KHUYÊN DÙNG) Chỉ máy trong tailnet của bạn vào được.
#                           Không mở port, HTTPS tự động. Người dùng cần cài Tailscale
#                           và được bạn mời (Share/Invite) vào tailnet.
#  .\expose.ps1 funnel      URL public HTTPS qua Tailscale Funnel. Ai có URL + API key
#                           đều dùng được. Người dùng KHÔNG cần cài gì.
#  .\expose.ps1 cloudflare  URL public tạm thời *.trycloudflare.com (đổi mỗi lần chạy).
#                           Nhanh để thử, không cần tài khoản.
#  .\expose.ps1 stop        Tắt Tailscale serve/funnel.
#  .\expose.ps1 status
# ============================================================
param(
    [Parameter(Position = 0)]
    [ValidateSet("tailscale", "funnel", "cloudflare", "stop", "status")]
    [string]$Mode = "tailscale"
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\config.ps1"

function Find-Exe($name, $fallback) {
    $c = Get-Command $name -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    if ($fallback -and (Test-Path $fallback)) { return $fallback }
    return $null
}
$ts = Find-Exe "tailscale" "C:\Program Files\Tailscale\tailscale.exe"
$cf = Find-Exe "cloudflared" "C:\Program Files (x86)\cloudflared\cloudflared.exe"

# Kiểm tra server local đang chạy
try {
    Invoke-RestMethod "http://127.0.0.1:$Port/health" -TimeoutSec 3 | Out-Null
} catch {
    Write-Warning "Server local chưa trả lời ở port $Port. Chạy .\start-server.ps1 ở cửa sổ khác trước."
}

switch ($Mode) {
    "tailscale" {
        if (-not $ts) { throw "Chưa cài Tailscale. Chạy: .\setup.ps1 -Tailscale" }
        & $ts serve --bg $Port
        & $ts serve status
        Write-Host "`nMáy khác (đã vào tailnet) dùng URL https://... ở trên." -ForegroundColor Green
    }
    "funnel" {
        if (-not $ts) { throw "Chưa cài Tailscale. Chạy: .\setup.ps1 -Tailscale" }
        Write-Warning "Funnel = PUBLIC internet. Bảo vệ duy nhất là API key — đừng để lộ key."
        & $ts funnel --bg $Port
        & $ts funnel status
    }
    "cloudflare" {
        if (-not $cf) { throw "Chưa cài cloudflared. Chạy: .\setup.ps1 -Cloudflared" }
        Write-Warning "URL public tạm thời. Tìm dòng https://xxxx.trycloudflare.com bên dưới. Ctrl+C để tắt."
        & $cf tunnel --url "http://127.0.0.1:$Port"
    }
    "stop" {
        if ($ts) { & $ts funnel reset; & $ts serve reset }
        Write-Host "Đã tắt Tailscale serve/funnel. (Cloudflare: đóng cửa sổ đang chạy.)"
    }
    "status" {
        if ($ts) { & $ts status; & $ts serve status }
        else { Write-Host "Tailscale chưa cài." }
    }
}
