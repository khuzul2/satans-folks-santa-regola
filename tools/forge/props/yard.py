"""What hangs and leans about the village: rake and pitchfork, the signs of the inn and the smithy, the milestones, the charcoal heap, the pegs by the inn's door
with a wet cloak and a satchel, the chamber pot and broken crocks. Wood, clay and rope are made of props.py's pieces; iron, stone, wool and leather are surfaces
of their own that need no picture laid on them (their shaders look from three sides). Written by props.py, which reads this file."""
import math
import os
import sys

import numpy as np

import props
from garden import earth, more, shard, sheet_of, value
from props import rod, turn

MATS = "res://assets/forged/materials/%s.tres"
IRON, STONE, WOOL, LEATHER = "yard_iron", "yard_stone", "yard_wool", "yard_leather"
MATERIALS = {IRON: MATS % "mat_inn_iron", STONE: MATS % "mat_grave_stone", WOOL: MATS % "mat_yard_wool", LEATHER: MATS % "mat_yard_leather"}
UP = np.array([0.0, 1.0, 0.0])


# ---------------------------------------------------------------------------------------------------------------- iron
def outward(p, n, uv, rgb, middle):
    """The same triangles with their faces turned away from `middle` (a point for each corner)."""
    if np.sum(n * (p - middle)) < 0:
        n = -n
    tri = p.reshape(-1, 3, 3)
    turned = np.einsum("ij,ij->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), n.reshape(-1, 3, 3).sum(1)) < 0
    order = np.arange(len(p)).reshape(-1, 3)
    order[turned] = order[turned][:, ::-1]
    order = order.ravel()
    return p[order], n[order], uv[order], rgb[order]


def bar(t, path, wide, thick=None, own=IRON, sides=8, square=3.5, side=None, tone=0.5, closed=False, rough=0.02):
    """A forged bar along `path`: `wide` and `thick` are half its section at each point, `square` how sharp its edges are (2 is round), `side` where its width lies."""
    path = np.asarray(path, float)
    count = len(path)
    wide = np.broadcast_to(np.asarray(wide, float), (count,))
    thick = wide if thick is None else np.broadcast_to(np.asarray(thick, float), (count,))
    way = np.roll(path, -1, 0) - np.roll(path, 1, 0) if closed else np.gradient(path, axis=0)
    way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
    if side is None:
        side = np.array([0.0, 1, 0]) if abs(way[:, 1]).mean() < 0.8 else np.array([1.0, 0, 0])
    a = np.cross(np.cross(way, np.broadcast_to(np.asarray(side, float), way.shape)), way)
    a /= np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-9)
    b = np.cross(way, a)
    u = np.arange(sides + 1) * 2 * math.pi / sides + math.pi / sides
    c, s = np.cos(u), np.sin(u)
    far = (np.abs(c) ** square + np.abs(s) ** square) ** (-1 / square)
    hammered = 1 + rough * t.rng.normal(0, 1, (count, sides + 1))
    hammered[:, -1] = hammered[:, 0]
    ring = path[:, None] + a[:, None] * (wide[:, None] * c * far * hammered)[..., None] + b[:, None] * (thick[:, None] * s * far * hammered)[..., None]
    if closed:
        ring = np.concatenate([ring, ring[:1]])
        middle = np.concatenate([path, path[:1]])
    else:                                                               # its ends: drawn in to a point in the middle of the face
        ends = [path[:1] - way[:1] * 0.15 * thick[0], path[-1:] + way[-1:] * 0.15 * thick[-1]]
        ring = np.concatenate([np.repeat(ends[0][:, None], sides + 1, 1), ring[:1], ring, ring[-1:], np.repeat(ends[1][:, None], sides + 1, 1)])
        middle = np.concatenate([path[:1] + way[:1] * 0.5 * thick[0], path[:1], path, path[-1:], path[-1:] - way[-1:] * 0.5 * thick[-1]])
    rgb = np.full(ring.shape, tone)
    grid = ring
    p, n, uv, k = sheet_of(grid, np.zeros(ring.shape[:2] + (2,)), rgb)
    at = np.argmin(np.linalg.norm(p[:, None] - middle[None], axis=2), axis=1)
    out = np.einsum("ij,ij->i", n, p - middle[at]) < 0
    n = np.where(out[:, None], -n, n)
    more(t, own, *outward(p, n, uv, k, middle[at]))


def chain(t, top, foot, link=0.040, r=0.0032):
    """Forged links from `top` to `foot`, every other one turned a quarter."""
    top, foot = np.asarray(top, float), np.asarray(foot, float)
    way = foot - top
    long = np.linalg.norm(way)
    way /= long
    count = max(2, int(round(long / (link - 4 * r + 0.004))))
    step = long / count
    a = np.arange(12) * 2 * math.pi / 12
    x = np.cross(way, (0.05, 0.1, 1.0))
    x /= np.linalg.norm(x)
    z = np.cross(way, x)
    for i in range(count):
        side = x if i % 2 else z
        middle = top + way * step * (i + 0.5)
        half = 0.5 * step + 1.6 * r
        bend = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.8
        ring = middle + way * (half * np.cos(a))[:, None] + side * (0.30 * link * bend)[:, None]
        bar(t, ring, r, sides=5, square=2.0, side=np.cross(way, side), closed=True, rough=0.03)


def plate(t, outline, thick, middle, right, up, own=IRON, tone=0.5, bevel=0.0025, holes=()):
    """A flat piece cut out along `outline` (points of right and up), `thick` through, its edges hammered round."""
    from shapely.geometry import Polygon
    from shapely.ops import triangulate
    right, up = np.asarray(right, float), np.asarray(up, float)
    out = np.cross(right, up)
    whole = Polygon(outline, holes)
    inner = whole.buffer(-bevel)
    parts = [inner] if inner.geom_type == "Polygon" else list(inner.geoms)
    place = lambda q, h: np.asarray(middle, float) + np.outer(q[:, 0], right) + np.outer(q[:, 1], up) + np.outer(h, out)
    for part in parts:
        rings = [np.array(part.exterior.coords)] + [np.array(r.coords) for r in part.interiors]
        tri = [np.array(q.exterior.coords)[:3] for q in triangulate(part) if part.buffer(1e-7).contains(q)]
        flat = np.concatenate(tri) if tri else np.zeros((0, 2))
        for face in (1, -1):
            p = place(flat, np.full(len(flat), face * 0.5 * thick))
            n = np.repeat(out[None] * face, len(p), 0)
            more(t, own, *outward(p, n, np.zeros((len(p), 2)), np.full((len(p), 3), tone), p - n))
        for ring in rings:
            edge = np.roll(ring[:-1], -1, 0) - np.roll(ring[:-1], 1, 0)
            edge = np.stack([edge[:, 1], -edge[:, 0]], 1)
            edge /= np.maximum(np.linalg.norm(edge, axis=1, keepdims=True), 1e-9)
            if not part.contains(props_point(ring[0] - edge[0] * 1e-5)):
                edge = -edge
            edge = np.concatenate([edge, edge[:1]])
            steps = ((0.0, 0.5), (1.0, 0.5 - bevel / thick), (1.0, -0.5 + bevel / thick), (0.0, -0.5))
            grid = np.stack([place(ring + edge * bevel * a, np.full(len(ring), h * thick)) for a, h in steps])
            p, n, uv, c = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.full(grid.shape, tone))
            away = np.concatenate([np.outer(edge[:, 0], right) + np.outer(edge[:, 1], up)] * 1)
            near = np.argmin(np.linalg.norm(p[:, None] - place(ring, np.zeros(len(ring)))[None], axis=2), axis=1)
            flip = np.einsum("ij,ij->i", n, away[near]) < 0
            n = np.where(flip[:, None], -n, n)
            more(t, own, *outward(p, n, uv, c, p - away[near] * 0.01))


def props_point(q):
    from shapely.geometry import Point
    return Point(q)


def smooth(points, count):
    """A curve through `points`, `count` places on it at even distances."""
    from scipy.interpolate import CubicSpline
    points = np.asarray(points, float)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]
    return CubicSpline(s, points)(np.linspace(0, s[-1], count))


# ---------------------------------------------------------------------------------------------------------------- tools that lean at a wall
def tool_rake(t):
    """A hay rake of ash: a split handle, a head with wooden teeth, two of them gone. It leans to -Z with its head up."""
    lean = turn(-5, 0, 0)
    at = lambda x, y, z: lean @ np.array([x, y, z], float)
    rng = t.rng
    y = np.linspace(0, 1.70, 8)
    rod(t, [at(0.006 * math.sin(3 * h), h, 0.010 * math.sin(2.1 * h)) for h in y], 0.0165 + 0.002 * np.cos(y * 4), 0.56, sides=7)
    for way in (-1, 1):                                                # the handle's fork that holds the head
        rod(t, [at(0, 1.42, 0.012 * way * 0), at(0.045 * way, 1.55, 0.0), at(0.105 * way, 1.695, 0.0)], [0.009, 0.0095, 0.008], 0.52, sides=5)
    t.bar(at(0, 1.70, 0), lean @ turn(rng.normal(0, 2), 0, 1.2), (0.62, 0.042, 0.034), 0.50, kind="post")
    for i in range(9):
        if i in (2, 7):
            continue
        x = -0.27 + 0.0675 * i
        a = at(x, 1.70, 0.028)
        b = at(x + rng.normal(0, 0.004), 1.70 - 0.004, -0.014)
        rod(t, [b, a, at(x + rng.normal(0, 0.006), 1.70 - 0.012 + rng.normal(0, 0.004), 0.092 + rng.normal(0, 0.006))], [0.0068, 0.0064, 0.0038], 0.60, sides=5)


def tool_pitchfork(t):
    """Two forged tines on a handle worn thin where the hands go. It leans to -Z, tines up."""
    lean = turn(-3.6, 0, 0)
    at = lambda x, y, z: lean @ np.array([x, y, z], float) + (0, 0, 0.085)
    y = np.linspace(0, 1.36, 8)
    rod(t, [at(0.010 * math.sin(2.4 * h), h, 0.008 * math.sin(3 * h)) for h in y], 0.0185 - 0.0025 * np.exp(-((y - 0.85) / 0.25) ** 2), 0.50, sides=8)
    bar(t, [at(0.010 * math.sin(2.4 * h), h, 0.008 * math.sin(3 * h)) for h in np.linspace(1.20, 1.40, 6)], [0.0215, 0.0205, 0.0202, 0.0195, 0.018, 0.013], square=2.0, sides=10)
    bar(t, [at(-0.004, h, 0.0) for h in (1.38, 1.43, 1.47)], [0.012, 0.0095, 0.0105], square=2.4)
    for way in (-1, 1):
        line = smooth([(0.0, 1.462, 0.0), (0.055 * way, 1.470, 0.0), (0.098 * way, 1.515, 0.002), (0.100 * way, 1.62, 0.012), (0.090 * way, 1.80, 0.030), (0.086 * way, 1.88, 0.034)], 14)
        bar(t, [at(*q) for q in line], np.linspace(0.0085, 0.0022, 14), sides=6, square=2.3)


# ---------------------------------------------------------------------------------------------------------------- signs: +Z is out of the wall
def bracket(t, long=1.0):
    """The smith's arm for a sign: a plate on the wall, a square bar with its end rolled up, a strut that curls below it."""
    bar(t, [(0, 0.17, 0.004), (0, 0.10, 0.004), (0, -0.40, 0.004), (0, -0.47, 0.004)], [0.012, 0.024, 0.024, 0.011], 0.005, side=(1, 0, 0), sides=8, square=5)
    for y in (0.11, -0.12, -0.38):
        bar(t, [(0, y, 0.004), (0, y, 0.015)], [0.011, 0.007], sides=6, square=2.2)
    curl = [(0, 0.030 * math.sin(a) * (1 - a / 9) + 0.034, long + 0.030 * math.cos(a) * (1 - a / 9)) for a in np.linspace(-1.5, 4.6, 12)]
    line = np.concatenate([[(0, 0, 0.0), (0, 0, 0.2), (0, 0.002, 0.5), (0, 0.001, 0.8)], curl])
    bar(t, line, np.r_[0.0125, 0.0120, 0.0115, 0.0110, np.linspace(0.0105, 0.004, 12)], sides=8, square=5)
    strut = smooth([(0, -0.37, 0.012), (0, -0.33, 0.12), (0, -0.20, 0.28), (0, -0.06, 0.44), (0, -0.012, 0.56)], 14)
    bar(t, strut, np.linspace(0.0095, 0.0075, 14), sides=8, square=5)
    for (cy, cz, r0, a0, a1) in ((-0.083, 0.074, 0.070, 1.57, 8.6), (-0.302, 0.060, 0.048, -1.57, -8.4)):       # two scrolls that fill the corner
        a = np.linspace(a0, a1, 26)
        r = r0 * np.linspace(1.0, 0.16, 26)
        bar(t, np.stack([0 * a, cy + r * np.sin(a), cz + r * np.cos(a)], 1), np.linspace(0.0062, 0.0036, 26), sides=6, square=4)


def ring_on(t, z, y=0.0, r=0.022):
    a = np.arange(14) * 2 * math.pi / 14
    bar(t, np.stack([r * np.cos(a), y - 0.004 + r * np.sin(a), 0 * a + z], 1), 0.0038, sides=6, square=2, side=(0, 0, 1), closed=True)


def sign_inn(t):
    """A board of three planks between two iron bands on two chains, and on each face a tankard beaten out of sheet iron."""
    rng = t.rng
    bracket(t)
    for z, slack in ((0.30, 0.0), (0.85, 0.006)):
        ring_on(t, z)
        chain(t, (0, -0.024, z), (0, -0.335 - slack, z))
    tilt = turn(-0.8, 0, 1.4)
    at = lambda x, y, z: np.array([0, -0.62, 0.575]) + tilt @ np.array([x, y, z], float)
    for i, (y, high) in enumerate(((0.176, 0.178), (-0.004, 0.176), (-0.182, 0.172))):
        t.bar(at(rng.normal(0, 0.0015), y, rng.normal(0, 0.006)), tilt @ turn(rng.normal(0, 0.5), 0, rng.normal(0, 0.8)), (0.040 + rng.normal(0, 0.002), high, 0.80 + rng.normal(0, 0.012)),
              (0.33, 0.28, 0.24)[i], kind="plank")
    for z in (-0.275, 0.275):                                             # bands round the board, drawn up into the eyes the chains hold
        band = [at(0.024, -0.274, z), at(0.024, 0.0, z), at(0.024, 0.268, z), at(0.0, 0.281, z), at(-0.024, 0.268, z), at(-0.024, 0.0, z), at(-0.024, -0.274, z), at(0.0, -0.282, z)]
        bar(t, band, 0.017, 0.0032, side=tilt @ np.array([0, 0, 1.0]), sides=8, square=6, closed=True)
        ring_on(t, 0.575 + z, -0.335 + 0.018, 0.018)
        for y in (0.18, 0.0, -0.18):
            for way in (-1, 1):
                bar(t, [at(0.026 * way, y, z), at(0.035 * way, y, z)], [0.0085, 0.0050], sides=6, square=2.2)
    for way in (-1, 1):
        x0 = 0.0245 * way
        right, up = tilt @ np.array([0, 0, 1.0]), tilt @ UP
        body = [(-0.105, -0.165), (0.080, -0.165), (0.086, -0.150), (0.070, 0.095), (0.078, 0.108), (0.060, 0.120), (-0.085, 0.120), (-0.103, 0.108), (-0.095, 0.095), (-0.111, -0.150)]
        plate(t, body, 0.006, at(x0, 0, 0), right, up)
        for y, half, wide in ((-0.135, 0.099, 0.0085), (-0.03, 0.093, 0.0065), (0.075, 0.087, 0.0065)):          # its hoops
            z = np.linspace(-half - 0.012, half - 0.018, 7)
            bar(t, [at(x0 + way * (0.004 + 0.004 * (1 - ((q + 0.015) / half) ** 2)), y, q) for q in z], wide, 0.0030, side=up, sides=6, square=4)
        handle = smooth([(0.070, 0.082), (0.118, 0.090), (0.150, 0.050), (0.148, -0.030), (0.118, -0.085), (0.078, -0.105)], 16)
        bar(t, [at(x0 + 0.002 * way, q[1], q[0]) for q in handle], np.linspace(0.0125, 0.0085, 16), 0.0045, side=np.cross(way * np.array([1.0, 0, 0]), (0, 0.3, 1)), sides=6, square=4)
        foam = [(-0.112, 0.118), (0.084, 0.118), (0.092, 0.136), (0.070, 0.152), (0.040, 0.150), (0.016, 0.170), (-0.024, 0.163), (-0.052, 0.173), (-0.085, 0.156), (-0.114, 0.150), (-0.122, 0.132)]
        plate(t, foam, 0.010, at(x0 + 0.001 * way, 0, 0), right, up, bevel=0.004)


def sign_smith(t):
    """A horseshoe for a giant on two chains, and his hammer hung through it."""
    bracket(t)
    middle = np.array([0.0, -0.60, 0.575])
    a = np.radians(np.linspace(-222, 42, 30))
    r = 0.205 * (1 + 0.10 * np.clip((np.abs(np.degrees(a) + 90) - 80) / 52, 0, 1) ** 1.5 * -1)
    line = middle + np.stack([0 * a + 0.002 * np.sin(a * 3), 1.10 * r * np.sin(a), r * np.cos(a)], 1)
    off = np.abs(np.degrees(a) + 90) / 132
    wide = 0.043 - 0.016 * off ** 1.6
    wide[[0, -1]] *= 0.72
    side = middle - line
    side[:, 0] = 0
    bar(t, line, wide, 0.0115, side=side / np.linalg.norm(side, axis=1, keepdims=True), sides=12, square=4.5, rough=0.03)
    for q in (-52, -36, -20, 20, 36, 52):                                  # nails left in their holes, in the groove
        b = math.radians(q - 90)
        p = middle + np.array([0, 1.10 * 0.212 * math.sin(b), 0.212 * math.cos(b)])
        for way in (-1, 1):
            bar(t, [p + (0.010 * way, 0, 0), p + (0.0165 * way, 0, 0)], [0.0088, 0.0058], sides=5, square=4)
    for k, z in ((0, 0.30), (-1, 0.85)):
        end = line[k] + np.array([0, -0.012, 0])
        ring_on(t, z)
        chain(t, (0, -0.024, z), end + (0, 0.028, 0))
        c = np.arange(12) * 2 * math.pi / 12
        bar(t, np.stack([0.020 * np.cos(c), end[1] + 0.004 + 0.026 * np.sin(c), 0 * c + end[2]], 1), 0.0040, sides=6, square=2, side=(0, 0, 1), closed=True)
    ring_on(t, 0.575)
    chain(t, (0, -0.024, 0.575), (0, -0.375, 0.578))
    tilt = turn(4, 0, 3)
    at = lambda x, y, z: np.array([0, -0.40, 0.578]) + tilt @ np.array([x, y, z], float)
    y = np.linspace(0.02, -0.36, 7)
    rod(t, [at(0.002 * math.sin(20 * q), q, 0.003 * math.sin(13 * q)) for q in y], [0.0125, 0.0135, 0.0145, 0.0150, 0.0145, 0.0140, 0.0125], 0.36, sides=7)
    c = np.arange(12) * 2 * math.pi / 12
    bar(t, [at(0.016 * math.cos(q), 0.022 + 0.018 * math.sin(q), 0) for q in c], 0.0036, sides=5, square=2, side=(0, 0, 1), closed=True)
    z = np.array([-0.092, -0.086, -0.045, -0.030, 0.028, 0.040, 0.078, 0.112])
    bar(t, [at(0, -0.335, q) for q in z], [0.026, 0.031, 0.029, 0.026, 0.026, 0.025, 0.017, 0.008], [0.026, 0.031, 0.029, 0.027, 0.027, 0.026, 0.024, 0.022], side=UP, sides=12, square=5, rough=0.012)


# ---------------------------------------------------------------------------------------------------------------- the milestone
def milestone(t):
    """A stone hewn long ago: a cross cut into its head, three strokes below for the miles, a corner gone, its foot sunk in."""
    from skimage import measure
    sys.path.insert(0, os.path.join(props.ROOT, "tools/forge/houses"))
    from mesh import fbm, noise
    step = 0.0085
    lo, hi = np.array([-0.32, -0.16, -0.24]), np.array([0.32, 1.16, 0.24])
    n = np.ceil((hi - lo) / step).astype(int) + 1
    g = np.stack(np.meshgrid(*[lo[i] + step * np.arange(n[i]) for i in range(3)], indexing="ij"), -1)
    lean = turn(1.5, 0, 2.6)

    def field(p):
        q = p @ lean
        x, y, z = q[..., 0], q[..., 1], q[..., 2]
        half = 0.205 + 0.020 * np.clip((0.35 - y) / 0.35, 0, 1.3) + 0.008 * np.sin(y * 5)
        deep = 0.118 + 0.026 * np.clip((0.45 - y) / 0.45, 0, 1.3)
        head = np.where(y > 0.84, np.hypot(x, np.maximum(y - 0.84, 0)), np.abs(x)) - half
        a, b = head + 0.030, np.abs(z) - deep + 0.030
        d = np.minimum(np.maximum(a, b), 0) + np.hypot(np.maximum(a, 0), np.maximum(b, 0)) - 0.030
        d = d + 0.016 * fbm(x * 5 + 3 + z * 2, y * 5 - z * 3, 21) + 0.0065 * noise(x * 26 + z * 17, y * 26 - z * 9, 22) + 0.0028 * noise(x * 70 + z * 40, y * 70 + z * 31, 23)
        d = np.maximum(d, (x * 0.80 + y * 0.52 + z * 0.30 - 0.625) + 0.018 * noise(y * 14, z * 14 + x * 6, 24))                           # the corner that broke off
        d = np.maximum(d, -(np.hypot(np.maximum(np.abs(x + 0.23) - 0.01, 0), np.hypot(y - 0.33, z - 0.13)) - 0.050))                          # and a flake from its edge
        cut = np.minimum(np.maximum(np.abs(x + 0.006) - 0.0165 - 0.07 * np.abs(y - 0.76) * 0.3, np.abs(y - 0.745) - 0.152),
                         np.maximum(np.abs(y - 0.795 - 0.03 * x) - 0.0165 - 0.05 * np.abs(x) * 0.3, np.abs(x) - 0.100))
        for k, (mid, tall) in enumerate(((-0.070, 0.088), (0.004, 0.094), (0.072, 0.082))):
            cut = np.minimum(cut, np.maximum(np.abs(x - mid - 0.05 * (y - 0.42) * (k - 1)) - 0.0125, np.abs(y - 0.425) - tall))
        wedge = np.maximum(cut + 0.55 * (deep - z), deep - 0.020 + 0.006 * noise(x * 12, y * 12, 25) - z)
        return np.maximum(d, -wedge)

    whole = np.array([field(part) for part in g])
    p, tri, _, _ = measure.marching_cubes(whole, 0.0, spacing=(step,) * 3)
    from goat_skull import thinned
    p, tri = thinned(p + lo, tri, 0.115)
    e = 0.004
    nor = np.stack([field(p + e * np.eye(3)[i]) - field(p - e * np.eye(3)[i]) for i in range(3)], 1)
    nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
    open_ = np.ones(len(p))
    for far, w in ((0.010, 0.40), (0.022, 0.35), (0.05, 0.25)):
        open_ -= w * np.clip(1 - field(p + nor * far) / far, 0, 1)
    tone = 0.60 * np.clip(open_, 0.05, 1) ** 1.5 * (1 + 0.22 * noise(p[:, 0] * 9 + 2, p[:, 1] * 9 + p[:, 2] * 7, 31))
    tone *= 0.62 + 0.38 * np.clip(p[:, 1] / 0.30, 0, 1)                                              # damp from the ground
    lichen = np.clip((fbm(p[:, 0] * 13 + p[:, 2] * 9, p[:, 1] * 13 - p[:, 2] * 6, 32) - 0.16) / 0.10, 0, 1) * np.clip(p[:, 1] / 0.4, 0, 1)
    tone += 0.20 * lichen * np.clip(open_, 0, 1)
    at = tri.ravel()
    faces = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    back = np.einsum("ij,ij->i", faces, nor[tri].sum(1)) < 0
    tri[back] = tri[back][:, ::-1]
    at = tri.ravel()
    more(t, STONE, p[at], nor[at], np.zeros((len(at), 2)), np.repeat(np.clip(tone, 0.04, 1)[at][:, None], 3, 1))


# ---------------------------------------------------------------------------------------------------------------- charcoal, crocks
def coal_heap(t):
    """What the smith burns: charcoal from the forest, split billets gone black, in their own dust."""
    rng = t.rng
    high = lambda x, z: -0.045 + 0.24 * np.exp(-((np.hypot(x * 0.92, z) / 0.36) ** 2.0)) + 0.045 * np.exp(-(((x - 0.33) / 0.2) ** 2 + ((z - 0.2) / 0.2) ** 2))
    earth(t, (0.66, 0.60), high, step=0.05, tone=0.13)
    for i in range(112):
        far = 0.62 * math.sqrt(rng.uniform(0, 1)) if i > 70 else abs(rng.normal(0, 0.27))
        a = rng.uniform(0, 2 * math.pi)
        x, z = far * math.cos(a), far * math.sin(a)
        long = rng.uniform(0.045, 0.135) * (0.7 if far > 0.45 else 1.0)
        wide = long * rng.uniform(0.30, 0.55)
        lie = float(high(x, z))
        if lie < -0.03:
            lie = -0.006
        t.bar((x, lie + 0.30 * wide, z), turn(rng.normal(0, 24), rng.uniform(0, 360), rng.normal(0, 24)), (long, wide * rng.uniform(0.6, 1.0), wide), rng.uniform(0.045, 0.13),
              kind="post" if rng.uniform() < 0.6 else "board")


def chamber_pot(t):
    t.put("pot", (0, 0, 0), turn(0, 40, 0), 0.40, (0.72, 0.86, 0.80))


def crockery_shards(t):
    """A crock that fell: its side in bits, a piece of the rim still standing."""
    rng = t.rng
    for i in range(13):
        a, far = 2.399 * i + rng.normal(0, 0.3), 0.31 * math.sqrt((i + 0.4) / 13)
        shard(t, (far * math.cos(a), 0.010 + 0.006 * (i % 2), far * math.sin(a)), rng.uniform(0.026, 0.050) + 0.030 * (i in (2, 6, 11)))


# ---------------------------------------------------------------------------------------------------------------- the pegs by the door: +Z is into the room
def hung(t, peg, high, half, folds, seed, own=WOOL, deep=0.10, tone=0.5, start=0.03, uneven=0.05):
    """Cloth hung from one point: gathered at the peg, falling in folds that run together above and open below, its back to the wall."""
    rng = np.random.default_rng(seed)
    v = np.r_[0, np.linspace(0.03, 1, 25) ** 1.15]
    c = np.linspace(-1, 1, 65)
    phase = rng.uniform(0, 6, 4)
    grid = np.zeros((len(v), len(c), 3))
    tones = np.zeros((len(v), len(c)))
    hem = uneven * (np.sin(c * 2.2 + phase[0]) + 0.5 * np.sin(c * 5.1 + phase[1])) - 0.10 * high * np.abs(c) ** 3 * 0.6
    for i, s in enumerate(v):
        w = start + (half - start) * (1 - math.exp(-3.1 * s)) / (1 - math.exp(-3.1))
        d = 0.018 + deep * min(1.0, s * 2.6) ** 0.7 * (1 - 0.20 * s)
        u = c * 1.75                                                   # round the front from one side at the wall to the other
        run = c * folds * math.pi + 0.55 * np.sin(c * 3 + phase[2]) + 0.35 * s * np.sin(c * 4 + phase[3])
        deepen = np.clip(s * 3.2, 0, 1) ** 0.8
        fold = np.cos(run) * (0.80 + 0.20 * np.sin(c * 7 + phase[1])) + 0.28 * np.cos(2 * run + 0.9)
        amp = 0.026 * deepen * (0.7 + 0.5 * s)
        x = np.sin(u) / math.sin(1.571) * w * (1 + 0.05 * np.sin(s * 5 + phase[0])) + amp * 0.65 * np.sin(run) + 0.018 * s * math.sin(s * 3 + phase[2])
        z = 0.014 + np.maximum(np.cos(u * 0.90), 0) * d + amp * fold * np.clip(1.6 - np.abs(c), 0.35, 1)
        y = -s * high * (1 + (hem / high) * s) - 0.030 * (1 - math.exp(-s * 14)) * np.abs(c)
        grid[i] = np.stack([x, y, np.maximum(z, 0.006)], 1)
        tones[i] = tone * (0.74 + 0.22 * fold * deepen) * (1 - 0.34 * np.clip((s - 0.80) / 0.2, 0, 1) * (0.7 + 0.3 * np.sin(c * 9 + phase[3])))       # the hem dark with mud and wet
    p, n, uv, k = sheet_of(grid + np.asarray(peg, float), np.zeros(grid.shape[:2] + (2,)), np.repeat(tones[..., None], 3, 2), np.array([0, 0, 1.0]))
    more(t, own, p, n, uv, k)
    more(t, own, p.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) - n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) * 0.004, -n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3), uv,
         0.55 * k.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3))


def satchel(t, peg, middle):
    """A drover's bag: a sagging pouch, its flap with a strap and a horn button, the long strap over the peg."""
    m = np.asarray(middle, float)
    v, u = np.meshgrid(np.linspace(-math.pi / 2, math.pi / 2, 14), np.linspace(-math.pi, math.pi, 29), indexing="ij")
    power = lambda q, k: np.sign(q) * np.abs(q) ** k
    x = 0.132 * power(np.cos(v), 0.45) * power(np.cos(u), 0.50)
    y = 0.155 * power(np.sin(v), 0.60)
    z = 0.048 * power(np.cos(v), 0.60) * power(np.sin(u), 0.85)
    sag = 1 + 0.22 * np.clip(-y / 0.155, -0.6, 1)
    x, z = x * (1 + 0.07 * (sag - 1) / 0.22), z * sag + 0.050
    dent = 0.007 * value(x * 14 + 2, y * 14, 3.0) + 0.004 * value(x * 34, y * 30 + 5, 5.0)
    grid = np.stack([x, y - 0.010 * (x / 0.13) ** 2, z + dent * np.sin(u)], 2) + m
    tone = 0.42 + 0.09 * value(x * 9, y * 9, 8.0) - 0.12 * np.clip(-np.sin(v) - 0.6, 0, 1)
    p, n, uv, c = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.repeat(tone[..., None], 3, 2))
    centre = np.repeat((m + (0, 0, 0.050))[None], len(p), 0)
    flip = np.einsum("ij,ij->i", n, p - centre) < 0
    n = np.where(flip[:, None], -n, n)
    more(t, LEATHER, *outward(p, n, uv, c, centre))
    s, a = np.linspace(0, 1, 13), np.linspace(-1, 1, 19)                    # the flap over the front
    flap = np.zeros((13, 19, 3))
    for i, q in enumerate(s):
        half = 0.137 * (1 - 0.10 * q ** 3)
        long = 0.225 * (1 - 0.20 * np.abs(a) ** 3.5)
        fall = q * long
        zz = 0.022 + 0.081 * np.clip(fall / 0.062, 0, 1) ** 0.65 + 0.010 * np.sin(np.clip(fall / 0.2, 0, 1) * math.pi) + 0.006 * q * np.sin(a * 6 + 1)
        yy = 0.158 - np.maximum(fall - 0.045, 0) + 0.010 * np.sin(np.clip(fall / 0.06, 0, 1) * math.pi) - 0.008 * a ** 2
        flap[i] = np.stack([a * half, yy, zz * (1 - 0.18 * np.abs(a) ** 6)], 1)
    tone = 0.50 + 0.10 * value(flap[..., 0] * 9 + 4, flap[..., 1] * 9, 9.0) - 0.16 * np.clip(s[:, None] - 0.93, 0, 1) / 0.07
    p, n, uv, c = sheet_of(flap + m, np.zeros((13, 19, 2)), np.repeat(tone[..., None], 3, 2), np.array([0, 0.3, 1.0]))
    more(t, LEATHER, p, n, uv, c)
    more(t, LEATHER, p.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) - n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) * 0.004, -n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3), uv, 0.6 * c)
    band = [m + (0.0, h, 0.118 + g) for h, g in ((0.02, 0.000), (-0.05, 0.004), (-0.10, -0.004))]
    bar(t, band, 0.011, 0.0022, own=LEATHER, side=(1, 0, 0), sides=6, square=5, tone=0.36)
    bar(t, [m + (0.0, -0.062, 0.121), m + (0.0, -0.062, 0.131)], [0.0125, 0.0095], own=LEATHER, sides=8, square=2, tone=0.75)
    top = np.asarray(peg, float) + (0, 0.014, 0)
    for way in (-1, 1):
        side = m + (0.128 * way, 0.125, 0.050)
        path = smooth([top + (0, 0, 0.004 * way), top + (0.018 * way, -0.030, 0.002), 0.5 * (top + side) + (0.010 * way, 0.0, 0.004), side, side + (0.006 * way, -0.10, -0.004)], 14)
        bar(t, path, 0.0125, 0.0022, own=LEATHER, side=(0.25, 0, 1.0), sides=6, square=5, tone=0.40)


def wall_pegs(t):
    """A board with four pegs at a man's height: a cloak, a satchel, one peg bare and one broken off."""
    t.bar((0, 1.60, 0.002), turn(0, 0, 0.8), (1.02, 0.115, 0.030), 0.34, kind="plank")
    for i in range(4):
        x = -0.38 + 0.25 * i
        long = 0.030 if i == 0 else 0.105
        rod(t, [(x, 1.60, 0.010), (x, 1.606, 0.5 * long + 0.01), (x, 1.602 + 0.18 * long, long + 0.012)], [0.0115, 0.0105, 0.0125 if i else 0.009], 0.52, sides=7)
    hung(t, (-0.13, 1.628, 0.070 - 0.066), 1.02, 0.235, 4.4, 7, deep=0.118, tone=0.52)
    s, a = np.linspace(0, 1, 11), np.linspace(-1, 1, 25)                 # its hood, fallen forward over the peg
    hood = np.zeros((11, 25, 3))
    for i, q in enumerate(s):
        w = 0.040 + 0.092 * math.sin(min(1.0, q * 1.25) * math.pi / 2)
        fold = 0.010 * np.sin(a * 9 + 1.3 + q) * min(1.0, q * 2)
        hood[i] = np.stack([a * w + 0.012 * q, 0.012 - 0.30 * q * (1 - 0.28 * np.abs(a) ** 2.2), 0.030 + 0.116 * math.sin(min(1.0, 0.12 + q * 1.1) * math.pi / 2) * np.sqrt(np.clip(1 - 0.80 * a ** 2, 0, 1)) + fold], 1)
    tone = 0.50 + 0.10 * np.sin(a * 9 + 1.3)[None] - 0.14 * np.clip(s[:, None] - 0.88, 0, 1) / 0.12
    p, n, uv, c = sheet_of(hood + np.array([-0.13, 1.628, 0.002]), np.zeros((11, 25, 2)), np.repeat(np.broadcast_to(tone, (11, 25))[..., None], 3, 2), np.array([0, 0, 1.0]))
    more(t, WOOL, p, n, uv, c)
    more(t, WOOL, p.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) - n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) * 0.004, -n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3), uv, 0.45 * c)
    satchel(t, (0.37, 1.602, 0.080), (0.375, 1.22, 0.004))


# ---------------------------------------------------------------------------------------------------------------- benches, the stile
def bench_long(t):
    """A thick board, bent by the years, on four legs set through it: 2.7 m along X."""
    rng = t.rng
    t.bar((0, 0.452, 0), turn(0.6, 0, 0.5), (2.72, 0.072, 0.335), 0.42, kind="plank")
    for sx in (-1, 1):
        t.bar((0.98 * sx, 0.392, 0.0), turn(0, 90 + rng.normal(0, 2), 0), (0.300, 0.050, 0.105), t.tone(0.36, 0.03))
        for sz in (-1, 1):
            top = np.array([0.98 * sx, 0.487, 0.105 * sz])
            foot = np.array([(1.10 + rng.normal(0, 0.012)) * sx, -0.03, (0.205 + rng.normal(0, 0.010)) * sz])
            y = np.linspace(0, 1, 6)[:, None]
            rod(t, top * (1 - y) + foot * y + np.array([0.006, 0, 0.004]) * np.sin(y * 5), np.linspace(0.026, 0.030, 6), t.tone(0.38, 0.05), sides=7)


def stile(t):
    """A way over a fence that runs along X: two posts, a rail to swing the leg over, two worn steps and a pole to hold on to."""
    rng = t.rng
    for sx in (-0.7, 0.7):
        t.bar((sx, 0.46, 0.0), turn(rng.normal(0, 1.5), rng.uniform(0, 20), rng.normal(0, 1.5)), (0.115, 1.32, 0.115), t.tone(0.38, 0.04), kind="post")
    rod(t, [(-0.86, 0.945, 0.075), (-0.3, 0.955, 0.080), (0.3, 0.945, 0.078), (0.88, 0.960, 0.072)], [0.040, 0.041, 0.038, 0.034], 0.42, sides=7)
    t.bar((0.0, 0.525, 0.0), turn(2, 1, -1.0), (0.96, 0.055, 0.27), 0.46, kind="plank")
    t.bar((0.03, 0.245, 0.50), turn(-2, 4, 1.4), (0.90, 0.058, 0.28), 0.44, kind="plank")
    for x, z, high in ((-0.32, 0.0, 0.50), (0.32, 0.0, 0.50), (-0.30, 0.50, 0.22), (0.34, 0.51, 0.22)):
        t.bar((x, 0.5 * high - 0.08, z), turn(0, rng.uniform(-12, 12), rng.normal(0, 2)), (0.085, high + 0.16, 0.10), t.tone(0.36, 0.04), kind="post")
    y = np.linspace(-0.2, 1.40, 8)
    rod(t, [(0.60 + 0.02 * math.sin(h * 2), h, 0.40 + 0.015 * math.sin(3 * h)) for h in y], np.linspace(0.034, 0.024, 8), 0.40, sides=7)


# ---------------------------------------------------------------------------------------------------------------- the lanterns at the inn, the gate and the houses
def lantern_cage(t):
    """The iron of a hanging lantern round four panes 0.5 m high (build_inn.gd LANTERN_*, its middle at the origin): four corner posts, hoops, a cage of rods, a
    roof with a flue under a little hat, a sole with a drip. The panes are not here."""
    rng = t.rng
    low, high, foot, head = -0.25, 0.25, 0.134, 0.184
    half = lambda y: foot + (head - foot) * (y - low) / (high - low)
    for sx in (-1, 1):
        for sz in (-1, 1):
            y = np.linspace(low - 0.012, high + 0.012, 6)
            bar(t, [(sx * half(h), h, sz * half(h)) for h in y], 0.0125, side=(1, 0, 0), sides=8, square=4)
            bar(t, [(sx * (half(low) + 0.004), low - 0.012, sz * (half(low) + 0.004)), (sx * (half(low) + 0.012), low - 0.055, sz * (half(low) + 0.012)), (sx * (half(low) - 0.002), low - 0.088, sz * (half(low) - 0.002))],
                [0.0115, 0.0105, 0.006], sides=6, square=2.4)
    for y, tall, thick in ((low, 0.017, 0.0050), (low + 0.175, 0.0065, 0.0042), (high, 0.019, 0.0055)):        # hoops round the panes, bent at the corners
        q = half(y) + 0.009
        for k in range(4):
            b = turn(0, 90 * k, 0)
            line = [(x, y + 0.0015 * math.sin(9 * x + k), q + (0.0 if tall > 0.01 else 0.003)) for x in np.linspace(-q, q, 7)]
            bar(t, np.array(line) @ b.T, tall, thick, side=(0, 1, 0), sides=8, square=5)
            if tall > 0.01:
                for x in (-q + 0.028, q - 0.028):
                    rivet = np.array([(x, y, q + thick - 0.001), (x, y, q + thick + 0.004)])
                    bar(t, rivet @ b.T, [0.0065, 0.0040], sides=6, square=2)
    for k in range(4):                                                  # two rods before each pane, bowed out a little
        b = turn(0, 90 * k, 0)
        for x in (-0.36, 0.36):
            y = np.linspace(low, high, 7)
            bow = 0.010 + 0.010 * np.sin((y - low) / (high - low) * math.pi)
            line = np.stack([x * np.array([half(h) for h in y]) + 0.0015 * rng.normal(0, 1), y, np.array([half(h) for h in y]) + bow], 1)
            bar(t, line @ b.T, 0.0052, sides=6, square=2)
    # the sole, dished, with a drip below it
    plate(t, [(-foot - 0.03, -foot - 0.03), (foot + 0.03, -foot - 0.03), (foot + 0.03, foot + 0.03), (-foot - 0.03, foot + 0.03)], 0.008, (0, low - 0.018, 0), (1, 0, 0), (0, 0, 1))
    bar(t, [(0, low - 0.014, 0), (0, low - 0.035, 0), (0, low - 0.062, 0), (0, low - 0.092, 0), (0, low - 0.112, 0)], [0.060, 0.042, 0.016, 0.019, 0.004], sides=10, square=2)
    # the roof: four steep sides with a narrow brim
    rise = np.array([0.0, 0.07, 0.36, 0.70, 1.0])
    out = np.array([head + 0.034, head + 0.020, 0.146, 0.090, 0.043])
    up = high + 0.014 + 0.165 * rise
    a = np.arange(33) * 2 * math.pi / 32 + math.pi / 4
    square = lambda k: np.stack([np.cos(a), np.sin(a)], 1) * (np.abs(np.cos(a)) ** k + np.abs(np.sin(a)) ** k)[:, None] ** (-1 / k)
    rings = np.stack([np.c_[square(14 - 11 * r)[:, 0] * o * (1 + 0.006 * np.sin(5 * a + 3 * r)), np.full(33, h) + 0.004 * np.sin(3 * a + 1) * (1 - r), square(14 - 11 * r)[:, 1] * o] for r, o, h in zip(rise, out, up)])
    tone = 0.50 - 0.10 * rise[:, None, None] * np.ones((1, 33, 3))      # soot towards the flue
    middle = lambda p: np.c_[np.zeros(len(p)), p[:, 1] - 0.05, np.zeros(len(p))]
    p, n, uv, c = sheet_of(rings, np.zeros(rings.shape[:2] + (2,)), tone)
    more(t, IRON, *outward(p, n, uv, c, middle(p)))
    under = rings - np.array([0, 0.007, 0])
    p, n, uv, c = sheet_of(under, np.zeros(rings.shape[:2] + (2,)), tone * 0.7)
    p, n, uv, c = outward(p, n, uv, c, middle(p))
    flip = np.arange(len(p)).reshape(-1, 3)[:, ::-1].ravel()
    more(t, IRON, p[flip], -n[flip], uv[flip], c[flip])
    eave = rings[0][:-1] - np.array([0, 0.004, 0])
    bar(t, eave, 0.0060, 0.0050, side=(0, 1, 0), sides=6, square=2.5, closed=True)
    for k in range(4):                                                  # the seams where the roof's sheets are folded over each other
        b = turn(0, 90 * k + 45, 0)
        line = np.stack([np.zeros(5), up + 0.002, out * np.array([1.355, 1.34, 1.31, 1.22, 1.05])], 1)
        bar(t, line @ b.T, 0.0060, 0.0045, side=(1, 0, 0), sides=6, square=2.4)
    top = up[-1]
    bar(t, [(0, top - 0.010, 0), (0, top + 0.008, 0), (0, top + 0.040, 0)], [0.046, 0.040, 0.038], sides=12, square=2, tone=0.34)
    for i in range(6):                                                  # the hat stands on six pegs, the smoke goes out between them
        a1 = i * math.pi / 3
        bar(t, [(0.033 * math.cos(a1), top + 0.036, 0.033 * math.sin(a1)), (0.034 * math.cos(a1), top + 0.062, 0.034 * math.sin(a1))], 0.0045, sides=5, square=2, tone=0.36)
    bar(t, [(0, top + 0.058, 0), (0, top + 0.063, 0), (0, top + 0.083, 0), (0, top + 0.101, 0), (0, top + 0.112, 0)], [0.050, 0.060, 0.041, 0.016, 0.011], sides=12, square=2, tone=0.42)
    a = np.arange(14) * 2 * math.pi / 14
    bar(t, np.stack([0.030 * np.cos(a), top + 0.139 + 0.030 * np.sin(a), np.zeros(14)], 1), 0.0052, side=(0, 0, 1), sides=6, square=2, closed=True)


def lantern_link(t):
    """One link of the chain it hangs on: 0.062 m further on hangs the next, turned a quarter."""
    a = np.arange(14) * 2 * math.pi / 14
    bend = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.8
    bar(t, np.stack([0.0195 * bend, 0.0385 * np.cos(a), np.zeros(14)], 1), 0.0056, side=(0, 0, 1), sides=6, square=2, closed=True)


YARD = {"lantern_cage": lantern_cage, "lantern_link": lantern_link, "tool_rake": tool_rake, "tool_pitchfork": tool_pitchfork, "sign_inn": sign_inn, "sign_smith": sign_smith, "milestone": milestone, "coal_heap": coal_heap,
        "chamber_pot": chamber_pot, "crockery_shards": crockery_shards, "wall_pegs": wall_pegs, "bench_long": bench_long, "stile": stile}
