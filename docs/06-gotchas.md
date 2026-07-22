# 6 · Gotchas & lessons

The stuff that cost hours. If you read one page, read this one.

## Quick reference: symptom → cause → fix

Skim this first; the sections below have the full story.

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| **Device frozen, no touch, LUKK dead** | script died after `killall -STOP awesome`, never resumed | hold power ~30–40s to force-reboot; add a `trap … EXIT` resume so it can't recur ([↓](#the-frozen-device--and-the-tap-it-hijacked)) |
| **A tap fired the wrong tile / an unintended action** | a hung `curl` froze the loop while the grabber held the screen; a queued tap hit-tested late | timeouts on every curl + health-check bail + drain stale taps ([↓](#the-frozen-device--and-the-tap-it-hijacked)) |
| **Autorotate + page buttons dead in the reader** | kterm launched backgrounded from a scriptlet (orphaned, never foreground) | `exec` kterm.sh in the **foreground** ([↓](#launch-native-apps-foreground-never-background-from-a-scriptlet)); reboot once to clear the stuck state |
| **SSH stopped working after reboot/long sleep** | Dropbear doesn't auto-start (it is **not** an IP change) | toggle usbnet back on; keep the panel running to hold WiFi ([↓](#ssh--keys)) |
| **`ssh -i id_dropbear` = "invalid format"** | Dropbear-format key, OpenSSH can't read it | use `dbclient`, or `dropbearconvert` the key ([↓](#ssh--keys)) |
| **Blank / tofu weather glyphs** | busybox `ash` can't do `$((16#hex))`; missing NotoSans glyphs | use `$((0x…))`; fall back to ASCII for `−`/`✕` ([↓](#drawing-fbink)) |
| **Image shows but stretched / rotated 90°** | used `eips -g`, or KOReader's fbink (image support off) | use `/mnt/us/libkh/bin/fbink -g` ([↓](#drawing-fbink)) |
| **`arithmetic syntax error` mid-render, panel crashes** | a sensor reported `unavailable` into `$(( ))` | wrap arithmetic in an `n0()` numeric-or-zero guard ([↓](#the-frozen-device--and-the-tap-it-hijacked)) |
| **Search keyboard broke after editing `*_cmds.json`** | malformed JSON on read-only rootfs | restore a backup / reboot; validate JSON off-device ([↓](#rootfs--persistence)) |
| **Long-running SSH process dies on disconnect** | `setsid`/`nohup` over SSH isn't enough | run it from the device's own kterm, not over SSH ([↓](#ssh--keys)) |

## SSH / keys

- **`dbclient`, not `ssh`.** A Dropbear-format key (`id_dropbear`) is unreadable by macOS
  OpenSSH (`invalid format`) — it silently falls back to your agent and then fails. Use
  `dbclient` (from `brew install dropbear`), or `dropbearconvert` the key. Full story in
  [SSH setup](02-ssh-setup.md).
- **RSA "server accepts key" then denied** = modern OpenSSH signs with `rsa-sha2`, old
  Dropbear wants `ssh-rsa`. Add `-o PubkeyAcceptedAlgorithms=+ssh-rsa -o HostKeyAlgorithms=+ssh-rsa`.
- **SSH is down after a reboot or long sleep — restart Dropbear, it doesn't auto-start.**
  This is the usual cause of "can't reach the Kindle", *not* an IP change. Toggle usbnet
  back on (KUAL → *USBNetLite → Toggle*, `;usbnetwork`, or
  `usbnetlite.sh toggle_usbnet`). Keeping the HA panel running (`preventScreenSaver`) holds
  WiFi/SSH up; an idle device drops WiFi within minutes. The DHCP IP is sticky in practice
  (reserve it on your router) — only if you *still* can't connect after restarting Dropbear
  is it worth checking `ifconfig wlan0`.
- The homelab shell was **zsh** → `=`/`===` in remote command strings get mangled. Avoid.
- **Detached processes die on disconnect.** `setsid`/`nohup` over SSH weren't enough for a
  long-running process — it got killed when the client dropped. Run long things (the panel)
  from the device's own kterm, not over SSH.

## Drawing (fbink)

- **KOReader's fbink has image support compiled out** — `fbink -g` prints
  *"Image support is disabled in this FBInk build!"*. Use **`/mnt/us/libkh/bin/fbink -g`**
  for PNGs. (Keep KOReader's fbink for text — it has the TrueType/fonts.)
- **`eips -g` shows images but rotates 90°** (panel-native landscape) and anchors to height
  → stretched/cropped. Don't use it for a portrait PNG; use the libkh fbink.
- **busybox `ash` doesn't grok `$((16#hex))`** — only `$((0x…))`. This silently returned 0
  and produced blank glyphs when encoding Nerd-Font weather codepoints to UTF-8.
- Missing glyphs tofu: NotoSans lacks `−` (U+2212) and `✕` — use ASCII `-` and text `LUKK`.
- White-on-black text in fbink TrueType mode: use **`-h`** (invert), *not* `-C WHITE -B BLACK`
  and *not* `-O` (bgless) — those render wrong / invisible.
- Filled rectangles: `fbink -k top=,left=,width=,height= -B BLACK` is your box primitive.
- **Spot-refresh** (`fbink -s top=,left=,width=,height=`) to update one tile without a
  full-screen flash.

## Touch / input

- **Coordinates are 1:1 with screen pixels** on this device (touchscreen `event8`,
  `cyttsp5_mt`) — no rotation/scaling. Verify per-device with a calibration tap.
- **A shell `dd|od` per-event loop drops taps.** Forking per event is too slow; a quick tap
  misses its X/Y and fires with stale coords. Use the **luajit FFI grabber** with `poll()`.
- **Pausing the framework isn't enough** to stop it reacting to touches — you must
  **`EVIOCGRAB`** the device (shell can't; luajit can). Otherwise kterm/keyboard pops up
  under your app.

### Launch native apps foreground, never background from a scriptlet

Launching **kterm** (or any native app) with a trailing `&` from a library scriptlet
**orphans it** — the framework never registers it as the foreground app, so when it
exits nothing hands input focus back. Symptom: **autorotate and the physical page
buttons stop working in the reader, recoverable only by a reboot.**

```sh
exec /mnt/us/extensions/kterm/bin/kterm.sh -e "sh /mnt/us/homelab-ssh.sh"  # ✓ foreground
"$KTERM" -e "…" >/dev/null 2>&1 &                                          # ✗ orphaned → input dies
```

`exec` in the foreground makes the scriptlet behave exactly like **KUAL** running
`bin/kterm.sh` as its action — kterm is the process the launcher waits on, and exiting
returns cleanly. Full story + the round-trip in [quick-jump](07-quick-jump.md#the-one-lesson-that-matters-launch-foreground-never-background).
Note: if rotation is *already* broken, **reboot for a clean baseline before testing a
fix** — the degradation persists across attempts and will masquerade as "fix didn't work".

## The frozen device 🧊 (and the tap it hijacked)

The scariest bug of the project:

```mermaid
flowchart TD
    A["curl with no timeout hangs<br/>(HA/homelab blip)"] --> B["render loop stuck"]
    B --> C["luajit grabber still holds touchscreen"]
    C --> D["you tap the power 'Restart' dialog"]
    D --> E["tap grabbed → hit-tested by frozen panel"]
    E --> F["lands on a control tile → fires an unintended action"]
    B --> G["LUKK doesn't work (loop not reading)"]
```

Fixes (all three needed):
1. **Timeouts on every `curl`** (`--connect-timeout 3 --max-time 6`) + a fast HA
   health-check that bails the whole render if HA is unreachable (instead of grinding
   through ~25 timing-out calls).
2. **`trap … EXIT` that resumes the framework.** Any exit — crash, error, signal — must
   `killall -CONT awesome cvm` + release the grab. Without it, a script error after
   `killall -STOP awesome` leaves the WM paused → **device frozen and unreachable**; the
   only recovery is holding power ~30–40s to force reboot (the Restart menu can't even draw
   with the framework paused).
3. **Drain stale taps** after slow actions so a queued tap can't fire late on a dangerous
   tile.

Also: a `$(( ... ))` on an **`unavailable`** sensor (some integrations report `unavailable` when a device is offline)
is a fatal arithmetic error mid-render → same frozen state. Guard every arithmetic with a
`n0()` numeric-or-zero helper.

## Power / battery / sleep

- Keep the device awake while an app runs: `lipc-set-prop com.lab126.powerd preventScreenSaver 1`
  (and `0` to release). Without it, deep sleep drops WiFi fast.
- **Suspend-to-RAM with RTC wake works** and holds the e-ink image at ~0 power:
  `echo +N > /sys/class/rtc/rtc0/wakealarm; sync; echo mem > /sys/power/state`. `rtc0` is
  the wake source on the Oasis 3.
- After wake, **WiFi reconnect takes ~30–45s** — anything network-dependent must wait for
  `com.lab126.wifid cmState == CONNECTED`.

## Rootfs / persistence

- `/app`, `/etc/upstart`, `/usr` are **read-only** — `mntroot rw` to edit, and they're
  **wiped by OTA** (re-apply after firmware updates).
- Editing `/app/kpp_app_cmds.json` (search commands) with a malformed JSON can **break the
  search keyboard** — a reboot / restoring a backup fixes it. `restart framework` did *not*
  work on our device; hold-power reboot did.
- Scriptlets in `/mnt/us/documents` and services with Docker `--restart unless-stopped` are
  the durable, OTA-proof way to persist behavior.

## KPP-era (5.16+) specifics

- No `com.lab126.booklet.reader` launch handler. Open a book via
  `com.lab126.kppReader openDocumentWithParams '{"asin":"…","type":"EBOK"}'`.
- The reader service is `com.lab126.kppReader`; `com.lab126.readnow openBook` exists but was
  unreliable for us.

← Back to [README](../README.md)
