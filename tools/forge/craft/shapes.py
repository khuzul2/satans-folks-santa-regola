"""The things of the herbalist's bench and of the first rite as a poor village had them about 1560. Metres, y up, each thing (and each piece that code moves) in
a frame of its own with its foot at the origin; its front looks to +Z. Built from grids of quads like the lantern (lantern/shape.py) and the weapons."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "lantern"))
sys.path.insert(0, str(HERE.parent / "weapons"))
from shape import TAU, flat, rough, wire  # noqa: E402
from noise3 import fbm, value  # noqa: E402
from wrought import oval  # noqa: E402

# where the hands and the code meet the things
DISH = 0.84                             # the dish and its coals are built at one size and made so much smaller
PAN_SEAT = round(0.1285 * DISH, 4)                       # the coals dish: where the pan stands (0.1285 before DISH)
PAN_GRIP = np.array([0.0, 0.0655, 0.215])   # the middle of the pan's wooden grip
PAN_TURN = np.radians(60)                # and the grip is turned so far from +Z towards +X: a right hand holds it with a straight wrist
PAN_RISE = 0.105                        # how the grip climbs, radians
PESTLE_LONG, PESTLE_GRIP = 0.186, 0.118
VIAL_HIGH, POT_HIGH = 0.0965, 0.0560
LINE = 0.70                             # the scratched line of the vial, as `fill`


class Pieces:
    """Grids of quads (rows, columns, 3); `out`: a way every face should look (a place it looks away from when `whole`)."""

    def __init__(self) -> None:
        self.rows = []

    def add(self, p, kind: str, whole: bool = False, out=None) -> None:
        p = np.asarray(p, float)
        a, b = p[1:, 1:] - p[:-1, :-1], p[1:, :-1] - p[:-1, 1:]
        n = np.cross(a, b)
        if out is None:
            mid = (p[1:, 1:] + p[:-1, :-1]) / 2
            way = mid - mid.reshape(-1, 3).mean(0)
        else:
            way = np.broadcast_to(np.asarray(out, float), n.shape)
        if (n * way).sum() < 0:
            p = p[:, ::-1]
        self.rows.append((p, kind, whole))


def smooth(points, n: int, rounds: int = 2) -> np.ndarray:
    """A line whose corners are cut twice, `n` places on it, closer where it bends. A corner given twice stays sharp."""
    q = np.asarray(points, float)
    for _ in range(rounds):
        a = np.empty((2 * len(q) - 2, q.shape[1]))
        a[0::2], a[1::2] = 0.75 * q[:-1] + 0.25 * q[1:], 0.25 * q[:-1] + 0.75 * q[1:]
        q = np.concatenate([q[:1], a, q[-1:]])
    d = np.linalg.norm(np.diff(q, axis=0), axis=1)
    keep = np.r_[True, d > 1e-7]
    q, d = q[keep], d[d > 1e-7]
    way = np.diff(q, axis=0) / d[:, None]
    bend = np.r_[0, np.arccos(np.clip((way[1:] * way[:-1]).sum(1), -1, 1)), 0]
    cost = d / d.sum() + 0.10 * (bend[1:] + bend[:-1]) / 2
    s = np.r_[0, np.cumsum(cost)]
    t = np.linspace(0, s[-1], n)
    return np.stack([np.interp(t, s, q[:, k]) for k in range(q.shape[1])], 1)


def ring_of(prof, sides: int) -> tuple:
    """A line (radius, height) turned round y: places (rows, sides + 1, 3) and the angle of every column (0 looks to +Z, a quarter to +X)."""
    a = np.linspace(0, TAU, sides + 1)
    r, y = np.asarray(prof, float).T
    return np.stack([r[:, None] * np.sin(a), np.repeat(y[:, None], sides + 1, 1), r[:, None] * np.cos(a)], 2), a


def off(a, b) -> np.ndarray:
    """The angle between two directions, 0..pi."""
    return np.abs((np.asarray(a) - b + np.pi) % TAU - np.pi)


def ss(a, b, x) -> np.ndarray:
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def shut(p) -> np.ndarray:
    """The last column lies on the first again."""
    p[:, -1] = p[:, 0]
    return p


def chip(p, at, r: float, into) -> np.ndarray:
    """A flake struck off: whatever lies within `r` of `at` gives way along `into` until it lies on the ball's far side."""
    into = np.asarray(into, float) / np.linalg.norm(into)
    d = p - np.asarray(at, float)
    b, c = d @ into, (d * d).sum(-1) - r * r
    t = -b + np.sqrt(np.maximum(b * b - c, 0))
    return p + np.where(c < 0, t, 0)[..., None] * into


def sweep(o: Pieces, path, ring, kind: str, hint=(0, 1, 0), closed=False, caps=True) -> None:
    """`ring`: (m, 2) places round the path, or a function of the share along it: across it, and towards `hint`."""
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
    if caps and not closed:
        m0, m1 = p[0].mean(0), p[-1].mean(0)
        p = np.concatenate([[m0 + (p[0] - m0) * k for k in (0.02, 0.8)], p, [m1 + (p[-1] - m1) * k for k in (0.8, 0.02)]])
    # outwards: away from the path, whichever way it runs
    k = len(p) // 2
    mid = p[k - 1:k + 1].mean((0, 1))
    face = np.cross(p[k, 1] - p[k - 1, 0], p[k, 0] - p[k - 1, 1])
    if face @ ((p[k, 1] + p[k - 1, 0]) / 2 - mid) < 0:
        p = p[:, ::-1]
    o.rows.append((p, kind, True))


def rivet(o: Pieces, at, axis, r: float, seed: int, kind: str) -> None:
    z = np.asarray(axis, float) / np.linalg.norm(axis)
    x = np.cross(z, (0.3, 0.9, 0.2))
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    a = np.linspace(0, TAU, 10)
    h = 0.55 * r * np.random.default_rng(seed).uniform(0.8, 1.2)
    rows = [np.asarray(at) + q * r * (np.cos(a)[:, None] * x + np.sin(a)[:, None] * y) + z * (k * h - 0.0004) for q, k in ((1.0, 0.0), (0.95, 0.45), (0.62, 0.88), (0.06, 1.0))]
    o.add(np.stack(rows), kind, True, z)


# ---------------------------------------------------------------------------------------------------------------- grinding
MORTAR_IN = [(0.0006, 0.0330), (0.020, 0.0334), (0.039, 0.0420), (0.0535, 0.0640), (0.0605, 0.0930)]
MORTAR = MORTAR_IN + [(0.0620, 0.1050), (0.0650, 0.1125), (0.0735, 0.1130), (0.0782, 0.1095), (0.0782, 0.1000), (0.0735, 0.0760), (0.0660, 0.0470), (0.0590, 0.0260),
                      (0.0585, 0.0170), (0.0655, 0.0095), (0.0665, 0.0030), (0.0640, 0.0), (0.0640, 0.0), (0.0400, 0.0014), (0.0006, 0.0018)]
SPOUT = -TAU / 4
CHIPS = ((0.35, 0.0700, 0.1165, 0.0088), (1.95, 0.0785, 0.1135, 0.0120), (2.12, 0.0800, 0.1060, 0.0075), (4.05, 0.0660, 0.1160, 0.0070), (5.55, 0.0800, 0.1120, 0.0096), (0.9, 0.0685, 0.0040, 0.0095),
         (3.4, 0.0690, 0.0020, 0.0110))


def mortar() -> Pieces:
    """Hewn from the valley's grey stone: four ribs, a lip to pour from, its rim chipped by a century of pestles."""
    o = Pieces()
    prof = smooth(MORTAR, 72)
    p, a = ring_of(prof, 88)
    r, y = np.hypot(p[..., 0], p[..., 2]), p[..., 1]
    outer = np.arange(len(prof))[:, None] > int(np.argmax(prof[:, 1]))
    d = np.stack([np.sin(a), 0 * a, np.cos(a)], 1)[None]
    for k, (at, wide) in enumerate(((0.62, 0.14), (2.50, 0.15), (3.80, 0.14), (5.62, 0.16))):
        rib = np.exp(-(off(a, at) / (wide * (0.52 + 0.30 * ss(0.05, 0.11, y)))) ** 2) * outer * ss(0.016, 0.045, y) * (0.42 + 0.58 * ss(0.045, 0.108, y)) * ss(0.1138, 0.1105, y)
        p = p + (0.0098 * rib)[..., None] * d
    lip = np.exp(-(off(a, SPOUT) / 0.21) ** 2)[None] * ss(0.078, 0.110, y)
    p = p + (0.0105 * lip)[..., None] * d - (0.0065 * lip)[..., None] * np.array([0, 1, 0])
    # nobody cut it on a wheel: it is a little oval and leans
    p[..., 0] *= 1.018
    p[..., 1] += 0.012 * p[..., 0] * ss(0.02, 0.10, y)
    p = rough(p, 0.0011, 34.0, 11)
    p = rough(p, 0.00045, 130.0, 14)
    for at, rr, yy, big in CHIPS:
        way = np.array([np.sin(at), 0, np.cos(at)])
        p = chip(p, way * rr + (0, yy, 0), big, -way * 0.55 + np.array([0, -0.8 if yy > 0.05 else 0.7, 0]))
    o.add(shut(p), "stone", True)
    return o


def pestle() -> Pieces:
    """Turned from pear wood by a man who seldom turned: its foot swollen and dark, a crack up its side."""
    o = Pieces()
    prof = smooth([(0.0004, 0.0), (0.0090, 0.0006), (0.0172, 0.0050), (0.0212, 0.0140), (0.0208, 0.0260), (0.0165, 0.0420), (0.0128, 0.0600), (0.0117, 0.0850), (0.0122, 0.1180), (0.0118, 0.1450),
                   (0.0108, 0.1580), (0.0135, 0.1665), (0.0152, 0.1745), (0.0132, 0.1830), (0.0070, PESTLE_LONG), (0.0004, PESTLE_LONG + 0.0002)], 46)
    p, a = ring_of(prof, 26)
    p[..., 0] = p[..., 0] * 0.96 + 0.0016 * np.sin(p[..., 1] * 21)          # dried crooked
    p = rough(p, 0.0005, 60.0, 21)
    p = chip(p, (0.0168, 0.004, 0.012), 0.0060, (-0.6, 0.7, -0.3))
    o.add(shut(p), "pestle", True)
    return o


# ---------------------------------------------------------------------------------------------------------------- heating
def sprung(wide, a):
    """How far the dish stands off its round shape: sprung by heat, its rim bent where it fell."""
    return 0.0030 * np.sin(a * 2 + 0.7) * ss(0.07, 0.12, wide) - 0.0045 * np.exp(-(off(a, 2.3) / 0.22) ** 2) * ss(0.09, 0.12, wide)


def coals_dish() -> Pieces:
    """A shallow pan of beaten iron on three feet; three straps riveted to it are bent in over the coals to carry a pan."""
    o = Pieces()
    prof = smooth([(0.0006, 0.0520), (0.060, 0.0525), (0.0950, 0.0615), (0.1115, 0.0780), (0.1165, 0.0905), (0.1190, 0.0945), (0.1228, 0.0948), (0.1245, 0.0920), (0.1232, 0.0896), (0.1192, 0.0890),
                   (0.1140, 0.0765), (0.0970, 0.0590), (0.0620, 0.0496), (0.0006, 0.0488)], 46)
    p, a = ring_of(prof, 72)
    p = rough(p, 0.0016, 17.0, 31)
    p = rough(p, 0.0006, 70.0, 34)
    p[..., 1] += sprung(np.hypot(p[..., 0], p[..., 2]), a)
    o.add(shut(p), "iron", True, None)
    for k in range(3):
        w = TAU * k / 3 + 0.35
        d = np.array([np.sin(w), 0, np.cos(w)])
        way = smooth([d * 0.068 + (0, 0.0478, 0), d * 0.090 + (0, 0.0532, 0), d * 0.1020 + (0, 0.0480, 0), d * 0.1085 + (0, 0.0260, 0), d * 0.1120 + (0, 0.0060, 0), d * 0.1190 + (0, 0.0012, 0), d * 0.1290 + (0, 0.0016, 0), d * 0.1330 + (0, 0.0056, 0)], 17)
        sweep(o, rough(way, 0.0007, 40.0, 40 + k), lambda s: flat(0.0165 - 0.0045 * s, 0.0040, 0.0009), "iron", hint=-d * 0.4 - np.array([0, 1, 0]))
        for r in (0.074, 0.089):
            rivet(o, d * r + (0, 0.0440 + 0.27 * (r - 0.074), 0), (-0.25 * d[0], -1, -0.25 * d[2]), 0.0036, 50 + k, "iron")
        w += TAU / 6 + (0.05, -0.04, 0.02)[k]
        d = np.array([np.sin(w), 0, np.cos(w)])
        top = 0.1285 - 0.0018
        way = smooth([d * 0.1130 + (0, 0.0700, 0), d * 0.1230 + (0, 0.0840, 0), d * 0.1262 + (0, 0.0960, 0), d * 0.1262 + (0, 0.1100, 0), d * 0.1225 + (0, top - 0.0030, 0), d * 0.1100 + (0, top + 0.0002, 0),
                      d * 0.0750 + (0, top, 0), d * 0.0360 + (0, top - 0.0004, 0), d * 0.0300 + (0, top - 0.0060, 0)], 24)
        sweep(o, rough(way, 0.0006, 40.0, 60 + k), lambda s: flat(0.0140 - 0.0030 * s, 0.0036, 0.0009), "iron", hint=d * 0.6 + np.array([0, 1, 0]))
        rivet(o, d * 0.1255 + (0, 0.0850, 0), d, 0.0034, 70 + k, "iron")
    o.rows = [(p * DISH, kind, whole) for p, kind, whole in o.rows]
    return o


def coals() -> tuple:
    """Charcoal heaped in the dish on its ash, as vertices with a colour each: red the piece's own number, green how shut in a place is (the heat lies there), blue 1
    on ash. (places, normals, colours, triangles)"""
    rng = np.random.default_rng(83)
    P, C, F = [], [], []

    def put(p, f, own, ash) -> None:
        F.append(np.asarray(f) + sum(len(q) for q in P))
        P.append(p)
        C.append(np.stack([np.full(len(p), own), np.zeros(len(p)), np.full(len(p), ash)], 1))
    a, r = np.linspace(0, TAU, 41)[:-1], np.linspace(0.004, 0.1035, 12)               # its edge ends inside the iron
    R, A = np.meshgrid(r, a, indexing="ij")
    bed = np.stack([R * np.sin(A), 0 * R, R * np.cos(A)], -1).reshape(-1, 3)
    bed[:, 1] = 0.0688 + 0.0070 * (1 - (R.ravel() / 0.1035) ** 2) + 0.007 * (fbm(bed.astype(np.float32), 55, 3, 5) - 0.5) * ss(0.1035, 0.085, R.ravel()) + sprung(R.ravel(), A.ravel())
    i = np.arange(12 * 40).reshape(12, 40)
    j = np.roll(i, -1, 1)
    put(bed, np.concatenate([np.stack([i[:-1], i[1:], j[1:]], -1).reshape(-1, 3), np.stack([i[:-1], j[1:], j[:-1]], -1).reshape(-1, 3)]), 0.5, 1.0)
    lying = []
    n = 4
    line = np.linspace(-1, 1, n)
    u, v = (q.ravel() for q in np.meshgrid(line, line, indexing="ij"))
    sides = np.concatenate([np.insert(np.column_stack([u, v]), axis, sign, 1) for axis in range(3) for sign in (-1.0, 1.0)])
    cube, same = np.unique(np.round(sides, 6), axis=0, return_inverse=True)
    g = np.arange(n * n).reshape(n, n)
    quad = np.concatenate([np.stack([g[:-1, :-1], g[1:, :-1], g[1:, 1:]], -1).reshape(-1, 3), np.stack([g[:-1, :-1], g[1:, 1:], g[:-1, 1:]], -1).reshape(-1, 3)])
    tri = same.ravel()[np.concatenate([(quad if k in (1, 2, 5) else quad[:, ::-1]) + k * n * n for k in range(6)])]              # every side looks out
    for k in range(74):
        big = rng.uniform(0.0085, 0.0150) * (1.0 if k < 34 else 0.62)
        half = big * np.array([rng.uniform(1.0, 1.75), rng.uniform(0.65, 0.95), rng.uniform(0.75, 1.05)])
        best = None
        for _ in range(16):
            w, far = rng.uniform(0, TAU), 0.090 * rng.random() ** 0.62
            x, z = far * np.sin(w), far * np.cos(w)
            y = 0.0700 + 0.007 * (1 - (far / 0.1085) ** 2) + 0.35 * big
            for q in lying:
                gap = np.hypot(x - q[0], z - q[2])
                if gap < 0.86 * (big + q[3]):
                    y = max(y, q[1] + np.sqrt((0.86 * (big + q[3])) ** 2 - gap * gap) * 0.80)
            if best is None or y + 0.13 * far < best[4]:
                best = (x, y, z, big, y + 0.13 * far)
        if best[1] > 0.1090:
            continue
        lying.append(best)
        q = cube / (np.abs(cube) ** 5).sum(1, keepdims=True) ** (1 / 5)
        lump = 1 + 0.30 * (fbm((q * 1.1 + 9.7 * k).astype(np.float32), 1.0, 3, 90) - 0.5)[:, None] + 0.12 * (value((q * 2.7 + 5.1 * k).astype(np.float32), 1.0, 91) - 0.5)[:, None]
        q = q * lump * half
        for _ in range(2):                                      # broken faces: cut flat
            way = rng.normal(size=3)
            way /= np.linalg.norm(way)
            far = (q @ way).max() * rng.uniform(0.45, 0.8)
            q = q - np.maximum(q @ way - far, 0)[:, None] * way
        spin, _ = np.linalg.qr(rng.normal(size=(3, 3)))
        spin[:, 0] *= np.sign(np.linalg.det(spin))
        tilt = np.eye(3) * 0.6 + spin * 0.4
        t, _, s = np.linalg.svd(tilt)
        w = rng.uniform(0, TAU)
        yaw = np.array([[np.cos(w), 0, np.sin(w)], [0, 1, 0], [-np.sin(w), 0, np.cos(w)]])
        put(q @ (yaw @ t @ s).T + np.array(best[:3]), tri, rng.uniform(0.02, 0.98), 0.0)
    P, C, F = np.concatenate(P) * DISH, np.concatenate(C), np.concatenate(F)
    return P, C, F


PAN_IN = [(0.0006, 0.0018), (0.0490, 0.0020), (0.0560, 0.0060), (0.0605, 0.0180), (0.0645, 0.0420)]      # the inside, foot to rim: what the liquid fills
PAN = PAN_IN + [(0.0655, 0.0465), (0.0672, 0.0490), (0.0692, 0.0486), (0.0696, 0.0466), (0.0680, 0.0452), (0.0660, 0.0440), (0.0620, 0.0170), (0.0572, 0.0042), (0.0500, 0.0002), (0.0006, 0.0)]


def pan_lip(p, a) -> np.ndarray:
    """The rim drawn out and down to a lip, which looks to -X once the pan is turned."""
    w = np.exp(-(off(a, -TAU / 4 - PAN_TURN) / 0.24) ** 2)[None] * ss(0.022, 0.047, p[..., 1])
    d = np.stack([np.sin(a), 0 * a, np.cos(a)], 1)[None]
    return p + (0.0085 * w)[..., None] * d - (0.0040 * w)[..., None] * np.array([0, 1, 0])


def brew_pan() -> Pieces:
    """Beaten copper, black outside, its tin worn through inside; an iron strap riveted to it carries a wooden grip. Built with its grip to +Z; turned by PAN_TURN the lip points to -X."""
    o = Pieces()
    prof = smooth(PAN, 50)
    p, a = ring_of(prof, 72)
    p = pan_lip(p, a)
    p = rough(p, 0.0007, 26.0, 121)
    d1 = np.linalg.norm(p - np.array([0.045, 0.020, 0.044]), axis=-1)
    p = p - (0.0030 * np.exp(-(d1 / 0.014) ** 2))[..., None] * np.array([0.7, 0, 0.7])
    o.add(shut(p), "copper", True)
    lean = np.array([0, np.sin(PAN_RISE), np.cos(PAN_RISE)])
    way = smooth([(0, 0.0180, 0.0632), (0, 0.0310, 0.0655), (0, 0.0420, 0.0690), (0, 0.0480, 0.0790), (0, 0.0520, 0.1050), PAN_GRIP - lean * 0.062, PAN_GRIP - lean * 0.030, PAN_GRIP + lean * 0.067], 26)
    sweep(o, rough(way, 0.0004, 50.0, 131), lambda s: flat(np.interp(s, [0, 0.12, 0.3, 0.55, 0.62, 1.0], [0.026, 0.024, 0.015, 0.013, 0.009, 0.008]), 0.0034, 0.0009), "iron", hint=(0, 0.6, 1))
    for x, y in ((-0.0070, 0.0215), (0.0070, 0.0215), (0.0, 0.0330)):
        rivet(o, (x, y, 0.0660 + 0.09 * (y - 0.02)), (0, -0.15, 1), 0.0030, 140 + int(y * 1000), "iron")
    prof = smooth([(0.0040, -0.0560), (0.0040, -0.0560), (0.0098, -0.0558), (0.0108, -0.0535), (0.0100, -0.0490), (0.0112, -0.0380), (0.0126, -0.0100), (0.0128, 0.0200), (0.0117, 0.0430), (0.0124, 0.0530),
                   (0.0118, 0.0590), (0.0070, 0.0615), (0.0040, 0.0618), (0.0040, 0.0618)], 34)
    g, a = ring_of(prof, 24)
    g[..., 0] *= 0.92
    g = rough(g, 0.0004, 60.0, 151)
    # its own axis y laid along the strap
    b = np.stack([(1, 0, 0), lean, np.cross((1, 0, 0), lean)], 1)
    o.add(shut(g @ b.T + PAN_GRIP), "grip", True)
    ends = [PAN_GRIP + lean * 0.0600, PAN_GRIP + lean * 0.0628, PAN_GRIP + lean * 0.0640]
    sweep(o, np.array(ends), lambda s: oval(0.0062 - 0.002 * s, 0.0050 - 0.002 * s, 10), "iron", hint=(1, 0, 0))                     # its end beaten flat over a washer
    return o


# ---------------------------------------------------------------------------------------------------------------- keeping
VIAL_IN = [(0.0004, 0.0062), (0.0085, 0.0040), (0.0152, 0.0034), (0.0174, 0.0070), (0.0182, 0.0200), (0.0179, 0.0420), (0.0168, 0.0560), (0.0125, 0.0660), (0.0080, 0.0725), (0.0068, 0.0790)]
VIAL_OUT = [(0.0074, 0.0885), (0.0100, 0.0950), (0.0112, 0.0964), (0.0124, 0.0952), (0.0120, 0.0928), (0.0094, 0.0880), (0.0085, 0.0790), (0.0098, 0.0722), (0.0142, 0.0668), (0.0184, 0.0570),
            (0.0196, 0.0425), (0.0199, 0.0200), (0.0194, 0.0060), (0.0172, 0.0008), (0.0120, 0.0002), (0.0040, 0.0034), (0.0004, 0.0042)]


def vial() -> Pieces:
    """Forest glass blown thin: green, full of seeds, standing a little askew on its kicked foot."""
    o = Pieces()
    p, _ = ring_of(smooth(VIAL_IN + VIAL_OUT, 64), 40)
    p[..., 0] += 0.0011 * ss(0.03, 0.09, p[..., 1])
    p = rough(p, 0.00035, 45.0, 161)
    o.add(shut(p), "glass", True)
    return o


def cork() -> Pieces:
    """Its axis y, the plane where it sits flush in the vial's mouth at y = 0."""
    o = Pieces()
    prof = smooth([(0.0004, -0.0105), (0.0055, -0.0104), (0.0063, -0.0095), (0.0071, 0.0), (0.0080, 0.0078), (0.0076, 0.0090), (0.0004, 0.0094)], 16)
    p, _ = ring_of(prof, 18)
    o.add(shut(rough(p, 0.00045, 130.0, 171)), "cork", True)
    return o


POT_IN = [(0.0004, 0.0050), (0.0200, 0.0055), (0.0285, 0.0110), (0.0318, 0.0220), (0.0308, 0.0360), (0.0278, 0.0450)]
POT = POT_IN + [(0.0276, 0.0505), (0.0290, 0.0550), (0.0318, 0.0562), (0.0336, 0.0545), (0.0328, 0.0505), (0.0308, 0.0478), (0.0322, 0.0425), (0.0360, 0.0340), (0.0366, 0.0220), (0.0330, 0.0095), (0.0272, 0.0025),
                (0.0262, 0.0002), (0.0240, 0.0), (0.0190, 0.0012), (0.0004, 0.0016)]


def paste_pot() -> Pieces:
    o = Pieces()
    p, a = ring_of(smooth(POT, 56), 52)
    r = np.hypot(p[..., 0], p[..., 2])
    turn = 0.00035 * np.sin(p[..., 1] * 1250 + a[None] * 1.0)                    # the ridges the fingers left on the wheel
    p[..., 0] *= 1 + turn / np.maximum(r, 0.004)
    p[..., 2] *= 1 + turn / np.maximum(r, 0.004)
    p[..., 0] *= 1.02
    p = rough(p, 0.0006, 40.0, 181)
    p = chip(p, (0.0290, 0.0600, 0.0165), 0.0062, (-0.4, -0.8, -0.2))
    p = chip(p, (-0.0330, 0.0570, -0.0050), 0.0040, (0.5, -0.8, 0))
    o.add(shut(p), "clay", True)
    return o


def lid(o: Pieces, lying: bool) -> None:
    """A round of old linen and its string: thrown down beside the pot, or tied over its mouth."""
    a, r = np.linspace(0, TAU, 57), np.linspace(0.0005, 0.049, 15)
    R, A = np.meshgrid(r * 1.0, a, indexing="ij")
    edge = 1 + (0.06 * np.sin(3 * A + 1) + 0.03 * np.sin(7 * A)) * ss(0.02, 0.049, R)
    if lying:
        x, z = R * edge * np.sin(A), R * edge * np.cos(A)
        q = np.stack([x, 0 * x, z], -1).reshape(-1, 3).astype(np.float32)
        lift = 0.0135 * np.clip(fbm(q, 24, 2, 191) - 0.36, 0, 1) + 0.0050 * ss(0.026, 0.049, R).ravel() * (0.5 + 0.5 * np.sin(5 * A.ravel() + 2)) + 0.0022 * np.exp(-((R.ravel() - 0.031) / 0.004) ** 2) * (1 + np.sin(17 * A.ravel()))
        p = np.stack([x, 0.0009 + lift.reshape(x.shape), z], -1)
        fold = np.clip(p[..., 0] - 0.028, 0, None)                         # one side turned over itself
        p[..., 0] -= 1.55 * fold
        p[..., 1] += np.where(fold > 0, 0.0052 * ss(0, 0.004, fold) + 0.10 * fold, 0)
    else:
        prof = np.interp(R, [0, 0.026, 0.031, 0.0342, 0.0370, 0.0395, 0.0412, 0.049], [0, 0.026, 0.031, 0.0347, 0.0348, 0.0324, 0.0326, 0.0420])             # tied in under the rim
        high = np.interp(R, [0, 0.026, 0.031, 0.0342, 0.0370, 0.0395, 0.0412, 0.049], [0.0555, 0.0568, 0.0577, 0.0560, 0.0515, 0.0486, 0.0468, 0.0385])
        pleat = ss(0.0405, 0.0470, R) * 0.0046 * np.sin(13 * A + 1.5 * np.sin(2 * A))
        rr = (prof + pleat) * (1 + 0.02 * np.sin(3 * A))
        p = np.stack([rr * np.sin(A), high - 0.0015 * np.sin(4 * A + 1) * ss(0.02, 0, R), rr * np.cos(A)], -1)
    p = shut(p)
    for face in (1, -1):
        n = np.cross(np.gradient(p, axis=1), np.gradient(p, axis=0))
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        if (n[5] @ np.array([0, 1.0, 0])).mean() < 0:
            n = -n
        q = p + n * 0.00035 * face
        looks = np.cross(q[2, 1] - q[1, 0], q[2, 0] - q[1, 1]) @ n[1, 0] * face
        o.rows.append((shut(q) if looks > 0 else shut(q)[:, ::-1], "linen", True))
    if lying:
        s = np.linspace(0, 1, 60)
        way = np.stack([0.030 * np.cos(7.5 * s) * (1.15 - 0.5 * s) + 0.012, 0.0014 + 0.0017 * (s > 0.55) + 0.0009 * np.sin(23 * s) ** 2, 0.052 + 0.016 * np.sin(7.5 * s) * (1.2 - 0.6 * s) - 0.004 * s], 1)
        sweep(o, way, wire(0.00085, 6), "string")
    else:
        s = np.linspace(0, 2 * TAU, 61)
        sweep(o, np.stack([0.0338 * np.sin(s), 0.0469 + 0.0015 * s / TAU + 0.0004 * np.sin(3 * s), 0.0338 * np.cos(s)], 1), wire(0.0009, 6), "string")
        for w in (-1, 1):
            t = np.linspace(0, 1, 14)
            sweep(o, np.stack([0.0010 + w * 0.014 * t ** 0.8, 0.0482 - 0.020 * t ** 1.4 + 0.004 * np.sin(5 * t), 0.0352 + 0.0130 * ss(0.0, 0.45, t) - 0.0050 * ss(0.6, 1.0, t)], 1), wire(0.0008, 6), "string")
        t = np.linspace(0, TAU, 13)[:-1]
        sweep(o, np.stack([0.0024 * np.cos(t), 0.0480 + 0.0020 * np.sin(t), 0.0354 + 0.0006 * np.sin(2 * t)], 1), wire(0.0010, 6), "string", closed=True, hint=(0, 0, 1))


# ---------------------------------------------------------------------------------------------------------------- the candle
CANDLE_HIGH = 0.186                    # where the wick leaves the tallow
WICK_LONG = 0.012


def candle_mid(y) -> tuple:
    """It hung crooked while it set."""
    y = np.asarray(y, float)
    return 0.0042 * np.sin(y * 17.0) * ss(0.0, 0.10, y) + 0.0020 * np.sin(y * 47), 0.0030 * np.sin(y * 23.0 + 1.0) * ss(0.0, 0.10, y)


def corpse_candle() -> Pieces:
    """Dipped by hand in what was at hand: grey yellow, thick and thin, runs of tallow down its sides, a foot of what dripped and set."""
    o = Pieces()
    y = np.r_[0.0008, 0.0012, 0.0030, 0.0058, 0.0085, np.linspace(0.013, 0.170, 46), 0.1755, 0.1800, 0.1832, 0.1846]
    r = np.interp(y, [0, 0.0025, 0.006, 0.012, 0.03, 0.07, 0.12, 0.160, 0.176, 0.1846], [0.031, 0.0300, 0.0225, 0.0185, 0.0172, 0.0166, 0.0157, 0.0149, 0.0140, 0.0122])
    a = np.linspace(0, TAU, 61)
    q = np.stack([np.sin(a)[None] * 0.9 + 0 * y[:, None], y[:, None] * 14 + 0 * a[None], np.cos(a)[None] * 0.9 + 0 * y[:, None]], -1)
    rr = r[:, None] * (1 + 0.16 * (fbm(q.reshape(-1, 3).astype(np.float32), 1.3, 3, 201).reshape(q.shape[:2]) - 0.5))
    foot = ss(0.012, 0.0, y)[:, None]
    rr = rr * (1 + foot * (0.16 * np.sin(3 * a + 0.6) + 0.10 * np.sin(5 * a + 2) + 0.05 * np.sin(9 * a)))
    rr = rr + 0.0007 * np.sin(y[:, None] * 330 + 2 * np.sin(a)) * ss(0.02, 0.05, y)[:, None]                       # one coat over the other
    for at, top, low, wide, fat in ((0.4, 0.183, 0.060, 0.20, 0.0042), (1.7, 0.181, 0.118, 0.16, 0.0034), (2.9, 0.178, 0.020, 0.23, 0.0048), (3.25, 0.150, 0.075, 0.15, 0.0030), (4.6, 0.183, 0.092, 0.18, 0.0040),
                                    (5.5, 0.176, 0.030, 0.17, 0.0034), (0.9, 0.120, 0.008, 0.16, 0.0030)):
        bend = at + 0.10 * np.sin(y * 40 + at * 5)
        body = ss(low - 0.004, low + 0.004, y) * ss(top + 0.003, top - 0.010, y) * (0.55 + 0.55 * np.exp(-((y - low - 0.006) / 0.007) ** 2))
        rr = rr + fat * body[:, None] * np.exp(-(np.stack([off(a, b) for b in bend]) / wide) ** 2)
    mx, mz = candle_mid(y)
    p = np.stack([rr * np.sin(a) + mx[:, None], np.repeat(y[:, None], 61, 1), rr * np.cos(a) + mz[:, None]], -1)
    rim = p[-1]
    mid = np.array([mx[-1], 0, mz[-1]])
    more = []
    for k, h in ((0.93, 0.1851), (0.80, 0.1846), (0.55, 0.1828), (0.28, 0.1826), (0.10, 0.1840), (0.03, 0.1846)):       # the hollow round the wick
        q = mid + (rim - mid * 1.0) * k
        q[:, 1] = h + 0.0010 * np.sin(2 * a + 1) * k
        more.append(q)
    p = np.concatenate([p, more])
    p[:, :, 1] = np.maximum(p[:, :, 1], 0.0)
    under = np.stack([p[0] * (1, 0, 1), p[0] * (0.02, 0, 0.02)])[::-1]
    p = np.concatenate([under, p])
    o.add(shut(p), "tallow", True)
    return o


def wick() -> Pieces:
    o = Pieces()
    mx, mz = candle_mid(0.1846)
    t = np.linspace(0, 1, 9)
    way = np.stack([mx + 0.0022 * t ** 2, CANDLE_HIGH - 0.004 + (WICK_LONG + 0.003) * t, mz + 0.0012 * np.sin(2.2 * t)], 1)
    sweep(o, way, lambda s: wire(0.00125 * (1 - 0.25 * s) * (1 + 0.12 * np.sin(25 * s)), 7), "wick", hint=(1, 0, 0))
    return o


WICK_TOP = (float(candle_mid(0.1846)[0]) + 0.0016, CANDLE_HIGH + 0.0075, float(candle_mid(0.1846)[1]) + 0.0011)


# ------------------------------------------------------------------------------------------------- what the fingers bring: wax, honey, a stick, a spill
def broken(outline, high: float, seed: int, bite: float) -> np.ndarray:
    """A flat piece broken out of something larger: `outline` its corners seen from above, its edges worn, its faces uneven. About the origin."""
    a = np.linspace(0, TAU, 73)
    way = np.stack([np.sin(a), np.cos(a)], 1)
    q = np.asarray(outline, float)
    r = np.full(len(a), 9.0)
    for m, n in zip(q, np.roll(q, -1, 0)):                                      # how far it is to the edge in every direction
        e = n - m
        det = way[:, 0] * -e[1] + way[:, 1] * e[0]
        t = (m[0] * -e[1] + m[1] * e[0]) / np.where(abs(det) < 1e-9, 1e-9, det)
        u = (way[:, 0] * m[1] - way[:, 1] * m[0]) / np.where(abs(det) < 1e-9, 1e-9, det)
        r = np.where((t > 0) & (u >= -1e-6) & (u <= 1 + 1e-6), np.minimum(r, t), r)
    kern = np.exp(-(np.arange(-3, 4) / 1.4) ** 2)
    r = np.convolve(np.r_[r[-4:-1], r, r[1:4]], kern / kern.sum(), "valid")
    s = np.linspace(-1, 1, 15)
    rows = [np.stack([r * way[:, 0] * k, np.full(73, -high / 2), r * way[:, 1] * k], 1) for k in (0.03, 0.35, 0.68)]
    rows += [np.stack([r * way[:, 0] * k, np.full(73, y * high / 2), r * way[:, 1] * k], 1) for y, k in zip(s, 0.86 + 0.14 * (1 - abs(s) ** 4))]
    rows += [np.stack([r * way[:, 0] * k, np.full(73, high / 2), r * way[:, 1] * k], 1) for k in (0.68, 0.35, 0.03)]
    p = np.stack(rows)
    g = (p * 60).reshape(-1, 3).astype(np.float32)
    rug = np.stack([fbm(g + 31 * i, 1.0, 4, seed + i).reshape(p.shape[:2]) - 0.5 for i in range(3)], -1)
    return shut(p + bite * rug)


def wax_cake() -> Pieces:
    """A corner broken from the round cake a chandler casts: two broken sides and a piece of the round."""
    o = Pieces()
    round_ = [(0.030 * np.sin(w) - 0.014, 0.030 * np.cos(w) - 0.013) for w in np.linspace(-0.10, 1.75, 7)]
    o.add(broken([(-0.017, -0.015)] + round_, 0.0165, 610, 0.0042), "wax", True)
    return o


def honeycomb() -> Pieces:
    """Cut out of the skep with a knife: a slab with cells on both faces."""
    o = Pieces()
    o.add(broken([(-0.022, -0.013), (-0.020, 0.015), (0.004, 0.018), (0.023, 0.010), (0.019, -0.016)], 0.019, 640, 0.0034), "comb", True)
    return o


STICK_LONG = 0.92


def ring_stick() -> Pieces:
    """A hazel rod broken off by the way and cut to a point: it leans in the fist, its point at the origin, its way up +Y."""
    o = Pieces()
    t = np.linspace(0, 1, 40)
    y = STICK_LONG * t
    way = np.stack([0.010 * np.sin(4.1 * t) + 0.004 * np.sin(13 * t), y, 0.012 * np.sin(3.0 * t + 0.8) - 0.012 * np.sin(0.8) + 0.003 * np.sin(17 * t)], 1)

    def ring(s: float) -> np.ndarray:
        r = 0.0088 - 0.0020 * s
        r *= float(ss(-0.004, 0.055, s)) * 0.86 + 0.14                                          # the point
        for knot in (0.21, 0.47, 0.70, 0.88):
            r += 0.0017 * np.exp(-((s - knot) / 0.010) ** 2)
        a = np.arange(12) / 12 * TAU
        return np.stack([r * np.cos(a) * (1 + 0.05 * np.sin(3 * a + 9 * s)), r * np.sin(a)], 1)

    sweep(o, way, ring, "bark", hint=(1, 0, 0))
    return o


SPILL_LONG = 0.17


def spill() -> Pieces:
    """A splinter of resinous pine to carry fire from one light to another, its end burnt."""
    o = Pieces()
    t = np.linspace(0, 1, 26)
    way = np.stack([0.0016 * np.sin(5 * t), SPILL_LONG * t, 0.0022 * t ** 2], 1)

    def ring(s: float) -> np.ndarray:
        w = (0.0024 - 0.0006 * s) * (0.55 if s > 0.985 else 1.0)
        d = 0.0014 - 0.0003 * s
        return np.array([(-w, -d), (0, -d * 1.05), (w, -d * 0.9), (w, 0), (w * 0.95, d), (0, d * 0.9), (-w * 0.9, d), (-w, 0)])

    sweep(o, way, ring, "split", hint=(1, 0, 0))
    return o


# ---------------------------------------------------------------------------------------------------------------- the page
LEAF_W, LEAF_H = 0.128, 0.172


def recipe_leaf() -> Pieces:
    """One leaf of rag paper lying on the bench (its head to -Z): cockled, two corners curling up, folded twice once and pressed flat again."""
    o = Pieces()
    u, v = np.meshgrid(np.linspace(-0.5, 0.5, 27), np.linspace(-0.5, 0.5, 35))
    x, z = u * LEAF_W, v * LEAF_H
    s = (x + LEAF_W / 2) + 0.80 * (z + LEAF_H / 2)                       # the corner at the head on the left burnt away: what is left is drawn back behind the bite
    way = np.arctan2(z + LEAF_H / 2, x + LEAF_W / 2)
    bite = 0.0225 + 0.0050 * np.sin(5.1 * way + 0.6) + 0.0026 * np.sin(13 * way + 1.0) + 0.0012 * np.sin(29 * way)
    push = np.clip(1 - s / 0.056, 0, 1) * bite
    x, z = x + push * 0.61, z + push * 0.49
    edge = np.stack([0 * x, x * 60, z * 60], -1).reshape(-1, 3).astype(np.float32)
    x = x * (1 + 0.020 * (value(edge, 1.7, 211).reshape(x.shape) - 0.5) * (abs(u) > 0.49))
    z = z * (1 + 0.016 * (value(edge, 1.5, 212).reshape(x.shape) - 0.5) * (abs(v) > 0.49))
    q = np.stack([x, 0 * x, z], -1).reshape(-1, 3).astype(np.float32)
    y = 0.0012 + 0.0060 * np.clip(fbm(q, 17, 2, 213).reshape(x.shape) - 0.30, 0, 1)
    y += 0.0030 * np.exp(-(abs(v + 0.02) / 0.022)) + 0.0018 * np.exp(-(abs(u - 0.03) / 0.020))
    for cx, cz, far, up in ((0.5, 0.5, 0.050, 0.020), (-0.5, -0.5, 0.040, 0.013), (0.5, -0.5, 0.028, 0.006), (-0.5, 0.5, 0.022, 0.004)):
        d = np.clip(far - ((cx * LEAF_W - x) * np.sign(cx) + (cz * LEAF_H - z) * np.sign(cz)), 0, None) / far
        y += up * d ** 1.7
        x = x - np.sign(cx) * 0.35 * up * d ** 2
        z = z - np.sign(cz) * 0.35 * up * d ** 2
    p = np.stack([x, y, z], -1)
    n = np.cross(np.gradient(p, axis=0), np.gradient(p, axis=1))
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    n *= np.sign(n[..., 1:2])
    o.add(p + n * 0.00012, "page", False, (0, 1, 0))
    o.add(p - n * 0.00012, "back", False, (0, -1, 0))
    return o


def fluid(inside, sides: int = 40, rows: int = 14, caps: int = 9, shrink: float = 0.985) -> tuple:
    """What stands in a vessel whose inside is the line `inside`: a skin from its foot up and a lid over it. UV.x is the height as a share of the whole, UV.y 1 on the
    skin and the share of the radius on the lid: the shader (craft_liquid) lowers it to `fill`. (places, normals, uv, triangles, the radius at 16 heights, foot, height)"""
    line = smooth(inside, 200)
    y0, y1 = line[:, 1].min(), line[-1, 1]
    order = np.argsort(line[:, 1], kind="stable")
    at = lambda y: np.interp(y, line[order, 1], np.maximum.accumulate(line[order, 0]) if line[-1, 0] >= line[:, 0].max() - 1e-9 else line[order, 0])      # noqa: E731
    table = shrink * at(np.linspace(y0, y1, 16))
    a = np.linspace(0, TAU, sides + 1)
    h = np.r_[np.linspace(0, 1, rows), np.ones(caps)]
    s = np.r_[np.ones(rows), np.linspace(1, 0.02, caps + 1)[1:] ** 0.8]
    y = y0 + (y1 - y0) * h
    r = np.interp(h, np.linspace(0, 1, 16), table) * s
    p = np.stack([r[:, None] * np.sin(a), np.repeat(y[:, None], sides + 1, 1), r[:, None] * np.cos(a)], -1)
    n = np.where((np.arange(len(h)) >= rows)[:, None, None], np.array([0, 1.0, 0]), np.stack([np.sin(a), 0 * a, np.cos(a)], -1)[None])
    uv = np.stack(np.broadcast_arrays(h[:, None], s[:, None] + 0 * a[None]), -1)
    i = np.arange(len(h) * (sides + 1)).reshape(len(h), sides + 1)
    f = np.concatenate([np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 3)])
    P, N = p.reshape(-1, 3), np.broadcast_to(n, p.shape).reshape(-1, 3)
    if (np.cross(P[f[:, 1]] - P[f[:, 0]], P[f[:, 2]] - P[f[:, 0]]) * N[f].sum(1)).sum() < 0:
        f = f[:, ::-1]
    return P, N, uv.reshape(-1, 2), f, table, y0, y1 - y0


def grist() -> tuple:
    """What lies in the mortar: a bed that fits its bowl and crumbs on it. Colour: the middle of its crumb as shares of 0.1 m round (0, 0.05, 0); UV.x: its own number (the
    radius as a share on the bed); UV.y: 1 on crumbs. Origin: the mortar's."""
    rng = np.random.default_rng(223)
    a, s = np.linspace(0, TAU, 45)[:-1], np.linspace(0.02, 1, 16)
    S, A = np.meshgrid(s, a, indexing="ij")
    line = smooth(MORTAR_IN, 200)
    wall = lambda y: np.interp(y, line[:, 1], line[:, 0])              # noqa: E731
    edge = float(wall(0.0480))
    r = S * edge * (1 + 0.03 * np.sin(3 * A + 1) * S)
    y = 0.0440 + 0.0050 * S ** 2 + 0.0016 * np.sin(2 * A) * S
    P = [np.stack([r * np.sin(A), y, r * np.cos(A)], -1).reshape(-1, 3)]
    i = np.arange(16 * 44).reshape(16, 44)
    j = np.roll(i, -1, 1)
    F = [np.concatenate([np.stack([i[:-1], i[1:], j[1:]], -1).reshape(-1, 3), np.stack([i[:-1], j[1:], j[:-1]], -1).reshape(-1, 3)])]
    C, U = [np.full((16 * 44, 3), 0.5)], [np.stack([S.ravel(), 0 * S.ravel()], 1)]
    ico = np.array([(0, 1, 0.0), (0.894, 0.447, 0), (0.276, 0.447, 0.851), (-0.724, 0.447, 0.526), (-0.724, 0.447, -0.526), (0.276, 0.447, -0.851), (0.724, -0.447, 0.526), (-0.276, -0.447, 0.851),
                    (-0.894, -0.447, 0), (-0.276, -0.447, -0.851), (0.724, -0.447, -0.526), (0, -1, 0)])
    from scipy.spatial import ConvexHull
    for k in range(150):
        d, w = edge * 0.93 * np.sqrt(rng.random()), rng.uniform(0, TAU)
        big = rng.uniform(0.0016, 0.0050) if k < 100 else rng.uniform(0.0010, 0.0020)
        mid = np.array([d * np.sin(w), 0.0440 + 0.0050 * (d / edge) ** 2 + big * rng.uniform(0.05, 0.6), d * np.cos(w)])
        q = ico * rng.uniform(0.7, 1.15, (12, 1)) * big * np.array([rng.uniform(1.0, 1.9), rng.uniform(0.35, 0.8), rng.uniform(0.7, 1.1)])
        t = rng.uniform(-0.5, 0.5, 2)
        w = rng.uniform(0, TAU)
        turn = np.array([[np.cos(w), 0, np.sin(w)], [0, 1, 0], [-np.sin(w), 0, np.cos(w)]]) @ np.array([[1, -t[0], 0], [t[0], 1, -t[1]], [0, t[1], 1]])
        q = q @ turn.T
        hull = ConvexHull(q)
        f = hull.simplices.copy()
        flip = (np.cross(q[f[:, 1]] - q[f[:, 0]], q[f[:, 2]] - q[f[:, 0]]) * q[f].mean(1)).sum(1) < 0
        f[flip] = f[flip][:, ::-1]
        F.append(f + sum(len(x) for x in P))
        P.append(q + mid)
        C.append(np.tile(0.5 + (mid - (0, 0.05, 0)) / 0.1, (12, 1)))
        U.append(np.tile((rng.uniform(0.02, 0.98), 1.0), (12, 1)))
    return tuple(np.concatenate(x) for x in (P, C, U, F))
