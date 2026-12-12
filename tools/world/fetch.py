"""
Map data on disk: OpenStreetMap through the Overpass API, and Natural Earth's GeoJSON.

Every response is kept in tools/world/cache/ (not committed), named by a hash of the
question, so a second run asks nothing of anyone and gives the same bytes out. Requests go
one at a time, with a generic client name, and back off when a server is busy.
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, 'cache')
AGENT = 'world-map-build/0.1'
# the main server first; when it keeps refusing, the public mirrors in turn
OVERPASS = ['https://overpass-api.de/api/interpreter', 'https://overpass.kumi.systems/api/interpreter',
            'https://maps.mail.ru/osm/tools/overpass/api/interpreter']
NE_BASE = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/'


def _say(*a):
    print(*a, file=sys.stderr, flush=True)


def _get(url, data=None, timeout=400):
    req = urllib.request.Request(url, data=data, headers={'User-Agent': AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def overpass(query, label=''):
    """The JSON answer to an Overpass query, from the cache when it has been asked before."""
    os.makedirs(CACHE, exist_ok=True)
    key = hashlib.sha1(query.encode()).hexdigest()[:16]
    path = os.path.join(CACHE, f'osm_{key}.json')
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            return json.load(f)
    body = urllib.parse.urlencode({'data': query}).encode()
    wait = 10
    for attempt in range(15):
        url = OVERPASS[0] if attempt < 2 else OVERPASS[attempt % len(OVERPASS)]
        _say(f'overpass {label} (try {attempt + 1}, {url.split("/")[2]})')
        try:
            raw = _get(url, body)
            doc = json.loads(raw)
            if 'remark' in doc and 'error' in doc['remark'].lower():
                raise RuntimeError(doc['remark'])
            tmp = path + '.part'
            with open(tmp, 'wb') as f:
                f.write(raw)
            os.replace(tmp, path)
            _say(f'  {len(raw) / 1e6:.1f} MB, {len(doc["elements"])} elements')
            return doc
        except urllib.error.HTTPError as e:
            _say(f'  HTTP {e.code}')
            if e.code not in (429, 502, 503, 504):
                if e.code == 400:
                    raise
        except (urllib.error.URLError, TimeoutError, RuntimeError, json.JSONDecodeError, ConnectionError) as e:
            _say(f'  {type(e).__name__}: {str(e)[:200]}')
        time.sleep(wait)
        wait = min(wait * 2, 120)
    raise RuntimeError(f'overpass gave up: {label}')


def natural_earth(name):
    """The features of one Natural Earth GeoJSON file (e.g. 'ne_10m_land')."""
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, name + '.geojson')
    if not os.path.exists(path):
        _say('natural earth', name)
        raw = _get(NE_BASE + name + '.geojson', timeout=600)
        tmp = path + '.part'
        with open(tmp, 'wb') as f:
            f.write(raw)
        os.replace(tmp, path)
    with open(path, encoding='utf-8') as f:
        return json.load(f)['features']
