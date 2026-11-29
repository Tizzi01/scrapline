"""Headless screenshot of the web build (Chrome, muted, no window). Dev helper.
Usage: python tools/dev/shot.py <out.png> [query] [wait_s] [w] [h]
  e.g. python tools/dev/shot.py _shots/ground.png "?at=0,0" 25
Needs tools/serve.py running (127.0.0.1:8796). Prints the page console lines that start with
JUNKYARD / STATS / ERROR."""
import sys, time
from playwright.sync_api import sync_playwright

out = sys.argv[1]
query = sys.argv[2] if len(sys.argv) > 2 else ""
wait_s = float(sys.argv[3]) if len(sys.argv) > 3 else 25.0
w = int(sys.argv[4]) if len(sys.argv) > 4 else 432
h = int(sys.argv[5]) if len(sys.argv) > 5 else 768
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"

with sync_playwright() as p:
    b = p.chromium.launch(executable_path=CHROME, headless=True,
                          args=["--mute-audio", "--autoplay-policy=user-gesture-required",
                                "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
    pg = b.new_page(viewport={"width": w, "height": h}, device_scale_factor=2.5)
    logs = []
    pg.on("console", lambda m: logs.append(m.text))
    # a query may start with a path, e.g. "/before/index.html?demo=slash" (an older build next to the new one)
    pg.goto("http://127.0.0.1:8796" + (query if query.startswith("/") else "/index.html" + query))
    t0 = time.time()
    while time.time() - t0 < wait_s:
        if any("JUNKYARD READY" in l for l in logs):
            break
        time.sleep(0.5)
    if "demo=" in query:
        # wait for the demo's own freeze line (a slow software renderer needs a while), then a moment
        t1 = time.time()
        while time.time() - t1 < 90 and not any(l.startswith("DEMO") for l in logs):
            time.sleep(0.5)
        time.sleep(2.0)
    else:
        time.sleep(3.0)
    pg.screenshot(path=out)
    for l in logs:
        if any(k in l for k in ("JUNKYARD", "STATS", "ERROR", "rror", "WARN", "arn", "GL", "DEMO")):
            print(l[:300])
    b.close()
print("saved", out)
