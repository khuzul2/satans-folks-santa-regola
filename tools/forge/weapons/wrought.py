"""The player's weapons as a village smith and a peasant made them. Metres in each weapon's own frame: y along it, the fist's grip at the origin, the cutting
edge towards -x (knife) or +x (axe). Lengths, grips and tips stay where the fight and the hands know them (content/weapons, fp_arms_carried.json)."""
import sys
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "lantern"))
from shape import TAU, Pieces, flat, rough, sweep  # noqa: E402
from noise3 import fbm, value  # noqa: E402


def curve(*knots):
    """A smooth way through (y, value) pairs that never overshoots."""
    k = np.array(knots, float)
    f = PchipInterpolator(k[:, 0], k[:, 1])
    return lambda y: f(np.clip(y, k[0, 0], k[-1, 0]))


def oval(rx: float, rz: float, n: int = 24, square: float = 2.0) -> np.ndarray:
    """A ring; `square` above 2 swells it towards a box with round corners."""
    a = np.arange(n) / n * TAU
    c, s = np.cos(a), np.sin(a)
    return np.stack([rx * np.sign(c) * abs(c) ** (2 / square), rz * np.sign(s) * abs(s) ** (2 / square)], 1)


def loft(out: Pieces, ys, ring, kind: str, mid=None, caps=(True, True), after=None) -> None:
    """Rings of (x, z) stacked along y. `ring`(y): the places of one; `mid`(y): where its middle lies; `after`: moves all places."""
    rows = []
    for y in ys:
        r = np.asarray(ring(y), float)
        c = np.zeros(2) if mid is None else np.asarray(mid(y), float)
        rows.append(np.stack([r[:, 0] + c[0], np.full(len(r), y), r[:, 1] + c[1]], 1))
    p = np.stack(rows)
    if after is not None:
        p = after(p)
    p = np.concatenate([p, p[:, :1]], 1)
    for end, on in zip((0, -1), caps):
        if on:
            m = p[end].mean(0)
            more = [m + (p[end] - m) * k for k in (0.88, 0.50, 0.04)]
            p = np.concatenate([more[::-1], p]) if end == 0 else np.concatenate([p, more])
    out.add(p, kind, True)


def pin(out: Pieces, at, axis, r: float, kind: str, seed: int, high: float = 0.5, sides: int = 12, square: float = 2.0) -> None:
    """A rivet or nail head beaten over its hole."""
    z = np.asarray(axis, float) / np.linalg.norm(axis)
    x = np.cross(z, (0.31, 0.9, 0.23))
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    ring = np.concatenate([oval(1, 1, sides, square), oval(1, 1, sides, square)[:1]])
    rng = np.random.default_rng(seed)
    ring *= (1 + 0.07 * np.sin(TAU * np.arange(sides + 1) / sides * 2 + rng.uniform(0, TAU)))[:, None]
    h, tilt = high * r * rng.uniform(0.85, 1.15), rng.uniform(-0.12, 0.12, 2)
    rows = []
    for q, k in ((1.0, -0.15), (1.02, 0.18), (0.93, 0.58), (0.62, 0.90), (0.05, 1.0)):
        flatw = ring[:, :1] * x + ring[:, 1:] * y
        rows.append(np.asarray(at) + q * r * flatw + z * (k * h + q * r * (ring @ tilt))[:, None])
    out.add(np.stack(rows), kind, True)


def spike(out: Pieces, at, axis, prof: list, kind: str, seed: int, n: int = 8, square: float = 5.0) -> None:
    """A square-forged nail. `prof`: (half width, way along it)."""
    z = np.asarray(axis, float) / np.linalg.norm(axis)
    x = np.cross(z, (0.31, 0.9, 0.23))
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    rng = np.random.default_rng(seed)
    a = rng.uniform(0, TAU)
    x, y = x * np.cos(a) + y * np.sin(a), y * np.cos(a) - x * np.sin(a)
    lean = rng.uniform(-1, 1, 2) * 0.10
    ring = oval(1, 1, n * 2, square)
    ring = np.concatenate([ring, ring[:1]])
    top = max(h for _, h in prof)
    rows = [np.asarray(at) + r * (ring[:, :1] * x + ring[:, 1:] * y) + z * h + (lean[0] * x + lean[1] * y) * max(h, 0) ** 2 / top for r, h in prof]
    out.add(np.stack(rows), kind, True)


def wound(r: float, ridge: float, step: float, lead: float = 1.0, seed: int = 1, squash=(1.0, 0.9), n: int = 32):
    """A leather strap wound up a grip: every turn lies on the one below it. The ring at height y; `turn_of` in finish.py draws the same line."""
    a = np.arange(n) / n * TAU

    def ring(y: float, ends=(None, None)) -> np.ndarray:
        s = (y / step - lead * a / TAU) % 1.0
        up = ridge * (np.minimum(s / 0.80, 1.0) ** 0.8) * np.clip((1.0 - s) / 0.10, 0, 1)
        q = r - 0.35 * ridge + up
        return np.stack([q * np.cos(a) * squash[0], q * np.sin(a) * squash[1]], 1)
    return ring


# ----------------------------------------------------------------------------------------------- the knife every household has

KNIFE_TIP = 0.265
KNIFE_SPINE = curve((0.036, 0.0165), (0.060, 0.0190), (0.12, 0.0195), (0.18, 0.0178), (0.215, 0.0132), (0.243, 0.0062), (0.258, 0.0010), (KNIFE_TIP, -0.0035))
KNIFE_EDGE = curve((0.036, -0.0165), (0.047, -0.0225), (0.060, -0.0252), (0.09, -0.0245), (0.13, -0.0238), (0.17, -0.0246), (0.205, -0.0232), (0.235, -0.0178), (0.255, -0.0098), (KNIFE_TIP, -0.0035))


def nicked(seed: int, lo: float, hi: float, many: int, deep=(0.0005, 0.0015), wide=(0.0006, 0.0016)) -> tuple:
    """Notches a used edge has: (where the edge steps back by how much, heights that need rows of their own)."""
    rng = np.random.default_rng(seed)
    at, d, w = rng.uniform(lo, hi, many), rng.uniform(*deep, many) * rng.uniform(0.4, 1, many), rng.uniform(*wide, many)
    back = lambda y: float((d * np.exp(-((y - at) / w) ** 2)).max())            # noqa: E731
    return back, np.concatenate([at + k * w for k in (-1.7, -0.8, 0, 0.8, 1.7)])


def knife() -> Pieces:
    o = Pieces()
    back, own = nicked(3, 0.075, 0.235, 9)
    ys = np.unique(np.round(np.concatenate([np.linspace(0.0365, 0.235, 44), 0.235 + 0.0296 * np.linspace(0, 1, 16) ** 0.75, own]), 5))
    thick = curve((0.036, 0.0024), (0.10, 0.0021), (0.18, 0.0016), (0.23, 0.0010), (KNIFE_TIP, 0.0003))

    def ring(y: float) -> np.ndarray:
        xe, xs, t = KNIFE_EDGE(y) + back(y), KNIFE_SPINE(y), thick(y)
        w = max(xs - xe, 1e-4)
        b = min(0.0048, 0.30 * w)                                      # the ground bevel
        half = [(xe, 0.00006), (xe + 0.08 * b, 0.00020), (xe + 0.92 * b, 0.40 * t), (xe + 1.08 * b, 0.45 * t), (xe + b + 0.22 * (w - b), 0.66 * t), (xe + b + 0.45 * (w - b), 0.84 * t), (xe + b + 0.70 * (w - b), 0.96 * t),
                (xs - 0.10 * w, t), (xs - 0.035 * w, 0.97 * t), (xs - 0.010 * w, 0.80 * t), (xs, 0.45 * t)]
        return np.array(half + [(x, -z) for x, z in reversed(half)])

    def bent(p):
        q = p.reshape(-1, 3).astype(np.float32)
        p = p.copy()
        p[..., 2] += 0.0009 * np.sin(17 * p[..., 1] + 0.7) * np.clip((p[..., 1] - 0.05) / 0.1, 0, 1) + 0.0005 * (fbm(q * np.array([1, 1, 0], np.float32), 60, 2, 4).reshape(p.shape[:-1]) - 0.5)
        return p
    loft(o, ys, ring, "blade", after=bent)
    # the bolster: a collar forged over the root of the blade
    rx, rz = curve((0.0225, 0.0138), (0.0240, 0.0152), (0.0300, 0.0160), (0.0360, 0.0164), (0.0395, 0.0158), (0.0410, 0.0140)), curve((0.0225, 0.0122), (0.0240, 0.0134), (0.0300, 0.0128), (0.0360, 0.0090), (0.0395, 0.0060), (0.0410, 0.0040))
    loft(o, [0.0225, 0.0232, 0.0245, 0.0275, 0.0310, 0.0345, 0.0375, 0.0395, 0.0405, 0.0410], lambda y: oval(rx(y), rz(y), 24, 2.5), "iron", after=lambda p: rough(p, 0.0004, 90, 8))
    # two slabs of pear wood on the full tang, swelling into a beak at the end
    hx, hz = curve((-0.0735, 0.0085), (-0.0700, 0.0128), (-0.0600, 0.0138), (-0.0450, 0.0134), (-0.0200, 0.0136), (0.0, 0.0135), (0.0180, 0.0131), (0.0232, 0.0129)), curve((-0.0735, 0.0070), (-0.0700, 0.0112), (-0.0600, 0.0126), (-0.0450, 0.0136), (-0.0200, 0.0144), (0.0, 0.0144), (0.0180, 0.0134), (0.0232, 0.0122))
    beak = curve((-0.0735, -0.0055), (-0.0650, -0.0035), (-0.0500, -0.0008), (-0.0300, 0.0), (0.03, 0.0))
    loft(o, [-0.0735, -0.0728, -0.0715, -0.0700, -0.0675] + list(np.linspace(-0.0640, 0.0232, 18)), lambda y: oval(hx(y), hz(y), 28, 2.35), "slabs", mid=lambda y: (beak(y), 0.0), after=lambda p: rough(p, 0.00035, 70, 9))
    for i, y in enumerate((-0.050, -0.018, 0.012)):
        for s in (-1, 1):
            pin(o, (beak(y) + 0.0006 * (i - 1), y, s * (hz(y) - 0.0002)), (0, 0, s), 0.0031, "iron", 20 + 2 * i + s, high=0.30)
    return o


# ----------------------------------------------------------------------------------------------- the throwing knife

def throwing_knife() -> Pieces:
    o = Pieces()
    wide = curve((0.058, 0.0085), (0.066, 0.0100), (0.082, 0.0140), (0.110, 0.0152), (0.150, 0.0132), (0.185, 0.0086), (0.205, 0.0044), (0.2185, 0.0002))
    thick = curve((0.058, 0.0030), (0.110, 0.0026), (0.180, 0.0019), (0.2185, 0.0003))
    bl, ol = nicked(11, 0.09, 0.19, 5, (0.0004, 0.0009))
    br, or_ = nicked(12, 0.09, 0.19, 4, (0.0004, 0.0009))
    ys = np.unique(np.round(np.concatenate([np.linspace(0.058, 0.195, 30), 0.195 + 0.0233 * np.linspace(0, 1, 12) ** 0.8, ol, or_]), 5))

    def ring(y: float) -> np.ndarray:
        w, t = wide(y), thick(y)
        e = min(0.0022, 0.3 * w)
        q = lambda s, b: [(s * (w - b), 0.00006), (s * (w - b - 0.9 * e), 0.34 * t), (s * (w - b - 1.1 * e), 0.38 * t), (s * 0.45 * w, 0.70 * t), (s * 0.10 * w, 0.985 * t)]     # noqa: E731
        up = q(1, br(y)) + [(0, t)] + q(-1, bl(y))[::-1]
        return np.array(up + [(x, -z) for x, z in reversed(up)])
    loft(o, ys, ring, "blade", after=lambda p: p + np.stack([0 * p[..., 0], 0 * p[..., 0], 0.0006 * np.sin(25 * p[..., 1])], -1))
    # a short bar of a guard, its ends hammered down over the hand's side
    x = np.linspace(-0.0285, 0.0285, 17)
    way = np.stack([x, 0.0635 + 0.0016 * (x / 0.0285) ** 2 * np.sign(0.2 - x), 0 * x], 1)
    sweep(o, rough(way, 0.0004, 80, 5), lambda s: oval(0.0061 - 0.0016 * abs(2 * s - 1), 0.0054 - 0.0010 * abs(2 * s - 1) + 0.0012 * (abs(2 * s - 1) > 0.85), 16, 3.2)[:, ::-1], "iron", hint=(0, 1, 0))
    strap = wound(0.0106, 0.0011, 0.0105, seed=2, squash=(1.0, 0.92), n=28)
    ends = curve((-0.0310, 0.80), (-0.0285, 0.97), (-0.026, 1.0), (0.053, 1.0), (0.0565, 0.96), (0.0590, 0.80))
    loft(o, np.arange(-0.0310, 0.0592, 0.00175), lambda y: strap(y) * ends(y), "leather")
    knob = curve((-0.0610, 0.0052), (-0.0600, 0.0075), (-0.0560, 0.0104), (-0.0500, 0.0119), (-0.0430, 0.0121), (-0.0360, 0.0104), (-0.0310, 0.0086), (-0.0290, 0.0082))
    loft(o, [-0.0610, -0.0606, -0.0600, -0.0585, -0.0560, -0.0530, -0.0500, -0.0465, -0.0430, -0.0395, -0.0360, -0.0335, -0.0310, -0.0290], lambda y: oval(knob(y), knob(y) * 0.95, 24, 2.3), "iron", after=lambda p: rough(p, 0.0005, 110, 6))
    pin(o, (0, -0.0608, 0), (0, -1, 0), 0.0034, "iron", 7, high=0.45)
    return o


# ----------------------------------------------------------------------------------------------- the hand axe

HAFT_MID = curve((-0.204, -0.0208), (-0.185, -0.016), (-0.165, -0.012), (-0.140, -0.008), (-0.08, -0.002), (0.0, 0.004), (0.10, 0.010), (0.20, 0.013), (0.27, 0.014), (0.320, 0.0146))
AXE_EDGE_X, AXE_STRAP = 0.181, (-0.1480, 0.0130)


def handaxe() -> Pieces:
    o = Pieces()
    rx = curve((-0.2040, 0.0120), (-0.2005, 0.0158), (-0.190, 0.0212), (-0.180, 0.0221), (-0.165, 0.0185), (-0.140, 0.0150), (-0.08, 0.0140), (0.0, 0.0145), (0.10, 0.0150), (0.20, 0.0158), (0.26, 0.0160), (0.320, 0.0157))
    rz = curve((-0.2040, 0.0105), (-0.2005, 0.0138), (-0.190, 0.0166), (-0.180, 0.0168), (-0.165, 0.0150), (-0.140, 0.0130), (-0.08, 0.0118), (0.0, 0.0122), (0.10, 0.0125), (0.20, 0.0130), (0.26, 0.0132), (0.320, 0.0128))
    # the ash haft shows its facets: it was drawn with a knife, not turned
    facet = lambda y: oval(rx(y), rz(y), 28, 2.0) * (1 + 0.013 * np.cos(np.arange(28) / 28 * TAU * 7 + 2.1 * np.sin(9 * y)))[:, None]      # noqa: E731
    loft(o, [-0.2040, -0.2032, -0.2018, -0.1995, -0.1960] + list(np.linspace(-0.191, 0.3185, 44)) + [0.3198, 0.3205], facet, "ash", mid=lambda y: (HAFT_MID(y), 0.0), after=lambda p: rough(p, 0.0005, 45, 31))
    strap, (lo, hi) = wound(0.01585, 0.0012, 0.0120, squash=(1.0, 0.88), n=30), AXE_STRAP
    ends = curve((lo, 0.90), (lo + 0.003, 0.98), (lo + 0.006, 1.0), (hi - 0.006, 1.0), (hi - 0.003, 0.985), (hi, 0.90))
    loft(o, np.arange(lo, hi + 0.0005, 0.0020), lambda y: strap(y) * ends(y), "leather", mid=lambda y: (HAFT_MID(y), 0.0))
    # the head, one piece of iron folded round the haft with a steel edge laid in: rings of (y, z) stacked along x
    top = curve((-0.0275, 0.2925), (-0.0245, 0.2950), (-0.012, 0.2975), (0.000, 0.3090), (0.012, 0.3175), (0.026, 0.3165), (0.045, 0.3110), (0.075, 0.3080), (0.110, 0.3085), (0.145, 0.3115), (0.170, 0.3155), (0.181, 0.3170))
    low = curve((-0.0275, 0.2555), (-0.0245, 0.2530), (-0.012, 0.2505), (0.000, 0.2400), (0.012, 0.2315), (0.026, 0.2320), (0.045, 0.2350), (0.065, 0.2265), (0.090, 0.2010), (0.115, 0.1730), (0.145, 0.1465), (0.170, 0.1275), (0.181, 0.1205))
    thick = curve((-0.0275, 0.0100), (-0.0245, 0.0128), (-0.012, 0.0140), (0.000, 0.0178), (0.0135, 0.0196), (0.028, 0.0178), (0.045, 0.0128), (0.070, 0.0090), (0.105, 0.0065), (0.145, 0.0044), (0.1665, 0.0033), (0.1705, 0.0026), (0.1795, 0.0003), (0.181, 0.00005))
    back, own = nicked(33, 0.140, 0.300, 7, (0.0006, 0.0020), (0.0010, 0.0024))
    n = 25
    s = np.sin(np.linspace(-1, 1, n) * np.pi / 2 * 0.985) / np.sin(np.pi / 2 * 0.985)                           # places down one cheek, close at its rims
    s = np.sort(np.concatenate([s, np.linspace(-0.9, 0.9, 24)]))
    rows = []
    for x in np.unique(np.r_[-0.0275, -0.0268, -0.0255, np.linspace(-0.0235, 0.165, 40), 0.1665, 0.1685, 0.1705, 0.1735, 0.1765, 0.1795, 0.1810]):
        ym, h, t = (top(x) + low(x)) / 2, (top(x) - low(x)) / 2, thick(x)
        edge = np.clip((x - 0.05) / 0.131, 0, 1) ** 2                                                               # the edge is a bow, the eye is not
        r = min(0.0035, 0.8 * t) / h                                                                                # rims rounded by the hammer
        full = np.clip((1 - abs(s)) / max(r, 1e-6), 0, 1)
        side = t * np.sqrt(1 - (1 - full) ** 2 * 0.985) * (1 - 0.06 * s ** 2)
        out_x = x - edge * (0.0105 * abs(s) ** 2.4)
        nick = np.array([back(ym + h * q) for q in s]) * np.clip((x - 0.172) / 0.009, 0, 1)
        front = np.stack([out_x - nick, ym + h * s, side], 1)
        rows.append(np.concatenate([front, (front * (1, 1, -1))[::-1], front[:1]]))
    p = np.stack(rows)
    m = p[0].mean(0)
    p = np.concatenate([[m + (p[0] - m) * k for k in (0.03, 0.5, 0.9)], p])
    q = p.reshape(-1, 3).astype(np.float32)
    dent = (fbm(q, 48, 2, 34).reshape(p.shape[:2]) - 0.5) * 0.0016 * np.clip((0.165 - p[..., 0]) / 0.03, 0, 1)
    p[..., 2] += dent * np.sign(p[..., 2])
    o.add(p, "blade", True)
    # a wedge of iron driven into the end of the haft
    loft(o, [0.3190, 0.3208, 0.3216, 0.3220], lambda y: oval(0.0125, 0.0017 if y < 0.3214 else 0.0012, 16, 5), "iron", mid=lambda y: (0.0150, 0.0006))
    return o


# ----------------------------------------------------------------------------------------------- the club

CLUB_STRAP = (-0.1450, 0.0150)
CLUB_NAILS = (0.255, 0.30, 0.335, 0.37, 0.405, 0.435, 0.465, 0.495, 0.525, 0.318, 0.455, 0.35)
CLUB_STUBS = ((0.155, 1.0), (0.385, 3.9), (0.23, 5.2))


def club_mid(y: float) -> np.ndarray:
    """The branch is crooked above the grip; the grip itself is straight."""
    t = np.clip((y - 0.02) / 0.10, 0, 1)
    t = t * t * (3 - 2 * t)
    bent = lambda q: np.array([0.006 * np.sin(q * 7.0) + 0.004 * np.sin(q * 17.0 + 1.0), 0.005 * np.cos(q * 6.0 + 0.5)])      # noqa: E731
    return bent(-0.06) * (1 - t) + bent(y) * t


CLUB_R = curve((-0.2150, 0.0170), (-0.2120, 0.0235), (-0.2000, 0.0300), (-0.1700, 0.0300), (-0.1460, 0.0156), (-0.12, 0.0150), (-0.05, 0.0150), (0.012, 0.0155), (0.04, 0.0205), (0.12, 0.0290), (0.20, 0.0300), (0.27, 0.0345), (0.34, 0.0405), (0.41, 0.0470),
               (0.47, 0.0510), (0.525, 0.0500), (0.553, 0.0440), (0.568, 0.0330), (0.5765, 0.0170), (0.5780, 0.0060))


def club_ring(y: float, a: np.ndarray) -> np.ndarray:
    loose = np.clip((abs(y + 0.066) - 0.08) / 0.03, 0, 1)                      # the grip is whittled round
    bump = 1 + loose * (0.085 * np.sin(2 * a + 1.3 + 7 * y) + 0.045 * np.sin(3 * a + 4.0 - 11 * y) + 0.02 * np.sin(5 * a + 23 * y))
    knots = sum(v * np.exp(-((y - ky) / 0.026) ** 2) * np.maximum(0, np.cos(a - ky * 40.0)) ** 2 for ky, v in ((0.12, 0.009), (0.27, 0.011), (0.41, 0.013), (0.34, -0.006)))
    return CLUB_R(y) * bump + knots


def club() -> Pieces:
    o = Pieces()
    a = np.arange(48) / 48 * TAU
    ring = lambda y: club_ring(y, a)[:, None] * np.stack([np.cos(a), np.sin(a)], 1)       # noqa: E731

    def gnarl(p):
        q = p.reshape(-1, 3).astype(np.float32)
        loose = np.clip((abs(p[..., 1] + 0.066) - 0.08) / 0.03, 0, 1)
        n = (fbm(q * np.array([1, 0.4, 1], np.float32), 52, 3, 41).reshape(p.shape[:2]) - 0.5) * 0.0062 * loose
        c = np.stack([np.append(club_mid(y), y) for y in p[:, 0, 1]])[:, None, [0, 2, 1]]
        d = (p - c) * (1, 0, 1)
        return p + d / np.maximum(np.linalg.norm(d, axis=-1), 1e-6)[..., None] * n[..., None]
    loft(o, np.unique(np.r_[-0.2150, -0.2143, -0.2130, -0.2105, -0.2060, np.linspace(-0.200, 0.553, 80), 0.560, 0.566, 0.571, 0.5745, 0.5768, 0.5778]), ring, "root", mid=club_mid, after=gnarl)
    strap, (lo, hi) = wound(0.0181, 0.0013, 0.0125, squash=(1.0, 1.0), n=32), CLUB_STRAP
    ends = curve((lo, 0.87), (lo + 0.003, 0.97), (lo + 0.006, 1.0), (hi - 0.006, 1.0), (hi - 0.003, 0.98), (hi, 0.86))
    loft(o, np.arange(lo, hi + 0.0005, 0.0021), lambda y: strap(y) * ends(y), "leather", mid=club_mid)
    # square nails driven through the head from inside a split and out again: no two stand alike
    for i, y in enumerate(CLUB_NAILS):
        w = i * 2.399 + 0.4
        c, r = club_mid(y), CLUB_R(y) * 0.86
        d = np.array([np.cos(w), 0.0, np.sin(w)])
        at = np.array([c[0], y, c[1]]) + d * r
        long_ = (0.86 + 0.14 * np.sin(5.1 * i)) * (0.82 if y > 0.45 else 1.0)            # (blunted at the head: it meets walls first)
        shank = [(q, h * long_) for q, h in ((0.0060, 0.013), (0.0052, 0.024), (0.0041, 0.036), (0.0026, 0.047), (0.0010, 0.0545), (0.0001, 0.0560))]
        spike(o, at, d + (0, 0.10 * np.sin(3.3 * i), 0), [(0.0128, -0.004), (0.0132, 0.0005), (0.0122, 0.0024), (0.0082, 0.0036), (0.0066, 0.0058)] + shank, "iron", 300 + i)
    spike(o, (club_mid(-0.21)[0], -0.2010, club_mid(-0.21)[1]), (0, -1, 0), [(0.0040, 0.0), (0.0092, 0.0095), (0.0098, 0.0120), (0.0090, 0.0148), (0.0060, 0.0166), (0.0004, 0.0174)], "iron", 320)
    for k, (y, w) in enumerate(CLUB_STUBS):                                     # side shoots, hacked off
        c, r = club_mid(y), CLUB_R(y) * 0.78
        d = np.array([np.cos(w), 0.45, np.sin(w)])
        at = np.array([c[0] + r * np.cos(w), y, c[1] + r * np.sin(w)])
        spike(o, at, d, [(0.0185, -0.004), (0.0160, 0.005), (0.0132, 0.012), (0.0118, 0.020), (0.0112, 0.0262), (0.0098, 0.0280), (0.0050, 0.0290), (0.0003, 0.0286)], "stub", 340 + k, 10, 2.2)
    return o


# ----------------------------------------------------------------------------------------------- the arming sword

SWORD_TOP = 0.811
SWORD_W = curve((0.108, 0.0265), (0.150, 0.0262), (0.35, 0.0248), (0.52, 0.0225), (0.60, 0.0205), (0.64, 0.0185), (0.72, 0.0125), (0.775, 0.0075), (0.800, 0.0034), (SWORD_TOP, 0.0001))
SWORD_STRAP = (-0.0880, 0.0815)


def sword_fuller(y):
    """Half the width of the groove, and its depth."""
    on = np.clip((y - 0.128) / 0.02, 0, 1) * np.clip((0.615 - y) / 0.05, 0, 1)
    return 0.0062 * SWORD_W(y) / 0.0262 * (0.35 + 0.65 * on), 0.0014 * on * (3 - 2 * on) * on


def arming_sword() -> Pieces:
    o = Pieces()
    thick = curve((0.108, 0.0046), (0.150, 0.0044), (0.35, 0.0038), (0.52, 0.0033), (0.64, 0.0029), (0.72, 0.0025), (0.775, 0.0019), (0.80, 0.0011), (SWORD_TOP, 0.0001))
    bl, ol = nicked(51, 0.22, 0.76, 9, (0.0004, 0.0014), (0.0007, 0.0018))
    br, or_ = nicked(52, 0.22, 0.76, 7, (0.0004, 0.0014), (0.0007, 0.0018))
    ys = np.unique(np.round(np.concatenate([np.linspace(0.108, 0.755, 64), 0.755 + 0.056 * np.linspace(0, 1, 14) ** 0.8, ol, or_]), 5))

    def ring(y: float) -> np.ndarray:
        w, t = SWORD_W(y), thick(y)
        g, deep = sword_fuller(y)
        e = min(0.0034, 0.3 * w)

        def half(s: float, b: float) -> list:
            r = w - b
            return [(s * r, 0.00006), (s * (r - 0.92 * e), 0.40 * t), (s * (r - 1.08 * e), 0.44 * t), (s * (g + 0.55 * (r - e - g)), 0.74 * t), (s * (g + 0.0022 * w / 0.0262), 0.985 * t), (s * (g + 0.0006 * w / 0.0262), t - 0.10 * deep), (s * 0.80 * g, t - 0.62 * deep), (s * 0.42 * g, t - 0.95 * deep)]
        up = half(1, br(y)) + [(0, t - deep)] + half(-1, bl(y))[::-1]
        return np.array(up + [(x, -z) for x, z in reversed(up)])
    loft(o, ys, ring, "blade", after=lambda p: p + np.stack([0.0010 * np.sin(6 * p[..., 1] + 1), 0 * p[..., 0], 0.0016 * np.sin(7 * p[..., 1] + 2) * np.clip((p[..., 1] - 0.12) / 0.2, 0, 1)], -1))
    # the cross: a bar drawn out from a block, its arms bent towards the point and swollen at their ends
    x = np.linspace(-1, 1, 45)
    way = np.stack([0.0905 * x, 0.1005 + 0.012 * x ** 2, 0 * x], 1)
    wide = curve((0, 0.0118), (0.16, 0.0105), (0.30, 0.0080), (0.60, 0.0066), (0.80, 0.0064), (0.88, 0.0082), (0.94, 0.0094), (0.985, 0.0080), (1.0, 0.0040))
    deep = curve((0, 0.0150), (0.14, 0.0138), (0.26, 0.0098), (0.60, 0.0072), (0.80, 0.0066), (0.88, 0.0084), (0.94, 0.0095), (0.985, 0.0082), (1.0, 0.0040))
    sweep(o, rough(way, 0.0005, 60, 53), lambda s: oval(deep(abs(2 * s - 1)), wide(abs(2 * s - 1)), 24, 2.0 + 2.2 * max(0, 1 - abs(2 * s - 1) / 0.85)), "iron", hint=(0, 1, 0))
    strap, (lo, hi) = wound(0.0180, 0.0011, 0.0118, squash=(1.0, 0.88), n=32), SWORD_STRAP
    cord = lambda y: 1 + 0.045 * sum(np.exp(-((y - q) / 0.0024) ** 2) for q in (-0.0790, -0.0040, 0.0720))         # noqa: E731
    waist = curve((-0.088, 0.95), (-0.06, 0.98), (-0.004, 1.0), (0.05, 0.98), (0.0815, 0.95))
    loft(o, np.arange(lo, hi + 0.0005, 0.0019), lambda y: strap(y) * cord(y) * waist(y), "leather")
    for y0, y1, r, k in ((0.0795, 0.0915, 0.0186, 54), (-0.0965, -0.0862, 0.0184, 55)):
        prof = curve((y0, r - 0.0022), (y0 + 0.0012, r), (y1 - 0.0012, r), (y1, r - 0.0022))
        loft(o, [y0, y0 + 0.0005, y0 + 0.0012, (y0 + y1) / 2, y1 - 0.0012, y1 - 0.0005, y1], lambda y, prof=prof: oval(prof(y), prof(y) * 0.90, 28), "iron", after=lambda p, k=k: rough(p, 0.0004, 100, k))
    # the pommel: a scent stopper with eight worn flats, the tang peened over its end
    r = curve((-0.1405, 0.0095), (-0.1385, 0.0138), (-0.1330, 0.0186), (-0.1240, 0.0226), (-0.1150, 0.0236), (-0.1060, 0.0222), (-0.0995, 0.0182), (-0.0955, 0.0150))
    flats = 1 - 0.045 * np.cos(np.arange(40) / 40 * TAU * 8)
    loft(o, [-0.1405, -0.1400, -0.1385, -0.1360, -0.1330, -0.1285, -0.1240, -0.1195, -0.1150, -0.1105, -0.1060, -0.1025, -0.0995, -0.0955], lambda y: oval(r(y), r(y), 40) * (1 + (flats - 1) * np.clip((r(y) - 0.012) / 0.01, 0, 1))[:, None], "iron", after=lambda p: rough(p, 0.0005, 80, 56))
    pin(o, (0, -0.1402, 0), (0, -1, 0), 0.0066, "iron", 57, high=0.42)
    return o


# ----------------------------------------------------------------------------------------------- the pitchfork

FORK_STRAP = (-0.0780, 0.0780)


def pitchfork() -> Pieces:
    o = Pieces()
    r = curve((-0.4720, 0.0136), (-0.45, 0.0146), (-0.05, 0.0146), (0.20, 0.0147), (0.45, 0.0158), (0.62, 0.0160), (0.80, 0.0155))
    pole = lambda y: oval(r(y), r(y) * 0.97, 24, 2.0) * (1 + 0.010 * np.cos(np.arange(24) / 24 * TAU * 6 + 3 * np.sin(4 * y)))[:, None]      # noqa: E731
    crook = lambda p: rough(p, 0.0006, 22, 61)                                    # noqa: E731
    # three lengths, their joints under the strap and the irons, so that the grain stays sharp on the sheet
    for y0, y1, n in ((-0.4720, 0.0, 26), (0.0, 0.5450, 30), (0.5450, 0.8000, 12)):
        loft(o, np.linspace(y0, y1, n), pole, "ash", after=crook, caps=(y0 < -0.4, y1 > 0.7))
    cap = curve((-0.4745, 0.0118), (-0.4735, 0.0152), (-0.4700, 0.0168), (-0.4600, 0.0170), (-0.4320, 0.0164), (-0.4300, 0.0156))
    loft(o, [-0.4745, -0.4742, -0.4735, -0.4720, -0.4700, -0.4660, -0.4600, -0.4500, -0.4400, -0.4320, -0.4305, -0.4300], lambda y: oval(cap(y), cap(y), 24), "iron", after=lambda p: rough(p, 0.0007, 70, 62))
    strap, (lo, hi) = wound(0.0156, 0.0011, 0.0122, squash=(1.0, 0.98), n=28), FORK_STRAP
    ends = curve((lo, 0.92), (lo + 0.003, 0.985), (lo + 0.006, 1.0), (hi - 0.006, 1.0), (hi - 0.003, 0.985), (hi, 0.92))
    loft(o, np.arange(lo, hi + 0.0005, 0.0021), lambda y: strap(y) * ends(y), "leather")
    # socket, its two long straps nailed down the pole, the bar and three tines drawn out square
    sock = curve((0.6360, 0.0172), (0.6385, 0.0186), (0.655, 0.0212), (0.690, 0.0236), (0.740, 0.0226), (0.775, 0.0198), (0.800, 0.0186), (0.815, 0.0180))
    loft(o, np.unique(np.r_[0.6360, 0.6370, 0.6385, np.linspace(0.645, 0.815, 14)]), lambda y: oval(sock(y), sock(y) * 0.98, 28), "iron", after=lambda p: rough(p, 0.0009, 60, 63))
    for s in (-1, 1):
        y = np.linspace(0.5330, 0.6480, 12)
        way = np.stack([s * (np.array([r(q) for q in y]) + 0.0012 + 0.004 * np.clip((y - 0.636) / 0.012, 0, 1)), y, 0 * y], 1)
        sweep(o, rough(way, 0.0005, 50, 64 + s), lambda q: flat(0.0165 * (0.55 + 0.45 * min(1, q / 0.10)), 0.0030, 0.0008), "iron", hint=(s, 0, 0))
        for i, yy in enumerate((0.5480, 0.5850, 0.6200)):
            pin(o, (s * (r(yy) + 0.0025), yy, 0.0008 * np.sin(9 * i + s)), (s, 0, 0), 0.0046, "iron", 70 + 2 * i + s, high=0.42, square=2.6)
    x = np.linspace(-1, 1, 29)
    way = np.stack([0.1330 * x, 0.8100 + 0.0020 * x ** 2, 0 * x], 1)
    thick = curve((0, 0.0154), (0.12, 0.0150), (0.28, 0.0124), (0.72, 0.0118), (0.86, 0.0136), (0.95, 0.0138), (1.0, 0.0126))
    sweep(o, rough(way, 0.0008, 26, 66), lambda q: oval(thick(abs(2 * q - 1)), thick(abs(2 * q - 1)) * 1.06, 24, 3.4), "iron", hint=(0, 1, 0))
    # the middle tine stands on the socket; the outer ones are welded on to the bar and bent up
    for k, (s, top) in enumerate(((-1, 1.2200), (0, 1.2190), (1, 1.2215))):
        up = np.linspace(0, 1, 26) ** 0.92
        if s:
            turn = np.linspace(0, np.pi / 2, 9)
            foot = np.concatenate([np.stack([np.linspace(0.108, 0.134, 4), np.full(4, 0.8118)], 1), np.stack([0.137 + 0.028 * np.sin(turn), 0.8398 - 0.028 * np.cos(turn)], 1)])
            rise = np.stack([0.165 * (1 + 0.03 * np.sin(np.pi * up)), 0.8440 + (top - 0.8440) * up], 1)
            q = np.concatenate([foot, rise])
            q[:, 0] *= s
        else:
            q = np.stack([0 * up, 0.8080 + (top - 0.8080) * up], 1)
        w = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
        w /= w[-1]
        way = np.stack([q[:, 0] + 0.0014 * np.sin(7 * w + 2 * k) * w, q[:, 1], 0.0016 * np.sin(5 * w + 1.7 * k) * w], 1)
        wide = curve((0, 0.0110 if s else 0.0150), (0.05, 0.0118), (0.14, 0.0116), (0.50, 0.0088), (0.80, 0.0062), (0.93, 0.0040), (0.985, 0.0016), (1.0, 0.0002))
        at = {round(i / (len(w) - 1), 6): v for i, v in enumerate(w)}
        sweep(o, way, lambda i, wide=wide, at=at: oval(wide(at[round(i, 6)]), wide(at[round(i, 6)]) * 0.86, 20, 4.2 - 2.0 * at[round(i, 6)]), "iron", hint=(0, 0, 1))
    return o
