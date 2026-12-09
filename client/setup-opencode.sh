#!/usr/bin/env bash
# ============================================================
#  setup-opencode.sh — Connect OpenCode on this macOS / Linux machine to an H server
#
#  One-liner:
#    curl -fsSL https://raw.githubusercontent.com/hoaiphongdev/H/main/client/setup-opencode.sh | bash
#
#  Non-interactive:
#    curl -fsSL .../setup-opencode.sh | H_URL=https://xxx.ts.net H_KEY=sk-local-... bash
# ============================================================
set -euo pipefail

CONFIG_DIR="${OPENCODE_CONFIG_DIR:-$HOME/.config/opencode}"
CONTEXT="${H_CONTEXT:-}"
c() { printf '\033[36m%s\033[0m\n' "$*"; }
ok() { printf '    \033[32mOK\033[0m  %s\n' "$*"; }
bad() { printf '    \033[31m!!\033[0m  %s\n' "$*"; }

c ""
c "   H  -  OpenCode client setup"
c "   ---------------------------"

# ---------- 1. OpenCode ----------
c "==> Checking OpenCode"
if ! command -v opencode >/dev/null 2>&1; then
  echo "    Installing OpenCode..."
  curl -fsSL https://opencode.ai/install | bash
  export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$PATH"
fi
if command -v opencode >/dev/null 2>&1; then ok "OpenCode: $(command -v opencode)"; else bad "OpenCode not found - install from https://opencode.ai"; fi

# ---------- 2. Server URL + key ----------
c "==> H server"
URL="${H_URL:-}"; KEY="${H_KEY:-}"
# read from the terminal even when the script itself is piped into bash
if [ -z "$URL" ]; then read -r -p "    Server URL (e.g. https://my-pc.tailxxxx.ts.net): " URL </dev/tty; fi
if [ -z "$KEY" ]; then read -r -p "    API key (sk-local-...): " KEY </dev/tty; fi
URL="${URL%/}"; URL="${URL%/v1}"; KEY="$(echo "$KEY" | tr -d '[:space:]')"

echo "    Checking $URL ..."
HTTP=$(curl -s --connect-timeout 10 --max-time 15 -o /tmp/h-models.json -w '%{http_code}' -H "Authorization: Bearer $KEY" "$URL/v1/models" || true)
if [ "$HTTP" = "401" ]; then bad "Server reached, but the API key is wrong."; exit 1; fi
if [ "$HTTP" != "200" ]; then
  bad "Cannot reach $URL (HTTP $HTTP)"
  echo "    - Check the URL (open it in a browser - you should see a chat page)."
  echo "    - Is the server online? Ask the owner."
  echo "    - If the owner runs H in tailnet-only mode, install Tailscale and join their tailnet: https://tailscale.com/download"
  exit 1
fi
MODEL=$(sed -n 's/.*"id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' /tmp/h-models.json | head -n1)
MODEL="${MODEL:-H}"
# Display name from the real GGUF file, e.g. "H (Qwen3.5-35B-A3B-Q4_K_M)"
GGUF=$(curl -s --max-time 10 -H "Authorization: Bearer $KEY" "$URL/props" | sed -n 's/.*"model_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed 's#.*[\\/]##; s/\.gguf$//')
DISPLAY_NAME="$MODEL"; [ -n "$GGUF" ] && DISPLAY_NAME="$MODEL ($GGUF)"
# Per-request context comes from the server (meta.n_ctx) unless H_CONTEXT is set
if [ -z "$CONTEXT" ]; then
  CONTEXT=$(grep -o '"n_ctx":[0-9]*' /tmp/h-models.json | head -n1 | cut -d: -f2 || true)
fi
CONTEXT="${CONTEXT:-65536}"
ok "Connected. Model: $DISPLAY_NAME - context $CONTEXT tokens"

# ---------- 3. Config ----------
c "==> Writing OpenCode config"
mkdir -p "$CONFIG_DIR"
CFG="$CONFIG_DIR/opencode.json"
if [ -f "$CFG" ]; then cp "$CFG" "$CFG.bak-$(date +%Y%m%d-%H%M%S)"; echo "    Existing config backed up."; fi
umask 077
cat > "$CFG" <<EOF
{
  "\$schema": "https://opencode.ai/config.json",
  "model": "h/$MODEL",
  "small_model": "h/$MODEL",
  "providers": {
    "h": {
      "name": "H (local AI)",
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "$URL/v1",
        "apiKey": "$KEY",
        "timeout": false,
        "chunkTimeout": 300000
      },
      "models": {
        "$MODEL": {
          "name": "$DISPLAY_NAME",
          "modelID": "$MODEL",
          "capabilities": { "tools": true, "input": ["text"], "output": ["text"] },
          "limit": { "context": $CONTEXT, "output": 16384 }
        }
      }
    }
  }
}
EOF
ok "$CFG"

# ---------- 4. Restart service ----------
if command -v opencode >/dev/null 2>&1; then
  c "==> Restarting OpenCode background service"
  opencode service restart >/dev/null 2>&1 && ok "Restarted" || echo "    (service not running yet - fine)"
fi

printf '\n\033[32m   Done! cd into your project and run:  opencode\033[0m\n\n'
