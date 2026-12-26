"""Garment helpers of the segmented body forge (M2-J): lofted extras (skirt, belt, brim, cape, panels, boxes) that live in the same
single surface as the body, carry a forced segment id and take their bone weights from the body vertex nearest to them.

Not run by itself: forge_segment_body.py imports it. Blender 5.3 Python only. Deterministic (mathutils noise with fixed offsets).

Conventions: Blender Z up, the body faces -Y, left of the body is +X. Angles run counter-clockwise seen from above, 0 = +X (left),
90 degrees = +Y (back), -90 degrees = -Y (front).
UV0 of extras goes into the strip v 0.80..1.0 of the atlas; the body's own UV0 is squeezed into v 0..0.78 (LANES, BODY_V).
"""
from __future__ import annotations

import math
from typing import Callable

import bmesh
import numpy as np
from mathutils import Matrix, Vector, kdtree, noise

import gear_moves as gv

BODY_V = 0.78
STRIP_V0 = 0.80
STRIP_V1 = 1.0
LANES = {"skirt": (0.00, 0.40), "belt": (0.40, 0.52), "head": (0.52, 0.78), "panel": (0.78, 1.00)}


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def clamp01(x: float) -> float:
    return 0.0 if x < 0.0 else 1.0 if x > 1.0 else x


def smooth(a: float, b: float, x: float) -> float:
    """smoothstep from a to b (works for a > b too)."""
    if a == b:
        return 0.0
    t = clamp01((x - a) / (b - a))
    return t * t * (3.0 - 2.0 * t)


def n3(p: Vector, seed: float, fx: float, fy: float = None, fz: float = None) -> float:  # type: ignore[assignment]
    """Perlin noise in -1..1, anisotropic frequencies, shifted by the seed."""
    fy = fx if fy is None else fy
    fz = fx if fz is None else fz
    return noise.noise(Vector((p.x * fx + seed * 7.31, p.y * fy + seed * 3.17, p.z * fz + seed * 1.93)))


class Kit:
    """Everything an extra needs: the bmesh, the data layers, a nearest-body-vertex tree and the body sections."""

    def __init__(self, bm: bmesh.types.BMesh, fr, rec: dict, group_index: dict[str, int], seed: float) -> None:
        self.bm = bm
        self.fr = fr
        self.rec = rec
        self.seed = seed
        self.gi = group_index
        self.col = bm.verts.layers.float_color["Col"]
        self.wear = bm.verts.layers.float["wear"]
        self.force = bm.faces.layers.int["force1"]
        self.dv = bm.verts.layers.deform.active
        self.uv0 = bm.loops.layers.uv.verify()
        self.body_verts = [v for v in bm.verts]
        self.tree = kdtree.KDTree(len(self.body_verts))
        for i, v in enumerate(self.body_verts):
            self.tree.insert(v.co, i)
        self.tree.balance()
        self.extra_tris = 0
        self.gown: dict | None = None                           # the skirt's rings, weights and top, for clothes that lie on it

    # ------------------------------------------------------------------------------------ body sections
    def section(self, z: float, band: float = 0.018, xmax: float = 0.30) -> tuple[float, float, float, float]:
        """(cx, cy, ax, ay) of the body outline at height z, arms excluded."""
        pts = [v.co for v in self.body_verts if abs(v.co.z - z) < band and abs(v.co.x) < xmax]
        if len(pts) < 4:
            band *= 3.0
            pts = [v.co for v in self.body_verts if abs(v.co.z - z) < band and abs(v.co.x) < xmax]
        xs = [p.x for p in pts]
        ys = [p.y for p in pts]
        return 0.5 * (max(xs) + min(xs)), 0.5 * (max(ys) + min(ys)), 0.5 * (max(xs) - min(xs)), 0.5 * (max(ys) - min(ys))

    # ------------------------------------------------------------------------------------ weights
    def copy_weights(self, nv: bmesh.types.BMVert) -> None:
        _co, idx, _d = self.tree.find(nv.co)
        src = self.body_verts[idx]
        nv[self.dv].clear()
        for g, w in src[self.dv].items():
            nv[self.dv][g] = w

    def set_weights(self, nv: bmesh.types.BMVert, weights: dict[str, float]) -> None:
        nv[self.dv].clear()
        tot = sum(weights.values())
        for name, w in weights.items():
            if w > 1e-4:
                nv[self.dv][self.gi[name]] = w / tot

    def weights_of(self, v: bmesh.types.BMVert) -> dict[str, float]:
        name = {i: n for n, i in self.gi.items()}
        return {name[g]: w for g, w in v[self.dv].items() if w > 0.0}

    def stiffen(self, verts: list, weights: dict[str, float] | None = None, only: tuple | None = None) -> None:
        """One set of weights for a whole rigid piece (gear_moves.py): the given ones, or the mean of its vertices, of the bones in `only`."""
        if weights is None:
            rows = np.zeros((len(verts), max(self.gi.values()) + 1))
            for i, v in enumerate(verts):
                for g, w in v[self.dv].items():
                    rows[i, g] = w
            if only is not None:
                rows *= np.isin(np.arange(rows.shape[1]), [self.gi[b] for b in only])
            row = gv.mean_weights(rows)
            weights = {n: float(row[i]) for n, i in self.gi.items() if row[i] > 0.0}
        for v in verts:
            self.set_weights(v, weights)

    # ------------------------------------------------------------------------------------ loft
    def loft(self, rings: list[list[Vector]], seg: int, colour: Callable | tuple, wear: Callable | float, lane: str,
             wrap: bool = True, weights: Callable | None = None, double: bool = False, uv_z: tuple[float, float] | None = None,
             flip: bool = False, mirror: bool = False) -> list:
        """mirror: u runs up one half and down the other, so a wrapped piece has no jump in its painted tone where it closes
        (the paint's noise lies in the UV; on a felt hat it was a hard line down the middle).
        Joins rings (top ring first, each ring a list of points, counter-clockwise from above) into quads.
        Outward faces for a ring order that turns counter-clockwise from above, top to bottom."""
        bm = self.bm
        n = len(rings[0])
        r = len(rings)
        u0, u1 = LANES[lane]
        zs = [sum(p.z for p in ring) / n for ring in rings]
        zmin, zmax = (min(zs), max(zs)) if uv_z is None else uv_z
        verts: list[list] = []
        for k, ring in enumerate(rings):
            row = []
            for i, p in enumerate(ring):
                v = bm.verts.new(p)
                c = colour(k, i) if callable(colour) else colour
                v[self.col] = c
                v[self.wear] = wear(k, i) if callable(wear) else wear
                if weights is not None:
                    self.set_weights(v, weights(p, k, i))
                else:
                    self.copy_weights(v)
                row.append(v)
            verts.append(row)
        verts2: list[list] = []
        if double:                                  # a second, reversed skin on copies of the vertices (Blender refuses two faces on one loop)
            for row in verts:
                row2 = []
                for v in row:
                    nv = bm.verts.new(v.co)
                    nv[self.col] = v[self.col]
                    nv[self.wear] = v[self.wear]
                    nv[self.dv].clear()
                    for g, w in v[self.dv].items():
                        nv[self.dv][g] = w
                    row2.append(nv)
                verts2.append(row2)
        faces = []
        span = n if wrap else n - 1
        for k in range(r - 1):
            for i in range(span):
                j = (i + 1) % n
                quad = [(k, i), (k + 1, i), (k + 1, j), (k, j)]
                if flip:
                    quad.reverse()
                try:
                    f = bm.faces.new([verts[a][b] for a, b in quad])
                except ValueError:
                    continue
                f[self.force] = seg + 1
                f.smooth = True
                for lo, (a, b) in zip(f.loops, quad):
                    ii = n if (wrap and i == n - 1 and b == 0) else b
                    u = u0 + (u1 - u0) * (ii / n if wrap else ii / max(1, n - 1))
                    if mirror and wrap:
                        u = u0 + (u1 - u0) * (1.0 - abs(2.0 * ii / n - 1.0))
                    vv = STRIP_V0 + (STRIP_V1 - STRIP_V0) * (1.0 - (zs[a] - zmin) / max(1e-6, (zmax - zmin)))
                    lo[self.uv0].uv = (u, min(STRIP_V1 - 0.002, max(STRIP_V0 + 0.002, vv)))
                faces.append(f)
                self.extra_tris += 2
                if double:
                    f2 = bm.faces.new(list(reversed([verts2[a][b] for a, b in quad])))
                    f2[self.force] = seg + 1
                    f2.smooth = True
                    for lo in f2.loops:
                        lo[self.uv0].uv = (u0 + 0.01, STRIP_V0 + 0.01)
                    self.extra_tris += 2
        return faces

    # ------------------------------------------------------------------------------------ ring helpers
    def ellipse_ring(self, z: float, cx: float, cy: float, ax: float, ay: float, n: int, radial: Callable | None = None,
                     start: float = 0.0, span: float = 2.0 * math.pi) -> list[Vector]:
        ring = []
        steps = n if span >= 2.0 * math.pi - 1e-6 else n - 1
        for i in range(n):
            th = start + span * i / max(1, steps)
            k = radial(th) if radial else 1.0
            ring.append(Vector((cx + ax * k * math.cos(th), cy + ay * k * math.sin(th), z)))
        return ring

    # ------------------------------------------------------------------------------------ boxes
    def box(self, centre: Vector, size: Vector, rot: Matrix, seg: int, colour: tuple, wear: float, lane: str = "belt") -> list:
        bm = self.bm
        hx, hy, hz = size.x / 2, size.y / 2, size.z / 2
        pts = [Vector((sx * hx, sy * hy, sz * hz)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        verts = []
        for p in pts:
            v = bm.verts.new(centre + rot @ p)
            v[self.col] = colour
            v[self.wear] = wear
            self.copy_weights(v)
            verts.append(v)
        idx = lambda sx, sy, sz: ((sx > 0) * 4 + (sy > 0) * 2 + (sz > 0))
        quads = [((-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)), ((1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)),
                 ((-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)), ((-1, 1, -1), (-1, 1, 1), (1, 1, 1), (1, 1, -1)),
                 ((-1, -1, -1), (-1, 1, -1), (1, 1, -1), (1, -1, -1)), ((-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        u0, u1 = LANES[lane]
        for q in quads:
            f = bm.faces.new([verts[idx(*c)] for c in q])
            f[self.force] = seg + 1
            f.smooth = False
            for lo, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                lo[self.uv0].uv = (u0 + (u1 - u0) * 0.2 + 0.04 * uv[0], STRIP_V0 + 0.02 + 0.04 * uv[1])
            self.extra_tris += 2
        bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f[self.force] == seg + 1 and f.verts[0] in verts])
        return verts
