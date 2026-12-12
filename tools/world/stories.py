"""
The small things at the streets level (L1) that make it worth zooming in: what is in the
gardens, the graves, the allotment sheds, the playground's swings, and the little stories
placed on real places from the map (a wedding at a real church, a five-a-side on a real
pitch...). All seeded: the same every run.

Each story is written down in `self.jokes` as (what, u, v) in pitch-axes metres, so
someone can find it.
"""
import math

import numpy as np

from canvas import Rng, dilate, distance, erode, hash1, hash2
from kit import CAR_PAINT, car, local_mask, oriented_box, person, put
from palette import C, SHADE

SHIRTS = ['red', 'blue', 'white', 'yellow', 'teal', 'orange', 'pink', 'black', 'home', 'away']


def _free(near, x, y, allowed=None):
    cv = near.cv
    if not (0 <= x < cv.size and 0 <= y < cv.size):
        return False
    c = cv.a[y, x]
    if allowed is None:
        allowed = (C('grass'), C('grass_mow'), C('rough'), C('rough_dark'))
    return c in allowed and not near.built[y, x] and not near.roads[y, x]


def sprite(cv, x, y, rows, legend, shadow=True):
    """Pixel rows with their top-left at (x, y); a one-pixel shadow down-right first."""
    if shadow:
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch in legend and ch not in 'w_':
                    c = cv.get_px(x + i + 1, y + j + 1)
                    if c > 0 and (j + 1 >= len(rows) or i + 1 >= len(row) or row[i + 1:i + 2] not in legend or rows[j + 1][i + 1:i + 2] not in legend):
                        cv.set_px(x + i + 1, y + j + 1, int(SHADE[c]))
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch in legend:
                cv.set_px(x + i, y + j, legend[ch])


# ------------------------------------------------------------------ gardens
def garden_things(near, houses, lab, plot):
    """In each house's plot: a patio by the back door, a shed at the far end, maybe a tree,
    a washing line, a trampoline, a paddling pool, a vegetable patch."""
    cv = near.cv
    ys, xs = np.nonzero(plot)
    if len(ys) == 0:
        return
    labels = lab[ys, xs]
    # distance of each garden pixel from its house
    houses_mask = np.zeros(cv.a.shape, dtype=bool)
    for b in houses:
        lm = local_mask(cv, b.rings)
        if lm is None:
            continue
        m, x0, y0 = lm
        h, w = m.shape
        houses_mask[y0:y0 + h, x0:x0 + w] |= m
    dist = distance(houses_mask, 60)
    dd = dist[ys, xs]
    order = np.lexsort((dd, labels))
    labels, ys, xs, dd = labels[order], ys[order], xs[order], dd[order]
    starts = np.flatnonzero(np.diff(np.concatenate([[-1], labels])))
    ends = np.concatenate([starts[1:], [len(labels)]])
    near.washing = []
    for s, e in zip(starts, ends):
        k = int(labels[s])
        n = e - s
        if n < 40:
            continue
        rng = Rng(k * 7919 + 17)
        far_y, far_x = ys[e - 1], xs[e - 1]
        b = houses[k - 1]
        # a shed at the far end
        if rng.random() < 0.55 and dd[e - 1] > 10:
            _shed(cv, far_x, far_y, plot, lab, k, rng)
        # a tree two thirds of the way down
        if rng.random() < 0.4 and n > 80:
            q = s + int(n * rng.uniform(0.5, 0.85))
            near.trees.add(xs[q] + 0.5, ys[q] + 0.5, rng.uniform(2.0, 3.5), 0 if rng.random() < 0.8 else 2)
        # a patio by the house
        if rng.random() < 0.45:
            pat = (dd[s:e] <= 3) & (dd[s:e] >= 1)
            cv.a[ys[s:e][pat], xs[s:e][pat]] = C('paving')
        r = rng.random()
        mid = s + int(n * 0.5)
        mx, my = xs[mid], ys[mid]
        if r < 0.22 and n > 60:
            # a washing line: a row of clothes on a line
            _washing(cv, mx, my, plot, lab, k, rng)
            near.washing.append((mx, my))
        elif r < 0.27:
            _trampoline(cv, mx, my)
        elif r < 0.30:
            _paddling_pool(cv, mx, my)
        elif r < 0.40 and n > 90:
            _veg_patch(cv, xs[s:e], ys[s:e], dd[s:e], rng)


def _shed(cv, x, y, plot, lab, k, rng):
    w, h = (3, 4) if rng.random() < 0.5 else (4, 3)
    x0, y0 = int(x) - w + 1, int(y) - h + 1
    for j in range(h):
        for i in range(w):
            xx, yy = x0 + i, y0 + j
            if not (0 <= xx < cv.size and 0 <= yy < cv.size) or lab[yy, xx] != k:
                return
    for j in range(h + 1):
        for i in range(w + 1):
            if i == w or j == h:
                c = cv.get_px(x0 + i, y0 + j)
                if c > 0:
                    cv.set_px(x0 + i, y0 + j, int(SHADE[c]))
    green = rng.random() < 0.25
    for j in range(h):
        for i in range(w):
            lit = (j < h // 2) if w >= h else (i < w // 2)
            c = (C('teal') if lit else C('tree')) if green else (C('wood') if lit else C('wood_dark'))
            cv.set_px(x0 + i, y0 + j, c)


def _washing(cv, x, y, plot, lab, k, rng):
    n = rng.randint(4, 7)
    cols = [rng.choice(['white', 'white', 'red', 'blue', 'yellow', 'pink', 'teal']) for _ in range(n)]
    horiz = rng.random() < 0.5
    for i in range(n + 2):
        xx, yy = (x - 1 + i, y) if horiz else (x, y - 1 + i)
        if not (0 <= xx < cv.size and 0 <= yy < cv.size) or lab[yy, xx] != k:
            return
    for i in range(n + 2):
        xx, yy = (x - 1 + i, y) if horiz else (x, y - 1 + i)
        if i in (0, n + 1):
            cv.set_px(xx, yy, C('silver'))
        else:
            cv.set_px(xx, yy, C(cols[i - 1]))
            sx, sy = (xx + 1, yy + 1)
            c = cv.get_px(sx, sy)
            if c > 0 and c not in (C('white'), C('red'), C('blue'), C('yellow'), C('pink'), C('teal')):
                cv.set_px(sx, sy, int(SHADE[c]))


def _trampoline(cv, x, y):
    rows = ['.kkk.', 'kbbbk', 'kbbbk', 'kbbbk', '.kkk.']
    sprite(cv, x - 2, y - 2, rows, {'k': C('black'), 'b': C('slate_dark')})


def _paddling_pool(cv, x, y):
    rows = ['.bbb.', 'bwwwb', 'bwwwb', '.bbb.']
    sprite(cv, x - 2, y - 2, rows, {'b': C('blue'), 'w': C('water_light')})


def _veg_patch(cv, xs, ys, dd, rng):
    far = dd > dd.max() * 0.6
    sel = far & (((xs + ys) % 3) != 0)
    cv.a[ys[sel], xs[sel]] = C('soil')
    rows = far & (((xs + ys) % 3) == 0)
    cv.a[ys[rows], xs[rows]] = C('tree_light')


# ------------------------------------------------------------------ cemeteries, allotments, playgrounds
def graves(near, lm, i, rings):
    from geo import min_area_rect
    cv = near.cv
    m, x0, y0 = lm
    inner = erode(m, 3)
    a = min_area_rect(rings[0])[0]
    h, w = m.shape
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.array([math.cos(a), -math.sin(a)])
    al = (xx + 0.5) * d[0] + (yy + 0.5) * d[1]
    ac = -(xx + 0.5) * d[1] + (yy + 0.5) * d[0]
    stone = inner & (np.floor(al).astype(int) % 3 == 0) & (np.floor(ac).astype(int) % 4 == 0) & (hash2(xx, yy, i & 0xffff) < 0.8)
    sh = np.zeros_like(stone)
    sh[1:, 1:] = stone[:-1, :-1]
    put(cv, sh & ~stone & m, x0, y0, C('grass_shade'))
    put(cv, stone, x0, y0, C('stone'))
    rng = Rng(i & 0xffffffff)
    cells = np.argwhere(inner)
    for q in range(max(1, len(cells) // 700)):
        j, k = cells[rng.randint(0, len(cells) - 1)]
        near.trees.add(x0 + k + 0.5, y0 + j + 0.5, rng.uniform(2.5, 4.0), 1)


def allotment_sheds(near, lm, i, a, pw, k, plot):
    cv = near.cv
    m, x0, y0 = lm
    rng = Rng(i & 0xffffffff)
    inner = erode(m, 3)
    cells = np.argwhere(inner)
    if len(cells) == 0:
        return
    for q in range(max(1, len(cells) // 500)):
        j, kk = cells[rng.randint(0, len(cells) - 1)]
        x, y = x0 + kk, y0 + j
        green = rng.random() < 0.3
        rows = ['ll', 'dd'] if rng.random() < 0.5 else ['ld', 'ld', 'ld']
        if rng.random() < 0.2:
            # a greenhouse
            sprite(cv, x, y, ['www', 'ggg', 'www'], {'w': C('white'), 'g': C('glass')})
        else:
            sprite(cv, x, y, rows, {'l': C('teal') if green else C('wood'), 'd': C('tree') if green else C('wood_dark')})
        if rng.random() < 0.3:
            # a water butt
            cv.set_px(x - 1, y + 1, C('black'))


def playground_kit(near, lm, i):
    """Swings, a slide and a roundabout on the playground's surface."""
    cv = near.cv
    m, x0, y0 = lm
    inner = erode(m, 4)
    cells = np.argwhere(inner)
    if len(cells) < 30:
        return
    rng = Rng(i & 0xffffffff)
    j, k = cells[len(cells) // 3]
    sprite(cv, x0 + k, y0 + j, ['r.....r', 'rrrrrrr', '.k...k.'], {'r': C('red'), 'k': C('black')})
    j, k = cells[(2 * len(cells)) // 3]
    sprite(cv, x0 + k, y0 + j, ['.yyy.', 'yybyy', 'ybbby', 'yybyy', '.yyy.'], {'y': C('yellow'), 'b': C('blue')})
    j, k = cells[len(cells) // 2]
    sprite(cv, x0 + k, y0 + j, ['bb', 'bs', 'bs', 'bs', '.s'], {'b': C('blue'), 's': C('silver')})


# ------------------------------------------------------------------ the stories
def _find_box(near, mask, w, h, pref=None, rng=None, pad=1):
    """Top-left (x, y) of a w x h box whose pixels (and a pad round them) are all in mask:
    nearest pref (pixels) if given, else one picked by rng. None if there is none."""
    from canvas import shift
    ok = mask.copy()
    for dx in range(-pad, w + pad):
        ok &= shift(mask, -dx, 0, False)
    ok2 = ok.copy()
    for dy in range(-pad, h + pad):
        ok2 &= shift(ok, 0, -dy, False)
    ys, xs = np.nonzero(ok2)
    if len(xs) == 0:
        return None
    if pref is not None:
        k = int(np.argmin((xs - pref[0]) ** 2 + (ys - pref[1]) ** 2))
    else:
        k = rng.randint(0, len(xs) - 1)
    return int(xs[k]), int(ys[k])


def _uv(cv, x, y):
    return round((x + 0.5 - 1024) * cv.mpp, 1), round((1024 - y - 0.5) * cv.mpp, 1)


def _soft(near):
    cv = near.cv
    m = np.isin(cv.a, [C('grass'), C('grass_mow'), C('rough'), C('rough_dark')])
    return m & ~near.built & ~near.roads & ~near.water & ~getattr(near, 'forecourt', np.zeros_like(m))


def _area_mask(near, pred, largest=True):
    """The pixels of the map area that passes pred (the largest one visible)."""
    cv = near.cv
    from canvas import area as ring_area
    best = None
    for t, rings, i in near.s.data.areas(pred):
        if not near.visible(rings[0]):
            continue
        a = abs(ring_area(rings[0]))
        if best is None or a > best[0]:
            best = (a, t, rings, i)
    if best is None:
        return None, None
    m = cv.arr(cv.mask_rings(best[2]))
    return m, best


def tell(near, jokes):
    """At least ten small stories, each on a real place where the map has one."""
    cv = near.cv
    rng = Rng(4242)
    soft = _soft(near)
    centre = lambda rings: cv.pt(*np.asarray(rings[0]).mean(axis=0))

    # 1. a wedding outside a church: bride, groom, guests in two rows, confetti, the car
    m, best = _area_mask(near, lambda t: t.get('building') in ('church', 'chapel') and t.get('amenity') == 'place_of_worship')
    if best:
        cx, cy = centre(best[2])
        p = _find_box(near, soft | (cv.a == C('paving')) | (cv.a == C('pavement')), 15, 13, pref=(cx + 10, cy + 10), pad=0)
        if p:
            x, y = p
            # guests in two rows either side of the path, the couple at its head, confetti
            rows = ['.p.....y.....w.',
                    '...y.p...w.p...',
                    'p.r.b.t.o.k.y..',
                    '..k.k.s.s.r.b.p',
                    '.......sk......',
                    'w......wk.....y',
                    '.......ww......',
                    '..y...www......',
                    '.....wwww..p...',
                    'p.o.r.....t.b..',
                    '..k.y.s.s.k.k..',
                    '.....p.....w...',
                    '..w......y....p']
            sprite(cv, x, y, rows, {'p': C('pink'), 'y': C('yellow'), 'w': C('white'), 'r': C('red'), 'b': C('blue'),
                                    'k': C('black'), 's': C('skin'), 't': C('teal'), 'o': C('orange')}, shadow=False)
            jokes.append((f'a wedding outside {best[1].get("name", "the church")}', *_uv(cv, x + 7, y + 5)))

    # 2. a five-a-side on a real small pitch
    m, best = _area_mask(near, lambda t: t.get('leisure') == 'pitch' and 'soccer' in t.get('sport', '') and t.get('name') is None)
    if best:
        cx, cy = centre(best[2])
        r2 = Rng(55)
        for k in range(10):
            ang = k / 10 * 2 * math.pi + r2.uniform(-0.3, 0.3)
            rad = r2.uniform(4, 16)
            x, y = int(cx + math.cos(ang) * rad * 1.4), int(cy + math.sin(ang) * rad)
            person(cv, x, y, 'orange' if k % 2 else 'blue', 'black' if r2.random() < 0.4 else None)
        cv.set_px(int(cx) + 2, int(cy) + 1, C('white'))
        jokes.append(('a five-a-side game on the small pitch', *_uv(cv, cx, cy)))

    # 3. cows that have got onto the scrub (or a meadow, a field)
    m, best = _area_mask(near, lambda t: t.get('landuse') in ('meadow', 'farmland') or t.get('natural') in ('grassland', 'scrub'))
    if best:
        cx, cy = centre(best[2])
        cow = ['wkwwk', 'wwkwwk']
        cow_l = ['kwwkw', 'kwwkww'[::-1]]
        n = 0
        first = None
        r2 = Rng(77)
        allowed = m & np.isin(cv.a, [C('rough'), C('rough_dark'), C('grass'), C('grass_mow'), C('yellow'), C('white')]) & ~near.built
        for q in range(40):
            p = _find_box(near, allowed, 6, 2, rng=r2, pad=1)
            if not p:
                break
            x, y = p
            sprite(cv, x, y, cow if r2.random() < 0.5 else ['kwwkw', 'kwwkww'], {'w': C('white'), 'k': C('black')})
            allowed[y - 2:y + 4, x - 2:x + 8] = False
            first = first or (x, y)
            n += 1
            if n == 6:
                break
        if n:
            jokes.append((f'{n} cows on the rough ground', *_uv(cv, *first)))

    # 4. a street party: a terraced street closed, a long table, bunting across
    street = _party_street(near)
    if street is not None:
        r = street
        from near import _offset
        from canvas import resample, length as plen
        pts = r.pts
        L = plen(pts)
        q, d = resample(pts, cv.mpp)
        a0, a1 = int(len(q) * 0.15), int(len(q) * 0.85)
        flags = ['red', 'yellow', 'blue', 'white', 'home', 'teal']
        for k in range(a0, a1):
            n = np.array([-d[k][1], d[k][0]])
            # the trestle tables down the middle, two pixels wide, a white cloth
            for s_ in (-0.3, 0.3):
                cv.set_px(*cv.pt(*(q[k] + n * s_)), C('white'))
            # everyone sat along both sides: a head nearer the table, shoulders behind
            if k % 2 == 0 and (k // 2) % 7 != 3:
                for side in (-1, 1):
                    cv.set_px(*cv.pt(*(q[k] + n * side * 1.0)), C(rng.choice(['skin', 'skin', 'black', 'wood_dark'])))
                    cv.set_px(*cv.pt(*(q[k] + n * side * 1.6)), C(rng.choice(SHIRTS)))
            # bunting from house to house every few metres
            if (k - a0) % 14 == 7:
                span = r.width / 2 + r.pave + 1.5
                for j, t in enumerate(np.arange(-span, span, cv.mpp)):
                    cv.set_px(*cv.pt(*(q[k] + n * t + d[k] * 0.3 * math.sin(j))), C(flags[j % len(flags)]))
        for k in (a0 - 3, a1 + 3):
            k = min(max(k, 0), len(q) - 1)
            n = np.array([-d[k][1], d[k][0]])
            for j, t in enumerate(np.arange(-r.width / 2, r.width / 2, cv.mpp)):
                cv.set_px(*cv.pt(*(q[k] + n * t)), C('red') if j % 2 else C('white'))
        mid = q[len(q) // 2]
        jokes.append((f'a street party on {r.name or "a terraced street"}', round(float(mid[0]), 1), round(float(mid[1]), 1)))
        near.party = r

    # 5. a cat on a ridge
    cat = _cat(near, jokes)

    # 6. a washing line of home shirts in the garden nearest the ground
    lines = [p for p in getattr(near, 'washing', []) if not near.forecourt[p[1], p[0]] and not near.forecourt[p[1], min(p[0] + 5, cv.size - 1)]]
    if lines:
        wx, wy = min(lines, key=lambda p: (p[0] - 1024) ** 2 + (p[1] - 1024) ** 2)
        for i in range(5):
            cv.set_px(wx + i, wy, C('home') if i % 2 == 0 else C('white'))
        jokes.append(('a washing line of home shirts', *_uv(cv, wx + 2, wy)))

    # 7. swans on the river, 8. a fisherman on the bank, and boats moored along it
    _river_stories(near, jokes)

    # 9. a bonfire with people round it on a green
    for pred in (lambda t: t.get('landuse') == 'grass' and t.get('name') is not None,
                 lambda t: t.get('landuse') in ('grass', 'recreation_ground') or t.get('leisure') == 'park'):
        m, best = _area_mask(near, pred)
        p = None
        if best:
            cx, cy = centre(best[2])
            p = _find_box(near, soft & m, 7, 7, pref=(cx, cy))
        if p:
            break
    if best:
        if p:
            x, y = p
            sprite(cv, x, y, ['...s...', '..s.s..', '.r...b.', '..ryr..', '.oyyo..', '..ror.y', '.k...p.'],
                   {'s': C('silver'), 'r': C('red'), 'y': C('yellow'), 'o': C('orange'), 'b': C('blue'), 'k': C('black'), 'p': C('pink')}, shadow=False)
            jokes.append((f'a bonfire on {best[1].get("name", "the green")}', *_uv(cv, x + 3, y + 4)))

    # 10. the queue at the chip shop
    m, best = _area_mask(near, lambda t: t.get('cuisine') == 'fish_and_chips')
    if best:
        cx, cy = centre(best[2])
        pav = np.isin(cv.a, [C('pavement'), C('kerb'), C('paving')])
        ys, xs = np.nonzero(pav[int(cy) - 20:int(cy) + 20, int(cx) - 20:int(cx) + 20])
        if len(xs):
            xs, ys = xs + int(cx) - 20, ys + int(cy) - 20
            k0 = int(np.argmin((xs - cx) ** 2 + (ys - cy) ** 2))
            # along the pavement: its main direction near the shop
            P = np.stack([xs - xs[k0], ys - ys[k0]], axis=1).astype(float)
            sel = np.hypot(P[:, 0], P[:, 1]) < 14
            u, s_, vt = np.linalg.svd(P[sel] - P[sel].mean(axis=0), full_matrices=False)
            dirn = vt[0]
            for i in range(7):
                x = int(round(xs[k0] + dirn[0] * i * 2))
                y = int(round(ys[k0] + dirn[1] * i * 2))
                if pav[y, x] if 0 <= y < cv.size and 0 <= x < cv.size else False:
                    person(cv, x, y - 1, rng.choice(SHIRTS), rng.choice(['black', None, None]))
            jokes.append((f'a queue at {best[1].get("name", "the chip shop")}', *_uv(cv, xs[k0], ys[k0])))

    # 11. a lost ball on a flat roof near the ground
    flat = near.built & np.isin(cv.a, [C('flat'), C('flat_light')])
    ys, xs = np.nonzero(flat & ~dilate(~flat, 2))
    if len(xs):
        k = int(np.argmin((xs - 1024) ** 2 + (ys - 1024) ** 2 + ((xs - 1024) ** 2 + (ys - 1024) ** 2 < 230 ** 2) * 10 ** 9))
        x, y = int(xs[k]), int(ys[k])
        cv.set_px(x, y, C('white'))
        cv.set_px(x + 1, y + 1, int(SHADE[cv.a[y + 1, x + 1]]))
        jokes.append(('a football lost on a roof', *_uv(cv, x, y)))

    # 12. an ice-cream van by the playground, children queueing
    m, best = _area_mask(near, lambda t: t.get('leisure') == 'playground')
    if best:
        cx, cy = centre(best[2])
        road = near.roads & (cv.a == C('tarmac'))
        p = _find_box(near, road, 4, 7, pref=(cx, cy), pad=0)
        if p:
            x, y = p
            sprite(cv, x, y, ['wwww', 'kkkk', 'wwww', 'pppp', 'wwww', 'wwww', 'wpww'], {'w': C('white'), 'k': C('black'), 'p': C('pink')})
            for i in range(4):
                person(cv, x + 5, y + 1 + i * 2, rng.choice(SHIRTS))
            jokes.append(('an ice-cream van by the playground', *_uv(cv, x + 2, y + 3)))

    # 13. a picnic on a green, 14. a dog chasing a ball
    m, best = _area_mask(near, lambda t: t.get('leisure') == 'park' or t.get('landuse') == 'village_green')
    if best:
        cx, cy = centre(best[2])
        p = _find_box(near, soft & m, 6, 5, pref=(cx - 4, cy - 4))
        if p:
            x, y = p
            sprite(cv, x, y, ['rwrw..', 'wrwrs.', 'rwrwo.', 'wrwr..', '.k....'],
                   {'r': C('red'), 'w': C('white'), 's': C('skin'), 'o': C('orange'), 'k': C('wood_dark')}, shadow=False)
            person(cv, x - 1, y + 1, 'yellow')
            jokes.append(('a picnic on the green', *_uv(cv, x + 2, y + 2)))
        p = _find_box(near, soft & m, 8, 3, pref=(cx + 10, cy + 6))
        if p:
            x, y = p
            person(cv, x, y, 'teal', 'black')
            sprite(cv, x + 4, y + 1, ['ww.k'], {'w': C('wood'), 'k': C('white')}, shadow=False)
            cv.set_px(x + 1, y + 1, C('black'))
            jokes.append(('a dog after a ball', *_uv(cv, x + 4, y + 1)))

    # 15. a child in a paddling pool
    ys, xs = np.nonzero((cv.a == C('water_light')) & near.gardens)
    if len(xs):
        k = len(xs) // 2
        cv.set_px(int(xs[k]), int(ys[k]), C('skin'))
        jokes.append(('a child in a paddling pool', *_uv(cv, xs[k], ys[k])))

    # 16. canoes at the boat hire's pier
    for t, p, i in near.s.data.lines(lambda t: t.get('man_made') == 'pier'):
        if not near.visible(p):
            continue
        pm = cv.arr(cv.mask_lines([p], max(2, 2.0 / cv.mpp)))
        cv.fill(pm, C('wood'))
        ys, xs = np.nonzero(pm)
        if len(xs):
            x, y = int(xs.mean()), int(ys.mean())
            for k, col in enumerate(['red', 'yellow', 'teal']):
                cx_, cy_ = x + 3 + k * 2, y + 2
                for j in range(5):
                    if 0 <= cy_ + j - 2 < cv.size and near.water[cy_ + j - 2, cx_]:
                        cv.set_px(cx_, cy_ + j - 2, C(col))
            jokes.append(('canoes at the boat hire\'s pier', *_uv(cv, x, y)))
        break


def _party_street(near):
    """A residential street lined with houses on both sides, about 80 to 220 m long."""
    from canvas import length as plen
    from scene import HOUSE_TYPES
    cv = near.cv
    best = None
    houses = [b for b in near.s.buildings if b.tags.get('building') in HOUSE_TYPES | {'terrace'} and near.visible(b.rings[0])]
    if not houses:
        return None
    hc = np.array([b.centre for b in houses])
    for r in near.s.roads:
        if r.tags.get('highway') not in ('residential', 'living_street') or not near.visible(r.pts):
            continue
        L = plen(r.pts)
        if not 70 < L < 240:
            continue
        p = r.pts
        if np.abs(p).max() > near.half * 0.9:
            continue
        # houses near the road on each side
        d = hc[:, None, :] - p[None, :, :]
        dist = np.hypot(d[..., 0], d[..., 1]).min(axis=1)
        n = int((dist < 16).sum())
        score = n / L
        if best is None or score > best[0]:
            best = (score, r)
    return best[1] if best else None


def _cat(near, jokes):
    """A black cat walking a terrace's ridge."""
    cv = near.cv
    party = getattr(near, 'party', None)
    cands = [b for b in near.s.buildings if b.kind == 'gabled' and b.block and b.block['n'] > 3 and near.visible(b.rings[0])]
    if not cands:
        return
    pref = np.array(party.pts.mean(axis=0)) if party is not None else np.array([0.0, 0.0])
    cands.sort(key=lambda b: (np.hypot(*(np.array(b.centre) - pref)), b.id))
    b = cands[len(cands) // 6 if party is None else 2]
    x, y = cv.pt(*b.centre)
    x, y = int(x), int(y)
    a = b.block['axis']
    dx, dy = math.cos(a), -math.sin(a)
    for k in range(2):
        cv.set_px(int(round(x + dx * k)), int(round(y + dy * k)), C('black'))
    cv.set_px(int(round(x - dx)), int(round(y - dy)) + 1, C('black'))  # the tail, hanging
    jokes.append(('a black cat walking a ridge', *_uv(cv, x, y)))


def _river_stories(near, jokes):
    """Swans on the water, a fisherman with his umbrella on the bank, boats moored along it."""
    cv = near.cv
    wt = near.water
    if not wt.any():
        return
    rng = Rng(909)
    deep = wt & ~dilate(~wt, 4)
    bank_land = dilate(wt, 2) & ~wt & _soft(near) | dilate(wt, 2) & ~wt & np.isin(cv.a, [C('mud'), C('reed')])
    # swans: a family, the young grey
    p = _find_box(near, deep, 10, 4, pref=(1250, 1300))
    if p:
        x, y = p
        sprite(cv, x, y, ['kw.......', '.www..oy.', '..ww..ss.'], {'w': C('white'), 'k': C('orange'), 'o': C('black'), 'y': C('silver'), 's': C('silver')}, shadow=False)
        cv.set_px(x + 4, y + 1, C('water_light'))
        cv.set_px(x + 5, y + 2, C('water_light'))
        jokes.append(('swans and a cygnet on the river', *_uv(cv, x + 3, y + 1)))
    # a fisherman: umbrella, the man, his line out over the water
    p = _find_box(near, bank_land & ~near.roads, 3, 3, pref=(700, 1350), pad=0)
    if p:
        x, y = p
        sprite(cv, x, y, ['.g.', 'ggG', '.G.'], {'g': C('tree_light'), 'G': C('tree')})
        person(cv, x + 3, y + 1, 'teal', 'black')
        # the rod out over the nearest water
        ys, xs = np.nonzero(wt[y - 12:y + 12, x - 12:x + 12])
        if len(xs):
            k = int(np.argmin((xs - 12) ** 2 + (ys - 12) ** 2))
            tx, ty = xs[k] + x - 12, ys[k] + y - 12
            for t in np.linspace(0, 1, 7):
                cv.set_px(int(round(x + 3 + (tx - x - 3) * t * 1.4)), int(round(y + 1 + (ty - y - 1) * t * 1.4)), C('silver'))
            cv.set_px(int(round(x + 3 + (tx - x - 3) * 1.4)), int(round(y + 1 + (ty - y - 1) * 1.4)), C('red'))
        jokes.append(('a fisherman under his umbrella', *_uv(cv, x + 1, y + 1)))
    # boats moored at the edge of the water, along it
    edge_w = wt & dilate(~wt, 2) & ~dilate(~wt, 1)
    ys, xs = np.nonzero(edge_w & (cv.xx % 37 == 0))
    n = 0
    for k in range(len(xs)):
        if n >= 9:
            break
        x, y = int(xs[k]), int(ys[k])
        if rng.random() > 0.5:
            continue
        # the bank's direction here: along the water's edge
        win = wt[max(y - 6, 0):y + 7, max(x - 6, 0):x + 7]
        gy, gx = np.gradient(win.astype(float))
        g = np.array([gx.mean(), gy.mean()])
        if np.hypot(*g) < 1e-6:
            continue
        along = math.atan2(g[0], -g[1])
        narrow = rng.random() < 0.5
        L, W = (int(14 / cv.mpp * 0.6), 3) if narrow else (int(8 / cv.mpp * 0.6), 4)
        from kit import oriented_box
        bx, by, al, ac = oriented_box(cv, x + 0.5 + g[0] / np.hypot(*g) * 2.5, y + 0.5 + g[1] / np.hypot(*g) * 2.5, along, L, W)
        if not all(wt[yy, xx_] for xx_, yy in zip(bx, by) if 0 <= yy < cv.size and 0 <= xx_ < cv.size):
            continue
        hull = C(rng.choice(['red', 'teal', 'blue'])) if narrow else C('white')
        for xx_, yy, a_, c_ in zip(bx, by, al, ac):
            if narrow:
                col = hull if abs(c_) > 0.25 or abs(a_) > 0.4 else C('wood')
            else:
                col = C('white') if abs(a_) > 0.1 or abs(c_) > 0.3 else C('glass')
            cv.set_px(xx_, yy, col)
        n += 1
    if n:
        jokes.append((f'{n} boats moored along the river', *_uv(cv, int(xs[0]), int(ys[0]))))
