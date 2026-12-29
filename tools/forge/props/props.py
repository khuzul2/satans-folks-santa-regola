"""Puts the village's things together from the pieces (pieces.py) and writes each as a glb with one surface, `village_props`.
    python3 tools/forge/props/props.py [thing ...]        (numpy, scipy)
COLOR.r is the tone of each piece (0.5 = as its picture is), darker where a thing shades itself; material mat_village_props (tone_from_color).
Metres, Y up, foot of the thing at the origin, as the kit's things and tools/world/make_dressing_props.gd have it, whose places they take."""
import json
import math
import os
import re
import struct
import sys

import numpy as np
from scipy.spatial import cKDTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
PIECES = os.path.join(ROOT, "content_src/props/pieces.npz")
OUT = os.path.join(ROOT, "assets/forged/props/village")
LIKE = os.path.join(ROOT, "assets/forged/props/wattle_fence_a.glb.import")
MATERIAL = "res://assets/forged/materials/mat_village_props.tres"


def turn(x=0.0, y=0.0, z=0.0):
    """Degrees about X, then Z, then Y, as Godot's rotation_degrees."""
    a, b, c = (math.radians(v) for v in (x, y, z))
    rx = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    ry = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
    rz = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]])
    return ry @ rx @ rz


class Thing:
    """A thing in the making: pieces set at their places."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.parts = []
        self.more = {}                                  # surfaces of another material: its name -> triangles (garden.py)

    def put(self, name, at=(0, 0, 0), basis=None, tone=0.5, size=(1, 1, 1)):
        """A piece, first sized along its own axes, then turned, then moved."""
        p, n, uv = PIECE[name]
        basis = np.eye(3) if basis is None else np.asarray(basis, float)
        size = np.asarray(size, float) * np.ones(3)
        q = (p * size) @ basis.T + np.asarray(at, float)
        m = (n / size) @ basis.T
        m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)
        if np.linalg.det(basis) * np.prod(np.sign(size)) < 0:
            q, m, uv = (a.reshape(-1, 3, a.shape[1])[:, ::-1].reshape(-1, a.shape[1]) for a in (q, m, uv))
        self.parts.append((q, m, uv, np.full(len(q), tone)))

    def tone(self, middle=0.5, spread=0.09):
        return float(np.clip(self.rng.normal(middle, spread), 0.2, 0.85))

    def bar(self, middle, basis, size, tone=None, kind=None):
        """One board, post or pole of `size` (along the basis' x, y, z); its longest side follows the grain."""
        size = np.asarray(size, float)
        order = np.argsort(-size)
        long, wide, thick = size[order]
        kind = kind or ("post" if wide < 1.6 * thick else ("plank" if long > 1.1 else "board"))
        name = "%s_%d" % (kind, self.rng.integers(COUNT[kind]))
        own = np.ptp(PIECE[name][0], axis=0)            # x along the grain, y thick, z wide
        nominal = {"plank": (2.0, 0.03, 0.2), "board": (0.9, 0.024, 0.15), "post": (1.8, 0.1, 0.1)}[kind]
        axes = np.asarray(basis, float)[:, order]       # columns: grain, width, thickness
        flip = self.rng.choice([-1.0, 1.0], 2)
        grain, broad = axes[:, 0] * flip[0], axes[:, 1] * flip[1]
        up = np.cross(broad, grain)
        self.put(name, middle, np.stack([grain, up, broad], 1), self.tone() if tone is None else tone,
                 (long / nominal[0], thick / nominal[1], wide / nominal[2]))
        return own

    def box(self, middle, size, rot=(0, 0, 0), tone=None, across=0.17, nails=False):
        """A box as make_dressing_props.gd draws it, made of single boards where it is broad: side by side, no two alike."""
        size, basis = np.asarray(size, float), turn(*rot)
        order = np.argsort(-size)
        long, wide, thick = size[order]
        if wide < 1.6 * thick or wide < across * 1.35:
            self.bar(middle, basis, size, tone)
            return
        count = max(2, round(wide / across))
        cuts = np.cumsum(self.rng.uniform(0.8, 1.2, count))
        cuts = np.concatenate([[0], cuts / cuts[-1]]) * wide - wide / 2
        for a, b in zip(cuts[:-1], cuts[1:]):
            one = size.copy()
            one[order[1]] = b - a - self.rng.uniform(0.004, 0.012)
            one[order[0]] = long * self.rng.uniform(0.975, 1.0)
            at = np.zeros(3)
            at[order[1]] = (a + b) / 2
            at[order[0]] = self.rng.uniform(-0.5, 0.5) * (long - one[order[0]])
            at[order[2]] = self.rng.normal(0, 0.0025)
            lean = np.zeros(3)
            lean[order[2]] = self.rng.normal(0, 0.25)
            self.bar(np.asarray(middle, float) + basis @ at, basis @ turn(*lean), one, tone)
            if nails:
                for end in (-1, 1):
                    spot = at.copy()
                    spot[order[0]] += end * (one[order[0]] / 2 - 0.03)
                    spot[order[2]] += thick / 2
                    up = np.zeros(3)
                    up[order[2]] = 1
                    self.nail(np.asarray(middle, float) + basis @ spot, basis @ up)

    def drape(self, name, hang, tone):
        """A cloth both of whose faces are seen: `hang` puts (n, 2) places on it, -1..1 along and across, into the room; `tone` alike."""
        p, _, uv = PIECE[name]
        flat = p[:, [0, 2]] / (np.ptp(p[:, [0, 2]], axis=0) / 2)
        q, e = hang(flat), 0.02
        up = np.cross(hang(flat + (0, e)) - hang(flat - (0, e)), hang(flat + (e, 0)) - hang(flat - (e, 0)))
        up /= np.maximum(np.linalg.norm(up, axis=1, keepdims=True), 1e-9)
        tri = q.reshape(-1, 3, 3)
        front = np.einsum("ij,ij->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), up.reshape(-1, 3, 3).mean(1)) > 0
        for face in (1, -1):
            order = np.arange(len(q)).reshape(-1, 3)
            order = np.where((front if face == 1 else ~front)[:, None], order, order[:, ::-1]).ravel()
            self.parts.append((q[order] + up[order] * 0.002 * face, up[order] * face, uv[order], tone(flat)[order]))

    def stalk(self, at, way, up, long, tone=None, wide=0.003, bend=0.0):
        """One stalk of straw: a strip from the picture of twelve, its middle at `at`, its face towards `up`."""
        p, _, uv = PIECE["stalks"]
        place, *_ = np.linalg.lstsq(np.c_[p[:, 0] / 0.5 + 0.5, p[:, 2] / 0.06 + 0.5, np.ones(len(p))], uv, rcond=None)
        way = np.asarray(way, float) / np.linalg.norm(way)
        side = np.cross(way, up)
        side /= max(np.linalg.norm(side), 1e-9)
        up = np.cross(side, way)
        k, cut = self.rng.integers(12), self.rng.uniform(0, 0.4)
        rows = [(at + way * long * t + up * bend * long * (0.25 - t * t) * 4, t) for t in ((-0.5, 0.0, 0.5) if bend else (-0.5, 0.5))]
        corner = lambda i, s: rows[i][0] + side * wide * s
        spot = lambda i, s: np.array([cut + (rows[i][1] + 0.5) * 0.6, (k + 0.5 + 0.42 * s) / 12, 1]) @ place
        q, m = [], []
        for i in range(len(rows) - 1):
            for a, b in ((i, -1), (i, 1), (i + 1, 1), (i, -1), (i + 1, 1), (i + 1, -1)):
                q.append(corner(a, b))
                m.append(spot(a, b))
        q = np.array(q)
        if np.cross(q[1] - q[0], q[2] - q[0]) @ up < 0:
            q, m = q.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3), np.array(m).reshape(-1, 3, 2)[:, ::-1].reshape(-1, 2)
        self.parts.append((q, np.tile(up, (len(q), 1)), np.array(m), np.full(len(q), self.tone(0.55, 0.14) if tone is None else tone)))

    def nail(self, at, way):
        way = np.asarray(way, float) / np.linalg.norm(way)
        side = np.cross(way, (0.3, 0.5, 0.81))
        side /= np.linalg.norm(side)
        self.put("nail", at, np.stack([side, way, np.cross(side, way)], 1), 0.4)

    def join(self):
        """One surface: corners that agree are shared, and each darkens by what stands close around it."""
        p, n, uv, tone = (np.concatenate([part[k] for part in self.parts]) for k in range(4))
        return p, n, uv, np.clip(tone * shade(p, n), 0.02, 1.0)


def shade(p, n, reach=0.13, rays=20):
    """How open each corner is to the air around the thing: rays against its triangles' middles, coarse but smooth."""
    tri = p.reshape(-1, 3, 3)
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    rng = np.random.default_rng(3)
    flat = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2
    count = np.maximum(1, np.round(flat / 0.0009)).astype(int)
    pick = np.repeat(np.arange(len(tri)), count)
    r1, r2 = np.sqrt(rng.random(len(pick))), rng.random(len(pick))
    cloud = a[pick] * (1 - r1)[:, None] + b[pick] * (r1 * (1 - r2))[:, None] + c[pick] * (r1 * r2)[:, None]
    weight = (flat / count)[pick]
    tree = cKDTree(cloud)
    keys, back = np.unique(np.round(np.concatenate([p, n * 0.5], 1), 3), axis=0, return_inverse=True)
    at, way = keys[:, :3], keys[:, 3:] * 2
    out = np.ones(len(keys))
    for k, near in enumerate(tree.query_ball_point(at + way * 0.006, reach)):
        if not near:
            continue
        d = cloud[near] - at[k]
        far = np.linalg.norm(d, axis=1)
        over = d @ way[k] / np.maximum(far, 1e-6)
        blocked = np.sum(weight[near] * np.clip(over, 0, 1) / np.maximum(far, 0.015) ** 2 * (1 - far / (reach * 1.05)) * (over > 0.12))
        out[k] = 1 / (1 + 0.42 * blocked)
    return np.clip(out[back.ravel()], 0.16, 1.0)


# ---------------------------------------------------------------- the things
def scan(name, tone=0.5, size=1.0, yaw=0.0):
    def make(t):
        t.put(name, (0, 0, 0), turn(0, yaw, 0), tone, (size,) * 3)
    return make


def heap(t, name, middle, reach, high, count, size=1.0):
    """A heap of small round things within an oval, as they come to lie: each on what is already there."""
    lying = []
    r = np.ptp(PIECE[name][0], axis=0).min() / 2 * size
    for _ in range(count):
        best = None
        for _ in range(14):
            a, d = t.rng.uniform(0, 2 * math.pi), math.sqrt(t.rng.random())
            x, z = middle[0] + reach[0] * d * math.cos(a), middle[2] + reach[1] * d * math.sin(a)
            y = middle[1] + r * 0.6 + high * (1 - d * d) * 0.35
            for q in lying:
                gap = math.hypot(x - q[0], z - q[2])
                if gap < 1.85 * r:
                    y = max(y, q[1] + math.sqrt((1.85 * r) ** 2 - gap * gap))
            if best is None or y < best[1]:
                best = (x, y, z)
        lying.append(best)
        spin = t.rng.normal(0, 1, (3, 3))
        spin, _ = np.linalg.qr(spin)
        if np.linalg.det(spin) < 0:
            spin[:, 0] *= -1
        t.put(name, np.array(best) - spin @ (0, r, 0), spin, t.tone(0.5, 0.1), (size * t.rng.uniform(0.85, 1.1),) * 3)


def barrel_apples(t):
    t.put("barrel", (0, 0, 0), turn(0, 40, 0), 0.5)
    heap(t, "apple", (0, 0.875, 0), (0.24, 0.24), 0.07, 46)


def basket_of(what, count, size=1.0):
    def make(t):
        t.put("basket", (0, 0, 0), None, 0.5, (1.12, 1.25, 0.95))
        heap(t, what, (0, 0.13, 0), (0.2, 0.13), 0.05, count, size)
    return make


def crate(t):
    """The kit's chest of boards, 0.84 x 0.93 x 0.9."""
    w, h, d = 0.84, 0.9, 0.9
    for x in (-1, 1):
        for z in (-1, 1):
            t.bar((x * (w / 2 - 0.05), h / 2 - 0.02, z * (d / 2 - 0.05)), np.eye(3), (0.06, h - 0.02, 0.06))
    for z in (-1, 1):
        t.box((0, h / 2 - 0.01, z * (d / 2 - 0.012)), (w, h - 0.06, 0.024), (0, 90 - 90 * z, 0), across=0.19, nails=True)
    for x in (-1, 1):
        t.box((x * (w / 2 - 0.012), h / 2 - 0.01, 0), (d - 0.05, h - 0.06, 0.024), (0, 90 * x, 0), across=0.17, nails=True)
    t.box((0, h - 0.012, 0), (w + 0.03, 0.026, d + 0.03), across=0.16, nails=True)
    for x in (-0.24, 0.25):
        t.bar((x, h + 0.012, 0), np.eye(3), (0.08, 0.022, d - 0.02))


def slatted(fill=None, count=0):
    """A field crate, 0.71 x 0.25 x 0.41."""
    def make(t):
        w, h, d = 0.7, 0.24, 0.41
        for x in (-1, 1):
            t.box((x * (w / 2 - 0.012), h / 2, 0), (d - 0.03, h, 0.022), (0, 90 * x, 0), across=0.12, nails=True)
            for z in (-1, 1):
                t.bar((x * (w / 2 - 0.045), h / 2, z * (d / 2 - 0.035)), np.eye(3), (0.035, h, 0.035))
        for z in (-1, 1):
            for k in range(3):
                t.box((0, 0.045 + 0.077 * k, z * (d / 2 - 0.008)), (w, 0.062, 0.014), (t.rng.normal(0, 0.6), 90 - 90 * z, t.rng.normal(0, 0.5)), nails=k != 1)
        t.box((0, 0.012, 0), (w - 0.03, 0.014, d - 0.03), across=0.1)
        if fill:
            heap(t, fill, (0, 0.13, 0), (0.29, 0.15), 0.05, count)
    return make


def firewood(t, across, high, long, radius, middle=(0, 0, 0), stakes=True):
    """Split wood stacked between two stakes: laid from below, each piece where it comes to lie lowest."""
    lying = []            # x, y, r of what lies there
    top = 0.0
    tries = 0
    while tries < 900:
        tries += 1
        k = int(t.rng.integers(COUNT["split"]))
        r = radius * t.rng.uniform(0.82, 1.18)
        best = None
        for x in np.linspace(-across / 2 + r, across / 2 - r, 26) + t.rng.uniform(-0.02, 0.02):
            x = min(max(x, -across / 2 + r), across / 2 - r)
            y = r
            for q in lying:
                gap = abs(x - q[0])
                if gap < r + q[2]:
                    y = max(y, q[1] + math.sqrt((r + q[2]) ** 2 - gap * gap))
            if best is None or y < best[1]:
                best = (x, y)
        if best[1] + r > high:
            break
        lying.append((best[0], best[1], r))
        top = max(top, best[1] + r)
        own = PIECE["split_%d" % k][0]
        full = np.abs(own[:, 1:]).max()
        heart = own[:, 1:].mean(0)
        fit = r / (0.5 * full + 0.5 * np.ptp(own[:, 1:], axis=0).mean() / 2) * 1.3
        roll = turn(t.rng.uniform(0, 360))
        basis = turn(0, 90 + t.rng.normal(0, 1.2), t.rng.normal(0, 0.8)) @ roll
        length = long / 0.5 * t.rng.uniform(0.92, 1.05)
        at = np.array([best[0], best[1], t.rng.normal(0, 0.02)]) - basis @ np.array([0, heart[0] * fit, heart[1] * fit]) + middle
        t.put("split_%d" % k, at, basis, t.tone(0.52, 0.12), (length, fit, fit))
    if stakes:
        for x in (-1, 1):
            t.put("pole_%d" % (x > 0), (middle[0] + x * (across / 2 + 0.035), middle[1] + (top + 0.14) / 2, middle[2]), turn(0, 0, 90) @ turn(t.rng.uniform(0, 360)), 0.45,
                  ((top + 0.14) / 1.5, 1.15, 1.15))
    return top


def stack(across, high, long, radius):
    def make(t):
        firewood(t, across, high, long, radius, (0, 0, long / 2))
    return make


def log_pile(t):
    """Ten round logs reaching from the origin to -Z, 1.4 m broad: each lies in the dip between two below."""
    rows, r = (4, 3, 2, 1), 0.17
    below = []
    k = 0
    for row, count in enumerate(rows):
        now = []
        for c in range(count):
            rr = r * t.rng.uniform(0.86, 1.06)
            if row == 0:
                x, y = (c - 1.5) * 0.35 + t.rng.normal(0, 0.008), rr
            else:
                a, b = below[c], below[c + 1]
                gap = math.dist(a[:2], b[:2])
                ra, rb = a[2] + rr, b[2] + rr
                along = (gap * gap + ra * ra - rb * rb) / (2 * gap)
                up = math.sqrt(max(0.001, ra * ra - along * along))
                ux, uy = (b[0] - a[0]) / gap, (b[1] - a[1]) / gap
                x, y = a[0] + ux * along - uy * up, a[1] + uy * along + ux * up
            now.append((x, y, rr))
            t.put("log_%d" % (k % 2), (x, y, t.rng.normal(0, 0.06) - 1.1), turn(0, 90 + 180 * (k % 3 == 1), 0) @ turn(t.rng.uniform(0, 360)), t.tone(0.5, 0.08),
                  (t.rng.uniform(0.94, 1.04), rr / 0.16, rr / 0.16))
            k += 1
        below = now


def stump(high, wide, hew):
    def make(t):
        t.put("block", (0, high / 2 - 0.02, 0), turn(0, t.rng.uniform(0, 360), 90), 0.5, ((high + 0.04) / 0.5, wide / 0.26, wide / 0.26))
        if hew:
            basis = turn(0, 30, 90) @ turn(200)
            t.put("split_1", (0.42, 0.06, 0.12), turn(0, 60, 0) @ turn(40), 0.55)
            t.put("split_3", (-0.3, 0.05, 0.34), turn(0, 150, 0) @ turn(250), 0.5)
    return make


def woodshed(t):
    """A lean-to of boards over split wood, 2.9 x 1.4 m, 1.8 m high in front."""
    for x in (-1.25, 1.25):
        t.bar((x, 0.9, 0.5), np.eye(3), (0.1, 1.8, 0.1))
        t.bar((x, 0.7, -0.5), np.eye(3), (0.1, 1.4, 0.1))
        t.bar((x, 1.57, 0.0), turn(-17, 0, 0), (0.07, 0.07, 1.2))
    t.bar((0, 1.74, 0.5), np.eye(3), (2.6, 0.08, 0.08))
    t.bar((0, 1.42, -0.5), np.eye(3), (2.6, 0.08, 0.08))
    count = 15
    for k in range(count):
        x = -1.45 + 2.9 * (k + 0.5) / count
        t.bar((x, 1.645 + 0.022 * (k % 2), t.rng.normal(0, 0.03)), turn(-17 + t.rng.normal(0, 0.5), t.rng.normal(0, 0.8), 0), (2.9 / count + 0.03, 0.022, 1.46 * t.rng.uniform(0.95, 1.03)))
    t.box((0, 0.7, -0.6), (2.5, 1.2, 0.028), across=0.18)
    firewood(t, 2.34, 0.95, 0.55, 0.082, (0, 0, -0.06), stakes=False)


def plank_stack(t):
    for x in (-0.7, 0.7):
        t.bar((x, 0.02, 0), np.eye(3), (0.07, 0.05, 0.5))
    y = 0.045
    for k in range(6):
        for z in (-0.115, 0.115) if k < 5 else (0.03,):
            t.bar((t.rng.normal(0, 0.05), y + 0.02, z + t.rng.normal(0, 0.012)), turn(0, t.rng.normal(0, 1.6), 0), (2.0 * t.rng.uniform(0.92, 1.0), 0.034, 0.21))
        y += 0.039


def boards_leaning(t):
    for k in range(5):
        t.bar((-0.36 + 0.19 * k + t.rng.normal(0, 0.02), 0.72, -0.1 - 0.012 * k), turn(-9 - k, t.rng.normal(0, 3), t.rng.normal(0, 2.5)), (0.17, 1.5 * t.rng.uniform(0.85, 1.05), 0.026))


def trough(t):
    """A water trough of thick boards on two trestles, 1.9 m; its water is the old one's decal, which the tool in Godot adds."""
    t.box((0, 0.42, 0), (1.86, 0.05, 0.5), across=0.25)
    for z in (-1, 1):
        t.box((0, 0.62, z * 0.27), (1.92, 0.38, 0.045), across=0.19)
    for x in (-1, 1):
        t.box((x * 0.9, 0.62, 0), (0.045, 0.34, 0.5), across=0.18)
        t.box((x * 0.65, 0.2, 0), (0.09, 0.4, 0.5), across=0.25)
        for z in (-1, 1):
            t.bar((x * 0.55, 0.62, z * 0.3), np.eye(3), (0.06, 0.4, 0.03))


def sacks(t):
    t.put("sack_0", (-0.29, 0, 0), turn(0, 10, 0), 0.5)
    t.put("sack_1", (0.3, 0, 0.05), turn(0, 70, 0), 0.44)
    t.put("sack_2", (0.02, 0, 0.47), turn(0, 140, 0), 0.55)
    t.put("sack_1", (0.02, 0.55, 0.1), turn(82, 60, 0), 0.5, (0.9,) * 3)


def spade(t):
    t.put("spade", (0, 0.02, 0), turn(-10, 0, 0), 0.5, (1.12,) * 3)


# ---------------------------------------------------------------- straw, wheels, the market
def hay(t, middle, size, count, long=0.28):
    """A heap of loose straw: matted within, stalks lying over it and out of it."""
    middle, size = np.asarray(middle, float), np.asarray(size, float)
    t.put("mound", middle - (0, 0.02, 0), turn(0, t.rng.uniform(0, 360), 0) if abs(size[0] - size[2]) < 0.1 else None, 0.42, size * 0.94)
    for _ in range(count):
        a, h = t.rng.uniform(0, 2 * math.pi), t.rng.uniform(0, 1)
        out = np.array([math.cos(a) * math.sqrt(1 - h * h), h, math.sin(a) * math.sqrt(1 - h * h)])
        up = out / size
        up /= np.linalg.norm(up)
        way = np.cross(up, t.rng.normal(0, 1, 3))
        t.stalk(middle + out * size * t.rng.uniform(0.96, 1.04), way + up * t.rng.normal(0, 0.16), up, long * t.rng.uniform(0.5, 1.2), bend=t.rng.uniform(0.0, 0.16))


def trodden(t, reach, count, clumps, middle=(0.0, 0.0)):
    """Straw trodden into the ground: thick in places, single stalks beyond."""
    knots = [(t.rng.uniform(-0.55, 0.55) * reach[0], t.rng.uniform(-0.55, 0.55) * reach[1], t.rng.uniform(0.16, 0.34)) for _ in range(clumps)]
    for n in range(count):
        if n < count * 0.8:
            x, z, r = knots[n % clumps]
            x, z = x + t.rng.normal(0, r * 0.7), z + t.rng.normal(0, r * 0.55)
        else:
            a, d = t.rng.uniform(0, 2 * math.pi), math.sqrt(t.rng.random())
            x, z = reach[0] * d * math.cos(a), reach[1] * d * math.sin(a)
        x, z = np.clip(x, -reach[0], reach[0]), np.clip(z, -reach[1], reach[1])
        a = t.rng.uniform(0, 2 * math.pi)
        t.stalk(np.array([middle[0] + x, 0.008 + t.rng.uniform(0, 0.022), middle[1] + z]), (math.cos(a), t.rng.normal(0, 0.05), math.sin(a)), (0, 1, 0), t.rng.uniform(0.09, 0.3), t.tone(0.44, 0.12))


def wheel(t, middle, basis, radius, spokes=10, lost=()):
    """A cart wheel about `basis`' Z: bent felloes, spokes, hub and an iron tyre. `lost`: the felloes it has no more, of five."""
    basis, middle = np.asarray(basis, float), np.asarray(middle, float)
    deep = 0.13 * radius + 0.012
    for k in range(5):
        if k in lost:
            continue
        name = "plank_%d" % t.rng.integers(COUNT["plank"])
        p, n, uv = PIECE[name]
        long = 2 * math.pi / 5 * 0.985
        a = 2 * math.pi * (k + 0.5) / 5 + p[:, 0] / 2.0 * long
        r = radius - deep / 2 + p[:, 2] / 0.2 * deep
        z = p[:, 1] / 0.03 * deep * 0.85
        out, along = np.stack([np.sin(a), np.cos(a), 0 * a], 1), np.stack([np.cos(a), -np.sin(a), 0 * a], 1)
        q = out * r[:, None] + (0, 0, 1) * z[:, None]
        m = out * n[:, 2:3] + along * n[:, :1] + (0, 0, 1) * n[:, 1:2]
        order = np.arange(len(q)).reshape(-1, 3)
        tri = q[order]
        if np.einsum("ij,ij->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), m[order].mean(1)).sum() < 0:
            order = order[:, ::-1]
        order = order.ravel()
        t.parts.append((q[order] @ basis.T + middle, m[order] @ basis.T, uv[order], np.full(len(q), t.tone(0.42, 0.05))))
        for i in range(6):
            b = -math.degrees(2 * math.pi * (k + (i + 0.5) / 6) / 5)
            t.put("strap", middle + basis @ turn(0, 0, b) @ (0, radius + 0.001, 0), basis @ turn(0, 0, b), 0.45, (2 * radius * math.tan(math.pi / 30) * 1.02, 1.4, deep * 0.9 / 0.04))
    for k in range(spokes):
        a = 360 / spokes * (k + 0.5)
        if int(a // 72) in lost and k % 3:
            continue
        t.bar(middle + basis @ turn(0, 0, -a) @ (0, radius * 0.48, 0), basis @ turn(0, 0, -a), (0.075 * radius + 0.006, radius * 0.94 - deep * 0.6, 0.055 * radius + 0.004), t.tone(0.44, 0.06), "post")
    t.put("block", middle, basis @ turn(0, 90, 0), 0.42, (0.4 * radius / 0.5, radius * 0.16 / 0.26, radius * 0.16 / 0.26))


def slow(rng, count=7, fast=5.0):
    """A soft random field over the plane, about -1..1."""
    waves = [(rng.normal(0, fast, 2), rng.uniform(0, 7), rng.uniform(0.5, 1)) for _ in range(count)]
    return lambda p: sum(w * np.sin(p @ f + o) for f, o, w in waves) / math.sqrt(count)


def stained(t, middle=0.47):
    blot, fine = slow(t.rng, 9, 4.0), slow(t.rng, 9, 11.0)
    return lambda p: np.clip(middle * (1 + 0.3 * blot(p) + 0.14 * fine(p)) * (1 - 0.35 * np.clip(np.abs(p).max(1) * 6 - 5, 0, 1)), 0.12, 0.8)


def market_stall(t):
    """A stand of posts, a counter of boards and a cloth over a ridge pole; 2.1 x 2.6 m, open to both long sides (X)."""
    for z in (-1.22, 1.22):
        t.bar((0, 1.12, z), turn(0, 0, t.rng.normal(0, 0.6)), (0.085, 2.24, 0.085))
        for x in (-0.54, 0.54):
            t.bar((x, 1.0, z), turn(t.rng.normal(0, 0.7), 0, t.rng.normal(0, 0.7)), (0.085, 2.0, 0.085))
        t.bar((0, 0.05, z), np.eye(3), (1.95, 0.09, 0.1))
        t.bar((0, 1.08, z), np.eye(3), (1.1, 0.07, 0.05))
        for x in (-1, 1):
            t.bar((x * 0.5, 2.0, z), turn(0, 0, -21.5 * x), (1.1, 0.07, 0.07))
            t.bar((x * 0.25, 1.8, z), turn(0, 0, -45 * x), (0.05, 0.59, 0.04))
    t.put("pole_0", (0, 2.26, 0), turn(0, 90, 0), 0.45, (2.75 / 1.5, 1.1, 1.1))
    for x in (-1, 1):
        t.put("pole_1", (x * 0.99, 1.84, 0), turn(0, 90 + t.rng.normal(0, 0.6), 0), 0.45, (2.8 / 1.5, 0.9, 0.9))
        t.bar((x * 0.5, 0.42, 0), np.eye(3), (0.07, 0.08, 2.4))
    t.box((0.08, 0.48, 0), (1.16, 0.035, 2.62), across=0.21, nails=True)
    fold, ripple = slow(t.rng, 6, 3.0), t.rng.uniform(0, 7)

    def hang(p):
        z, along = p[:, 0] * 1.36, p[:, 1] * 1.34
        s, side = np.abs(along), np.tanh(along * 40)
        roof = np.minimum(s, 1.09) / 1.09
        down = np.maximum(s - 1.09, 0)
        x = roof * 1.02 + 0.03 * np.sin(z * 7 + ripple + side) * np.clip(down / 0.12, 0, 1)
        y = 2.3 - 0.4 * roof - (0.08 + 0.05 * fold(p)) * np.sin(np.pi * roof) * (1 - 0.92 * p[:, 0] ** 2) - 0.035 * (1 - p[:, 0] ** 2) * roof - down
        return np.stack([x * side, y, z], 1)
    t.drape("canvas", hang, stained(t))


def stall_cart(t):
    """A pedlar's cart along X with a cloth on four posts; the shafts reach out to -X."""
    for z in (-1, 1):
        wheel(t, np.array([0, 0.385, 0.49 * z]), np.eye(3), 0.385, 10)
        t.bar((0, 0.76, 0.36 * z), np.eye(3), (1.84, 0.075, 0.06))
        t.bar((-1.4, 0.83, 0.3 * z), turn(0, 1.5 * z, -6), (1.45, 0.055, 0.05))
        t.bar((-0.86, 0.38, 0.2 * z), turn(5 * z, 0, 0), (0.06, 0.74, 0.05))
        t.box((0, 0.93, 0.455 * z), (1.82, 0.17, 0.025), (0, 90 - 90 * z, 0), across=0.2, nails=True)
        for x in (-0.87, 0.87):
            high = 2.5 if z > 0 else 2.24
            t.bar((x, 0.8 + (high - 0.8) / 2, 0.42 * z), turn(0, 0, t.rng.normal(0, 0.5)), (0.06, high - 0.75, 0.06))
        t.bar((0, 2.445 if z > 0 else 2.2, 0.42 * z), np.eye(3), (1.84, 0.055, 0.05))
    t.bar((0, 0.385, 0), np.eye(3), (0.07, 0.07, 1.0))
    t.box((0, 0.6, 0), (0.12, 0.3, 0.7), across=0.4)
    t.box((0, 0.815, 0), (1.84, 0.03, 0.9), across=0.18, nails=True)
    t.bar((0, 1.72, -0.42), np.eye(3), (1.74, 0.1, 0.03))
    t.box((0, 1.16, -0.32), (1.7, 0.022, 0.26), across=0.15)
    fold = slow(t.rng, 6, 3.0)

    def hang(p):
        x, s = p[:, 0] * 1.0, p[:, 1] * 0.86
        flat = np.clip(s, -0.5, 0.5)
        down = np.maximum(np.abs(s) - 0.5, 0)
        y = 2.42 + flat * 0.28 - (0.1 + 0.04 * fold(p)) * (1 - p[:, 0] ** 2) * (1 - (flat / 0.5) ** 2) - down
        return np.stack([x, y, flat * 0.96 + np.sign(s) * 0.025 * np.sin(x * 9) * np.clip(down / 0.1, 0, 1)], 1)
    t.drape("canvas", hang, stained(t, 0.43))


def wagon(t):
    """A two-wheeled farm cart resting on its shafts, which reach out to +Z."""
    lift = turn(0, 180) @ turn(-8.5)
    hub = np.array([0, 0.53, -2.38])
    at = lambda x, y, z: hub + lift @ (x, y, z)
    for x in (-1, 1):
        wheel(t, hub + (0.87 * x, 0, 0), turn(0, 90, 0), 0.53, 12)
        t.bar(at(0.66 * x, 0.02, -1.28), lift, (0.075, 0.095, 4.1))
        for k in range(3):
            t.bar(at((0.7 + 0.035 * k) * x, 0.17 + 0.205 * k, -0.62), lift @ turn(0, t.rng.normal(0, 0.4), -9 * x), (0.027, 0.17 * t.rng.uniform(0.9, 1.05), 2.72 * t.rng.uniform(0.96, 1.01)))
        for z in (-1.8, -0.62, 0.55):
            t.bar(at(0.775 * x, 0.33, z), lift @ turn(0, 0, -9 * x), (0.05, 0.78, 0.065))
    t.bar(hub, np.eye(3), (1.9, 0.08, 0.08))
    for z in (-1.92, -0.62, 0.62):
        t.bar(at(0, 0.0, z), lift, (1.36, 0.07, 0.085))
    t.bar(at(0, 0.02, -2.5), lift, (1.3, 0.05, 0.06))
    for k in range(7):
        t.bar(at(-0.55 + 0.183 * k, 0.07, -0.6 + t.rng.normal(0, 0.03)), lift @ turn(0, t.rng.normal(0, 0.4), 0), (0.17, 0.03, 2.76))
    for k in range(2):
        t.bar(at(0, 0.18 + 0.205 * k, 0.74), lift, (1.38, 0.17, 0.027))


def cart_broken(t):
    """A farm cart fallen on the side where a wheel came off, its shafts in the mud, its straw spilt."""
    lean = turn(0, 0, 12)
    at = lambda x, y, z: np.array([0, 0.58, 0]) + lean @ (x, y, z)
    for k in range(7):
        t.bar(at(t.rng.normal(0, 0.03), 0, -0.48 + 0.16 * k), lean @ turn(0, t.rng.normal(0, 0.6), 0), (2.0 * t.rng.uniform(0.93, 1.0), 0.03, 0.15))
    for z in (-1, 1):
        t.bar(at(0, -0.06, 0.42 * z), lean, (2.0, 0.09, 0.08))
        for k in range(2):
            if (z, k) != (1, 1):
                t.bar(at(0, 0.11 + 0.19 * k, 0.55 * z), lean @ turn(-6 * z), (1.98, 0.16, 0.027))
        for x in (-0.85, 0.0, 0.85):
            t.bar(at(x, 0.12, 0.585 * z), lean @ turn(-6 * z), (0.06, 0.5, 0.045))
    t.bar(at(-0.02, 0.3, 0.6), lean @ turn(-6, 0, -7), (1.25, 0.15, 0.027))
    t.bar(at(-0.98, 0.13, 0), lean, (0.027, 0.2, 1.08))
    t.bar((-0.55, 0.42, 0), turn(0, 0, 12), (0.08, 0.08, 1.24))
    wheel(t, np.array([-0.55, 0.42, 0.68]), turn(3), 0.42, 10)
    wheel(t, np.array([0.72, 0.27, 0.86]), turn(-62, 12), 0.42, 10, lost=(1,))
    t.bar((1.88, 0.13, 0.27), turn(0, 8, -4), (1.95, 0.075, 0.07))
    t.bar((1.82, 0.11, -0.25), turn(0, -7, -3), (1.8, 0.075, 0.07))
    hay(t, (-0.05, 0, 0.72), (0.75, 0.17, 0.3), 330)


def wheelbarrow(t):
    t.box((0.1, 0.49, 0), (0.92, 0.028, 0.56), across=0.15)
    for z in (-1, 1):
        t.box((0.1, 0.63, 0.3 * z), (0.9, 0.28, 0.024), (9 * z, 0, 0), across=0.15)
        t.bar((-0.12, 0.47, 0.25 * z), turn(0, 2.5 * z, -7), (1.95, 0.055, 0.05))
        t.bar((-0.33, 0.24, 0.27 * z), turn(4 * z, 0, 5), (0.05, 0.5, 0.045))
    t.box((-0.35, 0.62, 0), (0.024, 0.27, 0.58), across=0.15)
    t.box((0.56, 0.6, 0), (0.024, 0.22, 0.54), (0, 0, -8), across=0.13)
    wheel(t, np.array([0.72, 0.285, 0]), np.eye(3), 0.28, 6)
    t.bar((0.72, 0.285, 0), np.eye(3), (0.04, 0.04, 0.44))
    hay(t, (0.1, 0.6, 0), (0.4, 0.2, 0.25), 300, 0.24)


def hen_coop(t):
    for x in (-0.68, 0.68):
        for z in (-0.36, 0.36):
            t.bar((x, 0.43, z), turn(0, 0, t.rng.normal(0, 1)), (0.06, 0.87, 0.06))
    for z in (-1, 1):
        t.box((0, 0.62, 0.41 * z), (1.5, 0.44, 0.022), (0, 90 - 90 * z, 0), across=0.12, nails=True)
    for x in (-1, 1):
        t.box((0.74 * x, 0.64, 0), (0.8, 0.5, 0.022), (0, 90 * x, 0), across=0.13)
        t.bar((0.735 * x, 0.94, 0), np.eye(3), (0.024, 0.16, 0.34))
    t.box((0, 0.41, 0), (1.46, 0.024, 0.8), across=0.16)
    for z in (-1, 1):
        for k in range(9):
            t.bar((-0.72 + 0.18 * k, 0.95 + 0.012 * (k % 2), 0.25 * z), turn(24 * z + t.rng.normal(0, 0.8), t.rng.normal(0, 1), 0), (0.19, 0.02, 0.62))
    t.bar((0, 1.09, 0), turn(45), (1.66, 0.05, 0.05))
    t.bar((0.45, 0.57, 0.424), np.eye(3), (0.25, 0.3, 0.012), 0.05)
    for x in (0.305, 0.595):
        t.bar((x, 0.58, 0.432), np.eye(3), (0.04, 0.36, 0.024))
    t.bar((0.45, 0.24, 0.71), turn(33), (0.22, 0.022, 0.78))
    for k in range(5):
        t.bar((0.45, 0.075 + 0.085 * k, 0.99 - 0.131 * k), turn(33), (0.2, 0.018, 0.024))
    trodden(t, (0.55, 0.3), 130, 3, (-0.15, 0.75))


def sheaf(t, middle, basis, long=1.12, waist=0.095, end=0.2):
    """A sheaf lying along `basis`' X, tied in the middle with a twist of straw; its ends spread."""
    middle, half = np.asarray(middle, float), long / 2
    flat = t.rng.uniform(0.82, 0.95)

    def spread(x):
        return waist + (end - waist) * np.abs(x) ** 0.8

    p, _, uv = PIECE["mound"]
    for low in (1, -1):
        x, a = np.clip(p[:, 0], -1, 1), np.arctan2(p[:, 1], p[:, 2])
        r = spread(x) * np.sqrt(np.clip(1 - x * x, 0, 1)) ** 0.3 * 0.93
        q = np.stack([x * half * 0.86, np.sin(a) * r * low * flat, np.cos(a) * r], 1)
        tri = q.reshape(-1, 3, 3)
        out = np.stack([x * 0.25, np.sin(a) * low, np.cos(a)], 1)
        out /= np.linalg.norm(out, axis=1, keepdims=True)
        front = np.einsum("ij,ij->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), out.reshape(-1, 3, 3).mean(1)) > 0
        order = np.arange(len(q)).reshape(-1, 3)
        order = np.where(front[:, None], order, order[:, ::-1]).ravel()
        t.parts.append((q[order] @ basis.T + middle, out[order] @ basis.T, uv[order], np.full(len(q), 0.4)))
    for _ in range(300):
        a, side, deep = t.rng.uniform(-0.35, math.pi + 0.35), t.rng.choice((-1, 1)), t.rng.uniform(0.9, 1.05)
        x0, x1 = t.rng.uniform(-0.05, 0.25), t.rng.uniform(0.7, 1.12)
        turned = a + t.rng.normal(0, 0.14)
        one = np.array([side * x0 * half, math.sin(a) * spread(x0) * flat * deep, math.cos(a) * spread(x0) * deep])
        two = np.array([side * x1 * half, math.sin(turned) * spread(x1) * flat * deep, math.cos(turned) * spread(x1) * deep])
        out = basis @ np.array([0, math.sin(a), math.cos(a)])
        t.stalk(basis @ (one + two) / 2 + middle, basis @ (two - one), out, np.linalg.norm(two - one), t.tone(0.47, 0.11), 0.0034)
    for _ in range(44):
        a, r = t.rng.uniform(-0.4, math.pi + 0.4), waist * 0.87
        at = np.array([t.rng.normal(0, 0.012), math.sin(a) * r * flat, math.cos(a) * r])
        t.stalk(basis @ at + middle, basis @ np.array([t.rng.normal(0, 0.2), math.cos(a), -math.sin(a)]), basis @ np.array([0, math.sin(a), math.cos(a)]), 0.13, t.tone(0.36, 0.08), 0.004, 0.17)


def hay_bundle(t):
    """Three sheaves of hay thrown on one another; as wide as the kit's bale at the size it is set (1.6)."""
    sheaf(t, (0.02, 0.17, 0.21), turn(0, 4, 0))
    sheaf(t, (-0.03, 0.17, -0.2), turn(0, -7, 0))
    sheaf(t, (0.0, 0.42, 0.0), turn(0, 24, 4), 1.04)
    trodden(t, (0.62, 0.48), 130, 5)


def straw_heap(t):
    hay(t, (0, 0, 0), (0.62, 0.4, 0.5), 820, 0.36)
    trodden(t, (1.0, 0.8), 260, 5)


def straw_clump(t):
    """Bedding straw kicked together on a floor: low, matted in the middle, ragged all round."""
    hay(t, (0, -0.01, 0), (0.44, 0.13, 0.27), 330, 0.30)
    hay(t, (0.27, -0.02, 0.10), (0.25, 0.09, 0.20), 150, 0.26)
    trodden(t, (0.72, 0.46), 300, 5)


def rope(t, path, r=0.013, tone=0.5):
    """A rope of three strands laid along `path` (n, 3), its points about 2.5 cm apart."""
    path = np.asarray(path, float)
    cloth, _, uv = PIECE["canvas"]
    place, *_ = np.linalg.lstsq(np.c_[cloth[:, [0, 2]], np.ones(len(cloth))], uv, rcond=None)
    way = np.gradient(path, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    side = np.cross((0, 1, 0), way)
    side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
    up = np.cross(way, side)
    k = np.arange(6)
    a = k[None] * math.pi / 3 + np.arange(len(path))[:, None] * math.pi / 4.5
    out = side[:, None] * np.cos(a)[..., None] + up[:, None] * np.sin(a)[..., None]
    ring = path[:, None] + out * (r * np.where(k % 2, 0.84, 1.07))[None, :, None]
    p, n, m, shade = [], [], [], []
    for i in range(len(path) - 1):
        x, z = t.rng.uniform(-0.6, 0.6, 2)
        for j in range(6):
            quad = ((i, j), (i, (j + 1) % 6), (i + 1, (j + 1) % 6), (i, j), (i + 1, (j + 1) % 6), (i + 1, j))
            corner = [ring[q] for q in quad]
            way_out = np.mean([out[q] for q in quad], axis=0)
            if np.cross(corner[1] - corner[0], corner[2] - corner[0]) @ way_out < 0:
                quad, corner = quad[::-1], corner[::-1]
            p += corner
            n += [out[q] for q in quad]
            m += [np.array([x + (q[0] - i) * 0.03, z + (q[1] if q[1] or j < 5 else 6) * 0.012, 1]) @ place for q in quad]
            shade += [tone * (0.62 if q[1] % 2 else 1.12) for q in quad]
    t.parts.append((np.array(p), np.array(n), np.array(m), np.array(shade)))


def rope_coil(t):
    """A well rope thrown down in a coil, one end lying off."""
    turns, r = 6, 0.013
    a = np.arange(0, turns * 2 * math.pi, 0.1)
    lap = a / (2 * math.pi)
    slow = lambda k: np.interp(lap, np.arange(turns + 1), t.rng.normal(0, k, turns + 1))
    wide = 0.235 + slow(0.03) + 0.012 * np.sin(2 * a + 1)
    high = r + np.clip(lap - 1, 0, None) * 0.55 * r * 1.3 + 0.006 * (1 + np.sin(3.1 * a))
    path = np.stack([wide * np.cos(a) + slow(0.02), high, wide * np.sin(a) + slow(0.02)], 1)
    s = np.arange(0.024, 0.62, 0.025)[:, None]
    way = path[0] - path[1]
    way /= np.linalg.norm(way)
    off = np.cross((0, 1, 0), way)
    tail = path[0] + way * s + off * 0.5 * s ** 2 * np.cos(4 * s)
    tail[:, 1] = r
    rope(t, np.concatenate([tail[::-1], path]), r)


def well(t):
    """The village well: a curb of worn stones up to the hip about black water, a windlass and a roof of boards on two posts; the posts stand
    along Z. The courses are laid as a mason does: every joint over the middle of a stone below, small stones wedged in where two part."""
    reach, y, count, high = 0.55, -0.09, 11, 0.19
    for course in range(4):
        first = 180 / count * course + t.rng.normal(0, 1.5)
        ends = first + 360 / count * (np.arange(count) + t.rng.uniform(-0.12, 0.12, count))
        for k in range(count):
            left, right = ends[k], ends[(k + 1) % count] + (360 if k == count - 1 else 0)
            a, long = (left + right) / 2, math.radians(right - left) * (reach + 0.05)
            name = "stone_%d" % t.rng.integers(COUNT["stone"])
            own = np.ptp(PIECE[name][0], axis=0)
            t.put(name, turn(0, a, 0) @ (0, 0, reach + t.rng.normal(0, 0.007)) + (0, y + high / 2 + t.rng.normal(0, 0.003), 0),
                  turn(t.rng.normal(0, 1.5), a + t.rng.normal(0, 1.5), t.rng.normal(0, 1)), t.tone(0.44, 0.09),
                  (long * 1.06 / own[0], high * 1.09 / own[1], t.rng.uniform(1.0, 1.12)))
            if course and k % 5 == course:
                small = "stone_%d" % t.rng.integers(COUNT["stone"])
                own = np.ptp(PIECE[small][0], axis=0)
                t.put(small, turn(0, left, 0) @ (0, 0, reach + 0.075) + (0, y + 0.01, 0), turn(t.rng.normal(0, 14), left, t.rng.normal(0, 14)), t.tone(0.4, 0.08),
                      np.array((t.rng.uniform(0.06, 0.1), t.rng.uniform(0.035, 0.055), 0.08)) / own)
        y += high
    slabs = 9
    for k in range(slabs):
        a, long = 360 / slabs * k + 9 + t.rng.normal(0, 1), 2 * math.pi * (reach + 0.07) / slabs
        name = "stone_%d" % t.rng.integers(COUNT["stone"])
        own = np.ptp(PIECE[name][0], axis=0)
        t.put(name, turn(0, a, 0) @ (0, 0, reach + 0.005) + (0, y + 0.045, 0), turn(t.rng.normal(0, 1.2), a, t.rng.normal(0, 1)), t.tone(0.5, 0.07),
              (long * 1.03 / own[0], 0.1 / own[1], 0.31 / own[2]))
    rim = y + 0.095
    t.put("mound", (0, 0.08, 0), None, 0.02, (0.47, 0.02, 0.47))
    beam, eave, ridge = 1.2, 1.7, 2.36
    for z in (-1, 1):
        t.bar((0, (ridge - 0.24) / 2, 0.77 * z), turn(t.rng.normal(0, 0.6)), (0.12, ridge + 0.16, 0.11))
        for x in (-1, 1):
            t.bar((0.285 * x, (eave + ridge) / 2 - 0.03, 0.77 * z), turn(0, 0, 40 * x), (0.07, 0.96, 0.06))
            t.bar((0.2 * x, eave - 0.17, 0.77 * z), turn(0, 0, -45 * x), (0.055, 0.5, 0.05))
        t.bar((0, eave, 0.77 * z), np.eye(3), (1.04, 0.08, 0.07))
    t.bar((0, ridge - 0.04, 0), np.eye(3), (0.07, 0.07, 1.84))
    for x in (-1, 1):
        t.bar((0.53 * x, eave + 0.03, 0), np.eye(3), (0.07, 0.07, 1.78))
        for k in range(9):
            t.bar((0.325 * x, (eave + ridge) / 2 + 0.03 + 0.013 * (k % 2), -0.8 + 0.2 * k), turn(0, 0, 40 * x) @ turn(t.rng.normal(0, 0.8)), (0.026, 1.06 * t.rng.uniform(0.94, 1.03), 0.215))
    t.put("log_0", (0, beam, 0.06), turn(0, 90, 0), 0.45, (1.86 / 2.2, 0.062 / 0.16, 0.062 / 0.16))
    t.bar((0, beam - 0.13, 0.96), turn(8, 0, 0), (0.045, 0.34, 0.04))
    t.put("pole_0", (0, beam - 0.27, 1.08), turn(0, 90, 0), 0.45, (0.28 / 1.5, 1.0, 1.0))
    a = np.arange(0, 7 * 2 * math.pi, 0.5)
    lead = [(0.073, h, a[-1] / (2 * math.pi) * 0.026 - 0.11) for h in np.arange(beam - 0.02, rim + 0.2, -0.03)]
    rope(t, np.concatenate([np.stack([0.073 * np.cos(a), beam - 0.073 * np.sin(a), a / (2 * math.pi) * 0.026 - 0.11], 1), lead]), 0.011, 0.55)
    t.put("bucket", (0.073, rim - 0.16, 0.124), turn(0, 30, 4), 0.5, (0.8,) * 3)
    t.box((0, rim + 0.012, -0.4), (1.2, 0.034, 0.44), (0, 4, 0), across=0.15)


def rod(t, path, r, tone, sides=4):
    """A hazel rod along `path` (n, 3), `r` thick at each of its points, with the grain of an old board."""
    path, r = np.asarray(path, float), np.asarray(r, float)
    p, n, uv = PIECE["plank_0"]
    flat = n[:, 1] > 0.8
    place, *_ = np.linalg.lstsq(np.c_[p[flat][:, [0, 2]], np.ones(flat.sum())], uv[flat], rcond=None)
    way = np.gradient(path, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    side = np.cross((0, 1, 0), way)
    side[np.linalg.norm(side, axis=1) < 1e-6] = (1, 0, 0)          # a rod that stands straight up
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    up = np.cross(way, side)
    a = np.arange(sides + 1) * 2 * math.pi / sides + math.pi / 4
    out = side[:, None] * np.cos(a)[None, :, None] + up[:, None] * np.sin(a)[None, :, None]
    ring = path[:, None] + out * r[:, None, None]
    along = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    x, z = t.rng.uniform(-0.95, 0.9 - along[-1]) if along[-1] < 1.8 else -0.95, t.rng.uniform(-0.07, 0.01)
    spot = np.array([[np.array([x + along[i] * min(1.0, 1.85 / along[-1]), z + 0.014 * j, 1]) @ place for j in range(sides + 1)] for i in range(len(path))])
    q, m, w = [], [], []
    for i in range(len(path) - 1):
        for j in range(sides):
            quad = [(i, j), (i, j + 1), (i + 1, j + 1), (i, j), (i + 1, j + 1), (i + 1, j)]
            corner = [ring[c] for c in quad]
            if np.cross(corner[1] - corner[0], corner[2] - corner[0]) @ (out[i, j] + out[i, j + 1]) < 0:
                quad = quad[::-1]
            q += [ring[c] for c in quad]
            m += [out[c] for c in quad]
            w += [spot[c] for c in quad]
    for i, turned in ((0, -1), (len(path) - 1, 1)):
        for j in range(1, sides - 1):
            fan = [ring[i, 0], ring[i, j], ring[i, j + 1]]
            order = (0, 1, 2) if np.cross(fan[1] - fan[0], fan[2] - fan[0]) @ (way[i] * turned) > 0 else (0, 2, 1)
            q += [fan[o] for o in order]
            m += [way[i] * turned] * 3
            w += [spot[i, 0]] * 3
    t.parts.append((np.array(q), np.array(m), np.array(w), np.full(len(q), tone)))


def wattle(high, torn=0.0, closed=False):
    """A panel of woven fence, 2 m along X with rods that reach into the next one: stakes driven into the ground, hazel rods in and out between them.
    `torn`: so much of it has come undone; `closed`: it ends in a stout post at +X."""
    def make(t):
        rng = t.rng
        spots = np.linspace(-0.96, 0.96, 7) + rng.normal(0, 0.012, 7)
        lean = np.radians(rng.normal(0, 1.6, 7) + (rng.normal(0, 5, 7) if torn else 0))
        fall = -9.0 if torn else 0.0                                                # degrees: a torn panel leans to its back
        for k, x in enumerate(spots):
            stout = closed and k == 6
            thick = 0.042 if stout else rng.uniform(0.019, 0.026)
            tall = high + rng.uniform(0.07, 0.21) + 0.25
            basis = turn(fall, 0, 0) @ turn(rng.normal(0, 1.5), 0, 90 - np.degrees(lean[k]))
            t.put("pole_%d" % rng.integers(2), basis @ (tall / 2 - 0.25, 0, 0) + (x, 0, 0), basis, t.tone(0.42, 0.06), (tall / 1.51, thick / 0.028, thick / 0.028))
        steps = np.sort(np.concatenate([spots, (spots[1:] + spots[:-1]) / 2]))
        wave = np.zeros(len(steps) + 2)
        y, row = 0.045, 0
        while y < high:
            r = rng.uniform(0.0125, 0.0195)
            full = y / high
            wave = wave * 0.92 + np.convolve(rng.normal(0, 0.007, len(wave) + 2), (0.25, 0.5, 0.25), "valid")
            first, last = -1.075 + rng.uniform(0, 0.05), 0.985 if closed else 1.075 - rng.uniform(0, 0.05)
            if torn and rng.uniform() < torn * (0.35 + 1.3 * full):
                last = rng.uniform(-0.7, 0.8)
            elif full > 0.86 and rng.uniform() < 0.4:
                last = rng.uniform(0.0, 0.9)
            xs = np.r_[first, steps[(steps > first + 0.04) & (steps < last - 0.04)], last]
            hold = np.interp(xs, spots, np.arange(7))
            across = np.where((xs < spots[0]) | (xs > spots[-1]), 0.5, 1.0) * np.cos(math.pi * (hold + row)) * (0.021 + r)
            ys = y + np.interp(xs, np.r_[-1.1, steps, 1.1], wave) + full * 0.012 * np.sin(2.1 * xs + 0.6)
            shift = np.interp(xs, spots, np.tan(lean)) * y                      # the stakes lean, and the rods with them
            ends = np.zeros(len(xs))
            if last < 0.9 and not closed:
                ends[-1], across[-1] = rng.normal(0.0 if not torn else -0.09, 0.03), across[-1] + rng.normal(0, 0.05)      # a loose end
            across = across + np.tan(np.radians(fall)) * ys
            path = np.stack([xs + shift, np.maximum(ys + ends, 0.0), across + rng.normal(0, 0.002, len(xs))], 1)
            rod(t, path, r * np.linspace(1.14, 0.66, len(xs))[:: 1 if row % 2 else -1], t.tone(0.50, 0.14))
            y += r * (1.62 + (0.8 * rng.uniform() if full > 0.8 else 0.0)) * (1 + 1.6 * torn * rng.uniform())
            row += 1
    return make


def notched(name, middle, basis, long, high, thick, holes, tone, side=1):
    """A board on edge, `long` along x and `high` along y, with half round notches (x, radius) in its upper (side 1) or lower edge, worn dark and round."""
    q, m, uv = PIECE[name]
    flat = m[:, 1] > 0.95
    place, *_ = np.linalg.lstsq(np.c_[q[flat][:, [0, 2]], np.ones(flat.sum())], uv[flat], rcond=None)
    xs = [np.linspace(-long / 2, long / 2, 9)]
    for x, r in holes:
        xs.append(x - r * np.cos(np.linspace(0, math.pi, 13)))
        xs.append([x - r - 0.012, x + r + 0.012])
    xs = np.unique(np.round(np.concatenate(xs), 4))
    edge = np.full(len(xs), high / 2)
    for x, r in holes:
        near = np.abs(xs - x) < r + 0.012
        edge[near] = np.minimum(edge[near], high / 2 - np.sqrt(np.maximum((r + 0.004) ** 2 - (xs[near] - x) ** 2, 0)) - 0.004 * np.cos((np.abs(xs[near] - x) - r) / 0.012 * 1.57).clip(0, 1))
    levels = lambda k: [-high / 2, -high / 2 + 0.006, (edge[k] - high / 2) / 2, edge[k] - 0.02, edge[k] - 0.006, edge[k]]
    deep = np.array([thick / 2 - 0.005, thick / 2, thick / 2, thick / 2, thick / 2, thick / 2 - 0.005])
    worn = np.array([0.75, 1.0, 1.0, 0.86, 0.66, 0.6])
    hand = lambda x: 1 - 0.4 * max([math.exp(-((x - c) / (r * 1.5)) ** 2) for c, r in holes] + [0])
    basis = np.asarray(basis, float) @ np.diag([1.0, side, 1.0])
    p, n, u, c = [], [], [], []

    def quad(a, b, d, e, way, look):
        way = np.asarray(way, float) / np.linalg.norm(way)
        tri = [a, b, d, a, d, e]
        if (np.cross(b[0] - a[0], d[0] - a[0]) @ way) * side < 0:       # a mirrored basis turns every face over
            tri = tri[::-1]
        for at, dark in tri:
            p.append(basis @ at + middle)
            n.append(basis @ way)
            x, z = look(at)
            u.append(np.array([np.clip(x / long * 1.05, -0.96, 0.96), np.clip(z, -0.09, 0.09), 1]) @ place)
            c.append(np.clip(tone * dark, 0.02, 1))
    point = lambda k, j, f: (np.array([xs[k], levels(k)[j], f * deep[j]]), worn[j] * (hand(xs[k]) if j > 2 else 1.0))
    for k in range(len(xs) - 1):
        for f in (-1, 1):
            for j in range(5):
                quad(point(k, j, f), point(k + 1, j, f), point(k + 1, j + 1, f), point(k, j + 1, f), (0, 0.6 * (j == 4) - 0.6 * (j == 0), f), lambda at: (at[0], at[1] * 0.18 / high))
        rise = (-(edge[k + 1] - edge[k]), xs[k + 1] - xs[k], 0)
        quad(point(k, 5, -1), point(k + 1, 5, -1), point(k + 1, 5, 1), point(k, 5, 1), rise, lambda at: (at[0], at[2]))
        quad(point(k, 0, -1), point(k + 1, 0, -1), point(k + 1, 0, 1), point(k, 0, 1), (0, -1, 0), lambda at: (at[0], at[2]))
    for k, way in ((0, -1), (len(xs) - 1, 1)):
        for j in range(5):
            quad(point(k, j, -1), point(k, j, 1), point(k, j + 1, 1), point(k, j + 1, -1), (way, 0, 0), lambda at: (at[2], at[1] * 0.18 / high))
    return tuple(np.array(v) for v in (p, n, u, c))


def pillory(t):
    """The pillory: a low stage of boards on stones, two posts, and between them the boards that shut round a neck and two wrists; 1.6 x 0.9 m."""
    rng = t.rng
    for z in (-0.33, 0.33):                                              # stones under the stage, sunk into the ground
        x = -0.78
        while x < 0.6:
            long = min(rng.uniform(0.26, 0.4), 0.8 - x)
            name = "stone_%d" % rng.integers(COUNT["stone"])
            own = np.ptp(PIECE[name][0], axis=0)
            t.put(name, (x + long / 2, 0.04 + rng.normal(0, 0.008), z + rng.normal(0, 0.012)), turn(rng.normal(0, 3), 180 * rng.integers(2) + rng.normal(0, 5), rng.normal(0, 3)),
                  t.tone(0.4, 0.07), (long / own[0], 0.26 / own[1], 0.24 / own[2]))
            x += long * 0.98
    for x in (-0.55, 0.05, 0.58):
        t.bar((x, 0.2, 0), turn(0, rng.normal(0, 1.2), 0), (0.1, 0.09, 0.86), t.tone(0.4, 0.05))
    cuts = np.linspace(-0.45, 0.45, 6)
    for k in range(5):                                                   # the stage's boards, trodden, no two ends alike
        long = 1.6 * rng.uniform(0.955, 1.0)
        t.bar((rng.normal(0, 0.012), 0.262 + rng.normal(0, 0.0035), (cuts[k] + cuts[k + 1]) / 2), turn(rng.normal(0, 0.7), rng.normal(0, 0.35), rng.normal(0, 0.3)),
              (long, 0.035, 0.18 - rng.uniform(0.005, 0.014)), t.tone(0.43, 0.08))
        for x in (-0.55, 0.05, 0.58):
            t.nail((x + rng.normal(0, 0.008), 0.281, (cuts[k] + cuts[k + 1]) / 2 + rng.normal(0, 0.03)), (0, 1, 0))
    for x in (-1, 1):
        lean = turn(rng.normal(0, 0.5), rng.normal(0, 1.5), rng.normal(0, 0.45))
        t.bar((0.64 * x, 1.07, 0), lean, (0.125, 1.72, 0.125), t.tone(0.42, 0.04), "post")
        t.box(np.array((0.64 * x, 1.915, 0)), (0.17, 0.035, 0.17), (0, rng.normal(0, 3), 0), 0.36)
        for z in (-1, 1):                                                # struts to the stage, before and behind
            t.bar((0.64 * x, 0.47, 0.19 * z), turn(-34 * z, 0, 0), (0.07, 0.5, 0.06), t.tone(0.4, 0.05))
        for z in (-1, 1):                                                # cheeks that hold the boards
            t.bar((0.545 * x, 1.4, 0.05 * z), np.eye(3), (0.05, 0.62, 0.04), t.tone(0.4, 0.05))
    holes = ((-0.33, 0.042), (0.0, 0.082), (0.33, 0.042))
    seam = 1.4
    t.parts.append(notched("plank_2", np.array((0, seam - 0.13, 0)), np.eye(3), 1.1, 0.26, 0.055, holes, 0.42))
    t.parts.append(notched("plank_0", np.array((0.004, seam + 0.112, 0.002)), turn(0, 0, 0.5), 1.1, 0.212, 0.052, holes, 0.47, side=-1))
    for z in (-1, 1):                                                    # iron: hinge at one end, hasp at the other
        for x, y, long in ((-0.455, seam + 0.005, 0.3), (0.455, seam + 0.03, 0.26)):
            t.put("strap", (x, y, 0.0315 * z), turn(90 * z, 0, 0) @ turn(0, 90, 0), 0.3, (long, 1.0, 1.05))
            for d in (-0.4, -0.15, 0.2, 0.42):
                t.nail((x, y + d * long, 0.0335 * z), (0, 0, z))
    t.box((0.455, seam - 0.135, 0.056), (0.075, 0.085, 0.032), (0, 0, 4), 0.18)          # the lock
    a = np.linspace(0, math.pi, 9)
    rope(t, np.stack([0.455 + 0.024 * np.cos(a), seam - 0.092 + 0.05 * np.sin(a), np.full(9, 0.056)], 1), 0.006, 0.2)
    rope(t, np.array([(0.71 + 0.012 * math.sin(k * 0.9), 1.62 - 0.026 * k, 0.03 + 0.05 * math.sin(k * 0.21)) for k in range(26)]), 0.011, 0.4)    # a cord left on the post
    ring = np.arange(0, 2.2 * 2 * math.pi, 0.3)
    rope(t, np.stack([0.64 + 0.079 * np.sign(np.cos(ring)) * np.abs(np.cos(ring)) ** 0.35, 1.62 + 0.004 * ring, 0.079 * np.sign(np.sin(ring)) * np.abs(np.sin(ring)) ** 0.35], 1), 0.011, 0.4)


def benchlike(t):
    t.put("stool", (0, 0, 0), None, 0.5)


THINGS = {
    "barrel": scan("barrel"), "barrel_apples": barrel_apples, "bucket": scan("bucket", size=0.92), "tub": scan("tub"), "stool": benchlike,
    "crock": scan("crock", size=1.12), "pot": scan("pot"), "bowl": scan("bowl"), "basket": scan("basket"),
    "basket_apples": basket_of("apple", 30), "basket_roots": basket_of("root", 16), "crate": crate, "crate_empty": slatted(),
    "crate_apples": slatted("apple", 44), "crate_roots": slatted("root", 26), "firewood_stack": stack(1.35, 0.82, 0.5, 0.072),
    "firewood_stack_big": stack(2.28, 1.28, 0.55, 0.078), "log_pile": log_pile, "stump_1": stump(0.5, 0.28, True), "stump_2": stump(0.3, 0.22, False),
    "woodshed": woodshed, "plank_stack": plank_stack, "boards_leaning": boards_leaning, "trough": trough, "sacks": sacks,
    "sack_one": scan("sack_1", size=1.05), "sack_full": scan("sack_0"), "tool_spade": spade, "market_stall": market_stall, "stall_cart": stall_cart,
    "wagon": wagon, "cart_broken": cart_broken, "wheelbarrow": wheelbarrow, "hen_coop": hen_coop, "hay_bundle": hay_bundle, "straw_heap": straw_heap,
    "straw_patch": lambda t: trodden(t, (0.85, 0.66), 560, 6), "well": well, "rope_coil": rope_coil,
    "wattle_fence_a": wattle(1.10), "wattle_fence_b": wattle(0.98), "wattle_fence_broken": wattle(0.92, torn=0.45), "wattle_fence_end": wattle(1.05, closed=True)}
UNIT = {"market_stall": 1 / 2.2, "well": 1 / 2.0, "hay_bundle": 1 / 1.6}       # they stand in for pieces of the kit that are set at 2.2, 2 and 1.6 times their size


# ---------------------------------------------------------------- glb
def surface(p, n, uv, colour, views, blob, places):
    """Lays one surface's arrays behind the others and returns its glTF attributes, its index accessor and how many triangles it has."""
    rows = np.concatenate([np.round(p, 5), np.round(n, 3), np.round(uv, 5), np.round(colour, 3)], 1).astype("f4")
    rows, index = np.unique(rows, axis=0, return_inverse=True)
    index = index.reshape(-1, 3)
    index = index[(index[:, 0] != index[:, 1]) & (index[:, 1] != index[:, 2]) & (index[:, 0] != index[:, 2])].ravel()
    level = np.clip(rows[:, 8:] * 65535, 0, 65535).astype("<u2")
    colour = np.concatenate([level, level, level] if level.shape[1] == 1 else [level], 1)
    colour = np.concatenate([colour, np.full((len(rows), 1), 65535, "<u2")], 1)
    index = index.astype("<u2" if len(rows) < 65536 else "<u4")
    first = len(places)
    for a, kind, shape, target in ((rows[:, :3], 5126, "VEC3", 34962), (rows[:, 3:6], 5126, "VEC3", 34962), (rows[:, 6:8], 5126, "VEC2", 34962),
                                   (colour, 5123, "VEC4", 34962), (index, 5123 if index.dtype == "<u2" else 5125, "SCALAR", 34963)):
        raw = a.astype(a.dtype.newbyteorder("<")).tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        place = {"bufferView": len(views) - 1, "componentType": kind, "count": len(a), "type": shape}
        if kind == 5123 and shape == "VEC4":
            place["normalized"] = True
        places.append(place)
        blob += raw + b"\0" * (-len(raw) % 4)
    places[first]["min"], places[first]["max"] = [[float(v) for v in f(rows[:, :3], axis=0)] for f in (np.min, np.max)]
    return {"POSITION": first, "NORMAL": first + 1, "TEXCOORD_0": first + 2, "COLOR_0": first + 3}, first + 4, len(index) // 3


def write(name, thing):
    import garden
    import herbs
    import smithy
    import tavern
    import yard
    own_materials = garden.MATERIALS | yard.MATERIALS | herbs.MATERIALS | smithy.MATERIALS | tavern.MATERIALS
    views, blob, places, primitives, materials, counts = [], bytearray(), [], [], [], []
    surfaces = {}
    if thing.parts:
        p, n, uv, tone = thing.join()
        surfaces["village_props"] = (p * UNIT.get(name, 1.0), n, uv, tone[:, None])
    for own, parts in thing.more.items():
        surfaces[own] = tuple(np.concatenate([part[k] for part in parts]) for k in range(4))
    for own, arrays in surfaces.items():
        attributes, index, count = surface(*arrays, views, blob, places)
        primitives.append({"attributes": attributes, "indices": index, "material": len(materials)})
        materials.append({"name": own})
        counts.append(count)
    doc = {"asset": {"version": "2.0", "generator": "tools/forge/props/props.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": name, "mesh": 0}],
           "meshes": [{"name": name, "primitives": primitives}],
           "materials": materials, "accessors": places, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".glb")
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(head) + 8 + len(blob)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    if not os.path.exists(path + ".import"):
        like = open(LIKE, encoding="utf-8").read()
        like = re.sub(r"^(uid|path|dest_files)=.*\n", "", like, flags=re.M).replace("props/wattle_fence_a", "props/village/" + name)
        block = like[like.index('"mood_timber"'):]
        block = block[:block.index("}") + 1]
        like = like.replace(block, ",\n".join(block.replace("mood_timber", own).replace("res://assets/forged/materials/mat_timber.tres", own_materials.get(own, MATERIAL)) for own in surfaces))
        open(path + ".import", "w", encoding="utf-8", newline="\n").write(like)
    lo, hi = (f([places[p["attributes"]["POSITION"]][k] for p in primitives], axis=0) for f, k in ((np.min, "min"), (np.max, "max")))
    print("%-20s %6d triangles %s %s .. %s  %d kB" % (name, sum(counts), counts, np.round(lo, 2), np.round(hi, 2), os.path.getsize(path) // 1000), flush=True)


def main(names):
    global PIECE, COUNT
    from garden import GARDEN                      # both need this file's helpers
    from herbs import HERBS
    from room import ROOM
    from smithy import SMITHY
    from tavern import TAVERN
    from yard import YARD
    THINGS.update(ROOM | {"pillory": pillory} | GARDEN | YARD | HERBS | SMITHY | TAVERN | {"straw_clump": straw_clump})     # new ones at the very end, or those behind them are made differently
    kept = np.load(PIECES)
    PIECE = {name: tuple(kept[name + "/" + part].astype(float) for part in ("p", "n", "uv")) for name in {k.split("/")[0] for k in kept.files}}
    COUNT = {}
    for name in PIECE:
        kind, _, number = name.rpartition("_")
        if number.isdigit():
            COUNT[kind] = COUNT.get(kind, 0) + 1
    for k, (name, make) in enumerate(THINGS.items()):
        if names and name not in names:
            continue
        t = Thing([k, 77])
        make(t)
        write(name, t)


if __name__ == "__main__":
    sys.modules["props"] = sys.modules[__name__]        # room.py and garden.py ask for this very one
    main(sys.argv[1:])
