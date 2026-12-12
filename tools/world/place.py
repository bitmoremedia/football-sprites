"""
A place: the files the game reads, and the order they are painted in.

THE CONTRACT (the game is built against exactly this; change it only with the game):

  playground/world/places/<name>/
    L1.png .. L8.png  2048 x 2048, 8-bit greyscale (mode L, not a palette PNG); the grey
                      value is a colour number into the palette. 0 is nothing (the game
                      draws space there): only outside the globe in L8.
    palette.png       256 x 1 RGBA: colour number n at x = n.
    place.json        name, title, lat, lon (the pitch centre), bearing (compass bearing of
                      picture-up), pitch {length, width} (real metres), size (2048), levels
                      [{file, mpp, caption, credit: "osm" | "ne"}] L1 first, palette,
                      footprint {u, v} (cleared in L1 and L2), icon {u, v} (the painted
                      stadium in L2 to L4), life ("life.json").
    life.json         polylines in pitch axes, flat [u, v, u, v, ...] rounded to 0.1 m:
                      roads [{class, level, width, oneway, pts}], rail [{pts}],
                      river [{width, pts}], walks [{pts}].

  Pitch axes: real metres from the centre of the real pitch; v along its long axis,
  positive towards the top of every picture; u across, positive to the right. A level's
  pixel: column = 1024 + u / mpp, row = 1024 - v / mpp (continuous; pixel i covers
  [i, i + 1)), so the pitch centre is the corner between pixels 1023 and 1024.
  mpp: 0.6 for L1, four times as much each level out.
"""
import json
import os
import struct
import zlib

import numpy as np
from PIL import Image

import geo
import osm
from palette import COLOURS, palette_image
from stadium import FOOTPRINT, ICON

CREDITS = ['osm', 'osm', 'osm', 'osm', 'osm', 'ne', 'ne', 'ne']


def write_grey_png(path, a):
    """An 8-bit greyscale PNG with no row filter: colour numbers are not brightnesses, and
    for flat areas of them 'no filter' packs a fifth smaller than Pillow's choice."""
    h, w = a.shape
    raw = np.concatenate([np.zeros((h, 1), dtype=np.uint8), a], axis=1).tobytes()
    c = zlib.compressobj(9, zlib.DEFLATED, 15, 9, zlib.Z_DEFAULT_STRATEGY)
    data = c.compress(raw) + c.flush()

    def chunk(kind, body):
        return struct.pack('>I', len(body)) + kind + body + struct.pack('>I', zlib.crc32(kind + body) & 0xffffffff)

    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n')
        f.write(chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 0, 0, 0, 0)))
        f.write(chunk(b'IDAT', data))
        f.write(chunk(b'IEND', b''))


def save_level(out, n, a):
    assert a.shape == (geo.SIZE, geo.SIZE) and a.dtype == np.uint8
    assert int(a.max()) < len(COLOURS), f'L{n} uses a colour number the palette lacks'
    if n != 8:
        assert not (a == 0).any(), f'L{n} has nothing (colour 0) in it'
    write_grey_png(os.path.join(out, f'L{n}.png'), a)


def build(frame, out, name, title, captions, pitch, levels, log, county_source='osm'):
    os.makedirs(out, exist_ok=True)
    palette_image().save(os.path.join(out, 'palette.png'), optimize=True)
    # L1 is always painted: life.json's walks end on its forecourt
    near_data = osm.load_near(frame)
    from scene import Scene
    from near import Near
    scene = Scene(near_data)
    l1 = Near(scene, 1, log)
    if 1 in levels:
        save_level(out, 1, l1.paint().a)
        log('L1 painted')
    else:
        l1.paint()
    if 2 in levels:
        l2 = Near(scene, 2, log)
        save_level(out, 2, l2.paint().a)
        log('L2 painted')
    county = None
    if 3 in levels:
        import mid
        save_level(out, 3, mid.paint_l3(frame, osm.load_city(frame), log, scene).a)
        log('L3 painted')
    county_credit = 'osm'
    credits = list(CREDITS)
    try:
        # levels not painted this time keep the credit they were painted with
        with open(os.path.join(out, 'place.json')) as f:
            old = json.load(f)['levels']
        for n in range(8):
            if n + 1 not in levels:
                credits[n] = old[n]['credit']
    except (OSError, ValueError, KeyError, IndexError):
        pass
    if 4 in levels or 5 in levels:
        try:
            if county_source != 'osm':
                raise RuntimeError('--county ne')
            county = osm.load_county(frame)
        except RuntimeError as e:
            log(f'L4: OpenStreetMap would not answer ({e}): the county from Natural Earth 10m instead')
            # still OpenStreetMap's credit: the middle quarter is the city's own data
            county = osm.county_from_natural_earth(frame, osm.load_city(frame))
        credits[3] = county_credit
    if 4 in levels:
        import mid
        save_level(out, 4, mid.paint_l4(frame, county, log).a)
        log('L4 painted')
    if 5 in levels:
        import far
        try:
            if county_source != 'osm':
                raise RuntimeError('--county ne')
            coast = osm.load_coast(frame)
        except RuntimeError as e:
            log(f'L5: no coast from OpenStreetMap ({e})')
            coast = None
        # L5 is painted from Natural Earth, but on OpenStreetMap's coast when it has it
        credits[4] = 'osm' if coast is not None else 'ne'
        save_level(out, 5, far.paint_l5(frame, coast, county, log).a)
        log('L5 painted')
    for n in (6, 7):
        if n in levels:
            import far
            save_level(out, n, far.paint_lonlat_level(frame, n, log).a)
            log(f'L{n} painted')
    if 8 in levels:
        import far
        save_level(out, 8, far.paint_l8(frame, log).a)
        log('L8 painted')
    import life
    life_doc = life.build(scene, l1, frame)
    with open(os.path.join(out, 'life.json'), 'w') as f:
        json.dump(life_doc, f, separators=(',', ':'))
    doc = {
        'name': name, 'title': title,
        'lat': round(frame.lat, 7), 'lon': round(frame.lon, 7),
        'bearing': round(frame.bearing, 1),
        'pitch': {'length': pitch[0], 'width': pitch[1]},
        'size': geo.SIZE,
        'levels': [{'file': f'L{n + 1}.png', 'mpp': round(geo.MPP[n], 4), 'caption': captions[n], 'credit': credits[n]} for n in range(8)],
        'palette': 'palette.png',
        'footprint': FOOTPRINT,
        'icon': ICON,
        'life': 'life.json',
    }
    with open(os.path.join(out, 'place.json'), 'w') as f:
        json.dump(doc, f, indent=2)
        f.write('\n')
    jokes = getattr(l1, 'jokes', [])
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'cache', f'{name}_notes.json'), 'w') as f:
        json.dump({'overlap': l1.overlap, 'jokes': [(w, float(u), float(v)) for w, u, v in jokes]}, f, indent=1)
    log('footprint overlapped: ' + json.dumps(l1.overlap))
    for w, u, v in jokes:
        log(f'  story: {w} at u {float(u):.0f}, v {float(v):.0f}')
