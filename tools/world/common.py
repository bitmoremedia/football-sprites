"""
What the levels share: Natural Earth shapes cut to a level, the coast from OpenStreetMap,
noise that is the same wherever it is looked at from, the sea, towns as clusters of roofs,
and the marker over the ground far out.
"""
import math

import numpy as np

from canvas import Canvas, components, dilate, distance, hash2, shift, BAYER4
from geo import HALF, SIZE
from palette import C


# ------------------------------------------------------------------ Natural Earth shapes
def geom_rings(geom):
    if geom is None:
        return []
    t, c = geom['type'], geom['coordinates']
    if t == 'Polygon':
        return list(c)
    if t == 'MultiPolygon':
        return [r for p in c for r in p]
    return []


def geom_lines(geom):
    if geom is None:
        return []
    t, c = geom['type'], geom['coordinates']
    if t == 'LineString':
        return [c]
    if t == 'MultiLineString':
        return list(c)
    return []


def clip_ring(ring, box):
    """Sutherland-Hodgman: a ring (lon, lat) cut to box (w, s, e, n)."""
    w, s, e, n = box
    pts = [tuple(p[:2]) for p in ring]
    for edge in range(4):
        if not pts:
            break
        out = []
        for i in range(len(pts)):
            a, b = pts[i - 1], pts[i]
            ia, ib = _inside(a, edge, box), _inside(b, edge, box)
            if ib:
                if not ia:
                    out.append(_cross(a, b, edge, box))
                out.append(b)
            elif ia:
                out.append(_cross(a, b, edge, box))
        pts = out
    return pts


def _inside(p, edge, box):
    w, s, e, n = box
    return (p[0] >= w, p[0] <= e, p[1] >= s, p[1] <= n)[edge]


def _cross(a, b, edge, box):
    w, s, e, n = box
    lim = (w, e, s, n)[edge]
    k = 0 if edge < 2 else 1
    t = (lim - a[k]) / (b[k] - a[k])
    p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
    p[k] = lim
    return tuple(p)


def densify(pts, step_deg):
    pts = np.asarray(pts, dtype=np.float64)
    if len(pts) < 2:
        return pts
    out = [pts[0]]
    for a, b in zip(pts[:-1], pts[1:]):
        n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) / step_deg)
        for k in range(1, n + 1):
            out.append(a + (b - a) * k / (n + 1))
        out.append(b)
    return np.array(out)


def level_box(frame, half, margin=1.15):
    """lon/lat box (w, s, e, n) round a level's square."""
    h = half * margin
    t = np.linspace(-h, h, 9)
    us = np.concatenate([t, np.full(9, h), t, np.full(9, -h)])
    vs = np.concatenate([np.full(9, -h), t, np.full(9, h), t])
    lon, lat = frame.from_uv(us, vs)
    return float(np.nanmin(lon)), float(np.nanmin(lat)), float(np.nanmax(lon)), float(np.nanmax(lat))


def ne_rings_uv(frame, features, half, step_deg=0.05, min_px=None, mpp=None):
    """Polygons of a Natural Earth layer cut to a level and in pitch axes."""
    box = level_box(frame, half)
    out = []
    for f in features:
        for r in geom_rings(f['geometry']):
            r = np.asarray(r)[:, :2]
            if r[:, 0].max() < box[0] or r[:, 0].min() > box[2] or r[:, 1].max() < box[1] or r[:, 1].min() > box[3]:
                continue
            c = clip_ring(r, box)
            if len(c) < 3:
                continue
            c = densify(c, step_deg)
            u, v, _ = frame.to_uv(c[:, 0], c[:, 1])
            out.append(np.stack([u, v], axis=1))
    return out


def ne_lines_uv(frame, features, half, pred=None, step_deg=0.05):
    box = level_box(frame, half)
    out = []
    for f in features:
        if pred and not pred(f['properties']):
            continue
        for ln in geom_lines(f['geometry']):
            ln = np.asarray(ln)[:, :2]
            inside = (ln[:, 0] >= box[0]) & (ln[:, 0] <= box[2]) & (ln[:, 1] >= box[1]) & (ln[:, 1] <= box[3])
            if not inside.any():
                continue
            ln = densify(ln, step_deg)
            u, v, _ = frame.to_uv(ln[:, 0], ln[:, 1])
            out.append((f['properties'], np.stack([u, v], axis=1)))
    return out


# ------------------------------------------------------------------ land and sea from a coast
def coast_land(cv, coast_lines, fallback=None):
    """Land (True) and sea from OpenStreetMap's coastline, whose ways have the land on their
    left. The line is drawn as a barrier; each region it closes off is land or sea by which
    side of the line most of its edge is on. A region with no coast on its edge takes the
    fallback mask's majority (or land)."""
    barrier = cv.arr(cv.mask_lines(coast_lines, 1, round_=False))
    lab, n = components(~barrier)
    votes = np.zeros((n + 1, 2), dtype=np.int64)
    off = 1.6 * cv.mpp
    for ln in coast_lines:
        p, d = _along(ln, cv.mpp * 0.7)
        if len(p) == 0:
            continue
        left = np.stack([-d[:, 1], d[:, 0]], axis=1)
        for side, sign in ((0, 1), (1, -1)):
            q = cv.px(p + left * off * sign)
            x, y = np.floor(q[:, 0]).astype(int), np.floor(q[:, 1]).astype(int)
            ok = (x >= 0) & (x < cv.size) & (y >= 0) & (y < cv.size)
            l = lab[y[ok], x[ok]]
            np.add.at(votes[:, side], l, 1)
    land_lab = votes[:, 0] > votes[:, 1]
    none = votes.sum(axis=1) == 0
    if fallback is not None and none.any():
        cnt = np.bincount(lab.ravel(), weights=fallback.ravel().astype(np.float64), minlength=n + 1)
        tot = np.bincount(lab.ravel(), minlength=n + 1)
        land_lab = np.where(none, cnt > tot / 2, land_lab)
    elif none.any():
        land_lab = np.where(none, True, land_lab)
    land_lab[0] = True
    land = land_lab[lab]
    land |= barrier
    return land


def _along(ln, step):
    from canvas import resample
    return resample(ln, step)


def join_lines(lines, eps=0.5):
    """Join polylines whose ends meet (coastline ways, rivers) into longer ones."""
    lines = [np.asarray(l) for l in lines if len(l) >= 2]
    ends = {}
    for i, l in enumerate(lines):
        for k, p in ((0, l[0]), (1, l[-1])):
            ends.setdefault((round(p[0] / eps), round(p[1] / eps)), []).append((i, k))
    used = [False] * len(lines)
    out = []
    for i in range(len(lines)):
        if used[i]:
            continue
        used[i] = True
        cur = lines[i]
        for forward in (True, False):
            while True:
                p = cur[-1] if forward else cur[0]
                key = (round(p[0] / eps), round(p[1] / eps))
                nxt = None
                for j, k in ends.get(key, []):
                    if not used[j]:
                        nxt = (j, k)
                        break
                if nxt is None:
                    break
                j, k = nxt
                used[j] = True
                l = lines[j]
                if forward:
                    cur = np.vstack([cur, (l if k == 0 else l[::-1])[1:]])
                else:
                    cur = np.vstack([(l if k == 1 else l[::-1])[:-1], cur])
        out.append(cur)
    return out


# ------------------------------------------------------------------ noise in metres
def value_noise(u, v, scale, seed):
    """Smooth noise in 0..1 over the ground: the same at a place whichever level asks."""
    x = np.asarray(u, dtype=np.float64) / scale
    y = np.asarray(v, dtype=np.float64) / scale
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix, y - iy
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    ix = ix.astype(np.int64) + 1000000
    iy = iy.astype(np.int64) + 1000000
    a = hash2(ix, iy, seed)
    b = hash2(ix + 1, iy, seed)
    c = hash2(ix, iy + 1, seed)
    d = hash2(ix + 1, iy + 1, seed)
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(u, v, scale, seed, octaves=3):
    t, amp, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        t = t + amp * value_noise(u, v, scale / 2 ** o, seed + o * 17)
        tot += amp
        amp *= 0.5
    return t / tot


# ------------------------------------------------------------------ the sea
def paint_sea(cv, land, shelf_px, seed=3):
    """Sea everywhere off the land: the pale shelf near the coast, dithered into the deep
    away from it, and a thin light surf line against the land."""
    sea = ~land
    # a flat pale band along the coast, its outer edge dithered over a few pixels only
    fringe = max(2, shelf_px // 4)
    d = distance(land, shelf_px + fringe + 2)
    t = np.clip((shelf_px + fringe - d) / fringe, 0, 1)  # 1 on the shelf, 0 out on the deep
    deep = ~cv.dither(t, BAYER4)
    cv.fill(sea & deep, C('sea_deep'))
    cv.fill(sea & ~deep, C('sea_shelf'))
    # sparse wave dashes on the deep, on a short period
    w = hash2(cv.xx // 3 % 61, cv.yy % 53, seed) < 0.012
    cv.fill(sea & deep & w & (d > 4), C('sea_shelf'))
    surf = sea & dilate(land, 1, diag=False)
    cv.fill(surf, C('surf'))
    return sea


def shore_line(cv, water, land_colour=None):
    """The edge of a water body: the water pixels against land one tone darker."""
    e = water & dilate(~water, 1, diag=False)
    cv.fill(e, C('water_shade'))


# ------------------------------------------------------------------ towns
def town_cluster(cv, cx, cy, r, seed):
    """A town far out: a lumpy blob of tiny roofs between pale streets, with a hard shadow to
    the lower right. cx, cy pixels, r radius in pixels."""
    rr = int(math.ceil(r)) + 2
    x0, y0 = int(cx) - rr, int(cy) - rr
    m =np.zeros((2 * rr + 3, 2 * rr + 3), dtype=bool)
    for j in range(2 * rr + 1):
        for i in range(2 * rr + 1):
            x, y = x0 + i, y0 + j
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            lump = 0.75 + 0.5 * float(hash2(x // 2, y // 2, seed))
            if math.hypot(dx, dy) <= r * lump or (i == rr and j == rr):
                m[j, i] = True
    sh = shift(m, 1, 1) & ~m
    for j, i in zip(*np.nonzero(sh)):
        x, y = x0 + i, y0 + j
        c = cv.get_px(x, y)
        if c > 0:
            from palette import SHADE
            cv.set_px(x, y, int(SHADE[c]))
    for j, i in zip(*np.nonzero(m)):
        x, y = x0 + i, y0 + j
        k = hash2(x, y, seed + 5)
        if r >= 2.5 and (x % 3 == 0 or y % 3 == 0) and k < 0.6:
            col = C('pavement')
        elif k < 0.35:
            col = C('town_dark')
        elif k < 0.5:
            col = C('slate')
        else:
            col = C('town')
        cv.set_px(x, y, col)


def town_texture(cv, mask, seed=11):
    """A built-up area at the county and region levels: tiny roofs (a lit and a shaded
    pixel side by side, as the city level draws a house) packed between pale streets, on a
    short repeating pattern, with a hard shadow along its lower right edge."""
    x, y = cv.xx, cv.yy
    k = hash2(x // 2 % 41, y % 37, seed)
    street = y % 3 == 2
    roof_here = ~street & (hash2(x // 2 % 43, y // 3 % 31, seed + 1) < 0.7)
    lit = np.where(k < 0.3, C('tile'), np.where(k < 0.75, C('slate'), C('flat')))
    dark = np.where(k < 0.3, C('tile_dark'), np.where(k < 0.75, C('slate_dark'), C('flat_dark')))
    roof = np.where(x % 2 == 0, lit, dark)
    # between the roofs, gardens; along every third row, a street
    tex = np.where(roof_here, roof, np.where(street, C('pavement'), C('grass_mow'))).astype(np.uint8)
    # a few green spaces
    green = hash2(x // 6 % 29, y // 6 % 23, seed + 2) < 0.06
    tex = np.where(green, C('grass'), tex).astype(np.uint8)
    sh = shift(mask, 1, 1) & ~mask
    cv.shade(sh)
    cv.fill(mask, tex)


# ------------------------------------------------------------------ the marker over the ground
PENNANT = [
    '.k.....',
    '.wyyy..',
    '.wyyyyy',
    '.wrrr..',
    '.w.....',
    '.w.....',
    'kwk....',
]


def marker(cv, big=False):
    """A small bright pennant on a pole, its foot at the pitch centre."""
    leg = {'w': C('white'), 'y': C('marker'), 'r': C('marker_red'), 'k': C('black')}
    rows = PENNANT
    if big:
        rows = [
            '..k.......',
            '.kwk......',
            '..wyyyy...',
            '..wyyyyyy.',
            '..wyyyyyyy',
            '..wrrrr...',
            '..wrr.....',
            '..w.......',
            '..w.......',
            '..w.......',
            '.kwk......',
        ]
    h = len(rows)
    foot = 1 if not big else 2
    x0 = int(HALF) - foot
    y0 = int(HALF) - h + 1
    # its shadow first, one pixel down and right, then the marker
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch in leg and ch != 'k':
                c = cv.get_px(x0 + i + 1, y0 + j + 1)
                if c > 0:
                    from palette import SHADE
                    cv.set_px(x0 + i + 1, y0 + j + 1, int(SHADE[c]))
    cv.sprite(x0, y0, rows, leg)
