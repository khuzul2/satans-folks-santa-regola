#!/usr/bin/env python3
"""Shaggy hides for beds, benches and floors: a flat pelt falls as cloth over the very thing it lies on in the game, then its hair
grows from it lock by lock. One picture (tex_fur) serves all of them; each hide's colours are in its corners.

    python3 tools/forge/furs/build.py                 the picture and every hide
    python3 tools/forge/furs/build.py hide_bed        one hide
    python3 tools/forge/furs/build.py picture         the picture alone

Needs `pip install bpy scikit-image` (Blender as a module). A hide takes about a minute to fall; how it lies is kept in
/tmp/furs, so that only its hair is made again after a change here (`--fall` lets it fall anew)."""
from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hair  # noqa: E402
import pelt  # noqa: E402
import under  # noqa: E402

ROOT = under.ROOT
KEPT = Path("/tmp/furs")
PROPS, PICTURES = ROOT / "assets/forged/props", ROOT / "assets/forged/textures/tex_fur"
MATTRESS = "scenes/world/props/dressing/straw_mattress.tscn"
KIT = "assets/library/quaternius-fantasy-props-megakit/models/furniture/quaternius-fantasy-props-megakit/lowpoly_furniture_quaternius-fantasy-props-megakit_%s_unrigged.glb"
MATERIAL = "mat_fur"


def rough_bed() -> list:
    """The inn's rented bed as tools/world/build_inn.gd nails it together, seen from the mattress' own origin 0.29 m up."""
    w, l, d = 1.25, 2.1, -.29
    out = [under.of_scene(MATTRESS), under.box((0, .24 + d, 0), (w, .1, l)), under.box((0, d - .05, 0), (4, .1, 4))]
    out += [under.box((s * (w * .5 - .03), .38 + d, 0), (.06, .16, l)) for s in (-1, 1)]
    out += [under.box((s * .52, .06, .08), (.16, .22, 1.86)) for s in (-1, 1)]     # stands in the gap beside the straw, or the pelt slumps into it
    return out + [under.box((0, .45 + d, -l * .5 + .03), (w, .4, .07)), under.box((0, .26 + d, l * .5 - .03), (w, .18, .06))]


def on_floor() -> list:
    return [under.box((0, -.05, 0), (4, .1, 4))]


def bench() -> list:
    return [under.of_glb(KIT % "bench")] + on_floor()


def stool() -> list:
    return [under.of_glb(KIT % "stool")] + on_floor()


# size of the animal; yaw and place of the pelt before it falls (its neck looks to -Z); what it falls on; colours dark and light
# (sRGB); hair length and lock width in metres
HIDES = {
    "hide_bed": dict(seed=1, size=1.40, yaw=9, at=(-.28, .42, .14), under=rough_bed, dark="#2a1d13", light="#8a6640", long=(.085, .150), wide=(.024, .040), spacing=.0268, step=.031),
    "hide_bench": dict(seed=2, size=.66, yaw=8, at=(0, .62, .02), under=bench, dark="#5a4c3c", light="#a8957a", long=(.055, .095), wide=(.018, .030), spacing=.0200, step=.024),
    "hide_stool": dict(seed=3, size=.50, yaw=-20, at=(.03, .68, .02), under=stool, dark="#1d1712", light="#5d4a38", long=(.050, .085), wide=(.018, .028), spacing=.0200, step=.022),
    "hide_floor": dict(seed=4, size=1.18, yaw=0, at=(0, .05, 0), under=on_floor, ruck=.975, dark="#241c16", light="#7a644c", long=(.075, .130), wide=(.022, .036), spacing=.0245),
}


def fallen(name: str, rec: dict, again: bool) -> dict:
    kept = KEPT / f"{name}.npz"
    if kept.exists() and not again:
        return dict(np.load(kept))
    import rest
    p, t, _ = pelt.sheet(rec["size"], rec.get("step", .028), rec["seed"])
    q, a = p * rec["size"], math.radians(rec["yaw"])
    x, z = q[:, 0] * math.cos(a) + q[:, 1] * math.sin(a), q[:, 0] * math.sin(a) - q[:, 1] * math.cos(a)
    start = np.stack([x + rec["at"][0], np.full(len(p), rec["at"][1]), z + rec["at"][2]], 1)
    if "ruck" in rec:                                                               # pushed together a little: it lies in rucks
        start[:, 0] = rec["at"][0] + (start[:, 0] - rec["at"][0]) * rec["ruck"]
        start[:, 1] += hair.fbm(np.c_[p, 0 * p[:, 0]].astype(np.float32), 6, 2, 60 + rec["seed"]) * .035
    things = rec["under"]()
    v = rest.fall(start, t, things, rec.get("stiff", 25.0), start if "ruck" not in rec else np.stack([x, 0 * x, z], 1))
    KEPT.mkdir(exist_ok=True)
    np.savez(kept, p=p, t=t, v=v, under=np.concatenate(things))
    return dict(np.load(kept))


def linear(text: str) -> np.ndarray:
    c = np.array([int(text[i:i + 2], 16) for i in (1, 3, 5)]) / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def tint(rec: dict, flat: np.ndarray, own) -> np.ndarray:
    """The hide's own colour by place; the square root of it, which a corner's 8 bits hold better (shaders/fur.gdshader)."""
    f = np.clip(1 - pelt.dark(flat) + (own - .5) * .34, 0, 1)[:, None]
    return np.sqrt((linear(rec["dark"]) * (1 - f) + linear(rec["light"]) * f).clip(0, 1))


def made(name: str, rec: dict, lies: dict) -> list:
    """The parts of a hide: (position, normal, uv, colour with the place along the hair, triangles)."""
    coat = hair.Coat(lies["p"], lies["t"], lies["v"], rec["size"], rec["seed"])
    uv = lies["p"] * rec["size"] / hair.TILE
    uv = np.stack([uv[:, 0] * .5, -uv[:, 1]], 1)                                    # the shader wraps u within the left half
    skin = (lies["v"], coat.n, uv, np.c_[tint(rec, lies["p"], .5) * .80, np.full(len(uv), -1.)], lies["t"])
    g = coat.grow(rec.get("spacing", .030), rec["long"], rec["wide"], pelt.lie, rec.get("segments", 3))
    locks = (g["v"], g["n"], g["uv"], np.c_[tint(rec, g["flat"], g["own"]), g["along"]], g["t"])
    return [skin, locks]


def write(path: Path, name: str, parts: list) -> dict:
    blob, views, accs, prims = b"", [], [], []

    def push(a: np.ndarray, kind: str, comp: int, target: int, bounds: bool = False) -> int:
        nonlocal blob
        raw = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob += raw + b"\0" * (-len(raw) % 4)
        accs.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind,
                     **({"normalized": True} if comp == 5121 else {}), **({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if bounds else {})})
        return len(accs) - 1

    at, V, N, UV, C, T = 0, [], [], [], [], []
    for v, n, uv, c, t in parts:
        V.append(v), N.append(n), UV.append(uv), C.append(c), T.append(t + at)
        at += len(v)
    along = np.concatenate(C)
    along[:, 3] = np.where(along[:, 3] < 0, 0, .1 + .9 * along[:, 3])               # 0 is the under-fur, .1 to 1 root to tip
    prims.append({"attributes": {"POSITION": push(np.concatenate(V).astype(np.float32), "VEC3", 5126, 34962, True),
                                 "NORMAL": push(np.concatenate(N).astype(np.float32), "VEC3", 5126, 34962),
                                 "TEXCOORD_0": push(np.concatenate(UV).astype(np.float32), "VEC2", 5126, 34962),
                                 "COLOR_0": push((along * 255 + .5).clip(0, 255).astype(np.uint8), "VEC4", 5121, 34962)},
                  "indices": push(np.concatenate(T).astype(np.uint32).reshape(-1, 1), "SCALAR", 5125, 34963), "material": 0})
    j = {"asset": {"version": "2.0", "generator": "tools/forge/furs/build.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
         "meshes": [{"name": name, "primitives": prims}],
         "materials": [{"name": MATERIAL, "doubleSided": True, "pbrMetallicRoughness": {"roughnessFactor": 0.9, "metallicFactor": 0.0}}],
         "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    return {"triangles": sum(len(p[4]) for p in parts), "locks": len(parts[1][4]) // 6, "bytes": path.stat().st_size}


def main() -> None:
    names = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not names or "picture" in names:
        colour, normal = hair.picture()
        PICTURES.mkdir(parents=True, exist_ok=True)
        Image.fromarray(colour).save(PICTURES / "albedo.webp", quality=95, method=6, exact=True)
        Image.fromarray(normal).save(PICTURES / "normal.webp", quality=95, method=6)
    for name, rec in HIDES.items():
        if names and name not in names:
            continue
        lies = fallen(name, rec, "--fall" in sys.argv)
        print(name, write(PROPS / f"{name}.glb", name, made(name, rec, lies)), flush=True)


if __name__ == "__main__":
    main()
