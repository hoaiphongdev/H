# ============================================================
#  Cấu hình H — Local AI Server  (sửa file này rồi chạy lại start-server.ps1)
# ============================================================

# Tên AI agent. Hiện trong /v1/models và là tên model khi app gọi API.
$AgentName   = "H"

# ---- Model đang dùng: chọn 1 profile bên dưới ----
#   "qwen3.5" : Qwen3.5-35B-A3B Q4_K_M (22 GB, tự tải từ Hugging Face) — đã đo: ~42 tok/s
#   "qwen4"   : Qwen4-35B-A3B UD-IQ4_XS (20.5 GB trọng số + 11.5 GB engram đọc từ SSD)
$ModelProfile = "qwen3.5"

$Profiles = @{
    "qwen3.5" = @{
        Source   = @("-hf", "unsloth/Qwen3.5-35B-A3B-GGUF:Q4_K_M")
        Label    = "Qwen3.5-35B-A3B Q4_K_M"
        CtxSize  = 262144          # full context của model
        LoadMode = "none"          # nhanh gấp 3 khi experts nằm ở RAM (đã đo)
        Extra    = @()
    }
    "qwen4" = @{
        # File tải về sẵn (shard 00001; llama.cpp tự nạp shard 00002 = bảng engram)
        Source   = @("-m", "$env:USERPROFILE\models\Qwen4-35B-A3B\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf")
        Label    = "Qwen4-35B-A3B UD-IQ4_XS"
        CtxSize  = 262144          # model hỗ trợ tới 1,048,576 — tăng dần nếu VRAM đủ
        LoadMode = "mmap"          # bắt buộc mmap để engram ở lại SSD (lazy mode). "none" làm RAM đầy 29/32 GB -> chậm hơn
        # KHÔNG dùng -ot (theo Unsloth): nó tắt --fit -> model tràn sang "shared GPU memory", chỉ còn ~12 tok/s (đã đo)
        # Đo trên RX 9070 XT 16GB + 32GB DDR5 (2026-12-09): sinh ~22-26 tok/s, đọc prompt chỉ ~122 tok/s
        # (Qwen3.5: ~33-42 / ~1,080) -> máy này nên dùng qwen3.5. Thử qwen4 khi có GPU >= 24GB.
        Extra    = @("--lazy-mode", "on",
                     "--spec-type", "draft-mtp", "--spec-draft-n-max", "2",
                     "--temp", "1.0", "--top-p", "0.95", "--top-k", "20", "--min-p", "0.0")
    }
}

# Port local. Server CHỈ nghe trên 127.0.0.1 — ra ngoài phải qua Tailscale/Cloudflare.
$Port        = 8080

# Số request xử lý cùng lúc. 1 slot = mỗi request được trọn context của model
# (CtxSize trong profile là TỔNG, chia đều cho các slot).
$Parallel    = 1

# ---- Rút gọn từ profile (không cần sửa) ----
$P         = $Profiles[$ModelProfile]
if (-not $P) { throw "ModelProfile '$ModelProfile' không có trong `$Profiles" }
$ModelRepo = $P.Label
$CtxSize   = $P.CtxSize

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
