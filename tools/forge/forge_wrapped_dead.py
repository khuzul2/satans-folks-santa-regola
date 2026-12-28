"""The village's dead, sewn into coarse linen and tied at chest, knees and ankles: three grown bodies, each near and light. No face, no blood.

    python tools/gd.py forge tools/forge/forge_wrapped_dead.py content_src/models/burial/wrapped_dead.json
    (or, with bpy from pip: python3 tools/forge/forge_wrapped_dead.py -- content_src/models/burial/wrapped_dead.json [ids...] [--work=<folder>])

Writes assets/forged/props/burial/<id>.glb, <id>_light.glb and wrapped_dead.json. A body of the game (`body`) is laid on its back with the arms the
recipe gives it, legs together, feet dropped; the linen is drawn round it, tied and pleated at the cords, a little too large, and Blender's cloth solver lets it settle
(about a minute a body). `--work` keeps the solved cloth, so that the later steps can be tried again at once.
Space here: Godot's, metres; x to the dead one's left, y up, z along the body, the head at -z. The origin is the middle of the body's length, at
half the height of its trunk; the ground under it is `rests` lower. The shape key `sag` is the body carried by shoulders and feet.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

import bpy
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import ConvexHull

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parent / "people"))
import forge_common as fc  # noqa: E402
from burial_mesh import Parts, export, from_blender, shade, to_blender, unit  # noqa: E402
from poses import glb, glb_path, rest_heads  # noqa: E402
from seat_clips import X, Y, Z, Sitter, about, frame  # noqa: E402

OUT = fc.ROOT / "assets/forged/props/burial"
LINEN, CORD = "mat_shroud", "mat_shroud_cord"
NU, NV = 112, 176                       # threads of the cloth round and along the body
FRAMES = 40                             # of the solver


def mesh_object(name: str, v, f):
    me = bpy.data.meshes.new(name)
    me.from_pydata(to_blender(v).tolist(), [], [list(map(int, q)) for q in f])
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------------------------------------------------- the body
def lay_out(p: dict) -> tuple[np.ndarray, np.ndarray, dict]:
    """The skin of the body on its back (vertices, triangles) and its joints, in the space of the file."""
    G = glb(glb_path(p["body"]))
    H = rest_heads(G)
    up = {b: G["bones"][q] if q >= 0 else None for b, q in zip(G["bones"], G["parent"])}
    D, at, a0 = {"root": np.eye(3)}, {"root": np.zeros(3), "pelvis": H["pelvis"].copy()}, None
    trunk = {"pelvis": (0, 0), "spine_01": (-3, 0), "spine_02": (-2, 0), "spine_03": (4, 0), "neck_01": (p["nod"] * .6, p["turn"] * .4), "Head": (p["nod"], p["turn"])}
    for b, (bend, turn) in trunk.items():
        D[b] = about(Y, turn) @ about(X, bend)
        if a0:
            at[b] = at[a0] + D[a0] @ (H[b] - H[a0])
        a0 = b
    for s, m in (("l", 1), ("r", -1)):
        c, a, e, w = "clavicle_" + s, "upperarm_" + s, "lowerarm_" + s, "hand_" + s
        at[c], D[c] = at["spine_03"] + D["spine_03"] @ (H[c] - H["spine_03"]), about(Z, -m * 4) @ about(Y, -m * 8)
        at[a] = at[c] + D[c] @ (H[a] - H[c])
        wrist, elbow, points, palm = p["arm_" + s]
        at[e], at[w] = Sitter.bend(at[a], np.array(wrist), H[e] - H[a], H[w] - H[e], np.array(elbow, float))
        Sitter.limb(D, a, e, at[a], at[e], at[w], H[e] - H[a], H[w] - H[e], Z)
        D[w] = frame(points, palm) @ frame(X * m, -Y).T
        t, k, f, o = "thigh_" + s, "calf_" + s, "foot_" + s, "ball_" + s
        at[t] = at["pelvis"] + D["pelvis"] @ (H[t] - H["pelvis"])
        ankle = np.array([m * p["ankles_apart"] / 2, .082, -.03])
        long = np.linalg.norm(H[k] - H[t]) + np.linalg.norm(H[f] - H[k])
        at[k], at[f] = Sitter.bend(at[t], at[t] + unit(ankle - at[t]) * long * p["legs_straight"], H[k] - H[t], H[f] - H[k], np.array([m * .25, 0, 1.0]))
        Sitter.limb(D, t, k, at[t], at[k], at[f], H[k] - H[t], H[f] - H[k], Z)
        D[f] = D[o] = about(Y, m * p["toes_out"]) @ about(X, p["toes_down"])
    M = np.zeros((len(G["bones"]), 3, 4))
    for i, b in enumerate(G["bones"]):
        D.setdefault(b, D[up[b]] if up[b] else np.eye(3))
        if b not in at:
            at[b] = at[up[b]] + D[up[b]] @ (H[b] - H[up[b]])
        M[i, :, :3], M[i, :, 3] = D[b], at[b] - D[b] @ H[b]
    v = np.einsum("vj,vjab,vb->va", G["w"], M[G["j"]], np.c_[G["v"], np.ones(len(G["v"]))])
    mid = (v[:, 1].max() + v[:, 1].min()) / 2
    lie = lambda q: np.stack([q[..., 0], q[..., 2], mid - q[..., 1]], -1) * p["size"]
    return lie(v), G["f"], {b: lie(a) for b, a in at.items()}


def capsule(a, b, ra: float, rb: float, flat: float = 1.0, n: int = 20, m: int = 10) -> tuple[list, list]:
    a, b = np.array(a, float), np.array(b, float)
    along = unit(b - a)
    u = unit(np.cross(along, [0, 1, 0]))
    w = np.cross(u, along)
    vs, fs = [], []
    for i in range(m + 1):
        for q in range(n):
            t = 2 * np.pi * q / n
            vs.append(a + (b - a) * i / m + (np.cos(t) * u + np.sin(t) * w * flat) * (ra + (rb - ra) * i / m) * (1 if 0 < i < m else .3))
    for i in range(m):
        fs += [(i * n + q, i * n + (q + 1) % n, (i + 1) * n + (q + 1) % n, (i + 1) * n + q) for q in range(n)]
    return vs, fs + [tuple(range(n))[::-1], tuple(m * n + q for q in range(n))]


def solid(p: dict) -> tuple[np.ndarray, dict]:
    """The body as one closed skin: what the cloth lies on. The thighs, hidden by a rag on the body it is made from, are filled in."""
    v, f, J = lay_out(p)
    k = p["size"]
    parts = [capsule(J["thigh_" + s], J["calf_" + s], .082 * k, .056 * k) for s in "lr"] + [capsule(J["calf_" + s], J["foot_" + s], .054 * k, .037 * k) for s in "lr"]
    hips = J["pelvis"]
    parts += [capsule(hips + [-.08 * k, .01, .06], hips + [.08 * k, .01, .06], .108 * k, .108 * k), capsule(J["spine_03"] + [0, 0, .05], hips, .13 * k, .125 * k, .8),
              capsule(J["neck_01"], J["Head"] + np.array([0, .02, -.05]), .052 * k, .062 * k)]
    vs, fs = v.tolist(), [list(map(int, q)) for q in f]
    for a, b in parts:
        n = len(vs)
        vs += [list(q) for q in a]
        fs += [[n + i for i in q] for q in b]
    raw = mesh_object("raw", vs, fs)
    r = raw.modifiers.new("r", "REMESH")
    r.mode, r.voxel_size = "VOXEL", .011
    s = raw.modifiers.new("s", "SMOOTH")
    s.iterations, s.factor = 4, .5
    me = bpy.data.meshes.new_from_object(raw.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(raw)
    return from_blender([q.co for q in me.vertices]), J


# ------------------------------------------------------------------------------------------------------------ the linen
def over_hollows(y: np.ndarray, x: np.ndarray) -> np.ndarray:
    """The line a taut cloth takes over the heights y at x."""
    keep = []
    for i in range(len(x)):
        while len(keep) > 1 and (y[keep[-1]] - y[keep[-2]]) * (x[i] - x[keep[-2]]) <= (y[i] - y[keep[-2]]) * (x[keep[-1]] - x[keep[-2]]):
            keep.pop()
        keep.append(i)
    return np.interp(x, x[keep], y[keep])


def pleat(a: np.ndarray, at: np.ndarray, wide: np.ndarray) -> np.ndarray:
    """Folds at the angles `at`: a sharp back, a soft lee side. One column per fold."""
    d = (a[:, None] - at[None] + np.pi) % (2 * np.pi) - np.pi
    d = d / np.where(d > 0, wide, wide * .55)
    return np.exp(-np.abs(d) ** 1.25)


def drape(p: dict, skin: np.ndarray, J: dict) -> dict:
    """The linen drawn round the body before it settles: a grid NV x NU x 3, the rest of what `sew` returns, and which threads the cords hold."""
    rng = np.random.default_rng(p["seed"])
    ground = skin[:, 1].min() - .004
    top, end = skin[:, 2].min(), skin[:, 2].max()
    zs = np.linspace(top - p["over_head"], end + p["over_feet"], NV)
    t = np.linspace(0, 2 * np.pi, NU, endpoint=False)
    way = np.stack([np.sin(t), np.cos(t)], 1)
    r, mid = np.zeros((NV, NU)), np.zeros((NV, 2))
    inside = (zs > top + .012) & (zs < end - .012)
    for i in np.nonzero(inside)[0]:                            # the skin's outline in each slice, as far as a string round it goes
        s = skin[np.abs(skin[:, 2] - zs[i]) < .012][:, :2]
        mid[i] = (s.min(0) + s.max(0)) / 2
    first, last = np.nonzero(inside)[0][[0, -1]]
    mid[:first], mid[last + 1:] = mid[first], mid[last]
    mid = gaussian_filter1d(mid, 5, axis=0)
    for i in np.nonzero(inside)[0]:
        s = skin[np.abs(skin[:, 2] - zs[i]) < .012][:, :2] - mid[i]
        h = s[ConvexHull(s).vertices]
        out = np.max(h @ way.T, 0)                             # support in each direction, and from it the radius of the hull
        q = np.linspace(-1.2, 1.2, 41)
        r[i] = np.min(out[(np.arange(NU)[:, None] + np.round(q / (2 * np.pi) * NU).astype(int)) % NU] / np.cos(q), 1)
    gather = {0: .014, NV - 1: .014}
    r[0], r[-1] = gather[0], gather[NV - 1]
    for i in range(1, first):
        r[i] = r[first] + (r[0] - r[first]) * (1 - (i / first) ** .55)
    for i in range(last + 1, NV - 1):
        r[i] = r[last] + (r[-1] - r[last]) * (1 - ((NV - 1 - i) / (NV - 1 - last)) ** .55)
    ties = {"chest": J["spine_03"][2] + p["chest_tie"], "knees": J["calf_l"][2] + .035, "ankles": J["foot_l"][2] - .035}
    tie = {n: int(np.argmin(np.abs(zs - z))) for n, z in ties.items()}
    posts = [0, *sorted(tie.values()), NV - 1]
    taut = r.copy()
    span = np.where(np.arange(NV) < tie["chest"], p["taut_head"], p["taut"])[:, None]
    span = gaussian_filter1d(span, 4, axis=0)
    for a, b in zip(posts, posts[1:]):                         # from cord to cord the cloth spans the hollows, not quite taut
        for k in range(NU):
            taut[a:b + 1, k] = over_hollows(r[a:b + 1, k], zs[a:b + 1])
    r = np.maximum(r, r + (taut - r) * span) + .005
    for i in tie.values():                                     # the cords bite in
        r *= 1 - p["bite"] * np.exp(-(((zs - zs[i]) / .028) ** 2))[:, None]
    r = gaussian_filter1d(gaussian_filter1d(r, 1.6, axis=0), 1.6, axis=1, mode="wrap")
    form = np.stack([mid[:, :1] + r * way[:, 0], np.maximum(mid[:, 1:] + r * way[:, 1], ground + .002), np.repeat(zs[:, None], NU, 1)], -1)
    slack = np.zeros(NV)                                       # none at the cords
    for a, b in zip(posts, posts[1:]):
        u = np.linspace(0, 1, b - a + 1)
        slack[a:b + 1] = np.sin(np.pi * u) ** .7
    r += slack[:, None] * p["loose"] * (.55 - .45 * np.cos(t))      # it hangs loose at the sides and below
    for n, i in [("head", 0), *tie.items(), ("feet", NV - 1)]:       # pleats run out from every cord
        count = 13 if n in ("head", "feet") else 19
        at = np.sort((np.arange(count) + rng.uniform(-.38, .38, count)) * 2 * np.pi / count)
        for side in (-1, 1):
            far = rng.uniform(.05, .17, count) * (1.3 if rng.random() < .5 else 1)
            high, wide, lean = rng.uniform(.004, .013, count), rng.uniform(.07, .15, count), rng.uniform(-1.6, 1.6, count)
            d = (zs - zs[i]) * side
            for j in np.nonzero((d >= 0) & (d < .4))[0]:
                grow = np.clip(d[j] / .02, .25, 1) if n not in ("head", "feet") else np.clip(d[j] / .03, .2, 1)
                r[j] += (pleat(t, at + lean * d[j], wide * (1 + d[j] * 5)) * high * grow * np.exp(-(d[j] / far) ** 1.4)).sum(1)
    for _ in range(p["folds"]):                                # and slack folds lie across the body between them
        a, b = sorted((int(rng.integers(6, NV - 6)), int(rng.integers(6, NV - 6))))
        k = int(rng.integers(8, NV - 8))
        at, turn, long, high, wide = rng.uniform(0, 2 * np.pi), rng.uniform(-.16, .16), rng.uniform(.5, 1.5), rng.uniform(.003, .010), rng.uniform(.008, .017)
        d = (t - at + np.pi) % (2 * np.pi) - np.pi
        line = zs[k] + turn * d + .02 * np.cos(d * 1.7) * rng.uniform(-1, 1)
        e = (zs[:, None] - line[None]) / wide
        r += slack[:, None] * high * np.exp(-np.abs(np.where(e > 0, e, e * 1.8)) ** 1.3) * np.exp(-(d / long) ** 4)[None]
    g = np.stack([mid[:, :1] + r * way[:, 0], mid[:, 1:] + r * way[:, 1], np.repeat(zs[:, None], NU, 1)], -1)
    low = ground + .003 - g[..., 1]                             # what would hang under the ground lies out on it
    g[..., 0] += np.where(low > 0, np.sign(way[:, 0]) * np.minimum(low, .03) * .8, 0)
    g[..., 1] = np.where(low > 0, ground + .003 + .002 * np.sin(g[..., 0] * 90 + g[..., 2] * 60), g[..., 1])
    pin = np.zeros((NV, NU), bool)
    for i in posts:
        pin[max(i - 1, 0):i + 1] = True
    return {"grid": g, "rest": g.copy(), "ground": ground, "ties": {n: float(zs[i]) for n, i in tie.items()}, "pin": pin, "form": form}


def sew(p: dict, skin: np.ndarray, J: dict) -> dict:
    """`drape`, and then the cloth solver lets it settle: a little too large for the body, held by the cords, under its own weight. It lies on the
    body's smoothed form, not on the skin: between fingers and in armpits the solver caught the cloth."""
    S = drape(p, skin, J)
    faces = [(i * NU + q, (i + 1) * NU + q, (i + 1) * NU + (q + 1) % NU, i * NU + (q + 1) % NU) for i in range(NV - 1) for q in range(NU)]
    c = S["form"].mean(1, keepdims=True)
    body = mesh_object("form", (c + (S["form"] - c) * .97).reshape(-1, 3), faces + [tuple(range(NU))[::-1], tuple((NV - 1) * NU + q for q in range(NU))])
    ob = mesh_object("linen", S["grid"].reshape(-1, 3), faces)
    ob.vertex_groups.new(name="pin").add([int(i) for i in np.nonzero(S["pin"].ravel())[0]], 1.0, "REPLACE")
    c = ob.modifiers.new("cloth", "CLOTH")
    s = c.settings
    s.quality, s.mass, s.air_damping = 6, .25, 3
    s.tension_stiffness = s.compression_stiffness = 30
    s.shear_stiffness, s.bending_stiffness = 10, p["stiff"]
    s.tension_damping = s.compression_damping = s.shear_damping = 12
    s.bending_damping = .5
    s.shrink_min = -p["too_large"]
    s.vertex_group_mass, s.pin_stiffness = "pin", 1
    g = c.collision_settings
    g.distance_min, g.collision_quality, g.use_self_collision, g.self_distance_min, g.self_friction = .003, 3, True, .003, 4
    c.point_cache.frame_start, c.point_cache.frame_end = 1, FRAMES
    body.modifiers.new("c", "COLLISION")
    body.collision.thickness_outer, body.collision.cloth_friction = .003, 12
    ground = S["ground"]
    floor = mesh_object("floor", [(-1, ground, -2), (1, ground, -2), (1, ground, 2), (-1, ground, 2)], [(0, 1, 2, 3)])
    floor.modifiers.new("c", "COLLISION")
    floor.collision.thickness_outer, floor.collision.use_culling = .002, False
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, FRAMES
    for fr in range(1, FRAMES + 1):
        scene.frame_set(fr)
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    return S | {"grid": from_blender([q.co for q in me.vertices]).reshape(NV, NU, 3)}


# ---------------------------------------------------------------------------------------------------- the finished thing
def grid_normals(g: np.ndarray) -> np.ndarray:
    n = np.cross(np.roll(g, -1, 1) - np.roll(g, 1, 1), np.gradient(g, axis=0))
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
    out = g - g.mean(1, keepdims=True)
    return n if (n * out).sum() > 0 else -n


def sagged(v: np.ndarray, p: dict) -> np.ndarray:
    """Carried by the shoulders and the feet: the hips hang lowest, and every slice of the body turns with the line it hangs on."""
    a, b, deep = p["held_at"][0], p["held_at"][1], p["sag"]
    z = np.linspace(-1.2, 1.2, 961)
    u = np.clip((z - a) / (b - a), 0, 1)
    low = -deep * np.sin(np.pi * u ** .92) ** 1.15
    slope = np.gradient(low, z)
    slope = np.where(z < a, np.interp(a + .06, z, slope) * .55, np.where(z > b, np.interp(b - .06, z, slope) * .75, slope))
    slope = gaussian_filter1d(slope, 26)
    low = np.cumsum(slope) * (z[1] - z[0])
    low -= np.interp(a, z, low) + (np.interp(b, z, low) - np.interp(a, z, low)) * (z - a) / (b - a)
    s, h = np.interp(v[:, 2], z, np.gradient(low, z)), np.interp(v[:, 2], z, low)
    ang = np.arctan(s)
    out = v.copy()
    out[:, 1] = h + v[:, 1] * np.cos(ang)
    out[:, 2] = v[:, 2] - v[:, 1] * np.sin(ang)
    return out


def finish(rec: dict, S: dict) -> dict:
    p = rec["params"]
    g = S["grid"].copy()
    rng = np.random.default_rng(p["seed"])
    lift = -S["ground"] - p["rests"]                           # the origin is `rests` over the ground
    g[..., 1] += lift
    n = grid_normals(g)
    faces = [(i * NU + q, (i + 1) * NU + q, (i + 1) * NU + (q + 1) % NU, i * NU + (q + 1) % NU) for i in range(NV - 1) for q in range(NU)]
    open_ = shade(g.reshape(-1, 3), n.reshape(-1, 3), faces)
    soiled = np.clip((-g[..., 1].ravel() - p["rests"] + .10) / .10, 0, 1)              # what lay on the ground
    blot = sum(np.sin(g.reshape(-1, 3) @ rng.normal(0, w, 3) + rng.uniform(0, 6)) for w in (3, 5, 8, 13)) / 4
    tone = (.42 + .62 * open_ ** 1.3) * (1 - .22 * soiled) * (1 + .07 * blot)
    tile = p["weave"]
    girth = np.linalg.norm(np.roll(S["rest"], -1, 1) - S["rest"], axis=-1).sum(1).max()
    along = np.linspace(0, np.linalg.norm(S["rest"][-1, 0] - S["rest"][0, 0]), NV)
    uv = lambda i, q: (q / NU * girth / tile, along[i] / tile)
    parts = Parts()
    parts.add(g.reshape(-1, 3), tone * .5, faces, [[uv(i, q), uv(i + 1, q), uv(i + 1, q + 1), uv(i, q + 1)] for i in range(NV - 1) for q in range(NU)], LINEN)
    linen = parts.to_object("linen_" + rec["id"])
    more = Parts()
    zs = S["rest"][:, 0, 2]
    for name, z in S["ties"].items():
        i = int(np.argmin(np.abs(zs - z)))
        for turn in range(p["turns"][name]):
            ring = (g[i] * (1 - turn * .5) + g[min(i + 1, NV - 1)] * turn * .5) + n[i] * .003
            ring[:, 2] += (turn - (p["turns"][name] - 1) / 2) * .011 + .004 * np.sin(np.linspace(0, 2 * np.pi, NU, endpoint=False) + turn * 2)
            more.tube(ring[::6], .0055, 4, .5 * rng.uniform(.85, 1.05), CORD, True)
        knot = g[i, 3] + n[i, 3] * .008                         # the knot beside the seam and its two ends
        turn = np.linspace(0, 4 * np.pi, 14)
        more.tube(knot + np.stack([.010 * np.cos(turn), .004 + .004 * np.sin(turn * .5), .010 * np.sin(turn)], 1), .0055, 5, .46, CORD, False)
        for s in (-1, 1):
            w = np.linspace(0, 1, 6)[:, None]
            tail = knot + w * np.array([.045 + .02 * rng.random(), -.004, s * (.03 + .03 * rng.random())]) + w * w * np.array([.01, -.018, 0])
            j = np.clip((np.arctan2(tail[:, 0] - g[i, :, 0].mean(), tail[:, 1] - g[i, :, 1].mean()) / (2 * np.pi) * NU).round().astype(int), 0, NU - 1)
            tail[:, 1] = np.maximum(tail[:, 1], g[i, j, 1] + .006)
            more.tube(tail, .0042, 4, .48, CORD, False)
    for i, s in ((0, -1), (NV - 1, 1)):                        # the gathered ends, bound off
        c = g[i].mean(0)
        a = np.linspace(0, 2 * np.pi, 13)[:-1]
        for turn in range(2):
            more.tube(c + np.stack([.021 * np.cos(a), .021 * np.sin(a), np.full(12, -s * (.004 + .010 * turn))], 1), .005, 5, .45, CORD, True)
        fan = 9
        tip = [c + np.array([.034 * np.cos(q) * rng.uniform(.6, 1.2), .026 * np.sin(q) * rng.uniform(.6, 1.2), s * rng.uniform(.028, .052)]) for q in np.linspace(0, 2 * np.pi, fan, endpoint=False)]
        base = [c + np.array([.014 * np.cos(q), .014 * np.sin(q), 0]) for q in np.linspace(0, 2 * np.pi, fan, endpoint=False)]
        q = [(k, (k + 1) % fan, fan + (k + 1) % fan, fan + k)[::(1 if s < 0 else -1)] for k in range(fan)] + [tuple(range(fan, 2 * fan))[::(1 if s < 0 else -1)]]
        more.add(base + tip, .36, q, [[(x * .3, 0) for x in range(len(f))] for f in q], LINEN)
    seam = g[3:-3, 0] + n[3:-3, 0] * .0015                     # the seam down the front, sewn with big stitches
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(seam, axis=0), axis=1))]
    for d in np.arange(.02, far[-1] - .02, p["stitch"]):
        at = np.array([np.interp(d, far, seam[:, k]) for k in range(3)])
        i = 3 + int(np.interp(d, far, np.arange(len(seam))))
        across = unit(g[i, 1] - g[i, -1])
        way = unit(g[min(i + 2, NV - 1), 0] - g[i - 2, 0])
        skew = rng.uniform(.3, .9)
        a, b = at - across * .011 - way * .006 * skew, at + across * .011 + way * .006 * skew
        up = n[i, 0]
        more.tube(np.array([a - up * .003, a + up * .0035, b + up * .0035, b - up * .003]), .0022, 3, .34, CORD, False)
    report = {"parts": {}}
    trims = more.to_object("trims_" + rec["id"])
    for suffix, share, budget in (("", p["keep"], rec["budget_triangles"]), ("_light", p["keep_light"], rec["budget_light"])):
        a = linen.copy()
        a.data = linen.data.copy()
        bpy.context.scene.collection.objects.link(a)
        dec = a.modifiers.new("d", "DECIMATE")
        dec.ratio = share
        me = bpy.data.meshes.new_from_object(a.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(a)
        ob = bpy.data.objects.new(rec["id"] + suffix, me)
        bpy.context.scene.collection.objects.link(ob)
        soft_normals(me, g, n)
        if suffix == "":
            t = trims.copy()
            t.data = trims.data.copy()
            bpy.context.scene.collection.objects.link(t)
            bpy.context.view_layer.objects.active = ob
            for q in bpy.context.selected_objects:
                q.select_set(False)
            ob.select_set(True)
            t.select_set(True)
            bpy.ops.object.join()
        else:                                                  # from afar the cords are three dark bands
            bands = Parts()
            for name, z in S["ties"].items():
                i = int(np.argmin(np.abs(zs - z)))
                bands.tube((g[i] + n[i] * .001)[::14], .011, 3, .42, CORD, True)
            b = bands.to_object("bands")
            bpy.context.view_layer.objects.active = ob
            for q in bpy.context.selected_objects:
                q.select_set(False)
            ob.select_set(True)
            b.select_set(True)
            bpy.ops.object.join()
        ob.shape_key_add(name="Basis")
        k = ob.shape_key_add(name="sag", from_mix=False)
        v = from_blender([q.co for q in ob.data.vertices])
        k.data.foreach_set("co", to_blender(sagged(v, p)).ravel().astype(np.float32))
        k.value = 0.0
        path = OUT / (rec["id"] + suffix + ".glb")
        export(path, [ob])
        tris = sum(len(q.vertices) - 2 for q in ob.data.polygons)
        lo, hi = v.min(0), v.max(0)
        report["parts"][path.stem] = {"triangles": tris, "vertices": len(v), "bytes": path.stat().st_size, "low": np.round(lo, 4).tolist(), "high": np.round(hi, 4).tolist()}
        fc.log("%s: %d triangles, %d bytes" % (path.stem, tris, path.stat().st_size))
        if tris > budget:
            raise RuntimeError("%s has %d triangles, budget %d" % (path.stem, tris, budget))
        bpy.data.objects.remove(ob)
    report["ties"] = {k: round(v, 4) for k, v in S["ties"].items()}
    return report


def soft_normals(me, g: np.ndarray, n: np.ndarray) -> None:
    """The reduced mesh is lit as the whole cloth was: each corner has the normal of the cloth's nearest thread."""
    from scipy.spatial import cKDTree
    m = gaussian_filter1d(gaussian_filter1d(n, 1.0, axis=0), 1.0, axis=1, mode="wrap")
    m /= np.linalg.norm(m, axis=-1, keepdims=True)
    v = from_blender([q.co for q in me.vertices])
    _, i = cKDTree(g.reshape(-1, 3)).query(v)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.normals_split_custom_set_from_vertices(to_blender(m.reshape(-1, 3)[i]).tolist())


def main() -> None:
    args = fc.recipe_args()
    work = next((Path(a.split("=", 1)[1]) for a in args if a.startswith("--work=")), None)
    args = [a for a in args if not a.startswith("--")]
    path = Path(args[0]) if Path(args[0]).is_absolute() else fc.ROOT / args[0]
    doc = fc.load_json(path)
    out = OUT / "wrapped_dead.json"
    report = json.loads(out.read_text(encoding="utf-8")) if out.exists() else {"id": "wrapped_dead", "kind": "made", "units": "metres, Y up, the head at -Z (Godot)", "bodies": {}}
    for rec in doc["items"]:
        if args[1:] and rec["id"] not in args[1:]:
            continue
        rec["params"] = {**doc["common"], **rec["params"]}
        bpy.ops.wm.read_factory_settings(use_empty=True)
        kept = work / (rec["id"] + ".npz") if work else None
        if kept and kept.exists():
            d = np.load(kept, allow_pickle=False)
            S = {"grid": d["grid"], "rest": d["rest"], "ground": float(d["ground"]), "ties": json.loads(str(d["ties"]))}
        else:
            S = sew(rec["params"], *solid(rec["params"]))
            if kept:
                np.savez(kept, grid=S["grid"], rest=S["rest"], ground=S["ground"], ties=json.dumps(S["ties"]))
            bpy.ops.wm.read_factory_settings(use_empty=True)
        report["bodies"][rec["id"]] = finish(rec, S) | {"params": rec["params"]}
    report["triangles"] = max(b["parts"][k]["triangles"] for i, b in report["bodies"].items() for k in b["parts"])
    report["budget_triangles"] = max(r["budget_triangles"] for r in doc["items"])
    fc.write_report(out, report)


if __name__ == "__main__":
    main()
