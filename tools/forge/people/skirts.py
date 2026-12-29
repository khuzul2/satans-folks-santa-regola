"""Skirts, tunics and aprons lie over the legs under them: corrects the leg shapes (bend.py) of a finished person in all the poses of the clips.

bend.py simulates the cloth once for every shape. In the game up to four shapes mix, in stances that lie between those poses, and each shape that
was added later (sidle, hew, plant) shifted the mixture of the older ones: a knee came through in the middle of a step. Here the finished file
stands in every listed pose of its own clips, as the game draws it. Where a leg stands farther out than the cloth, the cloth goes out over it along
its own way out, and the cloth around gives with it. The least change of the shapes that does this in all poses at once is added to them.
Fighters have no shape for standing and walking: for them the cloth's own places change too.
`python3 skirts.py <id> [...]` works on the files as export.py or face.py leaves them, before drape.py (cloaks lie over the skirt).
`python3 skirts.py --seen <id> [...]` only counts the leg that shows, without writing anything.
"""
import sys

from base import *
from mathutils.bvhtree import BVHTree
from scipy.sparse import coo_matrix, diags
from scipy.spatial import cKDTree

import poses
import sway
from drape import KNEELS, LEG_SHAPES, OFTEN, fit, lit, own_poses

LEGS = ("thigh", "calf", "foot", "ball")
GAP = 0.012                               # metres between the skirt and the leg under it
REACH = 0.10                              # metres: a leg farther out than that comes out beside the cloth, not through it
SOFT = 0.006                              # metres: smaller pushes count as nothing
AROUND_IT, FOLDS, EVEN = 0.07, 0.05, 0.03 # metres: the cloth gives with a push so far around it; folds narrower than that turn no push aside;
                                          # and as wide the shapes' changes are smoothed
SPREAD = 0.03                             # metres: as wide around a leg that comes out the push stays whole
COARSE = 0.02                             # metres: longer edges are tried in the middle as well
WAIST = (-.02, .10)                       # metres below the hip joints: above the first nothing moves, below the second all of it
AGAIN = 3                                 # times the poses are looked at with the shapes found so far
GIVES = np.array([(.04, .075), (.08, .12)])      # metres: a leg farther out than the first is covered less and less, than the second not at all;
                                          # in who sits or kneels, in who stands
HEM = 0.10                                # metres: of who sits or kneels the hem stays, it would stand out over the knee like a visor
THROUGH = 0.02                            # metres: a leg that has come out whole lies so near in front of the cloth
MOST = 0.11                               # metres a place moves at most in any shape
UNDERSIDE = -.6                           # cloth that looks down more than that hangs under a leg
CALM, LOW = 1.0, 4.0                      # how much a place counts that needs nothing, in a standing person and in one who sits or kneels
SEEN = 700                                # places of the legs that are tried for `seen`
AROUND = [Vector((np.sin(a) * np.cos(b), np.sin(b), np.cos(a) * np.cos(b))) for b in (0.0, .5) for a in np.arange(8) * np.pi / 4]


class Cloth:
    """The skirt over the legs: its places (one for all vertices at the same spot), how they hang together and the legs under it."""

    def __init__(self, h: sway.Hang) -> None:
        G, skirt = h.G, h.kind == "dress"
        self.on = np.flatnonzero(skirt)
        self.same, self.first, self.back = np.unique(h.same[self.on], return_index=True, return_inverse=True)
        to = np.full(h.same.max() + 1, -1)
        to[self.same] = np.arange(len(self.same))
        e = to[h.e]
        e = e[(e >= 0).all(1)]
        n = len(self.same)
        A = coo_matrix((np.ones(2 * len(e)), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), shape=(n, n)).tocsr()
        self.near = diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
        self.f = to[h.same[G["f"][skirt[G["f"]].all(1)]]]
        long = np.linalg.norm(G["v"][self.on[self.first]][e[:, 0]] - G["v"][self.on[self.first]][e[:, 1]], axis=1)
        self.spots = [np.arange(n)[:, None], e[long > COARSE], self.f if np.median(long) > COARSE / 2 else self.f[:0]]     # places that are tried: corners, edges, faces
        self.wall = np.arange(n)                             # the inside of a hem or a deep fold goes with the outside next to it
        rest = G["v"][self.on[self.first]]
        ahead = sway.unit(self.smooth(self.faces(rest), 2))
        mid = np.array([[np.median(rest[np.abs(rest[:, 1] - y) < .04, k]) for k in (0, 2)] for y in rest[:, 1]])
        outer = np.einsum("vk,vk->v", ahead[:, [0, 2]], sway.unit(rest[:, [0, 2]] - mid)) > .3
        self.wall[~outer] = np.flatnonzero(outer)[cKDTree(rest[outer]).query(rest[~outer])[1]]
        self.outer = outer
        rounds = lambda wide: max(2, round((wide / np.median(long)) ** 2))
        self.around, self.folds, self.level, self.spread = rounds(AROUND_IT), rounds(FOLDS), rounds(EVEN), max(1, round(SPREAD / np.median(long)))
        legs = np.array([b.startswith(LEGS) for b in G["bones"]])
        low = ((G["w"] * legs[G["j"]]).sum(1) > .5) & (h.kind == "stiff")
        self.leg = G["f"][low[G["f"]].all(1)]
        hip = poses.rest_heads(G)["thigh_l"][1]
        y = G["v"][self.on[self.first], 1]
        self.free = ss(*WAIST, hip - y)
        self.edge = 1 - ss(0, HEM, y - np.percentile(y[np.abs(rest[:, 0]) < .3], 1))

    def smooth(self, x: np.ndarray, rounds: int) -> np.ndarray:
        for _ in range(rounds):
            x = .5 * x + .5 * (self.near @ x)
        return x

    def faces(self, p: np.ndarray) -> np.ndarray:
        """The normal at each place."""
        face = np.cross(p[self.f[:, 1]] - p[self.f[:, 0]], p[self.f[:, 2]] - p[self.f[:, 0]])
        n = np.zeros_like(p)
        for k in range(3):
            np.add.at(n, self.f[:, k], face)
        return sway.unit(n)

    def way(self, p: np.ndarray) -> np.ndarray:
        """The way out of the cloth at each place, folds smoothed away; nothing is pushed down, and what hangs under a leg not at all."""
        n = self.faces(p)
        for _ in range(self.folds):
            n = self.smooth(n[self.wall], 1)
        n = sway.unit(n[self.wall])
        still = n[:, 1] < UNDERSIDE
        n[:, 1] = np.maximum(n[:, 1], 0)
        n = sway.unit(n)
        n[still] = 0
        return n

    def push(self, y: np.ndarray, way: np.ndarray, low: float) -> tuple:
        """How far each place still has to go out along `way` in a pose with the body's vertices at `y`: the least, and with what gives around it."""
        p, most = y[self.on[self.first]], GIVES[1] + (GIVES[0] - GIVES[1]) * low
        t = BVHTree.FromPolygons(y.tolist(), self.leg.tolist())
        need = np.zeros(len(p))
        for of in self.spots:                                # a knee comes through the middle of a large triangle too
            held = np.flatnonzero((self.free[of] > 0).any(1) & self.outer[of].all(1) & np.any(way[of], axis=2).all(1))
            q, out = p[of].mean(1), sway.unit(way[of].mean(1))
            for i in held:
                d = Vector(out[i])
                at, normal, _, far = t.ray_cast(Vector(q[i]) + d * REACH, -d, REACH + GAP)
                if at is None or normal.dot(d) <= .05:       # out of the inside of a leg
                    continue
                if far < REACH:                              # a leg farther out: this one here, or only the other one across a hollow?
                    _, near, _, first = t.ray_cast(Vector(q[i]), d, REACH)
                    if near is None or (near.dot(d) < 0 and first > THROUGH):
                        continue
                need[of[i]] = np.maximum(need[of[i]], REACH - far + GAP)
        need = need[self.wall] * self.free
        need *= (1 - ss(*most, need)) * (1 - low * self.edge)
        go = np.where(need > SOFT / 2, need, 0)
        for _ in range(self.spread):                         # a round bulge, no points: first as wide as it is asked, then smooth
            go = np.maximum(go, np.maximum.reduceat(go[self.near.indices], self.near.indptr[:-1]))
        go = self.smooth(go, self.around)
        for _ in range(3):
            go = np.maximum(self.smooth(go, 1)[self.wall], need)
        go = np.where(go > SOFT / 3, go, 0) * self.free
        return need, go


class Stand:
    """The person in one pose, as the game draws it."""

    def __init__(self, G: dict, q: dict, P: np.ndarray, C: np.ndarray, head: dict) -> None:
        M = poses.fk(G, q["m"])
        self.name, self.often = "%s %.2f" % (q["clip"], q["t"]), OFTEN.get(q["clip"], 1)
        self.w = poses.weights(poses.angles7(M, head), P, C)
        self.T = np.einsum("vk,vkij->vij", G["w"], np.stack([M[b] for b in G["bones"]])[G["j"]])
        hips = M["pelvis"][:, :3] @ head["pelvis"] + M["pelvis"][:, 3]
        up = float(ss(*KNEELS, hips[1] / head["pelvis"][1]))
        self.low, self.calm = 1 - up, LOW + (CALM - LOW) * up

    def at(self, rest: np.ndarray, D: np.ndarray) -> np.ndarray:
        return np.einsum("vij,vj->vi", self.T, np.c_[rest + np.tensordot(self.w, D, 1), np.ones(len(rest))])


def seen(y: np.ndarray, cloth: np.ndarray, places: tuple) -> float:
    """The share of `places` of the legs, covered in the rest pose, that a look from around the person meets before any cloth."""
    t = BVHTree.FromPolygons(y.tolist(), cloth.tolist())
    open_ = 0
    for corners, share in zip(*places):
        p = Vector(share @ y[corners])
        open_ += any(t.ray_cast(p + d * .002, d, 3.0)[0] is None for d in AROUND)
    return open_ / max(len(places[0]), 1)


def covered(h: sway.Hang) -> tuple:
    """The triangles of skirt and apron, and places of the legs well under them: corners of a triangle and their shares."""
    G = h.G
    skirt = np.isin(h.kind, ("dress", "apron"))
    cloth = G["f"][skirt[G["f"]].all(1)]
    legs = np.array([b.startswith(LEGS) for b in G["bones"]])
    hem = np.percentile(G["v"][skirt & (np.abs(G["v"][:, 0]) < .3), 1], 1)
    low = (h.kind == "stiff") & ((G["w"] * legs[G["j"]]).sum(1) > .5) & (G["v"][:, 1] > hem + .06)
    f = G["f"][low[G["f"]].all(1)]
    if not len(f):
        return cloth, ([], [])
    wide = np.linalg.norm(np.cross(G["v"][f[:, 1]] - G["v"][f[:, 0]], G["v"][f[:, 2]] - G["v"][f[:, 0]]), axis=1)
    dice = np.random.default_rng(1)
    return cloth, (f[dice.choice(len(f), SEEN, p=wide / wide.sum())], dice.dirichlet((1, 1, 1), SEEN))


def report(h: sway.Hang, every: list, rest: np.ndarray, D: np.ndarray) -> np.ndarray:
    cloth, places = covered(h)
    return np.array([seen(s.at(rest, D), cloth, places) for s in every])


def stands(h: sway.Hang, rec: dict, clips: list | None = None) -> tuple:
    G = h.G
    names = [n for n in G["shapes"] if n in LEG_SHAPES]
    P, C = poses.rbf(names)
    head = poses.rest_heads(G)
    return names, [Stand(G, q, P, C, head) for q in (clips if clips is not None else own_poses(rec))]


def skirts(h: sway.Hang, rec: dict) -> dict:
    """Per leg shape its new change of places and normals, all of the body; under "" the body's own new places and normals."""
    G = h.G
    names, every = stands(h, rec)
    before = np.stack([G["shapes"][n] for n in names])
    rest, D = G["v"].copy(), before.copy()
    still = np.ones((len(every), int("stand" not in names)))
    W = np.c_[np.stack([s.w for s in every]), still]
    use = [k for k in range(W.shape[1]) if W[:, k].max() > .05]
    often = np.array([s.often for s in every], float)
    touched = np.zeros(len(G["v"]), bool)
    c = Cloth(h)
    S = np.zeros((W.shape[1], len(c.on), 3))
    ways = [c.way(s.at(rest, D)[c.on[c.first]]) for s in every]              # as the cloth hung before: a push never turns the next one
    turned = np.stack([np.einsum("vij,vj->vi", np.linalg.inv(s.T[c.on][:, :, :3]), w[c.back]) for s, w in zip(every, ways)])
    least, go = np.zeros((2, len(every), len(c.first)))
    for look in range(AGAIN):
        more = [c.push(s.at(rest, D), w, s.low) for s, w in zip(every, ways)]
        print("  look %d: %.2f %% of the skirt's places have a leg outside, by %.3f m at most" % (
            look, 100 * np.mean([(a > 1.5 * GAP).mean() for a, _ in more]), max(a.max() for a, _ in more)), flush=True)
        for i, (a, b) in enumerate(more):
            least[i], go[i] = np.where(a > 0, least[i] + a, least[i]), np.minimum(go[i] + b, REACH + GAP)
        least = np.minimum(least, go)
        S[use] = fit(W[:, use], turned * go[:, c.back, None], least[:, c.back], go[:, c.back], often, np.array([s.calm for s in every]))
        S = np.stack([c.smooth(x[c.first], c.level)[c.wall][c.back] for x in S])
        S *= np.minimum(1, MOST / np.maximum(np.linalg.norm(S, axis=2, keepdims=True), 1e-9))
        for k in range(len(names)):
            D[k][c.on] = before[k][c.on] + S[k]
        if still.shape[1]:
            rest[c.on] = G["v"][c.on] + S[-1]
    apron = np.flatnonzero(h.kind == "apron")                # lies on the skirt and goes with it
    if len(apron):
        far, i = cKDTree(G["v"][c.on]).query(G["v"][apron], k=12)
        share = 1 / np.maximum(far, .004)
        share /= share.sum(1, keepdims=True)
        go = np.einsum("vn,kvnc->kvc", share, S[:, i])
        D[:, apron] = before[:, apron] + go[:len(names)]
        if still.shape[1]:
            rest[apron] = G["v"][apron] + go[-1]
        touched[apron] = np.linalg.norm(go, axis=2).max(0) > 2e-4
    touched[c.on] = np.linalg.norm(S, axis=2).max(0) > 2e-4
    out = {}
    if still.shape[1]:
        s = every[0]
        on = touched
        new = dict(G, v=rest, n=G["n"])
        turned = lit(new, s.T, np.tensordot(s.w, D, 1)) - lit(G, s.T, np.tensordot(s.w, before, 1))
        n = G["n"].copy()
        n[on] = sway.unit(n[on] + turned[on])
        out[""] = (rest, n)
        G = dict(G, v=rest)
    for k, name in enumerate(names):
        if np.abs(D[k] - before[k]).max() < 2e-4:
            continue
        s = every[W[:, k].argmax()]
        turned = h.G["shape_normals"][name].copy()
        turned[touched] += (lit(G, s.T, D[k]) - lit(h.G, s.T, before[k]))[touched]
        out[name] = (D[k], turned)
    return out


def run(pid: str, only_seen: bool = False) -> None:
    rec = recipe(pid)
    names, uv, part = sway.places(rec)
    for light in (False, True):
        path = poses.glb_path(pid, light)
        h = sway.Hang(rec, path, names, uv, part)
        if not (h.kind == "dress").any() or not any(n in LEG_SHAPES for n in h.G["shapes"]):
            print(pid, "wears no skirt that bends")
            return
        old = path.stat().st_size
        _, every = stands(h, rec)
        D = np.stack([h.G["shapes"][n] for n in _])
        was = report(h, every, h.G["v"], D)
        if only_seen:
            print(path.name, "leg seen: %.1f %% on average, most" % (100 * was.mean()), [(every[i].name, round(100 * was[i], 1)) for i in np.argsort(-was)[:6]])
            continue
        new = skirts(h, rec)
        rest, n = new.pop("", (h.G["v"], None))
        after = report(h, every, rest, np.stack([new[k][0] if k in new else h.G["shapes"][k] for k in _]))
        print("%s leg seen: %.1f %% on average, now %.1f %%; most" % (path.name, 100 * was.mean(), 100 * after.mean()),
              [(every[i].name, round(100 * was[i], 1), round(100 * after[i], 1)) for i in np.argsort(-np.maximum(was, after))[:12]])
        if n is not None:
            sway.move(path, rest, n)
        sway.write(path, new)
        print("%s %.2f MB, was %.2f" % (path.name, path.stat().st_size / 1e6, old / 1e6), flush=True)


if __name__ == "__main__":
    for one_person in [a for a in sys.argv[1:] if not a.startswith("--")]:
        run(one_person, "--seen" in sys.argv)
