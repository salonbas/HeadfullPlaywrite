# Google 登入偵測調查結果

## 結論

**根本原因：Chromium 不被 Google 信任，必須用真正的 Google Chrome。**

## 調查過程

經過大量 fingerprint 調整（navigator spoof、WebGL renderer、screen size、timezone、fonts、stealth extension 等），Google 登入仍然失敗。

最終測試：在 container 內直接安裝並啟動 **Google Chrome 147（amd64，無任何 stealth extension、無 Playwright CDP）**，手動 VNC 操作 → **成功登入 Google**。

## 技術原因

Google 驗證 `Sec-CH-UA` HTTP header 的品牌欄位：

| 瀏覽器 | Sec-CH-UA |
|---|---|
| Chromium | `"Chromium";v="147", "Not?A_Brand";v="8"` |
| Google Chrome | `"Google Chrome";v="147", "Chromium";v="147", "Not?A_Brand";v="8"` |

Chromium 缺少 `"Google Chrome"` 品牌 → Google 帳號系統直接拒絕。
這個 header 由 binary 編譯時決定，**無法透過 JS 或 launch flag 偽造**。

## 測試環境

- Container OS: Debian Bookworm (aarch64)
- Chrome binary: amd64（透過 dpkg multiarch + OrbStack Rosetta 模擬）
- 版本: Google Chrome 147.0.7727.101
- 條件: `--no-sandbox --disable-gpu --no-first-run`，無 CDP，無 extension

## 後續行動

將 Dockerfile 從 `chromium` 改為安裝 `google-chrome-stable`（amd64），
並啟用 dpkg multiarch 支援 arm64 host 上的 amd64 binary。
