# H — lệnh nhanh.  Cài just: winget install Casey.Just
# Gõ `just` để xem danh sách lệnh.

set windows-shell := ["powershell.exe", "-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"]

# Liệt kê các lệnh
default:
    @just --list --unsorted

# ★ Bật server H (cửa sổ riêng) + mở dashboard H Control
up:
    ./up.ps1

# Tắt server H và dashboard
down:
    ./down.ps1

# Tắt rồi bật lại tất cả
restart: down up

# Chỉ chạy server ở cửa sổ hiện tại
server:
    ./start-server.ps1

# Chỉ chạy dashboard (http://localhost:8090)
dash:
    ./monitor.ps1

# Trạng thái: server, slot, Tailscale
status:
    @try { $h = Invoke-RestMethod http://127.0.0.1:8080/health -TimeoutSec 2; Write-Host "Server H: $($h.status)" -ForegroundColor Green } catch { Write-Host "Server H: offline" -ForegroundColor Red }; & 'C:\Program Files\Tailscale\tailscale.exe' serve status

# Cài đặt lần đầu (llama.cpp, API key, Tailscale)
setup:
    ./setup.ps1 -Tailscale

# Cập nhật llama.cpp lên bản mới nhất
update:
    ./setup.ps1 -UpdateLlama

# Public trên internet (Tailscale Funnel) — chỉ API key bảo vệ
public:
    ./expose.ps1 funnel

# Chỉ tailnet (Tailscale Serve) — phải được mời vào tailnet + có key
private:
    @& 'C:\Program Files\Tailscale\tailscale.exe' funnel reset; ./expose.ps1 tailscale

# Publish tuỳ chọn (mode: tailscale | funnel | cloudflare | stop | status)
expose mode="tailscale":
    ./expose.ps1 {{mode}}

# Xem log server (theo dõi trực tiếp)
logs:
    Get-Content (Get-ChildItem logs\server-*.log | Sort-Object LastWriteTime | Select-Object -Last 1).FullName -Tail 40 -Wait

# Nối OpenCode trên máy này với H
opencode:
    ./client/setup-opencode.ps1 -Url http://127.0.0.1:8080 -Key (Get-Content .apikey -Raw)
