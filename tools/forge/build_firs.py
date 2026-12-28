#!/usr/bin/env python3
"""Young firs with real needles, from content_src/models/fir_skeleton.json and tex_fir_boughs (both written by tools/forge/fir_source.py).

    python tools/forge/build_firs.py [id prefix]            writes assets/forged/nature/<id>.glb and .json, its levels as <id>_lod1, _lod2

Each living branch of the model tree becomes two bent cards that follow its line: the branch seen from above and, standing in it, the branch
seen from the side. Level 0 also gets the bare wood near the trunk as a stick. Recipe: content_src/models/firs.json. Every card is trimmed to its needles, because clear pixels cost
time too. numpy and PIL only, deterministic.
Heights and feet are those of the firs they stand in for, so the places in vegetation.json, their scales and their solid trunks hold.
Vertex colour red is the shade inside the crown (needles.gdshader).
Afterwards: tools/forge/build_trees.py for the far cards, an import, and tools/import/build_tree_scenes.tscn, because scenes/props/nature/pine-*.tscn hold
their own copies of these meshes: with old scenes and a new tex_fir_boughs the game shows torn boughs and bare tops.
"""
from __future__ import annotations

import json
import math
import random
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from stored import stored  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/forged/nature"
UP = np.array([0.0, 1.0, 0.0])
FOOT = -0.235                                    # the trunk goes this far into the ground
BARK, LEAF = "Bark_Tall", "Needles_Fir"
CARDS = (LEAF, "Twigs_Bare", "Weed")             # materials that read the vertex colour and are seen from both sides
SIDES = (8, 6, 4)
RINGS = (12, 6, 3)
PARTS = (4, 2, 1)                                # pieces along a card
SKEL = json.loads((ROOT / "content_src/models/fir_skeleton.json").read_text())
ALPHA = np.asarray(Image.open(stored(ROOT / "assets/forged/textures/tex_fir_boughs/albedo.webp")).getchannel("A"))


def unit(v: np.ndarray) -> np.ndarray:
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


class Surface:
    def __init__(self) -> None:
        self.pos, self.nor, self.uv, self.col, self.tri = [], [], [], [], []

    def grid(self, pos: np.ndarray, nor: np.ndarray, uv: np.ndarray, col: np.ndarray) -> None:
        """pos and the rest are [rows, columns, n]."""
        r, c = pos.shape[:2]
        base = sum(len(p) for p in self.pos)
        for own, new in ((self.pos, pos), (self.nor, nor), (self.uv, uv), (self.col, col if col.ndim == 3 else np.repeat(col[..., None], 3, 2))):
            own.append(new.reshape(r * c, -1))
        i = base + np.arange(r * c).reshape(r, c)
        a, b, d, e = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel()
        self.tri.append(np.concatenate([np.stack([a, b, e], 1), np.stack([a, e, d], 1)]))

    def triangles(self) -> int:
        return sum(len(t) for t in self.tri)


def tube(s: Surface, line: np.ndarray, radius: np.ndarray, sides: int, turn: float = 0.0, foot: float = 0.0) -> None:
    way = unit(np.gradient(line, axis=0))
    a = np.linspace(0, math.tau, sides + 1)
    ref = np.array([1.0, 0.0, 0.0]) if abs(way[0, 0]) < 0.9 else UP
    x = unit(np.cross(way, ref))
    y = np.cross(way, x)
    out = np.cos(a)[None, :, None] * x[:, None] + np.sin(a)[None, :, None] * y[:, None]
    r = radius[:, None] * np.ones(sides + 1)[None]
    if foot > 0.0:                                                              # the roots spread
        near = np.exp(-np.maximum(line[:, 1] - line[0, 1] - 0.2, 0.0) / foot)[:, None]
        r = r * (1 + near * (0.35 + 0.35 * np.cos(3 * a + turn)[None]))
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    uv = np.stack(np.broadcast_arrays(a[None] / math.tau + turn, far[:, None] / 3.0), -1)
    s.grid(line[:, None] + out * r[..., None], out, uv, np.ones(r.shape))


def along(line: np.ndarray, at: np.ndarray) -> np.ndarray:
    """Points of the line at these distances from its start; past its end it goes straight on, sinking a little."""
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    p = np.stack([np.interp(at, d, line[:, i]) for i in range(3)], 1)
    over = np.maximum(at - d[-1], 0.0)[:, None]
    return p + over * unit(line[-1] - line[-3])


def trim(px: list[int], s: np.ndarray, end: float) -> tuple[np.ndarray, np.ndarray]:
    """First and last row of a picture that has needles, for each cut s along the branch: enough for the pieces on both sides of it."""
    x, y, w, h = px
    solid = ALPHA[y:y + h, x:x + w] > 40
    col = np.clip(np.round(s / end * w).astype(int), 0, w)
    first, last = [], []
    for i in range(len(s)):
        rows = np.where(solid[:, col[max(i - 1, 0)]:max(col[min(i + 1, len(s) - 1)], 1)].any(1))[0]
        first.append(max(rows[0] - 2, 0) if len(rows) else h / 2)
        last.append(min(rows[-1] + 3, h) if len(rows) else h / 2)
    return np.array(first, float), np.array(last, float)


def pick(length: float, rng: random.Random) -> int:
    """A branch picture that needs little stretching for a branch of this length."""
    near = sorted(range(len(SKEL["boughs"])), key=lambda i: abs(math.log(SKEL["boughs"][i]["length"] / length)))
    good = [i for i in near if abs(math.log(SKEL["boughs"][i]["length"] / length)) < 0.28]
    return rng.choice(good) if good else near[0]


def branch(leaf: Surface, bark: Surface, line: np.ndarray, stretch: float, level: int, shade, rng: random.Random, axis: np.ndarray, small: float = 1.0) -> None:
    length = float(np.linalg.norm(np.diff(line, axis=0), axis=1).sum())
    g = SKEL["boughs"][pick(length / stretch, rng)]
    flip = rng.random() < 0.5
    k = min(max(length / g["length"], 0.62 * stretch), 1.25 * stretch) * small  # a short branch keeps needles of about true size
    s0 = 0.0 if level or length < 0.7 * stretch else max(0.0, g["leaves_from"] - 0.08)
    s = np.linspace(s0, g["end"], PARTS[level] + 1)
    p = along(line, s * k)
    way = unit(np.gradient(along(line, np.linspace(0, g["end"], 9) * k), axis=0))
    way = np.stack([np.interp(s, np.linspace(0, g["end"], 9), way[:, i]) for i in range(3)], 1)
    side = unit(np.cross(way, UP))
    over = np.cross(side, way)
    out = unit((p - axis) * np.array([1.0, 0.0, 1.0]))
    px = np.array(SKEL["atlas"])
    # seen from above: a shallow roof, its edges a little lower than the branch
    x, y, w, h = g["top_px"]
    first, last = trim(g["top_px"], s, g["end"])
    v = np.stack([first, np.clip(np.full(len(s), h / 2), first, last), last], 1) if level == 0 else np.stack([first, last], 1)
    across = (v / h * 2 - 1) * (1 if flip else -1)                              # -1 to 1 over the whole width of the picture
    pos = p[:, None] + side[:, None] * (across * g["half"] * k)[..., None] - over[:, None] * (np.abs(across) * 0.16 * g["half"] * k)[..., None]
    if level:
        pos = pos + over[:, None] * 0.08 * g["half"] * k
    uv = np.stack(np.broadcast_arrays((x + s / g["end"] * w)[:, None], y + v), -1) / px
    nor = unit(out[:, None] * 0.45 + UP * 0.9 + side[:, None] * (across * 0.35)[..., None])
    leaf.grid(pos, nor, uv, shade(pos))
    # seen from the side
    x, y, w, h = g["side_px"]
    v = np.stack(trim(g["side_px"], s, g["end"]), 1)
    down = g["high"] - v / h * (g["high"] - g["low"])
    pos = p[:, None] + over[:, None] * (down * k)[..., None] + side[:, None] * (np.array([0.0, 0.10 if flip else -0.10]) * k)[None, :, None]
    uv = np.stack(np.broadcast_arrays((x + s / g["end"] * w)[:, None], y + v), -1) / px
    nor = np.broadcast_to(unit(out * 0.8 + UP * 0.75)[:, None], pos.shape)
    leaf.grid(pos, nor, uv, shade(pos))
    if s0 > 0.0:
        t = np.linspace(0, g["leaves_from"] + 0.35, 3) * k
        tube(bark, along(line, t), np.array([0.011, 0.009, 0.004]) * stretch, 3)


def build(rec: dict, level: int) -> tuple[Surface, Surface]:
    tree = SKEL["trees"][rec["tree"]]
    trunk, lines = np.array(tree["trunk"]), [np.array(b) for b in tree["branches"]]
    cut = rec.get("cut", 0.0)                                                   # only the top of the model tree: a sapling
    low = np.array([np.interp(cut, trunk[:, 1], trunk[:, 0]), cut, np.interp(cut, trunk[:, 1], trunk[:, 2])])
    k = rec["height"] / (trunk[:, 1].max() + 0.62 - cut)                        # the leader's needles stand 0.6 m over the wood
    turn = rec.get("turn", 0.0)
    rot = np.array([[math.cos(turn), 0, math.sin(turn)], [0, 1, 0], [-math.sin(turn), 0, math.cos(turn)]])

    def place(p: np.ndarray) -> np.ndarray:
        return (p - low) @ rot.T * k

    axis = place(trunk[trunk[:, 1] >= cut][:, :3])
    axis = np.concatenate([[[axis[0, 0], FOOT, axis[0, 2]]], axis[axis[:, 1] > 0.05]])
    top = axis[-1, 1]

    def core(y: np.ndarray) -> np.ndarray:
        return np.stack([np.interp(y, axis[:, 1], axis[:, 0]), y, np.interp(y, axis[:, 1], axis[:, 2])], -1)

    bark, leaf = Surface(), Surface()
    ys = FOOT + (top - FOOT) * np.linspace(0, 1, RINGS[level] + 1) ** 1.25
    tube(bark, core(ys), rec["girth"] * (1 - 0.93 * (ys - FOOT) / (top - FOOT)) ** 0.9, SIDES[level], rec["seed"] * 0.37, 0.28)
    reach = 2.0 * k

    def shade(pos: np.ndarray) -> np.ndarray:
        """Darker near the trunk and low in the crown."""
        far = np.linalg.norm((pos - core(pos[..., 1])) * np.array([1.0, 0.0, 1.0]), axis=-1) / (reach * np.clip(1.15 - pos[..., 1] / rec["height"], 0.2, 1.0))
        return np.clip(0.50 + 0.50 * np.clip(far, 0, 1) ** 0.8, 0, 1) * (0.86 + 0.14 * np.clip(pos[..., 1] / rec["height"], 0, 1))

    rng = random.Random(rec["seed"])
    lines.sort(key=lambda b: (b[0, 1], b[-1, 0]))
    fill = [b for b in lines if b[0, 1] < trunk[:, 1].max() * 0.72]             # a denser crown: more of the same, turned to where the first left gaps
    fill = fill[::max(1, round(1 / rec["fill"]))] if "fill" in rec else []
    for i, line in enumerate(lines + fill):
        own = random.Random(rec["seed"] * 1000 + i)                             # the same picture on every level
        gone = own.random() < rec.get("thin", 0.0)
        extra = i >= len(lines)
        if line[0, 1] < cut + rec.get("above", 0.0) + (0.12 if extra else 0.0) or gone:
            continue
        q = place(line)
        if extra:
            a = 2.4 + own.uniform(-0.4, 0.4)
            spin = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
            down = np.array([0.0, own.uniform(0.06, 0.16) * k, 0.0])
            q = (q - core(q[:1, 1])) @ spin.T * own.uniform(0.75, 1.0) + core(q[:1, 1] - down[1])
        if level == 2 and i % 3 == 0 and (extra or np.linalg.norm(line[-1] - line[0]) < 0.5):
            continue
        small = float(np.clip((top + 0.25 * k - q[0, 1]) / (1.1 * k), 0.55, 1.0))    # toward the tip the needles make way for the leader
        branch(leaf, bark, q, k, level, shade, own, core(np.linspace(q[0, 1], q[-1, 1], PARTS[level] + 1)), small)
    for i in range(2):                                                          # the leader: upright, its needles all round
        a = i * math.pi / 2 + rec["seed"]
        start = core(np.array([top]))[0]
        tip = start + np.array([math.cos(a) * 0.04, 0.40, math.sin(a) * 0.04]) * k
        branch(leaf, bark, np.linspace(start - UP * 0.12 * k, tip, 7), k, max(level, 1), shade, random.Random(rec["seed"] + i), start[None] * 1.0, 0.62)
    for _ in range(rec.get("snags", 0)):                                        # dead sticks under the crown
        y, a, n = rng.uniform(0.35, max(0.5, (rec.get("above", 0.0) + 0.9) * k)), rng.uniform(0, math.tau), rng.uniform(0.2, 0.75) * k
        if level == 2 or (level == 1 and n < 0.4 * k):
            continue
        c = core(np.array([y]))[0]
        d = np.array([math.cos(a), rng.uniform(-0.25, 0.30), math.sin(a)])
        side = np.array([-d[2], 0.0, d[0]]) * rng.uniform(-0.2, 0.2)
        tube(bark, np.stack([c, c + (d * 0.55 + side) * n, c + d * n]), np.array([0.013, 0.008, 0.002]) * k, 3)
    return bark, leaf


def write_glb(path: Path, name: str, parts: list[tuple[str, Surface]]) -> dict:
    blob, views, accs, prims = b"", [], [], []

    def push(a: np.ndarray, kind: str, comp: int, target: int, bounds: bool = False) -> int:
        nonlocal blob
        raw = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob += raw + b"\0" * (-len(raw) % 4)
        accs.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind,
                     **({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if bounds else {})})
        return len(accs) - 1

    for i, (_, s) in enumerate(parts):
        pos, nor, uv = (np.concatenate(x).astype(np.float32) for x in (s.pos, s.nor, s.uv))
        c = np.concatenate(s.col).astype(np.float32)
        attrs = {"POSITION": push(pos, "VEC3", 5126, 34962, True), "NORMAL": push(unit(nor).astype(np.float32), "VEC3", 5126, 34962), "TEXCOORD_0": push(uv, "VEC2", 5126, 34962)}
        if parts[i][0] in CARDS:
            attrs["COLOR_0"] = push(c, "VEC3", 5126, 34962)
        prims.append({"attributes": attrs, "indices": push(np.concatenate(s.tri).astype(np.uint32).reshape(-1, 1), "SCALAR", 5125, 34963), "material": i})
    j = {"asset": {"version": "2.0", "generator": "tools/forge/build_firs.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
         "meshes": [{"name": name, "primitives": prims}], "materials": [{"name": n, "doubleSided": n in CARDS, "pbrMetallicRoughness": {"roughnessFactor": 0.95, "metallicFactor": 0.0}} for n, _ in parts],
         "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    return {"triangles": sum(s.triangles() for _, s in parts), "bytes": path.stat().st_size}


def card_area(s: Surface) -> float:
    p, t = np.concatenate(s.pos), np.concatenate(s.tri)
    return float(np.linalg.norm(np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]), axis=1).sum() / 2)


def main() -> None:
    recipe = json.loads((ROOT / "content_src/models/firs.json").read_text())
    for rec in recipe["items"]:
        if len(sys.argv) > 1 and not rec["id"].startswith(sys.argv[1]):
            continue
        for level in range(3 if rec.get("levels", True) else 1):
            name = rec["id"] + ("_lod%d" % level if level else "")
            bark, leaf = build(rec, level + rec.get("first_level", 0))
            info = write_glb(OUT / (name + ".glb"), name, [(BARK, bark), (LEAF, leaf)])
            if info["triangles"] > recipe["budget_triangles"][level]:
                raise SystemExit("%s has %d triangles, budget %d" % (name, info["triangles"], recipe["budget_triangles"][level]))
            print(name, info, "card area %.1f m2" % card_area(leaf))


if __name__ == "__main__":
    main()
