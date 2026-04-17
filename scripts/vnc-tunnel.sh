#!/bin/bash
# 從本機建立 SSH tunnel 到伺服器，連 chrome 容器的 VNC
# 用法：./scripts/vnc-tunnel.sh <server-host> [ssh-port]
# 然後本機 VNC client 連 localhost:5900

set -euo pipefail

SERVER="${1:-}"
SSH_PORT="${2:-2222}"

if [[ -z "${SERVER}" ]]; then
  echo "Usage: $0 <server-host> [ssh-port]"
  echo "Example: $0 ec2.example.com 2222"
  exit 1
fi

echo "建立 SSH tunnel: localhost:5900 -> chrome:5900 (via ${SERVER}:${SSH_PORT})"
echo "之後用 VNC client 連線 localhost:5900"
echo "Ctrl+C 中斷"

# -L 5900:chrome:5900 利用容器內部 DNS 解析 chrome container
exec ssh -N -L 5900:chrome:5900 -p "${SSH_PORT}" "dev@${SERVER}"
