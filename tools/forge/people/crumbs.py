"""After `export`, for finished files: crumbs.py [--dry] <id> [...]. Where cloth is cut into pieces for the atlas, a few triangles stay over
as pieces of their own, a handful of texels large, and look like dark chips on it. Each of them takes the picture of the cloth beside it,
mirrored at the edge they share. Works on both .glb of <id>; nothing but the crumbs' own places in the atlas changes.
A second kind of chip lies in the baked shade: single triangles that count as shut in although all the cloth around them is open. They
take the shade around them (`shades`, writes <id>_ao).
"""
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from base import recipe, wearer
from neck import ASSETS, Skin

MOST = 4                                     # triangles of a crumb
LEAST_M2 = 6e-6                              # smaller ones nobody sees
PIECE = 60                                   # triangles of the piece it joins, at least
SHUT, OPEN = 185, 225                        # baked shade of a triangle that is shut in, and of cloth that is not
DARK = .85                                   # so much darker than the cloth beside it, or it is left as it is


def look(maps, u):
    """How bright the picture is at some places, with the shade that is baked for them, and the class there."""
    at = lambda m: m[tuple(np.clip((u[:, k] * m.shape[1 - k]).astype(int), 0, m.shape[1 - k] - 1) for k in (1, 0))].astype(float)
    colour, kind, shade = (at(m) for m in maps)
    return (colour.mean(1) * shade / 255).mean(), kind[0]


def beyond(s: Skin, P, w, a: int, q: list, end, who):
    """Where in the atlas the corners `who` lie when they are mirrored into the triangle `q` at the edge from `a` to `end`."""
    long = np.linalg.norm(end - P[a])
    along = (end - P[a]) / long
    if w[q[0]] != w[a]:
        q = [q[1], q[0], q[2]]
    ua, ub, uc = (s.U[x] for x in q)
    c = P[q[2]] - P[a]
    inward = (uc - ua - (ub - ua) * (c @ along) / long) / max(np.linalg.norm(c - along * (c @ along)), 1e-6)     # one metre away from the edge
    d = P[who] - P[a]
    out = np.linalg.norm(d - np.outer(d @ along, along), axis=1)
    return ua + np.outer(d @ along / long, ub - ua) + np.outer(out, inward)


def crumbs(path, maps, dry: bool) -> int:
    s = Skin(path)
    _, w = np.unique(np.round(s.V.astype(float), 5), axis=0, return_inverse=True)
    w = w.reshape(-1)
    uv = np.unique(np.concatenate([w[:, None].astype(float), np.round(s.U, 6)], 1), axis=0, return_inverse=True)[1].reshape(-1)
    F, P = uv[s.F], s.V.astype(float)
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]]])
    isl = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (uv.max() + 1,) * 2), False)[1][F[:, 0]]
    many = np.bincount(isl)
    area = np.linalg.norm(np.cross(P[s.F[:, 1]] - P[s.F[:, 0]], P[s.F[:, 2]] - P[s.F[:, 0]]), axis=1) / 2
    side = {}
    for t, f in enumerate(s.F):
        for k in range(3):
            side.setdefault(tuple(sorted((w[f[k]], w[f[(k + 1) % 3]]))), []).append((t, k))
    n = 0
    U = s.U.copy()
    for i in np.nonzero(many <= MOST)[0]:
        T = np.nonzero(isl == i)[0]
        if area[T].sum() < LEAST_M2:
            continue
        who, best = np.unique(s.F[T]), None
        was, kind = look(maps, s.U[s.F[T]].mean(1))
        for t in T:
            for k in range(3):
                a, b = s.F[t][k], s.F[t][(k + 1) % 3]
                for t2, k2 in side[tuple(sorted((w[a], w[b])))]:
                    if many[isl[t2]] < PIECE:
                        continue
                    new = beyond(s, P, w, a, [s.F[t2][(k2 + j) % 3] for j in range(3)], P[b], who)
                    will, its = look(maps, new)
                    if was < will * DARK and np.abs(kind - its).max() < 12 and (best is None or will > best[0]):
                        best = (will, new)
        if best is not None:
            U[who] = best[1]
            n += 1
            if dry:
                print("   ", P[who].mean(0).round(2), "%.0f mm2" % (area[T].sum() * 1e6), "class", kind, "%.0f -> %.0f" % (was, best[0]))
    if n and not dry:
        s.U = np.clip(U, s.U.min(0), s.U.max(0))
        s.write()
    return n


def shades(pid: str, dry: bool) -> int:
    path = next((ASSETS / pid).glob(f"{pid}_ao.[pw]*[gp]"), None)
    if path is None:
        return 0                             # wears another's clothes
    im = Image.open(path)
    s, a = Skin(ASSETS / pid / f"{pid}.glb"), np.array(im.convert("L"))
    _, w = np.unique(np.round(s.V.astype(float), 5), axis=0, return_inverse=True)
    w, P, T = w.reshape(-1), s.V.astype(float), s.U[s.F]
    size = np.array(a.shape[::-1])
    at = lambda u: a[tuple(np.clip((u * size).astype(int), 0, size - 1).T[::-1])].astype(float)
    mid = T.mean(1)
    shade = np.mean([at(mid)] + [at(mid * .5 + T[:, k] * .5) for k in range(3)], 0)
    area = np.linalg.norm(np.cross(P[s.F[:, 1]] - P[s.F[:, 0]], P[s.F[:, 2]] - P[s.F[:, 0]]), axis=1) / 2
    side, near = {}, [[] for _ in s.F]
    for t, f in enumerate(s.F):
        for k in range(3):
            side.setdefault(tuple(sorted((w[f[k]], w[f[(k + 1) % 3]]))), []).append(t)
    for v in side.values():
        if len(v) == 2:
            near[v[0]].append(v[1])
            near[v[1]].append(v[0])
    dark, seen, n = shade < SHUT, set(), 0
    for t in np.nonzero(dark)[0]:
        if t in seen:
            continue
        group = [t]
        seen.add(t)
        for q in group:
            for r in near[q]:
                if dark[r] and r not in seen:
                    seen.add(r)
                    group.append(r)
        ring = sorted({r for q in group for r in near[q]} - set(group))
        if len(group) > MOST + 2 or len(ring) < 3 or shade[ring].min() < OPEN or area[group].sum() < LEAST_M2:
            continue
        n += 1
        spot = Image.new("L", im.size)
        for q in group:
            ImageDraw.Draw(spot).polygon([tuple(x) for x in T[q] * size], fill=1, outline=1, width=3)
        spot = (np.asarray(spot) > 0) & (a < OPEN)
        a[spot] = round(shade[ring].mean())
    if n and not dry:
        out = Image.fromarray(a).convert(im.mode)
        out.save(path, **({"lossless": True, "quality": 100, "method": 6, "exact": True} if path.suffix == ".webp" else {"optimize": True}))
    return n


if __name__ == "__main__":
    dry = "--dry" in sys.argv
    for i in [a for a in sys.argv[1:] if not a.startswith("--")]:
        home = ASSETS / wearer(recipe(i))
        maps = [np.asarray(Image.open(next(home.glob(f"{home.name}_{m}.[pw]*[gp]"))).convert(c)) for m, c in (("albedo", "RGB"), ("mask", "RGB"), ("ao", "L"))]
        print(i, [crumbs(p, maps, dry) for p in (ASSETS / i / f"{i}.glb", ASSETS / i / f"{i}_light.glb") if p.exists()],
              shades(i, dry), flush=True)
