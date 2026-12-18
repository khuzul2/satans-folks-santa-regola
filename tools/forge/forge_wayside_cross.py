"""Wayside cross of the crossroads (PM1-A1): a 17th-century Apennine "croce viaria" on stepped stone, forged iron cross on top.

Run through tools/forge/build_wayside_cross.py (mesh -> paint -> export). This file is the Blender side, two phases:
    blender --background --factory-startup --python forge_wayside_cross.py -- mesh   <tmpdir>
    blender --background --factory-startup --python forge_wayside_cross.py -- export <tmpdir> <paintdir>

Deterministic (fixed seeds). Metres, Z up in Blender (Y up in the .glb), origin at the middle of the footprint on the ground,
the niche faces Blender -Y (= Godot +Z). Two objects: Stone (stone + earth mound + loose chunks, class per face) and Iron.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import wayside_noise as wn  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT_GLB = ROOT / "assets" / "forged" / "props" / "wayside_cross.glb"
OUT_JSON = ROOT / "assets" / "forged" / "props" / "wayside_cross.json"

STONE, SOIL = 0, 1


# ------------------------------------------------------------------------------------------------------ builders

def _axis_coords(h: float, r: float, step: float, extra: list[float] | None = None) -> list[float]:
    """Lattice lines along one axis of a rounded box with half size h and bevel r: tight lines in the bevel zone."""
    inner = max(h - r, 0.0)
    n = max(int(round(2 * inner / step)), 1)
    mid = [-inner + 2 * inner * k / n for k in range(1, n)]
    if extra:
        mid = sorted(set([round(v, 5) for v in mid + [e for e in extra if abs(e) < inner - 0.02]]))
    zone = [r * 0.5]
    lo = [-h, -h + zone[0], -inner] if inner > 0 else [-h]
    hi = [inner, h - zone[0], h] if inner > 0 else [h]
    return sorted(set([round(v, 5) for v in lo + mid + hi]))


def rbox(size, r: float, step: float, center=(0, 0, 0), cls: int = STONE, hole=None, hole_depth: float = 0.1,
         xs=None, ys=None, zs=None):
    """Rounded box surface as an (V, Q, cls) triple. hole(x,z)->bool carves a niche in the -Y face."""
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    cx = xs or _axis_coords(hx, r, step)
    cy = ys or _axis_coords(hy, r, step)
    cz = zs or _axis_coords(hz, r, step)
    coords = [cx, cy, cz]
    half = [hx, hy, hz]
    verts: list[tuple[float, float, float]] = []
    index: dict[tuple, int] = {}

    def project(p):
        q = [min(max(p[i], -(half[i] - r)), half[i] - r) for i in range(3)]
        n = [p[i] - q[i] for i in range(3)]
        ln = math.sqrt(sum(v * v for v in n))
        if ln < 1e-9:
            return p
        return tuple(q[i] + n[i] / ln * r for i in range(3))

    def vid(key, pos):
        if key not in index:
            index[key] = len(verts)
            verts.append((pos[0] + center[0], pos[1] + center[1], pos[2] + center[2]))
        return index[key]

    quads: list[tuple[int, int, int, int]] = []
    for a in range(3):
        for sign in (-1, 1):
            u, v = (a + 1) % 3, (a + 2) % 3
            for i in range(len(coords[u]) - 1):
                for j in range(len(coords[v]) - 1):
                    cell = []
                    for du, dv in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        idx = [0, 0, 0]
                        idx[u], idx[v] = i + du, j + dv
                        idx[a] = 0 if sign < 0 else len(coords[a]) - 1
                        p = [coords[k][idx[k]] for k in range(3)]
                        cell.append((tuple(idx), project(tuple(p))))
                    ids = [vid(k, pos) for k, pos in cell]
                    if sign < 0:
                        ids = ids[::-1]
                    quads.append(tuple(ids))
    cls = [cls] * len(quads)
    V = np.array(verts, dtype=np.float64)
    Q = [list(q) for q in quads]
    if hole is not None:
        V, Q, cls = _carve(V, Q, cls, center, hole, hole_depth, cx, cz, hy, r, cy)
    return V, np.array(Q, dtype=np.int64), np.array(cls, dtype=np.int64)


def _carve(V, Q, cls, center, hole, depth, cx, cz, hy, r, cy):
    """Remove -Y face cells whose centre passes hole(x,z) and add the recess: walls and a back."""
    front_y = center[1] - hy
    front = []
    keep_q, keep_c = [], []
    for q, c in zip(Q, cls):
        p = V[q]
        if np.all(np.abs(p[:, 1] - front_y) < 1e-6):
            m = p.mean(axis=0)
            if hole(m[0] - center[0], m[2] - center[2]):
                front.append(q)
                continue
        keep_q.append(q)
        keep_c.append(c)
    # recess: duplicate the vertices of removed cells at depth
    back_of: dict[int, int] = {}
    V = [list(v) for v in V]

    def back(i):
        if i not in back_of:
            back_of[i] = len(V)
            V.append([V[i][0], V[i][1] + depth, V[i][2]])
        return back_of[i]

    edge_count: dict[tuple[int, int], int] = {}
    for q in front:
        for k in range(4):
            a, b = q[k], q[(k + 1) % 4]
            key = (min(a, b), max(a, b))
            edge_count[key] = edge_count.get(key, 0) + 1
    for q in front:
        keep_q.append([back(q[3]), back(q[2]), back(q[1]), back(q[0])])      # back face looks toward -Y
        keep_c.append(STONE)
        for k in range(4):
            a, b = q[k], q[(k + 1) % 4]
            if edge_count[(min(a, b), max(a, b))] == 1:                    # boundary edge of the hole: wall quad
                keep_q.append([a, b, back(b), back(a)][::-1] if False else [b, a, back(a), back(b)])
                keep_c.append(STONE)
    return np.array(V), keep_q, keep_c


def loft(points: np.ndarray, rings: list[tuple[float, float, float]], width_dir, thick_dir, cls: int = STONE, cap: bool = True):
    """Sweep a rectangle along the polyline `points` (N,3). rings[k] = (t unused, half_width, half_thick) per point."""
    n = len(points)
    wd = np.array(width_dir, dtype=np.float64)
    td = np.array(thick_dir, dtype=np.float64)
    verts = []
    for k in range(n):
        _, hw, ht = rings[k]
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            verts.append(points[k] + wd * hw * sx + td * ht * sy)
    quads = []
    for k in range(n - 1):
        for e in range(4):
            a, b = k * 4 + e, k * 4 + (e + 1) % 4
            c, d = (k + 1) * 4 + (e + 1) % 4, (k + 1) * 4 + e
            quads.append([a, b, c, d])
    if cap:
        quads.append([3, 2, 1, 0])
        quads.append([(n - 1) * 4 + i for i in range(4)])
    # orientation fixed afterwards by flip_outward
    return np.array(verts), np.array(quads), np.full(len(quads), cls)


def torus_ring(center, radius, hw, ht, segs, cls=STONE):
    """Rectangular-section ring in the XZ plane."""
    verts, quads = [], []
    for s in range(segs):
        a = math.tau * s / segs
        ca, sa = math.cos(a), math.sin(a)
        for dr, dy in ((-hw, -ht), (hw, -ht), (hw, ht), (-hw, ht)):
            rr = radius + dr
            verts.append((center[0] + ca * rr, center[1] + dy, center[2] + sa * rr))
    for s in range(segs):
        t = (s + 1) % segs
        for e in range(4):
            quads.append([s * 4 + e, s * 4 + (e + 1) % 4, t * 4 + (e + 1) % 4, t * 4 + e])
    return np.array(verts), np.array(quads), np.full(len(quads), cls)


def flip_outward(V: np.ndarray, Q: np.ndarray, centre_hint: np.ndarray) -> np.ndarray:
    """Make every quad wind so its normal points away from centre_hint (rows)."""
    Q = Q.copy()
    for i, q in enumerate(Q):
        p = V[q]
        n = np.cross(p[1] - p[0], p[2] - p[0]) + np.cross(p[2] - p[0], p[3] - p[0])
        c = p.mean(axis=0)
        if np.dot(n, c - centre_hint) < 0:
            Q[i] = q[::-1]
    return Q


def merge(parts):
    Vs, Qs, Cs, off = [], [], [], 0
    for V, Q, C in parts:
        Vs.append(V)
        Qs.append(Q + off)
        Cs.append(C)
        off += len(V)
    return np.concatenate(Vs), np.concatenate(Qs), np.concatenate(Cs)


def displace(V: np.ndarray, Q: np.ndarray, amp: float, freq: float, seed: int, chips: list[tuple] | None = None,
             floor_z: float | None = None) -> np.ndarray:
    """Noise along area-weighted vertex normals; chips = (centre, radius, depth) bites pulled inward."""
    N = np.zeros_like(V)
    for k in range(4):
        a, b, c = V[Q[:, k]], V[Q[:, (k + 1) % 4]], V[Q[:, (k + 3) % 4]]
        fn = np.cross(b - a, c - a)
        np.add.at(N, Q[:, k], fn)
    ln = np.linalg.norm(N, axis=1, keepdims=True)
    N = N / np.maximum(ln, 1e-9)
    d = (wn.fbm3(V * freq, 3, seed) - 0.5) * 2.0 * amp + (wn.fbm3(V * freq * 4.3, 2, seed + 9) - 0.5) * 2.0 * amp * 0.25
    W = V + N * d[:, None]
    if chips:
        for c, rad, depth in chips:
            dist = np.linalg.norm(W - np.array(c), axis=1)
            k = np.clip(1.0 - dist / rad, 0.0, 1.0) ** 1.5
            W = W - N * (k * depth)[:, None]
    if floor_z is not None:
        W[:, 2] = np.maximum(W[:, 2], floor_z)
    return W


def slab(size, z0, r, step, seed, yaw=0.0, off=(0.0, 0.0), amp=0.016, chips=None, hole=None, hole_depth=0.12,
         xs=None, zs=None, tilt=(0.0, 0.0), cls=STONE):
    V, Q, C = rbox(size, r, step, (0, 0, 0), cls, hole=hole, hole_depth=hole_depth, xs=xs, zs=zs)
    zmid = z0 + size[2] / 2
    local = [((c[0], c[1], c[2] - zmid), rad, d) for c, rad, d in (chips or [])]
    V = displace(V, Q, amp, 3.1, seed, local)
    cy, sy = math.cos(yaw), math.sin(yaw)
    X = V[:, 0] * cy - V[:, 1] * sy
    Y = V[:, 0] * sy + V[:, 1] * cy
    Z = V[:, 2]
    X, Y = X + off[0], Y + off[1]
    Z = Z + z0 + size[2] / 2 + X * tilt[0] + Y * tilt[1]
    return np.stack([X, Y, Z], axis=1), Q, C


def step_ring(outer: float, width: float, z0: float, h: float, seed: int, yaws, settle):
    """A square step made of four framing blocks (front, back, left, right) plus a hidden core."""
    parts = []
    half = outer / 2
    inner_len = outer - 2 * width
    specs = [((outer, width), (0.0, -(half - width / 2)), yaws[0]), ((outer, width), (0.0, half - width / 2), yaws[1]),
             ((width, inner_len + 0.04), (-(half - width / 2), 0.0), yaws[0] * 0.7), ((width, inner_len + 0.04), (half - width / 2, 0.0), -yaws[1])]
    rng = np.random.default_rng(seed)
    for k, (sz, off, yw) in enumerate(specs):
        dz = settle[k][1]
        gap = 0.012
        size = (sz[0] - gap, sz[1] - gap, h + dz * 0.0)
        cx = off[0] + (rng.random() - 0.5) * 0.02
        cy = off[1] + (rng.random() - 0.5) * 0.02
        parts.append(slab(size, z0 + dz, 0.05, 1.0, seed + k, yaw=yw * 0.4, off=(cx, cy), amp=0.022,
                          tilt=((rng.random() - 0.5) * 0.012, (rng.random() - 0.5) * 0.012),
                          chips=[((cx + size[0] * 0.5 * (1 if rng.random() > 0.5 else -1), cy + size[1] * 0.5 * (1 if rng.random() > 0.5 else -1), z0 + h), 0.26, 0.06),
                                 ((cx + (rng.random() - 0.5) * size[0], cy + size[1] * 0.5 * (1 if rng.random() > 0.5 else -1), z0 + h), 0.18, 0.04)]))
    parts.append(slab((inner_len + 0.1, inner_len + 0.1, h - 0.03), z0, 0.02, 3.0, seed + 9, amp=0.0))
    return parts


def build_stone() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    parts = []
    # rough-hewn steps laid as framing blocks with open joints, each a little askew, heaved and chipped
    parts += step_ring(2.30, 0.62, 0.0, 0.27, 11, (0.025, 0.012), settle=((0.0, 0.0), (0.0, -0.025), (0.0, 0.012), (0.0, 0.0)))
    parts += step_ring(1.72, 0.50, 0.26, 0.25, 21, (-0.03, 0.02), settle=((0.0, 0.014), (0.0, 0.0), (0.0, -0.02), (0.0, 0.01)))
    parts.append(slab((1.22, 1.20, 0.24), 0.50, 0.04, 0.28, 13, yaw=0.03, off=(0.01, 0.0), amp=0.016,
                      chips=[((0.6, 0.6, 0.74), 0.2, 0.05), ((-0.6, -0.55, 0.7), 0.18, 0.04)]))
    parts.append(slab((0.92, 0.90, 0.14), 0.74, 0.03, 0.5, 14, yaw=-0.02, amp=0.012,
                      chips=[((0.45, -0.44, 0.84), 0.15, 0.03)]))
    # pedestal with a niche for the votive candle on the -Y face
    niche_z = (1.28, 1.68)                       # world z of the niche (local to the plinth below)
    pz0, ph = 0.88, 0.92
    nz0, nz1 = niche_z[0] - (pz0 + ph / 2), niche_z[1] - (pz0 + ph / 2)

    def hole(x, z):
        if abs(x) > 0.18:
            return False
        if z < nz0 or z > nz1:
            return False
        zc = nz1 - 0.18
        if z > zc:
            return (x / 0.18) ** 2 + ((z - zc) / (nz1 - zc)) ** 2 < 1.0
        return True
    xs = [-0.33, -0.3, -0.26, -0.15, -0.075, 0.0, 0.075, 0.15, 0.26, 0.3, 0.33]
    xs = sorted(set([-0.35, -0.33, -0.29, -0.18, -0.06, 0.06, 0.18, 0.29, 0.33, 0.35]))
    zs = sorted(set([-ph / 2, -ph / 2 + 0.025, -ph / 2 + 0.07] + [round(nz0 + k * (nz1 - nz0) / 4, 4) for k in range(5)] +
                    [ph / 2 - 0.07, ph / 2 - 0.025, ph / 2]))
    parts.append(slab((0.70, 0.66, ph), pz0, 0.03, 0.6, 15, yaw=0.015, amp=0.011, xs=xs, zs=zs, hole=hole, hole_depth=0.13,
                      chips=[((0.34, 0.3, 1.75), 0.16, 0.03), ((-0.33, -0.31, 0.95), 0.14, 0.03)]))
    parts.append(slab((0.86, 0.82, 0.15), 1.80, 0.035, 0.5, 16, yaw=-0.012, amp=0.012,
                      chips=[((-0.42, -0.4, 1.95), 0.16, 0.035), ((0.43, 0.38, 1.95), 0.14, 0.03)]))
    # tapered shaft with chamfered corners: lean 4 mm per metre, 2 cm bow
    zs_sh = [round(v, 4) for v in np.linspace(-0.625, 0.625, 7)]
    V, Q, C = rbox((0.42, 0.42, 1.25), 0.055, 0.3, (0, 0, 0), STONE, zs=[-0.625, -0.6, -0.575] + zs_sh[1:-1] + [0.575, 0.6, 0.625])
    t = (V[:, 2] + 0.625) / 1.25
    sc = 1.0 - 0.27 * t
    V[:, 0] *= sc
    V[:, 1] *= sc
    V[:, 0] += 0.012 * np.sin(t * math.pi) + 0.006 * t
    V = displace(V, Q, 0.011, 2.4, 17, [((0.2, -0.2, 0.2), 0.18, 0.035), ((-0.15, 0.17, -0.3), 0.14, 0.03)])
    V[:, 2] += 1.95 + 0.625
    parts.append((V, Q, C))
    # capital: a short block with a cap, where the iron cross is leaded in
    parts.append(slab((0.44, 0.44, 0.13), 3.20, 0.03, 0.5, 18, yaw=0.05, amp=0.008, chips=[((0.2, 0.2, 3.3), 0.1, 0.02)]))
    parts.append(slab((0.34, 0.34, 0.07), 3.33, 0.025, 0.5, 19, yaw=-0.04, amp=0.006))
    # loose fallen chunks around the base
    for (px, py, pz, sx, sy, sz, yaw, seed) in ((1.55, -0.55, 0.0, 0.34, 0.26, 0.2, 0.7, 31), (-1.5, 0.6, 0.0, 0.28, 0.4, 0.17, 0.2, 32),
                                                (-0.9, -1.55, 0.0, 0.24, 0.2, 0.12, 0.5, 34)):
        parts.append(slab((sx, sy, sz), pz - 0.02, 0.045, 0.3, seed, yaw=yaw, off=(px, py), amp=0.02, chips=[((sx / 2, sy / 2, pz - 0.02 + sz), 0.12, 0.04)]))
    # earth heaped around the foot, rising against the first step
    parts.append(build_mound())
    print('[forge] stone quads per part', [len(p[1]) for p in parts])
    V, Q, C = merge(parts)
    return V, Q, C


def build_mound():
    segs, rings = 28, 4
    verts, quads = [], []
    for s in range(segs):
        a = math.tau * s / segs
        # exterior of the first step is a rectangle, so the mound starts on a squarish outline
        for k in range(rings):
            t = k / (rings - 1)
            ca, sa = math.cos(a), math.sin(a)
            sq = 1.0 / max(abs(ca), abs(sa))                      # square-ish inner outline radius
            r_in = 1.12 * sq * 0.97
            r_out = 1.95 + 0.30 * math.sin(a * 3 + 1.0) + 0.18 * math.sin(a * 7)
            r = r_in * (1 - t) + r_out * t
            z = 0.17 * (1 - t) ** 1.2 - 0.12 * t ** 2 - 0.02 + 0.04 * math.sin(a * 5 + k) * (1 - t)
            verts.append((ca * r, sa * r, z))
    for s in range(segs):
        n = (s + 1) % segs
        for k in range(rings - 1):
            quads.append([s * rings + k, n * rings + k, n * rings + k + 1, s * rings + k + 1])
    V = np.array(verts)
    Q = np.array(quads)
    V = displace(V, Q, 0.06, 2.2, 41)
    Q = flip_up(V, Q)
    return V, Q, np.full(len(Q), SOIL)


def flip_up(V, Q):
    Q = Q.copy()
    for i, q in enumerate(Q):
        p = V[q]
        n = np.cross(p[1] - p[0], p[2] - p[0]) + np.cross(p[2] - p[0], p[3] - p[0])
        if n[2] < 0:
            Q[i] = q[::-1]
    return Q


def build_iron() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    parts = []
    zb = 3.40                                   # top of the stone capital
    ztop = 4.30
    zc = 3.98                                   # crossing height
    ax = 0.37                                   # arm reach
    # vertical bar: spike into the stone, collar, bar, flared top terminal
    def bar(p0, p1, hw0, hw1, ht, wdir, tdir, nseg=6, flare=None):
        pts = np.array([np.array(p0) + (np.array(p1) - np.array(p0)) * k / nseg for k in range(nseg + 1)])
        rings = [(0, hw0 + (hw1 - hw0) * k / nseg, ht) for k in range(nseg + 1)]
        return loft(pts, rings, wdir, tdir, STONE, cap=flare is None)
    def terminal(p, d, wdir, tdir, hw=0.026, ht=0.021):
        """Spade terminal: narrow neck, wide leaf, point."""
        p = np.array(p)
        d = np.array(d)
        prof = [(0.0, hw, ht), (0.035, hw * 0.8, ht), (0.09, hw * 2.6, ht * 0.9), (0.125, hw * 3.0, ht * 0.8),
                (0.17, hw * 1.7, ht * 0.6), (0.205, hw * 0.35, ht * 0.5)]
        pts = np.array([p + d * t for t, _, _ in prof])
        return loft(pts, prof, wdir, tdir, STONE, cap=True)
    X, Y, Zd = (1, 0, 0), (0, 1, 0), (0, 0, 1)
    # collar and plinth of the cross
    parts.append(loft(np.array([[0, 0, zb], [0, 0, zb + 0.035], [0, 0, zb + 0.045], [0, 0, zb + 0.09]]),
                      [(0, 0.062, 0.062), (0, 0.062, 0.062), (0, 0.04, 0.04), (0, 0.04, 0.04)], X, Y, STONE))
    parts.append(bar((0, 0, zb + 0.09), (0, 0, zc - 0.03), 0.026, 0.024, 0.021, X, Y, 5, flare=False))
    parts.append(bar((0, 0, zc - 0.03), (0, 0, ztop - 0.205), 0.025, 0.026, 0.021, X, Y, 4, flare=False))
    parts.append(terminal((0, 0, ztop - 0.205), Zd, X, Y))
    for sx in (-1, 1):
        parts.append(bar((sx * 0.0, 0, zc), (sx * (ax - 0.205 + 0.0), 0, zc), 0.025, 0.025, 0.021, Zd, Y, 6, flare=False))
        parts.append(terminal((sx * (ax - 0.205), 0, zc), (sx, 0, 0), Zd, Y))
    parts.append(torus_ring((0, 0, zc), 0.155, 0.014, 0.017, 16))
    # tiny fleur of rivets: four studs on the crossing
    V, Q, C = merge(parts)
    # forged, not machined: a hand-bent wobble
    V = V.copy()
    V[:, 1] += (wn.fbm3(V * 5.0, 2, 77) - 0.5) * 0.012
    V[:, 0] += (wn.fbm3(V * 3.0 + 5, 2, 78) - 0.5) * 0.014 * np.clip((V[:, 2] - zb) / 0.9, 0, 1)
    V = displace(V, Q, 0.0035, 9.0, 79)
    return V, Q, np.full(len(Q), STONE)


# ------------------------------------------------------------------------------------------------------- phases

def make_object(name: str, V: np.ndarray, Q: np.ndarray, C: np.ndarray) -> bpy.types.Object:
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in V.tolist()], [], [tuple(q) for q in Q.tolist()])
    me.update()
    me.attributes.new("cls", "INT", "FACE")
    me.attributes["cls"].data.foreach_set("value", C.astype(np.int32))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def unwrap(ob: bpy.types.Object, margin: float) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=margin)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")
    for p in ob.data.polygons:
        p.use_smooth = True


def dump_mesh(ob: bpy.types.Object, path: Path) -> None:
    me = ob.data
    me.calc_loop_triangles()
    nv = len(me.vertices)
    co = np.empty(nv * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    nrm = np.empty(nv * 3, dtype=np.float32)
    me.vertices.foreach_get("normal", nrm)
    tris = np.empty(len(me.loop_triangles) * 3, dtype=np.int32)
    me.loop_triangles.foreach_get("vertices", tris)
    tl = np.empty(len(me.loop_triangles) * 3, dtype=np.int32)
    me.loop_triangles.foreach_get("loops", tl)
    pi = np.empty(len(me.loop_triangles), dtype=np.int32)
    me.loop_triangles.foreach_get("polygon_index", pi)
    uv = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    cls = np.empty(len(me.polygons), dtype=np.int32)
    me.attributes["cls"].data.foreach_get("value", cls)
    np.savez_compressed(path, co=co.reshape(-1, 3), nrm=nrm.reshape(-1, 3), tris=tris.reshape(-1, 3), tl=tl.reshape(-1, 3),
                        uv=uv.reshape(-1, 2), cls=cls[pi], loop_vert=np.array([l.vertex_index for l in me.loops], dtype=np.int32))


def phase_mesh(tmp: Path) -> None:
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    V, Q, C = build_stone()
    stone = make_object("Stone", V, Q, C)
    V, Q, C = build_iron()
    iron = make_object("Iron", V, Q, C)
    unwrap(stone, 0.0025)
    unwrap(iron, 0.004)
    tmp.mkdir(parents=True, exist_ok=True)
    dump_mesh(stone, tmp / "stone.npz")
    dump_mesh(iron, tmp / "iron.npz")
    bpy.ops.wm.save_as_mainfile(filepath=str(tmp / "wayside.blend"))
    print("[forge] mesh done")


def plain_material(name: str, colour: tuple[float, float, float, float]) -> bpy.types.Material:
    """Placeholder Principled material: the game material (shaders/master_world.gdshader + the painted sets) is set in Godot."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = colour
    bsdf.inputs["Roughness"].default_value = 0.9
    return mat


def phase_export(tmp: Path, paint: Path) -> None:
    bpy.ops.wm.open_mainfile(filepath=str(tmp / "wayside.blend"))
    stone, iron = bpy.data.objects["Stone"], bpy.data.objects["Iron"]
    for ob, nm in ((stone, "wayside_stone"), (iron, "wayside_iron")):
        ob.data.materials.clear()
        ob.data.materials.append(plain_material(nm, (0.4, 0.38, 0.33, 1.0) if ob is stone else (0.12, 0.1, 0.09, 1.0)))
        ob.data.attributes.remove(ob.data.attributes["cls"])
    tris = {}
    lo = np.array([1e9] * 3)
    hi = np.array([-1e9] * 3)
    for ob in (stone, iron):
        ob.data.calc_loop_triangles()
        tris[ob.name] = len(ob.data.loop_triangles)
        co = np.array([v.co[:] for v in ob.data.vertices])
        lo, hi = np.minimum(lo, co.min(axis=0)), np.maximum(hi, co.max(axis=0))
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT_GLB), export_format="GLB", export_image_format="NONE", export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_cameras=False, export_lights=False,
                              export_extras=False, export_animations=False)
    # LOD1: collapse-decimate each object to a triangle target, same UVs and textures
    lod_tris = {}
    for ob, target in ((stone, 1500), (iron, 280)):
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        mod = ob.modifiers.new("lod1", "DECIMATE")
        mod.ratio = min(1.0, target / max(tris[ob.name], 1))
        bpy.ops.object.modifier_apply(modifier=mod.name)
        ob.data.calc_loop_triangles()
        lod_tris[ob.name] = len(ob.data.loop_triangles)
    OUT_LOD = OUT_GLB.with_name("wayside_cross_lod1.glb")
    bpy.ops.export_scene.gltf(filepath=str(OUT_LOD), export_format="GLB", export_image_format="NONE", export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_cameras=False, export_lights=False,
                              export_extras=False, export_animations=False)
    # blender (x,y,z) -> godot (x,z,-y)
    gmin = [float(lo[0]), float(lo[2]), float(-hi[1])]
    gmax = [float(hi[0]), float(hi[2]), float(-lo[1])]
    report = {"id": "wayside_cross", "budget_triangles": 8000, "lod1_budget_triangles": 2000, "triangles": sum(tris.values()), "triangles_per_object": tris, "lod1_triangles": sum(lod_tris.values()), "lod1_triangles_per_object": lod_tris,
              "lod1_file": OUT_LOD.relative_to(ROOT).as_posix(),
              "bounds": {"min": [round(v, 3) for v in gmin], "max": [round(v, 3) for v in gmax],
                         "size": [round(gmax[i] - gmin[i], 3) for i in range(3)]},
              "units": "metres, Y up, origin at the middle of the footprint on the ground, niche faces +Z",
              "file": OUT_GLB.relative_to(ROOT).as_posix(), "bytes": OUT_GLB.stat().st_size,
              "script": "tools/forge/build_wayside_cross.py"}
    OUT_JSON.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print("[forge] export done", report["triangles"], report["bounds"]["size"])


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    if argv[0] == "mesh":
        phase_mesh(Path(argv[1]))
    else:
        phase_export(Path(argv[1]), Path(argv[2]))


main()
