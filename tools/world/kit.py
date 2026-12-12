"""
Small things painted pixel by pixel: roofs, trees, cars, people, and the stamps for the
little stories. The light comes from the upper left, so every lit slope faces it and every
shadow falls down and to the right, the same length for the same height.
"""
import math

import numpy as np
from PIL import Image, ImageDraw

from canvas import hash1, hash2
from palette import C, SHADE

LIGHT = np.array([-1.0, -1.0]) / math.sqrt(2)  # in pixels (x right, y down): towards the upper left


def local_mask(cv, rings, pad=0):
    """A shape's pixels in its own bounding box: (bool array, x0, y0), or None off the canvas."""
    rp = [cv.px(r) - 0.5 for r in rings if len(r) >= 3]
    if not rp:
        return None
    lo = np.floor(np.min([r.min(axis=0) for r in rp], axis=0)).astype(int) - 1 - pad
    hi = np.ceil(np.max([r.max(axis=0) for r in rp], axis=0)).astype(int) + 2 + pad
    x0, y0 = max(lo[0], 0), max(lo[1], 0)
    x1, y1 = min(hi[0], cv.size), min(hi[1], cv.size)
    if x1 <= x0 or y1 <= y0:
        return None
    acc = np.zeros((y1 - y0, x1 - x0), dtype=bool)
    for r in rp:
        t = Image.new('L', (x1 - x0, y1 - y0), 0)
        ImageDraw.Draw(t).polygon([(p[0] - x0, p[1] - y0) for p in r], fill=1)
        acc ^= np.asarray(t, dtype=bool)
    if not acc.any():
        return None
    return acc, x0, y0


def put(cv, m, x0, y0, colour):
    """Paint a local mask (or where a local colour array is non-zero) onto the canvas."""
    h, w = m.shape
    sub = cv.a[y0:y0 + h, x0:x0 + w]
    if isinstance(colour, np.ndarray):
        sub[m] = colour[m]
    else:
        sub[m] = colour


# ------------------------------------------------------------------ roofs
def roof_style(b):
    """(lit, dark) colours of a roof."""
    k = b.kind
    if k == 'church':
        return C('stone'), C('stone_dark')
    if k == 'shed':
        return C('wood'), C('wood_dark')
    if k == 'greenhouse':
        return C('glass'), C('white')
    if k == 'canopy':
        return C('flat_light'), C('flat')
    if k in ('flat', 'stadium'):
        h = hash1(b.id, 3)
        bt = b.tags.get('building', '')
        if bt in ('industrial', 'warehouse', 'factory', 'manufacture') or h < 0.25:
            return C('flat_light'), C('flat')
        return C('flat'), C('flat_dark')
    seed = b.block['id'] if b.block else b.id
    h = hash1(seed, 7)
    if b.tags.get('building') in ('apartments', 'school', 'office'):
        return (C('slate'), C('slate_dark')) if h < 0.6 else (C('tile_brown'), C('tile_brown_dark'))
    if h < 0.5:
        return C('tile'), C('tile_dark')
    if h < 0.84:
        return C('slate'), C('slate_dark')
    return C('tile_brown'), C('tile_brown_dark')


def paint_roof(cv, b, detail):
    lm = local_mask(cv, b.rings)
    if lm is None:
        return None
    m, x0, y0 = lm
    lit, dark = roof_style(b)
    h, w = m.shape
    yy, xx = np.mgrid[0:h, 0:w]
    px = xx + x0 + 0.5
    py = yy + y0 + 0.5
    kind = b.kind
    out = np.zeros(m.shape, dtype=np.uint8)
    if kind in ('gabled', 'shed') or (kind == 'hipped' and m.sum() < 12):
        a = b.block['axis'] if b.block and b.block['n'] > 1 else b.axis
        cx, cy = cv.pt(*b.centre)
        n = np.array([math.sin(a), math.cos(a)])  # normal of the ridge, in pixels
        s = (px - cx) * n[0] + (py - cy) * n[1]
        lit_side = (s * float(np.dot(n, LIGHT))) > 0
        if abs(float(np.dot(n, LIGHT))) < 0.08:
            lit_side = s < 0
        out = np.where(lit_side, lit, dark).astype(np.uint8)
        if detail and kind == 'gabled' and m.sum() > 30:
            _chimney(cv, b, m, x0, y0, s, px, py, a, out)
            _skylight(b, m, s, out, lit_side)
    elif kind in ('hipped', 'church'):
        ring = cv.px(b.rings[0])
        if len(ring) > 64:
            ring = ring[:: int(math.ceil(len(ring) / 64))]
        p = np.stack([px[m], py[m]], axis=1)
        best = np.full(len(p), np.inf)
        tone = np.zeros(len(p), dtype=bool)
        sgn = 1.0 if _ccw_px(ring) else -1.0
        for i in range(len(ring) - 1):
            a0, a1 = ring[i], ring[i + 1]
            d = a1 - a0
            L = math.hypot(*d)
            if L < 1e-6:
                continue
            t = np.clip(((p - a0) @ d) / (L * L), 0, 1)
            q = a0 + t[:, None] * d
            dist = np.hypot(*(p - q).T)
            # outward normal of the edge
            nrm = np.array([d[1], -d[0]]) / L * sgn
            better = dist < best
            best = np.where(better, dist, best)
            tone = np.where(better, float(np.dot(nrm, LIGHT)) >= -0.05, tone)
        vals = np.where(tone, lit, dark).astype(np.uint8)
        out[m] = vals
    elif kind == 'greenhouse':
        # glazing in bays: glass, and a white bar every few pixels along the house
        a = b.axis
        d = np.array([math.cos(a), -math.sin(a)])
        along = px * d[0] + py * d[1]
        out[:] = np.where(np.floor(along).astype(int) % 3 == 0, C('white'), C('glass'))
    else:
        out[:] = lit
        if detail:
            _flat_detail(cv, b, m, out, lit, dark, px, py)
    if kind in ('flat', 'stadium', 'canopy'):
        # the parapet: lit along the upper left edges, shaded along the lower right
        up = np.zeros_like(m)
        up[1:, :] = m[:-1, :]
        left = np.zeros_like(m)
        left[:, 1:] = m[:, :-1]
        down = np.zeros_like(m)
        down[:-1, :] = m[1:, :]
        right = np.zeros_like(m)
        right[:, :-1] = m[:, 1:]
        if m.sum() > 40:
            out = np.where(m & (~up | ~left), C('flat_light') if lit != C('flat_light') else C('white'), out)
            out = np.where(m & (~down | ~right), dark, out)
    put(cv, m, x0, y0, out)
    return m, x0, y0


def _ccw_px(ring):
    """Is a ring in pixel coordinates (y down) clockwise on the screen (counter-clockwise in
    the ground's own axes)?"""
    x, y = ring[:, 0], ring[:, 1]
    return (np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1))) < 0


def _chimney(cv, b, m, x0, y0, s, px, py, a, out):
    """A stack on the ridge at one end of the house: brick and its pot."""
    ridge = m & (np.abs(s) < 0.75)
    if not ridge.any():
        return
    d = np.array([math.cos(a), -math.sin(a)])
    along = px * d[0] + py * d[1]
    vals = np.where(ridge, along, np.inf)
    j, i = np.unravel_index(np.argmin(vals), vals.shape)
    end = 1
    if end:
        vals = np.where(ridge, along, -np.inf)
        j, i = np.unravel_index(np.argmax(vals), vals.shape)
    # step one pixel in from the end along the ridge
    i2, j2 = int(round(i - d[0] * (1 if end else -1))), int(round(j - d[1] * (1 if end else -1)))
    if 0 <= j2 < m.shape[0] and 0 <= i2 < m.shape[1] and m[j2, i2]:
        i, j = i2, j2
    # the stack: brick, its pot dark at the top, its shadow on the slope below it
    out[j, i] = C('brick')
    if j - 1 >= 0 and m[j - 1, i]:
        out[j - 1, i] = C('black') if hash1(b.id, 12) < 0.7 else C('brick')
    if j + 1 < m.shape[0] and i + 1 < m.shape[1] and m[j + 1, i + 1]:
        out[j + 1, i + 1] = SHADE[out[j + 1, i + 1]]


def _skylight(b, m, s, out, lit_side):
    h = hash1(b.id, 13)
    if h > 0.16:
        return
    cand = np.argwhere(m & (np.abs(s) > 1.5) & (np.abs(s) < 3.5))
    if len(cand) == 0:
        return
    j, i = cand[int(hash1(b.id, 14) * len(cand))]
    if h < 0.05 and len(cand) > 6:
        # solar panels: a dark block of glass with lines
        for dj in range(2):
            for di in range(3):
                jj, ii = j + dj, i + di
                if 0 <= jj < m.shape[0] and 0 <= ii < m.shape[1] and m[jj, ii] and abs(s[jj, ii]) > 1:
                    out[jj, ii] = C('black') if (di + dj) % 2 else C('slate_dark')
    else:
        out[j, i] = C('glass')


def _flat_detail(cv, b, m, out, lit, dark, px, py):
    """Vents and plant on a flat roof; rows of roof lights on a shed."""
    n = int(m.sum())
    if n < 60:
        return
    inner = m.copy()
    for _ in range(3):
        inner[1:, :] &= inner[:-1, :]
        inner[:-1, :] &= inner[1:, :]
        inner[:, 1:] &= inner[:, :-1]
        inner[:, :-1] &= inner[:, 1:]
    bt = b.tags.get('building', '')
    a = b.axis
    d = np.array([math.cos(a), -math.sin(a)])
    along = px * d[0] + py * d[1]
    if bt in ('industrial', 'warehouse', 'factory', 'manufacture', 'retail', 'supermarket') and n > 400:
        # roof lights in bands across the shed
        band = (np.floor(along / 2.0).astype(int) % 7) == 0
        out[inner & band] = C('glass')
    # plant: little boxes with a lit top and a dark side
    cells = np.argwhere(inner)
    if len(cells) == 0:
        return
    k = max(1, n // 180)
    for q in range(min(k, 24)):
        j, i = cells[int(hash1(b.id * 31 + q, 15) * len(cells))]
        for dj in range(2):
            for di in range(2):
                jj, ii = j + dj, i + di
                if jj < m.shape[0] and ii < m.shape[1] and inner[jj, ii]:
                    out[jj, ii] = C('flat_light') if dj == 0 and di == 0 else C('silver')
        if j + 2 < m.shape[0] and i + 2 < m.shape[1] and inner[j + 2, i + 2]:
            out[j + 2, i + 1:i + 3] = dark


# ------------------------------------------------------------------ trees
_TREE_CACHE = {}


def tree_sprite(r, variant):
    """A round crown of radius r pixels: 0 clear, 1 dark rim, 2 crown, 3 lit."""
    key = (round(r * 2) / 2, variant)
    if key in _TREE_CACHE:
        return _TREE_CACHE[key]
    r = key[0]
    n = int(math.ceil(r)) + 1
    yy, xx = np.mgrid[-n:n + 1, -n:n + 1]
    cx = cy = 0.0 if (2 * n + 1) % 2 else 0.5
    ang = np.arctan2(yy, xx)
    lump = 1 + 0.12 * np.sin(ang * 5 + variant * 1.7) + 0.06 * np.sin(ang * 3 + variant)
    d = np.hypot(xx + 0.0, yy + 0.0) / max(r, 0.5)
    crown = d <= lump * (1.0 if r > 1 else 1.2)
    s = np.zeros(xx.shape, dtype=np.uint8)
    s[crown] = 2
    if r >= 1.5:
        # the dark crescent on the lower right
        dd = np.hypot(xx + r * 0.32, yy + r * 0.32) / max(r, 0.5)
        s[crown & (dd > 1.0 * lump)] = 1
    if r >= 2.0:
        dl = np.hypot(xx + r * 0.3, yy + r * 0.35) / max(r, 0.5)
        lit = crown & (dl < 0.5) & (hash2(xx + 50, yy + 50, variant) < 0.8)
        s[lit] = 3
    elif r >= 1.0:
        s[n - 1, n - 1] = 3 if crown[n - 1, n - 1] else s[n - 1, n - 1]
    _TREE_CACHE[key] = s
    return s


TREE_TONES = {
    0: (C('tree_dark'), C('tree'), C('tree_light')),
    1: (C('shadow'), C('tree_dark'), C('tree')),       # yews, conifers
    2: (C('tree'), C('tree_light'), C('rough')),        # willows, birches
}


class Trees:
    """Trees collected first, then painted at once: every shadow, then every crown."""

    def __init__(self, cv):
        self.cv = cv
        self.items = []

    def add(self, x, y, r, kind=0, variant=None):
        if variant is None:
            variant = int(hash2(int(x * 7), int(y * 7), 9) * 4)
        self.items.append((x, y, r, kind, variant))

    def paint(self, shadow_scale=0.6, blocked=None):
        cv = self.cv
        sh = np.zeros(cv.a.shape, dtype=bool)
        crowns = []
        for x, y, r, kind, variant in self.items:
            s = tree_sprite(r, variant)
            n = s.shape[0] // 2
            xi, yi = int(math.floor(x)), int(math.floor(y))
            if blocked is not None and 0 <= xi < cv.size and 0 <= yi < cv.size and blocked[yi, xi]:
                continue
            o = max(1, int(round(r * shadow_scale)))
            _stamp_bool(sh, s > 0, xi - n + o, yi - n + o)
            crowns.append((xi - n, yi - n, s, kind))
        cv.shade(sh & ~_crowns_mask(cv, crowns))
        for x0, y0, s, kind in crowns:
            tones = TREE_TONES[kind]
            for v in (1, 2, 3):
                _stamp_val(cv.a, s == v, x0, y0, tones[v - 1])


def _crowns_mask(cv, crowns):
    m = np.zeros(cv.a.shape, dtype=bool)
    for x0, y0, s, kind in crowns:
        _stamp_bool(m, s > 0, x0, y0)
    return m


def _stamp_bool(dst, src, x0, y0):
    h, w = src.shape
    H, W = dst.shape
    sx0, sy0 = max(0, -x0), max(0, -y0)
    sx1, sy1 = min(w, W - x0), min(h, H - y0)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    dst[y0 + sy0:y0 + sy1, x0 + sx0:x0 + sx1] |= src[sy0:sy1, sx0:sx1]


def _stamp_val(dst, src, x0, y0, val):
    h, w = src.shape
    H, W = dst.shape
    sx0, sy0 = max(0, -x0), max(0, -y0)
    sx1, sy1 = min(w, W - x0), min(h, H - y0)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    sub = dst[y0 + sy0:y0 + sy1, x0 + sx0:x0 + sx1]
    sub[src[sy0:sy1, sx0:sx1]] = val


# ------------------------------------------------------------------ vehicles and people
CAR_PAINT = ['red', 'blue', 'white', 'black', 'silver', 'silver', 'white', 'yellow', 'teal', 'orange', 'black', 'red']


def oriented_box(cv, cx, cy, ang, length, width):
    """Pixels of a box centred at (cx, cy) pixels, its length along ang (radians, pixel
    coordinates): (xs, ys, along in -0.5..0.5, across in -0.5..0.5)."""
    r = int(math.ceil(max(length, width) / 2)) + 1
    xs, ys = np.meshgrid(np.arange(int(cx) - r, int(cx) + r + 1), np.arange(int(cy) - r, int(cy) + r + 1))
    dx, dy = xs + 0.5 - cx, ys + 0.5 - cy
    ca, sa = math.cos(ang), math.sin(ang)
    al = (dx * ca + dy * sa) / length
    ac = (-dx * sa + dy * ca) / width
    ok = (np.abs(al) <= 0.5) & (np.abs(ac) <= 0.5)
    return xs[ok], ys[ok], al[ok], ac[ok]


CAR_0 = ['bkbbkbb', 'bkbbkbb', 'bkbbkbb']                    # facing right: rear window, roof, windscreen, bonnet
CAR_45 = ['bb...', 'bkb..', '.bbb.', '..kbb', '...bb']       # facing down and right
CAR_SMALL_0 = ['bbk', 'bbk']                                  # the town level: three pixels by two
CAR_SMALL_45 = ['bb.', 'bk.', '..b']


def _car_rows(ang, small):
    k = int(round(ang / (math.pi / 4))) % 8
    base = (CAR_SMALL_45 if small else CAR_45) if k % 2 else (CAR_SMALL_0 if small else CAR_0)
    a = np.array([list(r) for r in base])
    return np.rot90(a, -(k // 2))


def car(cv, cx, cy, ang, colour, length=7.0, width=3.0, kind='car', shadow=True):
    """A car seen from above: body, windscreen, roof, rear window; its shadow down-right.
    Cars are hand-drawn pixels in eight directions (no smoothing, no ragged rotation);
    coaches and buses are boxes along their own angle."""
    if kind == 'car':
        a = _car_rows(ang, length < 5)
        h, w = a.shape
        x0, y0 = int(round(cx - w / 2)), int(round(cy - h / 2))
        on = a != '.'
        if shadow:
            sh = np.zeros((h + 1, w + 1), dtype=bool)
            sh[1:, 1:] = on
            sh[:h, :w] &= ~on
            for j, i in zip(*np.nonzero(sh)):
                c = cv.get_px(x0 + i, y0 + j)
                if c > 0:
                    cv.set_px(x0 + i, y0 + j, int(SHADE[c]))
        for j, i in zip(*np.nonzero(on)):
            cv.set_px(x0 + i, y0 + j, C(colour) if a[j, i] == 'b' else C('black'))
        return
    xs, ys, al, ac = oriented_box(cv, cx, cy, ang, length, width)
    if len(xs) == 0:
        return
    if shadow:
        for x, y in zip(xs + 1, ys + 1):
            c = cv.get_px(x, y)
            if c > 0:
                cv.set_px(x, y, int(SHADE[c]))
    body = C(colour)
    for x, y, a, c in zip(xs, ys, al, ac):
        col = body
        if kind == 'car':
            if 0.12 < a <= 0.3:
                col = C('black')
            elif -0.36 <= a < -0.22:
                col = C('black')
        elif kind == 'bus':
            # a coach's roof: its colour, a white stripe down the middle, the windscreen in front
            if a > 0.44:
                col = C('black')
            elif abs(c) < 0.2 and -0.4 < a < 0.35:
                col = C('white')
        elif kind == 'van':
            if 0.3 < a <= 0.42:
                col = C('black')
        cv.set_px(x, y, col)


def person(cv, x, y, shirt, hair=None):
    """One person from above at the streets level: a head and the shoulders below it."""
    cv.set_px(x, y + 1, C(shirt) if isinstance(shirt, str) else shirt)
    cv.set_px(x, y, C(hair) if hair else C('skin'))
