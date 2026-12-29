"""Heads turn (src/ai/gaze.gd), and the neck brings skin out from under the collar that was baked black there. Run on a finished body: the skin
that nobody can see while the person stands takes the tone of the bare skin next to it, in colour and in shade. What is seen of a person who stands
does not change; the scalp under hair and what hangs on the head stay as they are.

`python3 bare_neck.py <id> [...]` writes the person's albedo and ao; `python3 bare_neck.py measure <id> [...]` only says what it would do.
"""
import sys
from pathlib import Path

import numpy as np
import bpy  # noqa: F401  (mathutils comes with it)
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image
from scipy.ndimage import uniform_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

import check
from poses import glb, glb_path

REACH = 0.07            # metres between the skin and the hair over it
EDGE = 0.004            # this near to bare skin nothing is changed: the collar's shadow on the neck stays
FULL = 0.010            # from here on all of it
MOVES = 0.08            # weight on neck and head from which on skin moves when the head turns
SHADE = 0.8             # of the bare skin's shade: it still comes out from under something


def tones(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path)).astype(np.float32) / 255


def texture(pid: str, kind: str) -> Path | None:
    d = glb_path(pid, False).parent
    return next((p for p in (d / f"{pid}_{kind}.webp", d / f"{pid}_{kind}.png") if p.exists()), None)


def at(t: np.ndarray, uv: np.ndarray) -> np.ndarray:
    p = np.clip((uv * t.shape[0]).astype(int), 0, t.shape[0] - 1)
    return t[p[:, 1], p[:, 0]]


def skin(G: dict) -> tuple:
    """The vertices of the piece that face and neck are one of, and the weights of head and neck."""
    place = np.unique(np.round(G["v"] * 2e4), axis=0, return_inverse=True)[1].ravel()
    f = place[G["f"]]
    e = np.r_[f[:, :2], f[:, 1:]]
    n = place.max() + 1
    piece = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False)[1][place]
    bones = np.array(G["bones"])[G["j"]]
    head, neck = ((G["w"] * (bones == b)).sum(1) for b in ("Head", "neck_01"))
    both = (neck > .2) & (head > .2)
    face = max(np.unique(piece[both]), key=lambda k: ((piece == k) & both).sum())
    return piece == face, head, neck


def drawn(uv: np.ndarray, f: np.ndarray, x: np.ndarray, size: int, rim: int = 2) -> tuple:
    """The values `x` per vertex drawn over the triangles `f` in the texture: (texels, values), `rim` texels over each rim."""
    out, got = np.zeros((size, size, x.shape[1]), np.float32), np.zeros((size, size), bool)
    p = uv * size - .5
    for t in f:
        q = p[t]
        lo, hi = np.floor(q.min(0) - 2).astype(int).clip(0, size - 1), np.ceil(q.max(0) + 2).astype(int).clip(0, size - 1)
        a, b, c = q
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        u = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / det
        v = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / det
        w = np.stack([1 - u - v, u, v], -1)
        inside = w.min(-1) >= -1e-4
        near = w.min(-1) * np.sqrt(abs(det)) > -rim
        w = w.clip(0, 1)
        w /= w.sum(-1, keepdims=True)
        val = w @ x[t]
        take = inside | near & ~got[Y, X]
        out[Y[take], X[take]] = val[take]
        got[Y[inside], X[inside]] = True
        got[Y[take], X[take]] = True
    return got, out


def shared(uv: np.ndarray, f: np.ndarray, mine: np.ndarray, used: np.ndarray, got: np.ndarray) -> np.ndarray:
    """The texels of `got` that other triangles than the `used` ones need too. Covered skin can lie on cloth or on the brow in the picture:
    those would show a patch."""
    n = got.shape[0]
    q = uv[f] * n
    lo, hi = np.floor(q.min(1)).astype(int).clip(0, n - 1), np.ceil(q.max(1)).astype(int).clip(0, n - 1)
    s = np.pad(got.cumsum(0).cumsum(1), ((1, 0), (1, 0)))
    x0, y0, x1, y1 = lo[:, 0], lo[:, 1], hi[:, 0] + 1, hi[:, 1] + 1
    near = s[y1, x1] - s[y0, x1] - s[y1, x0] + s[y0, x0] > 0
    one = np.ones((len(uv), 1), np.float32)
    return drawn(uv, f[near & ~mine], one, n)[0] | drawn(uv, f[near & mine & ~used], one, n, 0)[0]


def bare(pid: str, write: bool) -> None:
    if texture(pid, "albedo") is None:
        print(f"{pid:24s}wears another's pictures")
        return
    G = glb(glb_path(pid, False))
    v, uv = G["v"], G["uv"]
    me, head, neck = skin(G)
    mine = me[G["f"][:, 0]]
    n = check.normals(G, v)
    all_of_it = BVHTree.FromPolygons(v.tolist(), G["f"].tolist())
    hung = BVHTree.FromPolygons(v.tolist(), G["f"][~mine & (head[G["f"]].min(1) > .5)].tolist())      # hair and beard: they turn along
    moves = np.flatnonzero(me & (head + neck > MOVES) & (neck > .02))
    start = [Vector(v[i] + n[i] * .001) for i in moves]
    free = np.array([any(d.dot(Vector(n[i])) > .1 and all_of_it.ray_cast(o, d)[0] is None for d in check.DIRS) for i, o in zip(moves, start)])
    haired = np.array([hung.ray_cast(o, Vector(n[i]), REACH)[0] is not None for i, o in zip(moves, start)])
    place = np.unique(np.round(v[moves] * 2e4), axis=0, return_inverse=True)[1].ravel()
    free = np.bincount(place, free)[place] > 0                           # both sides of a seam alike
    under = ~free & ~haired
    colour, shade = texture(pid, "albedo"), texture(pid, "ao")
    A, O = tones(colour), tones(shade)
    lin = A[..., :3] ** 2.2
    grey = lin @ np.array([.3, .6, .1], np.float32)
    o = O if O.ndim == 2 else O[..., 0]
    ga, oa = at(grey, uv), at(o, uv)
    seen = moves[free & ~haired & (neck[moves] > .05) & (oa[moves] > .35)]
    if under.sum() < 5 or len(seen) < 8:
        print(f"{pid:24s}no neck to mend: {under.sum()} covered, {len(seen)} bare")
        return
    c = moves[under]
    far = cKDTree(v[moves[free]]).query(v[c])[0]
    d, k = cKDTree(v[seen]).query(v[c], k=min(24, len(seen)))
    w = 1 / (d + .01) ** 2
    w /= w.sum(1, keepdims=True)
    want_o = (oa[seen][k] * w).sum(1) * SHADE
    much = ((far - EDGE) / (FULL - EDGE)).clip(0, 1)
    x = np.c_[np.zeros(len(v)), oa, at(blur(lin), uv)].astype(np.float32)      # how much, the shade, the colour
    x[c, 0], x[c, 1] = much, want_o
    x[c, 2:] = (at(blur(lin), uv)[seen][k] * w[..., None]).sum(1)
    used = mine & (x[G["f"], 0].max(1) > 0)
    f = G["f"][used]
    dark = (oa[c] < .25) & (much > .5)
    print(f"{pid:24s}{len(c)} covered, {dark.sum()} of them black; bare skin {ga[seen].mean():.3f} shade {oa[seen].mean():.2f}, "
          f"covered {ga[c].mean():.3f} shade {oa[c].mean():.2f}", flush=True)
    if not write or dark.sum() < 8:                                     # a .webp loses a little each time it is saved: nobody is done twice
        return
    got, val = drawn(uv, f, x, lin.shape[0])
    m = (val[..., 0] * (got & ~shared(uv, G["f"], mine, used, got)))[..., None]
    spots = (grey / np.maximum(blur(grey, 4), 1e-4)).clip(.85, 1.15)[..., None]      # its fine grain; what cloth left there goes
    A[..., :3] = (lin + m * (val[..., 2:] * spots - lin)).clip(0, 1) ** (1 / 2.2)
    save(A, colour)
    got, val = drawn(uv, f, x, o.shape[0])
    m = val[..., 0] * (got & ~shared(uv, G["f"], mine, used, got))
    o = o + m * np.maximum(val[..., 1] - o, 0)
    save(o if O.ndim == 2 else np.dstack([o] * 3 + [O[..., 3:]]), shade)


def blur(t: np.ndarray, r: int = 6) -> np.ndarray:
    return uniform_filter(t, (2 * r + 1, 2 * r + 1, 1)[:t.ndim])


def save(t: np.ndarray, path: Path) -> None:
    im = Image.fromarray((t.clip(0, 1) * 255 + .5).astype(np.uint8))
    im.save(path, **({"quality": 95, "method": 2, "exact": True, "alpha_quality": 100} if path.suffix == ".webp" else {"optimize": True}))


if __name__ == "__main__":
    ids = sys.argv[1:]
    write = ids[0] != "measure"
    for one in ids if write else ids[1:]:
        bare(one, write)
