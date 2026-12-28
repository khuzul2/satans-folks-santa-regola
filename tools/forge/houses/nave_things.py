"""What stands and hangs in the nave: the altar under its stained cloth, the rood cross with its robed Christ (rood.py), the candle wheel, benches, a holy
water stoup, a block of votive candles, straw and fallen plaster. Where the candles burn and what is solid goes to content_src/houses/nave_things.json, which
the village's author and the flames read."""
import json
import os

import numpy as np
from shapely.geometry import Polygon

import layout
from masonry import rect
from mesh import Frame, Surface, beam, noise, post, smooth_normals, stone, torus

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "../../../content_src/houses")
PLAIN = (layout.AGE_PLAIN, 0.0)
UP, X, Z = np.array([0.0, 1.0, 0]), np.array([1.0, 0, 0]), np.array([0, 0, 1.0])
WORLD = Frame((0, 0, 0), X, Z)
FLOOR = 0.13
ALTAR_Z, ALTAR_TOP = -13.55, 1.10            # the middle of the altar and the height of its slab
ALTAR_HALF = (1.02, 0.44)                     # half its slab: across, deep
ROOD_AT, ROOD_LEAN = np.array([0.0, 2.58, -10.72]), np.radians(7)      # between the feet of the carved Christ; the cross hangs with its head forward
TIE_BEAM_Y = 4.86
OIL_LAMP_AT = np.array([0.56, 2.33, -9.78])                            # the floor of its bowl (its light: author_village.gd)
WHEEL_AT, WHEEL_R = np.array([0.0, 3.62, -5.75]), 0.56
VOTIVE_AT = np.array([-2.42, FLOOR, -14.12])       # below Saint Regula
BENCHES = ((-2.06, -4.35, 0.02, 0.0), (-2.00, -5.75, -0.03, 0.0), (-2.10, -7.15, 0.03, 0.0), (2.20, -3.35, np.pi + 0.10, 0.0))      # x, z, turn: that by the door looks at the wall
BENCH = (2.05, 0.27, 0.46)                    # long, deep, high
STOUP_AT = np.array([1.95, FLOOR, -1.72])


class Notes:
    """What the game has to know."""

    def __init__(self):
        self.wicks, self.solids = [], []

    def solid(self, name, middle, size, turn=0.0):
        self.solids.append({"name": name, "at": [round(float(v), 3) for v in middle], "size": [round(float(v), 3) for v in size], "turn_deg": round(float(np.degrees(turn)), 2)})

    def write(self):
        with open(os.path.join(SOURCE, "nave_things.json"), "w", encoding="utf-8", newline="\n") as out:
            json.dump({"wicks": [[round(float(v), 3) for v in w] for w in self.wicks], "solids": self.solids}, out, indent=1)
            out.write("\n")


def _rows(count, many, closed=True, first=0):
    """The triangles between `count` rings of `many` points."""
    i = np.arange(many if closed else many - 1)
    j = (i + 1) % many
    return np.concatenate([np.concatenate([np.stack([first + a * many + i, first + a * many + j, first + (a + 1) * many + j], 1), np.stack([first + a * many + i, first + (a + 1) * many + j, first + (a + 1) * many + i], 1)])
                           for a in range(count - 1)])


def lathe(surface, at, profile, rng, tone=1.0, many=12, rough=0.0, turn=None, closed_top=True, coarse=True):
    """A turned thing: `profile` = (radius, height) from its foot up, `rough` its dents. `turn`: a matrix whose rows are its axes (its own up is the second)."""
    profile = np.asarray(profile, float)
    a = np.arange(many) * 2 * np.pi / many
    seed = int(rng.integers(1 << 28))
    pts, shade = [], []
    for r, h in profile:
        dent = noise(np.cos(a) * 1.7 + 3, np.sin(a) * 1.7 + h * 24, seed)
        rr = r + rough * dent
        pts.append(np.column_stack([rr * np.cos(a), np.full(many, h), rr * np.sin(a)]))
        shade.append(1 + 0.10 * dent)
    p = np.concatenate(pts)
    tri = _rows(len(profile), many)
    if closed_top:
        p = np.concatenate([p, [[0, profile[-1][1], 0]]])
        shade.append(np.ones(1))
        i = np.arange(many)
        top = (len(profile) - 1) * many
        tri = np.concatenate([tri, np.stack([top + i, top + (i + 1) % many, np.full(many, len(p) - 1)], 1)])
    n = smooth_normals(p, tri)
    side = n[: len(profile) * many]
    if np.sum(side * np.column_stack([p[: len(side), 0], 0 * side[:, 0], p[: len(side), 2]])) < 0:
        n = -n
    if turn is not None:
        p, n = p @ turn, n @ turn
    surface.add(WORLD, p + at, n, np.asarray(tone) * np.concatenate(shade), PLAIN, [tri, tri if coarse else tri[:0], tri[:0]], uv=np.column_stack([np.arctan2(p[:, 2], p[:, 0]) * 0.1, p[:, 1]]))


def candle(f, notes, at, r, high, burning=True, pool=0.0):
    """A thick tallow candle, burnt down unevenly, its wax run down its sides and set in a pool."""
    rng = f.rng
    at = np.asarray(at, float)
    lip = 0.12 * r
    profile = [(r * 1.18, 0.0), (r * 1.06, 0.10 * high), (r, 0.35 * high), (r * 1.02, 0.7 * high), (r * 1.05, high - 0.006), (r * 0.97, high), (r * 0.80, high - 0.4 * lip), (r * 0.45, high - 2.4 * lip), (r * 0.1, high - 3.0 * lip)]
    lathe(f.wax, at, profile, rng, float(rng.uniform(0.86, 1.08)), many=12, rough=0.10 * r)
    if pool:
        lathe(f.wax, at, [(pool, 0.0), (pool * 0.96, 0.004), (pool * 0.7, 0.007), (r * 0.9, 0.012)], rng, 0.92, many=12, rough=0.18 * pool)
    for _ in range(int(rng.integers(2, 5))):                       # what has run down
        a, long = rng.uniform(0, 2 * np.pi), high * rng.uniform(0.35, 0.95)
        w = r * rng.uniform(0.16, 0.28)
        way = np.array([np.cos(a), 0, np.sin(a)])
        q = at + way * r * 1.03
        beam(f.wax, WORLD, q + UP * (high - 0.004), q + way * 0.004 + UP * (high - long), w * 1.3, w, way, rng, PLAIN, chamfer=0.4 * w, bow=0.0, rough=0.0, taper=0.7, near=True)
        lathe(f.wax, q + way * 0.003 + UP * (high - long - 0.6 * w), [(0.2 * w, 0), (0.95 * w, 0.5 * w), (0.8 * w, 1.3 * w), (0.3 * w, 2.0 * w)], rng, 0.95, many=6, coarse=False)
    foot = at + UP * (high - 3.0 * lip)
    lean = np.array([rng.uniform(-0.3, 0.3), 1.0, rng.uniform(-0.3, 0.3)])
    tip = foot + lean * (3.0 * lip + 0.010)
    beam(f.iron, WORLD, foot, tip, 0.0035, 0.0035, Z, rng, PLAIN, chamfer=0.001, bow=0, rough=0, near=True)
    if burning:
        notes.wicks.append(0.3 * foot * (1, 0, 1) + 0.7 * tip * (1, 0, 1) + UP * tip[1])


def timber(f, a, b, wide, deep, out, tone=None, **more):
    f.timber_beam(WORLD, np.asarray(a, float), np.asarray(b, float), wide, deep, np.asarray(out, float), PLAIN, tone=float(f.rng.uniform(0.5, 0.72)) if tone is None else tone, **more)


# ---- the altar

def cloth(f):
    """The linen over the slab: it hangs before and beside it in soft folds, longer on one side, stained by wax, wine and what is no wine."""
    rng = f.rng
    w, d = ALTAR_HALF[0] + 0.012, ALTAR_HALF[1] + 0.012
    y = ALTAR_TOP + 0.006
    seed = 4711
    # round the slab from the back of its left side over the front to the back of the right one
    corner = 0.05
    line = [(-w, -d), (-w, d - corner)] + [(-w + corner * (1 - np.cos(t)), d - corner * (1 - np.sin(t))) for t in np.linspace(0.2, np.pi / 2 - 0.2, 5)] + [(-w + corner, d), (w - corner, d)] + \
           [(w - corner * (1 - np.cos(t)), d - corner * (1 - np.sin(t))) for t in np.linspace(np.pi / 2 - 0.2, 0.2, 5)] + [(w, d - corner), (w, -d)]
    line = np.array(line)
    at = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    s = np.linspace(0, at[-1], 150)
    x, z = np.interp(s, at, line[:, 0]), np.interp(s, at, line[:, 1])
    tan = np.stack([np.gradient(x), np.gradient(z)], 1)
    tan /= np.linalg.norm(tan, axis=1, keepdims=True)
    nx, nz = -tan[:, 1], tan[:, 0]
    if (nz[len(s) // 2]) < 0:
        nx, nz = -nx, -nz
    side = np.abs(nx)
    near_corner = np.exp(-np.minimum(np.abs(s - at[-1] / 2 + w), np.abs(s - at[-1] / 2 - w)) ** 2 / 0.11 ** 2)
    hang = np.where(x < 0, 0.62, 0.50) * side + 0.27 * (1 - side) + 0.10 * near_corner + 0.016 * noise(s * 3, 0 * s, seed)
    rows = np.array([0.0, 0.012, 0.03, 0.08, 0.18, 0.30, 0.44, 0.58, 0.72, 0.86, 1.0])
    fold = 0.6 * np.sin(s * 23 + 2.0 * noise(s * 2.1, 0 * s, seed + 1)) + 0.55 * noise(s * 9, 0 * s, seed + 2) + 1.7 * near_corner * np.cos((s - at[-1] / 2 - np.sign(s - at[-1] / 2) * w) * 42)
    pts, tone = [], []
    for r in rows:
        drop = r * hang
        out = np.minimum(drop / 0.02, 1) * 0.008 + 0.024 * r ** 0.8 * (fold + 0.75)
        yy = y - drop
        pts.append(np.column_stack([x + nx * out, yy, z + nz * out]))
        stain = np.clip(noise(s * 4, yy * 5, seed + 3) - 0.25, 0, 1) * 0.5 + 0.35 * np.clip((r - 0.9) / 0.1, 0, 1)
        blot = np.exp(-(((x - 0.33) / 0.10) ** 2 + ((r - 0.35) / 0.55) ** 2)) * (nz > 0.7) * np.clip(1.1 + 0.9 * noise(x * 22, yy * 3, seed + 5), 0, 1.3)
        tone.append((0.90 - 0.30 * stain) * (1 - 0.72 * np.clip(blot, 0, 1)) * (0.86 + 0.14 * np.clip(fold, -1, 1)))
    p = np.concatenate(pts)
    many = len(s)
    fine = _rows(len(rows), many, closed=False)
    keep = np.arange(0, many, 5)
    keep = np.append(keep, many - 1)

    def thin(rs, cols):
        out = []
        for a, b in zip(rs[:-1], rs[1:]):
            i, j = cols[:-1], cols[1:]
            out += [np.stack([a * many + i, a * many + j, b * many + j], 1), np.stack([a * many + i, b * many + j, b * many + i], 1)]
        return np.concatenate(out)
    n = smooth_normals(p, fine)
    outer = np.column_stack([nx, 0 * nx, nz])
    n = n if np.sum(n[4 * many: 5 * many] * outer) > 0 else -n
    where = np.array([0, ALTAR_TOP * 0, ALTAR_Z])
    f.linen.add(WORLD, p + where, n, np.concatenate(tone), PLAIN, [fine, thin([0, 3, 6, 10], keep), thin([0, 10], keep[::4])])
    # on top it lies flat but for a few creases
    gx, gz = np.meshgrid(np.linspace(-1, 1, 34), np.linspace(-1, 1, 16))
    q = np.column_stack([gx.ravel() * w, np.zeros(gx.size), gz.ravel() * d])
    inner = np.clip((1 - np.maximum(np.abs(gx), np.abs(gz)).ravel()) / 0.08, 0, 1)
    q[:, 1] = y + 0.0045 * inner * (np.abs(noise(q[:, 0] * 5 + 9, q[:, 2] * 4, seed + 7)) + 0.4 * noise(q[:, 0] * 17, q[:, 2] * 15, seed + 8))
    shade = 0.93 - 0.25 * np.clip(noise(q[:, 0] * 3.1, q[:, 2] * 3.7, seed + 9) - 0.2, 0, 1)
    ring = np.abs(np.hypot(q[:, 0] - 0.36, q[:, 2] - 0.20) - 0.075) < 0.022
    spill = np.clip(1.4 - np.hypot((q[:, 0] - 0.33) / 0.13, (q[:, 2] - 0.42) / 0.20), 0, 1)
    shade = np.where(ring, 0.5 * shade, shade) * (1 - 0.72 * spill)
    grid = _rows(16, 34, closed=False)
    m = smooth_normals(q, grid)
    m = m if m[:, 1].sum() > 0 else -m
    edge = np.array([0, 33, 15 * 34 + 33, 15 * 34])
    f.linen.add(WORLD, q + where, m, shade, PLAIN, [grid, np.array([[edge[0], edge[1], edge[2]], [edge[0], edge[2], edge[3]]])])


def altar(f, notes):
    rng = f.rng
    flat = lambda y: Frame((0, y, 0), X, UP, up=-Z)                 # u = x, v = -z
    half, deep = 0.86, 0.34
    # one worn step before it
    for a, b in ((-1.62, -0.55), (-0.54, 0.62), (0.63, 1.60)):
        stone(f.stone, flat(FLOOR + 0.10), rect(a, -(ALTAR_Z + 0.98), b, -(ALTAR_Z - 0.55)), 0.016, rng, PLAIN, base=-0.13, tone=float(rng.uniform(0.62, 0.78)), edge=0.026, step=0.14, tilt=0.006)
    foot = FLOOR + 0.10
    walls = {"front": (Frame((-half, foot, ALTAR_Z + deep), X, Z), 2 * half), "left": (Frame((-half, foot, ALTAR_Z - deep), Z, -X), 2 * deep), "right": (Frame((half, foot, ALTAR_Z + deep), -Z, X), 2 * deep)}
    high = ALTAR_TOP - 0.13 - foot
    niche = rect(half - 0.17, 0.27, half + 0.17, 0.62)
    for name, (frame, wide) in walls.items():
        v = 0.0
        for row, h in enumerate((0.29, 0.31, high - 0.60)):
            cuts = [0.0]
            while cuts[-1] < wide - 0.42:
                cuts.append(cuts[-1] + rng.uniform(0.26, 0.46))
            cuts = cuts[:-1] + [wide] if len(cuts) > 1 and wide - cuts[-1] < 0.16 else cuts + [wide]
            for a, b in zip(cuts[:-1], cuts[1:]):
                q = Polygon(rect(a + 0.005, v + 0.005, b - 0.005, v + h - 0.005))
                if name == "front":
                    q = q.difference(niche.buffer(0.006, join_style=2))
                for g in getattr(q, "geoms", [q]):
                    if g.area > 0.004:
                        stone(f.stone, frame, g, 0.012 + rng.uniform(-0.004, 0.006), rng, PLAIN, base=-0.12, tone=float(rng.uniform(0.55, 0.82)), edge=0.012, hollow=len(g.exterior.coords) > 6, step=0.09, tilt=0.02)
            v += h
    # the relic's niche behind its grille: one bar has been bent aside, and nothing lies in it but dark
    front = walls["front"][0]
    ring = np.array(niche.exterior.coords)
    from mesh import lining, panel
    lining(f.stone, front, ring if niche.exterior.is_ccw else ring[::-1], 0.0, -0.22, PLAIN, 0.35, 0.8)
    panel(f.stone, front, niche, -0.22, 1, 0.10, PLAIN)
    for i, u in enumerate(np.linspace(half - 0.125, half + 0.125, 5)):
        bend = 0.045 if i == 3 else 0.0
        for a, b in (((u, 0.262, 0.0), (u + bend, 0.445, 0.004 + 0.6 * bend)), ((u + bend, 0.445, 0.004 + 0.6 * bend), (u, 0.632, 0.0))):
            beam(f.iron, front, a, b, 0.013, 0.013, Z, rng, PLAIN, chamfer=0.003, bow=0.0, rough=0.0012, whole=True)
    for v in (0.34, 0.555):
        beam(f.iron, front, (half - 0.18, v, -0.010), (half + 0.18, v, -0.010), 0.016, 0.010, Z, rng, PLAIN, chamfer=0.003, bow=0.0, rough=0.001, whole=True)
    # the slab, a hand thick, its rim showing below the linen at the back only
    stone(f.stone, flat(ALTAR_TOP - 0.018), rect(-ALTAR_HALF[0], -(ALTAR_Z + ALTAR_HALF[1]), ALTAR_HALF[0], -(ALTAR_Z - ALTAR_HALF[1])), 0.016, rng, PLAIN, base=-0.115, tone=0.7, edge=0.012, step=0.2, tilt=0.0, rough=0.001)
    cloth(f)
    top = ALTAR_TOP + 0.010
    for x, high in ((-0.74, 0.36), (0.70, 0.33)):                 # two iron candlesticks, not a pair
        lean = np.array([rng.uniform(-0.02, 0.02), 1.0, rng.uniform(-0.02, 0.02)])
        at = np.array([x, top, ALTAR_Z - 0.14])
        lathe(f.iron, at, [(0.085, 0.0), (0.083, 0.012), (0.040, 0.030), (0.016, 0.050), (0.012, 0.15), (0.024, 0.165), (0.024, 0.178), (0.012, 0.195), (0.012, high - 0.02), (0.052, high), (0.056, high + 0.012), (0.048, high + 0.008)], rng, many=12, rough=0.0012)
        candle(f, notes, at + UP * (high + 0.006), 0.027, 0.23 if x < 0 else 0.12)
    for x, z, r, high, lit in ((-0.50, 0.02, 0.030, 0.085, True), (-0.43, -0.11, 0.034, 0.15, True), (-0.575, -0.06, 0.028, 0.052, False), (0.52, -0.06, 0.033, 0.11, True), (0.455, 0.055, 0.029, 0.045, True), (0.585, 0.045, 0.028, 0.07, False)):
        candle(f, notes, (x, top - 0.003, ALTAR_Z + z), r, high, lit, pool=r * rng.uniform(1.7, 2.3))
    book(f, np.array([0.02, top + 0.004, ALTAR_Z + 0.10]), 0.12)
    notes.solid("altar", (0, 0.5 * (FLOOR + ALTAR_TOP), ALTAR_Z), (2 * ALTAR_HALF[0], ALTAR_TOP - FLOOR + 0.02, 2 * ALTAR_HALF[1]))
    notes.solid("altar_step", (0, FLOOR + 0.05, ALTAR_Z + 0.22), (3.2, 0.13, 1.5))


def book(f, at, turn):
    """The missal lies open; its leaves are blank."""
    c, s = np.cos(turn), np.sin(turn)
    frame = Frame(at, (c, 0, -s), UP, up=(-s, 0, -c))                 # u to the right, v away from the priest, n up
    for way in (-1, 1):
        u = np.linspace(0, 0.155, 9)
        swell = 0.030 * np.sin(np.pi * np.clip(u / 0.155, 0, 1) ** 0.55) * (1 - 0.35 * u / 0.155) + 0.010
        v = np.array([-0.11, 0.0, 0.11])
        p = np.array([(way * a, b, h) for b in v for a, h in zip(u, swell)])
        tri = _rows(3, 9, closed=False)
        n = smooth_normals(p, tri)
        n = n if n[:, 2].sum() > 0 else -n
        lines = np.tile(0.86 - 0.10 * (np.arange(9) == 0), 3)
        f.linen.add(frame, p, n, lines, PLAIN, [tri, tri, tri[:0]])
        rim = [(way * a, b, h) for a, h in zip(u, swell) for b in (-0.11,)]
        low = [(x, y, 0.004) for x, y, _ in rim]
        q = np.array(rim + low)
        i = np.arange(8)
        t = np.concatenate([np.stack([i, i + 1, 9 + i + 1], 1), np.stack([i, 9 + i + 1, 9 + i], 1)])
        f.linen.add(frame, q, np.tile([0, -1.0, 0], (18, 1)), 0.55, PLAIN, [t, t[:0]])
        beam(f.wood, frame, (way * 0.082, -0.118, 0.003), (way * 0.082, 0.118, 0.003), 0.166, 0.008, Z, f.rng, PLAIN, chamfer=0.002, bow=0, rough=0, tone=0.28, whole=True, caps=True)


# ---- the rood

def rood(f):
    """The cross on two chains from the tie beam's side, its head forward, so that he looks down on whoever comes in."""
    rng = f.rng
    c, s = np.cos(ROOD_LEAN), np.sin(ROOD_LEAN)
    frame = Frame(ROOD_AT, X, (0, -s, c), up=(0, c, s))
    back = -0.088
    b = lambda a, e, wide, deep, tone, **more: beam(f.wood, frame, np.array(a, float), np.array(e, float), wide, deep, Z, rng, PLAIN, tone=tone, whole=True, caps=True, **more)
    b((0, -0.42, back - 0.036), (0, 2.30, back - 0.036), 0.185, 0.075, 0.44, chamfer=0.012, rough=0.004, bow=0.012)
    b((-0.98, 1.335, back - 0.030), (0.98, 1.335, back - 0.030), 0.175, 0.066, 0.46, chamfer=0.012, rough=0.004, bow=0.010)
    b((-0.17, 1.86, back + 0.012), (0.17, 1.875, back + 0.012), 0.13, 0.018, 0.75, chamfer=0.004, rough=0.002)      # the board over his head: whatever it said has been scraped off
    for u, v in ((-0.03, 1.335), (0.035, 1.37), (0.02, 1.30)):
        lathe(f.iron, frame.point((u, v + 0.30, back + 0.004)), [(0.010, 0), (0.007, 0.006), (0.001, 0.008)], rng, many=6, turn=np.array([X, frame.m[2], frame.m[1]]), coarse=False)
    d = np.load(os.path.join(SOURCE, "rood_figure.npz"))
    tris, at, p, n, tone = [], 0, [], [], []
    for level in range(3):
        p.append(d[f"p{level}"])
        n.append(d[f"n{level}"])
        tone.append(d[f"tone{level}"])
        tris.append(d[f"t{level}"] + at)
        at += len(p[-1])
    p, n, tone = np.concatenate(p).astype(float), np.concatenate(n).astype(float), np.concatenate(tone)
    # old limewood that was painted once: pale and smooth where hands and lips have worn the head, the hands and the feet, darker in the robe
    bare = (p[:, 1] > 1.355) & (np.abs(p[:, 0]) < 0.13) | (np.abs(p[:, 0]) > 0.62) | (p[:, 1] < 0.10)
    f.limewood.add(frame, p, n, np.where(bare, 1.30, 0.86) * (tone / 0.74) ** 2.0, PLAIN, tris)
    f.linen.add(frame, d["eye_p"].astype(float), d["eye_n"].astype(float), d["eye_tone"], PLAIN, [d["eye_t"]])
    for q in ((-0.742, 1.342, 0.020), (0.742, 1.338, 0.020), (-0.066, 0.045, 0.062), (0.066, 0.040, 0.062)):      # four nails, as the old carvers had it
        lathe(f.iron, frame.point(q), [(0.0060, -0.02), (0.0060, 0.012), (0.0150, 0.014), (0.0130, 0.020), (0.002, 0.026)], rng, many=6, turn=np.array([X, frame.m[2], frame.m[1]]))
    for way in (-1, 1):                                              # chains from the arms up to the tie beam
        a = frame.point((way * 0.84, 1.42, back - 0.03))
        chain(f, a, np.array([way * 0.92, TIE_BEAM_Y - 0.10, -10.86]))
    e = frame.point((0, 2.08, back - 0.08))
    for y in (-0.10, 0.10):                                         # and an iron strap that holds it to the beam
        beam(f.iron, WORLD, e + (-0.13, y, 0.082), e + (0.13, y, 0.082), 0.035, 0.008, Z, rng, PLAIN, chamfer=0.002, bow=0, rough=0.001, whole=True)


def oil_lamp(f, notes):
    """The lamp before the cross, on a long rope from the roof: the one flame that lights his face, from below."""
    rng = f.rng
    lathe(f.iron, OIL_LAMP_AT, [(0.004, -0.030), (0.012, -0.022), (0.006, -0.012), (0.030, -0.004), (0.062, 0.014), (0.080, 0.040), (0.084, 0.052), (0.079, 0.052), (0.074, 0.040)], rng, many=16, rough=0.001, closed_top=False)
    lathe(f.wax, OIL_LAMP_AT + UP * 0.036, [(0.074, 0.0), (0.040, 0.001)], rng, 0.55, many=16)                  # tallow, molten
    lathe(f.iron, OIL_LAMP_AT + UP * 0.037, [(0.011, 0.0), (0.011, 0.003), (0.004, 0.004)], rng, many=8)
    knot = OIL_LAMP_AT + UP * 0.40
    for a in np.arange(3) * 2 * np.pi / 3 + 0.5:
        chain(f, OIL_LAMP_AT + np.array([np.cos(a) * 0.080, 0.052, np.sin(a) * 0.080]), knot, link=0.032, thick=0.0022)
    lathe(f.iron, knot - UP * 0.012, [(0.004, 0), (0.016, 0.008), (0.016, 0.018), (0.004, 0.026)], rng, many=8)
    rope(f, knot, np.array([OIL_LAMP_AT[0], 9.02, OIL_LAMP_AT[2]]), 0.010)
    foot = OIL_LAMP_AT + UP * 0.041
    tip = foot + (0.0015, 0.0145, 0.001)
    beam(f.iron, WORLD, foot, tip, 0.0035, 0.0035, Z, rng, PLAIN, chamfer=0.001, bow=0, rough=0, near=True)
    notes.wicks.append(tip)


def chain(f, a, b, link=0.075, thick=0.0062):
    """Links that hang one in the other from a to b."""
    axis = b - a
    count = max(1, int(round(np.linalg.norm(axis) / (0.78 * link))))
    axis = axis / np.linalg.norm(axis)
    side = np.cross(axis, Z)
    side = side / np.linalg.norm(side)
    other = np.cross(axis, side)
    ring = np.arange(10) * 2 * np.pi / 10
    for i in range(count):
        mid = a + (b - a) * (i + 0.5) / count
        w, o = (side, other) if i % 2 else (other, side)
        line = np.stack([np.cos(ring) * 0.21 * link, np.sin(ring) * 0.36 * link + np.sign(np.sin(ring)) * 0.14 * link], 1)
        cut = np.arange(5) * 2 * np.pi / 5
        out = np.stack([np.cos(ring), np.sin(ring)], 1)
        n = out[:, None, 0, None] * np.cos(cut)[None, :, None] * w + out[:, None, 1, None] * np.cos(cut)[None, :, None] * axis + np.sin(cut)[None, :, None] * o
        p = mid + line[:, None, 0, None] * w + line[:, None, 1, None] * axis + n * thick
        g, h = np.meshgrid(np.arange(10), np.arange(5), indexing="ij")
        k = lambda x, y: (x % 10) * 5 + y % 5
        tri = np.concatenate([np.stack([k(g, h), k(g + 1, h), k(g + 1, h + 1)], -1).reshape(-1, 3), np.stack([k(g, h), k(g + 1, h + 1), k(g, h + 1)], -1).reshape(-1, 3)])
        f.iron.add(WORLD, p.reshape(-1, 3), n.reshape(-1, 3), 1.0, PLAIN, [tri, tri[::2], tri[:0]])


# ---- the wheel, benches and the rest

def wheel(f, notes):
    """The rim of an old cart wheel on three ropes, with iron prickets; half of its candles have been let go out."""
    rng = f.rng
    tilt = np.array([0.018, 0.0, -0.012])
    ring = lambda a, r, h=0.0: WHEEL_AT + np.array([np.cos(a) * r, h + tilt[0] * np.cos(a) + tilt[2] * np.sin(a), np.sin(a) * r])
    felloes = 7
    for i in range(felloes):
        a0, a1 = i * 2 * np.pi / felloes + 0.008, (i + 1) * 2 * np.pi / felloes - 0.008
        steps = np.linspace(a0, a1, 6)
        p, n, uv, t = [], [], [], []
        w, h = 0.040, 0.034
        section = [(-w, -h + 0.008, (-1, 0)), (-w, h - 0.008, (-1, 0)), (-w + 0.008, h, (0, 1)), (w - 0.008, h, (0, 1)), (w, h - 0.008, (1, 0)), (w, -h + 0.008, (1, 0)), (w - 0.008, -h, (0, -1)), (-w + 0.008, -h, (0, -1)), (-w, -h + 0.008, (-1, 0))]
        jit = rng.normal(0, 0.0025, 2)
        for k, a in enumerate(steps):
            for m, (dr, dh, (nr, nh)) in enumerate(section):
                p.append(ring(a, WHEEL_R + dr + jit[0], dh + jit[1]))
                n.append((np.cos(a) * nr, nh, np.sin(a) * nr))
                uv.append((m * 0.05 + 0.13 * i, WHEEL_R * a / 0.8))
                t.append(np.cross(n[-1], (-np.sin(a), 0, np.cos(a))))
        f.wood.add(WORLD, np.array(p), np.array(n, float), float(rng.uniform(0.5, 0.7)), PLAIN, [_rows(6, 9, closed=False)], np.array(uv), np.array(t, float))
    for a in np.arange(3) * 2 * np.pi / 3 + 0.4:                    # iron straps, a rope from each to the knot
        beam(f.iron, WORLD, ring(a - 0.05, WHEEL_R + 0.045), ring(a + 0.05, WHEEL_R + 0.045), 0.085, 0.006, (np.cos(a), 0, np.sin(a)), rng, PLAIN, chamfer=0.001, bow=0, rough=0, whole=True)
        rope(f, ring(a, WHEEL_R, 0.036), WHEEL_AT + UP * 1.02, 0.013)
    lathe(f.wood, WHEEL_AT + UP * 0.99, [(0.012, 0), (0.030, 0.02), (0.034, 0.05), (0.026, 0.085), (0.012, 0.10)], rng, 0.6, many=8, rough=0.004)
    rope(f, WHEEL_AT + UP * 1.05, np.array([WHEEL_AT[0], 9.36, WHEEL_AT[2]]), 0.017)
    lit = (True, False, True, True, False, True, False, True)
    for i, burning in enumerate(lit):
        a = (i + 0.5) * 2 * np.pi / len(lit)
        at = ring(a, WHEEL_R, 0.034)
        lathe(f.iron, at, [(0.010, 0), (0.008, 0.018), (0.040, 0.022), (0.044, 0.032), (0.036, 0.027)], rng, many=10)
        candle(f, notes, at + UP * 0.027, 0.021, float(rng.uniform(0.09, 0.17)) if burning else float(rng.uniform(0.025, 0.05)), burning)


def rope(f, a, b, thick):
    beam(f.wood, WORLD, a, b, thick, thick, Z if abs((b - a)[2]) < 0.8 * np.linalg.norm(b - a) else X, f.rng, PLAIN, chamfer=0.3 * thick, bow=0.004, rough=0.1 * thick, tone=0.62, whole=True, seg=0.08 if np.linalg.norm(b - a) < 2 else 0.4)


def benches(f, notes):
    """Thick boards on slanting legs, polished by sitting. The one by the door has been turned to the wall."""
    rng = f.rng
    long, deep, high = BENCH
    for x, z, turn, _ in BENCHES:
        c, s = np.cos(turn), np.sin(turn)
        frame = Frame((x, FLOOR, z), (c, 0, -s), (s, 0, c))
        b = lambda p, q, wide, thick, out, tone, **more: beam(f.wood, frame, np.array(p, float), np.array(q, float), wide, thick, np.array(out, float), rng, PLAIN, tone=tone, whole=True, caps=True, **more)
        seat = float(rng.uniform(0.62, 0.78))
        b((-0.5 * long, high - 0.025, rng.normal(0, 0.006)), (0.5 * long, high - 0.025 + rng.normal(0, 0.004), rng.normal(0, 0.006)), deep, 0.05, (0, 1, 0), seat, chamfer=0.010, rough=0.003, bow=0.008, seg=0.2)
        for e in (-1, 1):
            for w in (-1, 1):
                b((e * (0.5 * long - 0.22), high - 0.045, w * 0.075), (e * (0.5 * long - 0.13), 0.004, w * 0.135), 0.055, 0.05, (0, 0, 1), seat * 0.85, chamfer=0.010, rough=0.004)
            b((e * (0.5 * long - 0.18), 0.17, -0.12), (e * (0.5 * long - 0.18), 0.17, 0.12), 0.035, 0.03, (0, 1, 0), seat * 0.8, chamfer=0.006)
        notes.solid("bench", (x, FLOOR + 0.5 * high, z), (long, high, deep + 0.04), turn)


def stoup(f, notes):
    """An eight-sided basin on a foot beside the door; the water in it is black."""
    rng = f.rng
    frame = Frame(STOUP_AT, X, Z)
    post(f.stone, frame, [(0.0, 0.185), (0.10, 0.185), (0.15, 0.115), (0.60, 0.105), (0.68, 0.17), (0.78, 0.215), (0.93, 0.225)], 8, rng, PLAIN, tone=0.72, soft=0.12, rough=0.004, chips=0.02, level_top=False)
    a = np.arange(16) * 2 * np.pi / 16
    rim = np.concatenate([np.column_stack([np.cos(a) * r, np.full(16, y), np.sin(a) * r]) for r, y in ((0.236, 0.93), (0.225, 0.945), (0.188, 0.943), (0.176, 0.925), (0.168, 0.86))])
    tri = _rows(5, 16)
    n = smooth_normals(rim, tri)
    n = n if n[16:48, 1].sum() > 0 else -n
    f.stone.add(frame, rim, n, np.repeat([0.75, 0.9, 0.85, 0.55, 0.3], 16), PLAIN, [tri])
    disc = np.concatenate([np.column_stack([np.cos(a) * 0.172, np.full(16, 0.895), np.sin(a) * 0.172]), [[0, 0.895, 0]]])
    i = np.arange(16)
    f.iron.add(frame, disc, np.tile([0, 1.0, 0], (17, 1)), 0.4, PLAIN, [np.stack([i, (i + 1) % 16, np.full(16, 16)], 1)])
    notes.solid("stoup", STOUP_AT + UP * 0.47, (0.42, 0.94, 0.42))


def votive(f, notes):
    """A block below the saint without a face, and the candles the village has set on it; wax has run down its front for years."""
    rng = f.rng
    flat = Frame((0, FLOOR + 0.42, 0), X, UP, up=-Z)
    x, _, z = VOTIVE_AT
    stone(f.stone, flat, rect(x - 0.44, -(z + 0.17), x + 0.42, -(z - 0.19)), 0.016, rng, PLAIN, base=-0.43, tone=0.62, edge=0.02, step=0.1, tilt=0.006)
    top = FLOOR + 0.42 + 0.014
    for dx, dz, r, high, lit in ((-0.31, 0.03, 0.030, 0.13, True), (-0.23, -0.07, 0.026, 0.06, False), (-0.17, 0.07, 0.031, 0.045, True), (-0.05, -0.04, 0.036, 0.19, True), (0.05, 0.06, 0.028, 0.075, True), (0.13, -0.06, 0.027, 0.035, False), (0.20, 0.03, 0.032, 0.105, True), (0.31, -0.03, 0.028, 0.05, False)):
        candle(f, notes, (x + dx, top, z + dz), r, high, lit, pool=r * rng.uniform(1.6, 2.4))
    for _ in range(13):
        u, long = x + rng.uniform(-0.34, 0.33), rng.uniform(0.05, 0.30)
        w = rng.uniform(0.010, 0.022)
        beam(f.wax, WORLD, (u, top - 0.004, z + 0.176), (u + rng.normal(0, 0.006), top - long, z + 0.184), w, 0.010, Z, rng, PLAIN, chamfer=0.0035, bow=0.002, rough=0.0008, taper=0.5, tone=float(rng.uniform(0.8, 1.0)), near=True)
    notes.solid("votive", (x - 0.01, FLOOR + 0.22, z), (0.88, 0.45, 0.38))


def litter(f):
    """Straw trodden in from the lane, thickest under the benches and at the door; crumbs below the bare patches."""
    rng = f.rng
    for _ in range(330):
        if rng.random() < 0.55:
            bx, bz, _, _ = BENCHES[rng.integers(len(BENCHES))]
            x, z = bx + rng.uniform(-1.05, 1.05), bz + rng.normal(0, 0.28)
        else:
            x, z = rng.normal(0, 0.9), rng.uniform(-9, -1.4)
        if abs(x) > 3.35:
            continue
        a, long = rng.uniform(0, np.pi), rng.uniform(0.05, 0.19)
        y = FLOOR + 0.007 + rng.uniform(0, 0.006)
        e = np.array([np.cos(a), rng.normal(0, 0.03), np.sin(a)]) * long
        beam(f.straw, WORLD, (x, y, z), np.array([x, y, z]) + e, 0.0042, 0.0032, UP, rng, PLAIN, chamfer=0.001, bow=0.01, rough=0, tone=float(rng.uniform(0.6, 1.15)), seg=0.09, near=True)
    for _ in range(120):
        side = rng.random() < 0.7
        x, z = (rng.uniform(2.95, 3.38), rng.uniform(-11.6, -1.7)) if side else (-rng.uniform(3.0, 3.38), rng.uniform(-11.5, -1.8))
        r = 0.006 + 0.022 * rng.random() ** 3
        lathe(f.plaster, np.array([x, FLOOR + 0.004, z]), [(r, 0), (r * 1.05, 0.4 * r), (r * 0.6, 0.9 * r)], rng, float(rng.uniform(0.6, 0.95)), many=5, rough=0.35 * r, coarse=False)


def furnish(f, notes):
    """Adds everything to the forge's surfaces, what the game has to know to `notes`; returns the surfaces of its own."""
    f.linen, f.wax, f.straw, f.limewood = Surface("mat_nave_linen"), Surface("mat_nave_wax"), Surface("mat_inn_straw"), Surface("mat_nave_rood")
    altar(f, notes)
    votive(f, notes)
    wheel(f, notes)
    rood(f)
    oil_lamp(f, notes)
    benches(f, notes)
    stoup(f, notes)
    litter(f)
    notes.write()
    return [f.linen, f.wax, f.straw, f.limewood]
