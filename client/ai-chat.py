#!/usr/bin/env python3
"""
ai-chat.py — Tool chat với H cho máy KHÁCH (Windows / macOS / Linux).
Chỉ dùng thư viện chuẩn Python 3.8+, không cần pip install.

  Lần đầu:   python ai-chat.py --setup
  Chat:      python ai-chat.py
  Hỏi nhanh: python ai-chat.py "Viết hàm fibonacci bằng Go"

Lệnh trong lúc chat:  /new (xóa lịch sử)  /think (ẩn/hiện suy nghĩ)  /exit
"""
import argparse
import json
import os
import sys
import urllib.error
import urllib.request

CONFIG_PATH = os.path.join(os.path.expanduser("~"), ".local-ai-client.json")
GRAY, CYAN, RESET = "\033[90m", "\033[36m", "\033[0m"

if os.name == "nt":
    os.system("")  # bật màu ANSI trên Windows terminal
try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stdin.reconfigure(encoding="utf-8")
except Exception:
    pass


def load_config():
    if os.path.exists(CONFIG_PATH):
        with open(CONFIG_PATH, encoding="utf-8") as f:
            return json.load(f)
    return None


def setup():
    print("Nhập thông tin chủ server đưa cho bạn.")
    url = input("URL server (vd https://may-chu.tailxxxx.ts.net): ").strip().rstrip("/")
    key = input("API key: ").strip()
    cfg = {"url": url, "key": key}
    with open(CONFIG_PATH, "w", encoding="utf-8") as f:
        json.dump(cfg, f)
    try:
        os.chmod(CONFIG_PATH, 0o600)
    except Exception:
        pass
    print(f"Đã lưu vào {CONFIG_PATH}")
    check(cfg)
    return cfg


def request(cfg, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        cfg["url"] + path,
        data=data,
        headers={"Authorization": f"Bearer {cfg['key']}", "Content-Type": "application/json"},
        method="POST" if data else "GET",
    )
    return urllib.request.urlopen(req, timeout=600)


def check(cfg):
    try:
        with request(cfg, "/v1/models") as r:
            models = [m["id"] for m in json.load(r).get("data", [])]
        print(f"{CYAN}Kết nối OK. Model: {', '.join(models)}{RESET}")
        return True
    except urllib.error.HTTPError as e:
        print(f"Lỗi HTTP {e.code}: {'sai API key' if e.code == 401 else e.reason}")
    except Exception as e:
        print(f"Không kết nối được: {e}")
    return False


def chat_once(cfg, messages, show_think):
    body = {"model": "H", "messages": messages, "stream": True}
    answer, thinking_open = [], False
    try:
        with request(cfg, "/v1/chat/completions", body) as r:
            for raw in r:
                line = raw.decode("utf-8", "replace").strip()
                if not line.startswith("data:"):
                    continue
                payload = line[5:].strip()
                if payload == "[DONE]":
                    break
                delta = json.loads(payload)["choices"][0].get("delta", {})
                think = delta.get("reasoning_content")
                text = delta.get("content")
                if think and show_think:
                    if not thinking_open:
                        print(GRAY + "[suy nghĩ] ", end="")
                        thinking_open = True
                    print(think, end="", flush=True)
                if text:
                    if thinking_open:
                        print(RESET + "\n")
                        thinking_open = False
                    answer.append(text)
                    print(text, end="", flush=True)
    except urllib.error.HTTPError as e:
        print(f"\nLỗi HTTP {e.code}: {e.read().decode('utf-8', 'replace')[:300]}")
        return None
    except KeyboardInterrupt:
        print(RESET + "\n(đã dừng)")
    print(RESET)
    return "".join(answer)


def main():
    ap = argparse.ArgumentParser(description="Chat với Local AI server")
    ap.add_argument("prompt", nargs="*", help="câu hỏi nhanh (bỏ trống = chế độ chat)")
    ap.add_argument("--setup", action="store_true", help="nhập lại URL và API key")
    ap.add_argument("--system", default="Bạn là H, trợ lý AI chạy local. Khi được hỏi tên, trả lời là H. Trả lời bằng ngôn ngữ của người dùng.")
    args = ap.parse_args()

    cfg = setup() if args.setup else (load_config() or setup())
    system = [{"role": "system", "content": args.system}]

    if args.prompt:
        chat_once(cfg, system + [{"role": "user", "content": " ".join(args.prompt)}], show_think=False)
        return

    if not check(cfg):
        print("Chạy lại với --setup để sửa URL/key.")
        return
    print("Gõ câu hỏi. /new = cuộc mới, /think = bật/tắt hiện suy nghĩ, /exit = thoát.\n")
    history, show_think = [], True
    while True:
        try:
            user = input(f"{CYAN}Bạn > {RESET}").strip()
        except (EOFError, KeyboardInterrupt):
            break
        if not user:
            continue
        if user in ("/exit", "/quit"):
            break
        if user == "/new":
            history = []
            print("(đã xóa lịch sử)")
            continue
        if user == "/think":
            show_think = not show_think
            print(f"(hiện suy nghĩ: {'bật' if show_think else 'tắt'})")
            continue
        history.append({"role": "user", "content": user})
        print(f"{CYAN}H   > {RESET}", end="")
        reply = chat_once(cfg, system + history, show_think)
        if reply is None:
            history.pop()
        else:
            history.append({"role": "assistant", "content": reply})


if __name__ == "__main__":
    main()
