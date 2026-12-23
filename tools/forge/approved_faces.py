"""Measures the approved face and the hands of every person from the forged models and writes tests/unit/forge/approved_faces.json, which the test
test_faces.gd holds every later forge to (VIS-22). Run it only after the owner approved a changed face:
  python -I tools/forge/approved_faces.py
Per body: triangles of the bare head, its foremost point near the middle (the tip of the nose, or the brow of a bowed head), the centres of the eyeballs,
triangles of each hand and how far its fingertips reach from the middle (left, right; metres, model space, Y up)."""
import json
import struct
from array import array
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
BODIES = ROOT / "assets" / "forged" / "characters"
OUT = ROOT / "tests" / "unit" / "forge" / "approved_faces.json"
HEAD_SEGMENT = 1
HAND_SEGMENTS = (5, 8)
STRIP_V = 0.21            # in the glb the strip with the extras (hair, hats, eyeballs) lies above this v, the skin below
NOSE_X = 0.02
BALL_VERTS = 42           # an eyeball is a loose piece of this many vertices on a sphere (as in test_faces.gd)
FIT_M = 0.0015
KINDS = {5126: ("f", 1.0), 5123: ("H", 65535.0), 5125: ("I", 1.0)}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}


def accessor(doc: dict, blob: bytes, i: int) -> list[tuple]:
    a = doc["accessors"][i]
    view = doc["bufferViews"][a["bufferView"]]
    code, top = KINDS[a["componentType"]]
    w = WIDTH[a["type"]]
    at = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    size = struct.calcsize(code) * w
    step = view.get("byteStride", size)
    raw = array(code, b"".join(blob[at + k * step:at + k * step + size] for k in range(a["count"])))
    k = 1.0 / top if a.get("normalized") else 1
    return [tuple(v * k for v in raw[j:j + w]) for j in range(0, len(raw), w)]


def eyeballs(pos: list[tuple], idx: list[int]) -> list[list[float]]:
    root = list(range(len(pos)))

    def find(v: int) -> int:
        while root[v] != v:
            v = root[v]
        return v

    for t in range(0, len(idx), 3):
        a, b, c = sorted(find(v) for v in idx[t:t + 3])
        root[b] = root[c] = a
    pieces: dict[int, list[int]] = {}
    for v in range(len(pos)):
        pieces.setdefault(find(v), []).append(v)
    out = []
    for piece in pieces.values():
        if len(piece) != BALL_VERTS:
            continue
        p = np.array([pos[v] for v in piece])
        fit = np.linalg.lstsq(np.c_[2.0 * p, np.ones(len(p))], (p ** 2).sum(1), rcond=None)[0]
        r = float(np.sqrt(max(0.0, fit[3] + fit[:3] @ fit[:3])))
        if 0.008 < r < 0.03 and np.abs(np.linalg.norm(p - fit[:3], axis=1) - r).max() < FIT_M:
            out.append([round(float(c), 4) for c in fit[:3]])
    return sorted(out)


def measure(glb: Path) -> dict:
    data = glb.read_bytes()
    n = struct.unpack("<I", data[12:16])[0]
    doc, blob = json.loads(data[20:20 + n]), data[28 + n:]
    prim = doc["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    pos, uv, uv2 = (accessor(doc, blob, at[k]) for k in ("POSITION", "TEXCOORD_0", "TEXCOORD_1"))
    idx = [int(v[0]) for v in accessor(doc, blob, prim["indices"])]
    count, nose = 0, (0.0, 0.0, -9.0)
    hands, reach = [0, 0], [0.0, 0.0]
    for t in range(0, len(idx), 3):
        tri = idx[t:t + 3]
        seg = int(uv2[tri[0]][0] * 16.0)
        if sum(uv[v][1] for v in tri) / 3.0 <= STRIP_V:
            continue
        if seg in HAND_SEGMENTS and min(uv2[v][1] for v in tri) < 1.0:     # 1.0 and more: the wound of a cut
            side = HAND_SEGMENTS.index(seg)
            hands[side] += 1
            reach[side] = max([reach[side]] + [abs(pos[v][0]) for v in tri])
        if seg == HEAD_SEGMENT:
            count += 1
            nose = max([nose] + [pos[v] for v in tri if abs(pos[v][0]) < NOSE_X], key=lambda p: p[2])
    return {"head_triangles": count, "nose": [round(c, 4) for c in nose], "eyes": eyeballs(pos, idx),
            "hand_triangles": hands, "fingertips": [round(r, 4) for r in reach]}


def main() -> None:
    out = {d.name: measure(d / (d.name + ".glb")) for d in sorted(BODIES.glob("en_*")) if (d / (d.name + ".glb")).exists()}
    rows = ",\n".join(f'  "{k}": {json.dumps(v)}' for k, v in out.items())
    OUT.write_text("{\n" + rows + "\n}\n", encoding="utf-8", newline="\n")
    print(f"[faces] {len(out)} bodies")


if __name__ == "__main__":
    main()
