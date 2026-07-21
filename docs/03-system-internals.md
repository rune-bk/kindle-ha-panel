# 3 · Kindle system internals

Everything you need to know to draw on the screen, read touches, and not brick yourself.

## Where things are mounted

| Path | What | Notes |
|------|------|-------|
| `/mnt/us` | userstore (your USB drive) | survives OTA; where all your scripts live |
| `/mnt/us/documents` | books + **scriptlets** | `.sh` here = tappable library item |
| `/mnt/us/koreader` | KOReader | ships `fbink`, `luajit`, `dbclient`, fonts |
| `/mnt/us/libkh/bin` | libkh tools | **`fbink` here HAS image support** (KOReader's doesn't!) |
| `/mnt/us/extensions` | KUAL extensions | kterm, usbnetlite, koreader menus |
| `/` (`/app`, `/usr`, `/etc`) | **read-only** rootfs (ext3) | `mntroot rw` to write; **wiped by OTA** |
| `/var/local` | writable system state | `cc.db` (content db), settings |

The USB mount as a device is `/dev/root … ext3 (ro)`. Use `mntroot rw` / `mntroot ro`
to flip it (needed to edit `/app/*` or `/etc/upstart/*`).

## lipc — the control bus

The whole framework talks over **lipc** (a D-Bus-ish IPC). You drive it from the shell:

```sh
lipc-probe -a                                   # list every source + its properties
lipc-probe com.lab126.powerd                    # properties of one source
lipc-get-prop com.lab126.powerd battLevel       # read (Kindle battery %)
lipc-set-prop com.lab126.powerd preventScreenSaver 1   # write (keep awake)
lipc-wait-event -m -t com.lab126.appmgrd '*'    # watch events
```

Handy sources we used:

| Source · property | Use |
|---|---|
| `com.lab126.powerd battLevel` / `isCharging` | Kindle's own battery |
| `com.lab126.powerd preventScreenSaver` | keep the device awake |
| `com.lab126.system takeScreenShot 1` | save a PNG to `/mnt/us/screenshots/` |
| `com.lab126.appmgrd start app://…` | launch apps/booklets |
| `com.lab126.pillow disableEnablePillow` | hide/show the status bar |
| `com.lab126.wifid cmState` | WiFi connection state |
| `com.lab126.scanner doFullScan 1` | re-index the library |
| `com.lab126.kppReader openDocumentWithParams` | **open a book by ASIN** on KPP firmware |

> On KPP (5.16+), the old `app://com.lab126.booklet.reader` handler is **gone** — opening
> a book is `lipc-set-prop com.lab126.kppReader openDocumentWithParams '{"asin":"…","type":"EBOK"}'`.
> Current book/ASIN come from `sqlite3 /var/local/cc.db` (`Entries` table: `p_cdeKey`=ASIN,
> `p_cdeType`, `p_lastAccess`).

## The framework (and how to get out of its way)

The reader UI is a stack of processes. The two that matter for a fullscreen app:

- **`cvm`** — content view manager (dispatches touches to apps; also the on-screen keyboard)
- **`awesome`** — the window manager
- **`pillow`** — the status bar

To own the screen + touch for your own app, **pause them** (KOReader does exactly this):

```sh
lipc-set-prop com.lab126.pillow disableEnablePillow disable
killall -STOP awesome
killall -STOP cvm            # note: cvm may not exist on all builds — harmless no-op
# … your app runs …
killall -CONT cvm
killall -CONT awesome
lipc-set-prop com.lab126.pillow disableEnablePillow enable
lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home
```

`SIGSTOP`/`SIGCONT` is **reversible** — no killing, no reboot. **But** if your script dies
*after* the STOP and never CONTs, the device is frozen (WM paused, no touch). See
[gotchas](06-gotchas.md#the-frozen-device-and-the-tap-it-hijacked) — always `trap … EXIT`
a resume.

> **The "proper" way we didn't use.** `awesome` supports a **layer system** (APP → CHROME →
> DIALOG → KB → **SCREENSAVER**), and you can place a managed window *above* the app layer
> via specially-formatted window titles instead of pausing the WM at all. It's cleaner but
> more involved (you become a real awesome-managed window). We took the pragmatic
> pause-the-WM route; if you want to do it right, read
> **[kindlemodding.org · awesome window manager](https://kindlemodding.org/kindle-dev/awesome-window-manager/)**.
> For compiling native helpers (e.g. an image-capable `fbink` or a proper input grabber),
> see the **[Kindle SDK / toolchain](https://kindlemodding.org/kindle-dev/kindle-sdk.html)**.

## fbink — drawing on e-ink

[FBInk](https://github.com/NiLuJe/FBInk) draws text, shapes and images to the framebuffer.

```sh
FB=/mnt/us/koreader/fbink
$FB -q -k                                        # clear to white
$FB -q -k top=Y,left=X,width=W,height=H -B BLACK # filled rectangle (our box primitive)
$FB -q -t "regular=/path/NotoSans-Bold.ttf,px=56,top=20,left=40" "HELLO"  # TrueType text
$FB -q -h -t "…" "WHITE ON BLACK"                # -h inverts (white-on-black)
$FB -q -s                                         # full refresh
$FB -q -s "top=Y,left=X,width=W,height=H"         # partial refresh (spot update)
```

Two build-specific gotchas (both in [gotchas](06-gotchas.md)):
1. **KOReader's fbink has image support compiled OUT.** Use `/mnt/us/libkh/bin/fbink -g`
   for PNGs.
2. **busybox `ash` doesn't support `$((16#hex))`** — use `$((0x…))` (matters for encoding
   Nerd-Font glyph codepoints to UTF-8).

## Input devices

`cat /proc/bus/input/devices` maps names → `eventN`. On the Oasis 3:

| Device | eventN | What |
|---|---|---|
| `gpio-keys` | **event3** | physical page-turn buttons (codes 104/109) |
| `bma2x2` / accel | event6/7 | accelerometer (autorotate) |
| `cyttsp5_mt` | **event8** | **touchscreen** (coords == screen px, 1:1) |

- Read raw events by parsing 16-byte `input_event` structs (`type`,`code`,`value`).
- **Passive reads don't block others** — evdev broadcasts to every open fd.
- For exclusive touch (so the framework doesn't also react), **`EVIOCGRAB`** the device.
  Shell can't ioctl, so we use a tiny **luajit FFI** grabber — see
  [the panel](04-ha-panel.md) and [`grab.lua`](../scripts/kindle/grab.lua).

Next: [The HA panel →](04-ha-panel.md)
