"""Forges the carter's mare from nothing but her recipe (content_src/models/creatures/en_mare.json): no outside model, picture or clip.

    pip install bpy==5.3.1 numpy scipy numba scikit-image pillow
    python tools/forge/forge_horse.py [mesh] [paint] [glb] [--size 4096]          (all three steps without one; about 8 minutes)

Work files lie in /tmp/horse. Out come assets/forged/creatures/en_mare/en_mare.glb (three levels of detail, one skeleton, all clips at 30 fps),
its maps as .webp and scenes/props/creatures/en_mare.clips.json. The parts are in tools/forge/hoofed (horse.py, horse_coat.py, horse_clips.py).
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
for part in ("people", "beasts", "hoofed"):                                        # hoofed first: some names are taken twice
    sys.path.insert(0, str(ROOT / "tools" / "forge" / part))

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import glb  # noqa: E402
import horse  # noqa: E402
import horse_clips  # noqa: E402
import levels  # noqa: E402
import mesh  # noqa: E402
import motion  # noqa: E402
import rig  # noqa: E402
import skin  # noqa: E402
import view  # noqa: E402
import horse_coat as coats  # noqa: E402, I001
from coat import sm, unit  # noqa: E402

WORK = Path(os.environ.get("HORSE_WORK", "/tmp/horse"))
OUT = ROOT / "assets" / "forged" / "creatures" / "en_mare"
T0 = time.time()
HAIR = ((1.0, 1.0, 1.0), (.42, 1.7, .6), (.16, 2.8, .35))                              # share of the cards, their width, their segments


def say(*a) -> None:
    print("[horse]", *a, f"({time.time() - T0:.0f} s)", flush=True)


def animal():
    r = json.loads((ROOT / "content_src" / "models" / "creatures" / "en_mare.json").read_text(encoding="utf-8"))
    A = horse.Horse(r)
    A.build()
    return A


def make_mesh(A) -> None:
    """The fine hide, its light siblings with one texture layout, and the hair."""
    r, u = A.m, A.unit
    P, T = horse.fine(A, r["fine"])
    say("fine", len(T))
    F = coats.Field(A)
    got = {"fine_P": P, "fine_T": T}
    view.reset()
    hairs = [coats.grow(A, F, *q) for q in HAIR]
    rope = coats.ropes(A, F)
    want = [b - len(h["T"]) - (len(rope["T"]) if i < 2 else 0) - (700, 240, 60)[i] for i, (b, h) in enumerate(zip(r["budget_triangles"], hairs))]
    say("hair", [len(h["T"]) for h in hairs], "rope", len(rope["T"]), "left for the hide", want)
    Q, t = mesh.decimate(P / u, T, want[0], levels.density(A, P / u))
    lab = mesh.charts(A, Q, t)
    uv = mesh.unwrap(Q, t, lab, lambda k: 1.45 if k in (2, 3) else 1.2 if k in (4, 5, 6, 7) else 1.10 if k >= 8 else .95)
    uv = (uv - uv.min((0, 1))) / (uv.max((0, 1)) - uv.min((0, 1))) * [1, coats.BODY_TOP - .004] + [0, .001]
    say("layout")
    out = [(Q, t, uv)]
    for n in want[1:]:
        out.append(mesh.reduce_uv(Q, t, uv, n, levels.density(A, Q)))
    for i, (q, t, v) in enumerate(out):
        got.update({f"P{i}": q * u, f"T{i}": t, f"uv{i}": v})
        got.update({f"h{i}_{k}": a for k, a in hairs[i].items()})
        say("level", i, len(t))
    got.update({f"rope_{k}": a for k, a in rope.items()})
    np.savez(WORK / "mesh.npz", **got)


def body_of(M, i: int) -> dict:
    P, T, uv = M[f"P{i}"].astype(float), M[f"T{i}"], M[f"uv{i}"]
    t, s, _ = levels.tangents(P, T, uv)
    return {"P": P, "T": T, "uv": uv, "N": mesh.normals(P, T), "tan": np.concatenate((t, np.repeat(s[:, None, None], 3, 1)), 2)}


def make_maps(A, M, size: int) -> None:
    view.reset()
    F = coats.Field(A)
    d = coats.Paint(A, F, (M["fine_P"].astype(float), M["fine_T"])).maps(body_of(M, 0), size, say)
    say("painted")
    OUT.mkdir(parents=True, exist_ok=True)
    f = lambda a: a[::-1]
    less = lambda a, k: a.reshape(size // k, k, size // k, k, *a.shape[2:]).mean((1, 3)).astype(np.uint8)
    q = lambda n: OUT / f"en_mare_{n}.webp"
    Image.fromarray(f(np.dstack([d["A"], d["AL"]]))).save(q("albedo"), quality=93, method=4, exact=True, alpha_quality=100)
    Image.fromarray(f(less(d["N"], 2))).save(q("normal"), quality=93, method=4)
    for n, k in (("rough", "R"), ("ao", "O"), ("mask", "K")):
        a = less(d[k], 2) if n != "mask" else less(d[k], 4)
        Image.fromarray(f(a)).save(q(n), lossless=n == "mask", quality=90 if n != "mask" else 100, method=4, exact=True)
    say("saved", {p.name: p.stat().st_size for p in sorted(OUT.glob("*.webp"))})


def weights(A, M, i: int, W0, names) -> tuple:
    """(hide, hair, rope) weights of one level from those of the finest hide."""
    u, ix = A.unit, {n: k for k, n in enumerate(names)}
    Q0 = M["P0"].astype(float)
    tree = cKDTree(Q0)

    def near(p):
        d, k = tree.query(p, 3)
        w = 1 / np.maximum(d, 1e-6)
        return (W0[k] * (w / w.sum(1, keepdims=True))[:, :, None]).sum(1)

    Wb = skin._four(near(M[f"P{i}"].astype(float)))
    root, t, kind, p = M[f"h{i}_root"].astype(float), M[f"h{i}_t"], M[f"h{i}_kind"], M[f"h{i}_P"].astype(float)
    Wh = near(root)
    jaw = Wh[:, ix["Jaw"]].copy()
    del jaw
    free = np.clip(t, 0, 1)

    def give(m, share, bones):
        a = np.zeros((m.sum(), len(names)))
        for n, w in bones:
            a[:, ix[n]] += w
        Wh[m] = Wh[m] * (1 - share[:, None]) + a * share[:, None]

    m = kind == "mane"
    c = A.crest()
    s = cKDTree(c).query(root[m])[1] / 59
    lie = sm(.10, .60, free[m])[:, None]                                          # what lies on the neck goes with the skin below it, or it sinks in when she lowers her head
    Wh[m] = Wh[m] * (1 - lie) + near(p[m]) * lie
    give(m, sm(.04, .75, free[m]) * .70, [("Mane1", np.clip((.58 - s) / .30, 0, 1)), ("Mane2", np.clip(1 - np.abs(s - .58) / .30, 0, 1)), ("Mane3", np.clip((s - .58) / .30, 0, 1))])
    m = kind == "fore"
    give(m, sm(.05, .8, free[m]) * .92, [("Forelock", 1.0)])
    m = kind == "tail"
    z = p[m][:, 2]
    top = A.own_bones(rig.bones(A))["TailHair1"][0][2] * u
    k = np.clip((top - z) / .20, 0, 2.999)                                                # which link of the chain
    e = lambda j: np.clip(1 - np.abs(k - .5 - j), 0, 1) if 0 < j < 2 else np.clip((1.5 - k if j == 0 else k - 1.5), 0, 1)
    parts = np.stack([e(j) for j in range(3)], 1)
    parts /= np.maximum(parts.sum(1, keepdims=True), 1e-6)
    give(m, sm(.05, .45, free[m]) * sm(.10, -.10, z - top), [(f"TailHair{j + 1}", parts[:, j]) for j in range(3)])
    Wr = np.zeros((len(M["rope_P"]), len(names)))
    h = M["rope_hang"]
    Wr[:, ix["Head"]], Wr[:, ix["Beard"]] = 1 - h, h
    return Wb, skin._four(Wh), Wr


def surface(P, N, uv, T, W, mat: str, tan=None) -> dict:
    return {"v": P, "n": N, "uv": uv, "uv2": np.tile((.5 / 16, .30), (len(P), 1)), "w": W, "f": T, "material": mat, "tan": tan}


def cut(b: dict) -> tuple:
    """One vertex for every pair of place, layout and tangent."""
    T, uv, tan = b["T"].ravel(), b["uv"].reshape(-1, 2), b["tan"].reshape(-1, 4)
    key = np.c_[T, (uv * 65536).round(), (tan[:, 3:] > 0)]
    _, i, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    n = len(i)
    t = np.zeros((n, 3))
    for c in range(3):                                                                    # the tangents of a vertex's corners as one
        t[:, c] = np.bincount(back.ravel(), tan[:, c], n)
    return T[i], uv[i], np.c_[unit(t), np.where(tan[i, 3] > 0, 1.0, -1.0)], back.reshape(-1, 3)


def tan_of(P, N, uv, T) -> np.ndarray:
    """Tangents of cards and ropes, straight from the layout."""
    a, b = P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]
    s, t = uv[T[:, 1]] - uv[T[:, 0]], uv[T[:, 2]] - uv[T[:, 0]]
    r = s[:, 0] * t[:, 1] - s[:, 1] * t[:, 0]
    r = np.where(np.abs(r) < 1e-12, 1e-12, r)
    g = (a * t[:, 1:] - b * s[:, 1:]) / r[:, None]
    h = (b * s[:, :1] - a * t[:, :1]) / r[:, None]
    out, bi = np.zeros_like(P), np.zeros_like(P)
    for k in range(3):
        np.add.at(out, T[:, k], unit(g))
        np.add.at(bi, T[:, k], unit(h))
    out = unit(out - N * (out * N).sum(1, keepdims=True))
    return np.c_[out, np.where((np.cross(N, out) * bi).sum(1) >= 0, 1.0, -1.0)]


def small(A, i: int, names) -> list:
    """Eyes and lids of a level: places, normals, uv, triangles, weights."""
    out, u = [], A.unit
    seg = ((20, 8), (12, 5), (7, 3))[i]
    for s, n in ((1, "L"), (-1, "R")):
        for what, (vf, uv), at, bone in (("eye", mesh.ball(A, *seg), coats.EYE_L if s > 0 else coats.EYE_R, "Eye."), ("lid", mesh.lid(A, seg[0] // 2, max(2, seg[1] // 2)), coats.LID, "Lid.")):
            if what == "lid" and i == 2:
                continue
            v, f = vf
            v = v * (s, 1, 1) * u
            f = f if s > 0 else f[:, ::-1]
            W = np.zeros((len(v), len(names)))
            W[:, names.index(bone + n)] = 1
            out.append((v, mesh.normals(v, f), np.array(at[:2]) + (uv * .96 + .02) * np.array(at[2:]), f, W))
    return out


def join(parts: list) -> tuple:
    k, T = 0, []
    for p in parts:
        T.append(p[3] + k)
        k += len(p[0])
    return tuple(np.concatenate([p[j] for p in parts]) for j in range(3)) + (np.concatenate(T), np.concatenate([p[4] for p in parts]))


def make_glb(A, M) -> None:
    u = A.unit
    view.reset()
    W0, names = skin.body(A, M["P0"].astype(float) / u, M["T0"], say)
    np.savez(WORK / "weights.npz", W=W0, names=np.array(names))
    meshes = []
    for i in range(3):
        b = body_of(M, i)
        Wb, Wh, Wr = weights(A, M, i, W0, names)
        at, uv, tan, T = cut(b)
        parts = [(b["P"][at], b["N"][at], uv, T, Wb[at])] + small(A, i, names)
        if i < 2:
            parts.append((M["rope_P"].astype(float), M["rope_N"], M["rope_uv"], M["rope_T"], Wr))
        n0 = len(at)
        P, N, uv, T, W = join(parts)
        more = T[T[:, 0] >= n0] - n0
        tn = np.r_[tan, tan_of(P[n0:], N[n0:], uv[n0:], more)]
        s = [surface(P, N, uv, T, W, "cr_mare", tn)]
        h = {k: M[f"h{i}_{k}"] for k in ("P", "N", "uv", "T")}
        hP, hN = h["P"].astype(float), h["N"].astype(float)
        s.append(surface(hP, hN, h["uv"], h["T"], Wh, "cr_mare_hair", tan_of(hP, hN, h["uv"], h["T"])))
        meshes.append({"name": f"en_mare_lod{i}", "surfaces": s})
        say("level", i, "triangles", sum(len(q["f"]) for q in s), "vertices", sum(len(q["v"]) for q in s))
    S = motion.Solver(A)
    K = horse_clips.HorseClips(A, S)
    say(f"the mouth misses the hay by {K.miss * u * 1000:.1f} mm")
    moves, info = {}, {}
    for name, (n, loop, speed, _) in sorted(K.list.items()):
        got, strain = K.sample(name)
        moves[name] = [(R, {b: x * u for b, x in X.items()}) for R, X in got]
        info[name] = {"frames": n, "length_s": round(n / 30, 4), "loop": loop}
        if speed:
            info[name]["speed_mps"] = round(speed * u, 4)
        if strain * u > .02:
            say(f"{name}: a leg is {strain * u * 1000:.0f} mm too short")
    arm = skin.armature(A, "rest")
    rest = {b.name: np.array(b.matrix_local.to_3x3()) for b in arm.data.bones}
    bones = {n: (np.asarray(h) * u, np.asarray(t) * u, p) for n, (h, t, p) in rig.bones(A).items()}
    got = glb.write(OUT / "en_mare.glb", bones, rest, meshes, ["cr_mare", "cr_mare_hair"], moves)
    say("glb", got)
    np.save(WORK / "moves.npy", np.array([moves, rest, bones, names], dtype=object), allow_pickle=True)
    with open(ROOT / "scenes" / "props" / "creatures" / "en_mare.clips.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump({"id": "en_mare", "model": "assets/forged/creatures/en_mare/en_mare.glb", "fps": 30, "clips": info,
                   "note": "speed_mps: the ground speed at which no foot slides at playback speed 1"}, f, indent=2, sort_keys=True)
        f.write("\n")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("steps", nargs="*", default=["mesh", "paint", "glb"])
    p.add_argument("--size", type=int, default=4096)
    a = p.parse_args()
    WORK.mkdir(parents=True, exist_ok=True)
    A = animal()
    if "mesh" in a.steps:
        make_mesh(A)
    M = dict(np.load(WORK / "mesh.npz"))
    if "paint" in a.steps:
        make_maps(A, M, a.size)
    if "glb" in a.steps:
        make_glb(A, M)
    say("done")


if __name__ == "__main__":
    main()
