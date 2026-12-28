"""Colour, relief, roughness and class mask of the player's arms, painted per texel. The hand is painted in the T-pose of the base mesh, where its creases,
veins and nails are easy to place; the cloth on the flat piece, before it fell into folds. Everything is in metres of life."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "people"))
import paint as people  # noqa: E402
from base import FINGERS  # noqa: E402
from noise3 import cells, fbm, lerp, value  # noqa: E402

rgb, sm, lines = people.rgb, people.sm, people.lines
WOOL = {"colour": ["#3d362b", "#4d4335"], "thread": 0.0026, "tone": 1.0, "wear": 1.0}
SKIN_SATURATION = 0.57
WOOL_GAIN = 4.65            # what brings its paint to the tone all wool of the game has by day (master_skin, mask.r)
LINEN = {"colour": ["#6f6653", "#857b66"], "thread": 0.0013, "tone": 1.2, "wear": 1.4}


class Texels(people.Texels):
    """The texels of one part. `at`: places in metres of life for the slopes; `P`: where it is painted; `B`: baked normals (tangent space)."""

    def __init__(self, done, at, P, N, ao, B) -> None:
        ys, xs = np.nonzero(done)
        b = np.s_[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
        self.box, self.s = b, done[b]
        s = self.s
        self.grid = at[b]
        self.pos, self.P, self.N = self.grid[s], P[b][s], N[b][s]
        self.ao = ao[b][s].clip(0, 1)
        self.B = B[b][s]
        yy, xx = np.nonzero(s)
        self.yy, self.xx = yy + ys.min(), xx + xs.min()
        self.n, self.stature = len(self.P), 1.0
        self.Q = self.P.astype(np.float32)
        self.col = np.zeros((self.n, 3), np.float32)
        self.h = np.zeros(self.n, np.float32)
        self.rough = np.full(self.n, 0.9, np.float32)
        self.mask = np.zeros((self.n, 4), np.float32)
        self.mask[:, 3] = 0.5


def seg(p, a, b) -> tuple:
    """Share along a-b and distance from it."""
    d = b - a
    t = ((p - a) @ d) / (d @ d)
    return t, np.linalg.norm(p - a - np.clip(t, 0, 1)[:, None] * d, axis=1)


def hand(t, J: dict, nails: dict) -> None:
    """`J`: joints of the T-pose by name; `nails`: per finger (centre, across, along, out, half width, half length)."""
    P, Q, N, ao, n = t.P.astype(np.float32), t.Q, t.N, t.ao, t.n
    x, y, z = P.T
    up = N[:, 2]                                   # back of the hand +, palm -
    back, palm = sm(-0.05, 0.45, up), sm(0.05, -0.45, up)
    wrist = J["hand"][0]
    big, mid, fine = fbm(Q, 14, 3, 5), fbm(Q, 55, 4, 9), fbm(Q, 420, 3, 11)
    t.col[:] = lerp(rgb("#6b4f40"), rgb("#826352"), (0.55 * big + 0.45 * mid)[:, None])
    t.mul(0.88 + 0.24 * fine)
    # blood under thin skin: knuckles, fingertips and the ball of the thumb are redder, the back between them paler
    joint = np.zeros(n, np.float32)
    for f in FINGERS:
        for k in (1, 2, 3):
            p = J[f"{f}_0{k}"]
            r = {1: 0.0115, 2: 0.0085, 3: 0.0070}[k] * (1.25 if f == "thumb" else 1.0)
            joint = np.maximum(joint, np.exp(-(((P - p) ** 2).sum(1) - 0.0 * r) / (r * 1.25) ** 2 * 0.5) * (1.0 if k < 3 else 0.7))
    tip = np.zeros(n, np.float32)
    for f in FINGERS:
        tip = np.maximum(tip, np.exp(-((P - J[f"{f}_04_leaf"]) ** 2).sum(1) / 0.011 ** 2))
    red = np.clip(0.85 * joint * back + 0.65 * tip + 0.5 * palm * sm(0.35, 0.7, fbm(Q, 60, 3, 12)), 0, 1)
    t.mul(1 + (red * (0.6 + 0.8 * mid))[:, None] * np.array([0.13, -0.10, -0.13], np.float32))
    t.mul(1 + 0.10 * (palm * (1 - red))[:, None] * np.array([1.0, 0.8, 0.6], np.float32))
    # the net of fine lines: lozenges on the back, stretched across the fingers; ridges on the pads
    d1, d2 = cells(Q * np.array([1.0, 0.72, 0.72], np.float32), np.full(3, 900.0), 6)
    net = sm(0.16, 0.0, d2 - d1)
    e1, e2 = cells(Q, np.full(3, 330.0), 7)
    coarse = sm(0.10, 0.0, e2 - e1) * (0.4 + 0.9 * sm(0.4, 0.7, value(Q, 70, 14)))
    t.h -= (0.000075 * net + 0.00011 * coarse) * (0.35 + 0.65 * back)
    t.h += 0.00010 * (fine - 0.5) + 0.00035 * (fbm(Q, 130, 3, 15) - 0.5) * back
    wr = np.zeros(n, np.float32)
    # knuckle creases: bundles of lines across every finger joint, deep in the middle; single folds on the palm side
    for f in FINGERS:
        chain = [J[f"{f}_0{k}"] for k in (1, 2, 3)] + [J[f"{f}_04_leaf"]]
        for k in (1, 2, 3):
            a, c = chain[k - 1], chain[k]
            d = (c - a) / np.linalg.norm(c - a)
            q = (P - a) @ d
            off = np.linalg.norm(P - a - q[:, None] * d, axis=1)
            on = sm(0.017, 0.012, off)
            wide = (0.0085, 0.0070, 0.0042)[k - 1]
            bend = 0.0016 * np.sin(np.linspace(0, 1, 1)[0] + (y - a[1]) * 420 + k) * 0.6 + 0.0011 * (value(Q, 190, 20 + k) - 0.5) * 2
            env = np.exp(-(q / wide) ** 2) * on
            pitch = (0.0027, 0.0021, 0.0015)[k - 1]
            wr += env * back * lines((q + bend) / pitch, 0.42) * (0.55 + 0.9 * value(Q, 160, 30 + k)) * (0.55 if k == 1 else 1.0)
            t.h += 0.00045 * env * back * (0.4 + 0.8 * value(Q, 240, 33 + k)) * (1.0 if k == 2 else 0.6)              # loose skin over the joint
            if k > 1 or f == "thumb":
                for s in ((-0.0009, 0.0013) if k == 2 else (0.0,)):
                    wr += (0.35 if f == "thumb" else 0.9) * np.exp(-((q - s + 1.2 * bend) / 0.00055) ** 2) * on * palm ** 2 * (0.35 + 0.85 * value(Q, 210, 36 + k))
            else:
                wr += 1.1 * np.exp(-((q - 0.021 + 0.5 * bend) / 0.0006) ** 2) * on * palm                   # where the finger meets the palm
    # the three great lines of the palm and its small ones
    pal = palm * sm(wrist + 0.012, wrist + 0.024, x) * sm(J["middle_01"][0] + 0.012, J["middle_01"][0], x)
    i1, p1, th = J["index_01"], J["pinky_01"], J["thumb_02"]
    s = (y - i1[1]) / (p1[1] - i1[1])                                         # 0 at the index, 1 at the little finger
    back_x = i1[0] - x
    jit = 0.0016 * (fbm(Q, 45, 3, 41) - 0.5)
    for c0, c1, c2, w in ((0.004, 0.004, 0.012, 1.0), (0.022, 0.020, 0.010, 1.0)):
        wr += w * 1.2 * np.exp(-((back_x - (c0 + c1 * (1 - s) * (1 if c0 < 0.01 else -0.6) + c2 * (s - 0.5) ** 2) + jit) / 0.00075) ** 2) * pal * sm(-0.05, 0.12, s if c0 < 0.01 else 1 - s)
    r = np.hypot(x - (th[0] - 0.018), (y - th[1]))
    wr += 1.2 * np.exp(-((r - 0.040 + 2 * jit) / 0.0008) ** 2) * pal * sm(0.0, 0.02, back_x)
    wr += pal * lines((x * 0.6 + y * 0.8) / 0.0075 + 1.6 * value(Q, 60, 42), 0.10) * sm(0.5, 0.75, value(Q, 80, 43)) * 0.7
    cuff = np.exp(-((x - wrist - 0.001 + jit) / 0.0008) ** 2) + 0.8 * np.exp(-((x - wrist + 0.006 + jit) / 0.0007) ** 2)
    wr += cuff * palm * 0.9
    wr = np.clip(wr, 0, 1.4)
    t.h -= 0.00055 * wr
    t.mul(1 - 0.16 * np.clip(wr, 0, 1))
    # veins and tendons on the back
    v = abs(value(Q, [22, 52, 26], 41) + 0.10 * (value(Q, 90, 44) - 0.5) - 0.5)
    vein = sm(0.085, 0.0, v) * back * sm(wrist - 0.045, wrist - 0.02, x) * sm(J["middle_01"][0] + 0.004, J["middle_01"][0] - 0.018, x) * sm(0.35, 0.55, value(Q, 22, 45))
    t.h += 0.0010 * vein
    t.mul(1 - vein[:, None] * np.array([0.10, 0.03, 0.0], np.float32))
    ten = np.zeros(n, np.float32)
    for f in FINGERS[:4]:
        q, off = seg(P, J["hand"] + np.array([0.012, 0, 0.012]), J[f"{f}_01"] + np.array([0, 0, 0.009]))
        ten = np.maximum(ten, np.exp(-(abs(y - (J["hand"][1] + q * (J[f"{f}_01"][1] - J["hand"][1]))) / 0.0024) ** 2) * sm(0.25, 0.6, q) * sm(1.05, 0.85, q))
    t.h += 0.0009 * ten * back
    t.mul(1 + 0.06 * (ten * back)[:, None])
    # hard skin on the pads of a hand that holds tools
    pad = np.zeros(n, np.float32)
    for f in FINGERS[:4]:
        pad = np.maximum(pad, np.exp(-((P - J[f"{f}_01"] - np.array([-0.002, 0, -0.012])) ** 2).sum(1) / 0.0085 ** 2))
    pad *= palm * (0.7 + 0.5 * mid)
    t.mix("#8d7253", 0.40 * pad)
    t.h += 0.0006 * pad
    # old scars, a fresh scratch, chilblains
    rng = np.random.default_rng(12)
    for k in range(9):
        c = np.array([rng.uniform(wrist + 0.01, J["middle_01"][0] + 0.03), rng.uniform(J["pinky_01"][1], J["index_01"][1]), z.max()]) if J["pinky_01"][1] < J["index_01"][1] else \
            np.array([rng.uniform(wrist + 0.01, J["middle_01"][0] + 0.03), rng.uniform(J["index_01"][1], J["pinky_01"][1]), z.max()])
        a, ln = rng.uniform(0, np.pi), rng.uniform(0.005, 0.016)
        u, w = (x - c[0]) * np.cos(a) + (y - c[1]) * np.sin(a), -(x - c[0]) * np.sin(a) + (y - c[1]) * np.cos(a) + 0.0012 * (value(Q, 150, 50 + k) - 0.5)
        on = sm(1.0, 0.7, abs(u) / ln) * np.exp(-(w / (0.00055 if k > 2 else 0.0008)) ** 2) * back
        if k < 6:
            t.mix("#9a7d6b", 0.45 * on)
            t.h += 0.00012 * on
        else:
            t.mix("#2c0f0b", 0.75 * on * sm(0.25, 0.55, value(Q, 900, 57)))
            t.h += 0.00025 * on
    freck = sm(0.70, 0.86, value(Q, 420, 61)) * sm(0.45, 0.7, big) * back
    t.mul(1 - 0.20 * freck[:, None] * np.array([0.6, 1, 1.1], np.float32))
    # dirt: earth in every line, smears, soot on fingertips and pads
    low = np.clip((0.35 + 0.75 * sm(0.35, 0.65, fbm(Q, 55, 3, 76))) * np.clip(wr, 0, 1) + 0.50 * net + 0.45 * coarse, 0, 1)
    smear = sm(0.46, 0.72, fbm(Q, 34, 4, 77)) * 0.60 + sm(0.52, 0.74, fbm(Q, 120, 3, 78)) * 0.40
    worked = np.clip(0.55 * tip + 0.45 * palm + 0.35 * sm(0.020, 0.0, abs(x - J["index_03"][0])), 0, 1)
    dirt = np.clip(low * (0.42 + 0.45 * smear + 0.3 * worked) + smear * (0.34 + 0.40 * worked) + 0.45 * sm(0.75, 0.35, ao), 0, 0.88)
    t.mix("#241a13", 0.74 * dirt)
    t.h += 0.00012 * smear * fine
    t.rough[:] = 0.60 + 0.14 * mid + 0.20 * dirt - 0.06 * red - 0.05 * pad
    # nails: thick, ridged, broken at the edge, black below it
    for f, (c, s_, d_, o_, hw, hl) in nails.items():
        q = P - c
        a, b, far = (q @ s_) / hw, (q @ d_) / hl, q @ o_
        near = (far > -0.006) & (N @ o_ > 0.15)
        rag = 0.10 * (value(Q, 900, 90) - 0.5) + 0.06 * (value(Q, 300, 91) - 0.5)
        e = (abs(a) ** 2.6 + abs(np.where(b > 0, b * 0.96, b)) ** 2.4) ** (1 / 2.5)
        plate = sm(1.0, 0.93, e) * near
        rim = np.exp(-((e - 1.02) / 0.055) ** 2) * near * (0.25 + 0.75 * sm(0.35, 0.65, value(Q, 420, 95)))
        fold = np.exp(-((e - 1.22) / 0.13) ** 2) * near * (b < 0.55)                       # the skin heaped up round it
        free = plate * sm(0.62, 0.72, b + rag)                                              # past the flesh the nail stands free
        moon = plate * sm(-0.55, -0.72, b + 0.25 * a * a)
        ridge = value(np.stack([a * 9, 0 * a, 0 * a + hw * 900], 1).astype(np.float32), 1, 93)
        t.col[:] = lerp(t.col, (rgb("#8b6f5c") * (0.80 + 0.30 * ridge)[:, None]).astype(np.float32), (plate * 0.80)[:, None])
        t.mix("#a08d7a", 0.45 * moon)
        t.mix("#7c6f58", 0.65 * free)
        t.mix("#0f0a07", np.clip(0.85 * plate * np.exp(-((b + rag - 0.66) / 0.085) ** 2) + 0.55 * free * sm(0.35, 0.75, value(Q, 700, 94)) + 0.62 * rim, 0, 0.92))
        t.h += -0.00035 * rim + 0.00030 * fold + 0.00006 * plate * (ridge - 0.5) - 0.00025 * plate * sm(0.97, 1.02, b + 2 * rag)
        t.mix("#7a4c3e", 0.35 * fold)
        t.rough[:] = np.where(plate > 0.5, 0.44 + 0.22 * free + 0.12 * ridge, t.rough)
    t.mul(0.66 + 0.34 * sm(0.05, 0.75, ao))
    # flushed skin stays skin: from a saturation of 0.62 up (of the linear channels) the day treatment of master_skin takes paint for blood and leaves it red
    lin = t.col.clip(0, 1) ** 2.2
    top = lin.max(1)
    much = (top - lin.min(1)) / np.maximum(top, 1e-5)
    k = np.minimum(1.0, SKIN_SATURATION / np.maximum(much, 1e-5))
    t.col[:] = (top[:, None] - (top[:, None] - lin) * k[:, None]) ** (1 / 2.2)
    t.mask[:, 1] = 1.0


def painter(dense: dict, size: int):
    """The people's own painter, for its wool and linen."""
    p = people.Painter.__new__(people.Painter)
    p.rec, p.S, p.dense = {"garments": []}, size, dense
    p.garment = {"wool": WOOL, "cuff": WOOL, "linen": LINEN}
    p.mat = {"wool": "wool", "cuff": "wool", "linen": "linen"}
    p.hem, p.belt = 0.0, 0.0
    p.P = type("Nobody", (), {"stature": 1.0, "z": staticmethod(lambda q: q), "x": staticmethod(lambda q: q), "head": {}})()
    return p


def stitches(t, u, v, pitch, long, thick, colour, much=0.8) -> None:
    """A row of stitches along u at v = 0 (metres)."""
    k = np.floor(u / pitch)
    j = value(np.stack([k, 0 * k, 0 * k], 1).astype(np.float32) * 7.31, 1, 17)
    q = (u / pitch - k - 0.5) * pitch + 0.0012 * (j - 0.5)
    on = sm(long / 2 + 0.0004, long / 2 - 0.0004, abs(q)) * sm(thick, thick * 0.45, abs(v - 0.0016 * (j - 0.5) - 0.12 * q))
    hole = np.exp(-(((abs(q) - long / 2) / 0.0007) ** 2 + (v / 0.0009) ** 2))
    t.mix(colour, much * on)
    t.mul(1 - 0.6 * hole)
    t.h += 0.00045 * on - 0.0004 * hole


def wool(t, p, name: str, wide: float, long: float) -> None:
    """`P`: across (0..wide), along (0..long; at the shoulder / inside the sleeve), 0."""
    p.cloth(t, name)
    t.mask[:, 0] = WOOL_GAIN / 6                                             # (one cloth: the dark inside of the cuff must not lift it)
    u, v = t.P[:, 0], t.P[:, 1]
    Q, ao = t.Q, t.ao
    side = np.minimum(u, wide - u)                                          # the seam below the arm, felled and stitched
    t.h += 0.00025 * sm(0.0072, 0.0042, side) - 0.0004 * np.exp(-(side / 0.0007) ** 2)
    t.mul(1 - 0.45 * np.exp(-(side / 0.0011) ** 2))
    stitches(t, v, side - 0.0046, 0.0075, 0.0045, 0.0007, "#7d7059", 0.65)
    if name == "wool":
        # a patch on the forearm, darned moth holes, mud thrown up, wax and grease towards the hand
        cx, cy, hw, hh, a = wide * 0.47, long * 0.74, 0.034, 0.045, 0.14
        x, y = (u - cx) * np.cos(a) + (v - cy) * np.sin(a), -(u - cx) * np.sin(a) + (v - cy) * np.cos(a)
        d = np.maximum(abs(x) - hw, abs(y) - hh) + 0.004 * (value(Q, 70, 7) - 0.5)
        on = sm(0.0008, -0.0008, d)
        t.col[:] = lerp(t.col, t.col * np.array([1.28, 1.20, 1.08], np.float32), on[:, None])
        t.h += 0.0010 * on
        t.mul(1 - 0.55 * np.exp(-(d / 0.0011) ** 2))
        flat = abs(x) / hw > abs(y) / hh
        inner = d + 0.0036
        for k, w in ((flat, y), (~flat, x)):
            m = t.mask.copy()
            c, h = t.col.copy(), t.h.copy()
            stitches(t, w, inner, 0.0070, 0.0040, 0.0008, "#8a7c62", 0.8)
            t.col[~k], t.h[~k], t.mask[:] = c[~k], h[~k], m
        near = sm(long * 0.55, long, v)
        soil = sm(0.46, 0.70, fbm(Q, 22, 4, 121)) * (0.35 + 0.75 * near)
        t.mix("#1f1812", 0.42 * soil)
        d1, _ = cells(Q + 0.004 * (value(Q, 140, 126)[:, None] - 0.5), np.full(3, 95.0), 122)
        wax = sm(0.20, 0.14, d1) * near * sm(0.60, 0.68, value(Q, 24, 123))          # tallow dripped from candles
        t.mix("#7a7058", 0.45 * wax)
        t.h += 0.0009 * wax
        t.rough[:] = np.where(wax > 0.5, 0.55, t.rough)
    else:
        edge = long * 0.905 - v                                              # the hem of the turned-back end, rubbed bare
        stitches(t, u, edge - 0.009, 0.0080, 0.0042, 0.0008, "#85775d", 0.75)
        rub = np.exp(-(edge / 0.0035) ** 2) + np.exp(-((v - long * 0.42) / 0.006) ** 2)
        t.col[:] = lerp(t.col, t.col * 1.30 + 0.015, np.clip(rub * (0.4 + 0.7 * fbm(Q, 300, 2, 126)), 0, 0.8)[:, None])
        t.mix("#1f1812", 0.40 * sm(0.44, 0.70, fbm(Q, 26, 4, 127)))
        t.mul(0.55 + 0.45 * sm(0.0, long * 0.28, v))                         # dark inside


def shirt(t, p, wide: float, long: float) -> None:
    p.cloth(t, "linen")
    u, v = t.P[:, 0], t.P[:, 1]
    Q = t.Q
    end = long * 0.83
    stitches(t, u, v - (end - 0.0075), 0.0052, 0.0030, 0.0005, "#a39a83", 0.6)
    grime = sm(end - 0.022, end, v + 0.008 * (fbm(Q, 60, 3, 131) - 0.5)) * (0.45 + 0.6 * fbm(Q, 34, 3, 132))
    t.mix("#33291e", np.clip(0.85 * grime, 0, 0.8))
    t.mix("#1d1611", 0.5 * sm(0.60, 0.74, fbm(Q, 40, 4, 133)))
    t.mul(0.50 + 0.50 * sm(0.0, long * 0.45, v))
