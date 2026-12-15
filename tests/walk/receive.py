#!/usr/bin/env python3
"""Receives the walk's result tarballs from a throwaway VM (tests/walk/run.sh, WALK_UPLOAD).

    tests/walk/receive.py DIR [PORT]      (default port 8766, on 127.0.0.1: the VM reaches it
                                           as 10.0.2.2 through VirtualBox NAT)

Accepts PUT /walk-*.tgz only, up to 512 MB, and writes it into DIR.
"""
import http.server, pathlib, re, sys

DIR = pathlib.Path(sys.argv[1]).resolve()
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8766
LIMIT = 512 * 1024 * 1024


class Handler(http.server.BaseHTTPRequestHandler):
    def do_PUT(self):
        name = self.path.lstrip("/")
        size = int(self.headers.get("Content-Length", "0"))
        if not re.fullmatch(r"walk-[A-Za-z0-9._-]+\.tgz", name) or not 0 < size <= LIMIT:
            self.send_error(400); return
        (DIR / name).write_bytes(self.rfile.read(size))
        self.send_response(201); self.end_headers()
        print(f"received {name} ({size} bytes)", flush=True)


DIR.mkdir(parents=True, exist_ok=True)
http.server.HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
