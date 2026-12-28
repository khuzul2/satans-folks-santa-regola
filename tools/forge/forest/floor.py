#!/usr/bin/env python3
"""What lies and creeps on the forest floor: roots at the feet of the trees, dead leaves, cones, moss, twigs, boughs that came down, brushwood,
and the earth on the roots of a fallen tree.

    python -I tools/forge/forest/floor.py [picture.png]

Writes assets/forged/world/forest_floor.glb, one mesh for each patch below, its middle on the ground at the origin. The patches are made
with the tools of tools/forge/ground/litter.py and carry the same colours and marks (shaders/litter.gdshader); the roots have bark on them
instead: their first texture coordinates run round and along the root in metres (shaders/forest_wood.gdshader). Roots fit a trunk of
TRUNK metres radius at the ground; scatter_forest.py scales them to the tree. numpy only; deterministic.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "ground"))
import litter  # noqa: E402
from litter import BALLS, STONES, WOOD, Patch, unit  # noqa: E402

OUT = HERE.parents[2] / "assets/forged/world/forest_floor.glb"
TRUNK = {"roots": 0.30, "rootsold": 1.0}
LEAF = np.array([[0.120, 0.066, 0.034], [0.070, 0.044, 0.028], [0.175, 0.112, 0.064], [0.095, 0.050, 0.026], [0.050, 0.036, 0.026]])
MOSS = np.array([0.040, 0.058, 0.024])
CONE = np.array([0.105, 0.066, 0.040])
CANE = np.array([[0.075, 0.050, 0.040], [0.100, 0.076, 0.056], [0.055, 0.042, 0.034]])


class Floor(Patch):
    def leaf(self, x: float, y: float, z: float, size: float, rgb: np.ndarray, curl: float) -> None:
        """A dead beech leaf: bent along its rib and cupped across it."""
        rng = self.rng
        s = np.array([0.0, 0.28, 0.62, 1.0])
        wide = np.array([0.05, 0.30, 0.27, 0.02]) * size
        a, tilt, roll = rng.uniform(0, math.tau), rng.normal(0.05, 0.28), rng.normal(0, 0.35)
        way, side = np.array([math.cos(a), 0.0, math.sin(a)]), np.array([-math.sin(a), 0.0, math.cos(a)])
        up = np.array([0.0, 1.0, 0.0])
        side = side * math.cos(roll) + up * math.sin(roll)
        line = np.outer(s - 0.4, way) * size + np.outer((s - 0.4) * tilt * size + curl * size * (s - 0.45) ** 2, up)
        cup = rng.uniform(0.15, 0.6)
        left = line - side * wide[:, None] + up * (wide * cup)[:, None]
        right = line + side * wide[:, None] + up * (wide * cup)[:, None]
        pos = np.concatenate([left, line, right])
        pos[:, 1] += y - pos[:, 1].min()
        pos[:, [0, 2]] += (x, z)
        nor = np.concatenate([np.tile(up + side * cup, (4, 1)), np.tile(up, (4, 1)), np.tile(up - side * cup, (4, 1))])
        i = np.arange(3)
        tri = np.concatenate([np.stack([o + i, o + i + 4, o + i + 5], 1) for o in (0, 4)] + [np.stack([o + i, o + i + 5, o + i + 1], 1) for o in (0, 4)])
        uv = np.repeat(np.array([[-1.0, 0.0], [0.0, 0.0], [1.0, 0.0]]), 4, 0)
        tone = rgb * rng.uniform(0.7, 1.25) * np.repeat([1.0, 0.72, 1.0], 4)[:, None]
        self.add(pos, nor, tone, np.clip(0.55 + pos[:, 1] / 0.04, 0.5, 1.0), uv, np.tile(side, (12, 1)), tri)

    def cone(self, x: float, z: float, long: float) -> None:
        """A fir cone on its side: rows of scales, each row a step out from the one before."""
        rng = self.rng
        rows, sides = 9, 7
        s = np.repeat(np.linspace(0, 1, rows), sides).reshape(rows, sides)
        k = np.tile(np.arange(sides), (rows, 1)) + 0.5 * (np.arange(rows)[:, None] % 2)
        ang = k / sides * math.tau
        r = long * 0.17 * np.sin(np.pi * np.clip(0.08 + 0.86 * s, 0, 1)) ** 0.6 * np.where(np.arange(rows)[:, None] % 2 == 0, 1.22, 0.80)
        a = rng.uniform(0, math.tau)
        u = (s - 0.5) * long + 0.05 * long * (np.arange(rows)[:, None] % 2)
        v, y = r * np.cos(ang), r * np.sin(ang) + long * 0.14
        pos = np.stack([x + u * math.cos(a) - v * math.sin(a), y, z + u * math.sin(a) + v * math.cos(a)], -1).reshape(-1, 3)
        out = np.stack([-np.cos(ang) * math.sin(a), np.sin(ang), np.cos(ang) * math.cos(a)], -1).reshape(-1, 3)
        i, j = np.meshgrid(np.arange(rows - 1), np.arange(sides), indexing="ij")
        i, j = i.ravel(), j.ravel()
        A, B, C, D = i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + j, (i + 1) * sides + (j + 1) % sides
        shade = np.where(np.arange(rows)[:, None] % 2 == 0, 1.25, 0.45) * np.ones((rows, sides))
        self.add(pos, out, CONE * rng.uniform(0.7, 1.2) * shade.reshape(-1, 1), 0.45 + 0.55 * np.clip(out[:, 1] * 0.5 + 0.6, 0, 1), np.array([0.0, 0.2]), np.zeros(3),
                 np.concatenate([np.stack([A, C, B], 1), np.stack([B, C, D], 1)]))

    def moss(self, x: float, z: float, size: float) -> None:
        """A cushion of moss: low, with lobes, its rim gone into the ground."""
        rng = self.rng
        d, tri = BALLS[2]
        keep = d[tri][:, :, 1].min(1) > -0.35
        tri = tri[keep]
        used = np.unique(tri)
        back = np.zeros(len(d), int)
        back[used] = np.arange(len(used))
        d, tri = d[used], back[tri]
        waves = unit(rng.normal(size=(6, 3))) * rng.uniform(2.5, 8.0, 6)[:, None]
        r = 1 + 0.34 * np.sin(d @ waves.T + rng.uniform(0, math.tau, 6)).mean(1) * 1.7
        p = d * r[:, None] * np.array([1.0, rng.uniform(0.20, 0.34), rng.uniform(0.6, 1.0)]) * size
        p[:, 1] -= 0.012
        a = rng.uniform(0, math.tau)
        p = np.stack([p[:, 0] * math.cos(a) - p[:, 2] * math.sin(a) + x, p[:, 1], p[:, 0] * math.sin(a) + p[:, 2] * math.cos(a) + z], 1)
        nor = unit(d * np.array([0.7, 1.4, 0.7]) + rng.normal(0, 0.16, d.shape))
        self.add(p, nor, MOSS * rng.uniform(0.75, 1.3) * (1 + rng.normal(0, 0.16, (len(p), 1))), 0.35 + 0.65 * np.clip(d[:, 1] * 1.5, 0, 1), np.array([0.0, 1.0]), np.zeros(3), tri)

    def tube(self, line: np.ndarray, r: np.ndarray, sides: int, rgb: np.ndarray, sky: np.ndarray) -> None:
        """A thin cane or twig along a line; the shader keeps it from getting thinner than a pixel."""
        way = unit(np.gradient(line, axis=0))
        side = unit(np.cross(way, np.array([0.13, 1.0, 0.07])))
        up = np.cross(side, way)
        ang = np.arange(sides) / sides * math.tau
        out = (np.cos(ang)[None, :, None] * side[:, None] + np.sin(ang)[None, :, None] * up[:, None]).reshape(-1, 3)
        n = len(line)
        pos = np.repeat(line, sides, 0) + out * np.repeat(r, sides)[:, None]
        i, k = np.meshgrid(np.arange(n - 1), np.arange(sides), indexing="ij")
        i, k = i.ravel(), k.ravel()
        A, B, C, D = i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + k, (i + 1) * sides + (k + 1) % sides
        tone = rgb * self.rng.uniform(0.8, 1.2) * (1 + self.rng.normal(0, 0.08, (len(pos), 1)))
        self.add(pos, out, tone, np.repeat(sky, sides), np.array([1.0, 0.25]), out, np.concatenate([np.stack([A, C, B], 1), np.stack([B, C, D], 1)]))

    def bough(self, x: float, z: float, a: float, long: float) -> None:
        """A dead bough of a fir, come down with its bare side twigs: it lies on their tips."""
        rng = self.rng
        n = 9
        s = np.linspace(0, 1, n)
        arch = rng.uniform(0.05, 0.11) * long
        bend = rng.normal(0, 0.12) * long * s * s
        way, side = np.array([math.cos(a), 0.0, math.sin(a)]), np.array([-math.sin(a), 0.0, math.cos(a)])
        line = np.array([x, 0.0, z]) + np.outer((s - 0.45) * long, way) + np.outer(bend, side)
        line[:, 1] = 0.025 + arch * np.sin(np.pi * np.clip(0.15 + 0.8 * s, 0, 1)) + np.abs(rng.normal(0, 0.006, n))
        r = 0.013 * (long / 1.3) * (1 - 0.8 * s) + 0.0022
        rgb = WOOD[rng.integers(3)] * 0.95
        self.tube(line, r, 5, rgb, np.full(n, 0.8))
        for k in range(int(long / 0.075)):
            t = 0.12 + 0.86 * (k + rng.random()) / (long / 0.075)
            if t > 0.99 or rng.random() < 0.16:
                continue
            at = np.array([np.interp(t, s, line[:, c]) for c in range(3)])
            hand = (1 if k % 2 else -1) * (1 if rng.random() < 0.93 else -1)
            reach = long * 0.42 * (1 - t) ** 0.75 * rng.uniform(0.45, 1.0) + 0.06
            turn = rng.uniform(0.75, 1.15)
            go = way * math.cos(turn) + side * hand * math.sin(turn)
            m = 4
            q = np.linspace(0, 1, m)
            twig = at + np.outer(q * reach, go) + np.outer(0.12 * reach * q * q, way)
            twig[:, 1] = at[1] * (1 - q) + (0.012 + rng.uniform(0, 0.05)) * q + 0.04 * reach * np.sin(np.pi * q)
            self.tube(twig, (0.0042 * (1 - 0.7 * q) + 0.0008) * (0.6 + 0.6 * (1 - t)), 3, rgb * 0.9, np.full(m, 0.75))
            for _ in range(rng.integers(1, 4) if reach > 0.16 else 0):
                j = rng.uniform(0.3, 0.9)
                foot = np.array([np.interp(j, q, twig[:, c]) for c in range(3)])
                bit = go * rng.uniform(0.3, 0.9) + (way * rng.choice([-1, 1]) + side * rng.normal(0, 0.4)) * 0.8 + np.array([0, rng.normal(0, 0.25), 0])
                tip = foot + unit(bit) * reach * rng.uniform(0.2, 0.45)
                tip[1] = max(tip[1], 0.004)
                self.tube(np.stack([foot, 0.5 * (foot + tip) + rng.normal(0, 0.006, 3), tip]), np.array([0.0022, 0.0016, 0.0008]), 3, rgb * 0.8, np.full(3, 0.7))

    def thicket(self, canes: int, tall: float, wide: float) -> None:
        """Bramble and brushwood without leaves: canes that spring up, arch over each other and hang down again."""
        rng = self.rng
        for k in range(canes):
            a, b = rng.uniform(0, math.tau), rng.uniform(0, math.tau)
            foot = np.array([math.cos(b), 0.0, math.sin(b)]) * wide * 0.42 * math.sqrt(rng.random())
            n = 9
            s = np.linspace(0, 1, n)
            span, h = wide * rng.uniform(0.55, 1.25), tall * rng.uniform(0.45, 1.0)
            over = rng.uniform(0.55, 0.95)                                             # how far beyond its top a cane comes down again
            y = h * (1 - ((s * (1 + over) - 1) ** 2)) / 1.0
            swing = rng.normal(0, 0.35) * span * s * s + rng.normal(0, 0.018, n).cumsum() * span
            way, side = np.array([math.cos(a), 0.0, math.sin(a)]), np.array([-math.sin(a), 0.0, math.cos(a)])
            line = foot + np.outer(s * span, way) + np.outer(swing, side)
            line[:, 1] = np.maximum(y, 0.006) - 0.02 * (s == 0)
            rgb = CANE[rng.integers(3)]
            r = rng.uniform(0.0030, 0.0062) * (1 - 0.65 * s)
            self.tube(line, r, 4 if r[0] > 0.0045 else 3, rgb, np.clip(0.45 + 0.6 * line[:, 1] / tall, 0, 1))
            for _ in range(rng.integers(3, 7)):                                        # side shoots, bare and stiff
                t = rng.uniform(0.2, 0.95)
                at = np.array([np.interp(t, s, line[:, c]) for c in range(3)])
                go = unit(way * rng.normal(0.4, 0.5) + side * rng.choice([-1, 1]) * rng.uniform(0.4, 1.0) + np.array([0, rng.normal(0.25, 0.4), 0]))
                long = tall * rng.uniform(0.12, 0.42)
                tip = at + go * long
                tip[1] = max(tip[1], 0.01)
                mid = 0.5 * (at + tip) + np.array([0, 0.05 * long, 0])
                self.tube(np.stack([at, mid, tip]), np.array([0.0026, 0.0018, 0.0008]), 3, rgb * 0.9, np.clip(0.45 + 0.6 * np.array([at[1], mid[1], tip[1]]) / tall, 0, 1))
            for _ in range(rng.integers(0, 4)):                                        # a few dead leaves still hang there
                t = rng.uniform(0.3, 1.0)
                at = [float(np.interp(t, s, line[:, c])) for c in range(3)]
                self.leaf(at[0], max(at[1] - 0.05, 0.0), at[2], rng.uniform(0.035, 0.06), LEAF[rng.integers(5)], 2.5)

    def root(self, a: float, trunk: float, long: float, thick: float, start: float = 0.0, foot: np.ndarray | None = None, forks: int = 1, sides: int = 8) -> None:
        """One root: a buttress on the trunk that runs out over the ground, dips into it, comes up again and is gone."""
        rng = self.rng
        n = max(6, int(long / (thick * 1.5)))
        n = min(n, 15)
        s = np.linspace(0, 1, n) ** 1.15
        d = s * long
        turn = a + 0.42 * np.sin(s * rng.uniform(2.0, 4.2) + rng.uniform(0, 6)) * np.minimum(s * 2.5, 1.0)
        way = np.stack([np.cos(turn), np.zeros(n), np.sin(turn)], 1)
        step = np.diff(d, prepend=0.0)[:, None] * way
        begin = np.array([math.cos(a), 0.0, math.sin(a)]) * trunk * 0.62 if foot is None else foot
        line = begin + step.cumsum(0)
        r = thick * (1 - s) ** 0.85 * (1 + 0.10 * np.sin(s * 17 + rng.uniform(0, 6))) + 0.008
        grip = np.exp(-d / (trunk * 0.50)) if foot is None else np.zeros(n)               # how much of a buttress it still is
        dip = rng.uniform(0.75, 1.15) * r * (0.62 + 0.75 * np.sin(s * rng.uniform(6, 11) + rng.uniform(0, 6)))
        y = trunk * 0.80 * grip + r * 0.15 - dip * np.minimum(s * 3, 1.0) * (1 - grip)
        y[-3:] -= np.array([0.25, 0.7, 1.6]) * r[-3:] + np.array([0.0, 0.01, 0.03])       # its end goes into the ground, thin
        if foot is None:                                                                  # its upper end closes inside the trunk
            y[0] *= 0.85
        if foot is not None:
            y = y * np.minimum(s * 4, 1.0) + foot[1] * np.maximum(1 - s * 4, 0.0)
        line[:, 1] = y
        flow = unit(np.gradient(line, axis=0))
        side = unit(np.cross(flow, np.array([0.0, 1.0, 0.0])))
        up = np.cross(side, flow)
        ang = np.arange(sides + 1) / sides * math.tau
        knots = 1 + rng.normal(0, 0.09, (n, sides))
        knots = np.concatenate([knots, knots[:, :1]], 1) * (1 + 0.16 * np.cos(3 * ang + rng.uniform(0, 6)))[None]
        tall = r * (1 + 1.5 * grip)
        if foot is None:
            r[0] *= 0.15
            tall[0] *= 0.15
            line[0] -= np.array([math.cos(a), 0.0, math.sin(a)]) * trunk * 0.3
        off = np.cos(ang)[None, :, None] * side[:, None] * r[:, None, None] + np.sin(ang)[None, :, None] * up[:, None] * tall[:, None, None]
        pos = (line[:, None] + off * knots[..., None]).reshape(-1, 3)
        nor = (np.cos(ang)[None, :, None] * side[:, None] * tall[:, None, None] + np.sin(ang)[None, :, None] * up[:, None] * r[:, None, None]).reshape(-1, 3)
        w = sides + 1
        i, k = np.meshgrid(np.arange(n - 1), np.arange(sides), indexing="ij")
        i, k = i.ravel(), k.ravel()
        A, B, C, D = i * w + k, i * w + k + 1, (i + 1) * w + k, (i + 1) * w + k + 1
        tri = np.concatenate([np.stack([A, C, B], 1), np.stack([B, C, D], 1)])
        tri = tri[pos[tri][:, :, 1].max(1) > -0.015]
        round_m = max(0.25, thick * 3.0)
        uv = np.stack([np.tile(ang / math.tau * round_m, n), np.repeat(d + start, w)], 1)
        sky = np.clip(0.30 + 0.70 * np.clip((nor / np.linalg.norm(nor, axis=1, keepdims=True))[:, 1] * 0.6 + 0.55, 0, 1) * np.clip(0.5 + pos[:, 1] / 0.06, 0.35, 1), 0, 1)
        self.add(pos, nor, np.full(3, 0.8) * rng.uniform(0.8, 1.15), sky, uv, np.zeros(3), tri)
        for _ in range(forks):
            j = int(rng.integers(max(1, n // 4), max(2, int(n * 0.7))))
            self.root(turn[j] + rng.choice([-1, 1]) * rng.uniform(0.45, 0.95), trunk, long * (1 - s[j]) * rng.uniform(0.6, 0.95), r[j] * rng.uniform(0.55, 0.75), d[j] + start,
                      line[j].copy(), forks - 1 if thick > 0.12 else 0, max(5, sides - 2))


def bed(seed: int, leaves: int, cones: int, moss: int, sticks: int, pebbles: int, reach: float = 1.05) -> Floor:
    """Two metres of forest floor in one mesh: one thing to draw instead of five."""
    p = Floor(seed)
    rng = p.rng
    drifts = rng.normal(0, reach * 0.42, (5, 2))
    for i in range(moss):
        p.moss(*p.spot(reach * 0.8, 0.10), rng.uniform(0.05, 0.17))
    for i in range(leaves):
        c = drifts[rng.integers(5)] if rng.random() < 0.7 else np.zeros(2)
        x, z = c + rng.normal(0, reach * (0.17 if c.any() else 0.42), 2)
        p.leaf(x, 0.002 + 0.02 * rng.random() ** 2, z, rng.uniform(0.038, 0.075), LEAF[rng.choice(5, p=[0.3, 0.24, 0.14, 0.2, 0.12])], rng.uniform(-0.2, 1.3))
    for i in range(cones):
        x, z = rng.normal(0, reach * 0.45, 2)
        p.cone(x, z, rng.uniform(0.075, 0.125))
    for i in range(sticks):
        x, z = rng.normal(0, reach * 0.45, 2)
        big = i < sticks // 5
        p.stick(x, z, rng.uniform(0, math.tau), rng.uniform(0.35, 0.8) if big else rng.uniform(0.08, 0.3), rng.uniform(0.006, 0.012) if big else rng.uniform(0.002, 0.0045),
                WOOD[rng.integers(3)] * 0.85, 2 if big else int(rng.random() < 0.4))
    for i in range(pebbles):
        size = rng.uniform(0.012, 0.055)
        p.lump(*p.spot(reach, size), size, STONES[rng.integers(5)] * 0.8, 1 if size > 0.03 else 0, 8.0, 0.7, rng.uniform(0.3, 0.55), 0.4, 0.05, 0.9)
    return p


def boughs(seed: int, many: int) -> Floor:
    p = Floor(seed)
    lie = p.rng.uniform(0, math.tau)
    for k in range(many):
        x, z = p.rng.normal(0, 0.28, 2) if k else (0.0, 0.0)
        p.bough(x, z, lie + p.rng.normal(0, 0.9), p.rng.uniform(0.95, 1.7))
    return p


def roots(seed: int, trunk: float, many: int, long: tuple[float, float], thick: tuple[float, float], forks: int) -> Floor:
    p = Floor(seed)
    ways = (np.arange(many) + p.rng.uniform(-0.3, 0.3, many)) / many * math.tau
    for a in ways:
        p.root(float(a), trunk, p.rng.uniform(*long), p.rng.uniform(*thick), forks=forks)
    return p


def plate(seed: int, trunk: float) -> Floor:
    """The earth that came up with the roots of a fallen tree, in the tree's own frame: what was the ground is the plane y = 0, and below it
    hangs the torn soil with stones, broken roots and the fine ones between them."""
    p = Floor(seed)
    rng = p.rng
    wide, rings, spokes = 4.0 * trunk, 16, 54
    ang = np.arange(spokes) / spokes * math.tau
    rim = 1 + 0.16 * np.sin(ang * 2 + rng.uniform(0, 6)) + 0.12 * np.sin(ang * 5 + rng.uniform(0, 6)) + 0.09 * np.sin(ang * 11 + rng.uniform(0, 6)) + rng.normal(0, 0.05, spokes)
    waves, phase = unit(rng.normal(size=(14, 2))) * (rng.uniform(1.5, 14.0, 14) / wide)[:, None], rng.uniform(0, math.tau, 14)
    sheets = []
    for under in (True, False):
        s = np.linspace(0.02, 1.0, rings)
        flat = np.stack([np.outer(s * wide, np.cos(ang) * rim), np.outer(s * wide, np.sin(ang) * rim)], -1).reshape(-1, 2)
        flat += rng.normal(0, 0.022, flat.shape) * wide * np.repeat(s < 0.99, spokes)[:, None]
        lumps = np.sin(flat @ waves.T + phase).mean(1) * 1.3 + rng.normal(0, 0.16, len(flat))
        t = np.repeat(s, spokes)
        deep = trunk * (1.15 * (1 - t ** 2.2) + 0.30 + 1.1 * lumps * (1 - 0.4 * t)) if under else -trunk * (0.12 + 0.25 * np.abs(lumps)) * (1 - t ** 6)
        pos = np.stack([flat[:, 0], -np.where(t > 0.99, 0.35 * trunk * np.abs(lumps), deep), flat[:, 1]], 1)
        i, k = [g.ravel() for g in np.meshgrid(np.arange(rings - 1), np.arange(spokes), indexing="ij")]
        A, B, C, D = i * spokes + k, i * spokes + (k + 1) % spokes, (i + 1) * spokes + k, (i + 1) * spokes + (k + 1) % spokes
        tri = np.concatenate([np.stack([A, B, C], 1), np.stack([B, D, C], 1)])
        nor = np.zeros_like(pos)
        face = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
        for c in range(3):
            np.add.at(nor, tri[:, c], face)
        if (nor[:, 1].sum() > 0) == under:
            nor, tri = -nor, tri[:, ::-1]
        hollow = np.clip(0.62 + 0.9 * lumps, 0.16, 1.0)
        tone = litter.MUD * (0.42 + 0.75 * hollow[:, None]) if under else MOSS * 0.9 * (0.7 + 0.6 * rng.random((len(pos), 1)))
        p.add(pos, nor, tone, hollow if under else np.full(len(pos), 0.7), np.array([0.0, 1.0]), np.zeros(3), tri, 1.0 if under else 0.0)
        sheets.append((flat, pos))
    flat, soil = sheets[0]

    def hang(x: float, z: float) -> float:
        return float(soil[np.argmin((flat[:, 0] - x) ** 2 + (flat[:, 1] - z) ** 2), 1])

    for _ in range(64):                                                                       # clods and stones that stand out of it
        x, z = flat[rng.integers(spokes, spokes * (rings - 2))]
        size = trunk * rng.uniform(0.10, 0.45)
        d, tri = BALLS[1 if size > 0.26 * trunk else 0]
        pos = d * (1 + 0.55 * np.sin(d @ (unit(rng.normal(size=(4, 3))) * 4.0).T + rng.uniform(0, math.tau, 4)).mean(1) + rng.normal(0, 0.09, len(d)))[:, None] * np.array([1.0, 0.7, rng.uniform(0.55, 0.9)]) * size
        stone = rng.random() < 0.3
        p.add(pos + np.array([x, hang(x, z) + 0.30 * size, z]), d, (STONES[rng.integers(len(STONES))] * 0.8 if stone else litter.MUD * rng.uniform(0.55, 1.1)) * (1 + rng.normal(0, 0.07, (len(pos), 1))),
              0.35 + 0.5 * np.clip(-d[:, 1], 0, 1), np.array([0.0, 0.5 if stone else 1.0]), np.zeros(3), tri, 0.0 if stone else 1.0)
    for k in range(15):                                                                       # the great roots, torn off outside the earth
        a, n = (k + rng.uniform(-0.3, 0.3)) / 15 * math.tau, 11
        s = np.linspace(0, 1, n)
        long, thick = wide * rng.uniform(0.75, 1.75), trunk * rng.uniform(0.09, 0.26)
        turn = a + 0.55 * np.sin(s * rng.uniform(1.5, 4.0) + rng.uniform(0, 6)) * s
        out = trunk * 0.5 + s * long
        line = np.stack([out * np.cos(turn), -trunk * (0.95 - 0.5 * s + rng.uniform(-0.2, 0.5) * s ** 2) - trunk * 0.5 * np.sin(np.pi * s) * rng.uniform(0.3, 1.2), out * np.sin(turn)], 1) + rng.normal(0, 0.05, (n, 3)) * trunk
        p.tube(line, thick * (1 - 0.72 * s ** 0.8), 7, WOOD[rng.integers(3)] * 0.85, np.full(n, 0.75))
        for _ in range(3):
            i, m = rng.integers(3, n - 1), 6
            q = np.linspace(0, 1, m)
            go = unit(np.array([math.cos(turn[i] + rng.normal(0, 0.8)), -rng.uniform(-0.2, 0.9), math.sin(turn[i] + rng.normal(0, 0.8))]))
            twig = line[i] + np.outer(q, go) * wide * rng.uniform(0.15, 0.55) + (rng.normal(0, 0.06, (m, 3)) * trunk).cumsum(0) * q[:, None]
            p.tube(twig, thick * 0.32 * (1 - 0.8 * q), 4, WOOD[rng.integers(3)] * 0.8, np.full(m, 0.75))
    for _ in range(90):                                                                       # and the fine ones, hanging
        n = 5
        (x, z), s = flat[rng.integers(spokes, spokes * (rings - 1))], np.linspace(0, 1, n)
        go = unit(np.array([x / wide * 0.8, -rng.uniform(0.2, 1.0), z / wide * 0.8]) + rng.normal(0, 0.45, 3))
        line = np.array([x, hang(x, z), z]) + np.outer(s, go) * trunk * rng.uniform(0.5, 2.0) + (rng.normal(0, 0.11, (n, 3)) * trunk).cumsum(0) * s[:, None]
        p.tube(line, trunk * rng.uniform(0.008, 0.022) * (1 - 0.7 * s), 3, WOOD[rng.integers(3)] * 0.7, np.full(n, 0.7))
    return p


def thicket(seed: int, canes: int, tall: float, wide: float) -> Floor:
    p = Floor(seed)
    p.thicket(canes, tall, wide)
    return p


def patches() -> dict[str, Floor]:
    t, o = TRUNK["roots"], TRUNK["rootsold"]
    return {
        "bed_a": bed(101, 120, 3, 5, 16, 6), "bed_b": bed(102, 70, 6, 7, 20, 4), "bed_c": bed(103, 170, 1, 2, 12, 3), "bed_d": bed(104, 40, 5, 8, 24, 10),
        "boughs_a": boughs(111, 1), "boughs_b": boughs(112, 2), "boughs_c": boughs(113, 3),
        "thicket_a": thicket(121, 17, 0.85, 1.3), "thicket_b": thicket(122, 24, 1.10, 1.6), "thicket_c": thicket(123, 12, 0.60, 1.1),
        "roots_a": roots(131, t, 6, (0.9, 1.9), (0.075, 0.125), 1), "roots_b": roots(132, t, 7, (0.7, 1.5), (0.06, 0.11), 1), "roots_c": roots(133, t, 5, (1.2, 2.3), (0.09, 0.14), 1),
        "plate_a": plate(151, t), "plate_b": plate(152, t),
        "rootsold_a": roots(141, o, 9, (1.8, 3.6), (0.16, 0.30), 2), "rootsold_b": roots(142, o, 7, (2.2, 4.4), (0.18, 0.32), 2),
    }


if __name__ == "__main__":
    made = patches()
    size = litter.write(OUT, made)
    print(", ".join("%s %d" % (n, p.triangles()) for n, p in made.items()), "| %d kB" % (size // 1024))
