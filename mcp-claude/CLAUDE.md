# 執行環境

你正在一個 Docker container 內運行（image: node:20-slim 為基底）。

- User: `dev` (uid=1000, gid=1000)
- Sudo: NOPASSWD:ALL
- Shell: bash
- 同 Docker network 內有另一個 container `hfpw-chrome`，跑 headful Chrome + CDP，
  透過環境變數 `CDP_ENDPOINT`（預設 `http://chrome:9222`）存取；
  Playwright MCP 已註冊在 user scope，會自動連這個 CDP。

# 檔案持久化規則（重要）

Container 若被 `docker compose down` 移除，**只有下列兩個路徑會保留**（named volume），
其他所有位置的變更都會消失。

## 會持久化 ✅
- `/home/dev/workspace/` ← 你的工作目錄，clone repo、寫 code、產生檔案都放這裡
- `/home/dev/.claude/`   ← Claude Code 登入狀態、MCP 設定、sessions、本檔案

## 不會持久化 ❌（`docker compose down` 後清空）
- `/home/dev/` 底下除上述兩個目錄以外的所有檔案（包含 `.bashrc`、`.ssh/` 以外的家目錄檔）
- `/tmp`、`/var`、`/etc` 等 container rootfs 的任何寫入
- 全域 npm / pip 安裝（要讓它持久化請寫進 Dockerfile 重 build）

## 特殊情況
- `/home/dev/.claude` 與 `/home/dev/.claude.json` 實際上都是 symlink →
  `/home/dev/.claude-data/` 底下（named volume `claude-home`），所以都會持久化
- `/home/dev/.ssh/authorized_keys` 每次啟動從 image 內的 `/keys/` 覆蓋，改它沒用，
  要加 SSH key 請改 repo 的 `keys/authorized_keys` 後重 build
- **本檔案 `~/.claude/CLAUDE.md` 每次容器啟動會被 `start.sh` 從 image 覆蓋**，
  不要直接在 container 內改，要改請編輯 repo 的 `mcp-claude/CLAUDE.md` 後重 build

# 建議

- 任何需要保留的產物、log、下載的檔案 → 放 `/home/dev/workspace/` 底下
- 長期要留的工具 / 套件 → 寫進 `mcp-claude/Dockerfile` 後重 build，不要只在 container 內 `apt install`
