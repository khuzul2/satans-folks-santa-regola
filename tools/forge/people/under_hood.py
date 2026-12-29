"""Heads turn (src/ai/gaze.gd) and hoods, coifs and veils go with them: what lies on the shoulders must stay there. Run on a finished body,
before packed.py. Lit eyes fall out on the way: lit_eyes.py puts them back.

`python3 under_hood.py <id> [...]`: all of the person's own clips are tried with the head turned every way it may go. What comes out through
the hood there is pressed under it, once with the hood as it hangs and once with the part below the jaw on the weights of what it lies on; the
way that bares least stays, or the old hood where neither helps. A person who stands looks the same after it. Both files of a person, the
detailed and the light one. `python3 under_hood.py measure <id> [...]`: only the trial.

Needs the person's work files (the map of the parts) and <work>/moments.json, the clips in 15 steps each:
`godot --headless --path . res://tools/forge/people/clip_poses.tscn -- $PEOPLE_WORK/moments.json <file with {"poses": [[clip, share], ...]}>`.
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
import bpy  # noqa: F401  (mathutils comes with it)
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import check
import drape
import poses
from base import WORK, Person, recipe, wearer
from face import Glb
from poses import angles7, fk, glb, glb_path, rbf, rest_heads, weights

HOODS = ("kerchief", "hood")
YAWS, PITCHES = (-62, -31, 0, 31, 62), (0, -15)     # where the other's face may be, degrees from the body's front (gaze_tuning.gd)
BOWED = 48                                          # who hangs the head lower than this looks at nobody
FIGHT, TALK, NECK = 0.6, 0.78, 0.42                 # shares of the way: of the head in a fight and in a talk, of the neck in the head's
REACH = 0.07                                        # metres between a hood and what counts as lying under it
DEEPEST = 0.05
SPARE = 0.003
PRESSED = 0.012                                     # at most: what comes out farther is an arm that lifts the cloth


def turn(axis: tuple, a: float) -> np.ndarray:
    k = np.array(axis, float)
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + math.sin(a) * K + (1 - math.cos(a)) * K @ K


def about(R: np.ndarray, p: np.ndarray, to: np.ndarray, M: np.ndarray) -> np.ndarray:
    """The 3x4 skinning matrix `M` turned by `R` about `p`, which goes to `to`."""
    return np.c_[R @ M[:, :3], R @ (M[:, 3] - p) + to]


def look(M: dict, yaw: float, up: float, rest: dict) -> dict:
    """The pose `M` with neck and head turned as gaze.gd does."""
    at = lambda b: M[b] @ np.r_[rest[b], 1]
    whole = lambda s: turn((1, 0, 0), -up * s) @ turn((0, 1, 0), yaw * s)
    neck, head = at("neck_01"), at("Head")
    part = whole(NECK)
    return {**M, "neck_01": about(part, neck, neck, M["neck_01"]), "Head": about(whole(1), head, neck + part @ (head - neck), M["Head"])}


def turns(M: dict, share: float) -> list:
    """Every way the head may turn in this pose, radians to the left and up; the clip's own way first."""
    f = M["Head"][:, :3] @ np.array([0, 0, 1.0])
    x, y = math.atan2(f[0], f[2]), math.asin(np.clip(f[1], -1, 1))
    if y < -math.radians(BOWED):
        return [(0.0, 0.0)]
    return [(0.0, 0.0)] + [((math.radians(a) - x) * share, (math.radians(b) - y) * share) for a in YAWS for b in PITCHES]


class Hooded:
    def __init__(self, pid: str, path: Path, light: bool) -> None:
        self.rec = rec = recipe(pid)
        self.path, self.G, self.st = path, glb(path), Person(rec).stature
        parts = json.loads((WORK / wearer(rec) / "parts.json").read_text(encoding="utf-8"))["parts"]
        pt, worn = check.part_of_triangles(pid, self.G), {g["name"]: g["kind"] for g in rec["garments"]}
        self.over = np.isin(pt, [i for i, n in enumerate(parts) if worn.get(n) in HOODS])
        self.low = np.isin(pt, [i for i, n in enumerate(parts) if n == "body" or n in worn and worn[n] not in HOODS])
        G = self.G
        self.f, self.head, self.skirt = G["f"], rest_heads(G), check.split_shapes(G)[0]
        self.rbf = rbf(self.skirt) if self.skirt else None
        self.n = check.normals(G, G["v"])
        want = poses.clip_poses
        poses.clip_poses = lambda: json.loads((WORK / "moments.json").read_text(encoding="utf-8"))
        self.own = drape.own_poses(rec)
        self.own = self.own[::max(1, len(self.own) // 90)]
        poses.clip_poses = want
        self.stand = fk(G, next((q for q in self.own if q["clip"].endswith("Idle")), self.own[0])["m"])

    def posed(self, M: dict) -> tuple:
        G, x = self.G, self.G["v"]
        if self.skirt:
            x = x + sum(k * G["shapes"][n] for k, n in zip(weights(angles7(M, self.head), *self.rbf), self.skirt))
        T = check.skin_matrices(G, M)
        return check.skinned(T, x) * self.st, np.einsum("vij,vj->vi", T[:, :3, :3], self.n)

    def cover(self, y: np.ndarray) -> BVHTree:
        return BVHTree.FromPolygons(y.tolist(), self.f[self.over].tolist())

    def covered(self) -> np.ndarray:
        """The vertices that lie under the hood while the person stands, the head's own left out: it takes its hood along."""
        G = self.G
        y, n = self.posed(self.stand)
        t = self.cover(y)
        own = (G["w"] * (np.array(G["bones"])[G["j"]] == "Head")).sum(1)
        out = []
        for v in np.unique(self.f[self.low]):
            h = t.ray_cast(Vector(y[v] + n[v] * .0003), Vector(n[v]), REACH)
            if own[v] < .5 and h[0] is not None and h[1].dot(Vector(n[v])) > .2:
                out.append(v)
        return np.array(out, int)

    def out(self, under: np.ndarray, step: int = 1) -> tuple:
        """Per vertex of `under` how far it comes out through the hood at worst (metres); the most at once with the head still and turned; and
        how many come out on average, still and turned."""
        worst, most, sums = np.zeros(len(under)), [(0, ""), (0, "")], np.zeros((2, 2))
        for i, q in enumerate(self.own[::step]):
            M = fk(self.G, q["m"])
            for k, (a, b) in enumerate(turns(M, FIGHT if self.rec.get("fights") else TALK)):
                if k and (k + i) % 3:                                      # a third of the turns in every pose, all of them over three poses
                    continue
                y, n = self.posed(look(M, a, b, self.head))
                t, d = self.cover(y), np.zeros(len(under))
                for m, v in enumerate(under):
                    h = t.ray_cast(Vector(y[v] - n[v] * .0002), Vector(-n[v]), DEEPEST)
                    if h[0] is not None and h[1].dot(Vector(n[v])) > .2:
                        d[m] = h[3]
                worst = np.maximum(worst, d)
                sums[int(k > 0)] += (int((d > .0015).sum()), 1)
                most[k > 0] = max(most[k > 0], (int((d > .0015).sum()), "%s %.2f %+.0f %+.0f" % (q["clip"], q["t"], math.degrees(a), math.degrees(b))))
        return worst, most, sums[:, 0] / np.maximum(sums[:, 1], 1)


def report(what: str, h: Hooded, worst: np.ndarray, most: list, mean: np.ndarray) -> float:
    w = worst[worst > .0015] * 1e3
    print(f"{h.path.name:34s}{what:8s} of {len(worst)} covered {len(w)} come out"
          + (", mm half %.1f most %.1f" % (np.median(w), w.max()) if len(w) else "") + f"; at once {most}; on average {mean.round(1)}", flush=True)
    return float(mean.sum())


def places(v: np.ndarray) -> np.ndarray:
    """One number per place: vertices that a seam split are one."""
    return np.unique(np.round(v * 2e4), axis=0, return_inverse=True)[1].ravel()


def hang(h: Hooded, g: Glb) -> None:
    """The hood below the jaw takes the weights of what it lies on, and stands where it stood."""
    G, bones = h.G, len(h.G["bones"])
    y, _ = h.posed(h.stand)
    v = np.unique(h.f[h.over])
    W = np.zeros((len(y), bones))
    np.add.at(W, (np.arange(len(y))[:, None], G["j"]), G["w"])
    low = h.f[h.low]
    t = BVHTree.FromPolygons(y.tolist(), low.tolist())
    at = lambda b: (h.stand[b] @ np.r_[h.head[b], 1]) * h.st
    neck, jaw = at("neck_01"), at("Head")
    new, share = W.copy(), np.zeros(len(y))
    for i in v:
        p, _, k, d = t.find_nearest(Vector(y[i]))
        tri = low[k]
        a, b, c = y[tri]
        s = np.linalg.lstsq(np.c_[a - c, b - c], np.array(p) - c, rcond=None)[0].clip(0, 1)
        s = np.r_[s, max(0, 1 - s.sum())]
        new[i] = (W[tri] * (s / s.sum())[:, None]).sum(0)
        wide = math.hypot(y[i][0] - neck[0], y[i][2] - neck[2])
        up = np.clip((y[i][1] - neck[1]) / (jaw[1] - neck[1]), 0, 1.2)
        # all of it out on the shoulders and down on the chest, none of it at the jaw
        share[i] = np.clip(1.25 - up * 1.25, 0, 1) * np.clip((wide - .05) / .05 + (1 - up), 0, 1) * np.clip((.12 - d) / .05, 0, 1)
    one = places(G["v"])
    e = np.concatenate([h.f[h.over][:, [a, b]] for a, b in ((0, 1), (1, 2), (2, 0))])
    e = np.unique(np.sort(one[e], axis=1), axis=0)
    count = one.max() + 1
    X = np.zeros((count, bones))
    X[one[v]] = W[v] + (new[v] - W[v]) * share[v, None]
    near = np.bincount(e.ravel(), minlength=count)[:, None]
    for _ in range(6):                                                     # no step from one bone's hold to the next
        S = np.zeros_like(X)
        np.add.at(S, e[:, 0], X[e[:, 1]])
        np.add.at(S, e[:, 1], X[e[:, 0]])
        X = np.where(near > 0, .5 * X + .5 * S / np.maximum(near, 1), X)
    keep = np.clip(share * 4, 0, 1)[v, None]
    w4 = W[v] * (1 - keep) + X[one[v]] * keep
    j = np.argsort(-w4, axis=1)[:, :4]
    k = np.take_along_axis(w4, j, 1)
    k /= k.sum(1, keepdims=True)
    # where it stood, it stands
    old = check.skin_matrices(G, h.stand)[v]
    mats = np.stack([h.stand[b] for b in G["bones"]])
    now = np.einsum("vk,vkij->vij", k, mats[j])
    back = np.linalg.inv(now[:, :, :3])
    p = np.einsum("vij,vj->vi", old, np.c_[G["v"][v], np.ones(len(v))])
    g.a["POSITION"][v] = np.einsum("vij,vj->vi", back, p - now[:, :, 3])
    way = np.einsum("vij,vjk->vik", back, old[:, :, :3])
    for name in ("NORMAL", "TANGENT"):
        if name in g.a:
            x = np.einsum("vij,vj->vi", way, g.a[name][v, :3])
            g.a[name][v, :3] = x / np.maximum(np.linalg.norm(x, axis=1, keepdims=True), 1e-9)
    for pair in g.shapes.values():
        for x in pair:
            if np.abs(x[v]).max() > 0:
                x[v] = np.einsum("vij,vj->vi", way, x[v])
    order = np.array([G["bones"].index(b) for b in bones_of(g)])
    g.a["JOINTS_0"][v] = np.argsort(order)[j]
    g.a["WEIGHTS_0"][v] = k
    print(f"{h.path.name}: {int((share[v] > .5).sum())} of {len(v)} vertices of the hood lie on the shoulders now")


def bones_of(g: Glb) -> list:
    return [g.j["nodes"][i]["name"] for i in g.j["skins"][0]["joints"]]


def press(h: Hooded, g: Glb, under: np.ndarray, worst: np.ndarray) -> None:
    """What still comes out is pressed under the hood, with its surroundings as far as the hood covers them."""
    G = h.G
    one = places(G["v"])
    n = one.max() + 1
    need, free = np.zeros(n), np.zeros(n, bool)
    np.maximum.at(need, one[under], np.where(worst > .0008, np.minimum(worst + SPARE, PRESSED), 0))
    free[one[under]] = True
    low = h.f[h.low]
    e = np.unique(np.sort(one[np.concatenate([low[:, [a, b]] for a, b in ((0, 1), (1, 2), (2, 0))])], axis=1), axis=0)
    must, x = need.copy(), need.copy()
    count = np.maximum(np.bincount(e.ravel(), minlength=n), 1)
    for _ in range(14):
        s = np.zeros(n)
        np.add.at(s, e[:, 0], x[e[:, 1]])
        np.add.at(s, e[:, 1], x[e[:, 0]])
        x = np.where(free, np.maximum(must, s / count), 0)
    body = np.zeros(len(G["v"]), bool)
    body[np.unique(h.f[~h.over])] = True
    who = np.flatnonzero(body & (x[one] > 1e-5))
    way = np.zeros((n, 3))
    lv = np.unique(low)
    way[one[lv]] = h.n[lv]                                                # caps that close a cut go with the rim they stand on
    g.a["POSITION"][who] -= (way[one[who]] * x[one[who], None] / h.st).astype(np.float32)
    print(f"{h.path.name}: {len(who)} vertices pressed under, up to {x.max() * 1e3:.0f} mm")


def files(pid: str) -> list:
    return [(glb_path(pid, light), light) for light in (False, True) if glb_path(pid, light).exists()]


def main(args: list) -> None:
    only = args[0] == "measure"
    for pid in args[only:]:
        if not any(g["kind"] in HOODS for g in recipe(pid)["garments"]):
            print(pid, "wears no hood")
            continue
        for path, light in files(pid):
            h = Hooded(pid, path, light)
            under, old = h.covered(), path.read_bytes()
            worst, *rest = h.out(under)
            best, keep = report("before", h, worst, *rest), old
            if only:
                continue
            for way in ("pressed", "hung"):                               # the cloth may stay as it hangs, or go with the shoulders
                path.write_bytes(old)
                g, k, lie, far = Glb(path), h, under, worst
                if way == "hung":
                    hang(h, g)
                    g.write(path)
                    k = Hooded(pid, path, light)
                    lie = k.covered()
                    far = k.out(lie)[0]
                press(k, g, lie, far)
                g.write(path)
                k = Hooded(pid, path, light)
                good = report(way, k, *k.out(k.covered()))
                if good < .9 * best:
                    best, keep = good, path.read_bytes()
            path.write_bytes(keep)
            print(path.name, "keeps", "its old hood" if keep is old else f"{best:.1f} on average", flush=True)


if __name__ == "__main__":
    main(sys.argv[1:])
