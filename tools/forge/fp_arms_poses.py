"""Authored hand poses for the first-person arms (P3-U). Blender 5.3 only; imported by forge_fp_arms_artist.py and by fp_arms_pose_lab.py.

Procedural per-joint curling failed four times in the game (the fingers stood up like a claw behind the grip), so the fingers are posed HERE, once, round a test
cylinder of the right radius, and the game only plays the result back:

  * a pose is the rotation of every finger joint, kept as the CUMULATIVE rotation of the bone in the frame of the skeleton (a bone's new orientation = delta x
    its rest orientation, the origins follow the chain), which does not depend on how the exporter orients the bones;
  * a pose has a GRIP SOCKET: the frame of the handle (origin on its axis, Y = along the handle towards the thumb, Z = from the axis out through the back of the
    hand, X = Y x Z) in the rest frame of the hand bone. In the game the hand bone sits at (weapon grip frame) x (socket)^-1.

How a fist is made: the cylinder lies in the palm (axis skewed by SKEW from the knuckle line, as the handle of a hammer or a sword does); every finger first closes about
the handle's own axis, joint by joint (knuckle, middle, tip): each joint turns until the skin of its segment touches the cylinder, then stops (a part that was already inside
when the hand was open is not asked to leave). The thumb is found by a search for the pose that lays its pad on the middle of the index finger, outside the handle. The result
is checked by closest-point distance of every skin vertex to the cylinder (allowed penetration PEN_MAX) and looked at in renders (fp_arms_pose_lab.py).

All lengths here are model metres (the node that carries the arms scales them by CombatFeel.arms_scale in the game).
"""
from __future__ import annotations

import hashlib
import json
import math
import os
import tempfile
from pathlib import Path

import bpy
import numpy as np

FINGERS = ["index", "middle", "ring", "pinky"]
CHAIN = FINGERS + ["thumb"]
PEN_MAX = 0.002            # allowed skin penetration into the test cylinder (m, model)
TOUCH_GAP = 0.0006         # a joint stops when its skin is this near the cylinder
BLENDER_TO_GODOT = np.array([[1.0, 0.0, 0.0], [0.0, 0.0, 1.0], [0.0, -1.0, 0.0]])


def rot(axis: np.ndarray, ang: float) -> np.ndarray:
    a = np.asarray(axis, dtype=np.float64)
    a = a / np.linalg.norm(a)
    k = np.array([[0.0, -a[2], a[1]], [a[2], 0.0, -a[0]], [-a[1], a[0], 0.0]])
    return np.eye(3) + math.sin(ang) * k + (1.0 - math.cos(ang)) * (k @ k)


def unit(v: np.ndarray) -> np.ndarray:
    return v / np.linalg.norm(v)


def mat_to_quat(m: np.ndarray) -> list[float]:
    """(w, x, y, z)."""
    from mathutils import Matrix
    q = Matrix(m.tolist()).to_quaternion()
    return [q.w, q.x, q.y, q.z]


class Cyl:
    """A test cylinder: axis point `c`, unit direction `d`, radius `r`, half length `h`."""

    def __init__(self, c: np.ndarray, d: np.ndarray, r: float, h: float = 0.09):
        self.c, self.d, self.r, self.h = np.asarray(c, float), unit(np.asarray(d, float)), r, h

    def radial(self, p: np.ndarray) -> np.ndarray:
        rel = p - self.c
        ax = rel @ self.d
        perp = rel - ax[..., None] * self.d
        return np.linalg.norm(perp, axis=-1), ax

    def depth(self, p: np.ndarray) -> np.ndarray:
        """Penetration (>0 inside) of points; 0 outside or past the ends."""
        rad, ax = self.radial(p)
        return np.where(np.abs(ax) < self.h, np.maximum(self.r - rad, 0.0), 0.0)

    def gap(self, p: np.ndarray) -> np.ndarray:
        """Distance from the surface (negative inside); large past the ends."""
        rad, ax = self.radial(p)
        return np.where(np.abs(ax) < self.h, rad - self.r, 1.0)


class Hand:
    """One hand of the rig built by the forge: rest bones, skin weights and the posing maths."""

    def __init__(self, arm: bpy.types.Object, mesh: bpy.types.Object, side: str):
        self.side = side
        self.sfx = "_" + side
        bones = arm.data.bones
        self.rest: dict[str, tuple[np.ndarray, np.ndarray]] = {}
        for b in bones:
            m = np.array(b.matrix_local)
            self.rest[b.name] = (m[:3, :3].copy(), m[:3, 3].copy())
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in bones}
        me = mesh.data
        n = len(me.vertices)
        self.V0 = np.array([tuple(v.co) for v in me.vertices], dtype=np.float64)
        names = [g.name for g in mesh.vertex_groups]
        wts: dict[str, np.ndarray] = {}
        for v in me.vertices:
            for g in v.groups:
                nm = names[g.group]
                if nm not in wts:
                    wts[nm] = np.zeros(n)
                wts[nm][v.index] = g.weight
        self.W = wts
        self.hand_names = [b for b in self.rest if b.endswith(self.sfx) and b.split("_")[0] in ("hand", "palm", "index", "middle", "ring", "pinky", "thumb")]
        tot = sum((wts[b] for b in self.hand_names if b in wts), np.zeros(n))
        self.hv = np.where(tot > 0.5)[0]                                 # the skin of this hand (palm, fingers; not the forearm)
        self.chain_bones = {c: [f"{c}_0{k}{self.sfx}" for k in (1, 2, 3)] for c in CHAIN}
        self.leaf = {c: f"{c}_04_leaf{self.sfx}" for c in CHAIN}
        self.rest_pose = {}
        # frame of the open hand: f along the fingers, g along the knuckles (little finger to index), n out of the palm
        o = lambda nm: self.rest[nm][1]
        W = o("hand" + self.sfx)
        self.W0 = W
        f = unit(o("middle_01" + self.sfx) - W)
        g = o("index_01" + self.sfx) - o("pinky_01" + self.sfx)
        g = unit(g - f * (g @ f))                                          # little finger -> index finger
        nn = unit(np.cross(f, g))
        if side == "r":
            nn = -nn                                                       # n points out of the palm (the right hand is the mirror of the left)
        self.f, self.g, self.n = f, g, nn
        self.abd_sign = 1.0 if side == "r" else -1.0                         # a positive abduction turns a finger towards the little finger on either hand
        # per-segment vertex sets: the vertices whose largest hand weight is that bone
        stack = np.array([wts[b] if b in wts else np.zeros(n) for b in self.hand_names])
        arg = np.argmax(stack, axis=0)
        mx = np.max(stack, axis=0)
        self.seg: dict[str, np.ndarray] = {}
        for ci, c in enumerate(CHAIN):
            for k, b in enumerate(self.chain_bones[c]):
                bi = self.hand_names.index(b)
                self.seg[b] = np.where((arg == bi) & (mx > 0.4))[0]
        palm_i = [self.hand_names.index(b) for b in ("hand" + self.sfx, "palm" + self.sfx)]
        self.palm_v = np.where(np.isin(arg, palm_i) & (mx > 0.5))[0]
        self.chain_v: dict[str, np.ndarray] = {}
        for c in CHAIN:
            idx = np.zeros(n, dtype=bool)
            for b in self.chain_bones[c]:
                if b in wts:
                    idx |= wts[b] > 1e-4
            self.chain_v[c] = np.where(idx)[0]

    # ---- posing -------------------------------------------------------------------------------------------------------------------------

    def chain_world(self, c: str, deltas: list[np.ndarray]) -> list[tuple[np.ndarray, np.ndarray]]:
        """New (rotation delta, origin) per joint of chain c from the cumulative rotations `deltas` (hand at rest)."""
        names = self.chain_bones[c]
        out = []
        o = self.rest[names[0]][1].copy()
        for k, b in enumerate(names):
            out.append((deltas[k], o.copy()))
            if k < 2:
                o = o + deltas[k] @ (self.rest[names[k + 1]][1] - self.rest[b][1])
        return out

    def skin(self, poses: dict[str, list[np.ndarray]], only: list[str] | None = None) -> np.ndarray:
        """Posed positions of every hand vertex (hand at rest, the chains in `poses` bent; others rest)."""
        V = self.V0.copy()
        acc = np.zeros_like(V)
        used = np.zeros(len(V))
        for c, deltas in poses.items():
            for k, (D, o) in enumerate(self.chain_world(c, deltas)):
                b = self.chain_bones[c][k]
                w = self.W.get(b)
                if w is None:
                    continue
                orest = self.rest[b][1]
                acc += w[:, None] * ((self.V0 - orest) @ D.T + o)
                used += w
        # the rest of the weight stays where it was (bones not in `poses`)
        return acc + (1.0 - used)[:, None] * self.V0

    def tip(self, c: str, deltas: list[np.ndarray], frac: float = 0.69) -> np.ndarray:
        """Where the pad of the fingertip is (a share of the way from the last joint to the leaf bone, which stands past the skin)."""
        ch = self.chain_world(c, deltas)
        last = self.chain_bones[c][2]
        lf = self.leaf[c]
        D, o = ch[2]
        off = (self.rest[lf][1] - self.rest[last][1]) * frac
        return o + D @ off

    # ---- the fist -------------------------------------------------------------------------------------------------------------------------

    def finger_deltas(self, c: str, abd: float, flex: list[float], twist: float = 0.0) -> list[np.ndarray]:
        """A finger turned `abd` about the palm normal at the knuckle (positive: towards the little finger), then bent by `flex` (radians per joint, positive closes)."""
        R_abd, h, s = self.hinge(c, abd)
        out = []
        cum = R_abd
        for k in range(3):
            cum = rot(h, s * flex[k]) @ cum if k == 0 else rot(h, s * flex[k]) @ cum
            out.append(cum.copy())
        if twist != 0.0:
            ax = unit(self.rest[self.chain_bones[c][1]][1] - self.rest[self.chain_bones[c][0]][1])
            T = rot(R_abd @ ax, twist)
            out = [T @ d for d in out]
        return out

    def close_finger(self, c: str, cyl: Cyl, abd: float, limits: tuple[float, float, float] = (1.75, 1.95, 1.4), share: tuple[float, float, float] = (1.0, 1.0, 1.0),
                     gap: float = TOUCH_GAP, twist: float = 0.0, pre: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> list[float]:
        """Closes the joints of finger c one after the other until the skin of each segment touches the cylinder. Returns the flex of each joint (radians)."""
        flex = [pre[0], pre[1], pre[2]]
        names = self.chain_bones[c]

        def clear(fl: list[float], k: int, live: np.ndarray) -> float:
            d = self.finger_deltas(c, abd, fl, twist)
            ch = self.chain_world(c, d)
            idx = self.seg[names[k]]
            if len(idx) == 0:
                return 1.0
            D, o = ch[k]
            p = (self.V0[idx] - self.rest[names[k]][1]) @ D.T + o
            # parents move the child's skin too: the segment's vertices follow the whole chain
            p = self.skin({c: d})[idx]
            g_ = cyl.gap(p)
            return float(np.min(np.where(live, g_, 1.0))) if live.any() else 1.0

        for k in range(3):
            idx = self.seg[names[k]]
            p0 = self.skin({c: self.finger_deltas(c, abd, flex, twist)})[idx]
            live = cyl.gap(p0) > gap + 0.001 if len(idx) else np.zeros(0, bool)      # parts already inside do not stop the joint
            lo, hi = flex[k], limits[k] * share[k]
            if clear(flex[:k] + [hi] + flex[k + 1:], k, live) > gap:
                flex[k] = hi
                continue
            for _ in range(22):
                mid = (lo + hi) * 0.5
                if clear(flex[:k] + [mid] + flex[k + 1:], k, live) > gap:
                    lo = mid
                else:
                    hi = mid
            flex[k] = lo
        return flex


    # ---- fitting (vectorised grid search) --------------------------------------------------------------------------------------------------

    def hinge(self, c: str, abd: float) -> tuple[np.ndarray, np.ndarray, float]:
        """(abduction matrix, flexion axis, sign) of finger c turned abd about the palm normal."""
        R_abd = rot(self.n, abd * self.abd_sign)
        h = R_abd @ self.g
        names = self.chain_bones[c]
        f0 = unit(self.rest[names[1]][1] - self.rest[names[0]][1])
        s = 1.0 if (rot(h, 0.1) @ f0) @ self.n > f0 @ self.n else -1.0
        return R_abd, h, s

    def fit_finger(self, c: str, cyl: Cyl, abd: float, lim=(1.75, 1.95, 1.4), step_deg: float = 5.0, want=(70.0, 95.0, 55.0), pen_max: float = PEN_MAX,
                   targets: tuple[float, float, float] = (0.0, 0.0, 0.0), psi: tuple[float, float, float] | None = (100.0, 170.0, 230.0),
                   psi_w: float = 0.5, seg_w: tuple[float, float, float] = (1.0, 1.0, 1.0)) -> tuple[list[float], dict]:
        """Grid search of the flexion (knuckle, middle joint, tip) of finger c that lays all three segments on the cylinder with no skin more than pen_max inside it.
        Returns the flexions and a report (gap of each segment, worst penetration, cost)."""
        names = self.chain_bones[c]
        R_abd, h, s = self.hinge(c, abd)
        idx = self.chain_v[c]
        V = self.V0[idx]
        w = np.array([self.W[b][idx] if b in self.W else np.zeros(len(idx)) for b in names]).T          # (N, 3)
        rest_part = 1.0 - w.sum(axis=1)
        o_rest = [self.rest[b][1] for b in names]
        t = np.radians(np.arange(0.0, 180.0, step_deg))
        a1 = t[t <= lim[0] + 1e-6]
        a2 = t[t <= lim[1] + 1e-6]
        a3 = t[t <= lim[2] + 1e-6]
        G1, G2, G3 = np.meshgrid(a1, a2, a3, indexing="ij")
        th_all = np.stack([G1.ravel(), G2.ravel(), G3.ravel()], axis=1)       # (K, 3)
        best = None
        for c0 in range(0, len(th_all), 6000):
            th = th_all[c0:c0 + 6000]
            got = self._fit_chunk(c, cyl, th, names, R_abd, h, s, idx, V, w, rest_part, o_rest, targets, psi, psi_w, pen_max, want, seg_w)
            if best is None or got[0] < best[0]:
                best = got
        return best[1], best[2]

    def _fit_chunk(self, c, cyl, th, names, R_abd, h, s, idx, V, w, rest_part, o_rest, targets, psi, psi_w, pen_max, want, seg_w):
        K = len(th)
        phi = np.cumsum(th, axis=1) * s                                       # cumulative flexion of each joint
        k_ = np.array([[0.0, -h[2], h[1]], [h[2], 0.0, -h[0]], [-h[1], h[0], 0.0]])
        # D_j = R(h, phi_j) @ R_abd  (K,3,3)
        def Dj(j: int) -> np.ndarray:
            ph = phi[:, j][:, None, None]
            R = np.eye(3)[None] + np.sin(ph) * k_[None] + (1.0 - np.cos(ph)) * (k_ @ k_)[None]
            return R @ R_abd[None]
        D = [Dj(j) for j in range(3)]
        o = [np.tile(o_rest[0], (K, 1))]
        o.append(o[0] + np.einsum("kij,j->ki", D[0], o_rest[1] - o_rest[0]))
        o.append(o[1] + np.einsum("kij,j->ki", D[1], o_rest[2] - o_rest[1]))
        P_ = np.zeros((K, len(idx), 3))
        for j in range(3):
            loc = V - o_rest[j]                                               # (N,3)
            P_ += w[:, j][None, :, None] * (np.einsum("kij,nj->kni", D[j], loc) + o[j][:, None, :])
        P_ += rest_part[None, :, None] * V[None]
        rad, ax = cyl.radial(P_)
        gapv = np.where(np.abs(ax) < cyl.h, rad - cyl.r, 1.0)                 # (K,N)
        seg_gap = []
        seg_psi = []
        u = -self.n - cyl.d * (-self.n @ cyl.d)
        u = unit(u)
        e = self.f - cyl.d * (self.f @ cyl.d)
        e = unit(e - u * (e @ u))
        for j in range(3):
            sel = np.where(np.isin(idx, self.seg[names[j]]))[0]
            seg_gap.append(gapv[:, sel].min(axis=1) if len(sel) else np.zeros(K))
            if len(sel):
                arg = np.argmin(gapv[:, sel], axis=1)
                pt = P_[np.arange(K), sel[arg]] - cyl.c
                pt = pt - (pt @ cyl.d)[:, None] * cyl.d
                seg_psi.append(np.degrees(np.arctan2(pt @ e, pt @ u)) % 360.0)
            else:
                seg_psi.append(np.zeros(K))
        pen = np.maximum(-(gapv.min(axis=1)), 0.0)
        # pad point of the last segment: how far round the cylinder it has gone (angle from the palm's side)
        cost = np.zeros(K)
        for j in range(3):
            cost += (np.maximum(seg_gap[j] - targets[j], 0.0) * 1000.0) ** 2 * (1.0 if j < 2 else 1.5) * seg_w[j]
            cost += (np.maximum(-seg_gap[j] + targets[j], 0.0) * 1000.0) ** 2 * 0.5 * seg_w[j]
        cost += (np.maximum(pen - pen_max, 0.0) * 1000.0) ** 2 * 30.0
        if psi is not None:
            for j in range(3):
                dpsi = (seg_psi[j] - psi[j] + 180.0) % 360.0 - 180.0
                cost += psi_w * (dpsi / 30.0) ** 2 * seg_w[j]
        deg = np.degrees(th)
        cost += 1e-3 * (((deg[:, 0] - want[0]) / 10.0) ** 2 + ((deg[:, 1] - want[1]) / 10.0) ** 2 + ((deg[:, 2] - want[2]) / 10.0) ** 2)
        i = int(np.argmin(cost))
        rep = {"gaps_mm": [round(float(g[i]) * 1000, 2) for g in seg_gap], "pen_mm": round(float(pen[i]) * 1000, 2), "cost": round(float(cost[i]), 3),
               "psi": [round(float(p_[i]), 0) for p_ in seg_psi]}
        return float(cost[i]), [float(x) for x in th[i]], rep


    # ---- the thumb ----------------------------------------------------------------------------------------------------------------------

    def finger_radius(self, c: str = "index") -> float:
        """Mean radius of the skin round the axis of the middle segment of finger c (model metres)."""
        names = self.chain_bones[c]
        a, b = self.rest[names[1]][1], self.rest[names[2]][1]
        ax = unit(b - a)
        idx = self.seg[names[1]]
        rel = self.V0[idx] - a
        perp = rel - (rel @ ax)[:, None] * ax
        return float(np.median(np.linalg.norm(perp, axis=1)))

    def chain_batch(self, c: str, D: np.ndarray, idx: np.ndarray | None = None) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """Posed skin of chain c for a batch of cumulative rotations D (K,3,3,3) (joint, 3x3): (positions (K,N,3), vertex ids, joint origins (K,3,3))."""
        names = self.chain_bones[c]
        idx = self.chain_v[c] if idx is None else idx
        V = self.V0[idx]
        w = np.array([self.W[b][idx] if b in self.W else np.zeros(len(idx)) for b in names]).T
        o_rest = [self.rest[b][1] for b in names]
        K = D.shape[0]
        o = [np.tile(o_rest[0], (K, 1))]
        o.append(o[0] + np.einsum("kij,j->ki", D[:, 0], o_rest[1] - o_rest[0]))
        o.append(o[1] + np.einsum("kij,j->ki", D[:, 1], o_rest[2] - o_rest[1]))
        P_ = (1.0 - w.sum(axis=1))[None, :, None] * V[None]
        for j in range(3):
            P_ = P_ + w[:, j][None, :, None] * (np.einsum("kij,nj->kni", D[:, j], V - o_rest[j]) + o[j][:, None, :])
        return P_, idx, np.stack(o, axis=1)

    def fit_thumb(self, cyl: Cyl, fingers: dict[str, list[np.ndarray]], target_finger: str = "index", pad_gap: float = 0.0, seed: int = 7,
                  rounds: int = 7, over: float = 0.0, lateral: float = 0.0, target: np.ndarray | None = None) -> tuple[list[np.ndarray], dict]:
        """The thumb lies over the middle segment of the `target_finger` (outside the handle), its pad on the skin there; keeps clear of the handle and of the fingers
        by PEN_MAX. A random search that narrows round the best pose of each round. Returns the cumulative rotations of the thumb's three joints."""
        rng = np.random.default_rng(seed)
        names = self.chain_bones["thumb"]
        rho = self.finger_radius("index")
        # capsules of the other fingers: posed joints and tip
        caps = []
        for fn in ("index", "middle", "ring"):
            ch = self.chain_world(fn, fingers[fn])
            pts = [o for (_d, o) in ch] + [self.tip(fn, fingers[fn], 1.0)]
            for j in range(3):
                caps.append((pts[j], pts[j + 1]))
        capA = np.array([c_[0] for c_ in caps])
        capB = np.array([c_[1] for c_ in caps])
        ch = self.chain_world(target_finger, fingers[target_finger])
        p2, p3 = ch[1][1], ch[2][1]
        mid = p2 * (0.5 - lateral) + p3 * (0.5 + lateral)
        rad, ax = cyl.radial(mid)
        perp = (mid - cyl.c) - ((mid - cyl.c) @ cyl.d) * cyl.d
        out = unit(perp)
        T = mid + out * (rho + 0.0055 + pad_gap)
        if target is not None:
            T = np.asarray(target, float)
        seg_idx = np.concatenate([self.seg[b] for b in names])
        V = self.V0[self.chain_v["thumb"]]
        thumb_sel = np.where(np.isin(self.chain_v["thumb"], seg_idx))[0]
        tipv = self.rest[self.leaf["thumb"]][1] - self.rest[names[2]][1]

        def evaluate(rv: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
            K = rv.shape[0]
            D = np.zeros((K, 3, 3, 3))
            cum = np.tile(np.eye(3), (K, 1, 1))
            for j in range(3):
                for kk in range(K):
                    cum[kk] = rot_vec(rv[kk, j]) @ cum[kk]
                D[:, j] = cum
            Pp, idx, o = self.chain_batch("thumb", D)
            # pad point
            tipp = o[:, 2] + np.einsum("kij,j->ki", D[:, 2], tipv * 0.69)
            cost = (np.linalg.norm(tipp - T, axis=1) * 100.0) ** 2
            radk, axk = cyl.radial(Pp[:, thumb_sel])
            gap = np.where(np.abs(axk) < cyl.h, radk - cyl.r, 1.0)
            pen = np.maximum(-gap.min(axis=1), 0.0)
            cost += (np.maximum(pen - PEN_MAX, 0.0) * 1000.0) ** 2 * 6.0
            # fingers: distance of thumb skin points to the capsules' axes (skin must stay outside rho - PEN_MAX)
            sub = Pp[:, thumb_sel[::3]]
            worst = np.zeros(K)
            for a, b in zip(capA, capB):
                ab = b - a
                t_ = np.clip(((sub - a) @ ab) / (ab @ ab), 0.0, 1.0)
                dist = np.linalg.norm(sub - (a + t_[..., None] * ab), axis=2)
                worst = np.maximum(worst, np.maximum((rho - PEN_MAX) - dist, 0.0).max(axis=1))
            cost += (worst * 1000.0) ** 2 * 3.0
            cost += 0.3 * (np.linalg.norm(rv, axis=2) ** 2).sum(axis=1)
            return cost, D

        mean = np.zeros((3, 3))
        sig = 0.5
        best_c, best_rv = 1e18, None
        for rd in range(rounds):
            n = 6000 if rd == 0 else 3000
            rv = mean[None] + rng.normal(0.0, sig, size=(n, 3, 3))
            cost, _D = evaluate(rv)
            i = int(np.argmin(cost))
            if cost[i] < best_c:
                best_c, best_rv = float(cost[i]), rv[i].copy()
                mean = best_rv.copy()
            sig *= 0.6
        cost, D = evaluate(best_rv[None])
        tipp = None
        rep = {"cost": round(best_c, 2), "target": [round(float(x), 4) for x in T], "rv_deg": [[round(math.degrees(float(x)), 0) for x in r_] for r_ in best_rv]}
        return [D[0, j] for j in range(3)], rep


def rot_vec(v: np.ndarray) -> np.ndarray:
    a = float(np.linalg.norm(v))
    if a < 1e-9:
        return np.eye(3)
    return rot(v / a, a)


# ---- whole poses ------------------------------------------------------------------------------------------------------------------------------

ARMS_SCALE = 1.25                  # CombatFeel.arms_scale: the node that carries the arms scales the model metres by this

# pose name -> how it is made. Radii are WORLD metres (what the player sees); the hand is solved in model metres (radius / ARMS_SCALE).
FIST_SPECS: dict[str, dict] = {
    "fist_23": {"r": 0.0115, "alpha": 20, "step": 4},
    "fist_30": {"r": 0.0150, "alpha": 20, "step": 4},
    "fist_38": {"r": 0.0188, "alpha": 20, "step": 4},
    "fist_52": {"r": 0.0260, "alpha": 20, "step": 4, "psi_w": 0.2},
    "pole_38": {"r": 0.0195, "alpha": 8, "step": 4},
    "pole_60": {"r": 0.0300, "alpha": 8, "step": 4, "psi_w": 0.2},
    "bow_grip": {"r": 0.0215, "alpha": 20, "step": 4},
    "lantern_bail": {"r": 0.0040, "alpha": 20, "step": 4, "psi": None},
}
PLACE_GRID = {"q": (0.0, 0.008, 0.016), "lift": (-0.004, -0.002, 0.0)}


def palm_centre(hand: Hand) -> np.ndarray:
    o = lambda nm: hand.rest[nm][1]
    return (o("middle_01" + hand.sfx) + o("hand" + hand.sfx)) * 0.5


def place_cylinder(hand: Hand, r: float, alpha_deg: float, q: float, lift: float, half: float = 0.05) -> Cyl:
    alpha = math.radians(alpha_deg)
    d = math.cos(alpha) * hand.g + math.sin(alpha) * hand.f
    Q = hand.rest["middle_01" + hand.sfx][1] - hand.f * q
    rel = hand.V0[hand.palm_v] - Q
    m = (np.abs(rel @ hand.f) < 0.01) & (np.abs(rel @ hand.g) < 0.012)
    h = float((rel[m] @ hand.n).max())
    return Cyl(Q + hand.n * (h + r + lift), d, r, half)


def grip_frame(hand: Hand, cyl: Cyl) -> tuple[np.ndarray, np.ndarray]:
    """The handle frame in the open hand's space (Blender axes): origin on the axis under the palm centre, Y along the handle (towards the thumb), Z out of the back of the hand."""
    pc = palm_centre(hand)
    org = cyl.c + cyl.d * ((pc - cyl.c) @ cyl.d)
    Y = cyl.d
    Z = -hand.n - Y * (-hand.n @ Y)
    Z = unit(Z)
    X = np.cross(Y, Z)
    return org, np.stack([X, Y, Z], axis=1)


def solve_fist(hand: Hand, name: str, spec: dict, log=print) -> dict:
    r = spec["r"] / ARMS_SCALE
    psi = spec.get("psi", (100.0, 170.0, 230.0))
    psi_w = spec.get("psi_w", 0.5)
    lim = spec.get("lim", (1.75, 1.95, 1.4))
    best = None
    if "place" in spec:
        grid = [spec["place"]]
    else:
        grid = [(spec["alpha"], q, lift) for q in PLACE_GRID["q"] for lift in PLACE_GRID["lift"]]
    for alpha_d, q, lift in grid:
        cyl = place_cylinder(hand, r, alpha_d, q, lift)
        abd = math.radians(alpha_d) * spec.get("abd", 0.9)
        tot = 0.0
        for fn in FINGERS:
            _fl, rep = hand.fit_finger(fn, cyl, abd, lim=lim, step_deg=7.0, psi=psi, psi_w=psi_w)
            tot += rep["cost"]
        tot += (cyl.depth(hand.V0[hand.palm_v]).max() * 1000.0) ** 2 * 4.0
        if best is None or tot < best[0]:
            best = (tot, alpha_d, q, lift)
    _, alpha_d, q, lift = best
    log(f"  {name} {hand.side}: placement alpha={alpha_d} q={q} lift={lift} scan cost {best[0]:.1f}")
    cyl = place_cylinder(hand, r, alpha_d, q, lift)
    abd = math.radians(alpha_d) * spec.get("abd", 0.9)
    poses: dict[str, list[np.ndarray]] = {}
    reps = {}
    for fn in FINGERS:
        fl, rep = hand.fit_finger(fn, cyl, abd, lim=lim, step_deg=spec.get("step", 4), psi=psi, psi_w=psi_w)
        poses[fn] = hand.finger_deltas(fn, abd, fl)
        reps[fn] = {"flex_deg": [round(math.degrees(x)) for x in fl], **rep}
    poses["thumb"], reps["thumb"] = hand.fit_thumb(cyl, poses)
    return finish_pose(hand, name, cyl, poses, reps, {"alpha": alpha_d, "q": q, "lift": lift})


def finish_pose(hand: Hand, name: str, cyl: Cyl | None, poses: dict, reps: dict, extra: dict) -> dict:
    V = hand.skin(poses)
    pen = {}
    if cyl is not None:
        for nm, idx in [("palm", hand.palm_v)] + [(b, hand.seg[b]) for c in CHAIN for b in hand.chain_bones[c]]:
            pen[nm] = round(float(cyl.depth(V[idx]).max()) * 1000.0, 2)
    out = {"name": name, "side": hand.side, "cyl": cyl, "poses": poses, "reports": reps, "pen_mm": pen, "extra": extra}
    if cyl is not None:
        out["socket"] = grip_frame(hand, cyl)
    return out


def to_godot_quat(D: np.ndarray) -> list[float]:
    """A rotation delta of the skeleton frame in Blender axes -> the same rotation in Godot's skeleton axes (x, y, z, w order, as Quaternion(x, y, z, w) takes it)."""
    Dg = BLENDER_TO_GODOT @ D @ BLENDER_TO_GODOT.T
    w, x, y, z = mat_to_quat(Dg)
    if w < 0.0:
        w, x, y, z = -w, -x, -y, -z
    return [round(x, 6), round(y, 6), round(z, 6), round(w, 6)]


def pose_to_json(hand: Hand, sol: dict) -> dict:
    bones = {}
    for c, ds in sol["poses"].items():
        for k, b in enumerate(hand.chain_bones[c]):
            bones[b] = to_godot_quat(ds[k])
    res = {"bones": bones, "pads": {}}
    for c in CHAIN:
        if c in sol["poses"]:
            tip = BLENDER_TO_GODOT @ hand.tip(c, sol["poses"][c], 0.69)
            res["pads"][c] = [round(float(x), 5) for x in tip]
    if "socket" in sol:
        org, B = sol["socket"]
        og = BLENDER_TO_GODOT @ org
        Bg = BLENDER_TO_GODOT @ B
        res["socket"] = {"origin": [round(float(x), 6) for x in og], "basis": [[round(float(x), 6) for x in Bg[:, j]] for j in range(3)]}
    if sol.get("cyl") is not None:
        res["radius"] = round(sol["cyl"].r, 6)
    return res


STRING_R = 0.0020                   # world metres: a bowstring


STRING_THUMB = (10.0, -4.0, 18.0, 20.0)      # P3-V: the thumb lies easy beside the first finger (the search folded it into the palm with a joint turned 100 degrees)


def bend_thumb(hand: Hand, deg: tuple) -> list[np.ndarray]:
    """The thumb bent by hand, degrees: root about its hinge (positive closes), root sideways, middle joint, tip. The hinge is the axis of the artist's own rest bend, reversed."""
    n = hand.chain_bones["thumb"]
    o = [hand.rest[b][1] for b in n] + [hand.rest[hand.leaf["thumb"]][1]]
    t = [unit(o[k + 1] - o[k]) for k in range(3)]
    h0 = -unit(np.cross(t[1], t[2]))
    h = [unit(h0 - x * (h0 @ x)) for x in t]
    a = [math.radians(x) for x in deg]
    root = rot(h[0], a[0]) @ rot(np.cross(h[0], t[0]), a[1] * hand.abd_sign)
    mid = root @ rot(h[1], a[2])
    return [root, mid, mid @ rot(h[2], a[3])]


def solve_string(hand: Hand, name: str = "string_pinch", log=print) -> dict:
    """Three fingers hooked on a string (the arrow runs between the first and the second), the little finger and the thumb folded into the palm."""
    r = STRING_R / ARMS_SCALE
    hook = {"index": (20.0, 92.0, 24.0), "middle": (22.0, 98.0, 28.0), "ring": (24.0, 100.0, 30.0)}
    abd = {"index": 7.0, "middle": 1.0, "ring": -4.0, "pinky": -10.0}        # the first finger stands a little off the second, to leave room for the arrow
    poses: dict[str, list[np.ndarray]] = {}
    for fn, fl in hook.items():
        poses[fn] = hand.finger_deltas(fn, math.radians(abd[fn]), [math.radians(x) for x in fl])
    # the string lies in the crease of the middle finger's middle joint, across the three fingers
    ch = hand.chain_world("middle", poses["middle"])
    p1, p2, p3 = ch[0][1], ch[1][1], ch[2][1]
    inward = unit(unit(p1 - p2) + unit(p3 - p2))
    idx = np.concatenate([hand.seg["middle" + "_01" + hand.sfx], hand.seg["middle" + "_02" + hand.sfx]])
    V = hand.skin({"middle": poses["middle"]})
    lo, hi = 0.0, 0.03
    for _ in range(30):
        mid = (lo + hi) * 0.5
        c = Cyl(p2 + inward * mid, hand.g, r, 0.05)
        if float(c.gap(V[idx]).min()) > 0.0003:
            hi = mid
        else:
            lo = mid
    cyl = Cyl(p2 + inward * hi, hand.g, r, 0.05)
    # each hooked finger closes its first two joints on the string
    reps = {}
    for fn, fl in hook.items():
        pre = [math.radians(x) for x in fl]
        got, rep = hand.fit_finger(fn, cyl, math.radians(abd[fn]), lim=(1.2, 2.0, 1.0), step_deg=3, psi=None, seg_w=(1.0, 1.0, 0.0), want=fl)
        poses[fn] = hand.finger_deltas(fn, math.radians(abd[fn]), got)
        reps[fn] = {"flex_deg": [round(math.degrees(x)) for x in got], **rep}
    poses["pinky"] = hand.finger_deltas("pinky", math.radians(abd["pinky"]), [math.radians(x) for x in (70.0, 100.0, 55.0)])
    poses["thumb"] = bend_thumb(hand, STRING_THUMB)
    reps["thumb"] = {"bend_deg": list(STRING_THUMB)}
    return finish_pose(hand, name, cyl, poses, reps, {})


def solve_relaxed(hand: Hand, name: str = "relaxed", log=print) -> dict:
    """The open hand as it hangs: the fingers a little curled and fanned, more towards the little finger."""
    flex = {"index": (10.0, 20.0, 12.0), "middle": (14.0, 26.0, 14.0), "ring": (18.0, 30.0, 16.0), "pinky": (22.0, 34.0, 18.0)}
    abd = {"index": -3.0, "middle": 0.0, "ring": 3.0, "pinky": 7.0}
    poses = {fn: hand.finger_deltas(fn, math.radians(abd[fn]), [math.radians(x) for x in fl]) for fn, fl in flex.items()}
    poses["thumb"] = [rot_vec(np.array(v)) for v in ((0.0, 0.0, 0.0),)] * 3
    cyl = Cyl(palm_centre(hand), hand.f, 0.001, 0.02)         # a frame, not a handle: Y along the fingers, Z out of the back of the hand
    sol = finish_pose(hand, name, None, poses, {}, {})
    org = palm_centre(hand)
    Y = hand.f
    Z = unit(-hand.n - Y * (-hand.n @ Y))
    sol["socket"] = (org, np.stack([np.cross(Y, Z), Y, Z], axis=1))
    return sol


def solve_named(hand: Hand, name: str, log=print) -> dict:
    if name in FIST_SPECS:
        return solve_fist(hand, name, FIST_SPECS[name], log)
    if name == "string_pinch":
        return solve_string(hand, name, log)
    if name == "relaxed":
        return solve_relaxed(hand, name, log)
    raise KeyError(name)


POSE_NAMES = ["fist_23", "fist_30", "fist_38", "fist_52", "pole_38", "pole_60", "bow_grip", "string_pinch", "lantern_bail", "relaxed"]


def cache_path(name: str, side: str) -> Path:
    key = hashlib.sha1(Path(__file__).read_bytes()).hexdigest()[:10]
    d = Path(os.environ.get("FP_ARMS_POSE_CACHE", Path(tempfile.gettempdir()) / "sfsr_pose_cache"))
    d.mkdir(parents=True, exist_ok=True)
    return d / f"{name}_{side}_{key}.json"


def solve_json(hand: Hand, name: str, log=print) -> tuple[dict, dict | None]:
    """The pose as a JSON-able dict (Godot skeleton axes), from the cache when this file has not changed since; also the solution when it was just made."""
    path = cache_path(name, hand.side)
    if path.exists():
        return json.loads(path.read_text()), None
    sol = solve_named(hand, name, log)
    j = pose_to_json(hand, sol)
    j["pen_mm"] = sol["pen_mm"]
    j["reports"] = {k: v for k, v in sol["reports"].items()}
    path.write_text(json.dumps(j))
    return j, sol


def write_all(hands: dict[str, Hand], out: Path, log=print) -> dict:
    """Every pose for both hands, written to `out` (fp_arms_poses.json) in Godot's skeleton axes (see the module doc)."""
    table = {"version": 1, "arms_scale": ARMS_SCALE, "poses": {}}
    kept = json.loads(out.read_text())["poses"] if out.exists() else {}               # rows of other scripts (tools/forge/craft/grips.py) stay
    for name in POSE_NAMES:
        table["poses"][name] = {}
        for side, hand in hands.items():
            j, _sol = solve_json(hand, name, log)
            j.pop("reports", None)
            table["poses"][name][side] = j
    table["poses"].update({name: row for name, row in kept.items() if name not in table["poses"]})
    out.write_text(json.dumps(table, indent=1))
    return table
