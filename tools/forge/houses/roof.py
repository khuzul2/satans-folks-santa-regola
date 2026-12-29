"""What the finer houses have above their walls instead of thatch: a roof of split larch shingles on the kit's boards, bargeboards, purlins, gables of boards or
of timber and plaster, and the small roof over the door. The ridge runs along Z."""
import numpy as np
from shapely.geometry import Polygon

from layout import AGE_PLAIN
from masonry import rect
from mesh import Frame, fbm, panel

# The kit's roof boards by the distance from the ridge (metres, by how broad the house is): their top, on which the shingles lie, and their lower side.
TOP = {6: ((0, 4.34), (0.3, 3.95), (0.6, 3.51), (0.9, 3.08), (1.2, 2.66), (1.5, 2.25), (1.8, 1.84), (2.1, 1.44), (2.4, 1.08), (2.7, 0.73), (3.0, 0.40), (3.3, 0.09), (3.6, -0.22), (3.96, -0.60)),
       8: ((0, 5.60), (0.3, 5.21), (0.6, 4.78), (0.9, 4.36), (1.2, 3.95), (1.5, 3.54), (1.8, 3.13), (2.1, 2.73), (2.4, 2.34), (2.7, 1.96), (3.0, 1.60), (3.3, 1.23), (3.6, 0.88), (3.9, 0.54),
           (4.2, 0.22), (4.5, -0.10), (4.8, -0.42), (4.96, -0.59))}
UNDER = {6: ((0, 3.83), (0.6, 2.97), (1.2, 2.14), (1.8, 1.33), (2.4, 0.61), (3.0, -0.04), (3.3, -0.34)),
         8: ((0, 5.10), (0.6, 4.25), (1.2, 3.43), (1.8, 2.62), (2.4, 1.85), (3.0, 1.12), (3.6, 0.42), (4.2, -0.21))}
OVER_EAVE, OVER_GABLE = 0.14, 0.94         # how far the shingles reach beyond the boards' foot and beyond the gable walls
WORLD = Frame((0, 0, 0), (1, 0, 0), (0, 0, 1))
UP = np.array([0.0, 1.0, 0.0])
PLAIN = (AGE_PLAIN, 0.0)


class Slope:
    """One side of a roof: s metres up from the eave along its curve, t along the ridge, h out of it."""

    def __init__(self, ridge, along, way, profile, beyond=0.0):
        self.o, self.along, self.way = np.asarray(ridge, float), np.asarray(along, float), np.asarray(way, float)
        x, y = np.array(profile, float).T
        end = x[-1] + beyond
        y = np.append(y, y[-1] + (y[-1] - y[-2]) / (x[-1] - x[-2]) * beyond) if beyond else y
        x = np.append(x, end) if beyond else x
        fine = np.linspace(end, 0, 160)
        high = np.interp(fine, x, y)
        self.s = np.concatenate([[0], np.cumsum(np.hypot(np.diff(fine), np.diff(high)))])
        self.x, self.y = fine, high
        k = np.ones(9) / 9
        smooth = lambda a: np.convolve(np.pad(a, 4, mode="edge"), k, "valid")
        dx, dy = smooth(np.gradient(fine, self.s)), smooth(np.gradient(high, self.s))
        size = np.hypot(dx, dy)
        self.dx, self.dy = dx / size, dy / size
        self.long = self.s[-1]

    def axes(self, s):
        """Up the slope and out of it."""
        dx, dy = np.interp(s, self.s, self.dx)[..., None], np.interp(s, self.s, self.dy)[..., None]
        return self.way * dx + UP * dy, self.way * dy - UP * dx

    def at(self, s, t, h):
        s, t, h = np.broadcast_arrays(np.asarray(s, float), np.asarray(t, float), np.asarray(h, float))
        return self.o + self.way * np.interp(s, self.s, self.x)[..., None] + UP * np.interp(s, self.s, self.y)[..., None] + self.along * t[..., None] + self.axes(s)[1] * h[..., None]


def shingles(f, slope, t0, t1, show=0.23, gone=0.012, grain=0.8, tone=0.92, parts=1):
    """Courses of split shingles from the eave to the ridge, each lapped by the next; single ones have curled, slipped or gone. `parts`: in how many lengths
    what lies below them follows a ridge that is not straight."""
    rng, seed = f.rng, int(f.rng.integers(1 << 28))
    courses = max(2, int(round(slope.long / show)))
    show = slope.long / courses
    lie = lambda s, t: 0.012 + 0.016 * (1 + fbm(np.asarray(s) * 0.45, np.asarray(t) * 0.4, seed))      # an old roof is nowhere flat
    age = lambda s, t: 1 + 0.2 * fbm(np.asarray(s) * 0.5, np.asarray(t) * 0.9, seed + 7)
    rows = []
    for c in range(-1, courses):                               # the first course lies double
        t = t0 - rng.uniform(0, 0.12)
        while t < t1:
            wide = rng.uniform(0.085, 0.2)
            a, b = max(t, t0) + 0.002, min(t + wide, t1) - rng.uniform(0.002, 0.007)
            t += wide
            if b - a < 0.03 or (c > 0 and rng.random() < gone):
                continue
            slip = -rng.uniform(0.03, 0.09) if c > 0 and rng.random() < 0.02 else 0.0
            foot = max(c, 0) * show + rng.uniform(-0.016, 0.016) + slip
            lift = (0.046 if c >= 0 else 0.024) + rng.normal(0, 0.0035)
            curl = rng.uniform(0.012, 0.035, 2) * rng.permutation([1, 0.2]) if rng.random() < 0.05 else np.abs(rng.normal(0, 0.003, 2))
            rows.append((a, b, foot, min(foot + show * 1.4, slope.long + 0.03), lift + curl[0], lift + curl[1], float(np.exp(rng.normal(0, 0.17))), rng.uniform(0, 1), rng.uniform(0, 1)))
    a, b, foot, head, ha, hb, own, u, v = np.array(rows).T
    k = len(a)
    s = np.stack([foot, foot, head, head], 1)
    side = np.stack([a, b, b, a], 1)
    low = lie(s, side)
    top = slope.at(s, side, low + np.stack([ha, hb, np.full(k, 0.014), np.full(k, 0.014)], 1))
    up, out = slope.axes(s)
    tilt = ((0.5 * (ha + hb) - 0.014) / (head - foot))[:, None, None]
    normal = out + up * tilt
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    shade = tone * own[:, None] * age(s, side) * np.array([1.0, 1.0, 0.5, 0.5])
    grow = np.stack([a * 0, a * 0, head - foot, head - foot], 1) / grain + v[:, None]
    uv = np.stack([u[:, None] + (side - a[:, None]) / grain, grow], 2)
    along = np.cross(normal, up)
    uv[..., 0] = u[:, None] + (side - a[:, None]) / grain * np.sign(along @ slope.along)
    q = 4 * np.arange(k)[:, None]
    tops = np.concatenate([q + [0, 1, 2], q + [0, 2, 3]])
    # its lower end
    down = slope.at(s[:, :2], side[:, :2], low[:, :2] - 0.004)
    end = np.concatenate([top[:, :2], down[:, ::-1]], 1)
    end_n = np.broadcast_to(-up[:, :1], end.shape)
    end_uv = np.stack([np.stack([u, u + (b - a) / grain, u + (b - a) / grain, u], 1), np.stack([v, v, v + 0.04, v + 0.04], 1)], 2)
    flat = lambda x: x.reshape(-1, x.shape[-1])
    points = np.concatenate([flat(top), flat(end)])
    every = np.concatenate([tops, tops + 4 * k])
    f.wood.add(WORLD, points, np.concatenate([flat(normal), flat(end_n)]), np.concatenate([shade.ravel(), np.repeat(own * 0.62 * tone, 4)]), PLAIN, [every, tops, tops[:0]],
               np.concatenate([flat(uv), flat(end_uv)]), np.concatenate([flat(along), np.tile(slope.along, (4 * k, 1))]))
    cuts = np.linspace(t0, t1, parts + 1)
    for a, b in zip(cuts[:-1], cuts[1:]):
        bed(f, slope, a - (0.004 if a > t0 else 0.0), b + (0.004 if b < t1 else 0.0))
    courses_from_afar(f, slope, t0, t1, courses, show, lie, lambda s, t: 0.86 * tone * age(s, t))


def courses_from_afar(f, slope, t0, t1, courses, show, lie, tone):
    """For the last level of detail: each course as one strip."""
    t = np.linspace(t0, t1, max(3, int((t1 - t0) / 1.3) + 1))
    k = len(t)
    none = np.zeros((0, 3), np.int64)
    for c in range(courses):
        s = np.repeat([c * show, (c + 1) * show + 0.01], k)
        along = np.tile(t, 2)
        p = slope.at(s, along, lie(s, along) + np.repeat([0.046, 0.022], k))
        out = slope.axes(s)[1]
        i = np.arange(k - 1)[:, None]
        tri = np.concatenate([i + [0, 1, k + 1], i + [0, k + 1, k]])
        f.wood.add(WORLD, p, out, tone(s, along) * np.repeat([1.0, 0.8], k), PLAIN, [none, none, tri], np.stack([along, s], 1) / 0.8, np.tile(slope.along, (2 * k, 1)))


def bed(f, slope, t0, t1):
    """What one sees through the joints, and the shingles' lower side where they reach beyond the boards."""
    s = np.linspace(0, slope.long, 15)
    grid = np.stack([np.repeat(s, 2), np.tile([t0 + 0.004, t1 - 0.004], 15)], 1)
    i = 2 * np.arange(14)[:, None]
    tri = np.concatenate([i + [0, 1, 3], i + [0, 3, 2]])
    p, (up, out) = slope.at(grid[:, 0], grid[:, 1], 0.004), slope.axes(grid[:, 0])
    for way, tone in ((1, 0.13), (-1, 0.42)):
        f.wood.add(WORLD, p - out * (0.002 if way < 0 else 0), out * way, tone, PLAIN, [tri], np.stack([grid[:, 1], grid[:, 0]], 1) / 0.8, np.tile(slope.along, (30, 1)))


def _boards_along(f, slope, t, h, wide, thick, out, cuts, mark=PLAIN):
    """Boards that follow the slope's curve end to end (bargeboards)."""
    for a, b in zip(cuts[:-1], cuts[1:]):
        f.board(WORLD, slope.at(a - 0.02, t, h), slope.at(b + 0.02, t, h + f.rng.normal(0, 0.008)), wide * f.rng.uniform(0.92, 1.06), thick, out, mark, tone=float(f.rng.uniform(0.6, 0.95)))
        out = out * 1.0


def cover(f):
    """The roof itself: two slopes, the boards along the ridge and the bargeboards."""
    r = f.h.roof
    ridge = r.at
    half = 0.5 * r.length + OVER_GABLE
    z = np.array([0, 0, 1.0])
    slopes = [Slope(ridge, z, np.array([way, 0, 0.0]), TOP[r.span], OVER_EAVE) for way in (-1.0, 1.0)]
    for slope in slopes:
        shingles(f, slope, -half, half)
        for end in (-1, 1):
            cuts = np.concatenate([[0.05], np.sort(slope.long * (np.array([0.33, 0.66]) + f.rng.normal(0, 0.03, 2))), [slope.long + 0.05]])
            _boards_along(f, slope, end * (half - 0.05), -0.075, 0.24, 0.032, z * end, cuts)
    for i, slope in enumerate(slopes):                          # the ridge: one side's board laps the other's
        t = -half - 0.02
        while t < half:
            b = min(t + f.rng.uniform(1.5, 2.3), half + 0.02)
            b = half + 0.02 if half - b < 0.5 else b
            out = slope.axes(slope.long)[1]
            at = slope.long - 0.075 + 0.03 * i
            f.board(WORLD, slope.at(at, t, 0.082), slope.at(at, b - 0.01, 0.082 + f.rng.normal(0, 0.006)), 0.21, 0.026, out, PLAIN)
            t = b
    # The boards of both sides only touch: a strip bent over the ridge below them keeps the sun out.
    ends = np.array([-half + 0.06, half - 0.06])
    low = [slope.at(slope.long - 0.15, ends, 0.03) for slope in slopes]
    top = slopes[0].at(slopes[0].long, ends, 0.0) + UP * 0.045
    f.wood.add(WORLD, np.concatenate([low[0], top, low[1]]), np.tile(UP, (6, 1)), 0.4, PLAIN, [[[0, 1, 2], [1, 3, 2], [2, 3, 4], [3, 5, 4]]])


def under(f, x):
    """The lower side of the roof's boards, x metres from the ridge."""
    return f.h.roof.at[1] + np.interp(np.abs(x), *np.array(UNDER[f.h.roof.span]).T)


def purlins(f, wall, frame):
    """The beams the roof lies on, coming out of the gable, two of them propped by struts."""
    rng, mid = f.rng, 0.5 * wall.width
    reach = OVER_GABLE - 0.13
    for k, x in enumerate((0.0, -0.52 * mid, 0.52 * mid, -mid + 0.02, mid - 0.02)):
        v = float(under(f, x)) - 0.1 - (0.05 if k else 0.0)
        size = rng.uniform(0.17, 0.21)
        f.timber_beam(frame, (mid + x, v, -0.12), (mid + x, v + rng.normal(0, 0.01), reach + rng.uniform(-0.05, 0.03)), size, size * 1.05, UP, PLAIN)
        if k in (1, 2):
            f.timber_beam(frame, (mid + x, v - 0.72, 0.0), (mid + x, v - 0.06, 0.56), 0.11, 0.12, np.array([0, 0.6, -0.8]), PLAIN)


def gable(f, wall, frame, base, style):
    """The wall between the storey's top and the roof."""
    mid = 0.5 * wall.width
    line = lambda u: under(f, u - mid) + 0.13
    at = np.concatenate([np.linspace(wall.width, 0, 25)])
    region = Polygon([(0.0, base), (wall.width, base), *[(u, float(line(u))) for u in at]])
    top = float(line(mid))
    hatch = rect(mid - 0.36, base + 1.02, mid + 0.36, base + 1.92)
    if style == "boards":
        _boarded(f, wall, frame, base, line, region, hatch)
    else:
        f.infill(wall, frame, base, top, region.difference(hatch), int(f.rng.integers(2, 4)), lambda mid: ([0] * len(mid), lambda key, p: PLAIN))
        _framed(f, wall, frame, base, top, line)
    _hatch(f, frame, hatch)
    f.timber(frame, (-0.05, base + 0.02), (wall.width + 0.05, base + 0.02), 0.25, 0.07, PLAIN, deep=0.2, rough=0.008, bow=0.012)
    purlins(f, wall, frame)


def _boarded(f, wall, frame, base, line, region, hatch):
    """Upright boards, laths over some of their joints."""
    rng = f.rng
    panel(f.wood, frame, region, -0.035, 1, 0.1, PLAIN)
    panel(f.wood, frame, region, -0.05, -1, 0.5, PLAIN)
    u = 0.0
    h0, v0, h1, v1 = hatch.bounds
    while u < wall.width - 0.05:
        wide = min(rng.uniform(0.15, 0.26), wall.width - u)
        a, b = u + 0.003, u + wide - rng.uniform(0.002, 0.008)
        c, n = 0.5 * (a + b), 0.014 + rng.normal(0, 0.004)
        head = float(line(c)) + 0.12                # its upper end lies hidden behind the roof's boards
        parts = [(base - 0.05 + rng.uniform(-0.04, 0.02), head)]
        if a < h1 and b > h0:
            parts = [(parts[0][0], v0), (v1, head)]
        for lo, hi in parts:
            if hi - lo > 0.12:
                f.board(frame, (c, lo, n), (c + rng.normal(0, 0.004), hi, n), b - a, 0.026, np.array([0, 0, 1.0]), PLAIN)
        if rng.random() < 0.55 and u > 0.1 and not h0 - 0.03 < u < h1 + 0.03:
            f.board(frame, (u, base + 0.1, 0.033), (u + rng.normal(0, 0.005), float(line(u)) - 0.03 - (rng.uniform(0.2, 0.9) if rng.random() < 0.15 else 0), 0.033), rng.uniform(0.045, 0.06), 0.014,
                    np.array([0, 0, 1.0]), PLAIN)
        u += wide


def _framed(f, wall, frame, base, top, line):
    """King post, queen posts, collar and braces in the plaster."""
    rng, mid = f.rng, 0.5 * wall.width
    low, tall = base + 0.12, top - base
    collar = base + 0.5 * tall
    reach = lambda v: next(x for x in np.linspace(mid, 0, 200) if line(mid + x) >= v)
    x = reach(collar)
    f.timber(frame, (mid - x, collar), (mid + x, collar), 0.17, 0.05, PLAIN)
    f.timber(frame, (mid, collar + 0.08), (mid, top - 0.05), 0.16, 0.036, PLAIN)
    q = 0.62 * x
    for way in (-1, 1):
        f.timber(frame, (mid + way * q, low), (mid + way * q, collar - 0.08), rng.uniform(0.15, 0.18), 0.04, PLAIN)
        f.timber(frame, (mid + way * (q + 0.95), low - 0.02), (mid + way * (q + 0.05), low + 1.25), 0.14, 0.026, PLAIN, bow=0.02)
        f.timber(frame, (mid + way * 0.12, collar + 0.5), (mid + way * 0.5 * x, collar + 0.08), 0.12, 0.024, PLAIN)
    f.timber(frame, (mid - q, base + 0.94), (mid + q, base + 0.94), 0.13, 0.03, PLAIN)
    for way in (-1, 1):
        f.timber(frame, (mid + way * 0.44, base + 0.94), (mid + way * 0.44, collar - 0.06), 0.11, 0.034, PLAIN)


def _hatch(f, frame, hatch):
    """The loft's hatch: a boarded leaf in a frame, a little ajar."""
    a, v0, b, v1 = hatch.bounds
    panel(f.wood, frame, hatch.buffer(0.02), -0.16, 1, 0.06, PLAIN)
    for p, q, wide in (((a - 0.09, v1 + 0.05), (b + 0.09, v1 + 0.05), 0.13), ((a - 0.09, v0 - 0.05), (b + 0.09, v0 - 0.05), 0.12), ((a - 0.045, v0), (a - 0.045, v1), 0.1), ((b + 0.045, v0), (b + 0.045, v1), 0.1)):
        f.timber(frame, p, q, wide, 0.06, PLAIN, deep=0.22, rough=0.004, whole=True)
    f.leaf(frame, (a + 0.01, 0.02), 1, abs(f.rng.normal(0.1, 0.05)), b - a - 0.02, v0 + 0.01, lambda s: v1 - 0.01, PLAIN, count=3)


def pent(f, wall, frame, u, v=2.98, wide=1.75, reach=1.0, drop=0.5):
    """The small roof over a door: shingles on two rafters and their struts."""
    rng = f.rng
    along = wall.along
    slope = Slope(frame.point((u, v, 0.0)), along, wall.out, ((0, 0.0), (0.5 * reach, -0.5 * drop), (reach, -drop)))
    shingles(f, slope, -0.5 * wide, 0.5 * wide, show=0.2, gone=0.0)
    foot = slope.long
    for x in (-0.5 * wide + 0.14, 0.5 * wide - 0.14):
        n = np.array([0, reach, drop]) / np.hypot(reach, drop)
        f.timber_beam(frame, (u + x, v - 0.07, -0.05), (u + x, v - 0.07 - drop * 0.97, reach * 0.97), 0.09, 0.1, n, PLAIN)
        f.timber_beam(frame, (u + x, v - 1.0, 0.0), (u + x, v - 0.1 - 0.62 * drop, 0.62 * reach), 0.09, 0.1, np.array([0, 0.6, -0.8]), PLAIN)
        f.timber_beam(frame, (u + x, v - 1.12, 0.03), (u + x, v - 0.02, 0.03), 0.11, 0.08, np.array([0, 0, 1.0]), PLAIN)
    f.timber_beam(frame, (u - 0.5 * wide, v - 0.06 - drop * 0.8, reach * 0.8), (u + 0.5 * wide, v - 0.06 - drop * 0.8, reach * 0.8), 0.09, 0.08, UP, PLAIN)
    f.board(WORLD, slope.at(foot - 0.02, -0.5 * wide, 0.055), slope.at(foot - 0.02, 0.5 * wide, 0.055), 0.12, 0.024, slope.axes(np.array(foot))[1], PLAIN)
