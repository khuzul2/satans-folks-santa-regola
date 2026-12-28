"""Two pieces of sleeve for the folk women whose gown folds in on itself over the upper arm once the arms come up to hold an infant. Deterministic.

Run: python3 tools/forge/forge_infant_sleeves.py                                         (writes assets/forged/characters/clips/infant_sleeves.json)
     godot --headless --path . res://tools/import/infant_sleeves.tscn                     (makes assets/forged/characters/clips/infant_sleeves.res)

The gown is skinned for arms held out; hanging and bent they wring its sleeve so that the bare arm and the dark inside show in front of the shoulder.
Each piece spans that place as drawn cloth would: in the pose of Hold_Infant the sleeve is measured round the upper arm, the hollows between its
ridges are bridged, and the ends go under the shawl and into the sound sleeve below. It is then taken back to the T-pose with the weights of the gown
round it, so it moves with the sleeve in every clip, and wears the body's own material from a clean spot of the gown.
"""
from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

import bpy  # noqa: F401  (brings mathutils)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hold_infant_clips as hold  # noqa: E402
from packed import loose  # noqa: E402
from poses import fk, glb, glb_path  # noqa: E402
from stored import stored  # noqa: E402

BODY = "en_folk_f"                       # its two sisters have the same gown and shawl
SCALE = .8405660390853882                # metres per unit of the body's mesh
OUT = hold.CLIPS / "infant_sleeves.json"
ALONG = np.linspace(-.045, .165, 24)     # metres from the shoulder toward the elbow
ROUND = 30                               # points round the arm
SECTOR = {"l": (-95., 100.), "r": (-75., 125.)}   # degrees round the arm from the front, toward the chest
WIDEST = .056                            # a ridge farther from the bone than this is the bag of the gown, not its sleeve
UNDER = .0015                            # the piece lies this far under the line from ridge to ridge
TUCK = .006                              # its rim goes this far under the gown
BELOW_SHAWL = .003
OPENS = .6                               # from under the hem of the shawl it widens by at most this much per metre toward the elbow...
OPENS_ROUND = 2.                         # ...and round the arm
ARM_SKIN = .0025                         # at least this far off the bare arm
WANTED = .22                             # metres of clean cloth in the atlas, across
RADIUS = .035                            # of the arm, where its round is laid flat on that cloth


def tree(v, f) -> BVHTree:
    return BVHTree.FromPolygons([tuple(p) for p in v], [tuple(map(int, t)) for t in f])


def garments(G) -> np.ndarray:
    """Per triangle 0 the body, 1 the gown, 2 the shawl: the pieces of the mesh that hang together, by where they reach."""
    _, inv = np.unique(np.round(G["v"], 5), axis=0, return_inverse=True)
    f = inv.ravel()[G["f"]]
    lab = np.arange(f.max() + 1)
    while True:
        low = lab[f].min(1)
        new = lab.copy()
        np.minimum.at(new, f.ravel(), np.repeat(low, 3))
        new = new[new]
        if (new == lab).all():
            break
        lab = new
    out, of = np.full(len(f), -1), lab[f[:, 0]]
    v = G["v"] * SCALE
    for piece in np.unique(of):
        t = of == piece
        p = v[np.unique(G["f"][t])]
        lo, hi = p.min(0), p.max(0)
        if len(p) < 3000:
            continue
        out[t] = 0 if hi[0] > .6 else 1 if lo[1] < .05 else 2
    return out


def cast(t: BVHTree, at, out, far=.16) -> float:
    """How far from the bone the outermost cloth is, nan: none."""
    hit = t.ray_cast(Vector(at + out * far), Vector(-out), far)
    return far - hit[3] if hit[0] is not None else np.nan


def soft(a, s, axis):
    """A Gaussian over the grid, `s` in steps; the rim is held."""
    n = int(np.ceil(3 * s))
    k = np.exp(-.5 * (np.arange(-n, n + 1) / s) ** 2)
    k /= k.sum()
    p = np.pad(a, [(n, n) if i == axis else (0, 0) for i in range(a.ndim)], mode="edge")
    return np.apply_along_axis(lambda x: np.convolve(x, k, mode="valid"), axis, p)


def ridge_line(x, r) -> np.ndarray:
    """The line that a cloth drawn over the points takes: the upper hull."""
    ok = ~np.isnan(r)
    if ok.sum() < 2:
        return r
    px, pr, up = x[ok], r[ok], []
    for q in zip(px, pr):
        while len(up) > 1 and (up[-1][0] - up[-2][0]) * (q[1] - up[-2][1]) >= (up[-1][1] - up[-2][1]) * (q[0] - up[-2][0]):
            up.pop()
        up.append(q)
    up = np.array(up)
    return np.interp(x, up[:, 0], up[:, 1])


def painted(name: str, size: int) -> np.ndarray:
    """A texture of the body at `size` squared, 0 .. 1, rows from the top like the uv of a glb."""
    a = np.asarray(Image.open(stored(glb_path(BODY).parent / f"{BODY}_{name}")).convert("RGB").resize((size, size), Image.Resampling.BOX), float) / 255
    return a


def windows(a: np.ndarray, n: int) -> np.ndarray:
    """The sum over every n x n window, by its corner."""
    t = np.pad(a.cumsum(0).cumsum(1), ((1, 0), (1, 0)))
    return t[n:, n:] - t[:-n, n:] - t[n:, :-n] + t[:-n, :-n]


def clean_cloth(G, kind, like: np.ndarray) -> tuple:
    """Where the atlas has WANTED metres of the gown in one piece, as even as can be and in the tones it has at the vertices `like`:
    the uv of its middle, and uv per metre."""
    v, uv, f = G["v"] * SCALE, G["uv"], G["f"][kind == 1]
    size = 1024
    filled = np.zeros((size, size), bool)
    for t in f:
        p = uv[t] * size
        lo, hi = np.floor(p.min(0)).astype(int), np.ceil(p.max(0)).astype(int) + 1
        x, y = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5)
        a, b, c = p
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9:
            continue
        s = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / d
        r = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / d
        inside = (s >= -.01) & (r >= -.01) & (s + r <= 1.01)
        filled[np.clip(y[inside].astype(int), 0, size - 1), np.clip(x[inside].astype(int), 0, size - 1)] = True
    e1, e2 = v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]
    u1, u2 = uv[f[:, 1]] - uv[f[:, 0]], uv[f[:, 2]] - uv[f[:, 0]]
    per = np.sqrt(np.abs(u1[:, 0] * u2[:, 1] - u1[:, 1] * u2[:, 0]) / np.maximum(np.linalg.norm(np.cross(e1, e2), axis=1), 1e-12))
    density = float(np.median(per))
    half = int(np.ceil(WANTED * .5 * density * size))
    n = 2 * half
    whole = windows(filled.astype(float), n) > n * n - .5
    if not whole.any():
        raise SystemExit("no clean piece of the gown in the atlas")
    worse = np.zeros(whole.shape)
    row, col = np.clip((uv[like] * size).astype(int), 0, size - 1).T[::-1]
    for name, weight in (("albedo.webp", 2.), ("mask.png", 1.), ("ao.png", .5)):
        for a in np.moveaxis(painted(name, size), 2, 0):
            mid, sq = windows(a, n) / n ** 2, windows(a * a, n) / n ** 2
            worse += weight * (np.abs(mid - np.median(a[row, col])) + np.sqrt(np.maximum(sq - mid * mid, 0)))
    y, x = np.unravel_index(np.where(whole, worse, np.inf).argmin(), whole.shape)
    return np.array([x + half, y + half]) / size, density


def sleeve(G, kind, M, v, at, side) -> dict:
    names = np.array(G["bones"])
    arm = (G["w"] * np.isin(names[G["j"]], [b + side for b in ("upperarm_", "lowerarm_", "clavicle_")])).sum(1)
    f = G["f"]
    of_arm = (kind == 1) & (arm[f].mean(1) > .5)
    gown, skin, shawl = tree(v, f[of_arm]), tree(v, f[(kind == 0) & (arm[f].mean(1) > .5)]), tree(v, f[kind == 2])
    a, e = at["upperarm_" + side], at["lowerarm_" + side]
    axis = hold.unit(e - a)
    front = hold.unit(np.array([0, 0, 1.]) - axis * axis[2])
    inward = np.cross(axis, front) * (1 if side == "l" else -1)
    lo, hi = SECTOR[side]
    turn = np.radians(np.linspace(lo, hi, ROUND))
    ways = [front * np.cos(t) + inward * np.sin(t) for t in turn]
    cloth = np.array([[cast(gown, a + axis * s, w) for w in ways] for s in ALONG])
    bare = np.array([[cast(skin, a + axis * s, w) for w in ways] for s in ALONG])
    over = np.array([[cast(shawl, a + axis * s, w) for w in ways] for s in ALONG])
    over = np.where(over < bare, np.nan, over)             # beyond the hem a ray meets the shawl behind the arm
    raw = np.where(cloth > WIDEST, np.nan, cloth)
    r = np.stack([ridge_line(ALONG, raw[:, k]) for k in range(ROUND)], 1)
    r = np.stack([ridge_line(turn, row) for row in r])
    r = soft(soft(r, 1.2, 0), 1.6, 1) - UNDER
    most, ds, dt = np.nan_to_num(over - BELOW_SHAWL, nan=1.), ALONG[1] - ALONG[0], (turn[1] - turn[0]) * RADIUS
    outside = (cloth > over) & (cloth < WIDEST)            # ridges of the gown that lie over the shawl: between them the piece does too
    outside[:, 1:-1] |= outside[:, :-2] & outside[:, 2:] | outside[:, :-2] & np.roll(outside, -2, 1)[:, 1:-1] | np.roll(outside, 2, 1)[:, 1:-1] & outside[:, 2:]
    most[outside] = 1.
    for _ in range(ROUND):
        most[1:] = np.minimum(most[1:], most[:-1] + OPENS * ds)
        most[:, 1:] = np.minimum(most[:, 1:], most[:, :-1] + OPENS_ROUND * dt)
        most[:, :-1] = np.minimum(most[:, :-1], most[:, 1:] + OPENS_ROUND * dt)
    arm_here = np.where(bare < WIDEST, bare, np.nan)
    off_the_arm = np.minimum(arm_here + ARM_SKIN, np.maximum(np.nan_to_num(over, nan=1.) - .001, arm_here + .0012))
    r = np.fmax(np.minimum(r, soft(soft(most, .8, 0), .8, 1)), off_the_arm)
    # the rims go under the gown
    x, y = np.arange(len(ALONG)), np.arange(ROUND)
    rim = np.clip(1 - np.minimum(np.minimum(x, x[-1] - x)[:, None] / 3, np.minimum(y, y[-1] - y)[None] / 4), 0, 1)
    r = r - rim * (np.maximum(r - np.nan_to_num(np.where(cloth > WIDEST, np.nan, cloth), nan=1.), 0) + TUCK)
    r = np.maximum(soft(soft(r, .6, 0), .6, 1), .004)
    p = np.array([[a + axis * s + w * r[i, k] for k, w in enumerate(ways)] for i, s in enumerate(ALONG)])
    # weights: of the gown round it
    near = np.unique(f[of_arm])
    bones = np.zeros((*r.shape, len(names)))
    for i in range(len(ALONG)):
        for k in range(ROUND):
            d = np.linalg.norm(v[near] - p[i, k], axis=1)
            best = np.argsort(d, kind="stable")[:16]
            share = 1 / (d[best] + .01) ** 2
            for q, m in zip(near[best], share / share.sum()):
                np.add.at(bones[i, k], G["j"][q], m * G["w"][q])
    bones = soft(soft(bones, 1.5, 0), 1.5, 1)
    order = np.argsort(-bones, axis=2, kind="stable")[..., :4]
    w4 = np.take_along_axis(bones, order, 2)
    w4 /= w4.sum(2, keepdims=True)
    A = np.stack([M[b] for b in G["bones"]])
    T = (A[order] * w4[..., None, None]).sum(2)
    back = np.linalg.inv(T[..., :3])
    rest = np.einsum("ikab,ikb->ika", back, p - T[..., 3])
    n = np.cross(np.gradient(p, axis=1), np.gradient(p, axis=0))
    out = np.array([ways] * len(ALONG))
    n *= np.sign((n * out).sum(2, keepdims=True))
    n = hold.unit(np.einsum("ikab,ikb->ika", back, n / np.linalg.norm(n, axis=2, keepdims=True)))
    quads = [(i * ROUND + k, i * ROUND + k + 1, (i + 1) * ROUND + k, (i + 1) * ROUND + k + 1) for i in range(len(ALONG) - 1) for k in range(ROUND - 1)]
    tris = np.array([t for q in quads for t in ((q[0], q[1], q[2]), (q[1], q[3], q[2]))])
    q = p.reshape(-1, 3)
    faces = np.cross(q[tris[:, 1]] - q[tris[:, 0]], q[tris[:, 2]] - q[tris[:, 0]])
    if (faces * out.reshape(-1, 3)[tris[:, 0]]).sum() < 0:
        tris = tris[:, ::-1]
    flat = np.stack([(np.array([[k * (hi - lo) / (ROUND - 1)] for k in range(ROUND)]).T * np.pi / 180 * RADIUS).repeat(len(ALONG), 0),
                     (ALONG - ALONG[0])[:, None].repeat(ROUND, 1)], 2)
    return {"rest": rest.reshape(-1, 3), "normal": n.reshape(-1, 3), "bones": order.reshape(-1, 4), "weights": w4.reshape(-1, 4), "tris": tris,
            "flat": (flat - flat.reshape(-1, 2).mean(0)).reshape(-1, 2), "posed": q, "near": near}


def held_pose(k: int = 0) -> dict:
    """The key `k` of Hold_Infant as fk takes it."""
    c = json.loads(hold.OUT.read_text(encoding="utf-8"))["clips"]["Hold_Infant"]
    key = lambda v: v[k if len(v) > 1 else 0]
    p = {b: [key(v)[i] for i in (1, 2, 3, 0)] for b, v in c["rot"].items()}
    p["pelvis"] += key(c["pelvis"])
    return p


def dye_and_segment(G) -> tuple:
    """COLOR_0 and TEXCOORD_1 per vertex: which cloth it is for the dyes, which segment of the body, how worn."""
    raw = loose(glb_path(BODY).read_bytes())
    n = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + n])
    a = j["accessors"][j["meshes"][0]["primitives"][0]["attributes"]["COLOR_0"]]
    v = j["bufferViews"][a["bufferView"]]
    kind, full = {5126: ("<f4", 1), 5123: ("<u2", 65535), 5121: ("u1", 255)}[a["componentType"]]
    size = np.dtype(kind).itemsize * int(a["type"][3])
    step, start = v.get("byteStride", size), 28 + n + v.get("byteOffset", 0) + a.get("byteOffset", 0)
    rows = np.stack([np.frombuffer(raw, np.uint8, size, start + i * step) for i in range(a["count"])])
    colour = rows.copy().view(kind).reshape(len(rows), -1).astype(float) / full
    return (colour if colour.shape[1] == 4 else np.c_[colour, np.ones(len(colour))]), G["uv2"]


def build() -> dict:
    G = glb(glb_path(BODY))
    kind = garments(G)
    M = {b: m * SCALE for b, m in fk(G, held_pose()).items()}
    at = {b: M[b][:, :3] @ np.linalg.inv(G["ibm"][i])[:3, 3] + M[b][:, 3] for i, b in enumerate(G["bones"])}
    A = np.stack([M[b] for b in G["bones"]])
    T = (A[G["j"]] * G["w"][:, :, None, None]).sum(1)
    v = np.einsum("nij,nj->ni", T[:, :, :3], G["v"]) + T[:, :, 3]
    colour, segment = dye_and_segment(G)
    names = np.array(G["bones"])[G["j"][np.arange(len(v)), G["w"].argmax(1)]]
    of_gown = np.unique(G["f"][kind == 1])
    spot, per = clean_cloth(G, kind, of_gown[np.char.startswith(names[of_gown], "upperarm")])
    out = {}
    for side in "lr":
        p = sleeve(G, kind, M, v, at, side)
        near = p.pop("near")                               # it is cut and dyed with the upper arm that it is on
        near = near[names[near] == "upperarm_" + side]
        kinds, of, many = np.unique(np.round(segment[near, 0], 4), return_inverse=True, return_counts=True)
        near = near[of.ravel() == many.argmax()]
        like = near[np.linalg.norm(v[near] - p["posed"].mean(0), axis=1).argmin()]
        n = len(p["rest"])
        p["uv"] = spot + p.pop("flat") * per
        p["uv2"] = np.repeat(segment[like][None], n, 0)
        p["colour"] = np.repeat(colour[like][None], n, 0)
        p["bones"] = np.array(G["bones"])[p["bones"]]
        out[side] = p
    return out


def main() -> None:
    data = {}
    for side, p in build().items():
        p.pop("posed")
        data[side] = {k: (np.round(a, 5) if a.dtype.kind == "f" else a).ravel().tolist() for k, a in p.items()}
        print("sleeve", side, len(p["rest"]), "points,", len(p["tris"]), "triangles; uv", np.round(p["uv"].min(0), 3).tolist(), np.round(p["uv"].max(0), 3).tolist(),
              "segment and wear", np.round(p["uv2"][0], 3).tolist(), "dye", np.round(p["colour"][0], 2).tolist())
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, separators=(",", ":"))
        f.write("\n")


if __name__ == "__main__":
    main()
