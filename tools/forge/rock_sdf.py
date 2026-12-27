"""Sculpting rock as a signed distance field on a grid: the kit behind forge_named_stones.py. Not run by itself.

A stone is blocked out from convex blocks (hulls of points or chains of rings), like the blocks a jointed granite falls apart
into. On that come, in the order in which nature does it: the joints (planes along which one side has moved a few centimetres
against the other, with an open crack here and there), large broken faces, the weathering that rounds what stands high and open
to the sky, and last the fresh chips along the edges that are left. The field is then meshed (surface nets).

numpy only, no scipy: Blender's own Python has none. Every random number comes from a seed, and positions of noise are in
metres from a fixed corner, so the same recipe gives the same stone.

Axes as in Blender: x east, y north, z up, metres.
"""
from __future__ import annotations

import itertools
import math

import numpy as np

LEDGE = 0.036                               # broken edges stand out in steps of this: a finer one would only leave a dotted line in the mesh
FAR = 0.30                                  # the field is only true within this distance of the surface


def smoothstep(a: float, b: float, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def unit(v) -> np.ndarray:
    v = np.asarray(v, dtype=np.float64)
    return v / max(np.linalg.norm(v), 1e-12)


# --------------------------------------------------------------------------------------------- convex hulls

def hull_planes(points: np.ndarray) -> np.ndarray:
    """Planes (nx, ny, nz, d) with n.p <= d of the convex hull. Tries every triple: slow for many points, but always the same."""
    pts = np.asarray(points, dtype=np.float64)
    tri = np.array(list(itertools.combinations(range(len(pts)), 3)))
    a, b, c = pts[tri[:, 0]], pts[tri[:, 1]], pts[tri[:, 2]]
    n = np.cross(b - a, c - a)
    size = np.linalg.norm(n, axis=1)
    keep = size > 1e-7
    n, a = n[keep] / size[keep, None], a[keep]
    d = np.einsum("ij,ij->i", n, a)
    side = pts @ n.T - d                                        # points x planes
    out = []
    for flip in (1.0, -1.0):
        ok = (side * flip).max(axis=0) <= 1e-6
        out.append(np.column_stack((n[ok], d[ok])) * flip)
    planes = np.concatenate(out)
    planes = planes[np.lexsort(np.round(planes, 5).T)]
    merged: list[np.ndarray] = []
    for p in planes:
        if not any(p[:3] @ q[:3] > 0.99995 and abs(p[3] - q[3]) < 1e-3 for q in merged):
            merged.append(p)
    return np.array(merged)


def hull_vertices(points: np.ndarray, limit: int) -> np.ndarray:
    """At most `limit` points whose hull stands for the hull of `points`: the farthest ones first, always the same choice."""
    pts = np.unique(np.round(np.asarray(points, dtype=np.float64), 4), axis=0)
    golden = math.pi * (3.0 - math.sqrt(5.0))                   # directions spread evenly over the sphere
    k = np.arange(400)
    z = 1.0 - 2.0 * (k + 0.5) / 400.0
    r = np.sqrt(1.0 - z * z)
    dirs = np.column_stack((np.cos(golden * k) * r, np.sin(golden * k) * r, z))
    support = pts @ dirs.T
    best = support.max(axis=0)
    chosen = [int(support[:, int(np.argmax(best - (pts @ dirs.T).min(axis=0)))].argmax())]
    have = support[chosen[0]].copy()
    while len(chosen) < limit:                                  # the direction in which the hull so far falls shortest
        gap = best - have
        j = int(np.argmax(gap))
        if gap[j] < 0.02:
            break
        i = int(support[:, j].argmax())
        chosen.append(i)
        have = np.maximum(have, support[i])
    return pts[chosen]


# -------------------------------------------------------------------------------------------------- the grid

class Field:
    """A block of rock on a grid. `f` is the distance to the surface in metres, below zero inside."""

    def __init__(self, lo, hi, step: float, seed: int, warp: list) -> None:
        self.step = step
        self.lo = np.asarray(lo, dtype=np.float64)
        self.shape = tuple(int(math.ceil((hi[i] - lo[i]) / step)) + 1 for i in range(3))
        self.axes = [self.lo[i] + step * np.arange(self.shape[i]) for i in range(3)]
        self.f = np.full(self.shape, FAR, dtype=np.float32)
        self.seed = seed
        self.x = [self.axes[i].reshape([-1 if j == i else 1 for j in range(3)]).astype(np.float32) for i in range(3)]
        # the grid seen through uneven glass: no face of the rock is a true plane
        self.w = [np.broadcast_to(self.x[i], self.shape).astype(np.float32).copy() for i in range(3)]
        for k, (length, amount) in enumerate(warp):
            for i in range(3):
                self.w[i] += amount * self.noise(length, 100 + 10 * k + i)

    def noise(self, length: float, key: int, stretch=(1.0, 1.0, 1.0)) -> np.ndarray:
        """Smooth noise, about -1 to 1, over the whole grid. `length`: metres from one hump to the next, times `stretch` per axis."""
        rng = np.random.default_rng([self.seed, key])
        mats, dims = [], []
        for i in range(3):
            u = (self.axes[i] - self.lo[i]) / (length * stretch[i]) + 1.0
            n = int(math.ceil((6.0) / (length * stretch[i]))) + 5       # 6 m: larger than any stone, so the grid step changes nothing
            n = max(n, int(u.max()) + 4)
            b = np.floor(u).astype(int)
            t = u - b
            m = np.zeros((len(u), n), dtype=np.float32)
            w = ((1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t ** 2 + 4) / 6, (-3 * t ** 3 + 3 * t ** 2 + 3 * t + 1) / 6, t ** 3 / 6)
            for j in range(4):
                m[np.arange(len(u)), b + j - 1 + 0] = w[j]
            mats.append(m)
            dims.append(n)
        lattice = rng.uniform(-1.0, 1.0, size=dims).astype(np.float32)
        out = np.tensordot(mats[0], lattice, axes=(1, 0))
        out = np.tensordot(out, mats[1], axes=(1, 1)).transpose(0, 2, 1)
        out = np.tensordot(out, mats[2], axes=(2, 1))
        return out * 2.6

    def box(self, lo, hi) -> tuple[slice, slice, slice]:
        out = []
        for i in range(3):
            a = int(math.floor((lo[i] - self.lo[i]) / self.step))
            b = int(math.ceil((hi[i] - self.lo[i]) / self.step)) + 1
            out.append(slice(min(max(a, 0), self.shape[i]), max(min(b, self.shape[i]), 0)))
        return tuple(out)  # type: ignore[return-value]

    # --------------------------------------------------------------------------------------- blocking out

    def convex(self, points, edge: float, broken: np.ndarray | None = None) -> tuple[tuple, np.ndarray]:
        """The field of one convex block, on the part of the grid that it can touch. `edge`: how far its edges are worn (m).
        `broken`: further planes that take corners off it."""
        pts = np.asarray(points, dtype=np.float64)
        box = self.box(pts.min(axis=0) - FAR, pts.max(axis=0) + FAR)
        x, y, z = (self.w[i][box] for i in range(3))
        d = None
        planes = hull_planes(pts)
        if broken is not None and len(broken):
            planes = np.concatenate((planes, broken))
        for n0, n1, n2, c in planes:
            e = np.float32(n0) * x + np.float32(n1) * y + np.float32(n2) * z - np.float32(c)
            d = e if d is None else smax(d, e, edge)
        return box, d

    def add(self, points, edge: float, blend: float, broken: np.ndarray | None = None) -> None:
        box, d = self.convex(points, edge, broken)
        self.f[box] = smin(self.f[box], d, blend)

    def cut(self, points, edge: float, blend: float) -> None:
        """Takes a convex block away: hollows and undercuts."""
        box, d = self.convex(points, edge)
        self.f[box] = smax(self.f[box], -d, blend)

    def split_off(self, at, n, radius: float) -> None:
        """Breaks off what lies beyond the plane through `at` with the normal `n`, within `radius` metres of `at`."""
        n = unit(n)
        plane = sum(np.float32(n[i]) * (self.w[i] - np.float32(at[i])) for i in range(3))
        ball = np.float32(radius) - np.sqrt(sum((self.x[i] - np.float32(at[i])) ** 2 for i in range(3)))
        self.f = np.maximum(self.f, np.minimum(plane, ball))

    def settle(self, depth: float = FAR) -> None:
        """Makes one rock of the blocks. Where two of them meet the field says "surface" (it only knows the nearest face of each), and
        whatever takes a few centimetres off the stone would part them there. The depth is measured anew from the outside."""
        d = np.where(self.f >= 0.0, -np.minimum(self.f, FAR), np.float32(9.0)).astype(np.float32)
        steps = [q for q in itertools.product((-1, 0, 1), repeat=3) if q != (0, 0, 0)]
        for _ in range(int(math.ceil(depth / self.step))):
            new = d.copy()
            for q in steps:
                to = tuple(slice(max(c, 0), n + min(c, 0)) for c, n in zip(q, d.shape))
                of = tuple(slice(max(-c, 0), n + min(-c, 0)) for c, n in zip(q, d.shape))
                new[to] = np.minimum(new[to], d[of] + np.float32(self.step * math.sqrt(q[0] ** 2 + q[1] ** 2 + q[2] ** 2)))
            d = new
        self.f = np.where(self.f < 0.0, -np.maximum(-self.f, np.minimum(d, depth) * 0.93), self.f).astype(np.float32)

    # -------------------------------------------------------------------------------------------- geology

    def joints(self, families: list[dict], key: int) -> None:
        """Joint planes: `n` the normal, `at` where along it they lie. Every block between them has moved by up to `slip` along
        its own surface. Where the rock has parted, a crack stands `open` metres wide at the surface and closes `deep` metres in;
        `part` (0 to 1) of its length is open. `z`: only between these heights, so that a back or a horn stays whole."""
        cell = np.zeros(self.shape, dtype=np.int32)
        slip = np.zeros(self.shape, dtype=np.float32)
        cracks = []
        for k, fam in enumerate(families):
            n = unit(fam["n"])
            s = sum(np.float32(n[i]) * self.w[i] for i in range(3)) + fam.get("wander", 0.04) * self.noise(0.5, key + 20 + k)
            at = np.asarray(fam["at"], dtype=np.float32)
            cell = np.searchsorted(at, s).astype(np.int32)
            rng = np.random.default_rng([self.seed, key, k])
            moved = rng.permutation(np.linspace(-1.0, 1.0, len(at) + 1)).astype(np.float32) * fam.get("slip", 0.03)
            z = fam.get("z", (-1.0, 9.0))
            here = (smoothstep(z[0], z[0] + 0.3, self.x[2]) * (1.0 - smoothstep(z[1] - 0.3, z[1], self.x[2]))).astype(np.float32)
            slip += np.round(moved / LEDGE)[cell] * LEDGE * here
            if fam.get("open", 0.0) > 0.0:
                near = np.full(self.shape, 9.0, dtype=np.float32)
                for a in at:
                    near = np.minimum(near, np.abs(s - a))
                there = smoothstep(-0.10, 0.10, self.noise(0.8, key + 40 + k) * 0.5 + fam.get("part", 0.5) - 0.5).astype(np.float32)
                cracks.append((near, fam["open"] * 0.5, fam.get("deep", 0.10) * there * here))
        self.f += slip
        for near, half, deep in cracks:
            t = self.f + deep                                   # above 0: nearer to the surface than the crack's end
            self.f = np.maximum(self.f, np.minimum(half * np.clip(t / np.maximum(deep, 1e-3), 0.0, 1.2) - near, t))

    def sheets(self, s: dict, key: int) -> None:
        """Granite scales off in sheets: layers across `n`, `step` (least, most) metres thick, whose edges have broken back by up to
        `slip` metres. Only where the noise of `patch` metres lets it (`share` 0 to 1 of the rock) and between the heights `z`."""
        n = unit(s["n"])
        rng = np.random.default_rng([self.seed, key])
        at = np.cumsum(rng.uniform(s["step"][0], s["step"][1], size=200)) - 6.0
        d = sum(np.float32(n[i]) * self.w[i] for i in range(3)) + 0.03 * self.noise(0.45, key + 20)
        back = rng.random(201).astype(np.float32) ** 1.5 * s["slip"]
        back = np.round(back / LEDGE) * np.float32(LEDGE)
        here = smoothstep(-0.08, 0.08, self.noise(s.get("patch", 0.9), key + 21) * 0.5 + s["share"] - 0.5)
        z = s.get("z", (-0.2, 9.0))
        here = here * smoothstep(z[0], z[0] + 0.15, self.x[2]) * (1.0 - smoothstep(z[1] - 0.25, z[1], self.x[2]))
        self.f += back[np.searchsorted(at, d)] * here.astype(np.float32)

    def blur(self, radius: float, passes: int = 3) -> np.ndarray:
        r = max(int(round(radius / self.step)), 1)
        out = np.clip(self.f, -FAR, FAR)
        for axis in range(3):
            for _ in range(passes):
                pad = [(r + 1, r) if i == axis else (0, 0) for i in range(3)]
                c = np.cumsum(np.pad(out, pad, mode="edge"), axis=axis, dtype=np.float64)
                n = out.shape[axis]
                hi = np.take(c, range(2 * r + 1, 2 * r + 1 + n), axis=axis)
                lo = np.take(c, range(0, n), axis=axis)
                out = ((hi - lo) / (2 * r + 1)).astype(np.float32)
        return out

    def even(self) -> None:
        """Slips and layers leave steps in the field; meshed as they are, every ledge would be a row of teeth as wide as a cell."""
        self.f = self.blur(self.step, 1)

    def round_off(self, at, reach: float, radius: float) -> None:
        """Rounds one part of the rock far more than the rest, fading out `reach` metres from `at`."""
        soft = self.blur(radius)
        d = np.sqrt(sum((self.x[i] - np.float32(at[i])) ** 2 for i in range(3)))
        self.f += (soft - self.f) * (1.0 - smoothstep(0.6, 1.0, d / reach)).astype(np.float32)

    def wear(self, radius: float = 0.04, keep: float = 0.024) -> None:
        """Takes off what is too thin to last: slivers and fins, and the last centimetres of every edge. Faces and cracks stay."""
        self.f = np.maximum(self.f, self.blur(radius) - np.float32(keep))

    def up(self, soft: np.ndarray) -> np.ndarray:
        """-1 to 1: how far the (softened) surface looks up at the sky."""
        g = np.gradient(soft, self.step)
        return g[2] / np.maximum(np.sqrt(g[0] ** 2 + g[1] ** 2 + g[2] ** 2), 1e-4)

    def weather(self, radius: float, base: float, top: float, z0: float, z1: float, foot: float = -0.15) -> None:
        """Rounds the rock: by `base` everywhere, by `top` where it stands high and looks up. Below ground it goes smooth: nobody
        sees it, and smooth rock costs few triangles."""
        soft = self.blur(radius)
        high = smoothstep(z0, z1, self.x[2])
        k = base + (top - base) * smoothstep(0.0, 0.75, self.up(soft)) * high
        k = np.maximum(k, 1.0 - smoothstep(foot - 0.15, foot, self.x[2]))
        self.f = self.f + (soft - self.f) * k.astype(np.float32)

    def chips(self, count: int, size: tuple[float, float], share: tuple[float, float], key: int, bulge: float = 0.01,
              tilt: float = 0.2, low: float = 0.0, z_range: tuple[float, float] = (-0.1, 9.0)) -> None:
        """Knocks edges and corners off with a flat plane each, `size` metres across. A piece only breaks where the rock stands out
        by at least `bulge` metres (the field against its blur), and the plane goes at most `share` times as deep as it stands out and
        never so deep that it would end inside the rock: a flat face stays whole,
        no plane digs a pit and none takes a whole claw off. `low` above 0 strikes low places more often than high ones."""
        soft = self.blur(size[1] * 0.4)
        out = np.clip(self.f, -FAR, FAR)
        near = np.abs(out) < self.step * 0.75
        near &= (self.x[2] > z_range[0]) & (self.x[2] < z_range[1])
        near &= (soft - out) > bulge
        idx = np.argwhere(near)
        if len(idx) == 0:
            return
        g = np.gradient(soft, self.step)
        rng = np.random.default_rng([self.seed, key])
        place = rng.random(count)
        w = (soft - out)[tuple(idx.T)].astype(np.float64)
        if low > 0.0:
            w = w * np.exp(-low * np.maximum(self.axes[2][idx[:, 2]], 0.0))
        c = np.cumsum(w) / w.sum()
        pick = np.minimum(np.searchsorted(c, place), len(idx) - 1)
        jitter = rng.normal(size=(count, 3)) * tilt
        big = rng.random(count) ** 1.6
        for i in range(count):
            a = tuple(idx[pick[i]])
            q = np.array([self.axes[k][a[k]] for k in range(3)])
            n = unit(unit([g[k][a] for k in range(3)]) + jitter[i])
            r = size[0] + (size[1] - size[0]) * big[i]
            stands = float(soft[a] - out[a])
            cut = q @ n - min(stands * (share[0] + (share[1] - share[0]) * rng.random()), r * 0.22)
            box = self.box(q - r * 1.05, q + r * 1.05)
            x, y, z = (self.x[k][tuple(box[j] if j == k else slice(None) for j in range(3))] for k in range(3))
            plane = np.float32(n[0]) * x + np.float32(n[1]) * y + np.float32(n[2]) * z - np.float32(cut)
            ball = np.float32(r) - np.sqrt((x - np.float32(q[0])) ** 2 + (y - np.float32(q[1])) ** 2 + (z - np.float32(q[2])) ** 2)
            rim = (ball < r * 0.2) & (ball > -self.step) & (self.f[box] < 0.0)
            if rim.any():                                       # the plane leaves the rock before the reach of the blow ends
                plane = plane - max(float(plane[rim].max()), 0.0)
            self.f[box] = np.maximum(self.f[box], np.minimum(plane, ball))

    def skin(self, amount: float, length: float, key: int, billow: bool = False) -> None:
        n = self.noise(length, key)
        self.f += amount * (np.abs(n) * 2.0 - 0.7 if billow else n)

    # --------------------------------------------------------------------------------------------- meshing

    def sample(self, field: np.ndarray, p: np.ndarray) -> np.ndarray:
        u = (p - self.lo) / self.step
        b = np.clip(np.floor(u).astype(int), 0, np.array(self.shape) - 2)
        t = u - b
        out = np.zeros(len(p))
        for i, j, k in itertools.product((0, 1), repeat=3):
            w = (t[:, 0] if i else 1 - t[:, 0]) * (t[:, 1] if j else 1 - t[:, 1]) * (t[:, 2] if k else 1 - t[:, 2])
            out += w * field[b[:, 0] + i, b[:, 1] + j, b[:, 2] + k]
        return out

    def _heal(self, f: np.ndarray) -> None:
        """Fills the places where the rock would touch itself in one edge only (four grid points with the diagonal ones alike): the
        reduction cannot take an edge there, and the triangles of every hair crack stayed."""
        for _ in range(40):
            inside = f < 0.0
            bad = np.zeros(f.shape, dtype=bool)
            for axis in range(3):
                u, v = [i for i in range(3) if i != axis]
                part = {}
                for i, j in itertools.product((0, 1), repeat=2):
                    part[i, j] = tuple(slice(i, f.shape[k] - 1 + i) if k == u else (slice(j, f.shape[k] - 1 + j) if k == v else slice(None)) for k in range(3))
                a, b, c, d = (inside[part[k]] for k in ((0, 0), (1, 1), (0, 1), (1, 0)))
                cross = (a == b) & (c == d) & (a != c)
                for k in part:
                    bad[part[k]] |= cross
            bad &= ~inside
            if not bad.any():
                return
            f[bad] = -1e-3

    def mesh(self) -> tuple[np.ndarray, np.ndarray]:
        """Surface nets: one vertex per cell that the surface crosses. Returns vertices and quads, facing outward."""
        f = self.f.copy()
        for axis in range(3):                                   # closed at the grid's border
            for end in (0, -1):
                f[tuple(end if i == axis else slice(None) for i in range(3))] = FAR
        self._heal(f)
        inside = f < 0.0
        corners = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
        n = [s - 1 for s in self.shape]
        count = sum(inside[i:n[0] + i, j:n[1] + j, k:n[2] + k].astype(np.int8) for i, j, k in corners)
        cells = np.argwhere((count > 0) & (count < 8))
        val = np.stack([f[cells[:, 0] + i, cells[:, 1] + j, cells[:, 2] + k] for i, j, k in corners], axis=1).astype(np.float64)
        total = np.zeros((len(cells), 3))
        hits = np.zeros(len(cells))
        cs = np.array(corners, dtype=np.float64)
        for a in range(8):
            for b in range(a + 1, 8):
                if np.abs(cs[a] - cs[b]).sum() != 1:
                    continue
                va, vb = val[:, a], val[:, b]
                cross = (va < 0) != (vb < 0)
                t = np.where(cross, va / np.where(cross, va - vb, 1.0), 0.0)
                total += np.where(cross[:, None], cs[a] + t[:, None] * (cs[b] - cs[a]), 0.0)
                hits += cross
        verts = (cells + total / hits[:, None]) * self.step + self.lo
        ident = np.full(n, -1, dtype=np.int64)
        ident[tuple(cells.T)] = np.arange(len(cells))
        quads = []
        for axis in range(3):
            u, v = (axis + 1) % 3, (axis + 2) % 3
            a = np.take(inside, range(self.shape[axis] - 1), axis=axis)
            b = np.take(inside, range(1, self.shape[axis]), axis=axis)
            e = np.argwhere(a != b)
            e = e[(e[:, u] > 0) & (e[:, v] > 0) & (e[:, u] < n[u]) & (e[:, v] < n[v])]
            ring = []
            for du, dv in ((1, 1), (0, 1), (0, 0), (1, 0)):
                c = e.copy()
                c[:, u] -= du
                c[:, v] -= dv
                ring.append(ident[tuple(c.T)])
            q = np.stack(ring, axis=1)
            out = a[tuple(e.T)]                                 # inside before outside: the face looks along +axis
            quads.append(np.where(out[:, None], q, q[:, ::-1]))
        return verts, np.concatenate(quads)


def smin(a, b, k: float):
    if k <= 0.0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k: float):
    return -smin(-a, -b, k)


def broken_faces(points: np.ndarray, count: int, bite: float, rng: np.random.Generator, axis: np.ndarray | None = None) -> np.ndarray:
    """`count` planes that take corners and edges off a convex block: each comes in by up to `bite` of the block's width there.
    `axis`: the block is one link of a chain that runs this way, so its ends, where the next link sits, are spared."""
    out = []
    for _ in range(count):
        n = unit(rng.normal(size=3) * (1.0, 1.0, 0.8))
        if axis is not None:
            n = unit(unit(n - (n @ axis) * axis) + rng.uniform(-0.3, 0.3) * axis)
        reach = points @ n
        out.append((*n, reach.max() - (reach.max() - reach.min()) * bite * rng.uniform(0.25, 1.0)))
    return np.array(out)


def ring(at, tangent, width: float, height: float, sides: int, turn: float, rng: np.random.Generator, rough: float) -> np.ndarray:
    """An uneven polygon across `tangent`: half as wide as `width` says to the side and `height` up and down (upright limbs: north)."""
    t = unit(tangent)
    side = np.cross(t, (0.0, 0.0, 1.0)) if abs(t[2]) < 0.8 else np.cross(np.array((0.0, 1.0, 0.0)), t)
    side = unit(side)
    up = unit(np.cross(side, t))
    if abs(t[2]) >= 0.8 and up[1] < 0:
        up = -up
    out = []
    for k in range(sides):
        a = math.tau * (k + rng.uniform(-0.5, 0.5) * rough * 1.6) / sides + turn
        r = 1.0 + rng.uniform(-1.0, 0.6) * rough
        out.append(np.asarray(at, dtype=np.float64) + side * math.cos(a) * width * r + up * math.sin(a) * height * r)
    return np.array(out)
