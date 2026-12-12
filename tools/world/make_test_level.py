#!/usr/bin/env python3
"""A made-up place for the world beyond the stadium: playground/world/places/_test/.

    /path/to/.venv/bin/python tools/world/make_test_level.py

It is written to the same contract as a real place (tools/world/build_world.py writes
those): eight levels L1.png .. L8.png, each 2048 x 2048, one byte a pixel, its grey value
a colour number that palette.png (256 x 1) turns into a colour, 0 being nothing (space);
place.json, which says how big each level's pixels are in real metres and what to call it;
and life.json, the moving things (nothing moves in this one).

The pictures are not of anywhere. They are made so that a mistake in fetching, placing,
turning or fading a level shows at a glance in a still:
  - each level is a chequer of its own two colours (L1 greens, L2 blues, L3 browns ...),
    with a grid line every 128 pixels, so where one level gives way to the next is plain;
  - an arrow points to the picture's top row (the far end of the pitch), with a flag off its
    right, and a mark fills the top-left corner: a level turned or mirrored shows it;
  - its number, as that many small squares, in the top-right corner;
  - rings round the middle at real distances (50 m, 100 m, 200 m, 500 m, 1 km ... 5000 km),
    the same in every level that holds them, so two levels drawn together line up or not;
  - the outline of exactly where the next finer level sits (its middle quarter);
  - in L1 and L2 the forecourt (place.json's footprint) paved, and in L2 to L4 a small
    painted stadium (its icon), as a real place has them; in L8 the globe, and nothing
    (0) round it.
Flat patterns, so each file is small.
"""

import json
import os

import numpy as np
from PIL import Image

N = 2048
LEVELS = 8
MPP1 = 0.6  # real metres a pixel in L1; each level is 4 times the one before
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "playground", "world", "places", "_test")

# colour numbers: level i's chequer is 10 * i + 1 and 10 * i + 2, its grid 10 * i + 3;
# shared by every level, 1 to 9
RING, OUTLINE, ARROW, FLAG, MARK, NUMBER, PAVED, PITCH, LINE = 1, 2, 3, 4, 5, 6, 7, 8, 9
SHARED = {
    RING: (250, 250, 250), OUTLINE: (255, 40, 200), ARROW: (240, 60, 40), FLAG: (250, 220, 40),
    MARK: (40, 200, 240), NUMBER: (20, 20, 20), PAVED: (150, 146, 138), PITCH: (70, 150, 60), LINE: (235, 235, 235),
}
PAIRS = [
    ((88, 120, 70), (112, 146, 90)),    # L1 greens
    ((70, 90, 130), (96, 118, 160)),    # L2 blues
    ((130, 100, 70), (156, 124, 92)),   # L3 browns
    ((110, 80, 130), (136, 104, 156)),  # L4 purples
    ((60, 120, 120), (84, 146, 146)),   # L5 teals
    ((130, 130, 70), (156, 156, 92)),   # L6 olives
    ((130, 70, 80), (156, 92, 104)),    # L7 reds
    ((90, 100, 110), (116, 126, 136)),  # L8 greys
]
RINGS_M = [50, 100, 200, 500, 1e3, 2e3, 5e3, 1e4, 2e4, 5e4, 1e5, 2e5, 5e5, 1e6, 2e6, 5e6]
FOOTPRINT = {"u": [-78, 78], "v": [-108, 92]}
ICON = {"u": [-70, 70], "v": [-90, 90]}
GLOBE_M = 12742e3
CAPTIONS = ["TEST: STREETS", "TEST: TOWN", "TEST: CITY", "TEST: COUNTY", "TEST: REGION", "TEST: COUNTRY", "TEST: CONTINENT", "TEST: EARTH"]


def level(i):
    """Level i (1 to 8) as colour numbers."""
    mpp = MPP1 * 4 ** (i - 1)
    half = N / 2 * mpp
    row, col = np.mgrid[0:N, 0:N]
    # real metres on the pitch's axes at each pixel's middle: u to the right, v up (the far end)
    u = (col + 0.5 - N / 2) * mpp
    v = (N / 2 - row - 0.5) * mpp
    a, b = 10 * i + 1, 10 * i + 2
    img = np.where(((col // 64) + (row // 64)) % 2 == 0, a, b).astype(np.uint8)
    grid = (col % 128 == 0) | (row % 128 == 0)
    img[grid] = 10 * i + 3
    r = np.sqrt(u * u + v * v)
    for R in RINGS_M:
        if R >= 4 * mpp and R < half * 1.42:
            img[np.abs(r - R) < 0.75 * mpp] = RING
    # where the next finer level is: its middle quarter, outlined on its own edge pixels
    if i > 1:
        lo, hi = N // 2 - N // 8, N // 2 + N // 8 - 1
        inner = (col >= lo) & (col <= hi) & (row >= lo) & (row <= hi)
        edge = inner & ((col == lo) | (col == hi) | (row == lo) | (row == hi) | (col == lo + 1) | (col == hi - 1) | (row == lo + 1) | (row == hi - 1))
        img[edge] = OUTLINE
    # the arrow to the far end (the top row), in the upper part, clear of the finer level
    cx = N // 2
    shaft = (np.abs(col - cx) <= 20) & (row >= 300) & (row <= 700)
    head = (row >= 120) & (row < 320) & (np.abs(col - cx) <= (row - 120))
    flag = (col > cx + 20) & (col <= cx + 200) & (row >= 420) & (row <= 500)
    img[shaft | head] = ARROW
    img[flag] = FLAG
    # the top-left corner's mark, and the level's number in the top right
    img[(col < 96) & (row < 96)] = MARK
    for n in range(i):
        x0 = N - 80 - n * 56
        img[(col >= x0) & (col < x0 + 40) & (row >= 40) & (row < 80)] = NUMBER
    # the forecourt (L1, L2) and the painted stadium (L2 to L4)
    if i <= 2:
        fp = (u >= FOOTPRINT["u"][0]) & (u <= FOOTPRINT["u"][1]) & (v >= FOOTPRINT["v"][0]) & (v <= FOOTPRINT["v"][1])
        img[fp] = PAVED
    if 2 <= i <= 4:
        ic = (u >= ICON["u"][0]) & (u <= ICON["u"][1]) & (v >= ICON["v"][0]) & (v <= ICON["v"][1])
        img[ic] = LINE
        inside = (np.abs(u) <= 33 + 0.5 * mpp) & (np.abs(v) <= 53.5 + 0.5 * mpp)
        img[ic & inside] = PITCH
    # L8: the globe, and nothing round it
    if i == LEVELS:
        img[r > GLOBE_M / 2] = 0
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    levels = []
    for i in range(1, LEVELS + 1):
        name = "L%d.png" % i
        Image.fromarray(level(i), mode="L").save(os.path.join(OUT, name), optimize=True)
        levels.append({"file": name, "mpp": round(MPP1 * 4 ** (i - 1), 6), "caption": CAPTIONS[i - 1], "credit": "osm" if i <= 4 else "ne"})
    pal = np.zeros((1, 256, 4), np.uint8)
    for n, rgb in SHARED.items():
        pal[0, n] = (*rgb, 255)
    for i, (c1, c2) in enumerate(PAIRS, start=1):
        pal[0, 10 * i + 1] = (*c1, 255)
        pal[0, 10 * i + 2] = (*c2, 255)
        pal[0, 10 * i + 3] = (*(max(0, c - 40) for c in c1), 255)
    Image.fromarray(pal, mode="RGBA").save(os.path.join(OUT, "palette.png"), optimize=True)
    place = {
        "name": "_test", "title": "A made-up place", "lat": 0.0, "lon": 0.0, "bearing": 0.0,
        "pitch": {"length": 107.0, "width": 66.0}, "size": N, "levels": levels, "palette": "palette.png",
        "footprint": FOOTPRINT, "icon": ICON, "land": 11, "life": "life.json",
    }
    with open(os.path.join(OUT, "place.json"), "w") as f:
        json.dump(place, f, indent=1)
        f.write("\n")
    with open(os.path.join(OUT, "life.json"), "w") as f:
        json.dump({"note": "a made-up place: nothing moves here"}, f)
        f.write("\n")
    for name in sorted(os.listdir(OUT)):
        print(name, os.path.getsize(os.path.join(OUT, name)), "bytes")


if __name__ == "__main__":
    main()
