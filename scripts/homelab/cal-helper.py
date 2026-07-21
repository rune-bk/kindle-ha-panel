#!/usr/bin/env python3
# cal-helper: fetch Google secret-iCal URL, expand recurrences, serve a day-grid.
#   env CAL_ICS_URL, CAL_DAYS(=5), CAL_PORT(=8899)
# GET /  -> one line per day:  "Man 20|heldag Bursdag;13:00 Møte;19:00 Trening"
# GET /json -> [{day, date, events:[{time,summary}]}]
import sys, os, re, json, time, urllib.request
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from dateutil import rrule as drule
try: from zoneinfo import ZoneInfo; OSLO = ZoneInfo("Europe/Oslo")
except Exception: OSLO = timezone(timedelta(hours=2))
NODAY = {"Mon":"Man","Tue":"Tir","Wed":"Ons","Thu":"Tor","Fri":"Fre","Sat":"Lør","Sun":"Søn"}

def load(src):
    if src.startswith("http"): return urllib.request.urlopen(src, timeout=25).read().decode("utf-8","replace")
    return open(src, encoding="utf-8", errors="replace").read()
def unfold(t): return re.sub(r'\r?\n[ \t]', '', t)
def parse_dt(prop, val):
    if "VALUE=DATE" in prop and "DATE-TIME" not in prop:
        return datetime.strptime(val[:8], "%Y%m%d").replace(tzinfo=OSLO), True
    if val.endswith("Z"):
        return datetime.strptime(val, "%Y%m%dT%H%M%SZ").replace(tzinfo=timezone.utc).astimezone(OSLO), False
    m = re.search(r'TZID=([^;:]+)', prop); tz = OSLO
    if m:
        try: tz = ZoneInfo(m.group(1))
        except Exception: tz = OSLO
    return datetime.strptime(val, "%Y%m%dT%H%M%S").replace(tzinfo=tz).astimezone(OSLO), False

def occurrences(text, days):
    now = datetime.now(OSLO); day0 = now.replace(hour=0,minute=0,second=0,microsecond=0); win1 = day0 + timedelta(days=days)
    out = []
    for blk in re.findall(r'BEGIN:VEVENT(.*?)END:VEVENT', unfold(text), re.S):
        props = {}
        for line in blk.strip().splitlines():
            if ':' in line:
                k = line.split(':',1)[0]; props[k.split(';')[0]] = (k, line.split(':',1)[1].strip())
        if 'DTSTART' not in props: continue
        try: start, allday = parse_dt(*props['DTSTART'])
        except Exception: continue
        summ = props.get('SUMMARY', ('','(uten tittel)'))[1].replace('\\,', ',').replace('\;',';').replace(';',',')
        if 'RRULE' in props:
            try:
                for occ in drule.rrulestr(props['RRULE'][1], dtstart=start).between(day0, win1, inc=True):
                    out.append((occ, allday, summ))
            except Exception: pass
        elif day0 <= start < win1:
            out.append((start, allday, summ))
    return day0, out

def grid(text, days):
    day0, occ = occurrences(text, days)
    b = defaultdict(list)
    for dt, allday, summ in occ: b[dt.date()].append((dt, allday, summ))
    rows = []
    for i in range(days):
        d = day0 + timedelta(days=i)
        label = f"{NODAY.get(d.strftime('%a'), d.strftime('%a'))} {d.day}"
        evs = sorted(b.get(d.date(), []), key=lambda e: (not e[1], e[0]))
        rows.append((label, [("heldag" if a else dt.strftime("%H:%M"), s) for dt, a, s in evs]))
    return rows
def as_text(rows): return "\n".join(lbl + "|" + ";".join(f"{t} {s}" for t, s in evs) for lbl, evs in rows) + "\n"
def as_json(rows): return json.dumps([{"day": l, "events":[{"time":t,"summary":s} for t,s in e]} for l,e in rows], ensure_ascii=False)

_cache = {"t":0,"txt":""}
def cached(url):
    if time.time() - _cache["t"] > 600: _cache["txt"] = load(url); _cache["t"] = time.time()
    return _cache["txt"]

if __name__ == "__main__":
    DAYS = int(os.environ.get("CAL_DAYS", 5))
    if len(sys.argv) > 1:
        print(as_text(grid(load(sys.argv[1]), DAYS)))
    else:
        from http.server import BaseHTTPRequestHandler, HTTPServer
        URL = os.environ["CAL_ICS_URL"]; PORT = int(os.environ.get("CAL_PORT", 8899))
        class H(BaseHTTPRequestHandler):
            def log_message(self,*a): pass
            def do_GET(self):
                try: rows = grid(cached(URL), DAYS)
                except Exception as e: self.send_response(500); self.end_headers(); self.wfile.write(str(e).encode()); return
                body = (as_json(rows) if self.path.startswith("/json") else as_text(rows)).encode("utf-8")
                self.send_response(200); self.send_header("Content-Type","text/plain; charset=utf-8"); self.end_headers(); self.wfile.write(body)
        print(f"cal-helper :{PORT} days={DAYS}", flush=True); HTTPServer(("0.0.0.0",PORT), H).serve_forever()
