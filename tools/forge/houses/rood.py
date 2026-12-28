"""The crucified of the nave's rood cross, carved: an old robed Christ in the manner of the Volto Santo, belted tunic to the ankles, feet side by side, eyes
wide open. The paint is gone but for the eyes. A solid is built from rounded shapes on a fine grid, cut with a knife, split by a drying crack, and drawn at
three levels of detail.
    python3 tools/forge/houses/rood.py   -> content_src/houses/rood_figure.npz (nave_things.py hangs it on its cross)
In metres: x to the right as one looks at it, y up from between its feet, z towards the viewer; the cross lies at z = -0.10."""
import os
import sys

import bpy
import bmesh
import numpy as np
from scipy.interpolate import CubicSpline
from scipy.ndimage import gaussian_filter
from skimage.measure import marching_cubes

from mesh import fbm, noise

BODY = (0.0036, (-0.90, -0.10, -0.125), (0.90, 1.66, 0.275))          # the grids: their step, from, to
FACE = (0.0017, (-0.150, 1.265, -0.110), (0.150, 1.640, 0.225))
SEAM = np.array([[-0.142, 1.285], [0.142, 1.635]])                      # what the face's own grid draws of the front view
HEAD_AT, NOD, LEAN = np.array([-0.014, 1.455, 0.085]), np.radians(21), np.radians(7)      # it looks down, a little to its right
SPLIT_X = 0.215                                   # beyond this the grain runs along the arms
LEVELS = ((13000, 14000), (3400, 2600), (900, 460))      # triangles: the body, the face and hair
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../content_src/houses/rood_figure.npz")
EYES = ((-0.0295, 0.004, 0.066), (0.0295, 0.004, 0.066))
_c, _s, _cl, _sl = np.cos(NOD), np.sin(NOD), np.cos(LEAN), np.sin(LEAN)
HEAD = np.array([[_cl, _sl, 0], [-_sl, _cl, 0], [0, 0, 1.0]]) @ np.array([[1, 0, 0], [0, _c, _s], [0, -_s, _c]])     # rows: its own axes


def head_point(p):
    """From the head's own axes to the figure's."""
    return HEAD_AT + np.asarray(p, float) @ HEAD


class Solid:
    """A signed distance on a grid, put together from rounded shapes."""

    def __init__(self, step, low, high):
        self.step, self.low = step, np.array(low)
        self.axes = [np.arange(low[i], high[i], step, dtype=np.float32) for i in range(3)]
        self.d = np.full([len(a) for a in self.axes], 1.0, np.float32)

    def _part(self, lo, hi):
        cut = tuple(slice(max(0, int((l - self.low[i]) / self.step)), max(0, int((h - self.low[i]) / self.step) + 2)) for i, (l, h) in enumerate(zip(lo, hi)))
        return cut, np.meshgrid(*(a[c] for a, c in zip(self.axes, cut)), indexing="ij")

    def join(self, lo, hi, shape, k, carve=False):
        cut, (x, y, z) = self._part(np.asarray(lo) - k - 0.012, np.asarray(hi) + k + 0.012)
        if x.size == 0:
            return
        new, old = shape(x, y, z).astype(np.float32), self.d[cut]
        if carve:
            new, old = new, -old
        h = np.clip(0.5 + 0.5 * (old - new) / k, 0, 1)
        out = old * (1 - h) + new * h - k * h * (1 - h)
        self.d[cut] = -out if carve else out

    def ball(self, at, r, k=0.01, carve=False, head=False):
        at, r = np.asarray(at, float), np.broadcast_to(np.asarray(r, float), 3)
        mid = head_point(at) if head else at

        def shape(x, y, z):
            q = [x - mid[0], y - mid[1], z - mid[2]]
            if head:
                q = [q[0] * HEAD[i, 0] + q[1] * HEAD[i, 1] + q[2] * HEAD[i, 2] for i in range(3)]
            n0 = np.sqrt(sum((c / s) ** 2 for c, s in zip(q, r)))
            n1 = np.sqrt(sum((c / s ** 2) ** 2 for c, s in zip(q, r)))
            return n0 * (n0 - 1) / np.maximum(n1, 1e-6)
        self.join(mid - r.max(), mid + r.max(), shape, k, carve)

    def rope(self, points, radii, k=0.008, carve=False, head=False, ridges=0, deep=0.0, twist=0.0):
        """Capsules along a line; `ridges`: grooves that run along it, `twist` turns to the metre."""
        pts = np.array([head_point(p) if head else p for p in points], float)
        radii = np.broadcast_to(np.asarray(radii, float), len(pts))
        if ridges and len(pts) > 2:                                         # hair and cloth bend, they do not kink
            at, fine = np.arange(len(pts)), np.linspace(0, len(pts) - 1, 4 * (len(pts) - 1) + 1)
            pts, radii = CubicSpline(at, pts)(fine), np.interp(fine, at, radii)
        lo, hi = pts.min(0) - radii.max(), pts.max(0) + radii.max()

        def shape(x, y, z):
            best = np.full(x.shape, 1.0, np.float32)
            run = 0.0
            for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
                e = b - a
                length = np.linalg.norm(e)
                qx, qy, qz = x - a[0], y - a[1], z - a[2]
                t = np.clip((qx * e[0] + qy * e[1] + qz * e[2]) / length ** 2, 0, 1)
                qx, qy, qz = qx - e[0] * t, qy - e[1] * t, qz - e[2] * t
                d = np.sqrt(qx * qx + qy * qy + qz * qz) - (ra + (rb - ra) * t)
                if ridges:
                    e1 = np.cross(e / length, [0, 0, 1.0] if abs(e[2]) < 0.8 * length else [1.0, 0, 0])
                    e1 /= np.linalg.norm(e1)
                    e2 = np.cross(e / length, e1)
                    turn = np.arctan2(qx * e2[0] + qy * e2[1] + qz * e2[2], qx * e1[0] + qy * e1[1] + qz * e1[2])
                    d = d + deep * (0.5 - 0.5 * np.cos(ridges * turn + 2 * np.pi * twist * (run + t * length))) ** 0.6
                best = np.minimum(best, d)
                run += length
            return best
        self.join(lo, hi, shape, k, carve)


def robe(s):
    """The tunic: a flattened column, flat strips of cloth on the breast, deep straight pleats from the belt to the hem."""
    ys = np.array([0.10, 0.16, 0.45, 0.80, 0.93, 0.965, 1.00, 1.12, 1.25, 1.315, 1.36])
    wide = np.array([0.196, 0.192, 0.172, 0.158, 0.139, 0.122, 0.138, 0.163, 0.180, 0.135, 0.062])
    deep = np.array([0.098, 0.097, 0.092, 0.090, 0.083, 0.074, 0.083, 0.096, 0.094, 0.076, 0.055])

    def shape(x, y, z):
        a, b = np.interp(y, ys, wide), np.interp(y, ys, deep)
        px, pz = x / a, z / b
        turn = np.arctan2(px, pz)
        r = np.sqrt(px * px + pz * pz)
        low = np.clip((0.93 - y) / 0.10, 0, 1)
        fold = np.abs(np.cos(7.5 * turn + 0.35 * np.sin(5 * y + 2) + 0.2 * np.sin(11 * y))) ** 0.55                  # round pleats with sharp valleys
        upper = np.clip((y - 0.99) / 0.05, 0, 1) * np.clip((1.33 - y) / 0.06, 0, 1)
        slings = np.abs(np.cos(np.pi * (y - 1.02 - 1.7 * x * x + 0.012 * np.sin(20 * x)) / 0.050)) ** 0.8             # and hanging bows on the breast
        d = (r - 1) * np.minimum(a, b) + (0.026 * low * (1 - fold)) + 0.010 * upper * np.clip((0.150 - np.abs(x)) / 0.05, 0, 1) * (1 - slings)
        hem = 0.105 + 0.012 * np.cos(7.5 * turn) + 0.012 * np.sin(2 * turn + 1)
        return np.maximum(d * 0.8, np.maximum(hem - y, y - 1.36))
    s.join((-0.22, 0.08, -0.12), (0.22, 1.37, 0.12), shape, 0.004)
    s.join((-0.17, 0.10, -0.09), (0.17, 0.14, 0.09), lambda x, y, z: np.maximum(np.sqrt((x / 0.165) ** 2 + (z / 0.07) ** 2) * 0.07 - 0.07, np.maximum(0.06 - y, y - 0.135)), 0.004, carve=True)
    # the belt, its knot and its two ends
    ring = [(0.130 * np.sin(t), 0.968 + 0.006 * np.sin(3 * t), 0.080 * np.cos(t)) for t in np.linspace(-np.pi, np.pi, 25)]
    s.rope(ring, 0.0135, 0.003)
    s.ball((0.012, 0.965, 0.092), (0.026, 0.022, 0.017), 0.004)
    s.rope([(0.004, 0.955, 0.098), (-0.012, 0.86, 0.102), (-0.010, 0.62, 0.106), (-0.018, 0.47, 0.108)], [0.011, 0.012, 0.013, 0.016], 0.003, ridges=3, deep=0.003)
    s.rope([(0.022, 0.955, 0.098), (0.036, 0.88, 0.101), (0.034, 0.70, 0.104), (0.040, 0.56, 0.106)], [0.011, 0.012, 0.013, 0.016], 0.003, ridges=3, deep=0.003)


def limbs(s, rng):
    for way in (-1, 1):
        at = lambda x, y, z: (way * x, y, z)
        def sleeve(x, y, z):
            """A wide sleeve: close round the shoulder, open and hanging at the wrist, its folds falling from the arm."""
            u = way * x
            t = np.clip((u - 0.10) / 0.52, 0, 1)
            arm = 1.262 + 0.062 * t ** 1.2
            up, down, deep = 0.074 - 0.020 * t, 0.082 + 0.088 * t ** 1.6, 0.080 - 0.024 * t
            q = (y - arm) / np.where(y > arm, up, down)
            r = np.sqrt(q * q + (z / (deep * np.where(y > arm, 1, 1 - 0.35 * t))) ** 2)
            hang = np.clip((arm + 0.035 - y) / 0.09, 0, 1)
            lines = u + 0.35 * (arm - y) * (1 - 0.8 * t) + 0.010 * np.sin(31 * u + way) + 0.012 * np.sign(z)
            fold = np.abs(np.cos(np.pi * lines / 0.062)) ** 0.7
            end = 0.612 + 0.030 * np.clip((arm - y) / 0.17, 0, 1)
            return np.maximum(((r - 1) * deep + 0.019 * hang * (1 - fold)) * 0.75, np.maximum(u - end, 0.08 - u))
        ends = sorted((way * 0.08, way * 0.65))
        s.join((ends[0], 1.13, -0.085), (ends[1], 1.40, 0.085), sleeve, 0.012)
        s.join((ends[0], 1.13, -0.085), (ends[1], 1.40, 0.085), lambda x, y, z: np.maximum(sleeve(x, y, z) + 0.010, 0.595 - way * x), 0.003, carve=True)
        s.rope([at(0.50, 1.305, 0.0), at(0.70, 1.334, 0.004)], [0.036, 0.0235], 0.006)
        # the hand: flat on the wood, the fingers a little bent, the thumb laid over the palm
        s.ball(at(0.742, 1.340, 0.006), (0.048, 0.040, 0.0165), 0.012)
        for j, (y, long) in enumerate(((1.369, 0.070), (1.350, 0.083), (1.330, 0.079), (1.311, 0.063))):
            a = np.array(at(0.775, y, 0.008))
            b = a + (way * long * 0.52, 0.004 * (1.5 - j), 0.012)
            c = b + (way * long * 0.48, 0.002 * (1.5 - j), -0.010 - 0.004 * rng.random())
            s.rope([a, b, c], [0.0105, 0.0100, 0.0078], 0.004)
        s.rope([at(0.715, 1.368, 0.010), at(0.752, 1.388, 0.022), at(0.786, 1.384, 0.024)], [0.013, 0.011, 0.008], 0.007)
        # the feet, side by side, hanging down
        foot = lambda x, y, z: (way * 0.062 + way * x, y, z)
        s.rope([foot(0, 0.20, -0.005), foot(0, 0.105, 0.006)], [0.036, 0.033], 0.008)
        s.rope([foot(0, 0.098, 0.0), foot(0.004, 0.03, 0.040), foot(0.008, -0.022, 0.052)], [0.034, 0.030, 0.026], 0.014)
        for j, (x, r, long) in enumerate(((-0.020, 0.0125, 0.034), (-0.002, 0.0098, 0.034), (0.012, 0.0092, 0.030), (0.0245, 0.0086, 0.025), (0.035, 0.0080, 0.018))):
            s.rope([foot(x, -0.028 + 0.10 * max(x, 0), 0.056), foot(x * 1.08, -0.028 - long + 0.10 * max(x, 0), 0.054)], [r * 1.05, r], 0.004)


def head(s):
    h = dict(head=True)
    s.rope([(0, 1.30, 0.02), (0.0, 1.40, 0.055)], [0.052, 0.046], 0.015)                     # the neck
    s.ball((0, 0.020, -0.008), (0.076, 0.108, 0.092), 0.01, **h)
    s.ball((0, -0.030, 0.018), (0.058, 0.098, 0.068), 0.02, **h)
    for way in (-1, 1):
        at = lambda x, y, z: (way * x, y, z)
        s.ball(at(0.040, -0.022, 0.056), (0.019, 0.014, 0.017), 0.012, **h)                 # cheekbone
        s.ball(at(0.047, -0.060, 0.074), (0.021, 0.026, 0.017), 0.014, carve=True, **h)    # the hollow under it
        s.ball(at(0.0295, 0.003, 0.090), (0.0235, 0.0165, 0.0185), 0.006, carve=True, **h)
        s.rope([at(0.006, 0.020, 0.086), at(0.022, 0.027, 0.083), at(0.040, 0.026, 0.073), at(0.056, 0.014, 0.056)], [0.0060, 0.0078, 0.0072, 0.0050], 0.007, **h)
        s.ball(at(0.0295, 0.004, 0.066), (0.0190, 0.0152, 0.0150), 0.0012, **h)
        lid = lambda y, r: [at(0.0295 + 0.0205 * np.cos(t), 0.0035 + y * np.sin(t), 0.0665 + 0.0142 * np.sin(t) ** 0.7) for t in np.linspace(0.02, np.pi - 0.02, 9)]
        s.rope(lid(0.0136, 0), 0.0032, 0.0015, **h)
        s.rope(lid(-0.0118, 0), 0.0026, 0.0015, **h)
        s.ball(at(0.0095, -0.036, 0.089), (0.0082, 0.0075, 0.0095), 0.005, **h)              # nostril
        s.rope([at(0.003, -0.052, 0.090), at(0.020, -0.060, 0.082), at(0.036, -0.080, 0.066), at(0.042, -0.102, 0.056)], [0.0085, 0.0095, 0.0080, 0.0050], 0.004, ridges=5, deep=0.0022, **h)
        # the beard ends in two curled points
        for i, (x, z) in enumerate(((0.040, 0.044), (0.027, 0.056), (0.011, 0.062))):
            s.rope([at(x, -0.078 - 0.010 * i, z), at(x * 0.95 + 0.002, -0.118 - 0.008 * i, z + 0.007), at(x * 0.62 + 0.010, -0.160 - 0.008 * i, z + 0.008), at(0.020 + 0.004 * i, -0.196 - 0.004 * i, z + 0.001 + 0.004 * i)],
                   [0.0155, 0.0165, 0.0115, 0.0055], 0.003, ridges=6, deep=0.0044, twist=4 * way, **h)
        # hair: parted in the middle, drawn behind the temples, long locks on the breast
        for i in range(6):
            a = i / 5
            top = at(0.004 + 0.003 * i, 0.127 - 0.010 * i ** 1.35, 0.052 - 0.028 * i)
            side = at(0.050 + 0.006 * a, 0.100 - 0.006 * i, 0.050 - 0.026 * i)
            low = at(0.079 - 0.006 * a, 0.030, 0.034 - 0.022 * i)
            s.rope([top, side, low, at(0.081 - 0.006 * a, -0.060, 0.022 - 0.018 * i)], [0.0110, 0.0160, 0.0150, 0.0140], 0.003, ridges=7, deep=0.0046, twist=1.5 * way, **h)
        for i, (x, z) in enumerate(((0.074, 0.030), (0.080, 0.010), (0.076, -0.012))):
            start = head_point(at(x, -0.045, z))
            end_x = way * (0.080 + 0.021 * i)
            s.rope([start, (start[0] * 0.6 + end_x * 0.4 + way * 0.012, 1.345, 0.082 - 0.012 * i), (end_x, 1.255, 0.104 - 0.010 * i), (end_x * 0.96, 1.165, 0.107 - 0.009 * i), (end_x * 0.93, 1.095 + 0.02 * i, 0.105 - 0.008 * i)],
                   [0.0145, 0.0165, 0.0155, 0.0125, 0.0050], 0.003, ridges=6, deep=0.0050, twist=5.0 * way)
    s.rope([(0, 0.020, 0.078), (0, -0.010, 0.091), (0, -0.034, 0.101)], [0.0068, 0.0072, 0.0098], 0.006, **h)      # the long nose
    s.rope([(-0.014, -0.0665, 0.080), (0, -0.0650, 0.0855), (0.014, -0.0665, 0.080)], [0.0045, 0.0062, 0.0045], 0.003, **h)
    s.rope([(-0.013, -0.0785, 0.078), (0, -0.0800, 0.083), (0.013, -0.0785, 0.078)], [0.0048, 0.0068, 0.0048], 0.003, **h)
    s.rope([(-0.018, -0.0725, 0.082), (0, -0.0725, 0.088), (0.018, -0.0725, 0.082)], [0.0018, 0.0034, 0.0018], 0.002, carve=True, **h)      # the lips stand a little apart


def knife(s):
    """Tool marks, worms and the crack of a trunk that has dried for three hundred years."""
    x, y, z = np.meshgrid(*s.axes, indexing="ij", sparse=True)
    near = np.abs(s.d) < 0.03
    ix, iy, iz = np.nonzero(near)
    px, py, pz = s.axes[0][ix], s.axes[1][iy], s.axes[2][iz]
    facet = np.abs(noise(px * 26 + pz * 13, py * 17, 5)) * 0.0030 + 0.0012 * noise(px * 60, py * 45 + pz * 50, 6)
    on_head = np.linalg.norm(np.stack([px, py, pz], 1) - HEAD_AT, axis=1) < 0.14
    facet = np.where(on_head, 0.35 * facet, facet)
    eye = head_point(EYES[1]) + (0.006, -0.012, 0)                                     # it runs up to the eye, like a tear
    along = np.interp(py, (0.15, 0.6, 1.0, 1.24, 1.34, eye[1]), (0.066, 0.034, 0.058, 0.030, 0.046, eye[0])) + 0.0045 * noise(py * 11, 0 * py, 8) + 0.0016 * noise(py * 55, 0 * py, 9)
    gape = np.interp(py, (0.30, 0.55, 0.95, 1.25, 1.36, eye[1] - 0.004, eye[1]), (0.0, 0.0022, 0.0034, 0.0028, 0.0016, 0.0008, -0.004))
    crack = np.where(pz > 0, np.clip(gape - np.abs(px - along), -0.02, None), -0.02)       # > 0 within the gap
    d = s.d[near] + facet
    s.d[near] = np.maximum(d, np.minimum(crack, 0.022 - np.abs(d) * 0.4))


def reduce(v, f, count):
    me = bpy.data.meshes.new("m")
    me.from_pydata(v.tolist(), [], f.tolist())
    o = bpy.data.objects.new("m", me)
    bpy.context.collection.objects.link(o)
    mod = o.modifiers.new("d", "DECIMATE")
    mod.ratio = min(1.0, count / len(f))
    deps = bpy.context.evaluated_depsgraph_get()
    e = o.evaluated_get(deps).to_mesh()
    bm = bmesh.new()
    bm.from_mesh(e)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    out = np.array([w.co[:] for w in bm.verts]), np.array([[w.index for w in t.verts] for t in bm.faces])
    bm.free()
    bpy.data.objects.remove(o)
    return out


def sample(field, solid, p):
    """The field at points, straight between its corners."""
    q = (p - solid.low) / solid.step
    i = np.clip(np.floor(q).astype(int), 0, np.array(field.shape) - 2)
    w = q - i
    out = 0.0
    for c in np.ndindex(2, 2, 2):
        out = out + field[i[:, 0] + c[0], i[:, 1] + c[1], i[:, 2] + c[2]] * np.prod(np.where(c, w, 1 - w), axis=1)
    return out


def paint(p, n, hollow):
    """How light the bare wood is: dark in the cuts, worn pale on the ridges."""
    tone = 0.74 + 0.16 * fbm(p[:, 0] * 5, p[:, 1] * 2.2, 31) + 0.05 * noise(p[:, 0] * 40, p[:, 1] * 6, 32)
    tone = tone * np.clip(1.0 + hollow * 14.0, 0.30, 1.22)
    return tone


def eyes():
    """The eyeballs, the only paint left: white, with small black pupils that look down the nave."""
    p, n, tone, t = [], [], [], []
    size = np.array([0.0193, 0.0155, 0.0153])
    rings = ((0.0, 0.04), (0.27, 0.04), (0.33, 0.04), (0.345, 0.8), (0.62, 1.0), (0.95, 0.9), (1.35, 0.6))      # the angle from the middle, how light
    many = 18
    for e in EYES:
        for a, light in rings:
            w = np.arange(many) * 2 * np.pi / many
            q = np.stack([np.sin(a) * np.cos(w) * size[1] / size[0], np.sin(a) * np.sin(w) - 0.06 * np.cos(a), np.full(many, np.cos(a))], 1)
            n.append(q / size @ HEAD)
            p.append(head_point(q / np.linalg.norm(q, axis=1, keepdims=True) * size + e))
            tone.append(np.full(many, light))
        at = (len(p) - len(rings)) * many
        i = np.arange(many)
        j = (i + 1) % many
        for r in range(len(rings) - 1):
            a, b = at + r * many, at + (r + 1) * many
            t += [np.stack([a + i, b + i, b + j], 1), np.stack([a + i, b + j, a + j], 1)]
    n = np.concatenate(n)
    return np.concatenate(p), np.concatenate(t), n / np.linalg.norm(n, axis=1, keepdims=True), np.concatenate(tone)


def carve(grid):
    """The figure on one grid: the solid, its skin's corners and triangles, and what paint() and the shading need."""
    s, rng = Solid(*grid), np.random.default_rng(1212)
    robe(s)
    limbs(s, rng)
    head(s)
    knife(s)
    v, f, _, _ = marching_cubes(s.d, 0.0, spacing=(s.step,) * 3)
    v = v + s.low
    f = f[:, ::-1] if np.einsum("ij,ij->i", np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), v[f].mean(1) - (0, v[:, 1].mean(), 0)).sum() < 0 else f
    grad = np.gradient(gaussian_filter(s.d, 0.0016 / s.step))
    shut = np.clip(s.d, -0.02, 0.02)
    return s, v, f, grad, gaussian_filter(shut, 0.012 / s.step) - shut          # the last: < 0 in a hollow


def main():
    out = {}
    parts = []
    for grid in (BODY, FACE):
        s, v, f, grad, hollow = carve(grid)
        mid = v[f].mean(1)
        lap = 0.012 if grid is BODY else 0.0                                # the two overlap a little
        inside = ((mid[:, :2] > SEAM[0] + lap) & (mid[:, :2] < SEAM[1] - lap)).all(1) & (mid[:, 2] > -0.092)
        f = f[(inside if grid is FACE else ~inside) & (mid[:, 2] > -0.092)]     # its back lies on the cross
        used, idx = np.unique(f, return_inverse=True)
        parts.append((s, v[used], idx.reshape(-1, 3), grad, hollow))
    for level, counts in enumerate(LEVELS):
        got = {k: [] for k in "pnt"} | {"tone": []}
        at = 0
        for (s, v, f, grad, hollow), count in zip(parts, counts):
            p, t = reduce(v, f, count)
            n = np.stack([sample(g, s, p) for g in grad], 1)
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            for k, a in (("p", p.astype(np.float32)), ("n", n.astype(np.float32)), ("t", (t + at).astype(np.int32)), ("tone", paint(p, n, sample(hollow, s, p)).astype(np.float32))):
                got[k].append(a)
            at += len(p)
        for k, a in got.items():
            out[f"{k}{level}"] = np.concatenate(a)
        print("level", level, at, "points", len(out[f"t{level}"]), "triangles")
    out |= dict(zip(("eye_p", "eye_t", "eye_n", "eye_tone"), eyes()))                      # painted, so of another material
    np.savez_compressed(OUT, **out)
    print(os.path.getsize(OUT) / 1e6, "MB")


if __name__ == "__main__":
    main()
