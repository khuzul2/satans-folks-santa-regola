"""After `export`, for finished files: hem_tuck.py [--dry] <id> [...]. Cloth has its open edges folded in by about 13 mm (export.py, `hems`). Where a
hood lies in a tight roll, that fold comes out through the cloth on the other side as a grey tooth. Here each fold is made only as deep as
the cloth leaves room for, at rest and in a few poses (needs <work>/poses.json). Works on both .glb of <id>; nothing but the places of the fold's own corners changes.
"""
import sys

import numpy as np

from base import Vector, tree
from neck import ASSETS, Skin
from poses import clip_poses, fk, glb, pose_at

DEEP_M = .01201                              # the fold as `hems` makes it; nothing else on a body has just these two lengths
ROOM_M = .0008                               # it ends this far short of the cloth beyond, which moves a little with the body

POSES = (("Idle", 0), ("Walk", .3), ("Walk", .8), ("Idle_FoldArms", .5), ("Sitting_Idle", .3), ("Interact", .5))


def folds(s: Skin):
    """Welded number of each vertex, and the folds: the edge's corner, the corner that is folded behind it, the fold's end."""
    _, w = np.unique(np.round(s.V.astype(float), 5), axis=0, return_inverse=True)
    w = w.reshape(-1)
    P = np.zeros((w.max() + 1, 3))
    P[w] = s.V
    F = w[s.F]
    e = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1)
    ed, n = np.unique(e, axis=0, return_counts=True)
    ring = np.zeros(len(P), bool)
    ring[ed[n == 1].ravel()] = True
    near = [[] for _ in range(len(P))]
    for p, q in ed:
        near[p].append(q)
        near[q].append(p)
    out = []
    for b in np.nonzero(ring)[0]:
        for a in near[b]:
            if ring[a]:
                continue
            l = np.linalg.norm(P[a] - P[b])
            for v in near[a]:
                k = np.linalg.norm(P[v] - P[a])
                if v != b and not ring[v] and abs(l / DEEP_M - 1) < .03 and abs(l / max(k, 1e-9) / 3.2996 - 1) < .03:
                    out.append((v, a, b))
    return w, P, F, np.array(sorted(set(out))).reshape(-1, 3)


def places(path, s: Skin, first) -> list:
    """The corners at rest and as they stand in a few poses, where a fold can come through that has room enough at rest."""
    out = [s.V[first].astype(float)]
    if "JOINTS_0" in s.j["meshes"][0]["primitives"][0]["attributes"]:
        G, Q = glb(path), clip_poses()
        W, J, x = G["w"][first], G["j"][first], np.c_[out[0], np.ones(len(first))]
        for clip, t in POSES:
            M = fk(G, pose_at(Q, clip, t)["m"])
            T = np.einsum("vk,vkij->vij", W, np.stack([M[b][:3] for b in G["bones"]])[J])
            out.append(np.einsum("vij,vj->vi", T, x))
    return out


def room(P, F, S, own) -> dict:
    """Fold's end -> the share of its depth that the cloth leaves room for."""
    cloth = F[~own[F].any(1)]
    t = tree(P, cloth.tolist())
    part = {}
    for i, f in enumerate(cloth):
        for v in f:
            part.setdefault(v, set()).add(i)
    left = {}
    for v, a, b in S:
        d = P[b] - P[a]
        l = np.linalg.norm(d)
        o = P[a] - d / l * .0004
        hit = t.ray_cast(Vector(o), Vector(d / l), l + ROOM_M)
        k = 1.0
        if hit[0] is not None and hit[1].dot(Vector(d)) > 0 and hit[2] not in part.get(v, ()):     # out through a front, not into the skin below
            k = max(.05, (hit[3] - ROOM_M) / l)
        # the corner behind the edge itself can be out already
        g = P[a] - P[v]
        h = t.ray_cast(Vector(P[v] + g * .1), Vector(g / np.linalg.norm(g)), np.linalg.norm(g) * .9)
        left[b] = min(left.get(b, 1.0), .05 if h[0] is not None and h[1].dot(Vector(g)) > 0 and h[2] not in part.get(v, ()) else k)
    return left


def tuck(path, dry: bool) -> int:
    s = Skin(path)
    s.V = s.V.copy()
    w, P, F, S = folds(s)
    if not len(S):
        return 0
    first = np.unique(w, return_index=True)[1]
    own = np.zeros(len(P), bool)
    own[S[:, 1:].ravel()] = True             # the folds themselves are no cloth to come through
    left = {}
    for at in places(path, s, first):
        for b, k in room(at, F, S, own).items():
            left[b] = min(left.get(b, 1.0), k)
    # its neighbours along the edge follow, or the cloth between two corners would still come through
    done = dict(left)
    ends = [f for f in F if own[f].sum() >= 2]
    for f in ends:
        q = [x for x in f if x in left]
        for x in q:
            done[x] = min(done[x], min(left[y] for y in q) * 1.6)
    short = {b: k for b, k in done.items() if k < .97}
    if not dry and short:
        a_of = {b: a for _, a, b in S}
        for b, k in short.items():
            for i in np.nonzero(w == b)[0]:
                s.V[i] = P[a_of[b]] + (P[b] - P[a_of[b]]) * k
        write(s)
    return len(short)


def write(s: Skin) -> None:
    a, o, t = s.place(s.j["meshes"][0]["primitives"][0]["attributes"]["POSITION"])
    b = s.V.astype(t).tobytes()
    s.raw[o:o + len(b)] = b
    s.path.write_bytes(s.raw)


if __name__ == "__main__":
    dry = "--dry" in sys.argv
    for i in [a for a in sys.argv[1:] if not a.startswith("--")]:
        print(i, [tuck(p, dry) for p in (ASSETS / i / f"{i}.glb", ASSETS / i / f"{i}_light.glb") if p.exists()], flush=True)
