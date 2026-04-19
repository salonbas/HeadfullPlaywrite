#!/bin/bash
# 啟動 Xvfb (DISPLAY :99) + x11vnc + google-chrome
# 原則：最原始設定，不做 UA/指紋偽造（真正 Chrome 不需要騙 Google）
set -euo pipefail

SCREEN_SIZE="${SCREEN_SIZE:-1920x1080x24}"
WINDOW_SIZE="${WINDOW_SIZE:-1920,1080}"
VNC_PASSWORD="${VNC_PASSWORD:-changeme}"

# 清掉上次容器留下的 profile 鎖
rm -f /profile/Singleton* /profile/lockfile /profile/.org.chromium.Chromium.* 2>/dev/null || true
rm -f /tmp/.X99-lock /tmp/.X11-unix/X99 2>/dev/null || true

chown -R chrome:chrome /profile 2>/dev/null || true

# Xvfb 虛擬顯示器 :99
Xvfb :99 -screen 0 "${SCREEN_SIZE}" -ac +extension RANDR &
export DISPLAY=:99

for _ in {1..50}; do
  if xdpyinfo -display :99 >/dev/null 2>&1; then break; fi
  sleep 0.1
done

# VNC server
x11vnc -display :99 \
       -forever \
       -shared \
       -rfbport 5900 \
       -passwd "${VNC_PASSWORD}" \
       -quiet \
       -bg

# nginx 反向代理 9222 → 127.0.0.1:9223
nginx &
sleep 0.3

# noVNC + websockify：瀏覽器透過 WebSocket 連 VNC，port 6080
# --web 指定 noVNC 靜態檔案目錄，讓 /vnc.html 等頁面可直接存取
websockify --web /usr/share/novnc 6080 localhost:5900 &

# Google Chrome，CDP 聽 127.0.0.1:9223
# 沒有 UA / lang 偽造，沒有 stealth extension；container sandbox 受限仍需 --no-sandbox
exec runuser -u chrome -- /usr/bin/google-chrome \
  --remote-debugging-port=9223 \
  --remote-allow-origins=* \
  --user-data-dir=/profile \
  --no-first-run \
  --no-default-browser-check \
  --no-sandbox \
  --disable-dev-shm-usage \
  --window-position=0,0 \
  --window-size="${WINDOW_SIZE}" \
  --start-maximized \
  about:blank
