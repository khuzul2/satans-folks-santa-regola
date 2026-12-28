"""A small writer of binary glTF for the hoofed animals: one skeleton, several skinned meshes, all clips. Written out by hand because the
arrays are at hand already, the bytes stay the same from run to run, and the layout matches the other creatures: Armature > (bones, meshes).
The forge works Z up and facing +Y; the file is Y up and facing -Z.
"""
from __future__ import annotations

import json
import struct
from pathlib import Path

import numpy as np

C = np.array(((1.0, 0, 0), (0, 0, 1.0), (0, -1.0, 0)))                            # forge -> file


def quat(R):
    """Rotation matrices [n, 3, 3] -> quaternions x, y, z, w."""
    R = np.asarray(R, float).reshape(-1, 3, 3)
    q = np.empty((len(R), 4))
    t = np.stack((1 + R[:, 0, 0] - R[:, 1, 1] - R[:, 2, 2], 1 - R[:, 0, 0] + R[:, 1, 1] - R[:, 2, 2],
                  1 - R[:, 0, 0] - R[:, 1, 1] + R[:, 2, 2], 1 + R[:, 0, 0] + R[:, 1, 1] + R[:, 2, 2]), 1)
    k = t.argmax(1)
    a, b, c = R[:, 2, 1] - R[:, 1, 2], R[:, 0, 2] - R[:, 2, 0], R[:, 1, 0] - R[:, 0, 1]
    d, e, f = R[:, 0, 1] + R[:, 1, 0], R[:, 0, 2] + R[:, 2, 0], R[:, 1, 2] + R[:, 2, 1]
    for i, v in enumerate(((t[:, 0], d, e, a), (d, t[:, 1], f, b), (e, f, t[:, 2], c), (a, b, c, t[:, 3]))):
        m = k == i
        q[m] = np.stack(v, 1)[m]
    return q / np.linalg.norm(q, axis=1, keepdims=True)


class Writer:
    def __init__(self) -> None:
        self.bin = bytearray()
        self.views: list[dict] = []
        self.acc: list[dict] = []

    def add(self, a: np.ndarray, kind: str, target: int | None = None, bounds: bool = False, norm: bool = False) -> int:
        a = np.ascontiguousarray(a)
        while len(self.bin) % 4:
            self.bin.append(0)
        raw = a.tobytes()
        v = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(raw)}
        if target:
            v["target"] = target
        self.bin += raw
        self.views.append(v)
        ct = {"float32": 5126, "uint16": 5123, "uint32": 5125, "uint8": 5121}[a.dtype.name]
        d = {"bufferView": len(self.views) - 1, "componentType": ct, "count": len(a), "type": kind}
        if norm:
            d["normalized"] = True
        if bounds:
            b = a.reshape(len(a), -1)
            d["min"], d["max"] = [float(x) for x in b.min(0)], [float(x) for x in b.max(0)]
        self.acc.append(d)
        return len(self.acc) - 1


def write(path: Path, bones: dict, rest: dict, meshes: list[dict], materials: list[str], clips: dict, fps: int = 30) -> dict:
    """bones: name -> (head, tail, parent); rest: name -> 3x3 rest axes (forge); meshes: {"name", "surfaces": [{"v", "n", "uv", "uv2", "col",
    "w", "f", "material"}]}; clips: name -> [(R, X)] a frame, with R the turn from rest and X the place of every bone's head."""
    w = Writer()
    names = list(bones)
    nodes: list[dict] = [{"name": "Armature", "children": []}]
    at = {n: i + 1 for i, n in enumerate(names)}
    G = {n: C @ np.asarray(rest[n]) for n in names}                                # rest axes in the file
    H = {n: C @ np.asarray(bones[n][0], float) for n in names}
    local = {}
    for n in names:
        p = bones[n][2]
        R = G[n] if p is None else G[p].T @ G[n]
        t = H[n] if p is None else G[p].T @ (H[n] - H[p])
        local[n] = (quat(R)[0], t)
        nodes.append({"name": n, "rotation": [float(x) for x in np.float32(local[n][0])], "translation": [float(x) for x in np.float32(t)]})
        nodes[at[p] if p else 0].setdefault("children", []).append(at[n])
    ibm = np.zeros((len(names), 4, 4), np.float32)
    for i, n in enumerate(names):
        ibm[i, :3, :3] = G[n]                                                      # the transpose of its transpose: column major
        ibm[i, 3, :3] = -G[n].T @ H[n]
        ibm[i, 3, 3] = 1
    skin = {"name": "Armature", "joints": [at[n] for n in names], "skeleton": 0, "inverseBindMatrices": w.add(ibm, "MAT4")}
    out_m = []
    for m in meshes:
        prims = []
        for s in m["surfaces"]:
            order = np.argsort(-s["w"], 1, kind="stable")[:, :4]
            ww = np.take_along_axis(s["w"], order, 1)
            q = np.floor(ww / ww.sum(1, keepdims=True) * 65535 + .5).astype(int)
            q[:, 0] += 65535 - q.sum(1)
            order = np.where(q > 0, order, 0)
            at_ = {"POSITION": w.add((s["v"] @ C.T).astype(np.float32), "VEC3", 34962, True),
                   "NORMAL": w.add((s["n"] @ C.T).astype(np.float32), "VEC3", 34962),
                   "TEXCOORD_0": w.add(np.stack((s["uv"][:, 0], 1 - s["uv"][:, 1]), 1).astype(np.float32), "VEC2", 34962),
                   "TEXCOORD_1": w.add(s["uv2"].astype(np.float32), "VEC2", 34962)}
            if s.get("tan") is not None:
                at_["TANGENT"] = w.add(np.concatenate((s["tan"][:, :3] @ C.T, s["tan"][:, 3:]), 1).astype(np.float32), "VEC4", 34962)
            if s.get("col") is not None:
                c = np.clip(s["col"] * 255 + .5, 0, 255).astype(np.uint8)
                at_["COLOR_0"] = w.add(np.concatenate((c, np.full((len(c), 1), 255, np.uint8)), 1), "VEC4", 34962, norm=True)
            at_["JOINTS_0"] = w.add(order.astype(np.uint8), "VEC4", 34962)
            at_["WEIGHTS_0"] = w.add(q.astype(np.uint16), "VEC4", 34962, norm=True)
            f = s["f"].astype(np.uint32 if len(s["v"]) > 65535 else np.uint16).ravel()
            prims.append({"attributes": at_, "indices": w.add(f, "SCALAR", 34963), "material": materials.index(s["material"])})
        out_m.append({"name": m["name"], "primitives": prims})
        nodes.append({"name": m["name"], "mesh": len(out_m) - 1, "skin": 0})
        nodes[0]["children"].append(len(nodes) - 1)
    times: dict[int, int] = {}
    anims = []
    for cn, frames in clips.items():
        n = len(frames)
        if n not in times:
            times[n] = w.add((np.arange(n) / fps).astype(np.float32), "SCALAR", None, True)
        chans, samps = [], []

        def track(bone, what, data, kind):
            samps.append({"input": times[n], "output": w.add(data.astype(np.float32), kind), "interpolation": "LINEAR"})
            chans.append({"sampler": len(samps) - 1, "target": {"node": at[bone], "path": what}})

        Gt = {b: np.stack([C @ R[b] @ rest[b] for R, _ in frames]) for b in names}
        Ht = {b: np.stack([C @ X[b] for _, X in frames]) for b in names}
        for b in names:
            p = bones[b][2]
            R = Gt[b] if p is None else np.einsum("nji,njk->nik", Gt[p], Gt[b])
            t = Ht[b] if p is None else np.einsum("nji,nj->ni", Gt[p], Ht[b] - Ht[p])
            q = quat(R)
            for i in range(1, n):                                                  # the short way round
                if q[i] @ q[i - 1] < 0:
                    q[i] = -q[i]
            if q[0] @ local[b][0] < 0:
                q = -q
            # every bone gets a turn in every clip (blending needs it); a place only where it leaves its rest
            track(b, "rotation", q if np.abs(q - q[0]).max() > 2e-5 else q[[0] * n], "VEC4")
            if np.abs(t - local[b][1]).max() > 2e-5:
                track(b, "translation", t, "VEC3")
        anims.append({"name": cn, "channels": chans, "samplers": samps})
    doc = {"asset": {"version": "2.0", "generator": "tools/forge/hoofed/glb.py"}, "scene": 0, "scenes": [{"name": "Scene", "nodes": [0]}],
           "nodes": nodes, "meshes": out_m, "skins": [skin], "animations": anims,
           "materials": [{"name": m, "pbrMetallicRoughness": {"baseColorFactor": [.2, .17, .14, 1], "metallicFactor": 0, "roughnessFactor": .9}} for m in materials],
           "accessors": w.acc, "bufferViews": w.views, "buffers": [{"byteLength": len(w.bin)}]}
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    while len(w.bin) % 4:
        w.bin.append(0)
    total = 12 + 8 + len(js) + 8 + len(w.bin)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(w.bin), b"BIN\0") + bytes(w.bin))
    return {"bytes": total, "bones": len(names)}
