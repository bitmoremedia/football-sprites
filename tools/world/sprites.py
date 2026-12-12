"""
The moving things' pictures (playground/world/life.lua, life_draw.lua, render/world_life.*):
one small sheet of our own pixel sprites, in the world's palette and in the manner of the
map's own parked cars and people (kit.py), so that a moving car looks like a parked one that
has pulled out.

    python tools/world/sprites.py [--look OUT.png]

writes playground/render/world_life.png (the sheet, RGBA, in the game's archive: a few kB)
and playground/world/life_sheet.lua (where each picture is on it, generated: not edited).
--look also writes the sheet blown up 4 times on a dark ground, to look at.

EVERY PICTURE IS UPRIGHT IN THE LEVEL'S PIXEL GRID. Nothing is turned at run time: a vehicle
is drawn here at each of 16 headings (heading k points k x 22.5 degrees clockwise from the
picture's right, its y down), and the game puts it on whole pixels of the level it belongs
to, sized in that level's pixels (L1 0.6 m, L2 2.4 m). The straight and the diagonal ones are
kit.py's own hand-drawn cars where there is one; the rest are drawn from the vehicle's plan
(a box with its windows along it), a pixel on where at least half of it is covered, coloured
as its middle is. The light is the map's: from the upper left, so a shadow is a pixel down
and to the right.

COLOURS. Every colour is a palette.py one, but for two markers the game colours at run time:
MARK (a car's paint, a fan's shirt, a bus's livery: tinted from life_sheet.lua's TINTS, the
shirts from the two sides' kits) and SHADOW (black at SHADOW_A: what is under it, darkened as
kit.py's SHADE darkens the map). A cloud is only a density (its alpha), made into a shadow on
the ground by the game with an ordered dither.

Each picture has a clear pixel round it on the sheet (the game's smoothing of its edges reads
it), and a centre: the point of it that is where the mover is (life_sheet.lua's cx, cy, in
the picture's own pixels from its top left corner, border included).
"""
import argparse
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.dirname(os.path.dirname(HERE))

from palette import COLOURS, INDEX  # noqa: E402
from kit import CAR_0, CAR_45, CAR_PAINT  # noqa: E402

SHEET = os.path.join(ROOT, 'playground', 'render', 'world_life.png')
LUA = os.path.join(ROOT, 'playground', 'world', 'life_sheet.lua')

MARK = (255, 0, 255, 255)
SHADOW_A = 77                    # (of 255: 0.3, about kit.py's SHADE of tarmac and grass)
SHADOW = (0, 0, 0, SHADOW_A)
CLEAR = (0, 0, 0, 0)
MPP = (0.6, 2.4)                 # metres a pixel of L1 and L2
CLOUD_M = 8.0                    # metres of ground a cloud's pixel covers (its density is smooth: the game dithers it per level pixel)
SUB = 4                          # samples each way in a pixel


def rgb(name):
    return (*COLOURS[INDEX[name]][1], 255)


# ------------------------------------------------------------------ drawing from a plan
def raster(plan, length, width, heading, extent=None):
    """A vehicle drawn from its plan at heading k (0..15): plan(a, c) gives the colour at a
    (along, -0.5 rear .. 0.5 front) and c (across, -0.5 left .. 0.5 right, in pixels y down
    as it faces right) or None; length and width in pixels. Returns (rgba array, cx, cy): the
    vehicle's middle at (cx, cy) in the array's pixels."""
    ang = heading * math.pi / 8
    ca, sa = math.cos(ang), math.sin(ang)
    r = int(math.ceil((extent or max(length, width)) / 2)) + 2
    n = 2 * r + 1
    # the middle on a pixel's middle where the size is odd, on a corner where it is even (as
    # the map's straight boxes are), so the straight ones come out whole
    ox = 0.5 if (int(round(length)) % 2 == 1) else 0.0
    oy = 0.5 if (int(round(width)) % 2 == 1) else 0.0
    if heading % 8 == 4:  # (up or down the picture: its length along y)
        ox, oy = oy, ox
    cx, cy = r + ox, r + oy
    out = np.zeros((n, n, 4), dtype=np.uint8)
    offs = (np.arange(SUB) + 0.5) / SUB
    for j in range(n):
        for i in range(n):
            hits = []
            for sy in offs:
                for sx in offs:
                    dx, dy = i + sx - cx, j + sy - cy
                    a = (dx * ca + dy * sa) / length
                    c = (-dx * sa + dy * ca) / width
                    if abs(a) <= 0.5 and abs(c) <= 0.5:
                        hits.append(plan(a, c))
            hits = [h for h in hits if h is not None]
            if len(hits) * 2 < SUB * SUB:
                continue
            dx, dy = i + 0.5 - cx, j + 0.5 - cy
            a = (dx * ca + dy * sa) / length
            c = (-dx * sa + dy * ca) / width
            mid = plan(a, c) if abs(a) <= 0.5 and abs(c) <= 0.5 else None
            if mid is None:
                vals, counts = np.unique(np.array(hits), axis=0, return_counts=True)
                mid = tuple(vals[int(np.argmax(counts))])
            out[j, i] = mid
    return out, cx, cy


def from_rows(rows, legend):
    """A hand-drawn picture: rows of letters, legend letter -> colour ('.' clear)"""
    h, w = len(rows), len(rows[0])
    out = np.zeros((h, w, 4), dtype=np.uint8)
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != '.':
                out[j, i] = legend[ch]
    return out


def turn(a, cx, cy, quarter):
    """A picture turned quarter x 90 degrees clockwise on the screen (y down), its middle with it"""
    for _ in range(quarter % 4):
        h = a.shape[0]
        a = np.rot90(a, -1)
        cx, cy = h - cy, cx
    return np.ascontiguousarray(a), cx, cy


def with_shadow(a, cx, cy):
    """Its shadow a pixel down and to the right, where it is not itself (kit.car)"""
    h, w = a.shape[:2]
    out = np.zeros((h + 1, w + 1, 4), dtype=np.uint8)
    on = a[..., 3] > 0
    sh = np.zeros((h + 1, w + 1), dtype=bool)
    sh[1:, 1:] = on
    sh[:h, :w] &= ~on
    out[sh] = SHADOW
    out[:h, :w][on] = a[on]
    return out, cx, cy


def crop(a, cx, cy):
    """Cut to what is drawn, with the clear pixel round it"""
    on = a[..., 3] > 0
    ys, xs = np.nonzero(on)
    if len(xs) == 0:
        return np.zeros((3, 3, 4), dtype=np.uint8), 1.5, 1.5
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    out = np.zeros((y1 - y0 + 2, x1 - x0 + 2, 4), dtype=np.uint8)
    out[1:-1, 1:-1] = a[y0:y1, x0:x1]
    return out, cx - x0 + 1, cy - y0 + 1


def sixteen(plan, length, width, shadow=True, hand=None, extent=None):
    """A vehicle at 16 headings. hand: {0: rows, 2: rows} hand-drawn straight and diagonal
    pictures (legend letters as from_rows), turned for the other quarters"""
    out = []
    for k in range(16):
        q, rest = divmod(k, 4)
        if hand and rest in hand:
            rows, legend = hand[rest]
            a = from_rows(rows, legend)
            h, w = a.shape[:2]
            cx, cy = w / 2, h / 2
            a, cx, cy = turn(a, cx, cy, q)
        else:
            a, cx, cy = raster(plan, length, width, k, extent)
        if shadow:
            a, cx, cy = with_shadow(a, cx, cy)
        out.append(crop(a, cx, cy))
    return out


# ------------------------------------------------------------------ the vehicles
BLACK, WHITE = rgb('black'), rgb('white')


def car_plan(a, c):
    # kit.py's CAR_0 'bkbbkbb': rear window, roof, windscreen, bonnet
    if -0.36 <= a < -0.21 or 0.07 < a <= 0.215:
        return BLACK
    return MARK


def van_plan(a, c):
    # a long roof, the windscreen near the front, a short bonnet
    if 0.25 < a <= 0.375:
        return BLACK
    return MARK


def bus_plan(a, c):
    # kit.py's coach: its colour, a white stripe down the middle, the windscreen in front
    if a > 0.44:
        return BLACK
    if abs(c) < 0.2 and -0.4 < a < 0.35:
        return WHITE
    return MARK


def coach_plan(cab):
    """A train's carriage from above: a pale roof, its edges darker, vents along the middle,
    dark gangways at the ends; a cab has its yellow warning end and windscreen in front"""
    def plan(a, c):
        if cab and a > 0.46:
            return rgb('yellow')
        if cab and a > 0.42:
            return BLACK
        if a < -0.475 or (not cab and a > 0.475):
            return rgb('slate_dark')
        if abs(c) > 0.3:
            return rgb('silver')
        if abs(c) < 0.15 and (abs(a + 0.25) < 0.04 or abs(a - 0.1) < 0.04 or (not cab and abs(a - 0.35) < 0.04)):
            return rgb('flat')
        return rgb('flat_light')
    return plan


def boat_plan(frame, length):
    """A river cruiser seen from above, its bow pointed, the cabin's roof and windscreen in the
    middle, a wooden deck aft; and behind it its wake (frame 0 or 1: the wake's two looks).
    The plan runs from the end of the wake (a = -0.5) to the bow (a = 0.5): the hull is the
    front HULL of it."""
    hull = 17.0 / length
    stern = 0.5 - hull

    def plan(a, c):
        if a >= stern:
            h = (a - stern) / hull  # 0 at the stern, 1 at the bow
            half = 0.5 if h < 0.62 else 0.5 * (1 - (h - 0.62) / 0.38) ** 0.8
            if abs(c) > half:
                return None
            if abs(c) > half - 0.2:
                return MARK if h > 0.05 else rgb('white')
            if 0.3 < h < 0.62:
                return rgb('glass') if h > 0.55 else rgb('flat_light')
            if h <= 0.3:
                return rgb('wood')
            return rgb('white')
        # the wake: a V spreading back from the stern, and a trail down the middle
        d = (stern - a) / (stern + 0.5)  # 0 at the stern, 1 at its end
        spread = 0.5 + 1.2 * d
        if abs(abs(c) - spread) < 0.22:
            if (frame + int(d * 7)) % 2 == 0 or d < 0.25:
                return rgb('surf') if d < 0.6 else rgb('water_light')
        if abs(c) < 0.2 and d < 0.8 and (frame + int(d * 9)) % 3 != 2:
            return rgb('water_light')
        return None
    return plan


def airship(level_mpp, length_m=30.0, width_m=8.0):
    """The airship from above, at 16 headings: its envelope lit from the upper left as the map
    is, a band in the home side's colours (MARK) round its middle, the fins at its tail"""
    L, Wd = length_m / level_mpp, width_m / level_mpp
    light = np.array([-1.0, -1.0, 1.6])
    light /= np.linalg.norm(light)
    small = level_mpp > 1
    out = []
    for k in range(16):
        ang = k * math.pi / 8
        ca, sa = math.cos(ang), math.sin(ang)

        def plan(a, c, ca=ca, sa=sa):
            # the fins: beyond the envelope's sides at the tail, and along its top
            body = (a / 0.5) ** 2 + (c / 0.5 * 1.45) ** 2
            if body > 1:
                # swept back: wider towards the tail
                t = min(1.0, max(0.0, (-0.34 - a) / 0.12))
                if t > 0 and abs(c) < 0.5 / 1.45 + (0.5 - 0.5 / 1.45) * t:
                    return rgb('slate')
                return None
            if not small and a < -0.4 and abs(c) < 0.05:
                return rgb('slate')
            if 0.0 < a < (0.16 if small else 0.1):
                return MARK
            # the surface's normal (a spheroid), turned to the heading, against the light
            z = math.sqrt(max(0.0, 1 - body))
            nx, ny = a / 0.5 * 0.35, c / 0.5 * 1.45
            wx, wy = nx * ca - ny * sa, nx * sa + ny * ca
            n = np.array([wx, wy, z])
            n /= np.linalg.norm(n)
            d = float(n @ light)
            if d > 0.8:
                return rgb('white')
            if d > 0.55:
                return rgb('flat_light')
            if d > 0.25:
                return rgb('silver')
            return rgb('flat_dark')
        # (the fins reach out beyond the envelope: the plan is drawn wider than it is)
        a, cx, cy = raster(plan, L, Wd * 1.45 / 1.0, k, extent=L + 4)
        out.append(crop(a, cx, cy))
    return out


# ------------------------------------------------------------------ people, birds, dots, clouds
def fans():
    """Small groups of fans walking, seen from above: a head (hair, from above) over a shirt.
    MARK is the side's shirt; a few wear a coat or a jacket over it. Upright: they are not
    turned to the way they walk (kit.person)."""
    legend = {'h': rgb('wood_dark'), 'k': rgb('black'), 'b': rgb('field_wheat'), 'g': rgb('silver'), 's': rgb('skin'),
              'm': MARK, 'c': rgb('slate_dark'), 'j': rgb('blue'), 'w': rgb('white')}
    groups = [
        ['h.k', 'm.m'],
        ['b..', 'm.h', '..m'],
        ['k.h.', 'm.c.', '..s.', '..m.'],
        ['h.b', 'm.m', '.k.', '.j.'],
        ['h..k', 'm..m', '.g..', '.m..'],
        ['k.h.b', 'm.c.m', '..s..', '..m..'],
        ['.h..', '.m.k', 'b..m', 'm...'],
        ['h.k.g', 'm.m.w', '.b...', '.m...'],
    ]
    out = []
    for rows in groups:
        a = from_rows(rows, legend)
        h, w = a.shape[:2]
        out.append(crop(a, w / 2, h / 2))
    return out


def birds():
    """A bird in two beats of its wings (tinted: gulls white, starlings dark)"""
    out = []
    for rows in (['m.m', '.m.'], ['mmm', '...']):
        a = from_rows(rows, {'m': MARK})
        out.append(crop(a, 1.5, 1.0))
    return out


def dots():
    """The town level's traffic: a car one pixel, a bus two along its way (four ways)"""
    one = crop(from_rows(['m'], {'m': MARK}), 0.5, 0.5)
    two = []
    for rows in (['mm'], ['m.', '.m'], ['m', 'm'], ['.m', 'm.']):
        a = from_rows(rows, {'m': MARK})
        h, w = a.shape[:2]
        two.append(crop(a, 1.0 if w == 2 else 0.5, 1.0 if h == 2 else 0.5))
    return [one], two


def clouds():
    """Three clouds' densities (0 to 1 in alpha), each a few soft lumps, CLOUD_M metres a pixel"""
    out = []
    rng = np.random.default_rng(7)
    for w, h, lumps in ((44, 30, 6), (58, 36, 8), (34, 26, 5)):
        yy, xx = np.mgrid[0:h, 0:w] + 0.5
        d = np.zeros((h, w))
        for _ in range(lumps):
            cx = rng.uniform(0.3, 0.7) * w
            cy = rng.uniform(0.35, 0.65) * h
            r = rng.uniform(0.18, 0.3) * min(w, h * 1.4)
            q = np.hypot((xx - cx) / r, (yy - cy) / (r * 0.8))
            d = np.maximum(d, np.clip(2.6 - 2.6 * q, 0, 1))  # (a flat middle, an edge about a fifth of a lump wide)
        a = np.zeros((h + 2, w + 2, 4), dtype=np.uint8)
        a[1:-1, 1:-1, :3] = 255
        a[1:-1, 1:-1, 3] = np.round(np.clip(d, 0, 1) * 255).astype(np.uint8)
        out.append((a, (w + 2) / 2, (h + 2) / 2))
    return out


# ------------------------------------------------------------------ the sheet
def build():
    car_hand = {
        0: (CAR_0, {'b': MARK, 'k': BLACK}),
        2: (CAR_45, {'b': MARK, 'k': BLACK}),
    }
    kinds = [
        # name, level (1, 2; 0: clouds), pictures
        ('car', 1, sixteen(car_plan, 7, 3, hand=car_hand)),
        ('van', 1, sixteen(van_plan, 8, 3)),
        ('bus', 1, sixteen(bus_plan, 20, 4)),
        ('coach', 1, sixteen(coach_plan(False), 33, 5)[:8]),
        ('cab', 1, sixteen(coach_plan(True), 33, 5)),
        ('boat', 1, sixteen(boat_plan(0, 26), 26, 6, shadow=False, extent=28) + sixteen(boat_plan(1, 26), 26, 6, shadow=False, extent=28)),
        ('fans', 1, fans()),
        ('bird', 1, birds()),
        ('airship', 1, airship(MPP[0])),
        ('dot', 2, dots()[0]),
        ('dot2', 2, dots()[1]),
        ('airship2', 2, airship(MPP[1])),
        ('cloud', 0, clouds()),
    ]
    # shelf packing, tallest first
    items = []
    for name, lv, pics in kinds:
        for j, (a, cx, cy) in enumerate(pics):
            items.append((name, j, a, cx, cy))
    W = 512
    order = sorted(range(len(items)), key=lambda i: (-items[i][2].shape[0], -items[i][2].shape[1]))
    place = {}
    x = y = shelf = 0
    for i in order:
        a = items[i][2]
        h, w = a.shape[:2]
        if x + w > W:
            x, y, shelf = 0, y + shelf, 0
        place[i] = (x, y)
        x += w
        shelf = max(shelf, h)
    # (both sides a power of two: the game's build scales any other size to one, and blurs it)
    H = 1 << int(math.ceil(math.log2(max(y + shelf, 1))))
    sheet = np.zeros((H, W, 4), dtype=np.uint8)
    for i, (x, y) in place.items():
        a = items[i][2]
        sheet[y:y + a.shape[0], x:x + a.shape[1]] = a
    frames = []
    first = {}
    for i, (name, j, a, cx, cy) in enumerate(items):
        if name not in first:
            first[name] = len(frames)
        x, y = place[i]
        frames.append((x, y, a.shape[1], a.shape[0], cx, cy))
    counts = {name: len(pics) for name, _, pics in kinds}
    levels = {name: lv for name, lv, _ in kinds}
    return sheet, frames, first, counts, levels


TINTS = [
    # index from 0 (the game's tint numbers), name: the colour; home and away are the sides' kits at run time
    ('home', 'home'), ('away', 'away'),
    *[('car', c) for c in CAR_PAINT],
    ('bus', 'red'), ('bus', 'teal'), ('bus', 'blue'), ('bus', 'yellow'),
    ('van', 'white'), ('van', 'silver'), ('van', 'white'), ('van', 'blue'),
    ('boat', 'blue'), ('boat', 'red'), ('boat', 'teal'), ('boat', 'black'),
    ('gull', 'white'), ('starling', 'black'),
]


def write_lua(frames, first, counts, levels, size):
    lines = [
        '-- THE MOVING THINGS\' PICTURES: where each is on render/world_life.png. Made by',
        '-- tools/world/sprites.py with the picture; not to be edited (run it again).',
        '--   F          six numbers a picture: x, y (its top left corner on the sheet), w, h, and',
        '--              cx, cy (the point of it where the mover is, in its own pixels)',
        '--   first, n   a kind\'s first picture (counted from 1) and how many it has: a vehicle\'s',
        '--              16 headings (k: k x 22.5 degrees clockwise from the picture\'s right), a',
        '--              coach\'s 8 (it is the same either way round), a boat\'s 16 then 16 more',
        '--              (its wake\'s other look), the groups of fans, a bird\'s two beats',
        '--   level      the level whose pixels a kind is drawn in (0: a cloud, CLOUD_M metres a pixel)',
        '--   TINTS      the colours a MARK pixel is drawn in (0-based: the game\'s tint numbers),',
        '--              home and away replaced by the sides\' shirts',
        'return {',
        f'\tW = {size[0]}, H = {size[1]},',
        f'\tSHADOW_A = {SHADOW_A / 255:.4f},',
        f'\tCLOUD_M = {CLOUD_M},',
        '\tF = {',
    ]
    for f in frames:
        lines.append('\t\t' + ', '.join(f'{v:g}' for v in f) + ',')
    lines.append('\t},')
    lines.append('\tfirst = { ' + ', '.join(f'{k} = {first[k] + 1}' for k in first) + ' },')
    lines.append('\tn = { ' + ', '.join(f'{k} = {counts[k]}' for k in counts) + ' },')
    lines.append('\tlevel = { ' + ', '.join(f'{k} = {levels[k]}' for k in levels) + ' },')
    lines.append('\tTINTS = {')
    for kind, name in TINTS:
        r, g, b = COLOURS[INDEX[name]][1]
        lines.append(f'\t\t{{ "{kind}", {r / 255:.4f}, {g / 255:.4f}, {b / 255:.4f} }}, -- {name}')
    lines.append('\t},')
    lines.append('}')
    with open(LUA, 'w') as f:
        f.write('\n'.join(lines) + '\n')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--look', help='also write the sheet blown up 4 times on a dark ground')
    args = ap.parse_args()
    sheet, frames, first, counts, levels = build()
    Image.fromarray(sheet, 'RGBA').save(SHEET, optimize=True)
    write_lua(frames, first, counts, levels, (sheet.shape[1], sheet.shape[0]))
    print(f'{SHEET}: {sheet.shape[1]}x{sheet.shape[0]}, {len(frames)} pictures, {os.path.getsize(SHEET)} bytes')
    if args.look:
        bg = np.zeros_like(sheet)
        bg[..., :3] = (84, 88, 92)
        bg[..., 3] = 255
        a = sheet[..., 3:4].astype(np.float32) / 255
        rgbv = sheet[..., :3].astype(np.float32)
        mark = np.all(sheet == np.array(MARK, dtype=np.uint8), axis=-1)
        rgbv[mark] = (200, 58, 50)
        out = (rgbv * a + bg[..., :3] * (1 - a)).astype(np.uint8)
        Image.fromarray(out).resize((sheet.shape[1] * 4, sheet.shape[0] * 4), Image.NEAREST).save(args.look)


if __name__ == '__main__':
    main()
