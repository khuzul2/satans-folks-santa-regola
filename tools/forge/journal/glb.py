"""Writes a skinned .glb with one blend shape from plain arrays, the same bytes every time (no Blender between). Bones carry no turn at rest."""
import json
import struct
from pathlib import Path

import numpy as np

KIND = {np.dtype(np.float32): 5126, np.dtype(np.uint16): 5123, np.dtype(np.uint8): 5121}
SHAPE = {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4", 16: "MAT4"}


class Writer:
    def __init__(self, name: str) -> None:
        self.data = bytearray()
        self.doc = {"asset": {"version": "2.0", "generator": "tools/forge/journal"}, "scene": 0, "scenes": [{"name": name, "nodes": [0]}], "nodes": [{"name": name, "children": []}],
                    "meshes": [], "materials": [], "accessors": [], "bufferViews": [], "buffers": []}

    def put(self, a: np.ndarray, target: int = 0, box: bool = False) -> int:
        self.data += b"\0" * (-len(self.data) % 4)
        view = {"buffer": 0, "byteOffset": len(self.data), "byteLength": a.nbytes}
        if target:
            view["target"] = target
        self.data += a.tobytes()
        self.doc["bufferViews"].append(view)
        n = a.shape[1] if a.ndim > 1 else 1
        acc = {"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": KIND[a.dtype], "count": len(a), "type": SHAPE[n]}
        if box:
            acc |= {"min": a.min(0).tolist(), "max": a.max(0).tolist()}
        self.doc["accessors"].append(acc)
        return len(self.doc["accessors"]) - 1

    def material(self, name: str) -> int:
        names = [m["name"] for m in self.doc["materials"]]
        if name not in names:
            self.doc["materials"].append({"name": name, "pbrMetallicRoughness": {"baseColorFactor": [0.5, 0.42, 0.3, 1], "metallicFactor": 0, "roughnessFactor": 0.9}})
            names.append(name)
        return names.index(name)

    def skeleton(self, bones: list, parent, at: dict) -> None:
        """Every bone a node; `at`: where it turns, in the book's frame."""
        first = len(self.doc["nodes"])
        for b in bones:
            up = parent(b)
            p = np.asarray(at[b]) - (np.asarray(at[up]) if up else 0)
            self.doc["nodes"].append({"name": b, "translation": np.round(p, 7).tolist()})
        for i, b in enumerate(bones):
            up = parent(b)
            self.doc["nodes"][first + bones.index(up) if up else 0].setdefault("children", []).append(first + i)
        inverse = np.tile(np.eye(4, dtype=np.float32), (len(bones), 1, 1))
        for i, b in enumerate(bones):
            inverse[i, 3, :3] = -np.asarray(at[b])                     # columns first
        self.doc["skins"] = [{"name": "bones", "joints": list(range(first, first + len(bones))), "skeleton": first, "inverseBindMatrices": self.put(inverse.reshape(-1, 16))}]

    def mesh(self, name: str, surfaces: list) -> None:
        """`surfaces`: dicts of v, n, t (4), uv, joints, weights, f and, if it has them, colour, shape (moves of places) and shape_n."""
        prims = []
        for s in surfaces:
            att = {"POSITION": self.put(s["v"].astype(np.float32), 34962, True), "NORMAL": self.put(s["n"].astype(np.float32), 34962), "TANGENT": self.put(s["t"].astype(np.float32), 34962),
                   "TEXCOORD_0": self.put(s["uv"].astype(np.float32), 34962), "JOINTS_0": self.put(s["joints"].astype(np.uint8), 34962), "WEIGHTS_0": self.put(s["weights"].astype(np.float32), 34962)}
            if "colour" in s:
                att["COLOR_0"] = self.put(s["colour"].astype(np.float32), 34962)
            prim = {"attributes": att, "indices": self.put(s["f"].reshape(-1).astype(np.uint16), 34963), "material": self.material(s["material"])}
            if "shape" in s:
                prim["targets"] = [{"POSITION": self.put(s["shape"].astype(np.float32), 34962, True), "NORMAL": self.put(s["shape_n"].astype(np.float32), 34962)}]
            prims.append(prim)
        m = {"name": name, "primitives": prims}
        if "targets" in prims[0]:
            m |= {"weights": [0.0], "extras": {"targetNames": ["shut"]}}
        self.doc["meshes"].append(m)
        self.doc["nodes"].append({"name": name, "mesh": len(self.doc["meshes"]) - 1, "skin": 0})
        self.doc["nodes"][0]["children"].append(len(self.doc["nodes"]) - 1)

    def save(self, path: Path) -> int:
        self.data += b"\0" * (-len(self.data) % 4)
        self.doc["buffers"] = [{"byteLength": len(self.data)}]
        text = json.dumps(self.doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        raw = struct.pack("<4sIIII", b"glTF", 2, 28 + len(text) + len(self.data), len(text), 0x4E4F534A) + text + struct.pack("<II", len(self.data), 0x004E4942) + bytes(self.data)
        path.write_bytes(raw)
        return len(raw)
