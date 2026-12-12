"""
The two near levels, from OpenStreetMap: the streets (L1, 0.6 m a pixel) and the town (L2,
2.4 m a pixel). Both paint the same scene (scene.py), L1 with every detail and L2 with
fewer, bolder shapes, in the same colours.

Order of painting: the ground and what covers it, gardens, water, rail, roads, buildings,
trees, then the small things and the stories (stories.py), and last the stadium's
forecourt (stadium.py), which clears the middle for the game's own ground.
"""
import math

import numpy as np

from canvas import (Canvas, Rng, chaikin, dilate, distance, edge, erode, hash1, hash2, labels_grow, length, resample,
                    shift)
from common import coast_land, paint_sea
from geo import MPP, SIZE, min_area_rect
from kit import CAR_PAINT, Trees, car, local_mask, oriented_box, paint_roof, put
from palette import C, SHADE
from scene import HOUSE_TYPES


class Near:
    def __init__(self, scene, level, log):
        self.s = scene
        self.level = level
        self.mpp = MPP[level - 1]
        self.cv = Canvas(self.mpp, fill=C('grass'))
        self.detail = level == 1
        self.log = log
        self.half = self.mpp * SIZE / 2
        self.trees = Trees(self.cv)
        self.rng = Rng(1000 + level)
        # masks other painters want
        self.water = np.zeros(self.cv.a.shape, dtype=bool)
        self.roads = np.zeros(self.cv.a.shape, dtype=bool)
        self.built = np.zeros(self.cv.a.shape, dtype=bool)
        self.gardens = np.zeros(self.cv.a.shape, dtype=bool)
        self.parks = []       # (tags, local mask, x0, y0, id)
        self.kinds = {}       # cover kind -> list of (tags, (m, x0, y0), id)

    def visible(self, pts, pad=0.0):
        h = self.half + pad
        p = np.asarray(pts)
        return not (p[:, 0].max() < -h or p[:, 0].min() > h or p[:, 1].max() < -h or p[:, 1].min() > h)

    # ------------------------------------------------------------------ everything
    def paint(self):
        self.ground()
        self.cover()
        self.sea()
        self.paint_water()
        if self.detail:
            self.garden_plots()
        self.paint_rail()
        self.paint_roads()
        self.paint_buildings()
        self.plant_trees()
        self.trees.paint(0.6 if self.detail else 0.5, blocked=self.built)
        import stadium
        self.overlap = stadium.clear(self)
        self.jokes = []
        if self.detail:
            stadium.matchday(self, self.jokes)
            from stories import tell
            tell(self, self.jokes)
        else:
            stadium.icon_l2(self.cv)
        return self.cv

    # ------------------------------------------------------------------ the ground
    def ground(self):
        cv = self.cv
        # a sparse lawn speckle; sparser in the town, where it would cost more than it shows
        sp = cv.speckle(0.06 if self.detail else 0.03, 101, period=64)
        cv.fill(sp, C('grass_mow'))

    def cover(self):
        cv = self.cv
        for kind, t, rings, i, a in self.s.cover:
            if not self.visible(rings[0]):
                continue
            if a < (self.mpp * self.mpp * 2):
                continue
            lm = local_mask(cv, rings)
            if lm is None:
                continue
            self.kinds.setdefault(kind, []).append((t, lm, i))
            fn = getattr(self, 'cover_' + kind, None)
            if fn:
                fn(t, lm, i, rings)

    def _xy(self, lm):
        m, x0, y0 = lm
        h, w = m.shape
        yy, xx = np.mgrid[0:h, 0:w]
        return xx + x0, yy + y0

    def _stripes(self, lm, rings, period, c0, c1, angle=None):
        m, x0, y0 = lm
        xx, yy = self._xy(lm)
        if angle is None:
            angle = min_area_rect(rings[0])[0]
        d = np.array([math.cos(angle), -math.sin(angle)])
        along = (xx + 0.5) * d[1] * -1 + (yy + 0.5) * d[0]  # across the long axis: stripes along it
        band = (np.floor(along / period).astype(int) % 2) == 0
        return np.where(band, c0, c1).astype(np.uint8)

    def cover_residential(self, t, lm, i, rings):
        put(self.cv, lm[0], lm[1], lm[2], C('grass'))
        sp = hash2(self._xy(lm)[0] % 64, self._xy(lm)[1] % 64, 101) < (0.06 if self.detail else 0.03)
        put(self.cv, lm[0] & sp, lm[1], lm[2], C('grass_mow'))

    def cover_park(self, t, lm, i, rings):
        if self.detail:
            col = self._stripes(lm, rings, 5, C('grass'), C('grass_mow'))
        else:
            col = C('grass')
        put(self.cv, lm[0], lm[1], lm[2], col)
        self.parks.append((t, lm, i, rings))

    def cover_meadow(self, t, lm, i, rings):
        xx, yy = self._xy(lm)
        k = hash2(xx % 61, yy % 59, 103)
        col = np.where(k < 0.25, C('rough_dark'), C('rough')).astype(np.uint8)
        if self.detail:
            col = np.where(k > 0.992, C('yellow'), np.where(k > 0.985, C('white'), col)).astype(np.uint8)
        put(self.cv, lm[0], lm[1], lm[2], col)

    def cover_farmland(self, t, lm, i, rings):
        from mid import crop as crop_of
        crop = crop_of(i)
        col = self._stripes(lm, rings, 2 if self.detail else 1, C(crop), SHADE[C(crop)] if self.detail else C(crop))
        put(self.cv, lm[0], lm[1], lm[2], col)

    def cover_scrub(self, t, lm, i, rings):
        self.cover_meadow(t, lm, i, rings)
        m, x0, y0 = lm
        cells = np.argwhere(m)
        rng = Rng(i & 0xffffffff)
        n = int(len(cells) * (0.01 if self.detail else 0.02))
        for q in range(n):
            j, k = cells[rng.randint(0, len(cells) - 1)]
            self.trees.add(x0 + k + 0.5, y0 + j + 0.5, rng.uniform(1.0, 2.2) if self.detail else 0.8, 0)

    def cover_wetland(self, t, lm, i, rings):
        self.cover_meadow(t, lm, i, rings)
        xx, yy = self._xy(lm)
        reeds = (hash2(xx // 2 % 37, yy % 41, 104) < 0.2)
        put(self.cv, lm[0] & reeds, lm[1], lm[2], C('reed'))

    def cover_sand(self, t, lm, i, rings):
        put(self.cv, lm[0], lm[1], lm[2], C('sand'))

    def cover_wood(self, t, lm, i, rings):
        m, x0, y0 = lm
        put(self.cv, m, x0, y0, C('tree_dark'))
        # a canopy of crowns on a jittered grid
        step = 7 if self.detail else 2.5
        r = 4.2 if self.detail else 1.6
        h, w = m.shape
        rng = Rng(i & 0xffffffff)
        for gy in np.arange(0, h, step):
            for gx in np.arange(0, w, step):
                x = gx + rng.uniform(-step * 0.4, step * 0.4) + (step / 2 if int(gy / step) % 2 else 0)
                y = gy + rng.uniform(-step * 0.4, step * 0.4)
                xi, yi = int(x), int(y)
                if 0 <= xi < w and 0 <= yi < h and m[yi, xi]:
                    conifer = t.get('leaf_type') == 'needleleaved'
                    self.trees.add(x0 + x, y0 + y, r * rng.uniform(0.8, 1.2), 1 if conifer else 0)

    def cover_water(self, t, lm, i, rings):
        put(self.cv, lm[0], lm[1], lm[2], C('water'))
        self._water_or(lm)

    def _water_or(self, lm):
        m, x0, y0 = lm
        h, w = m.shape
        self.water[y0:y0 + h, x0:x0 + w] |= m

    def cover_pool(self, t, lm, i, rings):
        m, x0, y0 = lm
        put(self.cv, m, x0, y0, C('water_light'))
        if self.detail:
            col = self._stripes(lm, rings, 2.5 / self.mpp, C('water_light'), C('water_light'))
            e = m & ~erode(m, 1)
            put(self.cv, e, x0, y0, C('white'))

    def cover_pitch(self, t, lm, i, rings):
        m, x0, y0 = lm
        sport = t.get('sport', '')
        surface = t.get('surface', '')
        if 'tennis' in sport:
            put(self.cv, m, x0, y0, C('teal') if hash1(i, 6) < 0.6 else C('tile'))
        elif sport in ('basketball', 'multi', 'netball') or surface in ('asphalt', 'tarmac', 'concrete'):
            put(self.cv, m, x0, y0, C('tarmac_light'))
        elif 'bowls' in sport:
            put(self.cv, m, x0, y0, self._stripes(lm, rings, 2, C('pitch'), C('pitch_mow')) if self.detail else C('pitch'))
        else:
            # a football pitch: never quite as green as the real one in the middle
            put(self.cv, m, x0, y0, self._stripes(lm, rings, 4 if self.detail else 2, C('grass'), C('grass_mow')))
        self._lines(m, x0, y0, rings, sport)

    def _lines(self, m, x0, y0, rings, sport):
        """White lines round a pitch, and halfway, on its own rectangle."""
        a, L, W, cu, cv_ = min_area_rect(rings[0])
        cv = self.cv
        if L < 12 or not self.detail and L < 40:
            return
        inset = 1.0
        hl, hw = L / 2 - inset, W / 2 - inset
        d = np.array([math.cos(a), math.sin(a)])
        n = np.array([-math.sin(a), math.cos(a)])
        c = np.array([cu, cv_])
        corners = [c + d * hl + n * hw, c - d * hl + n * hw, c - d * hl - n * hw, c + d * hl - n * hw, c + d * hl + n * hw]
        cv.fill(cv.arr(cv.mask_lines([np.array(corners)], 1, round_=False)), C('paint'))
        if 'tennis' in sport or sport in ('basketball', 'netball') or 'soccer' in sport or sport in ('football', 'rugby_union', 'multi', ''):
            mid = [c + n * hw, c - n * hw]
            cv.fill(cv.arr(cv.mask_lines([np.array(mid)], 1, round_=False)), C('paint'))
        if ('soccer' in sport or sport in ('football', '')) and self.detail and L > 30:
            r = min(9.15, W / 6)
            th = np.linspace(0, 2 * math.pi, 40)
            circ = c + np.stack([np.cos(th) * r, np.sin(th) * r], axis=1)
            cv.fill(cv.arr(cv.mask_lines([circ], 1, round_=False)), C('paint'))
            for sgn in (1, -1):
                bw, bd = min(20, W * 0.3), min(8, L * 0.12)
                end = c + d * hl * sgn
                box = [end + n * bw, end - d * bd * sgn + n * bw, end - d * bd * sgn - n * bw, end - n * bw]
                cv.fill(cv.arr(cv.mask_lines([np.array(box)], 1, round_=False)), C('paint'))
                gx, gy = cv.pt(*(end + d * 0.6 * sgn))
                for k in (-1, 0, 1):
                    q = end + d * 0.8 * sgn + n * k * 1.2
                    cv.set_px(*cv.pt(*q), C('white'))

    def cover_running_track(self, t, lm, i, rings):
        put(self.cv, lm[0], lm[1], lm[2], C('tile'))

    def cover_playground(self, t, lm, i, rings):
        m, x0, y0 = lm
        put(self.cv, m, x0, y0, C('tarmac_light') if hash1(i, 7) < 0.5 else C('gravel'))
        if self.detail:
            from stories import playground_kit
            playground_kit(self, lm, i)

    def cover_stadium(self, t, lm, i, rings):
        put(self.cv, lm[0], lm[1], lm[2], C('paving'))

    def cover_parking(self, t, lm, i, rings):
        m, x0, y0 = lm
        put(self.cv, m, x0, y0, C('tarmac'))
        if self.detail:
            self._car_park(t, lm, i, rings)
        else:
            # rows of cars two pixels long, a pixel of tarmac between rows
            xx, yy = self._xy(lm)
            slot = hash2(xx // 2, yy // 3, i & 0xffff)
            cars = (slot < 0.55) & ((yy % 3) == 1) & ((xx % 2) == 0) & erode(m, 1)
            cars |= shift(cars, 1, 0) & erode(m, 1)
            col = np.array([C(c) for c in CAR_PAINT], dtype=np.uint8)[(hash2(xx // 2, yy // 3, 9) * len(CAR_PAINT)).astype(int)]
            put(self.cv, cars, x0, y0, col)

    def _car_park(self, t, lm, i, rings):
        """Rows of bays along the car park's long side, with cars in most of them."""
        m, x0, y0 = lm
        cv = self.cv
        a, L, W, cu, cv_ = min_area_rect(rings[0])
        inner = erode(m, 2)
        d = np.array([math.cos(a), math.sin(a)])
        n = np.array([-math.sin(a), math.cos(a)])
        c = np.array([cu, cv_])
        rng = Rng(i & 0xffffffff)
        bay_w, bay_d, aisle = 2.5, 5.0, 6.0
        full = 0.55 + 0.4 * rng.random()
        # rows: bay, bay, aisle, repeating across the width
        k = -W / 2 + 0.5
        row = 0
        while k + bay_d <= W / 2:
            for s in np.arange(-L / 2 + 1.5, L / 2 - 1.5, bay_w):
                centre = c + d * (s + bay_w / 2) + n * (k + bay_d / 2)
                x, y = cv.pt(*centre)
                xi, yi = int(x) - x0, int(y) - y0
                if not (0 <= yi < m.shape[0] and 0 <= xi < m.shape[1] and inner[yi, xi]):
                    continue
                # the bay's white line
                e0 = c + d * s + n * k
                e1 = c + d * s + n * (k + bay_d)
                for q in np.linspace(0.15, 0.85, 4):
                    pq = e0 + (e1 - e0) * q
                    cv.set_px(*cv.pt(*pq), C('paint'))
                if rng.random() < full:
                    ang = math.atan2(-n[1], n[0])
                    car(cv, x, y, ang + (math.pi if row % 2 else 0), rng.choice(CAR_PAINT), length=4.3 / self.mpp, width=1.9 / self.mpp)
            k += bay_d
            row += 1
            if row % 2 == 0:
                k += aisle

    def cover_school(self, t, lm, i, rings):
        put(self.cv, lm[0], lm[1], lm[2], C('grass'))
        self.parks.append((t, lm, i, rings))

    def cover_cemetery(self, t, lm, i, rings):
        m, x0, y0 = lm
        put(self.cv, m, x0, y0, C('grass'))
        if self.detail:
            from stories import graves
            graves(self, lm, i, rings)

    def cover_allotments(self, t, lm, i, rings):
        m, x0, y0 = lm
        a = min_area_rect(rings[0])[0]
        xx, yy = self._xy(lm)
        d = np.array([math.cos(a), -math.sin(a)])
        along = (xx + 0.5) * d[0] + (yy + 0.5) * d[1]
        across = -(xx + 0.5) * d[1] + (yy + 0.5) * d[0]
        pw = 10.0 / self.mpp
        plot = np.floor(along / pw).astype(int)
        half = np.floor(across / (25.0 / self.mpp)).astype(int)
        k = hash2(plot + 500, half + 500, i & 0xffff)
        rows = (np.floor(across / (1.2 if self.detail else 2)).astype(int) % 2) == 0
        crop = np.where(k < 0.3, np.where(rows, C('soil'), C('tree_light')),
                        np.where(k < 0.55, np.where(rows, C('soil'), C('field_plough')),
                                 np.where(k < 0.8, C('rough'), np.where(rows, C('grass_mow'), C('soil')))))
        path = (np.abs(along - (plot + 0.5) * pw) > pw / 2 - (0.8 / self.mpp))
        col = np.where(path, C('grass'), crop).astype(np.uint8)
        put(self.cv, m, x0, y0, col)
        if self.detail:
            from stories import allotment_sheds
            allotment_sheds(self, lm, i, a, pw, k, plot)

    def cover_yard(self, t, lm, i, rings):
        xx, yy = self._xy(lm)
        k = hash2(xx % 53, yy % 47, 107)
        col = np.where(k < 0.05, C('tarmac'), C('tarmac_light')).astype(np.uint8)
        put(self.cv, lm[0], lm[1], lm[2], col)

    def cover_railway(self, t, lm, i, rings):
        xx, yy = self._xy(lm)
        k = hash2(xx % 41, yy % 43, 108)
        col = np.where(k < 0.3, C('gravel'), C('ballast')).astype(np.uint8)
        put(self.cv, lm[0], lm[1], lm[2], col)

    def cover_construction(self, t, lm, i, rings):
        xx, yy = self._xy(lm)
        k = hash2(xx % 37, yy % 31, 109)
        col = np.where(k < 0.12, C('soil'), np.where(k < 0.2, C('rough'), C('gravel'))).astype(np.uint8)
        put(self.cv, lm[0], lm[1], lm[2], col)

    def cover_paved(self, t, lm, i, rings):
        xx, yy = self._xy(lm)
        col = np.where((xx % 4 == 0) & (yy % 4 == 0), C('paving_dark'), C('paving')).astype(np.uint8) if self.detail else C('paving')
        put(self.cv, lm[0], lm[1], lm[2], col)

    # ------------------------------------------------------------------ the sea, if the place has a coast
    def sea(self):
        if not self.s.coast:
            return
        from common import join_lines
        lines = join_lines([p for t, p, i in self.s.coast], eps=0.5)
        land = coast_land(self.cv, lines)
        sea = paint_sea(self.cv, land, shelf_px=int(1500 / self.mpp) if self.level > 2 else 40)
        self.water |= sea

    # ------------------------------------------------------------------ water
    def paint_water(self):
        cv = self.cv
        # rivers and streams drawn as lines where there is no area for them
        for t, p, i in self.s.waterways:
            if not self.visible(p, 50):
                continue
            if t.get('tunnel') in ('culvert', 'yes'):
                continue
            ww = t.get('waterway')
            w = {'river': 14.0, 'canal': 10.0, 'stream': 2.0, 'drain': 1.5, 'ditch': 1.0}[ww]
            try:
                w = float(t.get('width', w))
            except ValueError:
                pass
            px = max(1.0, w / self.mpp)
            m = cv.arr(cv.mask_lines([p], px))
            cv.fill(m, C('water'))
            self.water |= m
        wt = self.water
        # banks: where land meets water, mud and clumps of reeds on the land, a darker
        # line in the water under the bank's lip (its shadow falls down and right)
        land_edge = dilate(wt, 1, diag=False) & ~wt
        if self.detail:
            reeds = land_edge & (hash2(cv.xx // 3, cv.yy // 3, 111) < 0.35)
            cv.fill(land_edge & ~self.roads, C('mud'))
            cv.fill(reeds, C('reed'))
            cv.fill(dilate(land_edge, 1, diag=False) & ~wt & reeds.any() & (hash2(cv.xx // 2, cv.yy // 2, 112) < 0.25) & ~land_edge & (cv.a != C('tarmac')), C('reed'))
        lip = wt & (shift(~wt, 1, 1) | shift(~wt, 1, 0) | shift(~wt, 0, 1))
        cv.fill(lip, C('water_shade'))
        # a sparse ripple: short light dashes on a short period
        rip = wt & ~lip & ((hash2(cv.xx // 4 % 29, cv.yy % 31, 113) < (0.05 if self.detail else 0.06)) & ((cv.xx % 4) != 0))
        cv.fill(rip, C('water_light'))

    # ------------------------------------------------------------------ rail
    def paint_rail(self):
        cv = self.cv
        lines = [p for t, p, i in self.s.rail if self.visible(p, 30) and int(t.get('layer', '0') or 0) <= 0 and t.get('bridge') in (None, 'no')]
        self._rail(lines)
        for t, rings, i in self.s.platforms:
            if not self.visible(rings[0]):
                continue
            lm = local_mask(cv, rings)
            if lm is None:
                continue
            m, x0, y0 = lm
            put(cv, m, x0, y0, C('paving'))
            if self.detail:
                put(cv, m & ~erode(m, 1, diag=False), x0, y0, C('paint_yellow'))

    def _rail(self, lines, bridge=False):
        cv = self.cv
        if not lines:
            return
        bal = cv.arr(cv.mask_lines(lines, max(2, 3.6 / self.mpp)))
        cv.fill(bal, C('ballast'))
        if self.detail:
            # sleepers across the line every other pixel, then the two rails on them
            sl = np.zeros(cv.a.shape, dtype=bool)
            rails = []
            for p in lines:
                q, d = resample(p, self.mpp * 2.0)
                n = np.stack([-d[:, 1], d[:, 0]], axis=1)
                for a, b in ((q - n * 1.3, q + n * 1.3),):
                    pa, pb = cv.px(a), cv.px(b)
                    for s, e in zip(pa, pb):
                        xs = np.linspace(s[0], e[0], 5)
                        ys = np.linspace(s[1], e[1], 5)
                        xi, yi = np.floor(xs).astype(int), np.floor(ys).astype(int)
                        ok = (xi >= 0) & (xi < cv.size) & (yi >= 0) & (yi < cv.size)
                        sl[yi[ok], xi[ok]] = True
                rails.append(_offset(p, 0.72))
                rails.append(_offset(p, -0.72))
            cv.fill(sl, C('sleeper'))
            cv.fill(cv.arr(cv.mask_lines(rails, 1, round_=False)), C('rail'))
        else:
            cv.fill(cv.arr(cv.mask_lines(lines, 1, round_=False)) & ((cv.xx + cv.yy) % 2 == 0), C('sleeper'))

    # ------------------------------------------------------------------ roads
    def paint_roads(self):
        cv = self.cv
        s = self.s
        vis = [r for r in s.roads if self.visible(r.pts, 40) and not r.tunnel]
        low = [r for r in vis if r.layer <= 0 and not r.bridge]
        high = [r for r in vis if r.layer > 0 or r.bridge]
        self._road_set(low)
        # bridges: over water and rail, with a parapet and a shadow
        bl = [p for t, p, i in s.rail if self.visible(p, 30) and (int(t.get('layer', '0') or 0) > 0 or t.get('bridge') not in (None, 'no'))]
        for layer in sorted(set(r.layer for r in high) | {1}):
            group = [r for r in high if max(r.layer, 1) == layer]
            if group:
                self._bridges(group)
            if layer == 1 and bl:
                self._rail(bl, bridge=True)

    def _road_set(self, roads, bridge=False):
        cv = self.cv
        detail = self.detail
        mpp = self.mpp
        paths = [r for r in roads if r.kind in ('path', 'steps', 'track')]
        ped = [r for r in roads if r.kind == 'pedestrian']
        car_roads = [r for r in roads if r.kind == 'road']
        # paths first: under everything else
        if paths:
            for r in paths:
                w = max(1, r.width / mpp) if detail else 1
                col = C('gravel') if r.kind == 'track' or r.tags.get('surface') in ('gravel', 'dirt', 'ground', 'compacted', 'unpaved', 'grass') else (C('path') if r.tags.get('highway') in ('path', 'bridleway') else C('pavement'))
                if not detail and r.tags.get('highway') == 'footway' and r.tags.get('footway') == 'sidewalk':
                    continue
                if not detail and r.kind == 'path' and length(r.pts) < 25:
                    continue
                m = cv.arr(cv.mask_lines([r.pts], w))
                cv.fill(m & ~self.water, col)
                if detail and r.kind == 'steps':
                    st = m & (((cv.xx + cv.yy) % 2) == 0)
                    cv.fill(st, C('pavement_shade'))
        for r in ped:
            m = cv.arr(cv.mask_lines([r.pts], max(1, r.width / mpp)))
            cv.fill(m, C('paving'))
        if not car_roads:
            return
        # pavements, the kerb, the tarmac
        pave = cv.new_mask()
        tar = cv.new_mask()
        for r in sorted(car_roads, key=lambda r: r.width):
            if detail and r.pave > 0:
                cv.mask_lines([r.pts], (r.width + 2 * r.pave) / mpp, img=pave)
            w = max(1, r.width / mpp)
            if not detail:
                w = max(1.0, round(r.width / mpp + (0.4 if r.cls in ('primary', 'secondary') else 0)))
            cv.mask_lines([r.pts], w, img=tar)
        pm = cv.arr(pave)
        tm = cv.arr(tar)
        if detail:
            cv.fill(pm & ~tm & ~self.water, C('pavement'))
            kerb = pm & ~tm & dilate(tm, 1, diag=False)
            cv.fill(kerb & ~self.water, C('kerb'))
            # the pavement's own shadow line along its far side: a road reads raised edge
        else:
            edge_ = dilate(tm, 1, diag=False) & ~tm & ~self.water & (self.cv.a != C('water'))
            main = cv.new_mask()
            for r in car_roads:
                if r.cls in ('primary', 'secondary'):
                    cv.mask_lines([r.pts], max(1, r.width / mpp) + 2, img=main)
            cv.fill(edge_ & cv.arr(main), C('pavement'))
        cv.fill(tm, C('tarmac'))
        self.roads |= tm | pm
        if detail:
            self._markings(car_roads, tm)

    def _bridges(self, roads):
        cv = self.cv
        mpp = self.mpp
        tar = cv.new_mask()
        deck = cv.new_mask()
        for r in roads:
            if r.kind == 'road':
                w = max(1, r.width / mpp)
                extra = (2 * r.pave / mpp) if self.detail and r.pave else 2
                cv.mask_lines([r.pts], w, img=tar)
                cv.mask_lines([r.pts], w + extra, img=deck)
            else:
                cv.mask_lines([r.pts], max(1, r.width / mpp) + (2 if self.detail else 0), img=deck)
        dm, tm = cv.arr(deck), cv.arr(tar)
        par = dm & ~erode(dm, 1, diag=False)
        sh = shift(dm, 2 if self.detail else 1, 2 if self.detail else 1) & ~dm
        cv.shade(sh)
        cv.fill(dm, C('pavement') if self.detail else C('kerb'))
        cv.fill(tm, C('tarmac'))
        cv.fill(par & ~tm, C('kerb'))
        self.roads |= dm
        if self.detail:
            self._markings([r for r in roads if r.kind == 'road'], tm)

    def _markings(self, roads, tm):
        """Centre dashes on the main roads, zebra crossings at crossings, bus stops."""
        cv = self.cv
        for r in roads:
            if r.cls in ('primary', 'secondary') and not r.oneway and r.width >= 6:
                q, d = resample(r.pts, 1.2)
                for k, p in enumerate(q):
                    if (k // 2) % 3 == 0:
                        x, y = cv.pt(*p)
                        cv.set_px(x, y, C('paint'))
            elif r.cls == 'primary' and r.oneway and r.width >= 8:
                # lane lines on a dual carriageway
                for off in (-r.width / 4, r.width / 4) if r.width > 9 else (0,):
                    line = _offset(r.pts, off)
                    q, d = resample(line, 1.2)
                    for k, p in enumerate(q):
                        if (k // 2) % 3 == 0:
                            cv.set_px(*cv.pt(*p), C('paint'))
        self._crossings(roads, tm)

    def _nearest_road(self, roads, p, within):
        """The road nearest a point, its unit direction there and the distance."""
        best = None
        for r in roads:
            a, b = r.pts[:-1], r.pts[1:]
            d = b - a
            L2 = (d ** 2).sum(axis=1) + 1e-9
            t = np.clip(((p - a) * d).sum(axis=1) / L2, 0, 1)
            q = a + d * t[:, None]
            dist = np.hypot(*(q - p).T)
            k = int(np.argmin(dist))
            if dist[k] <= within and (best is None or dist[k] < best[2]):
                best = (r, d[k] / math.sqrt(L2[k]), float(dist[k]))
        return best

    def _crossings(self, roads, tm):
        """Zebra crossings where the map has a marked crossing on a road, stripes running
        with the traffic; bus shelters at bus stops, on the pavement beside the road."""
        cv = self.cv
        half = self.mpp * SIZE / 2
        for t, p, i in self.s.points:
            hw = t.get('highway')
            if hw not in ('crossing', 'bus_stop'):
                continue
            p = np.array(p)
            if np.abs(p).max() > half:
                continue
            if hw == 'crossing':
                kind = t.get('crossing')
                lights = kind == 'traffic_signals'
                if kind not in ('zebra', 'marked', 'uncontrolled', 'traffic_signals') and t.get('crossing_ref') != 'zebra':
                    continue
                near = self._nearest_road(roads, p, 2.0)
                if near is None:
                    continue
                r, d, _ = near
                n = np.array([-d[1], d[0]])
                w = r.width / 2 - 0.6
                k = 0
                if lights:
                    # a light-controlled crossing: two dotted lines of studs across the road
                    for s in np.arange(-w, w + 0.01, 0.6):
                        if k % 2 == 0:
                            for a in (-1.5, 1.5):
                                x, y = cv.pt(*(p + n * s + d * a))
                                if cv.get_px(x, y) == C('tarmac'):
                                    cv.set_px(x, y, C('paint'))
                        k += 1
                    continue
                for s in np.arange(-w, w + 0.01, 0.6):
                    if k % 2 == 0:
                        for a in (-1.2, -0.6, 0.0, 0.6, 1.2):
                            q = p + n * s + d * a
                            x, y = cv.pt(*q)
                            if cv.get_px(x, y) == C('tarmac'):
                                cv.set_px(x, y, C('paint'))
                    k += 1
            else:
                near = self._nearest_road(roads, p, 15.0)
                if near is None:
                    continue
                r, d, dist = near
                n = np.array([-d[1], d[0]])
                # which side of the road the stop is on: the shelter goes beyond the kerb there
                side = 1.0 if ((p - r.pts[0]) @ n) >= 0 else -1.0
                a, b = r.pts[:-1], r.pts[1:]
                c = p - n * side * dist + n * side * (r.width / 2 + 1.6)
                for s in (-0.6, 0.0, 0.6, 1.2):
                    for e in (-1.8, -1.2, -0.6, 0.0, 0.6, 1.2, 1.8):
                        q = c + n * side * s + d * e
                        x, y = cv.pt(*q)
                        edge_ = abs(e) > 1.5 or s > 0.9
                        cv.set_px(x, y, C('flat_dark') if edge_ else C('glass'))
                # the yellow box on the road where the bus pulls in
                for e in np.arange(-6.0, 6.01, 0.6):
                    q = c - n * side * 2.2 + d * e
                    x, y = cv.pt(*q)
                    if cv.get_px(x, y) == C('tarmac'):
                        cv.set_px(x, y, C('paint_yellow'))

    # ------------------------------------------------------------------ buildings
    def paint_buildings(self):
        cv = self.cv
        bs = [b for b in self.s.buildings if self.visible(b.rings[0])]
        self.vis_buildings = bs
        # every shadow at once, so that two never darken a pixel twice
        sh = np.zeros(cv.a.shape, dtype=bool)
        k = 0.22 if self.detail else 0.2
        for b in bs:
            s = int(round(b.height * k / self.mpp))
            if s < 1:
                if self.detail or b.area < 30:
                    continue
                s = 1
            s = min(s, 8)
            lm = local_mask(cv, b.rings, pad=s)
            if lm is None:
                continue
            m, x0, y0 = lm
            acc = np.zeros_like(m)
            for q in range(1, s + 1):
                acc |= shift(m, q, q)
            h, w = m.shape
            sh[y0:y0 + h, x0:x0 + w] |= acc
        cv.shade(sh & ~self.water | sh & self.water & (cv.a == C('water')))
        for b in sorted(bs, key=lambda b: (b.height, b.id)):
            if b.kind == 'stadium' and not self.detail:
                pass
            r = paint_roof(cv, b, self.detail)
            if r is not None:
                m, x0, y0 = r
                h, w = m.shape
                self.built[y0:y0 + h, x0:x0 + w] |= m

    # ------------------------------------------------------------------ gardens
    def garden_plots(self):
        """Each house's own patch of the ground round it: a Voronoi of the houses, hedged or
        fenced from the next, with a shed at the far end, a tree, a washing line..."""
        from stories import garden_things
        cv = self.cv
        houses = [b for b in self.s.buildings if self.visible(b.rings[0], 30)
                  and (b.tags.get('building') in HOUSE_TYPES or b.tags.get('building') == 'yes' and b.area < 160)
                  and b.kind in ('gabled', 'hipped')]
        seeds = np.zeros(cv.a.shape, dtype=np.int32)
        for k, b in enumerate(houses):
            lm = local_mask(cv, b.rings)
            if lm is None:
                continue
            m, x0, y0 = lm
            h, w = m.shape
            sub = seeds[y0:y0 + h, x0:x0 + w]
            sub[m] = k + 1
        # the ground gardens may take: grass that no other cover claimed
        resid = np.zeros(cv.a.shape, dtype=bool)
        for t, (m, x0, y0), i in self.kinds.get('residential', []):
            h, w = m.shape
            resid[y0:y0 + h, x0:x0 + w] |= m
        free = (cv.a == C('grass')) | (cv.a == C('grass_mow'))
        free &= ~self.water & ~self.roads
        claimed = np.zeros(cv.a.shape, dtype=bool)
        for kind in ('park', 'school', 'cemetery', 'pitch', 'allotments', 'wood', 'meadow', 'scrub', 'yard', 'parking', 'paved', 'stadium', 'railway'):
            for t, (m, x0, y0), i in self.kinds.get(kind, []):
                h, w = m.shape
                claimed[y0:y0 + h, x0:x0 + w] |= m
        free &= ~claimed
        lab = labels_grow(seeds, free | (seeds > 0), int(15 / self.mpp))
        plot = (lab > 0) & (seeds == 0) & free
        self.gardens = plot
        # boundaries between two plots: a hedge or a fence
        right = shift(lab, -1, 0, 0)
        down = shift(lab, 0, -1, 0)
        bound = plot & (((right != lab) & (right > 0)) | ((down != lab) & (down > 0)))
        kind = hash2(np.minimum(lab, np.maximum(right, down)), 0, 121) < 0.45
        cv.fill(bound & kind, C('hedge'))
        cv.fill(bound & ~kind, C('wood'))
        # the outer edge of a plot against a road or pavement: a front wall or hedge
        front = plot & dilate(self.roads, 1, diag=False) & ~bound
        cv.fill(front & (hash2(lab, 1, 122) < 0.5), C('hedge'))
        cv.fill(front & (hash2(lab, 1, 122) >= 0.5), C('brick'))
        garden_things(self, houses, lab, plot)

    # ------------------------------------------------------------------ trees
    def plant_trees(self):
        cv = self.cv
        d = self.detail
        for t, (u, v), i in self.s.trees:
            if abs(u) > self.half + 10 or abs(v) > self.half + 10:
                continue
            x, y = cv.pt(u, v)
            r = 3.5 / self.mpp
            try:
                r = float(t.get('diameter_crown', 7)) / 2 / self.mpp
            except ValueError:
                pass
            kind = 1 if t.get('leaf_type') == 'needleleaved' else 0
            self.trees.add(x, y, min(max(r, 0.8), 8), kind)
        for t, p, i in self.s.tree_rows:
            if not self.visible(p, 20):
                continue
            q, dd = resample(p, 8.0)
            for pt in q:
                x, y = cv.pt(*pt)
                self.trees.add(x, y, 3.2 / self.mpp if d else 1.4, 0)
        for t, p, i in self.s.hedges:
            if not self.visible(p, 10):
                continue
            m = cv.arr(cv.mask_lines([p], max(1, 1.4 / self.mpp)))
            cv.fill(m, C('hedge'))
        if d:
            for t, p, i in self.s.walls:
                if self.visible(p, 10):
                    cv.fill(cv.arr(cv.mask_lines([p], 1, round_=False)), C('stone') if t.get('barrier') == 'city_wall' else C('brick'))
            for t, p, i in self.s.fences:
                if self.visible(p, 10):
                    m = cv.arr(cv.mask_lines([p], 1, round_=False)) & ~self.built & ~self.roads
                    cv.fill(m, C('wood') if t.get('fence_type') in ('wood', None) and hash1(i, 3) < 0.5 else C('silver'))
        # invented trees: along river banks, round the edges of parks, along some streets
        self._bank_trees()
        self._park_trees()
        if d:
            self._street_trees()

    def _bank_trees(self):
        cv = self.cv
        near = dilate(self.water, int(6 / self.mpp) + 1) & ~self.water & ~dilate(self.water, max(1, int(1.5 / self.mpp)))
        ok = near & ~self.roads & ~self.built & ((cv.a == C('grass')) | (cv.a == C('grass_mow')) | (cv.a == C('rough')) | (cv.a == C('mud')) | (cv.a == C('reed')))
        step = 9.0 / self.mpp
        pts = np.argwhere(ok & ((cv.xx // max(1, int(step))) * 7 + (cv.yy // max(1, int(step))) * 13 >= 0) & (cv.xx % max(1, int(step)) == 0) & (cv.yy % max(1, int(step)) == 0))
        for y, x in pts:
            h = hash2(x, y, 131)
            if h < 0.45:
                kind = 2 if h < 0.15 else 0  # willows
                self.trees.add(x + 0.5, y + 0.5, (2.5 + 2.5 * h) / self.mpp if self.detail else 1.6, kind)

    def _park_trees(self):
        cv = self.cv
        for t, lm, i, rings in self.parks:
            m, x0, y0 = lm
            rng = Rng((i * 7) & 0xffffffff)
            ring_ = m & ~erode(m, max(2, int(5 / self.mpp)))
            cells = np.argwhere(ring_ & erode(m, max(1, int(2 / self.mpp))))
            if len(cells) == 0:
                continue
            n = int(len(cells) * self.mpp * 0.05) + 1
            for q in range(n):
                j, k = cells[rng.randint(0, len(cells) - 1)]
                x, y = x0 + k + 0.5, y0 + j + 0.5
                if self.roads[int(y), int(x)] or self.built[int(y), int(x)] or cv.a[int(y), int(x)] in (C('paint'), C('tarmac'), C('tarmac_light')):
                    continue
                self.trees.add(x, y, rng.uniform(2.5, 4.5) / self.mpp if self.detail else rng.uniform(1.2, 2.0), 0 if rng.random() < 0.8 else 2)

    def _street_trees(self):
        cv = self.cv
        for r in self.s.roads:
            if r.cls != 'residential' or not self.visible(r.pts, 10):
                continue
            if hash1(r.id, 141) > 0.3:
                continue
            for side in (1, -1):
                off = _offset(r.pts, side * (r.width / 2 + r.pave * 0.6))
                q, d = resample(off, 11.0)
                for p in q:
                    x, y = cv.pt(*p)
                    if 0 <= int(x) < cv.size and 0 <= int(y) < cv.size and not self.built[int(y), int(x)]:
                        self.trees.add(x, y, 2.6 / self.mpp, 0)


def _offset(pts, off):
    """A polyline moved sideways by off metres (to its left when positive)."""
    p = np.asarray(pts, dtype=np.float64)
    if len(p) < 2:
        return p
    d = np.zeros_like(p)
    d[1:-1] = p[2:] - p[:-2]
    d[0] = p[1] - p[0]
    d[-1] = p[-1] - p[-2]
    n = np.hypot(d[:, 0], d[:, 1])
    n[n == 0] = 1
    d /= n[:, None]
    return p + np.stack([-d[:, 1], d[:, 0]], axis=1) * off
