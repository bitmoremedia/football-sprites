"""
What is asked of OpenStreetMap for each level, and the answers as plain shapes in pitch axes.

Three questions, each over the square of the levels that use it (turned by the bearing, so
the box asked for is the square's bounding box), cut into tiles so that no one answer is
too heavy for the server:

  near   everything (buildings, roads, land use, water, trees, amenities) for L1 and L2
  city   land use, woods, water, roads, rail and building centres for L3
  county coast, water, rivers, woods, towns, main roads and rail for L4
  coast  the coastline alone over L5's square, so that L4 and L5 share one coast

A way is a list of points (u, v) in metres; a closed area is a list of rings (outer and
inner alike: fill them even-odd). Elements in two tiles come once.
"""
import math

import numpy as np

from fetch import overpass
from geo import MPP, SIZE


def bbox_of_square(frame, half, margin=1.05):
    """lon/lat box (s, w, n, e) round the square |u|, |v| <= half."""
    h = half * margin
    us = np.array([-h, h, h, -h, 0, h, 0, -h])
    vs = np.array([-h, -h, h, h, -h, 0, h, 0])
    lon, lat = frame.from_uv(us, vs)
    return float(lat.min()), float(lon.min()), float(lat.max()), float(lon.max())


def tiles(box, n):
    s, w, nn, e = box
    out = []
    for i in range(n):
        for j in range(n):
            out.append((s + (nn - s) * i / n, w + (e - w) * j / n, s + (nn - s) * (i + 1) / n, w + (e - w) * (j + 1) / n))
    return out


def _fmt(b):
    return ','.join(f'{x:.5f}' for x in b)


NEAR = """[out:json][timeout:300][bbox:{bb}];
(
  way[building]; way[highway]; way[railway]; way[waterway]; way[natural]; way[landuse];
  way[leisure]; way[amenity]; way[man_made]; way[barrier]; way["area:highway"]; way[aeroway];
  way[place]; way[tourism]; way[historic]; way[power~"line|minor_line"]; way[bridge]; way["building:part"];
  relation[type=multipolygon];
  node[natural=tree]; node[amenity]; node[shop]; node[leisure]; node[tourism]; node[historic];
  node[highway~"^(bus_stop|crossing|traffic_signals|street_lamp)$"]; node[railway]; node[man_made]; node[craft];
);
out body geom qt;"""

CITY = """[out:json][timeout:300][bbox:{bb}];
(
  way[landuse]; way[natural~"^(wood|water|scrub|heath|wetland|grassland|sand|beach|bare_rock)$"];
  way[leisure~"^(park|golf_course|pitch|nature_reserve|common|recreation_ground|garden|playground|stadium|track|marina)$"];
  way[waterway~"^(river|canal|riverbank|dock)$"]; way[water];
  way[highway~"^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|motorway_link|trunk_link|primary_link|secondary_link|tertiary_link|pedestrian)$"];
  way[railway~"^(rail|light_rail|platform|station)$"]; way[aeroway~"^(runway|taxiway|apron|aerodrome)$"];
  way[amenity~"^(parking|school|university|college|hospital|grave_yard)$"];
  relation[type=multipolygon][~"^(landuse|natural|leisure|water|waterway|amenity|aeroway)$"~"."];
);
out body geom qt;"""

CITY_BUILDINGS = """[out:json][timeout:300][bbox:{bb}];
way[building];
out tags center qt;"""

# the county, asked in four lighter parts per tile: the server is often busy
COUNTY = [
    """[out:json][timeout:300][bbox:{bb}];
(
  way[natural=coastline];
  way[natural=water]; way[waterway~"^(river|canal|riverbank)$"]; way[landuse~"^(reservoir|basin)$"];
  relation[type=multipolygon][natural=water];
);
out body geom qt;""",
    """[out:json][timeout:300][bbox:{bb}];
(
  way[natural~"^(wood|wetland|heath|beach|sand)$"]; way[landuse=forest];
  relation[type=multipolygon][natural~"^(wood|wetland|heath|beach|sand)$"];
  relation[type=multipolygon][landuse=forest];
);
out body geom qt;""",
    """[out:json][timeout:300][bbox:{bb}];
(
  way[landuse~"^(residential|industrial|commercial|retail)$"];
  relation[type=multipolygon][landuse~"^(residential|industrial|commercial|retail)$"];
  node[place~"^(city|town|village)$"];
);
out body geom qt;""",
    """[out:json][timeout:300][bbox:{bb}];
(
  way[highway~"^(motorway|trunk|primary|motorway_link|trunk_link)$"];
  way[railway=rail][!service];
  way[aeroway=runway];
);
out body geom qt;""",
]


class Data:
    """Elements of one or more answers, each once, with their geometry in pitch axes."""

    def __init__(self, frame):
        self.frame = frame
        self.ways = {}      # id -> dict(tags, pts (n x 2 array), nodes, closed)
        self.rels = {}      # id -> dict(tags, rings [arrays], lines [arrays])
        self.nodes = {}     # id -> dict(tags, pt)

    def add(self, doc):
        f = self.frame
        for el in doc['elements']:
            t = el['type']
            if t == 'way':
                if el['id'] in self.ways:
                    old = self.ways[el['id']]
                    if 'geometry' in el and len(el['geometry']) <= len(old['pts']):
                        continue
                if 'geometry' in el:
                    g = [(p['lon'], p['lat']) for p in el['geometry'] if p is not None]
                    if len(g) < 2:
                        continue
                    lon, lat = np.array(g).T
                    u, v, _ = f.to_uv(lon, lat)
                    pts = np.stack([u, v], axis=1)
                elif 'center' in el:
                    u, v, _ = f.to_uv(el['center']['lon'], el['center']['lat'])
                    pts = np.array([[float(u), float(v)]])
                else:
                    continue
                nodes = el.get('nodes', [])
                closed = len(nodes) > 3 and nodes[0] == nodes[-1] or (len(pts) > 3 and np.allclose(pts[0], pts[-1]))
                self.ways[el['id']] = {'id': el['id'], 'tags': el.get('tags', {}), 'pts': pts, 'nodes': nodes, 'closed': bool(closed)}
            elif t == 'relation':
                members = el.get('members', [])
                rid = el['id']
                outer = self.rels.get(rid, {'members': {}})['members']
                for m in members:
                    if m['type'] != 'way' or 'geometry' not in m:
                        continue
                    g = [(p['lon'], p['lat']) for p in m['geometry'] if p is not None]
                    if len(g) < 2:
                        continue
                    key = (m['ref'], m.get('role', ''))
                    if key in outer and len(outer[key]) >= len(g):
                        continue
                    lon, lat = np.array(g).T
                    u, v, _ = f.to_uv(lon, lat)
                    outer[key] = np.stack([u, v], axis=1)
                self.rels[rid] = {'id': rid, 'tags': el.get('tags', {}), 'members': outer}
            elif t == 'node':
                if 'tags' not in el:
                    continue
                u, v, _ = f.to_uv(el['lon'], el['lat'])
                self.nodes[el['id']] = {'id': el['id'], 'tags': el['tags'], 'pt': (float(u), float(v))}

    def finish(self):
        """Join each relation's member ways into rings."""
        for r in self.rels.values():
            outers = [p for (ref, role), p in sorted(r['members'].items()) if role != 'inner']
            inners = [p for (ref, role), p in sorted(r['members'].items()) if role == 'inner']
            r['outer'] = join_rings(outers)
            r['inner'] = join_rings(inners)
            r['rings'] = r['outer'] + r['inner']
        return self

    # ---- what the painters ask for
    def areas(self, pred):
        """Closed shapes whose tags pass pred: (tags, rings, id), ways and multipolygons alike."""
        out = []
        for w in self.ways.values():
            if w['closed'] and pred(w['tags']):
                out.append((w['tags'], [w['pts']], w['id']))
        for r in self.rels.values():
            if r['rings'] and pred(r['tags']):
                out.append((r['tags'], r['rings'], -r['id']))
        out.sort(key=lambda a: a[2])
        return out

    def lines(self, pred):
        out = [(w['tags'], w['pts'], w['id']) for w in self.ways.values() if len(w['pts']) >= 2 and pred(w['tags'])]
        out.sort(key=lambda a: a[2])
        return out

    def points(self, pred):
        out = [(n['tags'], n['pt'], n['id']) for n in self.nodes.values() if pred(n['tags'])]
        out.sort(key=lambda a: a[2])
        return out


def join_rings(parts):
    """Member ways of a multipolygon -> closed rings, joining ends that meet."""
    parts = [p.copy() for p in parts if len(p) >= 2]
    rings = []
    eps = 0.05
    while parts:
        cur = parts.pop(0)
        changed = True
        while not np.allclose(cur[0], cur[-1], atol=eps) and changed:
            changed = False
            for i, p in enumerate(parts):
                if np.allclose(cur[-1], p[0], atol=eps):
                    cur = np.vstack([cur, p[1:]])
                elif np.allclose(cur[-1], p[-1], atol=eps):
                    cur = np.vstack([cur, p[::-1][1:]])
                elif np.allclose(cur[0], p[-1], atol=eps):
                    cur = np.vstack([p, cur[1:]])
                elif np.allclose(cur[0], p[0], atol=eps):
                    cur = np.vstack([p[::-1], cur[1:]])
                else:
                    continue
                parts.pop(i)
                changed = True
                break
        if len(cur) >= 3:
            rings.append(cur)
    return rings


def level_half(level):
    """Half the side of a level's square, metres."""
    return MPP[level - 1] * SIZE / 2


def load_near(frame):
    d = Data(frame)
    box = bbox_of_square(frame, level_half(2))
    for i, t in enumerate(tiles(box, 3)):
        d.add(overpass(NEAR.format(bb=_fmt(t)), f'near {i + 1}/9'))
    return d.finish()


def load_city(frame):
    d = Data(frame)
    box = bbox_of_square(frame, level_half(3))
    for i, t in enumerate(tiles(box, 2)):
        d.add(overpass(CITY.format(bb=_fmt(t)), f'city {i + 1}/4'))
    for i, t in enumerate(tiles(box, 2)):
        d.add(overpass(CITY_BUILDINGS.format(bb=_fmt(t)), f'city buildings {i + 1}/4'))
    return d.finish()


def load_county(frame):
    d = Data(frame)
    box = bbox_of_square(frame, level_half(4))
    for i, t in enumerate(tiles(box, 3)):
        for j, q in enumerate(COUNTY):
            d.add(overpass(q.format(bb=_fmt(t)), f'county {i + 1}/9 part {j + 1}/4'))
    return d.finish()


COAST = """[out:json][timeout:400][bbox:{bb}];
way[natural=coastline];
out geom qt;"""


def load_coast(frame):
    """The coastline over L5's square: OpenStreetMap's, so that L4 and L5 share one coast."""
    d = Data(frame)
    box = bbox_of_square(frame, level_half(5))
    for i, t in enumerate(tiles(box, 2)):
        d.add(overpass(COAST.format(bb=_fmt(t)), f'coast {i + 1}/4'))
    return d.finish()


def find_pitch(frame_cls, lat, lon):
    """The football pitch nearest a point: (centre lat, lon, bearing of its long axis in
    0..180, length, width). The bearing is folded towards the given guess's half-turn by the
    caller if it wants the other end up."""
    q = f"""[out:json][timeout:60];
(way[leisure=pitch][sport=soccer](around:600,{lat:.6f},{lon:.6f});
 way[leisure=pitch][sport=football](around:600,{lat:.6f},{lon:.6f}););
out body geom qt;"""
    doc = overpass(q, 'pitch')
    f = frame_cls(lat, lon, 0.0)
    best = None
    from geo import min_area_rect
    for el in doc['elements']:
        if 'geometry' not in el:
            continue
        g = np.array([(p['lon'], p['lat']) for p in el['geometry']])
        x, y, _ = f.to_plane(g[:, 0], g[:, 1])
        a, long_, short, cx, cy = min_area_rect(np.stack([x, y], axis=1))
        # a stadium's pitch is the biggest near the point: prefer it to a small one closer
        d = math.hypot(cx, cy)
        score = d - long_ * short / 50.0
        if best is None or score < best[0]:
            best = (score, a, long_, short, cx, cy, el['id'])
    if best is None:
        raise RuntimeError('no football pitch near that point')
    _, a, long_, short, cx, cy, wid = best
    clon, clat = f.from_plane(np.array([cx]), np.array([cy]))
    # a is the long side's angle from east, counter-clockwise; compass bearing is from north, clockwise
    bearing = (90 - math.degrees(a)) % 180
    return float(clat[0]), float(clon[0]), bearing, long_, short, wid


def county_from_natural_earth(frame, city=None):
    """The county from Natural Earth 10m, dressed in OpenStreetMap's tags so the same painter
    draws it: for when Overpass will not answer the county's queries. When the city's own
    OpenStreetMap data is at hand (L3's square, the middle quarter of L4) it is used there, so
    that L3 and L4 still agree; Natural Earth fills the rest (marked source=ne, and kept
    out of the middle by the painter)."""
    from fetch import natural_earth
    from common import geom_rings, geom_lines, densify
    d = Data(frame)
    d.inner_half = None
    if city is not None:
        d.ways.update(city.ways)
        d.rels.update(city.rels)
        d.nodes.update(city.nodes)
        d.inner_half = level_half(3)
    s_, w_, n_, e_ = bbox_of_square(frame, level_half(4) * 1.2)
    box = (w_, s_, e_, n_)  # lon, lat, lon, lat
    n = [10 ** 13]

    def inside(a):
        return not (a[:, 0].max() < box[0] or a[:, 0].min() > box[2] or a[:, 1].max() < box[1] or a[:, 1].min() > box[3])

    def way(tags, lonlat, closed):
        a = densify(np.asarray(lonlat)[:, :2], 0.005)
        if len(a) < 2 or not inside(a):
            return
        u, v, _ = frame.to_uv(a[:, 0], a[:, 1])
        pts = np.stack([u, v], axis=1)
        tags = dict(tags, source='ne')
        if d.inner_half and not closed:
            # lines: only their runs outside the city's square, which the city's data has
            out = np.abs(pts).max(axis=1) > d.inner_half
            runs, cur = [], []
            for k in range(len(pts)):
                if out[k] or (k > 0 and out[k - 1]) or (k + 1 < len(pts) and out[k + 1]):
                    cur.append(pts[k])
                elif cur:
                    runs.append(cur)
                    cur = []
            if cur:
                runs.append(cur)
            for r in runs:
                if len(r) >= 2:
                    n[0] += 1
                    d.ways[n[0]] = {'id': n[0], 'tags': tags, 'pts': np.array(r), 'nodes': [], 'closed': False}
            return
        n[0] += 1
        d.ways[n[0]] = {'id': n[0], 'tags': tags, 'pts': pts, 'nodes': [], 'closed': closed}

    for f in natural_earth('ne_10m_lakes'):
        for r in geom_rings(f['geometry']):
            way({'natural': 'water'}, r, True)
    for f in natural_earth('ne_10m_urban_areas'):
        for r in geom_rings(f['geometry']):
            way({'landuse': 'residential'}, r, True)
    for f in natural_earth('ne_10m_rivers_lake_centerlines'):
        for ln in geom_lines(f['geometry']):
            way({'waterway': 'river', 'width': '30'}, ln, False)
    for f in natural_earth('ne_10m_roads'):
        kind = f['properties'].get('type', '')
        hw = 'trunk' if kind in ('Major Highway', 'Beltway', 'Bypass') else 'primary' if kind in ('Secondary Highway', 'Road') else None
        if hw:
            for ln in geom_lines(f['geometry']):
                way({'highway': hw}, ln, False)
    for f in natural_earth('ne_10m_railroads'):
        for ln in geom_lines(f['geometry']):
            way({'railway': 'rail'}, ln, False)
    for f in natural_earth('ne_10m_populated_places_simple'):
        lon, lat = f['geometry']['coordinates'][:2]
        if not (box[0] <= lon <= box[2] and box[1] <= lat <= box[3]):
            continue
        pop = int(f['properties'].get('pop_max') or 0)
        u, v, _ = frame.to_uv(lon, lat)
        if d.inner_half and max(abs(float(u)), abs(float(v))) < d.inner_half:
            continue
        n[0] += 1
        d.nodes[n[0]] = {'id': n[0], 'tags': {'source': 'ne', 'place': 'town' if pop >= 5000 else 'village', 'population': str(pop)},
                         'pt': (float(u), float(v))}
    return d.finish()
