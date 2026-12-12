#!/usr/bin/env python3
"""The crowd's two sounds (playground/sounds/cheer.ogg, ooh.ogg), cut from recordings of real
football crowds. Whose they are and on what terms: playground/sounds/CREDITS.md.

    python3 -m venv /tmp/sounds && /tmp/sounds/bin/pip install numpy soundfile
    /tmp/sounds/bin/python tools/crowd_sounds.py

It fetches the recordings (freesound.org's own public previews, 192 kbit/s) into out/sounds/,
once. To have another moment of one, or another length, change the numbers below and run it.
"""
import pathlib
import urllib.request

import numpy as np
import soundfile as sf

REPO = pathlib.Path(__file__).resolve().parent.parent
RAW = REPO / "out" / "sounds"
OUT = REPO / "playground" / "sounds"
GOAL = "https://cdn.freesound.org/previews/528/528799_11431915-hq.ogg"
NEAR = "https://cdn.freesound.org/previews/237/237684_2378802-hq.ogg"
QUALITY = 0.6  # soundfile's compression_level for Vorbis: 0 the biggest file, 1 the smallest


def fetch(url):
    path = RAW / url.rsplit("/", 1)[1]
    if not path.exists():
        RAW.mkdir(parents=True, exist_ok=True)
        ask = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        path.write_bytes(urllib.request.urlopen(ask).read())
    x, rate = sf.read(path, always_2d=True)
    return x, rate


def cut(x, rate, a, b):
    return x[int(a * rate) : int(b * rate)].copy()


def fade(x, rate, into, out):
    """Up from nothing over `into` s, and away to nothing over the last `out` s."""
    n, m = int(into * rate), int(out * rate)
    x[:n] *= np.linspace(0, 1, n)[:, None] ** 2
    x[-m:] *= np.cos(np.linspace(0, np.pi / 2, m))[:, None] ** 2
    return x


def join(x, y, rate, over):
    """y after x, the one going into the other over `over` s (as loud all through)."""
    n = int(over * rate)
    u = np.linspace(0, np.pi / 2, n)[:, None]
    return np.concatenate([x[:-n], x[-n:] * np.cos(u) + y[:n] * np.sin(u), y[n:]])


def write(name, x, rate, loud):
    """Its loudest half second at `loud` dB, the peaks over that rounded off, not cut off."""
    n = rate // 2
    most = max(np.sqrt((x[i : i + n] ** 2).mean()) for i in range(0, len(x) - n, n // 4))
    x = x * 10 ** (loud / 20) / most
    x = np.where(np.abs(x) < 0.6, x, np.sign(x) * (0.6 + 0.35 * np.tanh((np.abs(x) - 0.6) / 0.35)))
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / name
    with sf.SoundFile(path, "w", rate, x.shape[1], format="OGG", subtype="VORBIS", compression_level=QUALITY) as f:
        for i in range(0, len(x), 4096):  # (a long write in one goes wrong in some libsndfiles)
            f.write(x[i : i + 4096])
    print(f"{name}: {len(x) / rate:.1f} s, {path.stat().st_size // 1024} KB, peak {np.abs(x).max():.2f}")


# the cheer: the goal goes in 4.1 s into it and the ground goes up; 8 s of it, dying away over the
# second half
goal, rate = fetch(GOAL)
write("cheer.ogg", fade(cut(goal, rate, 4.02, 12.2), rate, 0.03, 4.5), rate, -11)

# the oooh: the second of the three in the recording comes up the quickest, and a fourth begins
# before it has died away; so it goes into the end of the first, which does
near, rate = fetch(NEAR)
ooh = join(cut(near, rate, 5.2, 6.75), cut(near, rate, 3.25, 4.9), rate, 0.35)
write("ooh.ogg", fade(ooh, rate, 0.08, 1.2), rate, -13)
