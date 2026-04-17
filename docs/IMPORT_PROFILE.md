# Importing an existing Chrome / Chromium profile

> **TL;DR — Not recommended.** Start fresh inside the container and let Chromium build its own profile. Cross-OS profile migration is fragile, leaks passwords, and breaks extensions. Read this only if you really want to try.

## Why it's messy

Although Google Chrome and Chromium share the same on-disk profile format, several pieces of data are **bound to the source OS**:

| Data | Survives migration? | Why / why not |
|------|---------------------|---------------|
| Bookmarks (`Bookmarks`) | ✅ | Plain JSON |
| History (`History`) | ✅ | SQLite, portable |
| Cookies (`Cookies`) | ⚠️ Partial | Some entries are encrypted with an OS-bound key |
| Saved passwords (`Login Data`) | ❌ | Encrypted with macOS Keychain / gnome-keyring — key is not transferable |
| Autofill, payment info (`Web Data`) | ⚠️ Partial | Encrypted fields won't decrypt |
| Extensions (`Extensions/`) | ⚠️ | Manifests survive; native binaries and platform-specific assets do not — re-install from Chrome Web Store |
| Session cookies | ❌ | Usually invalidated by the target site |
| Google Account sync | ❌ | Chromium has no Google sync; source account won't re-attach |

**Core reason**: Chromium encrypts sensitive fields using a master key stored in `Local State`. On macOS this key itself is encrypted with Keychain; on Linux it's plaintext or gnome-keyring. Moving the profile moves the encrypted data but not the decryption key, so anything encrypted becomes garbage.

## Preparation

Before copying:

1. **Close the source browser completely** so lock files are released.
2. **Copy the profile folder to a working directory**, don't work on the original.
   ```bash
   cp -a "~/Library/Application Support/Google/Chrome/Default" \
         ~/chrome-profile-migration
   ```
3. **Strip the doomed pieces** so they don't pollute the new profile:
   ```bash
   cd ~/chrome-profile-migration
   rm -f "Login Data" "Login Data-journal"
   rm -f "Cookies" "Cookies-journal"      # optional: also drop encrypted cookies
   rm -rf "Sessions" "Session Storage"
   rm -f  SingletonCookie SingletonLock SingletonSocket
   ```
4. Optionally strip extensions if they misbehave:
   ```bash
   rm -rf Extensions
   ```

You now have a "safe subset" that's mostly just bookmarks, history, and preferences.

## Method A — `docker cp` into the named volume (recommended)

Wipe the container's current volume and copy your cleaned profile in:

```bash
# Stop containers
docker compose down

# Wipe existing profile volume
docker volume rm headfullplaywrite_chrome-profile
docker volume create headfullplaywrite_chrome-profile

# Copy your profile into the volume
docker run --rm \
  -v headfullplaywrite_chrome-profile:/dst \
  -v ~/chrome-profile-migration:/src:ro \
  alpine sh -c "
    cp -a /src/. /dst/
    rm -f /dst/Singleton* /dst/lockfile /dst/.org.chromium.Chromium.*
    chown -R 0:0 /dst
  "

# Start up
docker compose up -d
```

Connect with VNC (`open vnc://localhost:5900`) and verify bookmarks/history.

## Method B — bind mount (dev iteration)

Edit `docker-compose.override.yml` and replace the `chrome-profile` named volume with a bind mount to your host path:

```yaml
services:
  chrome:
    volumes:
      - /absolute/path/to/your/chrome-profile:/profile
```

Caveats:

- Path must be accessible to Docker. On **OrbStack** this works for real macOS paths (`~`, `/Volumes/...`) but **not** for paths inside the OrbStack container virtual filesystem.
- Chromium will write back to this directory on shutdown — back it up first.
- Permission mismatches (macOS uid vs container uid) can cause read-only errors.

## Expected result

After importing a Chrome-for-macOS profile into Chromium-on-Linux:

- ✅ Your bookmarks bar shows up
- ✅ History is searchable
- ⚠️ Most sites require you to log in again
- ❌ Saved passwords will not autofill — Chromium cannot decrypt them
- ❌ Extensions are gone or disabled — reinstall from the Web Store
- ❌ Google account is not signed in

## If something breaks

- **Chromium crashes on startup**: likely a corrupted `Local State` or `Preferences`. Nuke the volume and start clean:
  ```bash
  docker compose down
  docker volume rm headfullplaywrite_chrome-profile
  docker compose up -d
  ```
- **Profile locked errors**: the startup script clears `SingletonLock` automatically on next boot. If it loops, wipe the volume as above.
- **Extensions disabled with "corrupted"**: remove them and reinstall.

## Recommendation

For reproducible automation, treat the container profile as **ephemeral infrastructure**:

1. Let Chromium build a fresh profile.
2. Log into the sites you need via VNC.
3. Those logins are now persisted in the `chrome-profile` volume and survive restarts.
4. If you move to a new host, export just the bookmarks (HTML file) and re-authenticate the handful of sites you actually need — faster and cleaner than dragging a whole OS-bound profile across.
