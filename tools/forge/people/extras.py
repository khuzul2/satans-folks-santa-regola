"""Small things people wear at the belt: each function gets the Maker (geo.py) and its entry in the recipe ({"kind", "at", "size"}).

`at` is the place on the belt in degrees, 0 in front, growing to the wearer's left. A piece hangs as one stiff thing: the same weights everywhere,
and with a blend shape it moves as a whole (export.py knows it by its name, `tail_...`).
"""
from base import *

import bmesh


def grid(n, m, ring=True):
    """Faces of n rows of m points; `ring` closes each row."""
    return [(a * m + b, a * m + (b + 1) % m, (a + 1) * m + (b + 1) % m, (a + 1) * m + b) for a in range(n - 1) for b in range(m if ring else m - 1)]


def pipe(path, r, m=6, ring=False):
    """A round bar along `path`."""
    p = np.asarray(path, float)
    t = np.gradient(p, axis=0) if not ring else np.roll(p, -1, 0) - np.roll(p, 1, 0)
    t /= np.linalg.norm(t, axis=1)[:, None]
    a = np.cross(t, [0.31, 0.77, 0.55])
    a /= np.linalg.norm(a, axis=1)[:, None]
    b = np.cross(t, a)
    q = np.linspace(0, 2 * np.pi, m, endpoint=False)
    v = p[:, None] + (a[:, None] * np.cos(q)[:, None] + b[:, None] * np.sin(q)[:, None]) * np.asarray(r).reshape(-1, 1, 1)
    f = grid(len(p), m)
    if ring:
        k = (len(p) - 1) * m
        f += [(k + i, k + (i + 1) % m, (i + 1) % m, i) for i in range(m)]
    else:
        f += [tuple(range(m))[::-1], tuple((len(p) - 1) * m + i for i in range(m))]
    return v.reshape(-1, 3), f


def merge(parts):
    v, f, n = [], [], 0
    for a, b in parts:
        v.append(np.asarray(a))
        f += [tuple(i + n for i in q) for q in b]
        n += len(a)
    return np.concatenate(v), f


class Hook:
    """A place on the belt: `to(x, y, z)` turns sideways, outward and up (real metres) into skeleton space, along the fall of the skirt."""

    def __init__(self, M, e, long) -> None:
        self.M, u = M, M.u
        t = math.radians(e["at"]) - math.pi / 2
        self.out, self.side = np.array([math.cos(t), math.sin(t), 0]), np.array([-math.sin(t), math.cos(t), 0])
        skin = np.concatenate([co(M.hi[n]) for n in M.hi if M.hi[n]["mat"] in ("wool", "linen", "quilt") and M.kind.get(n) != "wrap"])
        a = np.arctan2(skin[:, 1] - M.belt_cy, skin[:, 0])
        skin = skin[(abs(np.angle(np.exp(1j * (a - t)))) < 0.16) & (abs(skin[:, 0]) < M.P.x(0.3))]
        r = np.hypot(skin[:, 0], skin[:, 1] - M.belt_cy)
        at = lambda z: float(np.quantile(r[abs(skin[:, 2] - z) < 0.02], 0.92))
        top = max(at(M.belt - 0.02), float(M.belt_at(t)))
        low = max(at(M.belt - long * u * k) for k in (0.5, 0.75, 1.0))
        self.top = np.array([0, M.belt_cy, M.belt]) + self.out * top
        lean = min(0.5, max(0.0, (low - top) / (long * u)))
        self.down = np.array([0, 0, -1]) + self.out * lean
        self.down /= np.linalg.norm(self.down)
        self.off = np.cross(self.side, self.down)
        self.off *= np.sign(self.off @ self.out)

    def to(self, v):
        v = np.asarray(v, float) * self.M.u
        return self.top + v[:, :1] * self.side + v[:, 1:2] * self.off - v[:, 2:] * self.down

    def put(self, name, lo, hi, mat, tint=(0, 0)) -> None:
        M = self.M
        name = "tail_" + name
        k = 2
        while name in M.lo:
            name, k = name.rstrip("0123456789") + str(k), k + 1
        a, b = (obj(name, self.to(v), f) for v, f in (lo, hi))
        W = np.zeros((1, len(M.P.names)))
        W[0, M.ix["pelvis"]] = 1.0
        weights(a, M.P.names, np.repeat(W, len(a.data.vertices), 0))
        M.put(name, a, b, mat, tint)


def pouch(M, e) -> None:
    """A leather bag drawn together with a thong."""
    s, ph = e.get("size", 1.0), M.rng.uniform(0, 6)
    h = Hook(M, e, 0.17 * s)

    def bag(n, m, fine):
        v = []
        for k in np.linspace(0, 1, n):                     # from the mouth down
            z = -0.018 - 0.135 * k * s
            w = np.interp(k, [0, .10, .17, .35, .65, .88, 1], [.034, .030, .019, .040, .056, .044, .004]) * s
            d = np.interp(k, [0, .10, .17, .35, .65, .88, 1], [.016, .014, .012, .021, .030, .025, .003]) * s
            for a in np.linspace(0, 2 * np.pi, m, endpoint=False):
                q = 1.0
                if fine:
                    q += 0.10 * math.exp(-((k - .16) / .16) ** 2) * math.sin(13 * a + ph) + 0.03 * math.sin(5 * a + 9 * k + ph) * math.sin(3.1 * k)
                x = math.copysign(abs(math.cos(a)) ** 0.85, math.cos(a))
                v.append((w * q * x + 0.004 * math.sin(3 * k + ph), 0.004 + d + d * q * math.sin(a), z - 0.006 * s * math.cos(2 * a) * (k < .1)))
        return v, grid(n, m) + [tuple(range(m))[::-1], tuple((n - 1) * m + i for i in range(m))]
    tie = [(0.021 * s * math.cos(a), 0.017 + 0.0135 * s * math.sin(a), -0.041 * s + 0.002 * math.sin(a)) for a in np.linspace(0, 2 * np.pi, 24, endpoint=False)]
    loops = [[(x * s + 0.004 * math.sin(4 * t), 0.012 * math.sin(math.pi * t) + 0.004, 0.022 - 0.064 * t) for t in np.linspace(0, 1, 9)] for x in (-0.013, 0.013)]
    end = [(0.02 * s + 0.012 * t, 0.032 * s + 0.004, -0.045 * s - 0.05 * t) for t in np.linspace(0, 1, 5)]
    lo = merge([bag(11, 14, False), pipe(tie[::3], 0.0028, 4, True), *(pipe(q[::2], 0.0026, 4) for q in loops), pipe(end[::2], 0.0018, 4)])
    hi = merge([bag(90, 120, True), pipe(tie, 0.0028, 10, True), *(pipe(q, 0.0026, 10) for q in loops), pipe(end, 0.0018, 10)])
    h.put("pouch", lo, hi, "leather")


def rag(M, e) -> None:
    """A cloth pulled through the belt."""
    s, ph = e.get("size", 1.0), M.rng.uniform(0, 6)
    h = Hook(M, e, 0.30 * s)

    def sheet(n, m, fine):
        v = []
        for k in np.linspace(0, 1, n):
            for a in np.linspace(-1, 1, m):
                w = (0.026 + 0.055 * k ** 0.7) * s
                y = 0.010 + 0.010 * k + (0.011 + 0.010 * k) * math.sin(a * 5.2 + ph + 0.8 * k) + (0.0022 * math.sin(17 * a + 7 * k + ph) if fine else 0)
                v.append((a * w + 0.01 * k * math.sin(ph), y, 0.020 - (0.29 + 0.035 * a * math.cos(ph)) * s * k))
        return v, grid(n, m, False)
    h.put("rag", sheet(14, 13, False), sheet(110, 90, True), "linen", e.get("tint", (0, 0)))


def keys(M, e) -> None:
    """Five iron keys on a ring."""
    s = e.get("size", 1.0)
    h = Hook(M, e, 0.20 * s)
    ring = [(0.031 * math.cos(a), 0.016 + 0.004 * math.sin(a), -0.052 + 0.031 * math.sin(a)) for a in np.linspace(0, 2 * np.pi, 28, endpoint=False)]
    strap = [(0.0, 0.004 + 0.014 * math.sin(math.pi * t), 0.022 - 0.050 * t) for t in np.linspace(0, 1, 9)]
    plan = [(-32, .080, .010), (-15, .098, .012), (2, .112, .013), (16, .088, .010), (34, .070, .009)]

    def make(m, step):
        out = [pipe(ring[::step], 0.0024, m, True)]
        for i, (deg, long, bow) in enumerate(plan):
            a, y = math.radians(deg), 0.014 + 0.005 * (i % 2)
            c = np.array([0.031 * math.sin(a), y, -0.052 - 0.031 * math.cos(a)])
            d = np.array([math.sin(a * .55), 0, -math.cos(a * .55)])
            p = np.array([d[2], 0, -d[0]])
            bend = lambda q, w: c + d * q + p * w
            out.append(pipe([bend(bow * (1 - math.cos(x)), bow * math.sin(x)) for x in np.linspace(0, 2 * np.pi, 24, endpoint=False)[::step]], 0.0019, m, True))
            out.append(pipe([bend(2 * bow + long * t, 0) for t in (0, .5, 1)], 0.0026, m))
            for q, w in ((.72, .015), (.90, .018)):
                out.append(pipe([bend(2 * bow + long * q, 0), bend(2 * bow + long * q, w * .5), bend(2 * bow + long * q, w)], 0.0034, m))
        return merge(out)
    h.put("keys", make(4, 2), make(12, 1), "metal")
    h.put("thong", pipe(strap[::2], 0.0035, 4), pipe(strap, 0.0035, 12), "leather")


def herbs(M, e) -> None:
    """A bundle of dried herbs, hung with the heads down."""
    s, R = e.get("size", 1.0), M.rng
    h = Hook(M, e, 0.26 * s)
    stems, leaves = [], []
    for _ in range(34):
        a, q = R.uniform(0, 6.28), math.sqrt(R.uniform(0, 1))
        long, open_ = R.uniform(.17, .25) * s, R.uniform(.55, 1.1)
        p = []
        for t in np.linspace(0, 1, 6):
            r = (0.006 + 0.014 * abs(t - .22) / .22 * .5 if t < .22 else 0.006 + 0.046 * open_ * ((t - .22) / .78) ** 1.2) * q * s
            p.append((r * math.cos(a), 0.022 * s + r * math.sin(a) * .6, 0.035 * s - long * t))
        p = np.array(p) + R.normal(0, .0012, (6, 3))
        stems.append(pipe(p, np.linspace(.0016, .0009, 6), 3))
        for t in R.uniform(.45, 1.0, 9):                   # leaves and dry flower heads
            c = np.array([np.interp(t, np.linspace(0, 1, 6), p[:, j]) for j in range(3)])
            d = np.array([R.normal(0, 1), R.normal(0, .7), R.uniform(-1.6, -.2)])
            d /= np.linalg.norm(d)
            b = np.cross(d, R.normal(0, 1, 3))
            b /= np.linalg.norm(b)
            n, w = R.uniform(.014, .030) * s, R.uniform(.0028, .0060) * s
            leaves.append(([c, c + d * n * .5 + b * w, c + d * n + np.cross(b, d) * .003, c + d * n * .5 - b * w], [(0, 1, 2, 3)]))
    cord = [(0.011 * s * math.cos(a), 0.022 * s + 0.010 * s * math.sin(a), 0.035 * s - 0.045 * s + 0.0007 * a) for a in np.linspace(0, 6 * np.pi, 40)]
    loop = [(0.0, 0.004 + 0.016 * s * math.sin(math.pi * t / 2), 0.022 - (0.035 * s) * t) for t in np.linspace(0, 1, 6)]
    both = merge(stems + leaves)
    h.put("herbs", both, both, "straw")
    h.put("cord", merge([pipe(cord[::2], .0022, 4), pipe(loop[::2], .0022, 4)]), merge([pipe(cord, .0022, 10), pipe(loop, .0022, 10)]), "rope")


def sheath(M, e) -> None:
    """A long knife in a leather sheath with an iron tip."""
    s = e.get("size", 1.0)
    h = Hook(M, e, 0.24 * s)
    k = lambda t: 0.10 * t * t                             # it hangs a little to the back

    def blade(n, m):
        v = []
        for t in np.linspace(0, 1, n):
            w, d = (0.021 - 0.012 * t ** 2.2) * s, (0.0085 - 0.004 * t) * s
            for a in np.linspace(0, 2 * np.pi, m, endpoint=False):
                v.append((w * math.cos(a) + k(t) * s * .5, 0.012 + d * math.sin(a) * (1 + .25 * math.cos(a) ** 8), 0.012 - 0.235 * s * t))
        return v, grid(n, m) + [tuple(range(m))[::-1], tuple((n - 1) * m + i for i in range(m))]

    def round_(rows, m):
        v = [(x + w * math.cos(a), 0.012 + d * math.sin(a), z) for z, x, w, d in rows for a in np.linspace(0, 2 * np.pi, m, endpoint=False)]
        return v, grid(len(rows), m) + [tuple(range(m))[::-1], tuple((len(rows) - 1) * m + i for i in range(m))]
    grip = lambda n, m: round_([(0.118 * s - 0.10 * s * t, -0.004 * t, (0.0125 + 0.0025 * math.cos(6.3 * t)) * s, (0.0095 + 0.0015 * math.cos(6.3 * t)) * s)
                                for t in np.linspace(0, 1, n)], m)
    end = [(0.128, 0, .010, .008), (0.126, 0, .0165, .012), (0.116, 0, .0165, .012), (0.114, 0, .010, .008)]
    guard = [(0.020, 0, .017, .011), (0.019, 0, .024, .013), (0.011, 0, .024, .013), (0.010, 0, .017, .011)]
    tip = [(-0.192, .036, .0150, .0082), (-0.193, .036, .0165, .0092), (-0.226, .050, .0110, .0072), (-0.236, .054, .004, .004)]
    iron = lambda m: merge([round_([tuple(q * s for q in r) for r in rows], m) for rows in (end, guard, tip)])
    h.put("sheath", blade(7, 10), blade(60, 60), "leather")
    h.put("hilt", grip(5, 8), grip(40, 40), "wood")
    h.put("fittings", iron(8), iron(40), "metal")


def chisel(M, e) -> None:
    """A mason's flat chisel in a leather loop: a forged octagon bar, its head beaten to a mushroom, the edge worn blunt."""
    s, ph = e.get("size", 1.0), M.rng.uniform(0, 6)
    h = Hook(M, e, 0.17 * s)
    # height, half its width, half its thickness; then how round it is
    rows = [(.0560, .0060, .0060), (.0550, .0118, .0112), (.0500, .0130, .0122), (.0450, .0112, .0106), (.0400, .0082, .0080), (.0200, .0080, .0078), (-.0300, .0079, .0078),
            (-.0850, .0082, .0076), (-.1100, .0098, .0062), (-.1350, .0128, .0038), (-.1500, .0140, .0016), (-.1515, .0132, .0008)]
    Z = np.array([r[0] for r in rows])[::-1]

    def bar(zs, m, fine):
        v = []
        for z in zs:
            w, d = (np.interp(z, Z, np.array([r[k] for r in rows])[::-1]) for k in (1, 2))
            for a in np.linspace(0, 2 * np.pi, m, endpoint=False) + np.pi / 8:
                q = 1.0
                if fine:
                    q = min(1.06, 1 / max(abs(math.cos((a + np.pi / 8) % (np.pi / 4) - np.pi / 8)), .9)) * .97                  # eight faces
                    q += .02 * math.sin(3 * a + 160 * z + ph) + .05 * math.sin(7 * a + ph) * (z > .044) + .012 * math.sin(420 * z + 2 * a)
                v.append((w * q * math.cos(a) * s, .0145 + d * q * math.sin(a), z * s))
        n = len(zs)
        return v, grid(n, m) + [tuple(range(m))[::-1], tuple((n - 1) * m + i for i in range(m))]

    def loop(m, n):
        v = []
        for z, o in ((-.012, .0010), (-.011, .0030), (-.034, .0030), (-.035, .0010))[:n]:
            v += [((.0095 + o) * math.cos(a), .0145 + (.0095 + o) * math.sin(a), z + .002 * math.sin(a + ph)) for a in np.linspace(0, 2 * np.pi, m, endpoint=False)]
        return v, grid(n, m)
    tab = [(0, .002, .020), (0, .0045, -.002), (0, .0030, -.030)]
    h.put("chisel", bar([r[0] for r in rows], 8, False), bar(np.linspace(.056, -.1515, 220), 64, True), "metal")
    h.put("loop", merge([loop(10, 4), pipe(tab, .0055, 4)]), merge([loop(80, 4), pipe(np.array([[np.interp(t, (0, .5, 1), [q[k] for q in tab]) for k in range(3)] for t in np.linspace(0, 1, 20)]), .0055, 10)]), "leather")


def parchment(M, e) -> None:
    """Folded sheets of parchment behind the belt, tied with a thread."""
    s, R = e.get("size", 1.0), M.rng
    h = Hook(M, e, 0.09 * s)
    plan = [(R.uniform(-.004, .004), R.uniform(-.004, .005), R.uniform(-.05, .05), R.uniform(.94, 1.04)) for _ in range(5)]

    def sheets(n, m, fine):
        out = []
        for i, (dx, dz, turn, w) in enumerate(plan):
            v = []
            for side in (0, 1):
                for a in np.linspace(-1, 1, n):
                    for b in np.linspace(-1, 1, m):
                        x, z = .043 * w * a, .072 * b + .010
                        y = .0050 + .0026 * i + side * .0016 + .006 * a * a * .5 + .010 * max(0, b) ** 2 * (.4 + .16 * i) + (.0007 * math.sin(9 * a + 5 * b + i) if fine else 0)
                        if fine and (abs(a) > .97 or abs(b) > .97):
                            y -= (side - .5) * .0012                     # the folds are round
                        v.append((s * (x * math.cos(turn) - z * math.sin(turn) + dx), y, s * (x * math.sin(turn) + z * math.cos(turn) + dz)))
            k = n * m
            rim = [*range(m - 1), *(m * j + m - 1 for j in range(n - 1)), *(k - 1 - j for j in range(m - 1)), *(m * (n - 1 - j) for j in range(n - 1))]
            f = grid(n, m, False) + [tuple(x + k for x in q[::-1]) for q in grid(n, m, False)]
            out.append((v, f + [(a, b, b + k, a + k) for a, b in zip(rim, rim[1:] + rim[:1])]))
        return merge(out)
    y = .0050 + .0026 * 5 + .003
    cord = [(-.046 * s, .006, .034 * s), (-.030 * s, y, .035 * s), (.0, y + .0015, .036 * s), (.030 * s, y, .034 * s), (.046 * s, .006, .033 * s)]
    bow = [(.004, y + .001, .036 * s), (.012, y + .004, .024 * s), (.009, y + .005, .004 * s)]
    h.put("parchment", sheets(3, 5, False), sheets(40, 60, True), "parchment")
    h.put("thread", merge([pipe(cord, .0011, 3), pipe(bow, .0010, 3)]), merge([pipe(cord, .0011, 10), pipe(bow, .0010, 10)]), "rope")
