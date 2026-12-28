"""Step 3: one atlas for all light parts, and what is baked into it from the fine ones. Writes <work>/uv.blend and <work>/b_<pass>.npy.

The parts lie in 0..1 x 0..0.885; the strip above is for eyes and hair (strips.py). Passes: normal, ao (half size), pos, own (the coordinates that
painting is written in), nrm (all from the light parts), id (part number + 1, in the order of parts.json).
"""
import subprocess
import sys
import time

from base import *

import bmesh
from scipy.ndimage import distance_transform_edt

TOP = 0.9
BELT_PIECES = 6
DENSE = {"wool": 1.0, "linen": 1.0, "quilt": 1.0, "leather": 0.9, "rope": 1.0, "straw": 1.0, "metal": 1.0, "iron": 1.0, "wood": 0.8, "hide": 1.0, "bone": 1.4, "bark": 1.4, "parchment": 1.4, "horn": 1.2, "thread": 1.4}


def corner(o):
    me = o.data
    me.calc_loop_triangles()
    u = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", u)
    u = u.reshape(-1, 2)
    v = co(o)
    t = np.array([x.vertices[:] for x in me.loop_triangles])
    lp = np.array([x.loops[:] for x in me.loop_triangles])
    p = np.array([x.polygon_index for x in me.loop_triangles])
    A = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1) / 2
    q = u[lp]
    a, b = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]
    return A, abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) / 2, p, lp, u


class Atlas:
    def __init__(self, rec: dict, file="geo.blend") -> None:
        self.rec, self.d = rec, WORK / rec["id"]
        self.size = rec.get("atlas", 4096)
        self.P = Person(rec)                    # (for its measures; the file that follows replaces the scene)
        bpy.ops.wm.open_mainfile(filepath=str(self.d / file))
        m = [o for o in bpy.data.objects if o.type == "MESH" and "part" in o]
        self.lo = {o["part"]: o for o in m if o["hi"] == 0}
        self.hi = {o["part"]: o for o in m if o["hi"] == 1}
        self.kind = {g["name"]: g for g in rec["garments"]}

    def seams(self, name, o) -> bool:
        """Marks seams; False: this part is projected instead."""
        P, g = self.P, self.kind.get(name, {"kind": name.split("_")[0]})
        k = g["kind"]
        if k in ("apron", "wrap", "strap") and name not in ("wrap_l", "wrap_r"):
            return True
        if name == "belt_stole":                       # a long band: its face, its back and the edges apart
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.normal_update()
            for e in bm.edges:
                e.seam = len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.9
            bm.to_mesh(o.data)
            bm.free()
            return True
        if k not in ("dress", "hood", "kerchief", "wrap", "shoe", "belt"):
            return False
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.normal_update()
        own = [bm.verts.layers.float.get("own%d" % i) for i in range(3)]
        c = {f: np.mean([[v[a] for a in own] for v in f.verts], 0) for f in bm.faces}
        arm, ay, az = P.x(0.215), P.head["upperarm_l"][1], P.head["upperarm_l"][2] - 0.011
        lab = {}
        for f in bm.faces:
            x, y, z = c[f]
            if k == "dress":
                lab[f] = ("s", x > 0) if abs(x) > arm and z > P.z(1.2) else ("b", y > 0.02)
            elif k == "hood":
                lab[f] = z > P.z(1.56) + 0.065
            elif k == "kerchief":
                lab[f] = 0 if z < P.z(1.50) else 2 if f.normal.z > 0.55 and z > P.top - 0.10 / P.stature else 1
            elif k == "shoe":
                lab[f] = f.normal.z > -0.7
            elif k == "belt":                          # in short pieces: one long strip across the map squeezed all else into a corner
                lab[f] = int((math.atan2(y, x) / (2 * math.pi) + 0.5) * BELT_PIECES), f.normal.x * x + f.normal.y * y > 0
            else:
                lab[f] = 0
        for e in bm.edges:
            if len(e.link_faces) != 2:
                continue
            p, q = e.link_faces
            if lab[p] != lab[q]:
                e.seam = True
                continue
            a, b = c[p], c[q]
            if k == "dress" and lab[p][0] == "s":
                e.seam = bool(a[2] < az and b[2] < az and (a[1] - ay) * (b[1] - ay) < 0)
            elif k not in ("shoe", "dress", "belt"):
                cx = math.copysign(P.head["calf_l"][0], a[0]) if name in ("wrap_l", "wrap_r") else 0
                e.seam = bool(a[1] > 0.045 and b[1] > 0.045 and (a[0] - cx) * (b[0] - cx) < 0)
        cuts = self.rec["belt"].get("cuts") if k == "belt" and self.rec["belt"]["kind"] == "rope" else 0
        if cuts:                                           # two ropes, 5 faces round and 36 along (geo.belt): slit open and cut into pieces, or they span the map
            bm.faces.ensure_lookup_table()
            lane = lambda f: (f.index // 36 % 5, f.index % 36 * cuts // 36)
            for e in bm.edges:
                if len(e.link_faces) == 2:
                    (a, i), (b, j) = map(lane, e.link_faces)
                    e.seam = i != j or {a, b} == {0, 4}
        bm.to_mesh(o.data)
        bm.free()
        return True

    def unwrap(self) -> None:
        for n, o in self.lo.items():
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            if n == "body":
                self.islands(o)
                continue
            while o.data.uv_layers:
                o.data.uv_layers.remove(o.data.uv_layers[0])
            o.data.uv_layers.new(name="uv")
            cut = self.seams(n, o)
            sheet = self.kind.get(n, {}).get("kind")
            if sheet == "apron":                   # a flat cloth is its own map
                own = [o.data.attributes["own%d" % k].data for k in (0, 2)]
                o.data.uv_layers[0].data.foreach_set("uv", [a[lp.vertex_index].value for lp in o.data.loops for a in own])
                continue
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            if cut:
                bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.002)
            else:
                bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.002)
            bpy.ops.object.mode_set(mode="OBJECT")
            A, B, _, _, u = corner(o)
            d = DENSE[o["mat"]] * self.kind.get(n, {}).get("dense", 1.0)
            u = u * math.sqrt(A.sum() / max(1e-9, B.sum())) * d
            if n == "belt_stole":                       # its back is never seen
                own = np.stack([np.array([q.value for q in o.data.attributes["own%d" % k].data]) for k in range(3)], 1)
                for q in o.data.polygons:
                    c = own[list(q.vertices)].mean(0) - [0, 0.03, 1.40]
                    if np.dot(c * [1, 1, c[2] > 0], q.normal) < 0:
                        u[list(q.loop_indices)] *= 0.3
            o.data.uv_layers[0].data.foreach_set("uv", u.ravel())
        bpy.ops.object.select_all(action="DESELECT")
        for o in self.lo.values():
            o.select_set(True)
        bpy.context.view_layer.objects.active = self.lo["body"]
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=True, scale=True, margin_method="FRACTION", margin=0.0016, shape_method="CONCAVE")
        bpy.ops.object.mode_set(mode="OBJECT")
        dense, filled = {}, 0.0
        for n, o in self.lo.items():
            A, B, _, _, u = corner(o)
            filled += B.sum()
            o.data.uv_layers[0].data.foreach_set("uv", (u * [TOP, TOP * 0.982]).ravel())
            o.data.uv_layers[0].name = "uv"
            dense[n] = round(TOP * math.sqrt(B.sum() / A.sum()) / self.P.stature, 3)
            if u.min() < -0.001 or u.max() > 1.001:
                raise SystemExit(f"{n}: uv outside {u.min()} {u.max()}")
        print("uv per real metre", dense, "map filled", round(filled, 2))
        if filled < 0.3:
            raise SystemExit("two thirds of the map are empty: one long piece squeezes the rest, give it more seams")
        (self.d / "parts.json").write_text(json.dumps({"parts": sorted(self.lo), "mat": {n: o["mat"] for n, o in self.lo.items()}, "uv_per_m": dense}))

    def islands(self, o) -> None:
        """The body keeps MakeHuman's own map; what is seen gets the pixels."""
        o.data.uv_layers[0].name = "uv"
        A, B, p, lp, u = corner(o)
        me = o.data
        par = list(range(len(me.polygons)))

        def find(a):
            while par[a] != a:
                par[a] = par[par[a]]
                a = par[a]
            return a
        seen = {}
        for q in me.polygons:
            for li in q.loop_indices:
                key = (me.loops[li].vertex_index, round(u[li, 0], 5), round(u[li, 1], 5))
                if key in seen:
                    par[find(q.index)] = find(seen[key])
                else:
                    seen[key] = q.index
        root = np.array([find(a) for a in range(len(par))])
        own = np.stack([np.array([x.value for x in me.attributes["own%d" % k].data]) for k in range(3)], 1)
        pc = np.array([own[list(q.vertices)].mean(0) for q in me.polygons])
        U = u.copy()
        bare = self.rec.get("bare_arms", 0)
        for r in np.unique(root):
            s = root[p] == r
            c = pc[root == r].mean(0)
            kind = "head" if c[2] > 1.50 and abs(c[0]) < 0.2 else "hand" if abs(c[0]) > 0.66 else "hid" if c[2] > 0.6 else "leg"
            trunk = any("skirt" in g or "one_shoulder" in g for g in self.rec["garments"])
            d = {"head": 2.6 / self.P.stature ** 0.5, "hand": 1.9, "hid": 1.15 if trunk else 0.8 if bare and abs(c[0]) > 0.3 else 0.2,
                 "leg": 0.9 if self.rec.get("legs", {}).get("bare") else 0.2}[kind]
            if A[s].sum() > 0.01:
                print(kind, c.round(2), "area", round(A[s].sum(), 3))
            ls = np.unique(lp[s])
            U[ls] = u[ls] * d * math.sqrt(A[s].sum() / max(B[s].sum(), 1e-12))
        me.uv_layers[0].data.foreach_set("uv", U.ravel())

    # ---- baking
    def corners(self) -> None:
        """id, pos, own and nrm of the light parts, drawn straight into the map."""
        S = self.size
        keys = {"id": np.float16, "pos": np.float32, "own": np.float32, "nrm": np.float16}
        out = {k: np.zeros((S, S, 3), t) for k, t in keys.items()}
        done = np.zeros((S, S), bool)
        t0 = time.time()
        for k, n in enumerate(sorted(self.lo)):
            o = self.lo[n]
            _, _, _, lp, u = corner(o)
            t = np.array([x.vertices[:] for x in o.data.loop_triangles])
            own = np.stack([np.array([x.value for x in o.data.attributes["own%d" % i].data]) for i in range(3)], 1)
            C = np.concatenate([co(o), own, normals(o)], 1)[t]              # triangle, corner, value
            uv = u[lp] * S - 0.5
            lo, hi = np.ceil(uv.min(1)).astype(int).clip(0), np.floor(uv.max(1)).astype(int).clip(max=S - 1)
            size = (hi - lo + 1).clip(0)
            many = size.prod(1)
            for part in np.array_split(np.arange(len(t)), max(1, int(many.sum() / 3e6))):
                c = many[part]
                tri = np.repeat(part, c)
                i = np.arange(len(tri)) - np.repeat(np.cumsum(c) - c, c)
                w = size[tri, 0]
                x, y = lo[tri, 0] + i % np.maximum(w, 1), lo[tri, 1] + i // np.maximum(w, 1)
                a, b, d = uv[tri, 0], uv[tri, 1], uv[tri, 2]
                area = (b[:, 0] - a[:, 0]) * (d[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (d[:, 0] - a[:, 0])
                area = np.where(abs(area) < 1e-9, 1e-9, area)
                q = ((x - a[:, 0]) * (d[:, 1] - a[:, 1]) - (y - a[:, 1]) * (d[:, 0] - a[:, 0])) / area
                r = ((b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (b[:, 1] - a[:, 1]) * (x - a[:, 0])) / area
                ok = (q > -1e-4) & (r > -1e-4) & (q + r < 1.0001)
                x, y, tri, q, r = x[ok], y[ok], tri[ok], q[ok, None], r[ok, None]
                v = C[tri, 0] * (1 - q - r) + C[tri, 1] * q + C[tri, 2] * r
                out["pos"][y, x], out["own"][y, x], out["nrm"][y, x] = v[:, :3], v[:, 3:6], v[:, 6:]
                out["id"][y, x] = [(k + 1) / 64, 1, 0]
                done[y, x] = True
        dist, (iy, ix) = distance_transform_edt(~done, return_indices=True)
        y, x = np.nonzero((dist > 0) & (dist <= (16 if S > 2048 else 8)))
        for k, a in out.items():
            a[y, x] = a[iy[y, x], ix[y, x]]
            np.save(self.d / f"b_{k}.npy", a)
        print("drawn", round(time.time() - t0, 1), "s", flush=True)

    def bake(self, what) -> None:
        S = self.size // 2 if what == "ao" else self.size
        s = bpy.context.scene
        s.render.engine = "CYCLES"
        s.cycles.use_denoising = False
        s.cycles.samples = {"normal": 4, "ao": 40}[what]
        s.world = s.world or bpy.data.worlds.new("w")
        img = bpy.data.images.new("b_" + what, S, S, float_buffer=True, alpha=True)
        img.colorspace_settings.name = "Non-Color"
        img.generated_color = (0, 0, 0, 0)
        m = bpy.data.materials.new("m")
        m.use_nodes = True
        i = m.node_tree.nodes.new("ShaderNodeTexImage")
        i.image = img
        m.node_tree.nodes.active = i
        for o in [*self.lo.values(), *self.hi.values()]:
            o.data.materials.clear()
            o.data.materials.append(m)
            o.data.polygons.foreach_set("material_index", [0] * len(o.data.polygons))
            o.hide_render = o["hi"] == 0
        t0 = time.time()
        for n, o in self.lo.items():
            bpy.ops.object.select_all(action="DESELECT")
            o.hide_render = False
            o.select_set(True)
            self.hi[n].select_set(True)
            bpy.context.view_layer.objects.active = o
            ext = 0.012 if n in self.kind else 0.006
            over = [q for k, q in self.hi.items() if what == "ao" and self.kind.get(n) == "dress" and k not in (n, "body")]
            for q in over:                                   # an apron swings: its shade must not be painted on the gown
                q.hide_render = True
            bpy.ops.object.bake(type="NORMAL" if what == "normal" else "AO", use_selected_to_active=True, cage_extrusion=ext, max_ray_distance=ext * 2.2,
                                margin=16 if S > 2048 else 8, margin_type="EXTEND", use_clear=False)
            for q in over:
                q.hide_render = False
            o.hide_render = True
        a = np.empty(S * S * 4, np.float32)
        img.pixels.foreach_get(a)
        np.save(self.d / f"b_{what}.npy", a.reshape(S, S, 4)[..., :3].astype(np.float16))
        bpy.data.images.remove(img)
        print("baked", what, round(time.time() - t0, 1), "s", flush=True)

    def sheet(self) -> None:
        from PIL import Image, ImageDraw
        im = Image.new("RGB", (1200, 1200))
        dr = ImageDraw.Draw(im)
        tone = [(255, 120, 120), (120, 255, 120), (120, 160, 255), (255, 255, 0), (0, 255, 255), (255, 0, 255), (255, 170, 60), (200, 200, 200)]
        for k, o in enumerate(self.lo.values()):
            _, _, _, lp, u = corner(o)
            for t in u[lp]:
                dr.polygon([(x * 1200, 1200 - y * 1200) for x, y in t], outline=tone[k % 8])
        im.save(self.d / "uv.png")

    def run(self) -> None:
        self.unwrap()
        bpy.ops.wm.save_as_mainfile(filepath=str(self.d / "uv.blend"))
        self.sheet()
        jobs = [subprocess.Popen([sys.executable, __file__, self.rec["id"], what]) for what in ("normal", "ao")]      # side by side: half the time
        self.corners()
        if any(j.wait() for j in jobs):
            raise SystemExit("a bake failed")


if __name__ == "__main__":
    if len(sys.argv) > 2:
        Atlas(recipe(sys.argv[1]), "uv.blend").bake(sys.argv[2])
    else:
        Atlas(recipe(sys.argv[1])).run()
