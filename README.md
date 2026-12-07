# football-sprites

Proof of concept: a 3D footballer built as code with
[GeoMeshy](https://github.com/LucasLuchetta/GeoMeshy) (MIT, cloned into
`vendor/GeoMeshy`, not committed), matched to `reference/player.png`.

## Run

```bash
git clone https://github.com/LucasLuchetta/GeoMeshy vendor/GeoMeshy   # built against 7934ab7
python3 -m venv .venv && .venv/bin/pip install -e vendor/GeoMeshy   # numpy + pillow

.venv/bin/python -m meshcraft build models/player/player.py   # GLB/OBJ/STL, LODs, viewer, critique sheet
.venv/bin/python tools/compare.py models/player/player.py     # side by side with the reference + silhouette overlap
.venv/bin/python tools/sprite.py models/player/player.py      # transparent sprite + 8-direction turnaround
```

Everything lands in `models/player/out/`.

## Layout

| path | what |
| --- | --- |
| `models/player/player.py` | the current model (points at the latest iteration) |
| `models/player/iter_0N_*.py` | one file per iteration; each docstring is the critique of the one before |
| `tools/compare.py` | reference vs model at the same camera and scale, silhouette IoU, row-by-row outline error |
| `tools/sprite.py` | flat two-tone renderer with alpha (the reference's look), any yaw/pitch |
| `reference/player.png` | the target art |

## The model

1 m tall, Y up, faces +Z, feet on y = 0. Sixteen named parts, each its own GLB
node: `head`, `hair`, `shirt`, `shorts`, and `hand`, `leg`, `sock`, `boot`,
`studs`, `laces` with `_l` / `_r`. Colours are per-vertex; the palette is at the
top of `iter_01_form.py`.

| export | triangles |
| --- | --- |
| `player.glb` | ~125k (for renders) |
| `player_lod1.glb` | ~32k |
| `player_lod2.glb` | ~12k |

`PLAYER_RES=0.01 .venv/bin/python -m meshcraft build ...` changes the main mesh's
cell size (default 0.006 m).
