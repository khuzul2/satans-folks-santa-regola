"""The two who carry a wrapped dead between them: the clips <act>_Head and <act>_Feet of villager_burial.json (part of burial_clips.py).

The dead leads: its way through each act is keyed in the pair's frame (on the ground under its middle, its head to -Z, feet first is +Z), both men's
hands are solved to its linen, their feet to where they stand, and hips and trunk give what both need. Each man's own way (`root`) is keyed in the
same frame; a clip holds what he does against that, and the game moves his body along it (scenes/props/burial/burial_pair.gd).
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter1d

from burial_rig import FIST, HOOK, HZ, LOOSE, SOLE, Keys, Man, against, even, heel_up, lag, rigid
from hold_infant_clips import RECORDED, WALK, matrix
from seat_clips import X, Y, Z, about, soft, unit

REST = .13                                                 # the dead's middle over the ground it lies on
SHOULDERS = {"l": (.205, -.060, -.60), "r": (-.205, -.060, -.60)}                                  # WrappedDead.HOLD_HEAD, of the man behind its head
ANKLES = {"l": (.085, -.005, .86), "r": (-.085, -.005, .86)}                                       # ...HOLD_FEET, of the man who has his back to it
ALONG = (0, 0, 1.0)


def bell(t: float, a: float, b: float) -> float:
    return float(np.sin(np.pi * np.clip((t - a) / (b - a), 0, 1)))


def ease(t: float, a: float, b: float) -> float:
    return float(soft((t - a) / (b - a)))


def mix(a: dict, b: dict, w: float) -> dict:
    return {f: tuple(np.array(a[f], float) * (1 - w) + np.array(b[f], float) * w) for f in a}


class Dead:
    """Its place and turn at `t`: keys (t, x, y, z, head up, turned left, rolled to +X, hanging through)."""

    def __init__(self, length: float, loops: bool, *rows) -> None:
        self.k = Keys(length, loops, at=[(r[0], r[1:4]) for r in rows], turn=[(r[0], r[4:7]) for r in rows], sag=[(r[0], r[7]) for r in rows])

    def __call__(self, t: float) -> tuple:
        up, left, roll = self.k("turn", t)
        return self.k("at", t), about(Y, left) @ about(X, up) @ about(Z, -roll), self.k("sag", t)


class Way:
    """Where a man stands and looks: keys (t, x, z, yaw to the left; 0 looks along +Z). And his feet: they stay where they were put until they step."""
    WIDE, BACK, OUT = .125, -.03, 12

    def __init__(self, length: float, *rows, wide: float = WIDE, stand: dict | None = None) -> None:
        self.k = Keys(length, False, at=[(r[0], r[1:4]) for r in rows])
        self.wide = wide
        self.put = {s: [(0.0, 0.0, *(stand[s] if stand else self.home(s, 0.0)))] for s in "lr"}

    def __call__(self, t: float) -> tuple:
        x, z, yaw = self.k("at", t)
        return np.array([x, 0, z]), about(Y, yaw), yaw

    def home(self, s: str, t: float, ahead: float = 0.0, wide: float = 0.0) -> tuple:
        """Where a foot belongs that stands under him at `t`: (x, z, yaw), and where he is then (x, z)."""
        m = 1 if s == "l" else -1
        O, R, yaw = self(t)
        q = O + R @ np.array([m * (self.wide + wide), 0, self.BACK + ahead])
        return q[0], q[2], yaw + m * self.OUT, O[0], O[2]

    def step(self, s: str, a: float, b: float, to: tuple) -> "Way":
        self.put[s].append((a, b, *to))
        return self

    def foot(self, s: str, t: float, lift: float = .07) -> tuple:
        """(ankle in his own frame, toes out, heel up, how far it stands behind him)."""
        m = 1 if s == "l" else -1
        steps = self.put[s]
        meant = lambda i: np.array(steps[i][5:7] if len(steps[i]) > 5 else [self(steps[i][1] if i + 1 < len(steps) else self.k.length)[0][q] for q in (0, 2)])
        at, of, high, heel = np.array(steps[0][2:5]), meant(0), 0.0, 0.0
        for i, (a, b, *to) in enumerate(steps[1:], 1):
            if t >= a:
                w = ease(t, a + .14 * (b - a), b - .06 * (b - a))      # up before it goes, down after it has come
                far = np.hypot(to[0] - at[0], to[1] - at[1])
                turn = (to[2] - at[2] + 180) % 360 - 180
                at, of = at + (np.array([to[0], to[1], at[2] + turn]) - at) * w, of + (meant(i) - of) * w
                high = lift * bell(t, a, b)
                heel = 24 * bell(t, a - .10, a + .65 * (b - a)) * min(far / .25 + abs(turn) / 90, 1)
        O, R, yaw = self(t)
        q = R.T @ (np.array([at[0], SOLE + high, at[1]]) - O)
        out = (at[2] - yaw + 180) % 360 - 180
        return q + heel_up(heel, out), m * out, heel, R.T @ (np.array([of[0], 0, of[1]]) - O)


class Bearer:
    """One man through one act. `holds`: per hand the keys of where on the dead it holds, in the dead's frame; `free`: where the hand is when it does
    not, in his own; `firm`: how much of the first."""

    def __init__(self, way: Way, body: Keys, holds: dict, free: dict, firm: dict, elbows: dict | None = None, fist: dict | None = None) -> None:
        self.way, self.body, self.holds, self.free, self.firm, self.fist = way, body, holds, free, firm, fist or {}
        self.elbows = elbows or {"l": (.8, -.6, -.5), "r": (-.8, -.6, -.5)}

    def pose(self, t: float, dead: tuple) -> dict:
        O, R, _ = self.way(t)
        k = self.body
        p = {"hips": k("hips", t), "pelvis": k("pelvis", t), "chest": k("chest", t), "head": k("head", t)}
        at, turn = R.T @ (dead[0] - O), R.T @ dead[1]
        for s in "lr":
            q, out, heel, _ = self.way.foot(s, t)
            extra = k("heel_" + s, t) if "heel_" + s in k.f else 0.0
            turn_ = out if s == "l" else -out
            p["foot_" + s] = (q + heel_up(heel + extra, turn_) - heel_up(heel, turn_), out, heel + extra, 0)
            w = float(np.clip(self.firm[s](t), 0, 1))
            spot = at + turn @ self.holds[s]("at", t)
            free = self.free[s](t)
            along = unit(turn @ np.array(ALONG)) * w + unit(free[3:6]) * (1 - w)
            idle = mix(LOOSE, FIST, float(self.fist[s](t))) if s in self.fist else LOOSE
            p["hold_" + s] = (spot * w + free[:3] * (1 - w), along, 1, mix(idle, HOOK, w), X)
            p["elbow_" + s] = self.elbows[s]
        return p


def still(at) -> Keys:
    return Keys(1.0, False, at=[(0, at)])


def ramp(*keys):
    k = Keys(keys[-1][0], False, w=list(keys))
    return lambda t: k("w", t)


def path(*keys):
    k = Keys(keys[-1][0], False, p=list(keys))
    return lambda t: k("p", t)


HANG = {"l": (.27, .74, .10, 0, .15, 1), "r": (-.27, .74, .10, 0, .15, 1)}      # an idle hand beside the thigh, and the way its fist would point


def made(M: Man, name: str, T: float, loops: bool, dead: Dead, men: dict, marks: dict, extra: dict | None = None) -> list[tuple]:
    """Both men's (clip name, clip, tables)."""
    n = round(T * HZ)
    times = [i * T / n for i in range(n if loops else n + 1)]
    lying = [dead(t) for t in times]
    out = []
    for end, man in men.items():
        poses = [man.pose(t, d) for t, d in zip(times, lying)]
        frames = M.frames(M.settle(poses, loops, "%s_%s" % (name, end)), loops)
        ways = [man.way(t) for t in times]
        where = [(R.T @ (d[0] - O), R.T @ d[1]) for (O, R, _), d in zip(ways, lying)]
        rows = lambda v: v + v[:1] if loops else v
        table = {"dead": [r + [round(d[2], 4)] for r, d in zip(even([rigid(d[0], d[1]) for d in rows(lying)]), rows(lying))],
                 "place": [[round(float(v), 4) for v in (ways[0][0][0], ways[0][0][2], ways[0][2])]]}
        for s in "rl":
            grip = even([against(at["hand_" + s], D["hand_" + s], *w) for (D, at), w in zip(frames, rows(where))])
            table["hand_" + s] = [r + [round(float(np.clip(man.firm[s](t), 0, 1)), 4)] for r, t in zip(grip, rows(times))]
        if not loops:
            O0, R0, yaw0 = ways[0]
            table["lag"] = [lag(man.way.foot(s, t)[3] for s in "lr") for t in times]
            table["root"] = [[round(float(v), 4) for v in (*(R0.T @ (O - O0)), yaw - yaw0)] for O, _, yaw in ways]
        table |= {k: v for k, v in (extra or {}).items()}
        clip = M.clip(frames, T, loops, marks)
        out.append(("%s_%s" % (name, end), clip, table))
    return out


# --------------------------------------------------------------------------------------------------------------------------- carry
CARRY_S, CARRY_MPS, CLEARS = 1.10, .95, .016
HEAD_Z, FEET_Z, HIGH = -1.08, 1.15, .945                   # where the two stand, and how high the dead's middle is carried


class Gait:
    """The recorded walk's feet with shorter steps: ankles, their tilt, and how the hips go about their mean."""

    def __init__(self, M: Man, speed: float) -> None:
        cm = json.loads(RECORDED.read_text(encoding="utf-8"))["clips"][WALK]
        n = len(cm["pelvis"]) - 1
        key = lambda b, k: matrix(cm["rot"][b][k if len(cm["rot"][b]) > 1 else 0])
        norm = {b: r / np.cbrt(np.linalg.det(r)) for b, r in M.rest.items()}
        root = np.linalg.inv(M.G["ibm"][M.G["bones"].index("root")])
        h = M.head
        share = speed * CARRY_S / (cm["speed"] * cm["length"])
        self.n, self.hips, self.foot = n, [], {"l": [], "r": []}
        for k in range(n):
            hip = (root @ np.append(cm["pelvis"][k], 1))[:3]
            self.hips.append(hip)
            up = norm["root"] @ key("pelvis", k)
            for s in "lr":
                W, at, last, L = up, hip, "pelvis", up @ norm["pelvis"].T
                for b in ("thigh_" + s, "calf_" + s, "foot_" + s):
                    at = at + L @ (h[b] - h[last])
                    W = W @ key(b, k)
                    L, last = W @ norm[b].T, b
                toe = L @ Z
                self.foot[s].append((at, np.degrees(np.arctan2(toe[0], toe[2])), -np.degrees(np.arcsin(np.clip(toe[1], -1, 1)))))
        self.hips = np.array(self.hips)
        self.mean = self.hips.mean(0)
        dt = CARRY_S / n
        for s in "lr":
            raw = self.foot[s]
            flat = [k for k in range(n) if abs(raw[k][2]) < 4 and abs(raw[k][0][2] - self.mean[2]) < .12]
            stands = np.mean([raw[k][0][1] for k in flat])
            rows = []
            for q, out, heel in raw:
                heel *= .85 if heel > 0 else .55
                least = SOLE * np.cos(np.radians(heel)) + (.13 if heel > 0 else -.055) * np.sin(np.radians(heel))      # on the ball or on the heel
                rows.append([q[0] * 1.10, max(SOLE + (q[1] - stands) * .9, least), (q[2] - self.mean[2]) * share, out, heel])
            first = min(k for k in range(n) if abs(raw[k][2]) < 4 and raw[k][0][2] > self.mean[2] and raw[(k + 2) % n][0][2] < raw[k][0][2])
            for k in range(1, 4):                          # from the heel's touch on it stays where it is
                rows[(first - k) % n][2] = max(rows[(first - k) % n][2], rows[first][2] + speed * dt * k)
            z = np.array([r[2] for r in rows])
            goes = (np.roll(z, -1) - np.roll(z, 1)) / (2 * dt) + speed      # over the ground: a foot on its way forward clears it by a finger's breadth
            for r, v in zip(rows, soft(goes / speed)):
                r[1] += CLEARS * v
            stays = 1 - soft(goes / (.6 * speed))          # and one that has come down does not go to the side: it is brought there on its way
            x = float(np.average([r[0] for r in rows], weights=stays))
            for r, v in zip(rows, np.maximum(stays, soft(1.5 * gaussian_filter1d(stays, 2.5, mode="wrap")))):
                r[0] += (x - r[0]) * v
            self.foot[s] = [(np.array(r[:3]), r[3], r[4]) for r in rows]

    def at(self, rows, u: float):
        a = (u % 1.0) * self.n
        i, w = int(a) % self.n, a - int(a)
        return rows[i] * (1 - w) + rows[(i + 1) % self.n] * w

    def __call__(self, u: float) -> dict:
        d = (self.at(self.hips, u) - self.mean) * [.9, .8, .4]
        out = {"sway": d}
        for s, m in (("l", 1), ("r", -1)):
            rows = np.array([[*q, o, e] for q, o, e in self.foot[s]])
            v = self.at(rows, u)
            out["foot_" + s] = (v[:3], m * v[3], v[4], 0)
        return out


class Walker(Bearer):
    """Carries on level ground: the walk's feet, hips and trunk about how he stands under the load."""

    def __init__(self, gait: Gait, z: float, stands: dict, holds: dict, elbows: dict) -> None:
        super().__init__(Way(CARRY_S, (0, 0, z, 0), (CARRY_S, 0, z, 0)), None, {s: still(v) for s, v in holds.items()}, None, {s: (lambda t: 1.0) for s in "lr"}, elbows)
        self.gait, self.stands = gait, stands

    def pose(self, t: float, dead: tuple) -> dict:
        g, p = self.gait(t / CARRY_S), dict(self.stands)
        d = g["sway"]
        roll = d[0] / .02                                   # over the leg that stands
        p["hips"] = np.array(p["hips"]) + d
        p["pelvis"] = np.array(p["pelvis"], float) + [0, 0, 1.2 * roll]
        p["chest"] = np.array(p["chest"], float) + [-25 * d[1], 0, -1.5 * roll]
        O, R, _ = self.way(0)
        for s in "lr":
            p["foot_" + s] = g["foot_" + s]
            p["hold_" + s] = (dead[0] + dead[1] @ self.holds[s]("at", 0) - O, dead[1] @ np.array(ALONG), 1, HOOK, X)
            p["elbow_" + s] = self.elbows[s]
        return p


STAND_HEAD = {"hips": (0, .895, -.09), "pelvis": (12, 0, 0), "chest": (21, 0, 0), "head": (8, 0, 0), "shoulder_l": (-4, 4), "shoulder_r": (-4, 4)}
STAND_FEET = {"hips": (0, .905, .03), "pelvis": (6, 0, 0), "chest": (7, 0, 0), "head": (4, 0, 0), "shoulder_l": (-4, -10), "shoulder_r": (-4, -10)}
ELBOWS_HEAD = {"l": (.9, -.5, -.5), "r": (-.9, -.5, -.5)}
ELBOWS_FEET = {"l": (.8, -.2, -.8), "r": (-.8, -.2, -.8)}


def carry(M: Man) -> list[tuple]:
    g = Gait(M, CARRY_MPS)
    rows = []
    for i in range(12):                                    # the load comes a little after the hips and less than they do
        t = i / 12 * CARRY_S
        d = g(t / CARRY_S - .07)["sway"]
        rows.append((t, .45 * d[0], HIGH + .55 * d[1], .3 * d[2], 1.0, 0, 30 * d[0], .92 + 6 * -d[1]))
    dead = Dead(CARRY_S, True, *rows)
    men = {"Head": Walker(g, HEAD_Z, STAND_HEAD, SHOULDERS, ELBOWS_HEAD), "Feet": Walker(g, FEET_Z, STAND_FEET, ANKLES, ELBOWS_FEET)}
    return made(M, "Carry", CARRY_S, True, dead, men, {})


# ---------------------------------------------------------------------------------------------------------------------------- lift
def hands(*keys) -> Keys:
    """Where on the dead a hand holds: keys (t, x, y, z) in the dead's frame."""
    return Keys(max(keys[-1][0], .1), False, at=[(k[0], k[1:]) for k in keys])


FRONT = {"l": (-.085, -.005, .86), "r": (.085, -.005, .86)}                                        # the ankles for one who faces the dead
LIFT_S = 4.0


def lift(M: Man) -> list[tuple]:
    """Both squat, take hold, and lift from the legs; then the one at the feet turns about under the load, his left hand beneath both ankles, and
    takes them again behind him: so they go."""
    T = LIFT_S
    dead = Dead(T, False, (0, 0, REST, 0, 0, 0, 0, 0), (1.25, 0, REST, 0, 0, 0, 0, 0), (1.42, 0, .15, 0, 1.5, 0, 0, .35), (1.95, .0, .62, .0, 2, 0, 0, .9), (2.35, 0, .91, 0, 1, 0, 0, 1), (2.55, 0, .93, 0, 1.0, 0, 0, .95),
                (3.0, 0, .915, .01, 2.6, 0, 1.5, 1), (3.5, 0, .935, 0, 1.4, 0, 0, .95), (T, 0, HIGH, 0, 1.0, 0, 0, .92))
    way = Way(T, (0, 0, HEAD_Z, 0), (T, 0, HEAD_Z, 0), wide=.155)
    way.step("l", 2.50, 2.78, way.home("l", 0, .05, -.03)).step("r", 2.95, 3.25, way.home("r", 0, -.05, -.03))
    k = Keys(T, False,
             hips=[(0, (0, .93, -.02)), (.30, (0, .90, -.06)), (.85, (0, .46, -.24)), (1.10, (0, .42, -.25)), (1.30, (0, .43, -.26)), (1.55, (0, .57, -.24)), (1.95, (0, .80, -.18)), (2.35, (0, .89, -.12)), (2.7, (.03, .885, -.11)), (3.1, (-.02, .885, -.11)), (T, (0, .895, -.09))],
             pelvis=[(0, (2, 0, 0)), (.35, (16, 0, 0)), (.90, (44, 0, 0)), (1.30, (46, 0, 0)), (1.65, (47, 0, 0)), (2.0, (34, 0, 0)), (2.4, (15, 0, 0)), (T, (12, 0, 0))],
             chest=[(0, (5, 0, 0)), (.35, (24, 0, 0)), (.90, (62, 0, 0)), (1.30, (63, 0, 0)), (1.65, (60, 0, 0)), (2.0, (46, 0, 0)), (2.4, (22, 0, 0)), (T, (21, 0, 0))],
             head=[(0, (16, 0, 0)), (.5, (38, 0, 0)), (1.1, (52, 0, 0)), (1.65, (30, 0, 0)), (2.4, (6, 0, 0)), (T, (8, 0, 0))],
             heel_l=[(0, 0), (.45, 0), (.95, 14), (1.35, 13), (1.85, 0), (T, 0)], heel_r=[(0, 0), (.45, 0), (.95, 24), (1.35, 22), (1.85, 0), (T, 0)])
    on = ramp((0, 0), (.45, 0), (1.05, 1), (T, 1))
    head = Bearer(way, k, {s: still(v) for s, v in SHOULDERS.items()}, {s: path((0, HANG[s]), (.55, (HANG[s][0], .55, .20, 0, .15, 1)), (1.0, (HANG[s][0], .16, .40, 0, 0, 1)), (T, HANG[s])) for s in "lr"}, {"l": on, "r": on}, ELBOWS_HEAD)

    way = Way(T, (0, 0, 1.33, 180), (2.30, 0, 1.33, 180), (2.62, .045, 1.32, 122), (2.95, .06, 1.28, 58), (3.25, .02, 1.21, 8), (3.45, 0, FEET_Z, 0), (T, 0, FEET_Z, 0), wide=.145)
    way.step("r", 2.28, 2.62, way.home("r", 2.72)).step("l", 2.60, 2.94, way.home("l", 3.05)).step("r", 2.92, 3.24, way.home("r", T, .03)).step("l", 3.28, 3.52, way.home("l", T, .0))
    k = Keys(T, False,
             hips=[(0, (0, .93, -.02)), (.30, (0, .90, -.06)), (.90, (0, .44, -.24)), (1.30, (0, .42, -.25)), (1.60, (0, .58, -.23)), (1.98, (0, .82, -.15)), (2.35, (.0, .90, -.08)), (2.62, (.02, .895, -.03)), (3.0, (-.01, .885, .0)), (3.4, (0, .895, .03)), (T, (0, .905, .03))],
             pelvis=[(0, (2, 0, 0)), (.35, (16, 0, 0)), (.90, (42, 0, 0)), (1.30, (44, 0, 0)), (1.65, (44, 0, 0)), (2.0, (30, 0, 0)), (2.4, (12, 0, 0)), (3.0, (5, 0, -4)), (T, (6, 0, 0))],
             chest=[(0, (5, 0, 0)), (.35, (24, 0, 0)), (.90, (58, 0, 0)), (1.30, (58, 0, 0)), (1.65, (55, 0, 0)), (2.0, (40, 0, 0)), (2.4, (17, 0, 0)), (2.7, (12, 18, -4)), (3.0, (10, 22, -8)), (3.4, (8, 6, -2)), (T, (7, 0, 0))],
             head=[(0, (16, 0, 0)), (.5, (38, 0, 0)), (1.1, (50, 0, 0)), (1.65, (28, 0, 0)), (2.3, (16, 0, 0)), (2.7, (14, 34, 0)), (3.1, (12, 20, 0)), (T, (4, 0, 0))],
             heel_l=[(0, 0), (.45, 0), (.95, 22), (1.35, 20), (1.85, 0), (T, 0)], heel_r=[(0, 0), (.45, 0), (.95, 14), (1.35, 13), (1.85, 0), (T, 0)])
    left = hands((0, *FRONT["l"]), (2.10, *FRONT["l"]), (2.45, .0, -.055, .81), (3.05, .03, -.050, .81), (3.40, *ANKLES["l"]), (T, *ANKLES["l"]))
    right = hands((0, *FRONT["r"]), (2.20, *FRONT["r"]), (2.75, .20, -.02, .98), (3.05, -.16, -.03, .98), (3.40, *ANKLES["r"]), (T, *ANKLES["r"]))
    off = ramp((0, 0), (.45, 0), (1.05, 1), (2.22, 1), (2.50, 0), (3.02, 0), (3.42, 1), (T, 1))
    low = lambda s: path((0, HANG[s]), (.55, (HANG[s][0] * .9, .55, .20, 0, .15, 1)), (1.0, (HANG[s][0] * .6, .20, .40, 0, 0, 1)), (2.2, (HANG[s][0], .85, .22, 0, 0, 1)), (2.7, (HANG[s][0] * 1.1, .86, .10, 0, 0, 1)), (3.0, (HANG[s][0] * 1.0, .84, -.10, 0, 0, 1)), (T, HANG[s]))
    feet = Bearer(way, k, {"l": left, "r": right}, {s: low(s) for s in "lr"}, {"l": on, "r": off}, ELBOWS_FEET)
    return made(M, "Lift", T, False, dead, {"Head": head, "Feet": feet}, {})


# --------------------------------------------------------------------------------------------------------------------------- swing
SWING_S, RELEASE = 6.2, 4.10


def swing(M: Man) -> list[tuple]:
    """The grave is on +X. The one at the feet turns about to it, both take a wide stand; they swing the dead back and forth twice, the second time
    with all their weight, and let go at RELEASE."""
    T, G = SWING_S, RELEASE
    dead = Dead(T, False, (0, 0, HIGH, 0, 1, 0, 0, .92), (.5, 0, .92, 0, 2.4, 0, 1, 1), (1.0, -.01, .90, 0, 2.0, 0, 0, 1), (1.45, .0, .86, 0, 1, 0, 0, 1), (1.62, -.02, .855, 0, 0, 0, 0, 1), (2.05, -.24, .905, 0, 0, 0, -9, 1), (2.42, .05, .815, 0, 0, 0, 3, 1),
                (2.78, .34, .925, 0, 0, 0, 13, 1), (2.90, .345, .93, 0, 0, 0, 13, 1), (3.28, .0, .81, 0, 0, 0, -2, 1), (3.62, -.30, .93, 0, 0, 0, -13, 1), (3.72, -.305, .935, 0, 0, 0, -13, 1), (3.95, -.07, .83, 0, 0, 0, 0, 1), (G, .27, .93, 0, 0, 0, 13, 1),
                (G + .12, .47, 1.06, 0, 0, 0, 16, .8), (T, .47, 1.06, 0, 0, 0, 16, .8))
    sway = [(1.62, 0), (2.05, -1), (2.42, .1), (2.82, 1), (3.28, 0), (3.66, -1.25), (3.95, .2), (G + .06, 1.7), (G + .30, 1.75), (5.1, .5), (5.7, 0)]      # their weight: over the hind foot, over the one at the grave

    def hips(first, y, z, m):
        """`m`: +1 when the grave is on his left."""
        return first + [(t, (m * .085 * w, y - .035 * abs(w) + (.03 if t > G else 0), z + .02 * w)) for t, w in sway]

    # behind the head: a quarter turn to the grave, the left foot toward it
    way = Way(T, (0, 0, HEAD_Z, 0), (.35, 0, HEAD_Z, 0), (1.35, -.12, HEAD_Z - .02, 30), (T, -.12, HEAD_Z - .02, 30), wide=.14)
    way.step("l", .45, .82, (.20, HEAD_Z + .09, 48)).step("r", .90, 1.28, (-.30, HEAD_Z - .14, 10))
    k = Keys(T, False,
             hips=hips([(0, (0, .895, -.09)), (.5, (-.03, .885, -.09)), (1.0, (.03, .87, -.10))], .86, -.11, 1),
             pelvis=[(0, (12, 0, 0)), (1.4, (15, 0, 0)), (2.05, (18, -9, 0)), (2.82, (12, 10, 0)), (3.66, (20, -13, 0)), (G + .08, (7, 20, 0)), (4.6, (6, 18, 0)), (5.6, (4, 6, 0)), (T, (3, 4, 0))],
             chest=[(0, (21, 0, 0)), (1.4, (24, -6, 0)), (2.05, (30, -24, 0)), (2.82, (17, 18, 0)), (3.66, (32, -32, 0)), (G + .08, (7, 34, 0)), (4.5, (10, 32, 0)), (5.4, (14, 12, 0)), (T, (10, 8, 0))],
             head=[(0, (8, 0, 0)), (.8, (14, 14, 0)), (1.6, (22, -4, 0)), (2.82, (14, 22, 0)), (3.62, (22, -16, 0)), (G, (8, 38, 0)), (4.6, (30, 44, 0)), (T, (34, 40, 0))],
             heel_l=[(0, 0), (T, 0)], heel_r=[(0, 0), (3.80, 0), (G + .08, 26), (4.6, 20), (5.3, 0), (T, 0)])
    go = ramp((0, 1), (G, 1), (G + .10, 0), (T, 0))
    thrown = lambda s, x, y, z: path((0, (x, y, z, 0, 0, 1)), (G, (x, y, z, 0, 0, 1)), (G + .22, (x * 1.15 + .10, y + .16, z + .02, .3, .2, 1)), (4.8, (HANG[s][0] * 1.05, .90, .28, 0, .1, 1)), (5.5, HANG[s]), (T, HANG[s]))
    head = Bearer(way, k, {s: still(v) for s, v in SHOULDERS.items()}, {"l": thrown("l", .32, .98, .40), "r": thrown("r", .05, .98, .50)}, {s: go for s in "lr"}, ELBOWS_HEAD)

    # at the feet: about to his left, the left hand keeps the ankles until the right has the heels; then the grave is on his right
    way = Way(T, (0, 0, FEET_Z, 0), (.12, 0, FEET_Z, 0), (.45, -.02, 1.21, 45), (.80, -.10, 1.27, 105), (1.15, -.17, 1.29, 146), (1.40, -.18, 1.29, 150), (T, -.18, 1.29, 150), wide=.14)
    way.step("l", .10, .42, way.home("l", .55)).step("r", .40, .78, (.13, 1.24, 128)).step("l", .80, 1.18, (-.36, 1.38, 168))
    k = Keys(T, False,
             hips=hips([(0, (0, .905, .03)), (.45, (0, .89, .0)), (1.0, (.0, .87, -.08))], .86, -.10, -1),
             pelvis=[(0, (6, 0, 0)), (.5, (7, 0, 4)), (1.4, (14, 0, 0)), (2.05, (18, 9, 0)), (2.82, (12, -10, 0)), (3.66, (20, 13, 0)), (G + .08, (7, -20, 0)), (4.6, (6, -18, 0)), (5.6, (4, -6, 0)), (T, (3, -4, 0))],
             chest=[(0, (7, 0, 0)), (.4, (9, 14, -4)), (.8, (14, 10, -4)), (1.4, (24, 4, 0)), (2.05, (30, 24, 0)), (2.82, (17, -18, 0)), (3.66, (32, 32, 0)), (G + .08, (7, -34, 0)), (4.5, (10, -32, 0)), (5.4, (14, -12, 0)), (T, (10, -8, 0))],
             head=[(0, (4, 0, 0)), (.35, (12, 40, 0)), (.9, (18, 16, 0)), (1.6, (22, 4, 0)), (2.82, (14, -22, 0)), (3.62, (22, 16, 0)), (G, (8, -38, 0)), (4.6, (30, -44, 0)), (T, (34, -40, 0))],
             heel_l=[(0, 0), (3.80, 0), (G + .08, 26), (4.6, 20), (5.3, 0), (T, 0)], heel_r=[(0, 0), (T, 0)])
    left = hands((0, *ANKLES["l"]), (.45, .03, -.05, .81), (1.02, .0, -.055, .81), (1.32, -.045, -.075, .70), (T, -.045, -.075, .70))
    right = hands((0, *ANKLES["r"]), (.22, -.12, -.01, .92), (.62, .18, .01, 1.0), (.95, .05, .045, .89), (T, .05, .045, .89))
    off = ramp((0, 1), (.10, 1), (.30, 0), (.68, 0), (.98, 1), (G, 1), (G + .10, 0), (T, 0))
    fling = thrown("r", -.32, .98, .40)
    behind = path((0, (-.20, .84, -.20, 0, 0, 1)), (.45, (-.34, .84, .05, 0, 0, 1)), (.75, (-.20, .85, .34, 0, 0, 1)), (.95, (-.05, .85, .40, 0, 0, 1)))
    feet = Bearer(way, k, {"l": left, "r": right}, {"l": thrown("l", -.05, .98, .50), "r": lambda t: behind(t) if t < 2 else fling(t)}, {"l": go, "r": off}, ELBOWS_HEAD | {})
    return made(M, "Swing", T, False, dead, {"Head": head, "Feet": feet}, {"release": RELEASE})


# --------------------------------------------------------------------------------------------------------------------------- lower
LOWER_S, DOWN = 11.8, 9.9
BESIDE = -1.0                                              # they come along the pit on the side without the heap
AT_HEAD, AT_FEET = -1.42, 1.46                             # and stand at its ends
ROPE_Z = .42                                               # the ropes lie under breast and knees
ENDS = {"Head": (.30, .03, -.80), "Feet": (.30, .03, .96)}  # where the ropes' ends lie before they are taken, against the dead on the ground


def lower(M: Man) -> list[tuple]:
    """The frame is the grave's. They lay the dead down beside it on two ropes, take the ropes' ends, lift, go sideways until it hangs over the pit,
    and pay out hand under hand; it is down at DOWN, and they draw the ropes up."""
    T, x = LOWER_S, BESIDE
    pays = 5
    deep = [(6.75 + (DOWN - 6.75) * (i + f) / pays, .40 + (-1.35 - .40) * (i + g) / pays) for i in range(pays) for f, g in ((.0, .0), (.55, .85))]
    dead = Dead(T, False, (0, x, HIGH, 0, 1, 0, 0, .92), (.5, x, .92, 0, 2.4, 0, 0, 1), (1.3, x, .92, 0, 1, 0, 0, 1), (1.75, x, .74, 0, 0, 0, 0, 1), (2.35, x, .17, 0, 1, 0, 0, .4), (2.50, x, REST, 0, 0, 0, 0, 0), (3.95, x, REST, 0, 0, 0, 0, 0),
                (4.15, x, .17, 0, 0, 0, 0, .3), (4.65, x + .01, .42, 0, 0, 0, 0, .7), (5.05, x + .10, .41, 0, 0, 0, -3, .7), (5.50, x + .47, .43, 0, 0, 0, 2, .7), (5.95, x + .66, .41, 0, 0, 0, -2, .7), (6.40, .03, .42, 0, 0, 0, 2, .7),
                *[(t, .01 * (-1) ** i, y, 0, 1.5 * (-1) ** i, 0, 0, .7) for i, (t, y) in enumerate(deep)], (DOWN, 0, -1.35, 0, 0, 0, 0, 0), (T, 0, -1.35, 0, 0, 0, 0, 0))

    def pay(t: float, m: int) -> float:
        """How far a hand is down with the rope: both follow it, one half a turn behind the other."""
        if not 6.75 < t < DOWN:
            return 0.0
        u = ((t - 6.75) / (DOWN - 6.75) * pays + (.5 if m < 0 else 0)) % 1.0
        return (np.sin(np.pi * u) if u < .5 else np.cos(np.pi * (u - .5))) * min((t - 6.75) / .3, (DOWN - t) / .3, 1)

    men = {}
    for end in ("Head", "Feet"):
        face = end == "Head"                               # ...the one who looks along +Z, with the pit on his left
        lead, other, m = ("l", "r", 1) if face else ("r", "l", -1)
        z = AT_HEAD if face else AT_FEET
        if face:
            way = Way(T, (0, x, HEAD_Z, 0), (3.40, x, HEAD_Z, 0), (4.20, x, z, 0), (4.65, x, z, 0), (5.45, x + .48, z, 0), (5.70, x + .55, z, 0), (6.45, 0, z, 0), (T, 0, z, 0), wide=.15)
            way.step("r", 3.40, 3.74, way.home("r", 4.4, -.03)).step("l", 3.78, 4.12, way.home("l", 4.4, .06))
        else:
            way = Way(T, (0, x, FEET_Z, 0), (.10, x, FEET_Z, 0), (.45, x + .02, 1.21, 58), (.80, x + .04, 1.29, 122), (1.15, x, 1.33, 176), (1.30, x, 1.33, 180), (3.45, x, 1.33, 180), (4.15, x, z, 180), (4.65, x, z, 180), (5.45, x + .48, z, 180), (5.70, x + .55, z, 180),
                      (6.45, 0, z, 180), (T, 0, z, 180), wide=.15)
            way.step("l", .10, .42, way.home("l", .60)).step("r", .40, .76, way.home("r", 1.4, .04)).step("l", .80, 1.14, way.home("l", 1.4, -.04))
            way.step("l", 3.42, 3.74, way.home("l", 4.4, -.03)).step("r", 3.78, 4.12, way.home("r", 4.4, .06))
        way.step(lead, 4.70, 5.05, way.home(lead, 5.50, .03)).step(other, 5.08, 5.42, way.home(other, 5.62, -.02)).step(lead, 5.52, 5.86, way.home(lead, 7.0, .05)).step(other, 5.92, 6.28, way.home(other, 7.0, -.05))
        first = [(0, (0, .895, -.09))] if face else [(0, (0, .905, .03)), (.45, (0, .89, .0))]
        k = Keys(T, False,
                 hips=first + [(1.30, (0, .89, -.09)), (1.70, (0, .80, -.18)), (2.10, (0, .56, -.24)), (2.45, (0, .44, -.25)), (2.80, (0, .45, -.24)), (3.30, (0, .46, -.24)), (3.75, (0, .74, -.24)), (4.15, (0, .84, -.22)), (4.65, (0, .885, -.17)),
                               (5.05, (m * .03, .87, -.16)), (5.45, (-m * .02, .885, -.16)), (5.85, (m * .03, .87, -.16)), (6.45, (0, .885, -.17)), (7.5, (0, .86, -.21)), (9.0, (0, .82, -.24)), (DOWN, (0, .80, -.25)), (10.5, (0, .84, -.18)), (11.3, (0, .91, -.07)), (T, (0, .92, -.04))],
                 pelvis=[(0, STAND_HEAD["pelvis"] if face else STAND_FEET["pelvis"]), (1.30, (13, 0, 0)), (1.70, (30, 0, 0)), (2.45, (44, 0, 0)), (3.30, (42, 0, 0)), (3.80, (32, 0, 0)), (4.65, (8, 0, 0)), (6.45, (8, 0, 0)), (7.5, (15, 0, 0)), (9.0, (25, 0, 0)), (DOWN, (29, 0, 0)), (10.5, (22, 0, 0)), (11.3, (8, 0, 0)), (T, (4, 0, 0))],
                 chest=[(0, STAND_HEAD["chest"] if face else STAND_FEET["chest"]), (.5, (18, 0 if face else 14, 0)), (1.30, (22, 0, 0)), (1.70, (42, 0, 0)), (2.45, (60, 0, 0)), (3.30, (56, 0, 0)), (3.80, (42, 0, 0)), (4.65, (12, 0, 0)), (5.1, (12, m * 6, 0)), (6.45, (12, 0, 0)), (7.5, (24, 0, 0)), (9.0, (38, 0, 0)),
                        (DOWN, (44, 0, 0)), (10.5, (36, 0, 0)), (11.3, (16, 0, 0)), (T, (11, 0, 0))],
                 head=[(0, (7, 0, 0)), (.5, (12, 0 if face else 30, 0)), (1.3, (24, 0, 0)), (2.1, (44, 0, 0)), (3.1, (48, 0, 0)), (3.9, (30, 0, 0)), (4.65, (22, m * 10, 0)), (5.4, (26, m * 22, 0)), (6.4, (28, 0, 0)), (7.5, (40, 0, 0)), (9.0, (52, 0, 0)), (10.3, (54, 0, 0)), (11.3, (38, 0, 0)), (T, (34, 0, 0))],
                 heel_l=[(0, 0), (1.80, 0), (2.35, 20 if not face else 14), (3.25, 18 if not face else 13), (3.60, 0), (T, 0)], heel_r=[(0, 0), (1.80, 0), (2.35, 14 if not face else 22), (3.25, 13 if not face else 20), (3.60, 0), (T, 0)])
        out = np.array(ENDS[end])
        O, R, _ = way(3.0)

        def rope(s: str, end=end, out=out, O=O, R=R):
            """The hand at its rope's end: down to it, up with it, and paying out."""
            h = 1 if s == "l" else -1
            lies = R.T @ (out * [h * (1 if end == "Head" else -1), 1, 1] + [x, 0, 0] - O)
            p = path((0, (h * .2, .9, .2, 0, .5, -.85)), (2.55, (h * .22, .20, .42, 0, .3, -1)), (2.95, (*lies, 0, .15, -1)), (3.30, (*lies, 0, .15, -1)), (3.62, (h * .27, .34, .34, 0, .35, -.9)), (4.0, (h * .21, .60, .30, 0, .35, -.9)), (4.65, (h * .20, .80, .25, 0, .4, -.9)),
                     (6.5, (h * .20, .80, .25, 0, .4, -.9)), (7.5, (h * .18, .82, .28, 0, .6, -.75)), (9.0, (h * .17, .76, .36, 0, .85, -.5)), (DOWN, (h * .17, .74, .40, 0, .9, -.45)),
                     *([(10.25, (h * .22, .80, .36, 0, .8, -.5)), (10.6, (h * .10, .72, .44, 0, .9, -.4)), (10.9, (h * .20, .98, .30, 0, .9, -.4)), (11.2, (h * .16, .86, .34, 0, .8, -.5)), (T, (h * .20, .92, .24, 0, .6, -.6))] if s == "r" else
                       [(10.2, (h * .24, .82, .34, 0, .8, -.5)), (10.55, (-h * .02, .62, .46, 0, .9, -.4)), (10.85, (h * .12, .88, .34, 0, .9, -.4)), (11.15, (h * .02, .74, .42, 0, .9, -.4)), (11.45, (h * .20, .88, .28, 0, .7, -.6)), (T, (h * .23, .86, .22, 0, .5, -.7))]))
            return lambda t: p(t) - np.array([0, .20 * pay(t, h), -.05 * pay(t, h), 0, 0, 0])

        go = ramp((0, 1), (2.45, 1), (2.62, 0), (T, 0))
        if face:
            holds, firm = {s: still(v) for s, v in SHOULDERS.items()}, {s: go for s in "lr"}
            free = {s: rope(s) for s in "lr"}
        else:
            holds = {"l": hands((0, *ANKLES["l"]), (.40, .03, -.05, .81), (1.05, .0, -.055, .81), (1.38, *FRONT["l"]), (T, *FRONT["l"])), "r": hands((0, *ANKLES["r"]), (.22, -.12, -.01, .92), (.70, .20, -.02, .98), (1.05, *FRONT["r"]), (T, *FRONT["r"]))}
            back = ramp((0, 1), (.10, 1), (.30, 0), (.72, 0), (1.05, 1), (2.45, 1), (2.62, 0), (T, 0))
            firm = {"l": go, "r": back}
            behind = path((0, (-.20, .84, -.20, 0, 0, 1)), (.45, (-.34, .84, .05, 0, 0, 1)), (.75, (-.22, .85, .34, 0, 0, 1)), (1.05, (-.09, .88, .42, 0, 0, 1)))
            late = rope("r")
            free = {"l": rope("l"), "r": lambda t, behind=behind, late=late: behind(t) if t < 1.6 else late(t)}
        shut = ramp((0, 0), (2.90, 0), (3.10, 1), (T, 1))
        men[end] = Bearer(way, k, holds, free, firm, ELBOWS_HEAD, {s: shut for s in "lr"})
    n = round(T * HZ)
    held = ramp((0, 0), (3.05, 0), (3.12, 1), (T, 1))
    drawn = ramp((0, 0), (DOWN + .10, 0), (11.35, 1), (T, 1))
    ropes = [[round(held(i / HZ), 4), round(drawn(i / HZ), 4)] for i in range(n + 1)]
    return made(M, "Lower", T, False, dead, men, {"down": DOWN}, {"rope": ropes})


ACTS = {"Lift": lift, "Carry": carry, "Swing": swing, "Lower": lower}
