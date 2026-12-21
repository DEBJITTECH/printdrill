"""Run while workers are stopped. Restart them after the pause prompt."""
import json
import time
from urllib.request import Request, urlopen


def call(path, data=None):
    req = Request("http://127.0.0.1:8080/" + path, data=data,
                  headers={"Content-Type": "application/json"})
    with urlopen(req, timeout=5) as r:
        return json.load(r)


base = call("stats")
if base["queued"]:
    raise SystemExit("Drain existing jobs first.")
tickets = {call("jobs", b'{"pages":2}')["ticket"] for _ in range(20)}
if len(tickets) != 20 or call("stats")["queued"] != 20:
    raise SystemExit("Expected 20 waiting. Check that all workers are stopped.")
input("20 waiting. Press Enter, then immediately start workers in a second terminal.")
start = time.monotonic()
while time.monotonic() - start < 180:
    now = call("stats")
    elapsed = time.monotonic() - start
    print(round(elapsed, 1), now)
    if now["queued"] == 0:
        if now["printed"] - base["printed"] != len(tickets):
            raise SystemExit("Count mismatch. Check for concurrent submissions.")
        print(f"PASS: 20 acknowledged, 20 completed in {elapsed:.1f}s including restart.")
        break
    time.sleep(1)
else:
    raise SystemExit("Recovery exceeded 180s.")
