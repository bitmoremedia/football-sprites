"""Footballer · iteration 2: fit to the reference silhouette.

Critique of 01 (out/iter_01_form.png, out/iter_01_form_vs_ref.png):
  1. shorts: corners poke up through the shirt at the hem (front, back, 3/4)
     and the notch is a ragged slot showing leg skin (side)
       -> hips box with the torso's plan radius + two short leg tubes that
          blend into a natural crotch notch
  2. head: face too small, fringe too low and arched; the reference is a tall
     oval face (chin at 0.707) under a flat fringe with thin side curtains
       -> narrower, lower, forward skull; thicker hair; rounded-box face window
  3. shoulders read as a boxy T-shirt; the reference slopes in one curve
     (42 deg at the neck to 72 deg at the forearm)
       -> shoulder lower and further out, slimmer at the top
  4. every cut edge is ragged (sleeve cuffs, sock cuffs, hair hem, shorts hem)
       -> rounded cuts (smooth max) instead of hard planes
  5. laces sag like frowns over the toe -> short straight bars on the instep
  6. studs barely visible -> larger studs, thicker sole
Kept from 01 (imported, not rewritten): palette, legs, hands shape, helpers.
"""
import numpy as np

import iter_01_form as p1
from meshcraft import Mesh, prims as P, sdf as S

TITLE = "Footballer · 02 fit"
EXPECT, RULER, VIEWS = p1.EXPECT, p1.RULER, p1.VIEWS
NOTES = ["Fixes from 01: shorts corners + notch, head/fringe, shoulder slope, ragged cuts, laces, studs"]

part, both, cut_plane, taper_x, surface_y = p1.part, p1.both, p1.cut_plane, p1.taper_x, p1.surface_y

HEAD_C = np.array([0.0, 0.845, 0.02])
HEAD_R = np.array([0.104, 0.138, 0.118])
HAIR_GAP = 0.02
SHOULDER = np.array([0.166, 0.668, 0.0])
WRIST = np.array([0.231, 0.472, 0.0])
ARM_R = (0.050, 0.054)
HEM_Y, SHORTS_Y, SOCK_Y, BOOT_Y = p1.HEM_Y, p1.SHORTS_Y, p1.SOCK_Y, p1.BOOT_Y
SOLE_Y = 0.018
EDGE = 0.007             # rounding radius of cut edges


# ---------------------------------------------------------------- helpers
def smax(a, b, k):
    return -S.smin(-a, -b, k)


def round_cut(f, g, k=EDGE):
    """f minus g with a rounded edge."""
    return lambda p: smax(f(p), -g(p), k)


def round_slab(f, y0=None, y1=None, k=EDGE):
    """Keep y0 <= y <= y1, with rounded rims."""
    def h(p):
        d = f(p)
        if y0 is not None:
            d = smax(d, y0 - p[..., 1], k)
        if y1 is not None:
            d = smax(d, p[..., 1] - y1, k)
        return d
    return h


def round_plane(f, point, normal, k=EDGE):
    n = np.asarray(normal, float) / np.linalg.norm(normal)
    return lambda p: smax(f(p), (p - point) @ n, k)


# ------------------------------------------------------------------- head
def skull_sdf():
    return S.ellipsoid(HEAD_C, HEAD_R)


def hair_sdf():
    cap = S.shell(skull_sdf(), HAIR_GAP)
    hem = lambda q: (0.822 + 0.2 * (q[..., 2] - HEAD_C[2])) - q[..., 1]  # noqa: E731  lower at the nape
    cap = lambda q, cap=cap: smax(cap(q), hem(q), EDGE)  # noqa: E731
    # face window: flat fringe at 0.885, thin curtains left at the sides
    window = S.box((0, 0.785, HEAD_C[2] + 0.2), (0.098, 0.10, 0.145), 0.035)
    return round_cut(cap, window)


def head() -> dict:
    return {"head": part(skull_sdf(), p1.SKIN, "head"), "hair": part(hair_sdf(), p1.HAIR, "hair")}


# ------------------------------------------------------------------ torso
def arm_axis():
    a = WRIST - SHOULDER
    return a / np.linalg.norm(a)


def torso_sdf():
    return S.box((0, 0.5975, 0), (0.150, 0.1425, 0.098), 0.07)


def shirt_sdf():
    ax = arm_axis()
    torso = round_slab(torso_sdf(), y0=HEM_Y)
    far = WRIST + ax * 0.06
    sleeve = round_plane(S.capsule(SHOULDER, far, *ARM_R), WRIST, ax)
    cuff = S.capsule(SHOULDER, far, ARM_R[0] + 0.006, ARM_R[1] + 0.006)
    cuff = round_plane(round_plane(cuff, WRIST + ax * 0.004, ax, 0.005), WRIST - ax * 0.03, -ax, 0.005)
    arm = S.union(sleeve, cuff)
    return S.smooth(torso, S.mirror_x(arm), k=0.035)


def shirt() -> dict:
    return {"shirt": part(shirt_sdf(), p1.SHIRT, "shirt")}


def hands() -> dict:
    c = WRIST + arm_axis() * 0.034
    return both(part(S.ellipsoid(c, (0.047, 0.052, 0.048)), p1.SKIN, "hand"), "hand")


def shorts_sdf():
    hips = taper_x(S.box((0, 0.45, 0), (0.146, 0.11, 0.094), 0.065), 0.34, HEM_Y, 1.10)
    tube = S.mirror_x(S.capsule((0.094, 0.42, 0), (0.099, 0.27, 0), 0.077))
    return round_slab(S.smooth(hips, tube, k=0.025), y0=SHORTS_Y, y1=HEM_Y + 0.03)


def shorts() -> dict:
    return {"shorts": part(shorts_sdf(), p1.SHORTS, "shorts")}


# ------------------------------------------------------------------- legs
def legs() -> dict:
    leg = part(S.slab_y(p1.leg_sdf(), SOCK_Y - 0.03, SHORTS_Y + 0.05), p1.SKIN, "leg")
    sock = S.union(round_slab(p1.leg_sdf(0.005), BOOT_Y - 0.03, SOCK_Y),
                   round_slab(p1.leg_sdf(0.011), SOCK_Y - 0.036, SOCK_Y + 0.002, 0.006))
    return both(leg, "leg") | both(part(sock, p1.SOCK, "sock"), "sock")


def boot_sdf():
    foot = S.ellipsoid((0, 0.05, 0.04), (0.068, 0.055, 0.11))
    ankle = S.capsule((0, 0.05, 0), (0, BOOT_Y - 0.01, 0), 0.067)
    f = S.smooth(foot, round_slab(ankle, y1=BOOT_Y), k=0.02)
    return round_slab(f, y0=SOLE_Y, k=0.005)


def boots() -> dict:
    f = boot_sdf()
    boot = part(f, p1.BOOT, "boot")
    studs = Mesh.join([P.cylinder(0.013, SOLE_Y + 0.004, 10, p1.TRIM).move(sx * x, 0, z)
                       for x, z in ((0.027, 0.10), (0.036, 0.045), (0.03, -0.03)) for sx in (-1, 1)])
    laces = Mesh.join([P.tube([(x, surface_y(f, 0, z) - 0.002, z) for x in (-0.024, 0, 0.024)], 0.007, 8, p1.TRIM)
                       for z in (0.066, 0.096)])
    place = lambda m: m.rotate("y", p1.TOE_OUT).move(p1.ANKLE[0], 0, 0)  # noqa: E731
    return both(place(boot), "boot") | both(place(studs), "studs") | both(place(laces), "laces")


# ------------------------------------------------------------------ build
def build_parts() -> dict:
    return head() | shirt() | hands() | shorts() | legs() | boots()


def build() -> Mesh:
    return Mesh.join(list(build_parts().values()))
