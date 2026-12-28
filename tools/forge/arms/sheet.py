"""The one texture sheet both arms share (the right arm is the mirrored left): where every part lies on it, and what its texels stand on."""
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.ndimage import distance_transform_edt

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "people"))

SIZE = 4096
# left, bottom, width, height in pixels of the 4096 sheet
PLACE = {"hand": (24, 24, 2370, 4040), "wool": (2440, 1130, 1630, 2940), "cuff": (2440, 540, 1630, 560), "linen": (2440, 24, 1200, 480)}
MARGIN = 12


class Mesh:
    """Quads with one UV per corner; `more`: values by vertex that go along when it is made finer."""

    def __init__(self, v, f, uv, more=None) -> None:
        self.v, self.f, self.uv = np.asarray(v, float), np.asarray(f, int), np.asarray(uv, float)
        self.more = {} if more is None else more

    def tris(self) -> tuple:
        a = np.array([[0, 1, 2], [0, 2, 3]])
        return self.f[:, a].reshape(-1, 3), self.uv[:, a].reshape(-1, 3, 2)

    def normals(self, weld=None) -> np.ndarray:
        """By vertex; `weld`: vertices with the same number share one (the seam of a tube)."""
        q = self.v[self.f]
        n = np.cross(q[:, 2] - q[:, 0], q[:, 3] - q[:, 1])
        out = np.zeros_like(self.v)
        for k in range(4):
            np.add.at(out, self.f[:, k], n)
        if weld is not None:
            s = np.zeros((weld.max() + 1, 3))
            np.add.at(s, weld, out)
            out = s[weld]
        return out / np.maximum(np.linalg.norm(out, axis=1), 1e-12)[:, None]

    def tangents(self, n: np.ndarray) -> np.ndarray:
        t, u = self.tris()
        p = self.v[t]
        e, g = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]
        a, b = u[:, 1] - u[:, 0], u[:, 2] - u[:, 0]
        d = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]
        T = (e * b[:, 1:2] - g * a[:, 1:2]) * np.sign(d)[:, None]
        out = np.zeros_like(self.v)
        for k in range(3):
            np.add.at(out, t[:, k], T)
        out -= n * (out * n).sum(1)[:, None]
        self.hand = np.sign(np.median(d))
        return out / np.maximum(np.linalg.norm(out, axis=1), 1e-12)[:, None]

    def finer(self, times: int) -> "Mesh":
        """Catmull-Clark, the UVs only halved."""
        m = bpy.data.meshes.new("finer")
        m.from_pydata(self.v.tolist(), [], self.f.tolist())
        lay = m.uv_layers.new(name="uv")
        lay.data.foreach_set("uv", self.uv.reshape(-1))
        for k, a in self.more.items():
            for c in range(a.shape[1]):
                at = m.attributes.new(f"{k}.{c}", "FLOAT", "POINT")
                at.data.foreach_set("value", a[:, c].astype(np.float32))
        o = bpy.data.objects.new("finer", m)
        bpy.context.scene.collection.objects.link(o)
        s = o.modifiers.new("s", "SUBSURF")
        s.levels, s.uv_smooth, s.boundary_smooth = times, "NONE", "ALL"
        e = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
        d = e.to_mesh()
        v = np.empty(len(d.vertices) * 3)
        d.vertices.foreach_get("co", v)
        f = np.array([p.vertices[:] for p in d.polygons])
        uv = np.empty(len(d.loops) * 2)
        d.uv_layers["uv"].data.foreach_get("uv", uv)
        more = {}
        for k, a in self.more.items():
            cols = []
            for c in range(a.shape[1]):
                x = np.empty(len(d.vertices), np.float32)
                d.attributes[f"{k}.{c}"].data.foreach_get("value", x)
                cols.append(x)
            more[k] = np.stack(cols, 1)
        e.to_mesh_clear()
        bpy.data.objects.remove(o)
        return Mesh(v.reshape(-1, 3), f, uv.reshape(-1, 4, 2), more)


def grid(v: np.ndarray, run: np.ndarray, place: str, more=None, inside=False) -> Mesh:
    """A tube (rows, columns, 3) cut open along column 0. `run`: length by row; `inside`: its faces look the other way."""
    L, n = v.shape[:2]
    w = np.concatenate([v, v[:, :1]], 1)
    f = [(k * (n + 1) + i, k * (n + 1) + i + 1, (k + 1) * (n + 1) + i + 1, (k + 1) * (n + 1) + i) for k in range(L - 1) for i in range(n)]
    x, y, W, Hh = PLACE[place]
    a, b = np.meshgrid(np.arange(n + 1) / n, run / run[-1])
    at = np.stack([x + a * W, y + b * Hh], -1)
    more = {k: np.concatenate([q, q[:, :1]], 1).reshape(L * (n + 1), -1) for k, q in (more or {}).items()}
    f = np.array(f)[:, ::-1] if inside else np.array(f)
    return Mesh(w.reshape(-1, 3), f, (at / SIZE).reshape(-1, 2)[f], more)


def seam_of(L: int, n: int) -> np.ndarray:
    """`weld` for the vertices of grid()."""
    i = np.arange(L * (n + 1))
    return np.where(i % (n + 1) == n, i - n, i)


def unfold(v: np.ndarray, f: list, up: np.ndarray, place: str) -> np.ndarray:
    """UVs of a hand cut round its edge into back and palm (`up`: by face, which side of the hand it lies on). By corner."""
    m = bpy.data.meshes.new("unfold")
    m.from_pydata(v.tolist(), [], [list(q) for q in f])
    o = bpy.data.objects.new("unfold", m)
    bpy.context.scene.collection.objects.link(o)
    side = {}
    for k, q in enumerate(f):
        for i in range(4):
            side.setdefault(tuple(sorted((q[i], q[(i + 1) % 4]))), []).append(up[k])
    for e in m.edges:
        s = side[tuple(sorted(e.vertices[:]))]
        e.use_seam = bool(len(s) == 2 and s[0] != s[1])
    m.uv_layers.new(name="uv")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(m.loops) * 2)
    m.uv_layers["uv"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 4, 2)
    bpy.data.objects.remove(o)
    X, Y, W, Hh = PLACE[place]
    F = np.array(f)
    out = np.empty_like(uv)
    k = 1e9
    parts = []
    for s in (True, False):
        q = uv[up == s]
        p = v[F[up == s]]
        # the way from the wrist to the fingertips (x of the T-pose) runs along the sheet
        A = np.c_[q.reshape(-1, 2), np.ones(len(q) * 4)]
        g = np.linalg.lstsq(A, p[..., 0].reshape(-1), rcond=None)[0][:2]
        g /= np.linalg.norm(g)
        q = np.stack([q @ g, q @ np.array([-g[1], g[0]])], -1)
        a = lambda z: 0.5 * abs(np.cross(z[:, 2] - z[:, 0], z[:, 3] - z[:, 1])).reshape(len(z), -1)
        area = 0.5 * np.linalg.norm(np.cross(p[:, 2] - p[:, 0], p[:, 3] - p[:, 1]), axis=1).sum()
        flat = 0.5 * abs((q[:, 2, 0] - q[:, 0, 0]) * (q[:, 3, 1] - q[:, 1, 1]) - (q[:, 2, 1] - q[:, 0, 1]) * (q[:, 3, 0] - q[:, 1, 0])).sum()
        q = q * np.sqrt(area / flat)
        q -= q.reshape(-1, 2).min(0)
        parts.append(q)
        k = min(k, W / q[..., 0].max())
    tall = sum(q[..., 1].max() for q in parts)
    k = min(k, (Hh - 2 * MARGIN) / tall)
    y = Y
    for s, q in zip((True, False), parts):
        out[up == s] = np.stack([X + q[..., 0] * k, y + q[..., 1] * k], -1) / SIZE
        y += q[..., 1].max() * k + 2 * MARGIN
    print("hand: pixels per mm of life", round(k / 1000, 2))
    return out


def raster(m: Mesh, values: np.ndarray, size: int = SIZE) -> tuple:
    """Draws values by vertex into the sheet: (picture, where it was drawn). Row 0 is the bottom."""
    t, uv = m.tris()
    C, uv = values[t], uv * size - 0.5
    out, done = np.zeros((size, size, values.shape[1]), np.float32), np.zeros((size, size), bool)
    lo, hi = np.ceil(uv.min(1)).astype(int).clip(0), np.floor(uv.max(1)).astype(int).clip(max=size - 1)
    box = (hi - lo + 1).clip(0)
    many = box.prod(1)
    for part in np.array_split(np.arange(len(t)), max(1, int(many.sum() / 3e6))):
        c = many[part]
        tri = np.repeat(part, c)
        i = np.arange(len(tri)) - np.repeat(np.cumsum(c) - c, c)
        w = np.maximum(box[tri, 0], 1)
        x, y = lo[tri, 0] + i % w, lo[tri, 1] + i // w
        a, b, d = uv[tri, 0], uv[tri, 1], uv[tri, 2]
        area = (b[:, 0] - a[:, 0]) * (d[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (d[:, 0] - a[:, 0])
        area = np.where(abs(area) < 1e-9, 1e-9, area)
        q = ((x - a[:, 0]) * (d[:, 1] - a[:, 1]) - (y - a[:, 1]) * (d[:, 0] - a[:, 0])) / area
        r = ((b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (b[:, 1] - a[:, 1]) * (x - a[:, 0])) / area
        ok = (q > -1e-4) & (r > -1e-4) & (q + r < 1.0001)
        x, y, tri, q, r = x[ok], y[ok], tri[ok], q[ok, None], r[ok, None]
        out[y, x] = C[tri, 0] * (1 - q - r) + C[tri, 1] * q + C[tri, 2] * r
        done[y, x] = True
    return out, done


def spread(done: np.ndarray, far: int = MARGIN) -> tuple:
    """Texels just outside a part, and the ones they copy."""
    dist, (iy, ix) = distance_transform_edt(~done, return_indices=True)
    y, x = np.nonzero((dist > 0) & (dist <= far))
    return (y, x), (iy[y, x], ix[y, x])


def open_sky(v: np.ndarray, n: np.ndarray, around: list, reach: float, rays: int = 72, seed: int = 1) -> np.ndarray:
    """How much of the half sky over every vertex is free of `around` ([(places, quads)]) within `reach`."""
    V = np.concatenate([a for a, _ in around])
    F, k = [], 0
    for a, f in around:
        F.append(np.asarray(f) + k)
        k += len(a)
    T = BVHTree.FromPolygons(V.tolist(), [tuple(q) for q in np.concatenate(F).tolist()])
    rng = np.random.default_rng(seed)
    d = rng.normal(size=(rays, 3))
    d /= np.linalg.norm(d, axis=1)[:, None]
    out = np.empty(len(v))
    for i in range(len(v)):
        m = n[i] + d * 0.999                                   # spread like the light a flat surface takes
        m /= np.linalg.norm(m, axis=1)[:, None]
        p = Vector(v[i] + n[i] * 0.0006)
        out[i] = sum(T.ray_cast(p, Vector(q), reach)[0] is None for q in m) / rays
    return out
