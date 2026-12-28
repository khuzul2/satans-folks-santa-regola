"""Changes vertex data in a finished .glb in place: nothing is imported or exported again, so vertex order, UVs and the other data stay byte for byte.
Used by reweight_gown.py and stiffen_gear.py.
"""
from __future__ import annotations

import json
import struct
from pathlib import Path

import numpy as np

from people.packed import loose, pack

TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path: Path) -> None:
        stored = path.read_bytes()
        raw = loose(stored)
        self.packed = raw != stored
        size = struct.unpack_from("<I", raw, 12)[0]
        self.head = raw[:20 + size]
        self.doc = json.loads(raw[20:20 + size])
        self.data = bytearray(raw[20 + size:])      # with its own 8 byte chunk header

    def view(self, accessor: int) -> np.ndarray:
        a = self.doc["accessors"][accessor]
        b = self.doc["bufferViews"][a["bufferView"]]
        n = WIDTH[a["type"]]
        if b.get("byteStride", 0) not in (0, n * TYPES[a["componentType"]]().itemsize):
            raise RuntimeError("interleaved vertex data")
        return np.frombuffer(self.data, TYPES[a["componentType"]], a["count"] * n, 8 + b.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)

    def save(self, path: Path) -> None:
        text = json.dumps(self.doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        raw = self.head[:8] + struct.pack("<III", 20 + len(text) + len(self.data), len(text), 0x4E4F534A) + text + bytes(self.data)
        path.write_bytes(pack(raw) if self.packed else raw)
