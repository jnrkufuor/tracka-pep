"""
A pretend API for recording the splash (tool/record_splash.sh), on port 8080.

/mode/fast  answers /v1/meta at once
/mode/slow  waits 9 s, then fails with 503 (a slow network that gives up)

Not a real API: the app only calls /v1/meta before it knows there's no saved
login, which is all the splash ever waits for.
"""

import json
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MODE = {"m": "fast"}
META = {"positions": [], "regions": [], "drills": {}}


class H(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa: N802 (http.server's name)
        if self.path.startswith("/mode/"):
            MODE["m"] = self.path.split("/")[-1]
            return self._send(200, {"mode": MODE["m"]})
        if MODE["m"] == "slow":
            time.sleep(9)
            return self._send(503, {"detail": "slow network"})
        return self._send(200, META)

    def _send(self, code, body):
        b = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), H).serve_forever()
