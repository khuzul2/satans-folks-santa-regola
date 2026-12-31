"""What the hands and the journal do: taking it out and opening it, turning a leaf, putting it away, dropping it when the player is hit. Every move is laid down at
FPS as the book's place before the eye, how far it is shut, the leaf's joints, and for each hand its place on the book and its fifteen finger joints; the game plays the
rows back (scenes/props/held/held_book.gd). Keys come from the fits of hands.py and leaf.py, so the hands stay on the book; `check` measures the skin against it."""
import json
import pickle
import sys
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter1d
from scipy.spatial.transform import Rotation

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import book  # noqa: E402
import hands  # noqa: E402
import leaf  # noqa: E402
import rig  # noqa: E402

FPS = 60
SWING = book.SHUT - book.OPEN
OUT = HERE.parents[2] / "assets/forged/fp_arms/fp_arms_journal.json"
FITS = Path("/tmp/journal/fits.pkl")
HINGE = np.array([book.HX, 0.0, 0.0])


def about(p, a: float, at=(0.0, 0.0, 0.0)) -> np.ndarray:
    return (np.asarray(p) - at) @ rig.rot([0, 0, 1], a).T + at


def swung(hand: tuple, a: float, at=(0.0, 0.0, 0.0)) -> tuple:
    """A hand (R, o) in the book's frame turned by `a` about the spine's way."""
    return rig.rot([0, 0, 1], a) @ hand[0], about(hand[1], a, at)


class Track:
    """Keys (time, (R, o), the fifteen joints) -> any time between them, smooth and without overshoot: a hand that is told to stay stays."""

    def __init__(self, keys: list) -> None:
        self.t = np.array([k[0] for k in keys], float)
        self.o = PchipInterpolator(self.t, np.array([k[1][1] for k in keys]))
        self.base = keys[len(keys) // 2][1][0]
        self.r = PchipInterpolator(self.t, Rotation.from_matrix(np.array([k[1][0] @ self.base.T for k in keys])).as_rotvec())
        self.D = [[rig.quat(m) for m in k[2]] for k in keys]

    def __call__(self, t: float) -> tuple:
        t = float(np.clip(t, self.t[0], self.t[-1]))
        i = min(int(np.searchsorted(self.t, t, "right")) - 1, len(self.t) - 2)
        k = (t - self.t[i]) / (self.t[i + 1] - self.t[i])
        k = 0.5 * k + 0.5 * k * k * (3 - 2 * k)
        return (rig.rot_vec(self.r(t)) @ self.base, self.o(t)), [rig.slerp(a, b, k) for a, b in zip(self.D[i], self.D[i + 1])]


def curve(*keys):
    """(time, value or row) ... -> a function of time that does not overshoot."""
    f = PchipInterpolator([k[0] for k in keys], [k[1] for k in keys])
    return lambda t: f(np.clip(t, keys[0][0], keys[-1][0]))


def shifted(hand: tuple, by) -> tuple:
    return hand[0], hand[1] + np.asarray(by, float)


def mixed(a: list, b: list, k: float) -> list:
    return [rig.matrix(rig.slerp(rig.quat(p), rig.quat(q), k)) for p, q in zip(a, b)]


# ----------------------------------------------------------------------------------------------- fits

def fits(arms: rig.Arms) -> dict:
    """hands.fit_all and the pinch in every frame in which the hand has the leaf; kept in FITS."""
    code = max(p.stat().st_mtime for p in (HERE / "hands.py", HERE / "leaf.py", HERE / "book.py", HERE / "solid.py", HERE / "rig.py"))
    if FITS.exists() and FITS.stat().st_mtime > code:
        return pickle.loads(FITS.read_bytes())
    import solid
    out = hands.fit_all(arms)
    S, sheet, place = solid.of_state(0.0), leaf.Leaf(), hands.Place()
    mid = 11                                                                                          # the easiest frame first, then each from its neighbour
    for i in [mid] + [k for k in leaf.GRASP if k > mid] + [k for k in reversed(leaf.GRASP) if k < mid]:
        p = float(leaf.OVER(i / FPS))
        v, n = sheet.at(leaf.leaf_turns(p, 1.0))
        like = None if i == mid else out[f"pinch_{i - 1 if i > mid else i + 1}"]
        out[f"pinch_{i}"] = leaf.Pinch(arms, S, place, float(np.interp(p, (0.2, 0.32, 0.47), (62, 75, 88))), (v, n), sheet.spot(v, n, 0.955, 0.88), like).solve() | {"side": "r", "place": place, "shut": 0.0}
        hands.tell(f"pinch_{i}", out[f"pinch_{i}"])
    FITS.write_bytes(pickle.dumps(out))
    return out


# ----------------------------------------------------------------------------------------------- the moves

class Move:
    """`at`, `lean`, `roll`, `yaw`: the book before the eye; `q`: 0 shut, 1 open; `leaf`: (p, held) or None; `left` in the frame that keeps the book's last turn,
    `right` in the frame of the right board: so a hand stays on what it holds."""

    def __init__(self, length: float, at, lean, roll, yaw, q, left: Track, right: Track, leaf_way=None, board_left: bool = False) -> None:
        self.n = int(round(length * FPS)) + 1
        self.length, self.at, self.lean, self.roll, self.yaw, self.q = length, at, lean, roll, yaw, q
        self.left, self.right, self.leaf_way, self.board_left = left, right, leaf_way, board_left
        self.give = None                                                                           # settle(): how far each hand gives way to the book, a row a frame

    def frame(self, t: float) -> dict:
        q = float(self.q(t))
        shut = SWING * (1 - q)
        place = hands.Place(self.at(t), hands.book_turn(np.radians(float(self.lean(t))), np.radians(float(self.roll(t))), np.radians(float(self.yaw(t))), -shut))
        lh, ld = self.left(t)
        rh, rd = self.right(t)
        out = {"place": place, "shut": 1 - q, "l": (swung(lh, shut) if not self.board_left else swung(lh, -shut, -HINGE), ld), "r": (swung(rh, shut, HINGE), rd)}
        if self.leaf_way is not None:
            p, held = self.leaf_way(t)
            out["leaf"] = leaf.leaf_turns(float(p), float(held))
            out["leaf_p"] = float(p)
        return out

    def rows(self) -> list:
        out = [self.frame(i / (self.n - 1) * self.length) for i in range(self.n)]
        for i, row in enumerate(out if self.give is not None else ()):
            for s in "lr":
                row[s] = shifted(row[s][0], self.give[s][i]), row[s][1]
        return out


def in_last(f: dict, name: str) -> tuple:
    """A fit's hand in the frame that keeps the turn of the open book (left) or of the right board (right)."""
    r = f[name]
    if r["shut"] == 0.0:
        return r["hand"]
    return swung(r["hand"], -SWING) if name.endswith("_l") else swung(r["hand"], -SWING, HINGE)


def moves(f: dict) -> dict:
    H = {n: in_last(f, n) for n in f}
    D = {n: f[n]["D"] for n in f}
    A = hands.AT
    still = {"lean": np.degrees(hands.LEAN), "roll": np.degrees(hands.ROLL)}
    key = lambda t, n, by=(0, 0, 0), joints=None: (t, shifted(H[n], by), joints or D[n])  # noqa: E731
    out = {}
    out["open"] = Move(
        0.9, curve((0, A + [-0.150, -0.430, 0.105]), (0.22, A + [-0.105, -0.115, 0.040]), (0.40, A + [-0.080, -0.006, 0.006]), (0.56, A + [-0.052, 0.004, 0.0]), (0.74, A + [-0.004, -0.004, 0]), (0.9, A)),
        curve((0, 60.0), (0.22, 41.0), (0.42, 27.0), (0.74, 30.5), (0.9, still["lean"])), curve((0, 24.0), (0.30, 7.0), (0.60, -3.0), (0.9, still["roll"])),
        curve((0, 20.0), (0.35, 5.0), (0.7, 0.0), (0.9, 0.0)),
        curve((0, 0.0), (0.35, 0.0), (0.45, 0.10), (0.56, 0.47), (0.66, 0.90), (0.71, 1.0), (0.76, 0.975), (0.82, 1.0), (0.9, 1.0)),
        Track([key(0, "carry_l"), key(0.34, "carry_l"), key(0.50, "aside_l", (0.012, -0.008, 0.012), mixed(D["carry_l"], D["aside_l"], 0.75)), key(0.64, "aside_l"), key(0.74, "aside_l", (0, 0.0, 0.002)), key(0.88, "hold_l"), key(0.9, "hold_l")]),
        Track([key(0, "carry_r"), key(0.32, "carry_r"), key(0.46, "aside_r", (0.012, 0, 0)), key(0.66, "aside_r"), key(0.84, "hold_r"), key(0.9, "hold_r")]))
    out["close"] = Move(
        0.6, curve((0, A), (0.10, A + [-0.004, 0.003, 0]), (0.34, A + [-0.070, -0.020, 0.008]), (0.46, A + [-0.100, -0.180, 0.050]), (0.6, A + [-0.150, -0.450, 0.105])),
        curve((0, still["lean"]), (0.2, 26.0), (0.38, 32.0), (0.6, 62.0)), curve((0, still["roll"]), (0.3, 3.0), (0.6, 24.0)), curve((0, 0.0), (0.3, 3.0), (0.6, 20.0)),
        curve((0, 1.0), (0.07, 0.995), (0.16, 0.80), (0.25, 0.34), (0.32, 0.03), (0.35, 0.0), (0.6, 0.0)),
        Track([key(0, "hold_l"), key(0.09, "aside_l"), key(0.18, "aside_l", (0.010, -0.006, 0.010)), key(0.34, "carry_l"), key(0.6, "carry_l")]),
        Track([key(0, "hold_r"), key(0.10, "aside_r"), key(0.24, "aside_r", (0.012, 0, 0)), key(0.38, "carry_r"), key(0.6, "carry_r")]))
    out["close_quick"] = Move(
        0.25, curve((0, A), (0.06, A + [-0.004, -0.030, 0.006]), (0.25, A + [-0.045, -0.470, 0.090])), curve((0, still["lean"]), (0.25, 66.0)), curve((0, still["roll"]), (0.25, 13.0)), curve((0, 0.0), (0.25, 6.0)),
        curve((0, 1.0), (0.04, 0.99), (0.17, 0.80), (0.25, 0.76)),
        Track([key(0, "hold_l"), key(0.25, "hold_l")]), Track([key(0, "hold_r"), key(0.25, "hold_r")]), board_left=True)
    first, last = f"pinch_{leaf.GRASP[0]}", f"pinch_{leaf.GRASP[-1]}"
    fist, away = mixed(D["hold_r"], D[first], 0.7), mixed(D[last], D["aside_r"], 0.45)
    out["turn"] = Move(
        leaf.TURN_S, curve((0, A), (0.12, A + [0.002, -0.0015, 0]), (0.30, A + [-0.002, 0.001, 0]), (0.47, A + [0, -0.002, 0]), (0.55, A)), curve((0, still["lean"]), (0.2, still["lean"] + 0.6), (0.55, still["lean"])),
        curve((0, still["roll"]), (0.15, still["roll"] - 0.8), (0.36, still["roll"] + 0.9), (0.55, still["roll"])), curve((0, 0.0), (0.55, 0.0)), curve((0, 1.0), (0.55, 1.0)),
        Track([key(0, "hold_l"), key(0.10, "hold_l"), key(0.27, "aside_l"), key(0.43, "aside_l"), key(0.55, "hold_l")]),
        Track([key(0, "hold_r"), key(0.022, "hold_r", (0.014, -0.006, 0.006), mixed(D["hold_r"], D["aside_r"], 0.85)), key(0.055, "aside_r", (0.040, -0.020, 0.012), fist), key(0.095, "aside_r", (0.070, 0.004, 0.022), D[first])]
              + [key(i / FPS, f"pinch_{i}") for i in leaf.GRASP] + [
               key(0.295, last, (-0.040, 0.004, 0.036), away), key(0.41, "aside_r", (0.090, 0.050, 0.040), fist), key(0.47, "aside_r", (0.050, -0.018, 0.016), mixed(D["aside_r"], D[first], 0.3)), key(0.515, "aside_r", (0.012, -0.014, 0.005)),
               key(0.55, "hold_r")]),
        lambda t: (leaf.OVER(t), leaf.HELD(t)))
    return out


# ----------------------------------------------------------------------------------------------- the file and the check

def socket(h: rig.Hand, place: hands.Place, hand: tuple) -> tuple:
    """The book's frame as the resting hand sees it (FpArms.pose_tracked's `socket`): (quaternion, place), model metres."""
    R, o = hand
    return rig.quat(R.T), h.rest["hand"] - R.T @ o * (hands.BOOK_SCALE / rig.ARMS_SCALE)


def straight(rows: np.ndarray) -> np.ndarray:
    """Quaternions of one joint over the frames, each on the same side as the one before."""
    for i in range(1, len(rows)):
        if rows[i] @ rows[i - 1] < 0:
            rows[i] = -rows[i]
    return rows


def pressed(arms: rig.Arms, row: dict, s: str) -> float:
    """How much of the shade of shade.py hand `s` casts now: 1 with its thumb on the open page, 0 a finger's breadth away."""
    h, side = arms.hands[s], -1 if s == "l" else 1
    R, o = row["place"].from_book(arms, *row[s][0])
    pad = row["place"].of_skeleton(arms, (h.fist([rig.matrix(q) for q in row[s][1]], hands.pad(h, "thumb")) - h.rest["hand"]) @ R.T + o).mean(0)
    pad = about(pad, SWING * row["shut"] * -side, HINGE * side)                                       # as if its board lay open
    held = hands.HOLD[s]["thumb_at"]
    off = np.hypot(*(pad[[0, 2]] - held)) + abs(pad[1] - float(np.interp(side * pad[0], *np.sort(book.top(np.linspace(0, book.W, 60)), 0).T)))
    return float(np.clip(1 - (off - 0.012) / 0.026, 0, 1)) * float(np.clip(1 - row["shut"] * 4, 0, 1))


def eased(x: list, most: float = 0.3) -> list:
    """A shade that goes with the hand, not in one frame."""
    x = list(x)
    for k in range(1, len(x)):
        x[k] = max(x[k], x[k - 1] - most)
    for k in range(len(x) - 2, -1, -1):
        x[k] = max(x[k], x[k + 1] - most)
    return x


def bake(arms: rig.Arms, all_: dict) -> dict:
    out = {"version": 1, "fps": FPS, "book_scale": hands.BOOK_SCALE, "arms_scale": rig.ARMS_SCALE, "swing_deg": round(float(np.degrees(SWING)), 4),
           "poles": {s: hands.POLES[s].tolist() for s in "lr"}, "leaf_bones": leaf.names(), "joints": [f"{c}_0{k}" for c in rig.CHAINS for k in (1, 2, 3)], "moves": {}}
    r4 = lambda a, n=4: np.round(np.asarray(a, float), n).tolist()  # noqa: E731
    for name, m in all_.items():
        rows = m.rows()
        e = {"length": m.length, "frames": m.n, "at": r4([v for r in rows for v in r["place"].at], 5), "turn": r4(straight(np.array([rig.quat(r["place"].turn) for r in rows])).ravel(), 5),
             "shut": r4([r["shut"] for r in rows])}
        if m.leaf_way is not None:
            e["leaf"] = r4(np.concatenate([r["leaf"] for r in rows]))
            e["leaf_way"] = r4([r["leaf_p"] for r in rows])
        for s in "lr":
            got = [socket(arms.hands[s], r["place"], r[s][0]) for r in rows]
            joints = np.array([[q if isinstance(q, np.ndarray) and q.shape == (4,) else rig.quat(q) for q in r[s][1]] for r in rows])
            for j in range(15):
                joints[:, j] = straight(joints[:, j])
            e[s] = {"press": r4(eased([pressed(arms, r, s) for r in rows]), 3), "socket_turn": r4(straight(np.array([g[0] for g in got])).ravel(), 5), "socket_at": r4(np.array([g[1] for g in got]).ravel(), 5), "fingers": r4(joints.ravel())}
        out["moves"][name] = e
    return out


def posed(arms: rig.Arms, row: dict, s: str, last=None) -> tuple:
    place = row["place"]
    R, o = place.from_book(arms, *row[s][0])
    return arms.hands[s].skin(R, o, [rig.matrix(q) for q in row[s][1]], rig.TURN @ rig.unit(hands.POLES[s]), last)


STATES = 0.0021, 0.0028                 # how fine the book in motion is told: rays, grid


def solid_at(shut: float):
    import solid
    return solid.of_state(round(shut, 3), *STATES)


def settle(arms: rig.Arms, all_: dict, rounds: int = 3) -> None:
    """Between the fitted keys a hand gives way to the book: it goes where the distances say, and the giving is smoothed over the frames."""
    for name, m in all_.items():
        m.give = {s: np.zeros((m.n, 3)) for s in "lr"}
        for turn in range(rounds):
            more = {s: np.zeros((m.n, 3)) for s in "lr"}
            for i, row in enumerate(m.rows()):
                S = solid_at(row["shut"])
                for s in "lr":
                    p = row["place"].of_skeleton(arms, posed(arms, row, s)[0])
                    p = p[np.isin(arms.hands[s].main, ("lowerarm", "upperarm", "clavicle"), invert=True)]
                    for _ in range(4):
                        d = S(p + more[s][i])
                        k = np.nonzero(d < -0.0004)[0]
                        if len(k) == 0:
                            break
                        k = k[np.argsort(d[k])[:25]]
                        e = 0.0015
                        g = np.stack([S(p[k] + more[s][i] + [e * (a == b) for b in range(3)]) - S(p[k] + more[s][i] - [e * (a == b) for b in range(3)]) for a in range(3)], 1)
                        g = g.mean(0)
                        if np.linalg.norm(g) < 5e-4:                                                   # from both sides: nothing to give
                            break
                        more[s][i] += rig.unit(g) * (-d[k].min() - 0.0003)
            for s in "lr":
                give = gaussian_filter1d(more[s], (2.0, 1.2, 0.6)[turn], axis=0, mode="nearest") * (1.25 if turn == 0 else 1.0)
                if name != "open":                                                                    # the moves meet in the very pose of the hold
                    give *= np.clip(np.arange(m.n) / 2, 0, 1)[:, None]
                if name in ("open", "turn"):
                    give *= np.clip(np.arange(m.n)[::-1] / 2, 0, 1)[:, None]
                m.give[s] += give


def check(arms: rig.Arms, all_: dict, only=None) -> dict:
    """Per move and hand, a row a frame: how deep the skin goes into the book (mm), with what, how far the wrist is out of its range (degrees), what the arm lacks in reach."""
    out = {}
    for name, m in all_.items():
        if only and name not in only:
            continue
        worst = {s: [] for s in "lr"}
        last = {"l": None, "r": None}
        for row in m.rows():
            S = solid_at(row["shut"])
            for s in "lr":
                v, got = posed(arms, row, s, last[s])
                last[s] = got["twist"]
                d = S(row["place"].of_skeleton(arms, v))
                k = int(d.argmin())
                worst[s].append((round(float(-d.min() * 1000), 1), str(arms.hands[s].main[k]), round(rig.excess(got["angles"]), 0), round(float(got["gap"]), 3)))
        out[name] = worst
    return out


if __name__ == "__main__":
    import bpy  # noqa: F401
    import shade
    arms = rig.Arms()
    f = fits(arms)
    all_ = moves(f)
    settle(arms, all_)
    shade.bake(arms, f)
    if "check" in sys.argv:
        for name, w in check(arms, all_, [a for a in sys.argv[1:] if a != "check"]).items():
            for s in "lr":
                print(name, s, " ".join(f"{i}:{a}{b}" for i, (a, b, _, _) in enumerate(w[s]) if a > 0.8), "| wrist", " ".join(f"{i}:{int(c)}" for i, (_, _, c, _) in enumerate(w[s]) if c > 0), "| gap", max(x[3] for x in w[s]))
    text = json.dumps(bake(arms, all_), separators=(",", ":"))
    OUT.write_text(text + "\n", encoding="utf-8", newline="\n")
    print(OUT.name, len(text), "bytes", {n: m.n for n, m in all_.items()})
