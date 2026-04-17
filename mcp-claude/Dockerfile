# --- Stage 1: 編譯 web-terminal Go binary ---
FROM golang:1.22-bookworm AS web-terminal-builder

WORKDIR /src
# 先 COPY mod 檔案以利 layer cache
COPY web-terminal/go.mod ./
# 沒有 go.sum 時 go mod download 會自動產生
RUN go env -w GOFLAGS=-mod=mod && go mod download

COPY web-terminal/ ./
# 靜態編譯，可放進 slim image 跑
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o /out/web-terminal .

# --- Stage 2: 主容器 ---
FROM node:20-slim

ENV DEBIAN_FRONTEND=noninteractive

# 版本釘選 (@playwright/mcp，Claude Code 不鎖)
ARG PLAYWRIGHT_MCP_VERSION=0.0.70

# 系統套件：sshd、sudo、git 等開發工具
RUN apt-get update && apt-get install -y --no-install-recommends \
    openssh-server \
    sudo \
    git \
    curl \
    ca-certificates \
    vim \
    tmux \
    procps \
    iproute2 \
    jq \
    python3 \
    python3-pip \
    python3-venv \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /var/run/sshd

# 安裝 Playwright MCP (固定版本) 與 Claude Code CLI (追 latest)
RUN npm install -g --omit=dev \
      @playwright/mcp@${PLAYWRIGHT_MCP_VERSION} \
      @anthropic-ai/claude-code

# 非 root 使用者 (uid=1000)，賦予免密碼 sudo 方便 dev
# node:20-slim 內建 node:node (uid/gid 1000)，先刪除再建 dev
RUN userdel -r node 2>/dev/null || true \
 && groupadd -g 1000 dev \
 && useradd -m -u 1000 -g 1000 -s /bin/bash dev \
 && echo "dev ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/dev \
 && chmod 440 /etc/sudoers.d/dev

# 以下所有 COPY 路徑相對於 build context（repo root）
# sshd 設定 (只允許 key auth)
COPY mcp-claude/sshd_config /etc/ssh/sshd_config

# 啟動腳本 + 寫 Claude MCP 設定腳本
COPY mcp-claude/start.sh /start.sh
COPY mcp-claude/write-claude-mcp-config.sh /usr/local/bin/write-claude-mcp-config.sh
# 放在 image 內，start.sh 啟動時覆蓋進 volume 的 ~/.claude/CLAUDE.md
COPY mcp-claude/CLAUDE.md /etc/claude/CLAUDE.md
RUN chmod +x /start.sh /usr/local/bin/write-claude-mcp-config.sh

# 把 keys 與 scripts 打進 image（OrbStack 環境無法 bind mount workspace 底下檔案）
# 更新 keys/scripts 後重 build 即可
COPY keys /keys
COPY scripts /app/scripts

# 從 builder 階段拷入 web-terminal binary
COPY --from=web-terminal-builder /out/web-terminal /usr/local/bin/web-terminal

# 預設工作目錄
WORKDIR /home/dev/workspace

EXPOSE 22 8080

CMD ["/start.sh"]
