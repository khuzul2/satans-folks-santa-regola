"""Authored seated clips of Questema on the rim of the square's well. Plain numpy, no Blender, deterministic.

Run: python3 tools/forge/seat_clips.py                                                    (writes assets/forged/characters/clips/questema_seated.json)
     godot --headless --path . res://tools/import/enemy_clip_libraries.tscn -- --seated    (makes questema_clips.res of it)
Needs the finished body (its own arm and spine lengths) and recipes of tools/forge/people for reading it.

Space: the skeleton's, metres; x to the body's own left, y up, z forward. The origin is on the ground under the middle of the rim, the water
behind him: place the body there, facing away from the well. The rim is the real one of mv/well as it stands on the square: SEAT high, a ring
of RING_IN to RING_OUT round a middle that lies RING_OUT and RING_IN halved behind the origin.

A pose says where wrists and ankles ARE and how the trunk leans; the limbs follow by two-bone inverse kinematics. Every movement is a sum of
waves or of soft steps that closes on itself, so both clips loop, and both begin in the same pose. Hips, thighs and feet never move.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "people"))
from poses import clip_poses, fk, glb, glb_path, pose_at, quat_matrix, rest_heads  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/forged/characters/clips/questema_seated.json"
BODY = "en_folk_madman"
HZ = 15
LENGTH_S = 12.0
SEAT = 0.265               # the rim's top above the ground
RING_IN, RING_OUT = 0.50, 0.66
HIPS_ABOVE = 0.135         # the hip joints above the stone: his flesh and two layers of cloth
FOREARM_TWIST = 0.5        # the share of a turn of the hand about the forearm that the forearm takes
FINGERS = ("index", "middle", "ring", "pinky")
CURL = (1.0, 1.15, .7, .3)  # how a curl is shared out over the joints of a finger, from the knuckle on
X, Y, Z = np.eye(3)


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def about(axis, deg: float) -> np.ndarray:
    a = np.radians(deg) / 2
    return quat_matrix(np.array([*(unit(axis) * np.sin(a)), np.cos(a)]))


def trunk(bend: float = 0, turn: float = 0, lean: float = 0) -> np.ndarray:
    """Degrees: forward, to his left about the plumb line, toward his left side."""
    return about(Y, turn) @ about(X, bend) @ about(Z, -lean)


def frame(way, side) -> np.ndarray:
    """Axes: along the limb; `side` made square to it; the third."""
    a = unit(way)
    b = unit(np.asarray(side, float) - a * (np.asarray(side, float) @ a))
    return np.stack([a, b, np.cross(a, b)], 1)


def soft(t: float) -> float:
    t = np.clip(t, 0, 1)
    return t ** 3 * (10 - 15 * t + 6 * t * t)


def held(t: float, a: float, b: float, c: float, d: float) -> float:
    """0, up from a to b, 1, down from c to d, 0."""
    return soft((t - a) / (b - a)) * (1 - soft((t - c) / (d - c)))


def wave(t: float, times: int, at: float = 0.0) -> float:
    """-1 .. 1, `times` round trips in the clip."""
    return float(np.sin(2 * np.pi * (times * t / LENGTH_S + at)))


def breath(t: float) -> float:
    """0 .. 1, three breaths in the clip: in quicker than out."""
    p = (t * 3 / LENGTH_S) % 1.0
    return float(soft(p / .40) if p < .40 else 1 - soft((p - .40) / .52))


def quat(m: np.ndarray) -> np.ndarray:
    """w x y z of a rotation matrix."""
    k = np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0], [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0],
                  [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0],
                  [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], np.trace(m)]]) / 3
    x, y, z, w = np.linalg.eigh(k)[1][:, -1]
    q = np.array([w, x, y, z])
    return -q if w < 0 else q


class Sitter:
    def __init__(self) -> None:
        self.G = glb(glb_path(BODY))
        self.head = rest_heads(self.G)
        self.up = {b: self.G["bones"][p] if p >= 0 else None for b, p in zip(self.G["bones"], self.G["parent"])}
        self.rest = {b: np.linalg.inv(self.G["ibm"][i])[:3, :3] for i, b in enumerate(self.G["bones"])}
        # the fingers of a man at rest, against his hand, out of the game's own seated clip
        M = fk(self.G, pose_at(clip_poses(), "Sitting_Idle", 0)["m"])
        self.fingers = {b: M["hand_" + b[-1]][:3, :3].T @ M[b][:3, :3] for b in self.G["bones"] if b.split("_")[0] in (*FINGERS, "thumb")}

    def pose(self, p: dict) -> tuple:
        """The turn of every bone against the T-pose, and where the pelvis is."""
        h, D, at = self.head, {"root": np.eye(3)}, {}
        for b, a in (("pelvis", None), ("spine_01", "pelvis"), ("spine_02", "spine_01"), ("spine_03", "spine_02"), ("neck_01", "spine_03"), ("Head", "neck_01")):
            D[b] = trunk(*p[b])
            at[b] = at[a] + D[a] @ (h[b] - h[a]) if a else None
            if a is None:                                  # the hip joints over the stone, not the pelvis' own middle
                hips = (h["thigh_l"] + h["thigh_r"]) / 2
                at[b] = np.array([0, SEAT + HIPS_ABOVE, p.get("back", 0.0)]) - D[b] @ (hips - h[b])
        for s, m in (("l", 1), ("r", -1)):
            c, a, e, w = "clavicle_" + s, "upperarm_" + s, "lowerarm_" + s, "hand_" + s
            at[c] = at["spine_03"] + D["spine_03"] @ (h[c] - h["spine_03"])
            raised, forward = p["shoulder_" + s]
            D[c] = D["spine_03"] @ about(Z, m * raised) @ about(Y, -m * forward)
            at[a] = at[c] + D[c] @ (h[a] - h[c])
            wrist, elbow, point, palm = p["arm_" + s]
            at[e], at[w] = self.bend(at[a], np.array(wrist, float), h[e] - h[a], h[w] - h[e], np.array(elbow, float))
            D[w] = frame(point, palm) @ frame(X * m, -Y).T
            self.limb(D, a, e, at[a], at[e], at[w], h[e] - h[a], h[w] - h[e], Z)
            # the forearm takes its share of what the hand turns about it
            way, t = unit(at[w] - at[e]), D[e].T @ D[w]
            q = quat(t)
            q *= 1 if q[0] > 0 else -1
            turn = 2 * np.degrees(np.arctan2(q[1:] @ (X * m), q[0]))
            D[e] = D[e] @ about(X * m, turn * FOREARM_TWIST)
            for b, r in self.fingers.items():
                if b[-1] != s:
                    continue
                n, joint = b.split("_")[:2]
                curl, spread = p["fingers_" + s][n]
                total = sum(CURL[:int(joint)])
                axis = Z if n != "thumb" else unit([.45, 0, .9])
                D[b] = D[w] @ about(Y, m * spread) @ about(axis, -m * curl * total) @ r
            t, k, f, o = "thigh_" + s, "calf_" + s, "foot_" + s, "ball_" + s
            at[t] = at["pelvis"] + D["pelvis"] @ (h[t] - h["pelvis"])
            ankle, toes = p["leg_" + s]
            at[k], at[f] = self.bend(at[t], np.array(ankle, float), h[k] - h[t], h[f] - h[k], np.array([m * .16, .35, 1.0]))
            self.limb(D, t, k, at[t], at[k], at[f], h[k] - h[t], h[f] - h[k], Z)
            D[f] = D[o] = about(Y, m * toes)
        for b in self.G["bones"]:
            if b not in D:
                D[b] = D[self.up[b]]
        return D, at["pelvis"]

    @staticmethod
    def bend(a, c, l1, l2, pole) -> tuple:
        """Where the middle joint and the end are; the end is brought nearer when it is out of reach."""
        p, q, d = np.linalg.norm(l1), np.linalg.norm(l2), c - a
        n = min(np.linalg.norm(d), (p + q) * .995)
        d = unit(d)
        x = (p * p + n * n - q * q) / (2 * n)
        out = unit(pole - d * (pole @ d))
        return a + d * x + out * np.sqrt(max(p * p - x * x, 0)), a + d * n

    @staticmethod
    def limb(D, upper, lower, a, b, c, l1, l2, folds) -> None:
        """`folds`: where the lower bone goes in the T-pose when the joint bends (arm: forward); a knee folds the other way."""
        w1, w2 = unit(b - a), unit(c - b)
        side = w2 - w1 * (w1 @ w2)
        leg = upper.startswith("thigh")
        side = -side if leg else side
        D[upper] = frame(w1, side) @ frame(l1, folds).T
        side2 = -w1 + w2 * (w1 @ w2)
        D[lower] = frame(w2, -side2 if leg else side2) @ frame(l2, folds).T

    def local(self, D: dict) -> dict:
        """Per bone the rotation against its parent, w x y z."""
        W = {b: D[b] @ self.rest[b] for b in self.G["bones"]}
        return {b: quat(W[self.up[b]].T @ W[b]) if self.up[b] else quat(W[b]) for b in self.G["bones"]}

    def pelvis_local(self, at: np.ndarray) -> np.ndarray:
        return np.linalg.inv(np.linalg.inv(self.G["ibm"][self.G["bones"].index("root")]))[:3] @ np.append(at, 1)


def base(t: float) -> dict:
    """The seat both clips share, breathing."""
    b = breath(t)
    ripple = [wave(t, 2, .06 * k) for k in range(4)]
    return {
        "back": -.02,
        "pelvis": (-15, 5, 0), "spine_01": (-3 - .4 * b, 9, 4), "spine_02": (10 - .9 * b, 13, 8), "spine_03": (19 - 1.6 * b, 16, 11),
        "neck_01": (23 - .8 * b, 8, 6), "Head": (-4, 0, 1),
        "shoulder_l": (-8 + 1.4 * b, -4), "shoulder_r": (1.4 * b, 8),
        # [wrist], [elbow points], [fingers point], [palm faces]
        "arm_l": ([.322, .440 + .004 * b, -.232], [.55, -.1, -.8], [.02 + .02 * wave(t, 1, .2), -.97, -.20 + .03 * wave(t, 1)], [-.75, -.05, .55]),
        "arm_r": ([-.150, .622 + .002 * b, .132], [-.9, -.35, -.35], [.52, .06, .80], [.22, -.95, .12]),
        "fingers_l": {n: (-9 + 5 * ripple[k], (4, 1, -2, -5)[k]) for k, n in enumerate(FINGERS)} | {"thumb": (-4 + 2 * ripple[0], 0)},
        "fingers_r": {n: (4 + 1.5 * wave(t, 1, .3 + .05 * k), (3, 1, -1, -4)[k]) for k, n in enumerate(FINGERS)} | {"thumb": (0, 0)},
        "leg_l": ([.155, .088, .455], 14), "leg_r": ([-.150, .088, .345], 17),
    }


def idle(t: float) -> dict:
    p = base(t)
    turn = 5.0 * (wave(t, 1, .08) - wave(0, 1, .08)) * .6 + 2.4 * (wave(t, 2, .3) - wave(0, 2, .3))
    nod = 1.8 * (wave(t, 1, .55) - wave(0, 1, .55)) + .8 * (wave(t, 3, .1) - wave(0, 3, .1))
    p["Head"] = (-4 + nod, turn, 1 + 1.2 * (wave(t, 1, .7) - wave(0, 1, .7)))
    p["neck_01"] = (p["neck_01"][0] + .3 * nod, 8 + .35 * turn, 6)
    tap = held(t, 6.1, 6.35, 6.45, 6.8) + held(t, 6.75, 6.95, 7.05, 7.5)
    p["fingers_r"]["index"] = (p["fingers_r"]["index"][0] - 9 * tap, 3)
    p["fingers_r"]["middle"] = (p["fingers_r"]["middle"][0] - 4 * tap, 1)
    return p


def between(a, b, share: float):
    """Two arms, or two hands' fingers, mixed."""
    if isinstance(a, dict):
        return {n: between(a[n], b[n], share) for n in a}
    return [between(x, y, share) for x, y in zip(a, b)] if isinstance(a, (list, tuple)) else a + (b - a) * share


OPEN = ([-.165, .725, .330], [-.8, -.6, -.25], [.34, .34, .87], [.42, .80, -.25])           # the palm shown, not quite before his chest
OPEN_FINGERS = {"index": (-10, 4), "middle": (-7, 1), "ring": (-3, -3), "pinky": (-2, -8), "thumb": (-12, 0)}
OVER = ([.030, .735, .235], [-.85, -.45, -.25], [.90, .05, .42], [.12, -.98, .10])           # flat, moving toward the water
OVER_FINGERS = {"index": (-14, 3), "middle": (-9, 1), "ring": (-2, -2), "pinky": (2, -6), "thumb": (-4, 0)}


def talk(t: float) -> dict:
    p = base(t)
    a, b = held(t, .5, 1.8, 5.0, 6.4), held(t, 6.9, 8.0, 9.7, 11.2)
    beat = sum(k * held(t, m - .28, m, m + .06, m + .55) for m, k in ((2.35, 1.0), (3.30, .7), (4.35, .9)))
    glance = held(t, 7.3, 8.3, 9.0, 10.0)                  # to the water, and back to whom he talks to
    small = .8 * (wave(t, 2, .12) - wave(0, 2, .12))
    p["Head"] = (-4 + 3.2 * beat - 2 * a + 7 * glance + small, 15 * glance - 3 * a + small, 1 - 4 * a + 2 * glance)
    p["neck_01"] = (23 + 2 * a + .8 * beat + 2 * glance, 8 + 7 * glance - 1.5 * a, 6 - 1.5 * a)
    for n, k in (("spine_01", .35), ("spine_02", .7), ("spine_03", 1)):
        bend, turn, lean = p[n]
        p[n] = (bend + k * (4 * a + .8 * beat + 1.5 * b), turn + k * (4 * b - 3 * a), lean + k * (1.5 * b - 1.5 * a))
    p["shoulder_r"] = (p["shoulder_r"][0] + 4 * a + 2 * b, 8 + 4 * b)
    shown = ([OPEN[0][0] - .012 * beat, OPEN[0][1] - .030 * beat, OPEN[0][2] + .018 * beat], OPEN[1], [.34, .34 - .22 * beat, .87], OPEN[3])
    sweep = soft((t - 8.0) / 1.5)
    over = ([OVER[0][0] + .055 * sweep, OVER[0][1] + .012 * np.sin(np.pi * sweep), OVER[0][2] - .02 * sweep], OVER[1], OVER[2], OVER[3])
    p["arm_r"] = between(between(p["arm_r"], shown, a), over, b)
    p["fingers_r"] = between(between(p["fingers_r"], OPEN_FINGERS, a), OVER_FINGERS, b)
    x, y, z = p["arm_l"][0]
    p["arm_l"] = ([x + .006 * a, y + .012 * a - .006 * b, z + .010 * a], *p["arm_l"][1:])
    return p


POSES = {"questema_sit_idle": idle, "questema_sit_talk": talk}


def main() -> None:
    S = Sitter()
    out = {}
    for name, f in POSES.items():
        n = round(LENGTH_S * HZ)
        rot, pelvis = {}, []
        for k in range(n + 1):
            D, at = S.pose(f((k % n) / HZ))
            pelvis.append(np.round(S.pelvis_local(at), 5).tolist())
            for b, q in S.local(D).items():
                if b == "root" or "leaf" in b:
                    continue
                q = q if not rot.get(b) or np.dot(q, rot[b][-1]) > 0 else -q
                rot.setdefault(b, []).append(q)
        still = lambda v: len(v) and np.abs(np.array(v) - v[0]).max() < 1e-4
        rot = {b: [np.round(q, 5).tolist() for q in (v[:1] if still(v) else v)] for b, v in rot.items()}
        out[name] = {"length": LENGTH_S, "loop": True, "pelvis": pelvis[:1] if still(pelvis) else pelvis, "rot": rot}
        print(name, LENGTH_S, "s", sum(len(v) > 1 for v in rot.values()), "bones move")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"hz": HZ, "clips": out}, f, separators=(",", ":"))


if __name__ == "__main__":
    main()
