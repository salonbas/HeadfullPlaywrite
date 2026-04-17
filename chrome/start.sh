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

# profile volume 的檔案可能屬於 root (舊版 start.sh 遺留)，統一給 chrome 使用者
chown -R chrome:chrome /profile 2>/dev/null || true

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
# 偽裝成 Mac Chromium 141（與使用者本機採到的 fingerprint 對齊）
SPOOF_UA="${SPOOF_UA:-Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/147.0.0.0 Safari/537.36}"
SPOOF_LANG="${SPOOF_LANG:-en-US}"

# OrbStack / Docker 的 seccomp + AppArmor 會擋掉 unprivileged user namespace，
# chromium sandbox 起不來 (error: "No usable sandbox!")。
# 選擇 --no-sandbox：警告訊息無害，container 本身已是隔離層，renderer escape 風險可控。
# 若日後改部署到能開 userns 的環境，可改用 runuser -u chrome -- 並移除此旗標。
# Debian 的 /usr/bin/chromium 是 shell wrapper，會插入預設 flag (含空的 --load-extension=)
# 直接呼叫真正 binary 避免被覆蓋
exec runuser -u chrome -- /usr/lib/chromium/chromium \
  --remote-debugging-port=9223 \
  --remote-allow-origins=* \
  --user-data-dir=/profile \
  --user-agent="${SPOOF_UA}" \
  --lang="${SPOOF_LANG}" \
  --accept-lang="${SPOOF_LANG}" \
  --load-extension=/app/stealth-ext \
  --disable-extensions-except=/app/stealth-ext \
  --use-gl=angle \
  --use-angle=swiftshader \
  --enable-unsafe-swiftshader \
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
