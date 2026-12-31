"""The herbs that can be cut and the mandrake: python3 tools/forge/craft/herbs.py [names]   (hemlock yarrow dew_herb mandrake)
A stand of each, `Whole` and `Cut`, from the drawn sheet of herb_sheet.py. Writes assets/forged/craft/plant_*.glb and assets/forged/props/mandrake.glb (the one at the
crossroads: `Whole` by night, `Withered` by day, `Dug` when its earth is opened) with their reports."""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(1, str(HERE.parent))
from craft import MATERIALS, OUT, ROOT, finish, texture_settings, turned  # noqa: E402
from glb import Glb, tangents  # noqa: E402
from herb_sheet import PLACE, SIDE, STRIP  # noqa: E402

UP = np.array([0.0, 1.0, 0.0])
TAU = 2 * math.pi
SHEET = ROOT / "assets/forged/textures/tex_craft_herbs"


def unit(a) -> np.ndarray:
    a = np.asarray(a, float)
    return a / max(np.linalg.norm(a), 1e-12)


def out_at(w: float) -> np.ndarray:
    return np.array([math.sin(w), 0.0, math.cos(w)])


class Plant:
    def __init__(self, seed: int, tall: float) -> None:
        self.rng, self.tall = np.random.default_rng(seed), tall
        self.leaf, self.dew = [], []
        self.stem_sheet = None

    def add(self, into: list, v, n, uv, f, tone, own, open_, sway) -> None:
        v = np.asarray(v, float).reshape(-1, 3)
        colour = np.stack([np.broadcast_to(np.asarray(q, float).reshape(-1) if np.ndim(q) else q, (len(v),)) for q in (tone, own, open_, sway)], 1)
        into.append((v, np.asarray(n, float).reshape(-1, 3), np.asarray(uv, float).reshape(-1, 2), colour, np.asarray(f).reshape(-1, 3)))

    def sway(self, y) -> np.ndarray:
        return np.clip(np.asarray(y) / self.tall, 0, 1.3) ** 2

    def grid(self, into, g, uv, tone, own, open_, up=None, closed=False) -> None:
        a, b = g.shape[:2]
        da, db = np.gradient(g, axis=0), np.gradient(g, axis=1)
        if closed:
            db[:, 0] = db[:, -1] = (g[:, 1] - g[:, -2]) / 2
        n = np.cross(db, da)
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12)
        if up is not None and (n * up).sum() < 0:
            n = -n
        i = np.arange(a * b).reshape(a, b)
        f = np.concatenate([np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 3)])
        p, m = g.reshape(-1, 3), n.reshape(-1, 3)
        if (np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]) * m[f].sum(1)).sum() < 0:
            f = f[:, ::-1]
        full = lambda q: np.broadcast_to(np.asarray(q, float), (a, b)).reshape(-1)          # noqa: E731
        self.add(into, p, m, uv, f, full(tone), full(own), full(open_), self.sway(p[:, 1]))

    def tube(self, path, r, strip: str, sides: int = 5, tone: float = 0.5, open_=1.0, cap: str = "") -> None:
        path = np.asarray(path, float)
        r = np.broadcast_to(np.asarray(r, float), (len(path),))
        way = np.gradient(path, axis=0)
        way /= np.linalg.norm(way, axis=1, keepdims=True)
        side = np.cross(way, (0.31, 0.2, 0.93))
        side /= np.linalg.norm(side, axis=1, keepdims=True)
        other = np.cross(way, side)
        a = np.linspace(0, TAU, sides + 1) + self.rng.uniform(0, 6)
        d = side[:, None] * np.cos(a)[None, :, None] + other[:, None] * np.sin(a)[None, :, None]
        g = path[:, None] + d * r[:, None, None]
        y0, y1 = STRIP[strip]
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
        u = s / (SIDE / (y1 - y0) * TAU * r.mean()) + self.rng.uniform(0, 1)
        v = (y0 + 1.5 + (y1 - y0 - 3) * np.linspace(0, 1, sides + 1)) / SIDE
        uv = np.stack(np.broadcast_arrays(u[:, None], v[None]), -1)
        own = self.rng.uniform()
        i = np.arange(len(path) * (sides + 1)).reshape(len(path), sides + 1)
        f = np.concatenate([np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 3)])
        p, m = g.reshape(-1, 3), d.reshape(-1, 3)
        if (np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]) * m[f].sum(1)).sum() < 0:
            f = f[:, ::-1]
        o = np.broadcast_to(np.asarray(open_, float).reshape(-1, 1) if np.ndim(open_) else open_, (len(path), sides + 1)).reshape(-1)
        self.add(self.leaf, p, m, uv, f, tone, own, o, self.sway(p[:, 1]))
        if cap:                                                            # a cut end: hollow, pale round the rim
            t = unit(way[-1] + 0.6 * side[-1])
            ring = g[-1] + way[-1] * ((d[-1] @ side[-1]) * -0.0)[:, None]
            mid = ring[:-1].mean(0)
            inner = mid + (ring - mid) * 0.55 - way[-1] * r[-1] * 0.9
            q = np.stack([ring, inner])
            y0, y1 = STRIP["dry_stem"]
            uv = np.stack(np.broadcast_arrays(np.linspace(0, 0.02, sides + 1)[None], np.array([y0 + 4, y1 - 4])[:, None] / SIDE), -1)
            self.grid(self.leaf, q, uv, np.array([[0.95], [0.10]]), own, np.array([[1.0], [0.2]]), t)

    def blade(self, name: str, foot, way, up, long: float, bend: float = 0.0, cup: float = 0.0, twist: float = 0.0, wave: float = 0.0, tone: float = 0.5, rows: int = 6, across: int = 3,
              inner: float = 0.3, wide: float = 1.0, curl: float = 0.0, floor: float = None) -> None:
        """One piece of the sheet from its foot along `way`, its face to `up`. `bend`: it turns down over its length (radians), more towards its tip by `curl`."""
        rng = self.rng
        x0, y0, x1, y1 = PLACE[name]
        way = unit(way)
        side = unit(np.cross(way, up))
        up = np.cross(side, way)
        s = np.linspace(0, 1, rows)
        turn = bend * s ** (1 + curl)
        step = long / (rows - 1)
        w = way[None] * np.cos(turn)[:, None] - up[None] * np.sin(turn)[:, None]
        q = up[None] * np.cos(turn)[:, None] + way[None] * np.sin(turn)[:, None]
        line = np.concatenate([[np.zeros(3)], np.cumsum((w[1:] + w[:-1]) / 2 * step, 0)]) + foot
        half = 0.5 * long * (x1 - x0) / (y1 - y0) * wide
        c = np.linspace(-1, 1, across)
        seed = rng.uniform(0, 9)
        g = np.zeros((rows, across, 3))
        for k in range(rows):
            roll = twist * s[k]
            e = side * math.cos(roll) + q[k] * math.sin(roll)
            f = q[k] * math.cos(roll) - side * math.sin(roll)
            lift = cup * half * np.abs(c) ** 1.5 + wave * half * np.abs(c) ** 2 * np.sin(s[k] * 11 + c * 1.9 + seed)
            g[k] = line[k] + e * (c * half)[:, None] + f * lift[:, None]
        if floor is not None:                                             # what hangs that far lies on the ground
            g[..., 1] = np.maximum(g[..., 1], floor + 0.004 * np.abs(np.sin(9 * g[..., 0] * 7 + seed)))
        uv = np.stack(np.broadcast_arrays((x0 + (x1 - x0) * (0.5 + 0.5 * c[None])) / SIDE, (y1 - (y1 - y0) * s[:, None]) / SIDE), -1)
        self.grid(self.leaf, g, uv, tone, rng.uniform(), np.broadcast_to((inner + (1 - inner) * np.sqrt(s))[:, None], (rows, across)), q[0])

    def surfaces(self) -> list:
        out = []
        for rows, slot in ((self.leaf, "craft_herbs"), (self.dew, "craft_dew")):
            if not rows:
                continue
            k = np.cumsum([0] + [len(r[0]) for r in rows])
            v, n, uv, c = (np.concatenate([r[i] for r in rows]) for i in range(4))
            f = np.concatenate([r[4] + k[i] for i, r in enumerate(rows)])
            out.append({"v": v, "n": n, "t": tangents(v, n, np.stack([uv[:, 0], 1 - uv[:, 1]], 1), f), "uv": uv, "colour": c, "f": f, "material": slot})
        return out


# ---------------------------------------------------------------------------------------------------------------------------- hemlock
def umbel(p: Plant, at, way, big: float, rays: int, broken: float = 0.12) -> None:
    rng = p.rng
    way = unit(way)
    x = unit(np.cross(way, (0.3, 0.1, 0.9)))
    z = np.cross(way, x)
    at = np.asarray(at, float)
    for k in range(rays):
        w = TAU * (k * 0.381966 + rng.uniform(-0.03, 0.03))
        t = math.radians(np.interp(math.sqrt((k + 0.5) / rays), [0, 1], [6, 54]) + rng.normal(0, 4))
        d = way * math.cos(t) + (x * math.cos(w) + z * math.sin(w)) * math.sin(t)
        long = big * rng.uniform(0.86, 1.10)
        if rng.random() < broken:
            p.tube([at, at + d * long * rng.uniform(0.3, 0.7)], [0.0008, 0.0006], "dry_stem", 3, rng.uniform(0.35, 0.6))
            continue
        path = np.array([at, at + d * long * 0.55 + way * long * 0.03, at + d * long + way * long * 0.10])
        p.tube(path, [0.0009, 0.0007, 0.0006], "dry_stem", 3, rng.uniform(0.35, 0.65))
        e = unit(path[2] - path[1])
        name = rng.choice(["umbel_a", "umbel_b", "umbel_c", "umbel_bare"], p=[0.34, 0.30, 0.22, 0.14])
        tall = big * rng.uniform(0.52, 0.64)
        spin = rng.uniform(0, 3)
        u = unit(np.cross(e, (0.2, 0.9, 0.3)))
        for j in range(2):
            face = turned(e, spin + j * math.pi / 2) @ u
            p.blade(name, path[2] - e * 0.0004, e, face, tall, tone=rng.uniform(0.38, 0.66), rows=2, across=2, inner=0.7)


def stalk(p: Plant, foot, tall: float, r: float, lean, seed: int, cut: float = None) -> None:
    """One plant of hemlock: a hollow stalk with knees, dead feathers hanging from its lower ones, umbels on its branches."""
    rng = p.rng
    foot, lean = np.asarray(foot, float), np.asarray(lean, float)
    n = 7
    y = np.array([0, 0.10, 0.24, 0.40, 0.56, 0.72, 0.86]) * tall
    kink = np.cumsum(rng.normal(0, 0.006, (n, 2)), 0) * [[0.2], [0.5], [1], [1], [1], [1], [1]]
    line = np.stack([foot[0] + lean[0] * (y / tall) ** 1.5 * tall + kink[:, 0], foot[1] - 0.02 + y, foot[2] + lean[1] * (y / tall) ** 1.5 * tall + kink[:, 1]], 1)
    fine = np.linspace(0, n - 1, 25)
    path = np.stack([np.interp(fine, range(n), line[:, k]) for k in range(3)], 1)
    knee = np.exp(-((fine - np.round(fine)) / 0.10) ** 2) * (np.round(fine) > 0)
    rad = r * np.interp(path[:, 1] - foot[1], [0, tall * 0.5, tall * 0.86], [1.0, 0.72, 0.34]) * (1 + 0.28 * knee)
    if cut is not None:
        keep = path[:, 1] < foot[1] + cut
        path, rad = path[keep], rad[keep]
        path = np.concatenate([path, [path[-1] + unit(path[-1] - path[-2]) * 0.004]])
        p.tube(path, np.r_[rad, rad[-1]], "hemlock_stem", 8, 0.55, np.interp(path[:, 1], [0, 0.10], [0.45, 1.0]), cap="cut")
        return
    p.tube(path, rad, "hemlock_stem", 8, 0.55, np.interp(path[:, 1], [0, 0.12], [0.45, 1.0]))
    top = path[-1]
    way = unit(path[-1] - path[-4])
    p.tube([top, top + way * tall * 0.07, top + way * tall * 0.13], [rad[-1], rad[-1] * 0.7, rad[-1] * 0.55], "dry_stem", 5, 0.5)
    umbel(p, top + way * tall * 0.13, way, 0.050 * math.sqrt(tall), 13)
    w = rng.uniform(0, TAU)
    for k in range(1, n):
        w += 2.4 + rng.normal(0, 0.3)
        out = out_at(w)
        at = line[k]
        if k >= 3:                                                          # a branch out of every upper knee, sometimes two
            for j in range(2 if k in (4, 5) else 1):
                o = out if j == 0 else out_at(w + 2.6)
                long = tall * np.interp(k, [3, 6], [0.30, 0.17]) * rng.uniform(0.85, 1.1)
                bow = np.array([at, at + (o * 0.55 + UP * 0.65) * long * 0.40, at + (o * 0.80 + UP * 1.35) * long * 0.62, at + (o * 0.92 + UP * 2.15) * long * 0.80])
                p.tube(bow, np.array([0.52, 0.44, 0.34, 0.26]) * r * np.interp(k, [3, 6], [0.80, 0.55]), "hemlock_stem" if k < 5 else "dry_stem", 5, rng.uniform(0.42, 0.6))
                umbel(p, bow[-1], unit(bow[-1] - bow[-2]), 0.042 * math.sqrt(tall) * rng.uniform(0.8, 1.1), int(rng.integers(8, 12)), 0.2)
                # the sheath round the branch, a dead shred
                p.blade("tooth", at + o * r * 0.4, unit(o * 0.5 + UP), o, 0.030, bend=0.3, tone=0.55, rows=3, across=2, inner=0.8)
        if k <= 4:                                                          # dead feathers
            for j in range(2 if k < 3 else 1):
                o = out_at(w + 2.2 * j + 1.0)
                rise = math.radians(rng.uniform(5, 40))
                long = tall * np.interp(k, [1, 4], [0.27, 0.15]) * rng.uniform(0.85, 1.1)
                name = "frond_dry" if rng.random() < 0.78 or k < 2 else "frond_a"
                p.blade(name, at + o * r * 0.7, unit(o * math.cos(rise) + UP * math.sin(rise)), unit(UP * math.cos(rise) - o * math.sin(rise)), long, bend=rng.uniform(1.0, 2.0), cup=rng.uniform(-0.1, 0.4),
                        twist=rng.normal(0, 0.9), wave=0.12, tone=rng.uniform(0.35, 0.6), rows=7, across=4, inner=0.6, curl=0.4, floor=0.006)


def rosette(p: Plant, at, count: int, long: float, names, lay: float = 1.0) -> None:
    """The young leaves at its foot: next year's plant."""
    rng = p.rng
    w = rng.uniform(0, TAU)
    for k in range(count):
        w += 2.4 + rng.normal(0, 0.25)
        o = out_at(w)
        rise = math.radians(np.interp(k, [0, max(count - 1, 1)], [18, 62]) * lay)
        p.blade(rng.choice(names), np.asarray(at) + o * 0.010 + UP * 0.002, o * math.cos(rise) + UP * math.sin(rise), UP * math.cos(rise) - o * math.sin(rise), long * rng.uniform(0.75, 1.10), bend=rng.uniform(0.5, 1.1),
                cup=0.18, twist=rng.normal(0, 0.25), wave=0.05, tone=rng.uniform(0.36, 0.60), rows=7, across=4, inner=0.25, floor=0.006)


def hemlock(cut: bool) -> Plant:
    p = Plant(31, 1.1)
    for i, (x, z, tall, r, lean) in enumerate(((0.02, -0.03, 0.90, 0.0078, (0.03, 0.05)), (-0.14, 0.06, 0.76, 0.0066, (-0.10, 0.04)), (0.13, 0.10, 0.62, 0.0056, (0.12, 0.08)))):
        stalk(p, (x, 0, z), tall, r, lean, i, (0.105, 0.075, 0.130)[i] if cut else None)
        rosette(p, (x, 0, z), 5 if i else 6, 0.21, ["frond_a", "frond_a", "frond_dry"])
    if cut:                                                                  # what fell from the knife
        rng = p.rng
        for k in range(5):
            o = out_at(rng.uniform(0, TAU))
            p.blade("frond_dry", o * 0.10 + (0, 0.010, 0), out_at(rng.uniform(0, TAU)) + UP * 0.05, UP, rng.uniform(0.12, 0.2), bend=0.1, cup=0.2, twist=rng.normal(0, 0.4), wave=0.2, tone=0.45, rows=5, across=3, inner=0.7, floor=0.005)
        a = np.array([0.16, 0.008, -0.10])
        p.tube([a, a + (0.07, 0.003, 0.05), a + (0.15, -0.002, 0.07)], [0.0028, 0.0024, 0.0016], "hemlock_stem", 5, 0.5, cap="cut")
        umbel(p, a + (0.15, 0.002, 0.07), (0.9, 0.15, 0.35), 0.030, 7, 0.4)
    return p


# ---------------------------------------------------------------------------------------------------------------------------- yarrow
def yarrow(cut: bool) -> Plant:
    p = Plant(47, 0.52)
    rng = p.rng
    feet = [(0.0, 0.0, 0.50), (0.05, 0.035, 0.44), (-0.055, 0.02, 0.47), (0.02, -0.065, 0.40), (-0.03, 0.085, 0.36), (0.095, -0.03, 0.41), (-0.10, -0.045, 0.33), (0.075, 0.10, 0.30)]
    for i, (x, z, tall) in enumerate(feet):
        foot = np.array([x, -0.01, z])
        lean = np.array([x, 0, z]) * rng.uniform(0.6, 1.5) + np.array([rng.normal(0, 0.02), 0, rng.normal(0, 0.02)])
        t = np.linspace(0, 1, 9)
        path = foot + np.outer(t, UP) * tall + np.outer(t ** 1.8, lean) + np.stack([0.004 * np.sin(t * 9 + i), 0 * t, 0.004 * np.cos(t * 8 + 2 * i)], 1)
        rad = np.interp(t, [0, 1], [0.0023, 0.0015])
        if cut:
            h = rng.uniform(0.04, 0.09)
            k = path[:, 1] < h
            stub = np.concatenate([path[k], [[np.interp(h, path[:, 1], path[:, q]) for q in range(3)]]])
            p.tube(stub, np.full(len(stub), 0.0023), "yarrow_stem", 5, 0.5, np.interp(stub[:, 1], [0, 0.08], [0.4, 1]), cap="cut")
        else:
            p.tube(path, rad, "yarrow_stem", 5, rng.uniform(0.42, 0.62), np.interp(path[:, 1], [0, 0.1], [0.4, 1]))
            w = rng.uniform(0, TAU)
            for k in range(11):                                              # feathers up the stem, brown below
                u = 0.12 + 0.72 * k / 10
                at = np.array([np.interp(u, t, path[:, q]) for q in range(3)])
                w += 2.4 + rng.normal(0, 0.3)
                o = out_at(w)
                rise = math.radians(rng.uniform(20, 55))
                dead = u < 0.38 or rng.random() < 0.25
                p.blade("yarrow_dry" if dead else rng.choice(["yarrow_a", "yarrow_b", "yarrow_b"]), at, o * math.cos(rise) + UP * math.sin(rise), UP * math.cos(rise) - o * math.sin(rise),
                        np.interp(u, [0, 1], [0.105, 0.045]) * rng.uniform(0.85, 1.15), bend=rng.uniform(0.6, 1.2) + (0.9 if dead else 0), cup=0.35, twist=rng.normal(0, 0.8), tone=rng.uniform(0.38, 0.62), rows=5, across=3, inner=0.6, curl=0.3)
            top, way = path[-1], unit(path[-1] - path[-3])
            head(p, top, way, rng.uniform(0.050, 0.068))
            if i < 4:                                                          # a smaller head below the first
                at = path[6]
                o = out_at(rng.uniform(0, TAU))
                bow = np.array([at, at + (o * 0.5 + UP) * 0.03, at + (o * 0.7 + UP * 1.5) * 0.045])
                p.tube(bow, [0.0011, 0.0010, 0.0009], "yarrow_stem", 4, 0.5)
                head(p, bow[-1], unit(bow[-1] - bow[-2]), 0.034)
    rosette(p, (0.0, 0, 0.01), 10, 0.15, ["yarrow_a", "yarrow_b", "yarrow_a"])
    rosette(p, (0.06, 0, -0.04), 8, 0.13, ["yarrow_a", "yarrow_b", "yarrow_dry"])
    rosette(p, (-0.07, 0, 0.05), 8, 0.12, ["yarrow_b", "yarrow_a", "yarrow_dry"])
    return p


def head(p: Plant, at, way, wide: float) -> None:
    """The flat flower of the yarrow: fine branches that all end at one level."""
    rng = p.rng
    x = unit(np.cross(way, (0.3, 0.1, 0.9)))
    z = np.cross(way, x)
    for k in range(4):                                                       # its branches and cups from the side, in crossing cards
        a = math.pi * k / 4 + rng.uniform(-0.15, 0.15)
        d = x * math.cos(a) + z * math.sin(a)
        p.blade(rng.choice(["heads_a", "heads_b"]), at - way * wide * 0.10, way, d, wide * 0.92, tone=rng.uniform(0.42, 0.62), rows=2, across=2, inner=0.6)
    for k in range(3):                                                       # from above: a low dome of heads
        a = rng.uniform(0, TAU)
        d = x * math.cos(a) + z * math.sin(a)
        c = at + way * wide * (0.66 - 0.05 * k) - d * wide * 0.56
        p.blade("heads_top", c, unit(d + way * 0.22), way, wide * 1.12, bend=0.45, cup=-0.18, tone=rng.uniform(0.45, 0.66), rows=4, across=4, inner=0.95, wide=0.92)


# ---------------------------------------------------------------------------------------------------------------------------- the dew herb
ALPHA = None
ICO = np.array([(0, 1, 0.0), (0.894, 0.447, 0), (0.276, 0.447, 0.851), (-0.724, 0.447, 0.526), (-0.724, 0.447, -0.526), (0.276, 0.447, -0.851), (0.724, -0.447, 0.526), (-0.276, -0.447, 0.851), (-0.894, -0.447, 0),
                (-0.276, -0.447, -0.851), (0.724, -0.447, -0.526), (0, -1, 0)])


def edge_of(name: str, a: float) -> float:
    """How far the leaf reaches at an angle, as a share of its cell's height."""
    global ALPHA
    if ALPHA is None:
        ALPHA = np.asarray(Image.open(SHEET / "albedo.webp").convert("RGBA"))[..., 3]
    x0, y0, x1, y1 = PLACE[name]
    r = np.linspace(0, 0.499, 240)
    x = np.clip(x0 + (x1 - x0) / 2 + r * math.sin(a) * (y1 - y0), x0, x1 - 1).astype(int)
    y = np.clip(y1 - (0.5 + r * math.cos(a)) * (y1 - y0), y0, y1 - 1).astype(int)
    on = np.nonzero(ALPHA[y, x] > 128)[0]
    return float(r[on.max()]) if len(on) else 0.0


def bead(p: Plant, at, r: float, own: float, sway) -> None:
    from scipy.spatial import ConvexHull
    f = ConvexHull(ICO).simplices.copy()
    flip = (np.cross(ICO[f[:, 1]] - ICO[f[:, 0]], ICO[f[:, 2]] - ICO[f[:, 0]]) * ICO[f].mean(1)).sum(1) < 0
    f[flip] = f[flip][:, ::-1]
    p.add(p.dew, np.asarray(at) + ICO * r * [1, 0.86, 1], ICO, np.zeros((12, 2)), f, 0.5, own, 1.0, sway)


def round_leaf(p: Plant, name: str, foot, face, big: float, funnel: float, tone: float, wet: bool) -> None:
    """A pleated leaf on its stalk's end: `face` where its upper side looks, `big` how wide it is."""
    rng = p.rng
    x0, y0, x1, y1 = PLACE[name]
    face = unit(face)
    x = unit(np.cross(face, (0.3, 0.1, 0.9)))
    z = np.cross(x, face)
    spin = rng.uniform(0, TAU)
    x, z = x * math.cos(spin) + z * math.sin(spin), z * math.cos(spin) - x * math.sin(spin)
    lobes = 7 if name == "mantle_dry" else 9
    span = math.radians(318)
    s, a = np.array([0.02, 0.22, 0.45, 0.68, 0.86, 1.0]), np.linspace(-span / 2, span / 2, lobes * 4 + 1)
    own, seed = rng.uniform(), rng.uniform(0, 6)

    def at(r, w):
        """In the leaf's own frame: a shallow funnel, every lobe a fold, its rim uneven."""
        fold = np.abs(((w + span / 2) / span * lobes) % 1.0 - 0.5) * 2
        h = funnel * r ** 1.3 - 0.060 * r * fold ** 1.2 + 0.030 * r ** 2 * np.sin(2 * w + seed) + 0.022 * r ** 2 * np.sin(3 * w + 2 * seed)
        q = r * (1 - 0.18 * funnel)
        # the gap at the foot closes where the leaf cups
        w2 = w * (1 + 0.10 * funnel)
        return foot + big * (np.multiply.outer(q * np.sin(w2), x) + np.multiply.outer(q * np.cos(w2), z) + np.multiply.outer(h, face))
    S, A = np.meshgrid(s, a, indexing="ij")
    R = 0.499 * S
    g = at(R * 1.0, A)
    uv = np.stack([(x0 + (x1 - x0) / 2 + R * np.sin(A) * (y1 - y0)) / SIDE, (y1 - (0.5 + R * np.cos(A)) * (y1 - y0)) / SIDE], -1)
    p.grid(p.leaf, g, uv, tone, own, np.clip(0.75 + 0.25 * S, 0, 1), face)
    if not wet:
        return
    sway = float(p.sway(foot[1]))
    for k in range(lobes):
        for j in range(3):
            w = -span / 2 + span * (k + (j + 0.5) / 3) / lobes + rng.normal(0, 0.02)
            if rng.random() < 0.72:
                r = edge_of(name, w)
                if r > 0.2:
                    size = rng.uniform(0.0007, 0.0014)
                    bead(p, at(np.float64(r * 0.985), np.float64(w)) + face * size * 0.7, size, own, sway)
    for _ in range(5):
        r, w = rng.uniform(0.02, 0.30), rng.uniform(-2.4, 2.4)
        size = rng.uniform(0.0005, 0.0012)
        bead(p, at(np.float64(r), np.float64(w)) + face * size * 0.8, size, own, sway)
    bead(p, at(np.float64(0.012), np.float64(0.0)) + face * 0.0016, rng.uniform(0.0018, 0.0028), own, sway)


def dew_herb(cut: bool) -> Plant:
    p = Plant(59, 0.34)
    rng = p.rng
    w = 0.4
    for k in range(9 if cut else 27):
        w += 2.4 + rng.normal(0, 0.22)
        far = math.sqrt((k + 0.6) / 27) * 0.17
        o = out_at(w)
        foot = o * far * 0.35 + (0, -0.005, 0)
        dead = (k >= 20 and rng.random() < 0.65) if not cut else k >= 5
        high = np.interp(far, [0, 0.17], [0.165, 0.050]) * rng.uniform(0.8, 1.15) if not dead else rng.uniform(0.012, 0.025)
        tip = o * far * (1.0 if not dead else 1.25) + UP * high
        if cut and not dead:                                                 # only the stalks are left
            tip = foot + (tip - foot) * rng.uniform(0.22, 0.45)
        path = np.array([foot, foot * 0.6 + tip * 0.4 + UP * high * 0.22, tip])
        fine = np.linspace(0, 2, 6)
        path = np.stack([np.interp(fine, range(3), path[:, q]) for q in range(3)], 1)
        p.tube(path, np.full(6, 0.0014), "petiole", 4, rng.uniform(0.40, 0.60), np.interp(path[:, 1], [0, 0.09], [0.35, 0.9]), cap="cut" if cut and not dead else "")
        if cut and not dead:
            continue
        face = unit(UP + o * rng.uniform(0.15, 0.55) + rng.normal(0, 0.10, 3))
        round_leaf(p, "mantle_dry" if dead else rng.choice(["mantle_a", "mantle_a", "mantle_b"]), tip, face, rng.uniform(0.066, 0.100), 0.05 if dead else rng.uniform(0.18, 0.42), rng.uniform(0.40, 0.62), not dead)
    if not cut:
        for k in range(4):                                                   # spent flowers over the leaves
            o = out_at(rng.uniform(0, TAU))
            path = np.array([o * 0.02, o * 0.05 + UP * 0.12, o * 0.10 + UP * rng.uniform(0.20, 0.25)])
            p.tube(path, [0.0013, 0.0011, 0.0009], "petiole", 4, 0.5)
            e = unit(path[2] - path[1])
            for j in range(3):
                a = rng.uniform(0, 3) + j * math.pi / 3
                p.blade("froth", path[2] - e * 0.02, unit(e + 0.25 * rng.normal(0, 1, 3)), turned(e, a) @ unit(np.cross(e, (0.2, 0.9, 0.3))), rng.uniform(0.055, 0.075), bend=0.3, tone=rng.uniform(0.45, 0.65), rows=3, across=3, inner=0.7)
    return p


# ---------------------------------------------------------------------------------------------------------------------------- the mandrake
def crown(p: Plant, at, count: int, long: float, names, lay: float, bend=(0.4, 0.9), floor=0.004, first=4.0, last=52.0) -> None:
    """Broad wrinkled leaves in a round, the outer ones flat on the ground."""
    rng = p.rng
    w = rng.uniform(0, TAU)
    for k in range(count):
        w += 2.4 + rng.normal(0, 0.16)
        o = out_at(w)
        rise = math.radians(np.interp(k, [0, count - 1], [first, last]) * lay)
        big = long * np.interp(k, [0, count - 1], [1.08, 0.62]) * rng.uniform(0.88, 1.08)
        name = names[min(k * len(names) // count, len(names) - 1)]
        name = rng.choice(name.split("|"))
        p.blade(name, np.asarray(at) + o * 0.014 + UP * 0.002 * k, o * math.cos(rise) + UP * math.sin(rise), UP * math.cos(rise) - o * math.sin(rise), big, bend=rng.uniform(*bend), cup=rng.uniform(0.18, 0.40),
                twist=rng.normal(0, 0.22), wave=0.13, tone=rng.uniform(0.40, 0.62), rows=9, across=6, inner=0.22, wide=1.0, floor=floor)


BUILD = {"hemlock": hemlock, "yarrow": yarrow, "dew_herb": dew_herb}
USE = {"craft_herbs": "res://assets/forged/materials/craft/mat_craft_herbs.tres"}
DEW = {"craft_dew": "res://assets/forged/materials/craft/mat_craft_dew.tres"}


def build(name: str) -> None:
    g = Glb("Plant" + name.title().replace("_", ""))
    use = dict(USE)
    for node, cut in (("Whole", False), ("Cut", True)):
        rows = BUILD[name](cut).surfaces()
        g.mesh(node, rows)
        if any(r["material"] == "craft_dew" for r in rows):
            use.update(DEW)
    finish(g, f"plant_{name}", use, 30000, {}, "herbs.py")


if __name__ == "__main__":
    texture_settings(SHEET / "albedo.webp")
    texture_settings(SHEET / "normal.webp", True)
    for which in sys.argv[1:] or list(BUILD):
        build(which)
