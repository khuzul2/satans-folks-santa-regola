"""The player's own hands: MakeHuman's (CC0, tools/forge/people/base.py) brought into the rest pose of the first-person skeleton.

The skeleton, its rest pose and every authored grip (assets/forged/fp_arms/*.json) stay as they are: the joints of the new hand lie
exactly on the joints of the old one, and its palm and pads lie where the old ones closed on the handles.
"""
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent / "people"))
from base import FINGERS, Person, _frame, _rot  # noqa: E402

GLB = ROOT / "content_src/models/arms/fp_arms_skeleton.glb"      # the arms before these: skeleton, rest pose and the gloved hand every grip was fitted to
RECIPE = {"id": "fp_arms", "sex": "male", "ages": {"young": 0.45, "old": 0.55}, "muscle": 0.45, "weight": -0.25, "height": 1.82,
          "targets": {"hands/*-hand-fingers-diameter-incr": 0.35}}
THICK = {"hand": 1.02, "thumb": 1.26, "index": 1.17, "middle": 1.17, "ring": 1.17, "pinky": 1.20, "lowerarm": 0.96}      # against the hand's own scale
DEEP = 1.14              # a hand that has worked is thick from back to palm
PAD = 0.0004             # metres the new pads stay behind the old gloved ones
KEEP = 0.075             # metres of forearm above the wrist: the sleeve covers the rest


def skeleton() -> tuple:
    """The game's first-person armature and the heads of its joints (Blender axes, model metres)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(GLB))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    old = next(o for o in bpy.data.objects if o.type == "MESH")
    return arm, old, {b.name: np.array(b.head_local) for b in arm.data.bones}


def skin_of(old) -> dict:
    """The artist's skin: its places and, by bone, its weights."""
    names = {g.index: g.name for g in old.vertex_groups}
    co = np.array([tuple(v.co) for v in old.data.vertices])
    w = {n: np.zeros(len(co)) for n in names.values()}
    for v in old.data.vertices:
        for g in v.groups:
            w[names[g.group]][v.index] = g.weight
    return {"co": co, "w": w}


def child(n: str) -> str | None:
    base, s = n[:-2], n[-2:]
    if base == "lowerarm":
        return "hand" + s
    if base == "hand":
        return "middle_01" + s
    f, k = base.split("_")
    return f"{f}_0{int(k) + 1}{s}" if k != "03" else f"{f}_04_leaf{s}"


class Hands:
    """Both hands on the base mesh's own faces: `v[s]`, `w[s]` (columns `names[s]`), `f`, `ft` of the left one; the right is its mirror."""

    def __init__(self) -> None:
        P = Person(dict(RECIPE, targets={}))               # (first: it clears the scene)
        self.P = P
        at = {n: i for i, n in enumerate(P.names)}
        self.bones = ["lowerarm", "hand"] + [f"{f}_0{k}" for f in FINGERS for k in (1, 2, 3)]
        cols = [at[b + "_l"] for b in self.bones]
        w = P.w[:, cols]
        own = w.sum(1)
        along = (P.v[:, 0] - P.head["hand_l"][0])
        ok = (own > 0.4) & (along > -KEEP)
        keep = [i for i, q in enumerate(P.f) if ok[q].all()]
        self.used = np.unique(np.concatenate([np.array(P.f[i]) for i in keep]))
        new = np.full(len(P.v), -1)
        new[self.used] = np.arange(len(self.used))
        self.f = [[int(new[i]) for i in P.f[k]] for k in keep]
        self.uv = [[P.vt[i] for i in P.ft[k]] for k in keep]
        self.t = P.v[self.used]                                 # in the T-pose: where creases, veins and nails are painted
        self.w = w[self.used] / own[self.used, None]
        self.src = {b: P.head[b + "_l"] for b in self.bones}
        for f in FINGERS:
            self.src[f"{f}_04_leaf"] = P.head[f"{f}_04_leaf_l"]

    def fit(self, H: dict, s: str, old: dict | None = None) -> np.ndarray:
        """The left hand of the base mesh on the joints `H` of side `s`. With `old` (the artist's skin: `co`, `w` by bone) its pads and palm come to
        lie where the old ones did, so that every authored grip still closes."""
        flip = np.array([1.0 if s == "l" else -1.0, 1, 1])
        D = {b: H[f"{b}_{s}"] * flip for b in self.bones}                        # (the right hand is fitted in a mirror)
        was = {b: (old["co"] * flip, old["w"].get(f"{b}_{s}")) for b in self.bones}
        for f in FINGERS:
            D[f"{f}_04_leaf"] = self._tip(D[f"{f}_03"], H[f"{f}_04_leaf_{s}"] * flip, *was[f"{f}_03"])
        S = self.src
        across, Across = S["index_01"] - S["pinky_01"], D["index_01"] - D["pinky_01"]
        size = np.linalg.norm(D["middle_01"] - D["hand"]) / np.linalg.norm(S["middle_01"] - S["hand"])
        self.size = size
        palm = np.cross(D["middle_01"] - D["hand"], Across)
        turn, maps = {}, []
        for b in self.bones:
            c = child(b + "_l")[:-2]
            h, t, Hh, T = S[b], S[c], D[b], D[c]
            ln, LN = np.linalg.norm(t - h), np.linalg.norm(T - Hh)
            d, dd = (t - h) / ln, (T - Hh) / LN
            Q = _rot(turn["hand"] @ d, dd) @ turn["hand"] if b.startswith("thumb") else _frame(dd, Across) @ _frame(d, across).T
            turn[b] = Q
            th = size * THICK[b.split("_")[0]]
            n = palm - dd * (palm @ dd)
            n /= np.linalg.norm(n)
            R = Q @ (th * np.eye(3) + (LN / ln - th) * np.outer(d, d))
            maps.append((h, Hh, (np.eye(3) + (DEEP - 1) * np.outer(n, n)) @ R if b == "hand" else R, dd, n, LN))
        move = np.zeros((len(self.bones), 3))
        for _ in range(6):
            out = sum(self.w[:, k:k + 1] * ((self.t - h) @ R.T + Hh + move[k]) for k, (h, Hh, R, *_r) in enumerate(maps))
            for k, b in enumerate(self.bones):
                _, Hh, _, dd, n, LN = maps[k]
                part = (0.80, 1.0) if b == "lowerarm" else (0.1, 0.95)
                a, z = self._slab(out, self.w[:, k], Hh, dd, LN, part), self._slab(*was[b], Hh, dd, LN, part)
                side = np.cross(n, dd)
                sideways = 0.5 * ((z @ side).max() + (z @ side).min() - (a @ side).max() - (a @ side).min())
                if b.startswith(("thumb", "lowerarm")):
                    down = 0.5 * ((z @ n).max() + (z @ n).min() - (a @ n).max() - (a @ n).min())
                else:
                    down = np.percentile(z @ n, 92) - np.percentile(a @ n, 92) - PAD
                move[k] += 0.7 * (down * n + (0.0 if b == "hand" else sideways) * side)
        self.moved = {b: float(np.linalg.norm(m)) for b, m in zip(self.bones, move)}
        return out * flip

    @staticmethod
    def _slab(co, w, at, d, length, part) -> np.ndarray:
        t = (co - at) @ d / length
        return (co - at)[(w > 0.5) & (t > part[0]) & (t < part[1])]

    @staticmethod
    def _tip(joint, leaf, co, w) -> np.ndarray:
        """Where the old finger ended: its last bone points past the skin and too far back."""
        d = (leaf - joint) / np.linalg.norm(leaf - joint)
        p = co[w > 0.6] - joint
        for _ in range(4):
            t = p @ d
            far = p[t > t.max() - 0.008].mean(0)
            d = far / np.linalg.norm(far)
        return joint + d * (p @ d).max()
