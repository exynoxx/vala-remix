#!/usr/bin/env python3
"""Deterministic logfmt access-log generator.

usage: gen_logs.py LINES [SEED] > access.log

Realistic shape: Zipf-ish endpoint popularity, mostly GET, long-tailed
latencies, ~5% missing upstream ("-"), quoted user agents with spaces,
extra keys the analyzer ignores, and ~0.2% malformed lines.
"""
import random
import sys

ENDPOINTS = [
    ("GET", "/"), ("GET", "/healthz"), ("GET", "/api/users"), ("GET", "/api/users/:id"),
    ("POST", "/api/users"), ("PATCH", "/api/users/:id"), ("DELETE", "/api/users/:id"),
    ("GET", "/api/orders"), ("GET", "/api/orders/:id"), ("POST", "/api/orders"),
    ("GET", "/api/products"), ("GET", "/api/products/:id"), ("GET", "/api/search"),
    ("POST", "/api/login"), ("POST", "/api/logout"), ("GET", "/api/cart"),
    ("PUT", "/api/cart/items/:id"), ("DELETE", "/api/cart/items/:id"),
    ("GET", "/static/app.js"), ("GET", "/static/app.css"), ("GET", "/static/logo.svg"),
    ("GET", "/admin"), ("GET", "/admin/reports"), ("POST", "/admin/reports/export"),
    ("GET", "/api/v2/content/:id"), ("GET", "/api/v2/content"), ("POST", "/api/v2/content"),
    ("GET", "/api/v2/media/:id"), ("POST", "/api/v2/media"), ("GET", "/api/v2/locations"),
    ("OPTIONS", "/api/users"), ("HEAD", "/"),
]
UAS = [
    "Mozilla/5.0 (X11; Linux x86_64) Gecko/20100101 Firefox/133.0",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_5) AppleWebKit/605.1.15 Safari/605.1.15",
    "curl/8.5.0",
    "Go-http-client/2.0",
    "okhttp/4.12.0",
    "kube-probe/1.30",
]
LEVELS = ["info"] * 18 + ["warn", "error"]


def main():
    lines = int(sys.argv[1]) if len(sys.argv) > 1 else 1_000_000
    rng = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 42)
    weights = [1.0 / (i + 1) ** 1.1 for i in range(len(ENDPOINTS))]
    ts = 1_732_430_000_000
    out = sys.stdout
    buf = []
    for _ in range(lines):
        ts += rng.randint(0, 40)
        method, path = rng.choices(ENDPOINTS, weights)[0]
        r = rng.random()
        status = 200 if r < 0.90 else 304 if r < 0.93 else 404 if r < 0.97 else 401 if r < 0.98 else 500 if r < 0.995 else 503
        dur = rng.lognormvariate(2.5, 0.9)
        if rng.random() < 0.01:
            dur *= 20
        size = int(rng.lognormvariate(7.5, 1.4))
        upstream = "-" if rng.random() < 0.05 else str(status)
        req_id = "%016x" % rng.getrandbits(64)
        m = rng.random()
        if m < 0.001:
            line = "ts=%d method=%s path=%s status=%d dur_ms=" % (ts, method, path, status)
        elif m < 0.002:
            line = 'ts=%d method=%s path=%s status=%d dur_ms=%.3f ua="%s' % (ts, method, path, status, dur, rng.choice(UAS))
        else:
            line = 'ts=%d level=%s method=%s path=%s status=%d dur_ms=%.3f bytes=%d upstream=%s ua="%s" req_id=%s' % (
                ts, rng.choice(LEVELS), method, path, status, dur, size, upstream, rng.choice(UAS), req_id)
        buf.append(line)
        if len(buf) >= 10000:
            out.write("\n".join(buf) + "\n")
            buf.clear()
    if buf:
        out.write("\n".join(buf) + "\n")


if __name__ == "__main__":
    main()
