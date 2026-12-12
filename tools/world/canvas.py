"""
The painting kit: a level is a 2048 x 2048 array of colour numbers, painted with hard edges.

Shapes are filled through Pillow's ImageDraw in mode "L", which never smooths an edge, and
everything else is numpy: masks, patterns, ordered dither, speckle. No blur, no gradient,
no anti-aliasing anywhere. Speckle comes from a hash of the pixel (and a seed), so it is the
same every run; patterns that cover big areas repeat on a short period, which keeps the PNGs
small.

Coordinates: shapes come in pitch-axes metres (u right, v up) and are turned into the
level's continuous pixel coordinates (geo.uv_to_px). Pillow takes integer coordinates as
pixel centres, so half a pixel comes off before drawing.
"""
import math

import numpy as np
from PIL import Image, ImageDraw

from geo import HALF, SIZE
from palette import SHADE

BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], dtype=np.float32) / 16 + 1 / 32
BAYER8 = np.zeros((8, 8), dtype=np.float32)
for _y in range(8):
    for _x in range(8):
        _v, _xx, _yy = 0, _x ^ _y, _y
        for _bit in range(3):
            _v = (_v << 2) | (((_xx >> (2 - _bit)) & 1) << 1) | ((_yy >> (2 - _bit)) & 1)
        BAYER8[_y, _x] = _v
BAYER8 = (BAYER8 + 0.5) / 64


def hash2(x, y, seed=0):
    """A number in [0, 1) for every integer pixel (x, y): arrays or scalars."""
    m = np.uint64(0xffffffff)
    x = np.asarray(x).astype(np.int64).astype(np.uint64) & m
    y = np.asarray(y).astype(np.int64).astype(np.uint64) & m
    h = (x * np.uint64(374761393) + y * np.uint64(668265263) + np.uint64(seed * 2246822519 & 0xffffffff)) & m
    h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & m
    h = h ^ (h >> np.uint64(16))
    return (h & np.uint64(0xffffff)).astype(np.float32) / np.float32(16777216)


def hash1(n, seed=0):
    """A float in [0, 1) for an integer (an OSM id, a counter)."""
    return float(hash2(np.uint32(n & 0xffffffff), np.uint32((n >> 32) & 0xffffffff), seed))


class Rng:
    """A small seeded random source for placing things (the same every run)."""

    def __init__(self, seed):
        self.r = np.random.default_rng(seed)

    def random(self):
        return float(self.r.random())

    def uniform(self, a, b):
        return float(self.r.uniform(a, b))

    def randint(self, a, b):
        return int(self.r.integers(a, b + 1))

    def choice(self, seq):
        return seq[int(self.r.integers(0, len(seq)))]


class Canvas:
    def __init__(self, mpp, fill=0, size=SIZE):
        self.mpp = mpp
        self.size = size
        self.a = np.full((size, size), fill, dtype=np.uint8)
        yy, xx = np.mgrid[0:size, 0:size]
        self.xx = xx.astype(np.int32)
        self.yy = yy.astype(np.int32)

    # ---- coordinates
    def px(self, pts):
        """(n x 2) metres -> (n x 2) continuous pixels."""
        pts = np.asarray(pts, dtype=np.float64)
        return np.stack([HALF + pts[:, 0] / self.mpp, HALF - pts[:, 1] / self.mpp], axis=1)

    def pt(self, u, v):
        return HALF + u / self.mpp, HALF - v / self.mpp

    def m(self, metres):
        """Metres as pixels at this level."""
        return metres / self.mpp

    # ---- masks
    def new_mask(self):
        return Image.new('L', (self.size, self.size), 0)

    def mask_rings(self, rings, value=1, img=None, evenodd=True):
        """Fill rings (metres) into a mask image (even-odd when there are several)."""
        if img is None:
            img = self.new_mask()
        rings = [self.px(r) - 0.5 for r in rings if len(r) >= 3]
        if not rings:
            return img
        if len(rings) == 1 or not evenodd:
            d = ImageDraw.Draw(img)
            for r in rings:
                d.polygon([tuple(p) for p in r], fill=value)
            return img
        acc = np.zeros((self.size, self.size), dtype=bool)
        for r in rings:
            lo = np.floor(r.min(axis=0)).astype(int) - 1
            hi = np.ceil(r.max(axis=0)).astype(int) + 2
            x0, y0 = max(lo[0], 0), max(lo[1], 0)
            x1, y1 = min(hi[0], self.size), min(hi[1], self.size)
            if x1 <= x0 or y1 <= y0:
                continue
            t = Image.new('L', (x1 - x0, y1 - y0), 0)
            ImageDraw.Draw(t).polygon([(p[0] - x0, p[1] - y0) for p in r], fill=1)
            acc[y0:y1, x0:x1] ^= np.asarray(t, dtype=bool)
        cur = np.asarray(img).copy()
        cur[acc] = value
        return Image.fromarray(cur)

    def mask_lines(self, lines, width_px, img=None, value=1, round_=True):
        """Thick polylines (metres) into a mask image, with round joints and ends."""
        if img is None:
            img = self.new_mask()
        d = ImageDraw.Draw(img)
        w = max(1, int(round(width_px)))
        for ln in lines:
            p = self.px(ln) - 0.5
            pts = [tuple(q) for q in p]
            if len(pts) < 2:
                continue
            d.line(pts, fill=value, width=w)
            if round_ and w >= 3:
                r = w / 2 - 0.25
                for q in pts:
                    d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=value)
        return img

    @staticmethod
    def arr(img):
        return np.asarray(img, dtype=np.uint8) > 0

    # ---- painting
    def fill(self, mask, colour):
        """Paint a colour (a number, or an array of numbers the size of the canvas) where mask."""
        if isinstance(colour, np.ndarray):
            self.a[mask] = colour[mask]
        else:
            self.a[mask] = colour

    def shade(self, mask):
        """Put whatever is under mask into hard shadow."""
        self.a[mask] = SHADE[self.a[mask]]

    def poly(self, rings, colour):
        m = self.arr(self.mask_rings(rings))
        self.fill(m, colour)
        return m

    def line(self, line, width_px, colour):
        m = self.arr(self.mask_lines([line], width_px))
        self.fill(m, colour)
        return m

    def rect_px(self, x, y, w, h, colour):
        x0, y0 = max(int(x), 0), max(int(y), 0)
        x1, y1 = min(int(x + w), self.size), min(int(y + h), self.size)
        if x1 > x0 and y1 > y0:
            self.a[y0:y1, x0:x1] = colour

    def set_px(self, x, y, colour):
        x, y = int(x), int(y)
        if 0 <= x < self.size and 0 <= y < self.size:
            self.a[y, x] = colour

    def get_px(self, x, y):
        x, y = int(x), int(y)
        if 0 <= x < self.size and 0 <= y < self.size:
            return int(self.a[y, x])
        return -1

    def sprite(self, x, y, rows, legend):
        """Small pixel pictures: rows of characters, legend char -> colour ('.' is clear)."""
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch in legend:
                    self.set_px(x + i, y + j, legend[ch])

    # ---- patterns
    def speckle(self, density, seed, period=None):
        """A boolean field: True on about `density` of the pixels. With a period it repeats."""
        if period:
            return hash2(self.xx % period, self.yy % period, seed) < density
        return hash2(self.xx, self.yy, seed) < density

    def dither(self, level, matrix=BAYER4):
        """Ordered dither of a field of values in 0..1: True where the value beats the matrix."""
        n = matrix.shape[0]
        return level > matrix[self.yy % n, self.xx % n]


# ---- grids and distances
def shift(m, dx, dy, fill=False):
    """m moved dx right and dy down."""
    out = np.full_like(m, fill)
    h, w = m.shape
    xs0, xs1 = max(0, -dx), min(w, w - dx)
    ys0, ys1 = max(0, -dy), min(h, h - dy)
    out[ys0 + dy:ys1 + dy, xs0 + dx:xs1 + dx] = m[ys0:ys1, xs0:xs1]
    return out


def dilate(m, r=1, diag=True):
    out = m.copy()
    for _ in range(r):
        cur = out.copy()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            out |= shift(cur, dx, dy)
        if diag:
            for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
                out |= shift(cur, dx, dy)
    return out


def erode(m, r=1, diag=True):
    return ~dilate(~m, r, diag)


def edge(m, diag=False):
    """Pixels of m with a neighbour outside m."""
    return m & ~erode(m, 1, diag)


def distance(m, cap):
    """Roughly Euclidean distance (pixels) from every pixel to the nearest True of m, up to
    cap (alternating 4- and 8-neighbour steps: an octagon). 0 on m."""
    d = np.full(m.shape, cap, dtype=np.int32)
    d[m] = 0
    cur = m.copy()
    for i in range(1, cap):
        cur = dilate(cur, 1, diag=(i % 2 == 0))
        new = cur & (d == cap)
        if not new.any():
            break
        d[new] = i
    return d


def labels_grow(seed_labels, allowed, steps):
    """Each label spreads into allowed pixels, nearest first (a Voronoi of the seeds), for
    up to `steps` pixels. seed_labels: int32, 0 where no seed."""
    lab = seed_labels.copy()
    for i in range(steps):
        free = (lab == 0) & allowed
        if not free.any():
            break
        grew = False
        order = ((1, 0), (-1, 0), (0, 1), (0, -1)) if i % 2 == 0 else ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1))
        for dx, dy in order:
            s = shift(lab, dx, dy, 0)
            take = free & (s > 0) & (lab == 0)
            if take.any():
                lab[take] = s[take]
                grew = True
        if not grew:
            break
    return lab


def components(free):
    """Label 4-connected regions of True pixels. Returns int32 labels (0 for False) and the
    count. Runs of each row are joined to the runs they touch in the row above."""
    h, w = free.shape
    parent = [0]

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    runs_prev = []
    all_runs = []
    for y in range(h):
        row = free[y]
        d = np.diff(np.concatenate([[0], row.astype(np.int8), [0]]))
        starts = np.flatnonzero(d == 1)
        ends = np.flatnonzero(d == -1)
        runs = []
        j = 0
        for s, e in zip(starts.tolist(), ends.tolist()):
            lab = len(parent)
            parent.append(lab)
            while j < len(runs_prev) and runs_prev[j][1] <= s:
                j += 1
            k = j
            while k < len(runs_prev) and runs_prev[k][0] < e:
                a, b = find(lab), find(runs_prev[k][2])
                if a != b:
                    parent[max(a, b)] = min(a, b)
                k += 1
            runs.append((s, e, lab))
        all_runs.append(runs)
        runs_prev = runs
    out = np.zeros((h, w), dtype=np.int32)
    remap = {}
    for y, runs in enumerate(all_runs):
        for s, e, lab in runs:
            r = find(lab)
            if r not in remap:
                remap[r] = len(remap) + 1
            out[y, s:e] = remap[r]
    return out, len(remap)


def chaikin(pts, n=2):
    pts = np.asarray(pts, dtype=np.float64)
    for _ in range(n):
        if len(pts) < 3:
            return pts
        q = 0.75 * pts[:-1] + 0.25 * pts[1:]
        r = 0.25 * pts[:-1] + 0.75 * pts[1:]
        mid = np.empty((2 * len(q), 2))
        mid[0::2] = q
        mid[1::2] = r
        pts = np.vstack([pts[:1], mid, pts[-1:]])
    return pts


def resample(pts, step):
    """Points every `step` metres along a polyline, and the unit direction at each."""
    pts = np.asarray(pts, dtype=np.float64)
    seg = np.diff(pts, axis=0)
    ln = np.hypot(seg[:, 0], seg[:, 1])
    total = ln.sum()
    if total < 1e-6:
        return np.zeros((0, 2)), np.zeros((0, 2))
    cum = np.concatenate([[0], np.cumsum(ln)])
    s = np.arange(step / 2, total, step)
    i = np.clip(np.searchsorted(cum, s, side='right') - 1, 0, len(seg) - 1)
    t = (s - cum[i]) / np.maximum(ln[i], 1e-9)
    p = pts[i] + seg[i] * t[:, None]
    d = seg[i] / np.maximum(ln[i], 1e-9)[:, None]
    return p, d


def length(pts):
    pts = np.asarray(pts)
    return float(np.hypot(*np.diff(pts, axis=0).T).sum()) if len(pts) > 1 else 0.0


def area(ring):
    r = np.asarray(ring)
    x, y = r[:, 0], r[:, 1]
    return 0.5 * float(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)))


def simplify(pts, tol):
    """Douglas-Peucker."""
    pts = np.asarray(pts, dtype=np.float64)
    if len(pts) < 3:
        return pts
    keep = np.zeros(len(pts), dtype=bool)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        a, b = stack.pop()
        if b <= a + 1:
            continue
        p, q = pts[a], pts[b]
        d = q - p
        n = math.hypot(*d)
        seg = pts[a + 1:b]
        if n < 1e-12:
            dist = np.hypot(*(seg - p).T)
        else:
            dist = np.abs(d[0] * (seg[:, 1] - p[1]) - d[1] * (seg[:, 0] - p[0])) / n
        k = int(np.argmax(dist))
        if dist[k] > tol:
            keep[a + 1 + k] = True
            stack.append((a, a + 1 + k))
            stack.append((a + 1 + k, b))
    return pts[keep]


def clip_line_to_box(pts, half):
    """Pieces of a polyline inside |u|, |v| <= half (cut at segment ends: good enough for
    life's paths, whose points are close together)."""
    pts = np.asarray(pts)
    inside = (np.abs(pts[:, 0]) <= half) & (np.abs(pts[:, 1]) <= half)
    pieces, cur = [], []
    for i, ok in enumerate(inside):
        if ok:
            if not cur and i > 0:
                cur.append(_cut(pts[i - 1], pts[i], half))
            cur.append(pts[i])
        elif cur:
            cur.append(_cut(pts[i], pts[i - 1], half))
            pieces.append(np.array(cur))
            cur = []
    if cur:
        pieces.append(np.array(cur))
    return [p for p in pieces if len(p) >= 2]


def _cut(outside, inside, half):
    """The point where the segment from inside to outside leaves the box."""
    t = 1.0
    d = outside - inside
    for k in range(2):
        if abs(d[k]) > 1e-12:
            for lim in (-half, half):
                tt = (lim - inside[k]) / d[k]
                if 0 <= tt < t:
                    p = inside + d * tt
                    if abs(p[1 - k]) <= half + 1e-6:
                        t = tt
    return inside + d * t
