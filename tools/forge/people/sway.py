"""What hangs loose swings: adds the blend shapes sway_back, sway_fore, sway_left and sway_right to the finished glbs of a person.

Cloaks, shawls, veils, long hair and floor-length skirts hang like a pendulum from the shoulders, the nape or the hips. Each shape is that
hanging cloth blown one way, worked out in the pose the person mostly stands in (`stands` in the recipe, else Idle; with the skirt's leg shapes
as the game has them on) and turned back into the T-pose by each vertex's own bones. The side that faces away from the pull lifts freely; the
other side comes no nearer to what is worn below it than GAP. In the game `ClothSway` drives the four weights: shape 1.0 is a swing of SWING
degrees at the hem.
`python3 sway.py <id> [...]` works on the files as export.py or face.py leaves them and replaces shapes it made before.
"""
import json
import struct
import sys
from pathlib import Path

from base import *
from scipy.spatial import cKDTree

import poses
from packed import loose
from slim import TURN

# way of each shape: x left, z to the front
WAYS = {"sway_back": (0, -1), "sway_fore": (0, 1), "sway_left": (1, 0), "sway_right": (-1, 0)}
SWING = {"wrap": 17.0, "fleece": 17.0, "kerchief": 20.0, "hood": 12.0, "hair": 24.0, "dress": 7.0, "apron": 9.0}    # degrees at the hem
SOFT = {"wrap": .45, "fleece": .45, "kerchief": .22, "hood": .3, "hair": .16, "dress": .5, "apron": .4}               # metres below the hold until it swings fully
UNDER = {"wrap": 3, "fleece": 3, "hood": 4, "kerchief": 4, "hair": 5, "dress": 1, "apron": 2}                         # what is worn over what
GAP = 0.012                               # metres kept to what lies below
HELD = 0.5                                # share of the room below that a shape may use: legs and arms move in it
SHIN = 0.6                                # below the knee it swings at least so much of its way: a calf that stands behind the hem would pin it
MOVED = 0.0008                            # metres: less is no swing
LEAST = 0.08                              # metres: a person whose clothes swing less than this gets no shapes


def kind_of(part: str, kinds: dict) -> str:
    if part in kinds:
        return kinds[part]
    if part == "extras":
        return "hair"
    return part if part == "fleece" else "stiff"


def places(rec: dict) -> tuple:
    """The parts a person was sewn from, by their place on the texture: names, and a tree of the texture coordinates with the part of each."""
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    own = WORK / rec["id"] / "all.blend"                    # another face for the same clothes may have been made elsewhere
    with bpy.data.libraries.load(str(own if own.exists() else WORK / wearer(rec) / "all.blend")) as (src, dst):
        dst.objects = list(src.objects)
    names, uv, part = [], [], []
    for o in dst.objects:
        if o and o.type == "MESH" and o.get("hi", 1) == 0:
            x = np.empty(len(o.data.loops) * 2, np.float32)
            o.data.uv_layers["uv"].data.foreach_get("uv", x)
            x = np.unique(x.reshape(-1, 2), axis=0)
            uv.append(x)
            part += [len(names)] * len(x)
            names.append(o["part"])
    return names, cKDTree(np.concatenate(uv)), np.array(part)


class Hang:
    """A finished body standing: where every vertex is, what it belongs to and how it is held."""

    def __init__(self, rec: dict, path: Path, names: list, uv: cKDTree, part: np.ndarray) -> None:
        self.G = G = poses.glb(path)
        kinds = {g["name"]: g["kind"] for g in rec["garments"]}
        far, i = uv.query(np.c_[G["uv"][:, 0], 1 - G["uv"][:, 1]])
        self.strange = float((far > 2e-3).mean())
        self.kind = np.array([kind_of(n, kinds) for n in names])[part[i]]
        M = poses.fk(G, poses.pose_at(poses.clip_poses(), rec.get("stands", "Idle"), 0.3)["m"])
        self.T = np.einsum("vk,vkij->vij", G["w"], np.stack([M[b] for b in G["bones"]])[G["j"]])
        head = poses.rest_heads(G)
        table = json.loads(poses.LEG_POSES.read_text(encoding="utf-8"))
        skirt = [n for n in G["shapes"] if n in table]
        self.rest, self.lit = G["v"].copy(), G["n"].copy()       # with the leg shapes on that the game turns on in this pose
        for n, a in zip(skirt, poses.weights(poses.angles7(M, head), *poses.rbf(skirt)) if skirt else ()):
            self.rest += a * G["shapes"][n]
            self.lit += a * G["shape_normals"][n]
        self.v = self.to(self.rest)
        self.n = unit(np.einsum("vij,vj->vi", self.T[:, :, :3], self.lit))
        at = {b: M[b][:, :3] @ head[b] + M[b][:, 3] for b in head}
        self.hold = {"wrap": at["upperarm_l"][1] - .06, "hood": at["neck_01"][1] - .06, "kerchief": at["neck_01"][1] + .03, "hair": at["neck_01"][1] + .05,
                     "dress": at["thigh_l"][1] - .06, "apron": at["thigh_l"][1] - .02}
        self.hold["fleece"], self.knee = self.hold["wrap"], at["calf_l"][1] + .05
        # one per place and part: the file splits vertices at the seams of the texture
        _, self.same = np.unique(np.c_[(G["v"] * 1e5).round(), np.unique(self.kind, return_inverse=True)[1]], axis=0, return_inverse=True)
        self.same = self.same.ravel()
        f = self.same[G["f"]]
        self.e = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0)
        self.e = self.e[self.e[:, 0] != self.e[:, 1]]
        self.first = np.unique(self.same, return_index=True)[1]

    def to(self, x):
        return np.einsum("vij,vj->vi", self.T, np.c_[x, np.ones(len(x))])

    def back(self, d):
        return np.einsum("vij,vj->vi", np.linalg.inv(self.T[:, :, :3]), d)


def unit(x):
    return x / (np.linalg.norm(x, axis=-1, keepdims=True) + 1e-12)


def swing(h: Hang, way: tuple) -> np.ndarray:
    """How far every vertex moves when all that hangs is pulled one way, standing. The lower layers go first."""
    D = np.array([way[0], 0.0, way[1]])
    f, kind, v = h.G["f"], h.kind, h.v
    out = np.zeros_like(v)
    for k in sorted((k for k in SWING if (kind == k).any()), key=lambda k: UNDER[k]):
        on = np.flatnonzero((kind == k) & (v[:, 1] < h.hold[k]))
        if not len(on):
            continue
        deep = h.hold[k] - v[on, 1]
        a = np.radians(SWING[k]) * ss(0, SOFT[k], deep)
        want = np.sin(a) * deep
        lift = (1 - np.cos(a)) * deep
        # the room below: how far it is that way to what is worn under it, which has swung already
        lower = np.array([UNDER.get(q, 0) < UNDER[k] for q in kind])
        t = tree(v + out, f[lower[f].all(1)].tolist())
        room = np.full(len(on), 9.0)
        for i, p in enumerate(v[on]):
            hit = t.ray_cast(Vector(p + D * .002), Vector(D), float(want[i]) / HELD + GAP + .01)
            if hit[0] is not None and hit[1].dot(Vector(D)) < 0:          # a tip caught inside a fold of the lower cloth goes out freely
                room[i] = hit[3]
        go = np.minimum(want, np.maximum(room - GAP, 0) * HELD)
        go = np.where(v[on, 1] < h.knee, np.maximum(go, SHIN * want), go)
        full, held = np.zeros(h.same.max() + 1), np.full(h.same.max() + 1, 9.0)
        np.maximum.at(full, h.same[on], go)
        np.minimum.at(held, h.same[on], np.where(go < want, go, want))
        full = np.minimum(full, held)
        for _ in range(12):                                  # no crease between what is stopped and what swings on
            full = np.minimum(lap(full[:, None], h.e, 1)[:, 0], held)
        go = full[h.same[on]]
        out[on] = D * go[:, None] + np.outer(lift * go / np.maximum(want, 1e-9), [0, 1, 0])
    return out


def normals(h: Hang, d: np.ndarray) -> np.ndarray:
    """The normals once the cloth has swung: the old ones turned as the smooth surface turns."""
    f, m = h.same[h.G["f"]], h.same.max() + 1

    def smooth(x):
        p = x[h.first]
        c = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
        n = np.zeros((m, 3))
        for k in range(3):
            np.add.at(n, f[:, k], c)
        return unit(n)[h.same]
    a, b = smooth(h.v), smooth(h.v + d)
    side = np.sign((a * h.n).sum(1))[:, None]                # the inside of a folded hem looks the other way
    return unit(h.n + (b - a) * np.where(side == 0, 1, side))


def make(h: Hang) -> dict:
    """Per shape the change of places and normals in the T-pose."""
    out = {}
    for name, way in WAYS.items():
        d = swing(h, way)
        d[np.linalg.norm(d, axis=1) < MOVED] = 0
        n = normals(h, d)
        turned = unit(np.einsum("vji,vj->vi", h.T[:, :, :3], n)) - h.lit          # the bones only turn: the inverse is the transpose
        near = np.zeros(h.same.max() + 1, bool)
        near[h.same[h.G["f"][(np.abs(d).max(1) > 0)[h.G["f"]].any(1)].ravel()]] = True
        turned[~near[h.same] | (np.linalg.norm(turned, axis=1) < TURN)] = 0
        out[name] = (h.back(d), turned)
        print("  %-10s moves %6d of %d, at most %.3f m" % (name, int((np.abs(d).max(1) > 0).sum()), len(d), float(np.linalg.norm(d, axis=1).max())))
    return out


def write(path: Path, shapes: dict) -> None:
    """Puts the shapes behind those the file has; what it had under the same names goes."""
    raw = loose(path.read_bytes())
    n = struct.unpack("<I", raw[12:16])[0]
    j, body = json.loads(raw[20:20 + n]), raw[28 + n:]
    data = [body[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in j["bufferViews"]]
    m = j["meshes"][0]
    q = m["primitives"][0]
    names = m.setdefault("extras", {}).get("targetNames", [])
    keep = [i for i, k in enumerate(names) if k not in shapes]
    for other in m["primitives"]:
        other["targets"] = [other["targets"][i] for i in keep]
        count = j["accessors"][other["attributes"]["POSITION"]]["count"]
        wide = count > 65535
        for d, t in shapes.values():
            target = {}
            for key, x in (("POSITION", d), ("NORMAL", t)):
                x = x.astype("<f4") if other is q else np.zeros((count, 3), "<f4")      # burning eyes, a second surface, keep still
                on = np.flatnonzero(np.abs(x).max(1) > 0)
                on = on if len(on) else np.zeros(1, int)
                j["bufferViews"] += [{"buffer": 0, "byteLength": 0}, {"buffer": 0, "byteLength": 0}]
                data += [on.astype("<u4" if wide else "<u2").tobytes(), x[on].tobytes()]
                j["accessors"].append({"componentType": 5126, "type": "VEC3", "count": count, "min": x.min(0).tolist(), "max": x.max(0).tolist(), "sparse": {
                    "count": len(on), "indices": {"bufferView": len(data) - 2, "componentType": 5125 if wide else 5123}, "values": {"bufferView": len(data) - 1}}})
                target[key] = len(j["accessors"]) - 1
            other["targets"].append(target)
    names = [names[i] for i in keep] + list(shapes)
    m["extras"]["targetNames"], m["weights"] = names, [0] * len(names)
    _pack(path, j, data)


def move(path: Path, v: np.ndarray, n: np.ndarray) -> None:
    """Puts new places and normals into the body's own vertices."""
    raw = bytearray(loose(path.read_bytes()))
    m = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + m])
    a = j["meshes"][0]["primitives"][0]["attributes"]
    data = [bytes(raw[28 + m:][w.get("byteOffset", 0):w.get("byteOffset", 0) + w["byteLength"]]) for w in j["bufferViews"]]
    for key, x in (("POSITION", v), ("NORMAL", unit(n))):
        c = j["accessors"][a[key]]
        c["bufferView"], c["byteOffset"], x = len(data), 0, x.astype("<f4")
        j["bufferViews"].append({"buffer": 0, "byteLength": 0})
        data.append(x.tobytes())
        if key == "POSITION":
            c["min"], c["max"] = x.min(0).tolist(), x.max(0).tolist()
    _pack(path, j, data)


def _pack(path: Path, j: dict, data: list) -> None:
    """Writes the file without the accessors and views nothing points at any more."""
    held = {i for m in j["meshes"] for q in m["primitives"] for i in [*q["attributes"].values(), q["indices"], *(i for t in q.get("targets", []) for i in t.values())]}
    held |= {s["inverseBindMatrices"] for s in j.get("skins", [])}
    held |= {i for a in j.get("animations", []) for s in a["samplers"] for i in (s["input"], s["output"])}
    to = {i: k for k, i in enumerate(sorted(held))}
    j["accessors"] = [j["accessors"][i] for i in sorted(held)]
    for m in j["meshes"]:
        for q in m["primitives"]:
            q["attributes"], q["indices"] = {k: to[i] for k, i in q["attributes"].items()}, to[q["indices"]]
            if "targets" in q:
                q["targets"] = [{k: to[i] for k, i in t.items()} for t in q["targets"]]
    for s in j.get("skins", []):
        s["inverseBindMatrices"] = to[s["inverseBindMatrices"]]
    for a in j.get("animations", []):
        for s in a["samplers"]:
            s["input"], s["output"] = to[s["input"]], to[s["output"]]
    holders = [h for a in j["accessors"] for h in (a, a.get("sparse", {}).get("indices", {}), a.get("sparse", {}).get("values", {})) if "bufferView" in h]
    holders += [i for i in j.get("images", []) if "bufferView" in i]
    used = sorted({h["bufferView"] for h in holders})
    at, out, views = {i: k for k, i in enumerate(used)}, bytearray(), []
    for i in used:
        out += b"\0" * (-len(out) % 4)
        views.append({**j["bufferViews"][i], "byteOffset": len(out), "byteLength": len(data[i])})
        out += data[i]
    out += b"\0" * (-len(out) % 4)
    for h in holders:
        h["bufferView"] = at[h["bufferView"]]
    j["bufferViews"], j["buffers"] = views, [{"byteLength": len(out)}]
    head = json.dumps(j, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(out)) + struct.pack("<I4s", len(head), b"JSON") + head
                     + struct.pack("<I4s", len(out), b"BIN\0") + bytes(out))


def run(pid: str) -> None:
    rec = recipe(pid)
    names, uv, part = places(rec)
    for light in (False, True):
        path = poses.glb_path(pid, light)
        h = Hang(rec, path, names, uv, part)
        print(path.name, "not found on the texture: %.4f" % h.strange, {k: int((h.kind == k).sum()) for k in SWING if (h.kind == k).any()})
        old = path.stat().st_size
        shapes = make(h)
        if not light and max(np.linalg.norm(d, axis=1).max() for d, _ in shapes.values()) < LEAST:
            print("  nothing hangs loose")
            return
        write(path, shapes)
        print("  %.2f MB, was %.2f" % (path.stat().st_size / 1e6, old / 1e6))


if __name__ == "__main__":
    for one in sys.argv[1:]:
        run(one)
