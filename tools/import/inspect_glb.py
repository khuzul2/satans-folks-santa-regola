#!/usr/bin/env python3
"""inspect_glb.py - list materials, triangles and bounds of library glb files (stdlib only).

Usage: python tools/import/inspect_glb.py <pack-dir> [--json out.json]
Prints per pack: material name -> number of pieces using it, and writes a per-piece table when --json is given.
"""
from __future__ import annotations

import json
import struct
import sys
from collections import Counter
from pathlib import Path


def load_glb(path: Path) -> dict:
    data = path.read_bytes()
    magic, _ver, _length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise ValueError(f"not a glb: {path}")
    off = 12
    while off < len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        if ctype == 0x4E4F534A:
            return json.loads(data[off + 8: off + 8 + clen])
        off += 8 + clen + (0)
    raise ValueError("no JSON chunk")


def mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def node_matrix(n: dict):
    if "matrix" in n:
        m = n["matrix"]
        return [[m[c * 4 + r] for c in range(4)] for r in range(4)]
    t = n.get("translation", [0, 0, 0])
    q = n.get("rotation", [0, 0, 0, 1])
    s = n.get("scale", [1, 1, 1])
    x, y, z, w = q
    r = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
         [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    return [[r[0][0] * s[0], r[0][1] * s[1], r[0][2] * s[2], t[0]],
            [r[1][0] * s[0], r[1][1] * s[1], r[1][2] * s[2], t[1]],
            [r[2][0] * s[0], r[2][1] * s[1], r[2][2] * s[2], t[2]],
            [0, 0, 0, 1]]


def inspect(path: Path) -> dict:
    g = load_glb(path)
    acc = g.get("accessors", [])
    meshes = g.get("meshes", [])
    mats = [m.get("name", f"mat{i}") for i, m in enumerate(g.get("materials", []))]
    tris = 0
    used: set[str] = set()
    prims = 0
    lo = [1e9] * 3
    hi = [-1e9] * 3
    nodes = g.get("nodes", [])
    scene = g.get("scenes", [{}])[g.get("scene", 0)]

    def walk(ni: int, parent):
        nonlocal tris, prims
        n = nodes[ni]
        m = mat_mul(parent, node_matrix(n))
        if "mesh" in n:
            for p in meshes[n["mesh"]]["primitives"]:
                prims += 1
                idx = p.get("indices")
                pos = acc[p["attributes"]["POSITION"]]
                tris += (acc[idx]["count"] if idx is not None else pos["count"]) // 3
                if "material" in p:
                    used.add(mats[p["material"]])
                if "min" in pos and "max" in pos:
                    for cx in (pos["min"][0], pos["max"][0]):
                        for cy in (pos["min"][1], pos["max"][1]):
                            for cz in (pos["min"][2], pos["max"][2]):
                                v = [sum(m[i][k] * c for k, c in enumerate((cx, cy, cz))) + m[i][3] for i in range(3)]
                                for i in range(3):
                                    lo[i] = min(lo[i], v[i])
                                    hi[i] = max(hi[i], v[i])
        for c in n.get("children", []):
            walk(c, m)

    ident = [[1 if i == j else 0 for j in range(4)] for i in range(4)]
    for r in scene.get("nodes", []):
        walk(r, ident)
    return {"triangles": tris, "primitives": prims, "materials": sorted(used), "images": len(g.get("images", [])),
            "bounds_min": [round(v, 4) for v in lo], "bounds_max": [round(v, 4) for v in hi],
            "skinned": bool(g.get("skins"))}


def main() -> None:
    root = Path(sys.argv[1])
    out = {}
    counts: Counter = Counter()
    for p in sorted(root.rglob("*.glb")):
        info = inspect(p)
        out[p.name] = info
        for m in info["materials"]:
            counts[m] += 1
    for m, c in counts.most_common():
        print(f"{c:4d}  {m}")
    print(len(out), "files")
    if "--json" in sys.argv:
        Path(sys.argv[sys.argv.index("--json") + 1]).write_text(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
