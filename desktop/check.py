"""Run through kubectl exec inside the new API pod. Verify the exact ticket."""
import json
import time
from urllib.request import Request, urlopen
import os
from pymongo import MongoClient

def call(path, data=None):
    req = Request("http://api:8080/" + path, data=data,
                  headers={"Content-Type": "application/json"})
    with urlopen(req, timeout=5) as response:
        return response.read()

assert call("ready") == b"ready"
ticket = json.loads(call("jobs", b'{"pages":2}'))["ticket"]
db = MongoClient(os.environ["MONGO_URI"], serverSelectionTimeoutMS=3000).printdrill
for _ in range(60):
    if db.jobs.find_one({"_id": ticket, "state": "printed"}):
        print("Verified service, API, MongoDB and worker for ticket", ticket)
        break
    time.sleep(1)
else:
    raise RuntimeError("Ticket did not complete within one minute")
