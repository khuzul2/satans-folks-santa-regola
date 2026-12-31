"""The loose leaf in flight, and the hand that carries it. The leaf hangs on ten joints a row (book.LEAF_AT); `leaf_turns` says how far each has come from the right
half (0) to the left (1). A hand that has it by the corner bends it one way, the air bends it the other way when it is let go."""
import sys
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import book  # noqa: E402
import hands  # noqa: E402
import rig  # noqa: E402

LEAD, LAG = 0.55, 0.40                  # how far the held corner runs ahead of the fold, and the free edge behind it, as shares of the way
LATE = 0.075                             # the head of the leaf follows its tail by this share


TURN_S = 0.55
OVER = PchipInterpolator(*zip((0, 0.0), (0.06, 0.0), (0.145, 0.24), (0.185, 0.32), (0.222, 0.40), (0.255, 0.47), (0.315, 0.62), (0.375, 0.80), (0.425, 0.93), (0.475, 1.0), (TURN_S, 1.0)))
HELD = PchipInterpolator(*zip((0, 1.0), (0.255, 1.0), (0.365, 0.0), (TURN_S, 0.0)))                 # seconds -> how far the leaf is over, how much the hand has it
GRASP = range(8, 16)                    # the frames (60 a second) in which the hand has it


def way(p: float, held: float) -> np.ndarray:
    """How far each joint has turned (0..1) when the leaf as a whole is `p` of the way over; `held` 1: pulled by its edge, 0: falling."""
    s = book.LEAF_AT / book.LEAF_AT[-1]
    a = np.clip(p * (1 + LEAD) - LEAD * (1 - s), 0, 1)
    b = np.clip(p * (1 + LAG) - LAG * s, 0, 1)
    return held * a + (1 - held) * b


def leaf_turns(p: float, held: float, twist: float = 1.0) -> np.ndarray:
    """The angles of leaf_h0..9 and leaf_t0..9 against their parents (radians)."""
    out = []
    for late in (LATE * twist, 0.0):
        q = np.clip(p - late * 4 * p * (1 - p), 0, 1)
        turn = (np.pi - 2 * book.slope(book.LEAF_AT)) * way(q, held)
        out.append(np.diff(turn, prepend=0.0))
    return np.concatenate(out)


def names() -> list:
    return [f"leaf_{r}{k}" for r in "ht" for k in range(len(book.LEAF_AT))]


class Leaf:
    def __init__(self, path: str = "/tmp/journal/book.npz") -> None:
        self.d = np.load(path)
        self.f = self.d["leaf_front.f"].reshape(-1, 3).astype(int)
        self.uv = self.d["leaf_front.uv"]

    def at(self, turns: np.ndarray) -> tuple:
        """(points, normals of the front) of the leaf in the book's frame."""
        import solid
        v = solid.skinned(self.d, "leaf_front", solid.pose(dict(zip(names(), turns))))
        n = np.zeros_like(v)
        c = np.cross(v[self.f[:, 1]] - v[self.f[:, 0]], v[self.f[:, 2]] - v[self.f[:, 0]])
        for k in range(3):
            np.add.at(n, self.f[:, k], c)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        rest = self.d["leaf_front.v"]
        flip = np.sign((np.cross(rest[self.f[:, 1]] - rest[self.f[:, 0]], rest[self.f[:, 2]] - rest[self.f[:, 0]]).sum(0)) @ [0, 1, 0])
        return v, n * flip

    def spot(self, v: np.ndarray, n: np.ndarray, u: float, w: float) -> tuple:
        """The point (u, w) of the page (0..1), the front's normal there and the way along the leaf, away from the fold."""
        i = np.argsort((((self.uv - [u, w]) * [0.7, 1.0]) ** 2).sum(1))[:4]
        a, up = v[i].mean(0), rig.unit(n[i].mean(0))
        j = np.argsort((((self.uv - [u - 0.12, w]) * [0.7, 1.0]) ** 2).sum(1))[:4]
        out = a - v[j].mean(0)
        return a, up, rig.unit(out - up * (out @ up))


PINCH0 = np.r_[np.radians([[22, 26], [16, 22], [14, 18], [12, 16]]).ravel(), np.radians([-2, 0, 3, 8]), 0.0, 0.0, 0.0, 0.25, 0.35]


class Pinch(hands.Fit):
    """The right hand with the leaf between the pad of its thumb (on the front) and that of the forefinger (behind). `along`: which way its fingers point in the leaf,
    in degrees from the fold's way (0: towards the fold) over the head's (90) to the free edge's (180)."""

    def __init__(self, arms, solid, place, along: float, sheet: tuple, spot: tuple, like: dict | None = None) -> None:
        at, n = spot[:2]
        head = rig.unit(np.array([0, 0, -1.0]) - n * -n[2])
        a = np.radians(along)
        out = spot[2]                                                                                # along the leaf, away from its fold
        fwd = -out * np.cos(a) + head * np.sin(a)
        h = arms.hands["r"]
        spec = {"fwd": fwd, "palm": n, "wrist": (0, 0, 0), "touch": hands.ALL, "thumb_at": (0, 0), "thumb_dir": (0, 0, -1), "fwd_at": fwd}
        super().__init__(arms, "r", solid, place, spec)
        self.x0 = np.r_[np.zeros(6), PINCH0 if like is None else like["x"][6:]]
        self.x1 = self.x0
        self.sheet, self.spot = sheet, spot
        R, _, D = self.unpack(self.x0)
        mid = 0.5 * (h.fist(D, self.pad).mean(0) + h.fist(D, self.tips["index"]).mean(0))              # the wrist goes where the pinch meets the leaf
        self.o0 = place.to_skeleton(arms, at) - R @ (mid - h.rest["hand"])
        self.tree = cKDTree(sheet[0])
        self.limits(38)
        fingers = np.nonzero(np.isin(h.main, [f"{c}_0{k}" for c in rig.CHAINS for k in (1, 2, 3)]))[0]
        self.near = np.unique(np.r_[self.near, fingers[::3]])

    def side(self, p: np.ndarray) -> np.ndarray:
        """How far in front of the leaf a point is; nan beside it."""
        d, i = self.tree.query(p)
        h = ((p - self.sheet[0][i]) * self.sheet[1][i]).sum(1)
        beside = np.sqrt(np.maximum(d * d - h * h, 0))
        return np.where(beside < 0.006, h, np.nan)

    def residual(self, x: np.ndarray) -> np.ndarray:
        R, o, D = self.unpack(x)
        h, sp = self.h, self.spec
        lead = h.main[self.near]
        p = self.points(R, o, D, self.near)
        out = [np.minimum(self.solid(p) * 1000 - 0.6, 0) * self.hard]
        front = np.char.startswith(lead.astype(str), "thumb")
        a = self.side(p) * 1000
        out.append(np.where(front, np.minimum(np.nan_to_num(a, nan=99.0) - 0.3, 0), np.where(np.isin(lead, ("hand", "palm")), 0, np.minimum(np.nan_to_num(-a, nan=99.0) - 0.4, 0))) * self.hard)
        at, n = self.spot[:2]
        for c, sign, w in (("thumb", 1, 1.0), ("index", -1, 1.0)):
            q = self.points(R, o, D, self.pad if c == "thumb" else self.tips[c])
            out.append((q.mean(0) - at - n * sign * 0.0006) * 1000 * 0.7 * w)
        out.append((self.place.axes().T @ R @ h.fwd - rig.unit(sp["fwd_at"])) * sp.get("aim", 4.0))
        got = h.solve(R, o, rig.TURN @ rig.unit(sp.get("pole", hands.POLES["r"])))
        lim = np.array(list(rig.LIMITS.values()), float)
        g = got["angles"]
        out.append((np.maximum(lim[:, 0] + 6 - g, 0) + np.maximum(g - lim[:, 1] + 6, 0)) * 0.6)
        out.append([got["gap"] * 5000 if got["gap"] > 0 else 0.0])
        q = (h.v[self.fore] - h.rest["lowerarm"]) @ got["lower"].T + got["elbow"]
        out.append(np.minimum(self.solid(self.place.of_skeleton(self.arms, q)) * 1000 - 5, 0) * 0.7)
        w = np.r_[np.full(3, 0.5), np.full(3, 1.0), np.tile([2.0, 1.6], 4), np.full(4, 6.0), np.full(3, 2.5), np.full(2, 1.5)]
        out.append((x - self.x0) * w)
        out.append(np.maximum(-x[6:14] - self.curl, 0) * 40)
        out.append(np.maximum(np.abs(x[21:23] - 0.3) - 0.75, 0) * 40)
        out.append(np.maximum(np.diff(-x[14:18]), 0) * 40)
        return np.concatenate([np.ravel(v) for v in out])
