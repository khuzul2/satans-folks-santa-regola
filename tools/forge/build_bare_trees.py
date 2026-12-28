#!/usr/bin/env python3
"""The bare trees, from content_src/models/bare_trees.json: dead firs (dead-tree-1..5) and old broad-leaved trees without leaves (bare-tree-1..5; P3-155),
and the village's pollards (pollard-1..4; P3-159).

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

WOOD, TWIGS = {"fir": "Bark_Snag", "old": "Bark_Old", "pollard": "Bark_Old"}, "Twigs_Bare"
UP = np.array([0.0, 1.0, 0.0])
PICTURES = json.loads((ROOT / "content_src/models/bare_twigs.json").read_text())
SOLID = np.asarray(Image.open(stored(ROOT / "assets/forged/textures/tex_bare_twigs/albedo.webp")).getchannel("A")) > 40
BARK_M = 1.0                                     # one tile of the bark, metres
SIDES = ((11, 7, 5, 3), (7, 5, 3, 3), (5, 3, 3, 3))          # by level: for wood over 14, 6 and 2.5 cm of radius, and thinner
SLACK = (0.022, 0.05, 0.10)                      # how far a tube may leave the grown line, metres


def tube(s: Surface, line: np.ndarray, r: np.ndarray, level: int, seed: float, lumps: float = 0.0, root: float = 0.0, light: float = 1.0) -> None:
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
    s.grid(line[:, None] + out * wide[..., None], out, uv, np.full(wide.shape, light))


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


def bole(s: Surface, rec: dict, level: int, noise: Noise, fists: np.ndarray) -> None:
    """Trunk and head of a pollard in one skin: `fists` are the knuckles of old cuts, each x, y, z, size. The top is closed."""
    high, girth, head = rec["height"], rec["girth"], rec["head"]
    n, rows = ((30, 34), (16, 16), (9, 8))[level]
    # half of a cut through the tree: height and width from the foot, over the head, to the middle of its top
    t = np.array([0.0, 0.10, 0.22, 0.45, 0.62, 0.72, 0.80, 0.87, 0.93, 1.0])
    tall = np.array([-0.25, 0.10, 0.45, 0.98, 1.32, 1.52, 1.68, 1.80, 1.86, 1.85]) / 1.86 * high
    wide = np.array([1.12, 1.03, 0.97, 0.94, 0.98, head * 0.88, head, head * 0.86, head * 0.50, 0.0]) * girth
    at = np.linspace(0, 1, rows) ** 0.92
    y, r = np.interp(at, t, tall), np.interp(at, t, wide)
    a = np.linspace(0, math.tau, n + 1)
    turn = a[None] + rec.get("twist", 0.5) * y[:, None]                          # the ribs wind up the trunk
    seed = rec["seed"]
    near = np.exp(-np.maximum(y, 0.0) / 0.32)[:, None]
    up = np.clip(y / high, 0, 1)[:, None]
    rib = 0.095 * np.cos(3 * turn + seed) + 0.070 * np.cos(5 * turn + seed * 2.1) + 0.03 * np.cos(9 * turn + seed * 0.7)
    root = near * (0.20 + 0.26 * np.cos(5 * a[None] + seed) + 0.12 * np.cos(2 * a[None] + seed * 3))
    flat = np.stack([np.cos(a), np.zeros(n + 1), -np.sin(a)], 1)
    lean = np.array([rec["lean"][0], 0.0, rec["lean"][1]]) * up[..., None] ** 1.5
    pos = lean + flat[None] * (r[:, None] * (1 + rib * (1 - 0.5 * up) + root))[..., None] + np.array([0.0, 1.0, 0.0]) * y[:, None, None]
    way = unit(pos - (lean + UP * np.minimum(y, high * 0.86)[:, None, None]))
    for x0, y0, z0, size in fists:                                               # each old cut has grown over to a knuckle
        d = np.linalg.norm(pos - np.array([x0, y0, z0]), axis=2)
        pos = pos + way * (0.95 * size * np.exp(-(d / (0.80 * size)) ** 2))[..., None]
    pos = pos + way * (noise(pos, 0.55)[..., :1] * 0.022 + noise(pos + 5.0, 0.21)[..., :1] * (0.013 if level == 0 else 0.0))
    if "hollow" in rec:                                                          # rotted open on one side
        turned = np.abs((a[None] - rec["hollow"] + math.pi) % math.tau - math.pi)
        pos = pos - way * (0.24 * np.exp(-(turned / 0.30) ** 2) * np.exp(-((y[:, None] - 0.55 * high) / (0.27 * high)) ** 2))[..., None]
    pos[:, -1], pos[-1] = pos[:, 0], pos[-1].mean(0)
    du, dv = np.gradient(pos, axis=1), np.gradient(pos, axis=0)
    du[:, 0] = du[:, -1] = (pos[:, 1] - pos[:, -2]) / 2
    nor = unit(np.cross(du, dv) + way * 1e-5)
    nor[-1] = UP
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.stack([r, y], 1), axis=0), axis=1))]
    uv = np.stack(np.broadcast_arrays(a[None] / math.tau * 2.0 + seed * 0.13, far[:, None] / BARK_M), -1)
    deep = np.min([np.linalg.norm(pos - f[:3], axis=2) / f[3] for f in fists], 0)                # dark between the knuckles
    col = 1.0 - 0.38 * np.clip(deep - 0.75, 0, 1) * np.clip((y[:, None] / high - 0.80) / 0.1, 0, 1)
    s.grid(pos, nor, uv, col * (1 - 0.35 * near))


def knob(s: Surface, at: np.ndarray, way: np.ndarray, size: float, level: int, rng: np.random.Generator) -> list[np.ndarray]:
    """The knuckle at the end of a limb: a ball of overgrown cuts. Returns the ways its lumps point."""
    n, rows = ((14, 9), (9, 6), (6, 4))[level]
    x = unit(np.cross(way, [0.3, 0.1, 0.9]))
    y = np.cross(way, x)
    a, b = np.linspace(0, math.tau, n + 1), np.linspace(0.06, math.pi, rows)
    out = np.cos(b)[:, None, None] * -way + np.sin(b)[:, None, None] * (np.cos(a)[None, :, None] * x + np.sin(a)[None, :, None] * y)
    lumps = [unit(way * (1.1 - 0.22 * i) + (math.cos(i * 2.4 + size) * x + math.sin(i * 2.4 + size) * y) * (0.25 + 0.22 * i)) for i in range(6)]
    r = np.full(out.shape[:2], 0.80)
    for v in lumps:
        r = r + rng.uniform(0.26, 0.48) * np.exp(-(np.arccos(np.clip(out @ v, -1, 1)) / 0.40) ** 2)
    pos = at + out * (r * size)[..., None]
    pos[:, -1] = pos[:, 0]
    du, dv = np.gradient(pos, axis=1), np.gradient(pos, axis=0)
    du[:, 0] = du[:, -1] = (pos[:, 1] - pos[:, -2]) / 2
    nor = unit(np.cross(dv, du) + out * 1e-5)
    nor *= np.sign((nor * out).sum(-1, keepdims=True) + 1e-9)
    uv = np.stack(np.broadcast_arrays(a[None] / math.tau * max(1, round(math.tau * size)) + size * 7, b[:, None] * size * 1.3), -1)
    s.grid(pos, nor, uv, 0.62 + 0.38 * np.clip((r - 0.80) / 0.25, 0, 1))
    return lumps


def pollard(rec: dict, level: int) -> tuple[Surface, Surface]:
    """A tree whose head has been cut back for a hundred years: a thick short trunk, knuckles where the cuts healed over, and from each a tuft of
    straight rods, a few summers old. `arms` are the short thick limbs a lime keeps, each with knuckles of its own."""
    rng = np.random.default_rng(rec["seed"])
    noise, high, girth, head = Noise(rng), rec["height"], rec["girth"], rec["head"]
    top = np.array([rec["lean"][0], high, rec["lean"][1]])
    wood, twigs = Surface(), Surface()
    fists, tufts = [], []                                                       # knuckles in the head's skin; where rods stand: place, way, size
    turn = rng.uniform(0, math.tau)
    for i in range(rec["fists"]):
        a = turn + i * 2.39996                                                  # the golden angle: no two stand in line
        rise = (i + 0.5) / rec["fists"]
        out = np.array([math.cos(a), 0.0, math.sin(a)])
        size = girth * rng.uniform(0.34, 0.60)
        p = top + out * girth * head * (1.0 - 0.72 * rise ** 1.3) * 0.94 + UP * girth * (-0.62 + 0.72 * rise ** 0.7 + rng.uniform(-0.10, 0.10))
        fists.append([*p, size])
        if level < 2:                                                           # and its scars stand out of the skin
            knob(wood, p + (out * (1 - rise) + UP * 0.35) * size * 1.0, unit(out * (1.15 - rise) + UP * 0.8), size * rng.uniform(0.58, 0.85), level + 1, rng)
        tufts.append((p + (out * (1 - rise) + UP * (0.3 + rise)) * size * 1.15, unit(out * (1.05 - 0.75 * rise) + UP * 1.0), size, 1.0))
    bole(wood, rec, level, noise, np.array(fists))
    for i in range(rec.get("arms", 0)):
        a = turn + 0.5 + (i + rng.uniform(-0.18, 0.18)) * math.tau / rec["arms"]
        out, own = np.array([math.cos(a), 0.0, math.sin(a)]), np.random.default_rng(rec["seed"] * 100 + i)
        long, thick = own.uniform(0.45, 0.85) * rec["reach"], girth * own.uniform(0.34, 0.46)
        u = np.linspace(0, 1, 9)[:, None]
        base = top + out * girth * head * 0.55 - UP * girth * 0.30
        line = base + out * long * (u * 0.95 - 0.12 * u * u) + UP * long * (0.10 * u + 0.62 * u ** 2.2) + noise(base + out * long * u, 0.8) * 0.07 * u
        fist = thick * own.uniform(1.25, 1.55)
        r = np.interp(u[:, 0], [0, 0.25, 0.7, 1.0], [thick * 1.5, thick * 1.05, thick * 0.84, thick * 0.95])
        keep = (np.arange(9), np.array([0, 2, 5, 8]), np.array([0, 5, 8]))[level]
        tube(wood, line[keep], r[keep], level, a, 0.13, 0.0)
        for v in knob(wood, line[8], unit(line[8] - line[6] + UP * 0.25 * long), fist, level, own)[:5]:
            tufts.append((line[8] + v * fist * 0.85, unit(v * 0.8 + out * 0.10 + UP * 0.95), fist * 0.8, 0.92))
    middle = top + UP * 0.8

    def shade(p: np.ndarray) -> np.ndarray:
        return 0.58 + 0.42 * np.clip(np.linalg.norm(p - middle, axis=-1) / 1.9, 0, 1)

    count = 0
    for at, way, size, much in tufts:
        for j in range(int(rng.integers(*rec["rods"]))):
            own = np.random.default_rng(int(rng.integers(1 << 30)))
            count += 1
            a = own.uniform(0, math.tau)
            d = unit(way + np.array([math.cos(a), 0.15, math.sin(a)]) * own.uniform(0.05, 0.42))
            long = rec["long"] * much * own.triangular(0.35, 0.85, 1.12)
            foot = at + np.array([math.cos(a), 0.0, math.sin(a)]) * size * own.uniform(0.0, 0.45) - d * size * 0.25
            u = np.linspace(0, 1, 7)[:, None]
            # a rod starts out sideways, turns up to the light and nods a little at its tip
            line = foot + d * long * u + UP * long * (0.20 * u - 0.20 * u ** 2.6) * (1 - d[1]) * 2.2 + noise(foot + d * long * u, 1.1) * 0.05 * long * u
            r0 = 0.0075 + 0.0060 * long * own.uniform(0.75, 1.15)
            if level < 2:
                keep = ((0, 1, 2, 4, 6), (0, 3, 6))[level]
                q = line[list(keep)]
                tube(wood, q, np.maximum(r0 * (1 - 0.86 * u[list(keep), 0]), 0.0028), 2, a, light=0.55)
            if long < 0.8 or (level == 2 and count % 3):
                continue
            g, k = pick("spray", 1.3, own), long * own.uniform(0.34, 0.46)
            if level == 2:                                                      # from afar a whole tuft is one picture
                g, k, line = g, long * 0.95, line
                cards(twigs, line, g, k, level, shade, unit(np.cross(np.cross(d, UP + d[[2, 1, 0]]), d) + 1e-6), bool(own.integers(0, 2)))
                continue
            path = along(line, np.linspace(0.56 * long, 0.56 * long + 1.25 * k, 6))
            over = unit(np.cross(np.cross(d, own.normal(size=3)), d) + 1e-6)
            cards(twigs, path, g, k, max(level, 1), shade, over, bool(own.integers(0, 2)), level == 0)
    return wood, twigs


def main() -> None:
    recipe = json.loads((ROOT / "content_src/models/bare_trees.json").read_text())
    for rec in recipe["items"]:
        if len(sys.argv) > 1 and not rec["id"].startswith(sys.argv[1]):
            continue
        for level in range(3):
            name = rec["id"] + ("_lod%d" % level if level else "")
            wood, twigs = {"fir": dead_fir, "old": old_tree, "pollard": pollard}[rec["kind"]](rec, level)
            info = write_glb(OUT / (name + ".glb"), name, [(WOOD[rec["kind"]], wood), (TWIGS, twigs)])
            print(name, info, "wood %d, twig cards %.1f m2" % (wood.triangles(), card_area(twigs) / rec.get("size", 1.0) ** 2))
            if info["triangles"] > recipe["budget_triangles"][rec["kind"]][level]:
                raise SystemExit("%s has %d triangles, budget %d" % (name, info["triangles"], recipe["budget_triangles"][rec["kind"]][level]))


if __name__ == "__main__":
    main()
