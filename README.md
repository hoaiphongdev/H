<p align="center">
  <img src="assets/hero.svg" alt="H: your own AI agent. Runs at home on one GPU. Reachable from anywhere." width="100%">
</p>

<p align="center">
  <img alt="llama.cpp" src="https://img.shields.io/badge/llama.cpp-b13097-3987e5?style=flat-square">
  <img alt="Vulkan" src="https://img.shields.io/badge/backend-Vulkan-6250d6?style=flat-square">
  <img alt="Model" src="https://img.shields.io/badge/model-Qwen3.5--35B--A3B-1baf7a?style=flat-square">
  <img alt="Tailscale" src="https://img.shields.io/badge/access-Tailscale-242424?style=flat-square">
  <img alt="OpenCode" src="https://img.shields.io/badge/OpenCode-ready-eb6834?style=flat-square">
  <img alt="Windows" src="https://img.shields.io/badge/server-Windows%2011-52514e?style=flat-square">
</p>

<p align="center">
  <a href="#-connect-a-machine-in-60-seconds"><b>Quick start</b></a> ·
  <a href="#%EF%B8%8F-server-setup-a--z"><b>Server setup A → Z</b></a> ·
  <a href="#-use-h-from-anything"><b>Clients</b></a> ·
  <a href="#-monitoring-dashboard"><b>Dashboard</b></a> ·
  <a href="#-performance--tuning"><b>Tuning</b></a> ·
  <a href="#-troubleshooting"><b>Troubleshooting</b></a> ·
  <a href="README.vi.md">Tiếng Việt</a>
</p>

---

**H** turns one gaming PC into a private AI server. It runs **Qwen3.5-35B-A3B** with **llama.cpp (Vulkan)** on an AMD **RX 9070 XT (16 GB)** with **32 GB DDR5**. Your laptop, phone and friends' machines can reach it from any Wi-Fi through an encrypted **Tailscale** network. It speaks the **OpenAI API**, so **OpenCode**, editors, SDKs and chat apps work with it out of the box.

No cloud bill, no data leaving your network, no ports opened on your router.

<p align="center"><img src="assets/stats.svg" alt="42 tok/s generation · 1,081 tok/s prompt reading · 17 s for an 18.7K-token prompt · 28 s for OpenCode to fix a bug" width="100%"></p>

## ✨ Highlights

|   |   |
|---|---|
| 🧠 **A 35B model on a 16 GB card** | Mixture-of-Experts offload: attention and KV cache stay on the GPU, experts live in RAM. llama.cpp's `--fit` places them automatically. |
| 🛠️ **Built for coding agents** | Tool calling (`--jinja`), the model's **full 262K context** in one slot, prompt caching. Tested end to end with OpenCode. |
| 🔒 **Private by default** | The server binds `127.0.0.1` only and requires a 256-bit API key. Remote access goes through an invite-only Tailscale tailnet over HTTPS. |
| ⚡ **One-command clients** | A single `irm … \| iex` or `curl … \| bash` connects OpenCode on any Windows, macOS or Linux machine. |
| 📊 **H Control** | One local page with live charts (speed, per-slot throughput, cache, GPU), alerts, and **named API keys** you can add, rename, disable or delete. |
| 🧩 **Zero dependencies** | Plain PowerShell plus the official llama.cpp build. No Docker, Python or Node needed on the server. |

## 🧭 How it works

<p align="center"><img src="assets/architecture.svg" alt="Clients → Tailscale tailnet → llama-server on the home PC, which splits the model between the RX 9070 XT and DDR5 RAM" width="100%"></p>

---

## ⚡ Connect a machine in 60 seconds

> Use this if an H server is already running and you have its **URL** and **API key** from the owner.

**1. Check you can reach it.** Open the URL in a browser; you should see a chat page.
- **Public mode** (`just public`, Tailscale Funnel): nothing to install, the API key is all you need.
- **Tailnet-only mode** (`just private`): install [Tailscale](https://tailscale.com/download) first and sign in to the tailnet the owner invited you to.

**2. Run one command.** It installs OpenCode if needed, checks the server and your key, writes the OpenCode config with H as the default model, and restarts OpenCode's background service.

**Windows (PowerShell)**

```powershell
irm https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.ps1 | iex
```

**macOS / Linux**

```bash
curl -fsSL https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.sh | bash
```

**3. Code.**

```bash
cd your-project
opencode
```

<details>
<summary><b>Non-interactive install (scripts, dotfiles, CI)</b></summary>

```powershell
# Windows
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.ps1))) -Url https://YOUR-PC.YOUR-TAILNET.ts.net -Key sk-local-...
```

```bash
# macOS / Linux
curl -fsSL https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.sh | H_URL=https://YOUR-PC.YOUR-TAILNET.ts.net H_KEY=sk-local-... bash
```

An existing `~/.config/opencode/opencode.json` is backed up before it is replaced.
</details>

---

## 🛠️ Server setup, A → Z

<p align="center"><img src="assets/roadmap.svg" alt="Setup roadmap A to I: prepare PC, clone, setup.ps1, start H, local test, tailnet, invite, connect, dashboard" width="100%"></p>

### Requirements

| | Tested on | Minimum |
|---|---|---|
| GPU | AMD Radeon RX 9070 XT, 16 GB | Any Vulkan GPU with ≥ 12 GB (NVIDIA works too) |
| RAM | 32 GB DDR5-5200, dual channel | 32 GB (the experts live here) |
| CPU | Intel i5-12400F (6 cores) | 6 cores |
| Disk | — | 25 GB free (model 20.5 GB) |
| OS | Windows 11 Pro | Windows 10/11 with `winget` |

### A · Prepare the PC

1. Update the GPU driver. For AMD that means the latest **Adrenalin**, which RDNA4 needs.
2. Turn off sleep: **Settings → System → Power → Sleep: Never**. A sleeping server is an offline server.

### B · Get the code

```powershell
winget install --id Git.Git -e
git clone https://github.com/hoaiphongdev/H.git
cd H
```

### C · Install llama.cpp, create the API key, install Tailscale

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Tailscale
```

The script:
- finds the newest **Windows Vulkan** build on the official `ggml-org/llama.cpp` releases, even when the GitHub API is rate-limited, and unpacks it into `bin\`;
- prints the GPUs llama.cpp can see. You should see your card, for example `Vulkan0: AMD Radeon RX 9070 XT (16304 MiB)`;
- creates a random 256-bit key in `.apikey`. This file is git-ignored and must stay secret;
- installs Tailscale. Add `-Cloudflared` if you also want the Cloudflare quick-tunnel option.

### D · Start H

```powershell
powershell -ExecutionPolicy Bypass -File .\start-server.ps1
```

The first run downloads the model, about 20.5 GB. Wait for `server is listening on http://127.0.0.1:8080`. Later starts load from cache in about 15 seconds. Keep this window open, because closing it stops H.

### E · Test locally

Open **http://127.0.0.1:8080** for the built-in chat UI and paste your key in Settings. You can also test from the terminal:

```powershell
$key = Get-Content .apikey -Raw
curl.exe http://127.0.0.1:8080/v1/chat/completions -H "Authorization: Bearer $key" -H "Content-Type: application/json" `
  -d '{\"model\":\"H\",\"messages\":[{\"role\":\"user\",\"content\":\"What is your name?\"}]}'
```

### F · Put it on your tailnet

```powershell
& "C:\Program Files\Tailscale\tailscale.exe" up      # sign in (opens a link)
powershell -ExecutionPolicy Bypass -File .\expose.ps1 tailscale
```

The first time, Tailscale prints a link to **enable Serve/HTTPS** for your tailnet. Open it, click Enable, then run `expose.ps1 tailscale` again. You get a permanent URL like:

```
https://YOUR-PC.YOUR-TAILNET.ts.net  →  proxy http://127.0.0.1:8080
```

**Pick who can connect.** Both modes use the same URL, and you can switch at any time:

| Command | Who can connect | Client needs | Protection |
|---|---|---|---|
| `just public` | **Anyone on the internet** who has the URL (Tailscale Funnel) | Only URL and key | API key (256-bit, per person, revocable) |
| `just private` | Only devices you invited to your tailnet (Tailscale Serve) | Tailscale, URL and key | Tailnet **and** API key |

<details>
<summary><b>More options</b></summary>

| Command | Notes |
|---|---|
| `just expose cloudflare` | Temporary public `*.trycloudflare.com` URL that changes on every run. For quick demos (needs `setup.ps1 -Cloudflared`) |
| `just expose stop` | Turn off Tailscale serve and funnel. H is then reachable only on the server itself |
| `just expose status` | Show what is currently published |
</details>

### G · Invite devices and people

- **Your own devices:** install Tailscale and sign in with the same account. That's all.
- **Friends:** open the Tailscale admin console and either invite them as users or use **Share** on the server machine only.

### H · Connect clients

Send each person two things: the **URL** and the **API key** (`Get-Content .apikey`). They run the [60-second one-liner](#-connect-a-machine-in-60-seconds). OpenCode on the server itself can use `http://127.0.0.1:8080` with the same script:

```powershell
powershell -ExecutionPolicy Bypass -File .\client\setup-opencode.ps1 -Url http://127.0.0.1:8080 -Key (Get-Content .apikey -Raw)
```

### I · Open H Control

```powershell
just up        # starts the server in its own window, waits until it is healthy, then opens H Control
```

> **Daily routine:** `just up` to start, `just down` to stop. Tailscale Serve remembers its config, so `expose` is a one-time step.

### ⌨️ `just` commands

Install once with `winget install Casey.Just`, then run these from the repo folder:

| Command | What it does |
|---|---|
| `just up` | ★ Start the server (own window) and open **H Control** at localhost:8090 |
| `just down` | Stop the server and the dashboard |
| `just restart` | `down` then `up` |
| `just status` | Server health and Tailscale Serve status |
| `just server` / `just dash` | Run only the server, or only the dashboard, in this terminal |
| `just logs` | Follow the server log |
| `just public` / `just private` | Internet-public via Funnel (key only) / tailnet-only via Serve |
| `just expose [mode]` | `tailscale`, `funnel`, `cloudflare`, `stop`, `status` |
| `just setup` / `just update` | First-time install / update llama.cpp to the newest build |
| `just opencode` | Point OpenCode on this machine at H |

---

## 💻 Use H from anything

| Client | How |
|---|---|
| **OpenCode** | [One-liner](#-connect-a-machine-in-60-seconds), or copy [`client/opencode.json`](client/opencode.json) and set your URL and key |
| **Browser** | Open the URL. The llama.cpp chat UI is built in; paste the key in Settings |
| **Terminal chat** | [`client/ai-chat.ps1`](client/ai-chat.ps1) for Windows (nothing to install), [`client/ai-chat.py`](client/ai-chat.py) for any OS (stdlib only) |
| **Any OpenAI-compatible app** | Base URL `https://YOUR-PC.YOUR-TAILNET.ts.net/v1` · key from `.apikey` · model `H` |

```python
from openai import OpenAI

client = OpenAI(base_url="https://YOUR-PC.YOUR-TAILNET.ts.net/v1", api_key="sk-local-...")
reply = client.chat.completions.create(
    model="H",
    messages=[{"role": "user", "content": "Explain Mixture-of-Experts in two sentences."}],
)
print(reply.choices[0].message.content)
```

<details>
<summary><b>Manual OpenCode config</b> (<code>~/.config/opencode/opencode.json</code>)</summary>

```json
{
  "$schema": "https://opencode.ai/config.json",
  "model": "h/H",
  "providers": {
    "h": {
      "name": "H (local AI)",
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": { "baseURL": "https://YOUR-PC.YOUR-TAILNET.ts.net/v1", "apiKey": "sk-local-...", "timeout": false },
      "models": {
        "H": {
          "modelID": "H",
          "capabilities": { "tools": true, "input": ["text"], "output": ["text"] },
          "limit": { "context": 65536, "output": 16384 }
        }
      }
    }
  }
}
```

After editing, run `opencode service restart` and reopen the OpenCode app. The background service only reads the config when it starts.
</details>

---

## 📊 H Control: dashboard and API keys

`just up` (or `monitor.ps1`) serves **H Control** on **localhost:8090**: one page with two views, **Overview** and **API keys**, and a sidebar to switch between them. It's built with Tailwind and Lucide icons, has light and dark themes, and refreshes every 2 seconds. It only listens on localhost. The UI is in **English by default**, with a one-click **Tiếng Việt** toggle in the sidebar (remembered per browser).

<p align="center"><img src="assets/dashboard.png" alt="H Control overview: alerts, stat tiles, speed charts, per-slot throughput, cache usage, GPU, slots, events and request table" width="100%"></p>

### 🔑 Named API keys

Give every person or device its own key, and switch it off or delete it whenever you like.

<p align="center"><img src="assets/keys.png" alt="H Control API keys view" width="100%"></p>

- **Add key**: type a name ("Nam's laptop") and you get a fresh 256-bit key. **Copy invite message** gives you a ready-to-send text (in the UI language) with the URL, the key and the OpenCode one-liner.
- **Rename** (click the name), **show/copy**, **enable/disable** (toggle), **delete** (with a confirmation).
- llama-server reads keys only at startup (`--api-key-file`). When the active key set changes, a banner offers **Apply & restart**, which takes about 15 seconds.
- The owner key (`.apikey`) is locked on so the dashboard and local tools keep working. Keys are stored in `keys.json`, which is git-ignored.
- Write actions require a custom header, so other websites can't trigger them from your browser (CSRF-safe).

| Panel | What it tells you |
|---|---|
| **Alerts** | Server down, queued requests, errors, bad API-key attempts, truncated context, slow generation |
| **Speed per request** | Generation and prompt-reading tok/s over time. Hover any point for details |
| **Live per-slot speed** | Shows that two concurrent requests split throughput (≈ 42 → 15 tok/s each) |
| **Tokens per request** | New prompt tokens vs tokens reused from cache. OpenCode hits the cache a lot |
| **GPU / slots** | GPU % over 30 minutes and context used per slot |
| **Events & requests** | The log, filtered and deduplicated (`Invalid API Key ×10`), plus a full request table |

---

## 🚀 Performance & tuning

<p align="center"><img src="assets/tuning.svg" alt="Prompt processing: -ub 2048 256 tok/s, default mmap 345 tok/s, --load-mode none 1,081 tok/s" width="100%"></p>

All numbers were measured on the reference machine with llama.cpp b13097 (Vulkan) on 2026-12-09.

| Metric | Result |
|---|---|
| Generation, 1 active request | **~40–42 tok/s** |
| Generation, 2 concurrent requests | ~15 tok/s each |
| Prompt reading (18.7K tokens) | **~1,080 tok/s** (17 s) |
| Long context: 124K-token prompt, 1 slot × 262K | 698 tok/s (177 s), needle found ✅ |
| Server RAM / VRAM at 1 × 262K | ~14.7 GB / ~14.8 GB |
| Cold start (model cached) | ~15 s |

**What we learned**
- **Never pass `-ngl all` with a model that doesn't fit.** It disables `--fit`, so llama.cpp stops placing experts in RAM automatically.
- **`--load-mode none` gave a 3.1× faster prompt read** than the default mmap when experts sit in RAM. llama.cpp even prints a hint about this.
- **A bigger micro-batch (`-ub 2048`) was slower.** It costs VRAM, which pushes more experts to RAM. Keep 512.
- **Qwen3.5-35B-A3B uses hybrid attention**, mostly linear layers, so its KV cache is small. The full 262K context fits in one slot.
- **Qwen4-35B-A3B (UD-IQ4_XS) doesn't fit this machine well.** It is available as `$ModelProfile = "qwen4"`, measured on 2026-12-09:

  | Qwen4 setup | Generation | Prompt reading (18.7K) |
  |---|---|---|
  | Unsloth's `-ot per_layer_token_embd=CPU` | 12 tok/s (disables `--fit`, spills into shared GPU memory) | – |
  | `mmap` + `--lazy-mode on` | ~22 tok/s | – |
  | + MTP (`--spec-type draft-mtp`) | ~22–26 tok/s | **122 tok/s** |
  | + `--moe-cache-mib 2048` | 12 tok/s | – |
  | `--load-mode none` (engram in RAM) | 14.5 tok/s, RAM 29/32 GB | 112 tok/s |
  | **Qwen3.5 (shipped)** | **33–42 tok/s** | **1,080 tok/s** |

  Its 11.5 GB engram has to be read from the SSD (mmap), and that makes long prompts about 9× slower. Try it again on a GPU with 24 GB or more.

<details>
<summary><b>Knobs in <code>config.ps1</code></b></summary>

| Setting | Default | Notes |
|---|---|---|
| `$AgentName` | `H` | Model alias shown in `/v1/models` |
| `$ModelProfile` | `qwen3.5` | Which model profile in `$Profiles` to run (`qwen3.5`, `qwen4`). Each profile sets the source (`-hf` repo or `-m` local file), context, load mode and extra flags |
| `CtxSize` (per profile) | `262144` | Total context, split across slots. 262144 is Qwen3.5's full context |
| `$Parallel` | `1` | Concurrent requests. 1 = every request gets the full context; a second user waits in the queue. Use `2` to serve two people at once (context halves) |
| `$NCpuMoe` | `-1` | `-1` lets `--fit` decide. 0–40 forces N layers of experts to the CPU |
| `$BatchSize` | `512` | Micro-batch size. Measured best value |
| `$EnableVision` | `$false` | Loads the vision projector (needs more VRAM) |
</details>

---

## 🔐 Security model

- ✅ `llama-server` listens on **127.0.0.1 only**, so nothing on your LAN or the internet can reach it directly.
- ✅ Every `/v1`, `/metrics` and `/slots` call needs the **API key**. Requests without it get `401`.
- ✅ Remote access is **HTTPS through Tailscale**. You choose **public** (Funnel: anyone with the URL can connect, the key decides who gets in) or **tailnet-only** (Serve: invited devices only, plus the key).
- ✅ In public mode only the llama.cpp chat page and `/health` answer without a key. `/v1/*`, `/metrics` and `/slots` return `401`. H Control (port 8090) is never published.
- ✅ The dashboard listens on **localhost** and never sends the key to the browser.
- ❌ Don't change `--host` to `0.0.0.0`, and don't port-forward 8080 on your router.
- 🔑 **One key per person or device.** Revoke a single person in H Control (toggle off or delete, then Apply) without touching anyone else.

## 🧯 Troubleshooting

| Symptom | Fix |
|---|---|
| `--list-devices` doesn't show your GPU | Update the GPU driver (AMD Adrenalin for RDNA4) |
| Out of memory or crash while loading | Set `$NCpuMoe = 30` or lower `$CtxSize`. Make sure `-ngl` isn't forced |
| OpenCode says `Invalid API Key` | Run `opencode service restart` and reopen the app. The service caches config and environment at startup |
| Generation suddenly drops to ~15 tok/s | Two requests are running at once. That's expected (see the live per-slot chart) |
| Client can't connect | Is `start-server.ps1` running? Is the client signed in to the **same** tailnet? |
| Public URL times out (TLS never completes) while H works locally | A VPN on the server, such as **Cloudflare WARP**, is swallowing Tailscale's traffic. Disconnect it (`warp-cli disconnect`). H Control shows a red alert when WARP is on |
| `Serve is not enabled on your tailnet` | Open the link Tailscale prints and click Enable, then run `expose.ps1 tailscale` again |
| Script blocked | Run it with `powershell -ExecutionPolicy Bypass -File …` |

## 📁 Project structure

```
H/
├─ justfile                just up / down / restart / status / logs / expose …
├─ up.ps1 · down.ps1       start server + H Control in one go / stop both
├─ config.ps1              settings: model, context, slots, batch
├─ setup.ps1               one-time: llama.cpp Vulkan, API key, Tailscale/cloudflared
├─ start-server.ps1        runs llama-server (127.0.0.1, --api-key-file, --jinja, --fit)
├─ expose.ps1              tailscale | funnel | cloudflare | stop | status
├─ monitor.ps1             H Control backend on localhost:8090 (stats + key API)
├─ monitor/app.html        H Control UI: Overview + API keys (Tailwind, Lucide, SVG charts)
├─ client/
│  ├─ setup-opencode.ps1   one-command OpenCode setup (Windows)
│  ├─ setup-opencode.sh    one-command OpenCode setup (macOS / Linux)
│  ├─ opencode.json        manual OpenCode config template
│  ├─ ai-chat.ps1          terminal chat (Windows, nothing to install)
│  └─ ai-chat.py           terminal chat (any OS, stdlib only)
└─ assets/                 README visuals
```

## 🙏 Built on

[llama.cpp](https://github.com/ggml-org/llama.cpp) · [Qwen3.5](https://huggingface.co/Qwen) · [Unsloth GGUF](https://huggingface.co/unsloth/Qwen3.5-35B-A3B-GGUF) · [Tailscale](https://tailscale.com) · [OpenCode](https://opencode.ai)

<p align="center"><sub>Personal project · runs on one PC under a desk · made with ☕ and a lot of tok/s</sub></p>
