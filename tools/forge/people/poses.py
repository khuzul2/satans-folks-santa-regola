"""A finished body in the game's clip poses, without Godot: the skinned glb read with numpy, forward kinematics from its own nodes,
the seven leg angles and the weights of the skirt's blend shapes, computed as src/ai/skirt_bend.gd computes them. Used by check.py and leg_poses.py.

Godot space (Y up), skeleton units. The clip poses are in <work>/poses.json, written by clip_poses.tscn.
"""
import json
import struct
from pathlib import Path

import numpy as np

from packed import loose

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
LEG_POSES = HERE / "recipes/leg_poses.json"


def glb_path(pid: str, light: bool = False) -> Path:
    return ROOT / f"assets/forged/characters/{pid}/{pid}{'_light' if light else ''}.glb"


def clip_poses() -> list:
    from base import WORK
    path = WORK / "poses.json"
    if not path.exists():
        raise SystemExit(f"no {path}: run godot --headless --path . res://tools/forge/people/clip_poses.tscn (see README.md)")
    return json.loads(path.read_text(encoding="utf-8"))


def pose_at(poses: list, clip: str, t: float) -> dict:
    """The listed pose of `clip` nearest to share `t` of it."""
    return min((q for q in poses if q["clip"] == clip), key=lambda q: abs(q["t"] - t))


def glb(path) -> dict:
    """The first primitive of the first mesh of a skinned glb, with its skin, skeleton and blend shapes."""
    raw = loose(Path(path).read_bytes())
    n = struct.unpack("<I", raw[12:16])[0]
    j, B = json.loads(raw[20:20 + n]), raw[28 + n:]

    def acc(i: int) -> np.ndarray:
        a = j["accessors"][i]
        ct = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1", 5120: "i1", 5122: "<i2"}[a["componentType"]]
        k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        if "bufferView" in a:
            v = j["bufferViews"][a["bufferView"]]
            o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
            sz = np.dtype(ct).itemsize * k
            st = v.get("byteStride", sz)
            r = np.frombuffer(B[o:o + v["byteLength"]], dtype=np.uint8)
            r = np.stack([r[q * st:q * st + sz] for q in range(a["count"])]) if st != sz else r[:sz * a["count"]].reshape(-1, sz)
            r = r.copy().view(ct).reshape(-1, k).astype(float)
        else:
            r = np.zeros((a["count"], k))
        if "sparse" in a:
            s = a["sparse"]
            v = j["bufferViews"][s["indices"]["bufferView"]]
            o = v.get("byteOffset", 0) + s["indices"].get("byteOffset", 0)
            it = {5123: "<u2", 5125: "<u4", 5121: "u1"}[s["indices"]["componentType"]]
            ix = np.frombuffer(B, dtype=it, count=s["count"], offset=o)
            v = j["bufferViews"][s["values"]["bufferView"]]
            o = v.get("byteOffset", 0) + s["values"].get("byteOffset", 0)
            r[ix] = np.frombuffer(B, dtype=ct, count=s["count"] * k, offset=o).reshape(-1, k)
        return r

    m = j["meshes"][0]
    q = m["primitives"][0]
    A = q["attributes"]
    out = dict(v=acc(A["POSITION"]), n=acc(A["NORMAL"]), j=acc(A["JOINTS_0"]).astype(int), w=acc(A["WEIGHTS_0"]), f=acc(q["indices"]).astype(int).reshape(-1, 3),
               uv=acc(A["TEXCOORD_0"]), uv2=acc(A["TEXCOORD_1"]))
    out["w"] /= out["w"].sum(1, keepdims=True)
    js = j["skins"][0]["joints"]
    out["bones"] = [j["nodes"][i]["name"] for i in js]
    out["ibm"] = acc(j["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    par = {c: i for i, node in enumerate(j["nodes"]) for c in node.get("children", [])}
    out["local"] = [(np.array(j["nodes"][i].get("translation", (0, 0, 0)), float), np.array(j["nodes"][i].get("rotation", (0, 0, 0, 1)), float)) for i in js]
    out["parent"] = [js.index(par[i]) if par.get(i) in js else -1 for i in js]
    targets = list(zip(m.get("extras", {}).get("targetNames", []), q.get("targets", [])))
    out["shapes"] = {name: acc(t["POSITION"]) for name, t in targets}
    out["shape_normals"] = {name: acc(t["NORMAL"]) for name, t in targets if "NORMAL" in t}
    return out


def rest_heads(G: dict) -> dict:
    return {b: np.linalg.inv(G["ibm"][i])[:3, 3] for i, b in enumerate(G["bones"])}


def quat_matrix(q: np.ndarray) -> np.ndarray:
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def fk(G: dict, pose: dict) -> dict:
    """Per bone the 3x4 skinning matrix (global pose x inverse bind). `pose`: bone -> local rotation xyzw, with a position after it or not."""
    L = [None] * len(G["bones"])

    def at(i: int) -> np.ndarray:
        if L[i] is None:
            t, r = G["local"][i]
            m = pose.get(G["bones"][i]) if pose else None
            if m:
                r = np.array(m[:4])
                t = np.array(m[4:]) if len(m) > 4 else t
            X = np.eye(4)
            X[:3, :3] = quat_matrix(r)
            X[:3, 3] = t
            L[i] = at(G["parent"][i]) @ X if G["parent"][i] >= 0 else X
        return L[i]

    return {name: (at(i) @ G["ibm"][i])[:3] for i, name in enumerate(G["bones"])}


def angles7(M: dict, head: dict) -> np.ndarray:
    """Degrees, in pelvis space: thigh forward l and r, knee bend l and r, tip of the pelvis, thigh outward l and r."""
    f = lambda b, p: M[b][:3, :3] @ p + M[b][:3, 3]
    inv = np.linalg.inv(M["pelvis"][:3, :3])
    fwd, knee, side = [], [], []
    for s in "lr":
        a, b, c = f("thigh_" + s, head["thigh_" + s]), f("thigh_" + s, head["calf_" + s]), f("calf_" + s, head["foot_" + s])
        d, e = inv @ (b - a), inv @ (c - b)
        d /= np.linalg.norm(d)
        e /= np.linalg.norm(e)
        fwd.append(np.degrees(np.arctan2(d[2], -d[1])))
        knee.append(np.degrees(np.arccos(np.clip(d @ e, -1, 1))))
        side.append(np.degrees(np.arcsin(np.clip(d[0] * (1 if s == "l" else -1), -1, 1))))
    up = M["pelvis"][:3, :3] @ np.array([0, 1, 0])
    return np.array([*fwd, *knee, np.degrees(np.arctan2(up[2], up[1])), *side])


def rbf(names: list) -> tuple:
    """The points (the rest pose first, in quarter turns) and factors for the shapes `names`: kernel phi(r) = r."""
    table = json.loads(LEG_POSES.read_text(encoding="utf-8"))
    P = np.array([(0,) * 7] + [table[n]["angles"] for n in names], float) / 90
    D = np.linalg.norm(P[:, None] - P[None], axis=2)
    Y = np.vstack([np.zeros(len(names)), np.eye(len(names))])
    return P, np.linalg.solve(D, Y)


def weights(angles: np.ndarray, P: np.ndarray, C: np.ndarray) -> np.ndarray:
    """As skirt_bend.gd has them on: at most four (MOST_ON), none under LEAST."""
    w = np.clip(np.linalg.norm(P - np.array(angles, float) / 90, axis=1) @ C, 0, 1)
    w[w < .03] = 0
    w[np.argsort(w)[:-4]] = 0
    return w
