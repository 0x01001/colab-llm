#!/usr/bin/env python3
"""Gọi llama-server trên Colab từ máy Mac qua API tương thích với OpenAI. Chỉ dùng thư viện chuẩn.

Cách dùng:
  python3 chat.py              # Trò chuyện nhiều lượt (/clear để xóa lịch sử, /exit để thoát)
  python3 chat.py "Xin chào"   # Hỏi một lần

Thông tin kết nối được đọc từ file .env cùng thư mục (cell thứ 5 trên Colab sẽ in ra các giá trị này):
  COLAB_LLM_URL=https://xxx.trycloudflare.com/v1
  COLAB_LLM_KEY=...
  COLAB_LLM_MODEL=qwen3.8-27b
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path


def load_env():
    env_file = Path(__file__).with_name(".env")
    if env_file.exists():
        for line in env_file.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                os.environ.setdefault(k.strip().removeprefix("export ").strip(), v.strip())
    missing = [k for k in ("COLAB_LLM_URL", "COLAB_LLM_KEY") if not os.environ.get(k)]
    if missing:
        sys.exit(f"Thiếu {', '.join(missing)}: dán output của cell thứ 5 trên Colab vào {env_file}")
    return (os.environ["COLAB_LLM_URL"].rstrip("/"), os.environ["COLAB_LLM_KEY"],
            os.environ.get("COLAB_LLM_MODEL", "qwen3.8-27b"))


def stream_chat(url, key, model, messages, max_tokens=4096):
    req = urllib.request.Request(
        f"{url}/chat/completions",
        data=json.dumps({"model": model, "messages": messages, "stream": True,
                         "max_tokens": max_tokens,
                         "stream_options": {"include_usage": True}}).encode(),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {key}",
                 "User-Agent": "colab-llm-chat/1.0"},  # Cloudflare chặn User-Agent mặc định của Python-urllib (lỗi 1010)
    )
    t0, first, n, answer, in_think = time.time(), None, 0, [], False
    with urllib.request.urlopen(req, timeout=600) as resp:
        for raw in resp:
            line = raw.decode().strip()
            if not line.startswith("data: ") or line == "data: [DONE]":
                continue
            chunk = json.loads(line[6:])
            if chunk.get("usage"):
                n = chunk["usage"].get("completion_tokens", n)
            for c in chunk.get("choices", []):
                d = c.get("delta", {})
                think, text = d.get("reasoning_content"), d.get("content")
                if (think or text) and first is None:
                    first = time.time()
                if think:
                    if not in_think:
                        print("\033[2m[Đang suy luận] ", end="")
                        in_think = True
                    print(think, end="", flush=True)
                if text:
                    if in_think:
                        print("\033[0m\n")
                        in_think = False
                    print(text, end="", flush=True)
                    answer.append(text)
    if in_think:
        print("\033[0m")
    dt = time.time() - (first or t0)
    print(f"\n\033[2m--- Token đầu tiên sau {(first or t0) - t0:.2f}s | {n} tokens | {n / dt if dt else 0:.1f} tok/s ---\033[0m")
    return "".join(answer)


def main():
    url, key, model = load_env()
    try:
        if len(sys.argv) > 1:
            stream_chat(url, key, model, [{"role": "user", "content": " ".join(sys.argv[1:])}])
            return
        history = []
        print(f"Đã kết nối tới {url} ({model}). Gõ /clear để xóa lịch sử, /exit để thoát.")
        while True:
            try:
                q = input("\n> ").strip()
            except (EOFError, KeyboardInterrupt):
                break
            if q in ("/exit", "/quit"):
                break
            if q == "/clear":
                history = []
                print("Đã xóa lịch sử trò chuyện.")
                continue
            if not q:
                continue
            history.append({"role": "user", "content": q})
            history.append({"role": "assistant", "content": stream_chat(url, key, model, history)})
    except urllib.error.HTTPError as e:
        sys.exit(f"HTTP {e.code}: {e.read().decode()[:300]}"
                 + ("\n(401 = API key không đúng. Khi chạy lại bước 3 trên Colab, API key sẽ thay đổi. Hãy cập nhật .env.)" if e.code == 401 else ""))
    except urllib.error.URLError as e:
        sys.exit(f"Không thể kết nối tới {url}: {e.reason}\n(Runtime Colab đã ngắt kết nối hoặc địa chỉ tunnel đã thay đổi. Hãy chạy lại bước 5 và cập nhật .env.)")


if __name__ == "__main__":
    main()
