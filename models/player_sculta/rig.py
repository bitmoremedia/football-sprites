"""Posable footballer: joint angles in, Sculta script out.

Sculta has no skeleton, so the skeleton lives here. A pose is a dict of joint
angles (degrees); forward kinematics turns it into joint positions; the body
is then written out as a Sculta-Pipe script with those positions baked in.

How the body stays smooth in any pose (no blended blobs, no booleans on limbs):
  - trunk, head, hair, boots, socks are rigid pieces, built once and placed
  - every bone is a straight tube between two joints
  - elbows and knees are a ball of the same radius as the tubes that meet
    there, so a bend is always round and never creases or pinches
  - the shoulder is one tube swept over an arc from inside the neck into the
    upper arm; if the arm is turned too far for an arc, it becomes a ball too

Axes (Sculta): x = the character's left (+), -y = front, z = up, metres.
"""
import json
import subprocess
from copy import deepcopy
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
SCULTA = HERE.parents[1] / "tools" / "sculta"

# ------------------------------------------------------------- body plan
ROOT = np.array([0.0, 0.0, 0.42])        # the trunk turns about this point
NECK = np.array([0.0, 0.0, 0.74])        # the head turns about this point
YOKE = np.array([0.02, 0.0, 0.705])      # sleeves start here, inside the neck
SHOULDER = np.array([0.168, 0.0, 0.662])
HIP = np.array([0.0844, 0.0, 0.40])
UPPER_ARM, FOREARM = 0.108, 0.108
THIGH, SHIN = 0.15, 0.15
ARM_R = 0.05
LEG_R = (0.079, 0.0695, 0.060)           # at the hip, the knee, the ankle
SHORTS_LEG = 0.115                       # how far the shorts run down the thigh
SHORTS_R = 0.105                         # a leg of the shorts at the hip, front to back; it widens to a loose hem (shortleg)
SHORTS_UP = 0.105                        # and how far its dome reaches up from the hip, under the shirt
REST_ABD_LEG = 6.6                       # legs splay this much when standing
TOE_OUT = 15.0
# How the pieces of the body are fitted to the plan (all as they are built, in the standing figure):
HEAD_SCALE = 1.0                         # the head and its hair, this many times the size they are built
HEAD_Z = 0.861                           # and the height of its middle
TORSO_TOP = 0.74                         # the top of the shirt, at the neck (its hem stays where it is)
HAND_SCALE = 1.0                         # the hands, this many times the size they are built

# ------------------------------------------------------------ body plans
# Other proportions to try, each a few of the numbers above changed. use(name) makes one
# the plan everything here is built to; "ours" is the figure as it is.
#
# "golden": the proportions of a reference sheet, in heads. Standing, top to bottom, the
# head (to the top of the shirt at the neck) 1, the shirt and shorts 1.618, the legs from
# the hem of the shorts to the ground 1: 3.618 heads tall. The arms 0.45 to 0.55 of the
# shirt's width; a boot 0.75 to 0.85 of a head long. He is as tall as he was, and his legs
# and shorts are the ones he had: the head is bigger, the shirt shorter under it, the
# arms thicker and hung lower and wider, the hands bigger with them. tools/proportions.py
# measures a plan's figure against these.
_OURS = dict(NECK=NECK, YOKE=YOKE, SHOULDER=SHOULDER, ARM_R=ARM_R, SHORTS_LEG=SHORTS_LEG,
             HEAD_SCALE=HEAD_SCALE, HEAD_Z=HEAD_Z, TORSO_TOP=TORSO_TOP, HAND_SCALE=HAND_SCALE)
PLANS = {
    "ours": {},
    "golden": dict(TORSO_TOP=0.7229, NECK=np.array([0.0, 0.0, 0.7229]), HEAD_SCALE=1.066, HEAD_Z=0.8519,
                   ARM_R=0.072, YOKE=np.array([0.02, 0.0, 0.666]),
                   SHOULDER=np.array([0.182, 0.0, 0.623]), HAND_SCALE=1.3),
}
PLAN = "ours"


def use(name: str):
    """Make PLANS[name] the body plan."""
    global PLAN
    globals().update(deepcopy(_OURS))
    globals().update(deepcopy(PLANS[name]))
    PLAN = name

DEFAULT = {
    "root": dict(pitch=0, roll=0, yaw=0, lift=0.0),   # pitch + = lean forward; -90 = on the back
    "head": dict(nod=0, turn=0, tilt=0),               # nod + = chin down, turn + = to its left
    # flex + = forward, abd + = out to the side, bend = elbow, twist turns the elbow's hinge:
    # 0 folds the forearm forward, -90 folds it in across the body. hand rolls the hand about
    # the forearm: 0 = palm to the body with the thumb in front (whatever the twist), + = palm turns back
    "arm": dict(flex=0, abd=21, twist=-70, bend=9, hand=35),
    "leg": dict(flex=0, abd=REST_ABD_LEG, twist=0, bend=0, ankle=0),  # bend = knee, ankle + = toes down
}


def pose(**over) -> dict:
    """A full pose from partial overrides: pose(arm_l=dict(abd=150), root=dict(pitch=10))."""
    p = {"root": dict(DEFAULT["root"]), "head": dict(DEFAULT["head"])}
    for side in "lr":
        p[f"arm_{side}"], p[f"leg_{side}"] = dict(DEFAULT["arm"]), dict(DEFAULT["leg"])
    for key, val in over.items():
        if key in ("arms", "legs"):                    # both sides at once
            for side in "lr":
                p[f"{key[:-1]}_{side}"].update(val)
        else:
            p[key].update(val)
    return p


# ------------------------------------------------------------------- maths
def _rot(axis: int, deg: float) -> np.ndarray:
    c, s = np.cos(np.radians(deg)), np.sin(np.radians(deg))
    m = np.eye(3)
    i, j = [(1, 2), (2, 0), (0, 1)][axis]
    m[i, i], m[i, j], m[j, i], m[j, j] = c, -s, s, c
    return m


def Rx(d): return _rot(0, d)
def Ry(d): return _rot(1, d)
def Rz(d): return _rot(2, d)


def unit(v):
    return v / np.linalg.norm(v)


def euler(M):
    """(a, b, c) with M = Rz(c) Ry(b) Rx(a): written out as three single-axis rot() calls."""
    if abs(M[2, 0]) > 1 - 1e-9:
        return 0.0, float(np.degrees(-np.arcsin(np.clip(M[2, 0], -1, 1)))), float(np.degrees(np.arctan2(-M[0, 1], M[1, 1])))
    return (float(np.degrees(np.arctan2(M[2, 1], M[2, 2]))), float(np.degrees(-np.arcsin(M[2, 0]))),
            float(np.degrees(np.arctan2(M[1, 0], M[0, 0]))))


def shoulder_arc(a, j, b, r, rho_pref):
    """Points of a circular arc that rounds the corner a-j-b, or None if the
    turn is too tight for a tube of radius r (Sculta rejects tubes that fold)."""
    u, v = unit(j - a), unit(b - j)
    theta = np.arccos(np.clip(u @ v, -1, 1))
    if theta < np.radians(3):
        return [j]
    t = np.tan(theta / 2)
    d = min(0.8 * np.linalg.norm(j - a), 0.45 * np.linalg.norm(b - j), rho_pref * t)
    rho = d / t
    if rho < 1.15 * r:
        return None
    n = unit(v - (v @ u) * u)
    c = j - d * u + rho * n
    return [c + rho * (-n * np.cos(f) + u * np.sin(f)) for f in np.linspace(0, theta, max(3, int(np.ceil(np.degrees(theta) / 12)) + 1))]


# -------------------------------------------------------------- kinematics
def solve(p: dict, drop=0.0) -> dict:
    """Joint positions and piece orientations for a pose. `drop` lowers the whole figure."""
    r = p["root"]
    R0 = Rz(r["yaw"]) @ Ry(r["roll"]) @ Rx(r["pitch"])
    shift = ROOT + np.array([0, 0, r["lift"] - drop])
    world = lambda q: R0 @ (np.asarray(q, float) - ROOT) + shift  # noqa: E731
    h = p["head"]
    out = {"R0": R0, "root": world(ROOT), "neck": world(NECK),
           "Rhead": R0 @ Rz(h["turn"]) @ Ry(h["tilt"]) @ Rx(h["nod"])}
    down = np.array([0, 0, -1.0])
    for side, s in (("l", 1), ("r", -1)):
        m = np.array([s, 1, 1])
        a = p[f"arm_{side}"]
        Ra = R0 @ Rx(-a["flex"]) @ Ry(-a["abd"] * s) @ Rz(a["twist"] * s)
        Rf = Ra @ Rx(-a["bend"])
        sh = world(SHOULDER * m)
        el = sh + Ra @ down * UPPER_ARM
        wr = el + Rf @ down * FOREARM
        out[f"arm_{side}"] = dict(yoke=world(YOKE * m), shoulder=sh, elbow=el, wrist=wr, dir=Rf @ down,
                                Rupper=Ra, Rfore=Rf, Rhand=Rf @ Rz(-(a["hand"] + a["twist"]) * s))
        g = p[f"leg_{side}"]
        Rt = R0 @ Rx(-g["flex"]) @ Ry(-g["abd"] * s) @ Rz(g["twist"] * s)
        Rs = Rt @ Rx(g["bend"])
        hip = world(HIP * m)
        kn = hip + Rt @ down * THIGH
        an = kn + Rs @ down * SHIN
        Rb = Rs @ Ry(REST_ABD_LEG * s) @ Rx(g["ankle"]) @ Rz(TOE_OUT * s)   # flat on the ground when standing
        out[f"leg_{side}"] = dict(hip=hip, knee=kn, ankle=an, thigh_dir=Rt @ down, Rthigh=Rt, Rshin=Rs, Rboot=Rb)
    return out


# The rigid pieces a pose moves, in the order the game engine numbers them, and which
# piece of the build rides on which (tools/export_engine.py; playground/doll/rig.lua).
BONES = ["trunk", "head"] + [f"{b}_{s}" for b in ("upperarm", "forearm", "hand", "thigh", "shin", "boot") for s in "lr"]
PART_BONE = {"head": "head", "hair": "head", "shirt": "trunk", "waist": "trunk", "collar": "trunk",
             **{f"{part}_{s}": f"{bone}_{s}" if bone != "trunk" else "trunk" for s in "lr" for part, bone in (
                 ("sleeve", "trunk"), ("shoulder", "trunk"), ("upperarm", "upperarm"), ("elbow", "upperarm"),
                 ("forearm", "forearm"), ("hand", "hand"), ("shorts", "thigh"), ("thigh", "thigh"), ("knee", "thigh"),
                 ("shin", "shin"), ("sock", "shin"), ("boot", "boot"), ("studs", "boot"), ("laces", "boot"))}}


def bones(p: dict, drop=0.0) -> dict:
    """bone -> (rotation, a point that rides on it): where each rigid piece is in a pose."""
    k = solve(p, drop)
    out = {"trunk": (k["R0"], k["root"]), "head": (k["Rhead"], k["neck"])}
    for s in "lr":
        a, g = k[f"arm_{s}"], k[f"leg_{s}"]
        out[f"upperarm_{s}"] = (a["Rupper"], a["shoulder"])
        out[f"forearm_{s}"] = (a["Rfore"], a["elbow"])
        out[f"hand_{s}"] = (a["Rhand"], a["wrist"])
        out[f"thigh_{s}"] = (g["Rthigh"], g["hip"])
        out[f"shin_{s}"] = (g["Rshin"], g["knee"])
        out[f"boot_{s}"] = (g["Rboot"], g["ankle"])
    return out


# ------------------------------------------------------------------ script
BODY = '''
def skin(m)   = m | smooth(60) | mat("skin",   color=(0.92, 0.63, 0.35), roughness=0.9)
def hairc(m)  = m | smooth(60) | mat("hair",   color=(0.19, 0.14, 0.14), roughness=0.9)
def red(m)    = m | smooth(35) | mat("shirt",  color=(0.85, 0.13, 0.12), roughness=0.9)
def dkred(m)  = m | smooth(35) | mat("collar", color=(0.68, 0.094, 0.086), roughness=0.9)
def white(m)  = m | smooth(35) | mat("shorts", color=(0.95, 0.95, 0.95), roughness=0.9)
def sockc(m)  = m | smooth(60) | mat("sock",   color=(0.87, 0.11, 0.11), roughness=0.9)
def black(m)  = m | smooth(60) | mat("boot",   color=(0.16, 0.14, 0.16), roughness=0.6)
def trim(m)   = m | mat("trim", color=(0.94, 0.94, 0.94), roughness=0.6)

# rigid pieces, in standing coordinates (same shapes as player.sculta)
n = 24
def skull(grow) = revolve([((0.122 + grow) * sin(pi * i / n), 0.861 - (0.135 + grow) * cos(pi * i / n)) for i in range(n + 1)], segs=40)
  | scale(1, 1.0656, 1) | move(0, -0.012, 0)
# hair: the head's own shape, 3 mm proud of the skin, so head and hair read as one
# smooth ball with the hairline drawn on it
_cap = skull(0.003)
# the hair is a cap, not a hood: it ends on the head, and every edge is a curve.
#   _face   the face, a tilted ellipsoid in front of the ball. The hairline crosses
#           the forehead and sweeps back and down over the temple. Fitted to the
#           hairline reference picture as seen from the pose sheet's 3/4 camera.
#   _keep   where hair may be: everything above the temple, plus the inside of a
#           wide ellipsoid behind it. The underside of that ellipsoid is the rest
#           of the hairline: one sweeping curve from the temple, round under the
#           ear, to the nape a few centimetres above the collar. No sideburn
#           corner, and the hem dips at the nape and lifts toward the ears.
_face = sphere(1, segs=64) | scale(0.6, 0.1746, 0.3576) | rot(-31.1, 0, 0) | move(0, -0.2743, 0.5953)
_upper = box(0.6, 0.6, 0.4, at=(0, 0, 0.2)) | move(0, 0, 0.862)
_lower = sphere(1, segs=64) | scale(0.30, 0.166, 0.104) | move(0, 0.09, 0.862)
_keep = _upper | add(_lower)
_hair = _cap | cut(_face) | intersect(_keep)

# body sections: an ellipse swollen toward its bounding box, with no corner (a soft rounded rectangle)
m = 40
def rrect(a, b) = [(a * cos(2 * pi * i / m) * (1 + 0.35 * (1 / sqrt(sqrt((3 + cos(8 * pi * i / m)) / 4)) - 1)),
                    b * sin(2 * pi * i / m) * (1 + 0.35 * (1 / sqrt(sqrt((3 + cos(8 * pi * i / m)) / 4)) - 1))) for i in range(m)]
# the hems are rounded under: a quarter-round of sections instead of a sharp rim
# the top of the shirt comes in early and gently, front and back as much as at the sides,
# so the chest runs up into the slope of the sleeves instead of standing proud of them as a box
# the shirt hangs outside the shorts, down to the hips: there is no waistband, only the
# two legs of the shorts coming out from under its hem
_torso = loft([(0.465, rrect(0.142, 0.09)), (0.4661, rrect(0.146, 0.094)), (0.469, rrect(0.1489, 0.0969)),
               (0.473, rrect(0.15, 0.098)), (0.6, rrect(0.15, 0.098)), (0.62, rrect(0.15, 0.0975)),
               (0.65, rrect(0.1495, 0.0955)), (0.675, rrect(0.146, 0.091)), (0.695, rrect(0.139, 0.084)),
               (0.711, rrect(0.129, 0.075)), (0.724, rrect(0.115, 0.065)), (0.7345, rrect(0.098, 0.055)),
               (0.74, rrect(0.078, 0.045))], segs=40)
# the shorts are two legs and nothing else. A leg, built round the hip at the origin with
# the thigh straight down (s = 1 his left, -1 his right), runs from a dome over the hip,
# which turns under the shirt like a ball in its socket, down to a loose hem that stands
# off the thigh all round. On the inside each leg runs straight up from its hem and in to
# the middle, where the two meet in a point (the crotch); above that point each reaches
# well past the middle into the other, so the front of the shorts is one surface with a
# shallow crease. The hem is rounded under.
def oval(a, b, dx) = [(dx + a * cos(2 * pi * i / m), b * sin(2 * pi * i / m)) for i in range(m)]
# From the crotch up, a leg is not round but a soft rounded rectangle (squ) that reaches
# most of the way across the other leg, so the two together make one flat seat and one
# flat front, as the shirt above them is, and not a pair of cheeks with a cleft between.
# The top of a leg, over the hip. Seen from the side it is part of a circle round the hip
# (as tall as it is deep, shorts_up = shorts_r), so when a thigh lifts the seat stays
# where it was. Across the middle it keeps its width to the top, so what turns into view
# behind a lifted thigh is a flat band of cloth and not a round cheek; at the outside it
# is rounded off like a ball, so no corner of it comes out from under the shirt.
# squ: a section that is a soft rounded rectangle on the side towards the other leg and
# an ellipse on the outside.
def squ(a, b, dx, s) = [(dx + a * cos(2 * pi * i / m) * (1 + (1 - s * cos(2 * pi * i / m)) / 2 * (1 / sqrt(sqrt((3 + cos(8 * pi * i / m)) / 4)) - 1)),
                         b * sin(2 * pi * i / m) * (1 + (1 - s * cos(2 * pi * i / m)) / 2 * (1 / sqrt(sqrt((3 + cos(8 * pi * i / m)) / 4)) - 1))) for i in range(m)]
def dk(h) = sqrt(1 - h * h / (shorts_up * shorts_up))
def dome(h, s) = squ((0.088 * dk(h) + 0.148) / 2, shorts_r * dk(h), (0.088 * dk(h) - 0.148) / 2 * s, s)
def shortleg(s) = loft([(-shorts_leg, oval(0.0823, 0.093, 0.0027 * s)), (-shorts_leg + 0.002, oval(0.0863, 0.098, 0.0027 * s)),
                        (-shorts_leg + 0.007, oval(0.0883, 0.101, 0.0027 * s)), (-0.065, oval(0.0912, 0.102, -0.0007 * s)),
                        (-0.040, squ(0.108, 0.1035, -0.019 * s, s)),
                        (0, dome(0, s)), (0.03, dome(0.03, s)), (0.055, dome(0.055, s)), (0.075, dome(0.075, s)),
                        (0.09, dome(0.09, s)), (0.099, dome(0.099, s)), (0.104, dome(0.104, s))], segs=40)
# a small waistband, on the trunk: a narrow band just under the hem of the shirt, a few
# millimetres proud of the legs. It covers where the tops of the legs turn under the shirt.
# It ends far above the crotch, so nothing of it shows between the legs.
_waist = loft([(0.44, rrect(0.158, 0.089)), (0.444, rrect(0.165, 0.095)), (0.45, rrect(0.166, 0.097)),
               (0.468, rrect(0.156, 0.096)), (0.48, rrect(0.146, 0.092))], segs=40)

# hand: a mitten. No fingers, but a flat palm that widens from the wrist and narrows
# to rounded fingertips, and a thumb. Built around the wrist at the origin:
# fingers down (-z), thumb to the front (-y), palm and back of the hand facing +-x.
_palm = loft([(-0.012, rrect(0.026, 0.028)), (0.010, rrect(0.032, 0.040)), (0.035, rrect(0.034, 0.045)),
              (0.056, rrect(0.032, 0.043)), (0.070, rrect(0.026, 0.036)), (0.078, rrect(0.017, 0.025)),
              (0.081, rrect(0.007, 0.012))], segs=40) | rot(180, 0, 0)
_thumb = sphere(1) | scale(0.016, 0.018, 0.030) | rot(-33, 0, 0) | move(0, -0.045, -0.030)
_hand = _palm | add(_thumb)

# pieces that ride on a bone, built around their joint (the ankle) at the origin
k = 20
def circ(r) = [(r * cos(2 * pi * i / k), r * sin(2 * pi * i / k)) for i in range(k)]
_sock = revolve([(0.061, -0.016), (0.0667, 0.074), (0.0705, 0.076), (0.0722, 0.080),
                 (0.0738, 0.108), (0.073, 0.113), (0.070, 0.115)], segs=32)
_foot = sphere(1) | scale(0.066, 0.11, 0.055) | move(0, -0.04, 0.05)
_ankle = cyl(0.067, 0.075, z0=0.04) | bevel(top_rim, 0.004, segs=2)
_boot = _foot | add(_ankle) | cut(box(0.4, 0.5, 0.2, at=(0, 0, -0.082))) | move(0, 0, -0.10)
_studs = cyl(0.013, 0.022, segs=10, z0=-0.10, at=[(0.027, -0.10, 0), (-0.027, -0.10, 0), (0.036, -0.045, 0),
                                                  (-0.036, -0.045, 0), (0.03, 0.03, 0), (-0.03, 0.03, 0)])
_laces = cyl(0.007, 0.048, segs=10, axis=x, at=[(0, -0.072, 0.0006), (0, -0.10, -0.0059)])
'''


def _n(x):
    return f"{0.0 if abs(x) < 5e-5 else x:.4f}".rstrip("0").rstrip(".")


def _pt(v):
    return "(" + ", ".join(_n(x) for x in v) + ")"


def _place(M, pivot, pos):
    """Sculta ops that take a piece from standing coordinates to its posed place."""
    ops = "" if not np.any(pivot) else f" | move{_pt(-np.asarray(pivot, float))}"
    a, b, c = euler(M)
    for ang, fmt in ((a, "rot({}, 0, 0)"), (b, "rot(0, {}, 0)"), (c, "rot(0, 0, {})")):
        if abs(ang) > 1e-4:
            ops += " | " + fmt.format(_n(ang))
    return ops + f" | move{_pt(pos)}"


def _tube(points, r):
    return f"tube([{', '.join(_pt(q) for q in points)}], r={_n(r)})"


def _cone(a, b, ra, rb):
    return f"sweep(circ({_n(ra)}), [{_pt(a)}, {_pt(b)}], scale_end={_n(rb / ra)})"


def script(p: dict, drop=0.0, collar=True, rigid=False) -> str:
    """The Sculta script for a pose. rigid=True keeps every piece rigid on its bone (the
    shoulder always a ball), which is the figure the game engine poses: tools/export_engine.py."""
    k = solve(p, drop)
    trunk = _place(k["R0"], ROOT, k["root"])
    # the pieces fitted to the plan, where they are built (nothing, for the figure as it is)
    fit_head = "" if HEAD_SCALE == 1 and HEAD_Z == 0.861 else \
        f" | move(0, 0, -0.861) | scale({_n(HEAD_SCALE)}, {_n(HEAD_SCALE)}, {_n(HEAD_SCALE)}) | move(0, 0, {_n(HEAD_Z)})"
    fit_torso = "" if TORSO_TOP == 0.74 else f" | move(0, 0, -0.465) | scale(1, 1, {_n((TORSO_TOP - 0.465) / 0.275)}) | move(0, 0, 0.465)"
    fit_hand = "" if HAND_SCALE == 1 else f" | scale({_n(HAND_SCALE)}, {_n(HAND_SCALE)}, {_n(HAND_SCALE)})"
    head = fit_head + _place(k["Rhead"], NECK, k["neck"])
    L = [f"# generated by rig.py — edit the pose, not this file", f"shorts_leg = {SHORTS_LEG}\nshorts_r = {SHORTS_R}\nshorts_up = {SHORTS_UP}", BODY,
         f"head = skin(skull(0){head})", f"hair = hairc(_hair{head})",
         f"shirt = red(_torso{fit_torso}{trunk})", f"waist = white(_waist{trunk})"]
    if collar:
        L.append(f"collar = dkred((_torso{fit_torso} | scale(1.015, 1.015, 1) | move(0, 0, 0.002)){trunk} | intersect(skull(0.02){head}))")
    for side in "lr":
        a, g = k[f"arm_{side}"], k[f"leg_{side}"]
        arc = shoulder_arc(a["yoke"], a["shoulder"], a["elbow"], ARM_R, rho_pref=0.11)
        if arc is None or rigid:    # arm turned too far for an arc (or a rigid build): ball-jointed shoulder
            L += [f"sleeve_{side} = red({_tube([a['yoke'], a['shoulder']], ARM_R)})",
                  f"shoulder_{side} = red(sphere({ARM_R}) | move{_pt(a['shoulder'])})",
                  f"upperarm_{side} = red({_tube([a['shoulder'], a['elbow']], ARM_R)})"]
        else:
            L.append(f"sleeve_{side} = red({_tube([a['yoke'], *arc, a['elbow']], ARM_R)})")
        d, w = a["dir"], a["wrist"]
        L += [f"elbow_{side} = red(sphere({ARM_R}) | move{_pt(a['elbow'])})",
              f"forearm_{side} = red({_tube([a['elbow'], w], ARM_R)} | add({_tube([w - d * 0.03, w + d * 0.004], ARM_R + 0.006)}))",
              f"hand_{side} = skin(_hand{fit_hand}{_place(a['Rhand'], 0, w)})"]
        hip, kn, an = g["hip"], g["knee"], g["ankle"]
        L += [f"shorts_{side} = white(shortleg({1 if side == 'l' else -1}){_place(g['Rthigh'], 0, hip)})",
              f"thigh_{side} = skin({_cone(hip, kn, LEG_R[0], LEG_R[1])})",
              f"knee_{side} = skin(sphere({LEG_R[1]}) | move{_pt(kn)})",
              f"shin_{side} = skin({_cone(kn, an, LEG_R[1], LEG_R[2])})",
              f"sock_{side} = sockc(_sock{_place(g['Rshin'], 0, an)})"]
        boot = _place(g["Rboot"], 0, an)
        L += [f"boot_{side} = black(_boot{boot})", f"studs_{side} = trim(_studs{boot})", f"laces_{side} = trim(_laces{boot})"]
    return "\n".join(L) + "\n"


# ------------------------------------------------------------------- build
def _run(src: Path, glb: Path, strict=True):
    cmd = [str(SCULTA), "eval", "--strict" if strict else "--no-strict", "--scene", "--json", "--out", str(glb), str(src)]
    r = subprocess.run(cmd, capture_output=True, text=True)
    try:
        return r.returncode, json.loads(r.stdout)
    except json.JSONDecodeError:
        return r.returncode, {"ok": False, "text": (r.stdout + r.stderr).strip()}


def build(name: str, p: dict, out: Path, ground=True, rigid=False) -> dict:
    """Write <out>/<name>.sculta and .glb. Returns the build report.

    With ground=True the figure is dropped (or raised) so its lowest point
    rests on z = 0, then root.lift is added on top: a pose never has to work
    out how high its hips are."""
    out.mkdir(parents=True, exist_ok=True)
    src, glb = out / f"{name}.sculta", out / f"{name}.glb"
    notes, drop, opts = [], 0.0, dict(collar=True, rigid=rigid)
    for attempt in range(4):
        src.write_text(script(p, drop, **opts))
        code, rep = _run(src, glb)
        if code == 0 and rep.get("ok"):
            if ground and attempt < 3:
                lift = p["root"]["lift"]
                low = min(part["bbox_min"][2] for part in rep["parts"].values()) - lift
                if abs(low) > 5e-4:
                    drop += low
                    continue
            break
        if opts["collar"]:              # the one pose-dependent boolean: drop it before giving up
            opts["collar"] = False
            notes.append("collar skipped: " + rep.get("text", "")[:160])
            continue
        code, rep = _run(src, glb, strict=False)
        notes.append("built with --no-strict: " + rep.get("text", "")[:200])
        break
    parts = rep.get("parts", {})
    if not parts:
        raise RuntimeError(f"{name}: Sculta could not build {src}: " + subprocess.run(
            [str(SCULTA), "eval", "--scene", str(src)], capture_output=True, text=True).stdout.strip()[:300])
    return dict(name=name, ok=bool(rep.get("ok")), notes=notes, glb=glb, parts=len(parts), drop=drop,
                tris=sum(q["tris"] for q in parts.values()),
                watertight=all(q["watertight"] for q in parts.values()) if parts else False)


if __name__ == "__main__":
    import sys
    import poses
    names = sys.argv[1:] or list(poses.POSES)
    for nm in names:
        rep = build(nm, poses.POSES[nm], HERE / "out" / "poses")
        print(f"{nm:14s} ok={rep['ok']} parts={rep['parts']} tris={rep['tris']} watertight={rep['watertight']}", *rep["notes"])
