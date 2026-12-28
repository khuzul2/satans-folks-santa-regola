"""What the left hand holds besides the lantern: a torch of rags and pitch on a split stave, and a buckler of poplar boards under oxhide. The torch stands along
y, the shield faces -z with its grip bar at the origin. The grips and the flame's place stay where the hands and the light know them."""
import numpy as np

from finish import f32, iron, rust, wood
from colour import cells, fbm, lerp, rgb, sm, value
from wrought import TAU, Pieces, curve, flat, loft, oval, pin, rough, sweep

# ----------------------------------------------------------------------------------------------- the torch

lean = lambda y: 0.060 * ((np.asarray(y) + 0.162) / 0.648)                                 # noqa: E731
HEAD = curve((0.2720, 0.0225), (0.2800, 0.0300), (0.2950, 0.0370), (0.3200, 0.0430), (0.3600, 0.0480), (0.4000, 0.0480), (0.4350, 0.0435), (0.4600, 0.0350), (0.4760, 0.0230), (0.4840, 0.0100), (0.4860, 0.0006))
WRAP = 0.0290                      # one turn of rag


def rags(y: float, a: np.ndarray) -> np.ndarray:
    """How far the bundle stands out at height y: strips of cloth wound over each other, creased and lumpy."""
    s = (y / WRAP - a / TAU + 0.10 * np.sin(2 * a + 1.0) + 0.05 * np.sin(5 * a + 90 * y)) % 1.0
    lap = 0.0042 * np.minimum(s / 0.86, 1) ** 0.6 * np.clip((1 - s) / 0.12, 0, 1)
    crease = 0.0011 * np.sin(9 * a + 160 * y + 2 * np.sin(3 * a)) + 0.0009 * np.sin(17 * a - 240 * y)
    lump = 0.0030 * np.sin(2 * a + 30 * y) + 0.0022 * np.sin(3 * a - 47 * y + 1)
    fade = np.clip((0.4840 - y) / 0.02, 0, 1) * np.clip((y - 0.2700) / 0.015, 0, 1)
    return HEAD(y) + (lap - 0.0030 + crease + lump) * fade


def torch() -> Pieces:
    o = Pieces()
    n = 26
    a = np.arange(n) / n * TAU
    r = curve((-0.1636, 0.0150), (-0.1610, 0.0186), (-0.1500, 0.0196), (-0.1300, 0.0188), (-0.0800, 0.0181), (0.0, 0.0181), (0.0600, 0.0194), (0.1000, 0.0204), (0.2000, 0.0212), (0.2900, 0.0220))      # whittled down where the fist closes

    def stave(y: float) -> np.ndarray:
        c = np.stack([np.cos(a), 0.96 * np.sin(a)], 1)
        flatter = 1 - 0.060 * np.exp(-(np.angle(np.exp(1j * (a - 2.2))) / 0.55) ** 2) * np.clip((abs(y - 0.01) - 0.055) / 0.04, 0, 1)            # one side was split off, not where the hand closes
        return c * (r(y) * flatter * (1 + 0.012 * np.sin(3 * a + 26 * y) + 0.008 * np.sin(7 * a - 41 * y)))[:, None]
    for lo, hi, m in ((-0.1636, 0.0700, 26), (0.0700, 0.2950, 22)):
        ys = np.unique(np.r_[np.linspace(lo, hi, m), -0.1625, -0.1590] if lo < 0 else np.linspace(lo, hi, m))
        loft(o, ys, stave, "stave", mid=lambda y: (0.0012 * np.sin(17 * y) * min(1, abs(y) / 0.08), float(lean(y))), caps=(lo < 0, False))
    m = 60
    b = np.arange(m) / m * TAU
    ys = np.r_[np.linspace(0.2700, 0.4600, 62), np.linspace(0.4630, 0.4855, 12)]
    loft(o, ys, lambda y: np.stack([np.cos(b), np.sin(b)], 1) * np.maximum(rags(y, b), 0.0005)[:, None], "rag", mid=lambda y: (0.0, float(lean(0.37 + 0.6 * (y - 0.37)))), caps=(True, True))
    # wire drawn round the bundle, up and back down, biting into it
    rng = np.random.default_rng(71)
    for up, turns, seed in ((1, 3.4, 0.0), (-1, 2.6, 2.0)):
        s = np.linspace(0, 1, 120)
        y = 0.2860 + 0.1500 * s
        w = up * TAU * turns * s + seed + 0.10 * np.sin(11 * s + seed)
        q = np.array([float(HEAD(v)) + 0.55 * (float(rags(v, np.array([k]))[0]) - float(HEAD(v))) for v, k in zip(y, w)]) + 0.0012
        way = np.stack([q * np.cos(w), y, lean(0.37 + 0.6 * (y - 0.37)) + q * np.sin(w)], 1)
        for i in range(0, 119, 30):                                                 # in lengths, for a finer sheet
            sweep(o, way[i:i + 31], oval(0.0012, 0.0012, 6), "iron", hint=(0, 1, 0), caps=False)
    for y0, seed in ((0.2735, 0.4), (0.2775, 1.9), (0.2820, 3.6)):                  # three turns and a twist hold it to the stave
        w = np.linspace(0, TAU, 25)[:-1]
        q = 0.0232 + 0.0011 * np.sin(2 * w + seed) + (y0 - 0.2735) * 0.55
        sweep(o, np.stack([q * np.cos(w), y0 + 0.0012 * np.sin(w + seed), lean(0.31 + 0.6 * (y0 - 0.37)) + q * np.sin(w)], 1), oval(0.0013, 0.0013, 6), "iron", hint=(0, 1, 0), closed=True)
    # ends of rag hanging out of the binding
    for k, (w, long_, wide) in enumerate(((0.5, 0.052, 0.013), (2.4, 0.034, 0.010), (3.7, 0.064, 0.011), (5.3, 0.028, 0.014))):
        s = np.linspace(0, 1, 12)
        d, side = np.array([np.cos(w), 0, np.sin(w)]), np.array([-np.sin(w), 0, np.cos(w)])
        y = 0.2900 + 0.004 * np.sin(np.pi * s) - long_ * s ** 1.2
        q = 0.0330 + 0.0050 * np.sin(np.pi * s) - 0.0080 * s + 0.0016 * np.sin(9 * s + k)
        rows = []
        for i in range(12):
            c = np.array([0, y[i], float(lean(y[i]))]) + d * q[i] + side * 0.004 * np.sin(5 * s[i] + 2 * k) * s[i]
            half = wide * (0.5 - 0.16 * s[i]) * (1 + 0.14 * np.sin(13 * s[i] + k))
            row = [c + side * half * u + d * (0.0016 * np.sin(3 * u + 4 * s[i] + k) + 0.0005 * v) + (0, -0.006 * s[i] ** 3 * np.sin(4 * u + k), 0) for u, v in ((-1, 0), (-0.6, 1), (0, 1), (0.6, 1), (1, 0), (0.6, -1), (0, -1), (-0.6, -1), (-1, 0))]
            rows.append(row)
        o.add(np.array(rows), "tail", True)
    # pitch that ran down while it was dipped
    for k in range(9):
        w, y1 = rng.uniform(0, TAU), rng.uniform(0.268, 0.276)
        long_, fat = rng.uniform(0.018, 0.070), rng.uniform(0.0016, 0.0030)
        s = np.linspace(0, 1, 11)
        y = y1 - long_ * s
        way = np.stack([(np.array([float(r(v)) for v in y]) + 0.0002) * np.cos(w + 0.12 * np.sin(5 * s + k)), y, lean(y) + (np.array([float(r(v)) for v in y]) * 0.96 + 0.0002) * np.sin(w + 0.12 * np.sin(5 * s + k))], 1)
        size = curve((0, 1.1), (0.5, 0.7), (0.8, 0.85), (0.93, 1.25), (1.0, 0.5))
        sweep(o, way, lambda q, size=size, fat=fat: oval(fat * float(size(q)), fat * 0.62 * float(size(q)), 9), "pitch", hint=np.stack([np.cos(w) + 0 * s, 0 * s, np.sin(w) + 0 * s], 1))
    return o


def torch_paint() -> dict:
    def stave(t):
        Q, y = t.Q, t.P[:, 1]
        hand = np.clip(sm(-0.10, -0.055, y) * sm(0.10, 0.06, y), 0, 1)
        m = f32(0 * y, lean(y))
        wood(t, "#7a6044", "#46341f", hand * 0.9, 1.3, m, 1100, 7)
        S = Q * np.array([1, 0.35, 1], np.float32)
        bark = sm(0.545, 0.585, fbm(S, 34, 4, 1101) + 0.05 * sm(0.05, 0.14, y) + 0.05 * sm(-0.09, -0.14, y)) * (1 - hand)
        furrow = sm(0.18, 0.02, abs(value(S + 0.003 * (fbm(Q, 90, 2, 1102)[:, None] - 0.5), 170, 1103) - 0.5))
        t.col += (lerp(rgb("#2a231c"), rgb("#4d4236"), fbm(Q, 260, 3, 1104)[:, None]) * (1 - 0.5 * furrow)[:, None] - t.col) * (0.9 * bark)[:, None]
        t.h += bark * (0.0008 - 0.0007 * furrow)
        t.rough[:] = lerp(t.rough, 0.94, bark)
        # scorched under the head, black where the pitch soaked in
        burn = sm(0.10, 0.26, y + 0.07 * (fbm(S, 26, 3, 1105) - 0.5))
        t.mix("#100d0b", 0.86 * burn)
        t.rough[:] = lerp(t.rough, 0.62, 0.7 * burn)

    def soaked(t, y, pale: float) -> None:
        Q = t.Q
        weave = 0.5 + 0.25 * np.sin(TAU * Q[:, 1] / 0.0017) + 0.25 * np.sin(TAU * (np.arctan2(Q[:, 2] - 0.045, Q[:, 0]) * 0.040) / 0.0017)
        big, mid = fbm(Q, 45, 4, 1111), fbm(Q, 180, 3, 1112)
        t.col[:] = lerp(rgb("#1c1611"), rgb("#4e3f2c"), (0.5 * mid + 0.5 * weave)[:, None])
        wet = sm(0.40, 0.58, big + 0.30 * sm(0.30, 0.40, y) - pale)
        t.mix("#0b0908", 0.88 * wet)
        ash = sm(0.56, 0.72, mid + 0.25 * sm(0.41, 0.47, y) - 0.05)
        t.mix("#4a4641", 0.45 * ash * sm(0.36, 0.44, y))
        t.h += 0.00022 * weave * (1 - 0.7 * wet) + 0.00080 * (mid - 0.5) + 0.0005 * wet * (fbm(Q, 90, 2, 1113) - 0.5)
        t.rough[:] = lerp(0.95, 0.36 + 0.25 * mid, wet * (1 - 0.8 * ash))
        t.mul(0.35 + 0.65 * sm(0.1, 0.8, t.ao))

    def pitch(t):
        t.col[:] = rgb("#0c0a08")
        t.rough[:] = 0.24 + 0.22 * fbm(t.Q, 200, 3, 1121)
    return {"stave": stave, "rag": lambda t: soaked(t, t.P[:, 1], 0.0), "tail": lambda t: soaked(t, t.P[:, 1], 0.10), "pitch": pitch, "iron": lambda t: iron(t, 0.35, 0.5, seed=1130)}


# ----------------------------------------------------------------------------------------------- the buckler

R, BACK, FRONT = 0.2470, -0.0820, -0.0960
BAR, BAR_R = 0.0900, 0.0215
CUTS = (-0.152, -0.052, 0.046, 0.150)                      # where the boards meet
STUDS = [(R - 0.0085, TAU * k / 20 + 0.05) for k in range(20)] + [(0.0890, TAU * k / 8 + 0.2) for k in range(8)]


def bow_out(x, y):
    """The rim lies nearer to the arm than the middle does."""
    return 0.0150 * np.clip((np.hypot(x, y) - 0.105) / 0.145, 0, 1) ** 1.7


def round_grid(r: float, n: int) -> tuple:
    """A square net pulled over a disc."""
    u = np.linspace(-1, 1, n)
    u = np.sign(u) * abs(u) ** 0.92
    U, V = np.meshgrid(u, u)
    return r * U * np.sqrt(1 - V ** 2 / 2), r * V * np.sqrt(1 - U ** 2 / 2)


def buckler() -> Pieces:
    o = Pieces()
    x, y = round_grid(R - 0.0015, 53)
    z = FRONT + bow_out(x, y) - 0.0012 * (fbm(np.stack([x, y, 0 * x], -1).reshape(-1, 3).astype(np.float32), 14, 3, 80).reshape(x.shape) - 0.5)
    for c in CUTS:                                                              # the boards have worked under the hide
        z += 0.0009 * np.exp(-((x - c) / 0.0030) ** 2)
    o.rows.append((np.stack([x, y, z], -1)[:, ::-1], "hide", False))
    # the hide folded over the edge and nailed to the back
    w = np.linspace(0, TAU, 73)
    rows = []
    for r, d in ((R - 0.0040, FRONT - 0.0003), (R - 0.0012, FRONT + 0.0006), (R + 0.0006, FRONT + 0.0035), (R + 0.0010, (FRONT + BACK) / 2), (R + 0.0006, BACK - 0.0030), (R - 0.0010, BACK + 0.0006), (R - 0.0050, BACK + 0.0022), (R - 0.0160, BACK + 0.0024), (R - 0.0225, BACK + 0.0021), (R - 0.0235, BACK - 0.0008)):
        inner = r < R - 0.012
        q = r + (0.0035 * np.sin(7 * w + 1) + 0.0022 * np.sin(17 * w)) * inner
        q[-1] = q[0]
        px, py = q * np.cos(w), q * np.sin(w)
        rows.append(np.stack([px, py, d + bow_out(px, py)], 1))
    rows = np.stack(rows)[::-1]
    for i in range(0, 72, 24):                                                  # in thirds, for a finer sheet
        o.rows.append((rows[:, i:i + 25], "fold", False))
    # five boards of poplar, their joints open by now
    edge = [-R + 0.004, *CUTS, R - 0.004]
    rng = np.random.default_rng(81)
    for k in range(5):
        lo, hi = edge[k] + 0.0010, edge[k + 1] - 0.0010
        u = np.linspace(-1, 1, 25)
        deep = rng.uniform(0, 0.0012)
        cols = []
        for s, d in ((0.0, -0.0060), (0.0, -0.0014), (0.02, -0.0002), (0.10, 0.0), (0.35, 0.0002), (0.65, -0.0001), (0.90, 0.0), (0.98, -0.0002), (1.0, -0.0014), (1.0, -0.0060)):
            px = lo + (hi - lo) * s
            half = np.sqrt(max((R - 0.006) ** 2 - px ** 2, 0.02 ** 2))
            py = half * u
            cols.append(np.stack([np.full(25, px) + 0.0007 * np.sin(9 * u + k + 3 * s), py, BACK + bow_out(px, py) + d - deep], 1))
        o.rows.append((np.stack(cols, 1), "boards", False))
    # the bar the fist closes on, let into two bent irons
    bar = curve((-BAR - 0.004, 0.0150), (-BAR, 0.0185), (-BAR * 0.8, 0.0204), (-BAR * 0.35, BAR_R), (BAR * 0.35, BAR_R), (BAR * 0.8, 0.0204), (BAR, 0.0185), (BAR + 0.004, 0.0150))
    loft(o, np.unique(np.r_[-BAR - 0.004, -BAR, np.linspace(-BAR * 0.96, BAR * 0.96, 26), BAR, BAR + 0.004]), lambda q: oval(float(bar(q)), float(bar(q)), 26), "bar", after=lambda p: rough(p, 0.0003, 60, 82))
    for s in (-1, 1):
        way = np.array([(0, s * 0.0985, 0.0205), (0, s * 0.0985, 0.0100), (0, s * 0.0985, -0.0200), (0, s * 0.0988, -0.0500), (0, s * 0.1000, -0.0680), (0, s * 0.1040, -0.0765), (0, s * 0.1110, -0.0792), (0, s * 0.1300, -0.0790), (0, s * 0.1500, -0.0782)])
        q = np.linspace(0, 1, 30)
        k = np.r_[0, np.cumsum(np.linalg.norm(np.diff(way, axis=0), axis=1))]
        way = np.stack([np.interp(q, k / k[-1], way[:, i]) for i in range(3)], 1)
        way[1:-1] = (way[:-2] + 2 * way[1:-1] + way[2:]) / 4
        wide = curve((0, 0.0180), (0.05, 0.0270), (0.18, 0.0300), (0.45, 0.0240), (0.62, 0.0250), (0.80, 0.0310), (0.94, 0.0290), (1, 0.0170))
        up = np.gradient(way, axis=0)
        up = np.cross(up, (1, 0, 0))
        sweep(o, rough(way, 0.0006, 40, 83 + s), lambda i, wide=wide: flat(float(wide(i)), 0.0062 if i < 0.5 else 0.0048, 0.0012), "iron", hint=up * s)
        for i, (px, py) in enumerate(((-0.0075, 0.1240), (0.0075, 0.1370))):
            pin(o, (px, s * py, -0.0762), (0, 0, 1), 0.0062, "iron", 560 + 2 * i + s, high=0.42, square=2.5)
        pin(o, (0, s * 0.1010, 0.0), (0, s, 0), 0.0080, "iron", 570 + s, high=0.35, square=2.4)
    # a strap across the back behind the fist
    x = np.linspace(-0.168, 0.168, 40)
    lift = 0.0010 + 0.0016 * np.clip((abs(x) - 0.075) / 0.05, 0, 1) + 0.0020 * np.exp(-((abs(x) - 0.118) / 0.018) ** 2)
    half = 0.0205 * np.interp(abs(x), (0, 0.13, 0.160, 0.168), (1, 1, 0.92, 0.70)) + 0.0005 * np.sin(60 * x)
    rows = [np.stack([x, half * u + 0.0012 * np.sin(8 * x), BACK + bow_out(x, 0) + lift + 0.0024 * v], 1) for u, v in ((-1, -1.2), (-1, 0.3), (-0.94, 1), (-0.3, 1.1), (0.3, 1.1), (0.94, 1), (1, 0.3), (1, -1.2))]
    o.rows.append((np.stack(rows, 0)[:, ::-1], "strap", False))
    for s in (-1, 1):
        for i, (px, py) in enumerate(((0.1520, -0.0095), (0.1520, 0.0095), (0.1400, 0.0))):
            pin(o, (s * px, py, BACK + bow_out(px, 0) + 0.0046), (0, 0, 1), 0.0046, "iron", 580 + 2 * i + s, high=0.4)
    # the rim: three lengths of iron band bent over the edge
    for k in range(3):
        w0, w1 = TAU * k / 3 + 0.02 + 0.3, TAU * (k + 1) / 3 - 0.02 + 0.3
        w = np.linspace(w0, w1, 34)
        rows = []
        for r, d in ((R - 0.0125, FRONT - 0.0004), (R - 0.0120, FRONT - 0.0018), (R - 0.0020, FRONT - 0.0019), (R + 0.0014, FRONT + 0.0006), (R + 0.0026, FRONT + 0.0045), (R + 0.0026, BACK - 0.0030), (R + 0.0012, BACK + 0.0022), (R - 0.0030, BACK + 0.0042), (R - 0.0105, BACK + 0.0040), (R - 0.0110, BACK + 0.0020)):
            q = r + 0.0005 * np.sin(23 * w + 40 * d) - (0.0024 * np.exp(-((w - w0 - 0.9) / 0.035) ** 2) + 0.0016 * np.exp(-((w - w0 - 1.55) / 0.02) ** 2)) * (r > R - 0.004)
            px, py = q * np.cos(w), q * np.sin(w)
            rows.append(np.stack([px, py, d + bow_out(px, py)], 1))
        p = np.stack(rows)
        o.rows.append((p, "iron", False))
    for r, w in STUDS[:20]:
        x0, y0 = (r + 0.0015) * np.cos(w), (r + 0.0015) * np.sin(w)
        pin(o, (x0, y0, FRONT - 0.0016 + float(bow_out(x0, y0))), (0, 0, -1), 0.0040, "iron", 600 + int(w * 10), high=0.45)
        pin(o, (x0, y0, BACK + 0.0038 + float(bow_out(x0, y0))), (0, 0, 1), 0.0032, "iron", 670 + int(w * 10), high=0.35)
    # the boss: beaten out of one sheet, its point broken in when it was new
    w = np.linspace(0, TAU, 57)
    prof = [(0.1015, 0.0002), (0.1010, 0.0018), (0.0900, 0.0022), (0.0790, 0.0024), (0.0735, 0.0036), (0.0705, 0.0085), (0.0680, 0.0180), (0.0625, 0.0310), (0.0535, 0.0425), (0.0420, 0.0515), (0.0290, 0.0575), (0.0175, 0.0610), (0.0125, 0.0640), (0.0105, 0.0690), (0.0085, 0.0760), (0.0055, 0.0830), (0.0004, 0.0850)]
    p = np.stack([np.stack([r * np.cos(w) * (1 + 0.004 * np.sin(5 * w)), r * np.sin(w), 0 * w + FRONT - h], 1) for r, h in prof])
    p = rough(p, 0.0010, 34, 86)
    for x0, y0, r0, deep in ((0.038, 0.030, 0.016, 0.0050), (-0.044, 0.010, 0.013, 0.0040), (-0.006, -0.050, 0.015, 0.0036)):
        d = np.hypot(p[..., 0] - x0, p[..., 1] - y0)
        p[..., 2] += deep * np.exp(-(d / r0) ** 2)
    p[:, -1] = p[:, 0]
    o.rows.append((p, "iron", True))
    for r, w in STUDS[20:]:
        pin(o, (r * np.cos(w), r * np.sin(w), FRONT - 0.0018), (0, 0, -1), 0.0052, "iron", 640 + int(w * 10), high=0.5, square=2.4)
    # four straps from the boss to the rim
    for k in range(4):
        w = TAU * k / 4 + TAU / 8
        d, side = np.array([np.cos(w), np.sin(w), 0]), np.array([-np.sin(w), np.cos(w), 0])
        s = np.linspace(0.0960, R - 0.0110, 16)
        way = d * s[:, None] + side * (0.0010 * np.sin(20 * s + k))[:, None] + np.stack([0 * s, 0 * s, FRONT - 0.0020 + bow_out(s, 0)], 1)
        sweep(o, way, lambda q: flat(0.0150 - 0.0030 * np.sin(np.pi * q), 0.0026, 0.0008), "iron", hint=(0, 0, -1))
        for i, q in enumerate((0.1330, 0.1900)):
            pin(o, tuple(d * q + (0, 0, FRONT - 0.0034 + float(bow_out(q, 0)))), (0, 0, -1), 0.0045, "iron", 700 + 2 * k + i, high=0.42)
    return o


def buckler_paint() -> dict:
    def hide(t):
        P, Q = t.P, t.Q
        x, y = P[:, 0], P[:, 1]
        big, mid, fine = fbm(Q, 16, 4, 1201), fbm(Q, 80, 4, 1202), fbm(Q, 420, 3, 1203)
        t.col[:] = lerp(rgb("#2b2017"), rgb("#5b452f"), sm(0.25, 0.75, 0.5 * big + 0.5 * mid)[:, None]) * (0.85 + 0.30 * fine)[:, None]
        d1, d2 = cells(Q, np.full(3, 420.0), 1204)
        t.h += 0.00010 * sm(0.0, 0.25, d2 - d1) + 0.0006 * (mid - 0.5)
        t.rough[:] = 0.70 + 0.12 * mid
        # dry cracks, rubbed patches, the ghosts of the boards below
        crack = 0.7 * sm(0.016, 0.0, abs(value(Q + 0.002 * (fbm(Q, 60, 2, 1205)[:, None] - 0.5), 48, 1206) - 0.5)) * sm(0.52, 0.66, big)
        t.h -= 0.0005 * crack
        t.mul(1 - 0.55 * crack)
        t.mix("#77603f", 0.35 * sm(0.55, 0.72, fbm(Q, 28, 4, 1207)) * (0.5 + fine))
        for c in CUTS:
            t.mul(1 - 0.22 * np.exp(-((x - c) / 0.0022) ** 2))
        # cuts it caught: the hide gapes, poplar shows pale in the deep ones
        rng = np.random.default_rng(1208)
        for k in range(15):
            r0, w0, way, long_ = rng.uniform(0.10, 0.215), rng.uniform(0, TAU), rng.uniform(0, np.pi), rng.uniform(0.018, 0.075)
            dx, dy = x - r0 * np.cos(w0), y - r0 * np.sin(w0)
            u, v = dx * np.cos(way) + dy * np.sin(way), -dx * np.sin(way) + dy * np.cos(way)
            v = v + 0.0006 * (value(Q, 220, 1210 + k) - 0.5) + 0.8 * u * u
            open_ = rng.uniform(0.0007, 0.0021) * np.sqrt(np.clip(1 - (2 * u / long_) ** 2, 0, 1))
            gap = sm(open_, open_ * 0.6, abs(v)) * (open_ > 0)
            lip = np.exp(-((abs(v) - open_ - 0.0008) / 0.0006) ** 2) * (open_ > 0)
            t.h += 0.0004 * lip - 0.0013 * gap
            t.mix("#7f6b4d", 0.45 * lip)
            t.mix("#6d5a40" if k % 3 == 0 else "#120d09", 0.85 * gap)
        r = np.hypot(x, y)
        t.mix("#15100c", 0.60 * np.exp(-((r - 0.1030) / 0.0040) ** 2) + 0.45 * sm(0.222, 0.236, r))                            # dirt and rust along the irons
        for r0, w0 in STUDS[20:]:
            t.mix("#3a2114", 0.0 * r + 0.30 * np.exp(-(np.hypot(x - r0 * np.cos(w0), y - r0 * np.sin(w0) + 0.006) / 0.010) ** 2))
        run = sm(0.55, 0.75, value(f32(x * 1.0, y * 0.06, 0 * x), 120, 1230)) * sm(-0.085, -0.10, y) * sm(-0.21, -0.12, y)
        t.mix("#351d12", 0.35 * run)
        t.mul(0.45 + 0.55 * sm(0.1, 0.8, t.ao))

    def fold(t):
        big, fine = fbm(t.Q, 60, 4, 1241), fbm(t.Q, 420, 3, 1242)
        t.col[:] = lerp(rgb("#261c14"), rgb("#574330"), (0.6 * big + 0.4 * fine)[:, None])
        t.h += 0.0004 * (big - 0.5)
        t.rough[:] = 0.76
        t.mul(0.45 + 0.55 * sm(0.1, 0.8, t.ao))

    def boards(t):
        P, x = t.P, t.P[:, 0]
        k = np.searchsorted(CUTS, x)
        shift = value(f32(k, 0 * x, 0 * x), 0.83, 1250)
        wood(t, "#7b6950", "#4a3b2a", 0.12, 1.25, f32(0.13 * (shift - 0.5) + 0.0 * x, 0 * x + BACK - 0.05), 1251, pores=0.35)
        t.mul(0.72 + 0.50 * shift)
        t.mix("#1e1711", 0.55 * sm(0.46, 0.70, fbm(t.Q * np.array([1, 0.5, 1], np.float32), 22, 4, 1252)))
        for y0, x0 in ((0.075, -0.105), (-0.120, 0.090), (0.020, 0.185)):                       # knots
            r = np.hypot(x - x0, 0.62 * (P[:, 1] - y0))
            t.mix("#2a1c12", 0.85 * sm(0.0085, 0.0060, r))
            t.h -= 0.0005 * np.exp(-((r - 0.0078) / 0.0007) ** 2)
        for c in CUTS:
            t.mul(1 - 0.5 * np.exp(-((x - c) / 0.0030) ** 2))
        for s in (-1, 1):                                                                         # iron has bled into the wood
            t.mix("#24160e", 0.55 * np.exp(-(np.hypot(x * 0.9, P[:, 1] - s * 0.128) / 0.028) ** 4))
        rubbed = np.exp(-(np.hypot(x, P[:, 1]) / 0.055) ** 4)
        t.mix("#241a12", 0.40 * rubbed)

    def irons(t):
        P = t.P
        iron(t, 0.30, 1.0, seed=1260)
        r = np.hypot(P[:, 0], P[:, 1])
        front = P[:, 2] < FRONT + 0.012
        cut = sm(0.030, 0.0, abs(value(f32(P[:, 0] * 180 + P[:, 1] * 95, P[:, 1] * 12, P[:, 2] * 20), 1.0, 1261) - 0.5)) * sm(0.55, 0.68, value(t.Q, 26, 1262)) * front * (r < 0.075)
        t.h -= 0.0002 * cut
        t.mix("#8a8378", 0.55 * cut)
        rust(t, 0.30 * front * sm(0.070, 0.085, r) * sm(0.115, 0.095, r), 0.7, 1265)

    def strap(t):
        big, mid = fbm(t.Q, 50, 3, 1271), fbm(t.Q, 260, 3, 1272)
        t.col[:] = lerp(rgb("#241a12"), rgb("#523f2b"), (0.5 * big + 0.5 * mid)[:, None])
        e = 0.0205 - abs(t.P[:, 1] - 0.0012 * np.sin(8 * t.P[:, 0]))
        t.mix("#77613f", 0.35 * sm(0.0016, 0.0004, e))
        stitch = np.exp(-((e - 0.0036) / 0.0005) ** 2)
        t.h -= 0.0003 * stitch
        t.mul(1 - 0.35 * stitch)
        t.mix("#8a7a5c", 0.7 * stitch * (np.sin(TAU * t.P[:, 0] / 0.0055) > -0.2))
        d1, d2 = cells(t.Q, np.full(3, 700.0), 1273)
        t.h += 0.00008 * sm(0.0, 0.25, d2 - d1) + 0.0002 * (mid - 0.5)
        t.rough[:] = 0.62 + 0.14 * mid
        t.mul(0.45 + 0.55 * sm(0.1, 0.8, t.ao))

    def bar(t):
        wood(t, "#66503a", "#33251a", 0.85 * sm(0.085, 0.055, abs(t.P[:, 1])) + 0.1, 0.9, seed=1280, cracks=4)
    return {"hide": hide, "fold": fold, "boards": boards, "iron": irons, "strap": strap, "bar": bar}


PAINT = {"torch": torch_paint, "buckler": buckler_paint}
