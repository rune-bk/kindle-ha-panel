#!/bin/sh
# ha-panel.sh - EXAMPLE Home Assistant e-ink dashboard for a jailbroken Kindle.
#
# This is a GENERIC TEMPLATE. The only real integration is weather (yr/met.no).
# Everything else (the light tiles, the sensor tile) is a placeholder to show the
# pattern — replace the entity IDs in the CONFIG block with your own.
#
#   sh ha-panel.sh          # interactive (stays awake, tappable)
#   sh ha-panel.sh once     # render one frame, exit
#   sh ha-panel.sh kiosk [idle] [refresh]   # sleep for battery, wake-to-touch
#
# Secrets are NOT in this file:
#   /mnt/us/.ha_env    ->  HA_URL=http://your-ha-host:8123
#   /mnt/us/.ha_token  ->  a long-lived access token (chmod 600)

. /mnt/us/.ha_env 2>/dev/null
TOKEN=$(cat /mnt/us/.ha_token 2>/dev/null)
AUTH="Authorization: Bearer $TOKEN"
FB=/mnt/us/koreader/fbink
LUAJIT=/mnt/us/koreader/luajit
REG=/mnt/us/koreader/fonts/noto/NotoSans-Regular.ttf
BLD=/mnt/us/koreader/fonts/noto/NotoSans-Bold.ttf
NF=/mnt/us/koreader/fonts/nerdfonts/symbols.ttf
SW=1264; HITS=/tmp/ha_hits; FIFO=/tmp/ha_taps.fifo
CT="--connect-timeout 3 --max-time 6"     # every curl gets a timeout (see docs/06-gotchas)

# ================= CONFIG — replace with your own entities =================
WEATHER=weather.home                          # any HA weather entity (yr/met.no)
LIGHTS="Room 1|light.example_1
Room 2|light.example_2
Room 3|light.example_3"                       # "Label|entity_id" per line
SENSOR=sensor.example_temperature             # any numeric sensor (read-only tile)
CAL_ENDPOINT="http://homelab:8899/"           # optional: cal-helper (see docs/05)
# tile geometry for the light row
LTW=384; LTH=120; LX0=40; LX1=440; LX2=840; LY0=560

# ---------- HA helpers (crude JSON parsing — no jq on the device) ----------
get()  { curl -s $CT -H "$AUTH" "$HA_URL/api/states/$1"; }
jst()  { printf '%s' "$1" | sed -n 's/.*"state":"\([^"]*\)".*/\1/p'; }
jat()  { printf '%s' "$1" | tr '{},' '\n\n\n' | grep "\"$2\":" | head -1 | sed 's/[^:]*://; s/^"//; s/"$//; s/^ *//; s/ *$//'; }
int()  { printf '%s' "${1%%.*}"; }
n0()   { v=${1%%.*}; case "$v" in ''|*[!0-9]*) echo 0;; *) echo "$v";; esac; }   # guards $(( )) against unavailable/empty
call() { curl -s $CT -X POST -H "$AUTH" -H "Content-Type: application/json" -d "{\"entity_id\":\"$3\"}" "$HA_URL/api/services/$1/$2" >/dev/null 2>&1; }

# ---------- weather condition -> Nerd-Font glyph (see docs/06 for the 0x quirk) ----------
enc()    { cp=$((0x$1)); b1=$((224|(cp>>12))); b2=$((128|((cp>>6)&63))); b3=$((128|(cp&63))); printf '%b' "\\x$(printf %02x $b1)\\x$(printf %02x $b2)\\x$(printf %02x $b3)"; }
wglyph() { case "$1" in sunny|clear-night) echo e30d;; partlycloudy) echo e302;; cloudy) echo e33d;; rainy|pouring) echo e318;; snowy|snowy-rainy) echo e31a;; lightning*) echo e31d;; fog) echo e313;; *) echo e33d;; esac; }
wicon()  { $FB -q -t "regular=$NF,px=$4,top=$3,left=$2" "$(enc "$(wglyph "$1")")" >/dev/null 2>&1; }

# ---------- draw primitives ----------
rect() { $FB -q -k "top=$2,left=$1,width=$3,height=$4" -B "$5" >/dev/null 2>&1; }
tR()   { h=""; [ "$4" = WHITE ] && h="-h"; $FB -q -t "regular=$REG,px=$3,top=$2,left=$1" $h "$6" >/dev/null 2>&1; }
tB()   { h=""; [ "$4" = WHITE ] && h="-h"; $FB -q -t "regular=$BLD,px=$3,top=$2,left=$1" $h "$6" >/dev/null 2>&1; }
tile() { tx=$1; ty=$2; tw=$3; th=$4; on=$5; lbl=$6
  rect "$tx" "$ty" "$tw" "$th" BLACK
  if [ "$on" = 1 ]; then fg=WHITE; st="ON"; else rect "$((tx+4))" "$((ty+4))" "$((tw-8))" "$((th-8))" WHITE; fg=BLACK; st="off"; fi
  tB "$((tx+28))" "$((ty+(th-46)/2))" 46 "$fg" x "$lbl"; tR "$((tx+tw-88))" "$((ty+(th-32)/2))" 32 "$fg" x "$st"; }

# ================= RENDER ONE FRAME =================
render() {
  : > "$HITS"; echo "1080 0 $SW 88 exit x" >> "$HITS"
  # fast health check: bail if HA is unreachable (don't grind through timing-out calls)
  if [ "$(curl -s -o /dev/null -w '%{http_code}' $CT -H "$AUTH" "$HA_URL/api/" 2>/dev/null)" != 200 ]; then
    $FB -q -k >/dev/null 2>&1; rect 0 0 $SW 88 BLACK; tB 40 16 52 WHITE x "HOME"; tR 1092 22 42 WHITE x "EXIT"
    tB 40 420 46 BLACK x "Home Assistant unreachable"; $FB -q -s >/dev/null 2>&1; return
  fi
  KB=$(lipc-get-prop com.lab126.powerd battLevel 2>/dev/null)
  $FB -q -k >/dev/null 2>&1
  rect 0 0 $SW 88 BLACK; tB 40 16 52 WHITE x "HOME"; tR 620 26 32 WHITE x "Kindle ${KB}%"; tR 940 22 42 WHITE x "$(date '+%H:%M')"; tR 1092 22 42 WHITE x "EXIT"

  # ---- weather now (real) ----
  W=$(get "$WEATHER"); WCs=$(jst "$W"); WT=$(jat "$W" temperature); WH=$(int "$(jat "$W" humidity)"); WW=$(jat "$W" wind_speed)
  tB 40 100 28 BLACK x "WEATHER"; tB 40 128 76 BLACK x "${WT}°C"; wicon "$WCs" 330 120 78
  tR 470 128 40 BLACK x "$WCs"; tR 470 184 30 BLACK x "${WH}% RH  ·  wind ${WW} km/h"

  # ---- 5-day forecast strip (real, yr/met.no via get_forecasts) ----
  FC=$(curl -s $CT -X POST -H "$AUTH" -H "Content-Type: application/json" -d "{\"entity_id\":\"$WEATHER\",\"type\":\"daily\"}" "$HA_URL/api/services/weather/get_forecasts?return_response=true")
  : > /tmp/ha_fc
  printf '%s' "$FC" | tr '{}' '\n\n' | grep '"datetime"' | while read -r line; do
    d=$(printf '%s' "$line"  | sed -n 's/.*"datetime":"\([0-9-]*\)T.*/\1/p')
    c=$(printf '%s' "$line"  | sed -n 's/.*"condition":"\([^"]*\)".*/\1/p')
    hi=$(printf '%s' "$line" | sed -n 's/.*"temperature":\(-\{0,1\}[0-9.]*\).*/\1/p')
    lo=$(printf '%s' "$line" | sed -n 's/.*"templow":\(-\{0,1\}[0-9.]*\).*/\1/p')
    echo "$(date -d "$d" +%a 2>/dev/null)|${c}|$(int "$hi")|$(int "$lo")" >> /tmp/ha_fc
  done
  i=0
  while IFS='|' read -r dn c hi lo; do
    [ "$i" -ge 5 ] && break; cx=$((40 + i*237))
    tR "$((cx+92))" 232 30 BLACK x "$dn"; wicon "$c" "$((cx+86))" 266 56; tR "$((cx+58))" 336 30 BLACK x "${hi}° / ${lo}°"
    i=$((i+1))
  done < /tmp/ha_fc
  rect 40 384 1184 3 BLACK

  # ---- EXAMPLE: read-only sensor tile ----
  SV=$(jst "$(get "$SENSOR")")
  tB 40 400 28 BLACK x "SENSOR (example)"; tB 40 448 56 BLACK x "${SV}"
  rect 40 528 1184 3 BLACK

  # ---- EXAMPLE: tappable light toggles ----
  tB 40 540 28 BLACK x "LIGHTS (example)"
  row=0
  printf '%s\n' "$LIGHTS" | while IFS='|' read -r label eid; do
    [ -n "$eid" ] || continue
    on=0; [ "$(jst "$(get "$eid")")" = on ] && on=1
    x=$LX0; [ "$row" = 1 ] && x=$LX1; [ "$row" = 2 ] && x=$LX2
    tile "$x" "$LY0" "$LTW" "$LTH" "$on" "$label"
    echo "$x $LY0 $((x+LTW)) $((LY0+LTH)) light $eid $label" >> "$HITS"   # hit-region: x1 y1 x2 y2 action entity label
    row=$((row+1))
  done
  rect 40 700 1184 3 BLACK

  # ---- optional: calendar strip from the homelab cal-helper (see docs/05) ----
  tB 40 714 28 BLACK x "CALENDAR (optional)"
  CAL=$(curl -s --max-time 6 "$CAL_ENDPOINT" 2>/dev/null)
  if [ -n "$CAL" ]; then
    ci=0
    printf '%s\n' "$CAL" | while IFS='|' read -r clabel cevs; do
      [ "$ci" -ge 5 ] && break; cx=$((40 + ci*237))
      rect "$cx" 748 228 46 BLACK; tB "$((cx+14))" 754 30 WHITE x "$clabel"
      ey=806
      printf '%s\n' "$cevs" | tr ';' '\n' | head -5 | while IFS= read -r ev; do
        [ -n "$ev" ] || continue; tR "$((cx+4))" "$ey" 23 BLACK x "$(printf '%s' "$ev" | cut -c1-19)"; ey=$((ey+33))
      done
      ci=$((ci+1))
    done
  else
    tR 44 756 30 BLACK x "(cal-helper not configured)"
  fi
  $FB -q -s >/dev/null 2>&1
}

# ================= FRAMEWORK PAUSE / RESUME (see docs/03 + 06) =================
pause_fw()  { lipc-set-prop com.lab126.powerd preventScreenSaver 1 2>/dev/null; lipc-set-prop com.lab126.pillow disableEnablePillow disable 2>/dev/null; killall -STOP awesome 2>/dev/null; killall -STOP cvm 2>/dev/null; }
resume_fw() { killall -CONT cvm 2>/dev/null; killall -CONT awesome 2>/dev/null; lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null; lipc-set-prop com.lab126.pillow disableEnablePillow enable 2>/dev/null; lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home 2>/dev/null; }
fw_up()     { [ -n "$LPID" ] && kill "$LPID" 2>/dev/null; pkill -f grab.lua 2>/dev/null; resume_fw; }
cleanup()   { fw_up; $FB -q -k >/dev/null 2>&1; exit 0; }

if [ "$1" = once ]; then render; exit 0; fi

# ================= TOUCH HANDLING =================
EXIT=0
act_tap() {
  while read x1 y1 x2 y2 act eid label; do
    [ "$tx" -ge "$x1" ] 2>/dev/null && [ "$tx" -le "$x2" ] && [ "$ty" -ge "$y1" ] && [ "$ty" -le "$y2" ] || continue
    case "$act" in
      exit)  EXIT=1 ;;
      light) call light toggle "$eid"; ns=0; [ "$(jst "$(get "$eid")")" = on ] && ns=1; tile "$x1" "$y1" "$LTW" "$LTH" "$ns" "$label" ;;
      # TIP: for anything you'd regret firing by accident (locks, garage doors), add a
      #      confirmation step here instead of a single-tap toggle. See docs/06-gotchas.
    esac
    break
  done < "$HITS"
}
start_reader() { rm -f "$FIFO"; mkfifo "$FIFO"; "$LUAJIT" /mnt/us/grab.lua 3600 > "$FIFO" 2>/dev/null & LPID=$!; }

# ---- kiosk: interactive window -> suspend on idle -> RTC/button wake (see docs/04) ----
if [ "$1" = kiosk ]; then
  IDLE=${2:-30}; REFRESH=${3:-600}
  wifi_wait() { n=0; while [ "$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null)" != CONNECTED ] && [ "$n" -lt 60 ]; do sleep 1; n=$((n+1)); done; }
  ksuspend()  { echo 0 > /sys/class/rtc/rtc0/wakealarm 2>/dev/null; echo "+$1" > /sys/class/rtc/rtc0/wakealarm 2>/dev/null; sync; echo mem > /sys/power/state 2>/dev/null; }
  pause_fw; trap fw_up EXIT; trap cleanup INT TERM
  while [ "$EXIT" != 1 ]; do
    wifi_wait; render; start_reader
    while read -t "$IDLE" tx ty; do [ -n "$ty" ] || continue; act_tap; [ "$EXIT" = 1 ] && break; done < "$FIFO"
    kill "$LPID" 2>/dev/null; pkill -f grab.lua 2>/dev/null
    [ "$EXIT" = 1 ] && break
    ksuspend "$REFRESH"; sleep 2
  done
  cleanup
fi

# ---- default: interactive (stays awake) ----
pause_fw; trap fw_up EXIT; trap cleanup INT TERM
render; start_reader
while read tx ty; do [ -n "$ty" ] || continue; act_tap; [ "$EXIT" = 1 ] && cleanup; done < "$FIFO"
cleanup
