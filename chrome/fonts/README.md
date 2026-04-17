# 自訂字型目錄

把 `.otf` / `.ttf` 放在這個資料夾，build 時會被 `COPY` 進 container `/usr/share/fonts/custom/` 並 `fc-cache`。

## 建議內容 (提升 container Chromium 的 canvas 指紋可信度)

從你的 Mac 拷貝下列字型：

```
# macOS 系統字型目錄
/System/Library/Fonts/*.ttc
/System/Library/Fonts/Supplemental/*.ttf
/System/Library/Fonts/Supplemental/*.otf

# 特別建議至少把以下幾個搬過來：
/System/Library/Fonts/SFNS.ttf            ← SF Pro UI (最重要)
/System/Library/Fonts/SFNSMono.ttf        ← SF Mono
/System/Library/Fonts/SFNSRounded.ttf     ← SF Pro Rounded
/System/Library/Fonts/SFCompact.ttf       ← SF Compact
/System/Library/Fonts/NewYork.ttf         ← NY (serif)
/System/Library/Fonts/HelveticaNeue.ttc   ← Helvetica Neue
/System/Library/Fonts/Helvetica.ttc
/System/Library/Fonts/Supplemental/Times New Roman.ttf
```

複製指令範例 (在 Mac 上):
```bash
cp /System/Library/Fonts/SFNS*.ttf ~/workspace/HeadfullPlaywrite/chrome/fonts/
cp /System/Library/Fonts/NewYork*.ttf ~/workspace/HeadfullPlaywrite/chrome/fonts/ 2>/dev/null || true
cp /System/Library/Fonts/HelveticaNeue.ttc ~/workspace/HeadfullPlaywrite/chrome/fonts/ 2>/dev/null || true
cp "/System/Library/Fonts/Supplemental/Arial.ttf" ~/workspace/HeadfullPlaywrite/chrome/fonts/ 2>/dev/null || true
cp "/System/Library/Fonts/Supplemental/Times New Roman.ttf" ~/workspace/HeadfullPlaywrite/chrome/fonts/ 2>/dev/null || true
```

複製完後：
```bash
docker compose up -d --build chrome
```

## 注意
- 不要 commit 字型檔進 git (已在 .gitignore 排除)
- 字型授權：Apple 字型在 macOS 上安裝的是 System 授權，拿到 Linux 技術上越界，個人測試可以，商用/公開散布不行
