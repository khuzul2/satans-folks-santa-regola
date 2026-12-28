"""Triangles for the houses' shells: surfaces with three levels of detail, and the few shapes everything is made of: a dressed stone, a
hewn beam or board, a strip swept along a path, and an uneven skin of plaster or of rubble with the relief of a photographed wall."""
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import Delaunay
import shapely
from PIL import Image
from shapely.affinity import scale
from shapely.geometry import Polygon

LEVELS = 3


def _hash(ix, iy, seed):
    h = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1442695) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def noise(u, v, seed):
    """Smooth value noise, -1 to 1."""
    u, v = np.asarray(u, float), np.asarray(v, float)
    iu, iv = np.floor(u), np.floor(v)
    fu, fv = u - iu, v - iv
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
    iu, iv = iu.astype(np.int64), iv.astype(np.int64)
    a = _hash(iu, iv, seed) * (1 - fu) + _hash(iu + 1, iv, seed) * fu
    b = _hash(iu, iv + 1, seed) * (1 - fu) + _hash(iu + 1, iv + 1, seed) * fu
    return (a * (1 - fv) + b * fv) * 2 - 1


def fbm(u, v, seed, octaves=3):
    out, amp, total = 0.0, 1.0, 0.0
    for o in range(octaves):
        out = out + amp * noise(np.asarray(u) * 2 ** o, np.asarray(v) * 2 ** o, seed + 17 * o)
        total += amp
        amp *= 0.5
    return out / total


class Frame:
    """A wall's own axes: u along it (to the right, seen from outside), v up, n out of it."""

    def __init__(self, origin, along, out, up=(0, 1, 0)):
        self.o = np.asarray(origin, float)
        self.m = np.stack([np.asarray(along, float), np.asarray(up, float), np.asarray(out, float)])

    def point(self, p):
        return self.o + np.asarray(p) @ self.m

    def turn(self, d):
        return np.asarray(d) @ self.m


class Surface:
    def __init__(self, material, grain=False):
        self.material, self.grain = material, grain
        self.p, self.n, self.tone, self.mark, self.uv, self.t = [], [], [], [], [], []
        self.idx = [[] for _ in range(LEVELS)]
        self.count = 0

    def add(self, frame, p, n, tone, mark, levels, uv=None, t=None):
        """levels: per level of detail an array of triangles (rows of 3); a shorter list repeats its last one."""
        p, n = np.asarray(p, float), np.asarray(n, float)
        n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        for i in range(LEVELS):
            tri = np.asarray(levels[min(i, len(levels) - 1)], np.int64).reshape(-1, 3)
            if len(tri) == 0:
                continue
            a, b, c = p[tri[:, 0]], p[tri[:, 1]], p[tri[:, 2]]
            face = np.cross(b - a, c - a)
            turned = np.einsum("ij,ij->i", face, n[tri].sum(1)) < 0
            tri = tri.copy()
            tri[turned] = tri[turned][:, ::-1]
            keep = np.linalg.norm(face, axis=1) > 1e-9
            self.idx[i].append(tri[keep] + self.count)
        k = len(p)
        self.p.append(frame.point(p))
        self.n.append(frame.turn(n))
        self.tone.append(np.broadcast_to(np.asarray(tone, float), (k,)).copy())
        self.mark.append(np.broadcast_to(np.asarray(mark, float), (k, 2)).copy())
        self.uv.append(np.zeros((k, 2)) if uv is None else np.asarray(uv, float))
        self.t.append(np.tile([1.0, 0, 0], (k, 1)) if t is None else frame.turn(t))
        self.count += k

    def arrays(self):
        join = lambda a, w: np.concatenate(a) if a else np.zeros((0, w))
        return (join(self.p, 3), join(self.n, 3), join(self.tone, 1).reshape(-1), join(self.mark, 2), join(self.uv, 2), join(self.t, 3),
                [np.concatenate(i) if i else np.zeros((0, 3), np.int64) for i in self.idx])


def smooth_normals(p, tri):
    face = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    n = np.zeros_like(p)
    for k in range(3):
        np.add.at(n, tri[:, k], face)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def _turn2(a, b):
    """The z of a x b for rows of flat vectors."""
    return a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]


def _ring(a, b, n):
    """Two rings of n points joined by triangles, counter-clockwise seen from the second one's side."""
    i = np.arange(n)
    j = (i + 1) % n
    return np.concatenate([np.stack([a + i, a + j, b + j], 1), np.stack([a + i, b + j, b + i], 1)])


def _resample(ring, step):
    """More points along the edges; the corners stay."""
    out = []
    for p, q in zip(ring, np.roll(ring, -1, 0)):
        n = max(1, int(round(np.linalg.norm(q - p) / step)))
        out.append(p + (q - p) * (np.arange(n) / n)[:, None])
    return np.concatenate(out)


def stone(surface, frame, poly, height, rng, mark, base=-0.02, tone=1.0, edge=0.016, step=0.11, tilt=0.05, lift=0.0, rough=0.005,
          hollow=False):
    """One roughly dressed stone: `poly` its outline on the wall, `height` how far it stands out; its sides go back to `base`. Its edge is worn round and
    chipped, its face dented and uneven. `hollow`: the outline has corners that point inwards."""
    ring = np.asarray(poly.exterior.coords)[:-1]
    if not poly.exterior.is_ccw:
        ring = ring[::-1]
    p = _resample(ring, step)
    while len(p) < 8:
        p = _resample(p, 0.6 * np.linalg.norm(np.roll(p, -1, 0) - p, axis=1).max())
    p = 0.1 * np.roll(p, 1, 0) + 0.8 * p + 0.1 * np.roll(p, -1, 0)
    n = len(p)
    d = np.roll(p, -1, 0) - np.roll(p, 1, 0)
    inward = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    p = p + inward * np.abs(rng.normal(0, 0.6 * rough, n))[:, None]
    c = p.mean(0)
    size = np.sqrt(max(poly.area, 1e-6))
    seed = int(rng.integers(1 << 28))
    worn = np.minimum(edge * np.exp(rng.normal(0, 0.45, n)), 0.2 * size)
    lean = rng.normal(0, tilt, 2)

    def face(q):
        bump = noise(q[:, 0] * 7.0, q[:, 1] * 7.0, seed) + 0.5 * noise(q[:, 0] * 17.0, q[:, 1] * 17.0, seed + 1)
        return np.clip(height + (q - c) @ lean, 0.35 * height, height + 0.025) + rough * bump + lift
    f = p + inward * worn[:, None]
    m = p + inward * (0.3 * worn)[:, None]
    gu, gv = np.meshgrid(np.arange(f[:, 0].min(), f[:, 0].max(), 0.085) + 0.03, np.arange(f[:, 1].min(), f[:, 1].max(), 0.085) + 0.03)
    grid = np.stack([gu.ravel(), gv.ravel()], 1) + rng.uniform(-0.02, 0.02, (gu.size, 2))
    flat = Polygon(f)
    flat = flat if flat.is_valid else flat.buffer(0)
    grid = grid[_inside(flat.buffer(-0.03), grid)] if not flat.buffer(-0.03).is_empty else grid[:0]
    if len(grid) == 0:
        grid = c[None] + rng.normal(0, 0.05, (1, 2)) * size
    top = face(f)
    pts = np.concatenate([np.column_stack([p, np.full(n, base)]), np.column_stack([p + inward * 0.001, top - 1.05 * worn]),
                          np.column_stack([m, top - 0.42 * worn]), np.column_stack([f, top]), np.column_stack([grid, face(grid)])])
    plane = np.concatenate([f, grid])
    tri = Delaunay(plane).simplices
    tri = tri[_inside(flat.buffer(1e-4), plane[tri].mean(1))]
    q = plane[tri]
    turned = _turn2(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) < 0
    tri[turned] = tri[turned][:, ::-1]
    fine = np.concatenate([_ring(0, n, n), _ring(n, 2 * n, n), _ring(2 * n, 3 * n, n), tri + 3 * n])
    normal = smooth_normals(pts, fine)
    few = np.arange(0, n - (n % 2), 2)
    k = len(few)
    nxt = np.roll(few, -1)
    fan = np.stack([np.full(k - 2, 3 * n + few[0]), 3 * n + few[1:-1], 3 * n + few[2:]], 1)
    if hollow:
        fan = Delaunay(f[few]).simplices
        fan = 3 * n + few[fan[_inside(flat.buffer(1e-4), f[few][fan].mean(1))]]
    middle = np.concatenate([np.stack([few, nxt, 3 * n + nxt], 1), np.stack([few, 3 * n + nxt, 3 * n + few], 1), fan])
    coarse = middle if base < -0.1 else fan            # its side is seen: at a corner or in an opening
    shade = np.concatenate([np.full(n, 0.3 if base > -0.1 else 0.7), np.full(n, 0.55), np.full(n, 0.85), np.full(n, 1.0),
                            np.clip(1 + 0.12 * noise(grid[:, 0] * 6, grid[:, 1] * 6, seed + 2), 0.8, 1.2)])
    surface.add(frame, pts, normal, tone * shade, mark, [fine, middle, coarse])


def block(surface, frame, poly, half, rng, mark, **how):
    """A stone that stands free, seen from both sides: the wall's plane runs through its middle."""
    back = Frame(frame.o, -frame.m[0], -frame.m[2], up=frame.m[1])
    for side, shape in ((frame, poly), (back, scale(poly, xfact=-1, origin=(0, 0)))):
        stone(surface, side, shape, half, rng, mark, base=-0.03, **{"tilt": 0.01, **how})


def post(surface, frame, profile, sides, rng, mark, tone=1.0, turn=0.0, soft=0.1, rough=0.006, chips=0.02, step=0.05, level_top=True):
    """An upright stone of `sides` flat faces: `profile` = (height, half its width from face to face) from the foot up. Its edges are rounded by `soft` of the
    width and chipped, its faces dented. The frame's `up` is its axis."""
    h, w = np.asarray(profile, float).T
    at = [h[0]]
    for a, b in zip(h[:-1], h[1:]):
        at += list(np.linspace(a, b, max(1, int(round((b - a) / step))) + 1)[1:])
    at = np.array(at)
    wide = np.interp(at, h, w)
    m = 6 * sides
    a = turn + 2 * np.pi * np.arange(m) / m
    off = (a - turn + np.pi / sides) % (2 * np.pi / sides) - np.pi / sides
    flat = 1 / np.cos(off)                                          # a sharp prism; its corners are cut by `soft`
    flat = np.minimum(flat, 1 + (1 / np.cos(np.pi / sides) - 1) * (1 - soft) - 0.15 * soft * (np.abs(off) > 0.8 * np.pi / sides))
    seed = int(rng.integers(1 << 28))
    around = np.stack([np.cos(a), np.sin(a)], 1)
    corner = np.abs(off) * sides / np.pi
    pts, shade = [], []
    for y, r in zip(at, wide):
        q = around * 3.0
        v = np.full(m, y)
        dent = sum(k * (noise(q[:, 0] * f, v * 4 * f, seed + i) + noise(q[:, 1] * f, v * 4 * f + 5, seed + 9 + i)) for i, (k, f) in enumerate(((0.6, 1.0), (0.4, 2.7))))
        chip = chips * np.clip(0.5 * (noise(q[:, 0] * 1.5, v * 7, seed + 2) + noise(q[:, 1] * 1.5, v * 7, seed + 3)) - 0.2, 0, 1) * corner ** 3 * 2.0
        pts.append(np.column_stack([around[:, 0] * (r * flat + rough * dent - chip), np.full(m, y), around[:, 1] * (r * flat + rough * dent - chip)]))
        shade.append(np.clip(1 + 0.12 * dent - 4 * chip, 0.6, 1.2))
    k = len(at)
    pts = np.concatenate(pts + [np.array([[0, at[-1] + 0.004, 0]])])
    rows = lambda ys, xs: np.concatenate([np.stack([np.stack([y0 * m + xs, y0 * m + np.roll(xs, -1), y1 * m + np.roll(xs, -1)], 1), np.stack([y0 * m + xs, y1 * m + np.roll(xs, -1), y1 * m + xs], 1)]).reshape(-1, 3)
                                          for y0, y1 in zip(ys[:-1], ys[1:])] + [np.stack([(k - 1) * m + xs, (k - 1) * m + np.roll(xs, -1), np.full(len(xs), k * m)], 1)] * level_top)
    bends = np.unique([int(np.argmin(np.abs(at - y))) for y in h])
    fine = rows(np.arange(k), np.arange(m))
    normal = smooth_normals(pts, fine)
    if np.sum(normal[:m] * np.column_stack([around[:, 0], np.zeros(m), around[:, 1]])) < 0:
        normal = -normal
    middle = np.unique(np.concatenate([bends, np.arange(0, k, 4)]))
    surface.add(frame, pts, normal, tone * np.concatenate(shade + [np.ones(1)]), mark, [fine, rows(middle, np.arange(0, m, 2)), rows(bends, np.arange(0, m, 3))])


def beam(surface, frame, a, b, wide, deep, out, rng, mark, chamfer=0.014, seg=0.24, rough=0.004, bow=0.006, tone=1.0, tile=0.8,
         caps=False, whole=False, taper=0.0, tip=0.0, near=False):
    """A hewn beam or a board from a to b (its axis), `wide` across and `deep` along `out`; `whole` closes its back as well; `tip`: its end is cut aslant,
    rising by so much per metre across; `near`: too small to be drawn from afar."""
    a, b, out = np.asarray(a, float), np.asarray(b, float), np.asarray(out, float)
    axis = b - a
    length = np.linalg.norm(axis)
    axis = axis / length
    out = out - axis * (out @ axis)
    out = out / np.linalg.norm(out)
    side = np.cross(out, axis)
    count = max(2, int(round(length / seg)) + 1)
    s = np.linspace(0, 1, count)
    hw, hd, c = 0.5 * wide, 0.5 * deep, min(chamfer, 0.3 * wide, 0.3 * deep)
    # Round the beam from the back of one side over the front to the back of the other: (across, out, face normal)
    ring = [(-hw, -hd + c, -side), (-hw, hd - c, -side), (-hw + c, hd, out), (hw - c, hd, out), (hw, hd - c, side), (hw, -hd + c, side)]
    if whole:
        ring += [(hw - c, -hd, -out), (-hw + c, -hd, -out), (-hw, -hd + c, -side)]
    k = len(ring)
    sway = bow * np.sin(np.pi * s) * rng.uniform(-1, 1) + 0.4 * bow * noise(s * 3.1, 0 * s, int(rng.integers(1 << 30)))
    sway_d = 0.6 * bow * np.sin(np.pi * s) * rng.uniform(-1, 1)
    across = np.array([r[0] for r in ring])
    depth = np.array([r[1] for r in ring])
    normals = np.array([r[2] for r in ring])
    dent = rng.normal(0, rough, (count, k))
    if whole:
        dent[:, -1] = dent[:, 0]
    grow = 1 + taper * (s - 0.5)
    p = np.zeros((count, k, 3))
    for i in range(count):
        w = across * grow[i] + sway[i] + np.where(np.abs(normals @ side) > 0.5, dent[i], 0)
        d = depth + sway_d[i] + np.where(np.abs(normals @ out) > 0.5, dent[i], 0)
        p[i] = a + axis * (length * s[i]) + side * w[:, None] + out * d[:, None]
    p[-1] += axis * (across * tip)[:, None]
    round_m = np.concatenate([[0], np.cumsum(np.hypot(np.diff(across), np.diff(depth)))])
    at_u, at_v = rng.uniform(0, 1), rng.uniform(0, 1)
    uv = np.zeros((count, k, 2))
    uv[..., 0] = at_u + round_m[None] / tile
    uv[..., 1] = at_v + (length * s)[:, None] / tile
    normal = np.broadcast_to(normals, (count, k, 3)).reshape(-1, 3)
    tangent = np.cross(normal, axis)

    def strips(rows, q=np.arange(k - 1)):
        tris = []
        for r0, r1 in zip(rows[:-1], rows[1:]):
            v00, v01, v10, v11 = r0 * k + q, r0 * k + q + 1, r1 * k + q, r1 * k + q + 1
            tris += [np.stack([v00, v01, v11], 1), np.stack([v00, v11, v10], 1)]
        return np.concatenate(tris)

    fine = strips(np.arange(count))
    coarse = strips(np.array([0, count - 1]))
    far = strips(np.array([0, count - 1]), np.arange(0, k - 1, 2)) if wide > 0.035 else coarse[:0]      # without its chamfers
    pts, nor, tan, uvs = p.reshape(-1, 3), normal, tangent, uv.reshape(-1, 2)
    if caps:
        m = k - 1 if whole else k
        for row, way in ((0, -axis), (count - 1, axis)):
            at = len(pts)
            pts = np.concatenate([pts, p[row, :m]])
            nor = np.concatenate([nor, np.tile(way, (m, 1))])
            tan = np.concatenate([tan, np.tile(side, (m, 1))])
            uvs = np.concatenate([uvs, np.stack([at_u + across[:m] / tile, at_v + depth[:m] / tile], 1)])
            fan = np.stack([np.full(m - 2, at), at + np.arange(1, m - 1), at + np.arange(2, m)], 1)
            fine = np.concatenate([fine, fan])
            coarse = np.concatenate([coarse, fan])
    surface.add(frame, pts, nor, tone, mark, [fine, far[:0], far[:0]] if near else [fine, coarse, far], uvs, tan)


def sweep(surface, frame, path, wide, n0, n1, mark, rng, tone=1.0, tile=0.8, inward=True):
    """A frame of rectangular section along an open path on the wall (u, v): `wide` to its inner side, from n0 out to n1."""
    path = np.asarray(path, float)
    d = np.zeros_like(path)
    d[1:-1] = path[2:] - path[:-2]
    d[0], d[-1] = path[1] - path[0], path[-1] - path[-2]
    left = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1, keepdims=True)
    seg = np.diff(path, axis=0)
    seg = seg / np.linalg.norm(seg, axis=1, keepdims=True)
    mitre = np.ones(len(path))
    mitre[1:-1] = 1 / np.maximum(np.sqrt(0.5 * (1 + np.einsum("ij,ij->i", seg[1:], seg[:-1]))), 0.5)
    inner = path + left * (wide * mitre)[:, None] * (1 if inward else -1)
    at = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]) / tile + rng.uniform(0, 1)
    m = len(path)
    to_in = np.column_stack([left * (1 if inward else -1), np.zeros(m)])
    parts = [(np.column_stack([path, np.full(m, n1)]), np.column_stack([inner, np.full(m, n1)]), np.tile([0, 0, 1.0], (m, 1)), wide),
             (np.column_stack([inner, np.full(m, n1)]), np.column_stack([inner, np.full(m, n0)]), to_in, n1 - n0),
             (np.column_stack([path, np.full(m, n0)]), np.column_stack([path, np.full(m, n1)]), -to_in, n1 - n0),
             (np.column_stack([inner, np.full(m, n0)]), np.column_stack([path, np.full(m, n0)]), np.tile([0, 0, -1.0], (m, 1)), wide)]
    shift = rng.uniform(0, 1)
    for one, two, normal, across in parts:
        pts = np.concatenate([one, two])
        q = np.arange(m - 1)
        tri = np.concatenate([np.stack([q, q + 1, m + q + 1], 1), np.stack([q, m + q + 1, m + q], 1)])
        uv = np.concatenate([np.stack([np.full(m, shift), at], 1), np.stack([np.full(m, shift + across / tile), at], 1)])
        along = np.column_stack([d / np.linalg.norm(d, axis=1, keepdims=True), np.zeros(m)])
        surface.add(frame, pts, np.concatenate([normal, normal]), tone, mark, [tri], uv, np.cross(np.concatenate([normal, normal]), np.concatenate([along, along])))


def lining(surface, frame, path, n0, n1, mark, tone, tile):
    """The sides of an opening in the wall, along `path` (counter-clockwise round it) from n0 out to n1: what shows between the stones or beams that frame it."""
    path = np.asarray(path, float)
    m = len(path)
    d = np.gradient(path, axis=0)
    d = d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    normal = np.column_stack([-d[:, 1], d[:, 0], np.zeros(m)])
    at = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]) / tile
    q = np.arange(m - 1)
    tri = np.concatenate([np.stack([q, q + 1, m + q + 1], 1), np.stack([q, m + q + 1, m + q], 1)])
    along = np.column_stack([d, np.zeros(m)])
    surface.add(frame, np.concatenate([np.column_stack([path, np.full(m, n)]) for n in (n0, n1)]), np.tile(normal, (2, 1)), tone, mark, [tri],
                np.concatenate([np.stack([np.full(m, n / tile), at], 1) for n in (n0, n1)]), np.cross(np.tile(normal, (2, 1)), np.tile(along, (2, 1))))


def torus(surface, frame, centre, radius, thick, lean, mark, tone=0.9, around=16, across=6):
    """A ring that hangs before the wall, its lower side leaning out by `lean` radians."""
    a, b = np.meshgrid(np.arange(around) * 2 * np.pi / around, np.arange(across) * 2 * np.pi / across, indexing="ij")
    way = np.stack([np.cos(a), np.sin(a), 0 * a], -1)
    n = way * np.cos(b)[..., None] + np.array([0, 0, 1.0]) * np.sin(b)[..., None]
    p = way * radius + n * thick
    c, s = np.cos(lean), np.sin(lean)
    turn = np.array([[1, 0, 0], [0, c, s], [0, -s, c]])        # down goes out
    i, j = np.meshgrid(np.arange(around), np.arange(across), indexing="ij")
    k = lambda x, y: (x % around) * across + y % across
    tri = np.concatenate([np.stack([k(i, j), k(i + 1, j), k(i + 1, j + 1)], -1).reshape(-1, 3), np.stack([k(i, j), k(i + 1, j + 1), k(i, j + 1)], -1).reshape(-1, 3)])
    along = np.stack([-np.sin(a), np.cos(a), 0 * a], -1).reshape(-1, 3) @ turn.T
    surface.add(frame, np.asarray(centre, float) + p.reshape(-1, 3) @ turn.T, n.reshape(-1, 3) @ turn.T, tone, mark, [tri], np.stack([b, a], -1).reshape(-1, 2) * 0.1, along)


def panel(surface, frame, shape, n, way, tone, mark):
    """A flat face within `shape`, its holes left open, `n` out of the wall, seen from outside (way 1) or from behind (-1)."""
    parts = shapely.get_parts(shapely.constrained_delaunay_triangles(shape))
    corners = np.stack([np.asarray(t.exterior.coords)[:3] for t in parts]).reshape(-1, 2)
    at, tri = np.unique(corners.round(5), axis=0, return_inverse=True)
    tri = tri.reshape(-1, 3)
    k = len(at)
    surface.add(frame, np.column_stack([at, np.full(k, n)]), np.tile([0, 0, float(way)], (k, 1)), tone, mark, [tri], at)


def _inside(region, pts):
    shapely.prepare(region)
    return shapely.contains_xy(region, pts[:, 0], pts[:, 1])


def edge_points(region, step):
    out = []
    for g in (region.geoms if hasattr(region, "geoms") else [region]):
        for ring in [g.exterior, *g.interiors]:
            n = max(4, int(ring.length / step))
            corners = np.asarray(ring.coords)[:-1]
            out += [np.array([ring.interpolate(i / n, normalized=True).coords[0] for i in range(n)]), corners]
    return np.concatenate(out)


class Relief:
    """How far a photographed wall stands out, from the height picture that belongs to its colours: `metres` wide, `deep` from black to white,
    0 where the picture has the value `level`; `soft`: metres over which its steep edges are eased."""

    def __init__(self, path, metres, deep, level, soft=0.009):
        h = (np.asarray(Image.open(path).convert("L"), float) / 255 - level) * deep
        self.h = gaussian_filter(h, soft / metres * len(h), mode="wrap")
        self.metres = metres

    def at(self, u, v):
        n = len(self.h)
        x, y = np.asarray(u) / self.metres * n - 0.5, -np.asarray(v) / self.metres * n - 0.5
        ix, iy = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
        fx, fy = x - ix, y - iy
        g = lambda i, j: self.h[j % n, i % n]
        return (g(ix, iy) * (1 - fx) + g(ix + 1, iy) * fx) * (1 - fy) + (g(ix, iy + 1) * (1 - fx) + g(ix + 1, iy + 1) * fx) * fy


def bends(region, height, strays, sample=0.016, coarse=0.5):
    """Where a skin over `region` has to bend: points between which flat triangles stray from `height` by no more than each of `strays` (metres, the
    smallest first). Returns one set of points for each."""
    u0, v0, u1, v1 = region.bounds
    gu, gv = np.meshgrid(np.arange(u0 + 0.5 * sample, u1, sample), np.arange(v0 + 0.5 * sample, v1, sample))
    grid = np.stack([gu.ravel(), gv.ravel()], 1)
    grid = grid[_inside(region.buffer(-0.4 * sample), grid)]
    want = height(grid[:, 0], grid[:, 1])
    pts = np.unique(np.round(edge_points(region, coarse), 4), axis=0)
    out = []
    for stray in sorted(strays, reverse=True):
        for _ in range(40):
            net = Delaunay(pts)
            at = net.find_simplex(grid)
            ok = at >= 0
            t = net.transform[at[ok]]
            b = np.einsum("ijk,ik->ij", t[:, :2], grid[ok] - t[:, 2])
            b = np.column_stack([b, 1 - b.sum(1)])
            h = height(pts[:, 0], pts[:, 1])
            off = np.zeros(len(grid))
            off[ok] = np.abs((h[net.simplices[at[ok]]] * b).sum(1) - want[ok])
            order = np.argsort(-off, kind="stable")
            order = order[off[order] > stray]
            if len(order) == 0:
                break
            _, first = np.unique(at[order], return_index=True)     # the worst place of each triangle
            pts = np.concatenate([pts, grid[order[first]]])
        out.append(pts)
    return out[::-1]


def sheet(surface, frame, region, height, tone, marks, rng, step=0.12, extra=None, far=0.5, points=None, uv_of=None, along=None):
    """An uneven skin over `region`: `height(u, v)` out of the wall, `tone(u, v)`, `marks(u, v of a triangle's middle)`, which gives a
    key per triangle and the marks of a triangle's corner. `extra`: points that must be in it (the edges of broken plaster). `points`: its corners for each level
    of detail (`bends`), in place of an even net. `uv_of(u, v)`: where they lie in the picture; `along`: the way its u runs, in the frame."""
    sets = points
    if sets is None:
        sets = []
        u0, v0, u1, v1 = region.bounds
        for level, s in enumerate((step, far)):
            gu, gv = np.meshgrid(np.arange(u0 + 0.5 * s, u1, s), np.arange(v0 + 0.5 * s, v1, s))
            grid = np.stack([gu.ravel(), gv.ravel()], 1)
            grid = grid + rng.uniform(-0.28, 0.28, grid.shape) * s
            pts = [grid[_inside(region.buffer(-0.35 * s), grid)], edge_points(region, s)]
            if level == 0 and extra is not None and len(extra):
                pts.append(extra)
            sets.append(np.unique(np.round(np.concatenate(pts), 4), axis=0))
    levels, start = [], 0
    for pts in sets:
        tri = Delaunay(pts).simplices
        levels.append(tri[_inside(region, pts[tri].mean(1))] + start)
        start += len(pts)
    at = np.concatenate(sets)
    p = np.column_stack([at, height(at[:, 0], at[:, 1])])
    normal = np.zeros_like(p)
    for tri in levels:
        t = tri.copy()
        a, b, c = p[t[:, 0]], p[t[:, 1]], p[t[:, 2]]
        turned = np.cross(b - a, c - a)[:, 2] < 0
        t[turned] = t[turned][:, ::-1]
        used = np.unique(t)
        normal[used] = smooth_normals(p, t)[used]
    shade = tone(at[:, 0], at[:, 1])
    # A corner shared by two modules is there twice, once with either mark.
    key_of = {}
    new_p, new_levels = [], []
    marks_out = []
    for tri in levels:
        keys, corner = marks(at[tri].mean(1))
        out = np.zeros_like(tri)
        for i, t in enumerate(tri):
            for j in range(3):
                k = (int(t[j]), keys[i])
                if k not in key_of:
                    key_of[k] = len(new_p)
                    new_p.append(int(t[j]))
                    marks_out.append(corner(keys[i], at[t[j]]))
                out[i, j] = key_of[k]
        new_levels.append(out)
    take = np.array(new_p)
    surface.add(frame, p[take], normal[take], shade[take], np.array(marks_out), new_levels, None if uv_of is None else uv_of(at[take, 0], at[take, 1]),
                None if along is None else np.tile(np.asarray(along, float), (len(take), 1)))
