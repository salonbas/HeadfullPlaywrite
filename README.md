# HeadfullPlaywrite

> Dockerized **headful** Chromium + Playwright MCP + Claude Code, accessible via SSH and VNC.

Let Claude Code drive a **real** Chromium browser (not headless) over CDP, with a live VNC view so you can watch or take over at any time. Runs with a single `docker compose up` on both **Apple Silicon Macs** and **Linux servers** — no GPU required.

---

## Why this project?

Headless browsers are easy to automate but trivial to fingerprint. This setup gives you:

- **Real headful Chromium** running inside Xvfb (virtual display) — behaves like a normal user browser, not `HeadlessChrome`.
- **Live VNC view** — watch Claude Code click around, or grab the mouse yourself.
- **Claude Code integration** — one SSH hop in, `claude` launches with Playwright MCP already wired up.
- **Multi-arch** — same `docker-compose.yml` runs natively on arm64 (M-series Mac) and amd64 (AWS / most servers).

---

## Architecture

```
                  Your machine / Server
┌────────────────────────────────────────────────────────┐
│                                                        │
│   SSH :2222 ──► ┌───────────────────────────┐          │
│                 │  mcp-claude container      │          │
│                 │   ├─ sshd                  │          │
│                 │   ├─ Claude Code CLI       │          │
│                 │   └─ @playwright/mcp       │          │
│                 └─────────────┬─────────────┘          │
│                               │ CDP (http/ws)           │
│                               ▼                         │
│                 ┌───────────────────────────┐          │
│   VNC :5900 ──► │  chrome container          │          │
│                 │   ├─ Xvfb (virtual display)│          │
│                 │   ├─ x11vnc                │          │
│                 │   ├─ nginx (CDP proxy)     │          │
│                 │   └─ Chromium              │          │
│                 └───────────────────────────┘          │
└────────────────────────────────────────────────────────┘
```

Two containers, one private Docker network. CDP traffic never leaves the host.

---

## Prerequisites

- **Docker Desktop** or **OrbStack** (Mac) / **Docker Engine** (Linux), with Compose v2
- An SSH keypair
- **~2 GB free RAM** idle, 4–8 GB when actively browsing
- A VNC client (macOS Screen Sharing built-in, [TigerVNC](https://tigervnc.org/), or [RealVNC](https://www.realvnc.com/))

No GPU needed. No Xorg needed. Xvfb handles display inside the container.

---

## Quick start (Mac)

```bash
# 1. Clone
git clone https://github.com/<you>/HeadfullPlaywrite.git
cd HeadfullPlaywrite

# 2. One-shot setup — generates .env with random VNC + Web Terminal passwords
./scripts/setup.sh
# ⚠️  The printed passwords are shown ONCE — save them now.

# 3. (Optional) Add your SSH public key for the SSH entry path
cat ~/.ssh/id_ed25519.pub >> keys/authorized_keys

# 4. Build & start
docker compose up -d --build

# 5a. EASIEST: open the web terminal in your browser
open http://localhost:8080
# Enter the Web Terminal password printed by setup.sh.
# Claude Code launches automatically. 30-day cookie keeps you logged in.

# 5b. OR: classic SSH entry
ssh -i ~/.ssh/id_ed25519 -p 2222 dev@localhost
claude
```

Open a second terminal on the Mac to watch the browser:

```bash
open vnc://localhost:5900       # macOS Screen Sharing (native VNC client)
# password = VNC_PASSWORD from your .env
```

Or open in any browser (no VNC client needed):

```
http://localhost:6080/vnc.html?resize=scale&autoconnect=1
```

You should see Chromium navigating to the page in real time.

---

## Web Terminal (browser entry)

A small Go service runs inside the `mcp-claude` container and serves a single-password login page on port `8080`. After login, your browser gets a WebSocket to a PTY that runs `claude` — full xterm.js terminal, resize-aware, 30-day cookie.

```
Browser ──► [http://localhost:8080] ──► login page
        ──► password ──► HMAC-signed cookie (30d, HttpOnly, SameSite=Strict)
        ──► WebSocket /ws ──► PTY ──► claude
```

- Top-right **logout** button clears the cookie.
- Rate limit: **5 failed attempts → 5 min IP lock**.
- `scripts/setup.sh` auto-generates a strong password and a 256-bit cookie secret on first run.

For production (TLS + public hostname) see [Deploy to a server](#deploy-to-a-server) — Caddy handles Let's Encrypt automatically.

---

## Configuration

All runtime settings live in `.env`:

| Variable | Default | Purpose |
|---|---|---|
| `VNC_PASSWORD` | _(generated)_ | VNC login password |
| `WEB_PASSWORD` | _(generated)_ | Web Terminal login password |
| `WEB_COOKIE_SECRET` | _(generated)_ | HMAC key for session cookie (≥32 chars) |
| `DOMAIN` | `localhost` | Public hostname for Caddy TLS (prod only) |
| `SCREEN_SIZE` | `1920x1080x24` | Xvfb virtual display size |
| `WINDOW_SIZE` | `1920,1080` | Chromium window size |
| `PLAYWRIGHT_MCP_VERSION` | `0.0.70` | Pinned @playwright/mcp version |

### Version pinning

| Component | Pin strategy |
|---|---|
| `@playwright/mcp` | Fixed in `.env` / build arg |
| Chromium | Tied to Debian `bookworm-slim` package |
| Claude Code | Latest (follows official release) |
| Node | `node:20-slim` |

---

## Deploy to a server

```bash
# On your server (Ubuntu 22.04+, Docker installed)
git clone https://github.com/<you>/HeadfullPlaywrite.git /opt/headfull-playwrite
cd /opt/headfull-playwrite

# Generate random passwords
./scripts/setup.sh

# Set your domain (Caddy uses it for Let's Encrypt)
sed -i 's/^DOMAIN=.*/DOMAIN=claude.example.com/' .env

# (Optional) Append SSH public keys for team members who want SSH access
cat teammate1.pub teammate2.pub >> keys/authorized_keys

# Boot with prod overlay (Caddy + TLS + resource limits)
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

Point your domain's A record at the server, open **80** and **443** in the firewall. Caddy will fetch a Let's Encrypt cert on first request.

Team members just open `https://claude.example.com` and enter the password — that's it.

If you also want SSH access, open port 2222 (already bound to 127.0.0.1; un-bind in `docker-compose.prod.yml` if you want it public, or use SSH tunnel).

### Watching the browser remotely

VNC is **not** exposed publicly. Tunnel it through SSH:

```bash
./scripts/vnc-tunnel.sh your-server 2222
# then in another terminal:
open vnc://localhost:5900
```

---

## What Claude Code can do

Via Playwright MCP (pre-registered at container startup):

- `browser_navigate`, `browser_click`, `browser_type`, `browser_hover`
- `browser_snapshot` (accessibility tree), `browser_take_screenshot`
- `browser_tab_*`, `browser_handle_dialog`, `browser_file_upload`
- `browser_console_messages`, `browser_network_requests`
- Persistent profile at `/profile` (Docker volume `chrome-profile`) — logins survive restarts.

All actions happen on the real Chromium in the `chrome` container, so you can watch them via VNC.

---

## Anti-detection

A small stealth script (`scripts/init-stealth.js`) is injected on every page load:

- Hides `navigator.webdriver`
- Provides plausible `navigator.plugins`, `chrome.runtime`
- Restores `permissions.query` behaviour for notifications
- Sets multilingual `navigator.languages`

This is enough to pass the basic checks on [bot.sannysoft.com](https://bot.sannysoft.com). It is **not** a full-fingerprint spoofer — for advanced anti-bot systems you will need additional work (TLS fingerprint, font list, WebGL, etc.).

---

## Project layout

```
HeadfullPlaywrite/
├── chrome/                 # Chromium + Xvfb + x11vnc + nginx CDP proxy
│   ├── Dockerfile
│   ├── start.sh
│   └── nginx.conf          # rewrites Host + body to bypass Chrome 111+ DNS rebinding check
├── mcp-claude/             # Claude Code + Playwright MCP + sshd + web-terminal
│   ├── Dockerfile          # multi-stage: builds web-terminal Go binary too
│   ├── sshd_config
│   ├── start.sh            # boots web-terminal (bg) + sshd (fg)
│   └── write-claude-mcp-config.sh
├── web-terminal/           # Go service: password login → PTY → claude over WS
│   ├── main.go
│   ├── go.mod
│   └── templates/          # login.html + terminal.html (xterm.js)
├── caddy/
│   └── Caddyfile           # TLS reverse proxy (prod only)
├── scripts/
│   ├── setup.sh            # auto-generate .env passwords on first run
│   ├── init-stealth.js     # Injected into every page
│   └── vnc-tunnel.sh       # Convenience SSH tunnel for VNC
├── keys/
│   └── authorized_keys     # Your SSH public keys (git-ignored contents)
├── docker-compose.yml
├── docker-compose.override.yml   # Mac dev: exposes VNC + SSH + Web Terminal on localhost
├── docker-compose.prod.yml       # Server: hardened, resource limits, Caddy TLS
└── .env.example
```

---

## Persistence — what survives a restart?

Everything inside Chromium's profile (`--user-data-dir=/profile`) lives in the `chrome-profile` Docker volume:

- Bookmarks, history, cookies
- Saved passwords, certificates
- Sessions, LocalStorage, IndexedDB
- Extensions

| Command | Keeps profile volume? |
|---|---|
| `docker compose restart` | ✅ Yes |
| `docker compose stop` / `start` | ✅ Yes |
| `docker compose down` | ✅ Yes (containers removed, volumes kept) |
| `docker compose down -v` | ❌ **No** — volumes wiped, everything lost |
| Rebuilding images | ✅ Yes (volumes are independent of images) |

### Verify it yourself

```bash
# 1. Add a bookmark / log into a site via VNC
# 2. Stop everything
docker compose down

# 3. Confirm the volume is still there
docker volume ls | grep chrome-profile
docker volume inspect headfullplaywrite_chrome-profile

# 4. Restart and reconnect VNC
docker compose up -d
open vnc://localhost:5900
# Bookmark / login should still be there
```

### Resetting the profile

Deliberately wipe it when you need a clean browser state:

```bash
docker compose down -v          # removes ALL volumes (profile + workspace + claude config)
# or target one volume:
docker compose down
docker volume rm headfullplaywrite_chrome-profile
docker compose up -d
```

### Importing an existing Chrome / Chromium profile

**Not recommended.** Cross-OS profile migration is fragile — saved passwords won't decrypt, extensions need to be re-installed, and most session cookies will be invalid. You're usually better off letting Chromium build a fresh profile and logging back into the handful of sites you actually use.

If you still want to try, see [`docs/IMPORT_PROFILE.md`](docs/IMPORT_PROFILE.md) for compatibility notes and two migration methods (`docker cp` and bind mount).

---

## Troubleshooting

**`curl http://localhost:9222/json/version` returns nothing**
Chrome isn't up. Check `docker compose logs chrome` — look for profile lock errors (the startup script usually clears these, but if you mounted an old profile, delete the volume: `docker compose down -v`).

**SSH connection refused on port 2222**
`docker compose ps` — is `mcp-claude` running? If it crashed, `docker compose logs mcp-claude` will show why.

**Playwright: "WebSocket connection rejected"**
Chrome 111+ enforces a DNS rebinding check on the CDP endpoint. This repo works around it via nginx Host rewriting + response body rewriting (`chrome/nginx.conf`). If you edit the nginx config, make sure both `sub_filter` rules (ws:// and http://) remain in place.

**VNC shows a blank grey screen**
Chromium is probably still starting. Wait ~5 seconds and reconnect. If it stays blank, check `docker compose logs chrome` for Xvfb errors.

**"The profile appears to be in use by another Chromium process"**
Happens after a hard container kill. The startup script clears `SingletonLock` files automatically on next boot. If it still fails, `docker compose down -v` wipes the profile volume and starts clean (you'll lose saved logins).

---

## FAQ

**Why Chromium and not Chrome?**
Google doesn't publish an arm64 Linux build of Google Chrome. Chromium is feature-equivalent for automation and is multi-arch.

**Can I use this with a real display instead of VNC?**
Not out of the box. The chrome container uses Xvfb (virtual display). If you want to forward to a real X server, you'd need to mount the host's `/tmp/.X11-unix` and adjust `DISPLAY`. VNC is simpler and works identically locally and remotely.

**Can multiple users share one server?**
Right now they share a single Chromium instance — if two people drive it at the same time they'll conflict. For multi-user, run multiple `chrome` + `mcp-claude` pairs with different ports.

**Why is `/json/version` showing `ws://chrome:9222/...` instead of `ws://localhost:9222/...`?**
Intentional. The nginx proxy rewrites `localhost:9223` (Chrome's internal bind) to `chrome:9222` (the name resolvable from the `mcp-claude` container) so Playwright can connect to the returned websocket URL over the Docker network.

---

## Contributing

PRs welcome. Areas that need work:

- [ ] Multi-user mode (per-session Chromium pool)
- [ ] noVNC web UI (view in a browser, no native VNC client)
- [ ] GitHub Actions CI (build & push images)
- [ ] Session recording (`--save-video`, `--save-trace`)
- [ ] Example Claude Code prompt library

---

## License

MIT
