#!/usr/bin/env bash
# Tự động thiết lập địa chỉ cố định và API key cho LLM trên Colab qua Cloudflare Tunnel
#
# Chạy trực tiếp trên Mac / Linux (không cần tải repo):
#   bash <(curl -fsSL https://raw.githubusercontent.com/crhywun/colab-llm/main/scripts/setup_tunnel.sh)
# Hoặc chỉ định địa chỉ:
#   bash <(curl -fsSL https://raw.githubusercontent.com/crhywun/colab-llm/main/scripts/setup_tunnel.sh) llm.example.com
#
# Điều kiện: tên miền của bạn đã được quản lý trên Cloudflare (mục 2 trong README).
# Script sẽ cài cloudflared → đăng nhập Cloudflare qua trình duyệt → tạo tunnel → trỏ địa chỉ tới tunnel → tạo API key →
#          in ra ba giá trị để bạn nhập vào Secrets (biểu tượng chìa khóa bên trái trong Colab).
# Dùng lại API key của bạn: LLM_API_KEY=your-key bash setup_tunnel.sh
# Đổi tên tunnel (khi dùng nhiều địa chỉ trên cùng tài khoản Cloudflare): TUNNEL_NAME=another-name bash setup_tunnel.sh
# Trên Windows, làm theo cách B ở mục 2 trong README để thiết lập trên web với kết quả tương tự.
set -euo pipefail

TUNNEL_NAME="${TUNNEL_NAME:-colab-llm}"
BIN_DIR="$HOME/.local/bin"
DRY_RUN="${DRY_RUN:-0}"           # DRY_RUN=1: chỉ kiểm tra và in thông tin, không thay đổi gì trên Cloudflare

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }
ask()  { local a; read -r -p "$1" a < /dev/tty; printf '%s' "$a"; }

# ---------- 1. Địa chỉ cần thiết lập ----------
HOST="${1:-}"
if [[ -z "$HOST" ]]; then
  echo "Bạn muốn dùng địa chỉ cố định nào? Nhập tên miền phụ, ví dụ: llm.example.com"
  HOST="$(ask 'Địa chỉ: ')"
fi
HOST="${HOST#https://}"; HOST="${HOST#http://}"; HOST="${HOST%%/*}"
[[ "$HOST" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || fail "Địa chỉ không đúng định dạng: $HOST (ví dụ hợp lệ: llm.example.com)"

# ---------- 2. Cài cloudflared ----------
export PATH="$BIN_DIR:$PATH"
if ! command -v cloudflared >/dev/null; then
  say "Đang cài cloudflared (công cụ chính thức của Cloudflare)..."
  OS="$(uname -s)"; ARCH="$(uname -m)"
  case "$ARCH" in x86_64|amd64) ARCH=amd64 ;; arm64|aarch64) ARCH=arm64 ;; *) fail "CPU không được hỗ trợ: $ARCH" ;; esac
  URL="https://github.com/cloudflare/cloudflared/releases/latest/download"
  mkdir -p "$BIN_DIR"
  if [[ "$OS" == Darwin ]]; then
    if command -v brew >/dev/null; then
      brew install cloudflared
    else
      TMP="$(mktemp -d)"
      curl -fsSL "$URL/cloudflared-darwin-$ARCH.tgz" -o "$TMP/c.tgz"
      tar -xzf "$TMP/c.tgz" -C "$TMP" && mv "$TMP/cloudflared" "$BIN_DIR/cloudflared" && rm -rf "$TMP"
    fi
  elif [[ "$OS" == Linux ]]; then
    curl -fsSL "$URL/cloudflared-linux-$ARCH" -o "$BIN_DIR/cloudflared"
  else
    fail "Script này chỉ hỗ trợ Mac và Linux. Trên Windows, hãy làm theo hướng dẫn trong README để thiết lập trên trang web Cloudflare."
  fi
  chmod +x "$BIN_DIR/cloudflared" 2>/dev/null || true
  command -v cloudflared >/dev/null || fail "Không thể cài cloudflared"
fi
echo "cloudflared: $(cloudflared --version 2>&1 | head -1)"

# ---------- 3. Đăng nhập Cloudflare (chỉ cần một lần) ----------
if [[ ! -f "$HOME/.cloudflared/cert.pem" ]]; then
  say "Bạn cần đăng nhập Cloudflare. Nếu trình duyệt không tự mở trang cấp quyền, hãy sao chép liên kết bên dưới."
  echo "Trên trang cấp quyền, chọn tên miền ${HOST#*.} rồi nhấn Authorize."
  [[ "$DRY_RUN" == 1 ]] && fail "DRY_RUN: chưa đăng nhập nên script sẽ dừng tại đây."
  cloudflared tunnel login
fi

# ---------- 4. Tạo tunnel và trỏ địa chỉ tới tunnel ----------
if cloudflared tunnel info "$TUNNEL_NAME" >/dev/null 2>&1; then
  echo "Dùng lại tunnel $TUNNEL_NAME đã có."
elif [[ "$DRY_RUN" == 1 ]]; then
  echo "DRY_RUN: sẽ tạo tunnel $TUNNEL_NAME"
else
  cloudflared tunnel create "$TUNNEL_NAME" >/dev/null && echo "Đã tạo tunnel $TUNNEL_NAME"
fi

if [[ "$DRY_RUN" == 1 ]]; then
  echo "DRY_RUN: sẽ trỏ $HOST tới tunnel $TUNNEL_NAME"
else
  if ! OUT="$(cloudflared tunnel route dns "$TUNNEL_NAME" "$HOST" 2>&1)"; then
    echo "$OUT" | tail -2
    if echo "$OUT" | grep -qi "already exists"; then
      [[ "$(ask "$HOST đã có bản ghi DNS. Bạn có muốn ghi đè bản ghi hiện tại để trỏ tới tunnel này không? [y/N] ")" =~ ^[Yy]$ ]] \
        || fail "Không có thay đổi nào. Hãy chọn tên miền phụ khác rồi chạy lại."
      cloudflared tunnel route dns --overwrite-dns "$TUNNEL_NAME" "$HOST" 2>&1 | tail -1
    else
      fail "Không thể gắn địa chỉ. Nguyên nhân thường gặp: tên miền chính của $HOST không thuộc tài khoản Cloudflare bạn đã chọn khi đăng nhập."
    fi
  else
    echo "$OUT" | tail -1
  fi
fi

# ---------- 5. Tunnel token và API key ----------
if [[ "$DRY_RUN" == 1 ]]; then
  TOKEN="(DRY_RUN: đây sẽ là tunnel token bắt đầu bằng eyJ)"
else
  TOKEN="$(cloudflared tunnel token "$TUNNEL_NAME")"
fi
if [[ -n "${LLM_API_KEY:-}" ]]; then
  KEY="$LLM_API_KEY"
elif command -v openssl >/dev/null; then
  KEY="$(openssl rand -base64 33 | tr '+/' '-_' | tr -d '=\n')"
else
  KEY="$(head -c 33 /dev/urandom | base64 | tr '+/' '-_' | tr -d '=\n')"
fi

# ---------- 6. Hiển thị kết quả ----------
say "✅ Hoàn tất! Nhấn biểu tượng chìa khóa bên trái trong Colab (Secrets) và nhập ba mục sau, giữ nguyên tên từng mục:"
printf '\n  %-16s %s\n' "Tên" "Giá trị"
printf '  %-16s %s\n' "CF_TUNNEL_TOKEN" "$TOKEN"
printf '  %-16s %s\n' "CF_HOSTNAME" "$HOST"
printf '  %-16s %s\n' "LLM_API_KEY" "$KEY"
cat <<EOF

Trong ứng dụng chat, chọn chế độ tương thích với OpenAI và nhập:
  URL API : https://$HOST/v1
  API Key : $KEY
  Model   : Tùy theo notebook bạn dùng, xem bảng ở mục 1 trong README.

⚠️ Token và API key cho phép truy cập dịch vụ của bạn. Không chia sẻ với người khác hoặc đăng công khai ảnh chụp màn hình chứa các giá trị này.
EOF

# Lưu một bản trên máy để tra cứu sau (chỉ bạn có quyền đọc)
OUTFILE="$HOME/.colab-llm-secrets.txt"
if [[ "$DRY_RUN" != 1 ]]; then
  umask 077
  printf 'CF_TUNNEL_TOKEN=%s\nCF_HOSTNAME=%s\nLLM_API_KEY=%s\n' "$TOKEN" "$HOST" "$KEY" > "$OUTFILE"
  echo "Đã lưu ba mục này vào $OUTFILE"
  # Khi chạy trong repo, tạo thêm file .env cho chat.py
  REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd || true)"
  if [[ -n "$REPO_DIR" && -f "$REPO_DIR/chat.py" ]]; then
    printf 'COLAB_LLM_URL=https://%s/v1\nCOLAB_LLM_KEY=%s\nCOLAB_LLM_MODEL=qwen4-35b\n' "$HOST" "$KEY" > "$REPO_DIR/.env"
    echo "Đã tạo $REPO_DIR/.env. Bạn có thể chạy ngay python3 chat.py."
  fi
fi
