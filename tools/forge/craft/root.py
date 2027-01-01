"""The mandrake: python3 tools/forge/craft/root.py [plant]
The pulled root is a small crooked man of 0.28 m with earth in his creases and his own wilted leaves for hair (assets/forged/craft/mandrake_root.glb), lying on his back
as he is laid down: his face to +Y, his feet to +Z. The other grows at the crossroads (assets/forged/props/mandrake.glb), with the same leaves: `Whole` in the
small hours, `Withered` by day, `Dug` with its earth thrown out and his shoulders bare. Both share the sheet tex_craft_mandrake."""
import math
import sys
import tempfile
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(1, str(HERE.parent))
import craft  # noqa: E402
from colour import cells, fbm, lerp, rgb, sm, value  # noqa: E402
from craft import OUT, ROOT, Glb, finish, turned, write_sheet  # noqa: E402
from glb import tangents  # noqa: E402
from herbs import ICO, USE, Plant, crown, out_at, unit  # noqa: E402
from sheet import open_sky, raster, spread  # noqa: E402

TAU = 2 * math.pi
UP = np.array([0, 1.0, 0])
# Every limb: places (x, y, z) and the radius there. He stands here with his feet at y = 0 and his face to +Z; what is thin runs out into a thread.
LIMBS = {
    "trunk": [(0.002, 0.214, -0.002, 0.0150), (0.004, 0.196, 0.000, 0.0128), (0.000, 0.176, 0.001, 0.0225), (-0.004, 0.150, 0.004, 0.0238), (-0.001, 0.126, 0.007, 0.0196), (0.004, 0.106, 0.004, 0.0232), (0.004, 0.092, 0.001, 0.0200)],
    "head": [(0.001, 0.216, 0.002, 0.0185), (0.004, 0.236, 0.002, 0.0205), (0.006, 0.251, -0.002, 0.0150)],
    "leg_l": [(-0.008, 0.096, 0.001, 0.0165), (-0.021, 0.073, 0.006, 0.0150), (-0.028, 0.052, 0.011, 0.0112), (-0.021, 0.033, 0.004, 0.0098), (-0.026, 0.015, -0.002, 0.0062), (-0.043, 0.005, 0.004, 0.0034), (-0.058, 0.004, 0.012, 0.0012)],
    "leg_r": [(0.014, 0.096, 0.000, 0.0160), (0.024, 0.076, 0.003, 0.0155), (0.021, 0.055, 0.011, 0.0125), (0.012, 0.036, 0.012, 0.0095), (0.014, 0.018, 0.005, 0.0072), (0.024, 0.004, 0.006, 0.0040), (0.030, -0.014, 0.004, 0.0013)],
    "arm_l": [(-0.012, 0.180, 0.001, 0.0130), (-0.030, 0.170, 0.003, 0.0100), (-0.047, 0.150, 0.006, 0.0085), (-0.047, 0.128, 0.013, 0.0070), (-0.034, 0.112, 0.022, 0.0056), (-0.018, 0.106, 0.026, 0.0034), (-0.004, 0.108, 0.027, 0.0011)],
    "finger_l": [(-0.034, 0.112, 0.022, 0.0040), (-0.024, 0.100, 0.026, 0.0024), (-0.012, 0.094, 0.026, 0.0008)],
    "arm_r": [(0.014, 0.182, 0.000, 0.0125), (0.034, 0.178, 0.001, 0.0098), (0.052, 0.166, 0.005, 0.0076), (0.066, 0.176, 0.010, 0.0064), (0.069, 0.194, 0.012, 0.0044), (0.063, 0.210, 0.014, 0.0022), (0.060, 0.222, 0.013, 0.0008)],
    "finger_r": [(0.069, 0.192, 0.012, 0.0036), (0.078, 0.206, 0.015, 0.0020), (0.081, 0.219, 0.012, 0.0007)],
    "thumb_r": [(0.067, 0.180, 0.011, 0.0036), (0.080, 0.182, 0.016, 0.0018), (0.090, 0.177, 0.016, 0.0007)],
    "tail": [(0.002, 0.092, -0.010, 0.0085), (-0.002, 0.074, -0.016, 0.0055), (0.004, 0.056, -0.017, 0.0030), (0.000, 0.036, -0.022, 0.0009)],
    "toe_l": [(-0.026, 0.017, -0.002, 0.0046), (-0.020, 0.000, -0.006, 0.0022), (-0.024, -0.016, -0.004, 0.0008)],
    "spur": [(0.022, 0.078, 0.000, 0.0070), (0.040, 0.066, -0.004, 0.0032), (0.052, 0.050, -0.002, 0.0009)],
    "brow": [(-0.009, 0.2405, 0.0170, 0.0042), (0.005, 0.2425, 0.0205, 0.0040), (0.018, 0.2380, 0.0160, 0.0036)],
    "nose": [(0.0045, 0.2400, 0.0200, 0.0030), (0.0052, 0.2310, 0.0236, 0.0042)],
    "cheek_l": [(-0.0075, 0.2245, 0.0150, 0.0058), (-0.004, 0.2210, 0.0165, 0.0040)],
    "cheek_r": [(0.0165, 0.2250, 0.0140, 0.0052), (0.014, 0.2195, 0.0155, 0.0042)],
    "chin": [(0.0025, 0.2085, 0.0150, 0.0055), (0.0065, 0.2080, 0.0150, 0.0050)],
}
# What is taken away: two sunken knots where eyes would be, a split for a mouth. (places, radius)
HOLES = {"eye_l": [(-0.0030, 0.2345, 0.0225, 0.0036), (-0.0040, 0.2335, 0.0160, 0.0030)], "eye_r": [(0.0125, 0.2330, 0.0225, 0.0030), (0.0135, 0.2320, 0.0150, 0.0026)],
         "mouth": [(-0.0040, 0.2170, 0.0235, 0.0012), (0.0035, 0.2145, 0.0245, 0.0020), (0.0110, 0.2168, 0.0220, 0.0011)], "navel": [(-0.001, 0.129, 0.0300, 0.0030), (0.000, 0.128, 0.0225, 0.0016)]}
VOXEL = 0.0012


def dense(points, n: int = 7) -> np.ndarray:
    """Catmull-Rom through the places."""
    q = np.asarray(points, float)
    t = np.linspace(0, len(q) - 1, (len(q) - 1) * n + 1)
    i = np.clip(t.astype(int), 0, len(q) - 2)
    f = (t - i)[:, None]
    a = lambda j: q[np.clip(j, 0, len(q) - 1)]          # noqa: E731
    out = 0.5 * (2 * a(i) + (a(i + 1) - a(i - 1)) * f + (2 * a(i - 1) - 5 * a(i) + 4 * a(i + 1) - a(i + 2)) * f ** 2 + (3 * a(i) - a(i - 1) - 3 * a(i + 1) + a(i + 2)) * f ** 3)
    out[:, 3] = np.interp(t, range(len(q)), q[:, 3])
    return out


def limb(P: np.ndarray, line: np.ndarray) -> tuple:
    """Distance from one limb's skin, and the metres along it, at every place."""
    best, along = np.full(len(P), 9.0, np.float32), np.zeros(len(P), np.float32)
    s = 0.0
    for a, b in zip(line[:-1], line[1:]):
        d = b[:3] - a[:3]
        ln = float(np.linalg.norm(d))
        t = np.clip(((P - a[:3]) @ d) / (ln * ln), 0, 1)
        q = np.linalg.norm(P - a[:3] - t[:, None] * d, axis=1) - (a[3] + (b[3] - a[3]) * t)
        near = q < best
        best = np.where(near, q, best)
        along = np.where(near, s + t * ln, along)
        s += ln
    return best, along


def body(P: np.ndarray) -> np.ndarray:
    """Below 0 inside him."""
    P = np.asarray(P, np.float32)
    k = 0.0062
    e = np.zeros(len(P), np.float64)
    for name, pts in LIMBS.items():
        d, _ = limb(P, dense(pts))
        soft = 0.0030 if name in ("brow", "nose", "cheek_l", "cheek_r", "chin") else k if name in ("trunk", "head", "leg_l", "leg_r") else 0.0042
        e += np.exp(-np.clip(d, -0.03, 0.05) / (soft * 0.55))
    d = -np.log(np.maximum(e, 1e-30)) * 0.0050 * 0.55
    # a root's own lumps and long furrows, before what a carver would call his face
    q = P * np.array([1, 0.55, 1], np.float32)
    d = d - 0.0034 * (fbm(q, 62, 3, 901) - 0.5) - 0.0016 * (fbm(P, 210, 2, 902) - 0.5)
    for pts in HOLES.values():
        h, _ = limb(P, dense(pts, 4))
        w = np.clip(0.5 + 0.5 * (-h - d) / 0.0016, 0, 1)
        d = d + (-h - d) * w + 0.0016 * w * (1 - w)
    # earth that would not come off: in the crotch, the armpits, round the neck
    for at, r in (((0.004, 0.082, 0.010), 0.0100), ((-0.030, 0.150, 0.008), 0.0085), ((0.034, 0.158, -0.004), 0.0095), ((-0.013, 0.205, -0.010), 0.0100), ((0.016, 0.050, 0.004), 0.0075)):
        g = np.linalg.norm((P - np.array(at, np.float32)) * [1, 1.2, 1], axis=1) - r - 0.0060 * (fbm(P, 130, 3, 903) - 0.5)
        w = np.clip(0.5 + 0.5 * (d - g) / 0.0030, 0, 1)
        d = d + (g - d) * w - 0.0030 * w * (1 - w)
    return d


def skin_of(lo, hi, voxel: float) -> tuple:
    """Quads round `body` = 0 (surface nets)."""
    n = np.ceil((np.asarray(hi) - lo) / voxel).astype(int) + 1
    ax = [lo[k] + voxel * np.arange(n[k]) for k in range(3)]
    F = np.empty(n, np.float32)
    for i in range(0, n[0], 16):
        X, Y, Z = np.meshgrid(ax[0][i:i + 16], ax[1], ax[2], indexing="ij")
        F[i:i + 16] = body(np.stack([X.ravel(), Y.ravel(), Z.ravel()], 1)).reshape(X.shape)
    inside = F < 0
    c = np.zeros(n - 1, int)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                c += inside[dx:n[0] - 1 + dx, dy:n[1] - 1 + dy, dz:n[2] - 1 + dz]
    on = (c > 0) & (c < 8)
    ids = -np.ones(n - 1, int)
    ids[on] = np.arange(on.sum())
    cell = np.argwhere(on)
    add, many = np.zeros((len(cell), 3)), np.zeros(len(cell))
    corner = np.array([(x, y, z) for x in (0, 1) for y in (0, 1) for z in (0, 1)])
    for a in range(8):
        for b in range(a + 1, 8):
            if np.abs(corner[a] - corner[b]).sum() != 1:
                continue
            fa, fb = F[tuple((cell + corner[a]).T)], F[tuple((cell + corner[b]).T)]
            cut = (fa < 0) != (fb < 0)
            t = np.where(cut, fa / np.where(cut, fa - fb, 1), 0)[:, None]
            add += np.where(cut[:, None], corner[a] + (corner[b] - corner[a]) * t, 0)
            many += cut
    v = lo + voxel * (cell + add / many[:, None])
    quads = []
    for axis in range(3):
        u, w = (axis + 1) % 3, (axis + 2) % 3
        s0, s1 = [slice(None)] * 3, [slice(None)] * 3
        s0[axis], s1[axis] = slice(0, -1), slice(1, None)
        cross = inside[tuple(s0)] != inside[tuple(s1)]
        e = np.argwhere(cross)
        e = e[(e[:, u] > 0) & (e[:, w] > 0) & (e[:, u] < n[u] - 1) & (e[:, w] < n[w] - 1)]
        du, dw = np.eye(3, dtype=int)[u], np.eye(3, dtype=int)[w]
        q = np.stack([ids[tuple((e - du - dw).T)], ids[tuple((e - dw).T)], ids[tuple(e.T)], ids[tuple((e - du).T)]], 1)
        flip = ~inside[tuple(e.T)]
        q[flip] = q[flip][:, ::-1]
        quads.append(q)
    return v, np.concatenate(quads)


def fewer(v, f, triangles: int) -> tuple:
    """Decimated to about so many triangles, cut open and laid out by Blender: (places, triangles, uv by corner)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = bpy.data.meshes.new("root")
    m.from_pydata(v.tolist(), [], f.tolist())
    o = bpy.data.objects.new("root", m)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    for kind, values in (("SMOOTH", {"factor": 0.35, "iterations": 2}), ("DECIMATE", {"ratio": triangles / (2 * len(f)), "use_collapse_triangulate": True})):
        mod = o.modifiers.new("m", kind)
        for k, x in values.items():
            setattr(mod, k, x)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.006, area_weight=0.6, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = o.data
    p = np.empty(len(m.vertices) * 3)
    m.vertices.foreach_get("co", p)
    t = np.array([q.vertices[:] for q in m.polygons])
    uv = np.empty(len(m.loops) * 2)
    m.uv_layers.active.data.foreach_get("uv", uv)
    return p.reshape(-1, 3), t, uv.reshape(-1, 3, 2)


def slope(P: np.ndarray, e: float = 0.0006) -> np.ndarray:
    """The skin's own normals."""
    out = np.stack([body(P + np.eye(3)[k] * e) - body(P - np.eye(3)[k] * e) for k in range(3)], 1)
    return out / np.maximum(np.linalg.norm(out, axis=1), 1e-9)[:, None]


def bark(t) -> None:
    """Grey brown skin in rings and wrinkles like an old man's; earth in every crease."""
    Q, P, ao, e = t.Q, t.P, t.ao, t.edge
    big, mid, fine = fbm(Q, 40, 3, 910), fbm(Q, 170, 3, 911), fbm(Q, 1100, 2, 912)
    t.col[:] = lerp(rgb("#5d4b36"), rgb("#8a7455"), (0.55 * big + 0.45 * mid)[:, None])
    t.mix("#6e6350", 0.40 * sm(0.5, 0.7, fbm(Q, 26, 3, 913)))
    t.rough[:] = 0.86 - 0.08 * mid
    # wrinkles run round every limb: read along the limb a texel lies on
    best, along, own = np.full(t.n, 9.0, np.float32), np.zeros(t.n, np.float32), np.zeros(t.n, np.float32)
    for k, (name, pts) in enumerate(LIMBS.items()):
        d, s = limb(Q, dense(pts))
        near = d < best
        best, along, own = np.where(near, d, best), np.where(near, s, along), np.where(near, k * 1.7, own)
    way = np.stack([along * 1000 + 9.0 * (fbm(Q, 34, 2, 914) - 0.5), own, 0 * own], 1).astype(np.float32) + 0.9 * (np.stack([fbm(Q, 150, 2, 915 + k) for k in range(3)], 1) - 0.5) * np.array([1.6, 0, 0], np.float32)
    def folds(step: float, wide: float, seed: int) -> np.ndarray:          # lines round the limb every `step` mm, no two as far apart
        ph = way[:, 0] / step + 7.3 * way[:, 1]
        c = np.floor(ph)
        chance = lambda k: np.mod(np.sin(c * 12.9898 + own * 78.233 + seed + k) * 43758.5453, 1.0)                                          # noqa: E731
        d = abs(ph - c - 0.5 - 0.42 * (chance(0) - 0.5)) * step
        return sm(wide, 0.0, d) * (0.35 + 0.65 * chance(5))
    crease = folds(2.7, 0.42, 918) * sm(0.38, 0.62, fbm(Q, 85, 2, 920))
    line = folds(0.95, 0.20, 919) * sm(0.35, 0.65, value(Q, 110, 921))
    t.h += -0.00095 * crease - 0.00030 * line + 0.00050 * (mid - 0.5) + 0.00010 * (fine - 0.5)
    t.mix("#231a13", 0.85 * crease + 0.36 * line)
    # lenticels and the scars of threads torn off; the pale flesh where one broke just now
    d1, _ = cells(Q * np.array([1, 1.5, 1], np.float32), np.full(3, 165.0), 922)
    scar = sm(0.24, 0.12, d1) * sm(0.48, 0.60, value(Q, 60, 923))
    t.h += 0.00035 * scar - 0.0007 * sm(0.10, 0.04, d1) * sm(0.48, 0.60, value(Q, 60, 923))
    t.mix("#3a2d20", 0.55 * scar)
    for at, r in (((-0.0150, 0.140, 0.0235), 0.0032), ((0.030, 0.078, 0.013), 0.0026), ((0.012, 0.158, 0.0265), 0.0020), ((-0.0300, 0.045, 0.0195), 0.0022)):
        d = np.linalg.norm(P - at, axis=1) + 0.0012 * (fbm(Q, 600, 2, 924) - 0.5)
        m = sm(r, r * 0.7, d)
        t.mix("#a39474", 0.80 * m)
        t.mix("#6f5b3e", 0.5 * m * sm(0.45, 0.6, value(Q, 2200, 925)))
        t.h -= 0.0005 * m
    # rubbed by the hand that pulled him
    t.mix("#9a8666", 0.30 * sm(0.15, 0.45, e + 0.3 * (mid - 0.5)))
    # the eyes and the mouth are black, wet earth at their bottom
    for name in ("eye_l", "eye_r", "mouth"):
        h, _ = limb(Q, dense(HOLES[name], 4))
        t.mix("#0c0907", 0.92 * sm(0.0014, -0.0002, h))
        t.mix("#1d1611", 0.55 * sm(0.0045, 0.0010, h))
    # earth
    shut = sm(0.80, 0.42, ao)
    clod = np.zeros(t.n, np.float32)
    for at, r in (((0.004, 0.082, 0.010), 0.0128), ((-0.030, 0.150, 0.008), 0.0112), ((0.034, 0.158, -0.004), 0.0120), ((-0.013, 0.205, -0.010), 0.0128), ((0.016, 0.050, 0.004), 0.0100)):
        clod = np.maximum(clod, sm(r + 0.0015, r - 0.0022, np.linalg.norm((P - at) * [1, 1.2, 1], axis=1) + 0.0050 * (fbm(Q, 230, 3, 926) - 0.5)))
    behind = sm(0.2, -0.7, t.N[:, 2])                                    # he lay in the ground on his back
    earth = np.clip(clod + sm(0.52, 0.66, fbm(Q, 85, 4, 927) + 0.50 * shut + 0.18 * behind + 0.30 * crease - 0.16), 0, 1)
    soil = lerp(rgb("#1f1812"), rgb("#443628"), fbm(Q, 420, 3, 928)[:, None])
    t.col += (soil - t.col) * (0.93 * earth)[:, None]
    grit, _ = cells(Q, np.full(3, 700.0), 929)
    t.mix("#77705f", 0.55 * earth * sm(0.24, 0.12, grit) * sm(0.62, 0.75, value(Q, 300, 930)))
    t.h += earth * (0.00055 + 0.0011 * (fbm(Q, 330, 3, 931) - 0.4))
    t.rough[:] = lerp(t.rough, 0.96, earth)
    t.mix("#6a5a45", 0.18 * (1 - earth) * sm(0.45, 0.7, fbm(Q, 300, 3, 932)))            # dust of dry earth
    t.mul(0.42 + 0.58 * sm(0.10, 0.85, ao))


def painted(v, t, uv, side: int) -> tuple:
    """The sheet of the root, and what its vertices need: (normals, uv by vertex, places by vertex, triangles) with the seams cut."""
    n = slope(v)
    face = np.zeros_like(v)
    c = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    for k in range(3):
        np.add.at(face, t[:, k], c)
    face /= np.maximum(np.linalg.norm(face, axis=1), 1e-12)[:, None]
    ao = open_sky(v, face, [(v, np.concatenate([t, t[:, 2:]], 1))], 0.035, 64)
    s = np.zeros(len(v))
    m = np.zeros(len(v))
    for a, b in ((0, 1), (1, 2), (2, 0)):
        for i, j in ((a, b), (b, a)):
            d = v[t[:, i]] - v[t[:, j]]
            np.add.at(s, t[:, i], (d * face[t[:, i]]).sum(1) / np.maximum(np.linalg.norm(d, axis=1), 1e-9))
            np.add.at(m, t[:, i], 1)
    edge = (s / np.maximum(m, 1)).clip(0, 1)
    flat, back = np.unique(np.round(np.concatenate([t.reshape(-1, 1), uv.reshape(-1, 2)], 1), 6), axis=0, return_inverse=True)
    by = flat[:, 0].astype(int)
    T = back.reshape(-1, 3)

    class Sheetlike:
        def tris(self):
            return T, flat[:, 1:][T]
    values = np.concatenate([v, face, ao[:, None], edge[:, None]], 1)[by]
    pic, done = raster(Sheetlike(), values, side)
    dull = np.zeros((side, side, 3), np.float32)
    # the finer skin the decimated one lost, as a slope against it
    N0 = pic[..., 3:6][done]
    N0 = N0 / np.maximum(np.linalg.norm(N0, axis=1), 1e-9)[:, None]
    tan = tangents(v[by], face[by], flat[:, 1:], T)
    tp, _ = raster(Sheetlike(), tan, side)
    T0 = tp[..., :3][done]
    T0 -= N0 * (T0 * N0).sum(1)[:, None]
    T0 /= np.maximum(np.linalg.norm(T0, axis=1), 1e-9)[:, None]
    B0 = np.cross(N0, T0) * np.sign(tp[..., 3][done])[:, None]
    true = slope(pic[..., :3][done])
    local = np.stack([(true * T0).sum(1), (true * B0).sum(1), np.maximum((true * N0).sum(1), 0.25)], 1)
    dull[done] = local / np.linalg.norm(local, axis=1)[:, None]
    dull[~done] = (0, 0, 1)
    x = craft.Texels(done, pic[..., :3], pic[..., :3], pic[..., 3:6], pic[..., 6], dull.astype(np.float32))
    x.edge, x.metal = pic[..., 7][x.yy, x.xx], np.zeros(x.n, np.float32)
    bark(x)
    out = {"A": np.zeros((side, side, 3), np.uint8), "N": np.full((side, side, 3), (128, 128, 255), np.uint8), "R": np.full((side, side), 220, np.uint8), "M": np.zeros((side, side), np.uint8), "O": np.full((side, side), 255, np.uint8)}
    out["A"][:] = (60, 48, 34)
    yy, xx = x.yy, x.xx
    out["N"][yy, xx] = (x.shade() * 0.5 + 0.5) * 255 + 0.5
    out["A"][yy, xx] = x.col.clip(0, 1) * 255 + 0.5
    out["R"][yy, xx], out["O"][yy, xx] = x.rough.clip(0, 1) * 255, x.ao * 255
    to, fr = spread(done, 6)
    for a in out.values():
        a[to] = a[fr]
    return out, {"v": v[by], "n": face[by], "uv": flat[:, 1:], "f": T}


def threads(p: Plant, v, n, count: int) -> None:
    """Fine hairs of root, torn and dangling, with earth on them."""
    rng = p.rng
    low = np.nonzero((v[:, 1] < 0.19) | (np.abs(v[:, 0]) > 0.03))[0]
    for i in rng.choice(low, count, replace=False):
        d = unit(n[i] + 0.5 * rng.normal(0, 1, 3) - UP * 0.4)
        long = rng.uniform(0.008, 0.032)
        q = [v[i] - n[i] * 0.0006]
        for _ in range(4):
            d = unit(d + 0.55 * rng.normal(0, 1, 3) - UP * 0.15)
            q.append(q[-1] + d * long / 4)
        p.tube(np.array(q), np.linspace(0.0008, 0.00025, 5), "dry_stem", 3, rng.uniform(0.15, 0.40), 0.7)


LIE = np.stack([(1.0, 0, 0), (0, 0, -1.0), (0, 1.0, 0)], 1)               # standing to lying: his up to -Z, his face to +Y


def laid(s: dict, up: float, mid: float) -> dict:
    s = dict(s)
    s["v"] = s["v"] @ LIE.T + (0, up, mid)
    s["n"] = s["n"] @ LIE.T
    s["t"] = tangents(s["v"], s["n"], np.stack([s["uv"][:, 0], 1 - s["uv"][:, 1]], 1), s["f"])
    return s


def make_root() -> dict:
    lo, hi = np.array([-0.075, -0.030, -0.040]), np.array([0.105, 0.280, 0.050])
    v, f = skin_of(lo, hi, VOXEL)
    v, t, uv = fewer(v, f, 11000)
    maps, s = painted(v, t, uv, 2048)
    write_sheet("mandrake", maps, {"specular": 0.22, "saturation": 0.62})
    s["uv"] = np.stack([s["uv"][:, 0], 1 - s["uv"][:, 1]], 1)
    s["material"] = "craft_mandrake"
    return s


def pulled(s: dict) -> None:
    p = Plant(71, 9.0)                                                    # nothing of it moves in the wind
    threads(p, s["v"], s["n"], 90)
    # his hair: the stalks of the leaves, crushed together where the fist pulled, and the leaves gone limp above it
    rng = p.rng
    w = 0.3
    for k in range(12):
        w += 2.4 + rng.normal(0, 0.15)
        o = out_at(w)
        r = 0.0098 * math.sqrt((k + 0.5) / 12)
        lean = np.array([0.0006 * k - 0.003, 0, 0.002])
        at = np.array([0.005, 0.0, -0.002])
        path = [at + o * 0.0045 + UP * 0.249, at + o * r * 0.95 + UP * 0.263, at + o * r + UP * 0.300, at + o * r * 0.98 + lean * 0.6 + UP * 0.335, at + o * (r + 0.004) + lean + UP * rng.uniform(0.341, 0.352)]
        p.tube(path, [0.0036, 0.0031, 0.0026, 0.0023, 0.0019], "petiole", 6, rng.uniform(0.30, 0.46), [0.30, 0.5, 0.7, 0.8, 0.9])
        rise = math.radians(rng.uniform(8, 62))
        d = unit(o * math.cos(rise) + UP * math.sin(rise) - np.array([0, 0, 0.18]))
        name = rng.choice(["mandrake_b", "mandrake_limp", "mandrake_limp", "mandrake_a"])
        p.blade(name, np.array(path[-1]) - UP * 0.004, d, unit(UP * math.cos(rise) - o * math.sin(rise)), rng.uniform(0.085, 0.138), bend=rng.uniform(1.1, 2.1), cup=rng.uniform(0.3, 0.7),
                twist=rng.normal(0, 0.8), wave=0.22, tone=rng.uniform(0.34, 0.54), rows=9, across=6, inner=0.45, wide=0.80, curl=0.2)
    more = p.surfaces()
    back = -min(s["v"][:, 2].min(), 0) - 0.0030                            # he lies a little in the mud
    g = Glb("MandrakeRoot")
    leaves = []
    for q in more:
        q = laid(q, back, 0.125)
        q["v"][:, 1] = np.maximum(q["v"][:, 1], 0.0015 + 0.0040 * (q["uv"][:, 0] * 37 % 1.0))      # what falls lies on the ground
        leaves.append(q)
    g.mesh("Root", [laid(s, back, 0.125)])
    g.mesh("Leaves", leaves)
    # the fist closes round the stalks over his head, his face to whoever holds him in the right hand: Y along him, away from his crown, Z out of the back of the hand
    at = np.array([0.005, 0.303, -0.002]) @ LIE.T + (0, back, 0.125)
    y = np.array([0, 0, -1.0])
    z = unit(np.array([0.97, -0.25, 0]))
    g.node("Grip", at, np.stack([np.cross(y, z), y, z], 1))
    finish(g, "mandrake_root", {**craft.mat("mandrake"), **USE}, 24000, {"Grip": at.round(4).tolist(), "lies": "on his back, face +Y, feet +Z, the middle of his body at the origin"}, "root.py")


def mound(s_out: list, r: float, high: float, seed: int, crumbs: int, hole: float = 0.0) -> None:
    """The earth round its neck, heaved up; with `hole` it is thrown out in a ring. `crumbs` loose clods lie on it and round it. Colours: craft_earth.gdshader."""
    a, q = (np.linspace(0, TAU, 57), np.linspace(0, 1, 22)) if hole else (np.linspace(0, TAU, 57), np.linspace(0, 1, 19))
    fresh = 0.9 if hole else 0.15

    def ground(S, A) -> np.ndarray:
        R = S * r * (1 + 0.14 * np.sin(3 * A + seed) + 0.08 * np.sin(5 * A + 2 * seed))
        at = np.stack([R * np.sin(A), 0 * R, R * np.cos(A)], -1)
        flat = at.reshape(-1, 3).astype(np.float32) + seed
        lump = (fbm(flat, 38, 3, 940) - 0.5).reshape(R.shape)
        clods = np.clip(value(flat, 62, 941) - 0.45, 0, 1).reshape(R.shape) + 0.5 * np.clip(value(flat, 130, 942) - 0.5, 0, 1).reshape(R.shape)
        y = high * (1 - S ** 2) + (0.020 * lump + 0.026 * clods) * np.clip(1.1 - S, 0, 1) ** 0.4
        if hole:
            ring = np.exp(-((S - 0.60) / 0.20) ** 2)
            y = 0.012 + high * 1.35 * ring - hole * np.exp(-(S / 0.30) ** 2) + (0.024 * lump + 0.040 * clods) * (0.25 + ring)       # the ground itself stays: its hole is the dark in the ring
        return at + (y - 0.014 * S ** 6)[..., None] * UP
    S, A = np.meshgrid(q, a, indexing="ij")
    g = ground(S, A)
    da, db = np.gradient(g, axis=0), np.gradient(g, axis=1)
    db[:, 0] = db[:, -1] = (g[:, 1] - g[:, -2]) / 2
    n = np.cross(da, db)
    n *= np.sign(n[..., 1:2] + 1e-9)
    n[0] = UP
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
    i = np.arange(g.shape[0] * g.shape[1]).reshape(g.shape[:2])
    f = np.concatenate([np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 3)])
    v = g.reshape(-1, 3)
    area = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    f, area = f[np.linalg.norm(area, axis=1) > 1e-10], area[np.linalg.norm(area, axis=1) > 1e-10]
    f[area[:, 1] < 0] = f[area[:, 1] < 0][:, ::-1]
    y, lift = g[..., 1], np.zeros(g.shape[:2])
    for d0, d1 in ((2, 0), (-2, 0), (0, 2), (0, -2)):
        lift += np.roll(np.roll(y, d0, 0), d1, 1) / 4
    shade = np.clip(0.72 + 45 * (y - lift), 0.12, 1.0) * (0.10 + 0.90 * sm(0.20, 0.55, S) if hole else np.clip(0.4 + 2 * S, 0, 1))
    colour = np.stack([shade, np.clip((1 - S) / 0.34, 0, 1), np.full_like(S, fresh)], -1).reshape(-1, 3)
    parts = [(v, n.reshape(-1, 3), colour, f)]
    # loose clods, larger ones where it was thrown out
    from scipy.spatial import ConvexHull
    ball = np.array(ICO, float)
    ball /= np.linalg.norm(ball, axis=1)[:, None]
    hull = ConvexHull(ball).simplices
    if hole:                                                    # those are larger
        mids = np.unique(np.round(np.concatenate([ball[hull[:, k]] + ball[hull[:, (k + 1) % 3]] for k in range(3)]), 6), axis=0)
        ball = np.concatenate([ball, mids / np.linalg.norm(mids, axis=1)[:, None]])
        hull = ConvexHull(ball).simplices
    out = (np.cross(ball[hull[:, 1]] - ball[hull[:, 0]], ball[hull[:, 2]] - ball[hull[:, 0]]) * ball[hull].mean(1)).sum(1) > 0
    hull = np.where(out[:, None], hull, hull[:, ::-1])
    rng = np.random.default_rng(700 + seed + crumbs)
    for k in range(crumbs):
        where = np.array([[rng.uniform(0.40, 1.12) if hole else rng.uniform(0.25, 1.08)]]), np.array([[rng.uniform(0, TAU)]])
        foot = ground(np.minimum(where[0], 1.0), where[1])[0, 0] * ([1.0, 1, 1.0] if where[0][0, 0] <= 1 else [where[0][0, 0], 1, where[0][0, 0]])
        big = rng.uniform(0.0035, 0.0075) * (1.75 if hole and rng.random() < 0.28 else 1.0)
        shape = ball * (1 + 0.55 * (fbm((ball * 1.3 + 7.1 * k).astype(np.float32), 1.0, 2, 950)[:, None] - 0.5)) * rng.uniform(0.75, 1.25, 3) * big
        spin, _ = np.linalg.qr(rng.normal(size=(3, 3)))
        spin[:, 0] *= np.sign(np.linalg.det(spin))
        foot[1] = max(foot[1], 0.0) + 0.45 * big
        c = np.stack([np.clip(0.62 + 0.38 * (ball @ spin.T)[:, 1], 0.15, 1), np.ones(len(ball)), np.full(len(ball), fresh)], 1)
        parts.append((foot + shape @ spin.T, ball @ spin.T, c, hull))
    first = np.cumsum([0] + [len(q[0]) for q in parts])
    v, nn, colour = (np.concatenate([q[k] for q in parts]) for k in range(3))
    f = np.concatenate([q[3] + first[k] for k, q in enumerate(parts)])
    uv = v[:, [0, 2]] / 0.6
    s_out.append({"v": v, "n": nn, "t": tangents(v, nn, np.stack([uv[:, 0], 1 - uv[:, 1]], 1), f), "uv": uv, "colour": colour, "f": f, "material": "craft_earth"})


def planted(s: dict) -> None:
    g = Glb("Mandrake")

    def state(name: str, plant: Plant, ground: list) -> None:
        g.mesh(name, plant.surfaces())
        g.mesh(name + "Ground", ground, parent=name)              # another shader with other instance values: an instance of its own
    # by night: broad, wet, dark, the neck of the root between them
    p, more = Plant(81, 0.30), []
    crown(p, (0, 0.026, 0), 17, 0.255, ["mandrake_b|mandrake_limp", "mandrake_a|mandrake_b", "mandrake_a", "mandrake_a"], 1.0)
    mound(more, 0.19, 0.026, 1, 16)
    shoulders = lambda depth: {**s, "v": s["v"] + (-0.002, depth - 0.256, 0), "f": s["f"][(s["v"][s["f"]][:, :, 1] > 0.256 - depth - 0.045).all(1)]}          # noqa: E731
    state("Whole", p, more + [pruned(shoulders(0.034))])
    # by day: nothing but a few brown rags flat on the ground
    p, more = Plant(82, 0.30), []
    crown(p, (0, 0.018, 0), 9, 0.185, ["mandrake_dry", "mandrake_dry", "mandrake_dry|mandrake_limp"], 0.55, bend=(0.9, 1.7), last=60.0)
    mound(more, 0.17, 0.018, 1, 12)
    state("Withered", p, more + [pruned(shoulders(0.022))])
    # dug: earth thrown out, his head and shoulders bare
    p, more = Plant(83, 0.30), []
    crown(p, (0.004, 0.052, 0), 13, 0.235, ["mandrake_limp|mandrake_b", "mandrake_b|mandrake_a", "mandrake_a"], 0.80, bend=(0.7, 1.3))
    mound(more, 0.27, 0.036, 3, 28, 0.006)
    state("Dug", p, more + [pruned({**s, "v": s["v"] + (-0.002, 0.055 - 0.256, 0), "f": s["f"][(s["v"][s["f"]][:, :, 1] > 0.115).all(1)]})])
    finish(g, "mandrake", {**craft.mat("mandrake"), **USE, "craft_earth": "res://assets/forged/materials/craft/mat_craft_earth.tres"}, 30000, {"Whole": "in the small hours", "Withered": "by day", "Dug": "after the digging"}, "root.py",
           ROOT / "assets/forged/props")


def pruned(s: dict) -> dict:
    """Only the vertices its triangles use."""
    use, back = np.unique(s["f"], return_inverse=True)
    out = {k: s[k][use] for k in ("v", "n", "uv")}
    out["f"], out["material"] = back.reshape(-1, 3), s["material"]
    out["t"] = tangents(out["v"], out["n"], np.stack([out["uv"][:, 0], 1 - out["uv"][:, 1]], 1), out["f"])
    return out


if __name__ == "__main__":
    left = Path(tempfile.gettempdir()) / "craft_root.npz"
    if "plant" in sys.argv[1:] and left.exists():                 # the root as the last run left it: it takes minutes
        skin = {k: a if a.ndim else a.item() for k, a in np.load(left).items()}
    else:
        skin = make_root()
        np.savez(left, **skin)
    pulled(skin)
    planted(skin)
