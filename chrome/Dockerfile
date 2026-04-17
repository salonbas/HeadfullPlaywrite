# 使用 Debian slim 作為 base，multi-arch 支援 (arm64 + amd64)
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

# 基本系統 + 字型
# 字型策略：canvas 畫字指紋來自實際 glyph rendering，JS spoof 補不到，必須真的裝進系統。
# - fonts-noto-* / liberation2：基本 CJK + Helvetica/Arial 替代
# - fonts-inter：視覺最接近 Apple SF Pro UI 的自由字型
# - fonts-roboto / fonts-croscore：補齊 Chrome OS/Android 常見字型
# - SF Pro / SF Mono：build 時從 Apple CDN 抓官方 .dmg 解包安裝（見下方 RUN）
RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium \
    xvfb \
    x11vnc \
    fonts-noto-cjk \
    fonts-noto-color-emoji \
    fonts-noto \
    fonts-inter \
    fonts-liberation2 \
    fonts-roboto \
    fonts-croscore \
    dumb-init \
    curl \
    wget \
    ca-certificates \
    procps \
    nginx \
    p7zip-full \
 && rm -rf /var/lib/apt/lists/*

# SF Pro / SF Mono：Apple .dmg 嵌套三層 (dmg → pkg → Payload)，build 時解壓不可靠。
# 實用做法：把 .otf 檔手動從 Mac 拷到 repo 的 chrome/fonts/ 底下，下面 COPY 會打包進 image。
# Mac 上字型位置：
#   /System/Library/Fonts/                     (系統預設 SF)
#   ~/Library/Fonts/ 或 /Library/Fonts/         (使用者或全域安裝)
# 沒放也不會壞，只是缺 Apple 原生字。
COPY fonts/ /usr/share/fonts/custom/
RUN fc-cache -fv > /dev/null 2>&1 || true

# 非 root 使用者：讓 chromium 能啟用 sandbox (root 執行會被拒絕)
RUN useradd -m -u 1000 -s /bin/bash chrome

# Chromium profile 目錄 (volume mount point)，chrome 使用者要能寫
RUN mkdir -p /profile && chown chrome:chrome /profile

COPY nginx.conf /etc/nginx/nginx.conf
COPY start.sh /start.sh
RUN chmod +x /start.sh

# Stealth extension (MAIN world 注入，覆蓋所有 page/iframe/同源 worker)
COPY stealth-ext /app/stealth-ext

# 健康檢查：CDP endpoint 要能回應
HEALTHCHECK --interval=5s --timeout=3s --start-period=15s --retries=3 \
  CMD curl -fsS http://localhost:9222/json/version >/dev/null || exit 1

EXPOSE 5900 9222

ENTRYPOINT ["dumb-init", "--"]
CMD ["/start.sh"]
