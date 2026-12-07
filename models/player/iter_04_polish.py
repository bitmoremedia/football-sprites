"""Footballer · iteration 4: polish.

Critique of 03 (silhouette IoU 0.946; out/iter_03_slope_vs_ref.png):
  1. shoulder top has a dent between the yoke and the arm and the shade edge
     wobbles over it; outline 0.015 narrow at y = 0.71
       -> yoke starts further out (0.073), one soft blend (k 0.03) along
          the whole arm; the blend swells the joint (first try: 0.02 too
          wide at y = 0.67), so the shoulder itself is slimmer (r 0.044)
          and the upper arm widens to the elbow
  2. hands hang too low and wide (0.01 at y = 0.39) -> rounder, shorter fist
  3. boot collars 0.01 too wide at y = 0.07-0.11 -> boots in to x = 0.117,
     collar matches the sock, toe-out 15 deg carries the outer flare
  4. shade on the shorts breaks into blotches at the crotch -> softer blend
     between hips and leg tubes
  5. the reference has a dark red crescent under the chin; ours has no
     separation between face and shirt
       -> painted collar: shirt faces within 2 cm of the head go shade-red
Kept from 03 (imported): head, hair, legs, socks, torso, LOD setup.
"""
import numpy as np

import iter_01_form as p1
import iter_02_fit as p2
import iter_03_slope as p3
from meshcraft import Mesh, prims as P, sdf as S

TITLE = "Footballer · 04 polish"
EXPECT, RULER, VIEWS = p1.EXPECT, p1.RULER, p1.VIEWS
NOTES = ["Fixes from 03: shoulder dent, low hands, wide boot collars, shorts shading, painted collar"]

part, both, surface_y = p1.part, p1.both, p1.surface_y
round_slab, round_plane = p2.round_slab, p2.round_plane

NECK = np.array([0.073, 0.715, 0.0])
SHOULDER = np.array([0.176, 0.635, 0.0])
SHOULDER_R = 0.044
ELBOW, WRIST, ARM_R = p3.ELBOW, p3.WRIST, p3.ARM_R
COLLAR = tuple(np.array(p1.SHIRT) * (0.80, 0.72, 0.72))
BOOT_X, TOE_OUT = 0.117, 15.0


# ------------------------------------------------------------------ torso
def head_sdf():
    jaw = S.ellipsoid((0, 0.80, p2.HEAD_C[2]), (0.10, 0.09, 0.105))
    return S.smooth(p2.skull_sdf(), jaw, k=0.02)


def arm_sdf():
    ax = p3.fore_axis()
    far = WRIST + ax * 0.06
    k = np.linalg.norm(far - ELBOW) / np.linalg.norm(WRIST - ELBOW)
    r_far = ARM_R[0] + (ARM_R[1] - ARM_R[0]) * k
    yoke = S.capsule(NECK, SHOULDER, 0.042, SHOULDER_R)
    upper = S.capsule(SHOULDER, ELBOW, SHOULDER_R, ARM_R[0])
    fore = round_plane(S.capsule(ELBOW, far, ARM_R[0], r_far), WRIST, ax)
    cuff = S.capsule(ELBOW, far, ARM_R[0] + 0.006, r_far + 0.006)
    cuff = round_plane(round_plane(cuff, WRIST + ax * 0.004, ax, 0.005), WRIST - ax * 0.03, -ax, 0.005)
    return S.union(S.smooth(yoke, upper, fore, k=0.03), cuff)


def shirt() -> dict:
    torso = round_slab(p2.torso_sdf(), y0=p1.HEM_Y)
    m = part(S.smooth(torso, S.mirror_x(arm_sdf()), k=0.03), p1.SHIRT, "shirt")
    near_head = head_sdf()
    return {"shirt": m.paint_where(lambda q: near_head(q) < 0.02, COLLAR)}


def hands() -> dict:
    c = WRIST + p3.fore_axis() * 0.034
    return both(part(S.ellipsoid(c, (0.047, 0.045, 0.047)), p1.SKIN, "hand"), "hand")


def shorts() -> dict:
    hips = p1.taper_x(S.box((0, 0.45, 0), (0.146, 0.11, 0.094), 0.065), 0.34, p1.HEM_Y, 1.10)
    tube = S.mirror_x(S.capsule((0.094, 0.42, 0), (0.099, 0.27, 0), 0.077))
    f = round_slab(S.smooth(hips, tube, k=0.045), y0=p1.SHORTS_Y, y1=p1.HEM_Y + 0.03)
    return {"shorts": part(f, p1.SHORTS, "shorts")}


# ------------------------------------------------------------------ boots
def boot_sdf():
    foot = S.ellipsoid((0, 0.05, 0.04), (0.066, 0.055, 0.11))
    ankle = S.capsule((0, 0.05, 0), (0, p1.BOOT_Y - 0.01, 0), 0.064)
    f = S.smooth(foot, round_slab(ankle, y1=p1.BOOT_Y), k=0.02)
    return round_slab(f, y0=p2.SOLE_Y, k=0.005)


def boots() -> dict:
    f = boot_sdf()
    boot = part(f, p1.BOOT, "boot")
    studs = Mesh.join([P.cylinder(0.013, p2.SOLE_Y + 0.004, 10, p1.TRIM).move(sx * x, 0, z)
                       for x, z in ((0.027, 0.10), (0.036, 0.045), (0.03, -0.03)) for sx in (-1, 1)])
    laces = Mesh.join([P.tube([(x, surface_y(f, 0, z) - 0.002, z) for x in (-0.024, 0, 0.024)], 0.007, 8, p1.TRIM)
                       for z in (0.066, 0.096)])
    place = lambda m: m.rotate("y", TOE_OUT).move(BOOT_X, 0, 0)  # noqa: E731
    return both(place(boot), "boot") | both(place(studs), "studs") | both(place(laces), "laces")


# ------------------------------------------------------------------ build
def build_parts() -> dict:
    parts = p3.head() | shirt() | hands() | shorts() | p3.legs() | boots()
    return {k: v if k.startswith(p3.HARD) else v.shade_smooth() for k, v in parts.items()}


def build() -> Mesh:
    return Mesh.join(list(build_parts().values()))


def build_at(res: float) -> Mesh:
    old, p1.RES = p1.RES, res
    try:
        return build()
    finally:
        p1.RES = old


def build_lods() -> dict:
    return {level: build_at(res) for level, res in p3.LOD_RES.items()}
