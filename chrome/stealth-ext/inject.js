// 主世界（MAIN world）注入腳本
// 目標：把 container Linux Chromium 的 navigator / WebGL 指紋偽裝成 Mac Chromium (Apple Silicon)
// 對應使用者本機實測的 fingerprint
(function outer() {
const STEALTH = function () {

  // ── utility: 讓 function.toString() 回傳 "[native code]" 騙過偵測 ──
  const makeNative = (fn, name) => {
    const proxy = new Proxy(fn, {
      get(target, prop, receiver) {
        if (prop === 'toString') {
          return new Proxy(Function.prototype.toString, {
            apply: () => `function ${name}() { [native code] }`,
          });
        }
        return Reflect.get(target, prop, receiver);
      },
    });
    return proxy;
  };

  const defineGetter = (obj, prop, getterFn) => {
    try {
      Object.defineProperty(obj, prop, {
        get: makeNative(getterFn, `get ${prop}`),
        set: undefined,
        configurable: true,
        enumerable: true,
      });
    } catch (e) { /* 某些 prop 已鎖住 */ }
  };

  // ── 1. Navigator 核心屬性 ──
  const NavProto = Navigator.prototype;
  defineGetter(NavProto, 'webdriver', () => undefined);
  defineGetter(NavProto, 'platform', () => 'MacIntel');
  defineGetter(NavProto, 'language', () => 'en-US');
  defineGetter(NavProto, 'languages', () => Object.freeze(['en-US']));
  defineGetter(NavProto, 'hardwareConcurrency', () => 10);
  defineGetter(NavProto, 'deviceMemory', () => 8);
  defineGetter(NavProto, 'vendor', () => 'Google Inc.');
  defineGetter(NavProto, 'maxTouchPoints', () => 0);
  defineGetter(NavProto, 'oscpu', () => undefined);
  defineGetter(NavProto, 'productSub', () => '20030107');

  // ── 2. userAgentData (Client Hints JS 介面) ──
  const BRANDS = [
    { brand: 'Chromium', version: '147' },
    { brand: 'Not?A_Brand', version: '8' },
  ];
  const FULL_BRANDS = [
    { brand: 'Chromium', version: '147.0.7727.101' },
    { brand: 'Not?A_Brand', version: '8.0.0.0' },
  ];
  const uaData = {
    brands: BRANDS,
    mobile: false,
    platform: 'macOS',
    toJSON() {
      return { brands: BRANDS, mobile: false, platform: 'macOS' };
    },
    getHighEntropyValues(hints) {
      return Promise.resolve({
        brands: BRANDS,
        mobile: false,
        platform: 'macOS',
        platformVersion: '15.0.0',
        architecture: 'arm',
        bitness: '64',
        model: '',
        uaFullVersion: '147.0.7727.101',
        fullVersionList: FULL_BRANDS,
        wow64: false,
        formFactors: ['Desktop'],
      });
    },
  };
  defineGetter(NavProto, 'userAgentData', () => uaData);

  // ── 3. Plugins / MimeTypes (真 Chrome 有 5 個 PDF plugin 的 stub) ──
  const makePlugins = () => {
    const data = [
      { name: 'PDF Viewer', filename: 'internal-pdf-viewer', description: 'Portable Document Format' },
      { name: 'Chrome PDF Viewer', filename: 'internal-pdf-viewer', description: 'Portable Document Format' },
      { name: 'Chromium PDF Viewer', filename: 'internal-pdf-viewer', description: 'Portable Document Format' },
      { name: 'Microsoft Edge PDF Viewer', filename: 'internal-pdf-viewer', description: 'Portable Document Format' },
      { name: 'WebKit built-in PDF', filename: 'internal-pdf-viewer', description: 'Portable Document Format' },
    ];
    const mimeTypes = [
      { type: 'application/pdf', description: 'Portable Document Format', suffixes: 'pdf' },
      { type: 'text/pdf', description: 'Portable Document Format', suffixes: 'pdf' },
    ];
    const pluginArr = data.map((p, i) => {
      const plugin = Object.create(Plugin.prototype);
      Object.defineProperties(plugin, {
        name: { value: p.name, enumerable: true },
        filename: { value: p.filename, enumerable: true },
        description: { value: p.description, enumerable: true },
        length: { value: 2, enumerable: true },
      });
      return plugin;
    });
    Object.setPrototypeOf(pluginArr, PluginArray.prototype);
    // item / namedItem / refresh
    pluginArr.item = makeNative(function (i) { return pluginArr[i] || null; }, 'item');
    pluginArr.namedItem = makeNative(function (n) {
      return pluginArr.find(p => p.name === n) || null;
    }, 'namedItem');
    pluginArr.refresh = makeNative(function () {}, 'refresh');
    return pluginArr;
  };
  try {
    const fakePlugins = makePlugins();
    defineGetter(NavProto, 'plugins', () => fakePlugins);

    const mt = [
      { type: 'application/pdf', suffixes: 'pdf', description: 'Portable Document Format' },
      { type: 'text/pdf', suffixes: 'pdf', description: 'Portable Document Format' },
    ].map(m => {
      const mime = Object.create(MimeType.prototype);
      Object.defineProperties(mime, {
        type: { value: m.type, enumerable: true },
        suffixes: { value: m.suffixes, enumerable: true },
        description: { value: m.description, enumerable: true },
        enabledPlugin: { value: fakePlugins[0], enumerable: true },
      });
      return mime;
    });
    Object.setPrototypeOf(mt, MimeTypeArray.prototype);
    defineGetter(NavProto, 'mimeTypes', () => mt);
  } catch (e) {}

  // ── 4. window.chrome (真 Chrome 有 loadTimes / csi / app) ──
  if (!window.chrome) window.chrome = {};
  if (!window.chrome.runtime) window.chrome.runtime = {};
  if (!window.chrome.loadTimes) {
    window.chrome.loadTimes = makeNative(function () {
      const t = performance.timeOrigin / 1000;
      return {
        requestTime: t, startLoadTime: t, commitLoadTime: t + 0.05,
        finishDocumentLoadTime: t + 0.2, finishLoadTime: t + 0.3,
        firstPaintTime: t + 0.15, firstPaintAfterLoadTime: 0,
        navigationType: 'Other', wasFetchedViaSpdy: true,
        wasNpnNegotiated: true, npnNegotiatedProtocol: 'h2',
        wasAlternateProtocolAvailable: false, connectionInfo: 'h2',
      };
    }, 'loadTimes');
  }
  if (!window.chrome.csi) {
    window.chrome.csi = makeNative(function () {
      return { startE: Date.now(), onloadT: Date.now(), pageT: performance.now(), tran: 15 };
    }, 'csi');
  }
  if (!window.chrome.app) {
    window.chrome.app = {
      isInstalled: false,
      InstallState: { DISABLED: 'disabled', INSTALLED: 'installed', NOT_INSTALLED: 'not_installed' },
      RunningState: { CANNOT_RUN: 'cannot_run', READY_TO_RUN: 'ready_to_run', RUNNING: 'running' },
    };
  }

  // ── 5. WebGL renderer 字串 spoof (Mac Apple M4) ──
  // UNMASKED_VENDOR_WEBGL = 0x9245 (37445), UNMASKED_RENDERER_WEBGL = 0x9246 (37446)
  const FAKE_VENDOR = 'Google Inc. (Apple)';
  const FAKE_RENDERER = 'ANGLE (Apple, ANGLE Metal Renderer: Apple M4, Unspecified Version)';
  const patchWebGL = (proto) => {
    if (!proto) return;
    const orig = proto.getParameter;
    if (!orig) return;
    const patched = function (p) {
      if (p === 37445) return FAKE_VENDOR;
      if (p === 37446) return FAKE_RENDERER;
      return orig.apply(this, arguments);
    };
    proto.getParameter = makeNative(patched, 'getParameter');
  };
  if (window.WebGLRenderingContext) patchWebGL(WebGLRenderingContext.prototype);
  if (window.WebGL2RenderingContext) patchWebGL(WebGL2RenderingContext.prototype);

  // ── 6. permissions.query 異常修正 ──
  if (navigator.permissions && navigator.permissions.query) {
    const origQuery = navigator.permissions.query.bind(navigator.permissions);
    navigator.permissions.query = makeNative(function (p) {
      if (p && p.name === 'notifications') {
        return Promise.resolve({ state: Notification.permission, onchange: null });
      }
      return origQuery(p);
    }, 'query');
  }

  // ── 7. Screen 尺寸 (對齊 Mac 真機 1470x956 DPR=2) ──
  // Xvfb 實跑 1920x1080 方便 VNC 觀看；瀏覽器看到的螢幕值用 JS spoof
  defineGetter(Screen.prototype, 'width', () => 1470);
  defineGetter(Screen.prototype, 'height', () => 956);
  defineGetter(Screen.prototype, 'availWidth', () => 1470);
  defineGetter(Screen.prototype, 'availHeight', () => 918);
  defineGetter(Screen.prototype, 'colorDepth', () => 30);
  defineGetter(Screen.prototype, 'pixelDepth', () => 30);
  defineGetter(window, 'devicePixelRatio', () => 2);

  // ── 8. Worker 建構子：對同源 classic worker 注入同樣的 stealth (降低主頁/Worker 矛盾) ──
  try {
    const stealthSource = '(' + STEALTH.toString() + ')();';
    const OrigWorker = window.Worker;
    const WorkerProxy = new Proxy(OrigWorker, {
      construct(Target, args) {
        const [url, opts] = args;
        try {
          // 處理 classic worker（含 blob: URL）；module worker 留給 fallback
          if (typeof url === 'string' && !(opts && opts.type === 'module')) {
            // 用同步 XHR 抓原 worker 腳本，prepend stealth 再包回 blob
            // 同源與 blob: URL 同步 XHR 都可用；失敗就 fallback 原 URL
            const xhr = new XMLHttpRequest();
            xhr.open('GET', url, false);
            xhr.send(null);
            if (xhr.status === 0 || (xhr.status >= 200 && xhr.status < 300)) {
              const blob = new Blob([stealthSource + '\n' + (xhr.responseText || '')], { type: 'application/javascript' });
              return new Target(URL.createObjectURL(blob), opts);
            }
          }
        } catch (e) {}
        return new Target(...args);
      },
    });
    window.Worker = WorkerProxy;
  } catch (e) {}
};
STEALTH();
})();
