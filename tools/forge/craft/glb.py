"""Writes a plain .glb of named nodes from arrays, the same bytes every time (no Blender between)."""
import json
import struct
from pathlib import Path

import numpy as np

KIND = {np.dtype(np.float32): 5126, np.dtype(np.uint16): 5123, np.dtype(np.uint32): 5125}
SHAPE = {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4"}


class Glb:
    def __init__(self, name: str) -> None:
        self.data = bytearray()
        self.doc = {"asset": {"version": "2.0", "generator": "tools/forge/craft"}, "scene": 0, "scenes": [{"name": name, "nodes": []}], "nodes": [], "meshes": [], "materials": [],
                    "accessors": [], "bufferViews": [], "buffers": []}
        self.at = {}
        self.box, self.count = {}, {}

    def put(self, a: np.ndarray, target: int, box: bool = False, share: bool = False) -> int:
        self.data += b"\0" * (-len(self.data) % 4)
        self.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(self.data), "byteLength": a.nbytes, "target": target})
        self.data += a.tobytes()
        acc = {"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": KIND[a.dtype], "count": len(a), "type": SHAPE[a.shape[1] if a.ndim > 1 else 1]}
        if share:
            acc["normalized"] = True
        if box:
            acc |= {"min": a.min(0).tolist(), "max": a.max(0).tolist()}
        self.doc["accessors"].append(acc)
        return len(self.doc["accessors"]) - 1

    def node(self, name: str, at=(0, 0, 0), basis=None, parent: str = None, mesh: int = None) -> None:
        """`basis`: columns x, y, z in the parent's frame."""
        m = np.eye(4)
        m[:3, :3] = np.eye(3) if basis is None else np.asarray(basis, float)
        m[:3, 3] = at
        n = {"name": name}
        if basis is not None:
            n["matrix"] = np.round(m.T.reshape(-1), 7).tolist()
        elif np.any(np.asarray(at, float) != 0):
            n["translation"] = np.round(np.asarray(at, float), 7).tolist()
        if mesh is not None:
            n["mesh"] = mesh
        self.doc["nodes"].append(n)
        k = len(self.doc["nodes"]) - 1
        self.at[name] = k, m if parent is None else self.at[parent][1] @ m
        if parent is None:
            self.doc["scenes"][0]["nodes"].append(k)
        else:
            self.doc["nodes"][self.at[parent][0]].setdefault("children", []).append(k)

    def slot(self, name: str) -> int:
        names = [m["name"] for m in self.doc["materials"]]
        if name not in names:
            self.doc["materials"].append({"name": name, "pbrMetallicRoughness": {"baseColorFactor": [0.4, 0.36, 0.3, 1], "metallicFactor": 0, "roughnessFactor": 0.9}})
            names.append(name)
        return names.index(name)

    def mesh(self, name: str, surfaces: list, **where) -> None:
        """`surfaces`: dicts of v, n, uv, f, material and, where they have them, t (4) and colour (shares, 4)."""
        prims, n = [], 0
        for s in surfaces:
            v = np.asarray(s["v"], np.float32)
            att = {"POSITION": self.put(v, 34962, True), "NORMAL": self.put(np.asarray(s["n"], np.float32), 34962)}
            if "t" in s:
                att["TANGENT"] = self.put(np.asarray(s["t"], np.float32), 34962)
            att["TEXCOORD_0"] = self.put(np.asarray(s["uv"], np.float32), 34962)
            if "colour" in s:
                c = np.asarray(s["colour"], float)
                if c.shape[1] == 3:
                    c = np.concatenate([c, np.ones((len(c), 1))], 1)
                att["COLOR_0"] = self.put((c.clip(0, 1) * 65535 + 0.5).astype(np.uint16), 34962, share=True)
            f = np.asarray(s["f"]).reshape(-1)
            prims.append({"attributes": att, "indices": self.put(f.astype(np.uint16 if len(v) < 65535 else np.uint32), 34963), "material": self.slot(s["material"])})
            n += len(f) // 3
        self.doc["meshes"].append({"name": name, "primitives": prims})
        self.node(name, mesh=len(self.doc["meshes"]) - 1, **where)
        m = self.at[name][1]
        p = np.concatenate([np.asarray(s["v"], float) for s in surfaces]) @ m[:3, :3].T + m[:3, 3]
        self.box[name], self.count[name] = (p.min(0), p.max(0)), n

    def save(self, path: Path) -> int:
        self.data += b"\0" * (-len(self.data) % 4)
        self.doc["buffers"] = [{"byteLength": len(self.data)}]
        text = json.dumps(self.doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        path.write_bytes(struct.pack("<4sIIII", b"glTF", 2, 28 + len(text) + len(self.data), len(text), 0x4E4F534A) + text + struct.pack("<II", len(self.data), 0x004E4942) + bytes(self.data))
        return path.stat().st_size


def tangents(v, n, uv, f) -> np.ndarray:
    """(x, y, z, handedness) by vertex, for a normal map whose green looks up the sheet."""
    v, n, uv, f = np.asarray(v, float), np.asarray(n, float), np.asarray(uv, float), np.asarray(f)
    e, g = v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]
    a, b = uv[f[:, 1]] - uv[f[:, 0]], uv[f[:, 2]] - uv[f[:, 0]]
    d = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]
    s = np.where(d < 0, -1.0, 1.0)[:, None]
    T, B = (e * b[:, 1:] - g * a[:, 1:]) * s, (g * a[:, :1] - e * b[:, :1]) * s
    t, bt = np.zeros_like(v), np.zeros_like(v)
    for k in range(3):
        np.add.at(t, f[:, k], T)
        np.add.at(bt, f[:, k], B)
    t -= n * (t * n).sum(1)[:, None]
    ln = np.linalg.norm(t, axis=1)
    t[ln < 1e-14] = np.cross(n[ln < 1e-14], (0.3, 0.8, 0.5))
    t /= np.maximum(np.linalg.norm(t, axis=1), 1e-14)[:, None]
    w = np.where((np.cross(n, t) * bt).sum(1) < 0, -1.0, 1.0)
    return np.concatenate([t, w[:, None]], 1)
