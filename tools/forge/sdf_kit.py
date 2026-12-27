"""Carved stone and wood from signed distances: a shape is a function that says how far a point is from its surface; this file turns it into a light game mesh.

Not run by itself: forge_dream_church.py imports it. Python of Blender 5.3 (bpy, numpy), nothing else. Everything is deterministic.

The way of a piece:
  solid(f, lo, hi, step)   the surface of f as a fine closed net of quads (surface nets), one vertex per cell of the grid
  slim(...)                Blender's collapse decimation down to a number of triangles, then every vertex put back on the true surface
  corner normals           read from the shape beside each corner, a little inside its face: flat faces stay flat, rolls stay round, edges stay crisp
Shapes work on arrays of points (x, y, z) in metres, Z up. Distances need not be exact, but must never be longer than the true ones by much
(the grid is only filled near the surface): keep the slope of a shape near 1 or below.
"""
from __future__ import annotations

from typing import Callable

import bpy
import numpy as np

F = np.float32
Shape = Callable[[np.ndarray, np.ndarray, np.ndarray], np.ndarray]


# --------------------------------------------------------------------------------------------------------- noise

_perm = np.random.default_rng(1564).permutation(256).astype(np.int32)
_vals = np.random.default_rng(1347).uniform(-1.0, 1.0, 256).astype(F)


def noise(x, y, z, seed: int = 0) -> np.ndarray:
    """Smooth value noise, -1 to 1, one cell per unit."""
    ix, iy, iz = np.floor(x), np.floor(y), np.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    ix, iy, iz = ix.astype(np.int32) + seed * 37, iy.astype(np.int32) + seed * 17, iz.astype(np.int32)
    out = np.zeros(np.broadcast(x, y, z).shape, F)
    for dx in (0, 1):
        a = _perm[(ix + dx) & 255]
        wx = fx if dx else 1 - fx
        for dy in (0, 1):
            b = _perm[(a + iy + dy) & 255]
            wy = fy if dy else 1 - fy
            for dz in (0, 1):
                out += _vals[_perm[(b + iz + dz) & 255]] * wx * wy * (fz if dz else 1 - fz)
    return out


def fbm(x, y, z, seed: int = 0, octaves: int = 3) -> np.ndarray:
    out, amp, k = 0.0, 0.6, 1.0
    for o in range(octaves):
        out = out + amp * noise(x * k, y * k, z * k, seed + 5 * o)
        amp *= 0.5
        k *= 2.03
    return out


def hash01(i, seed: int = 0) -> np.ndarray:
    """A fixed random number from 0 to 1 for each whole number."""
    i = np.asarray(np.floor(i)).astype(np.int32)
    return (_vals[_perm[(_perm[(i + seed * 37) & 255] + (i >> 8) + seed) & 255]] + 1.0) * 0.5


# -------------------------------------------------------------------------------------------------------- shapes

def smin(a, b, k: float):
    """The smaller of two distances, their crease filled over about k metres."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k: float):
    return -smin(-a, -b, k)


def box2(u, v, hu: float, hv: float):
    du, dv = np.abs(u) - hu, np.abs(v) - hv
    return np.hypot(np.maximum(du, 0.0), np.maximum(dv, 0.0)) + np.minimum(np.maximum(du, dv), 0.0)


def box3(x, y, z, hx: float, hy: float, hz: float):
    dx, dy, dz = np.abs(x) - hx, np.abs(y) - hy, np.abs(z) - hz
    return np.sqrt(np.maximum(dx, 0.0) ** 2 + np.maximum(dy, 0.0) ** 2 + np.maximum(dz, 0.0) ** 2) + np.minimum(np.maximum(np.maximum(dx, dy), dz), 0.0)


def octagon(x, y, r: float):
    """Distance to an octagon whose flats lie r from the middle (flats look along the axes)."""
    a, b = np.abs(x), np.abs(y)
    return np.maximum(np.maximum(a, b), (a + b) * 0.70710678) - r


def plate(d2, off, half: float, bevel: float):
    """A flat shape (distance d2 in its plane) given a thickness of 2 * half, its edges cut by a chamfer."""
    over = np.abs(off) - half
    return np.maximum(np.maximum(d2, over), (d2 + over + bevel) * 0.70710678)


def bump(t, at: float, wide: float):
    """1 at `at`, falling smoothly to 0 at `wide` to both sides."""
    q = np.clip(np.abs(t - at) / wide, 0.0, 1.0)
    return (1.0 - q * q) ** 2


def step(t, a: float, b: float):
    q = np.clip((t - a) / (b - a), 0.0, 1.0)
    return q * q * (3 - 2 * q)


def _blur(a: np.ndarray, n: int) -> np.ndarray:
    for axis in (0, 1):
        for _ in range(2):
            pad = [(n + 1, n) if i == axis else (0, 0) for i in (0, 1)]
            c = np.cumsum(np.pad(a.astype(np.float64), pad, mode="edge"), axis=axis)
            hi = np.take(c, np.arange(2 * n + 1, c.shape[axis]), axis=axis)
            lo = np.take(c, np.arange(0, c.shape[axis] - 2 * n - 1), axis=axis)
            a = (hi - lo) / (2 * n + 1)
    return a


class Field2:
    """A flat drawing kept as a picture of its distances, read back smoothly. `edge` is how sharply the outline turns outward there (0 on flats and in
    hollows, about 1 on a right-angled edge): stone wears where that is high."""

    def __init__(self, f, lo: tuple[float, float], hi: tuple[float, float], cell: float = 0.004, reach: float = 0.02) -> None:
        self.lo, self.cell = lo, cell
        n = [int(np.ceil((hi[i] - lo[i]) / cell)) + 1 for i in (0, 1)]
        u, v = np.meshgrid(lo[0] + np.arange(n[0]) * cell, lo[1] + np.arange(n[1]) * cell, indexing="ij")
        out = f(u.astype(np.float64), v.astype(np.float64))
        layers = out if isinstance(out, tuple) else (out,)
        self.n = n
        self.d = [np.asarray(a, F) for a in layers]
        k = max(1, int(round(reach / cell)))
        self.e = np.clip((_blur(self.d[0], k) - self.d[0]) / (reach * 0.30), 0.0, 1.5).astype(F)

    def _read(self, img: np.ndarray, u, v):
        a = np.clip((u - self.lo[0]) / self.cell, 0.0, self.n[0] - 1.001)
        b = np.clip((v - self.lo[1]) / self.cell, 0.0, self.n[1] - 1.001)
        i, j = a.astype(np.int32), b.astype(np.int32)
        s, t = (a - i).astype(F), (b - j).astype(F)
        return (img[i, j] * (1 - s) + img[i + 1, j] * s) * (1 - t) + (img[i, j + 1] * (1 - s) + img[i + 1, j + 1] * s) * t

    def at(self, u, v, layer: int = 0):
        """The value at a point; outside the picture the way back to it is added."""
        hi = [self.lo[i] + (self.n[i] - 1) * self.cell for i in (0, 1)]
        out = np.hypot(np.maximum(np.maximum(self.lo[0] - u, u - hi[0]), 0.0), np.maximum(np.maximum(self.lo[1] - v, v - hi[1]), 0.0))
        return self._read(self.d[layer], u, v) + (out if layer == 0 else 0.0)

    def edge(self, u, v):
        return self._read(self.e, u, v)


def curve_field(points: np.ndarray, lo: tuple[float, float], hi: tuple[float, float], cell: float = 0.006) -> Field2:
    """For a line drawn through `points` (n, 2): layer 0 the distance from it, layer 1 the same with a sign (positive on the left of its way), layer 2 the
    length along it to the nearest place."""
    p = np.asarray(points, np.float64)
    seg = p[1:] - p[:-1]
    ln = np.hypot(seg[:, 0], seg[:, 1])
    s0 = np.concatenate([[0.0], np.cumsum(ln)[:-1]])

    def f(u, v):
        best = np.full(u.shape, 1e9)
        side, along = np.zeros(u.shape), np.zeros(u.shape)
        for k in range(len(seg)):
            du, dv = u - p[k, 0], v - p[k, 1]
            t = (du * seg[k, 0] + dv * seg[k, 1]) / (ln[k] ** 2)
            tc = np.clip(t, 0.0, 1.0)
            d = np.hypot(du - tc * seg[k, 0], dv - tc * seg[k, 1])
            near = d < best
            best = np.where(near, d, best)
            side = np.where(near, np.where(seg[k, 0] * dv - seg[k, 1] * du > 0, 1.0, -1.0), side)
            along = np.where(near, s0[k] + t * ln[k] if k in (0, len(seg) - 1) else s0[k] + tc * ln[k], along)
        return best, best * side, along

    return Field2(f, lo, hi, cell)


# ------------------------------------------------------------------------------------------------------- meshing

def _sample(f: Shape, p: np.ndarray, part: int = 400_000) -> np.ndarray:
    out = np.empty(len(p), F)
    for i in range(0, len(p), part):
        q = p[i:i + part]
        out[i:i + part] = f(q[:, 0], q[:, 1], q[:, 2])
    return out


def gradient(f: Shape, p: np.ndarray, h: float) -> np.ndarray:
    g = np.empty((len(p), 3), F)
    for a in range(3):
        o = np.zeros(3, F)
        o[a] = h
        g[:, a] = _sample(f, p + o) - _sample(f, p - o)
    return g / (2 * h)


def solid(f: Shape, lo, hi, cell: float) -> tuple[np.ndarray, np.ndarray]:
    """The surface of f inside the box: vertices (n, 3) and triangles (m, 3), wound outward."""
    lo = np.asarray(lo, F) - cell * 1.5
    n = np.ceil((np.asarray(hi, F) + cell * 1.5 - lo) / cell).astype(int) + 1
    b = 14
    blocks = [np.arange(0, n[a], b) for a in range(3)]
    grid = np.full(tuple(n), 3 * cell, F)
    ci, cj, ck = np.meshgrid(*blocks, indexing="ij")
    ci, cj, ck = ci.ravel(), cj.ravel(), ck.ravel()
    centre = np.stack([lo[0] + (ci + b / 2) * cell, lo[1] + (cj + b / 2) * cell, lo[2] + (ck + b / 2) * cell], 1).astype(F)
    dc = _sample(f, centre)
    near = np.abs(dc) < b * cell * 0.87 * 1.25 + 0.02
    for i, j, k, d in zip(ci[~near], cj[~near], ck[~near], dc[~near]):
        if d < 0:
            grid[i:i + b, j:j + b, k:k + b] = -3 * cell
    hot = np.flatnonzero(near)
    o = np.arange(b)
    oi, oj, ok = (a.ravel() for a in np.meshgrid(o, o, o, indexing="ij"))
    for s in range(0, len(hot), 160):
        h = hot[s:s + 160]
        i, j, k = (ci[h][:, None] + oi).ravel(), (cj[h][:, None] + oj).ravel(), (ck[h][:, None] + ok).ravel()
        keep = (i < n[0]) & (j < n[1]) & (k < n[2])
        i, j, k = i[keep], j[keep], k[keep]
        p = np.stack([lo[0] + i * cell, lo[1] + j * cell, lo[2] + k * cell], 1).astype(F)
        grid[i, j, k] = _sample(f, p)
    # one soft pass takes away what is finer than the grid can hold: specks and pinholes would cost triangles and show as noise
    np.clip(grid, -3 * cell, 3 * cell, out=grid)
    for a in range(3):
        lower = [slice(None)] * 3
        inner = [slice(None)] * 3
        upper = [slice(None)] * 3
        lower[a], inner[a], upper[a] = slice(0, -2), slice(1, -1), slice(2, None)
        grid[tuple(inner)] = 0.25 * (grid[tuple(lower)] + grid[tuple(upper)]) + 0.5 * grid[tuple(inner)]
    # the rim of the box is always outside, so every shape is closed
    for a in range(3):
        for e in (0, -1):
            sl = [slice(None)] * 3
            sl[a] = e
            grid[tuple(sl)] = np.maximum(grid[tuple(sl)], cell * 0.5)
    _close(grid, cell)
    return _whole(*_nets(grid, lo, cell))


def _close(g: np.ndarray, cell: float) -> None:
    """Fills the places where stone touches stone only at a corner: there four faces would share one edge, and no decimation gets past that."""
    for _ in range(12):
        found = 0
        for a, b in ((0, 1), (0, 2), (1, 2)):
            cut = [[None, None], [None, None]]
            for i in (0, 1):
                for j in (0, 1):
                    sl = [slice(None)] * 3
                    sl[a] = slice(i, g.shape[a] - 1 + i)
                    sl[b] = slice(j, g.shape[b] - 1 + j)
                    cut[i][j] = g[tuple(sl)]
            one = (cut[0][0] < 0) & (cut[1][1] < 0) & (cut[0][1] >= 0) & (cut[1][0] >= 0)
            two = (cut[0][0] >= 0) & (cut[1][1] >= 0) & (cut[0][1] < 0) & (cut[1][0] < 0)
            found += int(one.sum() + two.sum())
            cut[0][1][one] = -0.02 * cell
            cut[0][0][two] = -0.02 * cell
        if not found:
            return


def _whole(v: np.ndarray, t: np.ndarray, least: float = 0.004) -> tuple[np.ndarray, np.ndarray]:
    """Drops crumbs (under `least` of the largest piece) and hollows shut inside the stone."""
    label = np.arange(len(v))
    ends = np.concatenate([t[:, [0, 1]], t[:, [1, 2]]])
    while True:
        low = np.minimum(label[ends[:, 0]], label[ends[:, 1]])
        new = label.copy()
        np.minimum.at(new, ends[:, 0], low)
        np.minimum.at(new, ends[:, 1], low)
        new = new[new]
        if np.array_equal(new, label):
            break
        label = new
    names, own = np.unique(label, return_inverse=True)
    tri = v[t].astype(np.float64)
    volume = np.bincount(own[t[:, 0]], (tri[:, 0] * np.cross(tri[:, 1], tri[:, 2])).sum(1) / 6.0, len(names))
    keep = volume > least * volume.max()
    t = t[keep[own[t[:, 0]]]]
    used, inv = np.unique(t.ravel(), return_inverse=True)
    return v[used], inv.reshape(-1, 3)


def _nets(g: np.ndarray, lo: np.ndarray, cell: float) -> tuple[np.ndarray, np.ndarray]:
    inside = g < 0
    nx, ny, nz = g.shape
    count = np.zeros((nx - 1, ny - 1, nz - 1), np.uint8)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                count += inside[dx:nx - 1 + dx, dy:ny - 1 + dy, dz:nz - 1 + dz]
    act = np.flatnonzero((count > 0) & (count < 8))
    ci, cj, ck = np.unravel_index(act, count.shape)
    pos = np.zeros((len(act), 3), np.float64)
    hits = np.zeros(len(act), np.float64)
    corners = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
    val = {c: g[ci + c[0], cj + c[1], ck + c[2]].astype(np.float64) for c in corners}
    for c in corners:
        for a in range(3):
            if c[a] == 0:
                e = tuple(1 if i == a else c[i] for i in range(3))
                v0, v1 = val[c], val[e]
                cut = (v0 < 0) != (v1 < 0)
                t = np.where(cut, v0 / np.where(cut, v0 - v1, 1.0), 0.0)
                for i in range(3):
                    pos[:, i] += np.where(cut, c[i] + (t if i == a else 0.0), 0.0)
                hits += cut
    pos /= hits[:, None]
    verts = (lo + (pos + np.stack([ci, cj, ck], 1)) * cell).astype(F)
    shape = count.shape
    quads = []
    for a in range(3):
        lower = [slice(None)] * 3
        upper = [slice(None)] * 3
        lower[a], upper[a] = slice(0, -1), slice(1, None)
        p, q = inside[tuple(lower)], inside[tuple(upper)]
        for flip, cut in ((False, p & ~q), (True, ~p & q)):
            i = list(np.nonzero(cut))
            b, c = (a + 1) % 3, (a + 2) % 3
            ok = (i[b] > 0) & (i[c] > 0) & (i[b] < shape[b]) & (i[c] < shape[c])
            i = [w[ok] for w in i]
            ring = []
            for db, dc in ((1, 1), (0, 1), (0, 0), (1, 0)):
                cell_i = list(i)
                cell_i[b] = i[b] - db
                cell_i[c] = i[c] - dc
                ring.append(np.searchsorted(act, np.ravel_multi_index(cell_i, shape)))
            quad = np.stack(ring, 1)
            quads.append(quad[:, ::-1] if flip else quad)
    quads = np.concatenate(quads)
    return verts, np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])


def _decimate(v: np.ndarray, t: np.ndarray, target: int) -> tuple[np.ndarray, np.ndarray]:
    if len(t) <= target:
        return v, t
    me = bpy.data.meshes.new("sdf")
    me.vertices.add(len(v))
    me.vertices.foreach_set("co", v.astype(F).ravel())
    me.loops.add(len(t) * 3)
    me.loops.foreach_set("vertex_index", t.astype(np.int32).ravel())
    me.polygons.add(len(t))
    me.polygons.foreach_set("loop_start", (np.arange(len(t)) * 3).astype(np.int32))
    me.update(calc_edges=True)
    obj = bpy.data.objects.new("sdf", me)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("slim", "DECIMATE")
    mod.ratio = target / len(t)
    mod.use_collapse_triangulate = True
    out = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    nv, nt = len(out.vertices), len(out.polygons)
    vv, tt = np.empty(nv * 3, F), np.empty(nt * 3, np.int32)
    out.vertices.foreach_get("co", vv)
    out.loops.foreach_get("vertex_index", tt)
    obj.to_mesh_clear()
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(me)
    return vv.reshape(-1, 3), tt.reshape(-1, 3)


def settle(f: Shape, v: np.ndarray, cell: float, most: float, turns: int = 2) -> np.ndarray:
    """Puts vertices back on the surface along its slope, no further than `most`."""
    start = v.copy()
    for _ in range(turns):
        g = gradient(f, v, cell * 0.5)
        ln = np.maximum((g * g).sum(1), 0.05)
        v = v - g * (_sample(f, v) / ln)[:, None]
        d = v - start
        far = np.linalg.norm(d, axis=1)
        v = np.where((far > most)[:, None], start + d * (most / np.maximum(far, 1e-9))[:, None], v)
    return v.astype(F)


def _face_normals(v: np.ndarray, t: np.ndarray) -> np.ndarray:
    n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    return n


class Part:
    """Triangles of one material, each corner with its own normal."""

    def __init__(self, v: np.ndarray, t: np.ndarray, n: np.ndarray, slot: str) -> None:
        self.v, self.t, self.n, self.slot = v.astype(F), t.astype(np.int32), n.astype(F), slot       # n: (triangles, 3, 3)

    def moved(self, turn: np.ndarray, at) -> "Part":
        r = np.asarray(turn, np.float64)
        return Part((self.v @ r.T + np.asarray(at)).astype(F), self.t, (self.n @ r.T).astype(F), self.slot)

    def without(self, hidden) -> "Part":
        """Leaves out the triangles whose middle and facing `hidden(centres, facings)` marks: faces that lie against another stone or under the water."""
        fn = _face_normals(self.v, self.t)
        fn = fn / np.maximum(np.linalg.norm(fn, axis=1), 1e-12)[:, None]
        keep = ~hidden(self.v[self.t].mean(1), fn)
        return Part(self.v, self.t[keep], self.n[keep], self.slot)


def carve(f: Shape, lo, hi, cell: float, triangles: int, slot: str, move: float = 0.6, look: float = 0.13) -> Part:
    """The whole way from a shape to a light mesh. `move`: how far (in cells) a vertex may settle after the decimation. `look`: how far inside its face the
    normal of a corner is read."""
    v, t = solid(f, lo, hi, cell)
    if len(t) == 0:
        raise RuntimeError("nothing to carve: the shape has no surface in its box")
    v = settle(f, v, cell, cell * 0.6, 1)
    v, t = _decimate(v, t, triangles)
    v = settle(f, v, cell, cell * move)
    fn = _face_normals(v, t)
    area = np.linalg.norm(fn, axis=1)
    keep = area > 1e-9
    t, fn, area = t[keep], fn[keep], area[keep]
    mid = v[t].mean(1)
    n = np.empty((len(t), 3, 3), F)
    fn_unit = fn / area[:, None]
    turn = np.zeros(len(t), F)                                                  # how far the shape turns away from the face inside it
    for c in range(3):
        p = v[t[:, c]] * (1 - look) + mid * look
        g = gradient(f, p, cell * 1.4)
        g /= np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
        off = (g * fn_unit).sum(1) < 0.25                                       # across a fold the face knows better
        n[:, c] = np.where(off[:, None], fn_unit, g)
        g = gradient(f, v[t[:, c]] * 0.45 + mid * 0.55, cell * 1.4)
        g /= np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
        turn = np.maximum(turn, np.degrees(np.arccos(np.clip((g * fn_unit).sum(1), -1, 1))))
    flat = 1.0 - step(turn, 4.0, 9.0)
    n = n * (1 - flat)[:, None, None] + fn_unit[:, None, :] * flat[:, None, None]
    n /= np.maximum(np.linalg.norm(n, axis=2), 1e-9)[:, :, None]
    return Part(v, t, n, slot)


# --------------------------------------------------------------------------------------------- plain mesh pieces

def flat_part(v, polys: list[list[int]], slot: str) -> Part:
    """Faces with straight normals, from vertices and polygons wound outward."""
    v = np.asarray(v, F)
    t = np.array([[p[0], p[i], p[i + 1]] for p in polys for i in range(1, len(p) - 1)], np.int32)
    fn = _face_normals(v, t)
    fn /= np.maximum(np.linalg.norm(fn, axis=1), 1e-12)[:, None]
    return Part(v, t, np.repeat(fn[:, None, :], 3, 1), slot)


def rounded(part: Part, sharp_deg: float = 50.0) -> Part:
    """Soft normals: each corner takes the mean facing of the faces round its vertex that turn less than `sharp_deg` from its own."""
    fn = _face_normals(part.v, part.t)
    unit = fn / np.maximum(np.linalg.norm(fn, axis=1), 1e-12)[:, None]
    key = np.unique(np.round(part.v * 5000).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    limit = np.cos(np.radians(sharp_deg))
    around: dict[int, list[int]] = {}
    for f, tri in enumerate(part.t):
        for c in tri:
            around.setdefault(int(key[c]), []).append(f)
    n = part.n.copy()
    for f, tri in enumerate(part.t):
        for k, c in enumerate(tri):
            ids = np.array(around[int(key[c])])
            ids = ids[unit[ids] @ unit[f] > limit]
            s = fn[ids].sum(0)
            n[f, k] = s / max(np.linalg.norm(s), 1e-12)
    return Part(part.v, part.t, n, part.slot)


def to_object(name: str, parts: list[Part], materials: dict[str, bpy.types.Material]) -> bpy.types.Object:
    """One mesh object of several parts. Corners of a vertex whose normals differ little share one, so the file keeps few vertices."""
    slots = sorted({p.slot for p in parts})
    vs, ts, ns, ms = [], [], [], []
    base = 0
    for p in parts:
        used, inv = np.unique(p.t.ravel(), return_inverse=True)
        vs.append(p.v[used])
        ts.append(inv.reshape(-1, 3) + base)
        ns.append(_share(inv.reshape(-1, 3), p.n))
        ms.append(np.full(len(p.t), slots.index(p.slot), np.int32))
        base += len(used)
    v, t, n, m = np.concatenate(vs), np.concatenate(ts).astype(np.int32), np.concatenate(ns), np.concatenate(ms)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v))
    me.vertices.foreach_set("co", v.ravel())
    me.loops.add(len(t) * 3)
    me.loops.foreach_set("vertex_index", t.ravel())
    me.polygons.add(len(t))
    me.polygons.foreach_set("loop_start", (np.arange(len(t)) * 3).astype(np.int32))
    for s in slots:
        me.materials.append(materials[s])
    me.polygons.foreach_set("material_index", m)
    me.polygons.foreach_set("use_smooth", np.ones(len(t), bool))
    me.update(calc_edges=True)
    me.normals_split_custom_set(n.reshape(-1, 3).tolist())
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _share(t: np.ndarray, n: np.ndarray, within_deg: float = 26.0) -> np.ndarray:
    limit = np.cos(np.radians(within_deg))
    flat, out = n.reshape(-1, 3), n.reshape(-1, 3).copy()
    order = np.argsort(t.ravel(), kind="stable")
    ids = t.ravel()[order]
    starts = np.flatnonzero(np.r_[True, ids[1:] != ids[:-1]])
    ends = np.r_[starts[1:], len(ids)]
    for a, b in zip(starts, ends):
        left = list(order[a:b])
        while left:
            first = flat[left[0]]
            same = [c for c in left if flat[c] @ first > limit]
            s = flat[same].sum(0)
            out[same] = s / max(np.linalg.norm(s), 1e-9)
            left = [c for c in left if c not in same]
    return out.reshape(n.shape)


def check_facing(part: Part) -> dict:
    """What a wrongly wound mesh would show: the share of the surface whose corners' normals look against its winding, and the volume it encloses."""
    fn = _face_normals(part.v, part.t)
    area = np.linalg.norm(fn, axis=1)
    against = (part.n.mean(1) * fn).sum(1) < 0
    tri = part.v[part.t].astype(np.float64)
    volume = float((tri[:, 0] * np.cross(tri[:, 1], tri[:, 2])).sum() / 6.0)
    return {"against": round(float(area[against].sum() / max(area.sum(), 1e-9)), 5), "volume": round(volume, 4)}
