"""Footballer · iteration 1: form pass, straight from reference measurements.

Reference: reference/player.png (flat-vector chibi footballer, faceless,
bowl haircut, red long-sleeve shirt, white shorts, red socks, black boots).

Plan (1 m tall, ~3.5 heads; reference is 546 px per metre, centre x = 723):
  landmarks (m)   hair top 1.00 · chin 0.72 · shirt hem 0.51 · shorts hem 0.32
                  sock top 0.21 · boot top 0.115 · ground 0
  half-widths     head 0.124 · shoulders 0.20 sloping to 0.29 at the hands
                  waist 0.148 · shorts hem 0.17 · leg r 0.07 at x = ±0.10
  palette         sampled from the reference pixels (lit side)
Depths are not in the reference (front view only): chunky toy proportions.
"""
import os
import sys

import numpy as np

from meshcraft import Mesh, prims as P, sdf as S

TITLE = "Footballer · 01 form"
EXPECT = {"height": (0.97, 1.04), "width": (0.53, 0.60)}
RULER = 0.1
NOTES = ["Form pass from reference measurements; 'ref' view = the reference camera (looking down ~18 deg)"]

# the reference camera: front, looking slightly down
sys.modules["meshcraft.render"].VIEWS.setdefault("ref", (0, -18))
VIEWS = ("front", "side", "back", "three_quarter", "ref")

RES = float(os.environ.get("PLAYER_RES", 0.006))
BOX = dict(lo=(-0.45, -0.05, -0.35), hi=(0.45, 1.1, 0.35))

# ---------------------------------------------------------------- palette
HAIR = (0.19, 0.14, 0.14)
SKIN = (0.92, 0.63, 0.35)
SHIRT = (0.85, 0.13, 0.12)
SHORTS = (0.95, 0.95, 0.95)
SOCK = (0.87, 0.11, 0.11)
BOOT = (0.16, 0.14, 0.16)
TRIM = (0.94, 0.94, 0.94)   # laces, studs

# -------------------------------------------------------------- landmarks
HEAD_C = np.array([0.0, 0.862, 0.005])
HEAD_R = np.array([0.112, 0.136, 0.122])
HAIR_GAP = 0.013
SHOULDER = np.array([0.155, 0.685, 0.0])
WRIST = np.array([0.236, 0.470, 0.0])
ARM_R = (0.058, 0.054)
HEM_Y = 0.508            # shirt hem
SHORTS_Y = 0.317         # shorts hem
HIP = np.array([0.096, 0.36, 0.0])
ANKLE = np.array([0.114, 0.10, 0.0])
LEG_R = (0.071, 0.066)
SOCK_Y, BOOT_Y = 0.212, 0.115
TOE_OUT = 10.0           # degrees the boots turn outward
SOLE_Y = 0.014


# ---------------------------------------------------------------- helpers
def part(f, color, name, res=None):
    return S.mesh(f, res=res or RES, color=color, **BOX).named(name)


def cut_plane(f, point, normal):
    """Keep the half of f behind the plane (where (p - point) . normal <= 0)."""
    n = np.asarray(normal, float) / np.linalg.norm(normal)
    return lambda p: np.maximum(f(p), (p - point) @ n)


def taper_x(f, y_bot, y_top, bottom_scale):
    """Scale x from bottom_scale (at y_bot) to 1 (at y_top)."""
    def g(q):
        t = np.clip((q[..., 1] - y_bot) / (y_top - y_bot), 0, 1)
        s = bottom_scale + (1 - bottom_scale) * t
        return f(np.stack([q[..., 0] / s, q[..., 1], q[..., 2]], -1)) * np.minimum(s, 1)
    return g


def both(m: Mesh, name: str) -> dict:
    """A part modelled on +X (the character's left) and its mirror."""
    return {f"{name}_l": m.named(f"{name}_l"), f"{name}_r": m.mirror_x().named(f"{name}_r")}


def surface_y(f, x, z, y_hi=0.25):
    """Height of the top surface of f above (x, z)."""
    ys = np.linspace(y_hi, 0, 500)
    d = f(np.stack([np.full_like(ys, x), ys, np.full_like(ys, z)], -1))
    return float(ys[np.argmax(d < 0)])


# ------------------------------------------------------------------- head
def skull_sdf():
    return S.ellipsoid(HEAD_C, HEAD_R)


def hair_sdf():
    """Bowl cut: a shell over the skull, opened at the face by an ellipsoid."""
    cap = S.shell(skull_sdf(), HAIR_GAP)
    hem = lambda q: (0.825 + 0.25 * q[..., 2]) - q[..., 1]  # noqa: E731  lower at the nape
    cap = lambda q, cap=cap: np.maximum(cap(q), hem(q))  # noqa: E731
    face = S.ellipsoid((0, 0.79, 0.16), (0.16, 0.105, 0.14))
    return S.cut(cap, face)


def head() -> dict:
    neck = S.capsule((0, 0.70, 0), (0, 0.78, 0), 0.05)
    return {"head": part(S.smooth(skull_sdf(), neck, k=0.02), SKIN, "head"),
            "hair": part(hair_sdf(), HAIR, "hair")}


# ------------------------------------------------------------------ torso
def arm_axis():
    a = WRIST - SHOULDER
    return a / np.linalg.norm(a)


def shirt_sdf():
    ax = arm_axis()
    torso = S.slab_y(S.box((0, 0.60, 0), (0.152, 0.145, 0.098), 0.065), y0=HEM_Y)
    far = WRIST + ax * 0.06
    sleeve = cut_plane(S.capsule(SHOULDER, far, *ARM_R), WRIST, ax)
    cuff = S.capsule(SHOULDER, far, ARM_R[0] + 0.005, ARM_R[1] + 0.005)
    cuff = cut_plane(cut_plane(cuff, WRIST + ax * 0.003, ax), WRIST - ax * 0.03, -ax)
    arm = S.smooth(sleeve, cuff, k=0.004)
    return S.smooth(torso, S.mirror_x(arm), k=0.04)


def shirt() -> dict:
    return {"shirt": part(shirt_sdf(), SHIRT, "shirt")}


def hands() -> dict:
    c = WRIST + arm_axis() * 0.03
    return both(part(S.ellipsoid(c, (0.046, 0.05, 0.048)), SKIN, "hand"), "hand")


def shorts_sdf():
    f = S.box((0, 0.44, 0), (0.147, 0.125, 0.094), 0.035)
    f = taper_x(f, SHORTS_Y, HEM_Y, 1.16)
    notch = S.capsule((0, SHORTS_Y - 0.01, -0.3), (0, SHORTS_Y - 0.01, 0.3), 0.022)
    return S.cut(f, notch)


def shorts() -> dict:
    return {"shorts": part(shorts_sdf(), SHORTS, "shorts")}


# ------------------------------------------------------------------- legs
def leg_sdf(grow=0.0):
    return S.capsule(HIP, ANKLE, LEG_R[0] + grow, LEG_R[1] + grow)


def legs() -> dict:
    leg = part(S.slab_y(leg_sdf(), SOCK_Y - 0.03, SHORTS_Y + 0.05), SKIN, "leg")
    sock = S.union(S.slab_y(leg_sdf(0.004), BOOT_Y - 0.03, SOCK_Y),
                   S.slab_y(leg_sdf(0.009), SOCK_Y - 0.03, SOCK_Y))
    return both(leg, "leg") | both(part(sock, SOCK, "sock"), "sock")


def boot_sdf():
    """One boot at the origin (ankle above x = z = 0), toe toward +Z."""
    foot = S.ellipsoid((0, 0.048, 0.035), (0.064, 0.055, 0.105))
    ankle = S.capsule((0, 0.05, 0), (0, BOOT_Y - 0.01, 0), 0.066)
    f = S.smooth(foot, S.slab_y(ankle, y1=BOOT_Y), k=0.02)
    return S.slab_y(f, y0=SOLE_Y)


def boots() -> dict:
    f = boot_sdf()
    boot = part(f, BOOT, "boot")
    studs = Mesh.join([P.cylinder(0.011, SOLE_Y + 0.004, 10, TRIM).move(sx * x, 0, z)
                       for x, z in ((0.026, 0.09), (0.034, 0.04), (0.028, -0.025)) for sx in (-1, 1)])
    laces = []
    for z in (0.062, 0.092):
        xs = np.linspace(-0.03, 0.03, 7)
        laces.append(P.tube([(x, surface_y(f, x, z) + 0.001, z) for x in xs], 0.0065, 8, TRIM))
    laces = Mesh.join(laces)
    place = lambda m: m.rotate("y", TOE_OUT).move(ANKLE[0], 0, 0)  # noqa: E731
    return (both(place(boot), "boot") | both(place(studs), "studs") | both(place(laces), "laces"))


# ------------------------------------------------------------------ build
def build_parts() -> dict:
    return head() | shirt() | hands() | shorts() | legs() | boots()


def build() -> Mesh:
    return Mesh.join(list(build_parts().values()))
