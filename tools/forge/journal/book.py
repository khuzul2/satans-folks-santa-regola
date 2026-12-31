"""The player's journal as a village binder made it about 1560: two thin boards under dark calf, four raised bands, rag paper sewn in gatherings, two leather ties.
Metres in the book's own frame, open in the middle: x to the reader's right, y out of the page towards the eye, z down the page (the tail edge is at +z), the
gutter at x = 0. The rest pose is the open book; `shut` holds the places of the same points in the closed one, where both halves stand up on the spine."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "people"))
from noise3 import fbm  # noqa: E402

TAU = 2 * np.pi
W, H = 0.140, 0.200                      # a page; its picture is as wide as it is high times W / H
T = 0.0170                                # the leaves of one half, pressed
HX = 0.0175                               # where a board turns on the spine
BW, BH, BT = 0.1475, 0.2115, 0.0036       # a board
OPEN = np.radians(6.0)                    # the boards of the open book lift a little from flat
SHUT = np.radians(90.0)
STEEP, EASE = np.radians(66.0), 1.35      # how the leaves come up out of the gutter
SEAT = 0.0015                             # the deepest place of the gutter
LEAF_AT = np.array([0.0, 0.0055, 0.0110, 0.0170, 0.0240, 0.0330, 0.0460, 0.0650, 0.0880, 0.1130])          # joints of the loose leaf, along it
LEAF_ROWS = (-H / 2, H / 2)
BANDS = tuple(H * k for k in (-0.335, -0.115, 0.115, 0.335))
BONES = ["book", "board_l", "board_r"] + [f"leaf_{r}{k}" for r in "ht" for k in range(len(LEAF_AT))] + [f"tie_{s}{k}" for s in "lr" for k in range(3)]


def smooth(a: float, b: float, x) -> np.ndarray:
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def turned(p: np.ndarray, a: float, side: int = 1, at=(HX, 0.0)) -> np.ndarray:
    """(x, y, ...) turned by `a` about the hinge of the right (+1) or left (-1) board; positive lifts the board."""
    c, s = np.cos(a * side), np.sin(a * side)
    x, y = p[..., 0] - at[0] * side, p[..., 1] - at[1]
    out = p.copy()
    out[..., 0], out[..., 1] = c * x - s * y + at[0] * side, s * x + c * y + at[1]
    return out


# ----------------------------------------------------------------------------------------------- how the paper lies

def _bow(s: np.ndarray, ease: float) -> np.ndarray:
    return OPEN + (STEEP - OPEN) * np.exp(-(s / ease) ** EASE) - np.radians(2.5) * (s / W) ** 2


def _height(ease: float) -> float:
    s = np.linspace(0, 0.075, 1500)
    a = _bow(s, ease)
    p = np.array([0.0, SEAT]) + np.array([np.trapezoid(np.cos(a), s), np.trapezoid(np.sin(a), s)])
    return turned(np.array([p[0], p[1]]), -OPEN)[1]


def _solve() -> float:
    lo, hi = 0.003, 0.05
    for _ in range(50):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if _height(mid) < T else (lo, mid)
    return lo


EASE_M = _solve()
_S = np.linspace(0, W * 1.05, 4000)
_A = _bow(_S, EASE_M)
_X = np.concatenate([[0], np.cumsum((np.cos(_A)[1:] + np.cos(_A)[:-1]) / 2 * np.diff(_S))])
_Y = SEAT + np.concatenate([[0], np.cumsum((np.sin(_A)[1:] + np.sin(_A)[:-1]) / 2 * np.diff(_S))])


def slope(s) -> np.ndarray:
    """How steep the top leaf of the right half stands, `s` metres from the gutter (radians)."""
    return np.interp(s, _S, _A)


def top(s) -> np.ndarray:
    return np.stack([np.interp(s, _S, _X), np.interp(s, _S, _Y)], -1)


def under(s) -> np.ndarray:
    """The lowest leaf, on the board."""
    s = np.asarray(s, float)
    return turned(np.stack([HX + 0.003 + s, 0 * s + 0.0006], -1), OPEN)


def cockle(s, z) -> np.ndarray:
    """Damp paper dries in waves: how far the right hand page stands out, more towards its edges. The left one shows the same leaf from behind."""
    s, z = np.broadcast_arrays(np.asarray(s, float), np.asarray(z, float))
    q = np.stack([s, z, 0 * s + 0.31], -1).reshape(-1, 3).astype(np.float32)
    n = (2 * fbm(q, 21.0, 2, 7) - 1).reshape(s.shape)
    side = 0.25 * smooth(0.02, 0.06, s) + 0.75 * smooth(0.075, 0.14, s)
    end = 0.45 + 0.55 * smooth(0.045, 0.1, abs(z))
    wave = np.sin(z * 118 + 2.2 * np.sin(s * 22) + 0.6) * smooth(0.09, 0.14, s)
    return 0.0019 * n * side * end + 0.0006 * wave * end


def outline(z) -> np.ndarray:
    """The fore-edge of a page was cut with a knife and has frayed since."""
    z = np.asarray(z, float)
    q = np.stack([z, 0 * z + 0.5, 0 * z], -1).reshape(-1, 3).astype(np.float32)
    return 0.0022 * (fbm(q, 60.0, 3, 21).reshape(z.shape) - 0.5) - 0.0034 * smooth(0.0935, 0.1, abs(z)) ** 1.5


def endline(s, tail: bool) -> np.ndarray:
    s = np.asarray(s, float)
    q = np.stack([s, 0 * s + (0.9 if tail else 0.2), 0 * s], -1).reshape(-1, 3).astype(np.float32)
    return 0.0020 * (fbm(q, 55.0, 3, 22).reshape(s.shape) - 0.5)


def leaf_place(q, s, z, side: int = 1) -> np.ndarray:
    """A point of the half's leaf `q` (0 on the board, 1 on top), `s` from its fold. x, y, z in the open book."""
    q, s, z = np.broadcast_arrays(*(np.asarray(a, float) for a in (q, s, z)))
    a, b = under(s), top(s)
    p = a + (b - a) * q[..., None]
    t = slope(s) * q + OPEN * (1 - q)
    up = np.stack([-np.sin(t), np.cos(t)], -1)
    p = p + up * (cockle(s, z) * side * q ** 1.5)[..., None]
    return np.stack([p[..., 0] * side, p[..., 1], z], -1)


def leaf_shut(q, s, z, side: int = 1) -> np.ndarray:
    """The same point in the closed book: a pressed block, rounded at the back."""
    q, s, z = np.broadcast_arrays(*(np.asarray(a, float) for a in (q, s, z)))
    p = np.stack([HX + 0.0032 - 0.0026 * q ** 2 + s, q * T, z], -1)
    p = turned(p, SHUT)
    p[..., 0] *= side
    return p


def leaf_hold(q, s) -> np.ndarray:
    """How much of a leaf stays with the spine when the halves turn (the rest goes with its board)."""
    q, s = np.broadcast_arrays(np.asarray(q, float), np.asarray(s, float))
    return q * (1 - smooth(0.003, 0.034, s))


# ----------------------------------------------------------------------------------------------- pieces

class Piece:
    """A grid of quads: places in the open book, weights by bone, and (where it differs from what the bones do) places in the closed one.
    `face`: which way its faces look, a direction or a function of their middles; left out, away from the middle of each row (a rod) or column (`lip`)."""

    def __init__(self, p, kind: str, weight: dict, shut=None, whole: bool = False, face=None) -> None:
        self.p, self.kind, self.whole = np.asarray(p, float), kind, whole
        n = self.p.shape[:2]
        self.w = {b: np.broadcast_to(np.asarray(v, float), n).copy() for b, v in weight.items()}
        self.shut = None if shut is None else np.asarray(shut, float)
        mid = (self.p[1:, 1:] + self.p[:-1, :-1]) / 2
        if face is None:
            to = mid - (self.p.mean(0)[None, 1:] + self.p.mean(0)[None, :-1]) / 2 if kind == "lip" else mid - self.p.mean(1)[1:, None]
        else:
            to = face(mid) if callable(face) else np.broadcast_to(np.asarray(face, float), mid.shape)
        self.turned = bool((np.cross(self.p[1:, 1:] - self.p[:-1, :-1], self.p[1:, :-1] - self.p[:-1, 1:]) * to).sum() < 0)
        if self.turned:
            self.p = self.p[:, ::-1]
            self.w = {b: v[:, ::-1] for b, v in self.w.items()}
            self.shut = None if self.shut is None else self.shut[:, ::-1]


def board(side: int) -> list:
    """Pasteboard under leather: a frame of strips round the edge (the inside is hidden by the leaves) and the outer face."""
    bone = "board_r" if side > 0 else "board_l"
    r, u0, u1, h = 0.0055, 0.0012, 0.0012 + BW, BH / 2
    out = []
    rng = np.random.default_rng(31 + side)
    dent = rng.uniform(-1, 1, 8)

    def ring(inset: float) -> np.ndarray:
        """The board's outline, `inset` further in, from the hinge at the tail round to the hinge at the head."""
        q, m = max(r - inset, 0.0), max(r, inset)
        a = np.linspace(0, np.pi / 2, 6)
        tail = np.stack([np.linspace(u0, u1 - m, 13), np.full(13, h - inset)], 1)
        c1 = np.stack([u1 - m + q * np.sin(a), h - m + q * np.cos(a)], 1)
        fore = np.stack([np.full(17, u1 - inset), np.linspace(h - m, -h + m, 17)], 1)
        c2 = np.stack([u1 - m + q * np.cos(a), -h + m - q * np.sin(a)], 1)
        head = tail[::-1] * (1, -1)
        return [np.concatenate([tail, c1[1:3]]), np.concatenate([c1[2:], fore[1:9]]), np.concatenate([fore[8:], c2[1:4]]), np.concatenate([c2[3:], head[1:]])]

    def lift(u, z) -> np.ndarray:
        """Boards warp towards the leaves; their corners have been dropped on."""
        q = np.stack([u, z, 0 * u + side], -1).reshape(-1, 3).astype(np.float32)
        soft = (fbm(q, 30.0, 2, 33).reshape(np.shape(u)) - 0.5) * 0.0008
        corner = smooth(0.020, 0.0, np.hypot(u - u1, abs(z) - h))
        return soft + 0.0016 * ((u - 0.07) / 0.08) ** 2 + corner * (0.0016 * dent[0] * (z > 0) + 0.0016 * dent[1] * (z < 0))

    def away(mid: np.ndarray) -> np.ndarray:
        q = mid * (side, 1, 1)
        q = turned(q, -OPEN)
        core = np.stack([np.clip(q[..., 0], HX + 0.004, HX + BW - 0.004), 0 * q[..., 0] - BT / 2, np.clip(q[..., 2], -h + 0.004, h - 0.004)], -1)
        return turned(q - core, OPEN, at=(0, 0)) * (side, 1, 1)
    prof = [(0.0170, 0.0), (0.0060, 0.0), (0.0018, -0.0001), (0.0005, -0.0006), (0.0, -0.0016), (0.0002, -0.0028), (0.0010, -0.0034), (0.0030, -BT), (0.0100, -BT - 0.0002)]
    rings = [ring(i) for i, _ in prof]
    for part in range(4):
        rows = []
        for (_, v), at in zip(prof, rings):
            u, z = at[part].T
            q = np.stack([z, u, 0 * u + 3 * side], -1).astype(np.float32)
            gnaw = 0.0007 * (fbm(q, 90.0, 2, 34) - 0.5) + 0.0016 * smooth(0.012, 0.0, np.hypot(u - u1, abs(z) - h)) * (fbm(q, 200.0, 2, 35) - 0.35)
            rows.append(np.stack([HX + u - gnaw * (u > u1 - 0.004), v + lift(u, z), z], 1))
        p = turned(np.stack(rows), OPEN)
        p[..., 0] *= side
        out.append(Piece(p, "board", {bone: 1.0}, face=away))
    u, z = np.meshgrid(np.linspace(u0, u1 - 0.0100, 11), np.linspace(-h + 0.0100, h - 0.0100, 15))
    p = turned(np.stack([HX + u, -BT - 0.0002 + lift(u, z), z], -1), OPEN)
    p[..., 0] *= side
    out.append(Piece(p, "board", {bone: 1.0}, face=away))
    return out


def spine() -> list:
    """The leather over the back, from board to board; it is glued to the bands and stands off a little when the book is open."""
    h = BH / 2
    z = [-h, -h + 0.0006, -h + 0.002, -h + 0.008]
    for b in BANDS:
        z += [b + k for k in (-0.0095, -0.0058, -0.0036, -0.0014, 0.0014, 0.0036, 0.0058, 0.0095)]
    z = np.unique(np.round(np.r_[z, 0.0, [-q for q in z[:4]]], 5))
    a = np.linspace(0, np.pi, 15)
    half = (0.0125, 0.0085, 0.0050, 0.0024)                      # how far it is drawn over the boards, where it is pared down to nothing
    rows, wl, wr = [], [], []
    for k in range(len(z)):
        band = sum(np.exp(-((z[k] - b) / 0.0033) ** 4) for b in BANDS)
        end = 0.0009 * smooth(0.0022, 0.0, h - abs(z[k]))
        lap = np.array([[HX + u, -BT - v + end] for u, v in zip(half, (-0.0012, -0.0001, 0.0004, -0.0010))])
        lap = turned(lap, OPEN)
        deep = 0.0082 + 0.0021 * band - end - 0.0004 * np.sin(31 * z[k] + 1)
        arc = np.stack([(HX + 0.0016) * np.cos(a), -0.0026 - deep * np.sin(a) ** 0.85], 1)
        rows.append(np.concatenate([lap, arc, (lap * (-1, 1))[::-1]]))
        gone = np.r_[1, 1, 1, 0.8, 0.5, np.zeros(13), 0, 0, 0, 0, 0]
        wr.append(gone)
        wl.append(gone[::-1])
    p = np.stack(rows)
    z3 = np.broadcast_to(z[:, None], p.shape[:2])
    p = np.concatenate([p, z3[..., None]], -1)
    wr, wl = np.stack(wr), np.stack(wl)
    out = [Piece(p, "spine", {"board_r": wr, "board_l": wl, "book": 1 - wr - wl}, face=lambda m: m * (1, 1, 0) - (0, 0.002, 0))]
    # what shows between the two halves at head and tail: the folded gatherings, and a band sewn over a cord
    for s in (-1, 1):
        b = np.linspace(-1, 1, 13)
        lo = np.stack([(HX + 0.0010) * b, -0.0024 - 0.0076 * np.sqrt(np.clip(1 - b ** 2, 0, 1)), 0 * b + s * (H / 2 + 0.0010)], 1)
        hi = np.stack([(HX + 0.0030) * b, 0 * b + SEAT + 0.0004 - 0.001 * abs(b), 0 * b + s * (H / 2 - 0.0006)], 1)
        mid = (lo + hi) / 2 + (0, 0, 0.0012 * s)
        q = np.stack([lo, mid, hi])
        out.append(Piece(q, "folds", {"book": 1.0}, face=(0, 0.2, s)))
        c = np.linspace(0, TAU, 8)
        way = np.stack([(HX + 0.0006) * b, -0.0016 - 0.0046 * np.sqrt(np.clip(1 - b ** 2, 0, 1)), 0 * b + s * (H / 2 + 0.0022)], 1)
        ring = np.stack([way + (0, 0.0019 * np.cos(k), 0.0019 * np.sin(k)) for k in c], 1)
        out.append(Piece(ring, "thread", {"book": 1.0}, whole=True))
    return out


def edges(side: int) -> list:
    """The cut leaves seen from the fore-edge, the head and the tail, and a few that stand out of the block."""
    bone = "board_r" if side > 0 else "board_l"
    out = []
    q = np.linspace(0, 1, 9)
    rng = np.random.default_rng(50 + side)
    step = lambda k, seed: 0.0011 * np.sin(k * 23.0 + seed) * np.sin(k * 9.0 + 2 * seed)         # noqa: E731  (gatherings do not lie flush)

    def make(Q, S, Z, kind, face=None) -> None:
        hold = leaf_hold(Q, S)
        out.append(Piece(leaf_place(Q, S, Z, side), kind, {"book": hold, bone: 1 - hold}, leaf_shut(Q, S, Z, side), face=face))
    z = np.linspace(-1, 1, 19)
    Q, Z = np.meshgrid(q, z, indexing="ij")
    last = (Q > 0.99)
    Zz = Z * H / 2
    S = W + np.where(last, outline(Zz), step(Q, 1.3) + 0.6 * outline(Zz * 0.97 + 0.01 * Q)) - 0.0008 * (Q < 0.01)
    make(Q, S, Zz, "edge", (side, 0, 0))
    s = np.r_[0.0, 0.004, 0.009, 0.015, 0.022, 0.032, 0.046, 0.064, 0.084, 0.104, 0.122, 0.134]
    s = np.r_[s, W]
    for end in (-1, 1):
        Q, S = np.meshgrid(q, s, indexing="ij")
        S = np.where(S >= W, W + np.where(Q > 0.99, float(outline(np.array([end * H / 2]))[0]), step(Q, 1.3) + 0.6 * outline(np.full(Q.shape, end * H / 2 * 0.97) + 0.01 * Q)), S)
        Z = end * (H / 2 + np.where(Q > 0.99, endline(S, end > 0), step(Q, 2.1 + end) * 0.8 + 0.5 * endline(S + 0.02 * Q, end > 0)))
        make(Q, S, Z, "edge", (0, 0, end))
    # single leaves that slipped, seen as lips round the block
    for k, (at, far) in enumerate(((0.93, 0.0008), (0.80, 0.0019), (0.62, 0.0011), (0.36, 0.0017))):
        far *= rng.uniform(0.8, 1.2)
        skew = rng.uniform(-0.006, 0.006)
        zz = np.linspace(-1, 1, 15) * H / 2
        for pic in range(3):
            if pic == 0:
                S0, Z0 = W + far + skew * zz + 0.5 * outline(zz + 0.013 * k), zz * (1 + 0.002 * k)
                into = (-1.0, 0.0)
            else:
                end = 1 if pic == 1 else -1
                S0 = np.r_[0.034, 0.048, 0.066, 0.09, 0.115, 0.131, W + far]
                out_ = smooth(0.036, 0.072, S0)                               # towards the back it goes in among the others
                Z0 = end * (H / 2 + (far * 0.8 + 0.4 * endline(S0 + 0.01 * k, end > 0)) * out_ - 0.0012 * (1 - out_))
                into = (0.0, -float(end))
            rows = []
            for d, dq in ((0.0060, 0.006), (0.0, 0.010), (0.0, -0.010), (0.0060, -0.006)):
                rows.append((np.full(S0.shape, np.clip(at + dq, 0, 1)), S0 + into[0] * d, Z0 + into[1] * d))
            Q, S, Z = (np.stack(a) for a in zip(*rows))
            make(Q, S, Z, "lip")
    return out


def tie(side: int) -> list:
    """A thong through the board's fore-edge, and the stub of the one that tore off."""
    out = []
    bone = "board_r" if side > 0 else "board_l"
    s = np.linspace(0, 1, 16)
    long_ = 0.105 if side > 0 else 0.092
    root = turned(np.array([HX + BW - 0.011, -BT - 0.0004]), OPEN)
    way = np.stack([root[0] + 0.013 * smooth(0, 0.18, s) + 0.010 * s + 0.004 * np.sin(5 * s + side), root[1] - 0.0002 - 0.011 * smooth(0.05, 0.6, s) - 0.004 * np.sin(4 * s),
                    0.016 + long_ * np.clip(s - 0.12, 0, 1) ** 1.15], 1)
    d = np.gradient(way, axis=0)
    d /= np.linalg.norm(d, axis=1)[:, None]
    up = np.array([0.35, 0.94, 0.0]) + 0.5 * np.stack([np.sin(7 * s), 0 * s, np.cos(6 * s)], 1)
    up -= d * (up * d).sum(1)[:, None]
    up /= np.linalg.norm(up, axis=1)[:, None]
    wide = np.cross(d, up)
    rows = []
    for i in range(len(s)):
        w, t = 0.0026 * (1 + 0.15 * np.sin(11 * s[i])) * (1 - 0.55 * smooth(0.9, 1, s[i])), 0.0008
        r = np.array([(-w, -t * 0.5), (0, -t), (w, -t * 0.5), (w, t * 0.5), (0, t), (-w, t * 0.5), (-w, -t * 0.5)])
        rows.append(way[i] + r[:, :1] * wide[i] + r[:, 1:] * up[i])
    rows.append(np.tile(rows[-1].mean(0), (7, 1)))
    p = np.stack(rows)
    k = np.r_[s, 1.0]
    b1, b2 = smooth(0.30, 0.44, k), smooth(0.58, 0.74, k)
    w = {bone: 1 - smooth(0.10, 0.20, k), f"tie_{'r' if side > 0 else 'l'}0": smooth(0.10, 0.20, k) * (1 - b1), f"tie_{'r' if side > 0 else 'l'}1": b1 * (1 - b2), f"tie_{'r' if side > 0 else 'l'}2": b2}
    p[..., 0] *= side
    out.append(Piece(p, "tie", {b: v[:, None] for b, v in w.items()}, whole=True))
    joints = [way[2], way[6], way[10]]
    for j in joints:
        j[0] *= side
    u = np.linspace(0, 1, 5)
    way = np.stack([root[0] + 0.0125 * u, root[1] - 0.0002 + 0.002 * u ** 2, -0.052 - 0.003 * u], 1)
    rows = [way[i] + np.stack([0 * r[:, 0], r[:, 1], r[:, 0] * (1 - 0.3 * u[i])], 1) for i, r in enumerate([np.array([(-0.0026, -0.0004), (0, -0.0008), (0.0026, -0.0004), (0.0026, 0.0004), (0, 0.0008), (-0.0026, 0.0004), (-0.0026, -0.0004)])] * 5)]
    p = np.stack(rows)
    p[..., 0] *= side
    out.append(Piece(p, "tie", {bone: 1.0}, whole=True))
    return out, joints


# ----------------------------------------------------------------------------------------------- what is written on

COLS = np.array([0.0, 0.0028, 0.0055, 0.0082, 0.0110, 0.0140, 0.0170, 0.0205, 0.0240, 0.0285, 0.0330, 0.0395, 0.0460, 0.0555, 0.0650, 0.0765, 0.0880, 0.1005, 0.1130, 0.1230, 0.1320, W])
ROWS = np.r_[-1.0, -0.97, -0.90, -0.76, -0.60, -0.44, -0.28, -0.10, 0.10, 0.28, 0.44, 0.60, 0.76, 0.90, 0.97, 1.0] * H / 2


def page_grid() -> tuple:
    """(s, z) of a page's points, its edges frayed."""
    S, Z = np.meshgrid(COLS, ROWS)
    S, Z = S.copy(), Z.copy()
    S[:, -1] = W + outline(ROWS)
    Z[0] = -(H / 2 + endline(COLS, False))
    Z[-1] = H / 2 + endline(COLS, True)
    return S, Z


def page_uv(S, Z, left: bool) -> np.ndarray:
    """0..1 over the nominal page, as it is read: u from left to right, v from the head down."""
    u = S / W
    return np.stack([1 - u if left else u, Z / H + 0.5], -1)


def leaf_weights(S, Z) -> dict:
    """The loose leaf hangs on two chains of joints, one along its head, one along its tail."""
    n = len(LEAF_AT)
    row = np.clip(Z / H + 0.5, 0, 1)
    along = np.zeros(S.shape + (n,))
    for k in range(n):
        a = smooth(LEAF_AT[k] - 0.0024 - 0.02 * LEAF_AT[k], LEAF_AT[k] + 0.0024 + 0.02 * LEAF_AT[k], S) if k else np.ones(S.shape)
        b = smooth(LEAF_AT[k + 1] - 0.0024 - 0.02 * LEAF_AT[k + 1], LEAF_AT[k + 1] + 0.0024 + 0.02 * LEAF_AT[k + 1], S) if k + 1 < n else np.zeros(S.shape)
        along[..., k] = a * (1 - b)
    along /= along.sum(-1, keepdims=True)
    out = {}
    for k in range(n):
        out[f"leaf_h{k}"], out[f"leaf_t{k}"] = along[..., k] * (1 - row), along[..., k] * row
    return out


def pages() -> dict:
    """The five surfaces that carry writing: slot -> (Piece, uv)."""
    S, Z = page_grid()
    out = {}
    for name, side in (("page_right", 1), ("page_left", -1)):
        hold = leaf_hold(1.0, S)
        bone = "board_r" if side > 0 else "board_l"
        p = leaf_place(1.0, S, Z, side)
        out[name] = (Piece(p, name, {"book": hold, bone: 1 - hold}, leaf_shut(1.0, S, Z, side), face=(0, 1, 0)), page_uv(S, Z, side < 0))
    lift = leaf_place(1.0, S, Z, 1)
    a = slope(S)
    lift[..., 0] -= np.sin(a) * 0.0006
    lift[..., 1] += np.cos(a) * 0.0006
    w = leaf_weights(S, Z)
    out["leaf_front"] = (Piece(lift, "leaf_front", w, face=(0, 1, 0)), page_uv(S, Z, False))
    out["leaf_back"] = (Piece(lift, "leaf_back", w, face=(0, -1, 0)), page_uv(S, Z, True))
    return {k: (q, uv[:, ::-1] if q.turned else uv) for k, (q, uv) in out.items()}


def joints() -> dict:
    """Where every bone turns, in the open book. All turn about the z axis but the ties'."""
    out = {"book": np.zeros(3), "board_l": np.array([-HX, 0, 0]), "board_r": np.array([HX, 0, 0])}
    p = top(LEAF_AT)
    for r, z in zip("ht", LEAF_ROWS):
        for k in range(len(LEAF_AT)):
            out[f"leaf_{r}{k}"] = np.array([p[k, 0], p[k, 1], z])
    for s, side in (("l", -1), ("r", 1)):
        for k, j in enumerate(tie(side)[1]):
            out[f"tie_{s}{k}"] = np.asarray(j)
    return out


def parent(bone: str) -> str:
    if bone == "book":
        return ""
    if bone[:4] == "leaf":
        return "book" if bone[-1] == "0" else bone[:-1] + str(int(bone[-1]) - 1)
    if bone[:3] == "tie":
        return "board_" + bone[4] if bone[-1] == "0" else bone[:-1] + str(int(bone[-1]) - 1)
    return "book"


def binding() -> list:
    out = spine()
    for side in (-1, 1):
        out += board(side) + edges(side) + tie(side)[0]
    return out


if __name__ == "__main__":
    print("ease", EASE_M, "page ends at", top(np.array([W])), "board ends at", turned(np.array([HX + BW, 0.0]), OPEN))
    n = sum(2 * (q.p.shape[0] - 1) * (q.p.shape[1] - 1) for q in binding() + [p for p, _ in pages().values()])
    print("triangles", n)
