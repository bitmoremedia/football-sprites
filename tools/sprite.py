"""Flat two-tone sprite renderer (transparent background) for meshcraft models.

    .venv/bin/python tools/sprite.py models/player/iter_03_slope.py      (or a .glb)

Writes, in the model's out/ folder:
  <name>_sprite.png       one sprite from the reference camera (RGBA)
  <name>_turnaround.png   8 directions, 45 degrees apart (RGBA)

meshcraft's own renderer is for critique (ink lines, 3 tones, per-face light).
The reference art is flat vector: one lit tone and one shade tone per colour,
no outline. This renders that look, with per-pixel smooth normals so the shade
edge is a clean curve.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from meshcraft.mesh import Mesh, _rot

_raster = sys.modules["meshcraft.render"]._raster

PX_PER_M = 546                       # the reference's scale
LIGHT = (-0.72, 0.30, 0.62)          # in camera space: from the upper left, toward the viewer
BAND = 0.18                          # n.l below this is in shade
SHADE = np.array([0.82, 0.80, 0.80])  # shade tone = colour * this


def vertex_attrs(m: Mesh):
    """Per-vertex normals and colours, area-weighted over the faces around each vertex.

    Parts are meshed separately, so nothing bleeds from one part into the next;
    painted areas inside a part (the collar) get a soft edge instead of stairs."""
    a, b, c = (m.v[m.f[:, i]] for i in range(3))
    fn = np.cross(b - a, c - a)
    area = np.linalg.norm(fn, axis=1, keepdims=True)
    vn, vc, w = np.zeros_like(m.v), np.zeros_like(m.v), np.zeros((len(m.v), 1))
    for k in range(3):
        np.add.at(vn, m.f[:, k], fn)
        np.add.at(vc, m.f[:, k], m.c * area)
        np.add.at(w, m.f[:, k], area)
    return vn / np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-12), vc / np.maximum(w, 1e-12)


def sprite(m: Mesh, yaw=0.0, pitch=-10.0, size=(480, 630), center=(0.0, 0.5, 0.0),
           px_per_m=PX_PER_M, ss=3) -> Image.Image:
    """RGBA sprite. `center` is the world point at the middle of the image."""
    R = _rot("x", -pitch) @ _rot("y", -yaw)
    V = m.v @ R.T
    Wd, Ht = size[0] * ss, size[1] * ss
    scale = px_per_m * ss
    cv = np.asarray(center, float) @ R.T
    sx = (V[:, 0] - cv[0]) * scale + Wd / 2
    sy = Ht / 2 - (V[:, 1] - cv[1]) * scale
    front = (m.face_normals() @ R.T)[:, 2] > -1e-6
    _, fid = _raster(sx, sy, V[:, 2], m.f, Wd, Ht, front)

    yy, xx = np.nonzero(fid >= 0)
    tri = m.f[fid[yy, xx]]
    ax, bx, cx = (sx[tri[:, k]] for k in range(3))
    ay, by, cy = (sy[tri[:, k]] for k in range(3))
    px, py = xx + 0.5, yy + 0.5
    den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    den = np.where(np.abs(den) < 1e-12, 1e-12, den)
    w0 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / den
    w1 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / den
    w = np.stack([w0, w1, 1 - w0 - w1], 1)[:, :, None]
    vn, vc = vertex_attrs(m)
    n = (w * (vn @ R.T)[tri]).sum(1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    lit = n @ (np.asarray(LIGHT) / np.linalg.norm(LIGHT)) > BAND
    col = (w * vc[tri]).sum(1)

    img = np.zeros((Ht, Wd, 4))
    img[yy, xx, :3] = col * np.where(lit[:, None], 1.0, SHADE)
    img[yy, xx, 3] = 1.0
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA")
    return im.resize(size, Image.LANCZOS)


def turnaround(m: Mesh, n=8, pitch=-10.0, size=(330, 590), **kw) -> Image.Image:
    strip = Image.new("RGBA", (size[0] * n, size[1]), (0, 0, 0, 0))
    for i in range(n):
        strip.paste(sprite(m, 360 / n * i, pitch, size, **kw), (size[0] * i, 0))
    return strip


if __name__ == "__main__":
    from glb import load_model, out_dir
    model = Path(sys.argv[1])
    out = out_dir(model)
    out.mkdir(parents=True, exist_ok=True)
    mesh = load_model(model)
    sprite(mesh).save(out / f"{model.stem}_sprite.png")
    turnaround(mesh).save(out / f"{model.stem}_turnaround.png")
    print(out / f"{model.stem}_sprite.png", out / f"{model.stem}_turnaround.png")
