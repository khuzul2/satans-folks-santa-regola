"""Poses and gaits of the hoofed animals.

A pose is a set of plain numbers (`Pose`): where the hips and the chest are, how the back, neck and head bend, and for every leg where the
tip of the hoof is, how far the hoof and the pastern are turned and the knee is folded. `Solver` turns it into bones: the hoof is
where the pose says, the joints above follow. In the hind leg stifle and hock fold together, as the tendons of a hoofed animal make
them; in the foreleg the shoulder blade swings and slides, the knee stays straight while the leg carries.

World axes: X the animal's left, Y forward, Z up. Angles in degrees; a positive pitch lifts what points forward.
"""
from __future__ import annotations

import copy
import math

import numpy as np

import rig
from anatomy import Animal, V

LEGS = ("LF", "RF", "LH", "RH")


def rx(a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    return np.array(((1, 0, 0), (0, c, -s), (0, s, c)))


def ry(a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    return np.array(((c, 0, s), (0, 1, 0), (-s, 0, c)))


def rz(a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    return np.array(((c, -s, 0), (s, c, 0), (0, 0, 1)))


def ease(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * t * (t * (6 * t - 15) + 10)


def bell(x, a, m, b):
    """0 at a, 1 at m, 0 at b."""
    return ease(a, m, x) if x < m else 1 - ease(m, b, x)


def _slerp(A, B, t):
    if t <= 0:
        return A
    if t >= 1:
        return B
    D = A.T @ B
    c = min(max((np.trace(D) - 1) / 2, -1), 1)
    a = math.acos(c)
    if a < 1e-6:
        return A
    ax = np.array((D[2, 1] - D[1, 2], D[0, 2] - D[2, 0], D[1, 0] - D[0, 1]))
    n = np.linalg.norm(ax)
    if n < 1e-9:
        return A
    ax /= n
    K = np.array(((0, -ax[2], ax[1]), (ax[2], 0, -ax[0]), (-ax[1], ax[0], 0)))
    q = a * t
    return A @ (np.eye(3) + math.sin(q) * K + (1 - math.cos(q)) * K @ K)


class Leg:
    def __init__(self) -> None:
        self.toe = np.zeros(3)          # where the tip of the hoof is, from its place in the standing pose
        self.hoof = 0.0                 # the hoof turned over its toe (heel up)
        self.pastern = 0.0              # folded back (+), sinking under load (-)
        self.knee = 0.0                 # foreleg: the knee folded
        self.kneel = 0.0                # foreleg: 1 = the knee itself is placed at `rest_at`, the shank folded by `shank`
        self.rest_at = np.zeros(3)      # from the knee's place in the standing pose
        self.shank = 0.0
        self.blade = 0.0                # shoulder blade: swing
        self.slide = 0.0                # ... and slide along the ribs (up +)
        self.body = 0.0                 # 1 = the hoof belongs to the body's space (a fallen animal)


class Pose:
    def __init__(self) -> None:
        self.hip = np.zeros(3)
        self.chest = np.zeros(3)
        self.roll = 0.0                 # whole trunk
        self.hip_roll = 0.0
        self.hip_yaw = 0.0
        self.bend = 0.0                 # back to the side, + to the left
        self.arch = 0.0                 # back up (+) or hollow
        self.neck = np.zeros(3)         # pitch of Neck1..3
        self.neck_yaw = 0.0
        self.neck_roll = 0.0
        self.head = np.zeros(3)         # pitch, roll, yaw
        self.jaw = 0.0                  # open
        self.jaw_side = 0.0
        self.ear = {"L": np.zeros(2), "R": np.zeros(2)}    # up, forward
        self.tail = np.zeros(2)         # up, side
        self.lid = 0.0                  # 1 = shut
        self.breath = 0.0
        self.eye = None                 # pitch of the eyeball against the head; None = the pupil stays level
        self.leg = {k: Leg() for k in LEGS}

    def copy(self):
        return copy.deepcopy(self)


def mix(a: Pose, b: Pose, t: float) -> Pose:
    if t <= 0:
        return a.copy()
    if t >= 1:
        return b.copy()
    out = a.copy()
    for k, v in vars(out).items():
        w = getattr(b, k)
        if k == "leg":
            for n, L in v.items():
                for q, x in vars(L).items():
                    setattr(L, q, x * (1 - t) + getattr(w[n], q) * t)
        elif k == "ear":
            for s in v:
                v[s] = v[s] * (1 - t) + w[s] * t
        elif k == "eye":
            continue
        else:
            setattr(out, k, v * (1 - t) + w * t)
    return out


class Solver:
    def __init__(self, A: Animal) -> None:
        self.A = A
        self.b = rig.bones(A)
        self.h = {k: np.asarray(v[0], float) for k, v in self.b.items()}
        self.t = {k: np.asarray(v[1], float) for k, v in self.b.items()}
        self.par = {k: v[2] for k, v in self.b.items()}
        self.clamped = 0.0
        self.chain = {}
        for leg in LEGS:
            s = leg[0]
            names = (("FrontArm.", "FrontUpperLeg.", "FrontLowerLeg.", "FF.", "FrontHoof.") if leg[1] == "F"
                     else ("BackLeg.", "BackUpperLeg.", "BackLowerLeg.", "FFB.", "BackHoof."))
            n = [q + s for q in names]
            p = [self.h[n[0]], self.h[n[1]], self.h[n[2]], self.h[n[3]], self.h[n[4]]]
            toe = p[4].copy()
            toe[1] = self.t[n[4]][1]
            toe[2] = 0.0
            # in the plane of the leg: along the line hip-fetlock and across it; what stands out of that plane rides along
            e1 = (p[3] - p[0]) / np.linalg.norm(p[3] - p[0])
            lo = V(1.0, 0, 0) - e1 * e1[0]
            lo /= np.linalg.norm(lo)
            sd = np.cross(lo, e1)
            z = [complex((q - p[0]) @ e1, (q - p[0]) @ sd) for q in p[:4]]
            out = [float((q - p[0]) @ lo) for q in p[:4]]
            seg = [z[1] - z[0], z[2] - z[1], z[3] - z[2]]
            L = [abs(q) for q in seg]
            d1 = np.angle(seg[1] / seg[0])
            d2 = np.angle(seg[2] / seg[1])
            self.chain[leg] = dict(n=n, p=p, toe=toe, L=L, d1=d1, d2=d2, out=out)
        n1, h0 = self.h["Neck1"], self.h["Head"]
        self.muzzle0 = self.t["Head"]
        del n1, h0

    # ------------------------------------------------------------------ one leg
    def _reach(self, c, d2, D, lo, hi, tie):
        """Fold of the upper joint that brings the end of the chain to distance D."""
        sg = 1.0 if c["d1"] > 0 else -1.0
        a, b, e = c["L"]

        def end(f):
            t1 = c["d1"] + sg * f
            t2 = d2(f)
            return a + b * np.exp(1j * t1) + e * np.exp(1j * (t1 + t2))

        L, H = lo, hi
        if abs(end(L)) < D:
            self.clamped = max(self.clamped, D - abs(end(L)))
            return L, end(L)
        if abs(end(H)) > D:
            return H, end(H)
        for _ in range(40):
            m = .5 * (L + H)
            if abs(end(m)) > D:
                L = m
            else:
                H = m
        return .5 * (L + H), end(.5 * (L + H))

    def _frame(self, d, lat):
        e1 = d / np.linalg.norm(d)
        e2 = lat - e1 * np.dot(lat, e1)
        e2 /= np.linalg.norm(e2)
        return np.stack((e1, e2, np.cross(e1, e2)), 1)

    def _turn(self, a0, b0, a, b, lat):
        return self._frame(b - a, lat) @ self._frame(b0 - a0, V(1.0, 0, 0)).T

    def leg(self, name, L: Leg, S, Rb, body, out, pos) -> None:
        c = self.chain[name]
        n, p = c["n"], c["p"]
        fore = name[1] == "F"
        lat = Rb @ V(1.0, 0, 0)
        Rf = _slerp(np.eye(3), Rb, L.body)
        toe = c["toe"] + L.toe
        if L.body > 0:
            toe = toe * (1 - L.body) + body(c["toe"] + L.toe) * L.body
        Rh = Rf @ rx(-L.hoof)
        Rp = Rf @ rx(-L.pastern)
        Pj = toe - Rh @ (c["toe"] - p[4])
        Fe = Pj - Rp @ (p[4] - p[3])
        d = Fe - S
        D = np.linalg.norm(d)
        e1 = d / D
        lo = lat - e1 * np.dot(lat, e1)
        lo /= np.linalg.norm(lo)
        side = np.cross(lo, e1)
        if fore:
            sg2 = -1.0
            d2 = lambda f: c["d2"] + sg2 * math.radians(L.knee)
            f, e = self._reach(c, d2, D, math.radians(-46), math.radians(118), False)
        else:
            sg2 = 1.0 if c["d2"] > 0 else -1.0
            tie = self.A.r.get("hock_tie", 1.05)
            d2 = lambda f: c["d2"] + sg2 * f * tie
            f, e = self._reach(c, d2, D, math.radians(-34), math.radians(92), True)
        sg = 1.0 if c["d1"] > 0 else -1.0
        t1 = c["d1"] + sg * f
        z1 = c["L"][0] + 0j
        z2 = z1 + c["L"][1] * np.exp(1j * t1)
        u = e / abs(e)
        w1, w2 = z1 / u, z2 / u
        J1 = S + e1 * w1.real + side * w1.imag + lo * c["out"][1]
        J2 = S + e1 * w2.real + side * w2.imag + lo * c["out"][2]
        Fe = S + e1 * abs(e)
        Rs = self._turn(p[2], p[3], J2, Fe, lat)
        if fore and L.kneel > 0:
            K = p[2] + L.rest_at
            Rk = Rf @ rx(-L.shank)
            J2 = J2 * (1 - L.kneel) + K * L.kneel
            Rs = _slerp(Rs, Rk, L.kneel)
            a, b = c["L"][0], c["L"][1]
            d = J2 - S
            D = np.linalg.norm(d)
            lim = (a + b) * .998
            if D > lim:
                J2 = S + d * lim / D
                D = lim
            D = max(D, abs(a - b) * 1.02)
            e1 = (J2 - S) / np.linalg.norm(J2 - S)
            lo = lat - e1 * np.dot(lat, e1)
            lo /= np.linalg.norm(lo)
            side = np.cross(lo, e1)
            x = (a * a - b * b + D * D) / (2 * D)
            J1 = S + e1 * x - side * math.sqrt(max(a * a - x * x, 0)) + lo * c["out"][1]
            Fe = J2 + Rs @ (p[3] - p[2])
            Rp = _slerp(Rp, Rs @ rx(-L.pastern), L.kneel)
            Rh = _slerp(Rh, Rs @ rx(-L.pastern - L.hoof), L.kneel)
        out[n[0]] = self._turn(p[0], p[1], S, J1, lat)
        out[n[1]] = self._turn(p[1], p[2], J1, J2, lat)
        out[n[2]] = Rs
        out[n[3]] = Rp
        out[n[4]] = Rh
        pos[n[0]], pos[n[1]], pos[n[2]], pos[n[3]] = S, J1, J2, Fe
        pos[n[4]] = Fe + Rp @ (p[4] - p[3])

    # ------------------------------------------------------------------ the whole animal
    def solve(self, P: Pose, extra=None):
        """bone -> (turn against the rest pose in the world, place of its head)."""
        R, X = {}, {}
        h = self.h
        base = h["Torso3"] - h["Body"]
        dz = P.chest[2] - P.hip[2]
        pitch = math.degrees(math.asin(min(max(dz / np.linalg.norm(base[1:]), -.95), .95)))
        yaw = -math.degrees(math.atan2(P.chest[0] - P.hip[0], base[1]))
        Rt = ry(P.roll) @ rz(yaw) @ rx(pitch)
        R["Body"] = Rt @ rz(P.hip_yaw) @ ry(P.hip_roll) @ rx(-P.arch * .5)
        X["Body"] = h["Body"] + P.hip + V(0, P.chest[1] * .0, 0)
        part = {"Back": .40, "Torso": .35, "Torso2": .25}

        def hang(b, Rl=None, move=None):
            p = self.par[b]
            R[b] = R[p] @ (Rl if Rl is not None else np.eye(3))
            X[b] = X[p] + R[p] @ (h[b] - h[p] + (move if move is not None else 0.0))

        back = rz(-P.hip_yaw) @ ry(-P.hip_roll)
        for b, k in part.items():
            r = rz(P.bend * k) @ rx(P.arch * k)
            if b == "Back":
                r = ry(-P.hip_roll) @ rz(-P.hip_yaw) @ r
            hang(b, r)
        del back
        hang("Torso3", rx(P.neck[0] * .22) @ rz(P.neck_yaw * .12))
        hang("Neck1", rz(P.neck_yaw * .33) @ rx(P.neck[0] * .78) @ ry(P.neck_roll * .3))
        hang("Neck2", rz(P.neck_yaw * .33) @ rx(P.neck[1]) @ ry(P.neck_roll * .3))
        hang("Neck3", rz(P.neck_yaw * .22) @ rx(P.neck[2]) @ ry(P.neck_roll * .4))
        hang("Head", rz(P.head[2]) @ rx(P.head[0]) @ ry(P.head[1]))
        hang("Jaw", rx(-P.jaw) @ rz(P.jaw_side))
        hang("Beard")
        for s, sg in (("L", 1.0), ("R", -1.0)):
            e = P.ear[s]
            hang("Ear1." + s, ry(-e[0] * sg) @ rz(e[1] * sg))
            hang("Ear2." + s, ry(-e[0] * .35 * sg) @ rz(e[1] * .4 * sg))
            # the lid turns about the long axis of the eye
            ax = self.A.eye_axes[0] * V(sg, 1, 1) if hasattr(self.A, "eye_axes") else V(0, 1, 0)
            hang("Lid." + s, _about(ax, -P.lid * 58 * sg * (1 if ax[1] > 0 else -1)))
            head_pitch = math.degrees(math.atan2(R["Head"][2, 1], R["Head"][1, 1]))
            lvl = -head_pitch if P.eye is None else P.eye
            out = self.A.eye_out * V(sg, 1, 1)
            hang("Eye." + s, _about(V(1, 0, 0) * abs(out[0]) + 0 * out, max(min(lvl, 48), -40)))
        hang("Tail1", rz(P.tail[1] * .6) @ rx(-P.tail[0] * .6))
        hang("Tail2", rz(P.tail[1] * .6) @ rx(-P.tail[0] * .3))
        hang("Tail3", rz(P.tail[1] * .6) @ rx(-P.tail[0] * .2))
        hang("Belly", None, V(0, 0, -.007) * P.breath)
        for s in "LR":
            sg = 1.0 if s == "L" else -1.0
            hang("Skirt." + s, None, V(.0045 * sg, 0, 0) * P.breath)
            L = P.leg[s + "F"]
            b = "FrontShoulder." + s
            hang(b, rx(L.blade), V(0, 0, L.slide))
            hang("BackShoulder." + s)
            body = lambda q: X["Torso"] + R["Torso"] @ (q - h["Torso"])
            S = X[b] + R[b] @ (h["FrontArm." + s] - h[b])
            self.leg(s + "F", L, S, R["Torso2"], body, R, X)
            H = X["BackShoulder." + s] + R["BackShoulder." + s] @ (h["BackLeg." + s] - h["BackShoulder." + s])
            self.leg(s + "H", P.leg[s + "H"], H, R["Body"], body, R, X)
        own = [b for b in self.b if b not in R]
        for b in own:                                                             # parents come first, so a chain swings as one
            hang(b, extra.get(b) if extra else None)
        if extra:
            for b, M in extra.items():
                if b not in own:
                    R[b] = R[b] @ M
        return R, X

    def point(self, R, X, bone, q):
        return X[bone] + R[bone] @ (np.asarray(q) - self.h[bone])

    # ------------------------------------------------------------------ the mouth to a place
    def mouth_to(self, P: Pose, target, face: float, side: float = 0.0) -> Pose:
        """Bends the neck so that the lips are at `target` (y, z) with the line of the face at `face` degrees below level."""
        P = P.copy()
        lips = self.lips()
        rest = self.A.r["head"]["pitch"]

        def err(q):
            P.neck[0], P.neck[1], P.neck[2] = q[0], q[1], q[1] * .8
            t = P.copy()
            t.head[0] = 0.0
            R, _ = self.solve(t)
            now = rest + math.degrees(math.atan2(R["Head"][2, 1], R["Head"][1, 1]))
            P.head[0] = -face - now
            R, X = self.solve(P)
            p = self.point(R, X, "Head", lips)
            return np.array((p[1] - target[0], p[2] - target[1])), p

        q = np.array((-60.0, -20.0)) if target[1] < .3 else np.array((0.0, 0.0))
        P.head[2] += side
        for _ in range(40):
            e, _ = err(q)
            if np.abs(e).max() < 2e-4:
                break
            J = np.stack([(err(q + np.eye(2)[k] * 1.0)[0] - e) for k in range(2)], 1)
            step = np.linalg.lstsq(J + np.eye(2) * 1e-6, -e, rcond=None)[0]
            q = q + np.clip(step, -14, 14)
            q = np.clip(q, (-100, -60), (60, 60))
        e, p = err(q)
        self.last_miss = float(np.linalg.norm(e))
        return P

    def lips(self):
        A = self.A
        end = A.r["head"]["sections"][-1][0]
        return A.H(end - .004 * A.hs, 0, -.031 * A.hs)


def _about(ax, a):
    ax = np.asarray(ax, float)
    ax = ax / np.linalg.norm(ax)
    q = math.radians(a)
    K = np.array(((0, -ax[2], ax[1]), (ax[2], 0, -ax[0]), (-ax[1], ax[0], 0)))
    return np.eye(3) + math.sin(q) * K + (1 - math.cos(q)) * K @ K


# ---------------------------------------------------------------------------------------------- gaits
class Gait:
    """Footfalls and the body over them. Every hoof on the ground moves back at exactly `speed`, so it stands still in the world."""

    def __init__(self, g: dict, fps: int) -> None:
        self.g = g
        self.n = g["frames"]
        self.T = self.n / fps
        self.v = g["speed"]

    def foot(self, leg: str, t: float) -> tuple:
        """(phase, stance?, share of stance or swing)."""
        p = (t - self.g["phase"][leg]) % 1.0
        b = self.g["duty"][leg[1]] if isinstance(self.g["duty"], dict) else self.g["duty"]
        return (True, p / b, b) if p < b else (False, (p - b) / (1 - b), b)

    def pose(self, t: float) -> Pose:
        g = self.g
        P = Pose()
        for leg in LEGS:
            fore = leg[1] == "F"
            L = P.leg[leg]
            on, u, b = self.foot(leg, t)
            travel = self.v * self.T * b
            mid = g["middle"]["F" if fore else "H"]
            half = travel / 2
            off = g.get("heel_off", .80)
            heel = g["heel"]["F" if fore else "H"]
            if on:
                y = mid + half - travel * u
                z = 0.0
                L.hoof = heel * ease(off, 1.0, u) - g.get("toe_up", 3.0) * (1 - ease(0, .10, u))
                L.pastern = -g["sink"] * math.sin(math.pi * min(max(u, 0), 1)) ** 1.2 + g["roll_off"] * ease(off - .1, 1.0, u)
                if L.hoof < 0:
                    z += 0.0
                L.knee = 0.0
                L.slide = g.get("slide", .006) * math.sin(math.pi * u)
            else:
                # from lift-off to landing: speeds match the ground at both ends, the hoof goes up early and comes down softly
                a0, a1 = mid - half, mid + half
                m = -self.v * self.T * (1 - b)
                s, s2, s3 = u, u * u, u * u * u
                y = (2 * s3 - 3 * s2 + 1) * a0 + (s3 - 2 * s2 + s) * m + (-2 * s3 + 3 * s2) * a1 + (s3 - s2) * m * .55
                lift = g["lift"]["F" if fore else "H"]
                z = lift * (math.sin(math.pi * u ** .72) ** 1.35)
                fold = g["fold"]["F" if fore else "H"]
                L.hoof = heel * (1 - ease(0, .22, u)) + (fold * bell(u, 0.0, .36, .92)) - g.get("toe_up", 3.0) * ease(.8, 1.0, u)
                L.pastern = g["roll_off"] * (1 - ease(0, .3, u)) + fold * .75 * bell(u, .0, .40, .95)
                L.knee = g["knee"] * bell(u, 0.0, .42, .97) if fore else 0.0
            L.toe = np.array((g.get("narrow", -.010) * (1 if leg[0] == "L" else -1), y, z))
            if fore:
                L.blade = g["blade"] * (y - mid) / half
        w = 2 * math.pi
        c = g["body"]
        ph = c.get("phase", 0.0)
        two = lambda k, amp: amp * math.cos(w * (2 * (t - ph) + k))
        one = lambda k, amp: amp * math.cos(w * (t - ph + k))
        beat = one if c.get("beats", 2) == 1 else two
        P.hip = np.array((one(c["sway_at"], c["sway"]), 0, c["drop"] + beat(c["hip_at"], c["bob"])))
        P.chest = np.array((one(c["sway_at"] - .2, c["sway"] * .8), 0, c["drop"] + beat(c["chest_at"], c["bob"] * c.get("chest_bob", 1.0))))
        P.hip_yaw = one(c["yaw_at"], c["yaw"])
        P.hip_roll = one(c["roll_at"], c["roll"])
        P.bend = -one(c["yaw_at"], c["yaw"]) * .8
        P.roll = one(c["roll_at"] + .25, c["roll"] * .4)
        P.arch = c.get("arch0", 0.0) + one(c.get("arch_at", 0.0), c.get("arch", 0.0))
        nod = two(c["nod_at"], c["nod"]) if c.get("nod_twice", True) else one(c["nod_at"], c["nod"])
        P.neck = np.array(c["neck"], float) + np.array((nod, nod * .4, 0))
        P.head = np.array((c["head"] - nod * 1.1, 0.0, 0.0))
        P.tail = np.array((c.get("tail", 0.0), one(.1, c.get("tail_side", 4.0))))
        for s in "LR":
            P.ear[s] = np.array((c.get("ear", 0.0) + two(.1, c.get("ear_bob", 3.0)), c.get("ear_fwd", -10.0)))
        return P
