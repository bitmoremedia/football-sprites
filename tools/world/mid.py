"""
The middle levels, from OpenStreetMap: the city (L3, 9.6 m a pixel) and the county (L4,
38.4 m a pixel). Fewer, bolder shapes than the near levels, in the same colours: land use
as flat fields of colour, woods as canopy, every house a single roof pixel (L3) or a town
as blocks of roofs between pale streets (L4), the main roads, the railway, the water, the
coast.
"""
import math

import numpy as np

from canvas import Canvas, Rng, dilate, distance, edge, erode, hash1, hash2, length, shift
from common import coast_land, fbm, join_lines, marker, paint_sea, town_cluster, town_texture, value_noise
from far import TEMPERATE, temperate_texture
from geo import MPP, SIZE, pixel_centres_uv
from kit import local_mask, put
from palette import C, SHADE
from scene import cover_kind
import stadium

CROPS = ['field_wheat', 'field_barley', 'field_plough', 'rough', 'field_rape']
# how often each crop is sown: rape's yellow is loud, so it is rare


def crop(i):
    k = hash1(i, 5)
    return 'field_wheat' if k < 0.25 else 'field_barley' if k < 0.5 else 'field_plough' if k < 0.65 else 'rough' if k < 0.95 else 'field_rape'


def _visible(pts, half, pad=0):
    p = np.asarray(pts)
    h = half + pad
    return not (p[:, 0].max() < -h or p[:, 0].min() > h or p[:, 1].max() < -h or p[:, 1].min() > h)


def wood_texture(cv, m):
    """Canopy: dark rim on the lower right, light on the upper left, speckled crowns."""
    k = hash2(cv.xx % 61, cv.yy % 59, 201)
    tex = np.where(k < 0.25, C('tree_dark'), np.where(k > 0.85, C('tree_light'), C('tree'))).astype(np.uint8)
    cv.fill(m, tex)
    out = ~m
    cv.fill(m & (shift(out, -1, -1) | shift(out, -1, 0) | shift(out, 0, -1)), C('tree_dark'))
    cv.fill(m & (shift(out, 1, 1) | shift(out, 1, 0) | shift(out, 0, 1)) & ~(shift(out, -1, -1)), C('tree_light'))
    # a short shadow on the ground beyond the lower right edge
    cv.shade(shift(m, 1, 1) & ~m)


def water_texture(cv, m):
    cv.fill(m, C('water'))
    lip = m & (shift(~m, 1, 1) | shift(~m, 1, 0) | shift(~m, 0, 1))
    cv.fill(lip, C('water_shade'))
    rip = m & ~lip & (hash2(cv.xx // 3 % 29, cv.yy % 31, 213) < 0.05) & (cv.xx % 3 != 0)
    cv.fill(rip, C('water_light'))


# ------------------------------------------------------------------ L3: the city
def paint_l3(frame, data, log, scene=None):
    mpp = MPP[2]
    half = mpp * SIZE / 2
    cv = Canvas(mpp, fill=C('grass'))
    cv.fill(cv.speckle(0.03, 101, period=32), C('grass_mow'))  # sparse: at this size a speckle costs more than it shows
    areas = []
    for t, rings, i in data.areas(lambda t: True):
        k = cover_kind(t)
        if t.get('aeroway') in ('aerodrome',):
            k = 'meadow'
        if t.get('aeroway') in ('apron',):
            k = 'apron'
        if k and _visible(rings[0], half):
            from canvas import area
            areas.append((abs(area(rings[0])), k, t, rings, i))
    areas.sort(key=lambda a: (-a[0], a[4]))
    water = np.zeros(cv.a.shape, dtype=bool)
    built = np.zeros(cv.a.shape, dtype=bool)
    woods = np.zeros(cv.a.shape, dtype=bool)
    for a, k, t, rings, i in areas:
        if a < mpp * mpp:
            continue
        lm = local_mask(cv, rings)
        if lm is None:
            continue
        m, x0, y0 = lm
        h, w = m.shape
        if k == 'water':
            water[y0:y0 + h, x0:x0 + w] |= m
            put(cv, m, x0, y0, C('water'))
        elif k == 'wood':
            woods[y0:y0 + h, x0:x0 + w] |= m
            put(cv, m, x0, y0, C('tree'))
        elif k == 'farmland':
            put(cv, m, x0, y0, C(crop(i)))
            put(cv, m & ~erode(m, 1, diag=False), x0, y0, C('hedge'))
        elif k in ('meadow', 'scrub', 'wetland'):
            put(cv, m, x0, y0, C('rough'))
        elif k in ('park', 'cemetery', 'school', 'residential', 'pitch', 'stadium'):
            put(cv, m, x0, y0, C('grass_mow') if k in ('pitch', 'residential') else C('grass'))
            if k == 'residential':
                built[y0:y0 + h, x0:x0 + w] |= m
        elif k == 'allotments':
            yy, xx = np.mgrid[y0:y0 + h, x0:x0 + w]
            put(cv, m, x0, y0, np.where((xx + yy) % 2 == 0, C('soil'), C('tree_light')).astype(np.uint8))
        elif k in ('yard', 'apron'):
            put(cv, m, x0, y0, C('tarmac_light'))
            built[y0:y0 + h, x0:x0 + w] |= m
        elif k == 'parking':
            put(cv, m, x0, y0, C('tarmac'))
        elif k == 'railway':
            put(cv, m, x0, y0, C('ballast'))
        elif k in ('construction',):
            put(cv, m, x0, y0, C('gravel'))
        elif k == 'paved':
            put(cv, m, x0, y0, C('paving'))
        elif k == 'sand':
            put(cv, m, x0, y0, C('sand'))
        elif k == 'pool':
            put(cv, m, x0, y0, C('water_light'))
    # rivers drawn as lines where they are wide enough
    for t, p, i in data.lines(lambda t: t.get('waterway') in ('river', 'canal')):
        if not _visible(p, half, 50):
            continue
        w = 20.0
        try:
            w = float(t.get('width', w))
        except ValueError:
            pass
        m = cv.arr(cv.mask_lines([p], max(1, w / mpp)))
        water |= m
    water_texture(cv, water)
    wood_texture(cv, woods & ~water)
    # big buildings in the town level's square as their real shapes, flat roofs as there
    near_half = MPP[1] * SIZE / 2
    if scene is not None:
        from kit import paint_roof
        for b in scene.buildings:
            if b.area >= 400 and b.kind in ('flat', 'stadium', 'greenhouse', 'church') and _visible(b.rings[0], half):
                shadow = local_mask(cv, b.rings, pad=1)
                if shadow is not None:
                    m, x0, y0 = shadow
                    hh, ww = m.shape
                    cv.shade(_sh(cv, m, x0, y0))
                paint_roof(cv, b, False)
    # every house a roof pixel; a building's colour is the roof the town level gives it
    roofs = []
    for wid, w in data.ways.items():
        if 'building' in w['tags'] and len(w['pts']) == 1:
            roofs.append((wid, w['pts'][0], w['tags'].get('building')))
    roofs.sort()
    for wid, (u, v), bt in roofs:
        x, y = cv.pt(u, v)
        xi, yi = int(x), int(y)
        if not (0 <= xi < cv.size and 0 <= yi < cv.size) or water[yi, xi]:
            continue
        h = hash1(wid, 7)
        if xi + 1 >= cv.size or yi + 1 >= cv.size:
            continue
        if bt in ('industrial', 'warehouse', 'retail', 'commercial', 'office', 'school', 'apartments', 'hospital', 'supermarket', 'factory'):
            if scene is not None and abs(u) < near_half and abs(v) < near_half:
                continue
            # a big building out of the town level's square: a flat roof two pixels square
            cv.a[yi:yi + 2, xi:xi + 2] = C('flat')
            cv.a[yi + 1, xi:xi + 2] = C('flat_dark')
            continue
        # a house: its roof's lit slope and its shaded one, side by side
        lit, dark = (C('tile'), C('tile_dark')) if h < 0.5 else (C('slate'), C('slate_dark')) if h < 0.84 else (C('tile_brown'), C('tile_brown_dark'))
        if cv.a[yi, xi] in (C('flat'), C('flat_dark'), C('flat_light'), C('glass'), C('white')):
            continue
        cv.a[yi, xi] = lit
        grassy = (C('grass'), C('grass_mow'), C('grass_shade'))
        if cv.a[yi, xi + 1] in grassy:
            cv.a[yi, xi + 1] = dark
        if cv.a[yi + 1, xi + 1] in grassy:
            cv.a[yi + 1, xi + 1] = C('grass_shade')
    # roads: the town's streets a pixel wide, the main roads wider
    _roads(cv, data, half, {'motorway': 3, 'trunk': 3, 'primary': 2, 'secondary': 2, 'tertiary': 1, 'unclassified': 1,
                            'residential': 1, 'living_street': 1, 'motorway_link': 1, 'trunk_link': 1, 'primary_link': 1,
                            'secondary_link': 1, 'tertiary_link': 1, 'pedestrian': 1}, water)
    _rail(cv, data, half, water)
    _runways(cv, data, half)
    stadium.icon_small(cv, stadium.ICON_L3, stadium.ICON_L3_PITCH, 431)
    log('L3: OpenStreetMap')
    return cv


def _sh(cv, m, x0, y0):
    """A building's one-pixel shadow down and to the right, as a mask of the canvas."""
    out = np.zeros(cv.a.shape, dtype=bool)
    hh, ww = m.shape
    s = np.zeros_like(m)
    s[1:, 1:] = m[:-1, :-1]
    out[y0:y0 + hh, x0:x0 + ww] = s & ~m
    return out


def _roads(cv, data, half, widths, water, colour='tarmac'):
    order = ['pedestrian', 'living_street', 'residential', 'unclassified', 'tertiary_link', 'secondary_link', 'primary_link',
             'trunk_link', 'motorway_link', 'tertiary', 'secondary', 'primary', 'trunk', 'motorway']
    byc = {}
    for t, p, i in data.lines(lambda t: t.get('highway') in widths):
        if t.get('tunnel') in ('yes',) or not _visible(p, half, 30):
            continue
        byc.setdefault(t['highway'], []).append(p)
    main = cv.new_mask()
    for h in order:
        if h not in byc:
            continue
        w = widths[h]
        m = cv.arr(cv.mask_lines(byc[h], w, round_=w >= 3))
        if w >= 2:
            cv.mask_lines(byc[h], w + 2, img=main, round_=False)
        cv.fill(m, C(colour) if h != 'pedestrian' else C('paving'))
    mm = cv.arr(main)
    road = np.isin(cv.a, [C('tarmac')])
    # main roads get a pale verge line so they read over the town
    cv.fill(mm & ~road & ~water & np.isin(cv.a, [C('grass'), C('grass_mow'), C('grass_shade'), C('rough')] + [C(c) for c in CROPS]), C('pavement'))


def _rail(cv, data, half, water):
    lines = [p for t, p, i in data.lines(lambda t: t.get('railway') == 'rail' and t.get('service') not in ('yard', 'siding', 'spur', 'crossover'))
             if _visible(p, half, 30)]
    if not lines:
        return
    m = cv.arr(cv.mask_lines(lines, 2 if cv.mpp < 20 else 1, round_=False))
    cv.fill(m, C('ballast'))
    one = cv.arr(cv.mask_lines(lines, 1, round_=False))
    cv.fill(one & ((cv.xx + cv.yy) % 2 == 0), C('sleeper'))


def _runways(cv, data, half):
    for t, p, i in data.lines(lambda t: t.get('aeroway') == 'runway'):
        if not _visible(p, half):
            continue
        w = 45.0
        try:
            w = float(t.get('width', w))
        except ValueError:
            pass
        cv.fill(cv.arr(cv.mask_lines([p], max(1, w / cv.mpp), round_=False)), C('tarmac_light'))
        if w / cv.mpp >= 3:
            c = cv.arr(cv.mask_lines([p], 1, round_=False))
            cv.fill(c & ((cv.xx + cv.yy) % 4 < 2), C('paint'))


# ------------------------------------------------------------------ L4: the county
def paint_l4(frame, data, log):
    mpp = MPP[3]
    half = mpp * SIZE / 2
    cv = Canvas(mpp, fill=C('rough'))
    # the land's own patchwork of fields, hedged
    fields = _patchwork(cv)
    cv.a[:] = fields
    # coast and sea
    from fetch import natural_earth
    from common import ne_rings_uv
    ne_land = cv.arr(cv.mask_rings(ne_rings_uv(frame, natural_earth('ne_10m_land'), half, 0.01)))
    coast = [p for t, p, i in data.lines(lambda t: t.get('natural') == 'coastline')]
    if coast:
        land = coast_land(cv, join_lines(coast, eps=1.0), fallback=ne_land)
        log('L4: coast from OpenStreetMap')
    else:
        land = ne_land
        log('L4: coast from Natural Earth 10m')
    # with the Natural Earth fallback, the middle (L3's square) is the city's own data
    inner = None
    if getattr(data, 'inner_half', None):
        u, v = pixel_centres_uv(mpp)
        inner = (np.abs(u) < data.inner_half) & (np.abs(v) < data.inner_half)
    water = np.zeros(cv.a.shape, dtype=bool)
    woods = np.zeros(cv.a.shape, dtype=bool)
    towns = np.zeros(cv.a.shape, dtype=bool)
    wet = np.zeros(cv.a.shape, dtype=bool)
    sand = np.zeros(cv.a.shape, dtype=bool)
    for t, rings, i in data.areas(lambda t: True):
        if not _visible(rings[0], half):
            continue
        k = cover_kind(t)
        if k is None:
            continue
        lm = local_mask(cv, rings)
        if lm is None:
            continue
        m, x0, y0 = lm
        h, w = m.shape
        if t.get('source') == 'ne' and inner is not None:
            m = m & ~inner[y0:y0 + h, x0:x0 + w]
        tgt = {'water': water, 'wood': woods, 'residential': towns, 'yard': towns, 'wetland': wet, 'sand': sand}.get(k)
        if tgt is not None:
            tgt[y0:y0 + h, x0:x0 + w] |= m
    for t, p, i in data.lines(lambda t: t.get('waterway') in ('river', 'canal')):
        if not _visible(p, half, 100):
            continue
        w = 15.0
        try:
            w = float(t.get('width', w))
        except ValueError:
            pass
        water |= cv.arr(cv.mask_lines([p], max(1, w / mpp), round_=False))
    if inner is not None or not woods.any():
        # no woods in the data (Natural Earth has none): the region level's own, so they agree
        from far import woods_of
        u, v = pixel_centres_uv(mpp)
        nw = woods_of(u, v, (9000,))
        if inner is not None:
            # whole woods only, none cut straight by the edge of the city's data
            from canvas import components
            lab, n = components(nw)
            cut = np.unique(lab[inner & nw])
            nw &= ~np.isin(lab, cut[cut > 0])
        woods |= nw
    cv.fill(wet & land, np.where(hash2(cv.xx % 47, cv.yy % 43, 241) < 0.35, C('reed'), C('rough')).astype(np.uint8))
    cv.fill(sand, C('sand'))
    wood_texture(cv, woods & land & ~water)
    paint_sea(cv, land, shelf_px=int(2400 / mpp))  # the same 2.4 km shelf as L5 and L6
    water_texture(cv, water & land)
    town_texture(cv, towns & land & ~water)
    # villages the land use does not cover: small clusters of roofs
    for t, (u, v), i in data.points(lambda t: t.get('place') in ('village', 'town', 'suburb')):
        x, y = cv.pt(u, v)
        xi, yi = int(x), int(y)
        if not (0 <= xi < cv.size and 0 <= yi < cv.size) or not land[yi, xi] or towns[yi, xi] or water[yi, xi]:
            continue
        if t.get('place') == 'suburb':
            continue
        try:
            pop = float(t.get('population', '0').replace(',', ''))
        except ValueError:
            pop = 0
        r = 1.2 if t['place'] == 'village' else 2.0 + math.sqrt(pop / 20000)
        town_cluster(cv, x, y, r, i % 997)
    _roads(cv, data, half, {'motorway': 2, 'trunk': 2, 'primary': 1}, water)
    _rail(cv, data, half, water)
    _runways(cv, data, half)
    stadium.icon_small(cv, stadium.ICON_L4, stadium.ICON_L4_PITCH, 433)
    return cv


# the county's fields: mostly grass and stubble, some crops and plough, no dark squares that
# would read as woods (the woods come from the data)
COUNTY_FIELDS = [('field_barley', 12), ('field_wheat', 6), ('field_plough', 4), ('rough_dark', 8), ('grass', 25), ('rough', 45)]


def _patchwork(cv):
    """Fields of a few pixels each, their edges wobbled by noise, many hedged."""
    u, v = pixel_centres_uv(cv.mpp)
    wx = (value_noise(u, v, 1500, 251) - 0.5) * 6
    wy = (value_noise(u, v, 1500, 252) - 0.5) * 6
    x = cv.xx + wx
    y = cv.yy + wy
    bh = 10
    band = np.floor(y / bh).astype(np.int64)
    off = hash2(band, 0, 253) * 13
    bw = 9 + (hash2(band, 1, 254) * 10).astype(np.int64)
    cell = np.floor((x + off) / bw).astype(np.int64)
    k = hash2(cell, band, 255)
    names, ws = zip(*COUNTY_FIELDS)
    cum = np.cumsum(ws) / sum(ws)
    out = np.full(cv.a.shape, C(names[-1]), dtype=np.uint8)
    for name, c in reversed(list(zip(names, cum))):
        out = np.where(k < c, C(name), out)
    # hedges where a pixel's field differs from the one to its right or below, on most edges
    ce = cell * 100003 + band
    border = (ce != shift(ce, -1, 0, 0)) | (ce != shift(ce, 0, -1, 0))
    hedged = hash2(np.minimum(ce, shift(ce, -1, 0, 0)), 3, 256) < 0.45
    out = np.where(border & hedged, C('grass_shade'), out)
    return out.astype(np.uint8)
