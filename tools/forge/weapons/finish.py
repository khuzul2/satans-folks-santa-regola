"""How the weapons' surfaces look a hand away: forged steel with its ground edge, black iron, worn wood, sweated leather. Painters take the texels of
one kind (`t`, arms/colour.py) and the piece's own measures."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "arms"))
from colour import cells, fbm, lerp, rgb, sm, value  # noqa: E402


def f32(*a) -> np.ndarray:
    return np.stack([np.asarray(q, np.float32) for q in a], 1)


def rust(t, wet, much: float = 1.0, seed: int = 60) -> np.ndarray:
    """Freckles and crusts where `wet` (0..1) says so; returns how much of a texel it covers."""
    Q = t.Q
    f = fbm(Q, 70, 4, seed) * 0.55 + 0.45 * fbm(Q, 380, 3, seed + 1)
    r = sm(0.70, 0.82, f + 0.40 * wet) * much
    t.mix("#3a2416", 0.82 * r)
    t.mix("#5e3b22", 0.50 * r * sm(0.50, 0.75, value(Q, 700, seed + 2)))
    pit = sm(0.42, 0.12, cells(Q, np.full(3, 620.0), seed + 3)[0]) * sm(0.15, 0.6, r)
    t.metal *= 1 - 0.88 * r
    t.rough[:] = lerp(t.rough, 0.95, r)
    t.h += 0.00010 * r * (value(Q, 1100, seed + 4) - 0.3) - 0.00014 * pit
    t.mul(1 - 0.45 * pit)
    return r


def steel(t, d: np.ndarray, along: np.ndarray, across: np.ndarray, bevel: float, root: np.ndarray, hammer: float = 1.0, seed: int = 0) -> None:
    """`d`: metres from the cutting edge; `along`, `across`: metres on the blade's face; `bevel`: how wide the edge is ground; `root`: 1 where it is seldom wiped."""
    Q = t.Q
    A = f32(along, across, np.sign(t.P[:, 2]) * 0.37 + 0.5)
    drawn = f32(along * 0.28, across, A[:, 2])                       # everything on it was wiped, whetted and rusted along the blade
    big, mid, fine = fbm(drawn, 60, 3, seed + 1), fbm(drawn, 260, 3, seed + 2), value(Q, 1700, seed + 3)
    # the smith's black skin, half worn off by years of whetting and wiping; grey-brown stains of what it cut
    t.col[:] = lerp(rgb("#302d2a"), rgb("#4f4a44"), sm(0.28, 0.72, 0.4 * big + 0.6 * mid)[:, None])
    skin = sm(0.52, 0.64, fbm(f32(along * 0.55, across, A[:, 2]), 95, 5, seed + 4) + 0.16 * root - 0.10 * sm(3 * bevel, bevel, d))
    t.mix("#24211f", 0.72 * skin)
    stain = sm(0.52, 0.60, fbm(A, 38, 3, seed + 5)) * sm(0.70, 0.62, fbm(A, 38, 3, seed + 5))
    t.mix("#3b332c", 0.55 * stain)
    t.metal[:] = 0.86 - 0.36 * skin - 0.2 * stain
    t.rough[:] = 0.42 + 0.20 * skin + 0.14 * mid + 0.07 * fine
    # flat facets of the hammer, drawn out along the blade, ground away towards the edge
    d1, d2 = cells(f32(along * 0.62, across, 0 * d + A[:, 2]), np.full(3, 105.0), seed + 6)
    far = sm(bevel * 1.0, bevel * 2.6, d) * hammer
    t.h += far * (0.00020 * d1 * d1 * sm(0.02, 0.35, d2 - d1) + 0.00030 * (fbm(A, 62, 2, seed + 15) - 0.5) + 0.00012 * (mid - 0.5) + 0.00002 * (fine - 0.5))
    # scratches: long ones from use, short slanted ones from the stone
    long_ = sm(0.030, 0.0, abs(value(f32(along * 9, across * 430, A[:, 2] * 9), 1.0, seed + 7) - 0.5)) * sm(0.56, 0.70, value(A, 90, seed + 8))
    slant = along * 0.80 + across * 0.60, along * -0.60 + across * 0.80
    short = sm(0.10, 0.0, abs(value(f32(slant[0] * 620, slant[1] * 26, A[:, 2] * 5), 1.0, seed + 9) - 0.5)) * sm(0.45, 0.62, value(A, 130, seed + 10))
    # the bevel: bright, ground across its length, never quite even
    e = d + 0.0010 * (fbm(A, 90, 3, seed + 11) - 0.5) + 0.0005 * (value(A, 420, seed + 12) - 0.5)
    ground = sm(1.10 * bevel, 0.90 * bevel, e)
    grit = value(f32(slant[0] * 1500, slant[1] * 60, A[:, 2] * 5), 1.0, seed + 13)
    t.mix("#746e66", 0.80 * ground * (0.55 + 0.60 * grit))
    t.metal[:] = lerp(t.metal, 0.95, ground)
    t.rough[:] = lerp(t.rough, 0.36 + 0.18 * grit, ground)
    t.h += -0.000022 * ground * grit - 0.000030 * short * (1 - ground) - 0.000045 * long_
    t.mix("#8d877e", 0.48 * long_ + 0.24 * short * (1 - ground))
    # a bright line where it was last whetted, dull in the notches
    t.mix("#a8a297", 0.70 * sm(0.00060, 0.00025, e) * sm(0.35, 0.55, value(A, 160, seed + 14)))
    rust(t, np.clip(0.42 * root + 0.30 * sm(0.45, 0.75, big) - 0.35 * ground, 0, 1), 0.9, seed + 60)
    t.mul(1 - 0.35 * root * (1 - ground) * (0.5 + 0.5 * mid))
    t.mul(0.62 + 0.38 * sm(0.1, 0.8, t.ao))


def iron(t, wet=0.25, rub: float = 1.0, seed: int = 0) -> None:
    """Black iron from the fire, rubbed on its edges."""
    Q, ao, e = t.Q, t.ao, t.edge
    big, mid, fine = fbm(Q, 34, 3, seed + 21), fbm(Q, 150, 3, seed + 22), value(Q, 1500, seed + 23)
    t.col[:] = lerp(rgb("#232020"), rgb("#4a443e"), sm(0.25, 0.75, big)[:, None]) * (0.66 + 0.68 * mid)[:, None]
    t.metal[:] = 0.66
    t.rough[:] = 0.52 + 0.20 * mid + 0.05 * fine
    d1, _ = cells(Q, np.full(3, 190.0), seed + 24)
    t.h += 0.00026 * sm(0.0, 0.75, d1) + 0.00016 * (mid - 0.5) + 0.00003 * (fine - 0.5)
    r = rust(t, np.clip(wet + 0.45 * sm(0.75, 0.3, ao), 0, 1), 0.9, seed + 70)
    bare = sm(0.12, 0.40, e + 0.32 * (fbm(Q, 260, 3, seed + 25) - 0.5)) * (1 - 0.6 * r) * rub
    t.mix("#7d766c", 0.66 * bare)
    t.metal[:] = lerp(t.metal, 0.93, bare)
    t.rough[:] = lerp(t.rough, 0.38, 0.8 * bare)
    t.mul(0.55 + 0.45 * sm(0.1, 0.8, ao))


def wood(t, light: str = "#7b6245", dark: str = "#4a3725", hand=0.0, coarse: float = 1.0, mid=None, seed: int = 0, cracks: int = 0, pores: float = 1.0) -> None:
    """Grain along y. `hand` (0..1 or by texel): where years of palms made it dark and smooth; `mid`: the pith (x, z) by texel; `cracks`: how many it has."""
    P, Q, ao = t.P, t.Q, t.ao
    x, z = (P[:, 0], P[:, 2]) if mid is None else (P[:, 0] - mid[:, 0], P[:, 2] - mid[:, 1])
    way = 0.0022 * (fbm(f32(x, P[:, 1] * 0.5, z), 14, 2, seed + 31) - 0.5)
    S = f32(x + way, P[:, 1] * 0.055, z - way)
    big, grain, fine = fbm(S, 95 / coarse, 3, seed + 32), fbm(S, 420 / coarse, 3, seed + 33), fbm(S, 1300 / coarse, 2, seed + 34)
    rings = 0.5 + 0.5 * np.sin(TAU * (np.hypot(x + 0.021 + way * 3, z * 0.8 + 0.007) * 330 / coarse + 1.2 * big))
    t.col[:] = lerp(rgb(dark), rgb(light), (0.38 * grain + 0.34 * big + 0.28 * rings)[:, None])
    pore = pores * sm(0.60, 0.74, fine)
    t.mul(1 - 0.42 * pore)
    t.h += 0.00020 * (grain - 0.5) * (1 - 0.65 * hand) - 0.00009 * pore + 0.00006 * rings
    grease = np.clip(hand * (0.55 + 0.7 * fbm(Q, 85, 3, seed + 35)), 0, 1)
    t.mix("#241a12", 0.58 * grease)
    t.rough[:] = 0.80 - 0.32 * hand + 0.10 * (grain - 0.5) + 0.06 * pore
    # cracks run with the grain; dents are darker for the dirt in them
    crack, r, a = np.zeros(t.n, np.float32), np.hypot(x, z), np.arctan2(z, x)
    rng = np.random.default_rng(seed + 37)
    lo, hi = np.quantile(P[:, 1], (0.02, 0.98)) if t.n else (0, 0)
    for k in range(cracks):
        y0, half = rng.uniform(lo, hi), rng.uniform(0.012, 0.042)
        way = rng.uniform(-np.pi, np.pi) + rng.uniform(-3, 3) * (P[:, 1] - y0) + 0.05 * (value(f32(P[:, 1] * 260, 0 * x, 0 * x), 1.0, seed + 50 + k) - 0.5)
        thin = 0.00034 * np.sqrt(np.clip(1 - ((P[:, 1] - y0) / half) ** 2, 0, 1)) * rng.uniform(0.6, 1.2)
        off = abs((a - way + np.pi) % (2 * np.pi) - np.pi) * r
        crack = np.maximum(crack, sm(thin + 0.00012, thin * 0.4, off) * (thin > 0))
    t.h -= 0.00065 * crack
    t.mul(1 - 0.72 * crack)
    d1, _ = cells(Q, np.full(3, 62.0), seed + 39)
    dent = sm(0.24, 0.10, d1) * sm(0.55, 0.65, value(Q, 40, seed + 40))
    t.h -= 0.00055 * dent
    t.mul(1 - 0.28 * dent)
    worn = sm(0.14, 0.42, t.edge + 0.25 * (fbm(Q, 200, 2, seed + 41) - 0.5))
    t.mix(light, 0.35 * worn * (1 - 0.6 * hand))
    t.mul(0.55 + 0.45 * sm(0.1, 0.8, ao))


TAU = 2 * np.pi


def leather(t, step: float, ridge: float, lead: float = 1.0, seed: int = 0, mid=None) -> None:
    """The strap of wrought.wound(): dark in the laps, worn pale and smooth on their backs, its cut edge raw."""
    P, Q, ao = t.P, t.Q, t.ao
    x, z = (P[:, 0], P[:, 2]) if mid is None else (P[:, 0] - mid[:, 0], P[:, 2] - mid[:, 1])
    a = np.arctan2(z, x) % TAU
    k = P[:, 1] / step - lead * a / TAU
    s, turn = k % 1.0, np.floor(k)
    big, mid_, fine = fbm(Q, 60, 3, seed + 81), fbm(Q, 300, 3, seed + 82), value(Q, 1600, seed + 83)
    t.col[:] = lerp(rgb("#2a1d14"), rgb("#54402c"), (0.5 * big + 0.5 * mid_)[:, None]) * (0.88 + 0.24 * value(f32(turn, 0 * turn, 0 * turn), 0.37, seed + 84))[:, None]
    back = sm(0.30, 0.65, s) * sm(0.97, 0.88, s)
    t.mix("#6d553c", 0.42 * back * sm(0.35, 0.65, big))
    lap = np.maximum(sm(0.14, 0.02, s), sm(0.93, 0.99, s))
    t.mul(1 - 0.72 * lap)
    t.mix("#8a7354", 0.30 * sm(0.05, 0.02, abs(s - 0.885)))
    # pores, creases across the strap where it was pulled round
    d1, d2 = cells(Q, np.full(3, 900.0), seed + 85)
    crease = sm(0.05, 0.0, abs(value(f32(a * 0.016 * 520, P[:, 1] * 60, turn), 1.0, seed + 86) - 0.5)) * sm(0.45, 0.6, value(Q, 130, seed + 87))
    t.h += 0.00008 * sm(0.0, 0.25, d2 - d1) - 0.00022 * crease + 0.00012 * (mid_ - 0.5) - 0.00025 * lap
    t.mul(1 - 0.30 * crease)
    t.rough[:] = 0.74 - 0.22 * back * (0.6 + 0.6 * big) + 0.08 * fine + 0.12 * lap
    t.mul(0.50 + 0.50 * sm(0.1, 0.8, ao))


# ----------------------------------------------------------------------------------------------- what every weapon is painted with

def knife() -> dict:
    from wrought import KNIFE_EDGE, KNIFE_TIP

    def blade(t):
        x, y = t.P[:, 0], t.P[:, 1]
        d = np.minimum(x - KNIFE_EDGE(y), 0.85 * np.hypot(x + 0.0035, KNIFE_TIP - y) + 0.0002)
        steel(t, d.clip(0), y, x, 0.0036, sm(0.075, 0.040, y), seed=100)

    def slabs(t):
        x, y, z = t.P.T
        hand = sm(-0.075, -0.045, y) * 0.9
        wood(t, "#6f543a", "#3c2a1c", hand, 0.7, seed=110, cracks=5)
        # the edge of the tang between the two slabs
        a = abs(z + 0.0003 * (fbm(t.Q, 120, 2, 111) - 0.5))
        tang, gap = sm(0.0017, 0.0014, a) * (abs(t.N[:, 0]) > 0.5), np.exp(-((a - 0.0016) / 0.00022) ** 2) * (abs(t.N[:, 0]) > 0.45)
        t.mix("#3b3632", 0.95 * tang)
        t.rough[:] = lerp(t.rough, 0.46, tang)
        t.h -= 0.00030 * gap
        t.mul(1 - 0.75 * gap)
        for q in (-0.050, -0.018, 0.012):                            # dirt round the rivets
            r = np.hypot(y - q, x)
            t.mul(1 - 0.55 * np.exp(-((r - 0.0036) / 0.0007) ** 2) * (abs(t.N[:, 2]) > 0.4))
    return {"blade": blade, "iron": lambda t: iron(t, 0.20, seed=120), "slabs": slabs}


def throwing_knife() -> dict:
    from wrought import curve
    wide = curve((0.058, 0.0085), (0.066, 0.0100), (0.082, 0.0140), (0.110, 0.0152), (0.150, 0.0132), (0.185, 0.0086), (0.205, 0.0044), (0.2185, 0.0002))

    def blade(t):
        x, y = t.P[:, 0], t.P[:, 1]
        steel(t, (wide(y) - abs(x)).clip(0) * 0.97, y, x, 0.0024, sm(0.095, 0.062, y), 0.8, seed=200)
    return {"blade": blade, "iron": lambda t: iron(t, 0.25, seed=210), "leather": lambda t: leather(t, 0.0105, 0.0011, seed=220)}


def handaxe() -> dict:
    from wrought import AXE_EDGE_X, HAFT_MID, curve
    top = curve((0.045, 0.3110), (0.110, 0.3085), (0.145, 0.3115), (0.181, 0.3170))
    low = curve((0.045, 0.2350), (0.090, 0.2010), (0.115, 0.1730), (0.145, 0.1465), (0.181, 0.1205))

    def blade(t):
        x, y = t.P[:, 0], t.P[:, 1]
        q = np.clip((y - (top(x) + low(x)) / 2) / ((top(x) - low(x)) / 2), -1, 1)
        d = AXE_EDGE_X - 0.0105 * abs(q) ** 2.4 - x
        steel(t, d.clip(0), y, x, 0.0120, sm(0.075, 0.030, x), 1.5, seed=300)
        # the line where the smith welded the steel into the iron
        weld = np.exp(-((d - 0.034 - 0.006 * (fbm(t.Q, 45, 3, 301) - 0.5)) / 0.0007) ** 2)
        t.mul(1 - 0.35 * weld)
        t.h -= 0.00016 * weld
        deep = sm(0.035, 0.015, x) * sm(0.0145, 0.0175, abs(t.P[:, 2]))
        t.mix("#7d766c", 0.30 * deep * sm(0.45, 0.6, fbm(t.Q, 120, 3, 302)))

    def ash(t):
        y = t.P[:, 1]
        hand = np.maximum(sm(-0.12, -0.16, y), sm(0.09, 0.02, y)) * 0.85
        wood(t, "#7a6348", "#4b3a28", hand, 1.0, f32(HAFT_MID(y), 0 * y), 310, 9)
        t.mix("#14100d", 0.75 * sm(0.224, 0.238, y + 0.006 * (fbm(t.Q, 80, 2, 311) - 0.5)))            # grease and rust under the eye
    return {"blade": blade, "iron": lambda t: iron(t, 0.2, seed=320), "ash": ash,
            "leather": lambda t: leather(t, 0.0120, 0.0012, seed=330, mid=f32(HAFT_MID(t.P[:, 1]), 0 * t.P[:, 1]))}


def club() -> dict:
    from wrought import CLUB_NAILS, CLUB_R, club_mid

    def mid(t):
        y = np.linspace(-0.23, 0.60, 400)
        m = np.stack([club_mid(q) for q in y])
        return f32(*(np.interp(t.P[:, 1], y, m[:, k]) for k in (0, 1)))

    def root(t):
        P, Q, y = t.P, t.Q, t.P[:, 1]
        m = mid(t)
        hand = np.clip(sm(-0.20, -0.15, y) * sm(0.10, 0.02, y), 0, 1)
        wood(t, "#665039", "#36281c", hand, 1.5, m, 400, 10)
        # rags of bark where nobody peeled it, the head bruised and split by what it hit
        S = Q * np.array([1, 0.45, 1], np.float32)
        b = fbm(S, 30, 4, 401) + 0.10 * sm(0.05, 0.20, y) - 0.10 * sm(0.36, 0.50, y)
        bark = sm(0.565, 0.60, b) * sm(0.035, 0.075, y)
        furrow = sm(0.16, 0.02, abs(value(S * np.array([1, 0.5, 1], np.float32) + 0.003 * (fbm(Q, 90, 2, 402)[:, None] - 0.5), 150, 403) - 0.5))
        t.col += (lerp(rgb("#2b241e"), rgb("#4c4238"), fbm(Q, 260, 3, 404)[:, None]) * (1 - 0.55 * furrow)[:, None] - t.col) * (0.92 * bark)[:, None]
        t.h += bark * (0.0011 - 0.0009 * furrow)
        t.rough[:] = lerp(t.rough, 0.95, bark)
        rim = sm(0.548, 0.562, b) * sm(0.585, 0.570, b) * sm(0.035, 0.075, y)
        t.mul(1 - 0.35 * rim)
        a = np.arctan2(P[:, 2] - m[:, 1], P[:, 0] - m[:, 0])
        split = np.zeros(t.n, np.float32)
        for k, (at, lo, hi) in enumerate(((0.7, 0.33, 0.60), (2.9, 0.42, 0.60), (4.6, 0.25, 0.47), (5.7, 0.49, 0.60))):
            way = at + 0.16 * np.sin(17 * y + k) + 0.10 * (value(f32(y * 90, 0 * y, 0 * y), 1.0, 410 + k) - 0.5)
            off = abs((a - way + np.pi) % (2 * np.pi) - np.pi) * CLUB_R(y)
            split = np.maximum(split, sm(0.0013, 0.0004, off / np.maximum(sm(lo, lo + 0.06, y) * sm(hi, hi - 0.05, y), 0.05)))
        t.h -= 0.0016 * split
        t.mul(1 - 0.85 * split)
        bruise = sm(0.40, 0.18, cells(Q, np.full(3, 48.0), 405)[0]) * sm(0.30, 0.42, y)
        t.h -= 0.0009 * bruise
        t.mix("#85705a", 0.35 * bruise * sm(0.45, 0.6, fbm(Q, 300, 3, 406)))
        for i, q in enumerate(CLUB_NAILS):                                 # iron weeps into the wood below every nail
            w = i * 2.399 + 0.4
            c = club_mid(q)
            at = np.array([c[0] + CLUB_R(q) * np.cos(w), q, c[1] + CLUB_R(q) * np.sin(w)])
            r = np.linalg.norm((P - at) * np.array([1, 0.75, 1]), axis=1)
            t.mix("#1a1411", 0.70 * sm(0.026, 0.012, r + 0.008 * (fbm(Q, 110, 2, 407) - 0.5)))
        t.mix("#17110d", 0.35 * sm(0.36, 0.50, y) * sm(0.40, 0.62, fbm(Q, 22, 3, 408)))

    def stub(t):
        wood(t, "#7c654a", "#46351f", 0.0, 1.2, mid(t), 430)
        t.mul(0.85)
    return {"root": root, "stub": stub, "iron": lambda t: iron(t, 0.42, seed=420), "leather": lambda t: leather(t, 0.0125, 0.0013, seed=440, mid=mid(t))}


def arming_sword() -> dict:
    from wrought import SWORD_TOP, SWORD_W, sword_fuller

    def blade(t):
        x, y = t.P[:, 0], t.P[:, 1]
        x = x - 0.0010 * np.sin(6 * y + 1)
        steel(t, np.minimum(SWORD_W(y) - abs(x), 0.6 * (SWORD_TOP - y) + 0.0003).clip(0), y, x, 0.0036, sm(0.150, 0.105, y), 0.45, seed=500)
        g, deep = sword_fuller(y)
        inside = sm(1.05, 0.85, abs(x) / np.maximum(g, 1e-4)) * (deep / 0.0014)
        t.mul(1 - 0.30 * inside * (0.6 + 0.8 * fbm(t.Q, 60, 3, 501)))                    # old oil and dirt lie in the groove
        t.rough[:] = np.clip(t.rough + 0.10 * inside, 0, 1)
        # what is left of the smith's mark: a cross in a ring
        if len(y):
            r = np.hypot(x, y - 0.178)
            mark = (np.maximum(np.exp(-((r - 0.0046) / 0.0004) ** 2), (np.minimum(abs(x), abs(y - 0.178)) < 0.00042) * (r < 0.0040)) * (t.P[:, 2] > 0))
            t.h -= 0.00030 * mark
            t.mul(1 - 0.55 * mark)
    return {"blade": blade, "iron": lambda t: iron(t, 0.12, 1.2, seed=520), "leather": lambda t: leather(t, 0.0118, 0.0011, seed=530)}


def pitchfork() -> dict:
    def ash(t):
        y = t.P[:, 1]
        hand = np.clip(sm(0.30, 0.10, y) * sm(-0.32, -0.12, y) + 0.8 * sm(0.10, 0.16, y) * sm(0.36, 0.24, y), 0, 1)
        wood(t, "#7f6a50", "#4d3d2b", hand, 1.0, seed=600, cracks=16)
        t.mix("#2b2119", 0.60 * sm(-0.36, -0.45, y + 0.03 * (fbm(t.Q, 40, 3, 601) - 0.5)))                      # it stands in the dung

    def irons(t):
        y = t.P[:, 1]
        iron(t, 0.22 + 0.10 * sm(1.0, 0.82, y), 1.0, seed=620)
        bright = sm(0.98, 1.17, y + 0.05 * (fbm(t.Q, 50, 3, 621) - 0.5))                                         # straw and earth have scoured the points
        t.mix("#77716a", 0.60 * bright * (0.6 + 0.6 * fbm(t.Q, 300, 2, 622)))
        t.rough[:] = lerp(t.rough, 0.40, 0.75 * bright)
        t.metal[:] = lerp(t.metal, 0.90, bright)
    return {"ash": ash, "iron": irons, "leather": lambda t: leather(t, 0.0122, 0.0011, seed=640)}
