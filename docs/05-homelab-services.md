# 5 · Homelab backend (two tiny microservices)

Some things are painful on a busybox Kindle but trivial in Python on a homelab. We offload
exactly two: **calendar** (iCal recurrence expansion) and **graphs** (matplotlib). Each is a
~1-file service in its own Docker container with `--restart unless-stopped`, so they come
back on boot. **Neither touches your existing compose stack.**

```mermaid
flowchart LR
    subgraph homelab["Homelab (Docker)"]
        cal["cal-helper<br/>:8899"]
        graph["graph-svc<br/>:8900"]
        ha["Home Assistant"]
    end
    gcal["Google Calendar<br/>secret .ics URL"] --> cal
    ha --> graph
    kindle["Kindle ha-panel.sh"] -->|"GET /"| cal
    kindle -->|"GET graph.png"| graph
```

## cal-helper — Google Calendar without the HA integration

The HA Google Calendar integration is an OAuth chore. We skip it: Google Calendar exposes a
**"secret address in iCal format"** (Calendar settings → *Integrate calendar*). The homelab
fetches that `.ics`, expands recurring events with `python-dateutil`, and serves a
dead-simple line format the Kindle parses with `read` — no JSON on the device.

- Source: [`scripts/homelab/cal-helper.py`](../scripts/homelab/cal-helper.py)
- Output (`GET /`), one line per day:
  ```
  Man 20|
  Tir 21|heldag Bursdag;13:00 Trening;19:00 Møte
  Ons 22|
  ```
- Run it:
  ```sh
  docker run -d --name cal-helper --restart unless-stopped -p 8899:8899 \
    -e CAL_ICS_URL='<your secret .ics url>' -e CAL_DAYS=5 \
    -v /path/cal-helper.py:/app/h.py \
    python:3-slim sh -c 'pip install -q python-dateutil && python /app/h.py'
  ```

Why this is nicer than parsing iCal on the Kindle: **recurring events** (`RRULE`) need real
expansion (weekly shifts, birthdays, timezones). `dateutil.rrule` handles it; busybox `sed`
does not.

## graph-svc — e-ink sensor charts

Renders matplotlib PNGs sized and styled for e-ink (grayscale, bold, big fonts), from HA
history + the yr/met.no hourly forecast. Three stacked panels:

1. **Inne · siste 24t** — indoor temp + RH history (`GET /api/history/period/...`)
2. **Ute · neste 24t** — outdoor temp + wind (`weather.get_forecasts type=hourly`)
3. **Nedbør · neste 24t** — rain amount + probability

- Source: [`scripts/homelab/graph-svc.py`](../scripts/homelab/graph-svc.py)
- Run it:
  ```sh
  docker run -d --name graph-svc --restart unless-stopped -p 8900:8900 \
    -e HA_URL='http://<ha-host>:<port>' -e HA_TOKEN='<token>' \
    -v /path/graph-svc.py:/app/g.py \
    python:3-slim sh -c 'pip install -q matplotlib && python /app/g.py'
  ```
- The Kindle displays the PNG fullscreen with the **image-capable** fbink
  (`/mnt/us/libkh/bin/fbink -g file=/tmp/graph.png,halign=CENTER,valign=CENTER`) — see
  [`ha-graphs.sh`](../scripts/kindle/ha-graphs.sh).

Both services **cache** upstream data for ~10 min so tapping doesn't hammer Google/HA.

## Design note: Kindle = display, homelab = brain

The pattern that kept everything simple:

> The Kindle only ever does `curl` + draw. Anything that needs a library, real parsing, or
> compute happens on the homelab and is served as **the simplest possible format** (plain
> lines, or a ready-to-blit PNG).

Next: [Gotchas & lessons →](06-gotchas.md)
