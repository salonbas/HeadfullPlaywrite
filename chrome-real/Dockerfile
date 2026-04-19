# 真正的 Google Chrome (非 Chromium)
# 用途：Chromium 登入 Google 會被擋（"This browser or app may not be secure"），
# 直接裝官方 Chrome 就能正常走 OAuth。
# Google 的 deb repo 支援 amd64 與 arm64（2024 起），OrbStack on Apple Silicon 可直接用 arm64。
# 強制 amd64：Google Chrome stable 只提供 amd64 deb，OrbStack 會用 Rosetta 模擬
FROM --platform=linux/amd64 debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

# 基本系統相依 + 安裝 Google Chrome stable
RUN apt-get update && apt-get install -y --no-install-recommends \
    xvfb \
    x11vnc \
    fonts-noto-cjk \
    fonts-noto-color-emoji \
    fonts-liberation2 \
    dumb-init \
    curl \
    wget \
    gnupg \
    ca-certificates \
    procps \
    nginx \
 && install -d -m 0755 /etc/apt/keyrings \
 && wget -qO- https://dl.google.com/linux/linux_signing_key.pub \
      | gpg --dearmor -o /etc/apt/keyrings/google-chrome.gpg \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/google-chrome.gpg] http://dl.google.com/linux/chrome/deb/ stable main" \
      > /etc/apt/sources.list.d/google-chrome.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends google-chrome-stable \
    novnc \
    websockify \
    python3-websockify \
 && rm -rf /var/lib/apt/lists/*

# 非 root 使用者
RUN useradd -m -u 1000 -s /bin/bash chrome

# profile 目錄 (volume mount point)
RUN mkdir -p /profile && chown chrome:chrome /profile

COPY nginx.conf /etc/nginx/nginx.conf
COPY start.sh /start.sh
RUN chmod +x /start.sh

HEALTHCHECK --interval=5s --timeout=3s --start-period=15s --retries=3 \
  CMD curl -fsS http://localhost:9222/json/version >/dev/null || exit 1

EXPOSE 5900 6080 9222

ENTRYPOINT ["dumb-init", "--"]
CMD ["/start.sh"]
