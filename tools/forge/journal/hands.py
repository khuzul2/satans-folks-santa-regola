"""Fits the hands to the journal by least squares over where a hand is, how far each finger is bent and spread and how the thumb lies. The book is its field of
distances (solid.py): palms and fingers lie under the boards, thumbs on the margins, no skin in the book, wrists inside FpWrist's range."""
import sys
from pathlib import Path

import numpy as np
from scipy.optimize import least_squares

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import rig  # noqa: E402

BOOK_SCALE = 1.10                      # the hands are drawn 1.25 times life in the game: the book grows with them, a little less
AT = np.array([0.0, -0.002, -0.395])     # the middle of the open book before the eye while it is read (camera space, metres)
LEAN, ROLL = np.radians(29.0), np.radians(-1.2)
POLES = {"l": np.array([-0.42, -0.90, 0.15]), "r": np.array([0.42, -0.90, 0.15])}               # camera space, where the elbows point
BEND0 = np.radians([[-5, -5], [-5, -5], [-5, -5], [-5, -5]])                                      # from the resting hand, whose fingers are a little bent
SPREAD0 = np.radians([-7, -1, 4, 10])
TIP = 0.55                               # the last joint of a finger follows the middle one
N = 23


def book_turn(lean: float = LEAN, roll: float = ROLL, yaw: float = 0.0, own: float = 0.0) -> np.ndarray:
    """The book's axes in camera space (columns): its page faces the eye, the head leaning away by `lean` from upright; `own`: turned about its spine."""
    c, s = np.cos(lean), np.sin(lean)
    return rig.rot([0, 1, 0], yaw) @ rig.rot([0, 0, 1], roll) @ np.stack([[1.0, 0, 0], [0, s, c], [0, -c, s]], 1) @ rig.rot([0, 0, 1], own)


class Place:
    """Where the book is in camera space; takes points from the skeleton's space to the book's and back."""

    def __init__(self, at=AT, turn=None, scale: float = BOOK_SCALE) -> None:
        self.at, self.turn, self.scale = np.asarray(at, float), book_turn() if turn is None else turn, scale

    def of_skeleton(self, arms: rig.Arms, p: np.ndarray) -> np.ndarray:
        return (arms.camera(p) - self.at) @ self.turn / self.scale

    def to_skeleton(self, arms: rig.Arms, p: np.ndarray) -> np.ndarray:
        return arms.skeleton(self.camera(p))

    def camera(self, p: np.ndarray) -> np.ndarray:
        return self.at + np.asarray(p) @ self.turn.T * self.scale

    def axes(self) -> np.ndarray:
        """The book's axes in the skeleton's space (columns)."""
        return rig.TURN @ self.turn

    # A hand is kept as (R, o) in the frame of the book: how the resting hand is turned and where its wrist is.
    def to_book(self, arms: rig.Arms, R, o) -> tuple:
        return self.axes().T @ R, self.of_skeleton(arms, o)

    def from_book(self, arms: rig.Arms, R, o) -> tuple:
        return self.axes() @ R, self.to_skeleton(arms, o)


def hand_turn(h: rig.Hand, fwd, palm) -> np.ndarray:
    """The turn that points the resting hand's fingers along `fwd` and its palm along `palm`."""
    f = rig.unit(fwd)
    p = np.asarray(palm, float)
    p = rig.unit(p - f * (p @ f))
    return np.stack([f, p, np.cross(f, p)], 1) @ np.stack([h.fwd, h.palm, np.cross(h.fwd, h.palm)], 1).T


class Fit:
    """`spec`: fwd, palm, wrist (where the hand starts, in the book's frame) or `like` (another fit's result); thumb_at (x, z of its pad, or x, y, z), thumb_dir;
    touch (how much each finger wants the book); wall (axis, sign, limit: a plane it does not cross); keep (how much it stays where it started); face (a closed book: where the board is)."""

    def __init__(self, arms: rig.Arms, s: str, solid, place: Place, spec: dict) -> None:
        self.arms, self.h, self.solid, self.place, self.spec, self.s = arms, arms.hands[s], solid, place, spec, s
        h = self.h
        rng = np.random.default_rng(5)
        self.near = np.sort(np.concatenate([rng.permutation(np.nonzero(h.main == b)[0])[:140 if b != "hand" else 300] for b in h.w if b[:3] not in ("upp", "low", "cla", "spi")]))
        self.fore = np.sort(rng.permutation(np.nonzero(h.main == "lowerarm")[0])[:250])
        self.pad, self.tips = pad(h, "thumb"), {c: pad(h, c) for c in rig.FINGERS}

        def way(c: str, k: int) -> np.ndarray:
            return rig.unit(h.rest[f"{c}_04_leaf" if k == 3 else f"{c}_0{k + 1}"] - h.rest[f"{c}_0{k}"])
        self.curl = np.array([[np.arctan2(way(c, 1) @ h.palm, way(c, 1) @ h.fwd) + np.radians(12), np.arccos(np.clip(way(c, 1) @ way(c, 2), -1, 1))] for c in rig.FINGERS]).ravel()
        if "like" in spec:
            R, o = spec["like"]["hand"]
            self.x0 = np.r_[np.zeros(6), spec["like"]["x"][6:]]
        else:
            R, o = hand_turn(h, spec["fwd"], spec["palm"]), np.asarray(spec["wrist"], float)
            self.x0 = np.r_[np.zeros(6), BEND0.ravel(), SPREAD0, np.zeros(3), 0.2, 0.3]
        self.R0, self.o0 = place.from_book(arms, R, o)
        self.x1 = self.x0
        self.hard = 2.0
        self.limits(62)

    def limits(self, thumb: float) -> None:
        """What a hand can do: `thumb` degrees about each axis of its saddle joint."""
        lo = np.r_[np.full(3, -1.6), np.full(3, -0.2), -self.curl - 0.02, np.radians([-14] * 4), np.radians([-thumb] * 3), np.radians([-12, -8])]
        hi = np.r_[np.full(3, 1.6), np.full(3, 0.2), np.radians([70, 85] * 4), np.radians([16, 16, 16, 28]), np.radians([thumb] * 3), np.radians([55, 62])]
        self.span = lo, hi

    def unpack(self, x: np.ndarray) -> tuple:
        D = []
        for i, c in enumerate(rig.FINGERS):
            a, b = x[6 + 2 * i], x[7 + 2 * i]
            D += self.h.finger(c, (a, b, TIP * b), x[14 + i])
        return rig.rot_vec(x[:3]) @ self.R0, self.o0 + x[3:6], D + self.h.thumb(x[18:21], x[21:23])

    def points(self, R, o, D, which) -> np.ndarray:
        """Points of the hand in the book's frame."""
        return self.place.of_skeleton(self.arms, (self.h.fist(D, which) - self.h.rest["hand"]) @ R.T + o)

    def clear(self, p: np.ndarray, lead: np.ndarray) -> np.ndarray:
        """The distance to the book, but told from the right side: what belongs under it counts from the boards down, the thumb's end from the page up."""
        S, lead = self.solid, lead.astype(str)
        d = S(p)
        fingers = [f"{c}_0{k}" for c in rig.FINGERS for k in (1, 2, 3)]
        if "face" in self.spec:                                                                          # a closed book: fingers belong outside this board
            return np.where((d < 0) & np.isin(lead, fingers), np.minimum(d, p[:, 0] - self.spec["face"]), d)
        x, z = p[:, 0], p[:, 2]
        over = (x > S.xs[1] + 0.004) & (x < S.xs[-2] - 0.004) & (z > S.zs[1]) & (z < S.zs[-2] - 0.004)
        thumb, under = np.isin(lead, ("thumb_02", "thumb_03")), np.isin(lead, fingers)
        below, above = np.nan_to_num(S.floor(x, z) - p[:, 1], nan=0.0), np.nan_to_num(p[:, 1] - S.top(x, z), nan=0.0)
        d = np.where(over & under & (below < 0), np.minimum(below, d), d)
        return np.where(over & thumb & (above < 0), np.maximum(above, -0.03), d)

    def residual(self, x: np.ndarray) -> np.ndarray:
        R, o, D = self.unpack(x)
        sp, h = self.spec, self.h
        p, lead = self.points(R, o, D, self.near), h.main[self.near]
        d = self.clear(p, lead) * 1000
        out = [np.minimum(d - 0.15, 0) * self.hard]
        for i, c in enumerate(rig.FINGERS):
            for k, w in ((3, 1.0), (2, 0.5), (1, 0.25)):
                out.append([w * sp["touch"][i] * np.clip(np.sort(d[lead == f"{c}_0{k}"])[:4].mean() - 0.2, -5, 25)])
        out.append([sp.get("palm_touch", 0.6) * np.clip(np.sort(d[np.isin(lead, ("hand", "palm"))])[:12].mean() - 0.3, -5, 25)])
        if "wall" in sp:                                                                                  # the hands keep apart: (axis, sign, limit)
            k, sign, at = sp["wall"]
            out.append(np.minimum((at - p[:, k]) * sign * 1000, 0) * 0.5)
        if "thumb_out" in sp:                                                                             # the thumb off the page: past its tail (z) or its fore-edge (x)
            k, at = sp["thumb_out"]
            out.append(np.minimum(p[np.isin(lead, ("thumb_02", "thumb_03"))][:, k] - at, 0) * 300)
        pads = self.points(R, o, D, self.pad)
        if sp.get("press", True):
            out.append(1.5 * (self.solid(pads) * 1000 - 0.15) / np.sqrt(len(pads)))
        mid = pads.mean(0)
        at = np.asarray(sp["thumb_at"])
        out.append(((mid if len(at) == 3 else mid[[0, 2]]) - at) * 1000 * sp.get("thumb_w", 0.35))
        axes = self.place.axes()
        out.append((axes.T @ R @ D[14] @ rig.unit(h.rest["thumb_04_leaf"] - h.rest["thumb_03"]) - rig.unit(sp["thumb_dir"])) * sp.get("dir_w", 3.0))
        for c, to in sp.get("finger_at", {}).items():
            out.append((self.points(R, o, D, self.tips[c]).mean(0) - np.asarray(to)) * 1000 * 0.35)
        got = h.solve(R, o, rig.TURN @ rig.unit(sp.get("pole", POLES[self.s])))
        lim = np.array(list(rig.LIMITS.values()), float)
        a = got["angles"]
        out.append((np.maximum(lim[:, 0] + 6 - a, 0) + np.maximum(a - lim[:, 1] + 6, 0)) * 0.6)
        out.append([got["gap"] * 5000 if got["gap"] > 0 else 0.0])
        q = (h.v[self.fore] - h.rest["lowerarm"]) @ got["lower"].T + got["elbow"]
        out.append(np.minimum(self.solid(self.place.of_skeleton(self.arms, q)) * 1000 - 3, 0) * 0.7)
        w = np.r_[np.full(3, 0.8), np.full(3, 4.0), np.tile([2.0, 1.6], 4), np.full(4, 6.0), np.full(3, 2.5), np.full(2, 1.5)] * sp.get("keep", 1.0)
        out.append((x - self.x0) * w * np.r_[np.full(3, 1.0), np.full(3, sp.get("still", 1.0)), np.ones(17)])
        out.append(np.maximum(-x[6:14] - self.curl, 0) * 40)                                          # no finger bent backwards
        out.append(np.maximum(np.abs(x[21:23] - 0.3) - 0.75, 0) * 40)
        out.append(np.maximum(np.diff(-x[14:18]), 0) * 40)                                             # the fingers keep their order
        return np.concatenate([np.ravel(v) for v in out])

    def solve(self, rounds: int = 60) -> dict:
        scale = np.r_[np.full(3, 0.1), np.full(3, 0.01), np.full(17, 0.15)]
        x = least_squares(self.residual, np.clip(self.x1, *self.span), bounds=self.span, max_nfev=rounds, x_scale=scale).x
        R, o, D = self.unpack(x)                                                                       # again, with every point that is near the book, and harder
        p = self.points(R, o, D, np.arange(len(self.h.v)))
        d = self.solid(p)
        d[np.isin(self.h.main, ("lowerarm", "upperarm", "clavicle"))] = 9
        self.near = np.unique(np.r_[self.near, np.argsort(d)[:900]])
        self.hard = 4.0
        got = least_squares(self.residual, x, bounds=self.span, max_nfev=rounds // 2, x_scale=scale)
        return self.report(got.x, got.cost)

    def report(self, x: np.ndarray, cost: float = 0.0) -> dict:
        R, o, D = self.unpack(x)
        pole = rig.TURN @ rig.unit(self.spec.get("pole", POLES[self.s]))
        v, got = self.h.skin(R, o, D, pole)
        d = self.solid(self.place.of_skeleton(self.arms, v)) * 1000
        lead = self.h.main
        return {"x": x, "hand": self.place.to_book(self.arms, R, o), "D": D, "v": v, "cost": cost, "angles": got["angles"], "gap": got["gap"], "deepest_mm": float(-d.min()),
                "touch_mm": {c: [round(float(np.sort(d[lead == f"{c}_0{k}"])[:4].mean()), 1) for k in (1, 2, 3)] for c in rig.CHAINS},
                "bend": np.degrees(x[6:14]).round(0).tolist(), "spread": np.degrees(x[14:18]).round(0).tolist(), "thumb": np.degrees(x[18:23]).round(0).tolist(),
                "pad": self.points(R, o, D, self.pad).mean(0).round(4).tolist()}


def pad(h: rig.Hand, c: str) -> np.ndarray:
    """The points of the pad of a fingertip."""
    leaf = h.rest[c + "_04_leaf"] - h.rest[c + "_03"]
    away = h.nail() if c == "thumb" else -h.palm
    i = np.nonzero(h.main == c + "_03")[0]
    along, out = (h.v[i] - h.rest[c + "_03"]) @ leaf / (leaf @ leaf), (h.v[i] - h.rest[c + "_03"]) @ away
    return i[(along > 0.35) & (along < 0.85) & (out < np.quantile(out, 0.25))]


def tell(name: str, r: dict) -> None:
    print(f"{name:10} cost {r['cost']:7.1f} deepest {r['deepest_mm']:.2f} mm gap {r['gap']:.3f} wrist {r['angles'].round(0)} bend {r['bend']} spread {r['spread']} thumb {r['thumb']} pad {r['pad']}\n{'':11}{r['touch_mm']}", flush=True)


ALL = (1, 1, 1, 0.7)
HOLD = {
    "l": {"fwd": (0.45, 0.0, -0.89), "palm": (0.0, 1.0, 0.0), "wrist": (-0.066, -0.060, 0.160), "thumb_at": (-0.074, 0.084), "thumb_dir": (-0.10, 0.10, -0.99), "touch": ALL, "wall": (0, 1, 0.030)},
    "r": {"fwd": (-0.72, 0.0, -0.69), "palm": (0.0, 1.0, 0.0), "wrist": (0.165, -0.055, 0.130), "thumb_at": (0.112, 0.070), "thumb_dir": (-0.35, 0.10, -0.93), "touch": ALL, "wall": (0, -1, 0.036)},
}


def fit_all(arms: rig.Arms) -> dict:
    """Every pose of the hands round the still book, name -> report."""
    import book
    import solid
    swing = book.SHUT - book.OPEN
    opened, closed = solid.of_state(0.0), solid.of_state(1.0)
    flat, lying = Place(), Place(AT + [-0.075, 0, 0], book_turn(own=-swing))                            # closed: it lies on its right board, the front board to the eye
    out = {}

    def one(name: str, s: str, S, place: Place, spec: dict) -> None:
        out[name] = Fit(arms, s, S, place, spec).solve() | {"side": s, "place": place, "shut": 1.0 if S is closed else 0.0}
        tell(name, out[name])
    one("hold_l", "l", opened, flat, HOLD["l"])
    one("hold_r", "r", opened, flat, HOLD["r"])
    aside = {"touch": ALL, "press": False, "still": 3.0, "dir_w": 1.0, "thumb_w": 0.2}
    one("aside_l", "l", opened, flat, aside | {"like": out["hold_l"], "thumb_at": (-0.098, 0.030, 0.128), "thumb_dir": (-0.6, 0.45, -0.6), "thumb_out": (2, 0.109), "wall": (0, 1, 0.030)})
    one("aside_r", "r", opened, flat, aside | {"like": out["hold_r"], "thumb_at": (0.180, 0.040, 0.075), "thumb_dir": (0.1, 0.6, -0.8), "thumb_out": (0, 0.163), "wall": (0, -1, 0.036)})
    one("carry_l", "l", closed, lying, {"fwd": (0.0, 0.62, -0.78), "palm": (-1.0, 0.0, 0.0), "wrist": (0.080, -0.030, 0.150), "thumb_at": (-0.004, -0.0135, 0.060),
                                       "thumb_dir": (0.0, 0.1, -1.0), "touch": ALL, "face": 0.0205, "wall": (1, 1, 0.066)})
    one("carry_r", "r", closed, lying, {"fwd": (0.0, -0.80, -0.60), "palm": (-1.0, 0.0, 0.0), "wrist": (0.080, 0.215, 0.105), "thumb_at": (-0.002, 0.152, 0.052),
                                       "thumb_dir": (-0.1, 0.0, -1.0), "touch": ALL, "face": 0.0205, "wall": (1, -1, 0.078)})
    return out


if __name__ == "__main__":
    import pickle
    import bpy  # noqa: F401
    got = fit_all(rig.Arms())
    Path("/tmp/journal/fits.pkl").write_bytes(pickle.dumps(got))
