"""After `export`, for finished files: needles.py [--dry] <id> [...]. A corner of cloth that follows other bones than all the corners round it is
pulled out of the cloth as a needle, up to 9 cm long, as soon as the body moves; in the rest pose nothing shows. Here such a corner gets the
weights that keep it nearest to its neighbours. Most of them lost the fifth bone they followed when the file was written. And a single corner that the drape left standing out of the cloth, up to 5 cm at rest already, goes back to the middle of its
neighbours. Needs <work>/poses.json (clip_poses.tscn). Works on both .glb of <id>; the rags' own tips, straw, claws and nails stay as they are.
"""
import json
import sys
from itertools import combinations
from pathlib import Path

import numpy as np
from scipy.optimize import nnls

from neck import Skin
from poses import LEG_POSES, clip_poses, fk, glb, glb_path, pose_at

CLIPS = (("Idle", 0), ("Walk", .3), ("Walk", .8), ("Idle_FoldArms", .5), ("Villager_Guard", .5), ("Sitting_Idle", .3), ("Farm_Harvest", .5), ("Brigand_Overhead", .5),
         ("Jog_Fwd", .4), ("Interact", .5), ("Kneel_Pray", .5), ("Cower", .5))
LEGS = json.loads(LEG_POSES.read_text(encoding="utf-8"))
OFTEN = np.array([4, 4, 4, 2] + [1] * 8)
SHARP, LONG_M = .8, .007                     # all edges of a corner leave it to one side (1 = in one line), and the shortest is this long
ROUNDS = 6
SHAGGY = ("straw", "sister", "demon")        # straw and claws are points on purpose


class Web:
    """The mesh with corners of the same place taken as one."""

    def __init__(self, G: dict) -> None:
        V, F = G["v"].astype(float), G["f"]
        _, self.first, w = np.unique(np.round(V, 5), axis=0, return_index=True, return_inverse=True)
        self.w = w.reshape(-1)
        f = self.w[F]
        e, n = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0, return_counts=True)
        self.e = e[e[:, 0] != e[:, 1]]
        self.free = np.ones(len(self.first), bool)
        self.free[e[n == 1].ravel()] = False     # an open edge's corner always has all its edges on one side
        self.near = [[] for _ in self.first]
        for a, b in self.e:
            self.near[a].append(b)
            self.near[b].append(a)
        self.count = np.array([len(x) for x in self.near])
        # what the skirt's blend shapes move was made for the weights as they are
        for n, d in G["shapes"].items():
            if n in LEGS:
                self.free &= np.linalg.norm(d[self.first], axis=1) < .004

    def sharp(self, P: np.ndarray):
        e = self.e
        d = P[e[:, 1]] - P[e[:, 0]]
        l = np.maximum(np.linalg.norm(d, axis=1), 1e-7)
        s, low = np.zeros((len(P), 3)), np.full(len(P), 9.0)
        for a, k in ((0, 1), (1, -1)):
            np.add.at(s, e[:, a], k * d / l[:, None])
            np.minimum.at(low, e[:, a], l)
        return np.linalg.norm(s, axis=1) / np.maximum(self.count, 1), low


def needles(G: dict, web: Web, W: np.ndarray, moves: list) -> dict:
    """Corner -> length of the needle it makes in the worst of the poses, without those that are one at rest."""
    P = G["v"][web.first].astype(float)
    r0, l0 = web.sharp(P)
    out = {}
    for M in moves:
        T = np.einsum("vb,bij->vij", W, M)
        r, l = web.sharp(np.einsum("vij,vj->vi", T, np.c_[P, np.ones(len(P))]))
        for v in np.nonzero((r > SHARP) & (l > LONG_M) & (l > 1.4 * l0) & web.free & (web.count > 2) & ((r0 < .7) | (l0 < .003) | (l > 2.5 * l0)))[0]:
            out[v] = max(out.get(v, 0), l[v])
    return out


def spikes(G: dict, web: Web) -> list:
    """Corners that stand out of the cloth at rest. A rag's tip is one too, but the corners round it lie in one line, not in a ring."""
    P = G["v"][web.first].astype(float)
    r, l = web.sharp(P)
    out = []
    for v in np.nonzero((r > .82) & (l > .007) & web.free & (web.count > 2) & (P[:, 1] > .15))[0]:
        q = P[web.near[v]]
        a = np.linalg.svd(q - q.mean(0), compute_uv=False) / np.sqrt(len(q))
        if a[1] > .35 * a[0] and a[1] > .0025:
            out.append(v)
    return out


def four(w: np.ndarray, M: np.ndarray, p: np.ndarray) -> np.ndarray:
    """A corner can follow four bones only. The four, and their shares, that keep it nearest to where all the bones of `w` would have it."""
    on = np.argsort(-w)[:7]
    on = on[w[on] > 1e-4]
    A = np.einsum("pbij,j->pib", M[:, on], p)
    want = A @ (w[on] / w[on].sum())
    A, want = np.concatenate([A.reshape(-1, len(on)), np.full((1, len(on)), 30.0)]), np.append(want.ravel(), 30.0)
    best = min((nnls(A[:, k], want)[::-1] + (k,) for k in map(list, combinations(range(len(on)), min(4, len(on))))), key=lambda r: r[0])
    out = np.zeros(len(w))
    out[on[best[2]]] = best[1]
    return out / out.sum()


def ease(path: Path, dry: bool, there: list) -> str:
    """`there`: where the full body had spikes. The light one has points of its own by the dozen, so only those at the same places go."""
    G = glb(path)
    web = Web(G)
    out = [] if any(k in path.name for k in SHAGGY) else spikes(G, web)
    places = G["v"][web.first].astype(float)
    if path.stem.endswith("_light"):
        out = [v for v in out if there and min(np.linalg.norm(places[v] - p) for p in there) < .03]
    else:
        there.extend(places[out])
    moved = {v: places[[a for a in web.near[v] if a not in out] or web.near[v]].mean(0) for v in out}
    for v, p in moved.items():
        G["v"][web.w == v] = p
    W = np.zeros((len(web.first), len(G["bones"])))
    for k in range(4):
        np.add.at(W, (np.arange(len(W)), G["j"][web.first, k]), G["w"][web.first, k])
    Q = clip_poses()
    moves = []
    for clip, t in CLIPS:
        M = fk(G, pose_at(Q, clip, t)["m"])
        moves.append(np.stack([M[b][:3] for b in G["bones"]]))
    M = np.stack(moves)
    P = np.c_[G["v"][web.first].astype(float), np.ones(len(web.first))]
    at = lambda w, v: np.einsum("b,pbij,j->pi", w, M, P[v])
    before = bad = needles(G, web, W, moves)
    changed, was = set(), W.copy()
    for _ in range(ROUNDS):
        now = set()
        for v in sorted(bad, key=lambda v: -bad[v]):
            q = web.near[v]
            far = np.linalg.norm(P[q] - P[v], axis=1)
            there = np.stack([at(W[a], a) for a in q], 1)
            # how far the edges to its neighbours are from their lengths at rest; everyone stands and walks, few kneel or cower
            strain = lambda w: ((np.linalg.norm(there - at(w, v)[:, None], axis=2) - far) ** 2).sum(1) @ OFTEN
            ways = [W[q].mean(0), (W[q] / np.maximum(far, 1e-4)[:, None]).sum(0), *W[q]]
            ways = [np.where(w >= np.sort(w)[-4], w, 0) for w in ways] + [four(w, M, P[v]) for w in ways[:2]]
            w = min((w / w.sum() for w in ways), key=strain)
            if strain(w) < .8 * strain(W[v]):
                W[v] = w
                now.add(v)
        changed |= now
        bad = needles(G, web, W, moves)
        if not bad or not now:
            break
    left = needles(G, web, W, moves)
    worse = [v for v in left if v in changed and left[v] > before.get(v, 0)]
    if worse:
        W[worse] = was[worse]
        changed -= set(worse)
        left = needles(G, web, W, moves)
    if (changed or moved) and not dry:
        write(path, web, W, changed, moved)
    f = lambda d: f"{len(d)} up to {1000 * max(d.values(), default=0):.0f} mm"
    return f"{len(moved)} at rest; {f(before)} -> {f(left)}"


def write(path: Path, web: Web, W: np.ndarray, changed: set, moved: dict) -> None:
    s = Skin(path)
    V, N = s.V.copy(), s.read(s.j["meshes"][0]["primitives"][0]["attributes"]["NORMAL"]).copy()
    for v, p in moved.items():
        n = N[np.isin(web.w, web.near[v])].mean(0)
        V[web.w == v], N[web.w == v] = p, n / np.linalg.norm(n)
    A = s.j["meshes"][0]["primitives"][0]["attributes"]
    got = []
    for name, x in (("POSITION", V), ("NORMAL", N)):
        a, o, t = s.place(A[name])
        s.raw[o:o + x.size * 4] = x.astype(t).tobytes()
    for name in ("JOINTS_0", "WEIGHTS_0"):
        a = s.j["accessors"][A[name]]
        b = s.j["bufferViews"][a["bufferView"]]
        t = {5126: "<f4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
        o = s.at + b.get("byteOffset", 0) + a.get("byteOffset", 0)
        assert b.get("byteStride", 0) in (0, 4 * np.dtype(t).itemsize) and not ("sparse" in a)
        got.append((o, t, np.frombuffer(bytes(s.raw), t, a["count"] * 4, o).reshape(-1, 4).copy()))
    assert got[1][1] == "<f4"
    for i in np.nonzero(np.isin(web.w, list(changed)))[0]:
        k = np.argsort(-W[web.w[i]])[:4]
        got[0][2][i], got[1][2][i] = np.where(W[web.w[i]][k] > 0, k, 0), W[web.w[i]][k]
    for o, t, x in got:
        s.raw[o:o + x.nbytes] = x.tobytes()
    path.write_bytes(s.raw)


if __name__ == "__main__":
    dry = "--dry" in sys.argv
    for i in [a for a in sys.argv[1:] if not a.startswith("--")]:
        places = []
        if "JOINTS_0" not in Skin(glb_path(i)).j["meshes"][0]["primitives"][0]["attributes"]:
            continue                         # a swaddled infant has no bones
        print(i, *[ease(glb_path(i, k), dry, places) for k in (False, True) if glb_path(i, k).exists()], sep="  |  ", flush=True)
