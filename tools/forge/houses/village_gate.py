"""The gate in the south, the first thing of the village that one sees: two hewn oak posts wedged with stones, a sagging beam on braces, a small roof of split
shingles, a stockade of pointed logs on the west side and the one leaf that is left, swung open against it. A dead goat's head is nailed over the lantern.
It keeps the places and the collision of the plain boxes that stood here (tools/world/build_inn.gd, _build_gate)."""
import numpy as np
from shapely.geometry import Polygon

import goat_skull
from churchyard import pale
from grave_crosses import pole
from layout import AGE_PLAIN
from mesh import Frame, beam, noise, stone
from roof import Slope, WORLD, shingles

PLAIN = (AGE_PLAIN, 0.0)
UP, X, Z = np.array([0.0, 1.0, 0.0]), np.array([1.0, 0.0, 0.0]), np.array([0.0, 0.0, 1.0])
WEST, EAST, MID = -3.4, 4.6, 0.6           # the posts and, half-way, the lantern
FOOT, BEAM = -0.5, 4.40                    # how deep the posts go, the middle of the beam
ROOF = (-4.35, 5.55)                       # from where to where the roof reaches
RIDGE, EAVE, REACH = 5.36, 4.70, 0.86
STAKES = (-3.86, -8.15)


class Sagging(Slope):
    """A slope whose ridge has sunk between the posts and rides a little over them."""

    def at(self, s, t, h):
        p = super().at(s, t, h)
        t = np.broadcast_to(np.asarray(t, float), p.shape[:-1])
        return p + UP * sag(t + MID)[..., None]


def sag(x):
    """How far the beam and all it carries hang at x."""
    u = np.clip((np.asarray(x, float) - WEST) / (EAST - WEST), -0.12, 1.12)
    return -0.105 * np.sin(np.pi * u) + 0.012 * noise(np.asarray(x, float) * 0.9, 0 * np.asarray(x, float), 77)


class Hung(Frame):
    """The gate's own axes, but everything hangs with the beam."""

    def point(self, p):
        p = super().point(p)
        return p + UP * sag(p[:, 0])[:, None]


HUNG = Hung((0, 0, 0), X, Z)


def build(f):
    posts(f)
    top(f)
    roof(f)
    stockade(f)
    leaf(f)
    goat_skull.add(f.bone, Frame((MID - 0.03, BEAM + 0.05 + sag(MID), 0.245), X, np.array([0.0, -0.10, 0.995]), up=(0, 0.995, 0.10)))
    beam(f.iron, HUNG, (MID - 0.03, BEAM + 0.10, 0.18), (MID - 0.03, BEAM + 0.115, 0.30), 0.022, 0.022, X, f.rng, PLAIN, chamfer=0.004, seg=1, rough=0, bow=0, caps=True, whole=True, near=True)
    return [f.stone, f.wood, f.iron, f.bone]


def hewn(f, a, b, wide, deep, out, tone, frame=WORLD, **more):
    beam(f.wood, frame, a, b, wide, deep, out, f.rng, PLAIN, tone=tone, **{**dict(chamfer=0.026, seg=0.22, rough=0.008, bow=0.02, caps=True, whole=True), **more})


def posts(f):
    rng = f.rng
    for x, lean in ((WEST, (0.035, 0.03)), (EAST, (-0.05, -0.02))):
        hewn(f, (x, FOOT, 0), (x + lean[0], BEAM - 0.15, lean[1]), 0.45, 0.43, Z, 0.82, chamfer=0.045, rough=0.012, bow=0.025, taper=-0.10)
        for k in range(8):                                                       # stones wedged round its foot
            a = 2 * np.pi * (k + rng.uniform(-0.3, 0.3)) / 8
            far = 0.24 / max(abs(np.cos(a)), abs(np.sin(a))) + rng.uniform(0.05, 0.11)
            size, n = rng.uniform(0.13, 0.22), int(rng.integers(7, 10))
            ring = 2 * np.pi * (np.arange(n) + rng.uniform(-0.3, 0.3, n)) / n
            shape = Polygon(np.column_stack([np.cos(ring) * size * rng.uniform(0.85, 1.2, n), np.sin(ring) * size * rng.uniform(0.6, 0.9, n)]))
            turn = a + np.pi / 2 + rng.normal(0, 0.3)
            up = np.array([np.cos(a) * 0.45, 1.0, np.sin(a) * 0.45]) + rng.normal(0, 0.16, 3)
            up = up / np.linalg.norm(up)
            along = np.array([np.cos(turn), 0.0, np.sin(turn)])
            along = along - up * (along @ up)
            along = along / np.linalg.norm(along)
            lie = Frame((x + np.cos(a) * far, -0.05, np.sin(a) * far), along, up, up=np.cross(up, along))
            stone(f.stone, lie, shape, rng.uniform(0.09, 0.22), rng, PLAIN, base=-0.25, tone=float(np.exp(rng.uniform(-0.45, 0.0))), edge=0.07, step=0.06, tilt=0.30, rough=0.016)
    # what is left of the second leaf: two hooks
    for y in (0.7, 2.35):
        beam(f.iron, WORLD, (EAST - 0.21, y, -0.16), (EAST - 0.33, y + 0.004, -0.16), 0.05, 0.022, UP, rng, PLAIN, chamfer=0.004, seg=1, rough=0.0008, bow=0, caps=True, whole=True, near=True)
        pole(f.iron, WORLD, [(EAST - 0.315, y - 0.02, -0.16), (EAST - 0.315, y + 0.10, -0.16)], [0.014, 0.012], 6, rng, PLAIN, every=(1, 0, 0))


def top(f):
    """The beam and its braces."""
    rng = f.rng
    hewn(f, (WEST - 0.72, BEAM, 0.0), (EAST + 0.72, BEAM, 0.0), 0.40, 0.36, Z, 0.80, frame=HUNG, chamfer=0.035, seg=0.3, rough=0.007, bow=0.018, tip=0.25)
    for x, way in ((WEST, 1), (EAST, -1), (WEST, -1), (EAST, 1)):
        inner = (x == WEST) == (way > 0)
        far, low = (1.15, 3.12) if inner else (0.58, 3.66)
        a = np.array([x + way * 0.16, low, 0.0])
        b = np.array([x + way * far, BEAM - 0.17 + sag(x + way * far), 0.0])
        n = np.array([-(b - a)[1] * way, (b - a)[0] * way, 0.0])
        middle = 0.5 * (a + b) - n / np.linalg.norm(n) * -0.075 * (1 if inner else 0.4)          # grown crooked, not sawn
        t = np.linspace(0, 1, 5)[:, None]
        bent = (1 - t) ** 2 * (a - 0.06 * (b - a)) + 2 * t * (1 - t) * middle + t ** 2 * (b + 0.06 * (b - a))
        for i in range(4):
            hewn(f, bent[i] - 0.012 * (bent[i + 1] - bent[i]), bent[i + 1] + 0.012 * (bent[i + 1] - bent[i]), 0.17 if inner else 0.14, 0.15, Z, 0.84 if inner else 0.74, bow=0.0, rough=0.004, chamfer=0.02, seg=0.4)
        for t0 in (0.12, 0.88):                                                  # wooden pegs
            p = (1 - t0) ** 2 * a + 2 * t0 * (1 - t0) * middle + t0 ** 2 * b
            pole(f.wood, WORLD, [p + Z * 0.05, p + Z * 0.11], [0.017, 0.015], 6, rng, PLAIN, tone=1.15, every=(1, 0, 0))


def roof(f):
    rng = f.rng
    half = 0.5 * (ROOF[1] - ROOF[0])
    profile = ((0.0, 0.0), (0.45 * REACH, -0.52 * (RIDGE - EAVE)), (REACH, -(RIDGE - EAVE)))
    slopes = [Sagging((MID, RIDGE, 0.0), X, way * Z, profile) for way in (-1.0, 1.0)]
    for k, slope in enumerate(slopes):
        shingles(f, slope, -half, half, show=0.2, gone=0.03, tone=0.86, parts=8)
        foot, out = 0.0, slope.axes(np.array(0.0))[1]
        for t0 in np.arange(-half, half, 1.65):                                   # the eave's lath, below the shingles
            t1 = min(t0 + 1.66, half)
            hewn(f, slope.at(0.10, t0, -0.035), slope.at(0.10, t1, -0.035), 0.09, 0.05, out, 0.6, chamfer=0.006, seg=0.8, bow=0.004, rough=0.002)
        t = -half - 0.02
        while t < half:                                                           # the ridge: one side's board laps the other's
            b = min(t + rng.uniform(1.3, 2.0), half + 0.02)
            b = half + 0.02 if half - b < 0.5 else b
            at = slope.long - 0.065 + 0.03 * k
            f.board(WORLD, slope.at(at, t, 0.078), slope.at(at, b - 0.01, 0.078 + rng.normal(0, 0.006)), 0.18, 0.026, slope.axes(np.array(slope.long))[1], PLAIN, tone=float(rng.uniform(0.7, 0.95)))
            t = b
    ends = np.array([-half + 0.06, half - 0.06])
    low = [slope.at(slope.long - 0.15, ends, 0.03) for slope in slopes]
    crest = slopes[0].at(slopes[0].long, ends, 0.0) + UP * 0.045
    f.wood.add(WORLD, np.concatenate([low[0], crest, low[1]]), np.tile(UP, (6, 1)), 0.4, PLAIN, [[[0, 1, 2], [1, 3, 2], [2, 3, 4], [3, 5, 4]]])
    # bearers across the beam, and on them the rafters
    for x in np.concatenate([[ROOF[0] + 0.13], np.linspace(WEST + 0.05, EAST - 0.05, 6), [ROOF[1] - 0.13]]):
        y = sag(x)
        on_beam = WEST - 0.7 < x < EAST + 0.7
        if on_beam:
            hewn(f, (x, BEAM + 0.255 + y, -REACH + 0.07), (x + rng.normal(0, 0.012), BEAM + 0.255 + y, REACH - 0.07), 0.12, 0.13, UP, float(rng.uniform(0.62, 0.8)), chamfer=0.012, seg=0.5, bow=0.006, rough=0.004)
        for way in (-1, 1):
            n = np.array([0.0, REACH, way * (RIDGE - EAVE)])
            hewn(f, (x + 0.03 * way, RIDGE - 0.085 + y, -0.03 * way), (x + 0.03 * way, EAVE - 0.075 + y, way * (REACH - 0.03)), 0.085, 0.085, n, float(rng.uniform(0.6, 0.8)), chamfer=0.008, seg=0.5, bow=0.006, rough=0.003)
    for x in (WEST + 0.05, 0.5 * (WEST + EAST), EAST - 0.05):                        # short posts under the ridge
        hewn(f, (x, BEAM + 0.18 + sag(x), 0.0), (x, RIDGE - 0.12 + sag(x), 0.0), 0.13, 0.12, Z, 0.7, chamfer=0.012, bow=0.004, rough=0.004)


def stockade(f):
    """Logs side by side, their heads hacked to points; one has snapped, one has sunk outward."""
    rng = f.rng
    x, k = STAKES[0], 0
    seed = int(rng.integers(1 << 28))
    while x > STAKES[1]:
        r = rng.uniform(0.098, 0.142)
        x -= r
        high = 2.62 + 0.32 * noise(np.array(x * 1.1), np.array(0.3), seed) + rng.normal(0, 0.10)
        lean = np.array([rng.normal(0, 0.035), 0.0, rng.normal(0.01, 0.035)])
        if k == 11:
            lean = np.array([-0.05, 0.0, 0.30])
        snapped = k == 6
        if snapped:
            high = 1.55
        off = rng.uniform(-0.5, 0.5, 2) * r
        z = rng.normal(0, 0.03)
        body = np.array([FOOT, 0.1, 0.8, 1.5, high - 0.40, high - 0.33])
        if snapped:
            body = np.array([FOOT, 0.1, 0.8, high - 0.40])
        path = [np.array([x + 0.012 * np.sin(y * 2.0 + k), y, z + 0.012 * np.cos(y * 1.7 + 2 * k)]) + lean * max(y, 0) / 2.6 for y in body]
        radii = list(r * np.interp(body, [FOOT, 0.1, 3.0], [1.06, 1.04, 0.92]))
        end = path[-1]
        if not snapped:
            for s, w in ((0.45, 0.62), (0.8, 0.27), (1.0, 0.07)):
                path.append(end + (high - body[-1]) * s * (UP + 0.4 * lean) + s * np.array([off[0], 0, off[1]]))
                radii.append(r * w)
        tone = float(np.exp(rng.normal(-0.30, 0.16)))
        pole(f.wood, WORLD, path, radii, 9, rng, PLAIN, tone=tone, knots=0.13, every=(1, 1, 2))
        if snapped:                                                              # splinters stand where it broke
            for _ in range(9):
                a, d = rng.uniform(0, 2 * np.pi), r * rng.uniform(0.2, 0.8)
                p = end + np.array([np.cos(a) * d, -0.05, np.sin(a) * d])
                pole(f.wood, WORLD, [p, p + UP * rng.uniform(0.10, 0.34) + rng.normal(0, 0.012, 3)], [rng.uniform(0.018, 0.034), 0.003], 4, rng, PLAIN, tone=1.35, every=(1, 0, 0))
        x -= r + rng.uniform(0.004, 0.022)
        k += 1
    for y in (0.95, 2.02):                                                       # rails behind them, tied on with withies
        a, b = np.array([WEST - 0.18, y + 0.04, -0.215]), np.array([STAKES[1] - 0.10, y - 0.05, -0.20])
        t = np.linspace(0, 1, 8)[:, None]
        path = a + (b - a) * t + UP * 0.03 * np.sin(t * 7) + Z * 0.012 * np.cos(t * 9)
        pole(f.wood, WORLD, path, np.interp(t[:, 0], [0, 1], [0.068, 0.052]), 8, rng, PLAIN, tone=0.78, knots=0.16)
        for u in np.arange(0.08, 0.98, 0.115):
            p = a + (b - a) * u
            turn = np.linspace(0, 2 * np.pi, 9)
            for i in range(3):
                line = np.stack([p[0] + (i - 1) * 0.022 + 0.02 * np.cos(turn), p[1] + 0.085 * np.sin(turn), p[2] + 0.13 + 0.215 * np.cos(turn)], 1)
                pole(f.wood, WORLD, line, np.full(9, 0.009), 4, rng, PLAIN, tone=0.9, knots=0.2, caps=False, every=(1, 0, 0))


def leaf(f):
    """The west leaf, open against the stockade for so long that its foot has rotted into the ground."""
    rng = f.rng
    along = np.array([-1.0, 0.0, -0.055])
    along /= np.linalg.norm(along)
    drop = 0.028
    out = np.cross(UP, along)
    hang = Frame((WEST - 0.27, 0.0, -0.36), along - UP * drop, -out if out[2] > 0 else out, up=UP + along * drop)
    for v in (0.42, 2.18):
        beam(f.wood, hang, (0.0, v, -0.045), (3.72, v, -0.045), 0.17, 0.065, Z, rng, PLAIN, chamfer=0.012, seg=0.4, rough=0.005, bow=0.012, tone=0.8, caps=True, whole=True)
    beam(f.wood, hang, (0.22, 0.52, -0.047), (3.45, 2.08, -0.047), 0.15, 0.06, Z, rng, PLAIN, chamfer=0.012, seg=0.4, rough=0.005, bow=0.012, tone=0.72, caps=True, whole=True)
    u, k = 0.0, 0
    while u < 3.70:
        wide = rng.uniform(0.17, 0.27)
        low = 0.05 if k not in (4, 9) else rng.uniform(0.22, 0.4)
        if k != 12:
            pale(f, hang, u + 0.5 * wide, low - 0.04, 2.42 + rng.normal(0, 0.035), wide, rng.uniform(0.032, 0.042), rng.normal(0, 0.004), 0.006, float(np.exp(rng.normal(-0.22, 0.15))))
        u += wide + rng.uniform(0.004, 0.014)
        k += 1
    for v in (0.42, 2.18):                                                       # iron straps on its back and the hooks they hang on
        beam(f.iron, hang, (-0.10, v, -0.083), (1.35, v + 0.005, -0.083), 0.062, 0.010, -Z, rng, PLAIN, chamfer=0.003, seg=0.4, rough=0.001, bow=0.003, caps=True, whole=True, taper=-0.5)
        for w in (0.12, 0.45, 0.80, 1.12):
            beam(f.iron, hang, (w - 0.012, v, -0.092), (w + 0.012, v, -0.092), 0.026, 0.012, -Z, rng, PLAIN, chamfer=0.005, seg=1, rough=0, bow=0, caps=True, whole=True, near=True)
        beam(f.iron, WORLD, (WEST - 0.10, v - 0.02, -0.30), (WEST - 0.18, v - 0.02, -0.42), 0.05, 0.024, UP, rng, PLAIN, chamfer=0.004, seg=1, rough=0.0008, bow=0, caps=True, whole=True, near=True)
