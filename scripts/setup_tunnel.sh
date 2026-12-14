#!/usr/bin/env bash
# 一键配置 Colab 大模型的「固定访问地址 + API key」（Cloudflare 固定隧道）
#
# 直接运行（不用下载仓库，Mac / Linux）：
#   bash <(curl -fsSL https://raw.githubusercontent.com/crhywun/colab-llm/main/scripts/setup_tunnel.sh)
# 或者指定地址：
#   bash <(curl -fsSL https://raw.githubusercontent.com/crhywun/colab-llm/main/scripts/setup_tunnel.sh) llm.example.com
#
# 前提：你的域名已经托管在 Cloudflare（README 第 2 节）。
# 它会：安装 cloudflared → 浏览器登录 Cloudflare → 建隧道 → 把地址指向隧道 → 生成 key →
#       打印三项内容，照着填进 Colab 左侧钥匙图标（Secrets）即可。
# 想沿用自己的 key：LLM_API_KEY=你的key bash setup_tunnel.sh
# 想换隧道名（同一个 Cloudflare 账号配多个地址时）：TUNNEL_NAME=别的名字 bash setup_tunnel.sh
# Windows 用户：按 README 第 2 节「方式 B」在网页上操作，效果一样。
set -euo pipefail

TUNNEL_NAME="${TUNNEL_NAME:-colab-llm}"
BIN_DIR="$HOME/.local/bin"
DRY_RUN="${DRY_RUN:-0}"           # DRY_RUN=1：只检查和打印，不改 Cloudflare 上的任何东西

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }
ask()  { local a; read -r -p "$1" a < /dev/tty; printf '%s' "$a"; }

# ---------- 1. 要配置的地址 ----------
HOST="${1:-}"
if [[ -z "$HOST" ]]; then
  echo "要用的固定地址是什么？写成「子域名.你的域名」，例如 llm.example.com"
  HOST="$(ask '地址: ')"
fi
HOST="${HOST#https://}"; HOST="${HOST#http://}"; HOST="${HOST%%/*}"
[[ "$HOST" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || fail "地址格式不对：$HOST（应该像 llm.example.com）"

# ---------- 2. 安装 cloudflared ----------
export PATH="$BIN_DIR:$PATH"
if ! command -v cloudflared >/dev/null; then
  say "安装 cloudflared（Cloudflare 官方工具）..."
  OS="$(uname -s)"; ARCH="$(uname -m)"
  case "$ARCH" in x86_64|amd64) ARCH=amd64 ;; arm64|aarch64) ARCH=arm64 ;; *) fail "不支持的 CPU：$ARCH" ;; esac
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
    fail "这个脚本只支持 Mac 和 Linux。Windows 请按 README 在 Cloudflare 网页上操作。"
  fi
  chmod +x "$BIN_DIR/cloudflared" 2>/dev/null || true
  command -v cloudflared >/dev/null || fail "cloudflared 安装失败"
fi
echo "cloudflared: $(cloudflared --version 2>&1 | head -1)"

# ---------- 3. 登录 Cloudflare（只需一次） ----------
if [[ ! -f "$HOME/.cloudflared/cert.pem" ]]; then
  say "需要登录 Cloudflare：浏览器会打开授权页（没自动打开就复制下面的链接）"
  echo "在页面里选中你的域名 ${HOST#*.} ，点 Authorize。"
  [[ "$DRY_RUN" == 1 ]] && fail "DRY_RUN：还没登录，停在这里"
  cloudflared tunnel login
fi

# ---------- 4. 建隧道、把地址指向它 ----------
if cloudflared tunnel info "$TUNNEL_NAME" >/dev/null 2>&1; then
  echo "隧道 $TUNNEL_NAME 已存在，直接使用"
elif [[ "$DRY_RUN" == 1 ]]; then
  echo "DRY_RUN：会创建隧道 $TUNNEL_NAME"
else
  cloudflared tunnel create "$TUNNEL_NAME" >/dev/null && echo "已创建隧道 $TUNNEL_NAME"
fi

if [[ "$DRY_RUN" == 1 ]]; then
  echo "DRY_RUN：会把 $HOST 指向隧道 $TUNNEL_NAME"
else
  if ! OUT="$(cloudflared tunnel route dns "$TUNNEL_NAME" "$HOST" 2>&1)"; then
    echo "$OUT" | tail -2
    if echo "$OUT" | grep -qi "already exists"; then
      [[ "$(ask "$HOST 已经有一条 DNS 记录，要改成指向这条隧道吗？原来的会被覆盖 [y/N] ")" =~ ^[Yy]$ ]] \
        || fail "没有修改。换一个子域名再运行一次即可。"
      cloudflared tunnel route dns --overwrite-dns "$TUNNEL_NAME" "$HOST" 2>&1 | tail -1
    else
      fail "绑定地址失败。常见原因：$HOST 的主域名不在你登录时选的那个 Cloudflare 账号里。"
    fi
  else
    echo "$OUT" | tail -1
  fi
fi

# ---------- 5. 隧道 token 和 API key ----------
if [[ "$DRY_RUN" == 1 ]]; then
  TOKEN="（DRY_RUN：这里会是 eyJ 开头的隧道 token）"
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

# ---------- 6. 输出 ----------
say "✅ 完成！把下面三项填到 Colab 左侧钥匙图标（Secrets）里，名字要一模一样："
printf '\n  %-16s %s\n' "名称" "值"
printf '  %-16s %s\n' "CF_TUNNEL_TOKEN" "$TOKEN"
printf '  %-16s %s\n' "CF_HOSTNAME" "$HOST"
printf '  %-16s %s\n' "LLM_API_KEY" "$KEY"
cat <<EOF

聊天软件里这样填（选「OpenAI 兼容」）：
  API 地址: https://$HOST/v1
  API Key : $KEY
  模型名  : 看你用的 notebook，README 第 1 节有表

⚠️ token 和 key 等于你这台服务的钥匙，不要发给别人、不要截图公开。
EOF

# 顺手存一份到本地，方便以后再看（只有你自己能读）
OUTFILE="$HOME/.colab-llm-secrets.txt"
if [[ "$DRY_RUN" != 1 ]]; then
  umask 077
  printf 'CF_TUNNEL_TOKEN=%s\nCF_HOSTNAME=%s\nLLM_API_KEY=%s\n' "$TOKEN" "$HOST" "$KEY" > "$OUTFILE"
  echo "（这三项也存到了 $OUTFILE ）"
  # 在仓库目录里运行时，顺便生成 chat.py 用的 .env
  REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd || true)"
  if [[ -n "$REPO_DIR" && -f "$REPO_DIR/chat.py" ]]; then
    printf 'COLAB_LLM_URL=https://%s/v1\nCOLAB_LLM_KEY=%s\nCOLAB_LLM_MODEL=qwen4-35b\n' "$HOST" "$KEY" > "$REPO_DIR/.env"
    echo "（也生成了 $REPO_DIR/.env，python3 chat.py 可以直接用）"
  fi
fi
