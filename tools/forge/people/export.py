"""Step 8: textures, material and the two glbs of a person: `<id>.glb` (close up) and `<id>_light.glb` (from 7 m on; wounds and cuts are made in it).

One surface, the library's 65 bones, UV2.x the segment, stump caps where a body can be cut (not on children: recipe "caps": false), COLOR_0 the
share of the two dyes (film_skin's cloth_a and cloth_b). Long skirts get the blend shapes of bend.py. `python3 export.py <id> [mesh]`: `mesh` leaves the textures as they are.
"""
import struct
import sys

from base import *

import bmesh
from scipy.spatial import cKDTree

import poses
import mantle
from gear import BONE_SEGMENT
from bent_normals import bent_normals
from slim import slim

sys.path.insert(0, str(HERE.parent))
import forge_common as fc  # noqa: E402
from stored import stored  # noqa: E402

CUTS = ((0, 1), (0, 3), (0, 6), (3, 4), (4, 5), (6, 7), (7, 8), (0, 2), (2, 9), (2, 11), (9, 10), (11, 12))
UPRIGHT = {(0, 1), (0, 2), (2, 9), (2, 11), (9, 10), (11, 12)}
LIGHT = {"body": .22, "extras": .20, "dress": .26, "apron": .30, "hood": .24, "wrap": .28, "kerchief": .24, "wrap_l": .3, "wrap_r": .3, "shoe": .35, "belt": .4, "tail": .5, "gear": .5, "rope": .5, "fleece": .22, "straw": .34}
STEM = "assets/forged/characters/{0}/{0}"


def textures(rec: dict) -> None:
    from PIL import Image
    pid = rec["id"]
    d = np.load(WORK / pid / "tex.npz")
    out = str(ROOT / STEM.format(pid)) + "_"
    os.makedirs(os.path.dirname(out), exist_ok=True)
    f = lambda a: a[::-1]
    S = d["A"].shape[0]
    half = lambda a: a.reshape(S // 2, 2, S // 2, 2, *a.shape[2:]).mean((1, 3)).astype(np.uint8)
    Image.fromarray(f(np.dstack([d["A"], d["AL"]]))).save(out + "albedo.webp", quality=95, method=2, exact=True, alpha_quality=100)
    Image.fromarray(f(d["N"])).save(out + "normal.webp", quality=95, method=2)
    R, iron = d["R"], iron_map(d)
    fire = d["G"] if "G" in d.files and d["G"].any() else None
    for n, a in (("rough", R if iron is None and fire is None else np.dstack([R, 0 * R if iron is None else iron, R if fire is None else fire])), ("ao", d["O"]), ("mask", d["M"])):
        Image.fromarray(f(half(a))).save(f"{out}{n}.png")


def iron_map(d):
    """Where the body wears iron: the green channel of the roughness map, as in tools/forge/iron_map.py; None without any."""
    return d["I"] if "I" in d.files and d["I"].any() else None


def has_fire(d) -> bool:
    """Whether fire glows anywhere in the body's hide: the blue channel of the roughness map, above 0.02."""
    return "G" in d.files and bool((d["G"] > 0.02 * 255).any())


def settings(rec: dict) -> None:
    """Material and import settings, taken from the first film villager."""
    pid, like, own = rec["id"], "en_villager_film", wearer(rec) == rec["id"]
    iron = {} if not own or iron_map(np.load(WORK / pid / "tex.npz")) is None else {"iron_amount": 1.0}
    fire = {} if not own or not has_fire(np.load(WORK / pid / "tex.npz")) else {"ember_amount": 1.0}
    mats = ROOT / "assets/forged/materials/characters"
    for name, dyes in ({"": {}, **rec.get("dyes", {})} if own else {}).items():
        t = (mats / f"mat_{like}_skin.tres").read_text(encoding="utf-8").replace(like, pid)
        full = f"mat_{pid}{'_' + name if name else ''}_skin"
        t = t.replace(f'resource_name = "mat_{pid}_skin"', f'resource_name = "{full}"')
        for k, c in {**iron, **fire, **rec.get("material", {}), **dyes}.items():
            v = c if isinstance(c, (int, float)) else "Color(%s, 1)" % ", ".join("%.4f" % x for x in c)
            t = "\n".join(q for q in t.split("\n") if not q.startswith(f"shader_parameter/{k} ="))
            t = t.rstrip("\n") + f"\nshader_parameter/{k} = {v}\n"
        (mats / f"{full}.tres").write_text(t, encoding="utf-8", newline="\n")
    src, dst = str(ROOT / STEM.format(like)), str(ROOT / STEM.format(pid))
    for end in (".glb", "_light.glb", *(("_albedo.webp", "_normal.webp", "_rough.png", "_ao.png", "_mask.png") if own else ())):
        to = Path(dst + end + ".import")
        if stored(to).exists():
            continue
        text = stored(Path(src + end + ".import")).read_text(encoding="utf-8").replace(like, pid).replace(f"mat_{pid}_skin", f"mat_{wearer(rec)}_skin")
        head, params = text.split("[params]", 1)                   # Godot gives it an id and a path of its own
        keep = [q for q in head.split("\n") if q.startswith(("importer", "type="))]
        to.write_text("[remap]\n\n" + "\n".join(keep) + "\n\n[params]" + params, encoding="utf-8", newline="\n")


class Export:
    def __init__(self, rec: dict, light: bool) -> None:
        self.rec, self.light = rec, light
        self.pid = rec["id"]
        P = self.P = Person(recipe(wearer(rec)))              # another face has the wearer's bones
        self.arm = P.arm
        self.wearer = wearer(rec)
        with bpy.data.libraries.load(str(WORK / self.pid / "all.blend")) as (src, dst):
            dst.objects = list(src.objects)
        self.lo = {}
        for o in dst.objects:
            if o and o.type == "MESH" and o.get("hi", 1) == 0:
                bpy.context.collection.objects.link(o)
                self.lo[o["part"]] = o
        for o in list(bpy.data.objects):
            if o.type == "MESH" and o.name not in {q.name for q in self.lo.values()}:
                bpy.data.objects.remove(o)
        self.kind = {g["name"]: g["kind"] for g in rec["garments"]}
        H = P.head
        body = co(self.lo["body"])
        own = np.array([x.value for x in self.lo["body"].data.attributes["own2"].data])
        inner = body[(abs(body[:, 0]) < .014) & (own > .6) & (own < 1.0)]
        self.Z = {"neck": P.z(1.532), "waist": H["spine_01"][2], "hip": float(inner[:, 2].min()) - .05 if len(inner) else P.z(.83), "knee": H["calf_l"][2]}
        self.X = {"sh": H["upperarm_l"][0] + .025, "el": H["lowerarm_l"][0], "wr": H["hand_l"][0]}

    def segment(self, p) -> int:
        x, z, Z, X = p[0], p[2], self.Z, self.X
        ax, left = abs(x), x > 0
        if z >= Z["neck"] and ax < X["sh"]:
            return 1
        if ax >= X["sh"] and z > Z["waist"] + .1:
            return (3 if ax < X["el"] else 4 if ax < X["wr"] else 5) + (0 if left else 3)
        if z >= Z["waist"]:
            return 0
        if z >= Z["hip"]:
            return 2
        return (9 if z >= Z["knee"] else 10) + (0 if left else 2)

    def part_segment(self, n, p, own) -> int:
        """Loose things belong to what carries them, wherever they hang."""
        k = "wrap" if n == "fleece" else self.kind.get(n, n.split("_")[0])
        if n == "extras":                     # a braid on the back stays with the torso
            return 1 if p[2] > self.Z["neck"] - .02 else 0
        if k in ("tail", "belt"):
            return 2
        if k == "gear":                       # a stiff piece goes where its bone goes
            return BONE_SEGMENT[self.lo[n]["bone"]]
        s = self.segment(p)
        if k in ("hood", "wrap", "strap", "rope") and s not in (0, 2):
            return 0
        if k == "wrap" and s == 2 and self.P.z(1.0) < p[2]:
            return 0
        if k == "apron" and s > 2:
            return 9 if p[0] > 0 else 11
        if k == "kerchief" and s not in (0, 1):
            return 0
        return s

    def caps(self, bm, S, uv0, uv2) -> None:
        dv = bm.verts.layers.deform.active
        pairs, centre = {}, {}
        for e in bm.edges:
            if len(e.link_faces) == 2:
                q = tuple(sorted((S[e.link_faces[0]], S[e.link_faces[1]])))
                if q[0] != q[1]:
                    pairs.setdefault(q, []).append(e)
        if set(pairs) != set(CUTS):
            raise SystemExit(f"cuts differ: {sorted(set(pairs) ^ set(CUTS))}")
        old = {lp.vert: lp[uv0].uv.copy() for f in bm.faces for lp in f.loops}
        for f in bm.faces:
            centre.setdefault(S[f], []).append(f.calc_center_median())
        centre = {k: sum(v, Vector()) / len(v) for k, v in centre.items()}
        for (a, c), es in sorted(pairs.items()):
            adj = {}
            for e in es:
                for v, w in ((e.verts[0], e.verts[1]), (e.verts[1], e.verts[0])):
                    adj.setdefault(v, []).append(w)
            left, loops = set(adj), []
            while left:
                r = [left.pop()]
                while True:
                    nx = [w for w in adj[r[-1]] if w in left]
                    if not nx:
                        break
                    left.discard(nx[0])
                    r.append(nx[0])
                loops.append(r)
            ring = max(loops, key=len)
            for own, other in ((a, c), (c, a)):
                d = centre[other] - centre[own]
                out = Vector((0, 0, math.copysign(1, d.z))) if (a, c) in UPRIGHT else Vector((math.copysign(1, d.x), 0, 0))
                ro = ring[::max(1, len(ring) // 24)]
                ct = sum((v.co for v in ro), Vector()) / len(ro)
                area = Vector()
                for i in range(len(ro)):
                    area += (ro[i].co - ct).cross(ro[(i + 1) % len(ro)].co - ct)
                if area.dot(out) < 0:
                    ro = ro[::-1]
                nv, mid, acc = [bm.verts.new(v.co) for v in ro], bm.verts.new(ct + out * .008), {}
                for v, w in zip(ro, nv):
                    for g, k in v[dv].items():
                        w[dv][g] = k
                        acc[g] = acc.get(g, 0) + k / len(ro)
                for g, k in acc.items():
                    mid[dv][g] = k
                for i in range(len(nv)):
                    f = bm.faces.new((nv[i], nv[(i + 1) % len(nv)], mid))
                    f.smooth = False
                    for lp in f.loops:
                        lp[uv0].uv = old.get(ro[nv.index(lp.vert)] if lp.vert in nv else ro[0], (0, 0))
                        lp[uv2].uv = ((own + .5) / 16, 1 - (1 + (other + .5) / 16))

    def hems(self, bm) -> None:
        """Open edges are folded in: cloth shows a thickness of a few millimetres instead of a paper edge."""
        u = 1 / self.P.stature
        dv, dup = bm.verts.layers.deform.active, {}
        rim = [e for e in bm.edges if e.is_boundary]
        for v in {v for e in rim for v in e.verts}:
            f = v.link_faces
            mid = sum((q.calc_center_median() for q in f), Vector()) / len(f)
            n = v.normal
            d = mid - v.co
            d = (d - n * d.dot(n))
            d = d.normalized() if d.length > 1e-7 else Vector()
            a, b = bm.verts.new(v.co - n * .0035 * u + d * .0010 * u), bm.verts.new(v.co - n * .0030 * u + d * .013 * u)
            for w in (a, b):
                for g, k in v[dv].items():
                    w[dv][g] = k
            dup[v] = (a, b)
        for e in rim:
            lp = e.link_loops[0]
            v, w = lp.vert, lp.link_loop_next.vert
            tex = {x: {v: lp[x].uv.copy(), w: lp.link_loop_next[x].uv.copy()} for x in bm.loops.layers.uv.values()}
            for q, own in (((w, v, dup[v][0], dup[w][0]), (w, v, v, w)), ((dup[w][0], dup[v][0], dup[v][1], dup[w][1]), (w, v, v, w))):
                try:
                    f = bm.faces.new(q)
                except ValueError:
                    continue
                f.smooth = True
                for l2, src in zip(f.loops, own):
                    for x in tex:
                        l2[x].uv = tex[x][src]

    @staticmethod
    def ride(p, rest, x, tri, turn):
        """Where points that lie on or near the surface `rest` are when it has fallen into `x`."""
        bvh = tree(rest, tri.tolist())
        near = [bvh.find_nearest(Vector(q)) for q in p]
        tr, c = tri[[q[2] for q in near]], np.array([q[0] for q in near])
        A = np.stack([rest[tr[:, k]] for k in range(3)], 1)
        e0, e1, e2 = A[:, 1] - A[:, 0], A[:, 2] - A[:, 0], c - A[:, 0]
        d00, d01, d11, d20, d21 = ((a * b).sum(1) for a, b in ((e0, e0), (e0, e1), (e1, e1), (e2, e0), (e2, e1)))
        den = np.maximum(d00 * d11 - d01 * d01, 1e-14)
        b1, b2 = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
        bary = np.clip(np.stack([1 - b1 - b2, b1, b2], 1), 0, 1)
        bary /= bary.sum(1, keepdims=True)
        e = np.unique(np.sort(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]), 1), axis=0)

        def soft_normals(y):
            n, f = np.zeros_like(y), np.cross(y[tri[:, 1]] - y[tri[:, 0]], y[tri[:, 2]] - y[tri[:, 0]])
            for k in range(3):
                np.add.at(n, tri[:, k], f)
            n = lap(n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12), e, 4)
            return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)

        on = lambda q: (q[tr] * bary[:, :, None]).sum(1)
        n0 = on(soft_normals(rest))
        off = p - c
        h = (off * n0).sum(1)
        flat = off - n0 * h[:, None]                     # sideways: only at the open edges
        return on(x) + on(soft_normals(x)) * h[:, None] + np.einsum("tij,tj->ti", turn, flat)

    def above(self, x, rest, skirt, who, e):
        """An apron stays outside the skirt, as far as it was in the T-pose or 5 mm."""
        if not len(who):
            return x
        u = 1 / self.P.stature

        def height(y, far):
            t, h, n = tree(y, skirt), np.full(len(who), 9.0), np.zeros((len(who), 3))
            for k, i in enumerate(who):
                c, m, _, d = t.find_nearest(Vector(y[i]), far)
                if c is not None:
                    s = (Vector(y[i]) - c).dot(m)
                    if abs(s) > .6 * d:
                        h[k], n[k] = s, m
            return h, n
        least = np.minimum(height(rest, .05 * u)[0], .005 * u)
        x = x.copy()
        for _ in range(3):
            h, n = height(x, .05 * u)
            up = np.zeros_like(x)
            up[who] = n * np.clip(least - h, 0, .05 * u)[:, None]
            x += np.where(np.linalg.norm(up, axis=1)[:, None] > 0, up, lap(up, e, 4))
        return x

    PRESSED = 0.025                                     # metres, below the stole

    def below_the_stole(self) -> None:
        """Presses back what a priest's stole hides of the cloth below it, or its folds come through in a deep stoop. A seam's width stays as it lies.
        Taken away altogether, it left a black gap down to the body beside the stole whenever that swung off. The light body, never seen that
        close and too coarse to be pressed, goes without it."""
        P, u, s = self.P, 1.0 / self.P.stature, self.lo["belt_stole"]
        v, b = co(s), self.lo["body"]
        skin = tree(co(b), [q.vertices[:] for q in b.data.polygons])
        t, low = tree(v, [q.vertices[:] for q in s.data.polygons]), v[:, 2].min() + 0.02 * u
        for k in [*next(e for e in self.rec["gear"] if e["kind"] == "stole")["over"], "belt"]:
            o = self.lo.get(k)
            if o is None:
                continue
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.normal_update()
            gone = []
            for f in bm.faces:
                c = f.calc_center_median()
                free = c.z < P.z(1.40)                     # there it hangs, further up it lies on the shoulders
                if c.z < low or abs(c.x) > 0.17 * u or free and c.y > 0:
                    continue
                n = Vector((0, -1, 0)) if free else f.normal.copy()
                side = Vector((1, 0, 0))
                along = n.cross(side).normalized()
                near = (c + n * 0.0005 * u + (side * a + along * b) * 0.011 * u for a, b in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)))
                if all(t.ray_cast(x, n, (0.16 if free else 0.05) * u)[0] is not None for x in near):
                    gone.append(f)
            if self.light:
                print("below the stole", k, len(gone), "of", len(bm.faces), "faces gone")
                bmesh.ops.delete(bm, geom=gone, context="FACES")
                bm.to_mesh(o.data)
                bm.free()
                continue
            hidden, push = set(gone), np.zeros((len(bm.verts), 3))
            for w in bm.verts:
                if w.link_faces and all(f in hidden for f in w.link_faces):
                    back = Vector((0, 1, 0)) if w.co.z < P.z(1.40) else -w.normal
                    room = skin.ray_cast(w.co, back, 0.06 * u)[3]
                    push[w.index] = np.array(back) * min(self.PRESSED * u, max(0.0, room - 0.004 * u) if room is not None else 1.0)
            deep = np.linalg.norm(push, axis=1) > 0
            soft = lap(push, np.array([[q.index for q in e.verts] for e in bm.edges]), 3)
            for w in bm.verts:
                if deep[w.index]:
                    w.co += Vector(soft[w.index])
            print("below the stole", k, int(deep.sum()), "of", len(bm.verts), "vertices pressed back")
            bm.to_mesh(o.data)
            bm.free()

    def under_cloak(self, dv, v, W, who, Z, cloaks, e) -> None:
        """Sleeves and back of a coat stay below the cloak that fell anew over them."""
        T = np.einsum("vb,bij->vij", W[who], Z["mats"])
        at = np.einsum("vij,vj->vi", T, np.c_[v[who], np.ones(len(who))])[:, :3]
        trunk = np.array([0, float(np.median(at[:, 1])), 0])
        push = np.zeros_like(v)
        for q in cloaks:
            x, tri = Z[q + ".v"], Z[q + ".tris"]
            n = np.cross(x[tri[:, 1]] - x[tri[:, 0]], x[tri[:, 2]] - x[tri[:, 0]])
            out = np.sign((n * ((x[tri].mean(1) - trunk) * [1, 1, 0])).sum())           # which side of the cloak is the outer one
            t, u = tree(x, tri.tolist()), 1 / self.P.stature
            for k, p in enumerate(at):
                c, m, _, far = t.find_nearest(Vector(p), .11 * u)
                if c is None:
                    continue
                s = (Vector(p) - c).dot(m) * out
                if s > -.010 * u and abs(s) > .5 * far:
                    push[who[k]] = -np.array(m) * out * (s + .012 * u)
        must = np.linalg.norm(push, axis=1) > 0
        soft = lap(push, e, 3)
        push[who] = np.where(must[who, None], push[who], soft[who])
        dv[who] += np.einsum("vij,vj->vi", np.linalg.inv(T[:, :3, :3]), push[who])
        print("kept under the cloak", int(must.sum()), "of", len(who))

    def bends(self, B) -> None:
        """Blend shapes: what the bones alone get wrong about the skirt in each pose of bend.py, stored in the T-pose."""
        P, d = self.P, WORK / self.wearer
        g = next(q for q in self.rec["garments"] if q["kind"] == "dress")["name"]
        C = np.load(d / "cloth.npz")
        v, ix = co(B), {n: i for i, n in enumerate(P.names)}
        part = np.zeros(len(v), int)
        B.data.attributes["part"].data.foreach_get("value", part)
        back = {k.index: ix[k.name] for k in B.vertex_groups}
        W = np.zeros((len(v), len(P.names)))
        for q in B.data.vertices:
            for k in q.groups:
                W[q.index, back[k.group]] = k.weight
        W /= W.sum(1, keepdims=True)
        # each vertex of the skirt and of what lies on it rides on the nearest place of the simulated gown
        names = list(self.lo)
        own = part == names.index(g)
        top = np.full(len(v), -1.0)                  # up to where a part hangs free, by vertex
        with np.load(next(d.glob("bend_*.npz"))) as Z:
            for k, n in enumerate(names):
                if n == g or n.split("_")[0] in ("belt", "tail") or n + ".v" in Z:
                    top[part == k] = P.z(1.25) if self.kind.get(n) == "wrap" else float(C["belt"])
        whole = np.isin(part, [k for k, n in enumerate(names) if self.kind.get(n) == "wrap"]) & any(np.load(f)["whole"] for f in d.glob("bend_*.npz") if "whole" in np.load(f))
        ids = np.nonzero(((v[:, 2] < top + .03) | whole) & (~own | (abs(v[:, 0]) < P.x(.45))))[0]
        ed = edges(B)
        at = -np.ones(len(v), int)                   # the skirt's triangles and the loose things' vertices, counted in ids
        at[ids] = np.arange(len(ids))
        skirt = [[int(at[i]) for i in q.vertices] for q in B.data.polygons if all(own[i] and at[i] >= 0 for i in q.vertices)]
        on_it = np.nonzero(~own[ids])[0]
        lay = np.array([[at[a], at[b]] for a, b in ed if at[a] >= 0 and at[b] >= 0 and not own[a]])
        B.shape_key_add(name="Basis")
        for f in sorted(d.glob("bend_*.npz")):
            Z = np.load(f)
            M = np.einsum("vb,bij->vij", W[ids], Z["mats"])
            want = np.zeros((len(ids), 3))
            for q in {names[k] for k in part[ids]}:
                on = q if q + ".v" in Z else g
                m = np.nonzero(part[ids] == names.index(q))[0]
                if "whole" in Z and Z["whole"] and whole[ids[m]].all():      # over the arms the T-pose crushes it: looked up as it hung
                    H = np.einsum("vb,bij->vij", W[ids[m]], C["mats"])
                    hung = np.einsum("vij,vj->vi", H, np.c_[v[ids[m]], np.ones(len(m))])[:, :3]
                    want[m] = self.ride(hung, Z[on + ".start"], Z[on + ".v"], Z[on + ".tris"], M[m][:, :3, :3] @ np.linalg.inv(H[:, :3, :3]))
                    continue
                want[m] = self.ride(v[ids[m]], Z[on + ".rest"], Z[on + ".v"], Z[on + ".tris"], M[m][:, :3, :3])
            if "whole" in Z and Z["whole"]:
                m = np.nonzero(whole[ids])[0]
                want[m] = self.over_the_rim(want[m], f.stem[5:])
            is_ = np.einsum("vij,vj->vi", M, np.c_[v[ids], np.ones(len(ids))])[:, :3]
            want = self.above(want, v[ids], skirt, on_it, lay)
            dv = np.zeros_like(v)
            dv[ids] = np.einsum("vij,vj->vi", np.linalg.inv(M[:, :3, :3]), want - is_)
            free = ss(.03, 0, v[:, 2] - top)
            dv *= (np.maximum(free, whole) if "whole" in Z and Z["whole"] else free)[:, None]
            if "whole" in Z and Z["whole"]:
                self.under_cloak(dv, v, W, np.nonzero(own & (free == 0))[0], Z, [q for q in names if self.kind.get(q) == "wrap" and q + ".v" in Z], ed)
            loose = np.zeros(len(v), bool)
            loose[ids] = part[ids] != names.index(g)
            sm = lap(dv, ed, 2)
            dv[loose] = sm[loose]
            for k, n in enumerate(names):                # what hangs at the belt is stiff and moves in one piece
                if n.startswith("tail_"):
                    dv[part == k] = dv[(part == k) & loose].mean(0) if ((part == k) & loose).any() else 0
            key = B.shape_key_add(name=f.stem[5:])
            key.data.foreach_set("co", (v + dv).astype(np.float32).ravel())
            key.value = 0.0
            print("bend", f.stem[5:], len(ids), "largest", round(float(np.linalg.norm(dv, axis=1).max()), 3))

    def over_the_rim(self, p, name: str) -> np.ndarray:
        """The cloak's hem would hang in the stone of the ring he sits on. It lies over the rim instead, inwards, and what is left of its length
        falls down the inner side."""
        S = json.loads((HERE / "recipes/leg_poses.json").read_text(encoding="utf-8"))[name]
        turn = np.array((-Vector(S["down"])).to_track_quat("Z", "Y").to_matrix())
        q = (p - np.array(S["rim"]["middle"])) @ turn
        r0, r1 = S["rim"]["radii"]
        r = np.hypot(q[:, 0], q[:, 1])
        m = (r > r0 - .02) & (r < r1 + .04) & (q[:, 2] < .012)
        long, flat = .012 - q[m, 2], r[m] - (r0 - .035)          # the ring is a polygon: its sides run a little inside its corners
        new = np.maximum(r[m] - long, r0 - .035)
        q[m, 2] = .012 + .016 * (r[m] - r0) / (r1 - r0) - np.maximum(0, long - flat)
        q[m, :2] *= (new / r[m])[:, None]
        print("over the rim", int(m.sum()), "of", len(p))
        return q @ turn.T + np.array(S["rim"]["middle"])

    def elbows(self, B) -> None:
        """A cloak follows the upper arm down to the elbow only, and in the fighters' stance, arms drawn back, the elbow and what lies below it
        would stand out through it. Below the elbow it takes the weights from a hand's breadth higher up, so the arm carries it further down."""
        P, names = self.P, list(self.lo)
        part = np.zeros(len(B.data.vertices), int)
        B.data.attributes["part"].data.foreach_get("value", part)
        at = np.nonzero(np.isin(part, [k for k, n in enumerate(names) if self.kind.get(n) == "wrap"]))[0]
        if not len(at):
            return
        ix = {n: i for i, n in enumerate(P.names)}
        back, own = {k.index: ix[k.name] for k in B.vertex_groups}, {v: k for k, v in enumerate(at)}
        W = np.zeros((len(at), len(P.names)))
        for k, i in enumerate(at):
            for q in B.data.vertices[int(i)].groups:
                W[k, back[q.group]] = q.weight
        W /= W.sum(1, keepdims=True)
        mats = np.load(WORK / self.wearer / "cloth.npz")["mats"]
        old = np.einsum("vb,bij->vij", W, mats)
        T = co(B)[at]
        hang = np.einsum("vij,vj->vi", old, np.c_[T, np.ones(len(T))])[:, :3]
        F = [[own[i] for i in q.vertices] for q in B.data.polygons if all(i in own for i in q.vertices)]
        far = self.rec.get("elbows", 0.13) * ss(P.z(1.27), P.z(1.17), hang[:, 2])
        M = nearest_weights(hang + np.outer(far, [0, 0, 1]), hang, F, W)
        M = top4(np.where(far[:, None] > 0, M, W))
        if self.rec.get("cloak_even"):                 # neighbours that follow arm and back in one step tear apart in wide blows
            e = np.array([[own[i] for i in q.vertices] for q in B.data.edges if all(i in own for i in q.vertices)])
            low = ss(P.z(1.44), P.z(1.32), hang[:, 2])[:, None]
            M = top4((1 - low) * M + low * lap(M, e, self.rec["cloak_even"]))
            M = self.under_cape(B, part, at, hang, F, M, e, mats, back)
        turn = np.linalg.inv(np.einsum("vb,bij->vij", M, mats))
        new = np.einsum("vij,vj->vi", turn, np.c_[hang, np.ones(len(T))])[:, :3]
        turn = turn[:, :3, :3] @ old[:, :3, :3]
        for key in B.data.shape_keys.key_blocks if B.data.shape_keys else []:
            c = np.zeros(len(part) * 3, np.float32)
            key.data.foreach_get("co", c)
            c = c.reshape(-1, 3)
            f = WORK / self.wearer / f"bend_{key.name}.npz"
            Z = np.load(f) if f.exists() else {}
            if "whole" in Z and Z["whole"]:                # made with the arms in their places: it has to come out the same there
                was, now = (np.einsum("vb,bij->vij", w, Z["mats"]) for w in (W, M))
                c[at] = np.einsum("vij,vj->vi", np.linalg.inv(now) @ was, np.c_[c[at], np.ones(len(at))])[:, :3]
            else:
                c[at] = new + np.einsum("vij,vj->vi", turn, c[at] - T)
            key.data.foreach_set("co", c.ravel())
        c = co(B)
        c[at] = new
        setco(B, c)
        for i, row in zip(at, M):
            v = B.data.vertices[int(i)]
            for q in [q.group for q in v.groups]:
                B.vertex_groups[q].remove([v.index])
            for b in np.nonzero(row)[0]:
                g = B.vertex_groups.get(P.names[b]) or B.vertex_groups.new(name=P.names[b])
                g.add([v.index], float(row[b]), "REPLACE")
        print("elbows", len(at), "moved in the T-pose by at most", round(float(np.linalg.norm(new - T, axis=1).max()), 3))

    def under_cape(self, B, part, at, hang, F, M, e, mats, back) -> np.ndarray:
        """Where a shoulder cape lies on the cloak, the cloak takes the cape's weights: two layers that move apart come through each other."""
        for k, n in enumerate(list(self.lo)):
            if self.kind.get(n) not in ("hood", "kerchief"):
                continue
            its = np.nonzero(part == k)[0]
            mine = {int(v): i for i, v in enumerate(its)}
            W = np.zeros((len(its), len(self.P.names)))
            for i, v in enumerate(its):
                for q in B.data.vertices[int(v)].groups:
                    W[i, back[q.group]] = q.weight
            W /= W.sum(1, keepdims=True)
            cape = np.einsum("vij,vj->vi", np.einsum("vb,bij->vij", W, mats), np.c_[co(B)[its], np.ones(len(its))])[:, :3]
            G = [[mine[i] for i in q.vertices] for q in B.data.polygons if all(i in mine for i in q.vertices)]
            out, t = np.zeros_like(hang), tree(cape, G)
            for f in F:
                out[f] += np.cross(hang[f[1]] - hang[f[0]], hang[f[2]] - hang[f[0]])
            out /= np.maximum(np.linalg.norm(out, axis=1), 1e-12)[:, None]
            near = [t.find_nearest(Vector(p)) for p in hang]
            far = np.array([q[3] if q[0] is not None and (np.array(q[0]) - p) @ m > -0.004 else 1.0 for q, p, m in zip(near, hang, out)])
            share = 1 - ss(0.03, 0.08, far)
            if share.max() == 0:
                continue
            N = (1 - share[:, None]) * M + share[:, None] * nearest_weights(hang, cape, G, W)
            M = top4(lap(N, e, 4, lock=(share == 0) | (share == 1)))
            print("under", n, int((share > 0.5).sum()), "of", len(at), "take its weights")
        return M

    def twist(self, B) -> None:
        """The clips share a turn of the hand between forearm and hand, so the forearm passes into the hand's turn little by little.
        Not what is made of iron or wood: that stays on its one bone."""
        X, g = self.X, B.vertex_groups
        for s in "lr":
            arm = g.get("lowerarm_" + s)
            if arm is None:
                continue
            hand = g.get("hand_" + s) or g.new(name="hand_" + s)
            for v in B.data.vertices:
                x = v.co[0] if s == "l" else -v.co[0]
                if not X["el"] < x < X["wr"] + .01 or v.co[2] < self.Z["waist"] + .1:
                    continue
                w = {q.group: q.weight for q in v.groups}
                a, h = w.get(arm.index, 0.0), w.get(hand.index, 0.0)
                more = min(a, .4 * float(ss(.25, 1.0, (x - X["el"]) / (X["wr"] - X["el"]))) * (a + h) - h)
                if more > 0:
                    arm.add([v.index], a - more, "REPLACE")
                    hand.add([v.index], h + more, "REPLACE")

    def part(self, n, o) -> None:
        bpy.context.view_layer.objects.active = o
        o.modifiers.clear()
        if self.light:
            k = (LIGHT.get(n) or LIGHT.get(self.kind.get(n, n.split("_")[0]), .4)) * self.rec.get("light", 1.0)
            if n in ("fleece", "straw"):
                mantle.thin(o, k)
            else:
                m = o.modifiers.new("d", "DECIMATE")
                m.ratio, m.use_collapse_triangulate = k, True
                bpy.ops.object.modifier_apply(modifier="d")
        if "bone" not in o and n != "straw":
            self.twist(o)
        normal = None
        if n in ("extras", "fleece", "straw"):
            c = [Vector(q.vector) for q in o.data.corner_normals]
            normal = {lp.vertex_index: c[lp.index] for lp in o.data.loops}
        bm = bmesh.new()
        bm.from_mesh(o.data)
        uv0 = bm.loops.layers.uv["uv"]
        if n == "body" and self.rec.get("caps", True):
            planes = [((0, 0, z), (0, 0, 1)) for z in self.Z.values()] + [((s * x, 0, 0), (1, 0, 0)) for x in self.X.values() for s in (1, -1)]
            for at, to in planes:
                bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=at, plane_no=to, dist=1e-5)
        if self.kind.get(n) and not self.light:
            bm.normal_update()
            self.hems(bm)
        if n not in ("extras", "fleece", "straw"):
            bmesh.ops.triangulate(bm, faces=bm.faces)
        uv2 = bm.loops.layers.uv.new("UV2")
        S = {f: self.segment(f.calc_center_median()) if n == "body" else self.part_segment(n, f.calc_center_median(), None) for f in bm.faces}
        if n == "straw":                       # a stalk goes where its root sits
            own = bm.verts.layers.int["seg"]
            S = {f: f.verts[0][own] for f in bm.faces}
        for f, s in S.items():
            for lp in f.loops:
                lp[uv2].uv = ((s + .5) / 16, 1.0)
        if n == "body" and self.rec.get("caps", True):
            self.caps(bm, S, uv0, uv2)
        bm.to_mesh(o.data)
        bm.free()
        for a in [a.name for a in o.data.attributes if a.name.startswith("own") or n == "straw" and a.name in ("card", "row", "seg")]:
            o.data.attributes.remove(o.data.attributes[a])
        dye = o.data.color_attributes.new("COLOR_0", "BYTE_COLOR", "POINT")
        dye.data.foreach_set("color", [x for _ in o.data.vertices for x in (float(o.get("tint_a", 0)), float(o.get("tint_b", 0)), 0.0, 1.0)])
        tag = o.data.attributes.new("part", "INT", "POINT")
        tag.data.foreach_set("value", [list(self.lo).index(n)] * len(o.data.vertices))
        if normal:
            o.data.normals_split_custom_set_from_vertices([tuple(normal.get(i, Vector((0, 0, 1)))) for i in range(len(o.data.vertices))])
        o.data.materials.clear()
        o.data.uv_layers[0].name = "uv"

    def settle(self) -> None:
        """Layers that lie well on each other in the T-pose may cross when the arms hang, as they were sewn: there the lower one is pressed under."""
        C, names = np.load(WORK / self.wearer / "cloth.npz"), self.P.names
        worn = [g["name"] for g in self.rec["garments"] if g["name"] in self.lo]
        T = {n: np.einsum("vb,bij->vij", read_weights(self.lo[n], names), C["mats"]) for n in worn}
        at = {n: np.einsum("vij,vj->vi", T[n], np.c_[co(self.lo[n]), np.ones(len(T[n]))])[:, :3] for n in worn}
        moved, u = 0, 1 / self.P.stature
        for k, outer in reversed(list(enumerate(worn))):
            if self.kind[outer] not in ("kerchief", "hood", "wrap"):
                continue
            t = tree(at[outer], [p.vertices[:] for p in self.lo[outer].data.polygons])
            for n in worn[:k]:
                push, e = np.zeros_like(at[n]), edges(self.lo[n])
                for i in np.nonzero(at[n][:, 2] > float(C["belt"]))[0]:
                    c, nn, _, far = t.find_nearest(Vector(at[n][i]), 0.03 * u)
                    s = (Vector(at[n][i]) - c).dot(nn) if c is not None else -1
                    if s > -0.011 * u and abs(s) > far * 0.8:
                        push[i] = -np.array(nn) * (s + 0.011 * u)
                hit = push.any(1)[:, None]
                for _ in range(4):
                    push = np.where(hit, push, lap(push, e, 1))
                at[n] = at[n] + push
                moved += int(hit.sum())
        for n in worn:
            setco(self.lo[n], np.linalg.solve(T[n][:, :3, :3], (at[n] - T[n][:, :3, 3])[..., None])[..., 0])
        print("pressed under the layer above", moved)

    def soften(self, path: Path, places: np.ndarray, parts: np.ndarray, cloth: list) -> np.ndarray:
        """Cloth is sewn on hanging arms; in the T-pose it is crushed at neck and shoulder, and the steep normals of those pleats stay on when the
        arms hang again and the cloth lies flat: black slivers. Above the belt such cloth takes the normals of its shape in standing (`Idle`),
        turned back into the T-pose. Only the normals of the finished glb change."""
        raw = bytearray(path.read_bytes())
        n = struct.unpack("<I", raw[12:16])[0]
        j = json.loads(raw[20:20 + n])
        q = j["meshes"][0]["primitives"][0]
        G = poses.glb(path)
        V, F = G["v"], G["f"]
        a = j["accessors"][q["attributes"]["NORMAL"]]
        start = 28 + n + j["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
        N = np.frombuffer(bytes(raw[start:start + 12 * len(V)]), "<f4").reshape(-1, 3).astype(float)
        M = poses.fk(G, poses.pose_at(poses.clip_poses(), "Idle", 0.3)["m"])
        T = np.einsum("vk,vkij->vij", G["w"], np.stack([M[b] for b in G["bones"]])[G["j"]])
        unit = lambda x: x / (np.linalg.norm(x, axis=-1, keepdims=True) + 1e-12)
        N1 = unit(np.einsum("vij,vj->vi", T[:, :, :3], N))
        at = np.einsum("vij,vj->vi", T, np.c_[V, np.ones(len(V))])
        part = parts[cKDTree(np.c_[places[:, 0], places[:, 2], -places[:, 1]]).query(V)[1]]
        _, same = np.unique(np.c_[(V * 1e5).round(), part], axis=0, return_inverse=True)      # one per place: the export splits at seams
        same = same.ravel()
        m = same.max() + 1
        on = np.isin(part, cloth) & (V[:, 1] > float(np.load(WORK / self.wearer / "cloth.npz")["belt"]))
        A = F[np.isin(part, cloth)[F[:, 0]]]
        shape = np.zeros((m, 3))
        face = np.cross(at[A[:, 1]] - at[A[:, 0]], at[A[:, 2]] - at[A[:, 0]])
        for k in range(3):
            np.add.at(shape, same[A[:, k]], face)
        E = np.unique(np.sort(np.concatenate([same[A[:, [0, 1]]], same[A[:, [1, 2]]], same[A[:, [2, 0]]]]), 1), axis=0)
        shape = unit(shape)
        for _ in range(4):
            s = shape.copy()
            np.add.at(s, E[:, 0], shape[E[:, 1]] * .5)
            np.add.at(s, E[:, 1], shape[E[:, 0]] * .5)
            shape = unit(s)
        k = ss(0.94, 0.80, (N1 * shape[same]).sum(1)) * on
        new = unit(np.linalg.solve(T[:, :, :3], (N1 + (shape[same] - N1) * k[:, None])[..., None])[..., 0])
        new[k == 0] = N[k == 0]
        raw[start:start + 12 * len(V)] = new.astype("<f4").tobytes()
        path.write_bytes(bytes(raw))
        print("pleats softened", int((k > 0.5).sum()), "of", int(on.sum()))
        return part

    def run(self) -> None:
        self.settle()
        if "belt_stole" in self.lo:
            self.below_the_stole()
        count = {}
        for n, o in self.lo.items():
            self.part(n, o)
            count[n] = sum(len(p.vertices) - 2 for p in o.data.polygons)
        cloth = [k for k, (n, o) in enumerate(self.lo.items()) if self.kind.get(n) and o.get("mat") in ("wool", "linen", "quilt", "hide")]
        bpy.ops.object.select_all(action="DESELECT")
        for o in self.lo.values():
            o.select_set(True)
        B, bones = self.lo["body"], self.arm.data.bones
        bpy.context.view_layer.objects.active = B
        bpy.ops.object.join()
        B.name, B.data.name = "Body", self.pid
        B.data.color_attributes.active_color_index = 0
        B.data.color_attributes.render_color_index = 0
        for g in [g for g in B.vertex_groups if g.name not in bones]:
            B.vertex_groups.remove(g)
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)
        B.data.materials.clear()
        B.data.materials.append(bpy.data.materials.new(f"mat_{self.pid}_plain"))
        B.data.polygons.foreach_set("material_index", [0] * len(B.data.polygons))
        shapes = any((WORK / self.wearer).glob("bend_*.npz"))
        if shapes:
            self.bends(B)
        self.elbows(B)
        if "fleece" in self.lo:
            mantle.carry(self, B)
        places = co(B)
        parts = np.array([x.value for x in B.data.attributes["part"].data])
        B.data.attributes.remove(B.data.attributes["part"])
        B.parent = self.arm
        rig(B, self.arm)
        self.arm.name = "Armature"
        self.arm.scale = (self.P.stature,) * 3
        bones["neck_01"].name = "_neck_01"          # the exporter would sort it elsewhere
        glb = Path(str(ROOT / STEM.format(self.pid)) + ("_light" if self.light else "") + ".glb")
        bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", export_yup=True, export_apply=not shapes, export_morph=shapes, export_morph_normal=shapes, export_materials="EXPORT", export_cameras=False, export_lights=False,
                                  export_extras=False, export_animations=False, export_vertex_color="ACTIVE")
        fc.rename_in_glb(glb, {"_neck_01": "neck_01"})
        part = self.soften(glb, places, parts, cloth)
        if shapes:                                  # the locks of a fleece keep their own light when the cloth below them bends
            slim(glb, bent_normals(self.P, WORK / self.wearer, poses.glb(glb)), np.isin(part, [k for k, n in enumerate(self.lo) if n == "fleece"]))
        none = sum(1 for v in B.data.vertices if not v.groups)
        print("light" if self.light else "detailed", sum(count.values()), count, "stature", round(self.P.stature, 4), "without weights", none, glb.stat().st_size)


if __name__ == "__main__":
    R = recipe(sys.argv[1])
    os.makedirs(os.path.dirname(ROOT / STEM.format(R["id"])), exist_ok=True)
    if "mesh" not in sys.argv and wearer(R) == R["id"]:
        textures(R)
    Export(R, False).run()
    Export(R, True).run()
    if "mesh" not in sys.argv:              # shade.py wants the mesh before anything is painted
        settings(R)
