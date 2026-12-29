"""Bones of the birds and how they stand and fly.

Every wing carries its own feathers: a bone for each flight feather, set on the arm as on the real one. In the open wing they fan out along
the hand and the forearm; when the arm folds in its Z they slide together until all of them point to the tail, the inner ones on top. So one
model sits, spreads and flies, and no feather bends.

World axes as in the other forges: X the bird's left, Y forward, Z up. A frame is (axes as columns, place). `Pose` holds plain numbers.
"""
from __future__ import annotations

import copy
import math

import numpy as np

UP = np.array((0.0, 0.0, 1.0))
X = np.array((1.0, 0.0, 0.0))
FLIP = np.diag((-1.0, 1.0, 1.0))


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def about(ax, deg):
    x, y, z = unit(ax)
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    K = np.array(((0, -z, y), (z, 0, -x), (-y, x, 0)))
    return np.eye(3) + s * K + (1 - c) * (K @ K)


def rx(a):
    return about((1, 0, 0), a)


def ry(a):
    return about((0, 1, 0), a)


def rz(a):
    return about((0, 0, 1), a)


def frame(along, normal):
    """Columns: along, across, normal."""
    a = unit(along)
    n = np.asarray(normal, float)
    n = unit(n - a * (a @ n))
    return np.stack((a, np.cross(n, a), n), 1)


def slerp(A, B, t):
    R = B @ A.T
    c = np.clip((np.trace(R) - 1) / 2, -1, 1)
    w = math.degrees(math.acos(c))
    if w < 1e-6:
        return A
    ax = np.array((R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]))
    if np.linalg.norm(ax) < 1e-9:
        return A
    return about(ax, w * t) @ A


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mixed(a, b, t):
    return a + (b - a) * t


class Pose:
    """Numbers of one moment. Lengths in metres, angles in degrees; pairs are (left, right)."""

    def __init__(self) -> None:
        self.at = np.zeros(3)                 # the trunk away from where it stands
        self.pitch = 0.0                      # of the trunk, on top of the standing one; up is positive
        self.yaw = 0.0
        self.roll = 0.0
        self.head = np.zeros(3)               # the head away from where the trunk carries it (x left, y forward, z up)
        self.look = np.zeros(3)               # yaw to the left, pitch up, roll of the head, against the world
        self.jaw = 0.0
        self.fold = [1.0, 1.0]                # 1 the wing at the body, 0 wide open
        self.flap = [0.0, 0.0]                # the arm up against the trunk
        self.hand = [0.0, 0.0]                # the hand up against the arm
        self.twist = [0.0, 0.0]               # the leading edge up
        self.droop = [0.0, 0.0]               # a folded wing hanging from the shoulder
        self.fan = 0.0                        # 0 the tail closed, 1 spread
        self.tail = 0.0                       # up
        self.tail_yaw = 0.0
        self.foot = [None, None]              # places of the feet, None: where they stand
        self.foot_pitch = [0.0, 0.0]
        self.tuck = 0.0                       # 1 the legs drawn in under the tail
        self.curl = [0.0, 0.0]                # of the toes

    def copy(self) -> "Pose":
        return copy.deepcopy(self)


def blend(a: Pose, b: Pose, t: float) -> Pose:
    p = a.copy()
    for k, v in vars(a).items():
        w = getattr(b, k)
        if k == "foot":
            p.foot = [None if v[i] is None and w[i] is None else (v[i], w[i], t) for i in (0, 1)]
        elif isinstance(v, list):
            setattr(p, k, [mixed(v[i], w[i], t) for i in range(2)])
        else:
            setattr(p, k, mixed(v, w, t))
    return p


class Skeleton:
    def __init__(self, r: dict) -> None:
        self.r = r
        self.wing = r["wing"]
        self.flight = self._flight()
        self.parent = self._parents()
        self.rest = self.frames(Pose())

    # -- what there is -----------------------------------------------------------------------------------------------------------------------
    def _flight(self) -> list[dict]:
        """The flight feathers of one wing from the tip to the body: bone, share along it, length, width, direction open and closed."""
        w, out = self.wing, []
        for part, bone in (("primaries", "Hand"), ("secondaries", "Arm"), ("tertials", "Upper")):
            q = w[part]
            n = len(q["length"])
            for i in range(n):
                t = i / max(n - 1, 1)
                out.append({"name": f"{part[0].upper()}{i}", "part": part, "on": bone, "t": t, "length": q["length"][i], "width": mixed(*q["width"], t),
                            "at": mixed(*q["at"], t), "open": mixed(*q["open"], t ** q.get("open_pow", 1.0)), "shut": mixed(*q["shut"], t)})
        for i, f in enumerate(out):
            f["layer"] = i
        return out

    def _parents(self) -> dict:
        p = {"Body": None, "Neck1": "Body", "Neck2": "Neck1", "Head": "Neck2", "Jaw": "Head", "Tail": "Body"}
        for s in "LR":
            for i in range(1, len(self.r["tail"]["length"])):
                p[f"Tail{i}{s}"] = "Tail"
            p |= {f"Upper{s}": "Body", f"Arm{s}": f"Upper{s}", f"Hand{s}": f"Arm{s}"}
            for f in self.flight:
                p[f["name"] + s] = f["on"] + s
            p |= {f"Thigh{s}": "Body", f"Shin{s}": f"Thigh{s}", f"Foot{s}": f"Shin{s}", f"Toes{s}": f"Foot{s}", f"Hind{s}": f"Foot{s}"}
        return p

    # -- where it is ------------------------------------------------------------------------------------------------------------------------
    def frames(self, P: Pose) -> dict:
        r, out = self.r, {}
        T = rz(P.yaw) @ ry(P.roll) @ rx(r["pitch"] + P.pitch)
        O = np.array((0.0, 0.0, r["centre_z"])) + P.at
        out["Body"] = (T, O)

        def on(p):
            return O + T @ np.asarray(p, float)

        # neck and head: the head is carried by the trunk but looks by itself
        base, mid, top = (np.array(r["neck"][k], float) for k in ("base", "mid", "head"))
        S0 = rx(r["pitch"])                                                        # those are given in the standing trunk
        turn = T @ S0.T
        H = O + turn @ (top - (0, 0, r["centre_z"])) + rz(P.yaw) @ P.head
        B = O + turn @ (base - (0, 0, r["centre_z"]))
        M = O + turn @ (mid - (0, 0, r["centre_z"])) + .5 * (rz(P.yaw) @ P.head)
        side = rz(P.yaw + .5 * P.look[0]) @ X
        for name, a, b in (("Neck1", B, M), ("Neck2", M, H)):
            y = unit(b - a)
            x = unit(side - y * (side @ y))
            out[name] = (np.stack((x, y, np.cross(x, y)), 1), a)
        Rh = rz(P.yaw + P.look[0]) @ rx(P.look[1]) @ ry(P.look[2])
        out["Head"] = (Rh, H)
        out["Jaw"] = (Rh @ rx(-P.jaw), H + Rh @ (np.array(r["beak"]["hinge"], float) - top))
        # tail
        q = r["tail"]
        Rt = T @ rz(-P.tail_yaw) @ rx(-(q["pitch"] + P.tail)) @ rz(180)            # its along is backwards
        root = on(q["root"])
        Rt = np.stack((Rt[:, 1], -Rt[:, 0], Rt[:, 2]), 1)                          # columns: along, across, normal
        out["Tail"] = (Rt, root)
        n = len(q["length"])
        for s, sg in (("L", 1), ("R", -1)):
            for i in range(1, n):
                a = mixed(q["shut"], q["open"], P.fan) * i / (n - 1) * sg
                R = Rt @ rz(a * self._tail_sign(Rt)) @ rx(q["roof"] * i / (n - 1) * -sg * self._tail_sign(Rt))
                out[f"Tail{i}{s}"] = (R, root + Rt @ np.array((-.004 * i, .0022 * i * sg * self._tail_sign(Rt), -.0009 * i)))
        for k, s in enumerate("LR"):
            for name, (R, x) in self._wing(P, k).items():
                if k:
                    R, x = FLIP @ R @ np.diag((1.0, -1.0, 1.0)), FLIP @ x
                out[name + s] = (T @ R, O + T @ x)
            self._leg(P, k, s, T, O, out)
        return out

    @staticmethod
    def _tail_sign(Rt) -> float:
        """The tail's across points to the bird's right (its along is backwards): +1 where a turn about the normal goes to the left."""
        return -1.0

    def lay(self, a: float, low: float, off: float):
        """A place on the closed wing, laid over the back: `a` metres in front of the shoulder joint, `low` below the wing's upper edge, `off` above
        the body's outline. Returns the place and the way out, in the trunk's axes. The outline is a smooth sleeve, wider than the body behind, so
        that the two wings meet over the rump and lie along the tail."""
        q = self.wing["sleeve"]
        y = self.wing["shoulder_shut"][1] + a
        ys = [t[0] for t in q]
        w, h, c = (float(np.interp(y, ys, [t[i] for t in q])) for i in (1, 2, 3))
        ph = np.linspace(0, math.pi, 91)
        x, z = w * np.sin(ph), h * np.cos(ph)
        arc = np.concatenate(([0.0], np.cumsum(np.hypot(np.diff(x), np.diff(z)))))
        f = float(np.interp(max(low, 0.0), arc, ph))
        n = unit((math.sin(f) / w, 0.0, math.cos(f) / h))
        return np.array((w * math.sin(f), y, c + h * math.cos(f))) + n * off + np.array((min(low, 0.0), 0, 0)), n

    def _wing(self, P: Pose, k: int) -> dict:
        """Left wing in the trunk's own axes."""
        w, s = self.wing, float(np.clip(P.fold[k], 0, 1))
        S = mixed(np.array(w["shoulder_open"], float), np.array(w["shoulder_shut"], float), s)
        opened = np.eye(3)
        n = unit(w["shut_normal"])
        y = about((0, 0, 1), -w["shut_in"]) @ np.array((0.0, 1.0, 0.0))
        y = unit(y - n * (n @ y))
        shut = np.stack((np.cross(y, n), y, n), 1)
        F = slerp(opened, shut, ease(0, 1, s))
        F = ry(-P.flap[k] * (1 - .8 * s)) @ F @ rx(P.twist[k]) if s < .999 else F
        F = rx(-P.droop[k]) @ F

        def to(phi, G=None):
            a = math.radians(phi)
            return (F if G is None else G) @ np.array((math.cos(a), math.sin(a), 0.0))
        out, x = {}, S
        G = F
        ends = {}
        for name, key in (("Upper", "upper"), ("Arm", "arm"), ("Hand", "hand")):
            phi = mixed(w[key]["open"], w[key]["shut"], s)
            if name == "Hand":                                                     # the hand beats after the arm
                G = about(F @ np.array((0.0, 1.0, 0.0)), -P.hand[k] * (1 - s)) @ F
            d = to(phi, G)
            out[name] = (frame(d, G[:, 2]), x - G[:, 2] * w["arm_low"] * (1 - s))    # the feathers lie on the limb
            ends[name] = (x, x + d * w[key]["length"], G)
            x = ends[name][1]
        body_r, mid = w["shut_round"], w["shut_middle"]
        for f in self.flight:
            a, b, G = ends[f["on"]]
            if f["on"] == "Upper":
                p = mixed(b, a, f["at"])
            else:
                p = mixed(b, a, f["at"])                                           # 0 the outer end of its bone
            phi = mixed(f["open"], f["shut"], s)
            d = to(phi, G)
            nrm = G[:, 2]
            low = (p - S) @ F[:, 0] - mid                                          # how far below the middle of the closed wing
            R = frame(d, nrm)
            R = R @ rx(-math.degrees(low / body_r) * s + w["pitch_open"] * (1 - s))      # laid round the body
            lift = f["layer"] * mixed(w["layer_open"], w["layer_shut"], s) - low * low / (2 * body_r) * s
            out[f["name"]] = (R, p + nrm * lift)
        q = ease(.40, 1.0, s)
        if q <= 0 or "sleeve" not in w:
            return out
        # closed: every feather on the sleeve by its two ends, the limb under them
        top, down, fore = w["shut_top"], F[:, 0], F[:, 1]
        long = {f["name"]: (f["length"], w["shut_off"] + f["layer"] * w["layer_shut"]) for f in self.flight}
        long |= {n: (float(np.linalg.norm(ends[n][1] - ends[n][0])), -w["arm_deep"]) for n in ends}
        for name, (R, x) in out.items():
            ln, off = long[name]
            e = x + R[:, 0] * ln * .92
            a, na = self.lay((x - S) @ fore, (x - S) @ down + top, off)
            b, nb = self.lay((e - S) @ fore, (e - S) @ down + top, off + (w["tip_off"] if name not in ends else 0))
            if name not in ends:                                                   # flatter near the ridge, so that no inner edge stands up like a comb
                na, nb = (self.lay(0, max(((v - S) @ down + top) * 1.35 - .0215, 0) if (v - S) @ down + top < .060 else (v - S) @ down + top, 0)[1] for v in (x, e))
            R1 = frame(unit(b - a), unit(na + nb))
            out[name] = (slerp(R, R1, q), mixed(x, a, q))
        return out

    def _leg(self, P: Pose, k: int, s: str, T, O, out: dict) -> None:
        r = self.r["leg"]
        sg = np.array((1.0 if k == 0 else -1.0, 1.0, 1.0))
        S0 = rx(self.r["pitch"])
        c = np.array((0, 0, self.r["centre_z"]))
        turn = T @ S0.T
        hip = O + turn @ (np.array(r["hip"]) * sg - c)
        stand = np.array(r["foot"]) * sg
        ankle0 = np.array(r["ankle"]) * sg

        def place(f):
            if f is None:
                return stand
            if isinstance(f, tuple):
                a, b, t = f
                return mixed(place(a), place(b), t)
            return np.asarray(f, float)
        foot = place(P.foot[k])
        lean = rz(P.yaw) @ rx(P.foot_pitch[k]) @ (ankle0 - stand)
        ankle = foot + lean
        if P.tuck > 0:                                                             # drawn in: the ankle forward under the belly, the foot back along the tail
            a2 = O + T @ (np.array(r["tuck_ankle"]) * sg)
            f2 = O + T @ (np.array(r["tuck_foot"]) * sg)
            ankle, foot = mixed(ankle, a2, P.tuck), mixed(foot, f2, P.tuck)
            foot = ankle + unit(foot - ankle) * np.linalg.norm(lean)
        l1, l2 = r["thigh"], r["shin"]
        v = ankle - hip
        dist = np.clip(np.linalg.norm(v), abs(l1 - l2) + 1e-4, l1 + l2 - 1e-4)
        v = unit(v)
        pole = turn @ np.array((.25 * sg[0], 1.0, .1))
        pole = unit(pole - v * (pole @ v))
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
        knee = hip + v * a + pole * math.sqrt(max(l1 * l1 - a * a, 0.0))
        foot = foot + hip + v * dist - ankle                                       # out of reach: the foot follows the leg
        ankle = hip + v * dist
        out["Thigh" + s] = (frame(knee - hip, pole), hip)
        out["Shin" + s] = (frame(ankle - knee, pole), knee)
        Rf = frame(foot - ankle, rz(P.yaw) @ np.array((0, 1.0, .0)) if P.tuck < .5 else T @ np.array((0, .3, -1.0)))
        out["Foot" + s] = (Rf, ankle)
        flat = rz(P.yaw + r["toe_out"] * sg[0]) @ rx(P.foot_pitch[k])
        G = frame(flat @ np.array((0, 1.0, 0)), flat @ UP)
        if P.tuck > 0:
            G = slerp(G, frame(unit(foot - ankle), Rf[:, 2]), P.tuck)
        out["Toes" + s] = (G @ about((0, 1, 0), P.curl[k]), foot)
        out["Hind" + s] = (G @ about((0, 1, 0), -P.curl[k]), foot)

    def moved(self, P: Pose):
        """For the writer: every bone's turn from rest, and its place."""
        q = self.frames(P)
        return {n: q[n][0] @ self.rest[n][0].T for n in q}, {n: q[n][1] for n in q}
