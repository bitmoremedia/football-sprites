#!/usr/bin/env python3
"""Made-up levels for the world beyond the stadium: playground/world/places/_test/.

    /path/to/.venv/bin/python tools/world/make_test_level.py

Each level is a 2048 x 2048 picture of one byte a pixel, its grey value a colour number
that palette.png (256 x 1) turns into a colour; 0 is nothing. These are only for checking
the chain that fetches a level, makes it a texture and draws it, so they are made to show
at a glance whether texels come out evenly sized and crisp, and which way up a level is:
a chequer of 16-pixel squares in a few colour numbers, a 1-pixel grid every 128, lines a
single pixel wide, speckle over one quarter (so the file is nearer a real level's size), and a big arrow pointing to the picture's top row with a flag on its
right, so that a picture turned or mirrored shows it. L1 and L2 are in different colours,
so where one ends and the other begins can be seen.
"""

import os

import numpy as np
from PIL import Image

N = 2048
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "playground", "world", "places", "_test")

# colour numbers: L1 uses 1 to 6, L2 uses 11 to 16, and both 20 to 23 for lines and the arrow
PALETTE = {
    1: (88, 104, 70), 2: (118, 136, 92), 3: (150, 120, 80), 4: (96, 96, 120), 5: (40, 40, 40), 6: (230, 230, 220),
    11: (70, 80, 110), 12: (100, 112, 150), 13: (120, 90, 110), 14: (80, 120, 120), 15: (30, 30, 50), 16: (210, 210, 240),
    20: (240, 60, 40), 21: (250, 220, 40), 22: (40, 200, 240), 23: (255, 255, 255),
}


def level(base, grid, line):
    """One level: base, base + 1, base + 2 and base + 3 in a chequer, then the marks."""
    y, x = np.mgrid[0:N, 0:N]
    a = (x // 16) % 2
    b = (y // 16) % 2
    big = ((x // 256) + (y // 256)) % 2  # (every 256 the chequer's pair of colours changes)
    img = np.where((a ^ b) == 1, base + 1 + big * 2, base + big * 2).astype(np.uint8)
    img[(x % 128) == 0] = grid
    img[(y % 128) == 0] = grid
    # lines a single pixel wide: two diagonals and a circle about the middle
    img[x == y] = line
    img[x == N - 1 - y] = line
    r = np.sqrt((x - N / 2 + 0.5) ** 2 + (y - N / 2 + 0.5) ** 2)
    img[np.abs(r - 700) < 0.5] = line
    # the arrow: in the top half, its point near the top row, and a flag off its shaft's right
    cx = N // 2
    shaft = (np.abs(x - cx) <= 24) & (y >= 180) & (y <= 860)
    head = (y >= 60) & (y < 300) & (np.abs(x - cx) <= (y - 60))
    flag = (x > cx + 24) & (x <= cx + 260) & (y >= 420) & (y <= 520)
    img[shaft | head] = 20
    img[flag] = 21
    # speckle over the bottom-left quarter, colour numbers at random: a real level is far less
    # regular than a chequer, and its file bigger, so this one is not decoded unfairly fast
    rng = np.random.default_rng(base)
    q = (x < N // 2) & (y >= N // 2) & (img != grid) & (img != line)
    img[q] = (base + rng.integers(0, 4, size=(N, N)))[q].astype(np.uint8)
    # a small mark in the top-left corner, another check that the picture is not turned
    img[(x < 96) & (y < 96)] = 22
    # and one square of nothing near the bottom right, where whatever is beyond shows through
    img[(np.abs(x - 1700) < 60) & (np.abs(y - 1700) < 60)] = 0
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, base, grid, line in (("L1", 1, 5, 6), ("L2", 11, 15, 16)):
        Image.fromarray(level(base, grid, line), mode="L").save(os.path.join(OUT, name + ".png"), optimize=True)
    pal = np.zeros((1, 256, 4), np.uint8)
    for i, (r, g, b) in PALETTE.items():
        pal[0, i] = (r, g, b, 255)
    Image.fromarray(pal, mode="RGBA").save(os.path.join(OUT, "palette.png"), optimize=True)
    for f in ("L1.png", "L2.png", "palette.png"):
        print(f, os.path.getsize(os.path.join(OUT, f)), "bytes")


if __name__ == "__main__":
    main()
