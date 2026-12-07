"""Footballer · iteration 3: shoulder slope, jaw, leg taper, game LODs.

Critique of 02 (silhouette IoU 0.922; out/iter_02_fit_silhouette.png):
  1. shoulders still a ball on a box: 0.026 too wide at y = 0.71, 0.016 at
     0.67. The reference outline is one long gentle arc (radius ~0.4): a
     42 deg slope from the neck that steepens into the arm, which then bends
     slightly at the elbow and narrows to the cuff
       -> yoke (neck to shoulder) + upper arm + forearm, three capsules
  2. jaw too pointed: 0.013-0.02 narrow per side at y = 0.79-0.75
       -> fuller cheeks: a jaw ellipsoid blended into the skull
  3. legs are straight tubes; the reference tapers from 0.0765 at the shorts
     to 0.060 at the ankle and splays more (inner gap too tight by 0.01)
       -> tapered leg, hips in, ankles out, socks follow the leg
  4. boots 0.011-0.015 too narrow at the ground -> more toe-out (14 deg)
  5. 124k triangles is not a game asset -> smooth-shaded export and two LODs
Kept from 02 (imported): head/hair, torso, shorts, boot shape, rounded cuts.
"""
import numpy as np

import iter_01_form as p1
import iter_02_fit as p2
from meshcraft import Mesh, prims as P, sdf as S

TITLE = "Footballer · 03 slope"
EXPECT, RULER, VIEWS = p1.EXPECT, p1.RULER, p1.VIEWS
NOTES = ["Fixes from 02: shoulder slope (yoke + two-segment arm), jaw, leg taper, toe-out; LODs for the game"]

part, both, surface_y = p1.part, p1.both, p1.surface_y
round_slab, round_plane = p2.round_slab, p2.round_plane

NECK = np.array([0.06, 0.715, 0.0])
SHOULDER = np.array([0.170, 0.630, 0.0])
ELBOW = np.array([0.2195, 0.515, 0.0])
WRIST = np.array([0.233, 0.460, 0.0])
ARM_R = (0.052, 0.048)       # at the elbow, at the wrist
HIP = np.array([0.089, 0.36, 0.0])
ANKLE = np.array([0.119, 0.10, 0.0])
LEG_R = (0.0765, 0.060)
TOE_OUT = 14.0
LOD_RES = {1: 0.012, 2: 0.02}
HARD = ("studs", "laces")    # everything else is exported smooth-shaded


# ------------------------------------------------------------------- head
def head() -> dict:
    jaw = S.ellipsoid((0, 0.80, p2.HEAD_C[2]), (0.10, 0.09, 0.105))
    return p2.head() | {"head": part(S.smooth(p2.skull_sdf(), jaw, k=0.02), p1.SKIN, "head")}


# ------------------------------------------------------------------- arms
def fore_axis():
    a = WRIST - ELBOW
    return a / np.linalg.norm(a)


def arm_sdf():
    ax = fore_axis()
    far = WRIST + ax * 0.06
    k = np.linalg.norm(far - ELBOW) / np.linalg.norm(WRIST - ELBOW)
    r_far = ARM_R[0] + (ARM_R[1] - ARM_R[0]) * k
    yoke = S.capsule(NECK, SHOULDER, 0.042, ARM_R[0])
    upper = S.capsule(SHOULDER, ELBOW, ARM_R[0])
    fore = round_plane(S.capsule(ELBOW, far, ARM_R[0], r_far), WRIST, ax)
    cuff = S.capsule(ELBOW, far, ARM_R[0] + 0.006, r_far + 0.006)
    cuff = round_plane(round_plane(cuff, WRIST + ax * 0.004, ax, 0.005), WRIST - ax * 0.03, -ax, 0.005)
    return S.union(S.smooth(yoke, upper, fore, k=0.015), cuff)


def shirt() -> dict:
    torso = round_slab(p2.torso_sdf(), y0=p1.HEM_Y)
    return {"shirt": part(S.smooth(torso, S.mirror_x(arm_sdf()), k=0.03), p1.SHIRT, "shirt")}


def hands() -> dict:
    c = WRIST + fore_axis() * 0.034
    return both(part(S.ellipsoid(c, (0.047, 0.052, 0.048)), p1.SKIN, "hand"), "hand")


# ------------------------------------------------------------------- legs
def leg_sdf(grow=0.0):
    return S.capsule(HIP, ANKLE, LEG_R[0] + grow, LEG_R[1] + grow)


def legs() -> dict:
    leg = part(S.slab_y(leg_sdf(), p1.SOCK_Y - 0.03, p1.SHORTS_Y + 0.05), p1.SKIN, "leg")
    sock = S.union(round_slab(leg_sdf(0.002), p1.BOOT_Y - 0.03, p1.SOCK_Y),
                   round_slab(leg_sdf(0.007), p1.SOCK_Y - 0.036, p1.SOCK_Y + 0.002, 0.006))
    return both(leg, "leg") | both(part(sock, p1.SOCK, "sock"), "sock")


def boots() -> dict:
    f = p2.boot_sdf()
    boot = part(f, p1.BOOT, "boot")
    studs = Mesh.join([P.cylinder(0.013, p2.SOLE_Y + 0.004, 10, p1.TRIM).move(sx * x, 0, z)
                       for x, z in ((0.027, 0.10), (0.036, 0.045), (0.03, -0.03)) for sx in (-1, 1)])
    laces = Mesh.join([P.tube([(x, surface_y(f, 0, z) - 0.002, z) for x in (-0.024, 0, 0.024)], 0.007, 8, p1.TRIM)
                       for z in (0.066, 0.096)])
    place = lambda m: m.rotate("y", TOE_OUT).move(0.122, 0, 0)  # noqa: E731
    return both(place(boot), "boot") | both(place(studs), "studs") | both(place(laces), "laces")


# ------------------------------------------------------------------ build
def build_parts() -> dict:
    parts = head() | shirt() | hands() | p2.shorts() | legs() | boots()
    return {k: v if k.startswith(HARD) else v.shade_smooth() for k, v in parts.items()}


def build() -> Mesh:
    return Mesh.join(list(build_parts().values()))


def build_at(res: float) -> Mesh:
    old, p1.RES = p1.RES, res
    try:
        return build()
    finally:
        p1.RES = old


def build_lods() -> dict:
    return {level: build_at(res) for level, res in LOD_RES.items()}
