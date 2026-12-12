"""
Pictures for looking at a place (not part of it): each level whole and in crops, how the
game shows it at its closest, how neighbouring levels lie on each other, and the ladder.

    python tools/world/review.py playground/world/places/carrow_road OUT_DIR [--crops L:x,y:name ...]
"""
import argparse
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from palette import to_rgb  # noqa: E402


def load(place, n):
    return np.asarray(Image.open(os.path.join(place, f'L{n}.png')))


def rgb(a):
    return Image.fromarray(to_rgb(a))


def whole(place, out, n):
    img = rgb(load(place, n)).resize((1024, 1024), Image.BOX)
    img.save(os.path.join(out, f'L{n}_whole.png'))


def crop(place, out, n, x, y, name, w=640, h=400, scale=1):
    a = load(place, n)
    x0, y0 = max(0, min(x - w // 2, 2048 - w)), max(0, min(y - h // 2, 2048 - h))
    img = rgb(a[y0:y0 + h, x0:x0 + w])
    if scale > 1:
        img = img.resize((w * scale, h * scale), Image.NEAREST)
    img.save(os.path.join(out, f'L{n}_{name}.png'))


def register(place, out, n):
    """Level n+1's middle quarter blown up 4x beside level n whole, and the two blended."""
    a = rgb(load(place, n)).resize((1024, 1024), Image.BOX)
    b = load(place, n + 1)[768:1280, 768:1280]
    b = rgb(b).resize((2048, 2048), Image.NEAREST).resize((1024, 1024), Image.BOX)
    mix = Image.blend(a, b, 0.5)
    sheet = Image.new('RGB', (3 * 1024 + 20, 1024), (255, 255, 255))
    sheet.paste(b, (0, 0))
    sheet.paste(a, (1034, 0))
    sheet.paste(mix, (2068, 0))
    sheet.save(os.path.join(out, f'register_{n}.png'))


def ladder(place, out):
    sheet = Image.new('RGB', (8 * 256 + 7 * 4, 256), (255, 255, 255))
    for n in range(1, 9):
        sheet.paste(rgb(load(place, n)).resize((256, 256), Image.BOX), ((n - 1) * 260, 0))
    sheet.save(os.path.join(out, 'ladder.png'))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('place')
    ap.add_argument('out')
    ap.add_argument('--levels', default='1,2,3,4,5,6,7,8')
    ap.add_argument('--crop', action='append', default=[], help='L:x,y:name[:scale]')
    ap.add_argument('--no-register', action='store_true')
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    levels = [int(x) for x in a.levels.split(',')]
    for n in levels:
        if os.path.exists(os.path.join(a.place, f'L{n}.png')):
            whole(a.place, a.out, n)
    for c in a.crop:
        parts = c.split(':')
        n = int(parts[0])
        x, y = (int(t) for t in parts[1].split(','))
        scale = int(parts[3]) if len(parts) > 3 else 1
        w, h = (640, 400) if scale == 1 else (640 // scale, 400 // scale)
        crop(a.place, a.out, n, x, y, parts[2], w, h, scale)
    if not a.no_register:
        for n in range(1, 8):
            if n in levels and os.path.exists(os.path.join(a.place, f'L{n + 1}.png')) and os.path.exists(os.path.join(a.place, f'L{n}.png')):
                register(a.place, a.out, n)
    if all(os.path.exists(os.path.join(a.place, f'L{n}.png')) for n in range(1, 9)):
        ladder(a.place, a.out)


if __name__ == '__main__':
    main()
