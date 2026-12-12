#!/usr/bin/env python3
"""
Checks of a painted place against the contract (place.py's header).

    python tools/world/test_world.py [playground/world/places/carrow_road]

- the map is not mirrored or turned the wrong way: a point a few hundred metres off along
  picture-up's bearing lies straight up, along the bearing 90 degrees clockwise straight right;
- 20 real places land on the same pitch-axes metres through every level's own pixel mapping,
  to within one pixel of the coarser level;
- every level is 2048 x 2048, 8-bit greyscale, and uses only colour numbers the palette
  defines; colour 0 (nothing) appears only in L8, and only outside the globe;
- the middle of L2 to L4 is paving, under the game's 3D stadium (no painted one), of L5 to
  L8 the marker;
- place.json and life.json have what the contract says; life.json is under 300 kB;
- every walk ends within 5 m of the forecourt's edge, and no polyline leaves its level's
  square by more than a metre.
Exit code 0 when all pass.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.dirname(os.path.dirname(HERE))

from palette import C, COLOURS  # noqa: E402

PLACES = [
    ('Norwich Castle', 1.2964, 52.6285), ('Norwich station', 1.3069, 52.6271), ('Norwich Cathedral', 1.3009, 52.6319),
    ('Norwich airport', 1.2828, 52.6758), ('Great Yarmouth', 1.7300, 52.6080), ('Cromer', 1.2986, 52.9310),
    ("King's Lynn", 0.3963, 52.7543), ('Cambridge', 0.1218, 52.2053), ('London', -0.1276, 51.5072),
    ('Amsterdam', 4.9041, 52.3676), ('Paris', 2.3522, 48.8566), ('Edinburgh', -3.1883, 55.9533),
    ('Dublin', -6.2603, 53.3498), ('Reykjavik', -21.9426, 64.1466), ('Madrid', -3.7038, 40.4168),
    ('Cairo', 31.2357, 30.0444), ('New York', -74.0060, 40.7128), ('Moscow', 37.6173, 55.7558),
    ('Nuuk', -51.7216, 64.1814), ('Thorpe St Andrew', 1.3500, 52.6330),
]
R = 6371000.0
failures = []


def check(ok, what):
    if not ok:
        failures.append(what)
        print('FAIL', what)


# ------------------------------------------------------------------ an independent projection
def project(lat0, lon0, bearing, lon, lat):
    """Orthographic projection centred on (lat0, lon0), turned so bearing is up: (u, v, z).
    Written again here from the formulas, not taken from geo.py."""
    p0, l0 = math.radians(lat0), math.radians(lon0)
    p, l = math.radians(lat), math.radians(lon)
    x = R * math.cos(p) * math.sin(l - l0)
    y = R * (math.cos(p0) * math.sin(p) - math.sin(p0) * math.cos(p) * math.cos(l - l0))
    z = math.sin(p0) * math.sin(p) + math.cos(p0) * math.cos(p) * math.cos(l - l0)
    b = math.radians(bearing)
    # up is the bearing (east = sin b, north = cos b); right is the bearing plus 90 degrees
    v = x * math.sin(b) + y * math.cos(b)
    u = x * math.sin(b + math.pi / 2) + y * math.cos(b + math.pi / 2)
    return u, v, z


def destination(lat, lon, bearing, dist):
    """The point dist metres from (lat, lon) along a compass bearing (great circle)."""
    p1, l1, b, d = math.radians(lat), math.radians(lon), math.radians(bearing), dist / R
    p2 = math.asin(math.sin(p1) * math.cos(d) + math.cos(p1) * math.sin(d) * math.cos(b))
    l2 = l1 + math.atan2(math.sin(b) * math.sin(d) * math.cos(p1), math.cos(d) - math.sin(p1) * math.sin(p2))
    return math.degrees(p2), math.degrees(l2)


def to_px(u, v, mpp, size):
    return size / 2 + u / mpp, size / 2 - v / mpp


def main():
    place = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, 'playground', 'world', 'places', 'carrow_road')
    with open(os.path.join(place, 'place.json')) as f:
        doc = json.load(f)

    # ---- place.json
    for k in ('name', 'title', 'lat', 'lon', 'bearing', 'pitch', 'size', 'levels', 'palette', 'footprint', 'life'):
        check(k in doc, f'place.json has {k}')
    size = doc['size']
    check(size == 2048, 'size is 2048')
    check(len(doc['levels']) == 8, 'eight levels')
    for n, lv in enumerate(doc['levels']):
        check(lv['file'] == f'L{n + 1}.png', f'L{n + 1} file name')
        check(abs(lv['mpp'] - 0.6 * 4 ** n) < 1e-6, f'L{n + 1} mpp')
        check(lv['credit'] in ('osm', 'ne'), f'L{n + 1} credit')
        check(isinstance(lv['caption'], str) and lv['caption'], f'L{n + 1} caption')
    check('icon' not in doc, 'no painted stadium (no icon): the game draws its own at every zoom')
    for k in ('footprint',):
        r = doc[k]
        check(len(r['u']) == 2 and len(r['v']) == 2 and r['u'][0] < r['u'][1] and r['v'][0] < r['v'][1], f'{k} is a rectangle')
    check(set(doc['pitch']) == {'length', 'width'}, 'pitch length and width')
    lat0, lon0, bearing = doc['lat'], doc['lon'], doc['bearing']

    # ---- not mirrored, not turned
    for b, want in ((0, (0, 1)), (90, (1, 0)), (180, (0, -1)), (270, (-1, 0))):
        la, lo = destination(lat0, lon0, bearing + b, 400)
        u, v, z = project(lat0, lon0, bearing, lo, la)
        check(abs(u - want[0] * 400) < 1.0 and abs(v - want[1] * 400) < 1.0, f'bearing +{b} lies {want} ({u:.1f}, {v:.1f})')
    import geo
    fr = geo.Frame(lat0, lon0, bearing)
    for name, lo, la in PLACES:
        u, v, z = project(lat0, lon0, bearing, lo, la)
        gu, gv, gz = fr.to_uv(lo, la)
        check(abs(float(gu) - u) < 0.01 and abs(float(gv) - v) < 0.01, f'geo.py agrees on {name}')

    # ---- 20 places through every level's pixels
    for name, lo, la in PLACES:
        u, v, z = project(lat0, lon0, bearing, lo, la)
        if z <= 0:
            continue
        for n in range(7):
            a, b = doc['levels'][n], doc['levels'][n + 1]
            x, y = to_px(u, v, a['mpp'], size)
            if not (0 <= x < size and 0 <= y < size):
                continue
            # the pixel it falls in, back to metres, in each level
            ua, va = (math.floor(x) + 0.5 - size / 2) * a['mpp'], (size / 2 - math.floor(y) - 0.5) * a['mpp']
            X, Y = to_px(u, v, b['mpp'], size)
            ub, vb = (math.floor(X) + 0.5 - size / 2) * b['mpp'], (size / 2 - math.floor(Y) - 0.5) * b['mpp']
            check(math.hypot(ua - ub, va - vb) <= b['mpp'], f'{name}: L{n + 1} and L{n + 2} agree within a pixel')

    # ---- the pictures
    pal = Image.open(os.path.join(place, doc['palette']))
    check(pal.size == (256, 1) and pal.mode == 'RGBA', 'palette.png is 256 x 1 RGBA')
    pal_a = np.asarray(pal)
    defined = np.zeros(256, dtype=bool)
    defined[0] = True
    defined[1:] = pal_a[0, 1:, 3] > 0
    levels = []
    for n in range(8):
        img = Image.open(os.path.join(place, f'L{n + 1}.png'))
        check(img.size == (size, size), f'L{n + 1} is {size} square')
        check(img.mode == 'L', f'L{n + 1} is greyscale (mode {img.mode})')
        a = np.asarray(img)
        levels.append(a)
        used = np.unique(a)
        check(defined[used].all(), f'L{n + 1} uses only colours the palette defines')
        if n < 7:
            check(not (a == 0).any(), f'L{n + 1} has no colour 0')
    # colour 0 in L8 only outside the globe
    a8 = levels[7]
    yy, xx = np.mgrid[0:size, 0:size]
    rr = np.hypot(xx + 0.5 - size / 2, yy + 0.5 - size / 2) * doc['levels'][7]['mpp']
    check(not ((a8 == 0) & (rr < R - 2 * doc['levels'][7]['mpp'])).any(), 'L8 has nothing only outside the globe')
    check(((a8 == 0) & (rr > R + 5 * doc['levels'][7]['mpp'])).mean() > 0.3, 'L8 has space round the globe')
    # the middle: paving in L2 to L4 (the game's 3D stadium stands there), the marker in L5 to L8
    paved = [C('paving'), C('paving_dark')]
    for n in (1, 2, 3):
        mid = levels[n][1023:1025, 1023:1025]
        check(np.isin(mid, paved).all(), f'L{n + 1} is paved in the middle')
    for n in (4, 5, 6, 7):
        mid = levels[n][1012:1026, 1018:1032]
        check((mid == C('marker')).any(), f'L{n + 1} has the marker in the middle')

    # ---- life.json
    path = os.path.join(place, doc['life'])
    check(os.path.getsize(path) < 300 * 1024, f'life.json under 300 kB ({os.path.getsize(path)} bytes)')
    with open(path) as f:
        life = json.load(f)
    check(set(life) == {'roads', 'rail', 'river', 'walks'}, 'life.json has roads, rail, river, walks')
    half = [lv['mpp'] * size / 2 for lv in doc['levels']]

    def inside(pts, h, what):
        p = np.asarray(pts, dtype=float).reshape(-1, 2)
        check(len(pts) % 2 == 0 and len(p) >= 2, f'{what}: pairs of numbers')
        check(np.abs(p).max() <= h + 1.0, f'{what}: inside its square (max {np.abs(p).max():.1f} of {h:.1f})')
        check(all(abs(x * 10 - round(x * 10)) < 1e-6 for x in pts), f'{what}: rounded to 0.1 m')

    for k, r in enumerate(life['roads']):
        check(r['class'] in ('primary', 'secondary', 'residential', 'service'), f'road {k} class')
        check(r['level'] in (1, 2), f'road {k} level')
        check(isinstance(r['width'], (int, float)) and isinstance(r['oneway'], bool), f'road {k} width, oneway')
        inside(r['pts'], half[r['level'] - 1], f'road {k}')
    check(any(r['level'] == 1 for r in life['roads']) and any(r['level'] == 2 for r in life['roads']), 'roads at both levels')
    for k, r in enumerate(life['rail']):
        inside(r['pts'], half[1], f'rail {k}')
    for k, r in enumerate(life['river']):
        check(isinstance(r['width'], (int, float)), f'river {k} width')
        inside(r['pts'], half[1], f'river {k}')
    check(12 <= len(life['walks']) <= 20, f'12 to 20 walks ({len(life["walks"])})')
    # the forecourt in L1: the paving joined to the middle, and the footprint
    a1 = levels[0]
    mpp1 = doc['levels'][0]['mpp']
    pave = np.isin(a1, [C('paving'), C('paving_dark')])
    fp = doc['footprint']
    x0, y0 = to_px(fp['u'][0], fp['v'][1], mpp1, size)
    x1, y1 = to_px(fp['u'][1], fp['v'][0], mpp1, size)
    rect = np.zeros_like(pave)
    rect[int(math.ceil(y0 - 0.5)):int(math.floor(y1 - 0.5)) + 1, int(math.ceil(x0 - 0.5)):int(math.floor(x1 - 0.5)) + 1] = True
    near_box = np.zeros_like(pave)
    m40 = int(40 / mpp1)
    near_box[max(int(y0) - m40, 0):int(y1) + m40, max(int(x0) - m40, 0):int(x1) + m40] = True
    fore = _grow(rect, (pave | rect) & near_box)
    edge = fore & ~_erode(fore)
    ey, ex = np.nonzero(edge)
    for k, w in enumerate(life['walks']):
        inside(w['pts'], half[1], f'walk {k}')
        p = np.asarray(w['pts'], dtype=float).reshape(-1, 2)
        start = math.hypot(*p[0])
        check(250 <= start <= 550, f'walk {k} starts 300 to 500 m out ({start:.0f})')
        x, y = to_px(p[-1, 0], p[-1, 1], mpp1, size)
        d = np.hypot(ex + 0.5 - x, ey + 0.5 - y).min() * mpp1
        check(d <= 5.0, f'walk {k} ends {d:.1f} m from the forecourt\'s edge')
    angles = sorted(math.atan2(*np.asarray(w['pts'][:2])[::-1]) for w in life['walks'])
    gaps = np.diff(angles + [angles[0] + 2 * math.pi])
    check(max(gaps) < math.pi / 2, f'walks spread round the ground (largest gap {math.degrees(max(gaps)):.0f} deg)')

    print(f'{len(failures)} failures' if failures else 'all passed')
    sys.exit(1 if failures else 0)


def _grow(seed, allowed):
    """The 4-connected part of allowed that touches seed."""
    cur = seed & allowed
    while True:
        nxt = cur.copy()
        nxt[1:, :] |= cur[:-1, :]
        nxt[:-1, :] |= cur[1:, :]
        nxt[:, 1:] |= cur[:, :-1]
        nxt[:, :-1] |= cur[:, 1:]
        nxt &= allowed
        if (nxt == cur).all():
            return cur
        cur = nxt


def _erode(m):
    out = m.copy()
    out[1:, :] &= m[:-1, :]
    out[:-1, :] &= m[1:, :]
    out[:, 1:] &= m[:, :-1]
    out[:, :-1] &= m[:, 1:]
    return out


if __name__ == '__main__':
    main()
