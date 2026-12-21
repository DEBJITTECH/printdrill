"""A private lab. Each document represents a simulated print job."""
import os
import sys
import threading
import time
from uuid import uuid4

from flask import Flask, jsonify, request, Response
from pymongo import MongoClient
from pymongo.errors import PyMongoError
from waitress import serve

app = Flask(__name__, static_folder=None)
app.config["MAX_CONTENT_LENGTH"] = 1024
jobs = None


def connect():
    global jobs
    client = MongoClient(os.environ["MONGO_URI"], serverSelectionTimeoutMS=1500,
                         socketTimeoutMS=2000)
    jobs = client.printdrill.jobs


@app.errorhandler(PyMongoError)
def unavailable(_):
    return jsonify(error="database unavailable"), 503


@app.get("/")
def home():
    return app.send_static_file("index.html") if app.static_folder else app.response_class(
        open_page(), mimetype="text/html")


def open_page():
    from pathlib import Path
    return Path(__file__).with_name("index.html").read_text(encoding="utf8")


@app.get("/live")
def live():
    return "alive"


@app.get("/ready")
def ready():
    jobs.database.command("ping")
    return "ready"


@app.post("/jobs")
def submit():
    data = request.get_json(silent=True)
    pages = data.get("pages") if isinstance(data, dict) else None
    if type(pages) is not int or not 1 <= pages <= 20:
        return jsonify(error="pages must be an integer from 1 to 20"), 400
    ticket = uuid4().hex
    jobs.insert_one(dict(_id=ticket, pages=pages, state="queued", created=time.time()))
    print("queued", ticket, flush=True)
    return jsonify(ticket=ticket), 202


def counts():
    values = {s: 0 for s in ("queued", "printed")}
    for row in jobs.aggregate([{"$group": {"_id": "$state", "n": {"$sum": 1}}}]):
        values[row["_id"]] = row["n"]
    return values


@app.get("/stats")
def stats():
    return jsonify(counts())


@app.get("/metrics")
def metrics():
    return Response("".join(f"# TYPE printdrill_{k} gauge\nprintdrill_{k} {v}\n"
                            for k, v in counts().items()), mimetype="text/plain")


def print_one():
    # A single atomic transition simulates completion. No physical printer is involved.
    job = jobs.find_one_and_update({"state": "queued"},
        {"$set": {"state": "printed", "finished": time.time()}},
        sort=[("created", 1), ("_id", 1)])
    if job:
        print("printed", job["_id"], flush=True)
    return bool(job)


def worker():
    while True:
        try:
            print_one()
        except PyMongoError:
            print("database unavailable, retrying", flush=True)
        time.sleep(2)


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "api"
    if mode == "demo":
        import mongomock
        jobs = mongomock.MongoClient().printdrill.jobs
        threading.Thread(target=worker, daemon=True).start()
    elif mode in ("api", "worker"):
        connect()
        if mode == "worker":
            worker()
    else:
        sys.exit("Use demo, api or worker")
    print("Listening on port 8080", flush=True)
    serve(app, host="127.0.0.1" if mode == "demo" else "0.0.0.0", port=8080)
