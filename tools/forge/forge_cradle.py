"""The village's rocking cradle: hewn boards pegged to four posts on two rockers, straw in it, and a coarse blanket, over the infant or thrown back.

    python tools/gd.py forge tools/forge/forge_cradle.py content_src/models/cradle/village_cradle.json
    (or, with bpy from pip: python3 tools/forge/forge_cradle.py -- content_src/models/cradle/village_cradle.json)

Writes assets/forged/props/village_cradle.glb (wood and straw), village_cradle_blanket.glb and village_cradle_blanket_empty.glb, and
village_cradle.json with the measures. Deterministic: seeded noise, and a blanket laid down by a small cloth solver of its own.
Space here: Godot's (x across, y up, z along the cradle, the head at -z), metres, the origin on the ground under the middle.
"""
from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402

CREASE = .042                          # how much longer or shorter than woven a stitch of the old blanket is
WOOD, STRAW, STRAW_BED, WOOL = "mat_cradle_wood", "mat_inn_straw", "mat_inn_straw_trodden", "mat_cradle_blanket"


# ------------------------------------------------------------------------------------------------------------------ meshes
class Mesh:
    def __init__(self) -> None:
        self.v, self.f, self.uv, self.mat = [], [], [], []

    def add(self, v, faces, uv, mat: str) -> None:
        """`faces`: tuples of indices into v; `uv`: per vertex of v, or per face a tuple of uvs."""
        n = len(self.v)
        self.v += [tuple(map(float, p)) for p in v]
        for k, f in enumerate(faces):
            self.f.append(tuple(n + i for i in f))
            self.uv.append([uv[k][j] for j in range(len(f))] if isinstance(uv, list) else [tuple(uv[i]) for i in f])
            self.mat.append(mat)

    def to_object(self, name: str, sharp_deg: float):
        me = bpy.data.meshes.new(name)
        me.from_pydata([(x, -z, y) for x, y, z in self.v], [], self.f)       # Blender's z is up
        layer = me.uv_layers.new(name="UVMap")
        k = 0
        for uv in self.uv:
            for u in uv:
                layer.data[k].uv = (float(u[0]), float(u[1]))
                k += 1
        names = sorted(set(self.mat))
        for m in names:
            me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        me.polygons.foreach_set("material_index", [names.index(m) for m in self.mat])
        me.polygons.foreach_set("use_smooth", [True] * len(self.f))
        me.set_sharp_from_angle(angle=math.radians(sharp_deg))
        me.validate()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def wander(rng, n: int, much: float, rough: float = .55) -> np.ndarray:
    """n values that wander about 0, never far from the last."""
    w = np.zeros(n)
    for octave in range(3):
        k = 3 + 3 * octave
        w += np.interp(np.linspace(0, k, n), np.arange(k + 1), rng.normal(0, 1, k + 1)) * rough ** octave
    return w * much


def turn(a, b, c) -> np.ndarray:
    """Columns: where the board's length, width and thickness go."""
    return np.stack([np.array(x, float) / np.linalg.norm(x) for x in (a, b, c)], 1)


def board(m: Mesh, rng, at, axes, size, tile: float, wear: float = 1.0, low=None, high=None, across: int = 4, step: float = .06,
          splay: float = 0.0, tip: float = 0.0) -> None:
    """A hewn board, `size` = length, width, thickness, its middle at `at`. The faces keep the bites of the axe, the edges are worn round and
    wander, the ends are cut askew. `low`, `high`: functions of -1 .. 1 along the length that give the two edges of the width. `splay`: how much longer
    each end gets per metre of width; `tip`: the last this many metres are cut away to a blunt point."""
    L, W, T = size
    nl = max(int(round(L / step)), 3) + 1
    t = np.linspace(-1, 1, nl)
    if tip:
        t = np.append(t, 1.0)
        t[-2] = 1 - 2 * tip / L
        nl += 1
    lo = np.array([low(x) for x in t]) if low else np.full(nl, -W / 2)
    hi = np.array([high(x) for x in t]) if high else np.full(nl, W / 2)
    lo, hi = lo + wander(rng, nl, .0022 * wear), hi + wander(rng, nl, .0022 * wear)
    r = min(T * .32, .006)
    # once round the section: along the outer face, over the upper edge, back along the inner one, over the lower edge
    face = np.linspace(0, 1, across)
    ring = [(f, 1, 0) for f in face] + [(1, .0, 1)] + [(f, -1, 0) for f in face[::-1]] + [(0, .0, -1)]
    nr = len(ring)
    bite = {s: np.stack([wander(rng, nl, .0019 * wear, .8) for _ in face], 1) for s in (1, -1)}
    v, uv = [], []
    seam = rng.random(2) * 3
    skew = rng.normal(0, .004, 2)
    for i in range(nl):
        w0, w1 = lo[i] + r, hi[i] - r
        around = 0.0
        last = None
        for j, (f, side, edge) in enumerate(ring):
            y = w0 + (w1 - w0) * f + edge * r
            z = side * T / 2
            if edge == 0:
                k = int(round(f * (across - 1)))
                z += side * bite[side][i, k]
            x = t[i] * L / 2 + (skew[0] * (y / max(W, .01)) + rng.normal(0, .0008) if i in (0, nl - 1) else 0)
            if tip and i == nl - 1:
                y, z = y * .62, z * .62
            p = np.array([x + t[i] * splay * y, y, z])
            around += np.linalg.norm(p[1:] - last[1:]) if last is not None else 0.0
            last = p
            v.append(np.array(at) + axes @ p)
            uv.append((seam[0] + around / tile, seam[1] + x / tile))
    faces, fuv = [], []
    whole = 2 * (W + T) / tile
    for i in range(nl - 1):
        for j in range(nr):
            a, b = i * nr + j, i * nr + (j + 1) % nr
            faces.append((a, b, b + nr, a + nr))
            q = [uv[a], uv[b], uv[b + nr], uv[a + nr]]
            if j == nr - 1:
                q = [q[0], (q[0][0] + .01 / tile, q[1][1]), (q[3][0] + .01 / tile, q[2][1]), q[3]]
            fuv.append(q)
    for i, flip in ((0, True), (nl - 1, False)):
        idx = [i * nr + j for j in range(nr)]
        # the end grain: quads across the thickness
        for k in range(across - 1):
            q = (idx[k], idx[k + 1], idx[nr - 3 - k], idx[nr - 2 - k])
            q = q if not flip else q[::-1]
            faces.append(q)
            fuv.append([(seam[1] + (axes.T @ (v[c] - np.array(at)))[1] / tile * .5, seam[0] + (axes.T @ (v[c] - np.array(at)))[2] / tile * .2) for c in q])
        for q in ((idx[across - 1], idx[across], idx[across + 1]), (idx[nr - 2], idx[nr - 1], idx[0])):
            q = q if not flip else q[::-1]
            faces.append(q)
            fuv.append([(seam[1], seam[0]), (seam[1] + .01, seam[0]), (seam[1], seam[0] + .01)])
    if np.linalg.det(axes) > 0:
        faces, fuv = [f[::-1] for f in faces], [u[::-1] for u in fuv]
    m.add(v, faces, fuv, WOOD)


def peg(m: Mesh, rng, at, way, radius: float, out: float, tile: float) -> None:
    """The cut end of an oak peg that stands a little out of the wood."""
    n = 6
    d = np.array(way, float) / np.linalg.norm(way)
    a = np.cross(d, [0, 1, 0] if abs(d[1]) < .9 else [1, 0, 0])
    a /= np.linalg.norm(a)
    b = np.cross(d, a)
    ph = rng.random() * 6
    ring = [a * math.cos(ph + math.tau * k / n) + b * math.sin(ph + math.tau * k / n) for k in range(n)]
    v = [np.array(at) + r * radius * 1.05 - d * .004 for r in ring] + [np.array(at) + r * radius * .9 + d * (out + rng.normal(0, .0007)) for r in ring]
    faces = [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)] + [tuple(range(n, 2 * n))]
    s = rng.random(2)
    m.add(v, faces, np.array([(s[0] + (p @ a) / tile, s[1] + (p @ b) / tile) for p in v]), WOOD)


# ------------------------------------------------------------------------------------------------------------------ the cradle
class Cradle:
    def __init__(self, p: dict) -> None:
        self.p = p
        self.rng = np.random.default_rng(p["seed"])
        self.half = p["length"] / 2
        self.slope = (p["top_half_width"] - p["bottom_half_width"]) / (p["side_top"] - p["floor"])

    def wall(self, y):
        """Half the inner width at the height y."""
        return self.p["bottom_half_width"] + (y - self.p["floor"]) * self.slope - self.p["board"]

    def wood(self) -> Mesh:
        p, rng, m, tile = self.p, self.rng, Mesh(), self.p["wood_tile"]
        t = p["board"]
        lean = np.array([self.slope, 1.0, 0]) / math.hypot(self.slope, 1)
        zp = self.half - p["post"] / 2                                       # the posts' middle
        for sx in (1, -1):
            up, off = lean * [sx, 1, 1], np.array([lean[1] * sx, -lean[0], 0])
            foot = np.array([sx * p["bottom_half_width"], p["floor"], 0])
            for z, top in ((-zp, p["head_post"]), (zp, p["foot_post"])):
                long = (top - .055) / lean[1]
                mid = foot + up * ((top + .055) / 2 - p["floor"]) / lean[1] - off * (t + p["post"] * .5) + [0, 0, z]
                board(m, rng, mid, turn(up, [0, 0, 1], off), (long, p["post"], p["post"]), tile, 1.5, across=3, step=.05, tip=.013)
            # two boards a side, not quite of one width, with daylight between them
            high = (p["side_top"] - p["floor"]) / lean[1]
            part, gap = .47 + .06 * rng.random(), .0022
            for lo, hi in ((-.004, high * part - gap / 2), (high * part + gap / 2, high)):
                sag = rng.normal(0, .003)
                board(m, rng, foot + up * (lo + hi) / 2 - off * t * .5 + [0, 0, rng.normal(0, .003)], turn([0, 0, 1], up, off),
                      (p["length"] + .012 + rng.normal(0, .004), hi - lo, t), tile, 1.3,
                      high=(lambda x, h=(hi - lo) / 2, s=sag: h - s - .007 * x * x) if hi == high else None)
                for z in (-zp, zp):
                    for k in ((.32, .72) if hi - lo > .1 else (.5,)):
                        peg(m, rng, foot + up * (lo + (hi - lo) * k + rng.normal(0, .004)) + [0, 0, z + rng.normal(0, .003)], off, .0058, .004, tile)
        # head and foot: boards laid across, pegged to the posts from outside
        for s, top, arch in ((-1, p["head_top"], .035), (1, p["foot_top"], .012)):
            y0 = p["floor"] - .004
            heights = np.array([0, .36, 1.0]) * (top - y0) + y0
            for lo, hi in zip(heights[:-1], heights[1:]):
                mid = (lo + hi) / 2 + .002
                w = lambda y: self.p["bottom_half_width"] + (y - self.p["floor"]) * self.slope - .002
                L = 2 * w(mid) + .010
                last = hi == heights[-1]
                h = (hi - lo) / 2 - .002
                board(m, rng, [rng.normal(0, .002), mid, s * (self.half + t * .55)], turn([1, 0, 0], [0, 1, 0], [0, 0, s]), (L, hi - lo, t), tile, 1.3, splay=self.slope,
                      high=(lambda x, h=h, a=arch: h + a * (1 - abs(x) ** 2.2) - .4 * a) if last else None)
                for sx in (-1, 1):
                    for k in (.3, .7) if hi - lo > .1 else (.5,):
                        y = lo + (hi - lo) * k
                        peg(m, rng, [sx * (w(y) - .026) + rng.normal(0, .002), y, s * (self.half + t * 1.05)], [0, 0, s], .0058, .004, tile)
        # the floor, and the two rockers it stands on
        for sx in (-1, 1):
            w = p["bottom_half_width"] - .004
            board(m, rng, [sx * w / 2, p["floor"] - .008, rng.normal(0, .004)], turn([0, 0, 1], [1, 0, 0], [0, 1, 0]), (p["length"] - .02, w - .004, .015), tile, 1.0)
        R, half = p["rocker_radius"], p["rocker_length"] / 2
        for z in (-zp, zp):
            arc = lambda x: R - math.sqrt(R * R - (x * half) ** 2)
            board(m, rng, [0, 0, z], turn([1, 0, 0], [0, 1, 0], [0, 0, 1]), (2 * half, .09, .036), tile, .55, step=.042, across=3,
                  low=lambda x: arc(x) + .0012, high=lambda x: p["floor"] - .016 - .012 * max(abs(x) - .55, 0) / .45 + arc(max(abs(x) - .5, 0)) * .75)
        return m

    # ---- straw
    def bed(self, x, z, child: bool = False) -> np.ndarray:
        """How high the straw lies: up the walls, sunk in the middle where the child lies, higher under the head."""
        p = self.p
        side = np.abs(x) / self.wall(p["straw"])
        end = np.abs(z) / self.half
        h = p["straw"] - .018 + .034 * np.clip(side, 0, 1.2) ** 2.4 + .016 * np.clip(end, 0, 1.1) ** 5
        h = h + .010 * np.exp(-((z + .24) / .09) ** 2)
        return h + .0045 * np.sin(41 * x + 9 * np.sin(23 * z)) * np.sin(37 * z + 5 * np.sin(31 * x)) + .003 * np.sin(97 * x + 61 * z)

    def straw(self, m: Mesh) -> None:
        p = self.p
        rng = np.random.default_rng(p["seed"] + 1)
        nx, nz = 11, 25
        g = [(i, j) for j in range(nz) for i in range(nx)]
        v = []
        for i, j in g:
            z = (j / (nz - 1) * 2 - 1) * (self.half + .003)
            x = (i / (nx - 1) * 2 - 1) * (self.wall(p["straw"] + .022) + .004)
            if 0 < i < nx - 1 and 0 < j < nz - 1:
                x, z = x + rng.normal(0, .004), z + rng.normal(0, .005)
            v.append((x, float(self.bed(np.array(x), np.array(z))) + rng.normal(0, .003), z))
        faces = []
        for j in range(nz - 1):
            for i in range(nx - 1):
                a = j * nx + i
                q = (a, a + nx, a + nx + 1, a + 1)
                faces += [(q[0], q[1], q[2]), (q[0], q[2], q[3])] if rng.random() < .5 else [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
        m.add(v, faces, np.array([(a[0] * 4, a[2] * 4) for a in v]), STRAW_BED)
        for k in range(p["stalks"]):
            over = k < p["stalks_over"]                                      # some hang over the rim, or look out between the boards
            long = rng.uniform(.05, .15)
            a = rng.uniform(0, math.tau)
            z = rng.uniform(-1, 1) * (self.half - .03)
            x = rng.uniform(-1, 1) * (self.wall(p["straw"]) - .012)
            if over:
                s = rng.choice([-1, 1])
                x = s * (self.wall(p["straw"]) - .015)
                a = rng.normal(0, .8) + (math.pi if s < 0 else 0)
            under = z > p["thrown_z"] + .01                # where the blanket lies the straw is pressed flat
            if under and (rng.random() < .5 if over else abs(x) < .115):
                continue
            d = np.array([math.cos(a), 0, math.sin(a)])
            side = np.array([-d[2], 0, d[0]]) * rng.uniform(.0011, .0019)
            pts = []
            for u in (-.5, .05, .5):
                q = np.array([x, 0, z]) + d * long * u
                lim = self.wall(p["straw"] + .02) - .004
                if not over:
                    q[0] = np.clip(q[0], -lim, lim)
                q[2] = np.clip(q[2], -self.half + .006, self.half - .006)
                q[1] = float(self.bed(np.clip(q[0], -lim, lim), q[2])) + .003 + (rng.uniform(0, .006) + (.02 * max(u, 0) if not over else 0) if not under else 0)
                pts.append(q)
            if over:                                                         # up along the board
                w = abs(pts[2][0]) - self.wall(p["straw"])
                pts[2][1] += max(w, 0) * .6 + rng.uniform(0, .014)
                pts[2][0] = np.sign(pts[2][0]) * min(abs(pts[2][0]), self.wall(pts[2][1]) - .003)
                pts[1][0] = np.sign(pts[1][0]) * min(abs(pts[1][0]), self.wall(pts[1][1]) - .004)
            v = [c for q in pts for c in (q - side, q + side)]
            f = [(0, 1, 3, 2), (2, 3, 5, 4)]
            n = np.cross(v[1] - v[0], v[2] - v[0])
            if n[1] < 0:
                f = [q[::-1] for q in f]
            m.add(v, f, np.zeros((6, 2)), STRAW)

    # ---- the blanket
    def lay(self, across: float, along: float, z0: float, z1: float, child, seed: int, nx: int = 41, nz: int = 33) -> np.ndarray:
        """A cloth `across` x `along` metres let down between the boards from z0 to z1, over the straw and the child: position based, no speed kept."""
        rng = np.random.default_rng(seed)
        u, w = np.linspace(-.5, .5, nx), np.linspace(0, 1, nz)
        X = np.zeros((nz, nx, 3))
        X[..., 0] = u[None] * 2 * (self.wall(.30) - .012)
        X[..., 1] = .37 + rng.normal(0, .004, (nz, nx))
        X[..., 2] = z0 + (z1 - z0) * w[:, None]
        X += rng.normal(0, .002, X.shape)
        rx, rz = across / (nx - 1), along / (nz - 1)
        rd = math.hypot(rx, rz)
        # old wool has set in creases: each stitch is a little longer or shorter than it should be, in streaks
        crease = lambda: np.array([wander(rng, nx, CREASE, .9) for _ in range(nz)]) * .6 + np.array([wander(rng, nz, CREASE, .9) for _ in range(nx)]).T
        # pairs that share no vertex are solved together
        pairs = []
        J, I = np.meshgrid(np.arange(nz), np.arange(nx), indexing="ij")
        for dj, di, rest, stiff in ((0, 1, rx, 1.0), (1, 0, rz, 1.0), (1, 1, rd, .35), (1, -1, rd, .35), (0, 2, 2 * rx, .12), (2, 0, 2 * rz, .12)):
            field = rest * (1 + np.clip(crease(), -.12, .16))
            ok = (J + dj < nz) & (I + di < nx) & (I + di >= 0)
            phase = (I // max(abs(di), 1)) % 2 if dj == 0 else (J // max(dj, 1)) % 2
            for part in (0, 1):
                k = ok & (phase == part)
                pairs.append((J[k], I[k], J[k] + dj, I[k] + di, field[k][:, None], stiff, stiff < .2))
        old = X.copy()
        for step in range(self.p["cloth_steps"]):
            V = (X - old) * (.96 if step < self.p["cloth_steps"] * .7 else .85)
            old = X.copy()
            X = X + V + np.array([0, -.00035, 0])
            for _ in range(6):
                for j0, i0, j1, i1, rest, stiff, bends in pairs:
                    d = X[j1, i1] - X[j0, i0]
                    n = np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
                    s = np.where(n < rest * .75, stiff, 0) if bends else stiff      # only against a crease too sharp for the wool
                    c = d * ((n - rest) / n * .5 * s)
                    X[j0, i0] += c
                    X[j1, i1] -= c
                X[..., 2] = np.maximum(X[..., 2], z0 - .006)                  # what is too long stands in folds, it does not creep to the face
                self.keep_out(X, child)
            low = X[..., 1] - self.floor_at(X) < (.015 if child is not None else .035)
            old[low] = old[low] * .35 + X[low] * .65                          # wool on straw does not slide
        for _ in range(2):                        # the wool is thick: no crease is a knife's edge
            Y = X.copy()
            Y[1:-1, 1:-1] = X[1:-1, 1:-1] * .4 + (X[:-2, 1:-1] + X[2:, 1:-1] + X[1:-1, :-2] + X[1:-1, 2:]) * .15
            X = Y
            self.keep_out(X, child)
        return X

    def floor_at(self, X) -> np.ndarray:
        return self.bed(np.clip(X[..., 0], -.2, .2), np.clip(X[..., 2], -self.half, self.half))

    @staticmethod
    def folds(X, over: bool) -> np.ndarray:
        """Where the wool does not lie down but stands in folds, metres: low ones across the child, high ones where it was thrown back."""
        x, z = X[..., 0], X[..., 2]
        ridge = lambda t: np.maximum(np.sin(t), 0) ** 1.6
        if over:
            return .0065 * ridge(52 * z + 16 * x + 1.4 * np.sin(17 * x + 1)) * (.55 + .45 * np.sin(19 * z + 11 * x)) + .005 * ridge(33 * x - 24 * z + 2 * np.sin(21 * z))
        return .026 * ridge(24 * x + 13 * z + .9 * np.sin(19 * z)) * (.6 + .4 * np.sin(13 * z + 2)) + .019 * ridge(34 * z - 15 * x + 1.2 * np.sin(23 * x) + 2) \
            + .006 * ridge(61 * x + 40 * z)

    def keep_out(self, X, child) -> None:
        thick = self.p["blanket_thick"] + self.folds(X, child is not None)
        lim = self.wall(X[..., 1]) - thick - .002
        X[..., 0] = np.clip(X[..., 0], -lim, lim)
        X[..., 2] = np.clip(X[..., 2], -self.half + .02, self.half - .012)
        if child is not None:
            zs, e = child
            c = np.stack([np.interp(X[..., 2], zs, e[:, k], 0, 0) for k in range(4)], -1)
            a, b = c[..., 2] + thick, c[..., 3] + thick
            q = np.stack([(X[..., 0] - c[..., 0]) / a, (X[..., 1] - c[..., 1]) / b], -1)
            r = np.linalg.norm(q, axis=-1)
            hit = (r < 1) & (c[..., 2] > .008)
            k = np.where(hit, 1 / np.maximum(r, .05), 1.0)
            X[..., 0] = c[..., 0] + q[..., 0] * k * a
            X[..., 1] = c[..., 1] + q[..., 1] * k * b
        X[..., 1] = np.maximum(X[..., 1], self.floor_at(X) + thick + (0 if child is not None else .005))

    def cloth_mesh(self, X: np.ndarray, fold: int, tile: float) -> Mesh:
        """The laid cloth as a mesh with a turned-back edge at the head end, a thickness at its rim and an underside where one sees under it."""
        nz, nx = X.shape[:2]
        thick = self.p["blanket_thick"]

        def normals(P):
            a, b = np.gradient(P, axis=0), np.gradient(P, axis=1)
            n = np.cross(a, b)
            return n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        N = normals(X)
        N *= np.sign(N[nz // 2, nx // 2, 1])
        rows, uv = [], []
        rx, rz = self.p["blanket_across"] / (nx - 1), self.p["blanket_along"] / (nz - 1)
        rng = np.random.default_rng(self.p["seed"] + 5)
        for k in range(fold, 0, -1):                                          # the part turned back lies over the first rows
            lift = thick * (1.25 + .35 * math.sin(k * 1.3)) + wander(rng, nx, .0012)[:, None] * [1, 1, 1]
            rows.append(X[k] + N[k] * lift + wander(rng, nx, .0016)[:, None] * [0, 0, 1])
            uv.append([(i * rx / tile, -k * rz / tile) for i in range(nx)])
        rows.append(X[0] + N[0] * thick * .7 - np.array([0, 0, thick * .8]))   # round the fold
        uv.append([(i * rx / tile, 0) for i in range(nx)])
        for j in range(nz):
            rows.append(X[j])
            uv.append([(i * rx / tile, (j + .4) * rz / tile) for i in range(nx)])
        top = np.array(rows)
        m = Mesh()
        n0 = len(rows)
        # the turned-back part shows the wool's other side: its quads go the other way round, and it shares no corner with the rest
        for first, last, flip in ((0, fold, True), (fold + 1, n0 - 1, False)):
            faces = []
            for j in range(last - first):
                for i in range(nx - 1):
                    a = j * nx + i
                    q = (a, a + nx, a + nx + 1, a + 1)
                    faces.append(q[::-1] if flip else q)
            m.add(top[first:last + 1].reshape(-1, 3), faces, np.array([c for r in uv[first:last + 1] for c in r]), WOOL)
        # the hem of the turned-back part, its sides, and the sides of the whole, as a strip that goes under
        loop = [(0, i) for i in range(nx)] + [(j, nx - 1) for j in range(1, n0)] + [(n0 - 1, i) for i in range(nx - 2, -1, -1)] + [(j, 0) for j in range(n0 - 2, 0, -1)]
        rim = [top[a] for a in loop]
        under = [top[a] - np.array([0, 1, 0]) * thick * .9 for a in loop]
        inward = []
        for (j, i), q in zip(loop, under):
            jj, ii = min(max(j, 1), n0 - 2), min(max(i, 1), nx - 2)
            inward.append(q + (top[jj, ii] - top[j, i]) * .9)
        L = len(loop)
        vv = rim + under + inward
        ff = []
        for k in range(L):
            b = (k + 1) % L
            ff += [(k, b, L + b, L + k), (L + k, L + b, 2 * L + b, 2 * L + k)]
        uu = [(k * rx / tile, 0) for k in range(L)] + [(k * rx / tile, .05) for k in range(L)] + [(k * rx / tile, .15) for k in range(L)]
        m.add(vv, ff, np.array(uu), WOOL)
        return m


def infant_slices(path: Path, at) -> tuple:
    """Of the infant's mesh, laid at `at`: per slice along z its middle and half its width and height."""
    raw = path.read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + n]), raw[28 + n:]
    a = doc["accessors"][doc["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
    v = doc["bufferViews"][a["bufferView"]]
    q = np.frombuffer(blob, "<f4", a["count"] * 3, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, 3) + np.array(at)
    zs = np.arange(q[:, 2].min(), q[:, 2].max() + .01, .01)
    out = []
    for z in zs:
        s = q[np.abs(q[:, 2] - z) < .012]
        lo, hi = s.min(0), s.max(0)
        out.append([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (hi[0] - lo[0]) / 2, (hi[1] - lo[1]) / 2])
    return zs, np.array(out)


def main() -> None:
    args = fc.recipe_args()
    path = Path(args[0])
    path = path if path.is_absolute() else fc.ROOT / path
    rec = fc.load_json(path)
    p = rec["params"]
    c = Cradle(p)
    report = {"id": rec["id"], "kind": "made", "params": p, "infant_at": p["infant_at"], "budget_triangles": rec["budget_triangles"], "parts": {}, "units": "metres, Y up, the head at -Z (Godot)"}
    child = infant_slices(fc.ROOT / rec["infant"], p["infant_at"])
    wood = c.wood()
    c.straw(wood)
    over = c.lay(p["blanket_across"], p["blanket_along"], p["infant_at"][2] + p["chest_z"], c.half - .02, child, p["seed"] + 2)
    back = c.lay(p["blanket_across"], p["blanket_along"], p["thrown_z"], c.half - .02, None, p["seed"] + 3)
    total = 0
    for name, mesh, sharp in ((rec["id"], wood, 38), (rec["id"] + "_blanket", c.cloth_mesh(over, p["fold_rows"], p["wool_tile"]), 80),
                              (rec["id"] + "_blanket_empty", c.cloth_mesh(back, p["fold_rows"], p["wool_tile"]), 80)):
        fc.reset_scene()
        ob = mesh.to_object(name, sharp)
        fc.export_glb(fc.PROPS_OUT / (name + ".glb"))
        lo, hi = fc.bounds(ob)
        tris = fc.triangle_count(ob)
        report["parts"][name] = {"triangles": tris, "materials": sorted(set(mesh.mat)), "bounds": fc.bounds_godot(lo, hi)}
        fc.log("%s triangles=%d" % (name, tris))
        total = max(total, tris + (report["parts"][rec["id"]]["triangles"] if name != rec["id"] else 0))
    report["triangles"] = total
    fc.write_report(fc.PROPS_OUT / (rec["id"] + ".json"), report)
    if total > rec["budget_triangles"]:
        raise RuntimeError("%d triangles, budget %d" % (total, rec["budget_triangles"]))


if __name__ == "__main__":
    main()
