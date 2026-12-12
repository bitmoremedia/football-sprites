#!/usr/bin/env python3
"""
Paint the world round a stadium: eight square pictures centred on its pitch, each four
times as far across as the last, for the game to zoom out through.

    python tools/world/build_world.py --lat 52.6222 --lon 1.3093 --name carrow_road \\
        [--bearing 44] [--title "CARROW ROAD"] [--captions "THE STREETS,NORWICH,..."] [--levels 1,2]

Writes playground/world/places/<name>/: L1.png .. L8.png (2048 x 2048, 8-bit greyscale, the
grey value is a colour number), palette.png (256 x 1 RGBA), place.json and life.json. The
contract between these files and the game is in the header of place.py.

Map data, and what it is used for:

  OpenStreetMap, (c) OpenStreetMap contributors, under the Open Database Licence (ODbL),
  fetched through the Overpass API: L1 (the streets) and L2 (the town), every building,
  road, garden, the river and the railway; L3 (the city) land use, woods, water, roads,
  rail and building centres; L4 (the county) coast, water, woods, towns, main roads, rail;
  L5's coastline; and every path in life.json. The game must show the credit with them.
  When Overpass will not answer for the county (or with --county ne), L4 is painted from the
  city's OpenStreetMap data in its middle and Natural Earth 10m round it (credited "osm"
  still), and L5 on Natural Earth's coast (credited "ne").

  Natural Earth (public domain, naturalearthdata.com), fetched from the GeoJSON copy at
  github.com/nvkelso/natural-earth-vector: L5's lakes, rivers and towns, and all of L6
  (10m), L7 (50m) and L8 (110m).

Everything fetched is kept in tools/world/cache/ (not committed): the same inputs and cache
give the same bytes out. Trees and the little stories are placed by seeded hashes, never at
random per run.
"""
import argparse
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402

import geo  # noqa: E402
import osm  # noqa: E402
import place  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAPTIONS = ['THE STREETS', 'THE TOWN', 'THE CITY', 'THE COUNTY', 'THE REGION', 'THE COUNTRY', 'THE CONTINENT', 'EARTH']


def log(*a):
    print(*a, file=sys.stderr, flush=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--lat', type=float, required=True)
    ap.add_argument('--lon', type=float, required=True)
    ap.add_argument('--name', required=True, help='the place directory under playground/world/places/')
    ap.add_argument('--bearing', type=float, default=None, help='compass bearing of picture-up (default: the pitch\'s long axis)')
    ap.add_argument('--title', default=None)
    ap.add_argument('--captions', default=None, help='eight captions, comma separated, L1 first')
    ap.add_argument('--levels', default='1,2,3,4,5,6,7,8', help='only paint these (the rest are left as they are)')
    ap.add_argument('--county', choices=['osm', 'ne'], default='osm',
                    help='ne: do not ask Overpass for the county and the coast (it is often too busy)')
    ap.add_argument('--out', default=None, help='write here instead of playground/world/places/<name>/')
    a = ap.parse_args()

    t0 = time.time()
    clat, clon, bearing, length, width, pitch_id = osm.find_pitch(geo.Frame, a.lat, a.lon)
    if a.bearing is not None:
        bearing = a.bearing % 360
    log(f'pitch {pitch_id}: centre {clat:.6f}, {clon:.6f}, {length:.1f} x {width:.1f} m, picture-up {bearing:.1f} deg')
    frame = geo.Frame(clat, clon, bearing)
    captions = a.captions.split(',') if a.captions else CAPTIONS
    if len(captions) != 8:
        sys.exit('--captions needs eight')
    out = a.out or os.path.join(ROOT, 'playground', 'world', 'places', a.name)
    levels = [int(x) for x in a.levels.split(',')]
    place.build(frame, out, a.name, a.title or a.name.replace('_', ' ').upper(), captions,
                (round(length, 1), round(width, 1)), levels, log, county_source=a.county)
    log(f'done in {time.time() - t0:.0f} s')


if __name__ == '__main__':
    main()
