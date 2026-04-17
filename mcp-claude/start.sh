#!/bin/bash
# 容器啟動：同步 SSH 公鑰、寫 Claude MCP 設定、啟動 sshd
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

# 寫 dev 使用者的 Claude MCP 設定
sudo -u dev /usr/local/bin/write-claude-mcp-config.sh

# 確保 workspace 權限正確 (bind mount 時 host uid 可能不符)
chown dev:dev /home/dev/workspace || true

# 啟動 sshd 在前景，log 輸出到 stderr
exec /usr/sbin/sshd -D -e
