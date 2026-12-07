"""Reference vs model: look (same camera, same scale) and measure (silhouette).

    .venv/bin/python tools/compare.py models/player/iter_02_fit.py
    .venv/bin/python tools/compare.py models/player_sculta/out/player.glb

Takes a meshcraft model file or a GLB from any engine. Writes to the model's out/ folder:
  <name>_vs_ref.png      reference crop | model as a flat two-tone sprite, same camera
  <name>_silhouette.png  white = both, red = reference only, blue = model only
Prints the silhouette overlap (IoU) and where the outline differs, in metres.
The reference is a 2D drawing: body drawn from the front, boots and shadow
from slightly above, so the silhouette is compared from the front (pitch 0)
and the look from PITCH.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from PIL import ImageDraw

from meshcraft import render
from glb import load_model, out_dir
from sprite import sprite

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / "reference/player.png"
PX_PER_M, CX, GROUND = 546, 723, 671          # measured on the reference
CROP = (483, 95, 963, 725)                    # x0, y0, x1, y1 around the player
GRASS = (0.35, 0.63, 0.25)
SHADOW = (0.235, 0.40, 0.17)
PITCH = -10
KEY = (1.0, 0.0, 1.0)                         # mask background

model = Path(sys.argv[1])
out = out_dir(model) / f"{model.stem}_vs_ref.png"
m = load_model(model)

w, h = CROP[2] - CROP[0], CROP[3] - CROP[1]
half = (h / 2) / PX_PER_M
x_mid = ((CROP[0] + CROP[2]) / 2 - CX) / PX_PER_M
y_mid = (GROUND - (CROP[1] + CROP[3]) / 2) / PX_PER_M


def shot(mesh, pitch, **kw):
    center = np.array([x_mid, y_mid / np.cos(np.radians(pitch)), 0.0])
    return render(mesh, (0, pitch), (w, h), frame=(center, half), **kw)


# ------------------------------------------------------------------- look
ours = Image.new("RGB", (w, h), tuple(int(c * 255) for c in GRASS))
gx, gy = CX - CROP[0], GROUND - CROP[1] - 8        # ground shadow, as drawn in the reference
ImageDraw.Draw(ours).ellipse([gx - 142, gy - 24, gx + 142, gy + 24], fill=tuple(int(c * 255) for c in SHADOW))
spr = sprite(m, 0, PITCH, (w, h), center=(x_mid, y_mid / np.cos(np.radians(PITCH)), 0.0), px_per_m=PX_PER_M)
ours.paste(spr, (0, 0), spr)
ref = Image.open(REF).convert("RGB").crop(CROP)
sheet = Image.new("RGB", (w * 2 + 12, h), (20, 20, 20))
sheet.paste(ref, (0, 0))
sheet.paste(ours, (w + 12, 0))
out.parent.mkdir(parents=True, exist_ok=True)
sheet.save(out)

# ---------------------------------------------------------------- measure
a = np.asarray(ref).astype(int)
ref_mask = ~(a[..., 1] > a[..., 0] * 1.25)                      # not grass, not ground shadow
b = np.asarray(shot(m, 0, outline=False, bg=KEY, ss=2)).astype(int)
our_mask = ~((b[..., 0] > 200) & (b[..., 1] < 90) & (b[..., 2] > 200))
iou = (ref_mask & our_mask).sum() / (ref_mask | our_mask).sum()
print(f"{model.name}: silhouette IoU {iou:.3f}  ->  {out}")
print("  y(m)   ref left..right        ours left..right       d_left  d_right")
for y_px in range(10, h, 22):
    r, o = np.nonzero(ref_mask[y_px])[0], np.nonzero(our_mask[y_px])[0]
    if not len(r) or not len(o):
        continue
    to_m = lambda px: (px + CROP[0] - CX) / PX_PER_M  # noqa: E731
    rl, rr, ol, orr = to_m(r[0]), to_m(r[-1]), to_m(o[0]), to_m(o[-1])
    flag = "  <<" if max(abs(ol - rl), abs(orr - rr)) > 0.015 else ""
    print(f"  {(GROUND - CROP[1] - y_px) / PX_PER_M:5.2f}  {rl:+.3f} .. {rr:+.3f}      {ol:+.3f} .. {orr:+.3f}"
          f"      {ol - rl:+.3f}  {orr - rr:+.3f}{flag}")
diff = np.zeros((h, w, 3), np.uint8)
diff[ref_mask & our_mask] = (235, 235, 235)
diff[ref_mask & ~our_mask] = (220, 60, 60)      # reference only: model is missing here
diff[~ref_mask & our_mask] = (60, 110, 230)     # model only: model is too big here
Image.fromarray(diff).save(out.with_name(f"{model.stem}_silhouette.png"))
