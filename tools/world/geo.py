"""
The one map every level of a place is a window on, and the pitch's axes on it.

Every level is cut from the same picture of the Earth: the orthographic projection (the
globe seen from far above) centred on the middle of the real pitch, then turned so that the
pitch's long axis points up. Close in that is an ordinary local map in metres; at the last
level it is the globe itself. Because the levels share it, they register exactly whoever
paints them.

Pitch axes: u across the pitch (positive to the right of every picture), v along it
(positive towards the top), in real metres, origin at the centre of the pitch. `bearing`
is the compass bearing of picture-up; picture-right is 90 degrees clockwise from it, so no
map is ever mirrored.

A level's pixel: column = 1024 + u / mpp, row = 1024 - v / mpp, as continuous coordinates
in which pixel i covers [i, i + 1). So the pitch centre is the corner shared by pixels
1023 and 1024.
"""
import math

import numpy as np

R = 6371000.0
SIZE = 2048
HALF = SIZE / 2
# metres a pixel of each level, L1 first: 0.6, then 4 times as far each level out
MPP = [0.6 * 4 ** i for i in range(8)]


class Frame:
    """The projection of one place: lon/lat <-> pitch axes <-> a level's pixels."""

    def __init__(self, lat, lon, bearing):
        self.lat, self.lon, self.bearing = lat, lon, bearing
        self.p0 = math.radians(lat)
        self.l0 = math.radians(lon)
        self.s0, self.c0 = math.sin(self.p0), math.cos(self.p0)
        b = math.radians(bearing)
        self.sb, self.cb = math.sin(b), math.cos(b)

    # ---- the globe and the plane (x east, y north, metres)
    def to_plane(self, lon, lat):
        """lon, lat (degrees; numbers or arrays) -> x east, y north (metres), z (> 0 on the near side)."""
        lon = np.asarray(lon, dtype=np.float64)
        lat = np.asarray(lat, dtype=np.float64)
        l = np.radians(lon) - self.l0
        p = np.radians(lat)
        cp, sp, cl = np.cos(p), np.sin(p), np.cos(l)
        x = R * cp * np.sin(l)
        y = R * (self.c0 * sp - self.s0 * cp * cl)
        z = self.s0 * sp + self.c0 * cp * cl
        return x, y, z

    def from_plane(self, x, y):
        """x east, y north (metres; arrays) -> lon, lat in degrees (NaN off the globe)."""
        x = np.asarray(x, dtype=np.float64)
        y = np.asarray(y, dtype=np.float64)
        rho = np.hypot(x, y) / R
        with np.errstate(invalid='ignore', divide='ignore'):
            c = np.arcsin(np.clip(rho, 0, 1))
            sc, cc = np.sin(c), np.cos(c)
            lat = np.arcsin(cc * self.s0 + np.where(rho > 1e-15, y / R * sc * self.c0 / np.maximum(rho, 1e-15), 0))
            lon = self.l0 + np.arctan2(x / R * sc, rho * cc * self.c0 - y / R * sc * self.s0)
        lat = np.where(rho > 1, np.nan, lat)
        lon = np.where(rho > 1, np.nan, lon)
        return (np.degrees(lon) + 540) % 360 - 180, np.degrees(lat)

    # ---- the plane and the pitch axes
    def plane_to_uv(self, x, y):
        # up is (sin b, cos b) in (east, north); right is (cos b, -sin b)
        return x * self.cb - y * self.sb, x * self.sb + y * self.cb

    def uv_to_plane(self, u, v):
        return u * self.cb + v * self.sb, -u * self.sb + v * self.cb

    def to_uv(self, lon, lat):
        x, y, z = self.to_plane(lon, lat)
        u, v = self.plane_to_uv(x, y)
        return u, v, z

    def from_uv(self, u, v):
        x, y = self.uv_to_plane(np.asarray(u, dtype=np.float64), np.asarray(v, dtype=np.float64))
        return self.from_plane(x, y)


def uv_to_px(u, v, mpp):
    """Pitch axes (metres) -> a level's continuous pixel coordinates (col, row)."""
    return HALF + np.asarray(u) / mpp, HALF - np.asarray(v) / mpp


def px_to_uv(col, row, mpp):
    return (np.asarray(col) - HALF) * mpp, (HALF - np.asarray(row)) * mpp


def pixel_centres_uv(mpp, step=1):
    """u, v of the centre of every pixel of a level (arrays SIZE x SIZE, or coarser by step)."""
    idx = np.arange(0, SIZE, step, dtype=np.float64) + 0.5 * step
    u = (idx - HALF) * mpp
    v = (HALF - idx) * mpp
    return np.meshgrid(u, v)


def min_area_rect(pts):
    """The smallest rectangle round points [(x, y)...]: (angle of its long side in radians,
    long, short, centre x, centre y). Rotating calipers over the hull's edges."""
    pts = np.asarray(pts, dtype=np.float64)
    hull = convex_hull(pts)
    best = None
    for i in range(len(hull)):
        p, q = hull[i], hull[(i + 1) % len(hull)]
        d = q - p
        n = math.hypot(*d)
        if n < 1e-9:
            continue
        a = math.atan2(d[1], d[0])
        ca, sa = math.cos(a), math.sin(a)
        rx = hull[:, 0] * ca + hull[:, 1] * sa
        ry = -hull[:, 0] * sa + hull[:, 1] * ca
        w, h = rx.max() - rx.min(), ry.max() - ry.min()
        if best is None or w * h < best[0]:
            cx = (rx.max() + rx.min()) / 2
            cy = (ry.max() + ry.min()) / 2
            centre = (cx * ca - cy * sa, cx * sa + cy * ca)
            if w >= h:
                best = (w * h, a, w, h, centre)
            else:
                best = (w * h, a + math.pi / 2, h, w, centre)
    if best is None:
        c = pts.mean(axis=0)
        return 0.0, 0.0, 0.0, c[0], c[1]
    _, a, long_, short, (cx, cy) = best
    return a, long_, short, cx, cy


def convex_hull(pts):
    pts = sorted(set(map(tuple, np.asarray(pts, dtype=np.float64).tolist())))
    if len(pts) <= 2:
        return np.array(pts)

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return np.array(lower[:-1] + upper[:-1])
