"""The footballer's proportions, measured on the figure a body plan builds.

    .venv/bin/python tools/proportions.py [plan ...]     (all of rig.PLANS, with none named)

Standing, from the top: the head (the top of his hair to the top of the shirt at the neck),
the shirt and shorts (to the hem of the shorts), the legs (from there to the ground). Then
his arms' width against the shirt's, and a boot's length against the head. Beside each, what
a reference sheet asks: 1 : 1.618 : 1 (3.618 heads tall), arms 0.45 to 0.55, a boot 0.75 to 0.85.
"""
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "models/player_sculta"))
sys.path.insert(0, str(ROOT / "tools"))

import rig  # noqa: E402
from export_engine import OUT, read_parts  # noqa: E402


def measure(plan):
    rig.use(plan)
    rep = rig.build(f"measure_{plan}", rig.pose(), OUT / "engine", rigid=True)
    assert rep["ok"], rep
    parts, _ = read_parts(rep["glb"])
    P = {name: v for name, _, v, _, _ in parts}
    every = np.vstack(list(P.values()))
    ground, top = every[:, 2].min(), every[:, 2].max()
    neck = P["shirt"][:, 2].max()
    hem = min(P["shorts_l"][:, 2].min(), P["shorts_r"][:, 2].min())
    head, torso, legs = top - neck, neck - hem, hem - ground
    shirt_w = np.ptp(P["shirt"][:, 0])
    fwd = rig.bones(rig.pose())["boot_l"][0] @ np.array([0, -1.0, 0])
    boot = np.ptp(np.vstack([P["boot_l"], P["studs_l"]]) @ fwd)
    rig.use("ours")
    return dict(tall=top - ground, head=head, torso=torso, legs=legs, head_w=np.ptp(P["head"][:, 0]), shirt_w=shirt_w,
                arm=2 * rig.PLANS[plan].get("ARM_R", rig._OURS["ARM_R"]), boot=boot)


if __name__ == "__main__":
    for plan in sys.argv[1:] or list(rig.PLANS):
        m = measure(plan)
        h = m["head"]
        print(f"{plan}: {m['tall'] * 1000:.0f} mm tall; head {h * 1000:.0f} mm, shirt and shorts {m['torso'] * 1000:.0f} mm, legs {m['legs'] * 1000:.0f} mm")
        print(f"    in heads      total {m['tall'] / h:.3f} (3.618)   torso {m['torso'] / h:.3f} (1.618)   legs {m['legs'] / h:.3f} (1.000)")
        print(f"    arm / shirt width {m['arm'] / m['shirt_w']:.2f} (0.45 to 0.55)   boot / head {m['boot'] / h:.2f} (0.75 to 0.85)"
              f"   head {m['head_w'] * 1000:.0f} mm wide, shirt {m['shirt_w'] * 1000:.0f} mm")
