"""The mare's hay: wisps thrown down in a loose, low heap and trodden at the edge, every blade a thin bent ridge of its own.

`python3 tools/forge/hoofed/hay.py` writes assets/forged/props/village/hay_wisps.glb (metres, origin on the ground below its middle), then
import; it takes the straw's place in the props' shared picture and that material."""
from __future__ import annotations

import json
import struct
from pathlib import Path

import numpy as np

import glb

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets/forged/props/village/hay_wisps.glb"
STRAW = ((.878, .922), (.177, .232))                      # the straw in the props' picture, u and v
WISPS, BLADES, STRAY = 74, 15, 150
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def heap(x, y, lumps) -> np.ndarray:
    """Height of the heap's body at a place."""
    h = .15 * np.exp(-((x / .30) ** 2 + (y / .24) ** 2))
    for a, b, r, up in lumps:
        h = h + up * np.exp(-((x - a) ** 2 + (y - b) ** 2) / r ** 2)
    return h


def blades(seed: int = 5) -> dict:
    rng = np.random.default_rng(seed)
    lumps = [(rng.normal(0, .22), rng.normal(0, .18), rng.uniform(.07, .14), rng.uniform(.02, .06)) for _ in range(7)]
    mid = np.stack((rng.normal(0, .21, WISPS), rng.normal(0, .17, WISPS)), 1)
    way = rng.uniform(0, 2 * np.pi, WISPS)
    k = np.repeat(np.arange(WISPS), BLADES)
    n = len(k) + STRAY
    p = np.r_[mid[k] + rng.normal(0, .030, (len(k), 2)), rng.normal(0, .36, (STRAY, 2))]
    a = np.r_[way[k] + rng.normal(0, .28, len(k)), rng.uniform(0, 2 * np.pi, STRAY)]
    long = np.r_[np.repeat(rng.uniform(.16, .34, WISPS), BLADES) * rng.uniform(.6, 1.15, len(k)), rng.uniform(.06, .24, STRAY)]
    wide = rng.uniform(.0016, .0034, n)
    deep = np.r_[rng.uniform(.25, 1.05, len(k)), np.zeros(STRAY)]                     # how high in the heap it lies
    bend = np.r_[np.repeat(rng.normal(0, .9, WISPS), BLADES) + rng.normal(0, .35, len(k)), rng.normal(0, .5, STRAY)]
    lift = np.r_[np.repeat(rng.uniform(-.1, .30, WISPS), BLADES) + rng.normal(0, .10, len(k)), rng.uniform(0, .05, STRAY)]
    s = np.linspace(-.5, .5, 4)
    line = np.zeros((n, 4, 3))
    for j, t in enumerate(s):
        an = a + bend * t
        line[:, j, 0] = p[:, 0] + np.cos(an) * long * t
        line[:, j, 1] = p[:, 1] + np.sin(an) * long * t
        line[:, j, 2] = heap(line[:, j, 0], line[:, j, 1], lumps) * deep + .004 + np.maximum(lift, 0) * long * (t + .5) ** 2 * (deep > .55)
    go = unit(np.gradient(line, axis=1))
    side = unit(np.cross(go, (0, 0, 1.0)))
    up = np.cross(side, go)
    thin = np.array((.7, 1.0, .9, .35))[None, :, None] * wide[:, None, None]
    V = np.stack((line - side * thin, line + up * thin * .7, line + side * thin), 2)                    # n, 4 along, 3 across
    N = np.stack((unit(up - side * .8), up, unit(up + side * .8)), 2)
    i = np.arange(n * 12).reshape(n, 4, 3)
    T = []
    for j in range(3):
        for c in range(2):
            a0, b0, c0, d0 = i[:, j, c], i[:, j, c + 1], i[:, j + 1, c + 1], i[:, j + 1, c]
            T += [np.stack((a0, b0, c0), 1), np.stack((a0, c0, d0), 1)]
    T = np.concatenate(T)
    uv = np.stack((rng.uniform(*STRAW[0], n), rng.uniform(*STRAW[1], n)), 1)
    tone = np.clip(rng.normal(.20, .06, n) + .10 * np.r_[np.repeat(rng.normal(0, 1, WISPS) * .5, BLADES), np.zeros(STRAY)], .06, .42) * (.45 + .55 * np.clip(deep, 0, 1)) + .02
    col = np.stack((tone, tone * .97, tone * .82), 1)                                                   # greyer and duller than straw
    P, Q = V.reshape(-1, 3), N.reshape(-1, 3)
    g = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    turn = (g * Q[T].mean(1)).sum(1) < 0
    T[turn] = T[turn][:, ::-1]
    return {"P": P, "N": Q, "T": T, "uv": np.repeat(uv, 12, 0), "col": np.repeat(col, 12, 0)}


def main() -> None:
    d, w = blades(), glb.Writer()
    turn = lambda a: (a @ glb.C.T).astype(np.float32)
    col = np.c_[np.clip(d["col"], 0, 1), np.ones(len(d["col"]))]
    prim = {"attributes": {"POSITION": w.add(turn(d["P"]), "VEC3", 34962, True), "NORMAL": w.add(turn(d["N"]), "VEC3", 34962),
                           "TEXCOORD_0": w.add(d["uv"].astype(np.float32), "VEC2", 34962),
                           "COLOR_0": w.add((col * 65535).astype(np.uint16), "VEC4", 34962, norm=True)},
            "indices": w.add(d["T"].astype(np.uint16).ravel(), "SCALAR", 34963), "material": 0}
    while len(w.bin) % 4:
        w.bin.append(0)
    j = {"asset": {"version": "2.0", "generator": "tools/forge/hoofed/hay.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": "hay_wisps", "mesh": 0}],
         "meshes": [{"name": "hay_wisps", "primitives": [prim]}], "materials": [{"name": "village_props"}], "accessors": w.acc, "bufferViews": w.views, "buffers": [{"byteLength": len(w.bin)}]}
    t = json.dumps(j, separators=(",", ":")).encode()
    t += b" " * (-len(t) % 4)
    OUT.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(t) + len(w.bin)) + struct.pack("<II", len(t), 0x4E4F534A) + t + struct.pack("<II", len(w.bin), 0x4E4942) + bytes(w.bin))
    print(OUT.relative_to(ROOT), len(d["T"]), "triangles", OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
