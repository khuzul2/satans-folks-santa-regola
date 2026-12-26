"""Step 3: one atlas for all light parts, and what is baked into it from the fine ones. Writes <work>/uv.blend and <work>/b_<pass>.npy.

The parts lie in 0..1 x 0..0.885; the strip above is for eyes and hair (strips.py). Passes: normal, ao (half size), pos, own (the coordinates that
painting is written in), nrm (all from the light parts), id (part number + 1, in the order of parts.json).
"""
import sys
import time

from base import *

import bmesh

TOP = 0.9
DENSE = {"wool": 1.0, "linen": 1.0, "quilt": 1.0, "leather": 0.9, "rope": 1.0, "straw": 1.0, "metal": 1.0}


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
    def __init__(self, rec: dict) -> None:
        self.rec, self.d = rec, WORK / rec["id"]
        self.size = rec.get("atlas", 4096)
        self.P = Person(rec)                    # (for its measures; the file that follows replaces the scene)
        bpy.ops.wm.open_mainfile(filepath=str(self.d / "geo.blend"))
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
                lab[f] = z > P.z(1.50)
            elif k == "shoe":
                lab[f] = f.normal.z > -0.7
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
            elif k != "shoe" and k != "dress":
                cx = math.copysign(P.head["calf_l"][0], a[0]) if name in ("wrap_l", "wrap_r") else 0
                e.seam = bool(a[1] > 0.045 and b[1] > 0.045 and (a[0] - cx) * (b[0] - cx) < 0)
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
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            if cut:
                bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.002)
            else:
                bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.002)
            bpy.ops.object.mode_set(mode="OBJECT")
            A, B, _, _, u = corner(o)
            d = DENSE[o["mat"]] * self.kind.get(n, {}).get("dense", 1.0)
            o.data.uv_layers[0].data.foreach_set("uv", (u * math.sqrt(A.sum() / max(1e-9, B.sum())) * d).ravel())
        bpy.ops.object.select_all(action="DESELECT")
        for o in self.lo.values():
            o.select_set(True)
        bpy.context.view_layer.objects.active = self.lo["body"]
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=True, scale=True, margin_method="FRACTION", margin=0.0016, shape_method="CONCAVE")
        bpy.ops.object.mode_set(mode="OBJECT")
        dense = {}
        for n, o in self.lo.items():
            A, B, _, _, u = corner(o)
            o.data.uv_layers[0].data.foreach_set("uv", (u * [TOP, TOP * 0.982]).ravel())
            o.data.uv_layers[0].name = "uv"
            dense[n] = round(TOP * math.sqrt(B.sum() / A.sum()) / self.P.stature, 3)
            if u.min() < -0.001 or u.max() > 1.001:
                raise SystemExit(f"{n}: uv outside {u.min()} {u.max()}")
        print("uv per real metre", dense)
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
            d = {"head": 2.6 / self.P.stature ** 0.5, "hand": 1.9, "hid": 0.8 if bare and abs(c[0]) > 0.3 else 0.2, "leg": 0.2}[kind]
            if A[s].sum() > 0.01:
                print(kind, c.round(2), "area", round(A[s].sum(), 3))
            ls = np.unique(lp[s])
            U[ls] = u[ls] * d * math.sqrt(A[s].sum() / max(B[s].sum(), 1e-12))
        me.uv_layers[0].data.foreach_set("uv", U.ravel())

    # ---- baking
    def bake(self, what) -> None:
        S = self.size // 2 if what == "ao" else self.size
        s = bpy.context.scene
        s.render.engine = "CYCLES"
        s.cycles.use_denoising = False
        s.cycles.samples = {"normal": 4, "ao": 40}.get(what, 1)
        s.world = s.world or bpy.data.worlds.new("w")
        img = bpy.data.images.new("b_" + what, S, S, float_buffer=True, alpha=True)
        img.colorspace_settings.name = "Non-Color"
        img.generated_color = (0, 0, 0, 0)
        over = what in ("normal", "ao")
        for k, n in enumerate(sorted(self.lo)):
            m = bpy.data.materials.new("m")
            m.use_nodes = True
            t = m.node_tree
            t.nodes.clear()
            out = t.nodes.new("ShaderNodeOutputMaterial")
            if over:
                t.links.new(t.nodes.new("ShaderNodeBsdfDiffuse").outputs[0], out.inputs[0])
            else:
                e = t.nodes.new("ShaderNodeEmission")
                t.links.new(e.outputs[0], out.inputs[0])
                if what == "id":
                    e.inputs[0].default_value = ((k + 1) / 64, 1, 0, 1)
                elif what == "own":
                    j = t.nodes.new("ShaderNodeCombineXYZ")
                    for i in range(3):
                        a = t.nodes.new("ShaderNodeAttribute")
                        a.attribute_name = "own%d" % i
                        t.links.new(a.outputs["Fac"], j.inputs[i])
                    t.links.new(j.outputs[0], e.inputs[0])
                else:
                    g = t.nodes.new("ShaderNodeNewGeometry")
                    t.links.new(g.outputs["Position" if what == "pos" else "Normal"], e.inputs[0])
            i = t.nodes.new("ShaderNodeTexImage")
            i.image = img
            t.nodes.active = i
            for o in (self.lo[n], self.hi[n]):
                o.data.materials.clear()
                o.data.materials.append(m)
                o.data.polygons.foreach_set("material_index", [0] * len(o.data.polygons))
        margin = 16 if S > 2048 else 8
        t0 = time.time()
        for o in list(self.lo.values()) + (list(self.hi.values()) if not over else []):
            o.hide_render = True
        if over:
            for o in self.hi.values():
                o.hide_render = False
        for n, o in self.lo.items():
            bpy.ops.object.select_all(action="DESELECT")
            o.hide_render = False
            o.select_set(True)
            if over:
                self.hi[n].select_set(True)
            bpy.context.view_layer.objects.active = o
            if over:
                ext = 0.012 if n in self.kind else 0.006
                bpy.ops.object.bake(type="NORMAL" if what == "normal" else "AO", use_selected_to_active=True, cage_extrusion=ext, max_ray_distance=ext * 2.2,
                                    margin=margin, margin_type="EXTEND", use_clear=False)
            else:
                bpy.ops.object.bake(type="EMIT", margin=margin, margin_type="EXTEND", use_clear=False)
            o.hide_render = True
        a = np.empty(S * S * 4, np.float32)
        img.pixels.foreach_get(a)
        np.save(self.d / f"b_{what}.npy", a.reshape(S, S, 4)[..., :3].astype(np.float32 if what in ("pos", "own") else np.float16))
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
        for what in ("id", "pos", "own", "nrm", "normal", "ao"):
            self.bake(what)


if __name__ == "__main__":
    Atlas(recipe(sys.argv[1])).run()
