"""Builds the player's own arms: python3 tools/forge/arms/arms.py [sew] [paint] [export]  (no word: all three).

The skeleton, its rest pose and every authored grip stay those of assets/forged/fp_arms/*.json; only the skin and its textures are new.
Work files lie in $FP_ARMS_WORK (default /tmp/fp_arms). Needs `pip install bpy scipy pillow` and the MakeHuman data (tools/forge/people/README.md).
"""
import os
import sys
import time
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "people")]
from hand import FINGERS, ROOT, Hands, skeleton, skin_of  # noqa: E402
from sheet import SIZE, Mesh, grid, open_sky, raster, seam_of, spread, unfold  # noqa: E402
import sleeve  # noqa: E402

WORK = Path(os.environ.get("FP_ARMS_WORK", "/tmp/fp_arms"))
OUT = ROOT / "assets/forged/fp_arms"
LIFE = 1.25                  # the game shows the arms this much larger (CombatFeel.arms_scale)
SHOULDER_SLIM = 0.24         # how much narrower the sleeve's upper end is than the cloth fell
SHIRT = 108                  # columns of the shirt's end


def sew() -> None:
    WORK.mkdir(parents=True, exist_ok=True)
    _, old, H = skeleton()
    bpy.data.objects.remove(old)
    np.save(WORK / "wool.npy", sleeve.simulate(H))


# The nails of the base mesh, measured from the end of each finger's bone in the T-pose: across, along, half width, half length (mm).
NAILS = {"index": (-0.95, -7.55, 4.8, 6.05), "middle": (-1.65, -10.2, 4.75, 6.8), "ring": (-0.25, -7.4, 4.75, 6.6), "pinky": (-0.2, -4.4, 4.0, 3.85),
         "thumb": (-0.4, -7.7, 5.8, 7.4)}


def nail_plates(h: Hands) -> dict:
    """Centre, directions (across, along, out) and half sizes of every nail."""
    out = {}
    for f, (a, b, wide, long) in NAILS.items():
        J, L = h.src[f"{f}_03"], h.src[f"{f}_04_leaf"]
        d = (L - J) / np.linalg.norm(L - J)
        o = np.array([0, 0, 1.0]) if f != "thumb" else np.array([0.0, -0.75, 0.66])
        o = o - d * (o @ d)
        o /= np.linalg.norm(o)
        s = np.cross(o, d)
        c = L + (s * a + d * b) / 1000
        near = np.linalg.norm((h.t - c) - np.outer((h.t - c) @ o, o), axis=1) < 0.004
        out[f] = (c + o * ((h.t - c) @ o)[near].max(), s, d, o, wide / 1000, long / 1000)
    return out


def pieces(H: dict, old: dict) -> tuple:
    """The left arm: {name: mesh}, their weights are in `more["w"]` (columns: `bones`)."""
    h = Hands()
    bones = ["upperarm"] + h.bones
    F = np.array(h.f)
    n = np.cross(h.t[F[:, 2]] - h.t[F[:, 0]], h.t[F[:, 3]] - h.t[F[:, 1]])
    n /= np.linalg.norm(n, axis=1)[:, None]
    up = split(h.f, n[:, 2] > 0.0, h.t[F].mean(1))
    v = h.fit(H, "l", old)
    w = np.concatenate([np.zeros((len(v), 1)), h.w], 1)
    out = {"hand": Mesh(v, F, unfold(h.t, h.f, up, "hand"), {"own": h.t, "w": w})}

    S, E, W = (H[f"{b}_l"] for b in ("upperarm", "lowerarm", "hand"))
    elbow = np.linalg.norm(E - S) / (np.linalg.norm(E - S) + np.linalg.norm(W - E))

    def limb(share, wrist=None):
        """Weights by the share of the way to the wrist; `wrist`: how much the hand takes along."""
        a = np.zeros((*share.shape, len(bones)))
        k = np.clip((share - elbow) / 0.30 + 0.5, 0, 1)
        k = k * k * (3 - 2 * k)
        a[..., 0], a[..., 1] = 1 - k, k
        if wrist is not None:
            a[..., 1], a[..., 2] = a[..., 1] * (1 - wrist), wrist
        return a
    cloth = np.load(WORK / "wool.npy")
    L, N = cloth.shape[:2]
    # narrower at the shoulder: before a wall the arms are lowered, and the sleeve's upper end must leave the picture with them
    middle = cloth.mean(1, keepdims=True)
    slim = 1 - SHOULDER_SLIM * (1 - np.clip(np.arange(L) / (0.16 * L), 0, 1)) ** 1.5
    cloth = middle + (cloth - middle) * slim[:, None, None]
    share = np.linspace(sleeve.START, sleeve.END, L)
    # (the simulated rows slid along the arm: each takes the share where its middle lies)
    fine = np.linspace(-0.02, 1.08, 900)
    line, _ = sleeve.bend(fine, H, "l")
    share = fine[np.argmin(((cloth.mean(1)[:, None] - line[None]) ** 2).sum(-1), 1)]
    share = np.maximum.accumulate(share)
    a = np.arange(N + 1) / N

    def flat(rows, n_, wide, run):
        return np.stack([np.repeat((np.arange(n_) / n_ * wide)[None], rows, 0), np.repeat(run[:, None], n_, 1), np.zeros((rows, n_))], -1)
    round_ = LIFE * 2 * np.pi * 0.047
    run = np.linspace(0, 1, L) * LIFE * sleeve.SPARE * (sleeve.END - sleeve.START) * (np.linalg.norm(E - S) + np.linalg.norm(W - E))
    size = {"wool": (round_, run[-1])}
    wrap = lambda p, wd: np.concatenate([p, p[:, :1] + [wd, 0, 0]], 1)               # noqa: E731
    out["wool"] = grid(cloth, run, "wool", {"w": np.repeat(limb(share)[:, None], N, 1)})
    out["wool"].more["own"] = wrap(flat(L, N, round_, run), round_).reshape(-1, 3)
    c, sh, r = sleeve.cuff(cloth, H)
    r = r * LIFE
    size["cuff"] = (round_, r[-1])
    out["cuff"] = grid(c, r, "cuff", {"w": limb(sh, 0.10 * np.clip((sh - 0.90) / 0.06, 0, 1))}, inside=True)
    out["cuff"].more["own"] = wrap(flat(len(r), N, round_, r), round_).reshape(-1, 3)
    skin = v
    c, sh, r = sleeve.linen(skin, H, SHIRT)
    r = r * LIFE
    wide = LIFE * 2 * np.pi * 0.030
    size["linen"] = (wide, r[-1])
    # the shirt moves with the skin below it
    from scipy.spatial import cKDTree
    d, i = cKDTree(skin).query(c.reshape(-1, 3), k=6)
    q = 1 / np.maximum(d, 1e-5)
    ww = (w[i] * (q / q.sum(1)[:, None])[..., None]).sum(1).reshape(len(r), SHIRT, -1)
    for _ in range(6):
        ww = (np.roll(ww, 1, 1) + 2 * ww + np.roll(ww, -1, 1)) / 4
    out["linen"] = grid(c, r, "linen", {"w": ww})
    out["linen"].more["own"] = wrap(flat(len(r), SHIRT, wide, r), wide).reshape(-1, 3)
    return out, bones, size, h


def split(f: list, up: np.ndarray, c: np.ndarray) -> np.ndarray:
    """Back and palm as two whole patches: stray faces go with their neighbours."""
    edge = {}
    for k, q in enumerate(f):
        for i in range(4):
            edge.setdefault(tuple(sorted((q[i], q[(i + 1) % 4]))), []).append(k)
    near = [[] for _ in f]
    for a in edge.values():
        if len(a) == 2:
            near[a[0]].append(a[1])
            near[a[1]].append(a[0])
    up = up.copy()
    for _ in range(12):
        s = np.array([sum(up[j] for j in near[i]) for i in range(len(f))])
        m = np.array([len(near[i]) for i in range(len(f))])
        new = np.where(s * 2 > m, True, np.where(s * 2 < m, False, up))
        if (new == up).all():
            break
        up = new
    for want in (True, False):                                                 # islands within the other side
        left, parts = set(np.nonzero(up == want)[0]), []
        while left:
            stack, part = [left.pop()], []
            while stack:
                i = stack.pop()
                part.append(i)
                for j in near[i]:
                    if j in left:
                        left.discard(j)
                        stack.append(j)
            parts.append(part)
        parts.sort(key=len)
        for p in parts[:-1]:
            up[p] = not want
    return up


def paint_all() -> None:
    import colour
    from PIL import Image
    t0 = time.time()
    _, old, H = skeleton()
    P, bones, size, h = pieces(H, skin_of(old))
    nails = nail_plates(h)
    S = SIZE
    A, Nm = np.zeros((S, S, 3), np.uint8), np.zeros((S, S, 3), np.uint8)
    A[:], Nm[:] = (52, 42, 33), (128, 128, 255)
    R, O, M = np.full((S, S), 230, np.uint8), np.full((S, S), 255, np.uint8), np.zeros((S, S, 4), np.uint8)
    M[..., 3] = 128
    high = {k: m.finer(2 if k != "wool" else 1) for k, m in P.items()}
    around = [(m.v, m.f) for m in high.values()]
    low = lighter(P)
    done_all = np.zeros((S, S), bool)
    for k, m in high.items():
        weld = tube_weld(m) if k != "hand" else None
        n = m.normals(weld)
        ao = open_sky(m.v, n, around, 0.05, 48)
        if k == "hand":
            own_n = Mesh(m.more["own"], m.f, m.uv).normals()
        else:
            own_n = n
        pic, done = raster(m, np.concatenate([m.v * LIFE, m.more["own"], n, own_n, ao[:, None]], 1))
        lo = low[k]
        ln = lo.normals(seam(lo, k))
        lt = lo.tangents(ln)
        base, _ = raster(lo, np.concatenate([ln, lt], 1))
        N, T = base[..., :3], base[..., 3:]
        N = N / np.maximum(np.linalg.norm(N, axis=-1), 1e-6)[..., None]
        T = T - N * (T * N).sum(-1)[..., None]
        T = T / np.maximum(np.linalg.norm(T, axis=-1), 1e-6)[..., None]
        Bt = np.cross(N, T) * lo.hand
        g = pic[..., 6:9]
        B = np.stack([(g * T).sum(-1), (g * Bt).sum(-1), np.maximum((g * N).sum(-1), 0.2)], -1)
        B /= np.linalg.norm(B, axis=-1)[..., None]
        t = colour.Texels(done, pic[..., :3], pic[..., 3:6], pic[..., 9:12], pic[..., 12], B)
        if k == "hand":
            colour.hand(t, h.src, nails)
        else:
            step = np.linalg.norm(np.diff(pic[..., 3:6], axis=1), axis=-1)[done[:, 1:] & done[:, :-1]]
            p = colour.painter(dict.fromkeys(P, 1 / np.median(step[step > 0]) / S), S)
            (colour.shirt(t, p, *size[k]) if k == "linen" else colour.wool(t, p, k, *size[k]))
        y, x = t.yy, t.xx
        Nm[y, x] = (t.shade() * 0.5 + 0.5) * 255 + 0.5
        A[y, x] = t.col.clip(0, 1) * 255 + 0.5
        R[y, x] = t.rough.clip(0, 1) * 255
        M[y, x] = t.mask.clip(0, 1) * 255
        O[y, x] = t.ao * 255
        done_all |= done
        print("painted", k, t.n, "texels", round(time.time() - t0, 1), "s", flush=True)
    to, fr = spread(done_all)
    for a in (A, Nm, R, O, M):
        a[to] = a[fr]
    np.savez(WORK / "tex.npz", A=A, N=Nm, R=R, O=O, M=M)


def tube_weld(m: Mesh) -> np.ndarray:
    """Vertices at the same place are one for the normals: the seam of a tube after it was made finer."""
    _, i = np.unique(m.v.round(6), axis=0, return_inverse=True)
    return i.reshape(-1)


def seam(m: Mesh, k: str):
    return None if k == "hand" else tube_weld(m)


def lighter(P: dict) -> dict:
    """What the game draws: the hand one step finer than the base mesh, the coat with every second row."""
    out = {"hand": P["hand"].finer(1), "cuff": P["cuff"], "linen": P["linen"]}
    w = P["wool"]
    N = sleeve.ROUND + 1
    L = len(w.v) // N
    rows = np.unique(np.r_[0:L - 1:2, L - 1])
    at = {(r, c): i * N + c for i, r in enumerate(rows) for c in range(N)}
    uv = {}
    for q, u in zip(w.f, w.uv):
        for a, b in zip(q, u):
            uv[int(a)] = b
    keep = np.concatenate([np.arange(N) + r * N for r in rows])
    f = np.array([(at[rows[i], c], at[rows[i], c + 1], at[rows[i + 1], c + 1], at[rows[i + 1], c]) for i in range(len(rows) - 1) for c in range(N - 1)])
    out["wool"] = Mesh(w.v[keep], f, np.array([[uv[int(keep[a])] for a in q] for q in f]), {k: a[keep] for k, a in w.more.items()})
    return out


if __name__ == "__main__":
    todo = sys.argv[1:] or ["sew", "paint", "export"]
    if "sew" in todo:
        sew()
    if "paint" in todo:
        paint_all()
    if "export" in todo:
        import write
        write.run()
