#!/bin/bash
# 容器啟動：同步 SSH 公鑰、寫 Claude MCP 設定、啟動 web-terminal 與 sshd
set -euo pipefail

# 產生 host key (若尚未存在)
ssh-keygen -A

# 同步 authorized_keys 自 /keys volume
mkdir -p /home/dev/.ssh
if [[ -f /keys/authorized_keys ]]; then
  cp /keys/authorized_keys /home/dev/.ssh/authorized_keys
  echo "Loaded $(wc -l < /home/dev/.ssh/authorized_keys) SSH key(s)"
else
  echo "WARNING: /keys/authorized_keys not found, SSH 登入將失敗"
  : > /home/dev/.ssh/authorized_keys
fi
chown -R dev:dev /home/dev/.ssh
chmod 700 /home/dev/.ssh
chmod 600 /home/dev/.ssh/authorized_keys

# 持久化 Claude Code 狀態：volume 掛在 /home/dev/.claude-data
# 把 ~/.claude（目錄）與 ~/.claude.json（檔案）都 symlink 進 volume
install -d -o dev -g dev /home/dev/.claude-data
install -d -o dev -g dev /home/dev/.claude-data/.claude
if [[ ! -f /home/dev/.claude-data/.claude.json ]]; then
  sudo -u dev touch /home/dev/.claude-data/.claude.json
fi

# 清掉家目錄既有檔 / symlink 後重建（symlink 被 rm 只會刪 symlink 本身）
rm -rf /home/dev/.claude /home/dev/.claude.json
sudo -u dev ln -s /home/dev/.claude-data/.claude /home/dev/.claude
sudo -u dev ln -s /home/dev/.claude-data/.claude.json /home/dev/.claude.json

# 每次啟動用 image 內的版本覆蓋 CLAUDE.md（要改內容請編輯 repo 的 mcp-claude/CLAUDE.md 後重 build）
if [[ -f /etc/claude/CLAUDE.md ]]; then
  install -o dev -g dev -m 644 /etc/claude/CLAUDE.md /home/dev/.claude-data/.claude/CLAUDE.md
fi

# 寫 dev 使用者的 Claude MCP 設定
sudo -u dev /usr/local/bin/write-claude-mcp-config.sh

# 確保 workspace 權限正確 (bind mount 時 host uid 可能不符)
chown dev:dev /home/dev/workspace || true

# 啟動 web-terminal（背景跑，以 dev 身份；無密碼則跳過）
if [[ -n "${WEB_PASSWORD:-}" && "${WEB_PASSWORD}" != "changeme" ]]; then
  if [[ -z "${WEB_COOKIE_SECRET:-}" || ${#WEB_COOKIE_SECRET} -lt 32 ]]; then
    echo "ERROR: WEB_PASSWORD 已設定但 WEB_COOKIE_SECRET 缺失或太短 (>=32)，請跑 ./scripts/setup.sh"
  else
    echo "Starting web-terminal on :8080"
    # sudo 預設清空 env，用 env 在 sudo 後面顯式注入給目標程序
    sudo -u dev env \
      HOME=/home/dev \
      PATH="$PATH" \
      WEB_PASSWORD="${WEB_PASSWORD}" \
      WEB_COOKIE_SECRET="${WEB_COOKIE_SECRET}" \
      COOKIE_SECURE="${COOKIE_SECURE:-true}" \
      SHELL_CMD="${SHELL_CMD:-claude}" \
      LISTEN="${WEB_LISTEN:-:8080}" \
      /usr/local/bin/web-terminal &
  fi
else
  echo "WEB_PASSWORD 未設定，web-terminal 不啟動（仍可走 SSH）"
fi

# 啟動 sshd 在前景，log 輸出到 stderr
exec /usr/sbin/sshd -D -e
