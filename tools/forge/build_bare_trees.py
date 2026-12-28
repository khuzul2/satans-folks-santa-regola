#!/usr/bin/env python3
"""The bare trees (P3-155): dead firs (dead-tree-1..5) and old broad-leaved trees without leaves (bare-tree-1..5), from content_src/models/bare_trees.json.

    python tools/forge/build_bare_trees.py [id prefix]      writes assets/forged/nature/<id>.glb and its levels as <id>_lod1, _lod2

Wood that can be told as round is a tube; what is thinner is on cards with the twig pictures of tools/forge/bare_source.py, each branch seen
from above and, standing in it, from the side. numpy and PIL only, deterministic. Heights are those of the trees they stand in for, so the
places in vegetation.json and their scales hold. The old trees are made at life size and written `size` times as large, because the recipe
places them at a third to six tenths. Vertex colour red is the shade inside the crown (needles.gdshader).
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bare_growth import Noise, chains, grow, radii, thin_out, unit  # noqa: E402
from build_firs import OUT, ROOT, Surface, along, card_area, write_glb  # noqa: E402
from stored import stored  # noqa: E402

WOOD, TWIGS = {"fir": "Bark_Snag", "old": "Bark_Old"}, "Twigs_Bare"
UP = np.array([0.0, 1.0, 0.0])
PICTURES = json.loads((ROOT / "content_src/models/bare_twigs.json").read_text())
SOLID = np.asarray(Image.open(stored(ROOT / "assets/forged/textures/tex_bare_twigs/albedo.webp")).getchannel("A")) > 40
BARK_M = 1.0                                     # one tile of the bark, metres
SIDES = ((11, 7, 5, 3), (7, 5, 3, 3), (5, 3, 3, 3))          # by level: for wood over 14, 6 and 2.5 cm of radius, and thinner
SLACK = (0.022, 0.05, 0.10)                      # how far a tube may leave the grown line, metres


def tube(s: Surface, line: np.ndarray, r: np.ndarray, level: int, seed: float, lumps: float = 0.0, root: float = 0.0) -> None:
    n = SIDES[level][0 if r[0] > 0.14 else 1 if r[0] > 0.06 else 2 if r[0] > 0.025 else 3]
    way = unit(np.gradient(line, axis=0))
    a = np.linspace(0, math.tau, n + 1)
    x = np.zeros_like(line)
    x[0] = unit(np.cross(way[0], [0.0, 0.0, 1.0] if abs(way[0, 2]) < 0.9 else UP))
    for i in range(1, len(line)):                                               # carried along, so that the wood does not twist
        x[i] = unit(x[i - 1] - way[i] * (x[i - 1] @ way[i]))
    y = np.cross(way, x)
    out = np.cos(a)[None, :, None] * x[:, None] + np.sin(a)[None, :, None] * y[:, None]
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    wide = r[:, None] * np.ones(n + 1)[None]
    if lumps > 0.0:                                                             # ribs that wind up the trunk
        wide = wide * (1 + lumps * (np.cos(3 * a[None] + seed + far[:, None] * 0.9) + 0.6 * np.cos(2 * a[None] + seed * 2 - far[:, None] * 1.7)))
    if root > 0.0:                                                              # and the roots spread
        near = np.exp(-np.maximum(far - 0.2, 0.0) / root)[:, None]
        wide = wide * (1 + near * (0.38 + 0.34 * np.cos(5 * a[None] + seed) + 0.16 * np.cos(2 * a[None] + seed * 3)))
    uv = np.stack(np.broadcast_arrays(a[None] / math.tau * max(1, round(math.tau * r[0] / BARK_M)) + seed, far[:, None] / BARK_M), -1)
    s.grid(line[:, None] + out * wide[..., None], out, uv, np.ones(wide.shape))


def trim(px: list[int], s: np.ndarray, end: float) -> np.ndarray:
    """First and last row with wood in it, for each cut along the branch: enough for the pieces on both sides of it."""
    x, y, w, h = px
    col = np.clip(np.round(s / end * w).astype(int), 0, w)
    out = []
    for i in range(len(s)):
        rows = np.where(SOLID[y:y + h, x:x + w][:, col[max(i - 1, 0)]:max(col[min(i + 1, len(s) - 1)], 1)].any(1))[0]
        out.append((max(rows[0] - 2, 0), min(rows[-1] + 3, h)) if len(rows) else (h / 2, h / 2))
    return np.array(out, float)


def cards(leaf: Surface, line: np.ndarray, g: dict, k: float, level: int, shade, over: np.ndarray, flip: bool, both: bool = True) -> None:
    """The branch picture `g`, `k` times its size, laid along the line; `over` is the side of the branch that is up in the picture."""
    s = np.linspace(0, g["end"], (3, 2, 1)[level] + 1)
    fine = np.linspace(0, g["end"], 9)
    p = along(line, s * k)
    way = unit(np.gradient(along(line, fine * k), axis=0))
    way = np.stack([np.interp(s, fine, way[:, i]) for i in range(3)], 1)
    side = unit(np.cross(way, over))
    up = np.cross(side, way)
    size = PICTURES["atlas"]
    for px, axis, first, last in ((g["top_px"], side, -g["half"], g["half"]), (g["side_px"], up, g["high"], g["low"]))[:2 if both else 1]:
        x, y, w, h = px
        v = trim(px, s, g["end"])
        at = first + v / h * (last - first)
        if axis is side and flip:
            at = -at
        pos = p[:, None] + axis[:, None] * (at * k)[..., None]
        uv = np.stack(np.broadcast_arrays((x + s / g["end"] * w)[:, None], y + v), -1) / size
        nor = np.broadcast_to(unit(up * 0.8 + UP * 0.6)[:, None], pos.shape)
        leaf.grid(pos, nor, uv, shade(pos))


def pick(kind: str, length: float, rng: np.random.Generator) -> dict:
    all_ = [g for g in PICTURES["boughs"] if g["kind"] == kind]
    near = sorted(all_, key=lambda g: abs(math.log(g["length"] / length)))
    return near[int(rng.integers(0, 2 if kind == "fir" else len(all_)))]


def dead_fir(rec: dict, level: int) -> tuple[Surface, Surface]:
    """A standing dead fir: a grey pole that thins, whorls of branches that hang and are mostly broken near the ground."""
    rng = np.random.default_rng(rec["seed"])
    noise, high, girth, snapped = Noise(rng), rec["height"], rec["girth"], rec.get("snapped", 0.0)
    top = high * (1 - snapped)
    wood, twigs = Surface(), Surface()

    def core(y: np.ndarray) -> np.ndarray:
        y = np.asarray(y, float)
        t = np.clip(y / high, 0, 1.2)
        bend = noise(np.stack([y * 0, y, y * 0], -1), high * 0.8)
        return np.stack([bend[..., 0] * 0.10 * t + rec.get("lean", 0.0) * high * t ** 1.4, y, bend[..., 2] * 0.10 * t], -1)

    def thick(y: np.ndarray) -> np.ndarray:
        return girth * np.clip(1 - 0.95 * np.clip(y, 0, high) / high, 0.03, 1) ** 0.85

    foot = ([-0.30, 0.0, 0.20, 0.45, 0.90], [-0.30, 0.12, 0.60], [-0.30, 0.50])[level]
    ys = np.r_[foot, np.linspace(foot[-1], top, (12, 7, 4)[level])[1:]]
    tube(wood, core(ys), thick(ys), level, rec["seed"] * 0.37, 0.05, 0.30)
    if snapped:                                                                 # the break: splinters round a hollow
        for i in range((7, 4, 2)[level]):
            a = i * math.tau / (7, 4, 2)[level] + 0.4
            d, r = np.array([math.cos(a), 0, math.sin(a)]), float(thick(top))
            foot, tall = core(top - 0.12) + d * r * 0.62, rng.uniform(0.15, 0.85) * (1.0 if i % 3 else 1.5)
            tube(wood, np.stack([foot, foot + UP * tall * 0.55 + d * 0.02, foot + UP * tall + d * rng.uniform(-0.05, 0.08)]), np.array([r * 0.52, r * 0.30, 0.004]), 2, a)

    def shade(pos: np.ndarray) -> np.ndarray:
        far = np.linalg.norm((pos - core(pos[..., 1])) * np.array([1.0, 0.0, 1.0]), axis=-1)
        return 0.62 + 0.38 * np.clip(far / 1.2, 0, 1)

    y, turn = rec.get("from", 1.1), rng.uniform(0, math.tau)
    while y < top - 0.15:
        t = y / high
        turn += 1.1
        for i in range(int(rng.integers(3, 6))):
            a = turn + i * math.tau / 4.5 + rng.uniform(-0.35, 0.35)
            long = rec["spread"] * high * (0.55 + 1.1 * t if t < 0.3 else 0.88 * ((1.04 - t) / 0.74) ** 0.8) * rng.uniform(0.45, 1.3)
            rise = np.interp(t, [0.0, 0.5, 0.85, 1.0], [-0.50, -0.20, 0.30, 0.9]) + rng.uniform(-0.20, 0.20)
            stub = rng.random() < np.interp(t, [0.0, 0.25, 0.6, 1.0], [0.85, 0.55, 0.30, 0.10]) * rec.get("broken", 1.0)
            own, start = np.random.default_rng(int(rng.integers(1 << 30))), core(y + rng.uniform(-0.09, 0.09))
            if stub:
                long = min(long * rng.uniform(0.08, 0.45), 0.9)
            if level == 2 and (stub or long < 0.35):
                continue
            if level == 1 and stub and long < 0.25:
                continue
            d = unit(np.array([math.cos(a), rise, math.sin(a)]))
            u = np.linspace(0, 1, 7)[:, None]
            sag = (own.uniform(0.10, 0.20) * long * (1 - t)) if not stub else 0.0
            line = start + d * long * u + UP * (-sag * np.sin(u * math.pi * 0.75) + sag * 0.9 * u ** 3) + noise(start + d * long * u, 0.9) * 0.05 * long * u
            r0 = 0.010 + 0.011 * min(long, 2.5) if not stub else own.uniform(0.011, 0.022)
            if stub:
                tube(wood, line[[0, 3, 6]], np.array([r0, r0 * 0.85, r0 * 0.35]), max(level, 1), a)
                continue
            if level < 2:
                till = (0.62, 0.40)[level]
                q = along(line, np.linspace(0, till * long, (4, 3)[level]))
                tube(wood, q, np.linspace(r0, r0 * (1 - till * 0.8), len(q)), max(level, 1), a)
            g = pick("fir", long, own)
            cards(twigs, line, g, long / g["length"], level, shade, unit(np.cross(np.cross(d, UP), d)), bool(own.integers(0, 2)))
        y += rng.uniform(0.30, 0.55) * np.interp(t, [0, 1], [1.15, 0.7])
    return wood, twigs


def old_tree(rec: dict, level: int) -> tuple[Surface, Surface]:
    """An old broad-leaved tree in winter: it grows the way trees do, then the thin ends are twig pictures."""
    rng = np.random.default_rng(rec["seed"])
    noise, high, fork, spread, k = Noise(rng), rec["height"], rec["fork"], rec["spread"], rec["size"]
    lean = np.array(rec.get("lean", [0.0, 0.0]))
    ys = np.arange(-0.2, fork + 0.01, 0.16)
    t = np.clip(ys / fork, 0, 1)
    stem = np.stack([lean[0] * t ** 1.5, ys, lean[1] * t ** 1.5], 1)
    room = unit(rng.normal(size=(4000, 3))) * rng.random((4000, 1)) ** (1 / 2.3)
    low = fork * rec.get("skirt", 0.8)
    room = room * [spread, (high - low) / 2, spread * rec.get("deep", 1.0)] + [lean[0] * 2.2, (high + low) / 2, lean[1] * 2.2]
    room = room[noise(room, 2.8)[:, 0] > rec.get("gaps", -0.15)][:rec["ends"]]
    pos, parent = grow(stem, room, 0.16, 3.2, 0.42, rng, 0.34, np.array([0.0, 0.05, 0.0]))
    free = np.clip(pos[:, 1:2] / fork, 0, 1)
    pos = pos + noise(pos, 1.9) * 0.16 * free * rec.get("crooked", 1.0) + noise(pos + 9.0, 0.7) * 0.045 * free * rec.get("crooked", 1.0)
    r = radii(parent, 0.006, 2.0)
    r = 0.011 + (rec["girth"] - 0.011) * np.clip((r - 0.006) / (r[0] - 0.006), 0, 1) ** rec.get("taper", 0.92)
    r[:len(stem)] *= 1 + 0.16 * (1 - t)
    middle = np.array([lean[0] * 1.6, (high + low) / 2, lean[1] * 1.6])
    wood, twigs = Surface(), Surface()

    def shade(p: np.ndarray) -> np.ndarray:
        return 0.60 + 0.40 * np.clip(np.linalg.norm((p - middle) / [spread, (high - low) / 2, spread], axis=-1), 0, 1) ** 1.4

    ends, gone = 0, set()                                                       # what grew on from an old break fell with it
    for n, run in enumerate(chains(parent, r)):
        if run[0] in gone:
            gone.update(run)
            continue
        line, thick = pos[run], r[run].copy()
        own = np.random.default_rng(rec["seed"] * 1000 + n)
        long = float(np.linalg.norm(np.diff(line, axis=0), axis=1).sum())
        if n:
            thick[0] = thick[1]
        dead = n and thick[0] > 0.03 and own.random() < rec.get("stubs", 0.0)     # an old break: the limb ends short and blunt
        if dead:
            cut = max(2, int(len(line) * own.uniform(0.15, 0.4)))
            gone.update(run[cut + 1:])
            line, thick = line[:cut + 1], thick[:cut + 1]
        if long < (0.0, 0.5, 0.9)[level] and thick[0] < 0.03:
            pass                                                                # its twigs alone will do
        else:
            keep = thin_out(line, SLACK[level] + (0.25 * float(thick[0]) if level else 0.0))
            if n == 0:                                                          # rings enough for the spread of the roots
                keep = np.union1d(keep, ((0, 1, 2, 3, 5, 7), (0, 2, 5), (0, 3))[level]).astype(int)
            end = np.where(np.arange(len(line)) == len(line) - 1, 0.55 if not dead else 0.8, 1.0)
            tube(wood, line[keep], (thick * end)[keep], level, n * 0.61, 0.07 if n == 0 else 0.04 if thick[0] > 0.1 else 0.0, 0.34 if n == 0 else 0.0)
        if dead:
            continue
        step = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        sprays = [(step[-1] - 0.10, 0.0)]                                       # one goes on from the end, others leave the thin part on both sides
        at, turn = step[-1] - own.uniform(0.35, 0.6), 1.0
        while at > 0.15 and float(np.interp(at, step, thick)) < 0.045:
            sprays.append((at, turn * own.uniform(0.55, 1.25)))
            at -= own.uniform(0.45, 0.85)
            turn = -turn
        for at, off in sprays:
            ends += 1
            size = own.uniform(0.75, 1.15) * rec.get("twigs", 1.0)
            if level == 2 and ends % 3 == 0:
                continue
            here = np.array([np.interp(at, step, line[:, i]) for i in range(3)])
            back = np.array([np.interp(at - 0.3, step, line[:, i]) for i in range(3)])
            way = unit(here - back + 1e-6)
            out = unit(here - middle)
            plane = unit(np.cross(way, out) + own.normal(size=3) * 0.6)          # the fan opens over the crown's skin
            d = unit(way * math.cos(off) + unit(np.cross(plane, way)) * math.sin(off) + out * 0.30 + own.normal(size=3) * 0.18 + UP * rec.get("lift", 0.0))
            path = here + d * np.linspace(0, 1.2 * size, 6)[:, None] + UP * rec.get("tips", 0.08) * size * np.linspace(0, 1, 6)[:, None] ** 2
            g = pick("spray", 1.3, own)
            cards(twigs, path, g, size, level, shade, unit(np.cross(np.cross(d, plane), d) + 1e-6), bool(own.integers(0, 2)), level < 2 or ends % 2 == 0)
    for s in (wood, twigs):
        s.pos = [p * k for p in s.pos]
    return wood, twigs


def main() -> None:
    recipe = json.loads((ROOT / "content_src/models/bare_trees.json").read_text())
    for rec in recipe["items"]:
        if len(sys.argv) > 1 and not rec["id"].startswith(sys.argv[1]):
            continue
        for level in range(3):
            name = rec["id"] + ("_lod%d" % level if level else "")
            wood, twigs = {"fir": dead_fir, "old": old_tree}[rec["kind"]](rec, level)
            info = write_glb(OUT / (name + ".glb"), name, [(WOOD[rec["kind"]], wood), (TWIGS, twigs)])
            print(name, info, "wood %d, twig cards %.1f m2" % (wood.triangles(), card_area(twigs) / rec.get("size", 1.0) ** 2))
            if info["triangles"] > recipe["budget_triangles"][rec["kind"]][level]:
                raise SystemExit("%s has %d triangles, budget %d" % (name, info["triangles"], recipe["budget_triangles"][rec["kind"]][level]))


if __name__ == "__main__":
    main()
