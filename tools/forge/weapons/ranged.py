"""The bow and the crossbow with what they shoot, as a village has them: a yew stave cracked and bound again, a crossbow from the last war. Shapes first, then
how they are painted. The bow stands along y with the archer at +z; crossbow, bolt and arrow point to -z. Grips, string ends and lengths stay where the game knows
them (player_ranged.gd draws the bow's string, fp_arms_ranged.json holds the hands)."""
import numpy as np

from finish import f32, iron, leather, rust, wood
from colour import cells, fbm, lerp, lines, rgb, sm, value
from wrought import TAU, Pieces, curve, flat, loft, oval, pin, rough, sweep, wound


def swept(path, share):
    """Points of a way given by knots (share, x, y, z)."""
    k = np.array(path, float)
    return np.stack([np.interp(share, k[:, 0], k[:, i]) for i in (1, 2, 3)], 1)


def rope(t, thick: float, dark: str = "#3b3226", light: str = "#75674f", seed: int = 0) -> None:
    """Three strands of hemp laid round each other, `thick` across; runs along its piece on the sheet."""
    g = t.grid
    step = np.linalg.norm(np.diff(g, axis=1), axis=2)[t.s[:, 1:] & t.s[:, :-1]]
    metres = float(np.median(step)) if len(step) else 1e-3
    q = (t.xx + t.yy) * metres / (np.pi * thick / 3)
    s = q % 1.0
    round_ = np.sqrt(np.clip(1 - (2 * s - 1) ** 2, 0, 1))
    fibre = value(f32((t.xx - t.yy) * metres * 0.15, (t.xx + t.yy) * metres, 0 * q), 5200, seed + 1)
    big = fbm(t.Q, 60, 3, seed + 2)
    t.col[:] = lerp(rgb(dark), rgb(light), (0.45 * big + 0.55 * fibre)[:, None]) * (0.45 + 0.55 * round_)[:, None]
    t.h += 0.16 * thick * round_ + 0.00005 * fibre
    t.rough[:] = 0.92
    t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))


def thread(t, along, pitch: float = 0.0008, dark: str = "#2e261d", light: str = "#6b5d47", seed: int = 0) -> None:
    """Waxed linen wound close, turn by turn, along `along`."""
    a = along + 0.0002 * (value(t.Q, 180, seed + 3) - 0.5)
    s = (a / pitch) % 1.0
    round_ = np.sqrt(np.clip(1 - (2 * s - 1) ** 2, 0, 1))
    t.col[:] = lerp(rgb(dark), rgb(light), fbm(t.Q, 220, 3, seed + 4)[:, None]) * (0.40 + 0.60 * round_)[:, None]
    t.h += 0.30 * pitch * round_
    t.rough[:] = 0.70
    t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))


def along_z(t, paint) -> None:
    """Paints with a painter that thinks its piece runs along y."""
    P, Q = t.P, t.Q
    t.P, t.Q = P[:, [0, 2, 1]], Q[:, [0, 2, 1]]
    paint(t)
    t.P, t.Q = P, Q


# ----------------------------------------------------------------------------------------------- the bow

HALF, SWEEP = 0.5, 0.1
BOW_GRIP = (-0.0665, 0.0665)
BOW_BOUND = ((0.236, 0.259), (-0.322, -0.306), (0.4335, 0.4460), (-0.4460, -0.4335))       # where a crack was bound, and below the nocks


def bow_way(y):
    """The middle of the stave: a tree's line, straight at the grip and at the nocks."""
    k = np.clip(abs(y) / HALF, 0, 1)
    free = np.clip((k - 0.16) / 0.2, 0, 1) * np.clip((0.93 - k) / 0.15, 0, 1)
    return 0.0034 * np.sin(13 * y + 0.6) * free, SWEEP * k ** 2.2 + 0.0016 * np.sin(29 * y) * free


def bow() -> Pieces:
    o = Pieces()
    n = 26
    a = np.arange(n) / n * TAU
    rng = np.random.default_rng(41)
    pins = [(y, w, r) for y, w, r in zip((-0.39, -0.27, -0.185, 0.128, 0.205, 0.297, 0.402), rng.uniform(0, TAU, 7), rng.uniform(0.0007, 0.0014, 7))]

    def ring(y: float) -> np.ndarray:
        k = abs(y) / HALF
        w, d = 0.0175 - 0.0090 * k, 0.0150 - 0.0070 * k
        c, s = np.cos(a), np.sin(a)
        r = np.stack([w * c, d * np.where(s > 0, 1.0, 0.80) * np.sign(s) * abs(s) ** np.where(s > 0, 1.0, 0.86)], 1)       # round belly, flat back
        up = 0.00035 * np.sin(2 * a + 40 * y) + 0.00025 * np.sin(5 * a - 60 * y)
        for y0, at, h in pins:
            up = up + h * np.exp(-((y - y0) / 0.0045) ** 2 - ((np.angle(np.exp(1j * (a - at)))) / 0.42) ** 2) - 0.6 * h * np.exp(-((y - y0) / 0.0013) ** 2 - ((np.angle(np.exp(1j * (a - at)))) / 0.13) ** 2)
        return r + up[:, None] * np.stack([c, s], 1)
    own = np.concatenate([y0 + np.array([-0.009, -0.0055, -0.003, -0.0012, 0, 0.0012, 0.003, 0.0055, 0.009]) for y0, _, _ in pins])
    for lo, hi in ((-0.4550, -0.0300), (0.0300, 0.4550)):                      # two limbs, their joint under the strap: a finer sheet
        y = np.unique(np.round(np.r_[np.linspace(lo, hi, 44), own[(own > lo) & (own < hi)]], 5))
        x, z = bow_way(y)
        sweep(o, np.stack([x, y, z], 1), lambda q, y=y: ring(y[int(round(q * (len(y) - 1)))]), "yew", hint=(0, 0, 1))
    strap = wound(0.0203, 0.0015, 0.0130, squash=(1.0, 1.13), n=30)
    lo, hi = BOW_GRIP
    ends = curve((lo, 0.84), (lo + 0.002, 0.90), (lo + 0.007, 0.985), (lo + 0.011, 1.0), (hi - 0.011, 1.0), (hi - 0.007, 0.985), (hi - 0.002, 0.90), (hi, 0.84))
    loft(o, np.arange(lo, hi + 0.0005, 0.0019), lambda y: strap(y) * ends(y), "leather")
    for lo, hi in BOW_BOUND:
        k = (abs(lo) + abs(hi)) / 2 / HALF
        w, d = 0.0175 - 0.0090 * k + 0.0011, 0.0150 - 0.0070 * k + 0.0011
        y = np.r_[lo, lo + 0.0007, np.linspace(lo + 0.002, hi - 0.002, 6), hi - 0.0007, hi]
        x, z = bow_way(y)
        lift = curve((lo, 0.90), (lo + 0.0007, 0.97), (lo + 0.002, 1.0), (hi - 0.002, 1.0), (hi - 0.0007, 0.97), (hi, 0.90))
        sweep(o, np.stack([x, y, z], 1), lambda q, y=y, w=w, d=d, lift=lift: oval(w, d * 0.93, 22) * lift(y[int(round(q * (len(y) - 1)))]), "thread", hint=(0, 0, 1))
    for s in (-1, 1):                                                           # horn tips with their notch, and the string's loop in it
        y = np.array([0.4470, 0.4476, 0.4500, 0.4560, 0.4640, 0.4720, 0.4790, 0.4815, 0.4840, 0.4865, 0.4890, 0.4930, 0.4975, 0.5010, 0.5028, 0.5032])
        r = curve((0.4470, 0.0088), (0.4476, 0.0095), (0.4560, 0.0098), (0.4720, 0.0092), (0.4790, 0.0088), (0.4840, 0.0066), (0.4890, 0.0084), (0.4930, 0.0082), (0.4975, 0.0066), (0.5010, 0.0044), (0.5028, 0.0022), (0.5032, 0.0004))
        x, z = bow_way(y)
        sweep(o, rough(np.stack([x, s * y, z], 1), 0.0003, 60, 44 + s), lambda q, y=y, r=r: oval(float(r(y[int(round(q * (len(y) - 1)))])), float(r(y[int(round(q * (len(y) - 1)))])) * 0.92, 20), "horn", hint=(0, 0, 1))
        w = np.linspace(0, TAU, 25)[:-1]
        x, z = bow_way(np.array([0.484]))
        way = np.stack([x + 0.0078 * np.cos(w), s * (0.4838 - 0.0016 * np.sin(w)), z + 0.0074 * np.sin(w)], 1)
        sweep(o, way, oval(0.0016, 0.0016, 8), "string", closed=True)
    return o


def horn(t, seed: int = 0) -> None:
    Q = t.Q
    S = Q * np.array([1, 0.12, 1], np.float32)
    streak, big = fbm(S, 420, 3, seed + 1), fbm(Q, 90, 3, seed + 2)
    t.col[:] = lerp(rgb("#1f1a16"), rgb("#6d5c46"), sm(0.35, 0.75, 0.65 * streak + 0.35 * big)[:, None])
    t.rough[:] = 0.40 + 0.18 * big
    scale = sm(0.10, 0.0, abs(value(Q * np.array([1, 3.5, 1], np.float32), 260, seed + 3) - 0.5))
    t.h -= 0.00006 * scale + 0.00010 * (streak - 0.5)
    t.mix("#8a7a60", 0.30 * sm(0.15, 0.45, t.edge))
    t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))


def bow_paint() -> dict:
    def yew(t):
        P, Q = t.P, t.Q
        x, z = bow_way(P[:, 1])
        k = abs(P[:, 1]) / HALF
        hand = np.maximum(sm(0.20, 0.075, abs(P[:, 1])) * 0.9, 0.25)
        wood(t, "#66472f", "#392417", hand, 0.8, f32(x, z), 700, 7)
        # pale sapwood along the back, its line following the tree and not the bowyer
        d = 0.0150 - 0.0070 * k
        q = (P[:, 2] - z) / d + 0.34 + 0.34 * (fbm(f32(P[:, 0] * 0.6, P[:, 1] * 0.22, 0 * z), 60, 3, 701) - 0.5)
        sap = sm(0.07, -0.05, q)
        grain = fbm(Q * np.array([1, 0.05, 1], np.float32), 520, 3, 702)
        t.col += (lerp(rgb("#6b5a40"), rgb("#94805d"), grain[:, None]) - t.col) * (0.86 * sap)[:, None]
        t.mix("#4a3220", 0.55 * np.exp(-(q / 0.10) ** 2))
        # dirt of many hands, dark towards the grip; scars where it was dragged through scrub
        dirt = sm(0.42, 0.68, fbm(Q * np.array([1, 0.4, 1], np.float32), 55, 4, 703) + 0.22 * hand)
        t.mix("#1f1812", 0.62 * dirt)
        slant = P[:, 1] * 0.86 + (P[:, 0] + P[:, 2]) * 0.50
        scar = sm(0.035, 0.0, abs(value(f32(slant * 210, P[:, 0] * 9, P[:, 2] * 9), 1.0, 704) - 0.5)) * sm(0.60, 0.74, value(Q, 62, 705))
        t.h -= 0.00022 * scar
        t.mix("#a08c6a", 0.30 * scar)
        # fine folds across the belly: it has been overdrawn
        fold = lines(P[:, 1] / 0.0052 + 0.5 * value(Q, 160, 706), 0.10) * sm(0.35, 0.8, q) * sm(0.55, 0.70, value(f32(P[:, 1], 0 * k, 0 * k), 24, 707)) * (1 - 0.8 * sm(0.18, 0.08, abs(P[:, 1])))
        t.h -= 0.00016 * fold
        t.mul(1 - 0.45 * fold)
        t.rough[:] = np.clip(t.rough - 0.06, 0.3, 1)
    return {"yew": yew, "leather": lambda t: leather(t, 0.0130, 0.0015, seed=710), "horn": lambda t: horn(t, 720), "thread": lambda t: thread(t, t.P[:, 1], seed=730),
            "string": lambda t: rope(t, 0.0034, seed=740)}


# ----------------------------------------------------------------------------------------------- the arrow

def arrow() -> Pieces:
    o = Pieces()
    r = curve((-0.6620, 0.0034), (-0.60, 0.0037), (-0.25, 0.0039), (-0.04, 0.0036), (-0.02, 0.0034), (-0.006, 0.0034))
    for z0, z1 in ((-0.6620, -0.4600), (-0.4600, -0.2500), (-0.2500, -0.0060)):
        z = np.linspace(z0, z1, 6)
        way = np.stack([0.0009 * np.sin(8 * z) * np.sin(np.pi * z / 0.7), 0.0008 * np.sin(6 * z + 1) * np.sin(np.pi * z / 0.7), z], 1)
        sweep(o, way, lambda q, z=z: oval(float(r(z[int(round(q * 5))])), float(r(z[int(round(q * 5))])), 10), "ash", hint=(0, 1, 0), caps=False)
    # a barbed head with its socket pushed over the shaft
    z = np.array([-0.6400, -0.6405, -0.6430, -0.6530, -0.6570, -0.6640, -0.6750, -0.6870, -0.6955, -0.6995, -0.7000])
    wide = curve((-0.7000, 0.0002), (-0.6995, 0.0008), (-0.6955, 0.0030), (-0.6870, 0.0062), (-0.6750, 0.0088), (-0.6640, 0.0098), (-0.6570, 0.0060), (-0.6530, 0.0047), (-0.6430, 0.0052), (-0.6405, 0.0051), (-0.6400, 0.0040))
    thick = curve((-0.7000, 0.0002), (-0.6955, 0.0010), (-0.6750, 0.0022), (-0.6640, 0.0030), (-0.6530, 0.0046), (-0.6430, 0.0051), (-0.6405, 0.0050), (-0.6400, 0.0040))
    sweep(o, np.stack([0 * z, 0 * z, z], 1), lambda q: oval(float(wide(z[int(round(q * 10))])), float(thick(z[int(round(q * 10))])), 12, 1.55 if q > 0.45 else 2.0), "iron", hint=(0, 1, 0))
    z = np.array([-0.0190, -0.0180, -0.0120, -0.0060, -0.0025, 0.0])
    for s, u in ((-1, 0.0021), (1, 0.0021)):                                   # the nock: two cheeks of horn with the string's slot between them
        sweep(o, np.stack([s * u + 0 * z, 0 * z, z], 1), lambda q, s=s: oval(0.0021, float(np.interp(z[int(round(q * 5))], (-0.019, -0.018, -0.006, 0), (0.0036, 0.0045, 0.0046, 0.0034))), 8, 2.6), "horn", hint=(0, 1, 0))
    for z0, z1 in ((-0.1640, -0.1510), (-0.0390, -0.0305)):
        z = np.array([z0, z0 + 0.001, (z0 + z1) / 2, z1 - 0.001, z1])
        sweep(o, np.stack([0 * z, 0 * z, z], 1), lambda q: oval(1, 1, 10) * (0.0041, 0.0046, 0.0047, 0.0046, 0.0041)[int(round(q * 4))], "thread", hint=(0, 1, 0), caps=False)
    rng = np.random.default_rng(48)
    for k in range(3):                                                          # three grey goose feathers, one ragged
        th = np.pi / 2 + TAU * k / 3
        out, side = np.array([np.cos(th), np.sin(th), 0]), np.array([-np.sin(th), np.cos(th), 0])
        z = np.linspace(-0.1580, -0.0360, 34)                                    # they end where the fingers hold the arrow
        s = (z - z[0]) / (z[-1] - z[0])
        high = 0.0122 * np.interp(s, (0, 0.08, 0.35, 0.72, 0.93, 1.0), (0.05, 0.28, 0.72, 1.0, 0.90, 0.35))
        tear = np.zeros(34)
        for i in rng.choice(np.arange(3, 32), 6 if k == 1 else 3, False):
            tear[i] = rng.uniform(0.18, 0.55)
        high = high * (1 - tear)
        lean = 0.0012 * np.sin(np.pi * s + k) + 0.0016 * np.sin(23 * s + 2 * k) * s
        rows = []
        for q, w in ((0.0, 0.0007), (0.25, 0.0004), (0.62, 0.0003), (1.0, 0.0002), (0.62, -0.0003), (0.25, -0.0004), (0.0, -0.0007)):
            h = 0.0034 + high * q
            rows.append(out * h[:, None] + side * (w + lean * q ** 1.5)[:, None] + np.stack([0 * z, 0 * z, z + 0.010 * q * high / 0.0122], 1))
        o.add(np.stack(rows, 1), "feather", False)
    return o


def arrow_paint() -> dict:
    def feather(t):
        P = t.P
        r = np.hypot(P[:, 0], P[:, 1]) - 0.0036
        lean = P[:, 2] - 0.85 * r
        barb, band = value(f32(lean, r * 0.05, 0 * r), 1500, 801), fbm(f32(lean, r * 0.6, np.arctan2(P[:, 1], P[:, 0])), 85, 3, 802)
        t.col[:] = lerp(rgb("#39342d"), rgb("#8d8371"), (0.35 * barb + 0.65 * sm(0.3, 0.7, band))[:, None])
        t.mix("#1f1b17", 0.75 * sm(0.0075, 0.0110, r + 0.002 * (band - 0.5)))
        t.mix("#a59a84", 0.8 * sm(0.0011, 0.0004, r))
        t.h += 0.00005 * barb
        t.rough[:] = 0.85
        t.mul(0.6 + 0.4 * sm(0.1, 0.8, t.ao))

    def head(t):
        iron(t, 0.30, 1.0, seed=810)
        rust(t, sm(-0.66, -0.64, t.P[:, 2]) * 0.4, 0.7, 815)

    def ash(t):
        along_z(t, lambda q: wood(q, "#8a7354", "#54422e", 0.35, 0.6, seed=820))
        t.mix("#241c15", 0.55 * sm(0.5, 0.7, fbm(t.Q, 40, 3, 821)))
        t.mix("#2a100c", 0.65 * sm(-0.55, -0.64, t.P[:, 2] + 0.05 * (fbm(t.Q, 70, 3, 822) - 0.5)))          # old blood dried into the wood behind the head
    return {"feather": feather, "iron": head, "ash": ash, "thread": lambda t: thread(t, t.P[:, 2], 0.0006, seed=830), "horn": lambda t: along_z(t, lambda q: horn(q, 840))}


# ----------------------------------------------------------------------------------------------- the crossbow

XZ = [-0.150, -0.18, -0.24, -0.33, -0.42, -0.50, -0.60, -0.72, -0.86, -0.955, -0.985]
X_TOP = curve(*[(-z, v) for z, v in zip(XZ, (0.024, 0.030, 0.030, 0.030, 0.030, 0.030, 0.030, 0.030, 0.030, 0.027, 0.021))])
X_LOW = curve(*[(-z, v) for z, v in zip(XZ, (-0.040, -0.046, -0.046, -0.044, -0.042, -0.042, -0.042, -0.042, -0.040, -0.034, -0.028))])
X_WIDE = curve(*[(-z, v) for z, v in zip(XZ, (0.020, 0.028, 0.030, 0.030, 0.028, 0.026, 0.025, 0.024, 0.023, 0.020, 0.016))])
DECK = 0.0335                      # the bone the bolt slides on
PROD_Z, PROD_Y, PROD_HALF = -0.66, 0.004, 0.345
NUT_Z = -0.27


def prod_way(x):
    t = abs(x) / PROD_HALF
    return PROD_Y + 0 * x, PROD_Z + 0.077 * t ** 2


def crossbow() -> Pieces:
    o = Pieces()
    a = np.arange(32) / 32 * TAU

    def ring(z: float) -> np.ndarray:
        top, low, w = float(X_TOP(-z)), float(X_LOW(-z)), float(X_WIDE(-z))
        c, s = np.cos(a), np.sin(a)
        e = np.where(s > 0, 5.0, 1.85 + 1.15 * float(np.clip((-z - 0.52) / 0.06, 0, 1)))            # rounder below where the hands close on it
        mid = low + 0.52 * (top - low)
        return np.stack([w * np.sign(c) * abs(c) ** (2 / e), mid + np.where(s > 0, top - mid, mid - low) * np.sign(s) * abs(s) ** (2 / e)], 1)

    def tiller(z0: float, z1: float, n: int) -> None:
        z = np.linspace(z0, z1, n)
        rows = np.stack([np.concatenate([r, np.full((32, 1), q)], 1) for q, r in ((q, ring(q)) for q in z)])
        rows = rough(rows, 0.0008, 24, 50)
        rows = np.concatenate([rows, rows[:, :1]], 1)
        ends = []
        for i in (0, -1):
            m = rows[i].mean(0)
            ends.append([m + (rows[i] - m) * k for k in (0.94, 0.5, 0.02)])
        o.add(np.concatenate([ends[0][::-1], rows, ends[1]]), "walnut", True)
    tiller(-0.1500, -0.4300, 22)
    tiller(-0.4300, -0.7000, 16)
    tiller(-0.7000, -0.9850, 20)
    # three plates of antler let into its back, a groove worn into them
    for z0, z1 in ((-0.2880, -0.5050), (-0.5058, -0.7350), (-0.7358, -0.9500)):
        z = np.r_[z0, z0 - 0.0006, np.linspace(z0 - 0.004, z1 + 0.004, 14), z1 + 0.0006, z1]
        x = np.array([-0.0128, -0.0124, -0.0110, -0.0070, -0.0045, -0.0030, 0.0, 0.0030, 0.0045, 0.0070, 0.0110, 0.0124, 0.0128])
        y = np.array([0.0275, DECK - 0.0008, DECK, DECK, DECK - 0.0002, DECK - 0.0009, DECK - 0.0013, DECK - 0.0009, DECK - 0.0002, DECK, DECK, DECK - 0.0008, 0.0275])
        p = np.stack([np.stack([x, y - 0.0008 * (i in (0, len(z) - 1)), np.full(13, q)], 1) for i, q in enumerate(z)])
        o.add(rough(p, 0.0003, 50, 51), "bone")
    # the nut that holds the string, in its iron cheeks
    w = np.linspace(0, TAU, 25)[:-1]
    x = np.array([-0.0105, -0.0100, -0.0055, -0.0050, 0.0050, 0.0055, 0.0100, 0.0105])
    deep = (0.93, 1.0, 1.0, 0.80, 0.80, 1.0, 1.0, 0.93)
    p = np.stack([np.stack([np.full(24, q), 0.0262 + 0.0150 * k * np.sin(w), NUT_Z + 0.0150 * k * np.cos(w)], 1) for q, k in zip(x, deep)])
    c = np.array([0, 0.0262, NUT_Z])
    p = np.concatenate([[(p[0] - c) * (1, 0.03, 0.03) + c], p, [(p[-1] - c) * (1, 0.03, 0.03) + c]])
    o.add(np.concatenate([p, p[:, :1]], 1), "bone", True)
    for s in (-1, 1):
        z = np.linspace(-0.3420, -0.2180, 20)
        way = np.stack([s * (np.array([float(X_WIDE(-q)) for q in z]) + 0.0006), 0.0090 + 0.0015 * np.sin(20 * z), z], 1)
        tall = np.interp(np.linspace(0, 1, 20), (0, 0.06, 0.16, 0.30, 0.72, 0.86, 0.95, 1), (0.005, 0.014, 0.025, 0.031, 0.034, 0.026, 0.014, 0.005))
        sweep(o, way, lambda q, tall=tall: flat(tall[int(round(q * 19))], 0.0026, 0.0007), "iron", hint=(s, 0, 0))
        for i, (y, q) in enumerate(((0.0200, NUT_Z), (0.0060, -0.3280), (0.0040, -0.2320), (0.0000, -0.2920))):
            pin(o, (s * (float(X_WIDE(-q)) + 0.0018), y, q), (s, 0, 0), (0.0052, 0.0036, 0.0036, 0.0042)[i], "iron", 500 + 2 * i + s, high=0.38, square=2.4)
    # the steel: forged thick in the middle, drawn out into hooked nocks
    x = np.r_[-1.045, -1.035, -1.02, -1.005, -0.99, -0.975, -0.955, np.linspace(-0.92, 0.92, 41), 0.955, 0.975, 0.99, 1.005, 1.02, 1.035, 1.045] * PROD_HALF
    y, z = prod_way(x)
    share = abs(x) / PROD_HALF
    tall = curve((0, 0.0180), (0.3, 0.0168), (0.7, 0.0128), (0.92, 0.0100), (0.955, 0.0092), (0.975, 0.0062), (0.99, 0.0056), (1.005, 0.0066), (1.02, 0.0088), (1.035, 0.0070), (1.045, 0.0016))
    thick = curve((0, 0.0086), (0.5, 0.0074), (0.92, 0.0052), (1.0, 0.0048), (1.035, 0.0040), (1.045, 0.0014))
    hook = 0.010 * np.clip((share - 0.95) / 0.09, 0, 1) ** 1.5
    way = rough(np.stack([x, y, z - hook], 1), 0.0009, 18, 52)
    for lo, hi in ((0, 28), (27, len(x))):
        q = np.arange(lo, hi)
        sweep(o, way[q], lambda k, q=q: oval(float(tall(share[q[int(round(k * (len(q) - 1)))]])), float(thick(share[q[int(round(k * (len(q) - 1)))]])), 18, 3.0), "iron", hint=(0, 0, 1))
    # hemp that ties the steel to the wood: loops round it and through a hole in the tiller, drawn together by turns across them
    for s in (-1, 1):
        for i in range(6):
            x0, lift = s * (0.0278 + 0.0043 * i), 0.0012 * np.sin(2.1 * i + s)
            f = 0.0245 - 0.0009 * i
            way = [(x0, f + PROD_Y, -0.6610), (x0, f - 0.004 + PROD_Y, -0.6710), (x0, 0.010 + PROD_Y, -0.6745), (x0, -0.010 + PROD_Y, -0.6745), (x0, -f + 0.004 + PROD_Y, -0.6710), (x0, -f + PROD_Y, -0.6610),
                   (x0 * 0.98, -0.0150 + lift, -0.6350), (s * (0.0264 + 0.0022 * i), -0.0070 + lift, -0.6050), (s * (0.0262 + 0.0018 * i), 0.0, -0.5990), (s * (0.0264 + 0.0022 * i), 0.0070 + lift, -0.6050), (x0 * 0.98, 0.0180 + lift, -0.6350)]
            way = np.array(way)
            k = np.linspace(0, 1, len(way) + 1)
            way = np.concatenate([way, way[:1]])
            q = np.linspace(0, 1, 34)[:-1]
            way = np.stack([np.interp(q, k, way[:, j]) for j in range(3)], 1)
            way = (np.roll(way, 1, 0) + 2 * way + np.roll(way, -1, 0)) / 4
            sweep(o, way, oval(0.0024, 0.0024, 7), "hemp", hint=(1, 0, 0), closed=True)
        for i in range(4):
            w = np.linspace(0, TAU, 19)[:-1]
            way = np.stack([s * (0.0400 + 0.0130 * np.cos(w)), 0.0010 + 0.0205 * np.sin(w) * (1 - 0.06 * i), -0.6425 + 0.0046 * i + 0.0012 * np.cos(w + i)], 1)
            sweep(o, way, oval(0.0023, 0.0023, 7), "hemp", hint=(0, 0, 1), closed=True)
    # the string on the nut: twisted hemp, served with thread where the nut bites
    ends = []
    for s in (-1, 1):
        y, z = prod_way(np.array([s * 0.3400]))
        tip = np.array([s * 0.3400, y[0], z[0] + 0.0060])
        ends.append(np.array([s * 0.0600, 0.0332, float(np.interp(0.0600, (0.0100, 0.3400), (NUT_Z + 0.0085, tip[2])))]))
        way = np.stack([tip + (ends[-1] - tip) * q for q in np.linspace(0, 1, 9)])
        way[:, 1] += -0.0010 * np.sin(np.pi * np.linspace(0, 1, 9))
        sweep(o, way, oval(0.0023, 0.0023, 9), "string", hint=(0, 1, 0))
        w = np.linspace(0, TAU, 17)[:-1]
        x0 = s * 0.990 * PROD_HALF
        y, z = prod_way(np.array([x0]))
        for d in (0.0, s * 0.0026):
            sweep(o, np.stack([np.full(16, x0 + d), y[0] + 0.0076 * np.cos(w), z[0] - 0.0002 + 0.0066 * np.sin(w)], 1), oval(0.0017, 0.0017, 7), "string", hint=(1, 0, 0), closed=True)
    run = lambda x: float(np.interp(abs(x), (0.0100, 0.0600), (NUT_Z + 0.0085, ends[0][2])))                    # noqa: E731
    mid = [ends[0], (-0.0340, 0.0350, run(0.034)), (-0.0160, 0.0363, run(0.016)), (-0.0080, 0.0366, NUT_Z + 0.0110), (0, 0.0366, NUT_Z + 0.0120),
           (0.0080, 0.0366, NUT_Z + 0.0110), (0.0160, 0.0363, run(0.016)), (0.0340, 0.0350, run(0.034)), ends[1]]
    k = np.array([p[0] for p in mid])
    x = np.unique(np.r_[np.linspace(k[0], -0.02, 6), np.linspace(-0.016, 0.016, 9), np.linspace(0.02, k[-1], 6)])
    sweep(o, np.stack([x, np.interp(x, k, [p[1] for p in mid]), np.interp(x, k, [p[2] for p in mid])], 1), oval(0.0029, 0.0029, 9), "served", hint=(0, 1, 0))
    # the stirrup for the foot, hanging a little in its eyes
    w = np.linspace(0, np.pi, 17)
    x, f = 0.0370 * np.cos(w), np.sin(w) ** 0.72
    way = np.stack([x, 0.0010 - 0.0090 * f, -0.9560 - 0.0490 * f], 1)
    way = np.concatenate([[(0.0225, 0.0040, -0.9340), (0.0330, 0.0030, -0.9420)], way, [(-0.0330, 0.0030, -0.9420), (-0.0225, 0.0040, -0.9340)]])
    sweep(o, rough(way, 0.0008, 40, 54), lambda q: oval(0.0072 + 0.0024 * np.sin(np.pi * q) ** 4, 0.0056, 14, 2.6), "iron", hint=(0, 1, 0))
    band = np.array([-0.9200, -0.9206, -0.9240, -0.9420, -0.9454, -0.9460])
    for i, q in enumerate(band[:1]):
        rows = []
        for j, z in enumerate(band):
            r = ring(z)
            c = r.mean(0)
            grow = (0.2, 1.5, 2.4, 2.4, 1.5, 0.2)[j] / 1000
            d = (r - c) / np.linalg.norm(r - c, axis=1)[:, None]
            rows.append(np.concatenate([r + d * grow, np.full((32, 1), z)], 1))
        p = rough(np.stack(rows), 0.0005, 60, 55)
        o.add(np.concatenate([p, p[:, :1]], 1), "iron", True)
    for s in (-1, 1):
        pin(o, (s * 0.0228, 0.0040, -0.9330), (s, 0, 0), 0.0062, "iron", 520 + s, high=0.45, square=2.3)
    # the grip behind the trigger, raked back
    gy = np.array([-0.030, -0.054, -0.086, -0.120, -0.152, -0.169, -0.175])
    gr = np.array([(0.0190, 0.0290), (0.0165, 0.0225), (0.0158, 0.0195), (0.0168, 0.0208), (0.0162, 0.0200), (0.0172, 0.0215), (0.0120, 0.0160)])
    y = np.r_[np.linspace(-0.030, -0.152, 22), -0.158, -0.164, -0.169, -0.1725, -0.175]
    sweep(o, np.stack([0 * y, y, -0.352 - 0.42 * (y + 0.030)], 1), lambda q: oval(float(np.interp(-y[int(round(q * (len(y) - 1)))], -gy, gr[:, 0])), float(np.interp(-y[int(round(q * (len(y) - 1)))], -gy, gr[:, 1])), 26, 2.1), "handle", hint=(0, 0, 1))
    way = swept([(0, 0, -0.036, -0.418), (0.4, 0, -0.062, -0.420), (0.75, 0, -0.084, -0.427), (1, 0, -0.100, -0.439)], np.linspace(0, 1, 13))
    size = curve((0, 0.0058), (0.5, 0.0052), (0.85, 0.0044), (1.0, 0.0034))
    sweep(o, rough(way, 0.0004, 60, 56), lambda q: oval(0.0043, float(size(q)), 12, 3.0), "iron", hint=(0, 0, 1))
    way = [(0.0, -0.0425, -0.4600), (0.0, -0.0440, -0.4100), (0.0, -0.0440, -0.3990)]
    sweep(o, np.array(way), flat(0.0190, 0.0030, 0.0008), "iron", hint=(0, -1, 0))                       # the plate the trigger comes through
    # the end plate, and the boss the crank turns on
    rows = []
    for z, k in ((-0.1605, 1.02), (-0.1600, 1.09), (-0.1530, 1.10), (-0.1505, 1.03), (-0.1500, 0.80), (-0.1500, 0.03)):
        r = oval(0.0205, 0.0330, 28, 3.2) * k + (0, -0.0080)
        rows.append(np.concatenate([r, np.full((28, 1), z)], 1))
    p = np.stack(rows)
    p[:-2] = rough(p[:-2], 0.0004, 70, 57)
    o.add(np.concatenate([p, p[:, :1]], 1), "iron", True)
    for i, y in enumerate((-0.031, 0.015)):
        pin(o, (0.001 * i, y, -0.1502), (0, 0, 1), 0.0045, "iron", 530 + i, high=0.35)
    w = np.linspace(0, TAU, 25)
    rows = [np.stack([np.full(25, -0.0260 - h), r * np.sin(w), -0.20 + r * np.cos(w)], 1) for h, r in ((-0.004, 0.0225), (0.0070, 0.0225), (0.0083, 0.0215), (0.0092, 0.0190), (0.0100, 0.0145), (0.0112, 0.0138), (0.0245, 0.0138), (0.0258, 0.0126), (0.0260, 0.0100), (0.0260, 0.0004))]
    o.add(rough(np.stack(rows), 0.0003, 80, 58), "iron", True)
    return o


def crossbow_paint() -> dict:
    def walnut(t):
        P = t.P
        z = P[:, 2]
        hand = np.maximum(sm(-0.24, -0.18, z) * 0.6, np.exp(-((z + 0.52) / 0.07) ** 2) * sm(0.02, -0.01, P[:, 1]))
        along_z(t, lambda q: wood(q, "#5f4732", "#2f2015", hand, 1.1, f32(0 * z, 0 * z - 0.03), 900, 12))
        q = fbm(t.Q * np.array([1, 1, 0.35], np.float32), 42, 4, 901)
        t.mix("#19120d", 0.55 * sm(0.48, 0.70, q))
        ding = sm(0.20, 0.08, cells(t.Q, np.full(3, 85.0), 902)[0]) * sm(0.52, 0.62, value(t.Q, 30, 903))
        t.h -= 0.0007 * ding
        t.mix("#7a6146", 0.30 * ding)
        t.mul(1 - 0.5 * np.exp(-((abs(P[:, 0]) - 0.0133) / 0.0007) ** 2) * (P[:, 1] > 0.027) * (z < -0.288))               # the joint round the antler
        rust(t, 0.32 * np.exp(-((z + 0.215) / 0.010) ** 2), 0.5, 905)

    def handle(t):
        y = t.P[:, 1]
        wood(t, "#5a432f", "#2c1e14", 0.95 * sm(-0.045, -0.065, y) * sm(-0.172, -0.150, y) + 0.2, 0.8, f32(0 * y, -0.352 - 0.42 * (y + 0.030)), 910, 4)

    def bone(t):
        P, Q = t.P, t.Q
        S = Q * np.array([1, 1, 0.14], np.float32)
        big, fine = fbm(Q, 55, 4, 921), fbm(S, 700, 3, 922)
        t.col[:] = lerp(rgb("#6e614a"), rgb("#a4967a"), (0.55 * big + 0.45 * fine)[:, None])
        pore = sm(0.62, 0.74, fbm(S, 1400, 2, 923))
        t.mul(1 - 0.40 * pore)
        crack = sm(0.022, 0.0, abs(value(S * np.array([1, 1, 0.6], np.float32), 210, 924) - 0.5)) * sm(0.50, 0.62, value(Q, 38, 925))
        t.h -= 0.00025 * crack + 0.00004 * pore
        t.mul(1 - 0.60 * crack)
        # what the maker scratched into it and rubbed with soot: two lines along the edges, rings with a dot in the middle
        x, z = abs(P[:, 0]), P[:, 2]
        top = (P[:, 1] > 0.0320) * (z < -0.287)
        cut = np.maximum(np.exp(-((x - 0.0104) / 0.00022) ** 2), np.exp(-((x - 0.0096) / 0.00016) ** 2))
        c = (z / 0.0105) % 1.0 - 0.5
        some = value(f32(np.floor(z / 0.0105), 0 * z, 0 * z), 0.71, 926) > 0.36
        r = np.hypot(x - 0.0072, c * 0.0105)
        cut = np.maximum(cut, some * np.maximum(np.exp(-((r - 0.0017) / 0.00020) ** 2), sm(0.0006, 0.0003, r)))
        cut = cut * top * sm(0.30, 0.45, fbm(Q, 130, 3, 927))
        t.h -= 0.00018 * cut
        t.mix("#1c1611", 0.80 * cut)
        worn = sm(0.0042, 0.0020, x) * top
        t.mix("#3c3225", 0.55 * worn * (0.6 + 0.6 * big))
        t.mix("#2a2119", 0.50 * sm(0.52, 0.72, fbm(Q, 34, 4, 928)))
        t.rough[:] = 0.52 - 0.14 * worn + 0.12 * fine
        t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))

    def irons(t):
        P = t.P
        x = abs(P[:, 0])
        steel = (x > 0.0285) * (P[:, 2] < -0.56) * (P[:, 2] > -0.70)
        iron(t, 0.20 + 0.16 * sm(0.24, 0.32, x) * steel, 1.0, seed=930)
        scratch = sm(0.05, 0.0, abs(value(f32(P[:, 0] * 22, P[:, 1] * 620, P[:, 2] * 40), 1.0, 931) - 0.5)) * steel * sm(0.45, 0.60, value(t.Q, 36, 932))
        t.mix("#7d766c", 0.35 * scratch)
        foot = sm(-0.985, -1.000, P[:, 2])                                       # the foot has rubbed the stirrup bright
        t.mix("#7d766c", 0.45 * foot * sm(0.35, 0.65, fbm(t.Q, 180, 3, 933)))
        t.rough[:] = lerp(t.rough, 0.42, 0.6 * foot)
    return {"walnut": walnut, "handle": handle, "bone": bone, "iron": irons, "hemp": lambda t: rope(t, 0.0048, "#2f281e", "#665a45", 940), "string": lambda t: rope(t, 0.0044, "#37301f", "#7b6d53", 950),
            "served": lambda t: thread(t, t.P[:, 0], 0.0009, seed=960)}


# ----------------------------------------------------------------------------------------------- the bolt

def bolt() -> Pieces:
    o = Pieces()
    z = np.array([-0.1200, -0.1205, -0.1230, -0.1340, -0.1440, -0.1490, -0.1540, -0.1660, -0.1790, -0.1890, -0.1930, -0.1936])
    r = curve((-0.1936, 0.0002), (-0.1930, 0.0010), (-0.1890, 0.0028), (-0.1790, 0.0060), (-0.1660, 0.0088), (-0.1540, 0.0098), (-0.1490, 0.0088), (-0.1440, 0.0080), (-0.1340, 0.0084), (-0.1230, 0.0092), (-0.1205, 0.0090), (-0.1200, 0.0070))
    sweep(o, rough(np.stack([0 * z, 0 * z, z], 1), 0.0002, 90, 60), lambda q: oval(float(r(z[int(round(q * 11))])), float(r(z[int(round(q * 11))])), 16, 2.0 + 3.0 * float(np.clip((q - 0.35) * 5, 0, 1))), "iron", hint=(0.7, 0.7, 0))
    s = curve((-0.1240, 0.0070), (-0.05, 0.0079), (0.06, 0.0080), (0.165, 0.0074), (0.1800, 0.0070), (0.1810, 0.0055))
    for z0, z1, n in ((-0.1240, 0.0300, 8), (0.0300, 0.1810, 10)):
        q = np.linspace(z0, z1, n) if z1 < 0.1 else np.r_[np.linspace(z0, 0.1760, n - 2), 0.1800, 0.1810]
        way = np.stack([0.0010 * np.sin(11 * q), 0.0007 * np.sin(9 * q + 1), q], 1)
        sweep(o, way, lambda k, q=q: oval(float(s(q[int(round(k * (len(q) - 1)))])), float(s(q[int(round(k * (len(q) - 1)))])), 16), "ash", hint=(0, 1, 0))
    for side in (-1, 1):                                                        # two vanes of stiff leather, let into the shaft and bound
        z = np.linspace(0.0760, 0.1720, 24)
        k = (z - z[0]) / (z[-1] - z[0])
        high = 0.0222 * np.interp(k, (0, 0.10, 0.45, 0.85, 1.0), (0.06, 0.30, 0.80, 1.0, 0.86)) * (1 - 0.10 * np.clip(np.sin(31 * k + side), 0, 1) ** 6)
        rows = []
        for q, w in ((0.0, 0.0011), (0.35, 0.0010), (0.75, 0.0009), (0.985, 0.0007), (1.0, 0.0), (0.985, -0.0007), (0.75, -0.0009), (0.35, -0.0010), (0.0, -0.0011)):
            rows.append(np.stack([side * (0.0070 + high * q), w + 0.0022 * np.sin(5 * k + 1.5 * side) * q ** 2, z + 0.004 * q * k], 1))
        o.add(np.stack(rows, 1), "vane", False)
    for z0, z1 in ((0.0640, 0.0790), (0.1725, 0.1775)):
        z = np.array([z0, z0 + 0.001, (z0 + z1) / 2, z1 - 0.001, z1])
        sweep(o, np.stack([0.0010 * np.sin(11 * z), 0.0007 * np.sin(9 * z + 1), z], 1), lambda q: oval(1, 1, 16) * (0.0081, 0.0088, 0.0089, 0.0088, 0.0081)[int(round(q * 4))], "thread", hint=(0, 1, 0), caps=False)
    return o


def bolt_paint() -> dict:
    def vane(t):
        P, Q = t.P, t.Q
        big, fine = fbm(Q, 90, 3, 1001), fbm(Q, 600, 3, 1002)
        t.col[:] = lerp(rgb("#33261b"), rgb("#6a543c"), (0.6 * big + 0.4 * fine)[:, None])
        d1, d2 = cells(Q, np.full(3, 800.0), 1003)
        t.h += 0.00006 * sm(0, 0.25, d2 - d1) + 0.00012 * (big - 0.5)
        t.mix("#8a7354", 0.45 * sm(0.0265, 0.0288, abs(P[:, 0])))
        t.rough[:] = 0.78
        t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))

    def ash(t):
        along_z(t, lambda q: wood(q, "#846d50", "#4c3b2a", 0.4, 0.8, seed=1010, cracks=5))
        t.mix("#201812", 0.50 * sm(0.5, 0.7, fbm(t.Q, 38, 3, 1011)))
        t.mix("#2a100c", 0.70 * sm(-0.075, -0.115, t.P[:, 2] + 0.05 * (fbm(t.Q, 60, 3, 1012) - 0.5)))
    return {"iron": lambda t: iron(t, 0.32, 1.1, seed=1020), "vane": vane, "ash": ash, "thread": lambda t: thread(t, t.P[:, 2], 0.0009, seed=1030)}


PAINT = {"bow": bow_paint, "arrow": arrow_paint, "crossbow": crossbow_paint, "bolt": bolt_paint}
