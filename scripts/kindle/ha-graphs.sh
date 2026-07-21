#!/bin/sh
# ha-graphs.sh - full-screen sensor/forecast graphs (PNG from homelab graph-svc).
# Tap anywhere to close.
FB=/mnt/us/koreader/fbink
LFB=/mnt/us/libkh/bin/fbink   # this build HAS image support (koreader's doesn't)
LUAJIT=/mnt/us/koreader/luajit
REG=/mnt/us/koreader/fonts/noto/NotoSans-Regular.ttf
URL=http://homelab:8900/graph.png
FIFO=/tmp/ha_gtaps.fifo
pause_fw()  { lipc-set-prop com.lab126.powerd preventScreenSaver 1 2>/dev/null; lipc-set-prop com.lab126.pillow disableEnablePillow disable 2>/dev/null; killall -STOP awesome 2>/dev/null; }
resume_fw() { killall -CONT awesome 2>/dev/null; lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null; lipc-set-prop com.lab126.pillow disableEnablePillow enable 2>/dev/null; lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home 2>/dev/null; }
cleanup() { pkill -f grab.lua 2>/dev/null; resume_fw; $FB -q -k >/dev/null 2>&1; exit 0; }
trap 'pkill -f grab.lua 2>/dev/null; resume_fw' EXIT; trap cleanup INT TERM
pause_fw
$FB -q -k >/dev/null 2>&1
$FB -q -t "regular=$REG,px=44,top=800,left=430" "Henter grafer..." >/dev/null 2>&1
$FB -q -s >/dev/null 2>&1
curl -s --max-time 25 "$URL" -o /tmp/graph.png 2>/dev/null
$FB -q -k >/dev/null 2>&1
if [ -s /tmp/graph.png ]; then
  $LFB -q -g "file=/tmp/graph.png,halign=CENTER,valign=CENTER" >/dev/null 2>&1
  $FB -q -t "regular=$REG,px=28,top=1636,left=470" "Trykk for å lukke" >/dev/null 2>&1
else
  $FB -q -t "regular=$REG,px=44,top=800,left=360" "Grafer utilgjengelig" >/dev/null 2>&1
fi
$FB -q -s >/dev/null 2>&1
rm -f "$FIFO"; mkfifo "$FIFO"
"$LUAJIT" /mnt/us/grab.lua 900 > "$FIFO" 2>/dev/null &
read gx gy < "$FIFO"
cleanup
