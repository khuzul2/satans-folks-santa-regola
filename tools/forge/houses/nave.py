"""The inside of the village church: stained lime plaster over rubble with deep splayed windows, an open roof of king-post trusses, a floor of
worn slabs. The kit's walls keep all collision; the inner faces stand WALL_M before theirs (author_village.gd puts solids there)."""
import json
import os

import numpy as np
import shapely
from shapely.geometry import Polygon
from shapely.ops import unary_union

import layout
import nave_things
from church import arch
from masonry import rect
from mesh import Frame, Surface, fbm, noise, sheet, stone

SIDE, BACK, FRONT = 3.45, -14.48, -1.25      # the faces of its walls: |x|, z, z
FLOOR = 0.13                                 # what one walks on, the kit's floor
SPLAY = 0.34                                 # how much wider a window is in the wall's face than at its bars, all round...
DEEP = 0.36                                  # ...and how far behind the face those stand
HALF, SILL, SPRING, APEX = 1.15, 0.85, 2.0, 3.45     # a window at its bars (author_village._church_window)
WINDOWS = {"right": (-13.0,), "left": (-5.0, -9.0, -13.0), "back": (0.0,)}
ROOF_X = (0.0, 1.0, 2.0, 3.0, 3.6)           # the underside of the kit's roof boards...
ROOF_Y = (9.77, 8.40, 7.09, 5.80, 5.115)     # ...at those distances from its middle
TRUSSES = (-3.0, -7.0, -11.0)                # over the piers between the windows
PLAIN = (layout.AGE_PLAIN, 0.0)
UP, X, Z = np.array([0.0, 1.0, 0]), np.array([1.0, 0, 0]), np.array([0, 0, 1.0])
WORLD = Frame((0, 0, 0), X, Z)
# the wall paintings: where they hang, how far they have been uncovered, where they fell with the plaster (tools/forge/paint_nave.py)
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../content_src/houses/nave_painting.json"), encoding="utf-8") as _file:
    PICTURES = json.load(_file)
SHADOW = "shadow"                            # HouseShell.SHADOW: a part that is never seen, only casts
FLAT = ("mat_house_plaster", "mat_house_rubble", "mat_nave_saints", "mat_inn_straw")
WHITEWASH = 0.007                            # so thick lies the lime that covers them elsewhere


def under(x):
    return np.interp(np.abs(x), ROOF_X, ROOF_Y)


def window_ring(grow):
    """A window's outline round its middle, `grow` wider than at its bars, counter-clockwise from the foot of its right side."""
    right = [(HALF + grow, SILL - 0.8 * grow)] + arch(HALF + grow, SPRING, APEX + grow, 9)
    return np.array(right + [(-x, y) for x, y in right[-2::-1]])


class Wall:
    """An inner wall: u along it, to the right as one looks at it from the room."""

    def __init__(self, origin, along, out, top, middles):
        self.frame = Frame(origin, along, out)
        self.region, self.middles = top, middles

    def holes(self, grow):
        return [Polygon(window_ring(grow) + (u, 0)) for u in self.middles]


def walls():
    long, wide = FRONT - BACK, 2 * SIDE
    plate = 5.2                               # a side wall ends behind the wall plate
    gable = [(0, 0), (wide, 0)] + [(SIDE - x, under(x) - 0.03) for x in np.linspace(-SIDE, SIDE, 9)]
    side = rect(0, 0, long, plate)
    out = {"right": Wall((SIDE, 0, BACK), Z, -X, side, [z - BACK for z in WINDOWS["right"]]),
           "left": Wall((-SIDE, 0, FRONT), -Z, X, side, [FRONT - z for z in WINDOWS["left"]]),
           "back": Wall((-SIDE, 0, BACK), X, Z, Polygon(gable), [SIDE]),
           "front": Wall((SIDE, 0, FRONT), -X, -Z, Polygon(gable), [])}
    return out


DOORWAY = Polygon([(SIDE + x, y) for x, y in [(1.17, 0.0), (1.17, 1.95)] + arch(1.17, 1.95, 3.6)[1:]] + [(SIDE - x, y) for x, y in ([(1.17, 0.0), (1.17, 1.95)] + arch(1.17, 1.95, 3.6)[1:-1])[::-1]])


def stains(wall, seed):
    """How dark the plaster is: damp that has risen from the floor, runs under the roof and below the sills, the smoke of centuries above."""
    def tone(u, v):
        t = 0.80 + 0.13 * fbm(u * 0.7, v * 0.6, seed) + 0.05 * noise(u * 5, v * 5, seed + 3)
        wet = 0.75 + 0.5 * fbm(u * 0.9, 0 * u, seed + 40)
        t = t * (1 - 0.42 * np.clip((wet - (v - FLOOR)) / 0.35, 0, 1))
        rim = np.abs(v - FLOOR - wet - 0.16) < 0.05 + 0.03 * noise(u * 4, 0 * u, seed + 41)
        t = np.where(rim, t * 0.86, t)                                   # the tide mark over it
        runs = np.clip(noise(u * 3.3, v * 0.12, seed + 50) - 0.25, 0, 1) * np.clip((v - 2.2) / 2.5, 0, 1)
        t = t * (1 - 0.55 * runs)
        for m in wall.middles:
            below = (np.abs(u - m) < HALF + 0.2) & (v < SILL)
            t = np.where(below, t * (1 - 0.35 * np.clip(noise(u * 4.1, v * 0.4, seed + 60) + 0.2, 0, 1)), t)
        return t * (1 - 0.38 * np.clip((v - 4.2) / 5.0, 0, 1))
    return tone


def _apart(shape):
    return [g for g in shapely.get_parts(shape) if g.geom_type == "Polygon" and not g.is_empty]


def _rims(shapes, off=0.007, step=0.03):
    """Points along both sides of the edges of `shapes`."""
    out = [np.zeros((0, 2))]
    for g in shapes:
        for d in (off, -off):
            for l in shapely.get_parts(g.buffer(d).boundary):
                out.append(np.array([l.interpolate(s).coords[0] for s in np.arange(0, l.length, step)]).reshape(-1, 2))
    return np.concatenate(out)


def plaster(f, name, wall, count, seed):
    """Lime plaster that has been mended and whitened over and over, thick and wavy; where it has fallen the rubble shows, where only the
    whitewash has come off the old paintings do."""
    region = wall.region
    holes = unary_union(wall.holes(SPLAY)) if wall.middles else Polygon()
    if name == "front":
        holes = DOORWAY
    region = region.difference(holes)
    hold = layout.Wall(np.zeros(3), X, Z, wall.region.bounds[2])
    pictures = [p for p in PICTURES if p["wall"] == name]
    placed = lambda p, key: [Polygon(np.array(ring) + p["at_m"]).buffer(0) for ring in p[key]]
    shown = unary_union([g for p in pictures for g in placed(p, "shown_m")]).intersection(region)
    gone, _ = f.bare(region, hold, 0.0, 4.6, count, seed)
    gone = unary_union([g for g in _apart(gone) if not g.intersects(shown.buffer(0.04))] + [g for p in pictures for g in placed(p, "fallen_m")]).intersection(region)
    for shape in (holes, shown, gone):
        shapely.prepare(shape)
    stain, seen = stains(wall, seed), lambda shape, u, v: np.zeros(np.shape(u), bool) if shape.is_empty else shapely.contains_xy(shape, u, v)
    marks = lambda mid: ([0] * len(mid), lambda key, p: PLAIN)
    tone = lambda u, v: np.where(seen(gone, u, v), 0.45, stain(u, v))

    def coat(u, v):
        h = 0.012 + 0.030 * fbm(u * 0.45, v * 0.45, seed + 5) + 0.012 * noise(u * 1.9, v * 1.9, seed + 6)
        if not holes.is_empty:
            h = h * np.clip(shapely.distance(holes, shapely.points(u, v)) / 0.2, 0, 1)      # it runs smoothly into the reveals
        return np.where(seen(gone, u, v), -0.10, h)
    rims = _rims(_apart(gone) + _apart(shown))
    lime = lambda u, v: coat(u, v) + 0.003 * noise(u * 8, v * 8, seed + 8) - 2.4 * WHITEWASH * seen(shown, u, v)      # its edge dips behind the picture
    sheet(f.plaster, wall.frame, region.difference(shown.buffer(-0.02)), lime, tone, marks, f.rng, step=0.17, extra=rims, far=0.6)
    for p in pictures:
        (u0, v0), (wide, high), (s0, s1) = p["at_m"], p["size_m"], p["uv"]
        part = unary_union(placed(p, "shown_m")).intersection(region)
        sheet(f.painting, wall.frame, part, lambda u, v: coat(u, v) - WHITEWASH, lambda u, v: np.where(seen(gone, u, v), 0.5, 1.0), marks, f.rng, step=0.2, extra=rims[shapely.contains_xy(part, rims)], far=0.7,
              uv_of=lambda u, v: np.column_stack([s0 + (u - u0) / wide * s1, 1 - (v - v0) / high]), along=X)
    for g in _apart(gone):
        f.skin(wall.frame, g.buffer(0.03).intersection(region), [], marks, limits=lambda u, v: (-0.09, -0.012), shade=0.62)


def reveal(f, wall, u, seed):
    """The splay of a window: plaster from the wall's face back to its bars."""
    a, b = window_ring(SPLAY), window_ring(-0.02)
    many = lambda ring: np.concatenate([p + (q - p) * (np.arange(n) / n)[:, None] for p, q, n in zip(ring, np.roll(ring, -1, 0), steps)])
    steps = [max(1, int(round(np.linalg.norm(q - p) / 0.16))) for p, q in zip(a, np.roll(a, -1, 0))]
    a, b = many(a), many(b)
    n, rows = len(a), 5
    d = np.roll(a, -1, 0) - np.roll(a, 1, 0)
    inward = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1, keepdims=True)
    pts, shade = [], []
    for k in range(rows):
        s = k / (rows - 1)
        round_off = 0.035 * (1 - min(s * 4, 1)) ** 2                                          # its edge to the wall is worn round
        q = a + (b - a) * s + inward * (-round_off + (0.014 * noise(a[:, 0] * 2.2 + 9 * s, a[:, 1] * 2.2, seed) * np.sin(np.pi * s))[:, None])
        pts.append(np.column_stack([q[:, 0] + u, q[:, 1], np.full(n, -DEEP * s) + (0.004 if k == 0 else 0)]))
        low = np.clip((SILL + 0.1 - q[:, 1]) / 0.2, 0, 1)
        shade.append((0.84 + 0.1 * noise(a[:, 0] * 3, a[:, 1] * 3 + 5 * s, seed + 1)) * (1 - 0.35 * low) * (1 - 0.2 * s))
    i = np.arange(n)
    j = (i + 1) % n
    grid = lambda rs: np.concatenate([np.concatenate([np.stack([r0 * n + i, r0 * n + j, r1 * n + j], 1), np.stack([r0 * n + i, r1 * n + j, r1 * n + i], 1)])
                                      for r0, r1 in zip(rs[:-1], rs[1:])])
    pts = np.concatenate(pts)
    back = np.column_stack([inward, np.zeros(n)]) * DEEP + np.array([0, 0, 1.0]) * SPLAY
    f.plaster.add(wall.frame, pts, np.tile(back, (rows, 1)), np.concatenate(shade), PLAIN, [grid(range(rows)), grid([0, 2, 4])])


def timber(f, a, b, wide, deep, out, tone=None, **more):
    f.timber_beam(WORLD, np.asarray(a, float), np.asarray(b, float), wide, deep, np.asarray(out, float), PLAIN, tone=float(f.rng.uniform(0.42, 0.62)) if tone is None else tone, **more)


def truss(f, z):
    """A tie beam from wall to wall, a king post on it, the principal rafters and two pairs of braces."""
    rng = f.rng
    timber(f, (-SIDE - 0.3, 4.86, z), (SIDE + 0.3, 4.86 + rng.normal(0, 0.02), z), 0.30, 0.27, Z, chamfer=0.035, rough=0.010, bow=0.03, seg=0.3)
    timber(f, (0.0, 5.0, z), (0.0, 9.42, z), 0.21, 0.20, Z, chamfer=0.03, rough=0.007)
    for s in (-1, 1):
        foot, head = np.array([s * (SIDE - 0.12), under(SIDE - 0.12) - 0.36, z]), np.array([s * 0.07, 9.30, z])
        slope = np.cross(head - foot, Z)
        timber(f, foot, head, 0.20, 0.19, Z, chamfer=0.026, rough=0.008, bow=0.03)
        mid = foot + (head - foot) * 0.52
        timber(f, (s * 0.06, 5.55, z), mid - (0, 0.05, 0), 0.15, 0.13, Z, bow=0.02)                # from the post up to the rafter
        timber(f, (s * (SIDE + 0.02), 3.75, z), (s * (SIDE - 1.05), 4.78, z), 0.17, 0.16, Z, chamfer=0.025, bow=-0.04)   # from the wall up to the tie beam
        stone(f.stone, Frame((s * SIDE, 0, z), s * Z, -s * X), rect(-0.17, 3.42, 0.17, 3.80), 0.21, rng, PLAIN, base=-0.1, tone=0.62, edge=0.03)      # the corbel under it
    timber(f, (0, 5.5, z), (0, 9.2, z + 0.0), 0.10, 0.10, X, tone=0.4)


def roof(f):
    """Wall plates, purlins, a pair of rafters every two feet and old boards on them, black from smoke."""
    rng = f.rng
    for s in (-1, 1):
        timber(f, (s * (SIDE - 0.02), 5.02, BACK - 0.2), (s * (SIDE - 0.02), 5.02, FRONT + 0.2), 0.22, 0.24, UP, chamfer=0.03, rough=0.008, bow=0.03, seg=0.5)
        for x in (1.15, 2.35):
            timber(f, (s * x, under(x) - 0.25, BACK - 0.2), (s * x, under(x) - 0.25, FRONT + 0.2), 0.16, 0.16, UP, bow=0.03, seg=0.6)
    timber(f, (0, 9.45, BACK - 0.2), (0, 9.45, FRONT + 0.2), 0.18, 0.2, UP, bow=0.02, seg=0.8)
    z = BACK + 0.35
    while z < FRONT - 0.2:
        at = z + rng.normal(0, 0.03)
        for s in (-1, 1):
            foot, head = np.array([s * (SIDE + 0.1), under(SIDE + 0.1) - 0.10, at]), np.array([s * 0.03, under(0.03) - 0.10, at])
            timber(f, foot, head + (0, 0, rng.normal(0, 0.02)), 0.12, 0.11, Z, seg=0.9, bow=0.02)
        z += rng.uniform(0.60, 0.70)
    for s in (-1, 1):
        knots = np.array([(s * x, float(under(x)) - 0.03) for x in np.linspace(0.0, SIDE + 0.2, 60)])
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(knots, axis=0), axis=1))])
        t = 0.02
        while t < along[-1]:
            w = rng.uniform(0.19, 0.30)
            place = lambda r: np.array([np.interp(r, along, knots[:, i]) for i in (0, 1)])
            r = min(t + 0.5 * w, along[-1] - 0.06)
            c, e = place(r), place(r + 0.05) - place(r - 0.05)
            face = np.array([-e[1], e[0], 0]) * s
            face = face / np.linalg.norm(face)
            face = -face if face[1] > 0 else face
            cuts = [BACK - 0.25] + sorted(rng.uniform(BACK + 2, FRONT - 2, 2)) + [FRONT + 0.25]
            for z0, z1 in zip(cuts[:-1], cuts[1:]):
                p = np.array([c[0], c[1], 0]) + face * rng.uniform(-0.004, 0.006)
                f.board(WORLD, p + Z * (z0 + 0.004), p + Z * (z1 - 0.004), w - 0.012, 0.022, face, PLAIN, tone=float(rng.uniform(0.30, 0.52)))
            t += w


def floor(f):
    """Slabs in courses across the nave, those of the middle worn hollow, some sunk or cracked, on trodden earth."""
    rng = f.rng
    flat = Frame((0, FLOOR, 0), X, UP, up=-Z)                     # u = x, v = -z
    seed = int(rng.integers(1 << 28))
    marks = lambda mid: ([0] * len(mid), lambda key, p: PLAIN)
    sheet(f.stone, flat, rect(-SIDE - 0.05, -FRONT - 0.3, SIDE + 0.05, -BACK + 0.05), lambda u, v: -0.022 + 0.008 * noise(u * 3, v * 3, seed), lambda u, v: 0.26 + 0.08 * noise(u * 2, v * 2, seed + 1),
          marks, rng, step=0.3)
    v = -FRONT - 0.28
    while v < -BACK:
        deep = min(rng.uniform(0.46, 0.78), -BACK + 0.04 - v)
        if deep < 0.2:
            break
        u = -SIDE - rng.uniform(0, 0.4)
        while u < SIDE:
            w = rng.uniform(0.5, 1.15)
            a, b = max(u, -SIDE - 0.03), min(u + w, SIDE + 0.03)
            u += w
            if b - a < 0.15:
                continue
            g = 0.009
            jog = rng.normal(0, 0.006, 4)
            poly = Polygon([(a + g, v + g + jog[0]), (b - g, v + g + jog[1]), (b - g + jog[2], v + deep - g), (a + g + jog[3], v + deep - g)])
            pieces = [poly]
            if rng.random() < 0.2:                                  # cracked across
                x0, x1 = a + (b - a) * rng.uniform(0.25, 0.75, 2)
                cut = Polygon([(x0 - 0.004, v - 1), (x0 + 0.004, v - 1), (x1 + 0.004, v + deep + 1), (x1 - 0.004, v + deep + 1)])
                pieces = [p for p in shapely.get_parts(poly.difference(cut)) if p.area > 0.02]
            for p in pieces:
                c = p.centroid
                trodden = np.exp(-(c.x / 0.75) ** 2)
                tone = float(rng.uniform(0.52, 0.86)) * (1 + 0.16 * trodden)
                stone(f.stone, flat, p, 0.0075 + rng.uniform(-0.004, 0.003) - 0.004 * trodden, rng, PLAIN, base=-0.03, tone=tone, edge=0.013, step=0.2, tilt=0.004, rough=0.0022)
        v += deep


def shadows(surfaces):
    """What casts a shadow in the nave, coarse and without a look: all that stands or hangs free. Walls, floor and roof lie before the kit's, which cast
    theirs already."""
    out = Surface(SHADOW)
    for s in surfaces:
        if not s.count or s.material in FLAT:
            continue
        p, n, _, _, _, _, idx = s.arrays()
        levels = []
        for tri in idx[1:]:
            mid = p[tri].mean(1)
            free = (np.abs(mid[:, 0]) < SIDE - 0.12) & (mid[:, 1] > FLOOR + 0.09) & (mid[:, 1] < under(mid[:, 0]) - 0.32) & (mid[:, 2] > BACK + 0.1) & (mid[:, 2] < FRONT - 0.1)
            levels.append(tri[free])
        used, at = np.unique(np.concatenate(levels), return_inverse=True)
        if len(used):
            near, far = np.split(at.reshape(-1, 3), [len(levels[0])])
            out.add(WORLD, p[used], n[used], 1.0, PLAIN, [near, far, far])
    return out


def solid_walls(things):
    """The new faces stand up to half a metre before the kit's walls: they stop a body, under the windows only up to the sills."""
    foot, top = 0.0, 3.6
    for name, wall in walls().items():
        end = wall.region.bounds[2]
        gaps = [(m - HALF - 0.5 * SPLAY, m + HALF + 0.5 * SPLAY, SILL - 0.8 * SPLAY) for m in wall.middles]
        if name == "front":
            gaps = [(SIDE - 1.17, SIDE + 1.17, None)]
        edges = [0.0] + [e for g in gaps for e in g[:2]] + [end]
        spans = [(edges[2 * k], edges[2 * k + 1], top) for k in range(len(gaps) + 1)] + [(a, b, sill) for a, b, sill in gaps if sill]
        thick = 0.24 if name == "front" else 0.42
        for a, b, high in spans:
            lo, hi = wall.frame.point(np.array([[a, foot, -thick], [b, high, 0.0]]))
            things.solid("wall", (lo + hi) / 2, np.abs(hi - lo))


def build(f):
    f.painting = Surface("mat_nave_saints", grain=True)
    for k, (name, wall) in enumerate(walls().items()):
        plaster(f, name, wall, {"right": 9, "left": 6, "back": 3, "front": 5}[name], 811 + 97 * k)
        for i, u in enumerate(wall.middles):
            reveal(f, wall, u, 77 + 13 * i + 5 * k)
    roof(f)
    for z in TRUSSES:
        truss(f, z)
    floor(f)
    things = nave_things.Notes()
    solid_walls(things)
    seen = [f.rubble, f.stone, f.plaster, f.painting, f.wood, f.iron] + nave_things.furnish(f, things)
    return seen + [shadows(seen)]
