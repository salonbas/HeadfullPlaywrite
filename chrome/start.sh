#!/bin/bash
# 啟動 Xvfb (虛擬顯示器) + x11vnc + chromium
set -euo pipefail

SCREEN_SIZE="${SCREEN_SIZE:-1920x1080x24}"
WINDOW_SIZE="${WINDOW_SIZE:-1920,1080}"
VNC_PASSWORD="${VNC_PASSWORD:-changeme}"

# 清掉上次容器留下的 profile 鎖（hostname 改變會解不開）
rm -f /profile/Singleton* /profile/lockfile /profile/.org.chromium.Chromium.* 2>/dev/null || true
# 清掉 Xvfb 鎖檔（container restart 時 /tmp 可能殘留）
rm -f /tmp/.X99-lock /tmp/.X11-unix/X99 2>/dev/null || true

# 啟動虛擬顯示器 (:99 是 DISPLAY 編號)
Xvfb :99 -screen 0 "${SCREEN_SIZE}" -ac +extension RANDR &
XVFB_PID=$!
export DISPLAY=:99

# 等 Xvfb 就緒
for _ in {1..50}; do
  if xdpyinfo -display :99 >/dev/null 2>&1; then break; fi
  sleep 0.1
done

# 啟動 VNC server (只在容器內 bind，對外安全由 compose port mapping 控制)
x11vnc -display :99 \
       -forever \
       -shared \
       -rfbport 5900 \
       -passwd "${VNC_PASSWORD}" \
       -quiet \
       -bg

# Chrome 111+ 強制只 bind 127.0.0.1，且對 /json/* 做 DNS rebinding 檢查
# 解法：Chrome 聽 127.0.0.1:9223，nginx 代理 0.0.0.0:9222 並改寫 Host 繞過檢查
nginx &
sleep 0.3

# 啟動 chromium，CDP 監聽 127.0.0.1:9223（內部），socat 轉發 9222 對外
exec chromium \
  --remote-debugging-port=9223 \
  --remote-allow-origins=* \
  --user-data-dir=/profile \
  --no-first-run \
  --no-default-browser-check \
  --no-sandbox \
  --disable-dev-shm-usage \
  --disable-blink-features=AutomationControlled \
  --disable-features=Translate,BackForwardCache,AcceptCHFrame,MediaRouter,OptimizationHints \
  --disable-background-networking \
  --disable-sync \
  --disable-default-apps \
  --disable-component-update \
  --metrics-recording-only \
  --window-position=0,0 \
  --window-size="${WINDOW_SIZE}" \
  --start-maximized \
  about:blank
