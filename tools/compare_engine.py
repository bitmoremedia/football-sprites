"""The engine against the Python renderer: is the footballer in Defold the one on the pose sheet?

    .venv/bin/python tools/compare_engine.py [pose ...]        (default: every pose)

Needs the browser build (tools/playground.sh web --no-serve). For each pose it takes a
still of the playground (tools/shot.mjs, headless Chrome) from the pose sheet's camera and
renders the same rigid figure in the same pose with tools/sprite.py at the same scale.
Prints the silhouette overlap of the two and writes
models/player_sculta/out/engine_vs_python.png (left: the engine, right: Python).
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import export_engine as ee  # noqa: E402
from export_engine import poses  # noqa: E402
from meshcraft import Mesh  # noqa: E402
from meshcraft.render import _font  # noqa: E402
from sprite import sprite  # noqa: E402

W, H, SPAN = 960, 540, 1.7                      # the window, and the metres of world up it (main.script)
GRASS, SHADOW = (90, 160, 63), (64, 118, 46)
OUT = ROOT / "models/player_sculta/out"

names = sys.argv[1:] or [n for _, row in poses.SHEET for n in row]
shots = OUT / "engine/shots"
args = []
for n in names:
    args += [str(shots / f"{n}.png"), f"pose={n}&still=1&yaw={poses.VIEW_YAW}&pitch={poses.VIEW_PITCH}&span={SPAN}"]
subprocess.run([str(ROOT / "tools/shot.mjs"), "--size", f"{W}x{H}", *args], check=True, stdout=subprocess.DEVNULL)

P, N, F, B, S, colours = ee.standing()
rest = ee.rest_bones()
probe = ee.probes(P, B)
face_col = np.array([colours[s] for s in ee.SLOTS])[S[F[:, 0]]]
tiles, worst = [], (1.0, "")
for n in names:
    eng = Image.open(shots / f"{n}.png").convert("RGB")
    a = np.asarray(eng).astype(int)
    far = lambda c: np.abs(a - np.array(c)).sum(-1) > 40  # noqa: E731
    eng_mask = far(GRASS) & far(SHADOW)
    v, _ = ee.posed(poses.POSES[n], rest, probe, P, N, B)
    spr = sprite(Mesh(v @ ee.TO_RIG, F, face_col), poses.VIEW_YAW, poses.VIEW_PITCH, (W, H), center=(0, 0.5, 0), px_per_m=H / SPAN)
    py_mask = np.asarray(spr)[..., 3] > 127
    iou = (eng_mask & py_mask).sum() / (eng_mask | py_mask).sum()
    worst = min(worst, (iou, n))
    print(f"{n:14s} overlap {iou:.3f}")
    ours = Image.new("RGB", (W, H), GRASS)
    ours.paste(spr, (0, 0), spr)
    box = (W // 2 - 300, 0, W // 2 + 300, H)
    tile = Image.new("RGB", (1200, H), GRASS)
    tile.paste(eng.crop(box), (0, 0))
    tile.paste(ours.crop(box), (600, 0))
    ImageDraw.Draw(tile).text((10, 8), f"{n}   {iou:.3f}", fill=(245, 245, 235), font=_font(18))
    tiles.append(tile)
cols = 2 if len(tiles) > 1 else 1
sheet = Image.new("RGB", (1200 * cols, H * ((len(tiles) + cols - 1) // cols)), GRASS)
for i, t in enumerate(tiles):
    sheet.paste(t, (1200 * (i % cols), H * (i // cols)))
sheet.save(OUT / "engine_vs_python.png")
print(f"worst overlap {worst[0]:.3f} ({worst[1]})  ->  {OUT / 'engine_vs_python.png'}   (left: the engine, right: Python)")
