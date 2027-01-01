"""The leaves, dried umbels, flower heads and stems of the herbs one can cut and of the mandrake, drawn from the way each plant is built, since no free library
has a scan of them: python3 tools/forge/craft/herb_sheet.py [<picture to look at>]
Writes assets/forged/textures/tex_craft_herbs/albedo.webp (with its shape in the alpha) and normal.webp, 2048 x 2048. Early October: hemlock with dry umbels and
blotched stems, yarrow going brown, the dew herb low and still green, the mandrake's leaves dark and crinkled. Each piece stands with its foot at the lower edge."""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, zoom

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets/forged/textures/tex_craft_herbs"
SIDE, FINE = 2048, 3
# name: left, top, right, bottom
PLACE = {"frond_a": (4, 4, 704, 904), "frond_dry": (712, 4, 1312, 804), "mandrake_a": (1320, 4, 1680, 904), "mandrake_b": (1688, 4, 2044, 904),
         "mantle_a": (4, 912, 484, 1392), "mantle_b": (492, 912, 932, 1352), "mantle_dry": (940, 812, 1312, 1184), "mandrake_dry": (1320, 912, 1620, 1632), "mandrake_limp": (1628, 912, 1928, 1632),
         "yarrow_a": (940, 1192, 1064, 1752), "yarrow_b": (1072, 1192, 1196, 1752), "yarrow_dry": (1204, 1192, 1312, 1752),
         "umbel_a": (4, 1400, 224, 1620), "umbel_b": (232, 1400, 452, 1620), "umbel_c": (460, 1400, 680, 1620), "umbel_bare": (688, 1400, 908, 1620),
         "heads_a": (4, 1628, 204, 1788), "heads_b": (212, 1628, 412, 1788), "heads_top": (420, 1628, 620, 1788), "froth": (628, 1628, 928, 1788),
         "tooth": (1936, 912, 2040, 1300)}
# strips that repeat along the sheet's whole width: top, bottom
STRIP = {"hemlock_stem": (1800, 1888), "dry_stem": (1892, 1948), "yarrow_stem": (1952, 1996), "petiole": (2000, 2044)}


def rgb(h: str) -> np.ndarray:
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def noise(rng, shape, size: float, wrap: bool = False) -> np.ndarray:
    """Smooth, of about unit spread, features `size` pixels wide."""
    n = rng.normal(size=(int(shape[0] / size) + 4, max(int(round(shape[1] / size)), 2) + (0 if wrap else 4)))
    if wrap:
        n = np.concatenate([n, n[:, :4]], 1)
        z = zoom(n, (size, shape[1] / (n.shape[1] - 4)), order=3, grid_mode=True, mode="nearest")
    else:
        z = zoom(n, size, order=3)
    z = z[:shape[0], :shape[1]]
    return (z / (z.std() + 1e-9)).astype(np.float32)


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Cell:
    """One piece, drawn FINE times as large. Places: x from -w/2 to w/2 of the height, y from 0 at its foot to 1 at the top."""

    def __init__(self, name: str, seed: int) -> None:
        x0, y0, x1, y1 = PLACE[name]
        self.name, self.w, self.h = name, (x1 - x0) * FINE, (y1 - y0) * FINE
        self.rng = np.random.default_rng(seed)
        self.half = 0.5 * self.w / self.h
        kinds = ("shape", "tone", "vein", "dry", "over")
        self.img = {k: Image.new("L", (self.w, self.h), {"tone": 128}.get(k, 0)) for k in kinds}
        self.pen = {k: ImageDraw.Draw(v) for k, v in self.img.items()}

    def px(self, q) -> list:
        q = np.asarray(q, float)
        return [tuple(p) for p in np.stack([self.w / 2 + q[:, 0] * self.h, self.h * (1 - q[:, 1])], 1)]

    def blade(self, outline, tone: float = 0.5, dry: float = 0.0, over: float = 0.0) -> None:
        p = self.px(outline)
        self.pen["shape"].polygon(p, fill=255)
        for k, v in (("tone", tone), ("dry", dry), ("over", over)):
            self.pen[k].polygon(p, fill=int(np.clip(v, 0, 1) * 255))
        self.pen["vein"].polygon(p, fill=0)

    def line(self, points, wide, into=("shape", "vein"), value: float = 1.0, also: dict = {}) -> None:
        """`wide`: metres of the piece's height, one or by point."""
        p = self.px(points)
        w = np.broadcast_to(np.asarray(wide, float), (len(p),)) * self.h
        for k, v in list({q: value if q == "vein" else 1.0 for q in into}.items()) + list(also.items()):
            for a, b, c in zip(p[:-1], p[1:], w[1:]):
                self.pen[k].line([a, b], fill=int(v * 255), width=max(1, int(round(c))))
                self.pen[k].ellipse([b[0] - c / 2, b[1] - c / 2, b[0] + c / 2, b[1] + c / 2], fill=int(v * 255))

    def get(self, k: str) -> np.ndarray:
        return np.asarray(self.img[k], np.float32) / 255


def curve(a, b, bow: float, n: int = 9) -> np.ndarray:
    """From a to b, bowed to its left by a share of its length."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    t = np.linspace(0, 1, n)[:, None]
    d = b - a
    return a + d * t + np.array([-d[1], d[0]]) * bow * 4 * t * (1 - t)


def toothed(foot, way, long: float, wide: float, teeth: int, deep: float, rng, thin: float = 1.0) -> np.ndarray:
    """A small leaflet cut into teeth: its outline."""
    way = np.asarray(way, float) / np.linalg.norm(way)
    side = np.array([-way[1], way[0]])
    left, right = [], []
    for s_, out in ((1, left), (-1, right)):
        for k in range(teeth):
            t0, t1 = (k + 0.15) / teeth, (k + 0.80) / teeth
            full = lambda t: wide * max(math.sin(math.pi * min(max(t, 0), 1) ** 0.62), 0) ** 0.8 * thin          # noqa: E731
            out.append(foot + way * long * t0 + s_ * side * full(t0 + 0.05) * (1 - deep))
            out.append(foot + way * long * min(t1 + 0.35 / teeth, 1.0) + s_ * side * full(t1) * rng.uniform(0.85, 1.15))
    return np.array([foot] + left + [foot + way * long] + right[::-1])


# ---------------------------------------------------------------------------------------------------------------------------- hemlock
def frond(c: Cell, dead: float) -> None:
    """Three times feathered, a wide triangle; `dead`: how much of it has withered."""
    rng = c.rng
    spine = curve((0, 0), (0.012 * rng.normal(), 0.985), rng.normal(0, 0.015), 24)
    at = lambda t: np.array([np.interp(t, np.linspace(0, 1, 24), spine[:, k]) for k in (0, 1)])          # noqa: E731
    order = []
    for i in range(10):
        t = 0.20 + 0.76 * (i / 9) ** 0.80
        for s in (-1, 1):
            order.append((t + 0.012 * s, s, i))
    rng.shuffle(order)
    for t, s, i in order:
        reach = 0.385 * (1 - float(np.clip((t - 0.20) / 0.80, 0, 1)) ** 0.85) ** 0.85 + 0.020
        if dead > 0.5 and rng.random() < 0.18:
            reach *= rng.uniform(0.3, 0.6)
        w = math.radians(np.interp(i, [0, 9], [62, 34]) + rng.normal(0, 4) - 14 * dead * rng.random())
        a = at(t)
        b = a + reach * np.array([s * math.sin(w), math.cos(w)])
        rib = curve(a, b, s * rng.uniform(0.03, 0.09), 12)
        m = max(3, int(round(4 + 8 * reach / 0.4)))
        old = np.clip(dead + rng.normal(0, 0.18) + 0.30 * (i < 2), 0, 1)
        for k in range(m):
            u = 0.10 + 0.86 * (k / (m - 1)) ** 0.92
            p = np.array([np.interp(u, np.linspace(0, 1, 12), rib[:, q]) for q in (0, 1)])
            d = np.array([np.interp(min(u + 0.1, 1), np.linspace(0, 1, 12), rib[:, q]) - np.interp(max(u - 0.1, 0), np.linspace(0, 1, 12), rib[:, q]) for q in (0, 1)])
            d /= np.linalg.norm(d)
            for e in (-1, 1):
                if dead > 0.4 and rng.random() < 0.22 * dead:
                    continue
                long = (0.285 * reach * (1 - 0.72 * u ** 1.3) + 0.012) * rng.uniform(0.88, 1.10) * (1 - 0.15 * dead)
                v = math.radians(np.interp(u, [0, 1], [58, 30]) + rng.normal(0, 5))
                way = np.array([d[0] * math.cos(v) - e * d[1] * math.sin(v), d[1] * math.cos(v) + e * d[0] * math.sin(v)])
                tone = rng.uniform(0.32, 0.68)
                teeth = int(np.clip(round(long / 0.0135), 3, 8))
                c.blade(toothed(p, way, long, 0.20 * long + 0.0035, teeth, 0.74, rng, 1 - 0.35 * dead), tone, np.clip(old + 0.35 * rng.random() * (u > 0.7) + rng.normal(0, 0.08), 0, 1))
                c.line([p, p + way * long * 0.85], 0.0016, ("vein",), 0.5)
        end = toothed(np.array([np.interp(0.93, np.linspace(0, 1, 12), rib[:, q]) for q in (0, 1)]), rib[-1] - rib[-2], 0.040 * (0.5 + reach), 0.010, 4, 0.5, rng)
        c.blade(end, 0.5, old)
        c.line(rib, np.linspace(0.0050, 0.0020, 12) * (0.6 + reach), also={"dry": old * 0.8})
    c.blade(toothed(at(0.95), (0, 1), 0.05, 0.012, 4, 0.5, rng), 0.5, dead)
    c.line(spine, np.linspace(0.0125, 0.0025, 24), value=0.9, also={"dry": dead * 0.7})


def umbellet(c: Cell, bare: float) -> None:
    """A dozen fine rays from one point, a ribbed fruit on most."""
    rng = c.rng
    n = 15
    ways = np.linspace(-72, 72, n) + rng.normal(0, 4, n)
    for w in rng.permutation(ways):
        long = 0.72 * (1 - 0.20 * (abs(w) / 72) ** 2) * rng.uniform(0.82, 1.10)
        a = math.radians(w)
        tip = np.array([math.sin(a), math.cos(a)]) * long
        tip = np.clip(tip * [0.60, 1.0], [-0.385, 0.05], [0.385, 0.84])
        ray = curve((0, 0.01), tip, -0.10 * math.sin(a), 8)
        c.line(ray, 0.0110, value=0.35, also={"dry": rng.uniform(0.5, 0.95)})
        if rng.random() < bare:
            continue
        d = ray[-1] - ray[-2]
        d /= np.linalg.norm(d)
        side = np.array([-d[1], d[0]])
        long, wide = rng.uniform(0.105, 0.130), rng.uniform(0.046, 0.058)
        t = np.linspace(0, 2 * math.pi, 25)
        halves = (-1, 1) if rng.random() < 0.75 else (rng.choice([-1, 1]),)
        for e in halves:
            mid = tip + d * long * 0.45 + side * e * wide * 0.62
            egg = mid + np.outer(np.cos(t) * long * 0.52, d) + np.outer(np.sin(t) * wide * 0.72 * (1 - 0.25 * np.cos(t)), side)
            c.blade(egg, rng.uniform(0.25, 0.75), rng.uniform(0.55, 1.0), 0.6)
            for q in (-0.55, 0.0, 0.55):
                c.line(curve(mid - d * long * 0.45 + side * q * wide * 0.4, mid + d * long * 0.45 + side * q * wide * 0.3, 0.10 * q, 6), 0.0065, ("vein",), 0.9)
        c.line([tip + d * long * 0.95, tip + d * long * 1.12 + side * 0.012], 0.006, value=0.2, also={"dry": 0.9})


# ---------------------------------------------------------------------------------------------------------------------------- yarrow
def feather(c: Cell, dead: float) -> None:
    """The yarrow's leaf: a long narrow feather of fine threads."""
    rng = c.rng
    spine = curve((0, 0), (0.0, 0.985), rng.normal(0, 0.02), 30)
    at = lambda t: np.array([np.interp(t, np.linspace(0, 1, 30), spine[:, k]) for k in (0, 1)])          # noqa: E731
    for i in range(34):
        t = 0.10 + 0.88 * i / 33
        reach = 0.100 * max(math.sin(math.pi * float(np.clip(t, 0, 1)) ** 0.80), 0) ** 0.60 + 0.006
        for s in (-1, 1):
            if rng.random() < 0.12 * dead:
                continue
            old = np.clip(dead + rng.normal(0, 0.15) + 0.4 * (t < 0.2) * dead, 0, 1)
            w = math.radians(np.interp(t, [0, 1], [72, 38]) + rng.normal(0, 5))
            a = at(t + 0.006 * s)
            d = np.array([s * math.sin(w), math.cos(w)])
            rib = curve(a, a + reach * d, s * 0.05, 7)
            tone = {"dry": old, "tone": rng.uniform(0.35, 0.65)}
            c.line(rib, np.linspace(0.0050, 0.0030, 7), value=0.25, also=tone)
            for k in range(6):
                u = 0.20 + 0.78 * k / 5
                p = np.array([np.interp(u, np.linspace(0, 1, 7), rib[:, q]) for q in (0, 1)])
                for e in (-1, 1):
                    v = math.radians(42 + rng.normal(0, 8))
                    way = np.array([d[0] * math.cos(v) - e * d[1] * math.sin(v), d[1] * math.cos(v) + e * d[0] * math.sin(v)])
                    long = 0.40 * reach * (1 - 0.45 * u) * rng.uniform(0.8, 1.15) + 0.002
                    c.line([p, p + way * long * 0.6, p + way * long + 0.15 * long * d], [0.0046, 0.0046, 0.0028], value=0.0, also=tone)
    c.line(spine, np.linspace(0.0105, 0.0035, 30), value=0.8, also={"dry": dead * 0.8})


def flower(c: Cell, mid, r: float, turned: float, spent: float) -> None:
    """One small head of the yarrow: five short dirty white rays round a disc, or only its brown cup."""
    rng = c.rng
    flat = np.array([1.0, math.cos(turned)])
    for k in range(5):
        if rng.random() < 0.15 + 0.75 * spent:
            continue
        a = 2 * math.pi * (k + rng.uniform(-0.12, 0.12)) / 5
        o = np.array([math.cos(a), math.sin(a)])
        n = np.array([-o[1], o[0]])
        q = [o * 0.30 * r - n * 0.18 * r, o * 0.62 * r - n * 0.40 * r, o * 0.95 * r - n * 0.30 * r, o * 0.90 * r, o * 0.98 * r + n * 0.28 * r, o * 0.62 * r + n * 0.40 * r, o * 0.30 * r + n * 0.18 * r]
        c.blade(mid + np.array(q) * flat, rng.uniform(0.75, 1.0), 0.10 + 0.5 * spent, 1.0)
    t = np.linspace(0, 2 * math.pi, 14)
    disc = (0.40 + 0.10 * spent) * r * (1 + 0.12 * rng.normal(size=14))
    c.blade(mid + np.stack([np.cos(t) * disc, np.sin(t) * disc], 1) * flat, rng.uniform(0.2, 0.55), 1.0, 0.55)
    for k in range(5):
        o = rng.uniform(0, 2 * math.pi)
        p = mid + 0.22 * r * np.array([math.cos(o), math.sin(o)]) * flat
        c.line([p, p + np.array([0.001, 0.05 * r])], 0.10 * r, ("vein",), 0.7)


def heads(c: Cell, top: bool) -> None:
    rng = c.rng
    n = 30 if top else 24
    if not top:                                             # from the side: cups on fine branches that rise to one level
        tips = [np.array([x, 0.70 + 0.10 * math.cos(x * 4) + rng.normal(0, 0.03)]) for x in np.linspace(-0.55, 0.55, n) + rng.normal(0, 0.015, n)]
        joints = [np.array([x, rng.uniform(0.24, 0.40)]) for x in (-0.30, -0.10, 0.10, 0.30)]
        for j in joints:
            c.line(curve((0, 0), j, 0.10 * np.sign(j[0]), 7), 0.020, value=0.4, also={"dry": 0.75})
        for p in tips:
            j = joints[int(np.argmin([abs(p[0] - q[0]) for q in joints]))]
            c.line(curve(j, p - (0, 0.06), 0.06 * np.sign(p[0] - j[0]), 7), 0.012, value=0.4, also={"dry": rng.uniform(0.5, 0.95)})
        for p in [tips[i] for i in rng.permutation(n)]:
            t = np.linspace(-1, 1, 9)
            cup = np.concatenate([np.stack([t * 0.034, 0 * t + 0.02], 1), np.stack([t[::-1] * 0.040 * np.sqrt(1 - 0.75 * t[::-1] ** 2), -0.075 * (1 - t[::-1] ** 4)], 1)])
            c.blade(p + cup, rng.uniform(0.2, 0.6), rng.uniform(0.7, 1.0), 0.35)
            for q in (-0.02, 0.0, 0.02):
                c.line([p + (q, -0.05), p + (q * 1.3, 0.01)], 0.007, ("vein",), 0.6)
            flower(c, p + (0, 0.045), 0.075, 1.15, rng.random() ** 0.5)
        return
    for k in range(6):
        w = 2 * math.pi * k / 6
        c.line([(0, 0.5), (0.36 * math.cos(w), 0.5 + 0.26 * math.sin(w))], 0.014, value=0.3, also={"dry": 0.8, "tone": 0.2})
    spots = []
    while len(spots) < n:
        q = np.array([rng.uniform(-0.55, 0.55), rng.uniform(0.08, 0.92)])
        if (q[0] / 0.56) ** 2 + ((q[1] - 0.5) / 0.42) ** 2 < 1 and all(np.linalg.norm(q - p) > 0.105 for p in spots):
            spots.append(q)
        elif rng.random() < 0.0004:
            break
    for q in spots:
        flower(c, q, rng.uniform(0.062, 0.085), 0.2, rng.random() ** 0.45)


# ---------------------------------------------------------------------------------------------------------------------------- lady's mantle, the dew herb
def mantle(c: Cell, lobes: int, dead: float) -> None:
    """A round pleated leaf, its foot in the cell's middle; every lobe a fold with teeth along its edge."""
    rng = c.rng
    span = math.radians(318)
    pts = []
    c.lobe = []
    for k in range(lobes):
        a0, a1 = -span / 2 + span * k / lobes, -span / 2 + span * (k + 1) / lobes
        big = 0.455 * (1 - 0.10 * abs((k - (lobes - 1) / 2) / lobes)) * rng.uniform(0.96, 1.03)
        teeth = 7
        c.lobe.append(((a0 + a1) / 2, (a1 - a0) / 2, big))
        for j in range(teeth):
            for u, out in (((j + 0.02) / teeth, 0.945), ((j + 0.55) / teeth, 1.0)):
                bay = 1 - 0.20 * abs(2 * u - 1) ** 2.6
                pts.append((a0 + (a1 - a0) * u, big * bay * out * rng.uniform(0.99, 1.01)))
    edge = np.array([(r * math.sin(a), 0.5 + r * math.cos(a)) for a, r in pts] + [(0, 0.5)])
    c.blade(edge, 0.5, dead)
    for a, half, big in c.lobe:
        o = np.array([math.sin(a), math.cos(a)])
        c.line(curve((0, 0.5), np.array([0, 0.5]) + o * big * 0.97, 0.01, 10), np.linspace(0.0085, 0.0022, 10), ("vein",), 0.9)
        for j in range(5):
            u = 0.28 + 0.14 * j
            for e in (-1, 1):
                w = a + e * half * (0.60 + 0.06 * j)
                far = min(big * (u + 0.26), big * 0.93)
                c.line(curve(np.array([0, 0.5]) + o * big * u, np.array([0, 0.5]) + far * np.array([math.sin(w), math.cos(w)]), -e * 0.06, 6), np.linspace(0.0040, 0.0016, 6), ("vein",), 0.6)


# ---------------------------------------------------------------------------------------------------------------------------- mandrake
def broad(c: Cell, dead: float, limp: bool = False) -> None:
    """A long broad leaf, its blade running down its thick pale rib, wrinkled between the veins."""
    rng = c.rng
    s = np.linspace(0, 1, 60)
    w = c.half * 0.95 * np.interp(s, [0, 0.10, 0.25, 0.45, 0.62, 0.80, 0.93, 1.0], [0.10, 0.20, 0.52, 0.86, 0.97, 0.78, 0.38, 0.0]) * (1 - 0.30 * dead)
    rim = [w * (1 + 0.040 * np.sin(s * 34 + rng.uniform(0, 6)) + 0.030 * np.sin(s * 71 + rng.uniform(0, 6)) + (0.10 * dead) * noise(rng, (1, 60), 5)[0]) for _ in (0, 1)]
    mid = 0.02 * c.half * np.sin(s * 5 + rng.uniform(0, 6))
    y = 0.012 + 0.975 * s
    c.blade(np.concatenate([np.stack([mid - rim[0], y], 1), np.stack([mid + rim[1], y], 1)[::-1]]), 0.5, dead)
    n = 11
    for k in range(n):
        t = 0.12 + 0.78 * k / (n - 1)
        for e, r in ((-1, rim[0]), (1, rim[1])):
            u = t + rng.uniform(-0.015, 0.015)
            far = min(u + 0.13 * (1 - 0.4 * u), 0.985)
            a = np.array([np.interp(u, s, mid), np.interp(u, s, y)])
            b = np.array([np.interp(far, s, mid) + e * 0.93 * np.interp(far, s, r), np.interp(far, s, y)])
            q = curve(a, b, -e * 0.10, 10)
            c.line(q, np.linspace(0.0066, 0.0016, 10), ("vein",), 0.65)
            for j in range(3):
                p = q[2 + 2 * j]
                c.line(curve(p, p + np.array([e * rng.uniform(0.01, 0.03), rng.uniform(0.030, 0.055)]) * (1 - 0.6 * u), 0.05, 5), 0.0018, ("vein",), 0.35)
    c.line(np.stack([mid, y], 1), np.interp(s, [0, 0.3, 1], [0.030, 0.016, 0.0025]), ("vein",), 1.0)
    # eaten by slugs, torn where it withered
    for _ in range(3 if dead < 0.5 else 7):
        t, e = rng.uniform(0.3, 0.9), rng.choice([-1, 1])
        q = np.array([np.interp(t, s, mid) + e * np.interp(t, s, w) * rng.uniform(0.35, 1.0 if dead < 0.5 else 1.1), np.interp(t, s, y)])
        a = np.linspace(0, 2 * math.pi, 15)
        r = rng.uniform(0.006, 0.014) * (1 + 0.35 * rng.normal(size=15)) * (1.6 if dead > 0.5 else 1)
        hole = c.px(q + np.stack([np.cos(a) * r * 0.8, np.sin(a) * r * 1.3], 1))
        c.pen["shape"].polygon(hole, fill=0)


# ---------------------------------------------------------------------------------------------------------------------------- colour
LEAF = {"hemlock": ("#2f3a22", "#4d5a35", "#6e6a44", "#4a3c28", "#8b8562"), "yarrow": ("#353c28", "#545c3e", "#665f42", "#43372a", "#77735a"), "mantle": ("#36402a", "#5a6442", "#77704a", "#54402c", "#8c8a64"),
        "mandrake": ("#29331f", "#46502f", "#605836", "#3a2e20", "#85825c"), "fruit": ("#665842", "#a08e6b", "#78684c", "#4a3e2e", "#b8a67e"), "heads": ("#5a5040", "#8f8976", "#6a5d47", "#33291f", "#4c4032")}


def finish(c: Cell, kind: str, crinkle: float = 0.0) -> tuple:
    """(colour, alpha, height in pixels) at the sheet's own size."""
    low, high, yellow, brown, vein = (rgb(h) for h in LEAF[kind])
    rng = c.rng
    shape, tone, v, dry, over = (c.get(k) for k in ("shape", "tone", "vein", "dry", "over"))
    big, mid, fine = noise(rng, shape.shape, 90 * FINE / 3), noise(rng, shape.shape, 26 * FINE / 3), noise(rng, shape.shape, 5 * FINE / 3)
    soft = gaussian_filter(v, 2.2 * FINE)
    k = np.clip(0.5 + 0.9 * (tone - 0.5) + 0.13 * big + 0.12 * mid + 0.08 * fine, 0, 1)[..., None]
    col = low + (high - low) * k
    d = np.clip(dry + 0.16 * big * (dry > 0.02) + 0.10 * mid * (dry > 0.02), 0, 1)
    rim = distance_transform_edt(shape > 0.5)
    d = np.clip(d + (0.55 * sm(9 * FINE, 0, rim) * sm(-0.1, 1.2, big) if kind in ("mantle", "mandrake") else 0), 0, 1)
    col += (yellow * (0.7 + 0.6 * k) - col) * sm(0.10, 0.50, d)[..., None]
    col += (brown * (0.7 + 0.7 * k) - col) * sm(0.45, 0.90, d)[..., None]
    if kind == "heads":
        col += (rgb("#8f8a7a") * (0.72 + 0.35 * k) - col) * ((over > 0.9) * (1 - 0.8 * sm(0.2, 0.7, dry)))[..., None]
    col += (vein * (0.55 + 0.6 * k) - col) * (0.62 * v * (1 - 0.5 * sm(0.5, 1.0, d)))[..., None]
    if kind in ("mantle", "mandrake"):                                              # spots of rust and rot
        spot = sm(1.55, 1.95, noise(rng, shape.shape, 15 * FINE / 3)) * sm(0.0, 1.0, big + 0.4)
        col += (rgb("#33261a") - col) * (0.70 * spot)[..., None]
    col *= (1 - 0.30 * (soft - v).clip(0, 1))[..., None]
    H = 1.3 * v + 0.12 * fine - 0.8 * soft
    if crinkle:
        away = distance_transform_edt(v < 0.18)
        H = H + crinkle * np.tanh(away / (7.0 * FINE)) * (1 + 0.5 * mid) + crinkle * 0.35 * mid
    if hasattr(c, "lobe"):                                                          # the folds of the mantle
        yy, xx = np.mgrid[:c.h, :c.w]
        x, y = (xx - c.w / 2) / c.h, 0.5 - yy / c.h
        a, r = np.arctan2(x, y), np.hypot(x, y)
        fold = np.min([np.abs((a - q + np.pi) % (2 * np.pi) - np.pi) / h for q, h, _ in c.lobe], 0)
        H = H + 26 * np.clip(fold, 0, 1) * sm(0.02, 0.35, r)
        col *= (0.80 + 0.34 * (1 - np.clip(fold, 0, 1)))[..., None]
    if kind in ("fruit", "heads"):
        H = H + 2.2 * np.sqrt(np.clip(rim / (5 * FINE), 0, 1)) + 1.5 * tone
    less = lambda q: np.asarray(q.reshape(c.h // FINE, FINE, c.w // FINE, FINE, -1).mean((1, 3)))          # noqa: E731
    a = less(shape)[..., 0]
    keep = shape[..., None]
    col = less(col.astype(np.float32) * keep) / np.maximum(less(keep), 1e-4)
    return col, a, less(H.astype(np.float32))[..., 0] / FINE * 1.0


def strip(name: str, seed: int) -> tuple:
    """A stem unrolled: its length runs along the sheet and meets itself, its round goes from the upper edge to the lower and meets itself too."""
    y0, y1 = STRIP[name]
    h, w = y1 - y0, SIDE
    rng = np.random.default_rng(seed)
    v = (np.arange(h) + 0.5)[:, None] / h
    ring = lambda size, stretch: 0.5 * (noise(rng, (h, w), size, True) if stretch == 1 else noise(rng, (h, int(w / stretch)), size, True)[:, np.minimum((np.arange(w) / stretch).astype(int), int(w / stretch) - 1)])          # noqa: E731
    seamless = lambda n: n * (1 - sm(0.85, 1.0, v)) + n[::-1] * 0 + n[:1] * sm(0.85, 1.0, v)          # noqa: E731
    big, mid = seamless(noise(rng, (h, w), 60, True)), seamless(noise(rng, (h, w), 14, True))
    fine = noise(rng, (h, w), 3, True)
    long = np.repeat(noise(rng, (h, w // 16), 3.0, True), 16, 1)[:, :w]
    long = gaussian_filter(long, (0.6, 9), mode="wrap")
    ribs = {"hemlock_stem": 9, "dry_stem": 7, "yarrow_stem": 8, "petiole": 3}[name]
    rib = 0.5 + 0.5 * np.cos(2 * np.pi * ribs * v + 0.6 * big)
    k = np.clip(0.5 + 0.13 * mid + 0.14 * long + 0.08 * fine + 0.18 * (rib - 0.5), 0, 1)[..., None]
    if name == "hemlock_stem":
        col = rgb("#55553a") + (rgb("#8b8763") - rgb("#55553a")) * k
        col += (rgb("#7f7050") - col) * (0.6 * sm(0.2, 1.4, big))[..., None]                          # drying out
        blot = noise(rng, (h, w), 11, True) + 0.55 * noise(rng, (h, w), 30, True)
        blot = seamless(blot)
        m = sm(0.35, 0.75, blot)
        col += (rgb("#3a2230") * (0.75 + 0.6 * k) - col) * (0.90 * m)[..., None]
        speck = sm(1.25, 1.6, seamless(noise(rng, (h, w), 4.5, True)))
        col += (rgb("#452a36") - col) * (0.75 * speck)[..., None]
        col += (rgb("#a49f86") - col) * (0.18 * rib * (1 - m) * sm(-0.5, 1, mid))[..., None]              # bloom
    else:
        a, b = {"dry_stem": ("#5a4c3a", "#a08c6a"), "yarrow_stem": ("#4a4434", "#7c7459"), "petiole": ("#4f4a34", "#7e7a56")}[name]
        col = rgb(a) + (rgb(b) - rgb(a)) * k
        if name == "petiole":
            col += (rgb("#54352c") - col) * (0.55 * sm(0.2, 1.2, big))[..., None]
        else:
            col += (rgb("#2c231b") - col) * (0.6 * sm(0.7, 1.5, big + 0.5 * mid))[..., None]
    if name in ("yarrow_stem", "petiole"):                                                              # fine wool
        hair = sm(0.8, 1.6, np.repeat(noise(rng, (h * 1, w // 2), 2, True), 2, 1)[:, :w])
        col += (rgb("#a09a86") - col) * (0.35 * hair)[..., None]
    H = 1.6 * rib + 0.45 * long + 0.20 * fine
    return col.astype(np.float32), H.astype(np.float32)


def tooth(c: Cell) -> None:
    """A torn shred of a dead leaf."""
    s = np.linspace(0, 1, 26)
    w = 0.5 * c.half * np.sin(np.pi * s ** 0.8) * (1 + 0.25 * noise(c.rng, (1, 26), 4)[0])
    c.blade(np.concatenate([np.stack([-w, 0.02 + 0.96 * s], 1), np.stack([w * 1.4, 0.02 + 0.96 * s], 1)[::-1]]), 0.4, 0.9)
    c.line(np.stack([0 * s, 0.02 + 0.96 * s], 1), 0.012, ("vein",), 0.8)


def sheet() -> tuple:
    A, a, H = np.zeros((SIDE, SIDE, 3), np.float32), np.zeros((SIDE, SIDE), np.float32), np.zeros((SIDE, SIDE), np.float32)
    A[:] = rgb("#3f3a28")
    todo = [("frond_a", 1, "hemlock", lambda c: frond(c, 0.10), 0), ("frond_dry", 2, "hemlock", lambda c: frond(c, 0.80), 0), ("mandrake_a", 3, "mandrake", lambda c: broad(c, 0.02), 9), ("mandrake_b", 4, "mandrake", lambda c: broad(c, 0.16), 10),
            ("mandrake_dry", 5, "mandrake", lambda c: broad(c, 0.95), 14), ("mandrake_limp", 6, "mandrake", lambda c: broad(c, 0.62), 12), ("mantle_a", 7, "mantle", lambda c: mantle(c, 9, 0.02), 1.5),
            ("mantle_b", 8, "mantle", lambda c: mantle(c, 9, 0.22), 1.5), ("mantle_dry", 9, "mantle", lambda c: mantle(c, 7, 0.80), 3), ("yarrow_a", 10, "yarrow", lambda c: feather(c, 0.12), 0),
            ("yarrow_b", 11, "yarrow", lambda c: feather(c, 0.45), 0), ("yarrow_dry", 12, "yarrow", lambda c: feather(c, 0.90), 0), ("umbel_a", 13, "fruit", lambda c: umbellet(c, 0.05), 0),
            ("umbel_b", 14, "fruit", lambda c: umbellet(c, 0.20), 0), ("umbel_c", 15, "fruit", lambda c: umbellet(c, 0.35), 0), ("umbel_bare", 16, "fruit", lambda c: umbellet(c, 0.80), 0),
            ("heads_a", 17, "heads", lambda c: heads(c, False), 0), ("heads_b", 18, "heads", lambda c: heads(c, False), 0), ("heads_top", 19, "heads", lambda c: heads(c, True), 0),
            ("froth", 20, "yarrow", lambda c: froth(c), 0), ("tooth", 21, "mandrake", tooth, 6)]
    for name, seed, kind, draw, crinkle in todo:
        c = Cell(name, 4000 + seed)
        draw(c)
        col, al, h = finish(c, kind, crinkle)
        x0, y0, x1, y1 = PLACE[name]
        A[y0:y1, x0:x1], a[y0:y1, x0:x1], H[y0:y1, x0:x1] = col, al, h
    for i, name in enumerate(STRIP):
        y0, y1 = STRIP[name]
        A[y0:y1], H[y0:y1] = strip(name, 4100 + i)
        a[y0:y1] = 1
    # colour runs out past every edge, or the smaller pictures of far leaves get a dark rim
    _, (iy, ix) = distance_transform_edt(a < 0.35, return_indices=True)
    A = np.where((a < 0.35)[..., None], A[iy, ix], A)
    H = gaussian_filter(np.where(a < 0.35, H[iy, ix], H), 0.6)
    return A, a, H


def froth(c: Cell) -> None:
    """The dew herb's spent flowers: a loose froth of tiny green-brown stars on threads."""
    rng = c.rng
    for k in range(9):
        j = np.array([rng.uniform(-0.55, 0.55), rng.uniform(0.35, 0.60)])
        c.line(curve((0, 0), j, rng.normal(0, 0.1), 8), 0.013, value=0.4, also={"dry": 0.5})
        for _ in range(15):
            p = j + rng.normal(0, [0.13, 0.14])
            p = np.clip(p, [-0.86, 0.05], [0.86, 0.93])
            c.line(curve(j, p, rng.normal(0, 0.12), 5), 0.007, value=0.3, also={"dry": 0.6})
            star = []
            r = rng.uniform(0.026, 0.040)
            o = rng.uniform(0, 6)
            for q in range(8):
                star.append(p + (r if q % 2 == 0 else 0.42 * r) * np.array([math.cos(o + q * math.pi / 4), math.sin(o + q * math.pi / 4)]))
            c.blade(star, rng.uniform(0.5, 0.95), rng.uniform(0.15, 0.7))


def write(look: str = "") -> None:
    A, a, H = sheet()
    gx, gy = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) / 2, (np.roll(H, -1, 0) - np.roll(H, 1, 0)) / 2
    n = np.stack([-gx * 0.55, gy * 0.55, np.ones_like(H)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    OUT.mkdir(parents=True, exist_ok=True)
    al = np.clip(a, 0, 1)
    Image.fromarray((np.concatenate([A.clip(0, 1), al[..., None]], -1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / "albedo.webp", quality=95, method=4, exact=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)).save(OUT / "normal.webp", quality=95, method=4)
    if look:
        bg = np.full_like(A, 0.62)
        pic = bg + (A - bg) * al[..., None]
        Image.fromarray((pic.clip(0, 1) * 255).astype(np.uint8)).save(look, quality=92)
    print("herbs sheet", A.shape, "covered", round(float(a.mean()), 3))


if __name__ == "__main__":
    write(sys.argv[1] if len(sys.argv) > 1 else "")
