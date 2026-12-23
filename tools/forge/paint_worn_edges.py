#!/usr/bin/env python3
"""Worn edges for held iron and steel (P3-X3): assets/forged/textures/tex_worn_<item>/{albedo,metallic}.png.

Dark forged iron has nothing to catch at night: a fork's outline is lost against a dark target. Where the hand and the hay have rubbed it, the scale is
gone and the bare metal is lighter. This paints that along the sharp edges of the mesh, in the mesh's own UV (box projected, 2 units a metre): for
every texel the distance to the nearest sharp edge is measured on the model itself; front and back share texels and look alike. The body of the
piece keeps the project's iron set (tex_iron = ambientCG Metal032, CC0), which the material goes on taking for normal, roughness and occlusion.
Worn metal is written as less metallic: it must answer to the little diffuse light of a night without a lamp; a mirror would show the black sky.
Plain Python, deterministic, 1024 x 1024. Usage: python tools/forge/paint_worn_edges.py
"""
from __future__ import annotations

import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image

import paint_textures as pt

ROOT = Path(__file__).resolve().parents[2]
TEX = ROOT / "assets" / "forged" / "textures"
HELD = ROOT / "assets" / "forged" / "held"
SIZE = 1024
SEED = 20261223
# item -> glTF material, width of the worn line (m), colour of the bare metal (sRGB) and what the iron set's albedo is multiplied by (sRGB tint of the
# material it replaces), lowest y of the part that wears (m), sharpest fold that still counts as flat (degrees), only the cutting side (x under this),
# length under the tip over which the line thins out (m)
ITEMS = {
    "pitchfork": {"slot": "held_forged", "width": 0.0027, "bare": (0.40, 0.40, 0.40), "body": (0.11, 0.105, 0.10), "y_min": 0.80, "fold": 28.0, "x_max": 1.0, "taper": 0.0},
    "knife": {"slot": "held_blade", "width": 0.0040, "bare": (0.50, 0.50, 0.51), "body": (0.20, 0.21, 0.24), "y_min": 0.046, "fold": 28.0, "x_max": -0.002, "taper": 0.022},
}


def to_lin(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 0.0), 1.0 / 2.4) - 0.055)


def surface(item: str, slot: str) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Positions, UVs and triangles of one material of a held .glb."""
    raw = (HELD / (item + ".glb")).read_bytes()
    head = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + head])
    data = raw[28 + head:]

    def read(index: int) -> np.ndarray:
        a = doc["accessors"][index]
        kind = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[a["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        view = doc["bufferViews"][a["bufferView"]]
        return np.frombuffer(data, kind, a["count"] * width, view.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, width)
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            if doc["materials"][prim["material"]]["name"] == slot:
                at = prim["attributes"]
                return read(at["POSITION"]).astype(float), read(at["TEXCOORD_0"]).astype(float), read(prim["indices"]).reshape(-1, 3).astype(int)
    raise SystemExit("%s has no %s" % (item, slot))


def sharp_edges(pos: np.ndarray, tris: np.ndarray, fold: float, y_min: float, x_max: float) -> np.ndarray:
    """(n, 2, 3): the edges folded by more than `fold` degrees, or open, in the part that wears."""
    keys, weld = np.unique(np.round(pos, 5), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    normal = np.cross(pos[tris[:, 1]] - pos[tris[:, 0]], pos[tris[:, 2]] - pos[tris[:, 0]])
    length = np.linalg.norm(normal, axis=1)
    normal /= np.maximum(length, 1e-12)[:, None]
    faces: dict[tuple[int, int], list[int]] = {}
    for t in np.nonzero(length > 1e-10)[0]:
        w = weld[tris[t]]
        for a, b in ((w[0], w[1]), (w[1], w[2]), (w[2], w[0])):
            if a != b:
                faces.setdefault((min(a, b), max(a, b)), []).append(int(t))
    out = []
    for (a, b), around in sorted(faces.items()):
        flat = len(around) == 2 and float(normal[around[0]] @ normal[around[1]]) > np.cos(np.radians(fold))
        mid = (keys[a] + keys[b]) * 0.5
        across = abs(keys[a][0] - keys[b][0]) > abs(keys[a][1] - keys[b][1])
        if not flat and mid[1] >= y_min and mid[0] <= x_max and not (across and x_max < 0.5):      # a blade wears along its edge, not across its heel
            out.append((keys[a], keys[b]))
    return np.array(out)


def edge_distance(p: np.ndarray, edges: np.ndarray) -> np.ndarray:
    best = np.full(len(p), 1.0)
    for a, b in edges:
        ab = b - a
        t = np.clip((p - a) @ ab / max(float(ab @ ab), 1e-12), 0.0, 1.0)
        best = np.minimum(best, np.linalg.norm(p - a - t[:, None] * ab, axis=1))
    return best


def wear_map(pos: np.ndarray, uv: np.ndarray, tris: np.ndarray, edges: np.ndarray, width: float, taper: float) -> np.ndarray:
    """0..1 per texel, 1 on a sharp edge; a texel shared by several faces takes the most worn."""
    out = np.zeros((SIZE, SIZE))
    for t in tris:
        px = uv[t] * SIZE
        lo, hi = np.floor(px.min(0)).astype(int) - 1, np.ceil(px.max(0)).astype(int) + 1
        gx, gy = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        pts = np.stack([gx.ravel() + 0.5, gy.ravel() + 0.5], axis=1)
        m = np.array([px[1] - px[0], px[2] - px[0]]).T
        det = float(np.linalg.det(m))
        if abs(det) < 0.5:                                          # edge-on in this projection
            continue
        w = (np.linalg.inv(m) @ (pts - px[0]).T).T
        slack = 0.75 / np.sqrt(abs(det))
        inside = (w[:, 0] >= -slack) & (w[:, 1] >= -slack) & (w.sum(1) <= 1.0 + slack)
        if not inside.any():
            continue
        w = np.clip(w[inside], 0.0, 1.0)
        p = pos[t[0]] + w[:, :1] * (pos[t[1]] - pos[t[0]]) + w[:, 1:] * (pos[t[2]] - pos[t[0]])
        at = width * (np.clip((pos[:, 1].max() - p[:, 1]) / taper, 0.05, 1.0) if taper > 0.0 else 1.0)
        k = np.clip(1.0 - edge_distance(p, edges) / at, 0.0, 1.0)
        ix, iy = gx.ravel()[inside] % SIZE, gy.ravel()[inside] % SIZE
        np.maximum.at(out, (iy, ix), k)
    return out


def noise(rng: np.random.Generator, cells: int) -> np.ndarray:
    """Smooth noise in 0..1."""
    grid = Image.fromarray((rng.random((cells, cells)) * 255.0).astype(np.uint8))
    return np.asarray(grid.resize((SIZE, SIZE), Image.Resampling.BICUBIC)) / 255.0


def main() -> None:
    iron = to_lin(np.asarray(Image.open(TEX / "tex_iron" / "albedo.png").convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)) / 255.0)
    metal = np.asarray(Image.open(TEX / "tex_iron" / "metallic.png").convert("L").resize((SIZE, SIZE), Image.Resampling.LANCZOS)) / 255.0
    report = {}
    for i, (item, s) in enumerate(ITEMS.items()):
        pos, uv, tris = surface(item, s["slot"])
        edges = sharp_edges(pos, tris, s["fold"], s["y_min"], s["x_max"])
        wear = wear_map(pos, uv, tris, edges, s["width"], s["taper"])
        rng = np.random.default_rng(SEED + i)
        chips = noise(rng, 40) * 0.55 + noise(rng, 170) * 0.45
        k = np.clip((np.sqrt(wear) - (0.15 + 0.9 * chips)) * 3.0 + 0.35 * wear, 0.0, 1.0)      # wide where it is rubbed most, gone in places: no drawn outline
        grain = np.clip(iron.mean(2) / iron.mean(), 0.6, 1.4)
        body = iron * to_lin(np.array(s["body"]))
        bare = to_lin(np.array(s["bare"])) * (0.8 + 0.2 * grain)[..., None]
        albedo = body * (1.0 - k)[..., None] + bare * k[..., None]
        out = TEX / ("tex_worn_" + item)
        out.mkdir(parents=True, exist_ok=True)
        files = {"albedo.png": np.round(to_srgb(albedo) * 255.0).clip(0, 255).astype(np.uint8),
                 "metallic.png": np.repeat(np.round(metal * (1.0 - 0.85 * k) * 255.0).clip(0, 255).astype(np.uint8)[..., None], 3, axis=2)}
        for name, a in files.items():
            pt.save_png(a, str(out / name))
        report["tex_worn_" + item] = {"source": "tex_iron (ambientCG Metal032, CC0) and the edges of %s.glb" % item, "size": SIZE, "sharp_edges": len(edges),
                                      "worn_share": round(float((k > 0.5).mean()), 5),
                                      "outputs_sha256": {n: hashlib.sha256((out / n).read_bytes()).hexdigest() for n in files}}
        print(item, report["tex_worn_" + item]["sharp_edges"], report["tex_worn_" + item]["worn_share"])
    (TEX / "worn_report.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
