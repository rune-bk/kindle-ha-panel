#!/usr/bin/env python3
# NOTE: the indoor temp/RH panels use EXAMPLE sensor IDs — swap for your own. The
# outdoor/forecast panels use a weather entity (yr/met.no) and need no changes.
# graph-svc: render e-ink sensor/forecast charts as PNG, serve over HTTP (cached).
#   env HA_URL, HA_TOKEN, GRAPH_PORT(=8900)
import os, io, json, time, urllib.request
from datetime import datetime, timedelta, timezone
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import dates as mdates
try: from zoneinfo import ZoneInfo; OSLO = ZoneInfo("Europe/Oslo")
except Exception: OSLO = timezone(timedelta(hours=2))
HA = os.environ.get("HA_URL", "http://homelab:8123"); T = os.environ["HA_TOKEN"]

def get(p): return json.load(urllib.request.urlopen(urllib.request.Request(HA+p, headers={"Authorization":"Bearer "+T}), timeout=25))
def post(p,b): return json.load(urllib.request.urlopen(urllib.request.Request(HA+p, data=json.dumps(b).encode(), headers={"Authorization":"Bearer "+T,"Content-Type":"application/json"}, method="POST"), timeout=25))
def series(arr):
    xs, ys = [], []
    for pt in arr:
        try: v=float(pt["state"])
        except Exception: continue
        xs.append(datetime.fromisoformat(pt["last_changed"].replace("Z","+00:00")).astimezone(OSLO)); ys.append(v)
    return xs, ys

def render():
    start = (datetime.now(timezone.utc)-timedelta(hours=24)).strftime("%Y-%m-%dT%H:%M:%S")
    hist = get(f"/api/history/period/{start}?filter_entity_id=sensor.example_temperature,sensor.example_humidity&minimal_response&no_attributes")
    tx=ty=rx=ry=None
    for arr in hist:
        eid = arr[0].get("entity_id","")
        if "temperature" in eid: tx,ty = series(arr)
        elif "humidity" in eid: rx,ry = series(arr)
    fc = post("/api/services/weather/get_forecasts?return_response=true", {"entity_id":"weather.home","type":"hourly"})["service_response"]["weather.home"]["forecast"][:24]
    ft=[datetime.fromisoformat(f["datetime"].replace("Z","+00:00")).astimezone(OSLO) for f in fc]
    ftemp=[f["temperature"] for f in fc]; frain=[f.get("precipitation",0) for f in fc]; fprob=[f.get("precipitation_probability",0) for f in fc]; fwind=[f.get("wind_speed",0) for f in fc]
    plt.rcParams.update({"font.size":17,"axes.linewidth":1.4,"font.family":"DejaVu Sans"})
    fig, axs = plt.subplots(3,1, figsize=(8.42,10.9), dpi=150); hf = mdates.DateFormatter("%H", tz=OSLO)
    ax=axs[0]; ax.plot(tx,ty,'k-',lw=3); ax.set_title("Inne · siste 24t", loc="left", fontsize=22, fontweight="bold"); ax.set_ylabel("°C")
    a2=ax.twinx(); a2.plot(rx,ry,color="0.55",ls="--",lw=2.3); a2.set_ylabel("% RH", color="0.4")
    if ty and ry: ax.text(0.995,0.06,f"{ty[-1]:.1f}°C · {ry[-1]:.0f}%RH", transform=ax.transAxes, ha="right", fontsize=18, fontweight="bold")
    ax=axs[1]; ax.plot(ft,ftemp,'k-',lw=3); ax.set_title("Ute · neste 24t", loc="left", fontsize=22, fontweight="bold"); ax.set_ylabel("°C")
    a2=ax.twinx(); a2.plot(ft,fwind,color="0.55",ls="--",lw=2.3); a2.set_ylabel("vind m/s", color="0.4")
    ax=axs[2]; ax.bar(ft,frain,width=0.03,color="0.25"); ax.set_title("Nedbør · neste 24t", loc="left", fontsize=22, fontweight="bold"); ax.set_ylabel("mm"); ax.set_ylim(0,max(1.0,max(frain)*1.3))
    a2=ax.twinx(); a2.plot(ft,fprob,color="0.55",ls=":",lw=2.5); a2.set_ylim(0,100); a2.set_ylabel("sanns. %", color="0.4")
    if max(frain)==0 and max(fprob)==0: ax.text(0.5,0.5,"Ingen nedbør ventet", transform=ax.transAxes, ha="center", va="center", fontsize=22, color="0.4")
    for a in axs:
        a.xaxis.set_major_formatter(hf); a.grid(True, color="0.85", lw=0.8); a.tick_params(labelsize=15); a.spines["top"].set_visible(False)
    plt.tight_layout(pad=1.4)
    buf = io.BytesIO(); plt.savefig(buf, format="png", facecolor="white"); plt.close(fig); return buf.getvalue()

_c = {"t":0,"png":b""}
def cached():
    if time.time()-_c["t"] > 600 or not _c["png"]:
        _c["png"] = render(); _c["t"] = time.time()
    return _c["png"]

from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def do_GET(self):
        try: png = cached()
        except Exception as e:
            self.send_response(500); self.end_headers(); self.wfile.write(str(e).encode()); return
        self.send_response(200); self.send_header("Content-Type","image/png"); self.end_headers(); self.wfile.write(png)
PORT=int(os.environ.get("GRAPH_PORT",8900)); print(f"graph-svc :{PORT}", flush=True); HTTPServer(("0.0.0.0",PORT),H).serve_forever()
