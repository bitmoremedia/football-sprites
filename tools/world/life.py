"""
life.json: the paths that things move along, for the game to animate (cars and buses, a
train, boats, fans walking to the ground), in pitch axes, real metres.

  roads  level 1: every drivable road over L1's square, ways joined into long runs where
         they carry on, stubs under 40 m dropped; level 2: only the main roads over L2's.
  rail   the running lines over L2's square (no sidings).
  river  centre lines of the navigable water over L2's square.
  walks  routes along real streets and footpaths from 300 to 500 m out, spread round the
         ground, each ending on the edge of the forecourt (stadium.py). Where a route runs
         along a road that has pavements it is moved onto the one on its left (pavements),
         so the fans the game walks along it are not in the traffic it drives down the road.
"""
import heapq
import math

import numpy as np

from canvas import clip_line_to_box, length, simplify
from geo import MPP, SIZE

DRIVE = {'primary', 'secondary', 'residential', 'service'}


def _flat(pts, nd=1):
    return [round(float(x), nd) for p in pts for x in p]


def _join(ways):
    """Join ways that carry on into each other (sharing an end node, same class) into runs.
    ways: list of (nodes, pts, key)."""
    ends = {}
    for k, (nodes, pts, key) in enumerate(ways):
        ends.setdefault((nodes[0], key), []).append(k)
        ends.setdefault((nodes[-1], key), []).append(k)
    used = [False] * len(ways)
    runs = []
    for k in range(len(ways)):
        if used[k]:
            continue
        used[k] = True
        nodes, pts, key = ways[k]
        nodes, pts = list(nodes), [tuple(p) for p in pts]
        for forward in (True, False):
            while True:
                end = nodes[-1] if forward else nodes[0]
                nxt = [j for j in ends.get((end, key), []) if not used[j]]
                if len(nxt) != 1 or len([j for j in ends.get((end, key), [])]) > 2:
                    break
                j = nxt[0]
                used[j] = True
                n2, p2, _ = ways[j]
                n2, p2 = list(n2), [tuple(p) for p in p2]
                if forward:
                    if n2[0] != end:
                        n2, p2 = n2[::-1], p2[::-1]
                    nodes, pts = nodes + n2[1:], pts + p2[1:]
                else:
                    if n2[-1] != end:
                        n2, p2 = n2[::-1], p2[::-1]
                    nodes, pts = n2[:-1] + nodes, p2[:-1] + pts
        runs.append((nodes, np.array(pts), key))
    return runs


def roads(scene, level, half, main_only):
    ways = []
    for r in scene.roads:
        if r.cls not in DRIVE or r.kind != 'road' or r.tunnel:
            continue
        if main_only and r.cls not in ('primary', 'secondary'):
            continue
        if r.tags.get('access') in ('no', 'private') or r.tags.get('service') in ('parking_aisle', 'driveway'):
            continue
        nodes = scene.data.ways[r.id]['nodes']
        if len(nodes) != len(r.pts):
            continue
        p = r.pts
        if np.abs(p[:, 0]).min() > half * 1.05 and np.abs(p[:, 1]).min() > half * 1.05:
            pass
        key = (r.cls, round(r.width, 1), r.oneway)
        ways.append((nodes, p, key))
    out = []
    for nodes, pts, (cls, width, oneway) in _join(ways):
        for piece in clip_line_to_box(pts, half):
            if length(piece) < 40:
                continue
            piece = simplify(piece, 0.4 if level == 1 else 1.5)
            out.append({'class': cls, 'level': level, 'width': width, 'oneway': bool(oneway), 'pts': _flat(piece)})
    return out


def rail(scene, half):
    ways = []
    for t, p, i in scene.rail_main:
        nodes = scene.data.ways[i]['nodes']
        if len(nodes) == len(p):
            ways.append((nodes, p, 'rail'))
    out = []
    for nodes, pts, key in _join(ways):
        for piece in clip_line_to_box(pts, half):
            if length(piece) >= 100:
                out.append({'pts': _flat(simplify(piece, 1.0))})
    return out


def river(scene, half):
    ways = []
    for t, p, i in scene.waterways:
        if t.get('waterway') not in ('river', 'canal') or t.get('tunnel'):
            continue
        try:
            if float(t.get('width', '30')) < 8:
                continue  # a brook, not for boats
        except ValueError:
            pass
        nodes = scene.data.ways[i]['nodes']
        if len(nodes) == len(p):
            w = 30.0
            try:
                w = float(t.get('width', w))
            except ValueError:
                pass
            ways.append((nodes, p, round(w, 1)))
    out = []
    for nodes, pts, w in _join(ways):
        for piece in clip_line_to_box(pts, half):
            if length(piece) >= 100:
                out.append({'width': w, 'pts': _flat(simplify(piece, 1.5))})
    return out


def walks(scene, near, n_routes=16):
    """Fans' routes to the ground: Dijkstra from the forecourt out along every walkable way,
    then one start 300 to 500 m out in each of n_routes directions, and its way in."""
    cv = near.cv
    fore = near.forecourt

    def inside(p):
        x, y = cv.pt(float(p[0]), float(p[1]))
        xi, yi = int(math.floor(x)), int(math.floor(y))
        return 0 <= xi < cv.size and 0 <= yi < cv.size and bool(fore[yi, xi])

    adj = {}
    pos = {}
    for r in scene.roads:
        if r.tunnel or r.tags.get('access') in ('no', 'private') or r.tags.get('highway') in ('motorway', 'trunk', 'motorway_link', 'trunk_link'):
            continue
        nodes = scene.data.ways[r.id]['nodes']
        if len(nodes) != len(r.pts):
            continue
        # people prefer pavements and paths to the middle of a road
        cost = 1.0 if r.kind in ('path', 'pedestrian', 'steps') or r.cls == 'residential' else 1.3
        for a, b, pa, pb in zip(nodes[:-1], nodes[1:], r.pts[:-1], r.pts[1:]):
            d = float(math.hypot(*(pb - pa)))
            adj.setdefault(a, []).append((b, d * cost))
            adj.setdefault(b, []).append((a, d * cost))
            pos[a], pos[b] = pa, pb
    # the gates: nodes on the forecourt with a neighbour off it, where a path comes in
    on = {n for n, p in pos.items() if inside(p)}
    gates = {n for n in on if any(m not in on for m, w in adj.get(n, []))}

    def dijkstra(src):
        dist, prev = {src: 0.0}, {}
        heap = [(0.0, src)]
        while heap:
            d, n = heapq.heappop(heap)
            if d > dist.get(n, 1e18) or d > 1500:
                continue
            if n in on and n != src:
                continue  # a route stops where it reaches the forecourt
            for m, w in adj.get(n, []):
                nd = d + w
                if nd < dist.get(m, 1e18):
                    dist[m] = nd
                    prev[m] = n
                    heapq.heappush(heap, (nd, m))
        return dist, prev

    routes = []
    used = set()
    for k in range(n_routes):
        a0 = 2 * math.pi * k / n_routes
        cands = []
        for widen in (1.0, 1.8):
            for n, p in pos.items():
                if n in on:
                    continue
                r = math.hypot(*p)
                if not 300 <= r <= 500:
                    continue
                ang = math.atan2(p[1], p[0])
                da = abs((ang - a0 + math.pi) % (2 * math.pi) - math.pi)
                if da > math.pi / n_routes * widen:
                    continue
                cands.append((abs(r - 420) + da * 300, n))
            if cands:
                break
        cands.sort()
        for score, n in cands[:10]:
            if n in used:
                continue
            dist, prev = dijkstra(n)
            # the gate on this side of the ground: near in steps, and facing the way it came
            best = None
            for g in gates:
                if g not in dist:
                    continue
                ga = math.atan2(pos[g][1], pos[g][0])
                dg = abs((ga - a0 + math.pi) % (2 * math.pi) - math.pi)
                sc = dist[g] + dg * 120
                if best is None or sc < best[0]:
                    best = (sc, g)
            if best is None:
                continue
            used.add(n)
            path = [best[1]]
            while path[-1] != n:
                path.append(prev[path[-1]])
            pts = [pos[m] for m in reversed(path)]
            break
        else:
            continue
        # end exactly on the forecourt's edge: walk the last segment in small steps
        a, b = np.array(pts[-2]), np.array(pts[-1])
        for t in np.linspace(0, 1, 200):
            q = a + (b - a) * t
            if inside(q):
                pts[-1] = q
                break
        pts = simplify(np.array(pts), 0.5)
        if length(pts) < 150:
            continue
        routes.append({'pts': _flat(pts)})
    return routes


# roads with pavements (scene.py ROADS: primary, secondary, residential), and how far into
# the pavement from the kerb a walker goes
PAVED = ('primary', 'secondary', 'residential')
PAVE_IN = 0.9


def _near_line(pts, p):
    """How far p is from a polyline (n x 2), and the way of its nearest segment (a unit)"""
    a, b = pts[:-1], pts[1:]
    d = b - a
    l2 = np.maximum((d * d).sum(axis=1), 1e-12)
    t = np.clip(((p - a) * d).sum(axis=1) / l2, 0, 1)
    q = a + d * t[:, None]
    dist = np.hypot(*(p - q).T)
    k = int(np.argmin(dist))
    return float(dist[k]), d[k] / math.sqrt(l2[k])


def pavements(roads, walks):
    """Each walk moved onto the pavement on its left where it runs along a road with
    pavements (roads: life.json's, level 1): a segment is along a road when both its ends are
    within half the road's width (and a metre) of the road's line, and it runs the same way
    as the road there. Its corners are mitred; its last point (on the forecourt's edge) stays.
    roads, walks: life.json's lists, changed in place."""
    lines = []
    for r in roads:
        if r['level'] == 1 and r['class'] in PAVED:
            pts = np.array(r['pts'], dtype=float).reshape(-1, 2)
            lines.append((pts, r['width'], pts.min(axis=0) - r['width'], pts.max(axis=0) + r['width']))
    for w in walks:
        pts = np.array(w['pts'], dtype=float).reshape(-1, 2)
        n = len(pts)
        if n < 2:
            continue
        off = np.zeros(n - 1)
        nrm = np.zeros((n - 1, 2))
        for k in range(n - 1):
            a, b = pts[k], pts[k + 1]
            d = b - a
            L = math.hypot(*d)
            if L < 1e-6:
                continue
            u = d / L
            nrm[k] = (-u[1], u[0])  # its left
            for line, width, lo, hi in lines:
                if (np.minimum(a, b) > hi).any() or (np.maximum(a, b) < lo).any():
                    continue
                da, wa = _near_line(line, a)
                db, _ = _near_line(line, b)
                if da <= width / 2 + 1 and db <= width / 2 + 1 and abs(float(u @ wa)) > 0.94:
                    off[k] = max(off[k], width / 2 + PAVE_IN)
        out = pts.copy()
        for i in range(n - 1 if n > 1 else n):  # (the last point stays)
            segs = [k for k in (i - 1, i) if 0 <= k < n - 1 and off[k] > 0]
            if not segs:
                continue
            if len(segs) == 2:
                a, b = nrm[segs[0]], nrm[segs[1]]
                dot = float(a @ b)
                if dot > -0.5:
                    m = (a * off[segs[0]] + b * off[segs[1]]) / (1 + dot)
                    if np.hypot(*m) > 2 * max(off[segs]):
                        m = m / np.hypot(*m) * 2 * max(off[segs])
                    out[i] = pts[i] + m
                    continue
            k = segs[-1]
            out[i] = pts[i] + nrm[k] * off[k]
        w['pts'] = _flat(out)
    return walks


def build(scene, near, frame):
    h1 = MPP[0] * SIZE / 2
    h2 = MPP[1] * SIZE / 2
    rd = roads(scene, 1, h1, False) + roads(scene, 2, h2, True)
    return {
        'roads': rd,
        'rail': rail(scene, h2),
        'river': river(scene, h2),
        'walks': pavements(rd, walks(scene, near)),
    }
