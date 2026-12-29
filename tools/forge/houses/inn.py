"""The village inn: outside a house of rubble below and timber above under a shingled roof, inside flagstones, lime plaster, oak beams, boards and
the stair. The kit's pieces keep all collision (tools/world/build_inn.gd); every inner face stands where theirs does.

The inn's front looks to +Z, x -6 to 4, z -8 to 0. The outside is built like any house with its ridge along Z and turned into place (`Turned`)."""
import numpy as np
import shapely
from shapely.geometry import Polygon
from shapely.ops import unary_union

import flags
import layout
import masonry
from layout import Opening
from masonry import rect
from mesh import Frame, Surface, fbm, noise, panel, sheet, stone, torus

PLAIN = (layout.AGE_PLAIN, 0.0)
UP, X, Z = np.array([0.0, 1.0, 0]), np.array([1.0, 0, 0]), np.array([0, 0, 1.0])
WORLD = Frame((0, 0, 0), X, Z)
MIDDLE = np.array([-1.0, 0.0, -4.0])
FY, UY = 0.06, 3.0                                # what one walks on below and above (build_inn.gd)
WALL = 0.2                                        # how thick every wall is
WEST, EAST, BACK, FRONT = -6.0, 4.0, -8.0, 0.0    # its outer faces
STAIR_X, STAIR_FOOT, TREADS, GOING, HALF_WIDE = -4.8, -3.3, 13, 0.30, 0.88
HOLE_X, HOLE_Z = -4.0, -4.0                       # the stairwell: x below, z below
BEAMS = (-1.52, -4.0, -6.0)                       # the taproom's great beams, along X; on the last two stand the walls above
HATCH = (6.30, 7.02, 1.72)                        # the cupboard under the stair: from, to (-z) and how high

# storey, side, where its middle is, kind: the kit's openings
WINDOWS = ((0, "front", -5, "wide-flat"), (0, "front", -3, "wide-flat"), (0, "front", -1, "door-flat"), (0, "front", 1, "wide-flat"), (0, "front", 3, "wide-flat"),
           (0, "back", -3, "thin-round"), (0, "back", 1, "wide-flat"), (0, "west", -3, "wide-round"), (0, "east", -5, "thin-round"), (0, "east", -1, "wide-flat"),
           (1, "front", -5, "wide-flat"), (1, "front", -1, "wide-flat"), (1, "front", 1, "wide-flat"), (1, "front", 3, "wide-flat"),
           (1, "back", 1, "wide-flat"), (1, "west", -3, "wide-round"), (1, "east", -7, "thin-round"), (1, "east", -3, "wide-flat"))
GRID = {("front", 1), ("back", 3), ("west", 0), ("east", 3)}      # modules of close studding above: side, how many from the left


class Turned:
    """A surface of the house with its ridge along Z, in the inn's frame."""

    def __init__(self, surface):
        self.s, self.material, self.grain, self.count = surface, surface.material, surface.grain, surface.count

    def arrays(self):
        p, n, tone, mark, uv, t, idx = self.s.arrays()
        turn = lambda a: np.stack([a[:, 2], a[:, 1], -a[:, 0]], 1)
        return turn(p) + MIDDLE, turn(n), tone, mark, uv, turn(t), idx


def from_left(side, at):
    """How far along the wall, seen from outside, the kit's place `at` (x or z) is."""
    return {"front": at - WEST, "east": -at, "back": EAST - at, "west": at - BACK}[side]


def house():
    frames = {"front": ((-4, 0, -5), (0, 0, 1), (-1, 0, 0), 10.0), "east": ((-4, 0, 5), (1, 0, 0), (0, 0, 1), 8.0),
              "back": ((4, 0, 5), (0, 0, -1), (1, 0, 0), 10.0), "west": ((4, 0, -5), (-1, 0, 0), (0, 0, -1), 8.0)}
    walls = []
    for side, (o, along, out, wide) in frames.items():
        w = layout.Wall(np.array(o, float), np.array(along, float), np.array(out, float), wide)
        count = int(wide / layout.MODULE_M)
        w.styles = [["stone"] * count, ["grid" if (side, i) in GRID else "plaster" for i in range(count)]]
        w.openings = [Opening(kind, from_left(s, at), storey, "" if kind.startswith("door") else "open") for storey, s, at, kind in WINDOWS if s == side]
        walls.append(w)
    chimney = (np.array([-1.0, 9.6, 4.22]), 1.25, 0.96, 3.75)
    return layout.House("poi_inn", walls, 2, [chimney], chimney[0][1] + chimney[3], (0.0, 0.0, 8.36, 10.36, 0.045), 5077, layout.Roof(np.array([0, 6.596, 0.0]), 8, 10.0))


def outside(forge):
    f = forge(house())
    surfaces = f.run()
    pole(f)
    return [Turned(s) for s in surfaces]


def pole(f):
    """The pole of the inn's great lantern: a peeled trunk, its arm let in and propped."""
    there = lambda x, y, z: np.array([-4.0 - z, y, x + 1.0])       # from the inn's frame into the house's
    look, along = np.array([-1.0, 0, 0]), np.array([0, 0, 1.0])
    f.timber_beam(WORLD, there(2.2, -0.5, 3.4), there(2.2, 4.62, 3.4), 0.185, 0.185, look, PLAIN, chamfer=0.045, rough=0.011, bow=0.022, seg=0.4)
    f.timber_beam(WORLD, there(2.34, 4.45, 3.4), there(1.02, 4.47, 3.4), 0.11, 0.10, look, PLAIN, bow=0.01)
    f.timber_beam(WORLD, there(2.19, 3.72, 3.4), there(1.56, 4.42, 3.4), 0.08, 0.075, look, PLAIN, bow=0.012)
    for k in range(5):                                             # stones wedged round its foot
        a = k * 1.257 + f.rng.normal(0, 0.12)
        at = there(2.2 + 0.23 * np.cos(a), 0.0, 3.4 + 0.23 * np.sin(a))
        stone(f.stone, Frame(at, np.array([np.cos(a + 1.5), 0, np.sin(a + 1.5)]), UP), rect(-0.13, -0.1, 0.13, 0.1), f.rng.uniform(0.05, 0.12), f.rng, PLAIN, base=-0.3,
              tone=float(f.rng.uniform(0.7, 1.0)), edge=0.03, tilt=0.12)


# ---------------------------------------------------------------------------------------------------------------------------- inside

class Face:
    """One side of a wall: u along it, to the right as one looks at it from the room, v up from `foot`. `doors` and `windows`: (u, kind)."""

    def __init__(self, origin, along, out, u0, u1, foot=0.0, high=2.985, windows=(), doors=()):
        self.frame = Frame(np.asarray(origin, float) + UP * foot, along, out)
        self.u0, self.u1, self.high, self.foot = u0, u1, high, foot
        self.windows = [Opening(k, u, 0) for u, k in windows]
        self.doors = [Opening("door-flat", u, 0) for u in doors]
        self.wall = layout.Wall(np.zeros(3), X, Z, u1, [["plaster"]], self.windows + self.doors)


def outer(side, storey):
    """The inner face of an outer wall."""
    o, along, out, wide = {"front": ((EAST, 0, FRONT - WALL), -X, -Z, 10.0), "back": ((WEST, 0, BACK + WALL), X, Z, 10.0),
                           "west": ((WEST + WALL, 0, FRONT), -Z, X, 8.0), "east": ((EAST - WALL, 0, BACK), Z, -X, 8.0)}[side]
    here = [(wide - from_left(s, at), kind) for level, s, at, kind in WINDOWS if s == side and level == storey]
    return Face(o, along, out, WALL - 0.03, wide - WALL + 0.03, UY * storey, windows=[h for h in here if not h[1].startswith("door")],
                doors=[u for u, k in here if k.startswith("door")])


def lime(f, face, count, laths, cuts=()):
    """Lime plaster over the whole face, wavy and mended; where it has fallen the rubble or the laths show. `cuts`: the u where a wall between
    two rooms meets it. No triangle reaches over one, since each is lit by the light of one room alone (DayWindowRoom)."""
    rng, seed = f.rng, int(f.rng.integers(1 << 28))
    region = rect(face.u0, 0.0, face.u1, face.high)
    holes = unary_union([Polygon(o.outline(0.012)) for o in face.wall.openings]) if face.wall.openings else Polygon()
    region = region.difference(holes)
    low = 0.35 if laths else 0.12
    gone, rims = f.bare(region, face.wall, low, face.high - 0.2, count, seed)
    marks = lambda mid: ([0] * len(mid), lambda key, p: PLAIN)
    shapely.prepare(gone)
    shapely.prepare(holes)
    fallen = lambda u, v: shapely.contains_xy(gone, u, v) if not gone.is_empty else np.zeros(np.shape(u), bool)

    def height(u, v):
        h = 0.010 + 0.020 * fbm(u * 0.55, v * 0.55, seed + 5) + 0.007 * noise(u * 2.3, v * 2.3, seed + 6) + 0.002 * noise(u * 8, v * 8, seed + 8)
        if not holes.is_empty:
            h = h * np.clip(shapely.distance(holes, shapely.points(u, v)) / 0.18, 0, 1)
        return np.where(fallen(u, v), -0.055, h)
    strips = [rect(u0, 0.0, u1, face.high) for u0, u1 in zip((face.u0, *sorted(cuts)), (*sorted(cuts), face.u1))]
    for strip in strips:
        sheet(f.plaster, face.frame, region.intersection(strip), height, lambda u, v: np.where(fallen(u, v), 0.35, 1.0), marks, rng, step=0.17, extra=rims, far=0.6)
    for g in (gone.geoms if hasattr(gone, "geoms") else [gone]):
        if g.is_empty or g.geom_type != "Polygon":
            continue
        if not laths:
            f.skin(face.frame, g.buffer(0.03).intersection(region), [], marks, limits=lambda u, v: (-0.05, -0.006), shade=0.55)
            continue
        u0, v0, u1, v1 = g.bounds
        v = v0 + 0.02
        while v < v1:
            line = shapely.LineString([(u0 - 0.05, v), (u1 + 0.05, v + rng.normal(0, 0.01))]).intersection(g.buffer(0.03))
            for l in (part for strip in strips for part in shapely.get_parts(line.intersection(strip))):
                if l.geom_type == "LineString" and l.length > 0.08 and rng.random() > 0.1:
                    f.board(face.frame, (*l.coords[0], -0.026), (*l.coords[-1], -0.026), 0.032, 0.012, Z, PLAIN, tone=float(rng.uniform(0.38, 0.6)))
            v += rng.uniform(0.046, 0.062)


def oak(f, face, a, b, wide, front, deep=0.10, **more):
    """A timber of the wall, its face `front` before the plaster."""
    f.timber(face.frame, a, b, wide * f.rng.uniform(0.93, 1.07), front, PLAIN, deep=deep, **({"rough": 0.006, "bow": 0.010} | more))


def openings(f, face, framed):
    """Sills, lintels and, in a wall of timber, the posts of the windows; dressed stones round the arched ones below."""
    rng = f.rng
    for o in face.windows:
        ring = o.outline()
        half, sill, top = abs(ring[:, 0] - o.u).max(), ring[:, 1].min(), ring[:, 1].max()
        if o.round and not framed:
            spring = np.sort(ring[ring[:, 0] == ring[:, 0].max()][:, 1])[-1]
            around = [p.difference(Polygon(ring)) for p in masonry.surround(ring, spring, rng, 0.12)]
            f.lay(face.wall, face.frame, [(p, -0.05) for p in masonry.fit(around, [])], tall=(0.030, 0.045), tone=(0.42, 0.66), tilt=0.02)
            continue
        f.board(face.frame, (o.u - half - 0.13, sill - 0.012, 0.035), (o.u + half + 0.13, sill - 0.012 + rng.normal(0, 0.004), 0.035), 0.045, 0.20, Z, PLAIN, tone=0.55)      # the sill
        if not o.round:
            oak(f, face, (o.u - half - 0.24, top + 0.10), (o.u + half + 0.24, top + 0.10), 0.20, 0.052)
        else:
            oak(f, face, (o.u - half - 0.10, top + 0.12), (o.u + half + 0.10, top + 0.12), 0.14, 0.040)
        if framed:
            oak(f, face, (o.u - half - 0.13, sill - 0.09), (o.u + half + 0.13, sill - 0.09), 0.12, 0.034)
        for way in (-1, 1) if framed or not o.round else ():
            x = o.u + way * (half + 0.055)
            oak(f, face, (x, sill), (x, top + (0.02 if not o.round else 0.06)), 0.115, 0.036)


def frame_of(f, face, posts, braces=(), rail=None, foot=0.16):
    """The oak in a wall of timber and plaster: sole and head plate, posts at `posts`, braces (u at the foot, u at the head), a rail where nothing is in its way."""
    rng = f.rng
    gaps = sorted((o.u - 0.72, o.u + 0.72) for o in face.doors)
    at = face.u0
    for a, b in gaps + [(face.u1, None)]:
        if a - at > 0.08:
            oak(f, face, (at, 0.5 * foot), (a, 0.5 * foot), foot, 0.040, deep=0.10)
        at = b
    oak(f, face, (face.u0, face.high - 0.08), (face.u1, face.high - 0.08), 0.17, 0.044, deep=0.10, bow=0.015)
    for u in posts:
        oak(f, face, (u, foot), (u + rng.normal(0, 0.01), face.high - 0.16), 0.16, 0.034)
    for a, b in braces:
        oak(f, face, (a, foot), (b, face.high - 0.16), 0.13, 0.024, bow=0.03)
    if rail is not None:
        stops = sorted([(o.u - 0.72, o.u + 0.72) for o in face.doors] + [(o.u - 0.80, o.u + 0.80) for o in face.windows if rail > 0.9] + [(u - 0.07, u + 0.07) for u in posts])
        at = face.u0
        for a, b in stops + [(face.u1, face.u1)]:
            if a - at > 0.25:
                oak(f, face, (at, rail + rng.normal(0, 0.02)), (a, rail + rng.normal(0, 0.02)), 0.12, 0.018)
            at = max(at, b)
    for o in face.doors:                                           # over the door frame up to the plate
        for way in (-1, 1):
            oak(f, face, (o.u + way * 0.66, 2.34), (o.u + way * 0.66, face.high - 0.16), 0.13, 0.026)


def boarding(f, x0, z0, x1, z1, y, wide=(0.17, 0.31), thick=0.030, tone=(0.40, 0.72), longest=4.2):
    """Floor or ceiling boards along X, their upper side at `y`."""
    rng = f.rng
    z = z0
    while z < z1 - 0.02:
        w = rng.uniform(*wide)
        w = z1 - z if z1 - z - w < 0.12 else w
        cuts, x = [x0], x0
        while x1 - x > longest + 0.6:
            x += rng.uniform(0.55, 1.0) * longest
            cuts.append(x)
        cuts.append(x1)
        for a, b in zip(cuts[:-1], cuts[1:]):
            dip = -abs(rng.normal(0, 0.0022))
            f.board(WORLD, (a + 0.002, y - 0.5 * thick + dip, z + 0.5 * w), (b - 0.002, y - 0.5 * thick + dip + rng.normal(0, 0.0012), z + 0.5 * w), w - rng.uniform(0.004, 0.011), thick, UP,
                    PLAIN, tone=float(rng.uniform(*tone)), seg=0.9)
        z += w


def joists(f, x0, x1, z0, z1, top, step=0.56, wide=0.115, deep=0.13, tone=(0.34, 0.52), skip=lambda x: False):
    rng = f.rng
    count = max(1, int(round((x1 - x0) / step)))
    for k in range(count):
        x = x0 + (k + 0.5) * (x1 - x0) / count + rng.normal(0, 0.015)
        if skip(x):
            continue
        beam = (x, top - 0.5 * deep, z0), (x + rng.normal(0, 0.015), top - 0.5 * deep, z1)
        f.timber_beam(WORLD, *beam, wide * rng.uniform(0.88, 1.1), deep, UP, PLAIN, tone=float(rng.uniform(*tone)), chamfer=0.014, rough=0.006, bow=0.012, seg=0.45)


def stair(f):
    """Thirteen worn treads between two strings, boarded in below, a cupboard door in the boards, a rope for the hand along the wall."""
    rng = f.rng
    rise = (UY - FY) / TREADS
    x0, x1 = STAIR_X - HALF_WIDE, STAIR_X + HALF_WIDE
    for k in range(TREADS):
        top, front = FY + (k + 1) * rise, STAIR_FOOT - k * GOING
        tread(f, x0 + 0.03, x1 - 0.03, front + 0.035, front - GOING - 0.02, top, 0.042, rng.uniform(0.010, 0.018), float(rng.uniform(0.46, 0.66)))
        f.board(WORLD, (x0 + 0.03, top - 0.042 - 0.5 * (rise - 0.042), front - 0.012), (x1 - 0.03, top - 0.042 - 0.5 * (rise - 0.042), front - 0.012), rise - 0.036, 0.022, Z, PLAIN,
                tone=float(rng.uniform(0.34, 0.5)))
    slope = rise / GOING
    middle = lambda z: FY + rise - 0.138 + slope * (STAIR_FOOT - z)
    for x, end in ((x0 + 0.005, -7.0), (x1 - 0.03, -6.74)):
        f.timber_beam(WORLD, (x, middle(-3.14), -3.14), (x, middle(end), end), 0.32, 0.062, X, PLAIN, tone=0.5, chamfer=0.012, rough=0.006, bow=0.008, seg=0.4)
    side = Frame((x1 - 0.035, 0, 0), -Z, X)                        # the boards below the string, looking into the room: u = -z
    under = lambda u: min(middle(-u) - 0.10, 2.95)
    u = 3.42
    while u < 7.78:
        w = min(rng.uniform(0.15, 0.25), 7.8 - u)
        c = u + 0.5 * w
        head = under(c)
        if head > FY + 0.06:
            cut = slope if head < 2.95 else 0.0
            pieces = [(FY + 0.004, head)]
            if HATCH[0] - 0.02 < c < HATCH[1] + 0.02:
                pieces = [(HATCH[2] + 0.02, head)]
            for lo, hi in pieces:
                if hi - lo > 0.05:
                    f.board(side, (c, lo, 0.0), (c + rng.normal(0, 0.003), hi, 0.0), w - rng.uniform(0.003, 0.008), 0.026, Z, PLAIN, tone=float(rng.uniform(0.42, 0.66)), tip=cut)
        u += w
    ends = [(3.42, 0.0), (7.8, 0.0), (7.8, 2.95)] + [(q, max(under(q), 0.0)) for q in np.linspace(6.9, 3.42, 8)]
    panel(f.wood, side, Polygon(ends).buffer(0), -0.016, 1, 0.08, PLAIN)      # no light through their joints
    f.leaf(side, (HATCH[0] + 0.004, 0.012), 1, 0.05, HATCH[1] - HATCH[0] - 0.01, FY + 0.03, lambda s: HATCH[2], PLAIN, count=4)
    ring(f, np.array([x1 - 0.035 + 0.036, 1.02, -HATCH[1] + 0.09]), 0.036, 0.006)
    for k, z in enumerate(np.linspace(-3.9, -6.7, 4)):             # the rope, through iron rings in the wall
        at = np.array([WEST + WALL + 0.045, middle(z) + 0.98, z])
        f.strap(Frame(at, Z, X), (-0.05, 0.0, -0.030), (0.05, 0.0, -0.030), Z, PLAIN, wide=0.05)
        ring(f, at + X * 0.012, 0.030, 0.006)
        if k:
            rope(f, last + X * 0.012, at + X * 0.012, 0.07)
        last = at


def tread(f, x0, x1, front, back, top, thick, hollow, tone):
    """One step, trodden hollow in the middle, its nose worn round."""
    n = 15
    x = np.linspace(x0, x1, n)
    wear = hollow * np.exp(-((x - 0.5 * (x0 + x1)) / 0.40) ** 2)
    profile = [(back, 0.0, 0.4), (front - 0.10, 0.0, 0.6), (front - 0.030, -0.004, 1.0), (front - 0.006, -0.014, 1.3), (front, -0.026, 1.2), (front - 0.003, -thick + 0.004, 0.3), (back, -thick, 0.0)]
    seed = int(f.rng.integers(1 << 28))
    grid = np.array([[(q, top + dy - w * share + 0.0015 * float(noise(q * 9, z * 14, seed)), z) for q, w in zip(x, wear)] for z, dy, share in profile])
    rows = len(profile)
    d = np.cumsum([0] + [np.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(profile[:-1], profile[1:])])
    tangent = np.gradient(grid, axis=0)
    normal = np.cross(np.gradient(grid, axis=1), tangent)
    normal *= np.sign(normal[0, 0, 1]) if abs(normal[0, 0, 1]) > 1e-9 else 1
    i, j = np.meshgrid(np.arange(rows - 1), np.arange(n - 1), indexing="ij")
    a = (i * n + j).ravel()
    tri = np.concatenate([np.stack([a, a + 1, a + n + 1], 1), np.stack([a, a + n + 1, a + n], 1)])
    shift = f.rng.uniform(0, 1, 2)
    uv = np.stack([np.repeat(d, n) / 0.8 + shift[0], np.tile(x, rows) / 0.8 + shift[1]], 1)
    shade = tone * (1 + 0.28 * np.exp(-((x - 0.5 * (x0 + x1)) / 0.42) ** 2))
    f.wood.add(WORLD, grid.reshape(-1, 3), normal.reshape(-1, 3), np.tile(shade, rows), PLAIN, [tri], uv, np.tile(Z, (rows * n, 1)))


def ring(f, at, wide, thick):
    """An iron ring hanging flat against the wall x = const."""
    torus(f.iron, Frame(at, Z, X), (0, -wide, 0), wide, thick, 0.1, PLAIN)


def rope(f, a, b, sag):
    s = np.linspace(0, 1, 9)
    p = a + (b - a) * s[:, None] - UP * (sag * 4 * s * (1 - s))[:, None] - UP * 0.055
    for q, r in zip(p[:-1], p[1:]):
        f.timber_beam(WORLD, q, r, 0.024, 0.024, X, PLAIN, tone=0.85, chamfer=0.007, rough=0.001, bow=0, seg=1.0)


def inside(forge):
    class Room(forge):
        """All its marks are plain: soot and damp come from the material's own box (mat_inn_plaster)."""

        def mark(self, wall, u, v):
            return PLAIN

        def sheet_marks(self, wall):
            return lambda mid: ([0] * len(mid), lambda key, p: PLAIN)

        def board(self, frame, a, b, wide, thick, out, mark, **more):
            super().board(frame, a, b, wide, thick, out, mark, **({"tone": float(self.rng.uniform(0.42, 0.64))} | more))

    f = Room(layout.House("poi_inn_inside", [], 1, [], 0.0, (), 6120))
    f.plaster = Surface("mat_inn_plaster")
    rng = f.rng
    # -- the taproom
    for side, count in (("front", 3), ("back", 4), ("west", 3), ("east", 3)):
        face = outer(side, 0)
        lime(f, face, count, False)
        openings(f, face, False)
    door = outer("front", 0)
    f.door_frame(door.wall, Frame((WEST, 0, FRONT), X, Z), Opening("door-flat", 5.0, 0))
    flags.flags(f, (-5.85, -7.85, 3.85, -0.14), FY - 0.004, worn=((-1.0, -1.0, 1.0), (-1.7, -2.0, 1.4), (1.6, -3.3, 1.5), (-3.0, -4.6, 1.5), (-4.6, -2.2, 1.1), (0.4, -7.0, 0.9)), tone=(0.40, 0.74), earth=0.2,
                gone=0.03)
    inner = (WEST + WALL, EAST - WALL)
    under = UY - 0.030                                             # the boards' lower side
    low = under - 0.13
    for z, x0 in zip(BEAMS, (WEST + 0.1, WEST + 0.1, HOLE_X)):
        f.timber_beam(WORLD, (x0, low - 0.075, z), (EAST - 0.1, low - 0.075 + rng.normal(0, 0.012), z), 0.24, 0.23, UP, PLAIN, tone=0.42, chamfer=0.03, rough=0.011, bow=0.022, seg=0.35)
    f.timber_beam(WORLD, (HOLE_X + 0.09, under - 0.10, HOLE_Z), (HOLE_X + 0.09, under - 0.10, BACK + 0.1), 0.17, 0.20, UP, PLAIN, tone=0.42, chamfer=0.02, rough=0.008, seg=0.4)     # along the stairwell
    f.timber_beam(WORLD, (WEST + 0.1, under - 0.09, -7.24), (HOLE_X, under - 0.09, -7.24), 0.12, 0.17, UP, PLAIN, tone=0.42, seg=0.5)           # under the landing
    marks = (FRONT - 0.1, *BEAMS, BACK + 0.1)
    for a, b in zip(marks[1:], marks[:-1]):
        joists(f, inner[0] if a >= HOLE_Z else HOLE_X + 0.18, inner[1], a + 0.02, b - 0.02, under)
    stair(f)
    # -- the floors above and what lies over them, room by room: the light of each stays its own (DayWindowRoom)
    rooms = {"rented": (0.0, -5.9, 3.9, -0.1), "loft": (HOLE_X, -5.9, 0.0, -0.1), "loft_front": (-5.9, -3.9, HOLE_X, -0.1), "corridor": (HOLE_X, -7.9, 3.9, -5.9), "landing": (-5.9, -7.9, HOLE_X, -7.2)}
    for name, (x0, z0, x1, z1) in rooms.items():
        boarding(f, x0, z0, x1, z1, UY)
    for name, (x0, z0, x1, z1) in (rooms | {"landing": (-5.9, -7.9, HOLE_X, -3.9)}).items():
        boarding(f, x0, z0, x1, z1, 2 * UY + 0.012, tone=(0.34, 0.58))
        joists(f, max(x0, inner[0]), min(x1, inner[1]), z0, z1, 2 * UY - 0.018, step=0.66, deep=0.11)
    # -- the walls above
    for side, posts, braces in (("front", (2.0, 4.0 + 0.1, 6.0, 8.0), ((7.75, 6.25),)), ("back", (2.0, 3.9, 6.0, 8.0), ((2.25, 3.65), (5.75, 4.2))), ("west", (2.0, 4.1, 6.0), ((0.4, 1.75), (5.75, 4.4))),
                                ("east", (2.05, 4.0, 6.0), ((2.3, 3.75), (7.6, 6.3)))):
        face = outer(side, 1)
        lime(f, face, 3, True, {"front": (EAST + 0.1, EAST + 4.1), "back": (1.9,), "west": (3.9,), "east": (2.1,)}[side])
        frame_of(f, face, posts, braces, rail=None)
        openings(f, face, True)
    partitions(f)
    return [f.plaster, f.rubble, f.stone, f.wood, f.iron]


def partitions(f):
    """The walls between the rooms above, oak and daub, seen from both sides."""
    # corridor | rooms at z = -6: doors to the loft (x -1) and the rented room (x 1)
    f_north = Face((EAST, 0, -6.0), -X, -Z, 0.17, 8.0, UY, doors=(3.0, 5.0))
    f_rented = Face((0.0, 0, -5.8), X, Z, 0.0, 3.83, UY, doors=(1.0,))
    f_loft = Face((HOLE_X, 0, -5.8), X, Z, -0.02, 3.82, UY, doors=(3.0,))
    # loft | rented room at x = 0
    f_east = Face((0.0, 0, -0.2), -Z, X, -0.03, 5.6, UY)
    f_west = Face((-0.2, 0, -5.8), Z, -X, 0.0, 5.63, UY)
    # the stairwell: east at x = -4 with the door at the landing, south at z = -4
    f_hall = Face((HOLE_X, 0, -6.0), -Z, X, 0.0, 1.83, UY, doors=(1.0,))
    f_beside = Face((HOLE_X, 0, -3.8), -Z, X, 0.0, 2.0, UY)
    f_stairs = Face((HOLE_X - 0.2, 0, -8.0), Z, -X, 0.17, 4.0, UY, doors=(1.0,))
    f_south = Face((HOLE_X - 0.2, 0, HOLE_Z), -X, -Z, 0.0, 1.63, UY)
    f_front = Face((-6.0, 0, -3.8), X, Z, 0.17, 2.0, UY)
    work = ((f_north, (1.0, 7.0), ((1.2, 2.1), (7.75, 7.2)), 1), (f_rented, (2.9,), ((3.7, 3.05),), 1), (f_loft, (1.1,), ((0.1, 0.95),), 1), (f_east, (1.85, 3.75), ((0.05, 1.7), (3.6, 2.0)), 2),
            (f_west, (1.85, 3.75), ((1.7, 0.1), (3.9, 5.5)), 2), (f_hall, (), (), 0), (f_beside, (1.0,), ((1.15, 1.9),), 1), (f_stairs, (2.9,), ((3.05, 3.9),), 1), (f_south, (0.85,), (), 1),
            (f_front, (1.0,), ((0.2, 0.9),), 1))
    for face, posts, braces, count in work:
        lime(f, face, count, True)
        frame_of(f, face, posts, braces, rail=1.18 if face in (f_east, f_west, f_beside, f_front) else None)
    f.timber_beam(WORLD, (HOLE_X - 0.09, UY - 0.02, -3.89), (HOLE_X - 0.09, 2 * UY - 0.02, -3.89), 0.26, 0.26, Z, PLAIN, tone=0.5, chamfer=0.022, seg=0.4)      # the one corner that stands into a room
    for face, u in ((f_north, 3.0), (f_north, 5.0), (f_hall, 1.0)):
        f.door_frame(face.wall, face.frame, Opening("door-flat", u, 0))


def boards(forge):
    """What is nailed before a window from inside: five old boards on two ledges, its middle at the origin, looking to +Z."""
    f = forge(layout.House("poi_inn_boards", [], 0, [], 0.0, (), 931))
    rng = f.rng
    u = -0.66
    while u < 0.62:
        w = min(rng.uniform(0.2, 0.32), 0.68 - u)
        f.board(WORLD, (u + 0.5 * w, -0.72 + rng.uniform(-0.05, 0.03), 0.0), (u + 0.5 * w + rng.normal(0, 0.008), 0.71 + rng.uniform(-0.03, 0.05), rng.normal(0, 0.003)), w - rng.uniform(0.004, 0.012), 0.028, Z,
                PLAIN, tone=float(rng.uniform(0.42, 0.7)))
        u += w
    panel(f.wood, WORLD, rect(-0.64, -0.68, 0.66, 0.68), -0.010, 1, 0.06, PLAIN)
    panel(f.wood, WORLD, rect(-0.64, -0.68, 0.66, 0.68), -0.016, -1, 0.3, PLAIN)
    for v, lean in ((-0.42, 0.02), (0.38, -0.03)):
        a, b = np.array([-0.70, v, 0.028]), np.array([0.72, v + lean, 0.028])
        f.board(WORLD, a, b, 0.11, 0.028, Z, PLAIN, tone=0.55)
        for s in np.linspace(0.08, 0.92, 6):
            f.nail(WORLD, a + (b - a) * s + Z * 0.016)
    return [f.wood, f.iron]
