"""The hand lantern of the player and the watch: an iron lantern with four sheets of horn, as a village smith made them in the 1560s. Everything in metres in
the lantern's own frame, y up, its cap's lower edge at y = 0 (where the game's lantern has always had its origin); its bail and grip bar stay where the
player's fist closes on them."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "arms"))
sys.path.insert(0, str(HERE.parent / "people"))
from noise3 import fbm, value  # noqa: E402

TAU = 2 * np.pi
R_HORN, R_POST, R_HOOP = 0.0652, 0.0688, 0.0682
FOOT, SILL, LINTEL = -0.2580, -0.2440, -0.0040
BAR_Y, BAR_HALF = 0.186, 0.076         # the grip in the fist: fp_arms_carried.json "off_lantern" was posed on it


class Pieces:
    """Grids of quads, each with its own rectangle on the sheet, turned so that their faces look outwards. `kind` says how each is painted."""

    def __init__(self) -> None:
        self.rows = []

    def add(self, p: np.ndarray, kind: str, whole: bool = False) -> None:
        """`p`: rows x columns x 3. `whole`: the last column meets the first."""
        p = np.asarray(p, float)
        a, b = p[1:, 1:] - p[:-1, :-1], p[1:, :-1] - p[:-1, 1:]
        n = np.cross(a, b)
        mid = (p[1:, 1:] + p[:-1, :-1]) / 2
        inside = mid.reshape(-1, 3).mean(0) if whole else mid * (0, 1, 0) - (0, 0.03, 0)
        if (n * (mid - inside)).sum() < 0:                       # rows x columns has to point out
            p = p[:, ::-1]
        self.rows.append((p, kind, whole))


def rough(p: np.ndarray, much: float, scale: float, seed: int) -> np.ndarray:
    """Nothing a hammer made is quite straight: places moved by a slow noise."""
    q = p.reshape(-1, 3).astype(np.float32)
    n = np.stack([value(q, scale, seed + k) for k in range(3)], 1) - 0.5
    return p + (2 * much * n).reshape(p.shape)


def lathe(out: Pieces, prof: list, n: int, kind: str, bend=None, axis=(0.0, 0.0)) -> None:
    """`prof`: (radius, height) from the inside out / from below upwards."""
    a = np.linspace(0, TAU, n + 1)
    p = np.stack([np.stack([axis[0] + r * np.sin(a), 0 * a + y, axis[1] + r * np.cos(a)], 1) for r, y in prof])
    if bend is not None:
        p = bend(p)
        p[:, -1] = p[:, 0]
    out.add(p, kind, True)


def sweep(out: Pieces, path: np.ndarray, ring, kind: str, hint=(0, 1, 0), closed=False, caps=True) -> None:
    """`ring`: (m, 2) places round the path, or a function of the share along it. First coordinate: across, second: towards `hint`."""
    path = np.asarray(path, float)
    n = len(path)
    d = np.roll(path, -1, 0) - np.roll(path, 1, 0) if closed else np.gradient(path, axis=0)
    d /= np.linalg.norm(d, axis=1)[:, None]
    up = np.tile(np.asarray(hint, float), (n, 1)) if np.ndim(hint) == 1 else np.asarray(hint, float)
    up = up - d * (up * d).sum(1)[:, None]
    up /= np.linalg.norm(up, axis=1)[:, None]
    side = np.cross(d, up)
    rows = []
    for i in range(n):
        r = np.asarray(ring(i / max(n - 1, 1)) if callable(ring) else ring)
        rows.append(path[i] + r[:, :1] * side[i] + r[:, 1:] * up[i])
    p = np.stack(rows)
    if closed:
        p = np.concatenate([p, p[:1]])
    p = np.concatenate([p, p[:, :1]], 1)
    if caps and not closed:                                   # the ends close in two steps
        m0, m1 = p[0].mean(0), p[-1].mean(0)
        p = np.concatenate([[m0 + (p[0] - m0) * 0.01], [m0 + (p[0] - m0) * 0.75], p, [m1 + (p[-1] - m1) * 0.75], [m1 + (p[-1] - m1) * 0.01]])
    out.add(p, kind, True)


def flat(w: float, t: float, b: float = 0.0006) -> np.ndarray:
    """A bar `w` across and `t` thick with its edges broken."""
    w, t = w / 2, t / 2
    return np.array([(-w, -t + b), (-w + b, -t), (w - b, -t), (w, -t + b), (w, t - b), (w - b, t), (-w + b, t), (-w, t - b)])


def wire(r: float, n: int = 7) -> np.ndarray:
    a = np.arange(n) / n * TAU
    return np.stack([r * np.cos(a), r * np.sin(a)], 1)


def arc(r: float, y: float, a0: float, a1: float, n: int) -> np.ndarray:
    a = np.linspace(a0, a1, n)
    return np.stack([r * np.sin(a), 0 * a + y, r * np.cos(a)], 1)


def rivet(out: Pieces, at, axis, r: float, seed: int, kind: str = "iron") -> None:
    z = np.asarray(axis, float) / np.linalg.norm(axis)
    x = np.cross(z, (0.3, 0.9, 0.2))
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    a = np.linspace(0, TAU, 9)
    rng = np.random.default_rng(seed)
    h = 0.55 * r * rng.uniform(0.8, 1.2)
    rows = [np.asarray(at) + q * r * (np.cos(a)[:, None] * x + np.sin(a)[:, None] * y) + z * (k * h - 0.0004) for q, k in ((1.0, 0.0), (0.95, 0.45), (0.62, 0.88), (0.06, 1.0))]
    out.add(np.stack(rows), kind, True)


CONE = [(0.0772, 0.0020), (0.0700, 0.0082), (0.0600, 0.0170), (0.0490, 0.0262), (0.0385, 0.0345), (0.0300, 0.0410), (0.0238, 0.0455)]


def cone_at(s: float) -> tuple:
    """Radius and height of the cap, 0 at the eave and 1 at the neck."""
    q = np.array(CONE)
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
    return tuple(np.interp(s * d[-1], d, q[:, k]) for k in (0, 1))


def dented(p: np.ndarray) -> np.ndarray:
    """The cap has been dropped more than once."""
    q = rough(p, 0.0011, 26.0, 5)
    for x, z, y, r, deep in ((0.045, 0.030, 0.022, 0.018, 0.0045), (-0.052, 0.024, 0.017, 0.014, 0.0030), (0.010, -0.060, 0.013, 0.020, 0.0035)):
        d = np.linalg.norm(q - np.array([x, y, z]), axis=-1)
        q = q - (deep * np.exp(-(d / r) ** 2))[..., None] * np.array([0.25, 0.9, 0.25])
    return q


def body() -> Pieces:
    o = Pieces()
    # the pan it stands on: sheet iron with a rolled rim, three bent feet
    pan = [(0.003, -0.2615), (0.050, -0.2618), (0.0790, -0.2610), (0.0930, -0.2580), (0.0985, -0.2560), (0.1012, -0.2545), (0.1020, -0.2524), (0.1010, -0.2504),
           (0.0990, -0.2500), (0.0972, -0.2512), (0.0945, -0.2545), (0.0800, -0.2586), (0.0600, -0.2592), (0.003, -0.2592)]
    lathe(o, pan, 56, "pan", lambda p: rough(p, 0.0010, 20.0, 1))
    for k in range(3):
        a = TAU * k / 3 + 0.4
        d = np.array([np.sin(a), 0, np.cos(a)])
        way = [d * 0.070 + (0, -0.2606, 0), d * 0.082 + (0, -0.2612, 0), d * 0.0895 + (0, -0.2640, 0), d * 0.0905 + (0, -0.2672, 0), d * 0.0955 + (0, -0.2682, 0)]
        sweep(o, np.array(way), flat(0.011, 0.0022), "pan", hint=(0, -1, 0))
        rivet(o, d * 0.076 + (0, -0.2620, 0), (0, -1, 0), 0.0026, 40 + k, "pan")
    # the two hoops that hold the horn, lapped and riveted, and the wires that guard it
    for y0, y1, seed in ((FOOT, SILL, 2), (-0.0165, 0.0035, 3)):
        prof = [(R_HOOP - 0.0012, y0), (R_HOOP + 0.0008, y0 + 0.0003), (R_HOOP + 0.0010, y1 - 0.0014), (R_HOOP + 0.0018, y1 - 0.0006), (R_HOOP + 0.0006, y1), (R_HOOP - 0.0010, y1 - 0.0008), (R_HOOP - 0.0012, y0)]
        lathe(o, prof, 56, "iron", lambda p, s=seed: rough(p, 0.0006, 30.0, s))
        y = (y0 + y1) / 2
        lap = np.array([(R_HOOP + 0.0022) * np.sin(2.62), y, (R_HOOP + 0.0022) * np.cos(2.62)])
        sweep(o, arc(R_HOOP + 0.0020, y, 2.50, 2.76, 6), flat(0.0165, 0.0014), "iron", hint=arc(1.0, 0.0, 2.50, 2.76, 6))
        for s in (-1, 1):
            rivet(o, lap + (0, 0.0045 * s, 0), lap * (1, 0, 1), 0.0019, 60 + s)
    for y, seed in ((-0.0850, 11), (-0.1720, 12)):
        way = rough(arc(R_POST + 0.0024, y, 0, TAU, 65)[:-1], 0.0011, 45.0, seed)
        sweep(o, way, wire(0.0015, 6), "iron", closed=True)
    # four uprights, hammered flat, riveted to both hoops
    for k in range(4):
        a = TAU * (k + 0.5) / 4
        d = np.array([np.sin(a), 0, np.cos(a)])
        y = np.linspace(FOOT + 0.0008, 0.0022, 15)
        way = rough(d * R_POST + np.stack([0 * y, y, 0 * y], 1), 0.0009, 34.0, 20 + k)
        fat = lambda s, k=k: flat(0.0096 + 0.0016 * np.sin(9 * s + k) * 0.6 + 0.0022 * (abs(s - 0.5) > 0.44), 0.0030, 0.0008)      # noqa: E731
        sweep(o, way, fat, "iron", hint=d)
        for y in (SILL - 0.0065, -0.0070):
            rivet(o, d * (R_POST + 0.0016) + (0, y, 0), d, 0.0027, 70 + k)
    # the door is the sheet in front: a frame of its own on two hinges, shut with a hook
    a0, a1 = -np.pi / 4 + 0.075, np.pi / 4 - 0.075
    r = R_HOOP + 0.0014
    way = np.concatenate([arc(r, -0.0205, a0, a1, 9), arc(r, -0.2385, a1, a0, 9)])
    corner = np.concatenate([way[:9], [(way[8] + way[9]) / 2], way[9:], [(way[17] + way[0]) / 2]])
    corner = rough(corner, 0.0004, 40.0, 30)
    sweep(o, corner, flat(0.0062, 0.0017), "iron", hint=corner * (1, 0, 1), closed=True)
    ah = -np.pi / 4 + 0.045
    for y in (-0.052, -0.205):
        c = np.array([(R_POST + 0.0034) * np.sin(ah), y, (R_POST + 0.0034) * np.cos(ah)])
        sweep(o, np.stack([c + (0, s, 0) for s in (-0.0075, 0, 0.0075)]), wire(0.0026, 8), "iron", hint=(1, 0, 0))
        sweep(o, arc(R_HOOP + 0.0028, y, ah, ah + 0.24, 5), lambda s: flat(0.0088 * (1 - 0.55 * s), 0.0014), "iron", hint=arc(1.0, 0.0, ah, ah + 0.24, 5))
        rivet(o, arc(R_HOOP + 0.0034, y, ah + 0.13, 1, 2)[0], arc(1.0, 0.0, ah + 0.13, 1, 2)[0], 0.0017, 80)
    al = np.pi / 4 - 0.10
    hook = np.stack([arc(R_POST + 0.0042, y, al + da, 1, 2)[0] for da, y in ((-0.05, -0.1335), (0.02, -0.1290), (0.09, -0.1270), (0.16, -0.1285), (0.19, -0.1335), (0.165, -0.1375))])
    sweep(o, hook, wire(0.0014, 6), "iron", hint=arc(1.0, 0.0, al, 1, 2)[0])
    rivet(o, arc(R_HOOP + 0.0024, -0.1335, al - 0.05, 1, 2)[0], arc(1.0, 0.0, al, 1, 2)[0], 0.0024, 81)
    # the cap: one sheet rolled to a cone, its seam lapped and riveted, its lower edge turned over a wire
    prof = [(0.0700, 0.0018), (0.0752, -0.0004), (0.0778, -0.0010), (0.0794, 0.0002), (0.0793, 0.0018)] + CONE
    lathe(o, prof, 64, "iron", dented)
    seam_a = 3.75
    way = np.array([[(cone_at(s)[0] + 0.0009) * np.sin(seam_a), cone_at(s)[1] + 0.0009, (cone_at(s)[0] + 0.0009) * np.cos(seam_a)] for s in np.linspace(0.02, 0.98, 9)])
    sweep(o, dented(way[None])[0], flat(0.0100, 0.0014), "iron", hint=(np.sin(seam_a), 1.0, np.cos(seam_a)))
    for s in (0.15, 0.40, 0.65, 0.88):
        rr, y = cone_at(s)
        p = dented(np.array([[[rr * np.sin(seam_a), y, rr * np.cos(seam_a)]]]))[0, 0]
        rivet(o, p + 0.0014 * np.array([np.sin(seam_a) * 0.6, 0.8, np.cos(seam_a) * 0.6]), (np.sin(seam_a) * 0.6, 0.8, np.cos(seam_a) * 0.6), 0.0020, 90 + int(10 * s))
    # the smoke goes out through eight cuts whose upper lip was hammered up, and under the hat
    for k in range(8):
        louvre(o, TAU * (k + 0.35) / 8 + 0.05 * np.sin(5.0 * k), 0.50 if k % 2 else 0.42, k)
    lathe(o, [(0.0236, 0.0448), (0.0232, 0.0470), (0.0226, 0.0505), (0.0224, 0.0520)], 28, "iron")
    lathe(o, [(0.0130, 0.0512), (0.0170, 0.0516), (0.0250, 0.0520), (0.0296, 0.0516), (0.0308, 0.0526), (0.0300, 0.0540), (0.0250, 0.0558), (0.0170, 0.0580), (0.0090, 0.0598), (0.0060, 0.0606), (0.0010, 0.0609)], 36,
          "iron", lambda p: rough(p, 0.0009, 40.0, 8))
    lugs(o)
    return o


def louvre(o: Pieces, a: float, s: float, seed: int) -> None:
    """A half-moon cut in the cap, its upper lip driven out: the light of the candle shows below the lip."""
    rng = np.random.default_rng(200 + seed)
    wide, high, out_ = 0.0085 * rng.uniform(0.9, 1.1), 0.0115 * rng.uniform(0.9, 1.1), 0.0046 * rng.uniform(0.8, 1.15)
    r0, y0 = cone_at(s)
    r1, y1 = cone_at(s + 0.05)
    up = np.array([(r1 - r0) * np.sin(a), y1 - y0, (r1 - r0) * np.cos(a)])
    up /= np.linalg.norm(up)
    side = np.array([np.cos(a), 0, -np.sin(a)])
    n = np.cross(side, up)
    n *= np.sign(n[1])
    c = dented(np.array([[[r0 * np.sin(a), y0, r0 * np.cos(a)]]]))[0, 0]
    u = np.linspace(-1, 1, 11)
    rows, mouth = [], []
    for v in np.linspace(0, 1, 7):                                       # 0 at the top of the hood, 1 at its open lip
        w = np.sqrt(max(1 - (1 - v) ** 2, 0.0025))
        lift = out_ * np.sin(0.5 * np.pi * v) ** 0.8 * np.sqrt(np.maximum(1 - (u * 0.999) ** 2, 0))
        rows.append(c + side * (u * w * wide)[:, None] + up * (high * (0.55 - v)) + n * (lift - 0.0009)[:, None])
    lip = rows[-1]
    o.add(np.stack(rows), "iron")
    o.add(np.stack([lip, lip + up * 0.0012 - n * 0.0010, lip + up * 0.0030 - n * 0.0014]), "sooty")
    floor = c + side * (u * wide)[:, None] - up * (0.45 * high) - n * 0.0004
    back = np.stack([floor, lip]) + up * 0.0016
    o.add(back, "glow")


def lugs(o: Pieces) -> None:
    for s in (-1, 1):
        c = np.array([0.0660 * s, 0.0115, 0])
        a = np.linspace(-0.5, np.pi + 0.5, 11)
        way = np.stack([c[0] + 0 * a, c[1] + 0.0060 * np.sin(a) + 0.0008, 0.0066 * np.cos(a)], 1)
        sweep(o, way, wire(0.0021, 7), "iron", hint=(1, 0, 0))
        for z in (-0.0085, 0.0085):
            sweep(o, np.array([(0.0655 * s, 0.0106, z * 0.75), (0.0655 * s, 0.0098, z * 1.25), (0.0655 * s, 0.0094, z * 1.7)]), flat(0.0070, 0.0018), "iron", hint=(0.6 * s, 0.8, 0))


def horn() -> Pieces:
    """Four sheets of ox horn, scraped thin and pressed flat, warped again by years of heat."""
    o = Pieces()
    for k in range(4):
        a = TAU * k / 4 + np.linspace(-1, 1, 15) * (np.pi / 4 - 0.02)
        y = np.linspace(SILL - 0.0040, -0.0080, 19)
        A, Y = np.meshgrid(a, y)
        q = np.stack([A * 0.066, Y, 0 * A + k * 0.31], -1)
        r = R_HORN + 0.0016 * (2 * fbm(q.reshape(-1, 3).astype(np.float32), 15, 2, 300).reshape(A.shape) - 1)
        o.add(np.stack([r * np.sin(A), Y, r * np.cos(A)], -1), "horn")
    return o


def bail() -> Pieces:
    o = Pieces()
    half = [(0.0660, 0.0078), (0.0702, 0.0062), (0.0745, 0.0090), (0.0765, 0.0170), (0.0800, 0.0330), (0.0868, 0.0620), (0.0898, 0.1050), (0.0892, 0.1460), (0.0868, 0.1690), (0.0830, 0.1800), (0.0780, 0.1850), (0.0700, BAR_Y)]
    for s in (-1, 1):
        eye = [(0.0628, 0.0105), (0.0618, 0.0150), (0.0650, 0.0180)]
        p = np.array([(s * x, y, 0.0) for x, y in list(reversed(eye)) + half])
        t = np.linspace(0, len(p) - 1, 40)
        from scipy.interpolate import CubicSpline
        way = CubicSpline(np.arange(len(p)), p)(t)
        way[4:-6] = rough(way[4:-6], 0.0010, 28.0, 400 + s)
        sweep(o, way, lambda q: wire(0.0036 - 0.0012 * (q < 0.12) + 0.0004 * np.sin(40 * q), 8), "iron", hint=(0, 0, 1))
    # the grip: ash, turned on a pole lathe, two grooves, polished by hands
    prof = [(0.0012, -0.0760), (0.0110, -0.0757), (0.0150, -0.0745), (0.0166, -0.0720), (0.0172, -0.0690), (0.0163, -0.0672), (0.0164, -0.0655), (0.0176, -0.0635), (0.0182, -0.0520), (0.0190, -0.0300), (0.0193, 0.0)]
    prof = prof + [(r, -x) for r, x in reversed(prof[:-1])]
    a = np.linspace(0, TAU, 25)
    p = np.stack([np.stack([0 * a + x, BAR_Y + r * np.cos(a), r * np.sin(a)], 1) for r, x in prof])
    q = rough(p, 0.0005, 30.0, 420)
    q[:, -1] = q[:, 0]
    o.add(q, "ash", True)
    return o
