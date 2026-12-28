"""What a hide lies on, read from the game's own files: the triangles of a dressing scene, of a kit's .glb, and plain boxes.
Godot's axes, metres."""
from __future__ import annotations

import base64
import json
import re
import struct
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]


def of_scene(path: str) -> np.ndarray:
    """Triangles (n, 3, 3) of the meshes saved inside a .tscn (without index: three corners a triangle)."""
    out = []
    text = (ROOT / path).read_text(encoding="utf-8")
    for m in re.finditer(r'"vertex_count": (\d+),\s*"vertex_data": PackedByteArray\("([^"]*)"\)', text):
        n = int(m[1])
        out.append(np.frombuffer(base64.b64decode(m[2]), np.float32, n * 3).reshape(-1, 3, 3))
    if not out:
        raise SystemExit(f"{path}: no mesh found")
    return np.concatenate(out).astype(np.float64)


def of_glb(path: str) -> np.ndarray:
    raw = (ROOT / path).read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    j, blob = json.loads(raw[20:20 + size]), raw[28 + size:]

    def read(i: int) -> np.ndarray:
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        kind = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}[a["componentType"]]
        wide = {"VEC3": 3, "SCALAR": 1}[a["type"]]
        at, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0)
        if step and step != wide * np.dtype(kind).itemsize:
            return np.stack([np.frombuffer(blob, kind, wide, at + k * step) for k in range(a["count"])])
        return np.frombuffer(blob, kind, a["count"] * wide, at).reshape(-1, wide)
    out = []
    for mesh in j["meshes"]:
        for p in mesh["primitives"]:
            out.append(read(p["attributes"]["POSITION"])[read(p["indices"]).ravel()].reshape(-1, 3, 3))
    return np.concatenate(out).astype(np.float64)


def box(middle, size) -> np.ndarray:
    c = np.array([[x, y, z] for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)]) * size + middle
    quads = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return np.array([[c[q[a]] for a in t] for q in quads for t in ((0, 1, 2), (0, 2, 3))])
