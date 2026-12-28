#!/usr/bin/env python3
"""What lies about on the ground of the village and its roads: field stones, gravel, clods, straw, twigs and household scraps.

    python -I tools/forge/ground/litter.py [picture.png]

Writes assets/forged/world/ground_litter.glb: one mesh for each patch below, about a metre across, its middle on the ground at the origin.
src/world/dressing/ground_litter.gd lays the patches out, shaders/litter.gdshader draws them. A picture is a quick look at all of them.
Vertex colour: rgb the square root of the linear colour, a how open the place is to the sky. Texture coordinates: x tells a blade's edges
(-1 and 1; 0 on solid things) and y how much of the stone grain it takes; the second pair's x is how much of the colour is soil, which takes
the tone of the ground there. The tangent of a blade points to its edge, so that the shader can keep it a pixel wide. numpy only;
deterministic.
"""
from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[3] / "assets/forged/world/ground_litter.glb"
MUD = np.array([0.105, 0.078, 0.052])
STONES = np.array([[0.190, 0.165, 0.130], [0.130, 0.118, 0.100], [0.245, 0.215, 0.165], [0.100, 0.088, 0.070], [0.175, 0.140, 0.100]])   # warm greys: a neutral one stays pale beside a lantern
COLLAR = (0.45, 0.55, 0.8)                                                  # the earth round a stone, from the stone outwards, beside MUD
STRAW = np.array([[0.300, 0.220, 0.110], [0.230, 0.165, 0.080], [0.370, 0.285, 0.155], [0.165, 0.120, 0.065]])
WOOD = np.array([[0.110, 0.085, 0.062], [0.140, 0.112, 0.085], [0.085, 0.066, 0.050]])


def unit(v: np.ndarray) -> np.ndarray:
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def ball(level: int) -> tuple[np.ndarray, np.ndarray]:
    g = (1 + 5 ** 0.5) / 2
    p = [(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)]
    t = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    p = [unit(np.array(q, float)) for q in p]
    for _ in range(level):
        mid, new = {}, []

        def half(a: int, b: int) -> int:
            key = (min(a, b), max(a, b))
            if key not in mid:
                mid[key] = len(p)
                p.append(unit(p[a] + p[b]))
            return mid[key]

        for a, b, c in t:
            ab, bc, ca = half(a, b), half(b, c), half(c, a)
            new += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        t = new
    return np.array(p), np.array(t)


BALLS = [ball(0), ball(1), ball(2)]


class Patch:
    def __init__(self, seed: int) -> None:
        self.rng = np.random.default_rng(seed)
        self.pos, self.nor, self.col, self.uv, self.soil, self.tan, self.tri, self.count = [], [], [], [], [], [], [], 0
        self.taken: list[tuple[float, float, float]] = []

    def add(self, pos: np.ndarray, nor: np.ndarray, rgb: np.ndarray, sky: np.ndarray, uv: np.ndarray, tan: np.ndarray, tri: np.ndarray, soil: np.ndarray | float = 0.0) -> None:
        n = len(pos)
        self.pos.append(pos)
        self.nor.append(unit(nor))
        self.col.append(np.concatenate([np.sqrt(np.clip(np.broadcast_to(rgb, (n, 3)), 0, 1)), np.clip(np.broadcast_to(sky, (n,)), 0, 1)[:, None]], 1))
        self.uv.append(np.broadcast_to(uv, (n, 2)))
        self.tan.append(np.broadcast_to(tan, (n, 3)))
        self.soil.append(np.stack([np.broadcast_to(soil, (n,)), np.zeros(n)], 1))
        self.tri.append(tri + self.count)
        self.count += n

    def spot(self, reach: float, size: float, tight: float = 1.6) -> tuple[float, float]:
        """A free place, denser toward the middle."""
        for _ in range(60):
            r, a = reach * self.rng.random() ** (1 / tight), self.rng.uniform(0, math.tau)
            x, z = r * math.cos(a), r * math.sin(a)
            if all(math.hypot(x - q[0], z - q[1]) > (size + q[2]) * 0.92 for q in self.taken):
                break
        self.taken.append((x, z, size))
        return x, z

    def lump(self, x: float, z: float, size: float, rgb: np.ndarray, level: int, sharp: float, flat: float, sunk: float, muddy: float, bumps: float, grain: float) -> None:
        """A stone or a clod: a ball cut by a few planes with worn edges, part of it in the ground."""
        rng = self.rng
        d, tri = BALLS[level]
        planes = unit(rng.normal(size=(9, 3)))
        far = rng.uniform(0.62, 1.0, 9)
        reach = np.maximum(d @ planes.T, 1e-3) / far
        r = (np.sum(reach ** sharp, 1) + 0.9 ** sharp) ** (-1 / sharp)
        waves = unit(rng.normal(size=(5, 3))) * rng.uniform(2.0, 5.5, 5)[:, None]
        r = r * (1 + bumps * np.sin(d @ waves.T + rng.uniform(0, math.tau, 5)).mean(1) * 2)
        p = d * r[:, None] * np.array([1.0, flat, rng.uniform(0.62, 0.95)]) * size
        a, lean = rng.uniform(0, math.tau), rng.normal(0, 0.22, 2)
        p = p + np.stack([0 * p[:, 0], p[:, 0] * lean[0] + p[:, 2] * lean[1], 0 * p[:, 0]], 1)
        p = np.stack([p[:, 0] * math.cos(a) - p[:, 2] * math.sin(a), p[:, 1], p[:, 0] * math.sin(a) + p[:, 2] * math.cos(a)], 1)
        top = p[:, 1].max()
        p[:, 1] += top * (1 - 2 * sunk)
        keep = (p[tri][:, :, 1].max(1) > -0.004)
        tri = tri[keep]
        used = np.unique(tri)
        back = np.zeros(len(p), int)
        back[used] = np.arange(len(used))
        p, tri = p[used], back[tri]
        face = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
        nor = np.zeros_like(p)
        for k in range(3):
            np.add.at(nor, tri[:, k], face)
        if (nor * (p - p.mean(0))).sum() < 0:
            nor, tri = -nor, tri[:, ::-1]
        high = p[:, 1] / max(p[:, 1].max(), 1e-4)
        soiled = np.clip(1.15 - high / max(muddy, 0.01) + rng.normal(0, 0.12, len(p)), 0, 1)[:, None] if muddy > 0 else np.ones((len(p), 1)) * (muddy < 0)
        tone = rgb * rng.uniform(0.8, 1.2) * (1 + rng.normal(0, 0.05, (len(p), 1)))
        self.add(p + np.array([x, 0, z]), nor, tone * (1 - soiled) + MUD * soiled, 0.30 + 0.70 * np.clip(high * 1.5, 0, 1), np.array([0.0, grain]), np.zeros(3), tri, soiled[:, 0])
        if size > 0.03 and muddy > 0:
            self.collar(p[:, [0, 2]] + np.array([x, z]), p[:, 1], size)

    def collar(self, plan: np.ndarray, high: np.ndarray, size: float) -> None:
        """The wet earth pressed up round a stone: it closes the gap to the ground and lies in the stone's own shade."""
        rng, n = self.rng, 14
        low = plan[high < max(high.max() * 0.35, 0.004)]
        mid = low.mean(0)
        way = np.stack([np.cos(np.arange(n) / n * math.tau), np.sin(np.arange(n) / n * math.tau)], 1)
        foot = np.maximum(((low - mid) @ way.T).max(0), size * 0.3)
        rings = []
        for out, y in ((0.90, 0.012), (1.08, 0.006), (1.30, -0.008)):
            r = foot * out * (1 + rng.normal(0, 0.07 if out > 1 else 0.02, n))
            rings.append(np.stack([mid[0] + way[:, 0] * r, np.full(n, y) * (0.6 + size * 8) + (rng.normal(0, 0.002, n) if y > 0 else 0), mid[1] + way[:, 1] * r], 1))
        pos = np.concatenate(rings)
        slope = np.concatenate([way * k for k in (0.15, 0.45, 0.25)])
        nor = np.stack([slope[:, 0], np.ones(3 * n), slope[:, 1]], 1)
        i = np.arange(n)
        k = (i + 1) % n
        tri = np.concatenate([np.concatenate([np.stack([a + i, a + k, b + i], 1), np.stack([a + k, b + k, b + i], 1)]) for a, b in ((0, n), (n, 2 * n))])
        # dark and hardly drying: as pale as the dry mud it stood round the stone like the brim of a hat
        self.add(pos, nor, MUD * np.repeat(COLLAR, n)[:, None], np.repeat([0.25, 0.6, 1.0], n), np.array([0.0, 0.5]), np.zeros(3), tri, 0.35)

    def blade(self, line: np.ndarray, wide: np.ndarray, rgb: np.ndarray, fold: float) -> None:
        """A straw: two strips that meet in a low ridge."""
        way = unit(np.gradient(line, axis=0))
        side = unit(np.cross(way, np.array([0.0, 1.0, 0.0])))
        up = np.cross(side, way)
        n = len(line)
        left, right, mid = line - side * wide[:, None], line + side * wide[:, None], line + up * wide[:, None] * fold
        pos = np.concatenate([left, mid, right])
        nor = np.concatenate([up - side * 0.7, up, up + side * 0.7])
        i = np.arange(n - 1)
        quads = [np.stack([a + i, b + i, b + i + 1], 1) for a, b in ((0, n), (n, 2 * n))] + [np.stack([a + i, b + i + 1, a + i + 1], 1) for a, b in ((0, n), (n, 2 * n))]
        uv = np.repeat(np.array([[-1.0, 0.0], [0.0, 0.0], [1.0, 0.0]]), n, 0)
        tone = rgb * self.rng.uniform(0.75, 1.2) * np.tile(1 + 0.12 * np.sin(np.arange(n) * 2.1 + self.rng.uniform(0, 6)), 3)[:, None]
        sky = np.tile(np.clip(0.55 + line[:, 1] / 0.03, 0.5, 1.0), 3)
        self.add(pos, nor, tone, sky, uv, np.repeat(side[None], 3, 0).reshape(-1, 3), np.concatenate(quads))

    def straw(self, x: float, z: float, a: float, long: float, rgb: np.ndarray, lift: float) -> None:
        rng = self.rng
        parts = 5 if long > 0.16 else 4
        s = np.linspace(-0.5, 0.5, parts)
        kink = rng.choice([0.0, 0.0, 0.5, -0.7]) * np.maximum(s, 0)
        bend = rng.normal(0, 0.10) * (s * s - 0.08)
        u, v = s * long, (bend + kink * 0.5) * long
        y = 0.004 + lift * (0.5 + s * rng.choice([-1, 1])) + rng.uniform(0, 0.010) * (1 - 4 * s * s)
        line = np.stack([x + u * math.cos(a) - v * math.sin(a), y, z + u * math.sin(a) + v * math.cos(a)], 1)
        self.blade(line, np.full(parts, rng.uniform(0.0016, 0.0027)) * np.r_[0.8, np.ones(parts - 2), 0.7], rgb, 0.8)

    def stick(self, x: float, z: float, a: float, long: float, thick: float, rgb: np.ndarray, forks: int, lift: float = 0.0) -> None:
        rng = self.rng
        n, sides = (6, 5) if thick > 0.004 else (4, 3)
        s = np.linspace(0, 1, n)
        wander = np.cumsum(rng.normal(0, 0.055, n)) * long
        line = np.stack([x + s * long * math.cos(a) - wander * math.sin(a), thick * 0.6 + lift * s + np.abs(rng.normal(0, 0.05, n)) * long * 0.25,
                         z + s * long * math.sin(a) + wander * math.cos(a)], 1)
        r = thick * (1 - 0.62 * s)
        way = unit(np.gradient(line, axis=0))
        side = unit(np.cross(way, np.array([0.0, 1.0, 0.0])))
        up = np.cross(side, way)
        ang = np.arange(sides) / sides * math.tau + 0.4
        out = np.cos(ang)[None, :, None] * side[:, None] + np.sin(ang)[None, :, None] * up[:, None]
        pos = (line[:, None] + out * (r[:, None, None] * (1 + rng.normal(0, 0.10, (n, sides, 1))))).reshape(-1, 3)
        i, k = np.meshgrid(np.arange(n - 1), np.arange(sides), indexing="ij")
        i, k = i.ravel(), k.ravel()
        k2 = (k + 1) % sides
        A, B, C, D = i * sides + k, i * sides + k2, (i + 1) * sides + k, (i + 1) * sides + k2
        tri = np.concatenate([np.stack([A, C, B], 1), np.stack([B, C, D], 1), np.stack([np.zeros(sides - 2, int), np.arange(1, sides - 1), np.arange(2, sides)], 1)])
        face = np.cross(pos[tri[0, 1]] - pos[tri[0, 0]], pos[tri[0, 2]] - pos[tri[0, 0]])
        if face @ out.reshape(-1, 3)[tri[0, 0]] < 0:
            tri = tri[:, ::-1]
        flat = out.reshape(-1, 3)
        sky = np.clip(0.45 + 0.55 * (flat[:, 1] * 0.5 + 0.5) + pos[:, 1] * 4, 0, 1)
        tone = rgb * rng.uniform(0.8, 1.2) * (1 + rng.normal(0, 0.10, (len(pos), 1)))
        self.add(pos, flat, tone, sky, np.array([0.0, 0.35]), np.zeros(3), tri)
        for _ in range(forks):
            j = rng.integers(1, n - 1)
            self.stick(line[j, 0], line[j, 2], a + rng.choice([-1, 1]) * rng.uniform(0.5, 1.0), long * rng.uniform(0.25, 0.5), r[j] * 0.7, rgb, 0, lift * s[j] + rng.uniform(0, 0.02))

    def sherd(self, x: float, z: float, size: float, rgb: np.ndarray) -> None:
        """A piece of a broken pot: a bent plate with an uneven rim."""
        rng = self.rng
        n = 7
        ang = np.sort(rng.uniform(0, math.tau, n))
        ring = np.stack([np.cos(ang), np.sin(ang)], 1) * rng.uniform(0.6, 1.0, (n, 1)) * size
        flat = np.concatenate([[[0.0, 0.0]], ring])
        a, lean, thick = rng.uniform(0, math.tau), rng.normal(0, 0.25), 0.0045
        y = -(flat[:, 0] ** 2) * 5.0 + lean * flat[:, 1]
        top = np.stack([flat[:, 0] * math.cos(a) - flat[:, 1] * math.sin(a) + x, y - y.min() + thick, flat[:, 0] * math.sin(a) + flat[:, 1] * math.cos(a) + z], 1)
        nor = np.stack([10 * flat[:, 0] * math.cos(a), np.ones(n + 1), 10 * flat[:, 0] * math.sin(a)], 1)
        i = np.arange(1, n + 1)
        k = np.r_[i[1:], 1]
        self.add(top, nor, rgb, 0.9, np.array([0.0, 0.25]), np.zeros(3), np.stack([0 * i, k, i], 1))
        edge = np.concatenate([top[1:], top[1:] - np.array([0, thick * 1.6, 0])])
        out = unit(np.concatenate([top[1:] - top[0]] * 2) * np.array([1.0, 0.0, 1.0]))
        q, w = np.arange(n), np.r_[np.arange(1, n), 0]
        self.add(edge, out, rgb * 0.7, 0.5, np.array([0.0, 0.25]), np.zeros(3), np.concatenate([np.stack([q, w, q + n], 1), np.stack([w, w + n, q + n], 1)]))

    def bone(self, x: float, z: float, a: float, long: float, thick: float, rgb: np.ndarray) -> None:
        """A picked bone: a shaft with a knob at each end."""
        d, tri = BALLS[1]
        s = d[:, 0]
        r = thick * (0.62 + 1.1 * np.abs(s) ** 3.0)
        p = np.stack([np.sign(s) * np.abs(s) ** 0.75 * long * 0.5, d[:, 1] / np.maximum(np.hypot(d[:, 1], d[:, 2]), 0.25) * r, d[:, 2] / np.maximum(np.hypot(d[:, 1], d[:, 2]), 0.25) * r], 1)
        p[:, 1] += thick * 0.8 + 0.05 * long * (1 - 4 * (p[:, 0] / long) ** 2)
        q = np.stack([p[:, 0] * math.cos(a) - p[:, 2] * math.sin(a) + x, p[:, 1], p[:, 0] * math.sin(a) + p[:, 2] * math.cos(a) + z], 1)
        nor = np.stack([-d[:, 2] * math.sin(a) + 0.3 * d[:, 0] * math.cos(a), d[:, 1], d[:, 2] * math.cos(a) + 0.3 * d[:, 0] * math.sin(a)], 1)
        self.add(q, nor, rgb, 0.45 + 0.55 * np.clip(d[:, 1] * 0.5 + 0.7, 0, 1), np.array([0.0, 0.3]), np.zeros(3), tri)

    def triangles(self) -> int:
        return sum(len(t) for t in self.tri)


def stones(seed: int, big: int, small: int, pebbles: int, reach: float) -> Patch:
    p = Patch(seed)
    for _ in range(big):
        size = p.rng.uniform(0.055, 0.105)
        p.lump(*p.spot(reach * 0.75, size), size, STONES[p.rng.integers(5)], 2, 11.0, p.rng.uniform(0.5, 0.8), p.rng.uniform(0.3, 0.55), 0.5, 0.05, 1.0)
    for _ in range(small):
        size = p.rng.uniform(0.020, 0.048)
        p.lump(*p.spot(reach, size), size, STONES[p.rng.integers(5)], 1, 8.0, p.rng.uniform(0.55, 0.85), p.rng.uniform(0.25, 0.5), 0.35, 0.05, 1.0)
    for _ in range(pebbles):
        size = p.rng.uniform(0.007, 0.017)
        p.lump(*p.spot(reach * 1.15, size, 1.9), size, STONES[p.rng.integers(5)], 0, 7.0, 0.75, p.rng.uniform(0.15, 0.4), 0.2, 0.03, 0.6)
    return p


def clods(seed: int, big: int, crumbs: int, reach: float) -> Patch:
    p = Patch(seed)
    for _ in range(big):
        size = p.rng.uniform(0.028, 0.070)
        p.lump(*p.spot(reach, size), size, MUD * 1.12, 2 if size > 0.06 else 1, 4.5, p.rng.uniform(0.45, 0.65), p.rng.uniform(0.3, 0.5), -1.0, 0.16, 0.8)
    for _ in range(crumbs):
        size = p.rng.uniform(0.006, 0.020)
        p.lump(*p.spot(reach * 1.2, size, 1.8), size, MUD * 1.15, 0, 4.5, 0.7, 0.3, -1.0, 0.12, 0.5)
    return p


def straws(seed: int, many: int, reach: float) -> Patch:
    p = Patch(seed)
    lie = p.rng.uniform(0, math.tau)                                            # most of a wisp points one way
    tufts = p.rng.normal(0, reach * 0.42, (4, 2))
    for i in range(many):
        c = tufts[p.rng.integers(4)] if p.rng.random() < 0.75 else np.zeros(2)
        x, z = c + p.rng.normal(0, reach * 0.24, 2)
        a = lie + p.rng.normal(0, 0.5) if p.rng.random() < 0.55 else p.rng.uniform(0, math.tau)
        p.straw(x, z, a, p.rng.uniform(0.07, 0.30), STRAW[p.rng.choice(4, p=[0.35, 0.3, 0.15, 0.2])], p.rng.uniform(0, 0.02) if i % 3 == 0 else 0.0)
    return p


def twigs(seed: int, many: int, reach: float) -> Patch:
    p = Patch(seed)
    for i in range(many):
        x, z = p.rng.normal(0, reach * 0.5, 2)
        big = i < 2
        p.stick(x, z, p.rng.uniform(0, math.tau), p.rng.uniform(0.22, 0.45) if big else p.rng.uniform(0.07, 0.2), p.rng.uniform(0.0055, 0.009) if big else p.rng.uniform(0.002, 0.004),
                WOOD[p.rng.integers(3)], 2 if big else int(p.rng.random() < 0.4))
    return p


def scraps(seed: int) -> Patch:
    p = straws(seed, 14, 0.4)
    clay = np.array([0.170, 0.095, 0.062])
    for _ in range(5):
        p.sherd(*p.spot(0.42, 0.03), p.rng.uniform(0.014, 0.034), clay * p.rng.uniform(0.7, 1.15))
    old = np.array([0.300, 0.270, 0.210])
    for long, thick in ((0.105, 0.0065), (0.075, 0.005), (0.05, 0.004)):
        p.bone(*p.spot(0.4, 0.04), p.rng.uniform(0, math.tau), long, thick, old * p.rng.uniform(0.8, 1.1))
    for _ in range(7):
        size = p.rng.uniform(0.008, 0.026)
        p.lump(*p.spot(0.5, size), size, STONES[p.rng.integers(5)], 0, 7.0, 0.7, 0.3, 0.3, 0.04, 0.8)
    return p


def patches() -> dict[str, Patch]:
    return {
        "stones_a": stones(11, 2, 8, 14, 0.50), "stones_b": stones(12, 1, 10, 18, 0.48), "stones_c": stones(13, 3, 7, 10, 0.58),
        "gravel_a": stones(21, 0, 7, 44, 0.58), "gravel_b": stones(22, 0, 10, 32, 0.50),
        "clods_a": clods(31, 7, 24, 0.52), "clods_b": clods(32, 5, 32, 0.60),
        "straw_a": straws(41, 60, 0.60), "straw_b": straws(42, 40, 0.75), "straw_c": straws(43, 84, 0.50),
        "twigs_a": twigs(51, 10, 0.55), "twigs_b": twigs(52, 15, 0.65),
        "scraps_a": scraps(61),
    }


def write(path: Path, things: dict[str, Patch]) -> int:
    blob, views, accs, meshes = bytearray(), [], [], []

    def push(a: np.ndarray, kind: str, comp: int, target: int, bounds: bool = False, whole: bool = False) -> int:
        while len(blob) % 4:
            blob.append(0)
        raw = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob.extend(raw)
        accs.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind, **({"normalized": True} if whole else {}),
                     **({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if bounds else {})})
        return len(accs) - 1

    for name, p in things.items():
        pos, nor, col, uv, soil, tan = (np.concatenate(x) for x in (p.pos, p.nor, p.col, p.uv, p.soil, p.tan))
        side = np.where(np.linalg.norm(tan, axis=1, keepdims=True) > 0.5, tan, unit(np.cross(nor, np.array([0.31, 0.17, 0.93]))))
        prim = {"attributes": {"POSITION": push(pos.astype(np.float32), "VEC3", 5126, 34962, True), "NORMAL": push(nor.astype(np.float32), "VEC3", 5126, 34962),
                               "TANGENT": push(np.concatenate([side, np.ones((len(pos), 1))], 1).astype(np.float32), "VEC4", 5126, 34962),
                               "TEXCOORD_0": push(uv.astype(np.float32), "VEC2", 5126, 34962), "TEXCOORD_1": push(soil.astype(np.float32), "VEC2", 5126, 34962),
                               "COLOR_0": push(np.round(col * 255).astype(np.uint8), "VEC4", 5121, 34962, whole=True)},
                "indices": push(np.concatenate(p.tri).astype(np.uint16).reshape(-1, 1), "SCALAR", 5123, 34963), "material": 0}
        meshes.append({"name": name, "primitives": [prim]})
    while len(blob) % 4:
        blob.append(0)
    j = {"asset": {"version": "2.0", "generator": "tools/forge/ground/litter.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(meshes)))}],
         "nodes": [{"mesh": i, "name": m["name"]} for i, m in enumerate(meshes)], "meshes": meshes, "materials": [{"name": "litter", "doubleSided": True, "pbrMetallicRoughness": {"roughnessFactor": 0.9, "metallicFactor": 0.0}}],
         "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    return path.stat().st_size


if __name__ == "__main__":
    made = patches()
    size = write(OUT, made)
    print(", ".join("%s %d" % (n, p.triangles()) for n, p in made.items()), "| %d kB" % (size // 1024))
