"""The body that the burial clips (burial_clips.py) are posed on: legs, trunk and arms solved to what they touch. Plain numpy and scipy, no Blender.

Space: the skeleton's, metres on BODY; x to the left, y up, z forward, the origin on the ground under him. All turns are against the T-pose, in the
skeleton's axes, not against the bone before. A pose is what a clip says it is (hips, trunk, feet, what the hands hold); `settle` moves hips and trunk
by the little that hands and feet need to reach, evenly over time.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter1d
from scipy.optimize import least_squares

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hold_infant_clips import Mother  # noqa: E402
from seat_clips import Sitter, X, Y, Z, about, frame, quat, trunk, unit  # noqa: E402

BODY = "en_villager_film"
HZ = 30
SPINE = {"spine_01": .30, "spine_02": .65, "spine_03": 1.0}
SOLE = .086                                                # the ankle over the sole
FIST = {"index": (58, 74, 40, 3), "middle": (64, 78, 42, 0), "ring": (68, 78, 42, -2), "pinky": (72, 74, 40, -5), "thumb": (12, 26, 30, 6)}
LOOSE = {"index": (22, 24, 13, 2), "middle": (27, 27, 15, 1), "ring": (31, 29, 16, -1), "pinky": (34, 30, 16, -4), "thumb": (-10, 14, 10, 4)}
HOOK = {"index": (46, 62, 30, 4), "middle": (50, 66, 32, 0), "ring": (52, 66, 32, -3), "pinky": (54, 62, 30, -6), "thumb": (6, 22, 24, 6)}
FLAT = {"index": (8, 10, 6, 6), "middle": (8, 10, 6, 1), "ring": (8, 10, 6, -4), "pinky": (10, 12, 8, -9), "thumb": (-20, 6, 6, -4)}
THUMB_ROUND = ([.62, -.52, .58], [.72, -.68, .02], [.42, -.80, -.42])      # its three bones round a rod, over the fingers: along the hand, up out of its back, to the thumb's side
THUMB_BESIDE = ([.70, -.30, .64], [.88, -.30, .36], [.93, -.32, .12])       # lying along what the hand holds
BALL = np.array([0, -.071, .143])                          # from the ankle to the ball of the foot, on which a heel rises
PALM_ALONG, PALM_UNDER = .083, .040                        # from the wrist to the middle of what a fist holds: along the hand, out of the palm


class Keys:
    """Channels keyed at their own times: name -> [(t, value), ...]. In a loop the last key is the first one `length` later."""

    def __init__(self, length: float, loops: bool, **tracks) -> None:
        self.f = {}
        for name, keys in tracks.items():
            t = np.array([k[0] for k in keys], float)
            v = np.array([np.ravel(k[1]) for k in keys], float)
            if loops:
                t, v = np.r_[t[-2:] - length, t, t[:2] + length], np.r_[v[-2:], v, v[:2]]
            elif len(t) == 1:
                t, v = np.r_[t, t + 1], np.r_[v, v]
            keep = np.r_[True, np.diff(t) > 1e-6]
            self.f[name] = PchipInterpolator(t[keep], v[keep], axis=0, extrapolate=not loops)
        self.length = length

    def __call__(self, name: str, t: float) -> np.ndarray:
        v = self.f[name](np.clip(t, 0, self.length))
        return v if len(v) > 1 else float(v[0])


def spade_at(tip, yaw: float, tilt: float, roll: float) -> tuple[np.ndarray, np.ndarray]:
    """The spade from its edge: `yaw` to the left, `tilt` 0 upright, 90 level with the grip toward him, `roll` about its shaft. (grip, axes)"""
    R = about(Y, yaw) @ about(X, -tilt) @ about(Y, roll)
    return np.asarray(tip, float) + R[:, 1] * 1.14, R


def on_ball(ball, out: float, heel: float) -> np.ndarray:
    """The ankle over the ball of a foot whose toes point `out` (to his left) and whose heel is `heel` degrees up."""
    return np.asarray(ball, float) - about(Y, out) @ about(X, heel) @ BALL


def heel_up(heel: float, out: float) -> np.ndarray:
    """What the ankle of a standing foot moves by when its heel comes up: the ball stays."""
    return about(Y, out) @ (BALL - about(X, heel) @ BALL)


class Man(Mother):
    def __init__(self, body: str = BODY) -> None:
        super().__init__(body)
        h = self.head
        self.arm_m = {s: (np.linalg.norm(h["lowerarm_" + s] - h["upperarm_" + s]), np.linalg.norm(h["hand_" + s] - h["lowerarm_" + s])) for s in "lr"}
        self.leg_m = {s: (np.linalg.norm(h["calf_" + s] - h["thigh_" + s]), np.linalg.norm(h["foot_" + s] - h["calf_" + s])) for s in "lr"}

    # `p`: hips (place), pelvis, chest, head: (bend, turn, lean) in degrees; foot_l/r: (ankle, toes out, heel up, toe bend); shoulder_l/r: (up, forward);
    # hold_l/r: None, or (place, axis, thumb way, fingers, a line across the axis) for a rod in the fist, or {"wrist":, "hand": 3x3, "fingers":}; elbow_l/r: the way it points
    def trunk_of(self, p: dict) -> tuple[dict, dict]:
        h, D, at = self.head, {"root": np.eye(3)}, {"root": np.zeros(3), "pelvis": np.array(p["hips"], float)}
        low, high, face = (np.array(p[k], float) for k in ("pelvis", "chest", "head"))
        D["pelvis"] = trunk(*low)
        a = "pelvis"
        for b, k in SPINE.items():
            D[b] = trunk(*(low + (high - low) * k))
            at[b] = at[a] + D[a] @ (h[b] - h[a])
            a = b
        for b, k in (("neck_01", .5), ("Head", 1.0)):
            D[b] = trunk(*(high + (face - high) * k))
            at[b] = at[a] + D[a] @ (h[b] - h[a])
            a = b
        for s, m in (("l", 1), ("r", -1)):
            c, u, t = "clavicle_" + s, "upperarm_" + s, "thigh_" + s
            up, forward = p.get("shoulder_" + s, (0, 0))
            at[c] = at["spine_03"] + D["spine_03"] @ (h[c] - h["spine_03"])
            D[c] = D["spine_03"] @ about(Z, m * up) @ about(Y, -m * forward)
            at[u] = at[c] + D[c] @ (h[u] - h[c])
            at[t] = at["pelvis"] + D["pelvis"] @ (h[t] - h["pelvis"])
        return D, at

    def rod(self, s: str, shoulder, hold, pole, phi: float) -> tuple[np.ndarray, np.ndarray, float]:
        """A rod in the fist, the hand turned about it by `phi`: (wrist, turn of the hand, how uneasy the wrist and the arm's length are)."""
        m = 1 if s == "l" else -1
        S, axis, thumb = np.asarray(hold[0], float), unit(hold[1]), hold[2]
        T = axis * thumb
        ref = np.asarray(hold[4], float)                   # turns with what is held, so that `phi` runs on without a jump
        e1 = unit(ref - T * (T @ ref))
        f = np.cos(phi) * e1 + np.sin(phi) * np.cross(T, e1)
        f = np.cos(.30) * f + np.sin(.30) * T
        t = unit(T - f * (T @ f))
        n = m * np.cross(f, t)
        wrist = S - PALM_ALONG * f - PALM_UNDER * n
        l1, l2 = self.arm_m[s]
        el, w = Sitter.bend(shoulder, wrist, np.array([l1, 0, 0]), np.array([l2, 0, 0]), pole)
        v = unit(w - el)
        along, side = v @ f, v @ t                         # a wrist gives twice as far up and down as to its sides
        bend = np.arctan2(abs(v @ n), along) ** 2 + (2 * np.arcsin(np.clip(side, -1, 1))) ** 2
        over = max(np.linalg.norm(wrist - shoulder) - .975 * (l1 + l2), 0)
        return wrist, np.stack([m * f, -n, t], 1), bend + 30 * over

    WAYS = 72

    def grips(self, poses: list[dict], loops: bool) -> None:
        """Chooses for all rods in the fists how the hand is turned about them: easy for the wrist, and without a jump from key to key."""
        ways = np.linspace(0, 2 * np.pi, self.WAYS, endpoint=False)
        for s in "lr":
            if not all(isinstance(p.get("hold_" + s), tuple) for p in poses):
                continue
            cost = []
            for p in poses:
                D, at = self.trunk_of(p)
                cost.append([self.rod(s, at["upperarm_" + s], p["hold_" + s], self.pole(p, D, s), q)[2] for q in ways])
            n = len(cost)
            cost = np.array(cost * 3 if loops else cost)
            sums, back = cost[0], []
            steps = np.arange(-6, 7)
            for row in cost[1:]:
                came = np.stack([np.roll(sums, k) + .12 * k * k for k in steps])      # from k ways further down
                best = came.argmin(0)
                back.append(best)
                sums = came[best, np.arange(self.WAYS)] + row
            w = int(sums.argmin())
            track = [w]
            for best in reversed(back):
                w = track[-1] - steps[best[track[-1] % self.WAYS]]
                track.append(w)
            track = np.array(track[::-1], float) * 2 * np.pi / self.WAYS
            track = gaussian_filter1d(track, 2.2, mode="nearest")
            track = track[n:2 * n] if loops else track
            for p, q in zip(poses, track):
                p["phi_" + s] = float(q)

    @staticmethod
    def pole(p: dict, D: dict, s: str) -> np.ndarray:
        return D["spine_03"] @ np.array(p.get("elbow_" + s, [(.7 if s == "l" else -.7), -.7, -.45]), float)

    def goals(self, p: dict, D: dict, at: dict) -> dict:
        out = {}
        for s in "lr":
            hold = p.get("hold_" + s)
            if hold is None:
                continue
            pole = self.pole(p, D, s)
            if isinstance(hold, dict):
                out[s] = (np.asarray(hold["wrist"], float), hold["hand"], pole, hold.get("fingers", LOOSE))
            else:
                w, R, _ = self.rod(s, at["upperarm_" + s], hold, pole, p["phi_" + s])
                out[s] = (w, R, pole, hold[3])
        return out

    def short(self, p: dict) -> np.ndarray:
        """How much too short arms and legs are, and how deep the shaft is in his trunk, metres."""
        D, at = self.trunk_of(p)
        out = [np.linalg.norm(g[0] - at["upperarm_" + s]) - .975 * sum(self.arm_m[s]) for s, g in self.goals(p, D, at).items()]
        out += [np.linalg.norm(np.array(p["foot_" + s][0]) - at["thigh_" + s]) - .988 * sum(self.leg_m[s]) for s in "lr"]
        for q in np.linspace(*p["rod"], 9) if "rod" in p else ():
            out.append(.010 - self.free(q, D, at))
        return np.maximum(out, 0)

    BELLY = np.array([.165, .10, .125])                    # half his breadth and depth with the tunic on

    def free(self, q: np.ndarray, D: dict, at: dict) -> float:
        """How far a point is outside his trunk, metres."""
        hip = (at["thigh_l"] + at["thigh_r"]) / 2 - D["pelvis"][:, 1] * .05
        out = 9.0
        for b, low, high in (("pelvis", hip, at["spine_02"]), ("spine_03", at["spine_02"], at["neck_01"])):
            d = high - low
            v = D[b].T @ (q - low - d * np.clip((q - low) @ d / (d @ d), 0, 1))
            out = min(out, (np.linalg.norm(v / self.BELLY) - 1) * self.BELLY[2])
        return out

    GIVE = (("hips", 0, .06), ("hips", 1, .06), ("hips", 2, .06), ("pelvis", 0, 14), ("chest", 0, 14), ("chest", 1, 14), ("chest", 2, 8), ("shoulder_l", 1, 14), ("shoulder_r", 1, 14), ("shoulder_l", 0, 8), ("shoulder_r", 0, 8))

    def give(self, p: dict, d) -> dict:
        q = dict(p)
        for (name, k, unit_), v in zip(self.GIVE, d):
            a = np.array(q.get(name, (0, 0)), float)
            a[k] += v * unit_
            q[name] = a
        return q

    def settle(self, poses: list[dict], loops: bool, name: str = "") -> list[dict]:
        mode = "wrap" if loops else "nearest"
        total = np.zeros((len(poses), len(self.GIVE)))
        for turn in range(5):
            step = np.zeros_like(total)
            now = [self.give(p, d) for p, d in zip(poses, total)]
            if turn < 3:
                self.grips(now, loops)
                for p, q in zip(poses, now):
                    p |= {k: v for k, v in q.items() if k.startswith("phi_")}
            for i, q in enumerate(now):
                if self.short(q).max() > 1e-4:
                    step[i] = least_squares(lambda d: np.r_[40 * self.short(self.give(q, d)), .10 * d], np.zeros(len(self.GIVE)), diff_step=.02, max_nfev=12).x
            if np.abs(step).max() < 1e-3:
                break
            total += gaussian_filter1d(step, 2.2, axis=0, mode=mode) * 1.25
        out = [self.give(p, d) for p, d in zip(poses, total)]
        worst = max(self.short(q).max() for q in out)
        print("  %-14s given way at most %s; still short %.3f m" % (name, np.round(np.abs(total).max(0) * [g[2] for g in self.GIVE], 2).tolist(), worst))
        return out

    def pose(self, p: dict) -> tuple:
        h = self.head
        D, at = self.trunk_of(p)
        held = self.goals(p, D, at)
        for s, m in (("l", 1), ("r", -1)):
            g = held.get(s)
            if g is None:                                  # hangs, elbow a little bent
                w = at["upperarm_" + s] + D["spine_03"] @ np.array([m * .10, -.44, .10])
                g = (w, D["spine_03"] @ frame([m * .1, -1, .15], [-m, 0, 0]) @ frame(X * m, -Y).T, D["spine_03"] @ np.array([m * .3, 0, -1.0]), LOOSE)
            e, w = Sitter.bend(at["upperarm_" + s], g[0], h["lowerarm_" + s] - h["upperarm_" + s], h["hand_" + s] - h["lowerarm_" + s], g[2])
            self.arm(D, at, s, e, w, g[1], g[3], None)
            self.thumb(D, at, s, THUMB_ROUND if g[3] is FIST else THUMB_BESIDE)
            ankle, out, heel, *toe = p["foot_" + s]
            t, k, f, o = "thigh_" + s, "calf_" + s, "foot_" + s, "ball_" + s
            knee = about(Y, m * out) @ np.array([m * .10, .15, 1.0])
            at[k], at[f] = Sitter.bend(at[t], np.array(ankle, float), h[k] - h[t], h[f] - h[k], knee)
            Sitter.limb(D, t, k, at[t], at[k], at[f], h[k] - h[t], h[f] - h[k], Z)
            D[f] = about(Y, m * out) @ about(X, heel)
            D[o] = about(Y, m * out) @ about(X, toe[0] if toe else 0)
        for b in self.G["bones"]:
            if b not in D:
                D[b] = D[self.up[b]]
            if b not in at:
                a = self.up[b]
                at[b] = at[a] + D[a] @ (h[b] - h[a])
        return D, at, None

    def thumb(self, D: dict, at: dict, s: str, ways) -> None:
        h, m = self.head, 1 if s == "l" else -1
        for k, way in enumerate(ways):
            b, nxt = "thumb_0%d_%s" % (k + 1, s), "thumb_0%d_%s%s" % (k + 2, "leaf_" if k == 2 else "", s)
            now = unit(h[nxt] - h[b])
            to = unit(np.array(way) * [m, 1, 1])
            axis = np.cross(now, to)
            D[b] = D["hand_" + s] @ about(axis, np.degrees(np.arctan2(np.linalg.norm(axis), now @ to)))
            at[b] = at[self.up[b]] + D[self.up[b]] @ (h[b] - h[self.up[b]])

    def frames(self, poses: list[dict], loops: bool) -> list:
        """Per key the turns and places of all bones; a loop's last is its first."""
        out = [self.pose(p)[:2] for p in poses]
        return out + out[:1] if loops else out

    def clip(self, frames: list, length: float, loops: bool, markers: dict, root: np.ndarray | None = None) -> dict:
        """The keys of a clip. `root`: where the body itself is by then; the clip moves its hips against that."""
        rot, pelvis = {}, []
        for i, (D, at) in enumerate(frames):
            pelvis.append(np.round(self.pelvis_local(at["pelvis"] - (0 if root is None else root[i])), 5).tolist())
            for b, q in self.local(D).items():
                if b != "root" and "leaf" not in b:
                    rot.setdefault(b, []).append(-q if rot.get(b) and np.dot(q, rot[b][-1]) < 0 else q)
        still = lambda v: np.abs(np.array(v) - v[0]).max() < 1e-4
        fine = lambda b: 4 if b[:5] in ("index", "middl", "ring_", "pinky", "thumb") else 5
        out = {"length": length, "pelvis": pelvis, "rot": {b: [np.round(q, fine(b)).tolist() for q in (v[:1] if still(v) else v)] for b, v in rot.items()}}
        if loops:
            out["loop"] = True
        if markers:
            out["markers"] = markers
        return out


MIRROR = np.diag([-1.0, 1, 1])


def mirrored(frames: list) -> list:
    """The same with left and right changed."""
    other = lambda b: b[:-2] + ("_r" if b.endswith("_l") else "_l") if b[-2:] in ("_l", "_r") else b
    return [({other(b): MIRROR @ R @ MIRROR for b, R in D.items()}, {other(b): MIRROR @ q for b, q in at.items()}) for D, at in frames]


def rigid(at, turn) -> np.ndarray:
    """A place and axes as seven numbers: x y z, and the turn as x y z w (Godot's order)."""
    w, x, y, z = quat(np.asarray(turn))
    return np.array([*at, x, y, z, w])


def lag(behind) -> list:
    """How far each foot (and the spade) stands behind the body since it was put there, three numbers each: so a smaller man's feet stay too (BurialTracks.stays)."""
    return [round(float(v), 4) + 0.0 for q in behind for v in q]


def against(at, turn, base_at, base_turn) -> np.ndarray:
    return rigid(np.asarray(base_turn).T @ (np.asarray(at) - base_at), np.asarray(base_turn).T @ np.asarray(turn))


def even(rows: list) -> list:
    """Quaternions that do not jump to their opposite."""
    out = [np.array(rows[0])]
    for r in rows[1:]:
        r = np.array(r)
        if r[3:7] @ out[-1][3:7] < 0:
            r[3:7] = -r[3:7]
        out.append(r)
    return [np.round(r, 5).tolist() for r in out]
