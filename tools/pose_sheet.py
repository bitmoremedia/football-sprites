"""Build every pose of the rig and lay them out as one sprite sheet.

    .venv/bin/python tools/pose_sheet.py [yaw pitch]

Writes models/player_sculta/out/poses/<pose>.sculta/.glb and
models/player_sculta/out/pose_sheet.png. Every pose is shown from three
cameras at the same scale and height:
  three-quarter  poses.VIEW_YAW (or the yaw given on the command line)
  straight on    the character faces the camera
  behind         the character faces away
Straight on and behind follow the character, not the sheet: a pose that has
been turned to lie along the page (root yaw) is seen from where it was facing
before it went down, so a slide comes at the camera and a fall goes away from it.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "models/player_sculta"))

import poses  # noqa: E402
import rig  # noqa: E402
from glb import load_glb  # noqa: E402
from meshcraft.render import _font  # noqa: E402
from sprite import sprite  # noqa: E402

YAW, PITCH = (float(a) for a in sys.argv[1:3]) if len(sys.argv) > 2 else (poses.VIEW_YAW, poses.VIEW_PITCH)
# view name -> camera yaw for a pose whose root is turned by `turn` degrees
VIEWS = [("three-quarter", lambda turn: YAW), ("straight on", lambda turn: turn), ("behind", lambda turn: turn + 180.0)]
PX_PER_M, TILE_H, TITLE_H = 300, 400, 48
GRASS, SHADOW, INK = (90, 160, 63), (64, 118, 46), (245, 245, 235)
OUT = ROOT / "models/player_sculta/out"


def render(m, name: str, yaw: float) -> Image.Image:
    lo, hi = m.bounds()
    w = 460 if name in poses.LYING else 300
    c = (lo + hi) / 2
    c[1] = 0.5 if name not in poses.LYING else c[1]        # standing poses share one ground line
    im = Image.new("RGB", (w, TILE_H), GRASS)
    spr = sprite(m, yaw, PITCH, (w, TILE_H), center=c, px_per_m=PX_PER_M)
    # blob shadow: the figure's footprint, squashed onto the ground
    flat = m.copy()
    flat.v[:, 1] = 0.0
    sh = sprite(flat, yaw, PITCH, (w, TILE_H), center=c, px_per_m=PX_PER_M)
    im.paste(Image.new("RGB", (w, TILE_H), SHADOW), (0, 0), sh.split()[3])
    im.paste(spr, (0, 0), spr)
    return im


def tiles(name: str) -> list:
    """One tile per view for a pose (built once, rendered three times)."""
    rep = rig.build(name, poses.POSES[name], OUT / "poses")
    flag = "" if rep["ok"] and rep["watertight"] and not rep["notes"] else "  <-- " + "; ".join(rep["notes"] or ["not clean"])
    print(f"{name:14s} parts={rep['parts']} tris={rep['tris']}{flag}")
    m = load_glb(rep["glb"])
    turn = poses.POSES[name]["root"]["yaw"]
    return [render(m, name, cam(turn)) for _, cam in VIEWS]


rows = [(title, [tiles(n) for n in names]) for title, names in poses.SHEET]
W = max(sum(t[0].width for t in row) for _, row in rows)
BLOCK = TITLE_H + len(VIEWS) * TILE_H
sheet = Image.new("RGB", (W, len(rows) * BLOCK), GRASS)
d = ImageDraw.Draw(sheet)
for r, (title, row) in enumerate(rows):
    top = r * BLOCK
    d.text((14, top + 12), title.upper(), fill=INK, font=_font(22))
    for v, (view, _) in enumerate(VIEWS):
        y, x = top + TITLE_H + v * TILE_H, 0
        for t in row:
            sheet.paste(t[v], (x, y))
            x += t[v].width
        d.text((14, y + 8), view.upper(), fill=INK, font=_font(15))
    if r:
        d.line([(0, top), (W, top)], fill=SHADOW, width=2)
sheet.save(OUT / "pose_sheet.png")
print(OUT / "pose_sheet.png")
