#!/bin/bash
# 一鍵初始化 .env：自動產生密碼與密鑰
# 用法：./scripts/setup.sh
set -euo pipefail

# 顏色（避免深藍）
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
CYAN='\033[1;36m'
RESET='\033[0m'

cd "$(dirname "$0")/.."

if [[ ! -f .env.example ]]; then
  echo "找不到 .env.example，請確認在 repo 根目錄執行" >&2
  exit 1
fi

if [[ ! -f .env ]]; then
  cp .env.example .env
  echo -e "${GREEN}✓${RESET} 已從 .env.example 建立 .env"
fi

# 產生隨機字串：openssl 不在時 fallback /dev/urandom
gen_pass() {
  local len="${1:-24}"
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -base64 "$len" | tr -d '/+=\n' | cut -c1-"$len"
  else
    LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$len"
  fi
}

gen_hex() {
  local len="${1:-32}"
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex "$len"
  else
    LC_ALL=C tr -dc 'a-f0-9' </dev/urandom | head -c $((len * 2))
  fi
}

# 替換 .env 中為 changeme 或空值的欄位
update_var() {
  local key="$1"
  local val="$2"
  if grep -qE "^${key}=" .env; then
    # 已存在：只在值是 changeme/空 時替換
    local current
    current=$(grep -E "^${key}=" .env | head -1 | cut -d= -f2-)
    if [[ -z "$current" || "$current" == "changeme" || "$current" == "changeme-please-run-setup-sh" ]]; then
      # macOS 與 Linux 兼容的 in-place sed
      sed -i.bak -E "s|^${key}=.*|${key}=${val}|" .env && rm -f .env.bak
      echo -e "${GREEN}✓${RESET} 產生 ${CYAN}${key}${RESET}"
      return 0
    else
      echo -e "${YELLOW}-${RESET} ${CYAN}${key}${RESET} 已有自訂值，保留"
      return 1
    fi
  else
    echo "${key}=${val}" >> .env
    echo -e "${GREEN}✓${RESET} 新增 ${CYAN}${key}${RESET}"
    return 0
  fi
}

VNC_PASS=$(gen_pass 16)
WEB_PASS=$(gen_pass 20)
COOKIE_SECRET=$(gen_hex 32)

# ---- SSH key：沒有就產，已有就用 ----
SSH_DIR="${HOME}/.ssh"
SSH_KEY="${SSH_DIR}/id_ed25519"
SSH_PUB="${SSH_KEY}.pub"
key_generated=false

mkdir -p "$SSH_DIR" && chmod 700 "$SSH_DIR"

if [[ ! -f "$SSH_PUB" ]]; then
  # 找看看有沒有其他現成 pub key
  existing_pub=$(ls "$SSH_DIR"/*.pub 2>/dev/null | head -1 || true)
  if [[ -n "$existing_pub" ]]; then
    SSH_PUB="$existing_pub"
    echo -e "${YELLOW}-${RESET} 沿用現有公鑰 ${CYAN}${SSH_PUB}${RESET}"
  else
    echo -e "${GREEN}✓${RESET} 產生新 SSH key: ${CYAN}${SSH_KEY}${RESET}"
    ssh-keygen -t ed25519 -f "$SSH_KEY" -N "" -C "hfpw-$(hostname)-$(date +%Y%m%d)" -q
    key_generated=true
  fi
fi

# 加進 keys/authorized_keys（避免重複）
mkdir -p keys
# container 跑過後 authorized_keys 可能被 root 擁有，自動修
if [[ -e keys/authorized_keys && ! -w keys/authorized_keys ]]; then
  echo -e "${YELLOW}-${RESET} keys/authorized_keys 不可寫（可能被 container 改成 root），sudo chown 修正"
  sudo chown -R "$(id -u):$(id -g)" keys/ || {
    echo "chown 失敗，請手動執行：sudo chown -R \$(id -u):\$(id -g) keys/" >&2
    exit 1
  }
fi
touch keys/authorized_keys
PUB_CONTENT=$(cat "$SSH_PUB")
if grep -qF "$PUB_CONTENT" keys/authorized_keys 2>/dev/null; then
  echo -e "${YELLOW}-${RESET} 公鑰已在 keys/authorized_keys 中，跳過"
else
  echo "$PUB_CONTENT" >> keys/authorized_keys
  echo -e "${GREEN}✓${RESET} 公鑰已加入 ${CYAN}keys/authorized_keys${RESET}"
fi

vnc_changed=false
web_changed=false

update_var "VNC_PASSWORD" "$VNC_PASS" && vnc_changed=true || true
update_var "WEB_PASSWORD" "$WEB_PASS" && web_changed=true || true
update_var "WEB_COOKIE_SECRET" "$COOKIE_SECRET" >/dev/null || true

echo ""
if $vnc_changed || $web_changed; then
  echo "================================================"
  echo -e "${GREEN}設定完成！以下密碼只顯示一次，請妥善保存：${RESET}"
  echo "================================================"
  if $vnc_changed; then
    echo -e "  VNC 密碼:          ${CYAN}${VNC_PASS}${RESET}"
  fi
  if $web_changed; then
    echo -e "  Web Terminal 密碼: ${CYAN}${WEB_PASS}${RESET}"
  fi
  echo "================================================"
  echo ""
  echo "下一步："
  echo "  1. docker compose up -d --build"
  echo "  2. 瀏覽器打開 http://localhost:8080 用上面的密碼登入"
  echo "     或 SSH：ssh -i ${SSH_KEY%.pub} -p 2222 dev@localhost"
else
  echo -e "${YELLOW}.env 已經有完整設定，無需變動。${RESET}"
  echo ""
  echo "若要查看現有密碼："
  echo -e "  ${CYAN}grep -E '^(VNC_PASSWORD|WEB_PASSWORD)=' .env${RESET}"
  echo ""
  echo "若要重新產生所有密碼（會覆寫 .env）："
  echo -e "  ${CYAN}rm .env && ./scripts/setup.sh${RESET}"
fi
