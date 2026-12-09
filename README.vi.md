# H: AI agent local, dùng từ máy khác

> 🇬🇧 Bản tiếng Anh đầy đủ (có hình minh họa, hướng dẫn từ A đến Z, script cài OpenCode một lệnh): [README.md](README.md)
>
> **Bật tất cả:** `just up` bật server và mở **H Control** (http://localhost:8090). H Control gồm trang Tổng quan với chart, và trang API keys để thêm, đặt tên, bật/tắt, xoá key. Tắt tất cả bằng `just down`. Gõ `just` để xem danh sách lệnh.
>
> **Cài OpenCode trên máy khác chỉ với một lệnh:** Windows `irm https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.ps1 | iex`, macOS/Linux `curl -fsSL https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.sh | bash`

**H** là AI agent cá nhân. Nó chạy **Qwen3.5-35B-A3B (Q4_K_M)** trên máy RX 9070 XT (16GB) + 32GB DDR5, rồi cho các máy khác, kể cả khi ở wifi khác, truy cập an toàn.

```
 Máy khách (wifi khác)                         Máy chủ (nhà bạn)
┌────────────────────┐   HTTPS (mã hóa)    ┌────────────────────────────────┐
│ Trình duyệt / app  │ ──── Tailscale ───▶ │ tailscale serve ─▶ 127.0.0.1:8080
│ ai-chat.py / .ps1  │  (hoặc Cloudflare)  │                  llama-server   │
│ app OpenAI-compat  │                     │   GPU: attention + KV cache     │
└────────────────────┘                     │   RAM: MoE experts (--fit)      │
        + API key                          └────────────────────────────────┘
```

## Vì sao chọn cách này (best practice)

| Quyết định | Lý do |
|---|---|
| **llama.cpp `llama-server`, bản Vulkan** | Với RDNA4 trên Windows, Vulkan là backend ổn định và nhanh nhất. ROCm/HIP trên Windows từng có lỗi crash khi chia model GPU/CPU. vLLM chưa hỗ trợ RDNA4. |
| **MoE offload (`--fit` / `--n-cpu-moe`)** | Model nặng khoảng 21GB, không vừa 16GB VRAM. Chỉ đẩy expert ra RAM, phần còn lại để trên GPU. Mỗi token chỉ dùng 3B tham số nên vẫn nhanh. |
| **Server chỉ nghe `127.0.0.1`** | Không lộ ra LAN hay internet trực tiếp. Mọi truy cập từ ngoài phải qua tunnel. |
| **Bắt buộc API key** | `llama-server` mặc định không có xác thực. Key ngẫu nhiên 256-bit được tạo tự động. |
| **Tailscale Serve là mặc định** | Không mở port router, có HTTPS, chỉ người bạn mời vào tailnet mới vào được. Đây là cách được khuyên nhiều nhất cho dùng cá nhân. |
| **Không port-forward** | Port-forward thẳng ra internet thì bot quét được và xài chùa GPU của bạn. |
| **API chuẩn OpenAI (`/v1`)** | Mọi app hỗ trợ "OpenAI-compatible" đều dùng được. |

## Cấu trúc

```
local-ai/
├─ config.ps1         ← chỉnh model, port, context, số người dùng song song
├─ setup.ps1          ← cài 1 lần: tải llama.cpp Vulkan, tạo API key, cài Tailscale/cloudflared
├─ start-server.ps1   ← chạy server (lần đầu tự tải model khoảng 21GB)
├─ expose.ps1         ← publish ra ngoài: tailscale | funnel | cloudflare | stop | status
├─ monitor.ps1        ← dashboard chart và cảnh báo tại http://localhost:8090 (monitor/dashboard.html)
└─ client/
   ├─ ai-chat.ps1     ← tool chat cho máy khách Windows (không cần cài gì)
   └─ ai-chat.py      ← tool chat cho Windows/macOS/Linux (Python, không cần pip)
```

---

## A. Trên máy chủ

Mở PowerShell trong thư mục `local-ai`:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Tailscale
```

- Lệnh này tải llama.cpp Vulkan mới nhất từ GitHub chính chủ (`ggml-org/llama.cpp`) vào `bin\`, tạo `.apikey` và cài Tailscale.
- Sau khi cài xong, mở Tailscale và đăng nhập.
- Dòng `--list-devices` phải hiện **AMD Radeon RX 9070 XT**.

```powershell
powershell -ExecutionPolicy Bypass -File .\start-server.ps1
```

- Lần đầu sẽ tải model về cache. Chờ đến khi thấy dòng `server is listening`.
- Thử ngay trên máy chủ: mở http://127.0.0.1:8080. Đây là giao diện chat có sẵn. Vào Settings và dán API key (`Get-Content .apikey`).

Mở **cửa sổ PowerShell thứ hai**:

```powershell
powershell -ExecutionPolicy Bypass -File .\expose.ps1 tailscale
```

Lệnh này in ra URL dạng `https://<tên-máy>.<tailnet>.ts.net`. Đưa **URL + API key** cho người dùng.

### Chọn cách publish

| Lệnh | Ai vào được | Người dùng cần | Khi nào dùng |
|---|---|---|---|
| `expose.ps1 tailscale` | Chỉ máy trong tailnet của bạn | Cài Tailscale và được bạn mời (Tailscale admin → Share / Invite users) | **Mặc định, an toàn nhất** |
| `expose.ps1 funnel` | Ai có URL (và API key mới dùng được) | Không cần gì | Bạn bè không muốn cài Tailscale |
| `expose.ps1 cloudflare` | Ai có URL tạm thời `*.trycloudflare.com` | Không cần gì | Thử nhanh. URL đổi mỗi lần chạy. Cần `setup.ps1 -Cloudflared` |

> Funnel lần đầu có thể yêu cầu bật quyền Funnel trong trang admin Tailscale. Làm theo link nó in ra.

---

## B. Trên máy khách

**Cách 1: Trình duyệt.** Mở URL server, vào Settings và dán API key.

**Cách 2: Tool chat terminal.** Copy thư mục `client/` sang máy khách.

```powershell
powershell -ExecutionPolicy Bypass -File .\ai-chat.ps1 -Setup
```

Trên macOS, Linux, hoặc Windows có Python:

```
python ai-chat.py --setup
```

- Nhập URL và key một lần, thông tin được lưu ở `~/.local-ai-client.json`.
- Sau đó chỉ cần chạy `ai-chat.ps1` hoặc `ai-chat.py`. Hỏi nhanh: `python ai-chat.py "câu hỏi"`.

**Cách 3: App bất kỳ hỗ trợ OpenAI API** (Open WebUI, Chatbox, Continue trong VS Code, Cursor, LibreChat, SDK `openai`...):

| Trường | Giá trị |
|---|---|
| Base URL | `https://<tên-máy>.<tailnet>.ts.net/v1` |
| API key | nội dung file `.apikey` |
| Model | `H` |
| System prompt (nên đặt) | `Bạn là H, trợ lý AI chạy local.` |

> Giao diện web: vào Settings → System Message và dán câu trên để model tự xưng là H.

Ví dụ bằng `curl`:

```
curl https://<url>/v1/chat/completions -H "Authorization: Bearer <key>" -H "Content-Type: application/json" -d "{\"messages\":[{\"role\":\"user\",\"content\":\"xin chào\"}]}"
```

**Cách 4: OpenCode (coding agent trong terminal).** H hỗ trợ tool calling (server chạy với `--jinja`) và mỗi slot có 64K context, đủ cho OpenCode đọc và sửa code.

1. Cài OpenCode: https://opencode.ai
2. Copy [`client/opencode.json`](client/opencode.json) vào **thư mục gốc project code** của bạn, hoặc vào config chung `~/.config/opencode/opencode.json`. Sửa `baseURL` nếu URL Tailscale của bạn khác.
3. Đặt API key vào biến môi trường (không ghi key vào file):

   ```powershell
   [Environment]::SetEnvironmentVariable("H_API_KEY", "<nội dung .apikey>", "User")
   ```

   Trên macOS/Linux: `export H_API_KEY=<key>` trong `~/.zshrc` hoặc `~/.bashrc`.
4. Mở terminal mới, `cd` vào project và chạy `opencode`. Model mặc định là `h/H`, đổi bằng lệnh `/models`.

> Dùng OpenCode ngay trên máy chủ: đổi `baseURL` thành `http://127.0.0.1:8080/v1`.

> **Báo lỗi `Invalid API Key`?** OpenCode chạy một service nền, và service này đọc config cùng biến môi trường lúc khởi động. Sau khi sửa config hoặc đặt `H_API_KEY`, hãy chạy `opencode service restart` rồi mở lại app OpenCode.

---

## C. Tinh chỉnh hiệu năng (`config.ps1`)

- **Mặc định `$NCpuMoe = -1`**: llama.cpp tự tính (`--fit`) bao nhiêu phần đẩy ra RAM. Nên thử cách này trước.
- **Chỉnh tay**: đặt `$NCpuMoe` khoảng 20–30.
  - Báo thiếu VRAM: tăng lên.
  - VRAM còn dư nhiều (xem Task Manager → GPU → Dedicated memory): giảm xuống để nhanh hơn.
- **Context**: `$CtxSize = 131072` chia cho `$Parallel = 2` slot, mỗi slot 64K token. Mức này cần thiết cho OpenCode. Nếu chỉ mình bạn dùng, đặt `$Parallel = 1` để có 128K. Nhớ đặt `limit.context` trong `opencode.json` bằng context mỗi slot.
- **Tốc độ đo thực tế** (RX 9070 XT 16GB, DDR5-5200, i5-12400F, llama.cpp b13097 Vulkan, ngày 2026-12-09):

  | Chỉ số | Kết quả |
  |---|---|
  | Sinh chữ | **~40–42 token/s** |
  | Đọc prompt 18.7K token | **~1.080 token/s** (17 giây) |
  | RAM server dùng | ~11.8 GB |
  | OpenCode sửa bug một file qua Tailscale | 28 giây |

- **Đã thử và loại bỏ**:
  - `-ub 2048` làm đọc prompt chậm còn 256 tok/s.
  - Dùng mmap thay vì `--load-mode none` chỉ đạt 345 tok/s.
  - `-ngl all` làm `--fit` ngừng tự chia model giữa GPU và RAM.
- **Đổi model**: sửa `$ModelRepo` rồi chạy lại `start-server.ps1`.

## C2. Dashboard theo dõi (chart + cảnh báo)

```powershell
powershell -ExecutionPolicy Bypass -File .\monitor.ps1
```

Lệnh này tự mở http://localhost:8090. Dashboard chỉ mở được trên máy chủ, và API key không bao giờ được gửi tới trình duyệt.

| Phần | Cho biết |
|---|---|
| Cảnh báo đầu trang | Server mất kết nối, request xếp hàng, lỗi, gọi sai API key, bị cắt context, sinh chậm |
| Ô số liệu | Tốc độ sinh và tốc độ đọc prompt của request gần nhất, slot bận, VRAM, RAM |
| Chart theo request | Tốc độ sinh và tốc độ đọc prompt theo thời gian. Rê chuột để xem chi tiết |
| Tốc độ sinh trực tiếp | Từng slot theo thời gian thực. Thấy rõ khi 2 request chạy cùng lúc thì chia nhau tốc độ |
| Token mỗi request | Phần prompt xử lý mới so với phần lấy từ cache (OpenCode dùng cache nhiều) |
| GPU / Slot | % GPU trong 30 phút gần nhất, context đang dùng ở mỗi slot |
| Bảng sự kiện và request | Log đã lọc sẵn, cảnh báo lặp liền nhau được gộp (×10) |

Dữ liệu lấy từ `/health`, `/metrics`, `/slots` của llama-server, file log trong `logs\`, và perf counter của Windows. Lấy mẫu mỗi 2 giây, lưu trong RAM 30 phút gần nhất.

## D. Bảo mật: nên và không nên

- ✅ Giữ `.apikey` bí mật. Bị lộ thì xóa file, chạy lại `setup.ps1` để tạo key mới, rồi khởi động lại server.
- ✅ Ưu tiên `tailscale` hơn `funnel`/`cloudflare`.
- ✅ Tắt publish khi không dùng: `.\expose.ps1 stop`.
- ❌ Không đổi `--host` thành `0.0.0.0`.
- ❌ Không port-forward 8080 trên router.

## E. Lỗi thường gặp

| Triệu chứng | Cách xử lý |
|---|---|
| `--list-devices` không thấy GPU | Cập nhật driver AMD Adrenalin mới nhất |
| Crash hoặc báo out of memory khi load | Đặt `$NCpuMoe = 30` hoặc giảm `$CtxSize` |
| Máy khách báo 401 | Sai API key |
| Máy khách không kết nối được | Server và `expose.ps1` có đang chạy không? Với Tailscale: máy khách đã vào tailnet chưa? |
| Script bị chặn | Chạy bằng `powershell -ExecutionPolicy Bypass -File ...` |
| Máy chủ ngủ là mất kết nối | Settings → Power → Sleep: Never |
