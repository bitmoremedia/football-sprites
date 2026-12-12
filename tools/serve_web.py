#!/usr/bin/env python3
"""Serve a folder to the local network, telling browsers never to keep a copy of it.

    tools/serve_web.py PORT FOLDER                 over http
    tools/serve_web.py PORT FOLDER CERT KEY        over https (tools/https_cert.sh makes them)

python -m http.server sends no caching rules, and a browser may then go on showing a
page it has for the best part of an hour without asking for it again. Every answer
from this one says no-store, so the plain address always gives what is in the folder.

REPLAY NOTES. The page's NOTE button (a replay's, playground/main/main.script) POSTs to
/note: { "text": the comment, "summary": { a few plain facts }, "context": the replay as
text (playground/play/replay.lua's note) }. Each is kept in the checkout's notes/ folder
(not served, and not in git) under a name made here from the time: NAME.md, the comment
and the facts, with the commit and the build it was made on, and NAME.tape.lua, the
replay. tools/replay_note.lua reads them. Nothing in a note is run or trusted here: it is
only written down, and no more than NOTE_MOST bytes of one, NOTES_MOST of them all.

WHAT IT COSTS ON THE DEVICE. With COST on, a match's page POSTs to /perf every few
seconds: { "report": what its frames cost (playground/play/perf.lua), "device": what the
device says it is (with the first) }. Each is added to notes/perf.log as one line of JSON,
with the time, who sent it, the port and the build: no more than PERF_MOST bytes of one,
and nothing more once the log is PERF_LOG_MOST.   tail notes/perf.log

HTTPS. From iOS 27 Safari runs a page that came over plain http without its fast engine,
some thirty times slower (tools/https_cert.sh has the story). Given a certificate and its
key, this serves over https, to devices that have been told to trust the authority that
signed it.
"""

import functools
import http.server
import json
import os
import re
import ssl
import subprocess
import sys
import time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NOTES = os.path.join(REPO, "notes")
NOTE_MOST = 8 * 1024 * 1024
NOTES_MOST = 1024 * 1024 * 1024
PERF_MOST = 8 * 1024
PERF_LOG_MOST = 32 * 1024 * 1024


def plain(value, most):
    """A value from a note as one line of text: nothing but what can be printed."""
    text = value if isinstance(value, str) else json.dumps(value)
    return re.sub(r"[\x00-\x1f\x7f]+", " ", text)[:most]


def git(*args):
    try:
        return subprocess.run(["git", "-C", REPO, *args], capture_output=True, text=True, timeout=10).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def keep_note(body, folder):
    """Write a note down. Returns its name."""
    note = json.loads(body)
    if not isinstance(note, dict):
        raise ValueError("not a note")
    comment = note.get("text")
    context = note.get("context")
    summary = note.get("summary")
    if not isinstance(comment, str) or not isinstance(context, str) or not isinstance(summary, dict):
        raise ValueError("not a note")
    os.makedirs(NOTES, exist_ok=True)
    held = sum(e.stat().st_size for e in os.scandir(NOTES) if e.is_file())
    if held + len(body) > NOTES_MOST:
        raise ValueError("the notes folder is full")
    name = time.strftime("%Y%m%d-%H%M%S")
    n = 1
    while os.path.exists(os.path.join(NOTES, name + ".md")):
        n += 1
        name = time.strftime("%Y%m%d-%H%M%S") + "-%d" % n
    build = ""
    try:
        with open(os.path.join(folder, "build.txt")) as f:
            build = plain(f.read().strip(), 40)
    except OSError:
        pass
    lines = [
        "# Replay note " + name,
        "",
        "- when: " + time.strftime("%Y-%m-%d %H:%M:%S"),
        "- commit: %s%s" % (git("rev-parse", "--short", "HEAD") or "?", " (with changes not committed)" if git("status", "--porcelain") else ""),
        "- build: " + build,
    ]
    for key in sorted(summary):
        lines.append("- %s: %s" % (plain(str(key), 40), plain(summary[key], 200)))
    lines += ["- tape: notes/%s.tape.lua (luajit tools/replay_note.lua notes/%s)" % (name, name), "", "## Comment", ""]
    # (the comment keeps its lines; nothing else of it but what can be printed)
    lines += [plain(line, 2000) for line in comment[:20000].splitlines()] or [""]
    with open(os.path.join(NOTES, name + ".tape.lua"), "w", encoding="utf-8") as f:
        f.write(context)
    with open(os.path.join(NOTES, name + ".md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    return name


def keep_perf(body, folder, who, port):
    """Add a page's report of what its frames cost to the log. Returns the line."""
    sent = json.loads(body)
    if not isinstance(sent, dict) or not isinstance(sent.get("report"), dict):
        raise ValueError("not a report")
    os.makedirs(NOTES, exist_ok=True)
    log = os.path.join(NOTES, "perf.log")
    if os.path.exists(log) and os.path.getsize(log) > PERF_LOG_MOST:
        raise ValueError("the log is full")
    build = ""
    try:
        with open(os.path.join(folder, "build.txt")) as f:
            build = plain(f.read().strip(), 40)
    except OSError:
        pass
    entry = {"when": time.strftime("%Y-%m-%d %H:%M:%S"), "from": who, "port": port, "build": build, "report": sent["report"]}
    if isinstance(sent.get("device"), dict):
        entry["device"] = sent["device"]
    line = json.dumps(entry, sort_keys=True)
    with open(log, "a", encoding="utf-8") as f:
        f.write(line + "\n")
    return line


class Handler(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        # (never "you have it already": the whole file, every time)
        del self.headers["If-Modified-Since"]
        del self.headers["If-None-Match"]
        return super().send_head()

    def do_POST(self):
        where = self.path.split("?")[0].rstrip("/")
        if where == "/perf":
            try:
                size = int(self.headers.get("Content-Length") or 0)
                if size <= 0 or size > PERF_MOST:
                    raise ValueError("too big")
                keep_perf(self.rfile.read(size).decode("utf-8"), self.directory, self.client_address[0], self.server.server_address[1])
            except (ValueError, OSError, UnicodeDecodeError) as why:
                self.send_error(400, plain(str(why), 100))
                return
            self.send_response(204)
            self.end_headers()
            return
        if where != "/note":
            self.send_error(404)
            return
        try:
            size = int(self.headers.get("Content-Length") or 0)
            if size <= 0 or size > NOTE_MOST:
                raise ValueError("too big")
            name = keep_note(self.rfile.read(size).decode("utf-8"), self.directory)
        except (ValueError, OSError, UnicodeDecodeError) as why:
            self.send_error(400, plain(str(why), 100))
            return
        answer = name.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(answer)))
        self.end_headers()
        self.wfile.write(answer)
        print("serve_web.py: a replay note, notes/%s.md" % name, flush=True)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store, max-age=0")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        super().end_headers()


def main():
    port, folder = int(sys.argv[1]), sys.argv[2]
    handler = functools.partial(Handler, directory=folder)
    with http.server.ThreadingHTTPServer(("", port), handler) as server:
        if len(sys.argv) >= 5:
            context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            context.minimum_version = ssl.TLSVersion.TLSv1_2
            context.load_cert_chain(sys.argv[3], sys.argv[4])
            server.socket = context.wrap_socket(server.socket, server_side=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
