# ============================================================
#  setup.ps1 — Cài đặt 1 lần trên MÁY CHỦ (máy có RX 9070 XT)
#    1. Tải llama.cpp bản Vulkan mới nhất (chính chủ ggml-org trên GitHub)
#    2. Tạo API key ngẫu nhiên (.apikey)
#    3. (Tùy chọn) Cài Tailscale / cloudflared qua winget
#
#  Chạy:  powershell -ExecutionPolicy Bypass -File .\setup.ps1
#         thêm -Tailscale và/hoặc -Cloudflared để cài công cụ publish
# ============================================================
param(
    [switch]$Tailscale,
    [switch]$Cloudflared,
    [switch]$UpdateLlama   # tải lại bản llama.cpp mới nhất
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\config.ps1"

function Write-Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }

# ---------- 1. llama.cpp (Vulkan) ----------
$serverExe = Join-Path $BinDir "llama-server.exe"
if ((Test-Path $serverExe) -and -not $UpdateLlama) {
    Write-Step "llama.cpp đã có sẵn: $serverExe (dùng -UpdateLlama để cập nhật)"
} else {
    Write-Step "Tìm bản llama.cpp Vulkan mới nhất trên GitHub..."
    # Lưu ý: release "latest" của llama.cpp có thể KHÔNG chứa file build
    # (vd v1.1.1 chỉ có nightly-tag.txt), nên quét các release bXXXXX gần nhất.
    $pattern = 'bin-win-vulkan-x64\.zip$'
    $assetName = $null; $assetUrl = $null; $tag = $null
    try {
        $rels = Invoke-RestMethod "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=15" `
            -Headers @{ "User-Agent" = "local-ai-setup" }
        foreach ($r in $rels) {
            $a = $r.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
            if ($a) { $assetName = $a.name; $assetUrl = $a.browser_download_url; $tag = $r.tag_name; break }
        }
    } catch {
        Write-Host "    GitHub API lỗi/giới hạn lượt gọi — chuyển sang đọc trang releases..." -ForegroundColor Yellow
        $page = Invoke-WebRequest "https://github.com/ggml-org/llama.cpp/releases" -UseBasicParsing
        $tags = [regex]::Matches($page.Content, '/ggml-org/llama\.cpp/releases/tag/(b\d+)"') |
            ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique -First 5
        foreach ($t in $tags) {
            $ex = Invoke-WebRequest "https://github.com/ggml-org/llama.cpp/releases/expanded_assets/$t" -UseBasicParsing
            $m = [regex]::Match($ex.Content, 'href="(/ggml-org/llama\.cpp/releases/download/[^"]+bin-win-vulkan-x64\.zip)"')
            if ($m.Success) {
                $assetUrl = "https://github.com" + $m.Groups[1].Value
                $assetName = ($assetUrl -split '/')[-1]; $tag = $t; break
            }
        }
    }
    if (-not $assetUrl) { throw "Không tìm thấy bản Windows Vulkan. Tải tay tại https://github.com/ggml-org/llama.cpp/releases và giải nén vào $BinDir" }

    $tmpDir = Join-Path $env:TEMP ("llama-dl-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmpDir | Out-Null
    $zip = Join-Path $tmpDir $assetName
    Write-Host "    Tải $assetName — release $tag"
    $ProgressPreference = "SilentlyContinue"   # tăng tốc Invoke-WebRequest trên PS 5.1
    Invoke-WebRequest $assetUrl -OutFile $zip -UseBasicParsing

    if (Test-Path $BinDir) { Remove-Item $BinDir -Recurse -Force }
    New-Item -ItemType Directory -Path $BinDir | Out-Null
    Expand-Archive $zip -DestinationPath $BinDir -Force
    # Một số bản zip có thư mục con — kéo file ra ngoài
    $nested = Get-ChildItem $BinDir -Recurse -Filter "llama-server.exe" | Select-Object -First 1
    if ($nested -and $nested.DirectoryName -ne $BinDir) {
        Get-ChildItem $nested.DirectoryName | Move-Item -Destination $BinDir -Force
    }
    Remove-Item $tmpDir -Recurse -Force
    $tag | Set-Content (Join-Path $BinDir "VERSION.txt") -Encoding utf8
    Write-Host "    OK -> $BinDir" -ForegroundColor Green
}

Write-Step "Kiểm tra GPU mà llama.cpp nhìn thấy:"
& $serverExe --list-devices

# ---------- 2. API key ----------
if (Test-Path $ApiKeyFile) {
    Write-Step "API key đã tồn tại ($ApiKeyFile). Xóa file này nếu muốn tạo key mới."
} else {
    Write-Step "Tạo API key mới..."
    $bytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $key = "sk-local-" + (($bytes | ForEach-Object { $_.ToString("x2") }) -join "")
    Set-Content -Path $ApiKeyFile -Value $key -NoNewline -Encoding ascii
    Write-Host "    Đã lưu vào .apikey — chỉ đưa key này cho người bạn tin tưởng." -ForegroundColor Green
}

# ---------- 3. Công cụ publish (tùy chọn) ----------
if ($Tailscale) {
    Write-Step "Cài Tailscale..."
    winget install --id Tailscale.Tailscale -e --accept-source-agreements
    Write-Host "    Mở Tailscale từ khay hệ thống và đăng nhập." -ForegroundColor Yellow
}
if ($Cloudflared) {
    Write-Step "Cài cloudflared..."
    winget install --id Cloudflare.cloudflared -e --accept-source-agreements
}

New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
Write-Step "Xong. Bước tiếp:  .\start-server.ps1   rồi   .\expose.ps1 tailscale"
