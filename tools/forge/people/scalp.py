"""Strands on the scalp under parted hair, on bodies that are finished. Between the first cards of the hair the head's own skin shows, painted
in the hair's colour but smooth until 2026-12-29: from above a bald, plastic patch. This draws the roots of the hair there, combed from the
parting to both sides, darker than the hair over them, in colour and in relief. paint.py does it itself since.

`python3 scalp.py <id> [...]` writes albedo and normal; `python3 scalp.py measure <id> [...]` says how much of the scalp can be seen.
"""
import sys

import numpy as np
import bpy  # noqa: F401  (mathutils comes with it)
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import check
from bare_neck import at, drawn, save, shared, skin, texture, tones
from noise3 import combed
from poses import glb, glb_path

DIRS = [Vector(d).normalized() for d in ((0, 1, .3), (0, 1, 1), (.5, 1, .5), (-.5, 1, .5), (0, .5, 1), (.8, .7, 0), (-.8, .7, 0), (0, .8, -.6))]    # y up


def stature(pid: str) -> float:
    import json
    from pathlib import Path
    return json.loads((Path(__file__).parent / "recipes" / f"{pid}.json").read_text()).get("stature", 1.0)


def scalp(pid: str, write: bool) -> None:
    colour, relief = texture(pid, "albedo"), texture(pid, "normal")
    if colour is None:
        print(f"{pid:24s}wears another's pictures")
        return
    G = glb(glb_path(pid, False))
    v, uv, f = G["v"], G["uv"], G["f"]
    me, head, _ = skin(G)
    mine = me[f[:, 0]]
    P = np.c_[v[:, 0], -v[:, 2], v[:, 1]] / stature(pid)                  # the first villager's metres: z up, the face at -y
    P[:, 0] -= P[me & (head > .5), 0].mean()
    n = check.normals(G, v)
    A = tones(colour)
    col = at(A, uv)[:, :3]
    on = me & (head > .5)
    high, front = P[on, 2].max(), P[on, 1].min()
    crown = on & (P[:, 2] > high - .02)
    cheek = on & (P[:, 2] < high - .10) & (P[:, 2] > high - .17) & (P[:, 1] < front + .06)
    hair, bare = np.median(col[crown], 0), np.median(col[cheek], 0)
    line = hair - bare
    if line @ line < .012 or line.sum() > 0:
        print(f"{pid:24s}bald, grey or covered for good")
        return
    much = (((col - bare) @ line) / (line @ line)).clip(0, 1) * (on & (P[:, 2] > high - .20))
    much = ((much - .45) / .4).clip(0, 1)
    all_of_it = BVHTree.FromPolygons(v.tolist(), f.tolist())
    seen = np.array([sum(d.dot(Vector(n[i])) > .1 and all_of_it.ray_cast(Vector(v[i] + n[i] * .002), d)[0] is None for d in DIRS)
                     if much[i] > .5 else 0 for i in range(len(v))])
    print(f"{pid:24s}hair {np.round(hair, 2)} skin {np.round(bare, 2)}: {(much > .5).sum()} points of scalp, {(seen > 0).sum()} of them seen", flush=True)
    if not write or (seen > 0).sum() < 10:
        return
    x = np.c_[much, P].astype(np.float32)
    used = mine & (much[f].max(1) > 0)
    got, val = drawn(uv, f[used], x, A.shape[0])
    got &= ~shared(uv, f, mine, used, got)
    m, s = np.zeros(got.shape, np.float32), np.zeros(got.shape, np.float32)
    m[got] = val[got][:, 0]
    s[got] = combed(val[got][:, 1:])
    A[..., :3] *= 1 + m[..., None] * (.42 + .62 * s[..., None] - 1)
    save(A, colour)
    N = tones(relief)
    k = A.shape[0] // N.shape[0]
    h = s.reshape(N.shape[0], k, N.shape[0], k).mean((1, 3))
    on = m[::k, ::k]
    d = N[..., :3] * 2 - 1
    for axis, c in ((1, 0), (0, 1)):
        d[..., c] -= on * (np.roll(h, -1, axis) - np.roll(h, 1, axis)).clip(-.6, .6) * (1 if c == 0 else -1)
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    N[..., :3] = N[..., :3] * (on[..., None] == 0) + (d * .5 + .5) * (on[..., None] > 0)
    save(N, relief)


if __name__ == "__main__":
    ids = sys.argv[1:]
    write = ids[0] != "measure"
    for one in ids if write else ids[1:]:
        scalp(one, write)
