#!/usr/bin/env python3
"""edge-agent - tiny stand-in for the software that runs on an edge device.

Serves GET /health as JSON so Ansible can verify which version is live.
Configuration comes only from environment variables (EnvironmentFile=).
"""
import json
import os
import pathlib
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = pathlib.Path(__file__).resolve().parent
VERSION = (HERE / "VERSION").read_text().strip()
STARTED = time.time()
STATE_DIR = pathlib.Path(os.environ.get("STATE_DIRECTORY", "/tmp"))

INFO = {
    "name": os.environ.get("EDGE_AGENT_NAME", "unknown"),
    "site": os.environ.get("EDGE_AGENT_SITE", "unknown"),
    "mode": os.environ.get("EDGE_AGENT_MODE", "generic"),
    "version": VERSION,
}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa: N802 (stdlib naming)
        if self.path != "/health":
            self.send_error(404)
            return
        body = json.dumps({**INFO, "uptime_s": int(time.time() - STARTED)}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):  # keep the journal quiet
        pass


def main():
    # 1.2.0 ships a bug: display mode crashes on start (lab rollback demo).
    if INFO["mode"] == "display":
        raise SystemExit("display renderer failed to initialise")
    if not os.environ.get("EDGE_AGENT_API_TOKEN"):
        raise SystemExit("EDGE_AGENT_API_TOKEN is not set")
    (STATE_DIR / "heartbeat").write_text(f"{VERSION} started {time.ctime(STARTED)}\n")
    port = int(os.environ.get("EDGE_AGENT_PORT", "8080"))
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()


if __name__ == "__main__":
    main()
