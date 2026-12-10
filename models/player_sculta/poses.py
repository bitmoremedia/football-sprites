"""Poses for the footballer rig, after the reference pose sheet.

Each pose is rig.pose(...) with only what differs from standing. Angles are in
degrees; see rig.DEFAULT for what each one does.
"""
from math import cos, radians, sin

from rig import pose

# The sheet's camera, and the two root yaws that lay a body along the screen
# with its head to the left: on its back, and face down.
VIEW_YAW, VIEW_PITCH = -55.0, -28.0
ON_BACK, FACE_DOWN = 90 + VIEW_YAW, 270 + VIEW_YAW


def run(step: int, steps: int = 8) -> dict:
    """One frame of the run cycle. Legs half a cycle apart, arms opposite the legs."""
    def leg(deg):
        swing = max(0.0, cos(radians(deg - 340)))          # knee folds as the leg comes through
        return dict(flex=10 + 40 * sin(radians(deg)), bend=16 + 72 * swing, ankle=30 * max(0.0, -sin(radians(deg))) + 10 * swing)

    def arm(deg):
        return dict(flex=-42 * sin(radians(deg)), abd=24, twist=-15, bend=80)    # (abd: out from his sides; 12 until the owner tried wider, 2026-12-10: "wide is best")

    a = 360 * step / steps
    return pose(root=dict(pitch=12), head=dict(nod=-12),
                leg_l=leg(a), leg_r=leg(a + 180), arm_l=arm(a), arm_r=arm(a + 180))


POSES = {
    "stand": pose(),
    **{f"run_{i + 1}": run(i) for i in range(8)},
    # the strike: plant, wind up, swing through
    "kick_1": pose(root=dict(pitch=8), head=dict(nod=4),
                   leg_l=dict(flex=14, bend=14), leg_r=dict(flex=-38, bend=78, ankle=30),
                   arm_l=dict(flex=38, abd=30, twist=-20, bend=40), arm_r=dict(flex=-30, abd=35, twist=-20, bend=30)),
    "kick_2": pose(root=dict(pitch=-8), head=dict(nod=10),
                   leg_l=dict(flex=-8, bend=10), leg_r=dict(flex=62, bend=8, ankle=35),
                   arm_l=dict(flex=-25, abd=45, twist=-20, bend=25), arm_r=dict(flex=35, abd=40, twist=-20, bend=35)),
    # headers: jumping on his feet, diving, and down afterwards
    "header": pose(root=dict(pitch=6, lift=0.10), head=dict(nod=14),
                   legs=dict(flex=-8, bend=26, ankle=35),
                   arm_l=dict(flex=-30, abd=50, twist=-30, bend=35), arm_r=dict(flex=20, abd=55, twist=-30, bend=40)),
    "dive": pose(root=dict(pitch=82, yaw=FACE_DOWN, lift=0.16), head=dict(nod=-42),
                 arm_l=dict(flex=150, abd=28, twist=0, bend=10), arm_r=dict(flex=150, abd=28, twist=0, bend=10),
                 leg_l=dict(flex=-6, bend=14, ankle=40), leg_r=dict(flex=-14, bend=30, ankle=40)),
    "down": pose(root=dict(pitch=90, yaw=FACE_DOWN), head=dict(nod=-22),
                 arm_l=dict(flex=140, abd=40, twist=0, bend=20), arm_r=dict(flex=20, abd=55, twist=0, bend=15),
                 legs=dict(ankle=45), leg_l=dict(abd=12), leg_r=dict(abd=10, bend=8)),
    "volley": pose(root=dict(roll=14, pitch=-4), head=dict(tilt=-8),
                   leg_l=dict(flex=0, bend=8), leg_r=dict(flex=58, abd=42, twist=30, bend=28, ankle=30),
                   arm_l=dict(flex=10, abd=75, twist=0, bend=12), arm_r=dict(flex=-20, abd=70, twist=0, bend=15)),
    # overhead kick in the air, then on his back after it
    "overhead": pose(root=dict(pitch=-78, yaw=ON_BACK, lift=0.22), head=dict(nod=25),
                     leg_r=dict(flex=105, bend=8, ankle=35), leg_l=dict(flex=55, bend=70, ankle=20),
                     arms=dict(flex=-10, abd=72, twist=0, bend=12)),
    "overhead_down": pose(root=dict(pitch=-90, yaw=ON_BACK), head=dict(nod=10),
                          arms=dict(flex=0, abd=62, twist=0, bend=10),
                          leg_l=dict(flex=8, abd=12, bend=6), leg_r=dict(flex=22, abd=10, bend=34)),
    "slide": pose(root=dict(pitch=-62, roll=-16, yaw=ON_BACK + 180), head=dict(nod=30),
                  leg_r=dict(flex=68, abd=4, bend=4, ankle=30), leg_l=dict(flex=48, abd=22, twist=25, bend=104, ankle=20),
                  arm_l=dict(flex=-48, abd=38, twist=0, bend=14), arm_r=dict(flex=-20, abd=62, twist=0, bend=20)),
    "floored": pose(root=dict(pitch=-90, yaw=ON_BACK), head=dict(nod=4, turn=18),
                    arm_l=dict(flex=0, abd=78, twist=0, bend=8), arm_r=dict(flex=0, abd=58, twist=0, bend=14),
                    leg_l=dict(abd=16, flex=4), leg_r=dict(abd=13, flex=10, bend=10)),
    # cheering: arms up, then a hop
    "cheer_1": pose(head=dict(nod=-10), arms=dict(flex=22, abd=138, twist=0, bend=14, hand=-90)),   # open palms to the front
    "cheer_2": pose(root=dict(lift=0.05), head=dict(nod=-12),
                    arm_l=dict(flex=24, abd=148, twist=0, bend=10, hand=-90), arm_r=dict(flex=20, abd=128, twist=0, bend=28, hand=-90),
                    leg_l=dict(bend=6, ankle=25), leg_r=dict(flex=34, bend=86, ankle=30)),
}

# rows of the sheet, as in the reference
SHEET = [
    ("stand · run cycle (eight steps)", ["stand"] + [f"run_{i + 1}" for i in range(8)]),
    ("kick and pass · header: on his feet, diving, down · volley", ["kick_1", "kick_2", "header", "dive", "down", "volley"]),
    ("overhead, down after it · slide · floored · cheer", ["overhead", "overhead_down", "slide", "floored", "cheer_1", "cheer_2"]),
]
LYING = {"dive", "down", "overhead", "overhead_down", "slide", "floored"}
