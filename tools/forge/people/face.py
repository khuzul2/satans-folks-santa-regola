"""Step 7: faces that move. Adds the blend shapes fear, pain, scream and blink, those of speech (say_open, say_wide, say_round; only up close) or the
snarl of who fights (KINDS), and teeth, gums and a tongue, to the finished glbs of a person.

The movements are MakeHuman's face units (CC0, targets/expression/units), mixed in MOVES, SPEECH and ANGER. The skin takes them over from the nearest place of the
base mesh; lashes, brows and beard are strands of their own and go, each in one piece, with the skin they grow from. The mouth's inside is made
here and takes its colours from a patch in the strip above the atlas (strips.mouth_at). `<id>_light.glb` gets the shapes without the teeth.
`python3 face.py <id>` works on the files as export.py leaves them, or adds what a face that moves already has not got yet.
"""
import json
import struct
import sys
from pathlib import Path

from base import *
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates
from scipy.spatial import cKDTree
sys.path.insert(0, str(HERE.parent))
from packed import loose  # noqa: E402
from stored import picture, stored  # noqa: E402
from strips import mouth_at, mouth_patch, mouth_uv  # noqa: E402

UNIT = "expression/units/caucasian/"
MOVES = {
    "fear": {"eye-*-opened-up": 1.0, "eyebrows-*-inner-up": 1.0, "eyebrows-*-extern-up": .35, "mouth-open": .20, "mouth-retraction": .55, "mouth-depression-retraction": .45,
             "neck-platysma": .6, "nose-*-dilatation": .6},
    "pain": {"eye-*-slit": .75, "eyebrows-*-down": .9, "eyebrows-*-inner-up": .45, "nose-*-elevation": .9, "mouth-open": .16, "mouth-elevation": .75, "mouth-retraction": .8,
             "mouth-depression-retraction": .4, "neck-platysma": .6},
    "scream": {"mouth-open": .85, "eye-*-opened-up": 1.0, "eyebrows-*-inner-up": .9, "eyebrows-*-down": .25, "nose-*-elevation": .55, "mouth-elevation": .30, "mouth-retraction": .4,
               "neck-platysma": 1.0},
    "blink": {"eye-*-closure": 1.0},
}
SPEECH = {
    "say_open": {"mouth-open": .50, "mouth-depression": .12},
    "say_wide": {"mouth-retraction": .50, "mouth-open": .09, "mouth-elevation": .28, "mouth-depression": .30},
    "say_round": {"mouth-pursing": .85, "mouth-protusion": .20, "mouth-open": .02},
}
ANGER = {
    "snarl": {"nose-*-elevation": 1.0, "nose-*-dilatation": .6, "mouth-elevation": .95, "mouth-retraction": .4, "mouth-open": .26, "mouth-depression-retraction": .45,
              "eyebrows-*-down": 1.0, "eye-*-slit": .22, "neck-platysma": .5},
}
KINDS = {                                     # recipe `moving_face`: true is "speaks"
    "speaks": (*MOVES, *SPEECH),
    "fights": (*MOVES, *ANGER),
    "dead": ("pain", "scream", "snarl"),      # they fear nothing and stare without a blink
}
MOVED = 0.0004                               # metres: a vertex that moves less stays out of a shape
LONG, HANGS = 0.016, 0.14                    # metres: from this length on a strand hangs; radians: so much it turns at most
DRAWN, SAYING = .3, .85                       # share of its length a lock of the moustache keeps at least when the mouth opens below it, and in speech
SPRING = .006                                 # metres: how far a lock may come forward off the collar with a syllable
CHIN = .015                                   # metres behind the lower teeth: skin farther back is neck and may slip under the collar
TIGHT = .005                                  # metres off the skin: cloth on the brow
HOLE = (1.5, 2.5)                             # radii of the eye: so far round it a face moves whose mask has holes for the eyes alone (recipe `masked`)
LID_AO = 205                                 # of 255: the skin shader inks below about 191
KIND = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# ---- glb
class Glb:
    """The one mesh of a person's glb as arrays: `a` by attribute, `f` the triangles, `shapes` {name: (places, normals)}."""

    def __init__(self, path: Path) -> None:
        raw = loose(path.read_bytes())
        n = struct.unpack("<I", raw[12:16])[0]
        self.j, self.bin = json.loads(raw[20:20 + n]), raw[28 + n:]
        mesh = self.j["meshes"][0]
        if len(mesh["primitives"]) > 1:
            print(path.name, "its lit eyes fall out: lit_eyes.py has to follow")
        self.q = q = mesh["primitives"][0]
        self.a = {k: self.read(i) for k, i in q["attributes"].items()}
        self.f = self.read(q["indices"]).reshape(-1, 3).astype(np.int64)
        names = mesh.get("extras", {}).get("targetNames", [])
        self.shapes = {k: (self.read(t["POSITION"]), self.read(t["NORMAL"])) for k, t in zip(names, q.get("targets", []))}

    def view(self, i: int, kind: int, count: int, offset: int = 0) -> np.ndarray:
        v = self.j["bufferViews"][i]
        assert v.get("byteStride", 4) == 4                       # tightly packed: 4 only stands beside colours of four bytes
        return np.frombuffer(self.bin, KIND[kind], count, v.get("byteOffset", 0) + offset)

    def read(self, i: int) -> np.ndarray:
        a = self.j["accessors"][i]
        w = WIDE[a["type"]]
        out = np.zeros((a["count"], w), KIND[a["componentType"]])
        if "bufferView" in a:
            out[:] = self.view(a["bufferView"], a["componentType"], a["count"] * w, a.get("byteOffset", 0)).reshape(-1, w)
        if "sparse" in a:
            s = a["sparse"]
            at = self.view(s["indices"]["bufferView"], s["indices"]["componentType"], s["count"], s["indices"].get("byteOffset", 0))
            out[at] = self.view(s["values"]["bufferView"], a["componentType"], s["count"] * w, s["values"].get("byteOffset", 0)).reshape(-1, w)
        return out

    def write(self, path: Path) -> None:
        old, j = self.j, dict(self.j)
        mine = {*self.q["attributes"].values(), self.q["indices"], *(i for t in self.q.get("targets", []) for i in t.values())}
        views, accs, body, to = [], [], bytearray(), {}

        def view(b: bytes) -> int:
            body.extend(b"\0" * (-len(body) % 4))
            views.append({"buffer": 0, "byteOffset": len(body), "byteLength": len(b)})
            body.extend(b)
            return len(views) - 1

        def acc(x, like: dict, box: bool = False) -> int:
            d = {"bufferView": view(x.tobytes()), **{k: like[k] for k in ("componentType", "type", "normalized") if k in like}, "count": len(x)}
            if box:
                d["min"], d["max"] = x.min(0).tolist(), x.max(0).tolist()
            accs.append(d)
            return len(accs) - 1

        def sparse(x) -> int:
            on = np.flatnonzero(np.abs(x).max(1) > 0)
            on = on if len(on) else np.array([0])
            wide = len(x) > 65535
            accs.append({"componentType": 5126, "type": "VEC3", "count": len(x), "min": x.min(0).tolist(), "max": x.max(0).tolist(), "sparse": {
                "count": len(on), "indices": {"bufferView": view(on.astype("<u4" if wide else "<u2").tobytes()), "componentType": 5125 if wide else 5123},
                "values": {"bufferView": view(x[on].astype("<f4").tobytes())}}})
            return len(accs) - 1
        for i, a in enumerate(old["accessors"]):          # what is not the mesh's: the skin's matrices
            if i not in mine:
                to[i] = acc(self.read(i), a)
        q = dict(self.q)
        q["attributes"] = {k: acc(self.a[k], old["accessors"][i], k == "POSITION") for k, i in self.q["attributes"].items()}
        wide = len(self.a["POSITION"]) > 65535
        q["indices"] = acc(self.f.ravel().astype("<u4" if wide else "<u2")[:, None], {"componentType": 5125 if wide else 5123, "type": "SCALAR"})
        q["targets"] = [{"POSITION": sparse(p), "NORMAL": sparse(n)} for p, n in self.shapes.values()]
        m = {**old["meshes"][0], "primitives": [q], "weights": [0] * len(self.shapes), "extras": {"targetNames": list(self.shapes)}}
        j["meshes"] = [m, *old["meshes"][1:]]
        j["skins"] = [{**s, "inverseBindMatrices": to[s["inverseBindMatrices"]]} for s in old["skins"]]
        assert not old.get("images") and not old.get("animations") and len(old["meshes"]) == 1
        body.extend(b"\0" * (-len(body) % 4))
        j["bufferViews"], j["accessors"], j["buffers"] = views, accs, [{"byteLength": len(body)}]
        head = json.dumps(j, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head
                         + struct.pack("<I4s", len(body), b"BIN\0") + bytes(body))


# ---- small geometry
def unit(x):
    return x / (np.linalg.norm(x, axis=-1, keepdims=True) + 1e-12)


def smooth_normals(v, f, n):
    out, c = np.zeros((n, 3)), np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    for k in range(3):
        np.add.at(out, f[:, k], c)
    return unit(out)


def split(q) -> list:
    return [(q[0], q[k], q[k + 1]) for k in range(1, len(q) - 1)]


def rigid(a, b, w):
    """The turn and the move that bring the points `a` closest to `b`."""
    w = w / w.sum()
    ca, cb = w @ a, w @ b
    u, _, vt = np.linalg.svd(((a - ca) * w[:, None]).T @ (b - cb))
    r = vt.T @ np.diag([1, 1, np.sign(np.linalg.det(vt.T @ u.T))]) @ u.T
    return r, ca, cb


def little(r, most: float):
    """The turn `r`, held to `most` radians."""
    turn = math.acos(np.clip((np.trace(r) - 1) / 2, -1, 1))
    if turn <= most:
        return r
    a = unit(np.array([r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]]))
    c = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(most) * c + (1 - math.cos(most)) * c @ c


class Face:
    def __init__(self, rec: dict) -> None:
        self.rec = rec
        P = self.P = Person(recipe(wearer(rec)))
        self.patch = mouth_at(P.rec)
        self.k = 0.1 * P.source_scale * P.rec.get("head_scale", 1.0)
        shift = morph(rec) - morph(P.rec) if "face_of" in rec else 0.0
        self.head = P.w[:, P.names.index("Head")][:, None]
        groups = json.load(open(MH / "mesh_metadata/basemesh_vertex_groups.json"))
        self.at = {n: np.concatenate([np.arange(a, b + 1) for a, b in groups[n]]) for n in groups if n.startswith("helper-") and n.endswith(("eye", "teeth", "tongue", "lashes-1", "lashes-2"))}
        for i in self.at.values():
            self.head[i] = 1.0
        self.v = P.v + self.turned(shift) if "face_of" in rec else P.v
        uneven = np.random.default_rng(self.rec.get("seed", 3) + 32)      # no face moves the same on both sides
        self.moves = {n: self.turned(sum(self.target(u, x, 0 if n == "blink" else uneven.normal(0, .14)) for u, x in mix.items())) for n, mix in {**MOVES, **SPEECH, **ANGER}.items()}
        tri = np.array([t for q in P.f for t in split(q)])
        self.tri = tri[(self.v[tri][:, :, 2] > P.head["neck_01"][2] - .10).all(1)]
        self.eye = {s: (self.v[self.at[f"helper-{s}-eye"]].min(0) + self.v[self.at[f"helper-{s}-eye"]].max(0)) / 2 for s in "lr"}
        self.eye_r = {s: float(np.ptp(self.v[self.at[f"helper-{s}-eye"]][:, 0]) / 2) for s in "lr"}

    def turned(self, d):
        return np.stack([d[:, 0], -d[:, 2], d[:, 1]], 1) * self.k * self.head

    @staticmethod
    def target(name: str, x: float, uneven: float) -> np.ndarray:
        d = np.zeros_like(load_obj()[0])
        for n, k in ((name.replace("*", "left"), 1 + uneven), (name.replace("*", "right"), 1 - uneven)) if "*" in name else ((name, 1),):
            add_target(d, UNIT + n, x * k)
        return d

    def carried(self, p, n) -> dict:
        """What each movement does at skin points `p` with normals `n`: that of the nearest place of the base mesh that faces the same way (the lips
        lie on each other)."""
        T = self.tri
        fn = unit(np.cross(self.v[T[:, 1]] - self.v[T[:, 0]], self.v[T[:, 2]] - self.v[T[:, 0]]))
        bvh, w = tree(self.v, T), np.zeros((len(p), 3))
        who = np.zeros(len(p), int)
        for a, (x, m) in enumerate(zip(p, n)):
            best = 9.0
            for c, _, i, d in bvh.find_nearest_range(Vector(x), .012):
                cost = d + .006 * (1 - fn[i] @ m)
                if cost < best:
                    best, who[a], at = cost, i, c
            if best == 9.0:
                at, _, who[a], _ = bvh.find_nearest(Vector(x))
            q = self.v[T[who[a]]]
            e0, e1, e2 = q[1] - q[0], q[2] - q[0], np.array(at) - q[0]
            g = np.linalg.solve(np.array([[e0 @ e0, e0 @ e1], [e0 @ e1, e1 @ e1]]) + np.eye(2) * 1e-14, [e0 @ e2, e1 @ e2])
            w[a] = np.clip([1 - g.sum(), *g], 0, 1)
        w /= w.sum(1, keepdims=True)
        return {k: (d[T[who]] * w[:, :, None]).sum(1) for k, d in self.moves.items()}

    def off_the_eyes(self, p):
        for s in "lr":
            c, r = self.eye[s], self.eye_r[s] * 1.03
            d = p - c
            far = np.linalg.norm(d, axis=1)
            near = (far < r) & (far > r * .55) & (d[:, 1] < 0)
            p = np.where(near[:, None], c + d / np.maximum(far, 1e-9)[:, None] * r, p)
        return p

    def inside(self, x, tri) -> np.ndarray:
        """Which skin points lie in the mouth: behind the lips or the cheeks when it is shut."""
        t, low = tree(x, tri.tolist()), self.v[self.at["helper-lower-teeth"]]
        c, r = (low.min(0) + low.max(0)) / 2, np.ptp(low, 0) / 2
        box = (abs(x[:, 0]) < r[0] + .012) & (abs(x[:, 2] - c[2]) < .035) & (abs(x[:, 1] - c[1]) < r[1] + .035)
        out = np.zeros(len(x), bool)
        for i in np.flatnonzero(box):
            out[i] = t.ray_cast(Vector(x[i]) + Vector((0, -.0008, 0)), Vector((0, -1, 0)), .08)[0] is not None
        return out

    @staticmethod
    def kept_in(x, inner, tri, e) -> np.ndarray:
        """The lining of the mouth stays behind the skin of cheeks and chin: returns the points moved back."""
        t, x = tree(x, tri[~inner[tri].any(1)].tolist()), x.copy()
        for _ in range(3):
            back = np.zeros((len(x), 1))
            for i in np.flatnonzero(inner):
                hit, n, _, d = t.ray_cast(Vector(x[i]), Vector((0, 1, 0)), .015)
                if hit is not None and n.y < 0:
                    back[i] = d + .002
            if not back.any():
                break
            wide = lap(back, e, 3)
            x[:, 1] += np.where(inner, np.maximum(back[:, 0], wide[:, 0]), 0)
        return x

    def over_the_lip(self, y, root, moved, skin, d, least: float) -> np.ndarray:
        """A moustache hangs over the mouth and would hide it when it opens: its locks draw up as far as the lip they grow above, but keep the
        share `least` of their length. In speech they would else jump with every syllable."""
        slit = (self.v[self.at["helper-upper-teeth"]][:, 2].min() + self.v[self.at["helper-lower-teeth"]][:, 2].max()) / 2
        half = np.ptp(self.v[self.at["helper-upper-teeth"]][:, 0]) / 2
        if not slit + .001 < root[2] < slit + .03 or abs(root[0]) > half + .008:
            return moved
        lip = (abs(skin[:, 0] - root[0]) < .006) & (abs(skin[:, 2] - slit - .006) < .006) & (skin[:, 1] < root[1] + .015)
        if not lip.any() or d[lip, 2].max() - d[(abs(skin[:, 0] - root[0]) < .006) & (abs(skin[:, 2] - slit + .008) < .006), 2].min(initial=0) < .003:
            return moved                                       # the lips stay together here
        edge = (skin[lip, 2] + d[lip, 2]).min() - .001
        at = (y + moved)[np.linalg.norm(y - root, axis=1).argmin()]
        low = (y + moved)[:, 2].min()
        if low >= edge:
            return moved
        share = np.clip((at[2] - edge) / max(at[2] - low, 1e-6), least, 1)
        return moved - (1 - share) * (y + moved - at)

    @staticmethod
    def before(cloth, was, now, away) -> np.ndarray:
        """How far a lock has to come forward to lie on the clothes it lay on before, instead of slipping into the collar."""
        out, front = np.zeros(len(now)), Vector((0, -1, 0))
        for i in np.argsort(away):
            if cloth.ray_cast(Vector(was[i]), front, .06)[0] is None:
                hit, _, _, d = cloth.ray_cast(Vector(now[i]), front, .06)
                out[i] = 0 if hit is None or d > .035 else d + .003    # deeper: that is no collar, the lock is beside a cloak
        by = np.argsort(away)
        out[by] = np.maximum.accumulate(out[by])                # what hangs below a pushed place comes along
        return out

    def pressed(self, cloth, tri, was, now, count: int) -> np.ndarray:
        """How far the clothes have to go back for a chin that would slip behind them (the neck below it may). A brow does slip under the brim of a
        hood; only cloth that lies on it gives way."""
        out, front = np.zeros(count), Vector((0, -1, 0))
        chin = was[:, 1] < self.v[self.at["helper-lower-teeth"]][:, 1].min() + CHIN
        mouth = self.v[self.at["helper-upper-teeth"]][:, 2].max()
        for i in np.flatnonzero(chin & (np.linalg.norm(now - was, axis=1) > MOVED)):
            hit, _, k, d = cloth.ray_cast(Vector(now[i]), front, .035)
            if hit is not None and (d < TIGHT or was[i, 2] < mouth) and cloth.ray_cast(Vector(was[i]), front, .06)[0] is None:
                out[tri[k]] = np.maximum(out[tri[k]], d + .002)
        return out

    def slid(self, cloth, was, now, x, worn, e) -> np.ndarray:
        """Recipe `neckline` "slides": the front edge of a wide shirt goes down over the chest where the chin would slip behind it, and the cloth
        below it closes up. Pushed back like a collar it would sink into the chest, and the skin there showed as a dark notch. The way depends
        on the place from the front alone, smoothly, so that no layer or seam opens."""
        out, front, reach, side, cell = np.zeros_like(x), Vector((0, -1, 0)), .11, .045, .004
        far = self.v[self.at["helper-lower-teeth"]][:, 1]
        on = np.flatnonzero(worn & (x[:, 1] < far.max() + .02) & (x[:, 2] > now[:, 2].min() - .30))
        xs, zs = np.arange(-.16, .161, cell), np.arange(now[:, 2].min() - .30, now[:, 2].max(), cell)
        deep = np.array([[(lambda h: h[1] if h is not None else np.nan)(cloth.ray_cast(Vector((a, -.6, b)), Vector((0, 1, 0)), .6 + float(far.max()))[0]) for b in zs] for a in xs])
        seen = np.isfinite(deep)
        top = gaussian_filter1d(np.array([zs[np.flatnonzero(c)[-1]] if c.any() else zs[0] for c in seen]), 3)
        for k in range(len(xs)):                                   # above the edge the depth goes on as it was there
            ok = np.flatnonzero(seen[k])
            deep[k] = np.interp(zs, zs[ok], deep[k][ok]) if len(ok) else 0
        deep = gaussian_filter(deep, 2)
        chin = was[:, 1] < far.min() + CHIN
        need = []
        for i in np.flatnonzero(chin & (np.linalg.norm(now - was, axis=1) > MOVED)):
            if cloth.ray_cast(Vector(now[i]), front, .06)[0] is not None and cloth.ray_cast(Vector(was[i]), front, .06)[0] is None:
                need.append((now[i, 0], np.interp(now[i, 0], xs, top) - now[i, 2] + cell))
        need = np.array([q for q in need if q[1] > 0]).reshape(-1, 2)
        if len(need):
            ax, z = x[on, 0], x[on, 2]
            low = (need[:, 1] * np.exp(-((need[:, 0] - ax[:, None]) / side) ** 2)).max(1) * (1 - ((np.interp(ax, xs, top) - z) / reach).clip(0, 1)) ** 2
            at = lambda b: map_coordinates(deep, [(ax - xs[0]) / cell, (b - zs[0]) / cell], order=1, mode="nearest")
            out[on] = np.c_[0 * ax, at(z - low) - at(z) - .12 * low, -low]                  # (a little off the skin)
            flat = np.zeros((len(x), 1))
            flat[on, 0] = ss(.1 * low.max(), .4 * low.max(), low)
            out += lap(flat, e, 4) * (lap(x + out, e, 40) - x - out) * worn[:, None]       # a crumpled fold that the chin hid is ironed
        return out

    # ---- onto a glb
    def onto(self, path: Path, mouth: bool) -> None:
        G = Glb(path)
        kind = self.rec.get("moving_face", True)
        names = [n for n in KINDS["speaks" if kind is True else kind] if n not in G.shapes and (mouth or n not in SPEECH)]
        if not names:
            return print(path.name, "has its face already")
        turn = lambda x: np.c_[x[:, 0], -x[:, 2], x[:, 1]].astype(float)
        back = lambda x: np.c_[x[:, 0], x[:, 2], -x[:, 1]].astype("<f4")
        size_ = self.P.stature                                  # the exporter has it in the places; here everything is in skeleton space
        v, n, f = turn(G.a["POSITION"]) / size_, turn(G.a["NORMAL"]), G.f
        _, one, same = np.unique((v * 1e5).round().astype(np.int64), axis=0, return_index=True, return_inverse=True)
        same = same.ravel()
        x, g = v[one], same[f]                                 # one vertex per place
        e = np.unique(np.sort(np.concatenate([g[:, [0, 1]], g[:, [1, 2]], g[:, [2, 0]]]), 1), axis=0)
        e = e[e[:, 0] != e[:, 1]]
        _, part = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(x),) * 2), False)
        low = self.P.head["neck_01"][2] - .06
        high = np.flatnonzero(x[:, 2] > low)
        size = np.bincount(part)
        # the skin is the largest part that reaches the crown
        crown = high[(x[high, 2] > self.v[:, 2].max() - .10)]
        skin = max(set(part[crown]), key=lambda k: size[k])
        ids = np.flatnonzero((part == skin) & (x[:, 2] > low))
        nx = smooth_normals(x, g, len(x))
        lost = self.carried(x[ids], nx[ids])
        at = -np.ones(len(x), int)
        at[ids] = np.arange(len(ids))
        se = at[e]
        se = se[(se >= 0).all(1)]
        fade = ss(low, low + .05, x[ids, 2])[:, None]
        mine = at[g]
        mine = mine[(mine >= 0).all(1)]
        inner = self.inside(x[ids], mine)
        eyes = {part[(np.linalg.norm(x - self.eye[s], axis=1) + 9.0 * (part == skin)).argmin()] for s in "lr"}
        lash = np.concatenate([self.at[f"helper-{s}-eyelashes-{k}"] for s in "lr" for k in (1, 2)])
        teeth = in_the_mouth(G, self.patch)                                 # of a face that moves already
        strands = [k for k in np.unique(part[high]) if k != skin and k not in eyes and size[k] < 60 and x[part == k][:, 2].min() > low - .05 and not teeth[one[part == k][0]]]
        members = {k: np.flatnonzero(part == k) for k in strands}
        onto_skin, onto_lash = cKDTree(x[ids]), cKDTree(self.v[lash])
        worn = (part != skin) & ~np.isin(part, [*strands, *eyes]) & ~teeth[one]
        collar = g[worn[g].all(1) & (x[g][:, :, 2].max(1) > low - .20)]
        cloth = tree(x, collar.tolist())
        G_shapes, moved = {}, {}
        if self.rec.get("masked"):
            far = np.min([np.linalg.norm(x[ids] - self.eye[s], axis=1) / self.eye_r[s] for s in "lr"], axis=0)
            fade = fade * (1 - ss(*HOLE, far))[:, None]
        for name in names:
            d = lap(lost[name], se, 2) * fade
            d = self.kept_in(self.off_the_eyes(x[ids] + d), inner, mine, se) - x[ids]
            full = np.zeros_like(x)
            full[ids] = d
            nd = np.zeros_like(x)
            nd[ids] = (smooth_normals(x + full, g, len(x)) - nx)[ids]
            strand_n = {}
            for k in strands:
                m = members[k]
                y = x[m]
                far_skin, i = onto_skin.query(y)
                r = m[far_skin.argmin()]                       # where it grows
                if far_skin.min() > .012:
                    continue
                far_lash, _ = onto_lash.query(x[r])
                is_lash = len(m) <= 8 and far_lash < .0035 and min(abs(np.linalg.norm(x[r] - self.eye[s]) - self.eye_r[s]) for s in "lr") < .006
                if is_lash:
                    _, i = onto_lash.query(x[r], 6)
                    a, b = self.v[lash[i]], (self.v + self.moves[name])[lash[i]]
                else:
                    i = onto_skin.query_ball_point(x[r], .011)
                    i = i if len(i) >= 6 else onto_skin.query(x[r], 6)[1]
                    a, b = x[ids[i]], x[ids[i]] + d[i]
                if np.abs(b - a).max() < MOVED:
                    continue
                w = np.exp(-(np.linalg.norm(a - x[r], axis=1) / .006) ** 2) + 1e-6
                R, ca, cb = rigid(a, b, w)
                away = np.linalg.norm(y - x[r], axis=1)
                if is_lash or away.max() < LONG:
                    full[m] = (y - ca) @ R.T + cb - y
                elif y[:, 2].max() > min(c[2] for c in self.eye.values()) + .012:          # hair of the head hangs from the scalp: the face only nudges it
                    _, i = onto_skin.query(y, 4)
                    full[m] = d[i].mean(1) * (1 - ss(.004, .02, far_skin))[:, None]
                    continue
                else:                                          # a lock of the beard hangs from the jaw, and its end lies on the chest already
                    R = little(R, HANGS)
                    full[m] = (y - x[r]) @ R.T + x[r] - y + w @ (b - a) / w.sum() * (1 - .55 * ss(0, .07, away))[:, None]
                    out = self.before(cloth, y, y + full[m], away)
                    full[m, 1] -= np.minimum(out, SPRING) if name in SPEECH else out
                strand_n[k] = R
                if name != "blink" and not is_lash:
                    full[m] = self.over_the_lip(y, x[r], full[m], x[ids], d, SAYING if name in SPEECH else DRAWN)
            slides = self.rec.get("neckline") == "slides"
            pressed = np.zeros(len(x)) if slides else self.pressed(cloth, collar, x[ids], x[ids] + d, len(x))
            if slides:
                went = self.slid(cloth, x[ids], x[ids] + d, x, worn, e)
                full += went
                m = np.flatnonzero(np.linalg.norm(went, axis=1) > MOVED)
                nd[m] = (smooth_normals(x + full, g, len(x)) - nx)[m]
            elif pressed.any():                                # the chin sinks onto the collar, which gives way
                full[:, 1] += np.where(worn, np.maximum(pressed, lap(pressed[:, None], e, 3)[:, 0]), 0)
            still = np.linalg.norm(full, axis=1) < MOVED
            full[still] = 0
            nn = nd[same]
            for k, R in strand_n.items():
                m = np.flatnonzero(part[same] == k)
                nn[m] = n[m] @ R.T - n[m]
            nn[np.linalg.norm(nn, axis=1) < .02] = 0
            G_shapes[name] = (full[same], nn)
            moved[name] = (int((~still).sum()), round(float(np.linalg.norm(full, axis=1).max()) * 1000, 1), len(strand_n), round(float(pressed.max()) * 1000, 1))
        if teeth.any():
            jaw = teeth & (np.linalg.norm(G.shapes["scream"][0], axis=1) > MOVED)
            for name, (p, q) in G_shapes.items():
                if self.jaw(name) is not None:
                    R, ca, cb = self.jaw(name)
                    p[jaw], q[jaw] = (v[jaw] - ca) @ R.T + cb - v[jaw], n[jaw] @ R.T - n[jaw]
        elif mouth and not self.rec.get("masked"):
            self.mouth(G, G_shapes, ids[0], one, back, size_)
        for name, (p, q) in G_shapes.items():
            G.shapes[name] = (back(p * size_), back(q))
        G.write(path)
        print(path.name, "shapes", {k: dict(zip(("places", "mm", "strands", "collar_mm"), m)) for k, m in moved.items()}, "vertices", len(G.a["POSITION"]), "triangles", len(G.f), path.stat().st_size)

    # ---- teeth, gums, tongue
    def jaw(self, name: str) -> tuple | None:
        """The turn and the move of the lower jaw in a movement, or None where it keeps still."""
        low = self.at["helper-lower-teeth"]
        d = self.moves[name][low]
        return rigid(self.v[low], self.v[low] + d, np.ones(len(low))) if np.abs(d).max() > MOVED else None

    def mouth(self, G: Glb, shapes: dict, ref: int, one, back, size_: float) -> None:
        R, V, F, U, N, jaw = np.random.default_rng(self.rec.get("seed", 3) + 31), [], [], [], [], []

        def add(v, f, uv, nrm, low) -> None:
            a = len(V)
            V.extend(v)
            N.extend(nrm)
            U.extend(uv)
            jaw.extend([low] * len(v))
            F.extend([[a + i for i in q] for q in f])
        bad = {"missing": 3, "crooked": 1.0, "plain": False, **self.rec.get("teeth", {})}
        plain = bad["plain"]                                          # deep in a big beard: front teeth only, no tongue, half the vertices
        for low, g in ((0, "helper-upper-teeth"), (1, "helper-lower-teeth")):
            p = self.v[self.at[g]]
            half, front, rear = np.ptp(p[:, 0]) / 2 * .86, p[:, 1].min(), p[:, 1].max()
            edge = p[:, 2].min() if not low else p[:, 2].max()       # the biting edge
            edge -= .0 if low else .0022
            s = 1 if not low else -1                                  # from the biting edge to the gum
            depth = (rear - front) * .88
            arc = lambda t: np.array([half * math.sin(t), front + .0015 + depth * (1 - math.cos(t)), 0.0])
            ts = np.linspace(-1.42, 1.42, 400)
            run = np.r_[0, np.cumsum(np.linalg.norm(np.diff([arc(t) for t in ts], axis=0), axis=1))]
            widths = np.array([8.5, 6.6, 7.6, 7.0, 6.8, 9.8, 9.5] if not low else [5.4, 5.9, 6.8, 7.0, 7.1, 10.5, 10.0])
            heights = np.array([10.0, 8.8, 10.2, 8.2, 7.6, 7.0, 6.5] if not low else [8.6, 8.9, 10.2, 8.2, 7.6, 7.0, 6.5]) / 1000 * .92
            scale = run[-1] / (2 * widths.sum())
            gone = set(map(tuple, R.permutation([(a, b) for a in (-1, 1) for b in range(1, 6)])[: R.integers(0, bad["missing"] + 1)].tolist()))
            for side in (-1, 1):
                pos = run[-1] / 2
                for k, w in enumerate(widths * scale):
                    mid = pos + side * w / 2
                    pos += side * w
                    if (side, k) in gone or plain and k > 4:
                        continue
                    t = np.interp(mid, run, ts)
                    c = arc(t)
                    tan = unit(arc(t + .02) - arc(t - .02))
                    out = np.cross([0, 0, 1.0], tan)
                    out = out if out @ (c - [0, rear, 0]) > 0 else -out
                    tilt = R.normal(0, .07, 2) * bad["crooked"]
                    tan = unit(tan + [0, 0, tilt[0]] + out * tilt[1] * 1.5)
                    up = unit(np.array([0, 0, s * 1.0]) + tan * R.normal(0, .05) * bad["crooked"] - out * .10)
                    h, deep = heights[k] * R.uniform(.86, 1.02), (.0032 if k < 3 else .0055)
                    base = np.array([c[0], c[1], edge + s * R.uniform(-.0002, .0009) * bad["crooked"]]) + out * R.normal(0, .0004) * bad["crooked"]
                    rows = ((0, .80, .45), (.18, .94, .85), (.62, 1.0, 1.0), (1.0, .74, .95))
                    prof = np.array([(-1, .15), (-.72, .85), (0, 1.0), (.72, .85), (1, .15), (.6, -.8), (-.6, -.8)])
                    if plain:
                        rows, prof = (rows[0], rows[2], rows[3]), prof[[0, 1, 3, 4]]
                    v, uv, nr = [], [], []
                    u0, shade = R.random(), R.random()
                    for y, wide, thick in rows:
                        for a, b in prof:
                            v.append(base + up * h * y + tan * a * w * .485 * wide + out * b * deep * .5 * thick)
                            nr.append(unit(out * b + tan * a * .8 - up * (.5 if y == 0 else 0)))
                            uv.append(mouth_uv(self.patch, "tooth", (u0 + a * .06) % 1, y * .9 + .05, shade))
                    m = len(prof)
                    f = [(r * m + i, r * m + (i + 1) % m, (r + 1) * m + (i + 1) % m, (r + 1) * m + i) for r in range(len(rows) - 1) for i in range(m)]
                    f += [(0, i, i + 1) for i in range(1, m - 1)]
                    add(v, f, uv, nr, low)
            # the gum: a band over the roots
            v, uv, nr = [], [], []
            tt = np.linspace(-1.42, 1.42, 13 if plain else 25)
            for i, t in enumerate(tt):
                c, tan = arc(t), unit(arc(t + .02) - arc(t - .02))
                out = np.cross([0, 0, 1.0], tan)
                out = out if out @ (c - [0, rear, 0]) > 0 else -out
                for y, o in ((.0066 + .0009 * (i % 2), .0010), (.0092, .0030), (.0135, .0034), (.0135, -.0060), (.0078, -.0044)):
                    v.append(np.array([c[0], c[1], edge + s * y]) + out * o)
                    nr.append(unit(out * (1 if o > 0 else -1) - np.array([0, 0, s * .4])))
                    uv.append(mouth_uv(self.patch, "gum", i / (len(tt) - 1), min(1, y / .0135)))
            add(v, [(i * 5 + a, i * 5 + a + 1, i * 5 + a + 6, i * 5 + a + 5) for i in range(len(tt) - 1) for a in range(4)], uv, nr, low)
        if not plain:
            ton = self.at["helper-tongue"]
            ix = {i: k for k, i in enumerate(ton)}
            faces_ = [[ix[i] for i in q] for q, g in zip(load_obj()[2], load_obj()[4]) if g == "helper-tongue"]
            p = self.v[ton] - [0, 0, .001]
            c, r = p.mean(0), np.ptp(p, 0) + 1e-9
            tri = np.array([t for q in faces_ for t in split(q)])
            add(p, faces_, [mouth_uv(self.patch, "tongue", .5 + (a[0] - c[0]) / r[0] * .9, .5 + (a[1] - c[1]) / r[1] * .9) for a in p], smooth_normals(p, tri, len(p)), 2)
        V, N, U, jaw = np.array(V), unit(np.array(N, float)), np.array(U), np.array(jaw)
        tri = np.array([t for q in F for t in split(q)])
        fn = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]])
        wrong = (fn * N[tri].mean(1)).sum(1) < 0
        tri[wrong] = tri[wrong][:, ::-1]
        old = len(G.a["POSITION"])
        like = np.full(len(V), one[ref])
        for k in G.a:
            G.a[k] = np.concatenate([G.a[k], G.a[k][like]])
        G.a["POSITION"][old:], G.a["NORMAL"][old:] = back(V * size_), back(N)
        G.a["TEXCOORD_0"][old:] = np.c_[U[:, 0], 1 - U[:, 1]]
        head = [b["name"] if "name" in b else "" for b in G.j["nodes"]].index("Head")
        G.a["JOINTS_0"][old:], G.a["WEIGHTS_0"][old:] = 0, 0
        G.a["JOINTS_0"][old:, 0], G.a["WEIGHTS_0"][old:, 0] = G.j["skins"][0]["joints"].index(head), 1
        G.a["TEXCOORD_1"][old:] = [(1 + .5) / 16, 0.0]
        G.f = np.concatenate([G.f, tri + old])
        for k, (a, b) in G.shapes.items():
            G.shapes[k] = tuple(np.concatenate([y, np.zeros((len(V), 3), "<f4")]) for y in (a, b))
        for name, (a, b) in shapes.items():
            d, nd = np.zeros_like(V), np.zeros_like(V)
            if self.jaw(name) is not None:
                R_, ca, cb = self.jaw(name)
                m = jaw >= 1
                d[m], nd[m] = (V[m] - ca) @ R_.T + cb - V[m], N[m] @ R_.T - N[m]
            shapes[name] = (np.concatenate([a, d]), np.concatenate([b, nd]))
        print("mouth", len(tri), "triangles")


def in_the_mouth(G: Glb, at: tuple) -> np.ndarray:
    """Which vertices of a glb are teeth, gums or tongue: they take their colours from the mouth's patch."""
    x, y, s = at
    u = G.a["TEXCOORD_0"]
    return (abs(u[:, 0] - x - s / 2) < s / 2) & (abs(1 - u[:, 1] - y - s / 2) < s / 2) & bool(G.shapes.keys() & MOVES.keys())


def lids(face: Face, path: Path) -> tuple | None:
    """The skin that lies folded over the open eye: its triangles in the texture, how much each shows only once the lids are shut, and the triangles
    of the open skin round the eye. None for who never shuts them."""
    G = Glb(path)
    if "blink" not in G.shapes:
        return None
    turn = lambda x: np.c_[x[:, 0], -x[:, 2], x[:, 1]] / face.P.stature
    v, uv, T = turn(G.a["POSITION"]), G.a["TEXCOORD_0"], G.f
    shut = v + turn(G.shapes["blink"][0])
    area = lambda x: np.linalg.norm(np.cross(x[T[:, 1]] - x[T[:, 0]], x[T[:, 2]] - x[T[:, 0]]), axis=1)
    grown = area(shut) / np.maximum(area(v), 1e-9)
    c = v[T].mean(1)
    far = np.min([np.linalg.norm(c - face.eye[s], axis=1) / face.eye_r[s] for s in "lr"], axis=0)
    skin = uv[T].mean(1)[:, 1] > .115                          # the strip above the atlas is eyes, lashes and brows
    lid, ring = skin & (far < 1.45) & (grown > 1.2), skin & (far > 1.7) & (far < 2.6)
    return uv[T[lid]], ss(1.2, 2.0, grown[lid]), uv[T[ring]]


def lighten(a: np.ndarray, kind: str, lid: tuple) -> None:
    """The baker found the folded skin in the dark and the skin shader inks what is dark, so shut lids had black blotches. Texture rows from the top."""
    from PIL import Image, ImageDraw, ImageFilter
    S = a.shape[0]
    tri, w, ring = lid
    x0, y0 = np.maximum((tri.min((0, 1)) * S).astype(int) - 24, 0)
    x1, y1 = np.minimum((tri.max((0, 1)) * S).astype(int) + 24, S)
    im = Image.new("L", (int(x1 - x0), int(y1 - y0)))
    draw = ImageDraw.Draw(im)
    for t, k in sorted(zip(tri.tolist(), w.tolist()), key=lambda q: q[1]):
        draw.polygon([(x * S - x0, y * S - y0) for x, y in t], fill=round(k * 255))
    m = np.asarray(im.filter(ImageFilter.MaxFilter(3 if S < 4096 else 5)).filter(ImageFilter.GaussianBlur(S / 1400)), float) / 255
    q = a[y0:y1, x0:x1]
    if kind == "ao":
        q[:] = np.maximum(q, q + (LID_AO - q.astype(float)) * m)
        return
    at = (ring.mean(1) * S).astype(int)
    skin = np.median(a[at[:, 1], at[:, 0], :3].mean(1))
    soft = np.asarray(Image.fromarray(q[:, :, :3]).convert("L").filter(ImageFilter.GaussianBlur(S / 340)), float)
    q[:, :, :3] = (q[:, :, :3] * (1 + m * (np.clip(skin * .9 / np.maximum(soft, 1), 1, 3) - 1))[:, :, None]).clip(0, 255)


def patch(rec: dict, lid: tuple | None) -> None:
    """The mouth's colours in textures that were painted before strips.py had them, and lids that can be seen shut."""
    from PIL import Image

    at = mouth_at(rec)
    stem = str(ROOT / "assets/forged/characters/{0}/{0}".format(wearer(rec))) + "_"
    a = np.array(Image.open(stem + "albedo.webp"))[::-1]
    b = a.copy()
    mouth_patch(b, "albedo", at)
    if np.abs(a.astype(int) - b)[a != b].sum() < 6 * at[2] ** 2 * a.size:
        return                                                  # done before: a .webp loses a little each time it is saved
    for n, kw in (("albedo.webp", {"quality": 95, "method": 2, "exact": True, "alpha_quality": 100}), ("normal.webp", {"quality": 95, "method": 2}), ("rough.png", {}), ("ao.png", {}), ("mask.png", {})):
        kind = n.split(".")[0]
        a = np.array(picture(stem + n))[::-1].copy()
        mouth_patch(a, kind, at)
        a = a[::-1].copy()
        if lid is not None and kind in ("ao", "albedo"):
            lighten(a, kind, lid)
        to = stored(stem + n)
        if to.endswith(".webp") and n.endswith(".png"):
            a, kw = np.dstack([a] * 3) if a.ndim == 2 else a, {"lossless": True, "quality": 100, "method": 4, "exact": True}
        Image.fromarray(a).save(to, **kw)


if __name__ == "__main__":
    rec_ = recipe(sys.argv[1])
    face = Face(rec_)
    base_ = str(ROOT / "assets/forged/characters/{0}/{0}".format(rec_["id"]))
    face.onto(Path(base_ + ".glb"), True)
    face.onto(Path(base_ + "_light.glb"), False)
    if "face_of" not in rec_:
        patch(rec_, lids(face, Path(base_ + ".glb")))
