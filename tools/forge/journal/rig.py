"""The arms of the game (assets/forged/fp_arms/fp_arms.glb) in numpy, moved the way src/player/fp_arms.gd moves them: a hand is placed, two-bone IK finds its elbow,
the forearm takes FOREARM_ROLL_SHARE of the roll. Everything here is in the space of the skeleton (Godot's axes, model metres); `Place` takes it to the camera's."""
import json
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
from glb_edit import Glb  # noqa: E402

FINGERS = ("index", "middle", "ring", "pinky")
CHAINS = FINGERS + ("thumb",)
SHOULDER_MID, ARMS_SCALE, MARGIN, ROLL_SHARE = np.array([0.0, -0.20, 0.03]), 1.25, 0.985, 0.6          # CombatFeel and FpArms
TURN = np.diag([-1.0, 1.0, -1.0])
LIMITS = {"flexion": (-45, 50), "deviation": (-30, 15), "twist": (-85, 85)}                               # FpWrist


def unit(v) -> np.ndarray:
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def rot(axis, a: float) -> np.ndarray:
    x, y, z = unit(axis)
    k = np.array([[0.0, -z, y], [z, 0.0, -x], [-y, x, 0.0]])
    return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * (k @ k)


def rot_vec(v) -> np.ndarray:
    a = float(np.linalg.norm(v))
    return np.eye(3) if a < 1e-9 else rot(v, a)


def quat(m: np.ndarray) -> np.ndarray:
    """(x, y, z, w), w >= 0."""
    k = np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0], [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0],
                  [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0], [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], np.trace(m)]]) / 3
    q = np.linalg.eigh(k)[1][:, -1]
    return q if q[3] >= 0 else -q


def matrix(q) -> np.ndarray:
    x, y, z, w = np.asarray(q, float) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def slerp(a, b, k: float) -> np.ndarray:
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = a @ b
    b, d = (-b, -d) if d < 0 else (b, d)
    if d > 0.9995:
        return unit(a + (b - a) * k)
    w = np.arccos(d)
    return (np.sin((1 - k) * w) * a + np.sin(k * w) * b) / np.sin(w)


class Arms:
    def __init__(self) -> None:
        g = Glb(ROOT / "assets/forged/fp_arms/fp_arms.glb")
        nodes = g.doc["nodes"]
        up = {c: i for i, n in enumerate(nodes) for c in n.get("children", ())}

        def world(i: int) -> np.ndarray:
            n = nodes[i]
            m = np.eye(4)
            m[:3, :3] = matrix(n.get("rotation", (0, 0, 0, 1))) * np.array(n.get("scale", (1, 1, 1)))
            m[:3, 3] = n.get("translation", (0, 0, 0))
            return world(up[i]) @ m if i in up else m
        self.rest = {n["name"]: world(i)[:3, 3] for i, n in enumerate(nodes) if "name" in n}
        prim = g.doc["meshes"][0]["primitives"][0]
        at = prim["attributes"]
        self.v = g.view(at["POSITION"]).astype(float)
        self.n = g.view(at["NORMAL"]).astype(float)
        self.uv = g.view(at["TEXCOORD_0"]).astype(float)
        self.f = g.view(prim["indices"]).reshape(-1, 3).astype(int)
        joints, w = g.view(at["JOINTS_0"]).astype(int), g.view(at["WEIGHTS_0"]).astype(float)
        w /= w.sum(1, keepdims=True)
        self.bones = [nodes[j]["name"] for j in g.doc["skins"][0]["joints"]]
        self.weights = np.zeros((len(self.v), len(self.bones)))
        np.add.at(self.weights, (np.arange(len(self.v))[:, None], joints), w)
        self.mid = 0.5 * (self.rest["upperarm_l"] + self.rest["upperarm_r"])
        self.hands = {s: Hand(self, s) for s in "lr"}

    def camera(self, p: np.ndarray) -> np.ndarray:
        """Skeleton space -> camera space."""
        return SHOULDER_MID + (np.asarray(p) - self.mid) * ARMS_SCALE @ TURN

    def skeleton(self, p: np.ndarray) -> np.ndarray:
        return self.mid + (np.asarray(p) - SHOULDER_MID) @ TURN / ARMS_SCALE


class Hand:
    """One arm. A hand is (R, o): the turn of the hand from its rest and where its wrist is; `D` the 15 turns of the finger joints in the frame of the resting hand."""

    def __init__(self, arms: Arms, s: str) -> None:
        self.arms, self.s = arms, s
        r = {n[:-2]: p for n, p in arms.rest.items() if n.endswith("_" + s)}
        self.rest = r
        self.index = {n[:-2]: i for i, n in enumerate(arms.bones) if n.endswith("_" + s)}
        w = arms.weights
        mine = w[:, list(self.index.values())].sum(1) > 0.5
        self.at = np.nonzero(mine)[0]                                                          # the arm's points in the mesh
        back = np.full(len(w), -1)
        back[self.at] = np.arange(len(self.at))
        self.f = back[arms.f]
        self.f = self.f[(self.f >= 0).all(1)]
        self.v = arms.v[self.at]
        self.w = {b: w[self.at, i] for b, i in self.index.items()}
        self.fwd = unit(r["middle_01"] - r["hand"])
        side = r["index_01"] - r["pinky_01"]
        self.thumbward = unit(side - self.fwd * (side @ self.fwd))
        n = np.cross(self.fwd, self.thumbward)
        self.palm = -n if s == "r" else n                                                    # out of the palm
        stack = np.stack([self.w[b] for b in self.w])
        self.main = np.array(list(self.w))[stack.argmax(0)]
        knuckles = np.mean([r[f + "_01"] for f in FINGERS], 0)                                  # the axes FpWrist measures with
        self.ax = unit(knuckles - r["hand"])
        rad = r["index_01"] - r["pinky_01"]
        self.rad = unit(rad - self.ax * (rad @ self.ax))
        p = np.cross(self.ax, self.rad)
        self.pal = p * np.sign((r["middle_03"] - r["middle_01"]) @ p)
        self.lengths = np.linalg.norm(r["lowerarm"] - r["upperarm"]), np.linalg.norm(r["hand"] - r["lowerarm"])

    # ---- the fingers
    def finger(self, c: str, bend, abd: float = 0.0) -> list:
        """Bent by `bend` (radians a joint, positive closes), turned at the knuckle by `abd` (positive: away from the thumb)."""
        lean = rot(self.palm, abd * (1 if self.s == "r" else -1))
        h = lean @ self.thumbward
        f0 = unit(self.rest[c + "_02"] - self.rest[c + "_01"])
        sign = 1 if (rot(h, 0.1) @ f0) @ self.palm > f0 @ self.palm else -1
        return [rot(h, sign * a) @ lean for a in np.cumsum(bend)]

    def thumb(self, root, bend) -> list:
        """`root`: a rotation vector (thumbward, fwd, palm) of the whole thumb at its saddle joint; `bend`: of its two hinges, about the nail's own cross axis."""
        base = rot_vec(np.asarray(root) @ np.stack([self.thumbward, self.fwd, self.palm]) * (1 if self.s == "r" else -1))
        a, b = unit(self.rest["thumb_03"] - self.rest["thumb_02"]), unit(self.rest["thumb_04_leaf"] - self.rest["thumb_03"])
        nail = self.nail()
        h = unit(np.cross(a + b, nail))
        sign = 1 if (rot(h, 0.1) @ b) @ nail < b @ nail else -1                                 # positive bends the pad inward
        one = base @ rot(h, sign * bend[0])
        return [base, one, one @ rot(h, sign * bend[1])]

    def nail(self) -> np.ndarray:
        """Out of the back of the resting thumb: away from the pads of the fingers."""
        b = unit(self.rest["thumb_04_leaf"] - self.rest["thumb_03"])
        to = self.rest["index_03"] - self.rest["thumb_03"]
        return -unit(to - b * (to @ b))

    def moves(self, D: list) -> dict:
        """Per finger bone (turn, where its joint goes, where it was) with the hand at rest."""
        out = {}
        for i, c in enumerate(CHAINS):
            at = self.rest[c + "_01"]
            for k in range(3):
                b = f"{c}_0{k + 1}"
                out[b] = (D[3 * i + k], at, self.rest[b])
                if k < 2:
                    at = at + D[3 * i + k] @ (self.rest[f"{c}_0{k + 2}"] - self.rest[b])
        return out

    def fist(self, D: list, only=None) -> np.ndarray:
        """The skin with the hand at rest and the fingers moved (points `only`, default all)."""
        v = self.v if only is None else self.v[only]
        out = v.copy()
        for b, (R, to, was) in self.moves(D).items():
            w = self.w[b] if only is None else self.w[b][only]
            out += w[:, None] * ((v - was) @ R.T + to - v)
        return out

    # ---- the whole arm
    def solve(self, R: np.ndarray, o: np.ndarray, pole: np.ndarray, last=None) -> dict:
        """Elbow, wrist, the turns of upper arm and forearm; wrist angles as FpWrist measures them; `pole` in skeleton space."""
        r, (a, b) = self.rest, self.lengths
        sh = r["upperarm"]
        d = o - sh
        dist = np.linalg.norm(d)
        reach = np.clip(dist, abs(a - b) + 1e-3, (a + b) * MARGIN)
        u = d / dist
        wrist = sh + u * reach
        x = (a * a - b * b + reach * reach) / (2 * reach)
        p = unit(pole - u * (pole @ u))
        elbow = sh + u * x + p * np.sqrt(max(a * a - x * x, 0.0))
        c = unit(np.cross(u, p))

        def frame(axis, hint):
            q = unit(hint - axis * (hint @ axis))
            return np.stack([axis, q, np.cross(axis, q)], 1)
        down = np.array([0.0, -1.0, 0.0])
        au, al = unit(elbow - sh), unit(wrist - elbow)
        plane = c
        fu = np.stack([au, np.cross(plane, au), plane], 1)
        fl = np.stack([al, np.cross(plane, al), plane], 1)
        ru, rl = frame(unit(r["lowerarm"] - sh), down), frame(unit(r["hand"] - r["lowerarm"]), down)
        U, L = fu @ ru.T, fl @ rl.T
        q = quat(R @ L.T)
        twist = 2 * np.arctan2(q[:3] @ al, q[3])
        twist = (twist + np.pi) % (2 * np.pi) - np.pi
        if last is not None:
            twist += 2 * np.pi * np.round((last - twist) / (2 * np.pi))
        L = rot(al, twist * ROLL_SHARE) @ L
        h, rad, pal = R @ self.ax, R @ self.rad, R @ self.pal
        cr = np.cross(h, al)
        un = rot(cr, np.arctan2(np.linalg.norm(cr), h @ al)) if np.linalg.norm(cr) > 1e-5 else np.eye(3)
        r0, p0 = un @ rad, un @ pal
        up = np.array([0.0, 1.0, 0.0])
        neutral = unit(up - al * (up @ al))
        angles = np.degrees([np.arctan2(h @ p0, h @ al), np.arctan2(h @ r0, h @ al), np.arctan2(np.cross(neutral, r0) @ al, neutral @ r0)])
        return {"elbow": elbow, "wrist": wrist, "upper": U, "lower": L, "gap": dist - reach, "twist": twist, "angles": angles}

    def skin(self, R: np.ndarray, o: np.ndarray, D: list, pole: np.ndarray, last=None) -> tuple:
        """(the arm's points in skeleton space, solve())."""
        got = self.solve(R, o, pole, last)
        r, v = self.rest, self.v
        o = got["wrist"]
        parts = {"upperarm": (got["upper"], r["upperarm"], r["upperarm"]), "lowerarm": (got["lower"], got["elbow"], r["lowerarm"]), "hand": (R, o, r["hand"]),
                 "palm": (R, o + R @ (r["palm"] - r["hand"]), r["palm"])}
        for b, (T, to, was) in self.moves(D).items():
            parts[b] = (R @ T, o + R @ (to - r["hand"]), was)
        out, used = np.zeros_like(v), np.zeros(len(v))
        for b, (T, to, was) in parts.items():
            w = self.w[b]
            out += w[:, None] * ((v - was) @ T.T + to)
            used += w
        return out + (1 - used)[:, None] * v, got


def excess(angles: np.ndarray, spare: float = 0.0) -> float:
    lim = np.array(list(LIMITS.values()), float)
    return float(np.maximum(lim[:, 0] + spare - angles, 0).sum() + np.maximum(angles - lim[:, 1] + spare, 0).sum())


def poses(path: str = "fp_arms_poses.json") -> dict:
    return json.loads((ROOT / "assets/forged/fp_arms" / path).read_text(encoding="utf-8"))["poses"]


def named(table: dict, name: str, s: str) -> list:
    b = table[name][s]["bones"]
    return [matrix(b[f"{c}_0{k}_{s}"]) for c in CHAINS for k in (1, 2, 3)]
