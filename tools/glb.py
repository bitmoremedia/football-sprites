"""Load a model for the compare/sprite tools: a meshcraft model file or any GLB.

`load_model("x.py")` builds a meshcraft model; `load_model("x.glb")` reads a
GLB from any engine (Sculta here) into the same Mesh type, so both approaches
go through the same camera, renderer and silhouette measurement.

The GLB reader covers what model exporters write: node hierarchy with
matrix/TRS, indexed or plain triangles, one flat colour per primitive from the
material's baseColorFactor (linear, converted to sRGB) or COLOR_0.
"""
import json
import struct
from pathlib import Path

import numpy as np

from meshcraft import Mesh

_DTYPE = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
_NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def _accessor(doc, binary, i):
    acc = doc["accessors"][i]
    view = doc["bufferViews"][acc["bufferView"]]
    dt, n = np.dtype(_DTYPE[acc["componentType"]]), _NCOMP[acc["type"]]
    off = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride") or dt.itemsize * n
    rows = np.ndarray((acc["count"], n), dt, binary, off, (stride, dt.itemsize))
    return np.array(rows)


def _node_matrix(node):
    if "matrix" in node:
        return np.array(node["matrix"], float).reshape(4, 4).T
    m = np.eye(4)
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    m[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                 [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                 [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    m[:3, :3] *= np.array(node.get("scale", (1, 1, 1)), float)
    m[:3, 3] = node.get("translation", (0, 0, 0))
    return m


def load_glb(path) -> Mesh:
    raw = Path(path).read_bytes()
    n_json, _ = struct.unpack_from("<II", raw, 12)
    doc = json.loads(raw[20:20 + n_json])
    binary = raw[20 + n_json + 8:]
    parts = []

    def walk(i, parent):
        node = doc["nodes"][i]
        world = parent @ _node_matrix(node)
        if "mesh" in node:
            mesh = doc["meshes"][node["mesh"]]
            for prim in mesh["primitives"]:
                v = _accessor(doc, binary, prim["attributes"]["POSITION"]).astype(float)
                v = v @ world[:3, :3].T + world[:3, 3]
                f = (_accessor(doc, binary, prim["indices"]).reshape(-1, 3) if "indices" in prim
                     else np.arange(len(v)).reshape(-1, 3))
                if np.linalg.det(world[:3, :3]) < 0:
                    f = f[:, ::-1]
                if "COLOR_0" in prim["attributes"]:
                    c = _accessor(doc, binary, prim["attributes"]["COLOR_0"])[:, :3].astype(float)
                    col = (np.clip(c[f].mean(1), 0, 1)) ** (1 / 2.2)
                else:
                    mat = doc.get("materials", [{}])[prim.get("material", 0)] if "material" in prim else {}
                    base = mat.get("pbrMetallicRoughness", {}).get("baseColorFactor", (0.8, 0.8, 0.8, 1))
                    col = np.clip(np.array(base[:3], float), 0, 1) ** (1 / 2.2)
                parts.append(Mesh(v, f, col).named(node.get("name") or mesh.get("name", "part")))
        for child in node.get("children", ()):
            walk(child, world)

    for root in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        walk(root, np.eye(4))
    return Mesh.join(parts)


def load_model(path) -> Mesh:
    path = Path(path)
    if path.suffix.lower() == ".glb":
        return load_glb(path)
    from meshcraft.__main__ import load
    return load(path).build()


def out_dir(path) -> Path:
    """Where a tool writes: next to a GLB, or in out/ next to a model file."""
    path = Path(path)
    return path.parent if path.suffix.lower() == ".glb" else path.parent / "out"
