"""Forges the village dog (en_dog_film): one body and skeleton, three coats.

  python3 tools/forge/dogs/dog.py [mesh] [paint] [glb]        without a step: all of them (pip install bpy==5.3.1)
  python3 tools/forge/dogs/dog.py look <clip>:<second> ...    quick clay pictures of poses, /tmp/beasts/dog/look.png

The body is a distance field (dog_form.py) made light, laid out and painted by the wolf's tools (tools/forge/beasts), the skeleton and the
clips are our own (dog_rig.py, dog_clips.py) over the leg solver and the writer of the hoofed animals (tools/forge/hoofed).
"""
from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "beasts"), str(HERE.parent / "hoofed")]
import animal  # noqa: E402
import coat  # noqa: E402
import dog_coat  # noqa: E402
import dog_form as form  # noqa: E402
import dog_rig  # noqa: E402
import wolf  # noqa: E402
from coat import rgb, sm, unit  # noqa: E402

ROOT = HERE.parents[2]
WORK = Path(os.environ.get("BEASTS_WORK", "/tmp/beasts")) / "dog"
NAME = "en_dog_film"
OUT = ROOT / f"assets/forged/creatures/{NAME}/{NAME}"
FPS = 30


class Kind:
    """What tools/forge/beasts/animal.py asks for."""

    TRIANGLES, SIZE = 17000, 2048

    def __init__(self, which: str = "dun") -> None:
        self.which, self.CARDS = which, dog_coat.COATS[which]["cards"]

    @staticmethod
    def fine(p):
        x, y, z = p.T
        f = np.maximum(0.75 * sm(0.60, 0.68, y) + 0.25 * sm(0.70, 0.74, y), 0.62 * sm(0.055, 0.035, z))
        f = np.maximum(f, 0.45 * sm(0.46, 0.40, z))
        return np.maximum(f, np.exp(-((np.abs(p - np.abs(form.EYE) * np.sign(np.c_[x, y, z])) ** 2).sum(1)) / 0.018 ** 2))

    @staticmethod
    def dense(p):
        x, y, z = p.T
        return 1 + 1.1 * sm(0.60, 0.70, y) + 0.2 * sm(0.08, 0.03, z) - 0.35 * sm(-0.32, -0.40, y) * (z > 0.5)

    def skin(self, F, p, n):
        return dog_coat.skin(F, p, n, self.which)

    def part(self, name, p, n, m, y, x):
        if name != "lids":
            return wolf.part(name, p, n, {"uv": m["uv"]}, y, x)
        f = (((x + .5) / self.SIZE - m["uv"][..., 0].min()) / 0.05).clip(0, 1)
        a = rgb(dog_coat.COATS[self.which]["mask"])
        kls = np.zeros((len(f), 4), np.float32)
        kls[:, 0], kls[:, 3] = .35, .5
        return a * (0.7 + 0.6 * f)[:, None], np.full(len(f), .7, np.float32), np.ones(len(f), np.float32), kls, n


def parts() -> list:
    """Teeth, claws, eyes and lids; the jaw's teeth stand in the open jaw of the model."""
    t = lambda x, y, z: wolf.turned((x, float(form.near(y)), z))
    n = lambda x, y, z: (x, float(form.near(y)), z)
    cone, P = wolf._cone, []
    for s in (-1, 1):
        P.append(cone(n(s * 0.0150, 0.8480, 0.7470), n(s * 0.0168, 0.8550, 0.7215), 0.0038, 7, 4, (0, 0.0020, 0)))
        P.append(cone(t(s * 0.0110, 0.8480, 0.7325), t(s * 0.0138, 0.8465, 0.7550), 0.0034, 7, 4, (0, 0.0018, 0)))
        for k in range(3):
            P.append(cone(n(s * (0.0022 + 0.0042 * k), 0.8740 - 0.0022 * k, 0.7465), n(s * (0.0022 + 0.0044 * k), 0.8755 - 0.0022 * k, 0.7390 - 0.0006 * k), 0.0021, 5, 2))
            P.append(cone(t(s * (0.0018 + 0.0033 * k), 0.8570 - 0.0020 * k, 0.7360), t(s * (0.0018 + 0.0035 * k), 0.8585 - 0.0020 * k, 0.7435), 0.0017, 5, 2))
        for k, (y, h) in enumerate(((0.839, 0.0045), (0.825, 0.0060), (0.809, 0.0070), (0.792, 0.0095), (0.776, 0.0068), (0.763, 0.0050))):
            x = 0.0175 + 0.0062 * (0.839 - y) / 0.086
            P.append(cone(n(s * x, y, 0.7430), n(s * (x + 0.0006), y - 0.001, 0.7415 - h), 0.0036 + 0.0010 * (k == 3), 5, 2))
            q = 0.0150 + 0.0070 * (0.839 - y) / 0.086
            P.append(cone(t(s * q, y - 0.007, 0.7345), t(s * (q + 0.0004), y - 0.008, 0.7385 + h * 0.9), 0.0034 + 0.0010 * (k == 4), 5, 2))
    teeth = wolf._pack(P, "teeth", 0.30)
    C = []
    for s in (-1, 1):
        for x, y, m in ((0.107, 0.396, 0.90), (0.105, -0.308, 0.84)):
            for dx, out in ((-0.0295, 0.010), (-0.0110, 0.034), (0.0110, 0.034), (0.0295, 0.010)):
                at = np.array([s * (x + dx * 1.04 * m), y + (out + 0.026) * m, 0.0225 * m])
                C.append(cone(at, at + [0, 0.0190 * m, -0.0155 * m], 0.0042 * m, 6, 3, (0, 0.002, 0.0035)))
    claws = wolf._pack(C, "claws", 0.36)
    eyes, lids = [], []
    for s in (-1, 1):
        eyes.append(_cap(s, form.BALL, 100, 7, 14))
        lids.append(_lid(s, form.BALL + 0.0013))
    return [teeth, claws, wolf._pack(eyes, "eyes", 0.42), wolf._pack(lids, "lids", 0.48)]


def _frame(s):
    look = unit(np.array([s * 0.62, 0.78, 0.0]))
    return look, np.cross(np.array([0, 0, 1.0]), look), np.array([0, 0, 1.0])


def _faces_out(p, t):
    n = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    bad = (n * p[t].mean(1)).sum(1) < 0
    t[bad] = t[bad][:, ::-1]
    return t


def _cap(s, r, deg, rings, sides):
    """An eyeball; what is given as f is the angle from the pupil."""
    look, a, b = _frame(s)
    p, t, g = [look * r], [(0, 1 + i, 1 + (i + 1) % sides) for i in range(sides)], [0.0]
    for k in range(1, rings + 1):
        w = np.radians(deg) * k / rings
        for i in range(sides):
            q = 2 * np.pi * i / sides
            p.append((look * np.cos(w) + (a * np.cos(q) + b * np.sin(q)) * np.sin(w)) * r)
            g.append(k / rings)
    for i in range(sides):
        for k in range(rings - 1):
            c, e = 1 + k * sides + i, 1 + k * sides + (i + 1) % sides
            t += [(c, c + sides, e + sides), (c, e + sides, e)]
    p = np.array(p)
    return p + np.array(form.EYE) * [s, 1, 1], _faces_out(p, np.array(t)), np.array(g)


def _lid(s, r):
    """The upper lid, a slice of a slightly larger ball behind the brow."""
    look, a, b = _frame(s)
    p, t, g, seg, rings = [], [], [], 10, 5
    for i in range(rings + 1):
        el = np.radians(40 + 62 * i / rings)
        for k in range(seg + 1):
            az = np.radians(-80 + 160 * k / seg)
            p.append((look * np.cos(el) * np.cos(az) + b * np.sin(el) * np.cos(az) + a * np.sin(az)) * r)
            g.append(i / rings)
    for i in range(rings):
        for k in range(seg):
            c = i * (seg + 1) + k
            t += [(c, c + 1, c + seg + 2), (c, c + seg + 2, c + seg + 1)]
    p = np.array(p)
    return p + np.array(form.EYE) * [s, 1, 1], _faces_out(p, np.array(t)), np.array(g)


def assemble(F, M: dict, pieces: list, names_only: bool = False) -> dict:
    """The dog with its mouth closed, body, parts and locks as one surface with weights."""
    share = lambda p: wolf.jaw_share(p)
    jaw_all = share(M["P"])
    closed = wolf.swing(M["P"], jaw_all, form.GAPE)
    W, names = dog_rig.weights(closed, M["T"], jaw_all)
    ix = {n: i for i, n in enumerate(names)}
    P, N, tan, uv, w, T, sort, mate, lock, k = [], [], [], [], [], [], [], [], [], 0

    def add(m, p, n, ww, what=0, other=None, of=None):
        nonlocal k
        sort.append(np.full(len(p), what)), mate.append(np.arange(k, k + len(p)) if other is None else k + other), lock.append(np.full(len(p), -1) if of is None else of)
        P.append(p), N.append(n), uv.append(m["uv"]), w.append(ww), T.append(m["T"] + k)
        tan.append(np.c_[m["way"], m["tan"][:, 3]])
        k += len(p)

    def shut(m, j):
        p = wolf.swing(m["P"], j, form.GAPE)
        m["way"] = unit(wolf.swing(m["P"] + m["tan"][:, :3] * 1e-3, j, form.GAPE) - p)
        return p, unit(wolf.swing(m["P"] + m["N"] * 1e-3, j, form.GAPE) - p)

    b = animal.split(M)
    add(b, *shut(b, jaw_all[b["at"]]), W[b["at"]])
    for m in pieces:
        c = animal.split(m)
        j = m["jaw"][c["at"]]
        p, n = shut(c, j)
        ww = np.zeros((len(p), len(names)))
        side = np.where(p[:, 0] >= 0, "L", "R")
        if m["name"] == "teeth":
            ww[:, ix["Head"]], ww[:, ix["Jaw"]] = 1 - j, j
        elif m["name"] == "claws":
            for s in "LR":
                ww[(side == s) & (p[:, 1] > 0), ix["FrontHoof." + s]] = 1
                ww[(side == s) & (p[:, 1] < 0), ix["BackHoof." + s]] = 1
        else:
            for s in "LR":
                ww[side == s, ix[("Eye." if m["name"] == "eyes" else "Lid.") + s]] = 1
        add(c, p, n, ww, 2 if m["name"] in ("eyes", "lids") else 1)
    L = dog_coat.locks(F, M)
    V, NN, UV, TT, root, roots = L.done()
    t = unit(np.cross(np.cross(NN, np.roll(V, -1, 0) - V + 1e-6), NN))
    hair = {"P": V, "N": NN, "uv": UV, "tan": np.c_[t, np.ones(len(V))], "T": TT}
    jr = share(roots)
    at = wolf.swing(roots, jr, form.GAPE)
    n, other = 0, []
    for a, b in zip(L.V[::2], L.V[1::2]):                                                   # the two edges of a lock, row by row
        other += [np.arange(n + len(a), n + len(a) + len(b)), np.arange(n, n + len(a))]
        n += len(a) + len(b)
    add(hair, *shut(hair, jr[root]), dog_rig.follow(closed, W, at)[root], 3, np.concatenate(other), root)
    print("triangles", sum(len(q) for q in T), "of them locks", len(TT), "points", k)
    return {"P": np.concatenate(P), "N": np.concatenate(N), "tan": np.concatenate(tan), "uv": np.concatenate(uv), "W": np.concatenate(w), "T": np.concatenate(T), "names": names,
            "sort": np.concatenate(sort), "mate": np.concatenate(mate), "lock": np.concatenate(lock)}


def level(d: dict, body: int, share: float, widen: float, parts: tuple = (2,)) -> dict:
    """A lighter dog: the body with `body` triangles, a part of the locks made wider, and only some of the small parts."""
    import bpy
    kind = d["sort"][d["T"][:, 0]]
    T = d["T"][kind == 0]
    own, at = np.unique(np.round(d["P"][T.ravel()], 6), axis=0, return_inverse=True)
    F = at.reshape(-1, 3)
    good = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])
    T, F = T[good], F[good]
    me = bpy.data.meshes.new("body")
    me.from_pydata(own.tolist(), [], F.tolist())
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", d["uv"][T.ravel()].astype(np.float32).ravel())
    ob = bpy.data.objects.new("body", me)
    bpy.context.collection.objects.link(ob)
    fine = ob.vertex_groups.new(name="fine")                                                # the head keeps more of its triangles
    head = sm(.56, .66, own[:, 1]) * .8
    for i in np.flatnonzero(head > 0):
        fine.add([int(i)], float(head[i]), "REPLACE")
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio, m.vertex_group, m.invert_vertex_group, m.vertex_group_factor = body / len(F), "fine", True, 1.0
    got = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    got.calc_loop_triangles()
    p = np.array([v.co for v in got.vertices])
    loops = np.array([t.loops for t in got.loop_triangles]).ravel()
    vert = np.array([l.vertex_index for l in got.loops])[loops]
    uv = np.array([u.uv for u in got.uv_layers[0].data])[loops]
    bpy.data.objects.remove(ob)
    from scipy.spatial import cKDTree
    b = np.flatnonzero(d["sort"] == 0)
    near = b[cKDTree(d["P"][b]).query(p)[1]]
    key, first, back = np.unique(np.c_[vert, np.round(uv * 8192)], axis=0, return_index=True, return_inverse=True)
    v = vert[first]
    q = {"P": p[v], "N": d["N"][near[v]], "tan": d["tan"][near[v]], "uv": uv[first], "W": d["W"][near[v]], "T": back.reshape(-1, 3)}
    keep = np.isin(d["sort"], parts)
    P = d["P"].copy()
    if share > 0:
        locks = np.random.default_rng(5).random(d["lock"].max() + 1) < share
        hair = d["lock"] >= 0
        keep |= hair & locks[d["lock"]]
        P[hair] = .5 * (P[hair] + P[d["mate"][hair]]) + .5 * widen * (P[hair] - P[d["mate"][hair]])
    rest = d["T"][keep[d["T"][:, 0]]]
    used, at = np.unique(rest, return_inverse=True)
    out = {k: np.concatenate([q[k], (P if k == "P" else d[k])[used]]) for k in ("P", "N", "tan", "uv", "W")}
    out["T"] = np.concatenate([q["T"], at.reshape(-1, 3) + len(q["P"])])
    return out


def write(d: dict) -> None:
    import glb
    from dog_clips import DogClips
    S = dog_rig.Solver(dog_rig.Dog())
    K, k = DogClips(dog_rig.Dog(), S), form.SCALE
    moves, info = {}, {}
    for name, (n, loop, speed, _) in sorted(K.list.items()):
        frames, strain = K.sample(name)
        moves[name] = [(R, {b: x * k for b, x in X.items()}) for R, X in frames]
        info[name] = {"frames": n, "length_s": round(n / FPS, 4), "loop": loop, **({"speed_mps": round(speed * k, 4)} if speed else {})}
        if strain > .02:
            print(f"{name}: a leg is {strain * 1000:.0f} mm too short")
    print(len(moves), "clips; the nose misses its place by", round(K.miss * 1000, 2), "mm")
    b = {n: (np.asarray(h) * k, np.asarray(t) * k, p) for n, (h, t, p) in dog_rig.bones().items()}
    steps = [d, level(d, 7200, .40, 1.6, (1, 2)), level(d, 2300, .13, 2.7)]
    print("triangles by level", [len(q["T"]) for q in steps])
    mat = f"mat_{NAME}"
    one = lambda q: {"v": q["P"] * k, "n": q["N"], "tan": q["tan"], "uv": q["uv"], "uv2": np.tile([.5 / 16, 0.0], (len(q["P"]), 1)), "w": q["W"], "f": q["T"], "material": mat}
    got = glb.write(Path(f"{OUT}.glb"), b, {n: np.eye(3) for n in b}, [{"name": f"{NAME}_lod{i}", "surfaces": [one(q)]} for i, q in enumerate(steps)], [mat], moves)
    rep = {"id": NAME, "kind": "dog", "fps": FPS, "bones": got["bones"], "triangles": len(d["T"]), "levels": [{"triangles": len(q["T"])} for q in steps], "withers_m": round(.745 * k + .035, 3), "clips": info,
           "sources": "none: made by tools/forge/dogs (CC0)"}
    for f in (OUT.with_suffix(".json"), ROOT / f"scenes/props/creatures/{NAME}.clips.json"):
        f.write_text(json.dumps(rep, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(got)


def look(d: dict, poses: list, out: Path, view: str = "side") -> None:
    """The skinned body in clay, one picture a pose."""
    from PIL import Image

    from dog_clips import DogClips
    S = dog_rig.Solver(dog_rig.Dog())
    K = DogClips(dog_rig.Dog(), S)
    ims = []
    for q in poses:
        name, t = q.split(":")
        R, X = S.solve(K.list[name][3](float(t)))
        p = dog_rig.deform(S, d["names"], d["P"], d["W"], R, X)
        a = {"side": (p[:, 1], p[:, 2], p[:, 0]), "front": (p[:, 0], p[:, 2], p[:, 1]), "top": (p[:, 1], p[:, 0], p[:, 2])}[view]
        ims.append(_draw(*a, d["T"]))
    cols = min(3, len(ims))
    h, w = ims[0].shape
    o = np.zeros((h * -(-len(ims) // cols), w * cols), np.uint8)
    for i, im in enumerate(ims):
        o[h * (i // cols):h * (i // cols) + h, w * (i % cols):w * (i % cols) + w] = im
    Image.fromarray(o).save(out)


def _draw(u, v, depth, T, px: float = 360.0) -> np.ndarray:
    W, H = int(1.95 * px), int(1.12 * px)
    A = np.stack([(u + .95) * px, H - (v + .06) * px], 1)
    n = np.cross(np.stack([u, v, depth], 1)[T[:, 1]] - np.stack([u, v, depth], 1)[T[:, 0]], np.stack([u, v, depth], 1)[T[:, 2]] - np.stack([u, v, depth], 1)[T[:, 0]])
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    lit = (40 + 200 * np.abs(n @ unit(np.array([.35, .75, .55])))).clip(0, 255)
    y, x, c = animal.raster(np.stack([A[T][..., 0] / W, A[T][..., 1] / W], -1), np.repeat(np.stack([depth[T], np.repeat(lit[:, None], 3, 1)], -1)[:, :, :], 1, 1), W)
    ok = y < H
    y, x, c = y[ok], x[ok], c[ok]
    o = np.argsort(c[:, 0], kind="stable")
    im = np.full((H, W), 16, np.uint8)
    im[y[o], x[o]] = c[o, 1]
    im[min(H - 1, int(H - .06 * px))] = np.maximum(im[min(H - 1, int(H - .06 * px))], 70)
    return im


def main() -> None:
    steps = sys.argv[1:] or ["mesh", "paint", "glb"]
    WORK.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    say = lambda *a: print(*a, round(time.time() - t0, 1), "s", flush=True)
    if steps[0] == "look":
        d = dict(np.load(WORK / "whole.npz", allow_pickle=True))
        d["names"] = list(d["names"])
        view = steps.pop() if steps[-1] in ("side", "front", "top") else "side"
        return look(d, steps[1:], WORK / "look.png", view)
    F = form.body(float(os.environ.get("DOG_STEP", .0025)))
    say("field", F.n)
    if "mesh" in steps:
        np.savez(WORK / "mesh.npz", **animal.lighten(Kind(), F))
        say("mesh")
    M = dict(np.load(WORK / "mesh.npz"))
    pieces = parts()
    if "paint" in steps:
        for which in dog_coat.COATS:
            K = Kind(which)
            maps = animal.paint(K, F, M, pieces)
            if which == "dun":
                animal.save_maps(K, maps, OUT)
                from PIL import Image
                for end in ("rough", "ao", "mask"):                                         # the same pixels in a smaller file
                    f = Path(f"{OUT}_{end}.png")
                    Image.open(f).save(f.with_suffix(".webp"), lossless=True, quality=100, method=6)
                    f.unlink()
            else:
                from PIL import Image
                Image.fromarray(np.dstack([maps["A"], maps["AL"]])[::-1]).save(f"{OUT}_albedo_{which}.webp", quality=95, method=2, exact=True, alpha_quality=100)
            say("painted", which)
    if "glb" in steps or "rig" in steps:
        d = assemble(F, M, pieces)
        np.savez(WORK / "whole.npz", **{**d, "names": np.array(d["names"])})
        say("assembled")
        if "glb" in steps:
            write(d)
            say("glb")


if __name__ == "__main__":
    main()
