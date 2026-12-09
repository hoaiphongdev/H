# ============================================================
#  setup-opencode.ps1 - Connect OpenCode on THIS Windows machine to an H server
#
#  One-liner (PowerShell):
#    irm https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.ps1 | iex
#
#  Or with arguments (no prompts):
#    & ([scriptblock]::Create((irm https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.ps1))) -Url https://xxx.ts.net -Key sk-local-...
#
#  What it does:
#    1. Installs OpenCode (winget) if missing
#    2. Checks the H server is reachable and the API key works
#    3. Writes ~/.config/opencode/opencode.json with H as the default model
#       (backs up any existing file first)
#    4. Restarts the OpenCode background service so it picks up the config
# ============================================================
param(
    [string]$Url,
    [string]$Key,
    [string]$ConfigDir = (Join-Path $HOME ".config\opencode"),
    [int]$Context = 0,   # 0 = read from the server (per-request context)
    [switch]$SkipInstall
)
$ErrorActionPreference = "Stop"
function Write-Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Write-Ok($m)   { Write-Host "    OK  $m" -ForegroundColor Green }
function Write-Bad($m)  { Write-Host "    !!  $m" -ForegroundColor Red }

Write-Host @"

   H  -  OpenCode client setup
   ---------------------------
"@ -ForegroundColor Cyan

# ---------- 1. OpenCode ----------
Write-Step "Checking OpenCode"
$oc = (Get-Command opencode -ErrorAction SilentlyContinue).Source
if (-not $oc) {
    $cand = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Anomaly.OpenCode*\opencode.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cand) { $oc = $cand.FullName }
}
if (-not $oc -and -not $SkipInstall) {
    Write-Host "    Installing OpenCode via winget..."
    winget install --id Anomaly.OpenCode -e --silent --accept-source-agreements --accept-package-agreements | Out-Null
    $cand = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Anomaly.OpenCode*\opencode.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cand) { $oc = $cand.FullName }
}
if ($oc) { Write-Ok "OpenCode: $oc" } else { Write-Bad "OpenCode not found. Install it from https://opencode.ai and re-run." }

# ---------- 2. Server URL + key ----------
Write-Step "H server"
if (-not $Url) { $Url = Read-Host "    Server URL (e.g. https://my-pc.tailxxxx.ts.net)" }
if (-not $Key) { $Key = Read-Host "    API key (sk-local-...)" }
$Url = $Url.Trim().TrimEnd('/') -replace '/v1$', ''
$Key = $Key.Trim()

try {
    Write-Host "    Checking $Url ..."
    $models = Invoke-RestMethod "$Url/v1/models" -Headers @{ Authorization = "Bearer $Key" } -TimeoutSec 15
    $modelId = $models.data[0].id
    if ($Context -le 0) { $Context = [int]$models.data[0].meta.n_ctx; if ($Context -le 0) { $Context = 65536 } }
    # Display name from the real GGUF file, e.g. "H (Qwen3.5-35B-A3B-Q4_K_M)"
    $displayName = "H"
    try {
        $props = Invoke-RestMethod "$Url/props" -Headers @{ Authorization = "Bearer $Key" } -TimeoutSec 10
        $file = [IO.Path]::GetFileNameWithoutExtension(($props.model_path -split '[\\/]')[-1])
        if ($file) { $displayName = "$modelId ($file)" }
    } catch {}
    Write-Ok "Connected. Model: $displayName - context $Context tokens"
} catch {
    $code = $null; try { $code = $_.Exception.Response.StatusCode.value__ } catch {}
    if ($code -eq 401) { Write-Bad "Server reached, but the API key is wrong."; return }
    Write-Bad "Cannot reach $Url"
    Write-Host "    - Check the URL (open it in a browser - you should see a chat page)."
    Write-Host "    - Is the server online? Ask the owner."
    Write-Host "    - If the owner runs H in tailnet-only mode, install Tailscale and join their tailnet: https://tailscale.com/download"
    return
}

# ---------- 3. Config ----------
Write-Step "Writing OpenCode config"
New-Item -ItemType Directory -Force $ConfigDir | Out-Null
$cfgPath = Join-Path $ConfigDir "opencode.json"
if (Test-Path $cfgPath) {
    $bak = "$cfgPath.bak-" + (Get-Date -Format "yyyyMMdd-HHmmss")
    Copy-Item $cfgPath $bak
    Write-Host "    Existing config backed up to $bak"
}
$cfg = [ordered]@{
    '$schema'   = "https://opencode.ai/config.json"
    model       = "h/$modelId"
    small_model = "h/$modelId"
    providers   = [ordered]@{
        h = [ordered]@{
            name     = "H (local AI)"
            package  = "@opencode/ai/providers/openai-compatible"
            settings = [ordered]@{ baseURL = "$Url/v1"; apiKey = $Key; timeout = $false; chunkTimeout = 300000 }
            models   = [ordered]@{
                $modelId = [ordered]@{
                    name         = $displayName
                    modelID      = $modelId
                    capabilities = [ordered]@{ tools = $true; input = @("text"); output = @("text") }
                    limit        = [ordered]@{ context = $Context; output = 16384 }
                }
            }
        }
    }
}
[IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 10), (New-Object Text.UTF8Encoding($false)))
Write-Ok $cfgPath

# ---------- 4. Restart service ----------
if ($oc) {
    Write-Step "Restarting OpenCode background service"
    try { & $oc service restart 2>&1 | Out-Null; Write-Ok "Restarted" } catch { Write-Host "    (service not running yet - fine)" }
}

Write-Host @"

   Done! Open a terminal in your project folder and run:

       opencode

   H is the default model. If the OpenCode desktop app is open, close and reopen it.

"@ -ForegroundColor Green
