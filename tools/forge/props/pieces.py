"""The pieces of the village's things: scanned models made light, and planks, posts, logs, firewood, sacks, cloth and straw of their own shapes. All share one
sheet of pictures (tex_village_props), so whatever stands in one place is drawn at once.
    python3 tools/forge/props/pieces.py          (scans.py first; needs bpy, numpy, Pillow; about 4 minutes)
Writes assets/forged/textures/tex_village_props and content_src/props/pieces.npz, from which props.py puts the things together."""
import math
import os
import re
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from scans import CACHE  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
SHEET = os.path.join(ROOT, "assets/forged/textures/tex_village_props")
OUT = os.path.join(ROOT, "content_src/props/pieces.npz")
WORK = os.environ.get("PROPS_WORK", os.path.join(CACHE, "work"))
SIZE = 4096
# scanned models: triangles to keep, height in metres (None: as scanned), share of the sheet beside the others, tone and colour kept
MODELS = {
    "bucket": ("wooden_bucket_01", 1100, None, 1.0, 0.75, 0.45),
    "tub": ("wooden_bucket_02", 1300, None, 0.8, 0.75, 0.45),
    "stool": ("wooden_stool_02", 800, 0.42, 1.0, 0.75, 0.45),
    "crock": ("ceramic_vase_02", 800, 0.42, 0.9, 0.34, 0.0),
    "pot": ("ceramic_pot", 900, 0.26, 0.9, 0.7, 0.7),
    "spade": ("rusted_spade_01", 500, 1.1, 1.0, 0.8, 0.8),
    "apple": ("food_apple_01", 90, 0.07, 1.0, 0.5, 0.45),
    "root": ("sweet_potato", 110, 0.13, 1.0, 0.7, 0.5),
    "bowl": ("wooden_bowl_02", 420, 0.09, 1.0, 0.75, 0.45),
}
BASKET, CASK = "wicker_basket_01", "wine_barrel_01"        # canes, staves and hoops don't survive making lighter: they are baked onto plain shells
CLAY = (0.52, 0.36, 0.25)         # the crock's scan is white glaze: fired clay instead
BARK_M, WOOD_M, SACK_M, IRON_M, STONE_M = 0.8, 1.0, 0.3, 0.5, 0.9      # metres one picture covers


class Shape:
    """Corners, faces and their place in a surface's picture, gathered for one piece."""

    def __init__(self):
        self.verts, self.faces, self.uvs, self.skins = [], [], [], []

    def rings(self, rings, uvs, skin, closed):
        """A tube through `rings` (each n points); `uvs` alike, with one more point round when closed."""
        base, n = len(self.verts), len(rings[0])
        for ring in rings:
            self.verts.extend(ring)
        around = n if closed else n - 1
        for i in range(len(rings) - 1):
            for k in range(around):
                m = (k + 1) % n
                self.faces.append((base + i * n + k, base + i * n + m, base + (i + 1) * n + m, base + (i + 1) * n + k))
                self.uvs.append((uvs[i][k], uvs[i][k + 1], uvs[i + 1][k + 1], uvs[i + 1][k]))
                self.skins.append(skin[k] if isinstance(skin, (list, tuple)) else skin)

    def cap(self, ring, uvs, skin, flip=False):
        base, n = len(self.verts), len(ring)
        self.verts.extend(ring)
        order = list(range(n))[::-1] if flip else list(range(n))
        self.faces.append(tuple(base + k for k in order))
        self.uvs.append(tuple(uvs[k] for k in order))
        self.skins.append(skin)

    def make(self, name, skins):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        layer = mesh.uv_layers.new(name="src")
        k = 0
        for uv in self.uvs:
            for at in uv:
                layer.data[k].uv = at
                k += 1
        used = sorted(set(self.skins))
        for skin in used:
            mesh.materials.append(skins[skin])
        mesh.polygons.foreach_set("material_index", [used.index(s) for s in self.skins])
        o = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(o)
        weld(o, 1e-5)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        return o


def weld(o, dist):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bm.to_mesh(o.data)
    bm.free()


def wave(rng, n=4, reach=1.0):
    """A slow, smooth, random line over 0..1."""
    a, f, p = rng.normal(0, 1, n), rng.uniform(0.6, 3.2, n), rng.uniform(0, 7, n)
    return lambda t: reach * float(np.sum(a / (1 + f) * np.sin(f * 2 * math.pi * t + p)))


# ---------------------------------------------------------------- hewn wood: along X, its good face up (+Z), middle at the origin
def plank(rng, long, wide, thick, seg, twin=True, bow=0.006, ragged=0.004):
    """A sawn or cleft board with worn edges. `twin`: its lower half shows the upper one's picture, which saves the sheet."""
    s = Shape()
    h, w, c = thick / 2, wide / 2, min(thick, wide) * 0.18
    section = [(-w + c, h), (w - c, h), (w, h - c), (w, -h + c), (w - c, -h), (-w + c, -h), (-w, -h + c), (-w, h - c)]
    side, lift, lean = wave(rng, reach=bow * 0.7), wave(rng, reach=bow), wave(rng, reach=0.05)
    left, right = wave(rng, 6, ragged), wave(rng, 6, ragged)
    u0, v0 = rng.uniform(0, 1, 2)
    round_ = [0.0]
    for k in range(8):
        a, b = section[k], section[(k + 1) % 8]
        round_.append(round_[-1] + math.dist(a, b))
    half = round_[4]
    rings, uvs = [], []
    for i in range(seg + 1):
        t = i / seg
        x = (t - 0.5) * long
        turn = lean(t)
        ring = []
        for y, z in section:
            y += right(t) if y > 0 else left(t)
            y, z = y * math.cos(turn) - z * math.sin(turn), y * math.sin(turn) + z * math.cos(turn)
            ring.append((x, y + side(t), z + lift(t)))
        rings.append(ring)
        line = []
        for k in range(9):
            r = round_[k]
            if twin and r > half:
                r = 2 * half - r if k < 8 else 0.0
            line.append((u0 + r / WOOD_M, v0 + t * long / WOOD_M))
        uvs.append(line)
    s.rings(rings, uvs, "wood", True)
    for ring, flip in ((rings[0], False), (rings[-1], True)):
        s.cap(ring, [(0.5 + y / 0.5, 0.86 + z / 0.5) for _, y, z in ring], "end", flip)
    return s


def log(rng, long, radius, sides, seg, bump=0.05, taper=0.94, split=None, bark="bark"):
    """A round log, or a piece split from one: `split` = the arc in radians it keeps, with the cleft faces between its edges and the heart."""
    s = Shape()
    whole = split is None
    arc = 2 * math.pi if whole else split
    n = sides if whole else sides + 1
    angles = [arc * k / sides - (0 if whole else arc / 2) for k in range(n)]
    lumps = [wave(rng, 4, bump) for _ in range(3)]
    sx, sy = wave(rng, reach=radius * 0.14), wave(rng, reach=radius * 0.14)
    u0, v0 = rng.uniform(0, 1, 2)
    skew = rng.normal(0, 0.16, (2, 2))
    heart = (rng.uniform(-0.05, 0.12) * radius, rng.uniform(-0.1, 0.1) * radius)
    rings, uvs, hearts = [], [], []
    for i in range(seg + 1):
        t = i / seg
        size = radius * (1 + (taper - 1) * t)
        ring = []
        for a in angles:
            r = size * (1 + lumps[0](a / 6.3 + 0.2 * t) * (0.4 if whole else 1) + lumps[1](t + 0.13 * math.cos(a)) + 0.6 * lumps[2](0.5 + 0.4 * math.sin(a) + 0.3 * t))
            y, z = r * math.cos(a), r * math.sin(a)
            x = (t - 0.5) * long
            if i in (0, seg):
                x += (skew[0 if i == 0 else 1] @ (y, z)) * (1 if whole else 1.6)
            ring.append((x, y + sx(t), z + sy(t)))
        rings.append(ring)
        hearts.append((ring[0][0] if whole else (t - 0.5) * long, heart[0] + sx(t) + rng.normal(0, 0.03 * radius), heart[1] + sy(t) + rng.normal(0, 0.03 * radius)))
        line = []
        for k in range(n + (1 if whole else 0)):
            r = radius * arc * k / sides
            if whole:
                r = min(r, radius * arc - r)         # the bark mirrored round the log: no seam, half the sheet
            line.append((u0 + r / BARK_M, v0 + t * long / BARK_M))
        uvs.append(line)
    s.rings(rings, uvs, bark, whole)
    if not whole:
        w0 = rng.uniform(0, 1, 2)
        for edge, way in ((0, 1), (-1, 0)):
            face = [[h, ring[edge]] if way else [ring[edge], h] for h, ring in zip(hearts, rings)]
            side = [[(w0[0], w0[1] + long * i / seg / WOOD_M), (w0[0] + radius / WOOD_M, w0[1] + long * i / seg / WOOD_M)] for i in range(seg + 1)]
            if not way:
                side = [[b, a] for a, b in side]
            s.rings(face, side, "wood", False)
    for i, flip in ((0, True), (seg, False)):
        ring = rings[i] if whole else rings[i] + [hearts[i]]
        at = [(0.5 + (p[1] - sx(i / seg)) / (radius * 2.35) + 0.0, 0.5 + (p[2] - sy(i / seg)) / (radius * 2.35)) for p in ring]
        s.cap(ring, at, "end", flip)
    return s


def sack(rng, tall, wide, full, around=30, up=24):
    """A full sack tied at the neck: a heavy belly, creases that run down from the string, a ruffle above it."""
    s = Shape()
    neck = 0.8
    line = np.interp
    at = [0.0, 0.03, 0.1, 0.25, 0.42, 0.58, 0.7, 0.77, neck, 0.84, 0.92, 1.0]
    wide_at = [0.72, 0.9, 1.0, 1.04, 0.98 * full, 0.8 * full, 0.5, 0.27, 0.2, 0.25, 0.4, 0.5]
    ups = np.concatenate([np.linspace(0, 0.1, 5)[:-1], np.linspace(0.1, 0.62, up - 13), np.linspace(0.62, 1.0, 10)[1:]])
    creases = [(a + rng.normal(0, 0.1), rng.uniform(0.09, 0.17), rng.uniform(0.2, 0.62), rng.uniform(0.6, 1.3)) for a in np.linspace(0, 2 * math.pi, 12)[:-1]]
    sags = [(rng.uniform(0, 7), rng.uniform(0.5, 1.1), rng.uniform(0.07, 0.42), rng.uniform(0.02, 0.05), rng.uniform(0.5, 1.2)) for _ in range(9)]
    lean, turn = wave(rng, reach=0.05), wave(rng, 3, 0.05)
    waves = [wave(rng, 4, 0.05) for _ in range(2)]
    ripple = [wave(rng, 7, 0.55), wave(rng, 7, 0.35)]
    apart = lambda a, b: math.atan2(math.sin(a - b), math.cos(a - b))
    rings, uvs = [], []
    for t in ups:
        ring = []
        r0 = float(line(t, at, wide_at)) * wide
        for k in range(around):
            a = 2 * math.pi * k / around
            r = 1 + waves[0](a / 6.2832) * 0.8 + waves[1](0.5 + 0.4 * math.sin(a + 3 * t))
            for where, broad, low, deep in creases:
                near = math.exp(-(apart(a, where + turn(t)) / broad) ** 2)
                down = max(0.0, (min(t, neck) - low) / (neck - low))
                r -= near * deep * (0.16 * down ** 1.6 + (0.2 if t > neck else 0.0))
            for where, broad, high, thick, deep in sags:
                r += 0.035 * deep * math.exp(-(apart(a, where) / broad) ** 2) * math.sin((t - high) / thick) * math.exp(-((t - high) / (2.2 * thick)) ** 2)
            if t > neck:
                r *= 1 + (t - neck) / (1 - neck) * ripple[0](a / 6.2832)
            x, y = r0 * r * math.cos(a), 0.78 * r0 * r * math.sin(a)
            z = tall * t if t <= neck else tall * (neck + (t - neck) * (0.62 + 0.5 * ripple[1](a / 6.2832)))
            z = max(0.0, z - 0.1 * wide * (1 - abs(math.cos(a))) * max(0.0, t - 0.2))
            ring.append((x + lean(min(t, neck)) * t * 1.6, y + turn(t) * wide * t, z))
        rings.append(ring)
        uvs.append([(2 * math.pi * wide * k / around / SACK_M, tall * 1.1 * t / SACK_M) for k in range(around + 1)])
    s.rings(rings, uvs, "sack", True)
    s.cap(rings[0], [(p[0] / SACK_M, p[1] / SACK_M) for p in rings[0]], "sack", True)
    mouth = [tuple(np.mean(rings[-4], 0) * (0.6, 0.6, 1.0) + np.mean(rings[-4], 0) * (0.4, 0.4, 0.0) + (np.array(q) - np.mean(rings[-4], 0)) * 0.3) for q in rings[-4]]
    s.rings([rings[-1], mouth], [[(0.1 * k, 0.4 * i) for k in range(around + 1)] for i in (0, 1)], "sack", True)
    knot = np.mean(rings[int(np.argmin(np.abs(ups - neck)))], 0)
    r = 0.2 * wide * 1.12
    cord = []
    for i in range(13):
        a = 2 * math.pi * i / 12
        middle = knot + (r * math.cos(a), 0.86 * r * math.sin(a), 0.01 * math.sin(a * 2))
        out = np.array([math.cos(a), math.sin(a), 0.0])
        cord.append([tuple(middle + 0.011 * (math.cos(b) * out + math.sin(b) * np.array([0, 0, 1.0]))) for b in (0.8, 2.4, 3.9, 5.5)])
    s.rings(cord, [[(0.05 * k, 0.06 * i) for k in range(5)] for i in range(13)], "sack", True)
    return s


def canvas(rng, long=2.6, wide=2.4, seg=(16, 14)):
    """A flat cloth for props.py to hang: worn edges, a seam's width of slack nowhere yet."""
    s = Shape()
    edge = [wave(rng, 7, 0.03) for _ in range(4)]
    rings, uvs = [], []
    for i in range(seg[0] + 1):
        ring = []
        for k in range(seg[1] + 1):
            x, y = (i / seg[0] - 0.5) * long, (k / seg[1] - 0.5) * wide
            if i in (0, seg[0]):
                x += edge[i > 0](k / seg[1])
            if k in (0, seg[1]):
                y += edge[2 + (k > 0)](i / seg[0])
            ring.append((x, y, 0.0))
        rings.append(ring)
        uvs.append([(q[1] / SACK_M / 1.4, q[0] / SACK_M / 1.4) for q in ring])
    s.rings(rings, uvs, "sack", False)
    return s


def mound(around=20, up=5):
    """Half a ball of matted straw, radius 1, seen from above on its picture."""
    s = Shape()
    rings = [[(math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b)) for a in np.linspace(0, 2 * math.pi, around + 1)[:-1]]
             for b in np.linspace(0, 0.5 * math.pi, up + 1)[:-1]]
    flat = lambda q, r: (0.5 + 0.5 * r * q[0] / math.hypot(q[0], q[1]), 0.5 + 0.5 * r * q[1] / math.hypot(q[0], q[1]))
    uvs = [[flat(q, 1 - 0.8 * i / up) for q in ring + ring[:1]] for i, ring in enumerate(rings)]
    s.rings(rings, uvs, "hay", True)
    s.cap(rings[-1], uvs[-1][:-1], "hay")
    return s


def stone(rng, size, seg=3):
    """A roughly dressed stone, `size` along X, Y and Z (up), middle at the origin: worn round, dented, no two sides alike."""
    s = Shape()
    size = np.asarray(size, float) / 2
    waves = [(rng.normal(0, 7, 3), rng.uniform(0, 7), rng.uniform(0.3, 1)) for _ in range(9)]
    skew = rng.normal(0, 0.06, (3, 3))
    t = np.linspace(-1, 1, seg + 1)
    for axis in range(3):
        for side in (-1, 1):
            a, b = [k for k in range(3) if k != axis]
            rings, uvs = [], []
            start = rng.uniform(0, 1, 2)
            for u in t:
                ring = []
                for v in t:
                    p = np.zeros(3)
                    p[axis], p[a], p[b] = side, u, v
                    p = p / np.sum(np.abs(p) ** 7) ** (1 / 7) * 1.02
                    q = (p + skew @ p * 0.5) * size
                    q = q * (1 + 0.035 * sum(w * math.sin(float(f @ q) * 2 + o) for f, o, w in waves))
                    ring.append(tuple(q))
                rings.append(ring)
                uvs.append([(start[0] + v * size[b] / STONE_M, start[1] + u * size[a] / STONE_M) for v in t])
            s.rings(rings, uvs, "stone", False)
    return s


def flat(long, wide, skin):
    """One face, all of the skin's picture on it."""
    s = Shape()
    s.rings([[(x * long / 2, y * wide / 2, 0.0) for y in (-1, 1)] for x in (-1, 1)], [[(k, i) for k in (0.0, 1.0)] for i in (0.0, 1.0)], skin, False)
    return s


# ---------------------------------------------------------------- pictures
def written(path, colour, height, relief, rough, ao):
    """Colour (linear), relief and AO/roughness/metal as the three pictures `skin` reads."""
    gy, gx = np.gradient(height * relief)
    normal = np.stack([-gx, gy, np.ones_like(gx)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    arm = np.stack([ao, np.full_like(ao, rough), np.zeros_like(ao)], -1)
    os.makedirs(path, exist_ok=True)
    for name, a in (("diff", np.clip(colour, 0, 1) ** (1 / 2.2)), ("nor", normal * 0.5 + 0.5), ("arm", arm)):
        Image.fromarray((np.clip(a, 0, 1) * 255).astype("u1")[::-1]).save(os.path.join(path, name + ".png"))


def straw(path, rng, size=1024):
    """`path`/stalks: twelve stalks side by side, their joints across them. `path`/hay: hundreds lying over each other, old and rained on."""
    y, x = np.mgrid[0:size, 0:size].astype("f4") / size
    k = np.floor(x * 12).astype(int)
    inside = x * 12 - k
    own = rng.uniform(0.75, 1.2, 12)[k]
    round_ = np.sqrt(np.clip(1 - (2 * inside - 1) ** 2, 0, 1))
    fibre = np.repeat(rng.normal(0, 0.05, size)[None], size, 0)
    joint = sum(np.exp(-((y - rng.uniform(0, 1, 12)[k]) / 0.012) ** 2) for _ in range(2))
    tone = 0.36 * own * (0.45 + 0.55 * round_) * (1 + fibre) * (1 - 0.4 * joint) * (0.85 + 0.3 * np.sin(3 * y + k))
    written(os.path.join(path, "stalks"), np.stack([tone * 1.04, tone * 0.9, tone * 0.62], -1), round_, 40, 0.75, np.ones_like(tone))
    level, colour = np.zeros((size, size), "f4"), np.full((size, size, 3), 0.02, "f4")
    for n in range(3600):
        a, long, half = rng.uniform(0, math.pi), rng.uniform(0.12, 0.34) * size, rng.uniform(1.6, 3.4)
        cx, cy = rng.uniform(0, size, 2)
        dx, dy = math.cos(a), math.sin(a)
        steps = int(long)
        t = np.linspace(-long / 2, long / 2, steps)
        bend = rng.normal(0, 0.05) * (t / long * 2) ** 2 * long
        tint = np.array([1.04, 0.88, 0.6]) * rng.uniform(0.1, 0.34) * (1.0 if n > 900 else 0.5)
        for w in np.arange(-half, half + 0.5, 0.7):
            px = np.round(cx + t * dx - (w + bend) * dy).astype(int) % size
            py = np.round(cy + t * dy + (w + bend) * dx).astype(int) % size
            lift = math.sqrt(max(0.0, 1 - (w / (half + 0.4)) ** 2))
            level[py, px] = n / 3600 * 5 + lift
            colour[py, px] = tint * (0.4 + 0.6 * lift)
    soft = np.asarray(Image.fromarray(level).resize((size // 16, size // 16), Image.BOX).resize((size, size), Image.BICUBIC))
    written(os.path.join(path, "hay"), colour, level, 1.6, 0.85, np.clip(1 + (level - soft - 0.3) * 0.5, 0.25, 1))


def end_grain(path, rng, size=1024):
    """The cut end of a log: rings, cracks from the heart, the saw's marks; weathered grey-brown."""
    y, x = (np.mgrid[0:size, 0:size].astype("f4") / size - 0.5) * 2.35
    angle, r = np.arctan2(y, x), np.hypot(x, y)
    wobble = sum(rng.normal(0, 0.018 / k) * np.sin(k * angle + rng.uniform(0, 7)) for k in range(1, 7))
    d = r * (1 + wobble * 2.2) + 0.01 * np.sin(7 * x + 3 * y)
    years = np.cumsum(rng.uniform(0.5, 1.6, 60))
    years = years / years[-1] * 1.4
    at = np.interp(d, years, np.arange(60))
    ring = np.abs((at % 1.0) - 0.15)
    late = np.clip(1 - ring / 0.22, 0, 1)
    height = 0.55 - 0.16 * late
    crack = np.zeros_like(r)
    for _ in range(9):
        a, reach, start = rng.uniform(-math.pi, math.pi), rng.uniform(0.35, 1.1), rng.uniform(0, 0.25)
        off = np.angle(np.exp(1j * (angle - a - 0.07 * np.sin(9 * r + a)))) * r
        wide = 0.012 * np.clip((reach - r) / reach, 0, 1) * np.clip((r - start) / 0.1, 0, 1) + 1e-5
        crack = np.maximum(crack, np.clip(1.4 - np.abs(off) / wide, 0, 1) * (r < reach) * (r > start))
    fine = np.asarray(Image.fromarray(rng.integers(0, 255, (size, size), dtype="u1")).resize((size, size)), "f4") / 255
    saw = np.sin((x * 0.8 + y * 0.6) * 95 + 3 * np.sin(4 * y)) * 0.03
    blot = np.asarray(Image.fromarray(rng.integers(60, 200, (12, 12), dtype="u1")).resize((size, size), Image.BICUBIC), "f4") / 255 - 0.5
    height = height + saw + 0.05 * (fine - 0.5) - 0.5 * crack
    tone = 0.21 * (1 - 0.32 * late) * (1 + 0.5 * blot) * (1 + 0.16 * (fine - 0.5)) * (1 - 0.8 * crack) * (1 - 0.35 * np.clip((r - 0.9) / 0.2, 0, 1)) + saw * 0.25
    colour = np.stack([tone * 1.05, tone * 0.93, tone * 0.76], -1)
    written(path, colour, height, 9, 0.9, 1 - 0.75 * crack - 0.12 * late)


def packed(source):
    """Folder of a model's pictures; where its scan has a picture of the roughness only, one of AO, roughness and metal is made from it."""
    home = os.path.join(CACHE, "models", source, "textures")
    names = os.listdir(home)
    if any("_arm_" in f for f in names):
        return home
    own = os.path.join(WORK, source)
    os.makedirs(own, exist_ok=True)
    for f in names:
        picture = Image.open(os.path.join(home, f))
        if "_rough_" in f:
            rough = np.asarray(picture.convert("L"))
            Image.fromarray(np.stack([np.full_like(rough, 255), rough, np.zeros_like(rough)], -1)).save(os.path.join(own, "arm.png"))
        else:
            picture.convert("RGB").save(os.path.join(own, ("diff" if "_diff_" in f else "nor") + ".png"))
    return own


def skin(name, home, tone=1.0, keep=1.0, clay=None):
    """A surface that can show its colour, its AO/roughness/metal or its relief to the bake (see `show`)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    new = tree.nodes.new
    place = new("ShaderNodeUVMap")
    place.uv_map = "src"
    pictures = {}
    for what in ("diff", "nor", "arm"):
        node = pictures[what] = new("ShaderNodeTexImage")
        found = [f for f in os.listdir(home) if re.search(r"(^|_)%s[_.]" % what, f)]
        node.image = bpy.data.images.load(os.path.join(home, found[0]), check_existing=True)
        node.image.colorspace_settings.name = "sRGB" if what == "diff" else "Non-Color"
        tree.links.new(place.outputs[0], node.inputs[0])
    grade = new("ShaderNodeHueSaturation")
    grade.inputs["Saturation"].default_value = keep
    grade.inputs["Value"].default_value = tone
    tree.links.new(pictures["diff"].outputs[0], grade.inputs["Color"])
    colour = grade.outputs[0]
    if clay:
        tint = new("ShaderNodeVectorMath")
        tint.operation = "MULTIPLY"
        tint.inputs[1].default_value = [c / clay[0] for c in clay]
        tree.links.new(colour, tint.inputs[0])
        colour = tint.outputs[0]
    glow = {}
    for what, socket in (("albedo", colour), ("arm", pictures["arm"].outputs[0])):
        glow[what] = new("ShaderNodeEmission")
        glow[what].name = what
        tree.links.new(socket, glow[what].inputs[0])
    relief = new("ShaderNodeNormalMap")
    relief.uv_map = "src"
    tree.links.new(pictures["nor"].outputs[0], relief.inputs["Color"])
    body = new("ShaderNodeBsdfDiffuse")
    body.name = "normal"
    tree.links.new(relief.outputs[0], body.inputs["Normal"])
    new("ShaderNodeOutputMaterial").name = "out"
    target = new("ShaderNodeTexImage")
    target.name = "target"
    return mat


def show(what, image):
    for mat in bpy.data.materials:
        if mat.node_tree and "target" in mat.node_tree.nodes:
            tree = mat.node_tree
            tree.links.new(tree.nodes[what].outputs[0], tree.nodes["out"].inputs["Surface"])
            tree.nodes["target"].image = image
            tree.nodes.active = tree.nodes["target"]


# ---------------------------------------------------------------- scanned models
def seen(o, rays=60, hollow=0.12):
    """Drops the faces that only look into a closed hollow: a barrel's inside behind its lids. What lies snug under a hoop stays."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    rng = np.random.default_rng(1)
    ways = rng.normal(0, 1, (rays, 3))
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    ways = [Vector(w) for w in ways]
    hidden = []
    for f in bm.faces:
        at = f.calc_center_median()
        free, far = False, 0.0
        for w in ways:
            w = w if w.dot(f.normal) > 0 else -w
            if w.dot(f.normal) < 0.08:
                continue
            hit = tree.ray_cast(at + w * 0.0015, w)
            if hit[0] is None:
                free = True
                break
            far = max(far, hit[3])
        if not free and far > hollow:
            hidden.append(f)
    bmesh.ops.delete(bm, geom=hidden, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    return len(hidden)


def scanned(name):
    source, triangles, height, _, tone, keep = MODELS[name]
    home = os.path.join(CACHE, "models", source)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(home, source + ".gltf"))
    parts = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in parts if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.name = name
    o.data.materials.clear()
    o.data.materials.append(skin(name, packed(source), tone, keep, CLAY if name == "crock" else None))
    o.data.uv_layers[0].name = "src"
    for attribute in [a.name for a in o.data.color_attributes]:
        o.data.color_attributes.remove(o.data.color_attributes[attribute])
    gone = seen(o)
    weld(o, 2e-5)
    ratio = triangles / max(1, len(o.data.polygons))
    if ratio < 1:
        light = o.modifiers.new("light", "DECIMATE")
        light.ratio = ratio
        light.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="light")
    p = np.array([v.co for v in o.data.vertices])
    lo, hi = p.min(0), p.max(0)
    size = height / (hi[2] - lo[2]) if height else 1.0
    p = (p - ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2])) * size
    o.data.vertices.foreach_set("co", p.ravel())
    print("%s: %d faces unseen, %d triangles, %s m" % (name, gone, len(o.data.polygons), np.round((hi - lo) * size, 2)), flush=True)
    return o


def scan_of(source, name, tone, keep):
    """A scan with all its triangles, to be baked onto a plain shell."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(CACHE, "models", source, source + ".gltf"))
    parts = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
        o.data.materials.clear()
        o.data.uv_layers[0].name = "src"
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(parts) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.data.materials.append(skin(name + " scan", packed(source), tone, keep))
    return o, np.array([v.co for v in o.data.vertices])


def onto(scan, shape, name, size, reach, scale, gap=70, smooth=180):
    """Bakes a scan onto `shape`, whose places fill a picture of their own; from there it goes onto the sheet like any other surface."""
    own = os.path.join(WORK, name)
    os.makedirs(own, exist_ok=True)
    blank = bpy.data.materials.new("blank")
    blank.use_nodes = True
    shell = shape.make(name, {name: blank})
    target = blank.node_tree.nodes.new("ShaderNodeTexImage")
    three = shell.modifiers.new("three", "TRIANGULATE")
    bpy.context.view_layer.objects.active = shell
    bpy.ops.object.modifier_apply(modifier="three")
    shell.data.shade_smooth()
    bpy.ops.object.select_all(action="DESELECT")
    scan.select_set(True)
    shell.select_set(True)
    if smooth < 180:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth))
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 4
    tree = scan.data.materials[0].node_tree
    for what, file in (("albedo", "diff"), ("arm", "arm"), ("normal", "nor")):
        image = bpy.data.images.new(what, size, size, alpha=False)
        image.colorspace_settings.name = "sRGB" if what == "albedo" else "Non-Color"
        tree.links.new(tree.nodes[what].outputs[0], tree.nodes["out"].inputs["Surface"])
        target.image = image
        blank.node_tree.nodes.active = target
        bpy.context.view_layer.objects.active = shell
        bpy.ops.object.bake(type="NORMAL" if what == "normal" else "EMIT", use_selected_to_active=True, cage_extrusion=reach, max_ray_distance=reach * 2.5, margin=8)
        a = np.empty(size * size * 4, "f4")
        image.pixels.foreach_get(a)
        a = (np.clip(a.reshape(size, size, 4)[::-1, :, :3], 0, 1) * 255 + 0.5).astype("u1")
        if what == "arm":
            a[..., 0] = np.where(a[..., 1] == 0, gap, a[..., 0])           # nothing there: the dark between canes
        Image.fromarray(a).save(os.path.join(own, file + ".png"))
    bpy.data.objects.remove(scan)
    shell.data.materials.clear()
    bpy.data.materials.remove(blank)
    shell.data.materials.append(skin(name, own))
    at = np.array([v.co for v in shell.data.vertices])
    at[:, 2] -= at[:, 2].min()
    shell.data.vertices.foreach_set("co", (at * scale).ravel())
    print("%s: %d triangles, %s m" % (name, len(shell.data.polygons), np.round(np.ptp(at, axis=0) * scale, 2)), flush=True)
    return shell


def basket():
    """The wicker basket: an outer and an inner wall, a rim and a floor."""
    canes, p = scan_of(BASKET, "basket", 0.8, 0.8)
    low, high = p[:, 2].min(), p[:, 2].max()
    around, floors = 28, 5
    angles = np.linspace(0, 2 * math.pi, around, endpoint=False)
    outer = []            # the outline of the canes at each height, from a rounded box as wide as they are there
    for i in range(floors + 1):
        z = low + (high - low) * i / floors
        near = p[np.abs(p[:, 2] - z) < (high - low) * 0.12]
        wide = np.percentile(np.abs(near[:, :2]), 97, axis=0) + 0.001
        ring = []
        for a in angles:
            c, d = math.cos(a), math.sin(a)
            r = (abs(c / wide[0]) ** 7 + abs(d / wide[1]) ** 7) ** (-1 / 7)
            ring.append((r * c, r * d, z))
        outer.append(ring)
    thick = 0.011
    inner = [[(x * (1 - thick / math.hypot(x, y)), y * (1 - thick / math.hypot(x, y)), max(z, low + 0.008)) for x, y, z in ring] for ring in outer]
    s = Shape()
    way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.roll(np.array(outer[2]), -1, 0) - np.array(outer[2]), axis=1))])
    way = 0.01 + 0.98 * way / way[-1]
    lines = [[(w, 0.02 + 0.22 * i / floors) for w in way] for i in range(floors + 1)]
    s.rings(outer, lines, "basket", True)
    s.rings([outer[-1], inner[-1]], [[(w, 0.24 + 0.04 * i) for w in way] for i in (0, 1)], "basket", True)
    s.rings(inner[::-1], [[(u, 0.52 - v) for u, v in line] for line in lines[::-1]], "basket", True)
    far = max(abs(x) for x, _, _ in outer[0])
    s.cap(outer[0], [(0.25 + 0.22 * x / far, 0.78 + 0.22 * y / far) for x, y, _ in outer[0]], "basket", True)
    s.cap(inner[0], [(0.75 + 0.22 * x / far, 0.78 + 0.22 * y / far) for x, y, _ in inner[0]], "basket")
    return onto(canes, s, "basket", 1024, 0.012, 1.5)


def cask(around=22):
    """The barrel: one turned wall that steps out at the hoops, and two heads sunk behind its rims."""
    staves, p = scan_of(CASK, "barrel", 0.75, 0.45)
    low, high = p[:, 2].min(), p[:, 2].max()
    far = np.hypot(p[:, 0], p[:, 1])
    floors = np.linspace(low, high, 88)
    wide = np.array([np.percentile(far[np.abs(p[:, 2] - z) < 0.006], 96) if np.any(np.abs(p[:, 2] - z) < 0.006) else 0 for z in floors])
    wide = np.where(wide < 0.2, np.interp(floors, floors[wide >= 0.2], wide[wide >= 0.2]), wide)
    keep = [0, len(floors) - 1]
    while len(keep) < 20:            # the heights at which straight pieces between them miss the wall least
        miss = np.abs(np.interp(floors, floors[sorted(keep)], wide[sorted(keep)]) - wide)
        if miss.max() < 0.0022:
            break
        keep.append(int(miss.argmax()))
    keep.sort()
    solid = bmesh.new()
    solid.from_mesh(staves.data)
    tree = BVHTree.FromBMesh(solid)
    solid.free()
    s = Shape()
    circle = [2 * math.pi * k / around for k in range(around)]
    ring = lambda r, z: [(r * math.cos(a), r * math.sin(a), z) for a in circle]
    way = np.linspace(0.01, 0.99, around + 1)
    walls = [ring(wide[k] / math.cos(math.pi / around) ** 0.5, floors[k]) for k in keep]
    s.rings(walls, [[(w, 0.02 + 0.5 * k / 87) for w in way] for k in keep], "barrel", True)
    for end, middle in ((-1, 0.25), (1, 0.75)):
        z = low if end < 0 else high
        rim = wide[0 if end < 0 else -1] - 0.024
        head = tree.ray_cast(Vector((0.05, 0.03, z + 0.2 * end)), Vector((0, 0, -end)))[0].z
        flat = lambda r, h: [(middle + 0.22 * x / wide[0], 0.77 + 0.22 * y / wide[0]) for x, y, _ in ring(r, h)]
        a, b, c = ring(wide[0 if end < 0 else -1] / math.cos(math.pi / around) ** 0.5, z), ring(rim, z), ring(rim - 0.004, head)
        shut = lambda line: line + line[:1]
        s.rings([a, b, c], [shut(flat(wide[0], z)), shut(flat(rim, z)), shut(flat(rim - 0.02, head))], "barrel", True)
        s.cap(c, flat(rim - 0.02, head), "barrel", end < 0)
    return onto(staves, s, "barrel", 2048, 0.02, 0.9 / (high - low), smooth=50)


def forge(skins):
    """Every piece with a shape of its own -> [(object, its share of the sheet)]."""
    out = []

    def add(name, shape, share, seed=None):
        out.append((shape.make(name, skins), share))

    for k in range(6):
        rng = np.random.default_rng(100 + k)
        add("plank_%d" % k, plank(rng, 2.0, 0.2, 0.03, 6), 0.8)
    for k in range(4):
        rng = np.random.default_rng(120 + k)
        add("board_%d" % k, plank(rng, 0.9, 0.15, 0.024, 3), 0.9)
    for k in range(4):
        rng = np.random.default_rng(140 + k)
        add("post_%d" % k, plank(rng, 1.8, 0.1, 0.1, 5, bow=0.008, ragged=0.005), 0.8)
    for k in range(2):
        add("log_%d" % k, log(np.random.default_rng(160 + k), 2.2, 0.16, 12, 6, bump=0.05), 0.62)
    for k in range(2):
        add("pole_%d" % k, log(np.random.default_rng(170 + k), 1.5, 0.03, 6, 5, bump=0.09, taper=0.75), 0.9)
    add("block", log(np.random.default_rng(180), 0.5, 0.26, 16, 4, bump=0.07, taper=0.9), 0.8)
    for k, arc in enumerate((1.6, 1.45, 2.1, 1.75, 3.1, None)):
        size = (0.115, 0.125, 0.1, 0.11, 0.085, 0.062)[k]
        add("split_%d" % k, log(np.random.default_rng(190 + k), 0.5, size, 8 if arc is None else 4, 3, bump=0.09, split=arc), 1.0)
    for k, (tall, wide, full) in enumerate(((0.84, 0.25, 1.0), (0.72, 0.27, 0.92), (0.66, 0.23, 1.05))):
        add("sack_%d" % k, sack(np.random.default_rng(210 + k), tall, wide, full), 0.75)
    ring = Shape()
    ring.rings([[(0.5 * x, 0.02 * y, 0.002 * z) for y, z in ((-1, -1), (-1, 1), (1, 1), (1, -1))] for x in (-1, 1)],
               [[(0.1 + 0.08 * k, 0.1 + 1.0 / IRON_M * i * 0.4) for k in range(5)] for i in (0, 1)], "iron", True)
    out.append((ring.make("strap", skins), 0.8))
    head = Shape()
    dots = [[(r * math.cos(a), r * math.sin(a), z) for a in np.linspace(0, 2 * math.pi, 7)[:-1]] for r, z in ((0.011, 0.0), (0.007, 0.006))]
    head.rings(dots, [[(0.6 + 0.01 * k, 0.6 + 0.02 * i) for k in range(7)] for i in (0, 1)], "iron", True)
    head.cap(dots[1], [(0.62 + p[0], 0.62 + p[1]) for p in dots[1]], "iron")
    out.append((head.make("nail", skins), 0.8))
    for k, size in enumerate(((0.36, 0.24, 0.17), (0.3, 0.22, 0.16), (0.4, 0.25, 0.19), (0.27, 0.23, 0.18))):
        add("stone_%d" % k, stone(np.random.default_rng(240 + k), size), 0.5)
    add("canvas", canvas(np.random.default_rng(230)), 0.42)
    add("stalks", flat(0.5, 0.06, "stalks"), 1.6)
    add("mound", mound(), 0.36)
    return out


# ---------------------------------------------------------------- the sheet
def spread(o, share, number):
    """Second set of places, scaled so that every piece gets its share of the sheet for its size. Each piece and each surface of it lies apart:
    what still covers itself (the two faces of a board, the staves of a barrel) shows the same and stays together when all is packed."""
    mesh = o.data
    n = len(mesh.loops)
    uv = np.empty(n * 2, "f4")
    mesh.uv_layers["src"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    area = flat = 0.0
    skins = {}
    for f in mesh.polygons:
        at = uv[list(f.loop_indices)]
        a = 0.5 * abs(np.dot(at[:, 0], np.roll(at[:, 1], 1)) - np.dot(at[:, 1], np.roll(at[:, 0], 1)))
        one = skins.setdefault(f.material_index, [0.0, 0.0, []])
        one[0] += f.area
        one[1] += a
        one[2].extend(f.loop_indices)
    for k, (solid, flat, loops) in enumerate(skins.values()):
        uv[loops] = (uv[loops] - uv[loops].min(0)) * math.sqrt(solid / max(flat, 1e-9)) * share + (20.0 * number, 20.0 * k)
    layer = mesh.uv_layers.new(name="sheet")
    layer.data.foreach_set("uv", uv.ravel())


def join(pieces):
    ids = {}
    for number, (o, share) in enumerate(pieces):
        spread(o, share, number)
        mark = o.data.attributes.new("piece", "INT", "FACE")
        mark.data.foreach_set("value", [number] * len(o.data.polygons))
        ids[number] = o.name
        o.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    for o, _ in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0][0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    whole.data.uv_layers["sheet"].active = True
    whole.data.uv_layers["sheet"].active_render = True
    three = whole.modifiers.new("three", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier="three")
    whole.data.shade_smooth()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, merge_overlap=True, margin_method="FRACTION", margin=0.0012, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(whole.data.loops) * 2, "f4")
    whole.data.uv_layers["sheet"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    uv -= np.floor(uv.min(0) + 1e-4)
    if uv.min() < 0 or uv.max() > 1:
        raise RuntimeError("the pieces lie outside the sheet: %s %s" % (uv.min(0), uv.max(0)))
    whole.data.uv_layers["sheet"].data.foreach_set("uv", uv.ravel())
    return whole, ids


def bake(whole):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 6
    scene.render.bake.use_clear = True
    os.makedirs(SHEET, exist_ok=True)
    out = {}
    for what in ("albedo", "arm", "normal"):
        image = bpy.data.images.new(what, SIZE, SIZE, alpha=False, float_buffer=False)
        image.colorspace_settings.name = "sRGB" if what == "albedo" else "Non-Color"
        show(what, image)
        bpy.ops.object.bake(type="NORMAL" if what == "normal" else "EMIT")
        a = np.empty(SIZE * SIZE * 4, "f4")
        image.pixels.foreach_get(a)
        a = a.reshape(SIZE, SIZE, 4)[::-1, :, :3]
        out[what] = (np.clip(a, 0, 1) * 255 + 0.5).astype("u1")
        bpy.data.images.remove(image)
        print("baked", what, flush=True)
    iron = out["arm"][..., 2:3].astype("f4") / 255
    out["albedo"] = (out["albedo"] * (1 - 0.45 * iron)).astype("u1")          # the scans' hoops are bright: old, dark iron
    half = (SIZE // 2, SIZE // 2)
    Image.fromarray(out["albedo"]).save(os.path.join(SHEET, "albedo.webp"), quality=95, method=6)      # a png of it is over the 10 MB a file may have
    Image.fromarray(out["normal"]).save(os.path.join(SHEET, "normal.webp"), quality=97, method=6)
    for k, name in enumerate(("ao", "roughness", "metallic")):
        Image.fromarray(out["arm"][..., k]).resize(half, Image.BOX).save(os.path.join(SHEET, name + ".png"))


def keep(whole, ids):
    """The pieces as arrays: Y up, as Godot has it."""
    mesh = whole.data
    n = len(mesh.loops)
    uv = np.empty(n * 2, "f4")
    mesh.uv_layers["sheet"].data.foreach_get("uv", uv)
    at, vert = np.empty(len(mesh.vertices) * 3, "f4"), np.empty(n, "i4")
    mesh.vertices.foreach_get("co", at)
    mesh.loops.foreach_get("vertex_index", vert)
    piece = np.empty(len(mesh.polygons), "i4")
    mesh.attributes["piece"].data.foreach_get("value", piece)
    turn = lambda a: np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1)
    p = turn(at.reshape(-1, 3))[vert]
    q = rounded(p, vert)
    uv = uv.reshape(-1, 2)
    uv[:, 1] = 1 - uv[:, 1]
    owner = np.repeat(piece, 3)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    np.savez_compressed(OUT, **{"%s/%s" % (name, part): a[owner == k] for k, name in ids.items() for part, a in (("p", p), ("n", q), ("uv", uv))})
    print("%d pieces, %d triangles, %.0f%% of the sheet" % (len(ids), len(piece), 100 * fill(uv)), flush=True)


def rounded(p, vert, most=62.0):
    """Normals in which broad faces win over narrow ones: a board stays flat and only its worn edge looks round."""
    tri = p.reshape(-1, 3, 3).astype(float)
    face = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(face, axis=1)
    way = face / np.maximum(area, 1e-12)[:, None]
    around = {}
    for corner, v in enumerate(vert):
        around.setdefault(int(v), []).append(corner // 3)
    out, least = np.zeros_like(p, dtype=float), math.cos(math.radians(most))
    for corner, v in enumerate(vert):
        own = way[corner // 3]
        near = [f for f in around[int(v)] if way[f] @ own > least]
        out[corner] = face[near].sum(0)
    return (out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)).astype("f4")


def fill(uv):
    a = uv.reshape(-1, 3, 2)
    d, e = a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]
    return 0.5 * float(np.abs(d[:, 0] * e[:, 1] - d[:, 1] * e[:, 0]).sum())


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    end_grain(os.path.join(WORK, "end"), np.random.default_rng(7))
    straw(os.path.join(WORK, "straw"), np.random.default_rng(8))
    surfaces = os.path.join(CACHE, "surfaces")
    skins = {"wood": skin("wood", os.path.join(surfaces, "rough_wood"), 0.8, 0.8), "bark": skin("bark", os.path.join(surfaces, "pine_bark"), 0.62, 0.45),
             "sack": skin("sack", os.path.join(surfaces, "hessian_230"), 0.7, 0.6), "iron": skin("iron", os.path.join(surfaces, "rusty_metal_02"), 0.4, 0.5),
             "end": skin("end", os.path.join(WORK, "end")), "stalks": skin("stalks", os.path.join(WORK, "straw/stalks")),
             "hay": skin("hay", os.path.join(WORK, "straw/hay")), "stone": skin("stone", os.path.join(surfaces, "rock_boulder_dry"), 0.62, 0.35)}
    pieces = [(scanned(name), MODELS[name][3]) for name in MODELS] + [(cask(), 1.0), (basket(), 1.0)] + forge(skins)
    whole, ids = join(pieces)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "pieces.blend"))
    keep(whole, ids)
    if "--shapes" not in sys.argv:
        bake(whole)


if __name__ == "__main__":
    main()
