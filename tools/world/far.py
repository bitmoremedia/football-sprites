"""
The far levels: the region (L5), the country (L6), the continent (L7) and the globe (L8).

L5's coast is OpenStreetMap's (the same coast as L4's, so the two register where they
meet); its lakes, rivers and towns, and everything in L6 to L8, are Natural Earth's (public
domain): 10m for L5 and L6, 50m for L7, 110m for L8.

From L6 out the land is not filled as polygons but looked up: every pixel asks the shared
projection for its longitude and latitude and reads a fine equirectangular picture of the
land made from the Natural Earth shapes. That is safe at any distance (nothing from the far
side of the globe folds over) and it is what lets L8 be the globe itself.
"""
import math

import numpy as np
from PIL import Image, ImageDraw

from canvas import Canvas, dilate, distance, hash2, shift, BAYER4, BAYER8, edge
from common import (coast_land, fbm, geom_lines, geom_rings, join_lines, marker, ne_lines_uv, ne_rings_uv, paint_sea,
                    town_cluster, town_texture, value_noise)
from fetch import natural_earth
from geo import HALF, MPP, SIZE, R, pixel_centres_uv
from palette import C, SHADE


# ------------------------------------------------------------------ lon/lat pictures of the land
class LonLatMask:
    """Shapes rasterised on a lon/lat grid over a box, looked up by lon/lat."""

    def __init__(self, box, res):
        self.w0, self.s0, self.e0, self.n0 = box
        self.res = res
        self.W = int(math.ceil((self.e0 - self.w0) / res))
        self.H = int(math.ceil((self.n0 - self.s0) / res))
        self.img = Image.new('L', (self.W, self.H), 0)
        self.draw = ImageDraw.Draw(self.img)

    def _xy(self, ring):
        r = np.asarray(ring, dtype=np.float64)[:, :2]
        x = (r[:, 0] - self.w0) / self.res - 0.5
        y = (self.n0 - r[:, 1]) / self.res - 0.5
        return list(zip(x.tolist(), y.tolist()))

    def polygons(self, features, value, holes_value=None, pred=None):
        for f in features:
            if pred and not pred(f['properties']):
                continue
            g = f['geometry']
            if g is None:
                continue
            polys = [g['coordinates']] if g['type'] == 'Polygon' else g['coordinates'] if g['type'] == 'MultiPolygon' else []
            for poly in polys:
                outer = np.asarray(poly[0])
                if outer[:, 0].max() < self.w0 or outer[:, 0].min() > self.e0 or outer[:, 1].max() < self.s0 or outer[:, 1].min() > self.n0:
                    continue
                self.draw.polygon(self._xy(outer), fill=value)
                if holes_value is not None:
                    for h in poly[1:]:
                        self.draw.polygon(self._xy(h), fill=holes_value)

    def lines(self, features, value, width=1, pred=None):
        for f in features:
            if pred and not pred(f['properties']):
                continue
            for ln in geom_lines(f['geometry']):
                self.draw.line(self._xy(ln), fill=value, width=width)

    def lookup(self, lon, lat):
        a = np.asarray(self.img)
        x = np.floor((lon - self.w0) / self.res).astype(np.int64)
        y = np.floor((self.n0 - lat) / self.res).astype(np.int64)
        ok = (x >= 0) & (x < self.W) & (y >= 0) & (y < self.H) & np.isfinite(lon)
        out = np.zeros(lon.shape, dtype=np.uint8)
        out[ok] = a[y[ok], x[ok]]
        return out


def lonlat_grid(frame, mpp):
    u, v = pixel_centres_uv(mpp)
    lon, lat = frame.from_uv(u, v)
    return u, v, lon, lat


def lonlat_box(lon, lat, pad):
    return (float(np.nanmin(lon)) - pad, max(float(np.nanmin(lat)) - pad, -90), float(np.nanmax(lon)) + pad, min(float(np.nanmax(lat)) + pad, 90))


# ------------------------------------------------------------------ the land's colour
ZONES = {
    # zone: (base, [(speckle colour, share)])
    'temperate': ('rough', [('tree', 0.16), ('grass', 0.14), ('field_barley', 0.07)]),
    'boreal': ('tree', [('tree_dark', 0.22), ('rough_dark', 0.18)]),
    'woods': ('tree', [('tree_dark', 0.3), ('tree_light', 0.1)]),
    'tundra': ('rough_dark', [('ice_shade', 0.12), ('steppe', 0.12), ('tree_dark', 0.05)]),
    'med': ('steppe', [('rough_dark', 0.25), ('tree', 0.08)]),
    'steppe': ('steppe', [('desert', 0.2), ('rough_dark', 0.1)]),
    'desert': ('desert', [('desert_dark', 0.2), ('sand', 0.08)]),
    'sahel': ('steppe', [('desert', 0.18), ('tree', 0.05)]),
    'tropic': ('jungle', [('tree', 0.25), ('tree_dark', 0.1)]),
}


def zone_of(lon, lat, xx, yy):
    """Which climate zone each place is in: rough rules, the borders bent by smooth noise and
    broken by ordered dither, so neighbouring levels agree and the edges stay pixel art."""
    n = value_noise(lon * 70000 * np.cos(np.radians(lat)), lat * 111000, 900000, 41)
    b = BAYER4[yy % 4, xx % 4] - 0.5
    alat = np.abs(lat) + (n - 0.5) * 8 + b * 0.5
    lond = lon + (n - 0.5) * 10 + b * 0.7
    z = np.full(lon.shape, 'temperate', dtype=object)
    z = np.where((alat > 58) & (alat < 67), 'boreal', z)
    z = np.where(alat >= 67, 'tundra', z)
    old = (lond > -12) & (lond < 52)
    z = np.where((alat > 31) & (alat < 43.5) & old, 'med', z)
    z = np.where((lond >= 45) & (alat > 38) & (alat < 52), 'steppe', z)
    z = np.where((lond > -18) & (lond < 62) & (alat > 15) & (alat < 31.5), 'desert', z)
    z = np.where((lond > -117) & (lond < -100) & (lat > 24) & (lat < 37), 'desert', z)
    z = np.where((lond > -18) & (lond < 45) & (alat >= 11) & (alat <= 15), 'sahel', z)
    z = np.where(alat < 11, 'tropic', z)
    return z


def woods_of(u, v, scales):
    """Where the forests are, from noise on the ground (metres), so every level that shows
    them puts them in the same places. scales: noise sizes in metres."""
    w = np.zeros(np.shape(u), dtype=bool)
    for s in scales:
        w |= fbm(u, v, s, 53 + int(s) % 97) > 0.68
    return w


def climate(lon, lat, xx, yy, density=1.0, seed=47, u=None, v=None, wood_scales=()):
    """A colour number for the land at each pixel: the zone's ground and its speckle, which
    repeats on a short period (small files)."""
    z = zone_of(lon, lat, xx, yy)
    if u is not None and wood_scales:
        z = np.where((z == 'temperate') & woods_of(u, v, wood_scales), 'woods', z)
    k = hash2(xx % 67, yy % 61, seed)
    out = np.full(lon.shape, C('rough'), dtype=np.uint8)
    for name, (base, speck) in ZONES.items():
        sel = z == name
        if not sel.any():
            continue
        col = np.full(lon.shape, C(base), dtype=np.uint8)
        acc = 0.0
        for c, share in speck:
            col = np.where((k >= acc) & (k < acc + share * density), C(c), col)
            acc += share * density
        out = np.where(sel, col, out)
    return out.astype(np.uint8), z


def temperate_texture(cv, seed, cell, period, weights):
    """Fields and woods suggested by a patchwork of small cells of flat colour, repeating on
    a short period."""
    h = cell
    band = cv.yy // h
    off = (hash2(band % period, 0, seed) * cell * 2).astype(np.int32)
    w = cell + (hash2(band % period, 1, seed) * cell).astype(np.int32)
    cx = (cv.xx + off) // np.maximum(w, 1)
    k = hash2(cx % period, band % period, seed + 1)
    names, ws = zip(*weights)
    cum = np.cumsum(ws) / sum(ws)
    out = np.full(cv.a.shape, C(names[-1]), dtype=np.uint8)
    for name, c in reversed(list(zip(names, cum))):
        out = np.where(k < c, C(name), out)
    return out.astype(np.uint8)


TEMPERATE = [('tree', 8), ('field_barley', 12), ('field_wheat', 8), ('field_plough', 5), ('grass', 22), ('rough', 45)]
# the region's patchwork, seen from further: quieter
REGION = [('tree', 6), ('field_barley', 10), ('rough_dark', 12), ('grass', 22), ('rough', 50)]


# ------------------------------------------------------------------ L5: the region
def paint_l5(frame, coast, county, log):
    mpp = MPP[4]
    half = mpp * SIZE / 2
    cv = Canvas(mpp)
    land10 = natural_earth('ne_10m_land')
    ne_land = cv.arr(cv.mask_rings(ne_rings_uv(frame, land10, half, 0.02)))
    if coast is not None and coast.ways:
        lines = join_lines([w['pts'] for w in coast.ways.values()], eps=1.0)
        land = coast_land(cv, lines, fallback=ne_land)
        log('L5: coast from OpenStreetMap')
    else:
        land = ne_land
        log('L5: coast from Natural Earth 10m (no OpenStreetMap coast)')
    tex = temperate_texture(cv, 51, 4, 97, REGION)
    cv.fill(land, tex)
    # woods as darker clumps, from noise on the ground (they do not move between levels)
    u, v = pixel_centres_uv(mpp)
    woods = land & woods_of(u, v, (9000,))
    from mid import wood_texture
    wood_texture(cv, woods)
    sea = paint_sea(cv, land, shelf_px=int(2400 / mpp))
    # lakes and big rivers
    lakes = natural_earth('ne_10m_lakes')
    lk = cv.arr(cv.mask_rings(ne_rings_uv(frame, lakes, half, 0.02), evenodd=False))
    if county is not None:
        big = [r for t, r, i in county.areas(_is_big_water) if _rings_area(r) > 0.25e6]
        lk |= cv.arr(cv.mask_rings([x for rr in big for x in rr]))
    cv.fill(lk & land, C('water'))
    riv = ne_lines_uv(frame, natural_earth('ne_10m_rivers_lake_centerlines'), half, step_deg=0.01)
    rm = cv.arr(cv.mask_lines([l for p, l in riv], 1, round_=False))
    cv.fill(rm & land, C('water'))
    # towns: Natural Earth's urban areas, then places without one as small clusters
    urban = cv.arr(cv.mask_rings(ne_rings_uv(frame, natural_earth('ne_10m_urban_areas'), half, 0.01), evenodd=False))
    town_texture(cv, urban & land)
    _places(cv, frame, natural_earth('ne_10m_populated_places_simple'), half, 20000, lambda p: 0.8 + math.sqrt(p / 1e5) * 1.2, urban)
    marker(cv, big=True)
    return cv


def _is_big_water(t):
    return t.get('natural') == 'water' or t.get('waterway') == 'riverbank' or t.get('landuse') in ('reservoir', 'basin')


def _rings_area(rings):
    from canvas import area
    return abs(sum(area(r) for r in rings[:1]))


def _places(cv, frame, feats, half, min_pop, radius, skip_mask=None):
    for f in sorted(feats, key=lambda f: -float(f['properties'].get('pop_max') or 0)):
        p = f['properties']
        pop = float(p.get('pop_max') or 0)
        if pop < min_pop:
            continue
        lon, lat = f['geometry']['coordinates'][:2]
        u, v, z = frame.to_uv(lon, lat)
        if z <= 0.2 or abs(u) > half * 1.02 or abs(v) > half * 1.02:
            continue
        x, y = cv.pt(float(u), float(v))
        if skip_mask is not None:
            xi, yi = int(x), int(y)
            if 0 <= xi < cv.size and 0 <= yi < cv.size and skip_mask[yi, xi]:
                continue
        if cv.get_px(int(x), int(y)) in (C('sea_deep'), C('sea_shelf'), C('surf'), -1):
            continue
        town_cluster(cv, x, y, radius(pop), int(p.get('ne_id') or 0) % 1000 + 7)


# ------------------------------------------------------------------ L6, L7: the country, the continent
def paint_lonlat_level(frame, level, log):
    mpp = MPP[level - 1]
    cv = Canvas(mpp)
    u, v, lon, lat = lonlat_grid(frame, mpp)
    box = lonlat_box(lon, lat, 1.0)
    if level == 6:
        res, land_f, lakes_f, glac_f = 0.004, ['ne_10m_land', 'ne_10m_minor_islands'], 'ne_10m_lakes', None
        rivers_f, places_f = 'ne_10m_rivers_lake_centerlines', 'ne_10m_populated_places_simple'
    else:
        res, land_f, lakes_f, glac_f = 0.012, ['ne_50m_land'], 'ne_50m_lakes', 'ne_50m_glaciated_areas'
        rivers_f, places_f = 'ne_50m_rivers_lake_centerlines', 'ne_50m_populated_places_simple'
    m = LonLatMask(box, res)
    for name in land_f:
        m.polygons(natural_earth(name), 1, holes_value=0)
    m.polygons(natural_earth(lakes_f), 2, holes_value=1)
    if glac_f:
        m.polygons(natural_earth(glac_f), 3)
    kind = m.lookup(lon, lat)
    land = kind > 0
    lake = kind == 2
    ice = kind == 3
    clim, zone = climate(lon, lat, cv.xx, cv.yy, density=1.0 if level == 6 else 0.8, seed=60 + level,
                         u=u, v=v, wood_scales=(9000, 60000) if level == 6 else (60000,))
    base = clim
    cv.fill(land, base)
    cv.fill(ice, C('ice'))
    cv.fill(ice & edge(ice) & (shift(~ice, -1, -1) | shift(~ice, 0, -1)), C('ice_shade'))
    shelf = max(2, int(2400 / mpp))
    paint_sea(cv, land, shelf_px=shelf)
    cv.fill(lake, C('water'))
    half = mpp * SIZE / 2
    riv = ne_lines_uv(frame, natural_earth(rivers_f), half, pred=lambda p: (p.get('scalerank') or 9) <= (8 if level == 6 else 6), step_deg=0.02)
    rm = cv.arr(cv.mask_lines([l for p, l in riv], 1, round_=False))
    cv.fill(rm & land & ~ice, C('water'))
    # towns
    if level == 6:
        # the built-up areas as the region level draws them, so a city keeps its shape
        um = LonLatMask(box, res)
        um.polygons(natural_earth('ne_10m_urban_areas'), 1)
        urban = (um.lookup(lon, lat) > 0) & land & ~lake
        town_texture(cv, urban)
        _places(cv, frame, natural_earth(places_f), half, 60000, lambda p: 0.6 + math.sqrt(p / 1e6) * 2.4, urban)
    else:
        _places(cv, frame, natural_earth(places_f), half, 900000, lambda p: 0.5 + math.sqrt(p / 1e7) * 2.0)
    marker(cv, big=True)
    log(f'L{level}: Natural Earth {"10m" if level == 6 else "50m"}')
    return cv


# ------------------------------------------------------------------ L8: the globe
def paint_l8(frame, log):
    mpp = MPP[7]
    cv = Canvas(mpp, fill=0)
    u, v = pixel_centres_uv(mpp)
    rho = np.hypot(u, v) / R
    disc = rho <= 1
    lon, lat = frame.from_uv(np.where(disc, u, 0), np.where(disc, v, 0))
    m = LonLatMask((-180, -90, 180, 90), 0.05)
    m.polygons(natural_earth('ne_110m_land'), 1, holes_value=0)
    m.polygons(natural_earth('ne_110m_lakes'), 2, holes_value=1)
    m.polygons(natural_earth('ne_110m_glaciated_areas'), 3)
    kind = m.lookup(lon, lat)
    land = disc & (kind > 0)
    lake = disc & (kind == 2)
    ice = disc & (kind == 3)
    z = np.sqrt(np.clip(1 - rho ** 2, 0, 1))
    # light from the upper left and the viewer: the lower right limb falls into dusk
    lx, ly, lz = -0.45, 0.45, 0.77
    lam = (u / R) * lx + (v / R) * ly + z * lz
    dusk = np.clip((0.32 - lam) / 0.42, 0, 1)
    night = cv.dither(dusk, BAYER8)
    # the continent's big forests again, so the globe and the continent agree
    clim, zone = climate(lon, lat, cv.xx, cv.yy, density=0.7, seed=82, u=u, v=v, wood_scales=(60000,))
    # sea ice round the pole
    pn = value_noise(lon * 50000 * np.cos(np.radians(lat)), lat * 111000, 300000, 83)
    pack = disc & (lat + (pn - 0.5) * 6 > 79) & ~land
    sea = disc & ~land
    cv.fill(sea, C('sea_deep'))
    near_land = distance(land & ~lake, 4)
    cv.fill(sea & (near_land <= 2) & (near_land > 0), C('sea_shelf'))
    cv.fill(land, clim)
    cv.fill(lake, C('water'))
    cv.fill(ice | pack, C('ice'))
    icy = ice | pack
    cv.fill(icy & (shift(~icy, -1, -1) | shift(~icy, -1, 0)), C('ice_shade'))
    cloud = _clouds(cv, frame, disc, lon, lat)
    # dusk: every colour to its night tone, dithered in
    dark = disc & night
    cv.a[dark & land & ~ice & ~pack & ~cloud] = C('land_night')
    cv.a[dark & (sea | lake) & ~pack & ~cloud] = C('sea_night')
    cv.a[dark & (ice | pack | cloud)] = C('ice_shade')
    # the air: a thin bright rim round the disc, a dithered second ring outside it
    rp = rho * R / mpp
    r0 = R / mpp
    rim1 = (rp > r0) & (rp <= r0 + 1.2)
    rim2 = (rp > r0 + 1.2) & (rp <= r0 + 3.0)
    lit = (u * lx + v * ly) > -0.25 * R
    cv.fill(rim1 & lit, C('air'))
    cv.fill(rim1 & ~lit, C('air_dark'))
    cv.fill(rim2 & ((cv.xx + cv.yy) % 2 == 0) & lit, C('air_dark'))
    cv.fill(disc & (rp > r0 - 1.0) & lit & ~cloud, C('air'))
    marker(cv, big=True)
    log('L8: Natural Earth 110m')
    return cv


def _clouds(cv, frame, disc, lon, lat):
    """Fair-weather clouds over the globe: clusters of round puffs, more on the storm tracks
    and the tropics, few enough for the land to read, none over the middle where the marker
    is. Each has a shaded underside and a shadow on the ground. Returns the cloud mask."""
    rng = np.random.default_rng(8800)
    m = np.zeros(cv.a.shape, dtype=bool)
    tries = 0
    placed = 0
    while placed < 12 and tries < 4000:
        tries += 1
        band = rng.random()
        if band < 0.45:
            la = rng.uniform(42, 68) * (1 if rng.random() < 0.85 else -1)
        elif band < 0.75:
            la = rng.uniform(-12, 14)
        else:
            la = rng.uniform(-60, 75)
        lo = rng.uniform(-180, 180)
        u, v, z = frame.to_uv(lo, la)
        if z < 0.25:
            continue
        x, y = cv.pt(float(u), float(v))
        if (x - 1024) ** 2 + (y - 1024) ** 2 < 110 ** 2:
            continue
        # a stretched cluster along the wind (west to east on the globe), foreshortened near the limb
        e_u, e_v, _ = frame.to_uv(lo + 1.0, la)
        dx, dy = (float(e_u) - float(u)), -(float(e_v) - float(v))
        dn = math.hypot(dx, dy) or 1.0
        dx, dy = dx / dn, dy / dn
        n = rng.integers(6, 13)
        size = rng.uniform(12.0, 22.0) * (0.35 + 0.65 * float(z))
        for k in range(n):
            t = rng.uniform(-1, 1) * size * n / 4
            w = rng.uniform(-1, 1) * size * 0.7
            px_ = x + dx * t - dy * w
            py_ = y + dy * t + dx * w
            r = size * rng.uniform(0.45, 0.95)
            x0, x1 = int(px_ - r - 1), int(px_ + r + 2)
            y0, y1 = int(py_ - r - 1), int(py_ + r + 2)
            yy, xx = np.mgrid[y0:y1, x0:x1]
            inside = (xx + 0.5 - px_) ** 2 + ((yy + 0.5 - py_) * 1.15) ** 2 <= r * r
            ok = (xx >= 0) & (xx < cv.size) & (yy >= 0) & (yy < cv.size)
            m[yy[inside & ok], xx[inside & ok]] = True
        placed += 1
    m &= disc
    shadow = shift(m, 2, 2) & ~m & disc
    cv.shade(shadow)
    cv.fill(m, C('cloud'))
    cv.fill(m & shift(~m, -1, -1), C('ice_shade'))
    return m
