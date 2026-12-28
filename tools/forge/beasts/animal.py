"""From a field to an animal of the game: light mesh, texture layout, painted coat, locks, weights, and the .glb over the rig and clips of an
animal that is there already (its nodes, skin and animations stay as they are; only the mesh is new).

  python3 tools/forge/beasts/animal.py wolf [mesh] [paint] [glb]        without a step: all of them

Work files lie in /tmp/beasts/<name>. Blender axes in here, metres; the .glb is Y up, forward -Z.
"""
from __future__ import annotations

import importlib
import json
import os
import struct
import sys
import time
from pathlib import Path

import numpy as np
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree

import coat
from coat import sm, unit

sys.path.append(str(Path(__file__).resolve().parents[1] / "people"))
from packed import loose  # noqa: E402

ROOT = Path(__file__).resolve().parents[3]
WORK = Path(os.environ.get("BEASTS_WORK", "/tmp/beasts"))
to_glb = lambda p: np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1)
from_glb = lambda p: np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)


# ---- mesh
def lighten(kind, F) -> dict:
    """The body's light mesh with a texture layout: corners, places, normals, tangents."""
    import bpy
    v, f = F.surface()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("body")
    me.vertices.add(len(v)), me.loops.add(f.size), me.polygons.add(len(f))
    me.vertices.foreach_set("co", v.astype(np.float32).ravel())
    me.loops.foreach_set("vertex_index", f.astype(np.int32).ravel())
    me.polygons.foreach_set("loop_start", np.arange(0, f.size, 3, dtype=np.int32))
    me.update(calc_edges=True)
    o = bpy.data.objects.new("body", me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    fine = kind.fine(v)                                                      # 1 where the small forms are
    g = o.vertex_groups.new(name="less")
    for w in np.unique(np.round(fine, 1)):
        g.add(np.nonzero(np.round(fine, 1) == w)[0].tolist(), float(1 - .92 * w), "REPLACE")
    m = o.modifiers.new("d", "DECIMATE")
    m.ratio, m.vertex_group, m.vertex_group_factor, m.use_collapse_triangulate = kind.TRIANGLES / len(f), "less", 1.0, True
    bpy.ops.object.modifier_apply(modifier="d")
    me = o.data
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=np.radians(62), island_margin=0.001, area_weight=0.3)
    bpy.ops.object.mode_set(mode="OBJECT")
    P = np.array([q.co[:] for q in me.vertices])
    T = np.array([q.vertices[:] for q in me.polygons])
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    uv = _scaled(uv, T, P, kind)
    me.uv_layers[0].data.foreach_set("uv", uv.ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.0035, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    me.uv_layers[0].data.foreach_get("uv", q := np.empty(len(me.loops) * 2, np.float32))
    uv = q.reshape(-1, 3, 2)
    uv = (uv - uv.min((0, 1))) / (uv.max((0, 1)) - uv.min((0, 1))).max() * [1, coat.STRIP - .004]
    me.uv_layers[0].data.foreach_set("uv", uv.astype(np.float32).ravel())
    N = F.slope(P, F.step * 1.5)
    me.normals_split_custom_set_from_vertices([tuple(x) for x in N])
    me.calc_tangents()
    tan = np.array([(*x.tangent, x.bitangent_sign) for x in me.loops], np.float32).reshape(-1, 3, 4)
    return {"P": P, "T": T, "N": N, "uv": uv, "tan": tan}


def _scaled(uv, T, P, kind):
    """Islands of the small forms get more of the texture."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    key = np.unique(np.c_[T.ravel(), (uv.reshape(-1, 2) * 1e5).round()], axis=0, return_inverse=True)[1].reshape(-1, 3)
    n = key.max() + 1
    a = np.concatenate([key[:, 0], key[:, 1]])
    b = np.concatenate([key[:, 1], key[:, 2]])
    isle = connected_components(coo_matrix((np.ones(len(a)), (a, b)), (n, n)), False)[1][key[:, 0]]
    want = kind.dense(P[T].mean(1))
    out = uv.copy()
    area = np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1)
    for i in range(isle.max() + 1):
        s = isle == i
        out[s] = uv[s] * np.average(want[s], weights=area[s] + 1e-12)
    print("islands", isle.max() + 1)
    return out


# ---- texture
def raster(uv, val, S: int):
    """Values per corner drawn over the texture: rows, columns, values."""
    q = uv * S - .5
    lo, hi = np.ceil(q.min(1)).astype(int).clip(0), np.floor(q.max(1)).astype(int).clip(max=S - 1)
    size = (hi - lo + 1).clip(0)
    c = size.prod(1)
    Y, X, V = [], [], []
    for part in np.array_split(np.arange(len(uv)), max(1, int(c.sum() / 2e6))):
        k = c[part]
        t = np.repeat(part, k)
        i = np.arange(len(t)) - np.repeat(np.cumsum(k) - k, k)
        w = np.maximum(size[t, 0], 1)
        x, y = lo[t, 0] + i % w, lo[t, 1] + i // w
        a, b, d = q[t, 0], q[t, 1], q[t, 2]
        A = (b[:, 0] - a[:, 0]) * (d[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (d[:, 0] - a[:, 0])
        A = np.where(abs(A) < 1e-9, 1e-9, A)
        r = ((x - a[:, 0]) * (d[:, 1] - a[:, 1]) - (y - a[:, 1]) * (d[:, 0] - a[:, 0])) / A
        s = ((b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (b[:, 1] - a[:, 1]) * (x - a[:, 0])) / A
        ok = (r > -1e-3) & (s > -1e-3) & (r + s < 1.001)
        t, r, s = t[ok], r[ok, None], s[ok, None]
        Y.append(y[ok]), X.append(x[ok]), V.append((val[t, 0] * (1 - r - s) + val[t, 1] * r + val[t, 2] * s).astype(np.float32))
    return np.concatenate(Y), np.concatenate(X), np.concatenate(V)


def paint(kind, F, M: dict, parts: list) -> dict:
    """The maps: albedo with alpha, normal, roughness, ao, mask."""
    S = kind.SIZE
    A, AL = np.zeros((S, S, 3), np.uint8), np.full((S, S), 255, np.uint8)
    N, R, O = np.zeros((S, S, 3), np.uint8), np.full((S, S), 220, np.uint8), np.full((S, S), 255, np.uint8)
    K = np.zeros((S, S, 4), np.uint8)
    N[:], A[:] = (128, 128, 255), (60, 60, 60)
    done = np.zeros((S, S), bool)
    for m in [M, *parts]:
        T = m["T"]
        y, x, v = raster(m["uv"], np.concatenate([m["P"][T], m["N"][T], m["tan"]], 2), S)
        for c in np.array_split(np.arange(len(y)), max(1, len(y) // 300000)):      # in portions, for the memory
            yy, xx, w = y[c], x[c], v[c]
            p, n, t = w[:, :3].astype(np.float64), unit(w[:, 3:6]), unit(w[:, 6:9])
            b = np.cross(n, t) * np.sign(w[:, 9:])
            if "name" in m:
                col, rough, ao, kls, out = kind.part(m["name"], p, n, m, yy, xx)
            else:
                q = F.onto(p, 2)
                col, rough, ao, kls, out = kind.skin(F, q, F.slope(q))
            A[yy, xx], R[yy, xx], O[yy, xx], K[yy, xx] = (col * 255).clip(0, 255), (rough * 255).clip(0, 255), (ao * 255).clip(0, 255), (np.asarray(kls) * 255).clip(0, 255)
            f = np.stack([(out * t).sum(1), (out * b).sum(1), (out * n).sum(1).clip(.15)], 1)
            N[yy, xx] = (unit(f) * .5 + .5) * 255
        done[y, x] = True
    far, (iy, ix) = distance_transform_edt(~done, return_indices=True)
    y, x = np.nonzero((far > 0) & (far < 9 * S / 2048))
    for a in (A, N, R, O, K):
        a[y, x] = a[iy[y, x], ix[y, x]]
    K[int(coat.STRIP * S):] = (89, 0, 0, 128)
    coat.paint_cards(A, AL, N, O, R, kind.CARDS)
    return {"A": A, "AL": AL, "N": N, "R": R, "O": O, "K": K}


def save_maps(kind, d: dict, out: Path) -> None:
    from PIL import Image
    S = kind.SIZE
    f = lambda a: a[::-1]
    half = lambda a: a.reshape(S // 2, 2, S // 2, 2, *a.shape[2:]).mean((1, 3)).astype(np.uint8)
    os.makedirs(out.parent, exist_ok=True)
    Image.fromarray(f(np.dstack([d["A"], d["AL"]]))).save(f"{out}_albedo.webp", quality=95, method=2, exact=True, alpha_quality=100)
    Image.fromarray(f(d["N"])).save(f"{out}_normal.webp", quality=95, method=2)
    for n, k in (("rough", "R"), ("ao", "O"), ("mask", "K")):
        Image.fromarray(f(half(d[k]))).save(f"{out}_{n}.png")


# ---- the old animal
class Rigged:
    """A .glb whose nodes, skin and clips are kept."""

    def __init__(self, path: Path) -> None:
        raw = loose(path.read_bytes())
        n = struct.unpack("<I", raw[12:16])[0]
        self.j, self.bin = json.loads(raw[20:20 + n]), raw[28 + n:]
        self.joints = [self.j["nodes"][i]["name"] for i in self.j["skins"][0]["joints"]]
        P, J, W, T, k = [], [], [], [], 0
        for q in self.j["meshes"][0]["primitives"]:
            a = q["attributes"]
            p = self.read(a["POSITION"])
            P.append(p), J.append(self.read(a["JOINTS_0"])), W.append(self.read(a["WEIGHTS_0"])), T.append(self.read(q["indices"]).reshape(-1, 3) + k)
            k += len(p)
        self.P, self.T = from_glb(np.concatenate(P).astype(float)), np.concatenate(T)
        J, W = np.concatenate(J).astype(int), np.concatenate(W).astype(float)
        self.W = np.zeros((len(J), len(self.joints)))
        for c in range(4):
            np.add.at(self.W, (np.arange(len(J)), J[:, c]), W[:, c])
        self.W /= self.W.sum(1, keepdims=True)

    def read(self, i: int) -> np.ndarray:
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        t = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
        c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        at, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0)
        if step and step != np.dtype(t).itemsize * c:
            r = np.frombuffer(self.bin, np.uint8, a["count"] * step - (step - np.dtype(t).itemsize * c), at)
            r = np.lib.stride_tricks.as_strided(r, (a["count"], np.dtype(t).itemsize * c), (step, 1))
            return np.frombuffer(r.tobytes(), t).reshape(-1, c)
        x = np.frombuffer(self.bin, t, a["count"] * c, at)
        return x.reshape(-1, c) if c > 1 else x

    def weights(self, p) -> np.ndarray:
        """Weights of the nearest places of the old body."""
        rng = np.random.default_rng(1)
        t = self.P[self.T]
        area = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1)
        i = rng.choice(len(t), 120000, p=area / area.sum())
        r = np.sort(rng.random((len(i), 2)), 1)
        b = np.stack([r[:, 0], r[:, 1] - r[:, 0], 1 - r[:, 1]], 1)
        at, w = (t[i] * b[..., None]).sum(1), (self.W[self.T[i]] * b[..., None]).sum(1)
        far, k = cKDTree(at).query(p, 24)
        g = 1 / (far + .004) ** 2
        return (w[k] * g[..., None]).sum(1) / g.sum(1)[:, None]

    def clip(self, name: str, t: float) -> np.ndarray:
        """Joint matrices (Blender axes) of a clip at a time, times the inverse rest."""
        nodes = [dict(x) for x in self.j["nodes"]]
        a = next(x for x in self.j["animations"] if x["name"] == name)
        for c in a["channels"]:
            path = c["target"]["path"]
            if path == "weights":
                continue
            s = a["samplers"][c["sampler"]]
            T, V = self.read(s["input"]), self.read(s["output"])
            if s.get("interpolation") == "CUBICSPLINE":
                V = V.reshape(len(T), 3, -1)[:, 1]
            k = int(np.clip(np.searchsorted(T, t) - 1, 0, max(len(T) - 2, 0)))
            f = 0 if len(T) < 2 or s.get("interpolation") == "STEP" else float(np.clip((t - T[k]) / (T[k + 1] - T[k]), 0, 1))
            x, y = V[k].astype(float), V[min(k + 1, len(T) - 1)].astype(float)
            if path == "rotation" and x @ y < 0:
                y = -y
            q = x + (y - x) * f
            nodes[c["target"]["node"]][path] = list(q / np.linalg.norm(q) if path == "rotation" else q)
        G = {}

        def go(i, M):
            x = nodes[i]
            L = np.eye(4)
            if "matrix" in x:
                L = np.array(x["matrix"], float).reshape(4, 4).T
            else:
                a_, b_, c_, w_ = x.get("rotation", [0, 0, 0, 1])
                L[:3, :3] = np.array([[1 - 2 * (b_ * b_ + c_ * c_), 2 * (a_ * b_ - c_ * w_), 2 * (a_ * c_ + b_ * w_)], [2 * (a_ * b_ + c_ * w_), 1 - 2 * (a_ * a_ + c_ * c_), 2 * (b_ * c_ - a_ * w_)],
                                      [2 * (a_ * c_ - b_ * w_), 2 * (b_ * c_ + a_ * w_), 1 - 2 * (a_ * a_ + b_ * b_)]]) * np.array(x.get("scale", [1, 1, 1]))
                L[:3, 3] = x.get("translation", [0, 0, 0])
            G[i] = M @ L
            for k in x.get("children", []):
                go(k, G[i])
        for i in self.j["scenes"][0]["nodes"]:
            go(i, np.eye(4))
        I = self.read(self.j["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        X = np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0], [0, 0, 0, 1]], float)          # Blender to glTF
        return np.stack([X.T @ G[n] @ I[k] @ X for k, n in enumerate(self.j["skins"][0]["joints"])])


def write(old: Rigged, path: Path, name: str, prims: list, shapes: list, tracks: dict) -> None:
    """The old file with a new mesh. `prims`: dicts with P, N, tan, uv, uv2, W, T, material, D {shape: (dP, dN)}; `tracks`: clip -> [times, values per shape]."""
    j = json.loads(json.dumps(old.j))
    keep = {j["skins"][0]["inverseBindMatrices"]} | {s[k] for a in j["animations"] for s in a["samplers"] for k in ("input", "output")}
    blob, views, acc, at = bytearray(), [], [], {}

    def add(data: np.ndarray, kind: str, bounds=False, target=None, count=None, comp=None, more=None) -> int:
        blob.extend(b"\0" * (-len(blob) % 4))
        v = {"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes}
        if target:
            v["target"] = target
        views.append(v)
        a = {"bufferView": len(views) - 1, "componentType": comp or {"f": 5126, "I": 5125, "H": 5123, "B": 5121}[data.dtype.char], "count": count or len(data), "type": kind}
        if bounds:
            a["min"], a["max"] = [float(x) for x in np.atleast_1d(data.min(0))], [float(x) for x in np.atleast_1d(data.max(0))]
        a.update(more or {})
        blob.extend(data.tobytes())
        acc.append(a)
        return len(acc) - 1

    for i in sorted(keep):
        a = old.j["accessors"][i]
        d = np.ascontiguousarray(old.read(i))
        at[i] = add(d, a["type"], count=a["count"], comp=a["componentType"], more={k: a[k] for k in ("min", "max", "normalized") if k in a})
    j["skins"][0]["inverseBindMatrices"] = at[j["skins"][0]["inverseBindMatrices"]]
    for a in j["animations"]:
        for s in a["samplers"]:
            s["input"], s["output"] = at[s["input"]], at[s["output"]]
    f4 = lambda x: np.ascontiguousarray(x, np.float32)
    out = []
    mats = []
    for p in prims:
        order = np.argsort(-p["W"], 1)[:, :4]
        w = np.take_along_axis(p["W"], order, 1)
        w[w < .004] = 0
        w = f4(w / w.sum(1, keepdims=True))
        order = np.where(w > 0, order, 0)
        g = {"attributes": {"POSITION": add(f4(to_glb(p["P"])), "VEC3", True, 34962), "NORMAL": add(f4(to_glb(p["N"])), "VEC3", False, 34962),
                            "TANGENT": add(f4(np.c_[to_glb(p["tan"][:, :3]), p["tan"][:, 3]]), "VEC4", False, 34962),
                            "TEXCOORD_0": add(f4(np.c_[p["uv"][:, 0], 1 - p["uv"][:, 1]]), "VEC2", False, 34962), "TEXCOORD_1": add(f4(np.c_[p["uv2"][:, 0], 1 - p["uv2"][:, 1]]), "VEC2", False, 34962),
                            "JOINTS_0": add(order.astype(np.uint8), "VEC4", False, 34962), "WEIGHTS_0": add(w, "VEC4", False, 34962)},
             "indices": add(p["T"].astype(np.uint16 if len(p["P"]) < 65535 else np.uint32).ravel(), "SCALAR", False, 34963)}
        if p["material"] not in mats:
            mats.append(p["material"])
        g["material"] = mats.index(p["material"])
        if shapes:
            g["targets"] = [{"POSITION": add(f4(to_glb(p["D"][s][0])), "VEC3", True, 34962), "NORMAL": add(f4(to_glb(p["D"][s][1])), "VEC3", False, 34962)} for s in shapes]
        out.append(g)
    j["materials"] = [{"name": m, "pbrMetallicRoughness": {"metallicFactor": 0.0}, "doubleSided": False} for m in mats]
    j["meshes"] = [{"name": name, "primitives": out}]
    if shapes:
        j["meshes"][0]["weights"] = [0.0] * len(shapes)
        j["meshes"][0]["extras"] = {"targetNames": shapes}
        node = next(i for i, x in enumerate(j["nodes"]) if "mesh" in x)
        for a in j["animations"]:
            t, v = tracks[a["name"]]
            a["samplers"].append({"input": add(f4(t), "SCALAR", True), "output": add(f4(v).ravel(), "SCALAR"), "interpolation": "LINEAR"})
            a["channels"].append({"sampler": len(a["samplers"]) - 1, "target": {"node": node, "path": "weights"}})
    j["accessors"], j["bufferViews"] = acc, views
    blob.extend(b"\0" * (-len(blob) % 4))
    j["buffers"] = [{"byteLength": len(blob)}]
    head = json.dumps(j, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


def split(m: dict) -> dict:
    """One vertex per place, layout and tangent."""
    T = m["T"].ravel()
    uv, tan = m["uv"].reshape(-1, 2), m["tan"].reshape(-1, 4)
    key = np.c_[T, (uv * 1e5).round(), (tan * 20).round()]
    _, i, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    v = T[i]
    return {"at": v, "P": m["P"][v], "N": m["N"][v], "uv": uv[i], "tan": tan[i], "T": back.reshape(-1, 3)}


def main() -> None:
    kind = importlib.import_module(sys.argv[1])
    steps = sys.argv[2:] or ["mesh", "paint", "glb"]
    d = WORK / sys.argv[1]
    d.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    say = lambda *a: print(*a, round(time.time() - t0, 1), "s", flush=True)
    F = kind.body(kind.STEP)
    say("field", F.n)
    if "mesh" in steps:
        M = lighten(kind, F)
        np.savez(d / "mesh.npz", **M)
        say("mesh", len(M["P"]), "points", len(M["T"]), "triangles")
    M = dict(np.load(d / "mesh.npz"))
    parts = kind.parts(F)
    if "paint" in steps:
        maps = paint(kind, F, M, parts)
        np.savez(d / "maps.npz", **maps)
        save_maps(kind, maps, kind.OUT)
        say("painted")
    if "glb" in steps:
        kind.build(F, M, parts, Rigged(ROOT / kind.RIG), write)
        say("glb")


if __name__ == "__main__":
    main()
