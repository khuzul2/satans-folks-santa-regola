"""The last step, for recipes with "eyes": {"odd": true}: marks the left eyeball in COLOR_0's blue, in both .glb of <id>, so that film_skin can
give each eye an iris of its own (`GazeTuning.light_eyes`). Red and green there are the cloth's dyes; nothing else in the files changes, and a
second run changes nothing.

`python3 odd_eyes.py <id> [...]`
"""
import json
import struct
import sys

import numpy as np

from neck import ASSETS
from strips import EYE

KIND = {5121: "u1", 5123: "<u2", 5126: "<f4"}
WIDE = {"VEC2": 2, "VEC3": 3, "VEC4": 4}


def view(j: dict, body: np.ndarray, at: int) -> np.ndarray:
    """The accessor's values, writable, whatever stands between them."""
    a = j["accessors"][at]
    v = j["bufferViews"][a["bufferView"]]
    kind = np.dtype(KIND[a["componentType"]])
    step = v.get("byteStride", kind.itemsize * WIDE[a["type"]])
    return np.ndarray((a["count"], WIDE[a["type"]]), kind, body, v.get("byteOffset", 0) + a.get("byteOffset", 0), (step, kind.itemsize))


def mark(path) -> int:
    raw = bytearray(path.read_bytes())
    long = struct.unpack_from("<I", raw, 12)[0]
    j = json.loads(raw[20:20 + long])
    body = np.frombuffer(raw, "u1", offset=28 + long)
    marked = 0
    for mesh in j["meshes"]:
        for part in mesh["primitives"]:
            has = part["attributes"]
            colour = view(j, body, has["COLOR_0"])
            uv, x = view(j, body, has["TEXCOORD_0"]), view(j, body, has["POSITION"])[:, 0]
            left = (np.hypot(uv[:, 0] - EYE[0], 1 - uv[:, 1] - EYE[1]) < EYE[2] * 1.01) & (x > 0)
            colour[left, 2] = 255 if colour.dtype == np.uint8 else 1
            marked += int(left.sum())
    if not marked:
        raise SystemExit(f"{path.name}: no left eye")
    path.write_bytes(raw)
    return marked


for pid in sys.argv[1:]:
    for name in (f"{pid}.glb", f"{pid}_light.glb"):
        print(name, "left eye marked at", mark(ASSETS / pid / name), "points")
