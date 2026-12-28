"""Authored clips of a woman with an infant in her arms. Plain numpy, no Blender, deterministic.

Run: python3 tools/forge/hold_infant_clips.py                                          (writes assets/forged/characters/clips/villager_held.json)
     godot --headless --path . res://tools/import/enemy_clip_libraries.tscn -- --held   (puts the clips into villager_clips.res)

Hold_Infant        12 s loop, standing: weight from foot to foot, breathing, a slow rocking
Hold_Infant_Walk   the length of the recorded walk Villager_Walk_Rec and in step with it; the legs and hips are that walk's own keys
Hold_Infant_Look   6 s, once: she looks down at the child and draws the cloth up; begins and ends in the first pose of Hold_Infant

Space: the skeleton's, metres on the body BODY; x to her left, y up, z forward, the origin on the ground between her feet.
The bundle leads: `lie` says where it lies against her chest. The left forearm and hand are fixed to it, so that whatever hangs on lowerarm_l stays
in the crook of her arm in every clip; shoulder and upper arm follow, and the right hand goes under the seat by inverse kinematics.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from seat_clips import FINGERS, Sitter, X, Y, Z, about, frame, held, quat, soft, trunk, unit  # noqa: E402
from poses import glb, glb_path, rest_heads  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "assets/forged/characters/clips"
OUT = CLIPS / "villager_held.json"
RECORDED = CLIPS / "villager_recorded.json"
WALK = "Villager_Walk_Rec"
BODY = "en_folk_f"
HZ = 30
LOOP_S = 12.0
LOOK_S = 6.0
TWIST = .5                 # the share of a turn of the hand about the forearm that the forearm takes
TRUNK = ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head")

# In the axes of the hold: x away from her, y up out of the crook of the arm, z along the child toward its feet; metres from the middle of its back.
ELBOW = np.array([-.065, -.026, -.298])                    # the joint, under the crown
WRIST = np.array([-.065, -.026, -.083])
LEFT_POINTS, LEFT_PALM = [.439, -.017, .898], [.082, .997, 0]  # where the fingers point and the palm faces: under the small of the back
RIGHT_WRIST = np.array([-.0801, -.0297, .1355])
RIGHT_POINTS, RIGHT_PALM = [.944, .162, -.288], [0, .954, -.301]
# per joint from the knuckle on the bend, and the spread; degrees
FINGERS_L = {"index": (22, 4, 20, 5), "middle": (22, 4, 14, 1), "ring": (25, 4, 11, -3), "pinky": (31, 4, 11, -8), "thumb": (-40, 4, 4, 16)}
FINGERS_R = {"index": (19, 13, 17, 5), "middle": (22, 4, 23, 1), "ring": (19, 4, 14, -3), "pinky": (13, 7, 17, -8), "thumb": (-40, 4, 4, 0)}
# The child lies in the hold turned about its own middle line (AXIS over its back): its face more to the sky than to her breast, so that others see it.
FACE_UP_DEG, AXIS = 20.0, np.array([0, .07, 0])


def lie(at, yaw: float, pitch: float, roll: float) -> tuple:
    """Where the hold is, and its axes: feet toward her right, `yaw` the feet farther from her, `pitch` the head higher, `roll` the open side to her."""
    y, p, r = np.radians([yaw, pitch, roll])
    z = np.array([-np.cos(y) * np.cos(p), -np.sin(p), np.sin(y) * np.cos(p)])
    out = unit(np.array([np.sin(y), 0, np.cos(y)]))        # away from her, level
    up = np.cross(z, out)
    v = up * np.cos(r) - out * np.sin(r)
    return np.array(at, float), np.stack([np.cross(v, z), v, z], 1)


class Mother:
    def __init__(self, body: str = BODY) -> None:
        self.G = glb(glb_path(body))
        self.head = rest_heads(self.G)
        self.up = {b: self.G["bones"][p] if p >= 0 else None for b, p in zip(self.G["bones"], self.G["parent"])}
        self.rest = {b: np.linalg.inv(self.G["ibm"][i])[:3, :3] for i, b in enumerate(self.G["bones"])}
        self.fixed = None                                  # the turn of forearm and hand against the bundle, from the first pose

    def pose(self, p: dict) -> tuple:
        """Per bone its turn against the T-pose and where it is, and the bundle as (place, axes)."""
        h, D, at = self.head, {"root": np.eye(3)}, {"root": np.zeros(3)}
        for b, a in zip(TRUNK, (None, *TRUNK)):
            D[b] = p[b] if isinstance(p[b], np.ndarray) else trunk(*p[b])
            at[b] = at[a] + D[a] @ (h[b] - h[a]) if a else np.array(p["hips"], float)
        chest, C = at["spine_03"], D["spine_03"]
        where, turn = p["lie"][:2]                      # against her chest
        B = C @ turn
        O = chest + C @ where
        for s, m in (("l", 1), ("r", -1)):
            c = "clavicle_" + s
            at[c] = chest + C @ (h[c] - h["spine_03"])
            raised, forward = p["shoulder_" + s]
            D[c] = C @ about(Z, m * raised) @ about(Y, -m * forward)
            at["upperarm_" + s] = at[c] + D[c] @ (h["upperarm_" + s] - h[c])
        # the elbow is as far from the shoulder as the arm is long: the bundle goes nearer or farther along the upper arm
        off = O + B @ ELBOW - at["upperarm_l"]
        O = O + unit(off) * (np.linalg.norm(h["lowerarm_l"] - h["upperarm_l"]) - np.linalg.norm(off))
        self.arm(D, at, "l", O + B @ ELBOW, O + B @ WRIST, B @ frame(LEFT_POINTS, LEFT_PALM) @ frame(X, -Y).T, FINGERS_L, B)
        wrist, elbow, points, palm, fingers = p["right"]
        if elbow is None:
            elbow = [-.8, -.5, -.5]
        w = O + B @ np.array(wrist, float)
        e, w = Sitter.bend(at["upperarm_r"], w, h["lowerarm_r"] - h["upperarm_r"], h["hand_r"] - h["lowerarm_r"], C @ np.array(elbow, float))
        self.arm(D, at, "r", e, w, B @ frame(points, palm) @ frame(-X, -Y).T, fingers, None)
        for s in "lr":
            if "leg_" + s in p:
                self.leg(D, at, s, *p["leg_" + s])
        for b in self.G["bones"]:
            if b not in D:
                D[b] = D[self.up[b]]
            if b not in at:
                a = self.up[b]
                at[b] = at[a] + D[a] @ (h[b] - h[a])
        return D, at, (O, B)

    def arm(self, D, at, s, elbow, wrist, hand, fingers, bundle) -> None:
        h, m = self.head, 1 if s == "l" else -1
        a, e, w = "upperarm_" + s, "lowerarm_" + s, "hand_" + s
        at[e], at[w] = elbow, wrist
        Sitter.limb(D, a, e, at[a], elbow, wrist, h[e] - h[a], h[w] - h[e], Z)
        D[w] = hand
        q = quat(D[e].T @ D[w])
        q *= 1 if q[0] > 0 else -1
        D[e] = D[e] @ about(X * m, 2 * np.degrees(np.arctan2(q[1:] @ (X * m), q[0])) * TWIST)
        if bundle is not None:                             # one turn against the bundle for all time
            self.fixed = bundle.T @ D[e] if self.fixed is None else self.fixed
            D[e] = bundle @ self.fixed
        for n, (*curl, spread) in fingers.items():
            for k in range(3):
                b = "%s_0%d_%s" % (n, k + 1, s)
                axis = Z if n != "thumb" else unit([.45, 0, .9])
                D[b] = D[w] @ about(Y, m * spread) @ about(axis, -m * sum(curl[:k + 1]))
                at[b] = at[self.up[b]] + D[self.up[b]] @ (h[b] - h[self.up[b]])

    def leg(self, D, at, s, ankle, toes, lift=0.0) -> None:
        h, m = self.head, 1 if s == "l" else -1
        t, k, f, o = "thigh_" + s, "calf_" + s, "foot_" + s, "ball_" + s
        at[t] = at["pelvis"] + D["pelvis"] @ (h[t] - h["pelvis"])
        at[k], at[f] = Sitter.bend(at[t], np.array(ankle, float), h[k] - h[t], h[f] - h[k], about(Y, m * toes) @ np.array([m * .06, 0, 1.0]))
        Sitter.limb(D, t, k, at[t], at[k], at[f], h[k] - h[t], h[f] - h[k], Z)
        D[f] = about(Y, m * toes) @ about(X, lift)
        D[o] = about(Y, m * toes)

    def local(self, D: dict) -> dict:
        """Per bone the rotation against its parent, w x y z."""
        W = {b: D[b] @ self.rest[b] for b in self.G["bones"]}
        return {b: quat(W[self.up[b]].T @ W[b]) if self.up[b] else quat(W[b]) for b in self.G["bones"]}

    def pelvis_local(self, at: np.ndarray) -> np.ndarray:
        return (self.G["ibm"][self.G["bones"].index("root")] @ np.append(at, 1))[:3]


STANCE = {"hips": [.0, .783, -.035], "pelvis": (-6, 0, 0), "spine_01": (-5, 0, 0), "spine_02": (3, 0, 0), "spine_03": (14, 0, 0),
          "neck_01": (20, 3, 1), "Head": (10, 5, 2), "shoulder_l": (3, 23), "shoulder_r": (0, 12),
          "leg_l": ([.105, .073, -.030], 12), "leg_r": ([-.100, .073, -.075], 9)}
RIGHT = (RIGHT_WRIST, [-.8, -.5, -.5], RIGHT_POINTS, RIGHT_PALM, FINGERS_R)


def base() -> dict:
    return STANCE | {"lie": lie([-.024, -.068, .345], 12.5, 13, 26), "right": RIGHT}


def wave(t: float, length: float, times: int, at: float = 0.0) -> float:
    return float(np.sin(2 * np.pi * (times * t / length + at)))


def breath(t: float, every: float) -> float:
    """0 .. 1: in quicker than out."""
    p = (t / every) % 1.0
    return float(soft(p / .40) if p < .40 else 1 - soft((p - .40) / .52))


def add(p: dict, **more) -> None:
    for b, d in more.items():
        p[b] = tuple(x + y for x, y in zip(p[b], d))


def breathe(p: dict, b: float) -> None:
    add(p, spine_02=(-.5 * b, 0, 0), spine_03=(-1.3 * b, 0, 0), neck_01=(-.4 * b, 0, 0), shoulder_l=(1.1 * b, 0), shoulder_r=(1.3 * b, 0))


def sway(p: dict, side: float, rock: float) -> None:
    """`side`: the weight on the left foot (1) or the right (-1); `rock`: where the slow rocking is, -1 .. 1, its turn a little ahead."""
    x, y, z = p["hips"]
    p["hips"] = [x + .030 * side + .009 * rock, y - .006 * (1 - side * side) - .0015 * rock * rock, z + .004 * side]
    lean = 2.6 * side                                      # the hip of the resting leg sinks, the chest stays over the standing foot
    add(p, pelvis=(0, 1.5 * side + 1.2 * rock, lean + .5 * rock), spine_01=(0, 1.5 * side + 1.8 * rock, .4 * lean + .7 * rock),
        spine_02=(0, 1.2 * side + 2.3 * rock, -.5 * lean + 1.0 * rock), spine_03=(0, 1.0 * side + 2.8 * rock, -.9 * lean + 1.3 * rock),
        neck_01=(0, .6 * rock, -.5 * lean + .5 * rock), Head=(0, .2 * rock, -.2 * lean + .2 * rock))


def standing(t: float) -> dict:
    """The 12 s of Hold_Infant."""
    p = base()
    side = 2 * held(t, .6, 2.4, 6.7, 8.5) - 1              # to the left foot, and back to the right one
    side = side * (1 - .12 * (1 + wave(t, LOOP_S, 2, .15)))
    strength = .75 + .25 * wave(t, LOOP_S, 1, .30)
    sway(p, side, strength * wave(t, LOOP_S, 4))
    breathe(p, breath(t, LOOP_S / 3))
    down = held(t, 3.2, 4.4, 6.0, 7.4)                     # a glance at the child
    drift = wave(t, LOOP_S, 1, .1) - wave(0, LOOP_S, 1, .1) + .5 * (wave(t, LOOP_S, 2, .4) - wave(0, LOOP_S, 2, .4))
    add(p, neck_01=(6 * down, 7 * down - .8 * drift, 1.5 * down), Head=(10 * down + 1.2 * drift, 16 * down - 2.6 * drift, 3 * down))
    return p


# --- she looks down and draws the cloth up -----------------------------------------------------------------------------------------------
# The right hand on its way: seconds, the wrist, where the elbow points, where the fingers point, where the palm faces, and the fingers.
OPEN = {"index": (6, 10, 6, 5), "middle": (8, 12, 8, 1), "ring": (12, 14, 9, -3), "pinky": (16, 16, 10, -8), "thumb": (-22, 4, 4, -6)}
LOOSE = {"index": (22, 24, 13, 2), "middle": (27, 27, 15, 1), "ring": (31, 29, 16, -1), "pinky": (34, 30, 16, -4), "thumb": (-10, 14, 10, 4)}
PINCH = {"index": (34, 30, 14, 2), "middle": (38, 30, 15, 0), "ring": (30, 30, 16, -2), "pinky": (26, 28, 16, -6), "thumb": (-2, 14, 10, 0)}
FLAT = {"index": (10, 9, 5, 5), "middle": (9, 9, 5, 1), "ring": (9, 9, 5, -3), "pinky": (10, 9, 6, -8), "thumb": (-18, 4, 4, -10)}
ASIDE = [-.95, -.20, .20]
PATH = [
    (0.50, RIGHT_WRIST, [-.8, -.5, -.5], RIGHT_POINTS, RIGHT_PALM, FINGERS_R),
    (0.92, [-.050, -.092, .240], [-.9, -.45, -.5], [.90, .10, -.10], [-.10, .95, -.20], LOOSE),       # out past the feet, not through them
    (1.24, [-.005, .060, .300], [-1, -.35, -.3], [.78, .55, -.05], [-.30, .45, -.84], LOOSE),
    (1.58, [.085, .235, .190], [-1, -.10, 0], [-.15, .02, -.98], [-.70, -.65, .10], OPEN),
    (1.95, [.105, .262, .050], ASIDE, [-.35, -.42, -.84], [-.45, -.80, .30], OPEN),
    (2.20, [.092, .254, .022], ASIDE, [-.35, -.50, -.79], [-.45, -.80, .30], PINCH),
    (2.62, [.078, .259, -.014], ASIDE, [-.38, -.46, -.80], [-.45, -.80, .30], PINCH),
    (2.87, [.098, .268, .012], ASIDE, [-.36, -.44, -.82], [-.45, -.80, .30], OPEN),
    (3.12, [.100, .254, .032], ASIDE, [-.35, -.50, -.79], [-.45, -.80, .30], PINCH),
    (3.52, [.082, .259, -.002], ASIDE, [-.38, -.46, -.80], [-.45, -.80, .30], PINCH),
    (3.85, [.075, .210, .062], ASIDE, [-.32, -.18, -.93], [-.25, -.95, .10], FLAT),
    (4.20, [.075, .204, .064], ASIDE, [-.32, -.18, -.93], [-.25, -.95, .10], FLAT),
    (4.52, [.080, .225, .190], [-1, -.10, 0], [-.10, .06, -.98], [-.75, -.60, .10], OPEN),
    (4.84, [-.005, .060, .300], [-1, -.35, -.3], [.78, .55, -.05], [-.30, .45, -.84], LOOSE),
    (5.18, [-.050, -.092, .240], [-.9, -.45, -.5], [.90, .10, -.10], [-.10, .95, -.20], LOOSE),
    (5.60, RIGHT_WRIST, [-.8, -.5, -.5], RIGHT_POINTS, RIGHT_PALM, FINGERS_R),
]


def with_the_child(key: tuple) -> tuple:
    """What the hand does at the cloth goes with the child as it is turned in the hold."""
    if not 1.9 < key[0] < 4.3:
        return key
    R = about(Z, -FACE_UP_DEG)
    return key[0], AXIS + R @ (np.array(key[1]) - AXIS), key[2], R @ key[3], R @ key[4], key[5]


def flat(key) -> np.ndarray:
    return np.concatenate([np.ravel(v) for v in (*key[1:5], [key[5][n] for n in (*FINGERS, "thumb")])]).astype(float)


def on_the_way(t: float) -> tuple:
    """The keys of PATH joined by a curve without corners (monotone cubic: no value runs past its keys)."""
    T, V = np.array([k[0] for k in PATH]), np.stack([flat(with_the_child(k)) for k in PATH])
    t = float(np.clip(t, T[0], T[-1]))
    h, d = np.diff(T), np.diff(V, axis=0) / np.diff(T)[:, None]
    m = np.zeros_like(V)
    a, b = d[:-1], d[1:]
    w1, w2 = (2 * h[1:] + h[:-1])[:, None], (h[1:] + 2 * h[:-1])[:, None]
    ok = a * b > 0
    m[1:-1][ok] = ((w1 + w2) / (w1 / np.where(ok, a, 1) + w2 / np.where(ok, b, 1)))[ok]
    i = min(int(np.searchsorted(T, t, side="right")) - 1, len(T) - 2)
    s = (t - T[i]) / h[i]
    v = ((1 + 2 * s) * (1 - s) ** 2 * V[i] + s * (1 - s) ** 2 * h[i] * m[i] + s * s * (3 - 2 * s) * V[i + 1] + s * s * (s - 1) * h[i] * m[i + 1])
    f = v[12:].reshape(5, 4)
    return v[:3], v[3:6], v[6:9], v[9:12], {n: tuple(f[k]) for k, n in enumerate((*FINGERS, "thumb"))}


def looking(t: float) -> dict:
    """The 6 s of Hold_Infant_Look."""
    p = base()
    sway(p, -1 + .24 * soft(t / 1.5) * (1 - soft((t - 4.3) / 1.6)) - .12 * (1 + wave(0, LOOP_S, 2, .15)) * -1, .45 * wave(t, LOOK_S, 2) * soft(t / 1.0) * (1 - soft((t - 5) / 1.0)))
    breathe(p, breath(t, LOOK_S / 2))
    see, bend = held(t, 0, 1.15, 4.55, 6.0), held(t, .35, 1.7, 4.0, 5.7)
    tuck = held(t, 2.1, 2.55, 2.65, 2.95) + held(t, 3.05, 3.45, 3.55, 3.85)
    add(p, spine_02=(1.0 * bend, 1.0 * bend, 0), spine_03=(3.0 * bend, 3.5 * bend, .5 * bend), neck_01=(12 * see + .8 * tuck, 9 * see, 2 * see),
        Head=(16 * see + 1.2 * tuck, 26 * see - 1.5 * tuck, 6 * see + 1.0 * tuck), shoulder_r=(5 * bend, 9 * bend), shoulder_l=(1.5 * bend, 1 * bend))
    p["right"] = on_the_way(t)
    return p


# --- the recorded walk under her ---------------------------------------------------------------------------------------------------------
def matrix(q) -> np.ndarray:
    w, x, y, z = np.array(q, float) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def share(R: np.ndarray, k: float) -> np.ndarray:
    """`k` of the turn R."""
    q = quat(R)
    s = np.linalg.norm(q[1:])
    return np.eye(3) if s < 1e-9 else about(q[1:], np.degrees(2 * np.arctan2(s, q[0])) * k)


def mean(Rs: list) -> np.ndarray:
    u, _, v = np.linalg.svd(sum(Rs))
    return u @ v


def smooth_loop(v: np.ndarray, passes: int = 3) -> np.ndarray:
    for _ in range(passes):
        v = (np.roll(v, 1, 0) + 2 * v + np.roll(v, -1, 0)) / 4
    return v


class Walk:
    """The recorded walk's hips and legs as they are, and how its trunk moves about the mean."""
    KEEP = {"spine_01": .75, "spine_02": .65, "spine_03": .55, "neck_01": .35, "Head": .25}

    def __init__(self, M: Mother) -> None:
        self.cm = json.loads(RECORDED.read_text(encoding="utf-8"))["clips"][WALK]
        self.n = len(self.cm["pelvis"]) - 1
        key = lambda b, k: matrix(self.cm["rot"][b][k if len(self.cm["rot"][b]) > 1 else 0])
        norm = {b: r / np.cbrt(np.linalg.det(r)) for b, r in M.rest.items()}
        self.turn = {}
        W = [np.eye(3) @ norm["root"] for _ in range(self.n)]
        root = np.linalg.inv(M.G["ibm"][M.G["bones"].index("root")])
        for b in TRUNK:
            W = [W[k] @ key(b, k) for k in range(self.n)]
            self.turn[b] = [w @ norm[b].T for w in W]
        self.hips = [(root @ np.append(p, 1))[:3] for p in self.cm["pelvis"][:self.n]]
        self.mean = {b: mean(r) for b, r in self.turn.items()}

    def pose(self, k: int) -> dict:
        p = base()
        p.pop("leg_l"), p.pop("leg_r")
        p["hips"], p["pelvis"] = self.hips[k], self.turn["pelvis"][k]
        add(p, spine_01=(4, 0, 0), spine_02=(1, 0, 0), spine_03=(0, 0, 0), neck_01=(-2, -2, -1), Head=(-6, -4, -2))
        for b, much in self.KEEP.items():
            p[b] = share(self.turn[b][k] @ self.mean[b].T, much) @ trunk(*p[b])
        return p


# --- how the arms give -------------------------------------------------------------------------------------------------------------------
def carried(M: Mother, poses: list, step: float, loops: bool, steady: float, late_s: float, soft_s: float) -> list:
    """The bundle is heavy and the arms are springs: it stays a share `steady` of the chest's bobbing behind and comes `late_s` after it."""
    places = [M.pose(p) for p in poses]
    at, C = np.array([q[1]["spine_03"] for q in places]), [q[0]["spine_03"] for q in places]
    n = len(at)
    if not loops:
        return poses
    late = np.array([np.interp((np.arange(n) - late_s / step) % n, np.arange(n + 1), np.append(at[:, a], at[0, a])) for a in range(3)]).T
    late = smooth_loop(late, round((soft_s / step) ** 2 * 2))      # so that no heel's knock reaches the child
    away = late - at - steady * (late - late.mean(0))
    for p, d, c in zip(poses, away, C):
        where, turn, _ = (*p["lie"], None)
        p["lie"] = (where + c.T @ d, turn)
        add(p, shoulder_l=(np.degrees(d[1] / .13), 0), shoulder_r=(np.degrees(.6 * d[1] / .13), 0))
    return poses


def clip(M: Mother, poses: list, length: float, loops: bool, legs: dict | None = None) -> dict:
    """Keys on an even grid over `length`; a loop's last is its first."""
    rot, pelvis = {}, []
    for p in poses + ([poses[0]] if loops else []):
        D, at, _ = M.pose(p)
        pelvis.append(np.round(M.pelvis_local(at["pelvis"]), 5).tolist())
        for b, q in M.local(D).items():
            if b != "root" and "leaf" not in b:
                rot.setdefault(b, []).append(-q if rot.get(b) and np.dot(q, rot[b][-1]) < 0 else q)
    still = lambda v: np.abs(np.array(v) - v[0]).max() < 1e-4
    rot = {b: [np.round(q, 5).tolist() for q in (v[:1] if still(v) else v)] for b, v in rot.items()}
    if legs:
        rot |= {b: legs["rot"][b] for b in legs["rot"] if b.split("_")[0] in ("pelvis", "thigh", "calf", "foot", "ball")}
        pelvis = legs["pelvis"]
    out = {"length": length, "pelvis": pelvis, "rot": rot}
    if loops:
        out["loop"] = True
    if legs:
        out["steps"] = legs["steps"]
    return out


def bundle_on_forearm(M: Mother) -> tuple:
    """Where the infant's origin is on the bone lowerarm_l, in the skeleton's own units, and its axes there."""
    D, at, (O, B) = M.pose(base())
    F = np.eye(4)
    F[:3, :3], F[:3, 3] = D["lowerarm_l"], at["lowerarm_l"] - D["lowerarm_l"] @ M.head["lowerarm_l"]
    bone = F @ np.linalg.inv(M.G["ibm"][M.G["bones"].index("lowerarm_l")])
    k = np.cbrt(np.linalg.det(bone[:3, :3]))
    child = about(Z, -FACE_UP_DEG)
    O, B = O + B @ (AXIS - child @ AXIS), B @ child
    return bone[:3, :3].T @ (O - bone[:3, 3]) / k ** 2, (bone[:3, :3] / k).T @ B, k


def make(M: Mother) -> dict:
    n = round(LOOP_S * HZ)
    stand = carried(M, [standing(k / HZ) for k in range(n)], 1 / HZ, True, 0.0, .10, .06)
    look = [looking(k / HZ) for k in range(round(LOOK_S * HZ) + 1)]
    W = Walk(M)
    walk = carried(M, [W.pose(k) for k in range(W.n)], W.cm["length"] / W.n, True, .15, .03, .065)
    first, plain = stand[0], standing(0.0)
    for p in look:                                         # with the give of the loop's first pose, so that both begin in it to the hair
        p["lie"] = first["lie"]
        add(p, **{b: np.subtract(first[b], plain[b]) for b in ("shoulder_l", "shoulder_r")})
    return {"Hold_Infant": (stand, LOOP_S, True, None), "Hold_Infant_Walk": (walk, W.cm["length"], True, W.cm), "Hold_Infant_Look": (look, LOOK_S, False, None)}


def main() -> None:
    M = Mother()
    M.pose(base())                                         # sets how the forearm lies on the bundle
    where, axes, _ = bundle_on_forearm(M)
    q = quat(axes)
    out = {name: clip(M, *job) for name, job in make(M).items()}
    for name, c in out.items():
        print(name, c["length"], "s,", len(c["pelvis"]), "keys,", sum(len(v) > 1 for v in c["rot"].values()), "bones move")
    print("the infant on lowerarm_l: at", np.round(where, 4).tolist(), "turned", np.round(q, 4).tolist(), "(w x y z)")
    data = {"infant_on_lowerarm_l": {"at": np.round(where, 5).tolist(), "turn": np.round(q, 5).tolist()}, "clips": out}
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, separators=(",", ":"))
        f.write("\n")


if __name__ == "__main__":
    main()
