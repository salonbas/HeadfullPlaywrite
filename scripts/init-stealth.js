// 基本反自動化偵測腳本 (Playwright MCP --init-script)
// 在每個頁面載入前注入，避免網站透過 navigator 屬性偵測自動化
// 目標：bot.sannysoft.com 基本項目全綠，不追求完美 fingerprint

(() => {
  // 1. 隱藏 navigator.webdriver
  Object.defineProperty(Object.getPrototypeOf(navigator), 'webdriver', {
    get: () => undefined,
    configurable: true,
  });

  // 2. 偽造 chrome runtime (某些網站檢查這個)
  if (!window.chrome) {
    window.chrome = {};
  }
  window.chrome.runtime = window.chrome.runtime || {};

  // 3. 偽造 plugins (headless Chrome 通常為空)
  const fakePlugins = [
    { name: 'Chrome PDF Plugin', filename: 'internal-pdf-viewer' },
    { name: 'Chrome PDF Viewer', filename: 'mhjfbmdgcfjbbpaeojofohoefgiehjai' },
    { name: 'Native Client', filename: 'internal-nacl-plugin' },
  ];
  Object.defineProperty(navigator, 'plugins', {
    get: () => fakePlugins,
    configurable: true,
  });

  // 4. 偽造 languages (中英雙語環境)
  Object.defineProperty(navigator, 'languages', {
    get: () => ['zh-TW', 'zh', 'en-US', 'en'],
    configurable: true,
  });

  // 5. 修正 permissions.query 對 notifications 的異常回應
  const originalQuery = navigator.permissions && navigator.permissions.query;
  if (originalQuery) {
    navigator.permissions.query = (parameters) =>
      parameters.name === 'notifications'
        ? Promise.resolve({ state: Notification.permission })
        : originalQuery.call(navigator.permissions, parameters);
  }
})();
