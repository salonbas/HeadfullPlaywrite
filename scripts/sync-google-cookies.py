#!/usr/bin/env python3
"""
從 Mac Chromium 解密匯出 Google 相關 cookies，注入 container 內 Chromium。

前置：
- hfpw-chrome container 已啟動，CDP 127.0.0.1:9222 開著（dev 模式預設有開）
- Mac Chromium 裡已登入 Google 帳號
- 執行期間建議 Mac Chromium 關閉，避免 SQLite 讀寫衝突

用法（在 Mac 上執行，不在任何 container 內）：
    uv run --with browser-cookie3 --with websocket-client \\
        scripts/sync-google-cookies.py

首次執行會彈 Keychain 視窗請你輸入 Mac 密碼授權讀取 Chromium Safe Storage key。

灌完 cookies 後，在 container 的 VNC 直接打開 https://accounts.google.com，
應該已經是登入狀態。
"""
import json
import sys
import urllib.request

import browser_cookie3
import websocket

# 需要一起搬的相關網域（Google 登入會跨這幾個發 cookie）
DOMAINS = [
    'google.com', 'googleapis.com', 'googleusercontent.com',
    'youtube.com', 'gstatic.com', 'ytimg.com',
]
CDP_HTTP = 'http://localhost:9222'


def extract():
    all_cookies = []
    for d in DOMAINS:
        try:
            for c in browser_cookie3.chromium(domain_name=d):
                all_cookies.append(c)
        except Exception as e:
            print(f'  skip {d}: {e}', file=sys.stderr)
    # 去重 (name, domain, path)
    seen = set()
    uniq = []
    for c in all_cookies:
        k = (c.name, c.domain, c.path)
        if k in seen:
            continue
        seen.add(k)
        uniq.append(c)
    print(f'extracted {len(uniq)} unique cookies', file=sys.stderr)
    return uniq


def rpc_factory(ws):
    state = {'id': 0}

    def rpc(method, params=None):
        state['id'] += 1
        rid = state['id']
        ws.send(json.dumps({'id': rid, 'method': method, 'params': params or {}}))
        while True:
            m = json.loads(ws.recv())
            if m.get('id') == rid:
                return m
    return rpc


def import_to_cdp(cookies):
    targets = json.loads(urllib.request.urlopen(f'{CDP_HTTP}/json').read())
    page = next((t for t in targets if t.get('type') == 'page'), None)
    if not page:
        sys.exit('no page target on CDP — container Chromium 有跑嗎？')
    ws = websocket.create_connection(page['webSocketDebuggerUrl'])
    rpc = rpc_factory(ws)
    rpc('Network.enable')

    ok = 0
    for c in cookies:
        p = {
            'name': c.name,
            'value': c.value,
            'domain': c.domain,
            'path': c.path or '/',
            'secure': bool(c.secure),
            'httpOnly': bool(c._rest.get('HttpOnly', '')),
        }
        if c.expires:
            p['expires'] = float(c.expires)
        ss = c._rest.get('SameSite')
        if ss in ('None', 'Lax', 'Strict'):
            p['sameSite'] = ss
        r = rpc('Network.setCookie', p)
        if r.get('result', {}).get('success'):
            ok += 1
        else:
            err = r.get('error') or r.get('result')
            print(f'  FAIL {c.name}@{c.domain}: {err}', file=sys.stderr)
    print(f'imported {ok}/{len(cookies)} cookies', file=sys.stderr)


if __name__ == '__main__':
    import_to_cdp(extract())
