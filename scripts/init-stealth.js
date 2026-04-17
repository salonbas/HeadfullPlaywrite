// 反自動化偵測腳本 (Playwright MCP --init-script)
// 目標：讓 container 內的 Chromium 在 JS 層看起來像 Mac Chromium
// 對應使用者真實 Mac 採到的 fingerprint (見 repo README / chat)

(() => {
  // ── 1. navigator.webdriver ──
  Object.defineProperty(Object.getPrototypeOf(navigator), 'webdriver', {
    get: () => undefined,
    configurable: true,
  });

  // ── 2. window.chrome runtime ──
  if (!window.chrome) window.chrome = {};
  window.chrome.runtime = window.chrome.runtime || {};

  // ── 3. plugins (headless / Linux Chromium 是空的) ──
  const fakePlugins = [
    { name: 'Chrome PDF Plugin', filename: 'internal-pdf-viewer' },
    { name: 'Chrome PDF Viewer', filename: 'mhjfbmdgcfjbbpaeojofohoefgiehjai' },
    { name: 'Native Client', filename: 'internal-nacl-plugin' },
  ];
  Object.defineProperty(navigator, 'plugins', {
    get: () => fakePlugins,
    configurable: true,
  });

  // ── 4. languages ──
  Object.defineProperty(navigator, 'languages', {
    get: () => ['en-US'],
    configurable: true,
  });

  // ── 5. platform (Mac 為 "MacIntel"，Linux 會是 "Linux x86_64") ──
  Object.defineProperty(navigator, 'platform', {
    get: () => 'MacIntel',
    configurable: true,
  });

  // ── 6. hardwareConcurrency / deviceMemory (Mac 真機實測值) ──
  Object.defineProperty(navigator, 'hardwareConcurrency', {
    get: () => 10,
    configurable: true,
  });
  Object.defineProperty(navigator, 'deviceMemory', {
    get: () => 8,
    configurable: true,
  });

  // ── 7. userAgentData (Client Hints JS 介面) ──
  // 注意：這只改 JS 層，HTTP header 的 Sec-CH-UA 還是 Chromium binary 決定
  // 版本號要跟 container 實際 Chromium binary 對齊 (見 chrome/Dockerfile)
  // 否則 HTTP header Sec-CH-UA 送 binary 真實版號，JS userAgentData 送別的值，會被交叉驗證抓到
  const fakeBrands = [
    { brand: 'Chromium', version: '147' },
    { brand: 'Not?A_Brand', version: '8' },
  ];
  const fakeUAData = {
    brands: fakeBrands,
    mobile: false,
    platform: 'macOS',
    toJSON() {
      return { brands: fakeBrands, mobile: false, platform: 'macOS' };
    },
    getHighEntropyValues(hints) {
      return Promise.resolve({
        brands: fakeBrands,
        mobile: false,
        platform: 'macOS',
        platformVersion: '15.0.0',
        architecture: 'arm',
        bitness: '64',
        model: '',
        uaFullVersion: '147.0.7727.101',
        fullVersionList: [
          { brand: 'Chromium', version: '147.0.7727.101' },
          { brand: 'Not?A_Brand', version: '8.0.0.0' },
        ],
      });
    },
  };
  Object.defineProperty(navigator, 'userAgentData', {
    get: () => fakeUAData,
    configurable: true,
  });

  // ── 8. permissions.query 異常修正 ──
  const originalQuery = navigator.permissions && navigator.permissions.query;
  if (originalQuery) {
    navigator.permissions.query = (parameters) =>
      parameters.name === 'notifications'
        ? Promise.resolve({ state: Notification.permission })
        : originalQuery.call(navigator.permissions, parameters);
  }
})();
