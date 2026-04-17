#!/bin/bash
# 為 dev 使用者註冊 Playwright MCP (user scope)
# 使用 claude mcp add 指令寫入正確位置 (~/.claude.json)
set -euo pipefail

CDP_ENDPOINT="${CDP_ENDPOINT:-http://chrome:9222}"

# 若已存在先移除 (冪等)
claude mcp remove playwright --scope user 2>/dev/null || true

# 註冊 playwright MCP (stdio, spawn 時連 CDP)
claude mcp add playwright \
  --scope user \
  -- \
  npx -y @playwright/mcp@0.0.70 \
     --cdp-endpoint "${CDP_ENDPOINT}" \
     --grant-permissions "geolocation,clipboard-read,clipboard-write" \
     --init-script /app/scripts/init-stealth.js \
     --console-level info \
     --timeout-action 10000

echo "Registered playwright MCP (user scope, cdp=${CDP_ENDPOINT})"
claude mcp list
