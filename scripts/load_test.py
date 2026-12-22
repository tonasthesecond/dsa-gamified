#!/usr/bin/env python3
"""Load test for the compile service: N students submit at the same moment,
each building their own source, starting a battle and making /decide calls,
retrying busy the way the client does. Reports latencies (p50/p95/max) per
endpoint, how often busy came back, and anything that failed (ARCHITECTURE 4.3, 7).

    python3 scripts/load_test.py [--url http://localhost:8080] [--students 30] [--decides 30]

--url can be the web host's /api (https://host/api). Exits 1 if any student
could not finish its battle.
"""
import argparse
import json
import pathlib
import statistics
import threading
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = (ROOT / "server/examples/first_enemy/Submission.java").read_text()
STATE = (ROOT / "server/tests/state.json").read_bytes()
# The client's waits between busy retries (ServerConnection.BUSY_WAITS_MS).
BUSY_WAITS = [0.5, 1, 2, 3, 4, 5]


class Stats:
    def __init__(self):
        self.lock = threading.Lock()
        self.ms = {}        # endpoint -> [ms]
        self.busy = {}      # endpoint -> count
        self.first_busy = {}  # endpoint -> seconds after the start
        self.failures = []

    def timed(self, endpoint, ms):
        with self.lock:
            self.ms.setdefault(endpoint, []).append(ms)

    def saw_busy(self, endpoint, at):
        with self.lock:
            self.busy[endpoint] = self.busy.get(endpoint, 0) + 1
            self.first_busy.setdefault(endpoint, at)

    def failed(self, student, why):
        with self.lock:
            self.failures.append("student %d: %s" % (student, why))


def post(url, body, timeout):
    request = urllib.request.Request(url, data=body, method="POST",
                                     headers={"Content-Type": "text/plain; charset=utf-8"})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return json.loads(response.read())


def call(stats, began, base, endpoint, query, body, timeout=40):
    """POSTs, retrying busy like the client; returns the last reply."""
    for wait in BUSY_WAITS + [None]:
        started = time.monotonic()
        reply = post(base + endpoint + query, body, timeout)
        stats.timed(endpoint, (time.monotonic() - started) * 1000)
        if reply.get("status") != "busy" or wait is None:
            return reply
        stats.saw_busy(endpoint, time.monotonic() - began)
        time.sleep(wait)
    return reply


def student(n, args, stats, began, gate):
    gate.wait()
    try:
        # A comment of its own, so every student misses the compile cache like real code would.
        source = SOURCE + "\n// load test student %d at %f\n" % (n, time.time())
        built = call(stats, began, args.url, "/build", "", source.encode())
        if built.get("status") != "ok":
            return stats.failed(n, "build %s: %s" % (built.get("status"), built.get("message", "")[:200]))
        build = built["build"]
        started = call(stats, began, args.url, "/start", "?build=%s&timeout_ms=1000" % build, b"")
        if started.get("status") != "ok":
            return stats.failed(n, "start %s: %s" % (started.get("status"), started.get("message")))
        for _ in range(args.decides):
            decided = call(stats, began, args.url, "/decide", "?instance=%s" % started["instance"], STATE)
            if decided.get("status") != "ok" or decided.get("error"):
                return stats.failed(n, "decide %s: %s" % (decided.get("status"), decided.get("error")))
        call(stats, began, args.url, "/close", "?build=%s" % build, b"")
    except Exception as e:  # a transport failure is what this test is looking for
        stats.failed(n, repr(e))


def percentile(values, p):
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, int(round(p / 100 * (len(ordered) - 1))))]


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--url", default="http://localhost:8080")
    parser.add_argument("--students", type=int, default=30)
    parser.add_argument("--decides", type=int, default=30, help="per battle (a winning run is under ~30)")
    args = parser.parse_args()
    args.url = args.url.rstrip("/")

    stats = Stats()
    gate = threading.Barrier(args.students)
    began = time.monotonic()
    threads = [threading.Thread(target=student, args=(n, args, stats, began, gate)) for n in range(args.students)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    took = time.monotonic() - began

    print("%d students, %d decides each, against %s: %.1f s in all" % (args.students, args.decides, args.url, took))
    print("%-8s %6s %8s %8s %8s %6s %s" % ("endpoint", "calls", "p50 ms", "p95 ms", "max ms", "busy", "first busy"))
    for endpoint in ["/build", "/start", "/decide", "/close"]:
        ms = stats.ms.get(endpoint, [])
        if not ms:
            continue
        first = stats.first_busy.get(endpoint)
        print("%-8s %6d %8.0f %8.0f %8.0f %6d %s" % (endpoint, len(ms), statistics.median(ms), percentile(ms, 95),
              max(ms), stats.busy.get(endpoint, 0), "%.1f s in" % first if first is not None else "-"))
    if stats.failures:
        print("%d of %d students did not finish:" % (len(stats.failures), args.students))
        for failure in stats.failures:
            print("  " + failure)
        raise SystemExit(1)
    print("every student finished their battle")


if __name__ == "__main__":
    main()
