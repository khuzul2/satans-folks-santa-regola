"""What the herbalist grows and dries: beds edged with woven hazel, the tall drying frame at her path, bundles on their pole, a rack, and the rails round it all.
Leaves come from the weeds' sheet (garden.py); the bundles' leaves are a surface of their own, which sways from where it hangs. Written by props.py."""
import math

import numpy as np

import garden
from garden import SHAPE, UP, earth, leaf, more, stem
from props import rod, rope, turn

HUNG = "herbs_hung"
MATERIALS = {HUNG: garden.MATS % "mat_herbs_hung"}
SHAPE.update({"lance": (172, 512, 266, 796, 0.52), "dock_0": (162, 10, 344, 298, 0.50), "dock_1": (372, 20, 520, 302, 0.47), "dock_2": (545, 20, 656, 303, 0.47),
              "dock_3": (666, 14, 854, 302, 0.53), "pods": (72, 14, 140, 468, 0.45)})


# ---------------------------------------------------------------------------------------------------------------- what grows
def mullein(t, at, size=1.0, spike=True):
    """A rosette of long soft leaves, and the tall stalk of the summer standing dry in it."""
    rng, at = t.rng, np.asarray(at, float)
    a = rng.uniform(0, 6)
    for k in range(13):
        a += 2.4 + rng.normal(0, 0.15)
        out = np.array([math.cos(a), 0, math.sin(a)])
        rise = math.radians(np.interp(k, [0, 12], [8, 62]) + rng.normal(0, 6))
        old = k < 4 and rng.random() < 0.6
        long = size * np.interp(k, [0, 6, 12], [0.26, 0.25, 0.13]) * rng.uniform(0.85, 1.15)
        leaf(t, "dock_dry" if old else ("lance" if rng.random() < 0.6 else "dock_2"), at + out * 0.012 + UP * (0.006 + 0.003 * k), out * math.cos(rise) + UP * math.sin(rise),
             UP * math.cos(rise) - out * math.sin(rise), long, long * 0.42, bend=rng.uniform(0.5, 1.1), cup=rng.uniform(0.15, 0.4), twist=rng.normal(0, 0.2), tone=rng.uniform(0.38, 0.62), rows=5,
             across=3, inner=0.4, wave=0.05)
    if spike:
        high = size * rng.uniform(0.75, 1.15)
        lean = rng.normal(0, 0.10, 2)
        way = np.array([lean[0], 1, lean[1]])
        side = np.array([math.cos(a), 0, math.sin(a)])
        for turned in (0.0, math.pi / 2):
            s = side * math.cos(turned) + np.cross(UP, side) * math.sin(turned)
            leaf(t, "pods", at + UP * 0.02, way, s, high, high * 0.150, bend=rng.normal(0, 0.12), tone=0.36, rows=5, across=2, inner=0.7)


def henbane(t, at, high):
    """Branching stalks with ragged leaves standing off them, the lowest ones brown."""
    rng, at = t.rng, np.asarray(at, float)
    for _ in range(rng.integers(2, 4)):
        lean = rng.normal(0, 0.22, 2)
        s = np.linspace(0, 1, 5)[:, None]
        tall = high * rng.uniform(0.7, 1.1)
        path = at + UP * tall * s + np.array([lean[0], 0, lean[1]]) * tall * s ** 1.5
        stem(t, path, 0.0062 - 0.0036 * s[:, 0], tone=0.36, out=0.6)
        a = rng.uniform(0, 6)
        count = int(4 + tall / 0.075)
        for k in range(count):
            h = 0.14 + 0.86 * k / (count - 1)
            foot = np.array([np.interp(h, s[:, 0], path[:, i]) for i in range(3)])
            a += 2.4 + rng.normal(0, 0.3)
            out = np.array([math.cos(a), 0, math.sin(a)])
            rise = math.radians(rng.normal(20 + 28 * h, 10))
            old = rng.random() < 0.45 * (1 - h)
            long = np.interp(h, [0.1, 0.5, 1.0], [0.150, 0.130, 0.060]) * rng.uniform(0.8, 1.2)
            leaf(t, "dock_dry" if old else rng.choice(["dock_0", "dock_3", "dock_1"]), foot, out * math.cos(rise) + UP * math.sin(rise), UP * math.cos(rise) - out * math.sin(rise), long, long * 0.56,
                 bend=rng.uniform(0.5, 1.3), cup=rng.uniform(-0.15, 0.25), twist=rng.normal(0, 0.3), tone=rng.uniform(0.34, 0.58), rows=4, across=3, inner=0.3 + 0.5 * h, wave=0.05)


def mint(t, at, reach, count):
    """Low stuff that spreads: many short stalks with small leaves in pairs."""
    rng = t.rng
    for _ in range(count):
        a, d = rng.uniform(0, 2 * math.pi), reach * math.sqrt(rng.random())
        foot = np.asarray(at, float) + np.array([math.cos(a) * d, 0, math.sin(a) * d])
        high = rng.uniform(0.10, 0.22) * (1.15 - 0.5 * d / reach)
        lean = np.array([math.cos(a), 0, math.sin(a)]) * 0.35 * d / reach + np.array([rng.normal(0, 0.1), 0, rng.normal(0, 0.1)])
        top = foot + UP * high + lean * high
        stem(t, [foot, 0.5 * (foot + top) + UP * 0.01, top], [0.0028, 0.0024, 0.0016], tone=0.34, out=0.5)
        b = rng.uniform(0, 3)
        for k in range(4):
            h = 0.35 + 0.65 * k / 3
            b += math.pi / 2
            for way in (0, math.pi):
                out = np.array([math.cos(b + way), 0, math.sin(b + way)])
                rise = rng.normal(0.25, 0.2)
                long = np.interp(h, [0.3, 1.0], [0.055, 0.032]) * rng.uniform(0.85, 1.2)
                leaf(t, "small_dry" if rng.random() < 0.14 else "small", foot * (1 - h) + top * h, out * math.cos(rise) + UP * math.sin(rise), UP * math.cos(rise) - out * math.sin(rise), long, long * 0.78,
                     bend=rng.uniform(0.2, 0.8), tone=rng.uniform(0.15, 0.28), rows=3, across=2, inner=0.35 + 0.5 * h)


def mandrake(t, at, size=1.0):
    """Broad crinkled leaves flat on the ground, and the shoulders of the root among them."""
    rng, at = t.rng, np.asarray(at, float)
    a = rng.uniform(0, 6)
    for k in range(9):
        a += 2.4 + rng.normal(0, 0.2)
        out = np.array([math.cos(a), 0, math.sin(a)])
        rise = math.radians(np.interp(k, [0, 8], [6, 40]))
        long = size * rng.uniform(0.17, 0.25) * np.interp(k, [0, 8], [1.1, 0.7])
        leaf(t, rng.choice(["dock_0", "dock_3"]) if k > 1 else "dock_dry", at + out * 0.022 + UP * (0.018 + 0.002 * k), out * math.cos(rise) + UP * math.sin(rise),
             UP * math.cos(rise) - out * math.sin(rise), long, long * 0.60, bend=rng.uniform(0.3, 0.8), cup=0.25, twist=rng.normal(0, 0.15), tone=rng.uniform(0.34, 0.50), rows=5, across=5, inner=0.35, wave=0.13)
    rod(t, [at + UP * -0.03, at + UP * 0.012, at + UP * 0.034], [0.026, 0.023, 0.010], 0.55, sides=7)


def hazel_edge(t, half, high=0.15):
    """Short stakes with rods woven between them round a bed."""
    rng = t.rng
    corners = [(-half[0], -half[1]), (half[0], -half[1]), (half[0], half[1]), (-half[0], half[1])]
    for (ax, az), (bx, bz) in zip(corners, corners[1:] + corners[:1]):
        long = math.hypot(bx - ax, bz - az)
        count = int(round(long / 0.27)) + 1
        way = np.array([(bx - ax) / long, 0, (bz - az) / long])
        out = np.cross(UP, way)
        first = np.array([ax, 0, az])
        for k in range(count - 1):
            p = first + way * long * k / (count - 1)
            tall = high + rng.uniform(0.02, 0.09)
            tip = p + UP * tall + way * rng.normal(0, 0.012) + out * rng.normal(0, 0.010)
            rod(t, [p - UP * 0.10, p + UP * 0.5 * tall, tip], [0.0135, 0.0130, 0.0115], t.tone(0.36, 0.05), sides=5)
        for row, y in enumerate(np.arange(0.018, high, 0.027)):
            s = np.linspace(-0.05, long + 0.05, 2 * count - 1)
            swing = 0.017 * np.where(np.arange(len(s)) % 2 == 0, np.cos(math.pi * (np.arange(len(s)) / 2 + row)), 0)
            path = first + way * s[:, None] + out * swing[:, None] + UP * (y + rng.normal(0, 0.003, len(s)))[:, None]
            rod(t, path, np.linspace(0.0115, 0.0080, len(s))[:: 1 if row % 2 else -1], t.tone(0.46, 0.09))


def herb_bed(kinds):
    """A bed 1.9 m along X and 1.5 m deep, its rows planted with `kinds`."""
    def make(t):
        rng, half = t.rng, (0.72, 0.92)
        hazel_edge(t, half)
        high = lambda x, z: 0.075 + 0.030 * np.cos(z * 2 * math.pi / 0.62) + 0.02 * np.cos(x * 2.0)
        earth(t, (half[0] - 0.012, half[1] - 0.012), high, step=0.075, tone=0.44)
        for row, kind in enumerate(kinds):
            z = -0.62 + 0.62 * row
            for k in range({"mullein": 3, "henbane": 4, "mint": 3, "mandrake": 4}[kind]):
                x = np.interp(k, [0, {"mullein": 2, "henbane": 3, "mint": 2, "mandrake": 3}[kind]], [-0.50, 0.50]) + rng.normal(0, 0.035)
                at = (x, float(high(x, z)), z + rng.normal(0, 0.045))
                if rng.random() < 0.10:
                    continue                                                        # one that didn't come up
                if kind == "mullein":
                    mullein(t, at, rng.uniform(0.75, 1.1), spike=rng.random() < 0.6)
                elif kind == "henbane":
                    henbane(t, at, rng.uniform(0.34, 0.60))
                elif kind == "mint":
                    mint(t, at, 0.20, 13)
                else:
                    mandrake(t, at, rng.uniform(0.85, 1.15))
        quarter(t)
    return make


def quarter(t):
    """Turns all that is there so far a quarter about Y: what lay along Z lies along X."""
    b = turn(0, 90, 0)
    t.parts = [(p @ b.T, n @ b.T, uv, tone) for p, n, uv, tone in t.parts]
    t.more = {name: [(p @ b.T, n @ b.T, uv, rgb) for p, n, uv, rgb in parts] for name, parts in t.more.items()}


def herb_clump(kinds, seed):
    """Herbs that found a place of their own by the path."""
    def make(t):
        rng = t.rng
        for k, kind in enumerate(kinds):
            a, d = 2.4 * k + seed, 0.0 if k == 0 else rng.uniform(0.20, 0.36)
            at = (d * math.cos(a), -0.01, d * math.sin(a))
            if kind == "mullein":
                mullein(t, at, rng.uniform(0.9, 1.35))
            elif kind == "henbane":
                henbane(t, at, rng.uniform(0.45, 0.8))
            else:
                mint(t, at, 0.24, 16)
    return make


# ---------------------------------------------------------------------------------------------------------------- what dries
def hung_part(t, first):
    """Moves what was laid on the leaves' surface since `first` to the hung one."""
    parts = t.more.get(garden.LEAVES, [])
    t.more.setdefault(HUNG, []).extend(parts[first:])
    del parts[first:]
    if not parts:
        t.more.pop(garden.LEAVES, None)


def bundle(t, hook, long, kind, stalks=9, big=1.0):
    """A bunch tied head down: a loop of cord over the wood, the stalks' ends above the knot, below them all that has shrivelled."""
    rng, hook = t.rng, np.asarray(hook, float)
    first = len(t.more.get(garden.LEAVES, []))
    knot = hook - UP * rng.uniform(0.07, 0.12)
    a = np.linspace(0, 2 * math.pi, 7)
    rope(t, np.stack([hook[0] + 0.004 * np.sin(a), np.interp(np.cos(a), [-1, 1], [knot[1], hook[1] + 0.012]), hook[2] + 0.034 * np.sin(a)], 1), 0.0030, 0.5)
    ring = np.linspace(0, 2 * math.pi, 9)
    for h in (0.0, 0.007):
        rope(t, np.stack([knot[0] + 0.020 * np.cos(ring), 0 * ring + knot[1] - h, knot[2] + 0.020 * np.sin(ring)], 1), 0.0034, 0.52)
    for k in range(stalks):
        b, d = rng.uniform(0, 2 * math.pi), math.sqrt(rng.random())
        out = np.array([math.cos(b), 0, math.sin(b)])
        reach = long * rng.uniform(0.72, 1.05)
        s = np.linspace(0, 1, 4)[:, None]
        path = knot + out * 0.013 * d * big - UP * reach * s + out * (0.30 * d + 0.03) * reach * s ** 1.5 * 0.62
        stem(t, np.concatenate([path[:1] + UP * rng.uniform(0.02, 0.055) - out * 0.012 * d, path]), [0.0024, 0.0026, 0.0024, 0.0019, 0.0011], tone=0.40, out=0.10)
        if kind == "spike":
            way = path[-1] - path[1]
            leaf(t, "spike" if rng.random() < 0.5 else "pods", path[1], way, out, 0.95 * np.linalg.norm(way) + 0.05, 0.062 * big, bend=rng.normal(0, 0.1), tone=rng.uniform(0.30, 0.46), rows=3, across=2, inner=0.15)
            continue
        shape, dry, size = {"dock": ("dock_dry", "dock_dry", 0.130), "small": ("small_dry", "small_dry", 0.062), "nettle": ("nettle_dry", "nettle_dry", 0.086)}[kind]
        size *= big
        count = {"dock": 3, "small": 7, "nettle": 5}[kind]
        for j in range(count):
            h = 0.28 + 0.72 * (j + rng.uniform(0, 0.6)) / count
            foot = np.array([np.interp(h, s[:, 0], path[:, i]) for i in range(3)])
            c = b + rng.normal(0, 1.2)
            away = np.array([math.cos(c), 0, math.sin(c)])
            fall = rng.uniform(0.15, 0.75)                                          # leaves of a hung plant lie back along it, towards the floor
            way = away * math.sin(fall) - UP * math.cos(fall)
            leaf(t, dry if rng.random() < 0.7 else shape, foot, way, away * math.cos(fall) + UP * math.sin(fall), size * rng.uniform(0.75, 1.25), size * rng.uniform(0.40, 0.62), bend=rng.uniform(-0.6, 0.5),
                 cup=rng.uniform(0.5, 1.1), twist=rng.normal(0, 0.6), tone=rng.uniform(0.24, 0.44), rows=3, across=3, inner=min(1.0, h))
    hung_part(t, first)


def straw_doll(t, hook, size=1.0):
    """A little man of straw, hung by the neck."""
    rng, hook = t.rng, np.asarray(hook, float)
    neck = hook - UP * 0.24
    rope(t, [hook + UP * 0.010, hook - UP * 0.08, neck + UP * 0.012], 0.0026, 0.5)
    for k in range(15):                                                             # body and legs
        a = 2 * math.pi * k / 15
        out = np.array([math.cos(a), 0, 0.7 * math.sin(a)])
        leg = np.sign(out[0]) if abs(out[0]) > 0.15 else rng.choice([-1, 1])
        top, waist = neck + out * 0.010, neck - UP * 0.085 * size + out * 0.013
        foot = neck - UP * 0.215 * size * rng.uniform(0.92, 1.04) + np.array([leg * 0.032, 0, 0]) * size + out * 0.010
        rod(t, [top, neck - UP * 0.04 * size + out * 0.019, waist, 0.5 * (waist + foot) + out * 0.004, foot], [0.0021, 0.0024, 0.0022, 0.0022, 0.0016], t.tone(0.62, 0.08), sides=3)
    for k in range(12):                                                             # the head: straw bent over
        a = 2 * math.pi * k / 12
        out = np.array([math.cos(a), 0, math.sin(a)])
        rod(t, [neck, neck + UP * 0.020 * size + out * 0.024 * size, neck + UP * 0.046 * size + out * 0.016 * size, neck + UP * 0.056 * size], [0.0024, 0.0032, 0.0030, 0.0020], t.tone(0.60, 0.08), sides=3)
    for k in range(7):                                                              # the arms, one stick of them through the body
        off = rng.normal(0, 0.004, 2)
        x = np.linspace(-0.078, 0.078, 4) * size * rng.uniform(0.9, 1.05)
        rod(t, [neck + np.array([q, -0.030 * size + off[0] - 0.12 * abs(q), off[1]]) for q in x], [0.0014, 0.0022, 0.0022, 0.0014], t.tone(0.60, 0.08), sides=3)
    ring = np.linspace(0, 2 * math.pi, 9)
    for y, r in ((0.0, 0.0125), (-0.085 * size, 0.0165)):
        rope(t, np.stack([neck[0] + r * np.cos(ring), 0 * ring + neck[1] + y, neck[2] + r * np.sin(ring)], 1), 0.0026, 0.22)


KINDS = ("small", "dock", "spike", "nettle")


def drying_frame(t):
    """The sign of the house: two trunks 5.4 m tall across her path, two poles between them, and everything she gathered since midsummer."""
    rng = t.rng
    for sx in (-1, 1):
        y = np.linspace(-0.4, 5.62, 12)
        path = [(3.6 * sx + 0.05 * sx * math.sin(h * 0.9 + sx), h, 0.05 * math.sin(h * 1.3 + 2 * sx)) for h in y]
        rod(t, path, 0.120 - 0.0075 * y + rng.normal(0, 0.003, 12), 0.30, sides=9)
        for way in (-1, 1):                                                         # what is left of a branch at each side: the fork the pole lies in
            top = np.array(path[-2])
            rod(t, [top - UP * 0.45, top - UP * 0.16 + (0, 0, 0.115 * way), top + UP * 0.12 + (0, 0, 0.150 * way)], [0.058, 0.046, 0.034], 0.32, sides=7)
        at = np.array([3.6 * sx, 0, 0])
        for k in range(4):                                                          # stones wedged round its foot
            a = rng.uniform(0, 6)
            t.put("stone_%d" % rng.integers(4), at + (0.20 * math.cos(a), 0.0, 0.20 * math.sin(a)), turn(rng.normal(0, 15), rng.uniform(0, 360), 0), t.tone(0.45), rng.uniform(0.7, 1.1))
    x = np.linspace(-3.95, 3.95, 12)
    sag = lambda q: -0.075 * math.cos(q / 3.6 * math.pi / 2)
    high = {5.04: 0.066, 3.92: 0.058}
    for h, r in high.items():
        z = 0.0 if h > 4.5 else 0.115
        rod(t, [(q, h + sag(q) + 0.012 * math.sin(q * 2.1), z + 0.012 * math.sin(q * 1.4)) for q in x], np.linspace(r * 1.12, r * 0.80, 12), 0.36, sides=8)
        for sx in (-1, 1):                                                          # tied to the trunks
            a = np.linspace(0, 2 * math.pi * 4, 41)
            m = np.array([3.6 * sx, h + sag(3.6), 0.06])
            rope(t, np.stack([m[0] + 0.105 * np.cos(a), m[1] + 0.085 * np.sin(a * 0.5 + 0.4) * np.sign(np.cos(a) + 1.1), m[2] + 0.150 * np.sin(a)], 1), 0.0085, 0.44)
    spots = []
    for h in high:
        q = -3.05
        while q < 3.1:
            spots.append((q, h))
            q += rng.uniform(0.26, 0.42)
    dolls = {5, 17, 26}
    for k, (q, h) in enumerate(spots):
        z = 0.0 if h > 4.5 else 0.115
        hook = np.array([q, h + sag(q) + 0.012 * math.sin(q * 2.1) + 0.045, z])
        if k in dolls:
            straw_doll(t, hook - UP * 0.10, 1.5)
        elif abs(q) < 0.55 and h < 4.5:
            continue                                                                # the lamp hangs in the middle
        else:
            bundle(t, hook, rng.uniform(0.55, 0.98), KINDS[rng.integers(4)], stalks=int(rng.integers(7, 11)), big=1.55)
    # a ladder leaning at the eastern trunk
    lean = lambda s, w: np.array([3.02 + 0.46 * s, 3.75 * s, 0.62 * (1 - s) + 0.16]) + w * np.array([0.80, 0, 0.60])
    for w in (-0.19, 0.19):
        rod(t, [lean(s, w * (1 - 0.14 * s)) for s in np.linspace(0, 1, 7)], np.linspace(0.031, 0.024, 7), 0.42, sides=6)
    for k in range(11):
        if k != 7:
            s = 0.07 + 0.084 * k
            rod(t, [lean(s, -0.22 * (1 - 0.14 * s)), lean(s + rng.normal(0, 0.003), 0.22 * (1 - 0.14 * s))], [0.0165, 0.0150], t.tone(0.46, 0.06), sides=5)


def herb_bundles(t):
    """Bundles on a pole 1.8 m along X, hanging from it: for beams, eaves and the inn's ceiling."""
    rng = t.rng
    rod(t, [(q, -0.022 + 0.006 * math.sin(q * 4), 0.006 * math.sin(q * 3)) for q in np.linspace(-0.9, 0.9, 6)], [0.021, 0.020, 0.019, 0.019, 0.017, 0.015], 0.38, sides=7)
    for k, q in enumerate((-0.74, -0.50, -0.27, -0.03, 0.20, 0.46, 0.70)):
        bundle(t, (q + rng.normal(0, 0.02), 0.002, 0.0), rng.uniform(0.32, 0.50), KINDS[(k * 3 + 1) % 4], stalks=8)


def eaves_herbs(t):
    """A crooked pole 2.5 m along X under the edge of a thatched roof, on two arms that come out of the wall behind it, with bundles from end to end."""
    rng = t.rng
    rod(t, [(q, 0.018 * math.sin(q * 2.2 + 0.5), 0.014 * math.sin(q * 1.7)) for q in np.linspace(-1.30, 1.30, 8)], np.linspace(0.036, 0.025, 8), 0.36, sides=7)
    for q in (-1.05, 1.05):
        rod(t, [(q, -0.052, 0.10), (q + 0.01, -0.060, -0.35), (q - 0.01, -0.055, -0.92)], [0.031, 0.033, 0.035], 0.34, sides=7)
        a = np.linspace(0, 2 * math.pi * 2, 21)
        rope(t, np.stack([q + 0.046 * np.cos(a), -0.026 + 0.066 * np.sin(a), 0.020 * np.cos(a * 0.5)], 1), 0.0065, 0.44)
    for k, q in enumerate(np.linspace(-0.92, 0.92, 7)):
        bundle(t, (q + rng.normal(0, 0.03), 0.018 * math.sin(q * 2.2 + 0.5) + 0.026, 0.014 * math.sin(q * 1.7)), rng.uniform(0.34, 0.60), KINDS[(k * 3 + 2) % 4], stalks=8, big=1.15)


def drying_rack(t):
    """A small frame of poles, 2.2 m along X, with two rows of bundles."""
    rng = t.rng
    for sx in (-1, 1):
        rod(t, [(1.0 * sx + 0.02 * math.sin(h * 3 + sx), h, 0.015 * math.sin(h * 2)) for h in np.linspace(-0.25, 1.78, 7)], np.linspace(0.040, 0.029, 7), t.tone(0.36, 0.04), sides=7)
        rod(t, [(1.0 * sx, 0.85, 0.0), (1.02 * sx, 0.4, 0.21), (1.03 * sx, -0.06, 0.38)], [0.022, 0.022, 0.024], t.tone(0.38, 0.05), sides=6)
    for h, r in ((1.62, 0.026), (1.02, 0.023)):
        rod(t, [(q, h - 0.018 * math.cos(q * 1.4), 0.034) for q in np.linspace(-1.14, 1.14, 7)], np.linspace(r, r * 0.8, 7), 0.42, sides=7)
        for q in np.linspace(-0.80, 0.80, 6):
            if rng.random() < 0.88:
                bundle(t, (q + rng.normal(0, 0.03), h + 0.010, 0.034), rng.uniform(0.30, 0.46), KINDS[rng.integers(4)], stalks=7)


def rail_fence(t):
    """A length of 2 m along X: a split post in the middle and two rails that reach past the next one's."""
    rng = t.rng
    t.bar((0, 0.36, 0), turn(rng.normal(0, 1.5), 12, 1.2), (0.105, 1.12, 0.090), 0.38, kind="post")
    for y, z, tilt in ((0.70, 0.066, 0.016), (0.36, 0.062, -0.012)):
        rod(t, [(q, y + tilt * q + 0.010 * math.sin(q * 3), z + 0.010 * math.sin(q * 2.3)) for q in np.linspace(-1.12, 1.12, 7)], rng.uniform(0.036, 0.043) * np.linspace(1.08, 0.86, 7), t.tone(0.42, 0.05), sides=6)
        a = np.linspace(0, 2 * math.pi * 2, 21)
        rope(t, np.stack([0.030 * np.sin(a * 0.5) + 0.012, y + 0.050 * np.sin(a), 0.022 + 0.078 * np.cos(a)], 1), 0.0070, 0.40)


HERBS = {"herb_bed_a": herb_bed(("mullein", "mint", "henbane")), "herb_bed_b": herb_bed(("mandrake", "henbane", "mint")), "herb_bed_c": herb_bed(("henbane", "mandrake", "mullein")),
         "drying_frame": drying_frame, "herb_bundles": herb_bundles, "drying_rack": drying_rack, "rail_fence": rail_fence, "eaves_herbs": eaves_herbs, "herb_clump_a": herb_clump(("mullein", "mint", "henbane"), 1.0),
         "herb_clump_b": herb_clump(("henbane", "henbane", "mint", "mullein"), 2.3)}
