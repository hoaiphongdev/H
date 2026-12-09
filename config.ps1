# ============================================================
#  Cấu hình H — Local AI Server  (sửa file này rồi chạy lại start-server.ps1)
# ============================================================

# Tên AI agent. Hiện trong /v1/models và là tên model khi app gọi API.
$AgentName   = "H"

# Model trên Hugging Face, dạng "user/repo:QUANT".
# llama-server tự tải về lần đầu (Q4_K_M ~21GB) và cache lại.
#   Gợi ý khác:
#     "unsloth/Qwen3.5-35B-A3B-GGUF:UD-Q4_K_XL"  (bản unsloth khuyên dùng)
#     "ggml-org/gpt-oss-20b-GGUF"                (nhẹ hơn, nằm gọn 16GB VRAM)
$ModelRepo   = "unsloth/Qwen3.5-35B-A3B-GGUF:Q4_K_M"

# Port local. Server CHỈ nghe trên 127.0.0.1 — ra ngoài phải qua Tailscale/Cloudflare.
$Port        = 8080

# Tổng context (token). Chia đều cho các slot song song.
# OpenCode / coding agent cần >= 32K mỗi slot (system prompt + tools đã ~10-15K).
# Qwen3.5-35B-A3B dùng attention lai (đa số layer là linear) nên KV cache nhỏ, 128K vẫn ổn.
$CtxSize     = 131072

# Số người/requests xử lý cùng lúc. 2 slot x 64K context mỗi slot.
$Parallel    = 2

# Số layer giữ MoE experts ở RAM (CPU).
#   -1  = để llama.cpp tự tính (--fit, mặc định) — nên dùng trước.
#   0..40 = chỉnh tay: tăng nếu báo thiếu VRAM, giảm để nhanh hơn.
$NCpuMoe     = -1

# Micro-batch xử lý prompt. Đo trên RX 9070 XT: 512 = ~345 tok/s, 2048 = ~256 tok/s
# (batch lớn tốn VRAM -> nhiều experts bị đẩy ra RAM hơn). Giữ 512.
$BatchSize   = 512

# Số luồng CPU (i5-12400F có 6 nhân thật).
$Threads     = 6

# Tắt phần xử lý ảnh (mmproj) để tiết kiệm VRAM. Đặt $true nếu muốn gửi ảnh.
$EnableVision = $false

# ---- Đường dẫn nội bộ (không cần sửa) ----
$Root        = $PSScriptRoot
$BinDir      = Join-Path $Root "bin"
$ApiKeyFile  = Join-Path $Root ".apikey"
$LogDir      = Join-Path $Root "logs"
