"""Last stage: marks the cloth that can be dyed in COLOR_0 of the finished models: r = tunic (film_skin's cloth_a), g = cape (cloth_b).

`python3 tint.py`, after export.py; needs /tmp/film/b_id.npy (bake.py). Running it again changes nothing.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "people"))
from packed import loose  # noqa: E402

STEM = Path(__file__).resolve().parents[3] / "assets/forged/characters/en_villager_film/en_villager_film"
TUNIC, CAPE = 7, 3                                        # bake.py's KEY


def tint(path: Path, idm: np.ndarray) -> None:
    raw = loose(path.read_bytes())
    n = struct.unpack("<I", raw[12:16])[0]
    j, blob = json.loads(raw[20:20 + n]), raw[28 + n:]
    done = 0
    for m in j["meshes"]:
        for prim in m["primitives"]:
            at = prim["attributes"]
            if "COLOR_0" in at:
                continue

            def read(i: int, kind: str, width: int) -> np.ndarray:
                a = j["accessors"][i]
                v = j["bufferViews"][a["bufferView"]]
                start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
                return np.frombuffer(blob, kind, a["count"] * width, start).reshape(-1, width)

            uv = read(at["TEXCOORD_0"], "<f4", 2)
            wide = j["accessors"][prim["indices"]]["componentType"] == 5125
            tri = read(prim["indices"], "<u4" if wide else "<u2", 1).reshape(-1, 3).astype(int)
            S = idm.shape[0]
            px = np.clip((uv[tri].mean(1) * S).astype(int), 0, S - 1)
            part = np.rint(np.asarray(idm[S - 1 - px[:, 1], px[:, 0], 0], np.float32) * 16).astype(int)
            col = np.zeros((len(uv), 4), "u1")
            col[:, 3] = 255
            for k, want in enumerate((TUNIC, CAPE)):
                col[tri[part == want].ravel(), k] = 255
            blob += b"\0" * (-len(blob) % 4)
            j["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": col.nbytes, "byteStride": 4, "target": 34962})
            j["accessors"].append({"bufferView": len(j["bufferViews"]) - 1, "componentType": 5121, "normalized": True,
                                   "count": len(uv), "type": "VEC4"})
            at["COLOR_0"] = len(j["accessors"]) - 1
            blob += col.tobytes()
            done += 1
            print(f"{path.name}: {len(uv)} vertices, tunic {(col[:, 0] > 0).mean():.0%}, cape {(col[:, 1] > 0).mean():.0%}")
    if not done:
        return
    blob += b"\0" * (-len(blob) % 4)
    j["buffers"][0]["byteLength"] = len(blob)
    head = json.dumps(j, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob)) + struct.pack("<I4s", len(head), b"JSON") + head
                     + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


if __name__ == "__main__":
    ids = np.load("/tmp/film/b_id.npy", mmap_mode="r")
    for end in (".glb", "_light.glb"):
        tint(Path(str(STEM) + end), ids)
