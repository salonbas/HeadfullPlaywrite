# 使用 Debian slim 作為 base，multi-arch 支援 (arm64 + amd64)
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

# 安裝 chromium、虛擬顯示、VNC、中文字型、健康檢查需要的 curl
RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium \
    xvfb \
    x11vnc \
    fonts-noto-cjk \
    fonts-noto-color-emoji \
    dumb-init \
    curl \
    ca-certificates \
    procps \
    nginx \
 && rm -rf /var/lib/apt/lists/*

# Chromium profile 目錄 (volume mount point)
RUN mkdir -p /profile

COPY nginx.conf /etc/nginx/nginx.conf
COPY start.sh /start.sh
RUN chmod +x /start.sh

# 健康檢查：CDP endpoint 要能回應
HEALTHCHECK --interval=5s --timeout=3s --start-period=15s --retries=3 \
  CMD curl -fsS http://localhost:9222/json/version >/dev/null || exit 1

EXPOSE 5900 9222

ENTRYPOINT ["dumb-init", "--"]
CMD ["/start.sh"]
