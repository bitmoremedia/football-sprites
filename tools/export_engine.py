"""The footballer for the game engine: one mesh, posed there by its bones.

    .venv/bin/python tools/export_engine.py            write the engine's files
    .venv/bin/python tools/export_engine.py --check    and compare every pose with its own Sculta build

rig.py rebuilds the whole body for every pose. An engine cannot, so this builds the
standing figure once with every piece rigid on its bone (rig.script(rigid=True): the
shoulder a ball, as elbows and knees already are) and writes:

  playground/doll/doll.glb       the standing figure, one mesh. COLOR_0 of a vertex is
                                 (its bone / 16, its colour slot / 16, 0, 1).
  playground/doll/ball.glb       a football, made here: one bone, two colours
  playground/render/ground.glb   a big flat square of grass for the ball to be kicked over
  playground/doll/rig_data.lua   the body plan, the standing pose, the bones' order, the
                                 colours, and a few points of each piece (probes) from which
                                 the engine finds the lowest point of a pose
  playground/doll/poses.lua      poses.py's poses
  test/rig_fixtures.lua          where rig.py puts every bone in every pose (test/rig_spec.lua)

and, for every other body plan in rig.PLANS (proportions to try beside his own):

  playground/doll/doll_<plan>.glb    its standing figure
  playground/doll/body_<plan>.lua    what of rig_data.lua is different for it

The engine (playground/doll/rig.lua, the same maths as rig.solve) then moves every
vertex by its bone: p' = q (p - rest) + now, with q the bone's turn from standing.

Coordinates: the GLB is a normal glTF (y up, facing +z), so it opens in any viewer; the
bones and the Lua are in rig.py's (x his left, -y front, z up). rig = (x, -z, y) of glTF.

--check poses the rigid pieces here, exactly as the engine will, and compares each pose
with rig.py's own build of it (models/player_sculta/out/poses/<pose>.glb): the silhouette
overlap from the sheet's camera, and models/player_sculta/out/rigid_vs_sculta.png.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "models/player_sculta"))
sys.path.insert(0, str(ROOT / "tools"))

import poses  # noqa: E402
import rig  # noqa: E402
from glb import _accessor, _node_matrix  # noqa: E402

OUT = ROOT / "models/player_sculta/out"
DOLL = ROOT / "playground/doll"
SLOTS = ["skin", "hair", "shirt", "collar", "shorts", "sock", "boot", "trim"]
PROBE_DIRS = 200

TO_RIG = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)   # rig = TO_RIG @ gltf


# ------------------------------------------------------------------ the mesh
def read_parts(path):
    """[(name, material, positions, normals, triangles)] of a Sculta GLB, in rig coordinates."""
    raw = Path(path).read_bytes()
    n_json, _ = struct.unpack_from("<II", raw, 12)
    doc = json.loads(raw[20:20 + n_json])
    binary = raw[20 + n_json + 8:]
    out = []
    for i in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        node = doc["nodes"][i]
        world = _node_matrix(node)
        assert np.linalg.det(world[:3, :3]) > 0 and "children" not in node, node
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            v = _accessor(doc, binary, prim["attributes"]["POSITION"]).astype(float) @ world[:3, :3].T + world[:3, 3]
            n = _accessor(doc, binary, prim["attributes"]["NORMAL"]).astype(float) @ world[:3, :3].T
            f = _accessor(doc, binary, prim["indices"]).reshape(-1, 3).astype(np.int64)
            out.append((node["name"], doc["materials"][prim["material"]]["name"], v @ TO_RIG.T, n @ TO_RIG.T, f))
    colours = {m["name"]: [round(float(c) ** (1 / 2.2), 4) for c in m["pbrMetallicRoughness"]["baseColorFactor"][:3]]
               for m in doc["materials"]}
    return out, colours


def standing(name="rigid_stand"):
    """The rigid standing figure as arrays: positions, normals (rig coordinates, not dropped
    to the ground), triangles, each vertex's bone and colour slot; and the colours."""
    rep = rig.build(name, rig.pose(), OUT / "engine", rigid=True)
    assert rep["ok"] and rep["watertight"] and not rep["notes"], rep
    parts, colours = read_parts(rep["glb"])
    P, N, F, B, S, at = [], [], [], [], [], 0
    for name, material, v, n, f in sorted(parts, key=lambda q: q[0]):
        P.append(v + [0, 0, rep["drop"]])
        N.append(n / np.linalg.norm(n, axis=1, keepdims=True))
        F.append(f + at)
        B.append(np.full(len(v), rig.BONES.index(rig.PART_BONE[name])))
        S.append(np.full(len(v), SLOTS.index(material)))
        at += len(v)
    return np.vstack(P), np.vstack(N), np.vstack(F), np.concatenate(B), np.concatenate(S), colours


def write_glb(path, P, N, F, B, S):
    """One mesh, one primitive: POSITION, NORMAL, COLOR_0 (bone / 16, slot / 16, 0, 1), indices."""
    to_gltf = TO_RIG.T
    pos = (P @ to_gltf.T).astype("<f4")
    nor = (N @ to_gltf.T).astype("<f4")
    col = np.stack([B / 16.0, S / 16.0, np.zeros(len(B)), np.ones(len(B))], 1).astype("<f4")
    idx = F.astype("<u4").reshape(-1)
    blob, views, accessors = b"", [], []

    def add(a, comp, typ, target):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target})
        blob += a.tobytes()
        accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": typ})
        return len(accessors) - 1

    attrs = {"POSITION": add(pos, 5126, "VEC3", 34962), "NORMAL": add(nor, 5126, "VEC3", 34962),
             "COLOR_0": add(col, 5126, "VEC4", 34962)}
    accessors[0]["min"], accessors[0]["max"] = pos.min(0).tolist(), pos.max(0).tolist()
    indices = add(idx, 5125, "SCALAR", 34963)
    blob += b"\0" * (-len(blob) % 4)
    doc = {"asset": {"version": "2.0", "generator": "football-sprites tools/export_engine.py"},
           "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": "doll", "mesh": 0}],
           "meshes": [{"name": "doll", "primitives": [{"attributes": attrs, "indices": indices, "material": 0, "mode": 4}]}],
           "materials": [{"name": "doll"}],
           "buffers": [{"byteLength": len(blob)}], "bufferViews": views, "accessors": accessors}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob))
                           + struct.pack("<II", len(text), 0x4E4F534A) + text
                           + struct.pack("<II", len(blob), 0x004E4942) + blob)


# ------------------------------------------------------------------ the ball
BALL_RADIUS = 0.10


def ball_mesh(radius=BALL_RADIUS, cuts=2):
    """A football: twelve dark five-sided panels on white, the seams true arcs. Positions,
    normals, triangles, and each vertex's bone (0) and colour slot (0 white, 1 dark)."""
    g = (1 + 5 ** 0.5) / 2
    V = np.array([(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g),
                  (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)], float)
    V /= np.linalg.norm(V[0])
    near = lambda i: [j for j in range(12) if j != i and np.linalg.norm(V[i] - V[j]) < 1.1]  # noqa: E731
    faces = [(i, j, k) for i in range(12) for j in near(i) for k in near(i) if i < j < k and k in near(j)]
    polys = []                                              # (corner points, slot)
    for i in range(12):                                     # a five-sided panel round every corner
        u = np.cross(V[i], [0.3, 0.5, 0.8])
        w = np.cross(V[i], u)
        ring = sorted(near(i), key=lambda j: np.arctan2(V[j] @ w, V[j] @ u))
        polys.append(([V[i] + (V[j] - V[i]) / 3 for j in ring], 1))
    for i, j, k in faces:                                   # a six-sided one in every face
        polys.append(([V[a] + (V[b] - V[a]) * f for a, b in ((i, j), (j, k), (k, i)) for f in (1 / 3, 2 / 3)], 0))
    tris, slots = [], []
    for pts, slot in polys:
        c = np.mean(pts, axis=0)
        for n in range(len(pts)):
            t = [(c, pts[n], pts[(n + 1) % len(pts)])]
            for _ in range(cuts):
                t = [q for a, b, d in t for ab, bd, da in [((a + b) / 2, (b + d) / 2, (d + a) / 2)]
                     for q in ((a, ab, da), (ab, b, bd), (da, bd, d), (ab, bd, da))]
            tris += t
            slots += [slot] * len(t)
    T = np.array(tris)
    T /= np.linalg.norm(T, axis=2, keepdims=True)           # onto the sphere
    flip = np.einsum("ij,ij->i", np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), T.sum(1)) < 0
    T[flip] = T[flip][:, ::-1]
    N = T.reshape(-1, 3)
    return N * radius, N.copy(), np.arange(len(N)).reshape(-1, 3), np.zeros(len(N), int), np.repeat(slots, 3)


# -------------------------------------------------------------------- posing
def rest_bones():
    return rig.bones(rig.pose())


def transforms(p, rest, drop=0.0):
    """Per bone, in rig.BONES order: (turn from standing, move) with p' = turn @ p + move."""
    now = rig.bones(p, drop)
    out = []
    for b in rig.BONES:
        q = now[b][0] @ rest[b][0].T
        out.append((q, now[b][1] - q @ rest[b][1]))
    return out


def probes(P, B):
    """A few points of each bone's pieces: the furthest in each of PROBE_DIRS directions."""
    i = np.arange(PROBE_DIRS) + 0.5
    phi, th = np.arccos(1 - 2 * i / PROBE_DIRS), np.pi * (1 + 5 ** 0.5) * i
    dirs = np.stack([np.cos(th) * np.sin(phi), np.sin(th) * np.sin(phi), np.cos(phi)], 1)
    out = []
    for b in range(len(rig.BONES)):
        v = P[B == b]
        out.append(np.unique(v[np.argmax(v @ dirs.T, axis=0)].round(5), axis=0))
    return out


def lowest(p, rest, probe):
    """The height of a pose's lowest point, with the root's lift taken off: what to drop it by."""
    T = transforms(p, rest)
    return min(float((pts @ q.T + t)[:, 2].min()) for (q, t), pts in zip(T, probe)) - p["root"]["lift"]


def posed(p, rest, probe, P, N, B):
    """The rigid figure in a pose, resting on the ground: positions and normals, rig coordinates."""
    T = transforms(p, rest, drop=lowest(p, rest, probe))
    Q = np.stack([q for q, _ in T])[B]
    return np.einsum("vij,vj->vi", Q, P) + np.stack([t for _, t in T])[B], np.einsum("vij,vj->vi", Q, N)


# ----------------------------------------------------------------------- lua
def lua(x, ind=0):
    pad = "\t" * (ind + 1)
    if isinstance(x, dict):
        rows = [f"{pad}{k if str(k).isidentifier() else '[' + json.dumps(k) + ']'} = {lua(v, ind + 1)}," for k, v in x.items()]
        return "{\n" + "\n".join(rows) + "\n" + "\t" * ind + "}"
    if isinstance(x, (list, tuple, np.ndarray)):
        x = list(x)
        if all(isinstance(v, (int, float, np.floating, np.integer)) for v in x):
            return "{ " + ", ".join(lua(v) for v in x) + " }"
        return "{\n" + "\n".join(f"{pad}{lua(v, ind + 1)}," for v in x) + "\n" + "\t" * ind + "}"
    if isinstance(x, str):
        return json.dumps(x)
    if isinstance(x, bool):
        return "true" if x else "false"
    if isinstance(x, (int, np.integer)):
        return str(int(x))
    return repr(round(float(x), 10))


def ground_mesh(half=120.0):
    """A flat square at z = 0, half metres each way from the middle: the grass (render/ground.*)."""
    P = np.array([[-half, -half, 0], [half, -half, 0], [half, half, 0], [-half, half, 0]], float)
    N = np.tile([0.0, 0.0, 1.0], (4, 1))
    F = np.array([[0, 1, 2], [0, 2, 3]])
    return P, N, F, np.zeros(4), np.zeros(4)


def write_lua(path, note, table):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(f"-- {note}\n-- Written by tools/export_engine.py. Do not edit: change the model or the poses and run it again.\n"
                          f"return {lua(table)}\n")


def export():
    import sprite as look
    P, N, F, B, S, colours = standing()
    rest, probe = rest_bones(), None
    probe = probes(P, B)
    write_glb(DOLL / "doll.glb", P, N, F, B, S)
    write_glb(DOLL / "ball.glb", *ball_mesh())
    write_glb(DOLL.parent / "render" / "ground.glb", *ground_mesh())
    write_lua(DOLL / "rig_data.lua", "The footballer's body plan (models/player_sculta/rig.py) for playground/doll/rig.lua.", {
        "ROOT": rig.ROOT, "NECK": rig.NECK, "SHOULDER": rig.SHOULDER, "HIP": rig.HIP,
        "UPPER_ARM": rig.UPPER_ARM, "FOREARM": rig.FOREARM, "THIGH": rig.THIGH, "SHIN": rig.SHIN,
        "REST_ABD_LEG": rig.REST_ABD_LEG, "TOE_OUT": rig.TOE_OUT,
        "DEFAULT": rig.DEFAULT, "BONES": rig.BONES, "SLOTS": SLOTS,
        "colours": {s: colours[s] for s in SLOTS},
        # the look of tools/sprite.py: the light is fixed to the camera (x right, y up, z to the viewer)
        "look": {"light": list(look.LIGHT), "band": look.BAND, "shade": look.SHADE.tolist()},
        "ball": {"radius": BALL_RADIUS, "colours": [[0.95, 0.95, 0.95], [0.16, 0.14, 0.16]]},
        "probes": {b: [list(map(float, q)) for q in pts] for b, pts in zip(rig.BONES, probe)},
    })
    order = [n for _, names in poses.SHEET for n in names]
    write_lua(DOLL / "poses.lua", "The footballer's poses (models/player_sculta/poses.py). Angles in degrees.", {
        "VIEW_YAW": poses.VIEW_YAW, "VIEW_PITCH": poses.VIEW_PITCH, "ORDER": order,
        "RUN": [f"run_{i + 1}" for i in range(8)], "LYING": {n: True for n in sorted(poses.LYING)},
        "POSES": {n: poses.POSES[n] for n in order},
    })
    fixtures = {}
    for name in order:
        p = poses.POSES[name]
        now = rig.bones(p)
        fixtures[name] = {"lowest": lowest(p, rest, probe),
                          "bones": {b: {"R": now[b][0].reshape(-1), "at": now[b][1]} for b in rig.BONES}}
    write_lua(ROOT / "test/rig_fixtures.lua", "Where rig.py puts every bone in every pose, not dropped to the ground.", fixtures)
    print(f"{DOLL / 'doll.glb'}: {len(P)} vertices, {len(F)} triangles, {sum(len(q) for q in probe)} probes")
    for plan in rig.PLANS:
        if plan != "ours":
            rig.use(plan)
            p2, n2, f2, b2, s2, _ = standing(f"rigid_stand_{plan}")
            write_glb(DOLL / f"doll_{plan}.glb", p2, n2, f2, b2, s2)
            write_lua(DOLL / f"body_{plan}.lua", f"The body plan \"{plan}\" (models/player_sculta/rig.py PLANS): what of rig_data.lua is different for it.", {
                "NECK": rig.NECK, "SHOULDER": rig.SHOULDER,
                "probes": {b: [list(map(float, q)) for q in pts] for b, pts in zip(rig.BONES, probes(p2, b2))},
            })
            print(f"{DOLL / f'doll_{plan}.glb'}: {len(p2)} vertices, {len(f2)} triangles")
            rig.use("ours")
    return P, N, F, B, S, colours, rest, probe


# --------------------------------------------------------------------- check
def check(P, N, F, B, S, colours, rest, probe):
    from PIL import Image, ImageDraw
    from glb import load_glb
    from meshcraft import Mesh
    from meshcraft.render import _font
    from sprite import sprite

    px, th = 300, 400
    grass = (90, 160, 63)
    face_col = np.array([colours[s] for s in SLOTS])[S[F[:, 0]]]
    to_gltf = TO_RIG.T
    rows, worst = [], (1.0, "")
    for name in [n for _, names in poses.SHEET for n in names]:
        p = poses.POSES[name]
        glb = OUT / "poses" / f"{name}.glb"
        if not glb.exists():
            rig.build(name, p, OUT / "poses")
        ref = load_glb(glb)
        v, _ = posed(p, rest, probe, P, N, B)
        ours = Mesh(v @ to_gltf.T, F, face_col)
        lo, hi = ref.bounds()
        w = 460 if name in poses.LYING else 300
        c = (lo + hi) / 2
        c[1] = 0.5 if name not in poses.LYING else c[1]
        a, b = (sprite(m, poses.VIEW_YAW, poses.VIEW_PITCH, (w, th), center=c, px_per_m=px) for m in (ref, ours))
        ma, mb = (np.asarray(im)[..., 3] > 127 for im in (a, b))
        iou = (ma & mb).sum() / (ma | mb).sum()
        low_ref, low_ours = lo[1], float((v[:, 2]).min())
        worst = min(worst, (iou, name))
        print(f"{name:14s} overlap {iou:.3f}   lowest point: Sculta {low_ref:+.4f}  rigid {low_ours:+.4f}")
        tile = Image.new("RGB", (w * 2, th), grass)
        tile.paste(a, (0, 0), a)
        tile.paste(b, (w, 0), b)
        ImageDraw.Draw(tile).text((8, 6), f"{name}   {iou:.3f}", fill=(245, 245, 235), font=_font(15))
        rows.append(tile)
    cols = 3
    W = max(sum(t.width for t in rows[i:i + cols]) for i in range(0, len(rows), cols))
    sheet = Image.new("RGB", (W, th * ((len(rows) + cols - 1) // cols)), grass)
    for i, t in enumerate(rows):
        sheet.paste(t, (sum(q.width for q in rows[i - i % cols:i]), th * (i // cols)))
    sheet.save(OUT / "rigid_vs_sculta.png")
    print(f"worst overlap {worst[0]:.3f} ({worst[1]})  ->  {OUT / 'rigid_vs_sculta.png'}   (left: Sculta's own build, right: rigid pieces)")


if __name__ == "__main__":
    data = export()
    if "--check" in sys.argv:
        check(*data)
