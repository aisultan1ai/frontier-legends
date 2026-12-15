"""Local file server for tools/load_studio.luau.

Serves the repo on http://127.0.0.1:34877. GET /__manifest lists every
src/**/*.luau as "path<TAB>bytes", one per line, so the loader can check that
each file arrived whole.

    python3 tools/serve.py              (Mac / Linux, from the repo root)
    py -3 tools/serve.py                (Windows)
    python3 tools/serve.py <root> <port>

Stop it with Ctrl+C when the load is done.
"""
import functools
import http.server
import os
import sys

ROOT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 34877


class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/__manifest":
            lines = []
            src = os.path.join(ROOT, "src")
            for dirpath, _, files in os.walk(src):
                for name in files:
                    if name.endswith(".luau"):
                        full = os.path.join(dirpath, name)
                        rel = os.path.relpath(full, ROOT).replace(os.sep, "/")
                        lines.append(f"{rel}\t{os.path.getsize(full)}")
            body = ("\n".join(sorted(lines)) + "\n").encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        super().do_GET()

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


if __name__ == "__main__":
    print(f"Serving {ROOT} on http://127.0.0.1:{PORT} (manifest at /__manifest)")
    handler = functools.partial(Handler, directory=ROOT)
    http.server.ThreadingHTTPServer(("127.0.0.1", PORT), handler).serve_forever()
