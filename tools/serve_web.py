#!/usr/bin/env python3
"""Serve a folder to the local network, telling browsers never to keep a copy of it.

    tools/serve_web.py PORT FOLDER

python -m http.server sends no caching rules, and a browser may then go on showing a
page it has for the best part of an hour without asking for it again. Every answer
from this one says no-store, so the plain address always gives what is in the folder.
"""

import functools
import http.server
import sys


class Handler(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        # (never "you have it already": the whole file, every time)
        del self.headers["If-Modified-Since"]
        del self.headers["If-None-Match"]
        return super().send_head()

    def end_headers(self):
        self.send_header("Cache-Control", "no-store, max-age=0")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        super().end_headers()


def main():
    port, folder = int(sys.argv[1]), sys.argv[2]
    handler = functools.partial(Handler, directory=folder)
    with http.server.ThreadingHTTPServer(("", port), handler) as server:
        server.serve_forever()


if __name__ == "__main__":
    main()
