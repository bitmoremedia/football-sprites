"""
The stadium's own place in the pictures.

The game draws its own 3D stadium over the middle of L1 and L2, in a rectangular hole at
most the size of FOOTPRINT (the game's largest ground with a margin: keep these numbers).
Its ground is close to the real one in size but not the same shape, so in L1 and L2
everything inside the footprint, and inside the real stadium's outline and stands, is
cleared to a paved forecourt, and a band round it too where the ground is soft. Where the
cut meets a road it ends with a kerb, at a building with a wall, at water with a quay.
The little things of a match day (turnstiles, a burger van, a programme stall, the
coaches, bollards, the club shop) stand on the forecourt outside the footprint, where the
hole never covers them.

L2 to L4 carry a small top-down stadium inside ICON: L2's drawn to its size, L3's and L4's
by hand. L5 to L8 have the pennant (common.marker).
"""
import math

import numpy as np

from canvas import Rng, dilate, distance, erode, hash1, hash2, shift
from kit import car, local_mask, person, put
from palette import C, SHADE
from stories import sprite

FOOTPRINT = {'u': [-78.0, 78.0], 'v': [-108.0, 92.0]}
ICON = {'u': [-70.0, 70.0], 'v': [-90.0, 90.0]}
PLAZA = 12.0       # metres of soft ground round the cut that become forecourt too
SOFT = ('grass', 'grass_mow', 'grass_shade', 'paving', 'paving_dark', 'pavement', 'pavement_shade', 'kerb', 'path',
        'gravel', 'rough', 'rough_dark', 'shadow', 'hedge', 'tree', 'tree_dark', 'tree_light', 'mud', 'reed')


def rect_mask(cv, r):
    x0, y1 = cv.pt(r['u'][0], r['v'][0])
    x1, y0 = cv.pt(r['u'][1], r['v'][1])
    m = np.zeros(cv.a.shape, dtype=bool)
    # pixels whose centres lie inside
    xs0, xs1 = int(math.ceil(x0 - 0.5)), int(math.floor(x1 - 0.5))
    ys0, ys1 = int(math.ceil(y0 - 0.5)), int(math.floor(y1 - 0.5))
    m[max(ys0, 0):ys1 + 1, max(xs0, 0):xs1 + 1] = True
    return m


def stadium_shapes(scene):
    """The real stadium's outline and stands near the pitch centre."""
    out = []
    for t, rings, i in scene.data.areas(lambda t: t.get('leisure') == 'stadium' or t.get('building') in ('stadium', 'grandstand')):
        c = rings[0].mean(axis=0)
        if math.hypot(*c) < 160:
            out.append((t, rings, i))
    return out


def clear(near):
    """Cut the forecourt into a near level (L1 or L2). Returns what it overlapped."""
    cv = near.cv
    s = near.s
    rect = rect_mask(cv, FOOTPRINT)
    cut = rect.copy()
    hit = {'stadium': [], 'buildings_removed': [], 'buildings_cut': [], 'roads': [], 'water': False, 'rail': False}
    for t, rings, i in stadium_shapes(s):
        cut |= cv.arr(cv.mask_rings(rings))
        hit['stadium'].append(t.get('name') or t.get('leisure') or t.get('building'))
    # a building mostly under the cut goes; one a little under it is cut off with a wall
    for b in getattr(near, 'vis_buildings', []):
        lm = local_mask(cv, b.rings)
        if lm is None:
            continue
        m, x0, y0 = lm
        h, w = m.shape
        under = (m & cut[y0:y0 + h, x0:x0 + w]).sum()
        if under == 0 or b.kind == 'stadium':
            continue
        if under > 0.4 * m.sum():
            cut[y0:y0 + h, x0:x0 + w] |= m
            hit['buildings_removed'].append(b.tags.get('name') or b.tags.get('building'))
        else:
            hit['buildings_cut'].append(b.tags.get('name') or b.tags.get('building'))
    for r in s.roads:
        if r.kind in ('road', 'pedestrian'):
            p = r.pts
            ins = (p[:, 0] > FOOTPRINT['u'][0] - r.width / 2) & (p[:, 0] < FOOTPRINT['u'][1] + r.width / 2) & \
                  (p[:, 1] > FOOTPRINT['v'][0] - r.width / 2) & (p[:, 1] < FOOTPRINT['v'][1] + r.width / 2)
            if ins.any():
                name = r.name or r.tags.get('highway')
                if name not in hit['roads']:
                    hit['roads'].append(name)
    hit['water'] = bool((near.water & cut).any())
    # a band of soft ground round it becomes forecourt too: room for the match-day things
    soft = np.isin(cv.a, [C(n) for n in SOFT]) & ~near.built & ~near.water
    plaza = dilate(cut, max(1, int(PLAZA / cv.mpp))) & ~cut & soft
    # but not a lone sliver: only what touches the cut through soft ground
    region = cut | plaza
    near.forecourt = region
    near.rect = rect
    # paint: the paving, a border course inside its edge, then the edges against the rest
    pav = np.where((cv.xx % 4 == 0) & (cv.yy % 4 == 0), C('paving_dark'), C('paving')).astype(np.uint8) if near.detail \
        else np.full(cv.a.shape, C('paving'), dtype=np.uint8)
    cv.fill(region, pav)
    if near.detail:
        d_in = distance(~region, 8)
        cv.fill(region & (d_in == 4), C('paving_dark'))
    outside = ~region
    edge_px = region & dilate(outside, 1, diag=False)
    nb_road = dilate(near.roads & outside & np.isin(cv.a, [C('tarmac'), C('tarmac_light')]), 1, diag=False)
    nb_bldg = dilate(near.built & outside, 1, diag=False)
    nb_water = dilate(near.water & outside, 1, diag=False)
    cv.fill(edge_px & nb_road, C('kerb'))
    cv.fill(edge_px & nb_water, C('stone_dark'))
    # a building cut off: a wall along the cut
    wall = near.built & outside & dilate(region, 1, diag=False)
    cv.fill(wall, C('stone_dark'))
    near.built &= ~region
    near.roads &= ~region
    return hit


# ------------------------------------------------------------------ the match-day things round the forecourt
def matchday(near, jokes):
    """Turnstiles, a burger van and its queue, a programme stall, the coaches, bollards, the
    club shop: on the forecourt outside the footprint, nearest first to where each likes to be."""
    cv = near.cv
    room = near.forecourt & ~near.rect
    taken = np.zeros(cv.a.shape, dtype=bool)
    mpp = cv.mpp

    def spot(w, h, pref_u, pref_v, pad=1):
        """Top-left pixel of the free w x h place in room nearest the preferred point."""
        free = room & ~taken
        # a w x h box fits where the box's pixels are all free: shrink the free set
        ok = free.copy()
        for dx in range(-pad, w + pad):
            ok &= shift(free, -dx, 0, False)
        ok2 = ok.copy()
        for dy in range(-pad, h + pad):
            ok2 &= shift(ok, 0, -dy, False)
        ys, xs = np.nonzero(ok2)
        if len(xs) == 0:
            return None
        px, py = cv.pt(pref_u, pref_v)
        k = int(np.argmin((xs - px) ** 2 + (ys - py) ** 2))
        x, y = int(xs[k]), int(ys[k])
        taken[y - pad:y + h + pad, x - pad:x + w + pad] = True
        return x, y

    def uv(x, y):
        return round((x - 1024) * mpp, 1), round((1024 - y) * mpp, 1)

    # turnstile blocks: a row of kiosks under one roof, a queue at each gate
    TURN = ['lllllllllllllllllll',
            'lllllllllllllllllll',
            'ddddddddddddddddddd',
            'hhhhhhhhhhhhhhhhhhh',
            'sk.ss.k.ss.k.ss.ksd']
    for k, (pu, pv) in enumerate([(-84, 40), (-84, -40), (86, 26), (24, 100)]):
        p = spot(19, 11, pu, pv)
        if p is None:
            continue
        x, y = p
        sprite(cv, x, y, TURN, {'l': C('flat_light'), 'd': C('flat'), 'h': C('home'), 's': C('stone_dark'), 'k': C('black')})
        rng = Rng(300 + k)
        for g, gx in enumerate((1, 6, 11, 16)):
            for q in range(rng.randint(1, 3)):
                person(cv, x + gx, y + 6 + 2 * q, rng.choice(['home', 'home', 'home', 'away', 'white', 'yellow']),
                       'black' if rng.random() < 0.4 else None)
        jokes.append(('turnstiles, with fans queueing', *uv(x + 9, y + 2)))
    # the burger van, its hatch open, its queue, and smoke from the grill
    p = spot(14, 14, -84, -96)
    if p:
        x, y = p
        rows = ['.wwwwwwwwwww.',
                'wkkwwwwwwwwww',
                'wkkwwwwwwwwww',
                'wwwwwwwwwwwww',
                'wwwwwwwwwwwww',
                'yyyyyyyyyyyyy',
                'rrrrrrrrrrrrr',
                '.k.......k...']
        sprite(cv, x, y, rows, {'w': C('white'), 'k': C('black'), 'y': C('yellow'), 'r': C('red')})
        for q, (qx, col) in enumerate(zip((3, 5, 7, 9, 11), ['home', 'away', 'home', 'yellow', 'home'])):
            person(cv, x + qx, y + 9 + (q % 2), col, 'black' if q == 2 else None)
        for sx, sy in ((10, -2), (11, -4), (9, -5)):
            cv.set_px(x + sx, y + sy, C('silver'))
        jokes.append(('a burger van with a queue', *uv(x + 6, y + 3)))
    # the programme stall: a striped canopy
    p = spot(9, 9, 60, -112)
    if p:
        x, y = p
        sprite(cv, x, y, ['rwrwrwr', 'rwrwrwr', 'rwrwrwr', 'rwrwrwr', 'sssssss', '.k...k.'],
               {'r': C('red'), 'w': C('white'), 's': C('stone_dark'), 'k': C('black')})
        person(cv, x + 2, y + 7, 'home', 'black')
        person(cv, x + 4, y + 7, 'away')
        jokes.append(('the programme stall', *uv(x + 2, y + 2)))
    # the club shop: a flat-roofed block with a red band
    p = spot(22, 14, 84, 60)
    if p:
        x, y = p
        w, h = 20, 12
        for j in range(h + 2):
            for i in range(w + 2):
                if i >= w or j >= h:
                    c = cv.get_px(x + i, y + j)
                    if c > 0 and (i < w + 2 and j < h + 2):
                        cv.set_px(x + i, y + j, int(SHADE[c]))
        cv.rect_px(x, y, w, h, C('flat'))
        cv.rect_px(x, y, w, 1, C('flat_light'))
        cv.rect_px(x, y, 1, h, C('flat_light'))
        cv.rect_px(x, y + h - 2, w, 2, C('home'))
        cv.rect_px(x + 4, y + 3, 3, 3, C('silver'))
        cv.rect_px(x + 12, y + 4, 4, 2, C('silver'))
        jokes.append(('the club shop', *uv(x + 10, y + 6)))
    # the two teams' coaches
    for k, (pu, pv, col) in enumerate([(84, -40, 'home'), (84, -70, 'away')]):
        L, W = int(round(12.5 / mpp)), int(round(2.6 / mpp))
        p = spot(W + 1, L + 1, pu, pv)
        if p:
            x, y = p
            car(cv, x + W / 2, y + L / 2, math.pi / 2, col, length=L, width=W, kind='bus')
            jokes.append((f'the {"home" if col == "home" else "away"} team\'s coach', *uv(x + W // 2, y + L // 2)))
    # bollards along the forecourt's edge where it meets a road, a few pixels apart
    edge_ = near.forecourt & dilate(near.roads & ~near.forecourt, 1, diag=False) & ~near.rect
    edge_ = erode(near.forecourt, 1) & dilate(edge_, 1) & ~edge_ & ~near.rect
    ys, xs = np.nonzero(edge_ & ((cv.xx + 2 * cv.yy) % 7 == 0))
    for x, y in zip(xs, ys):
        if not taken[y, x]:
            cv.set_px(x, y, C('black'))


# ------------------------------------------------------------------ the painted stadium (L2 to L4)
CROWD = ['home', 'home', 'home', 'white', 'skin', 'away', 'black', 'home', 'skin', 'slate']


def icon_l2(cv):
    """A stadium from above drawn to L2's size: stands as a ring of light roofs and
    terraces with a speckled crowd, a striped pitch with white lines, a hard shadow."""
    x0, y0 = cv.pt(ICON['u'][0], ICON['v'][1])
    x1, y1 = cv.pt(ICON['u'][1], ICON['v'][0])
    x0, y0, x1, y1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    W, H = x1 - x0, y1 - y0
    pw, ph = int(round(66 / cv.mpp)), int(round(107 / cv.mpp))
    px0 = x0 + (W - pw) // 2
    py0 = y0 + (H - ph) // 2
    # shadow
    for j in range(H + 3):
        for i in range(W + 3):
            if i >= W or j >= H:
                if i >= 3 and j >= 3:
                    c = cv.get_px(x0 + i, y0 + j)
                    if c > 0:
                        cv.set_px(x0 + i, y0 + j, int(SHADE[c]))
    yy, xx = np.mgrid[y0:y1, x0:x1]
    # distance from the pitch rectangle, in pixels (square corners round off a little)
    dx = np.maximum(np.maximum(px0 - xx, xx - (px0 + pw - 1)), 0)
    dy = np.maximum(np.maximum(py0 - yy, yy - (py0 + ph - 1)), 0)
    d = np.maximum(dx, dy)
    ring = min(px0 - x0, py0 - y0)
    # from the pitch out: a pixel of track, the front wall, four rows of crowd, then the
    # roof over the back of the stands, lit on the two sides towards the light
    out = np.zeros(xx.shape, dtype=np.uint8)
    crowd = (d >= 2) & (d < 6)
    k = hash2(xx, yy, 401)
    cc = np.array([C(c) for c in CROWD], dtype=np.uint8)[(k * len(CROWD)).astype(int)]
    out = np.where(crowd, np.where(hash2(xx, yy, 402) < 0.4, cc, C('slate_dark')), out)
    out = np.where(d == 1, C('kerb'), out)
    roof = d >= 6
    upper_left = ((dy >= dx) & (yy < py0)) | ((dx > dy) & (xx < px0))
    out = np.where(roof, np.where(upper_left, C('flat_light'), C('flat')), out)
    # the roof's front edge throws a line of shadow onto the back rows; its outer edge a
    # darker line; the open corners between the stands are paving
    out = np.where(d == 6, C('flat_dark'), out)
    out = np.where(crowd & (d == 5), C('slate_dark'), out)
    corner = (dx >= 6) & (dy >= 6) & (np.minimum(dx, dy) >= 4)
    out = np.where(corner & roof & ((dx - 6) + (dy - 6) > ring - 3), C('paving'), out)
    # the pitch: stripes across it, then the lines
    stripe = ((yy - py0) // 3) % 2 == 0
    pitch = np.where(stripe, C('pitch'), C('pitch_mow'))
    out = np.where(d == 0, pitch, out)
    sub = cv.a[y0:y1, x0:x1]
    sub[...] = out
    a = cv.a
    white = C('paint')
    a[py0, px0:px0 + pw] = white
    a[py0 + ph - 1, px0:px0 + pw] = white
    a[py0:py0 + ph, px0] = white
    a[py0:py0 + ph, px0 + pw - 1] = white
    a[py0 + ph // 2, px0:px0 + pw] = white
    cx, cy = px0 + pw // 2, py0 + ph // 2
    r = max(2, int(round(9.15 / cv.mpp)))
    for t in np.linspace(0, 2 * math.pi, 48):
        a[int(round(cy + r * math.sin(t))), int(round(cx - 0.5 + r * math.cos(t)))] = white
    bw, bd = int(round(20 / cv.mpp)), int(round(16.5 / cv.mpp))
    for yb, sgn in ((py0, 1), (py0 + ph - 1, -1)):
        a[yb + sgn * bd, cx - bw:cx + bw] = white
        for j in range(bd):
            a[yb + sgn * j, cx - bw] = white
            a[yb + sgn * j, cx + bw - 1] = white


# hand-drawn at L3 (15 x 19) and L4 (4 x 5): r lit roof, R shaded roof, c crowd, g/h pitch, w line
ICON_L3 = [
    '.rrrrrrrrrrrrr.',
    'rrrrrrrrrrrrrrR',
    'rrcccccccccccRR',
    'rrcccccccccccRR',
    'rrccwwwwwwwccRR',
    'rrccwgggggwccRR',
    'rrccwhhhhhwccRR',
    'rrccwgggggwccRR',
    'rrccwhhhhhwccRR',
    'rrccwwwwwwwccRR',
    'rrccwhhhhhwccRR',
    'rrccwgggggwccRR',
    'rrccwhhhhhwccRR',
    'rrccwgggggwccRR',
    'rrccwwwwwwwccRR',
    'rrcccccccccccRR',
    'rRcccccccccccRR',
    'RRRRRRRRRRRRRRR',
    '.RRRRRRRRRRRRR.',
]
ICON_L3_PITCH = (7.5, 9.5)    # the pitch's centre in the drawing, pixels from its top left
ICON_L4 = [
    'rrrR',
    'rggR',
    'rwwR',
    'rhhR',
    'rRRR',
]
ICON_L4_PITCH = (2.0, 2.5)


def icon_small(cv, rows, centre, seed):
    """A hand-drawn stadium, its pitch's centre on the pitch centre of the level."""
    h, w = len(rows), len(rows[0])
    x0 = int(math.floor(1024 - centre[0] + 0.5))
    y0 = int(math.floor(1024 - centre[1] + 0.5))
    leg = {'r': C('flat_light'), 'R': C('flat'), 'g': C('pitch'), 'h': C('pitch_mow'), 'w': C('paint'), 'k': C('slate_dark')}
    for j in range(h + 1):
        for i in range(w + 1):
            if (i == w or j == h) and i >= 1 and j >= 1:
                ch = rows[min(j - 1, h - 1)][min(i - 1, w - 1)] if j - 1 < h and i - 1 < w else '.'
                if ch != '.':
                    c = cv.get_px(x0 + i, y0 + j)
                    if c > 0:
                        cv.set_px(x0 + i, y0 + j, int(SHADE[c]))
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch == '.':
                continue
            if ch == 'c':
                k = hash2(i, j, seed)
                c = C(CROWD[int(k * len(CROWD))]) if hash2(i, j, seed + 1) < 0.6 else C('slate_dark')
            else:
                c = leg[ch]
            cv.set_px(x0 + i, y0 + j, c)
