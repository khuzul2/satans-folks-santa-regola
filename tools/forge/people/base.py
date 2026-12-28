"""A person's body: MakeHuman base mesh and targets (CC0) brought into the T-pose of the game's 65-bone skeleton.

Blender axes (Z up, the face looks to -Y, left is +X), metres of the skeleton space. The skeleton keeps the names, order and rest rotations
of the library's; hips and legs keep its lengths, so every clip plays as it is. Torso, neck, shoulders and arms take the person's own lengths
(`own` 0..1), and `stature` (a scale on the Armature node) makes the person as tall as they are: a child is a body with adult legs in
skeleton space, a large head and a small stature.
"""
import glob
import gzip
import json
import math
import os
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
MH = Path(os.environ.get("MPFB_DATA", "/tmp/mh/b/mpfb2-master/src/mpfb/data"))
WORK = Path(os.environ.get("PEOPLE_WORK", "/tmp/people"))
FINGERS = ("index", "middle", "ring", "pinky", "thumb")
HIP_Z = 0.971            # head of the library's thighs: legs are never changed
# heights and arm distances of the library skeleton that recipes are written in (see `Person.z`, `Person.x`)
ZS = ("calf_l", "thigh_l", "spine_01", "spine_02", "spine_03", "clavicle_l", "neck_01", "Head")


def recipe(pid: str) -> dict:
    """The recipe of a person; `like` names another one it only differs from. With `face_of` too, the person wears that one's body, clothes
    and textures under another face and other hair: only head.py and export.py run."""
    r = json.loads((HERE / "recipes" / f"{pid}.json").read_text(encoding="utf-8"))
    if "like" in r:
        base = recipe(r["like"])
        for k, v in r.items():
            base[k] = {**base[k], **v} if isinstance(v, dict) and isinstance(base.get(k), dict) else v
        r = base
    r["id"] = pid
    return r


def wearer(rec: dict) -> str:
    """Whose clothes, textures and material a person has: their own, or those of the person they are another face of."""
    return rec.get("face_of", rec["id"])


# ---- the source mesh
_obj = None


def load_obj() -> tuple:
    global _obj
    if _obj is None:
        v, vt, f, ft, g, cur = [], [], [], [], [], ""
        for line in open(MH / "3dobjs/base.obj"):
            p = line.split()
            if not p:
                continue
            if p[0] == "v":
                v.append([float(x) for x in p[1:4]])
            elif p[0] == "vt":
                vt.append([float(x) for x in p[1:3]])
            elif p[0] == "g":
                cur = p[1]
            elif p[0] == "f":
                a = [q.split("/") for q in p[1:]]
                f.append([int(q[0]) - 1 for q in a])
                ft.append([int(q[1]) - 1 for q in a])
                g.append(cur)
        _obj = (np.array(v), np.array(vt), f, ft, g)
    return _obj


def add_target(v: np.ndarray, name: str, w: float) -> None:
    if abs(w) < 1e-6:
        return
    path = MH / "targets" / (name + ".target.gz")
    if not path.exists():
        raise SystemExit(f"no target {name}")
    for line in gzip.open(path, "rt"):
        q = line.split()
        if len(q) == 4 and q[0][0] != "#":
            v[int(q[0])] += w * np.array([float(x) for x in q[1:]])


def morph(rec: dict) -> np.ndarray:
    """MakeHuman's own mix: `ages` {baby, child, young, old} shares, muscle and weight -1..1, then single targets."""
    v = load_obj()[0].copy()
    m, w, sex = rec.get("muscle", 0.0), rec.get("weight", 0.0), rec["sex"]
    for age, ka in rec["ages"].items():
        add_target(v, f"macrodetails/caucasian-{sex}-{age}", ka)
        for mu, km in (("minmuscle", max(0, -m)), ("averagemuscle", 1 - abs(m)), ("maxmuscle", max(0, m))):
            for we, kw in (("minweight", max(0, -w)), ("averageweight", 1 - abs(w)), ("maxweight", max(0, w))):
                add_target(v, f"macrodetails/universal-{sex}-{age}-{mu}-{we}", ka * km * kw)
    for n, k in rec.get("targets", {}).items():
        for name in ([n.replace("*", s) for s in "lr"] if "*" in n else [n]):
            add_target(v, name, k)
    return cut_ear(v, **rec["ear_cut"]) if "ear_cut" in rec else v


def cut_ear(v: np.ndarray, side="l", share=0.3, tilt=0.3) -> np.ndarray:
    """An old wound: the upper `share` of one ear is gone, healed to a thick uneven edge that falls off backwards by `tilt`."""
    was = np.zeros_like(v)
    add_target(was, f"ears/{side}-ear-wing-incr", 1.0)     # (moves the shell of the ear and nothing of the skull)
    i = np.nonzero(np.linalg.norm(was, axis=1) > 0.25 * np.linalg.norm(was, axis=1).max())[0]
    y, z = v[i, 1], v[i, 2]                                # MakeHuman's own axes: y up, z forward
    high = np.ptp(y)
    edge = y.max() - share * high + tilt * (z - (z.min() + z.max()) / 2) + 0.03 * high * np.sin(z / high * 19 + 1.0)
    v = v.copy()
    v[i, 1] = np.where(y > edge, edge + 0.10 * (y - edge), y)
    return v


# ---- the skeleton
def library_armature():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glob.glob(str(ROOT / "assets/library/**/*superhero-male-full-body_rigged.glb"), recursive=True)[0])
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o is not arm:
            bpy.data.objects.remove(o)
    return arm


def _rot(a, b):
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    c = a @ b
    x = np.cross(a, b)
    k = np.array([[0, -x[2], x[1]], [x[2], 0, -x[0]], [-x[1], x[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def _frame(d, s):
    d = d / np.linalg.norm(d)
    s = s - d * (s @ d)
    s /= np.linalg.norm(s)
    return np.stack([d, s, np.cross(d, s)], 1)


CHAIN = {"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01", "neck_01": "Head"}
for _s in "lr":
    CHAIN.update({f"upperarm_{_s}": f"lowerarm_{_s}", f"lowerarm_{_s}": f"hand_{_s}", f"thigh_{_s}": f"calf_{_s}", f"calf_{_s}": f"foot_{_s}",
                  f"foot_{_s}": f"ball_{_s}", f"clavicle_{_s}": f"upperarm_{_s}", f"hand_{_s}": f"middle_01_{_s}"})
    for _f in FINGERS:
        for _k in (1, 2):
            CHAIN[f"{_f}_0{_k}_{_s}"] = f"{_f}_0{_k + 1}_{_s}"


class Person:
    """Everything the later steps need: `arm` (posed armature), `v` (all base mesh vertices in the T-pose), `f`, `ft`, `vt`, `names`, `w`."""

    def __init__(self, rec: dict) -> None:
        self.rec = rec
        if "swellings" in rec or rec.get("skin", {}).get("sack") or rec.get("skin", {}).get("beast"):
            canon()                                  # (it may have to build the first villager, in a scene of its own)
        self.arm = library_armature()
        bones = self.arm.data.bones
        parent = {b.name: (b.parent.name if b.parent else None) for b in bones}
        self.library = {b.name: np.array(b.head_local) for b in bones}
        raw = morph(rec)
        v = np.stack([raw[:, 0], -raw[:, 2], raw[:, 1]], 1) * 0.1
        rig = json.load(open(MH / "rigs/standard/rig.game_engine.json"))
        rig = rig.get("bones", rig)
        cubes = json.load(open(MH / "mesh_metadata/basemesh_vertex_groups.json"))

        def pt(q):
            if q["strategy"] == "CUBE":
                return np.mean([v[i] for a, b in cubes[q["cube_name"]] for i in range(a, b + 1)], axis=0)
            if q["strategy"] == "VERTEX":
                return v[q["vertex_index"]].copy()
            return np.mean([v[i] for i in q["vertex_indices"]], axis=0)
        src = {("Head" if n == "head" else n): [pt(b["head"]), pt(b["tail"])] for n, b in rig.items() if n != "Root"}
        self.names = list(src)
        # the source is scaled so that its legs are as long as the library's
        sole = min(v[i][2] for q, g in zip(load_obj()[2], load_obj()[4]) if g == "body" for i in q)
        k = rec.get("source_scale") or (HIP_Z / (src["thigh_l"][0][2] - sole))
        self.source_scale = k
        v = v * k
        src = {n: (a * k, b * k) for n, (a, b) in src.items()}
        self.head = self._own_rest(src, parent)
        self._move_bones()
        weights = json.load(open(MH / "rigs/standard/weights.game_engine.json"))["weights"]
        w = np.zeros((len(v), len(self.names)))
        for n, rows in weights.items():
            n = "Head" if n == "head" else n
            if n in src:
                j = self.names.index(n)
                for i, x in rows:
                    w[i, j] = x
        s = w.sum(1)
        self.w = w / np.where(s > 0, s, 1)[:, None]
        self.v = self._to_rest(v, src)
        _, self.vt, f, ft, g = load_obj()
        body = [i for i, n in enumerate(g) if n == "body"]
        self.f = [f[i] for i in body]
        self.ft = [ft[i] for i in body]
        self.used = np.unique(np.concatenate([np.array(q) for q in self.f]))
        bv = self.v[self.used]
        self.top = float(bv[:, 2].max())
        self.stature = rec["height"] / (self.top - float(bv[:, 2].min())) if "height" in rec else 1.0
        if "chest" in rec:
            self._chest(rec["chest"])
        if "swellings" in rec:
            self._swell(rec["swellings"])
        if rec.get("skin", {}).get("sack"):
            import straw
            straw.stuff(self, rec["skin"]["sack"])
        if rec.get("skin", {}).get("beast"):
            import beast
            beast.shape(self, rec["skin"]["beast"])

    def _chest(self, lean: float) -> None:
        """A bare chest: the mix leaves it hanging over the belly like a shelf, which no shirt shows. Its front is laid back onto the broad curve
        of the trunk and gets flat chest muscles again, `lean` 0..1 how flat."""
        from scipy.interpolate import griddata
        from scipy.ndimage import gaussian_filter
        pairs = np.unique(np.sort(np.concatenate([np.stack([q, np.roll(q, 1)], 1) for q in self.f]), axis=1), axis=0)
        i, j = np.r_[pairs[:, 0], pairs[:, 1]], np.r_[pairs[:, 1], pairs[:, 0]]
        many = np.maximum(np.bincount(i, minlength=len(self.v)), 1)[:, None]

        def step(x, a, b):
            t = np.clip((x - a) / (b - a), 0, 1)
            return t * t * (3 - 2 * t)
        h, middle = self.top, float(self.head["spine_03"][1])
        used = np.zeros(len(self.v), bool)
        used[self.used] = True
        x, y, z = self.v.T
        k = used * step(z, 0.60 * h, 0.66 * h) * step(z, 0.835 * h, 0.78 * h) * step(abs(x), 0.25, 0.20) * step(y, middle + 0.01, middle - 0.05)

        def smooth(times) -> None:
            for _ in range(times):
                mean = np.zeros_like(self.v)
                np.add.at(mean, i, self.v[j])
                self.v = self.v + (0.5 * k)[:, None] * (mean / many - self.v)
        smooth(30)                                     # no fold is left: the front is one depth over x and z
        x, y, z = self.v.T
        front = used & (y < middle) & (abs(x) < 0.30) & (z > 0.5 * h) & (z < 0.87 * h)
        gx, gz = np.meshgrid(np.arange(-0.28, 0.281, 0.005), np.arange(0.52 * h, 0.86 * h, 0.005), indexing="ij")
        depth = griddata(np.c_[x, z][front], y[front], (gx, gz), "linear")
        depth = np.where(np.isnan(depth), griddata(np.c_[x, z][front], y[front], (gx, gz), "nearest"), depth)
        broad = gaussian_filter(depth, (5, 14), mode="nearest")
        a = np.clip((x + 0.28) / 0.005, 0, gx.shape[0] - 1.001)
        b = np.clip((z - 0.52 * h) / 0.005, 0, gx.shape[1] - 1.001)
        ia, ib = a.astype(int), b.astype(int)
        fa, fb = a - ia, b - ib
        at = (broad[ia, ib] * (1 - fa) + broad[ia + 1, ib] * fa) * (1 - fb) + (broad[ia, ib + 1] * (1 - fa) + broad[ia + 1, ib + 1] * fa) * fb
        low = 0.733 * h + 0.10 * np.clip(abs(x) - 0.09, 0, 1) - 0.015 * np.clip(0.05 - abs(x), 0, 1) / 0.05      # the muscle's lower edge
        muscle = step(z, low - 0.012, low + 0.022) * step(z, low + 0.13, low + 0.04) * step(abs(x), 0.004, 0.035) * step(abs(x), 0.19, 0.11)
        at = at - (0.016 - 0.009 * lean) * muscle + 0.004 * lean * np.exp(-(x / 0.012) ** 2)
        self.v[:, 1] = y + k * np.clip(at - y, -0.012, 1)
        k = k * 0.6
        smooth(3)

    def _swell(self, spots: list) -> None:
        """Buboes: {"at": [x, y, z] in the first villager's coordinates, "r": radius, "h": height in real metres}. The skin rises over them, and clothes
        are sewn over the raised skin; paint.py colours them by the same places."""
        from noise3 import value
        c, u = canon(), 1.0 / self.stature
        used = np.zeros(len(self.v), bool)
        used[self.used] = True
        o = obj("swell", self.v, self.f)
        n = normals(o)
        bpy.data.objects.remove(o)
        out = np.zeros_like(self.v)
        lump = 0.75 + 0.5 * value((self.v / u).astype(np.float32), 55, 171)
        for q in spots:
            i = self.used[np.argmin(((c[self.used] - q["at"]) ** 2).sum(1))]
            q["vertex"] = int(i)
            d = np.linalg.norm(self.v - self.v[i], axis=1) / (q["r"] * u)
            near = used & (d < 1.2) & (n @ n[i] > -0.2)
            way = n[near].mean(0)
            way /= np.linalg.norm(way)
            rise = np.clip(1 - (d / 1.2) ** 2, 0, 1) ** 1.15
            out[near] += ((0.45 * way + 0.55 * n) * (rise * lump * q["h"] * u)[:, None])[near]
        self.v = self.v + out

    def _own_rest(self, src: dict, parent: dict) -> dict:
        lib, own = self.library, self.rec.get("own", 1.0)
        blend = lambda r: 1.0 + own * (r - 1.0)
        dist = lambda a, b, t: float(np.linalg.norm((src[a][0] if t else lib[a]) - (src[b][0] if t else lib[b])))
        torso = blend((src["neck_01"][0][2] - src["thigh_l"][0][2]) / (lib["neck_01"][2] - lib["thigh_l"][2]))
        neck = blend(dist("neck_01", "Head", 1) / dist("neck_01", "Head", 0))
        wide = blend(abs(src["upperarm_l"][0][0]) / lib["upperarm_l"][0]) * self.rec.get("shoulders", 1.0)
        ratio = {}
        for s in "lr":
            ratio[f"lowerarm_{s}"] = blend(dist(f"upperarm_{s}", f"lowerarm_{s}", 1) / dist(f"upperarm_{s}", f"lowerarm_{s}", 0))
            ratio[f"hand_{s}"] = blend(dist(f"lowerarm_{s}", f"hand_{s}", 1) / dist(f"lowerarm_{s}", f"hand_{s}", 0))
            hand = blend(dist(f"hand_{s}", f"middle_03_{s}", 1) / dist(f"hand_{s}", f"middle_03_{s}", 0))
            for f in FINGERS:
                for t in ("01", "02", "03", "04_leaf"):
                    ratio[f"{f}_{t}_{s}"] = hand
            for k, more in ((f"lowerarm_{s}", "arm_long"), (f"hand_{s}", "arm_long"), *((f"{f}_{t}_{s}", "hand_long") for f in FINGERS for t in ("02", "03", "04_leaf"))):
                ratio[k] *= self.rec.get(more, 1.0)                   # no human measure: shades
        self.hand_ratio = hand
        out = {}
        for b in self.arm.data.bones:            # parents come first
            n, p = b.name, parent[b.name]
            if p is None or n.startswith(("thigh", "calf", "foot", "ball", "pelvis")):
                out[n] = lib[n].copy()
                continue
            d = lib[n] - lib[p]
            if n.startswith("spine") or n == "neck_01":
                d = d * [1, 1, torso]
            elif n == "Head":
                d = d * neck
            elif n.startswith("clavicle"):
                d = d * [1, 1, torso]
            elif n.startswith("upperarm"):
                d = d * [1, 1, torso]
                d[0] = math.copysign(lib[n][0] * wide, d[0]) - out[p][0] if d[0] > 0 else -abs(lib[n][0] * wide) - out[p][0]
            else:
                d = d * ratio.get(n, 1.0)
            out[n] = out[p] + d
        return out

    def _move_bones(self) -> None:
        bpy.context.view_layer.objects.active = self.arm
        bpy.ops.object.mode_set(mode="EDIT")
        for b in self.arm.data.edit_bones:
            b.use_connect = False
        for b in self.arm.data.edit_bones:
            m = b.matrix.copy()
            m.translation = Vector(self.head[b.name])
            b.matrix = m
        bpy.ops.object.mode_set(mode="OBJECT")

    def _to_rest(self, v: np.ndarray, src: dict) -> np.ndarray:
        rec, dst = self.rec, self.head
        hs, wid, limb = rec.get("head_scale", 1.0), rec.get("width", 1.0), rec.get("limb", {})
        out = np.zeros_like(v)
        for k, n in enumerate(self.names):
            h, t = src[n]
            H = dst[n]
            side = n[-1]
            if n in CHAIN:
                t, T = src[CHAIN[n]][0], dst[CHAIN[n]]
            else:
                leaf = {"03": n.replace("_03_", "_04_leaf_")}.get(n.split("_")[1] if "_" in n else "", None)
                T = dst[leaf] if leaf in dst else dst[f"ball_leaf_{side}"] if n.startswith("ball") else H + (t - h)
            ln, LN = np.linalg.norm(t - h), np.linalg.norm(T - H)
            d, D = (t - h) / ln, (T - H) / LN
            if n == "Head":
                R = np.eye(3) * hs
                H = H + np.array(rec.get("head_move", [0, 0, 0]))
            elif n in ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01"):
                q = hs if n == "neck_01" else wid
                R = np.diag([q, q, LN * D[2] / (ln * d[2])])
            elif n.startswith(("foot", "ball")):
                R = np.eye(3) * rec.get("foot_scale", 1.0)
            else:
                if n.startswith(("hand", "lowerarm")) or n[:-5] in FINGERS[:4]:
                    a = src[f"index_01_{side}"][0] - src[f"pinky_01_{side}"][0]
                    A = dst[f"index_01_{side}"] - dst[f"pinky_01_{side}"]
                    Q = _frame(D, A) @ _frame(d, a).T
                else:
                    Q = _rot(d, D)
                th = limb.get(n.split("_")[0], 1.0)
                R = Q @ (th * np.eye(3) + (LN / ln - th) * np.outer(d, d))
            out += self.w[:, k:k + 1] * ((v - h) @ R.T + H)
        return out

    def opening(self, g: dict, v, more: float = 0.0, below: float = 0.0):
        """Which points (T-pose) the neckline of the dress `g` leaves bare; `more` metres wider and `below` lower. `one_shoulder` [side, height below that
        armpit]: a rag that is held by the other shoulder alone, its edge runs from there to below the armpit and there is no sleeve."""
        v, u = np.atleast_2d(np.asarray(v, float)), 1.0 / self.stature
        wide = self.head["upperarm_l"][0] / self.library["upperarm_l"][0]
        cy = self.head["neck_01"][1] - 0.021
        x, y, z = v.T
        top = self.z(g.get("neck", 1.535)) - below
        front = g.get("neck_front", 0.0) * u * ss(0.02, -0.07, y - cy) * ss(0.13, 0.05, abs(x))
        out = (z > top - front) & (np.hypot(x, (y - cy) * 1.25) < g.get("neck_wide", 0.135) * wide + more)
        if g.get("one_shoulder"):
            side, low = g["one_shoulder"]
            s = x if side == "l" else -x
            t = np.clip((s + 0.075 * wide) / (0.235 * wide), 0, 1)
            torn = 0.010 * np.sin(47 * s + 3 * y) + 0.007 * np.sin(113 * s + 41 * y + 1) + 0.005 * np.sin(230 * s + 2)
            out |= (s > -0.075 * wide - more) & (z > top - (top - self.z(low) + below) * (0.75 * t + 0.25 * t * t) + torn * u)
        return out

    # ---- recipes are written in the heights and arm distances of the library skeleton
    def z(self, zc):
        a = [0.0] + [self.library[n][2] for n in ZS] + [1.83]
        b = [0.0] + [self.head[n][2] for n in ZS] + [self.top]
        return float(np.interp(zc, a, b))

    def x(self, xc):
        a = [0.0] + [self.library[n][0] for n in ("upperarm_l", "lowerarm_l", "hand_l", "middle_03_l")]
        b = [0.0] + [self.head[n][0] for n in ("upperarm_l", "lowerarm_l", "hand_l", "middle_03_l")]
        return float(np.interp(xc, a, b)) if xc <= a[-1] else b[-1] + xc - a[-1]


def canon() -> np.ndarray:
    """All base mesh vertices of the first film villager: where a face, a hand or a scalp is painted is written in his coordinates, and every
    other person takes it over vertex by vertex."""
    path = WORK / "canon.npy"
    if not path.exists():
        WORK.mkdir(parents=True, exist_ok=True)
        np.save(path, Person(recipe("canon")).v)
    return np.load(path)


# ---- Blender helpers
def obj(name, v, f, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.asarray(v).tolist(), [], [list(map(int, q)) for q in f])
    me.update()
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def weights(o, names, M) -> None:
    for k, n in enumerate(names):
        rows = np.nonzero(M[:, k] > 1e-4)[0]
        if len(rows) == 0 and o.vertex_groups.get(n):
            continue
        g = o.vertex_groups.get(n) or o.vertex_groups.new(name=n)
        for i in rows:
            g.add([int(i)], float(M[i, k]), "REPLACE")


def read_weights(o, names) -> np.ndarray:
    at = {g.index: names.index(g.name) for g in o.vertex_groups if g.name in names}
    M = np.zeros((len(o.data.vertices), len(names)))
    for v in o.data.vertices:
        for g in v.groups:
            if g.group in at:
                M[v.index, at[g.group]] = g.weight
    return M


def rig(o, arm) -> None:
    m = o.modifiers.new("arm", "ARMATURE")
    m.object = arm


def co(o) -> np.ndarray:
    v = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("co", v)
    return v.reshape(-1, 3)


def setco(o, v) -> None:
    o.data.vertices.foreach_set("co", np.asarray(v, float).ravel())
    o.data.update()


def normals(o) -> np.ndarray:
    v = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("normal", v)
    return v.reshape(-1, 3)


def edges(o) -> np.ndarray:
    e = np.empty(len(o.data.edges) * 2, int)
    o.data.edges.foreach_get("vertices", e)
    return e.reshape(-1, 2)


def baked(o) -> np.ndarray:
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m = e.to_mesh()
    v = np.empty(len(m.vertices) * 3)
    m.vertices.foreach_get("co", v)
    e.to_mesh_clear()
    return v.reshape(-1, 3)


def faces_of(o) -> np.ndarray:
    return np.array([list(p.vertices) + [-1] * (4 - len(p.vertices)) for p in o.data.polygons])


def faces(a) -> list:
    return [[int(x) for x in q if x >= 0] for q in a]


def tree(v, f) -> BVHTree:
    return BVHTree.FromPolygons([tuple(p) for p in v], [tuple(q) for q in f])


def lap(M, e, n, k=0.5, lock=None):
    """`n` rounds of smoothing of per-vertex values along the edges."""
    M = M.copy()
    c = np.zeros(len(M))
    np.add.at(c, e[:, 0], 1)
    np.add.at(c, e[:, 1], 1)
    iso = c == 0
    c[iso] = 1
    for _ in range(n):
        A = np.zeros_like(M)
        np.add.at(A, e[:, 0], M[e[:, 1]])
        np.add.at(A, e[:, 1], M[e[:, 0]])
        N = (1 - k) * M + k * A / c[:, None]
        N[iso] = M[iso]
        if lock is not None:
            N[lock] = M[lock]
        M = N
    return M


def nearest_weights(pts, V, F, W, k=1e-4):
    """Weights of the nearest point of a surface."""
    t = tree(V, F)
    M = np.zeros((len(pts), W.shape[1]))
    for a, p in enumerate(pts):
        c, n, i, d = t.find_nearest(Vector(p))
        q = list(F[i])
        w = np.array([1 / (k + (Vector(V[j]) - c).length) for j in q])
        M[a] = (w[:, None] * W[q]).sum(0) / w.sum()
    return M


def top4(M):
    M = M.copy()
    i = np.argsort(M, 1)[:, :-4]
    np.put_along_axis(M, i, 0, 1)
    M[M < 0.01] = 0
    return M / M.sum(1)[:, None]


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
