"""
The near levels' map data sorted into what gets painted: ground cover, water, roads, rail,
buildings (with the terraces they stand in), trees and the small things, all in pitch axes.
The two near levels (L1, L2) paint from the same scene, so they agree.
"""
import math

import numpy as np

from canvas import area, length
from geo import min_area_rect

# highway -> (life class, tarmac width m, pavement each side m, kind)
ROADS = {
    'motorway': ('primary', 11.0, 0.0, 'road'), 'trunk': ('primary', 10.0, 0.0, 'road'),
    'motorway_link': ('primary', 6.0, 0.0, 'road'), 'trunk_link': ('primary', 6.0, 0.0, 'road'),
    'primary': ('primary', 8.5, 2.4, 'road'), 'primary_link': ('primary', 6.0, 1.8, 'road'),
    'secondary': ('secondary', 7.5, 2.2, 'road'), 'secondary_link': ('secondary', 6.0, 1.8, 'road'),
    'tertiary': ('secondary', 7.0, 2.0, 'road'), 'tertiary_link': ('secondary', 6.0, 1.8, 'road'),
    'unclassified': ('residential', 5.5, 1.8, 'road'), 'residential': ('residential', 5.5, 1.8, 'road'),
    'living_street': ('residential', 4.5, 1.2, 'road'), 'road': ('residential', 5.5, 1.5, 'road'),
    'service': ('service', 3.6, 0.0, 'road'), 'busway': ('service', 6.0, 0.0, 'road'),
    'pedestrian': (None, 5.0, 0.0, 'pedestrian'), 'track': (None, 3.0, 0.0, 'track'),
    'footway': (None, 1.8, 0.0, 'path'), 'path': (None, 1.6, 0.0, 'path'), 'cycleway': (None, 2.0, 0.0, 'path'),
    'bridleway': (None, 2.0, 0.0, 'path'), 'steps': (None, 1.8, 0.0, 'steps'), 'corridor': None,
    'construction': None, 'proposed': None, 'platform': None, 'elevator': None, 'raceway': None,
}

HOUSE_TYPES = {'house', 'terrace', 'semidetached_house', 'detached', 'residential', 'bungalow', 'semi'}
FLAT_TYPES = {'industrial', 'warehouse', 'retail', 'commercial', 'supermarket', 'office', 'factory', 'garages',
              'hangar', 'manufacture', 'storage_tank', 'service', 'transportation', 'train_station', 'sports_hall',
              'sports_centre', 'hospital', 'university', 'college', 'parking', 'grandstand', 'stadium', 'unit',
              'fire_station', 'shop', 'kiosk', 'hotel', 'leisure', 'civic', 'public'}
CHURCH_TYPES = {'church', 'cathedral', 'chapel'}


class Building:
    __slots__ = ('id', 'tags', 'rings', 'nodes', 'area', 'kind', 'block', 'axis', 'height', 'centre', 'long', 'short', 'roof')

    def __init__(self, id_, tags, rings, nodes):
        self.id, self.tags, self.rings, self.nodes = id_, tags, rings, nodes
        self.area = abs(area(rings[0])) if rings else 0.0
        self.block = None
        a, long_, short, cx, cy = min_area_rect(rings[0])
        self.axis, self.long, self.short, self.centre = a, long_, short, (cx, cy)


class Road:
    __slots__ = ('id', 'tags', 'pts', 'cls', 'width', 'pave', 'kind', 'layer', 'bridge', 'tunnel', 'oneway', 'name')

    def __init__(self, id_, tags, pts, spec):
        self.id, self.tags, self.pts = id_, tags, pts
        self.cls, self.width, self.pave, self.kind = spec
        try:
            self.layer = int(float(tags.get('layer', '0')))
        except ValueError:
            self.layer = 0
        self.bridge = tags.get('bridge') not in (None, 'no')
        self.tunnel = tags.get('tunnel') not in (None, 'no') or tags.get('covered') == 'yes'
        self.oneway = tags.get('oneway') in ('yes', '1', '-1') or tags.get('junction') == 'roundabout'
        self.name = tags.get('name', '')
        lanes = tags.get('lanes')
        if lanes and self.kind == 'road' and lanes.isdigit():
            self.width = max(self.width, min(int(lanes), 6) * 3.1)
        w = tags.get('width')
        if w and self.kind in ('road', 'pedestrian'):
            try:
                self.width = min(max(float(w.split()[0]), 2.5), 20.0)
            except ValueError:
                pass
        if tags.get('service') == 'parking_aisle':
            self.width = 5.0
        if tags.get('footway') == 'sidewalk' or tags.get('footway') == 'crossing':
            self.width = 1.8


class Scene:
    def __init__(self, data):
        self.data = data
        d = data
        # ---- ground cover, biggest first so what lies inside paints over it
        self.cover = []
        for t, rings, i in d.areas(lambda t: True):
            k = cover_kind(t)
            if k:
                a = abs(area(rings[0]))
                self.cover.append((k, t, rings, i, a))
        self.cover.sort(key=lambda c: (-c[4], c[3]))
        # ---- water lines without an area (narrow rivers, streams)
        self.waterways = d.lines(lambda t: t.get('waterway') in ('river', 'canal', 'stream', 'drain', 'ditch'))
        self.coast = d.lines(lambda t: t.get('natural') == 'coastline')
        # ---- roads
        self.roads = []
        for t, p, i in d.lines(lambda t: 'highway' in t):
            spec = ROADS.get(t['highway'])
            if spec is None or t.get('area') == 'yes' or len(p) < 2:
                continue
            if t.get('access') == 'no' and t['highway'] in ('footway', 'path'):
                continue
            self.roads.append(Road(i, t, p, spec))
        self.roads.sort(key=lambda r: (r.layer, r.id))
        self.road_areas = d.areas(lambda t: t.get('highway') in ('pedestrian', 'footway') and t.get('area') == 'yes' or 'area:highway' in t)
        # ---- rail
        self.rail = d.lines(lambda t: t.get('railway') in ('rail', 'light_rail', 'narrow_gauge', 'preserved') and t.get('service') not in ('spur',) and 'tunnel' not in t)
        self.rail_service = [r for r in self.rail if r[0].get('service') in ('yard', 'siding', 'crossover')]
        self.rail_main = [r for r in self.rail if r[0].get('service') not in ('yard', 'siding', 'crossover')]
        self.platforms = d.areas(lambda t: t.get('railway') == 'platform' or t.get('public_transport') == 'platform' and t.get('railway') == 'platform')
        # ---- buildings
        self.buildings = []
        for t, rings, i in d.areas(lambda t: t.get('building', 'no') != 'no' and t.get('building') != 'construction'
                                   or t.get('building') == 'construction'):
            if not rings or len(rings[0]) < 4:
                continue
            if t.get('location') == 'underground' or t.get('layer', '0').startswith('-'):
                continue
            b = Building(i, t, rings, d.ways[i]['nodes'] if i > 0 else [])
            if b.area < 3:
                continue
            self.buildings.append(b)
        self._blocks()
        for b in self.buildings:
            b.kind = building_kind(b)
            b.height = building_height(b)
        # ---- trees, barriers, small things
        self.trees = d.points(lambda t: t.get('natural') == 'tree')
        self.tree_rows = d.lines(lambda t: t.get('natural') == 'tree_row')
        self.hedges = d.lines(lambda t: t.get('barrier') == 'hedge')
        self.walls = d.lines(lambda t: t.get('barrier') in ('wall', 'city_wall', 'retaining_wall'))
        self.fences = d.lines(lambda t: t.get('barrier') in ('fence', 'railing'))
        self.points = d.points(lambda t: True)
        self.piers = d.lines(lambda t: t.get('man_made') in ('pier', 'quay') or t.get('leisure') == 'slipway')

    def _blocks(self):
        """Houses that share nodes stand in one block (a terrace, a semi): they share a ridge."""
        parent = list(range(len(self.buildings)))

        def find(a):
            while parent[a] != a:
                parent[a] = parent[parent[a]]
                a = parent[a]
            return a

        owner = {}
        for k, b in enumerate(self.buildings):
            if b.tags.get('building') in FLAT_TYPES or b.area > 400:
                continue
            for n in set(b.nodes):
                if n in owner:
                    ra, rb = find(owner[n]), find(k)
                    if ra != rb:
                        parent[max(ra, rb)] = min(ra, rb)
                else:
                    owner[n] = k
        groups = {}
        for k in range(len(self.buildings)):
            groups.setdefault(find(k), []).append(k)
        for root, ks in groups.items():
            members = [self.buildings[k] for k in ks]
            pts = np.vstack([m.rings[0] for m in members])
            a, long_, short, cx, cy = min_area_rect(pts)
            blk = {'axis': a, 'n': len(members), 'id': min(m.id for m in members), 'centre': (cx, cy)}
            for m in members:
                m.block = blk


def cover_kind(t):
    lu, le, na, am = t.get('landuse'), t.get('leisure'), t.get('natural'), t.get('amenity')
    if na == 'water' or t.get('waterway') in ('riverbank', 'dock') or lu in ('reservoir', 'basin') or 'water' in t and na in (None, 'water'):
        return 'water'
    if le == 'swimming_pool':
        return 'pool'
    if le == 'pitch':
        return 'pitch'
    if le in ('track',) and t.get('area', 'yes') != 'no':
        return 'running_track'
    if le == 'playground':
        return 'playground'
    if le in ('stadium',):
        return 'stadium'
    if am == 'parking' and t.get('parking', 'surface') in ('surface', 'lane', 'street_side'):
        return 'parking'
    if am in ('school', 'kindergarten', 'college', 'university'):
        return 'school'
    if am == 'grave_yard' or lu == 'cemetery':
        return 'cemetery'
    if lu == 'allotments':
        return 'allotments'
    if na in ('wood',) or lu == 'forest':
        return 'wood'
    if na in ('scrub', 'heath'):
        return 'scrub'
    if na in ('wetland',):
        return 'wetland'
    if na in ('sand', 'beach'):
        return 'sand'
    if lu in ('meadow',) or na == 'grassland':
        return 'meadow'
    if lu in ('farmland',):
        return 'farmland'
    if lu in ('grass', 'village_green', 'recreation_ground', 'flowerbed') or le in ('park', 'garden', 'common', 'recreation_ground', 'dog_park', 'golf_course', 'miniature_golf', 'nature_reserve', 'playing_fields'):
        return 'park'
    if lu in ('industrial', 'commercial', 'retail', 'depot', 'garages', 'port', 'quarry'):
        return 'yard'
    if lu in ('railway',):
        return 'railway'
    if lu in ('construction', 'brownfield', 'landfill'):
        return 'construction'
    if t.get('highway') == 'pedestrian' and t.get('area') == 'yes' or t.get('place') == 'square':
        return 'paved'
    if le in ('sports_centre', 'marina') or am in ('marketplace',):
        return 'paved'
    if lu == 'residential':
        return 'residential'
    return None


def building_kind(b):
    t = b.tags
    bt = t.get('building', 'yes')
    shape = t.get('roof:shape')
    if bt in CHURCH_TYPES or t.get('amenity') == 'place_of_worship':
        return 'church'
    if bt in ('stadium', 'grandstand'):
        return 'stadium'
    if bt in ('roof', 'canopy', 'carport'):
        return 'canopy'
    if bt in ('shed', 'hut', 'garage', 'cabin', 'greenhouse'):
        return 'shed' if bt != 'greenhouse' else 'greenhouse'
    if shape == 'flat':
        return 'flat'
    if shape in ('gabled', 'pitched', 'saltbox'):
        return 'gabled'
    if shape in ('hipped', 'pyramidal', 'half-hipped'):
        return 'hipped'
    if bt in FLAT_TYPES or b.area > 450:
        return 'flat'
    if bt in ('apartments',):
        return 'hipped' if b.area < 500 else 'flat'
    if bt in ('school',):
        return 'hipped'
    if b.block and b.block['n'] > 1:
        return 'gabled'
    if bt in HOUSE_TYPES or bt == 'yes':
        return 'hipped' if (b.id % 5) < 2 and b.area > 60 else 'gabled'
    return 'gabled'


def building_height(b):
    t = b.tags
    for k in ('height', 'building:height'):
        if k in t:
            try:
                return float(t[k].split()[0])
            except ValueError:
                pass
    if 'building:levels' in t:
        try:
            return float(t['building:levels'].split(';')[0]) * 3.0 + 2.0
        except ValueError:
            pass
    k = b.kind
    bt = t.get('building', 'yes')
    if k == 'church':
        return 14.0
    if k in ('shed', 'canopy', 'greenhouse'):
        return 3.0
    if bt in ('garage', 'garages'):
        return 3.0
    if bt in ('apartments', 'office', 'hotel', 'hospital'):
        return 13.0
    if k == 'flat':
        return 8.0
    return 7.0
