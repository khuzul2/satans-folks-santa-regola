"""Bones, poses and weights of the village dog. The bones have the names of the hoofed animals (tools/forge/hoofed/rig.py), whose legs, gaits
and file writer serve here too: what is a fetlock to them is the root of the toes to a dog. New are a tail of five bones, a hind foot that can
lie flat on the ground, and weights for a body without hooves."""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "hoofed"))
import dog_form as form  # noqa: E402
import motion  # noqa: E402
import wolf  # noqa: E402
from anatomy import V  # noqa: E402
from coat import sm, unit  # noqa: E402
from motion import Pose, _about, _slerp, rx, ry, rz  # noqa: E402

SPINE = {"Body": (-.270, .690), "Back": (-.155, .715), "Torso": (-.010, .715), "Torso2": (.140, .705), "Torso3": (.270, .690)}
NECK = [(.400, .680), (.475, .708), (.550, .738), (.632, .780)]
NOSE = (.866, .7725)


def bones() -> dict:
    """name -> (head, tail, parent), parents first."""
    b, names = {}, list(SPINE)
    at = [V(0, *SPINE[n]) for n in names]
    for i, n in enumerate(names):
        b[n] = (at[i], at[i + 1] if i < 4 else V(0, *NECK[0]), names[i - 1] if i else None)
    b["Torso2"] = (at[3], V(0, .285, .690), "Torso")
    for i in range(3):
        b[f"Neck{i + 1}"] = (V(0, *NECK[i]), V(0, *NECK[i + 1]), f"Neck{i}" if i else "Torso3")
    b["Head"] = (V(0, *NECK[3]), V(0, *NOSE), "Neck3")
    b["Jaw"] = (V(*form.JAW), V(0, .845, .728), "Head")
    t = np.array(form.TAIL)[:, :2]
    k = [t[0], t[1], t[2], t[3], (t[4] + t[5]) / 2, t[7]]
    for i in range(5):
        b[f"Tail{i + 1}"] = (V(0, *k[i]), V(0, *k[i + 1]), f"Tail{i}" if i else "Body")
    J, e = {n: V(*q) for n, q in form.JOINTS.items()}, [V(*q) for q in form.EAR]
    look = unit(V(.62, .78, .06))
    for s, sg in (("L", 1.0), ("R", -1.0)):
        m = V(sg, 1, 1)
        b["Ear1." + s] = (e[0] * m, e[3] * m, "Head")
        b["Ear2." + s] = (e[3] * m, e[-1] * m, "Ear1." + s)
        b["Eye." + s] = (V(*form.EYE) * m, (V(*form.EYE) + look * .02) * m, "Head")
        b["Lid." + s] = (V(*form.EYE) * m, (V(*form.EYE) + look * .03) * m, "Head")
        for names_, at_, root in ((("FrontShoulder.", "FrontArm.", "FrontUpperLeg.", "FrontLowerLeg.", "FF.", "FrontHoof."),
                                   ("scapula", "shoulder", "elbow", "carpus", "fetlock_f", "pastern_f", "hoof_f"), "Torso2"),
                                  (("BackShoulder.", "BackLeg.", "BackUpperLeg.", "BackLowerLeg.", "FFB.", "BackHoof."),
                                   ("hook", "hip", "stifle", "hock", "fetlock_h", "pastern_h", "hoof_h"), "Body")):
            up = root
            for i, n in enumerate(names_):
                b[n + s] = (J[at_[i]] * m, J[at_[i + 1]] * m, up)
                up = n + s
    return b


class Dog:
    """What the solver asks an animal for."""

    r = {"hock_tie": 0.95, "head": {"pitch": math.degrees(math.atan2(NOSE[1] - NECK[3][1], NOSE[0] - NECK[3][0]))}}
    J = {n: V(*q) for n, q in form.JOINTS.items()}

    def own(self) -> dict:
        return bones()


class DogPose(Pose):
    def __init__(self) -> None:
        super().__init__()
        self.tails = np.zeros((5, 2))                 # up and aside, bone by bone


class Solver(motion.Solver):
    def leg(self, name, L, S, Rb, body, out, pos) -> None:
        super().leg(name, L, S, Rb, body, out, pos)
        if name[1] == "F" or L.kneel <= 0:
            return
        # a hind foot that lies: the hock is placed, thigh and shin fold over it, the knee in front
        c = self.chain[name]
        n, p = c["n"], c["p"]
        lat = Rb @ V(1.0, 0, 0)
        J2 = pos[n[2]] * (1 - L.kneel) + (p[2] + L.rest_at) * L.kneel
        Rs = _slerp(out[n[2]], rx(-L.shank), L.kneel)
        a, b = c["L"][0], c["L"][1]
        d = J2 - S
        D = np.linalg.norm(d)
        lim = (a + b) * .998
        if D > lim:
            self.clamped = max(self.clamped, D - lim)
            J2, D = S + d * lim / D, lim
        D = max(D, abs(a - b) * 1.02)
        e1 = (J2 - S) / np.linalg.norm(J2 - S)
        lo = lat - e1 * np.dot(lat, e1)
        lo /= np.linalg.norm(lo)
        side = np.cross(lo, e1)
        x = (a * a - b * b + D * D) / (2 * D)
        J1 = S + e1 * x + side * math.sqrt(max(a * a - x * x, 0)) + lo * c["out"][1]
        Fe = J2 + Rs @ (p[3] - p[2])
        Rp = _slerp(out[n[3]], Rs @ rx(-L.pastern), L.kneel)
        Rh = _slerp(out[n[4]], Rs @ rx(-L.pastern - L.hoof), L.kneel)
        out[n[0]], out[n[1]], out[n[2]], out[n[3]], out[n[4]] = self._turn(p[0], p[1], S, J1, lat), self._turn(p[1], p[2], J1, J2, lat), Rs, Rp, Rh
        pos[n[1]], pos[n[2]], pos[n[3]], pos[n[4]] = J1, J2, Fe, Fe + Rp @ (p[4] - p[3])

    def solve(self, P: Pose, extra=None):
        """bone -> (turn against the rest pose in the world, place of its head)."""
        R, X, h = {}, {}, self.h
        base = h["Torso3"] - h["Body"]
        pitch = math.degrees(math.asin(min(max((P.chest[2] - P.hip[2]) / np.linalg.norm(base[1:]), -.95), .95)))
        yaw = -math.degrees(math.atan2(P.chest[0] - P.hip[0], base[1]))
        R["Body"] = ry(P.roll) @ rz(yaw) @ rx(pitch) @ rz(P.hip_yaw) @ ry(P.hip_roll) @ rx(-P.arch * .5)
        X["Body"] = h["Body"] + P.hip

        def hang(b, turn=None, move=0.0):
            p = self.par[b]
            R[b] = R[p] @ (turn if turn is not None else np.eye(3))
            if extra and b in extra:
                R[b] = R[b] @ extra[b]
            X[b] = X[p] + R[p] @ (h[b] - h[p] + move)

        for b, k in (("Back", .40), ("Torso", .35), ("Torso2", .25)):
            turn = rz(P.bend * k) @ rx(P.arch * k)
            hang(b, ry(-P.hip_roll) @ rz(-P.hip_yaw) @ turn if b == "Back" else turn)
        hang("Torso3", rx(P.neck[0] * .22) @ rz(P.neck_yaw * .12))
        hang("Neck1", rz(P.neck_yaw * .33) @ rx(P.neck[0] * .78) @ ry(P.neck_roll * .3))
        hang("Neck2", rz(P.neck_yaw * .33) @ rx(P.neck[1]) @ ry(P.neck_roll * .3))
        hang("Neck3", rz(P.neck_yaw * .22) @ rx(P.neck[2]) @ ry(P.neck_roll * .4))
        hang("Head", rz(P.head[2]) @ rx(P.head[0]) @ ry(P.head[1]))
        hang("Jaw", rx(-P.jaw) @ rz(P.jaw_side))
        for s, sg in (("L", 1.0), ("R", -1.0)):
            e = P.ear[s]
            hang("Ear1." + s, ry(-e[0] * sg) @ rz(e[1] * sg))
            hang("Ear2." + s, ry(-e[0] * .5 * sg) @ rz(e[1] * .5 * sg))
            hang("Lid." + s, _about(LID_AXIS * V(1, sg, sg), -P.lid * LID_DEG))
            hang("Eye." + s, _about(V(0, 0, 1), (P.eye or 0.0)))
        for i in range(5):
            hang(f"Tail{i + 1}", rz(P.tails[i][1]) @ rx(-P.tails[i][0]))
        for s in "LR":
            L, b = P.leg[s + "F"], "FrontShoulder." + s
            hang(b, rx(L.blade), V(0, 0, L.slide))
            hang("BackShoulder." + s)
            body = lambda q: X["Torso"] + R["Torso"] @ (q - h["Torso"])
            self.leg(s + "F", L, X[b] + R[b] @ (h["FrontArm." + s] - h[b]), R["Torso2"], body, R, X)
            q = "BackShoulder." + s
            self.leg(s + "H", P.leg[s + "H"], X[q] + R[q] @ (h["BackLeg." + s] - h[q]), R["Body"], body, R, X)
        return R, X

    def lips(self):
        return V(0, .858, .742)


LID_AXIS, LID_DEG = unit(V(.78, -.62, 0)), 62.0          # the upper lid turns about the line through both corners of the eye


# ---- weights
def segment(p, a, b):
    """Distance from a segment and how far along it."""
    d = b - a
    t = ((p - a) @ d / (d @ d)).clip(0, 1)
    return np.linalg.norm(p - a - t[:, None] * d, axis=1), t


def weights(P: np.ndarray, T: np.ndarray, jaw_share: np.ndarray) -> tuple:
    """Weights of the body's points, its mouth closed (`jaw_share`: how far each goes with the jaw), at most four bones each."""
    B = bones()
    names = list(B)
    ix = {n: i for i, n in enumerate(names)}
    W = np.zeros((len(P), len(names)))
    q = P * [1, 1, 1]
    q[:, 0] = np.abs(q[:, 0])
    x, y, z = q.T
    L = P[:, 0] >= 0

    def chain(knots, bones_, wide, way=None):
        """Along a line of joints each bone hands over to the next within `wide` metres round their joint; row per point."""
        out = np.zeros((len(P), len(bones_)))
        rest = np.ones(len(P))
        for i, (j, w) in enumerate(zip(knots[1:-1], wide)):
            a, c = np.asarray(knots[i], float), np.asarray(knots[i + 2], float)
            j = np.asarray(j, float)
            n = unit(unit(j - a) + unit(c - j))                                             # the plane that halves the joint
            s = sm(-w, w, (q - j) @ n)
            out[:, i] = rest * (1 - s)
            rest = rest * s
        out[:, len(bones_) - 1] = rest
        return out

    # trunk, neck and tail by where a point lies along the spine
    spine = [V(0, a, c) for a, c in list(SPINE.values())[:4]] + [V(0, .300, .690)]
    line = [V(0, -.40, .690)] + spine[1:] + [V(0, a, c) for a, c in NECK[:3]] + [V(0, *NECK[3]), V(0, .9, .78)]
    W[:, [ix[n] for n in ("Body", "Back", "Torso", "Torso2", "Torso3", "Neck1", "Neck2", "Neck3", "Head")]] = chain(line, range(9), (.06, .07, .07, .06, .05, .05, .045, .028))
    tl = [B[f"Tail{i}"][0] for i in range(1, 6)] + [B["Tail5"][1]]
    tail = chain([V(0, -.22, .69)] + tl, range(6), (.035, .035, .035, .035, .035))
    d_tail = np.min([segment(q, a, b)[0] for a, b in zip(tl[:-1], tl[1:])], 0)
    on = sm(.055, .035, d_tail) * sm(-.285, -.320, y)
    W *= (1 - on * (1 - tail[:, 0]))[:, None]
    for i in range(1, 6):
        W[:, ix[f"Tail{i}"]] += on * tail[:, i]
    # legs: how far a point belongs to the limb, then along it
    J = {n: V(*c) for n, c in form.JOINTS.items()}
    for front in (True, False):
        k = ("shoulder", "elbow", "carpus", "fetlock_f", "pastern_f", "hoof_f") if front else ("hip", "stifle", "hock", "fetlock_h", "pastern_h", "hoof_h")
        at = [J[n] for n in k]
        bs = ("FrontShoulder.", "FrontArm.", "FrontUpperLeg.", "FrontLowerLeg.", "FF.", "FrontHoof.") if front else ("BackShoulder.", "BackLeg.", "BackUpperLeg.", "BackLowerLeg.", "FFB.", "BackHoof.")
        top = J["scapula"] if front else J["hook"]
        c = chain([top] + at, range(6), (.045, .035, .022, .014, .012) if front else (.055, .045, .022, .014, .012))
        if front:
            half = (y > .05) * sm(.045, .070, x + .10 * (.46 - z).clip(0, 1))
            limb = np.maximum(sm(.445, .405, z), sm(.70, .56, z) * sm(.052, .078, x) * sm(.18, .27, y) * sm(.50, .44, y))
            blade = sm(.80, .70, z) * sm(.030, .065, x) * sm(.16, .25, y) * sm(.48, .40, y) * .75
        else:
            half = (y < .05) * sm(.030, .055, x + .10 * (.46 - z).clip(0, 1))
            limb = np.maximum(sm(.50, .44, z), sm(.74, .60, z) * sm(.022, .060, x) * sm(-.03, -.13, y + .30 * (.66 - z)))
            blade = np.zeros(len(P))
        on = np.maximum(limb, blade) * half
        W *= (1 - on)[:, None]
        share = np.where(limb > blade, limb / np.maximum(np.maximum(limb, blade), 1e-9), 0)
        c = c * share[:, None]
        c[:, 0] += 1 - share
        for s, m in (("L", L), ("R", ~L)):
            for i, n in enumerate(bs):
                W[m, ix[n + s]] += (on * c[:, i])[m]
    # head: jaw, ears
    head = W[:, ix["Head"]].copy()
    W[:, ix["Jaw"]] = head * jaw_share
    W[:, ix["Head"]] = head * (1 - jaw_share)
    e = [V(*p) for p in form.EAR]
    d = np.min([segment(q, a, b)[0] for a, b in zip(e[:-1], e[1:])], 0)
    on = sm(.048, .036, d) * np.maximum(sm(.832, .848, z + .25 * (x - .05)), sm(.066, .074, x) * (z > .76)) * (y > .60)
    two = sm(.0, .5, segment(q, e[3], e[5])[1])
    for s, m in (("L", L), ("R", ~L)):
        W[m] *= (1 - on[m])[:, None]
        W[m, ix["Ear1." + s]] += (on * (1 - two))[m]
        W[m, ix["Ear2." + s]] += (on * two)[m]
    # soften over the mesh, less where the forms are small
    from scipy.sparse import coo_matrix
    a = np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]])
    S = coo_matrix((np.ones(len(a) * 2), (np.r_[a[:, 0], a[:, 1]], np.r_[a[:, 1], a[:, 0]])), (len(P),) * 2).tocsr()
    S.data[:] = 1
    S = S.multiply(1 / np.maximum(np.asarray(S.sum(1)), 1)).tocsr()
    soft = (.75 * sm(.10, .20, z) * sm(.70, .62, y) + .06)[:, None]
    for _ in range(14):
        W = W * (1 - soft) + (S @ W) * soft
    return four(W), names


def four(W: np.ndarray) -> np.ndarray:
    k = np.argsort(W, 1)[:, :-4]
    W = W.copy()
    np.put_along_axis(W, k, 0, 1)
    W[W < .004] = 0
    return W / W.sum(1, keepdims=True)


def follow(P, W, p) -> np.ndarray:
    """Weights of other places (locks, a lighter body) from the nearest points of the body."""
    d, i = cKDTree(P).query(p, k=4)
    g = 1 / np.maximum(d, 1e-6) ** 2
    return four((W[i] * (g / g.sum(1, keepdims=True))[..., None]).sum(1))


def deform(S: Solver, names, P, W, R, X) -> np.ndarray:
    out = np.zeros_like(P)
    for i, n in enumerate(names):
        w = W[:, i]
        m = w > 0
        if m.any():
            out[m] += w[m, None] * (X[n] + (P[m] - S.h[n]) @ R[n].T)
    return out
