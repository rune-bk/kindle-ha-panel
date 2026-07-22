# 4 · The Home Assistant panel

[`scripts/kindle/ha-panel.sh`](../scripts/kindle/ha-panel.sh) is the whole dashboard in one
POSIX-sh script: it talks to HA over REST, draws with `fbink`, reads touches via a luajit
grabber, and runs in three modes.

## How a frame is drawn

```mermaid
sequenceDiagram
    participant P as ha-panel.sh
    participant HA as Home Assistant (REST)
    participant FB as fbink
    P->>HA: GET /api/ (health check, 4s timeout)
    alt HA down
        P->>FB: draw "HA utilgjengelig", return
    else HA up
        P->>HA: GET /api/states/<entity> ×N
        P->>HA: POST weather/get_forecasts
        P->>P: fetch cal-helper + graph endpoints
        P->>FB: clear, draw sections, write hit-regions
        P->>FB: full refresh
    end
```

- Talk to HA with a **long-lived token** (read from `/mnt/us/.ha_token`) and the base URL
  (`/mnt/us/.ha_env`). Nothing secret lives in the script.
- No `jq` on the device — parse JSON with `sed`/`grep`/`tr`. Crude but fine for fixed
  entities. (`jat()` and `jst()` in the script.)
- Draw sections as filled rects + TrueType text; **weather icons** are Nerd-Font glyphs
  (`/mnt/us/koreader/fonts/nerdfonts/symbols.ttf`).

## Touch: hit-regions + a luajit grabber

The framework grabs touches unless you take them. Pausing the framework isn't enough — the
touchscreen is still delivered to whatever's underneath. We take exclusive control with
**`EVIOCGRAB`** via luajit FFI ([`grab.lua`](../scripts/kindle/grab.lua)):

```mermaid
flowchart LR
    grab["grab.lua<br/>EVIOCGRAB event8<br/>emits 'x y' per tap"] -->|FIFO| loop["ha-panel.sh<br/>while read tx ty"]
    loop --> hit["hit-test against<br/>/tmp/ha_hits regions"]
    hit --> act["POST service / redraw tile"]
```

- On each render, the script writes **hit-regions** to `/tmp/ha_hits`:
  `x1 y1 x2 y2 action entity label`.
- `grab.lua` reads `event8`, and on `BTN_TOUCH` release emits `x y` to a FIFO.
- The shell reads the FIFO, hit-tests, and acts. Coordinates are **1:1 with screen pixels**
  on this panel (no rotation/scaling), which makes hit-testing trivial.

Why a *fast* reader matters: a naive `dd | od` per-event shell loop is too slow and **drops
taps** (a quick tap's X/Y events get missed, leaving stale coordinates → wrong tile fires).
The luajit reader with `poll()` catches every event.

## Three run modes

| Mode | Command | Behavior |
|------|---------|----------|
| `once` | `ha-panel.sh once` | render one frame, exit (no framework pause) — for screenshots |
| *(default)* | `ha-panel.sh` | **interactive**: pause framework, stay awake, always tappable |
| `kiosk` | `ha-panel.sh kiosk [idle] [refresh]` | sleep for battery, **wake-to-touch** |

### Kiosk = low-power dashboard

```mermaid
stateDiagram-v2
    [*] --> Render
    Render --> Interactive: draw + start grabber
    Interactive --> Suspend: idle > IDLE sec
    Interactive --> Exit: tap LUKK
    Suspend --> Render: RTC wake (every REFRESH) or power button
    Exit --> [*]: resume framework
```

- Suspend-to-RAM holds the e-ink image at **~0 power**; it wakes on a timer to refresh or
  on a **button press** to become interactive again.
- Suspend recipe (RTC wake, `rtc0` is the wake source on this device):
  ```sh
  echo 0 > /sys/class/rtc/rtc0/wakealarm
  echo +$SECONDS > /sys/class/rtc/rtc0/wakealarm
  sync; echo mem > /sys/power/state       # blocks until wake
  ```
- Caveat: WiFi takes ~30–45s to reconnect after wake, so **controls need a moment** after
  a wake before they actuate. Great for glance; use interactive mode for snappy control.

## Robustness (learned the hard way)

Two safety patterns are non-negotiable once you pause the framework and grab input:

1. **Timeouts on every `curl`** + a **health-check bail**. A single hung request froze the
   loop while the grabber held the screen — a queued tap then hit-tested onto a control tile
   and **fired an action nobody intended** (wire a lock or garage door to a tile and you'll
   see why this matters). `--connect-timeout 3 --max-time 6` everywhere.
2. **`trap … EXIT` a framework-resume.** If the script dies for *any* reason after the
   `killall -STOP`, an `EXIT` trap must `-CONT` the framework — otherwise the device is
   frozen and unreachable (recover only by holding power ~30–40s to force reboot).
3. Guard **all arithmetic** against unavailable sensors (`$((unavailable/1000))` crashes) —
   a `n0()` numeric-or-zero helper.
4. **Optimistic UI** for slow cloud devices (a cloud-connected A/C or thermostat can take
   seconds to confirm a setpoint) — update the display immediately and track locally.

See [gotchas](06-gotchas.md) for the full list.

## Powering it permanently (battery health)

A wall/desk panel is tempting to just leave on the charger 24/7 — but a Li-ion cell **held at
100% and warm degrades noticeably over months**. Options, least to most effort:

- **Kiosk mode + charge occasionally.** The e-ink image costs ~0 power in suspend
  ([kiosk mode](#kiosk--low-power-dashboard)); a Kindle can hold a suspended dashboard for
  *days*. Let it run down to ~30–40% and top up now and then instead of trickling at 100%.
- **Duty-cycle the charger.** A cheap smart plug (ironically, via Home Assistant) that charges
  only when the battery drops below ~40% and stops at ~80% keeps the cell in its happy band.
- **Run it battery-less / limited** (advanced, physical mod). The e-ink-panel community wires
  some devices to run straight off USB with the battery removed or a charge limiter inline.
  Search MobileRead for your model before trying — it's device-specific and easy to get wrong.

For a *glance* dashboard, kiosk mode alone usually makes the charging question moot.

## Alternatives to pausing the framework

We take the pragmatic route: `killall -STOP awesome` + `EVIOCGRAB`. It works, but two cleaner
architectures exist if you want to invest:

- **A [KOReader](00-ecosystem.md#koreader--the-drm-reality-important) plugin.** KOReader already
  owns the screen and input cleanly and has a Lua plugin API — building the dashboard *as a
  KOReader widget* sidesteps the framework-pause entirely (no STOP, no frozen-device class).
  You trade shell-scripting for Lua and living inside KOReader's app.
- **A real awesome-managed window** (the `L:A_N:application_…` layer scheme) — a native GTK app
  compiled with the [kindle-sdk toolchain](https://kindlemodding.org/kindle-dev/kindle-sdk.html),
  drawn/handled as a proper window. The "right" way; also the most work. See
  [quick-jump](07-quick-jump.md#why-not-a-fancier-switcher) and
  [system internals](03-system-internals.md#the-framework-and-how-to-get-out-of-its-way).

Our shell-and-fbink approach is the fastest to a working panel; reach for these when you want
robustness over hackability.

Next: [Homelab backend →](05-homelab-services.md)
