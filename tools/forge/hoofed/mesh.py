"""From the implicit body to meshes: a fine one to take detail from, and the three levels the game shows, with one UV layout."""
from __future__ import annotations

import math

import bpy
import bmesh
import numpy as np
from scipy import sparse
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes

import sdf
import view
from anatomy import Animal, V


FACTOR = 4e-6                       # how strongly `density` outweighs the shape error in a collapse


def fine(A: Animal, h: float, smooth: int = 6):
    """Closed fine mesh of both halves, welded on the middle plane."""
    body = A.build() if not A.B.prims else A.B
    nd, _ = body.field()
    lo = (0, nd[:, 1].min() - .03, -2 * h)
    hi = (np.abs(nd[:, 0]).max() + .03, nd[:, 1].max() + .03, nd[:, 2].max() + .03)
    f, o = sdf.grid(body, lo, hi, h)
    z = o[2] + np.arange(f.shape[2]) * h
    f = np.maximum(f, (-z - .4 * h)[None, None, :].astype(np.float32))[2:]   # flat soles, off the grid plane; from the plane x = 0 on
    f[-1], f[:, 0], f[:, -1], f[:, :, 0], f[:, :, -1] = 1, 1, 1, 1, 1
    v, F, _, _ = marching_cubes(f, 0.0)
    v = v * h + np.array((0, o[1], o[2]))
    n = np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]])
    if (n * v[F[:, 0]] * (0, 1, 1)).sum() < 0:                             # outward: positive volume
        F = F[:, ::-1]
    mid = v[:, 0] < h * 1e-3
    v[mid, 0] = 0.0
    other = np.where(mid, np.arange(len(v)), np.cumsum(~mid) - 1 + len(v))
    V2 = np.concatenate((v, v[~mid] * (-1, 1, 1)))
    F2 = np.concatenate((F, other[F][:, ::-1]))
    F2 = _largest(F2, len(V2))
    used = np.unique(F2)
    m = np.full(len(V2), -1)
    m[used] = np.arange(len(used))
    V2, F2 = V2[used], m[F2]
    keep = V2[:, 2] < h * .5                                               # soles stay flat
    V2 = taubin(V2, F2, smooth, keep)
    V2[:, 2] = np.maximum(V2[:, 2], 0.0)
    return V2, F2


def _largest(F, n):
    g = sparse.coo_matrix((np.ones(len(F) * 2), (np.r_[F[:, 0], F[:, 1]], np.r_[F[:, 1], F[:, 2]])), (n, n))
    _, lab = sparse.csgraph.connected_components(g, directed=False)
    c = np.bincount(lab)
    good = c > c.max() * .002
    return F[good[lab[F[:, 0]]]]


def adjacency(F, n):
    e = np.concatenate((F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]))
    g = sparse.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
    g.data[:] = 1.0
    return sparse.diags(1.0 / np.maximum(np.asarray(g.sum(1)).ravel(), 1)) @ g


def taubin(P, F, n, keep=None, lam=.5, mu=-.53):
    W = adjacency(F, len(P))
    P = P.copy()
    for _ in range(n):
        for k in (lam, mu):
            d = (W @ P - P) * k
            if keep is not None:
                d[keep] = 0
            P += d
    return P


def normals(P, F):
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    out = np.zeros_like(P)
    for a in range(3):
        np.add.at(out, F[:, a], n)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-20)


def decimate(P, F, target: int, density):
    """Collapse to `target` triangles; density per vertex 0..1: where the triangles should stay."""
    ob = view.add_mesh("dec", P, F)
    vg = ob.vertex_groups.new(name="d")
    lv = np.clip(np.round((1 - np.clip(density, 0, 1)) * 20).astype(int), 1, 20)            # the modifier takes weight as "collapse more"
    for q in np.unique(lv):
        vg.add(np.nonzero(lv == q)[0].tolist(), float(q) / 20.0, "REPLACE")
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = target / len(F)
    m.vertex_group = "d"
    m.vertex_group_factor = FACTOR
    m.use_symmetry = False
    m.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    Q, T = read(me)
    bpy.data.objects.remove(ob)
    return Q, T


def read(me):
    Q = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", Q)
    me.calc_loop_triangles()
    T = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", T)
    return Q.reshape(-1, 3).astype(float), T.reshape(-1, 3)


# ---------------------------------------------------------------------------------------------- horns, eyes, lids
def horn(A: Animal, sides: int, rings: int):
    """Left horn as (points, faces, uv 0..1 across and along). A scimitar or a curl, flattened, with a keel and growth rings."""
    h = A.r["horn"]
    from anatomy import _smooth
    pts = np.array([A.H(*[q * A.hs for q in p]) for p in h["path"]])
    t0 = np.linspace(0, 1, len(pts))
    t = np.linspace(0, 1, rings) ** h.get("spread", 1.0)
    from scipy.interpolate import CubicSpline
    P = CubicSpline(t0, pts)(t)
    T = CubicSpline(t0, pts)(t, 1)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    side = np.array(h.get("flat", [1.0, 0.0, 0.0]), float)
    rad = _smooth(np.linspace(0, 1, len(h["radius"])), np.array(h["radius"], float) * A.hs, t)
    tw = np.radians(h.get("twist", 0.0)) * t
    verts, uv = [], []
    prev = side
    for i in range(rings):
        u = prev - T[i] * np.dot(prev, T[i])
        u /= np.linalg.norm(u)
        prev = u
        w = np.cross(T[i], u)
        c, s = math.cos(tw[i]), math.sin(tw[i])
        uu, ww = u * c + w * s, w * c - u * s
        bump = 1.0 + h.get("rings_depth", 0.0) * math.sin(t[i] * h.get("rings", 9) * 2 * math.pi) * (1 - t[i] ** 3)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            ca, sa = math.cos(a), math.sin(a)
            keel = 1.0 + h.get("keel", .25) * max(sa, 0.0) ** 3                 # the sharp front edge
            verts.append(P[i] + rad[i] * bump * (uu * ca * h.get("thin", .72) + ww * sa * keel))
            uv.append((k / sides, t[i]))
    f = []
    for i in range(rings - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            f += [(a, b, b + sides), (a, b + sides, a + sides)]
    tip = len(verts)
    verts.append(P[-1] + T[-1] * rad[-1])
    uv.append((.5, 1.0))
    f += [((rings - 1) * sides + k, (rings - 1) * sides + (k + 1) % sides, tip) for k in range(sides)]
    return np.array(verts), np.array(f), np.array(uv), (P, T, rad)


def ball(A: Animal, seg: int, rng: int):
    """Left eyeball, its pole looking out; uv: a flat map of the front, 0.5 in the pupil."""
    al, up, out = A.pupil_axes
    v, uv, f = [A.eye_c + out * A.eye_r], [(.5, .5)], []
    for i in range(1, rng + 1):
        th = math.pi * .62 * i / rng
        for k in range(seg):
            a = 2 * math.pi * k / seg
            v.append(A.eye_c + A.eye_r * (out * math.cos(th) + math.sin(th) * (al * math.cos(a) + up * math.sin(a))))
            q = .5 * th / (math.pi * .62)
            uv.append((.5 + q * math.cos(a), .5 + q * math.sin(a)))
    f += [(0, 1 + k, 1 + (k + 1) % seg) for k in range(seg)]
    for i in range(rng - 1):
        for k in range(seg):
            a, b = 1 + i * seg + k, 1 + i * seg + (k + 1) % seg
            f += [(a, a + seg, b + seg), (a, b + seg, b)]
    return _outward(np.array(v), np.array(f), A.eye_c), np.array(uv)


def lid(A: Animal, seg: int, rng: int):
    """Upper lid as a slice of a slightly larger ball, tucked away behind the brow; bone Lid turns it down over the eye."""
    al, up, out = A.eye_axes
    R = A.eye_r * 1.035
    v, uv, f = [], [], []
    for i in range(rng + 1):
        el = math.radians(38 + 62 * i / rng)                                  # up from the line of sight, over the top
        for k in range(seg + 1):
            az = math.radians(-78 + 156 * k / seg)
            d = out * math.cos(el) * math.cos(az) + up * math.sin(el) * math.cos(az) + al * math.sin(az)
            v.append(A.eye_c + R * d)
            uv.append((k / seg, i / rng))
    for i in range(rng):
        for k in range(seg):
            a = i * (seg + 1) + k
            f += [(a, a + 1, a + seg + 2), (a, a + seg + 2, a + seg + 1)]
    return _outward(np.array(v), np.array(f), A.eye_c), np.array(uv)


def _outward(v, f, c):
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    m = v[f].mean(1) - c
    flip = (n * m).sum(1) < 0
    f = f.copy()
    f[flip] = f[flip][:, ::-1]
    return v, f


# ---------------------------------------------------------------------------------------------- the UV layout
def charts(A: Animal, P, F):
    """A label per triangle: the hide is cut like a pelt (left and right half, legs with an inner seam, head apart)."""
    c = P[F].mean(1)
    n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-20)
    lab = np.where(c[:, 0] >= 0, 0, 1)
    ax = np.abs(c[:, 0])
    J = A.J
    q = np.stack((ax, c[:, 1], c[:, 2]), 1)
    side = np.where(c[:, 0] >= 0, 0, 1)
    head = A.H.inv(q)
    hs = A.hs
    is_head = (head[:, 0] > .012 * hs) & (head[:, 2] > -.10 * hs) & (head[:, 0] < .3 * hs)
    # ears by the distance to their middle line
    ear = np.array(A.ear_path)
    d_ear = np.min(np.linalg.norm(q[:, None] - ear[None], axis=2), 1)
    along = (q - ear[0]) @ ((ear[-1] - ear[0]) / np.linalg.norm(ear[-1] - ear[0]))
    is_ear = (d_ear < np.interp(along, [0, .15], [.022, .03])) & (along > .020)
    lab = np.where(is_head, 2 + side, lab)
    front = (n * A.ear_open).sum(1) * 1.0
    nn = n * np.stack((np.where(c[:, 0] >= 0, 1.0, -1.0), np.ones(len(c)), np.ones(len(c))), 1)
    front = nn @ A.ear_open
    lab = np.where(is_ear, 4 + side + 2 * (front > 0), lab)
    # legs: below the elbow and the stifle, each split into an outer and an inner half
    for k, (top, name) in enumerate(((J["elbow"][2] - .015, "f"), (J["stifle"][2] - .030, "h"))):
        fr = c[:, 1] > .0 if name == "f" else c[:, 1] <= .0
        leg = fr & (c[:, 2] < top) & (ax > .012) & ~is_head
        if name == "h":
            leg &= ~((ax < .05) & (c[:, 2] > J["stifle"][2] - .10))
        ty = np.interp(c[:, 2], *_leg_line(J, name, 1))
        tx = np.interp(c[:, 2], *_leg_line(J, name, 0))
        inner = ax < tx
        hoof = c[:, 2] < J["pastern_" + name][2] * .92
        base = 8 + 8 * k + 4 * side
        lab = np.where(leg, base + np.where(inner, 1, 0), lab)
        lab = np.where(leg & hoof, base + 2 + np.where(inner, 1, 0), lab)
    # flat soles
    lab = np.where((c[:, 2] < .002) & (n[:, 2] < -.8), 30 + side + 2 * (c[:, 1] > 0), lab)
    return _clean(F, lab, len(P))


def _leg_line(J, w, a):
    k = ["elbow", "carpus", "fetlock_f", "pastern_f"] if w == "f" else ["stifle", "hock", "fetlock_h", "pastern_h"]
    z = [J[q][2] for q in k][::-1] 
    x = [J[q][a] for q in k][::-1]
    return z, x


def _clean(F, lab, n):
    """Islands of fewer than a few triangles join their neighbours."""
    e = {}
    for i, t in enumerate(F):
        for a, b in ((0, 1), (1, 2), (2, 0)):
            e.setdefault((min(t[a], t[b]), max(t[a], t[b])), []).append(i)
    pair = np.array([v[:2] for v in e.values() if len(v) >= 2])
    for _ in range(12):
        same = lab[pair[:, 0]] == lab[pair[:, 1]]
        g = sparse.coo_matrix((np.ones(same.sum()), (pair[same, 0], pair[same, 1])), (len(F), len(F)))
        _, comp = sparse.csgraph.connected_components(g, directed=False)
        size = np.bincount(comp)
        diff = pair[~same]
        small = 0
        order = np.argsort(size[comp[diff]].min(1))
        done = set()
        for a, b in diff[order]:
            if size[comp[a]] > size[comp[b]]:
                a, b = b, a
            if size[comp[a]] < 14 and size[comp[a]] < size[comp[b]] and comp[a] not in done and comp[b] not in done:
                lab = np.where(comp == comp[a], lab[b], lab)
                done.add(comp[a])
                small += 1
        if not small:
            break
    return lab


def unwrap(P, F, lab, weight):
    """UV per corner. weight: per label, how much larger than life its island is."""
    ob = view.add_mesh("uv", P, F)
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    for e in bm.edges:
        fs = e.link_faces
        e.seam = bool(len(fs) != 2 or lab[fs[0].index] != lab[fs[1].index])
    bm.loops.layers.uv.new("UVMap")
    bm.to_mesh(me)
    bm.free()
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
    bpy.ops.uv.minimize_stretch(iterations=60)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UVMap"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2).astype(float)
    for k in np.unique(lab):
        uv[lab == k] *= weight(k)
    me.uv_layers["UVMap"].data.foreach_set("uv", uv.astype(np.float32).ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=0.004, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    me.uv_layers["UVMap"].data.foreach_get("uv", (o := np.empty(len(me.loops) * 2, np.float32)))
    bpy.data.objects.remove(ob)
    return o.reshape(-1, 3, 2).astype(float)


def reduce_uv(P, F, uv, target, density):
    """A coarser level of a mesh that keeps its UV layout."""
    ob = view.add_mesh("red", P, F)
    me = ob.data
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.astype(np.float32).ravel())
    vg = ob.vertex_groups.new(name="d")
    lv = np.clip(np.round((1 - np.clip(density, 0, 1)) * 20).astype(int), 1, 20)
    for q in np.unique(lv):
        vg.add(np.nonzero(lv == q)[0].tolist(), float(q) / 20.0, "REPLACE")
    # seams stay where they are, or the texture smears across them
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = target / len(F)
    m.vertex_group, m.vertex_group_factor = "d", FACTOR
    m.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    e = ev.to_mesh()
    Q, T = read(e)
    o = np.empty(len(e.loops) * 2, np.float32)
    e.uv_layers["UVMap"].data.foreach_get("uv", o)
    lt = np.empty(len(e.loop_triangles) * 3, np.int32)
    e.loop_triangles.foreach_get("loops", lt)
    U = o.reshape(-1, 2)[lt].reshape(-1, 3, 2).astype(float)
    bpy.data.objects.remove(ob)
    return Q, T, U
