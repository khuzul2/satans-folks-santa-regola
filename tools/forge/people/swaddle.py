"""The infant: a sleeping face in a linen cap and a bundle of cloth bound with bands. No body is made, only the face; nothing moves.

`python3 swaddle.py en_infant` runs all steps (atlas.py, paint.py, head.py as for everybody) and writes `<id>.glb` and `<id>_light.glb`: static
meshes, the child on its back, the head toward -Z in Godot, the origin under the middle of the bundle.
Recipe: like a person's, with `swaddle` {length, shoulders, depth, foot} in real metres instead of sewn garments.
"""
import subprocess
import sys

from base import *

import bmesh

from noise3 import fbm

DUMMY = {"kind": "kerchief", "name": "cap", "mat": "linen"}


def put(o, name, mat, hi, own=None) -> None:
    o.name = name + ("_hi" if hi else "")
    o["part"], o["hi"], o["mat"], o["tint_a"], o["tint_b"] = name, int(hi), mat, 0, 0
    own = co(o) if own is None else own
    for k in range(3):
        o.data.attributes.new("own%d" % k, "FLOAT", "POINT").data.foreach_set("value", own[:, k].astype(np.float32))


def shapes(rec: dict) -> None:
    P = Person(rec)
    d, u, S = WORK / rec["id"], 1 / P.stature, rec["swaddle"]
    C = canon()[P.used]
    v = P.v[P.used]
    mp = -np.ones(len(P.v), int)
    mp[P.used] = np.arange(len(P.used))
    F = [[int(mp[i]) for i in q] for q in P.f]
    near = lambda q: v[np.argmin(np.linalg.norm(C - q, axis=1))]
    chin, brow, back = near((0, -.092, 1.560)), near((0, -.105, 1.700)), near((0, .11, 1.68))
    hs = (P.top - chin[2]) / 0.235
    mid = np.array([0, (brow[1] + back[1]) / 2, (chin[2] + P.top) / 2])

    # the face
    window = lambda p: (p[0] / (.066 * hs)) ** 2 + ((p[2] - (chin[2] + brow[2]) / 2 - .012 * hs) / (.100 * hs)) ** 2
    face = [k for k, q in enumerate(F) if all(C[i, 2] > 1.50 and abs(C[i, 0]) < .2 and v[i, 1] < mid[1] and window(v[i]) < 1.15 for i in q)]
    keep = sorted({i for k in face for i in F[k]})
    r = {a: b for b, a in enumerate(keep)}

    def skin(name):
        o = obj(name, v[keep], [[r[i] for i in F[k]] for k in face])
        uv = o.data.uv_layers.new(name="uv")
        uv.data.foreach_set("uv", P.vt[np.concatenate([np.array(P.ft[k]) for k in face])].ravel())
        return o
    hi, lo = skin("hi"), skin("lo")
    put(hi, "body", "skin", True, C[keep])
    put(lo, "body", "skin", False, C[keep])
    m = hi.modifiers.new("s", "SUBSURF")
    m.levels = m.render_levels = 2

    # the cap: a ball drawn in to the skull from outside, smoothed until the ears are gone, open at the face
    skull = tree(v, [q for q in F if all(C[i, 2] > 1.50 and abs(C[i, 0]) < .2 for i in q)])
    nz, na = 90, 150
    t, a = np.meshgrid(np.linspace(.02, np.pi * .86, nz), np.linspace(0, 2 * np.pi, na, endpoint=False), indexing="ij")
    ray = np.stack([np.sin(t) * np.cos(a), np.sin(t) * np.sin(a), np.cos(t)], -1).reshape(-1, 3)
    x = []
    for q in ray:
        far = Vector(mid + q * .5 * hs)
        hit = skull.ray_cast(far, Vector(-q))[0]
        x.append(np.linalg.norm(np.array(hit) - mid) if hit else np.nan)
    x = np.array(x)
    x[np.isnan(x)] = np.nanmedian(x) * .8
    o = obj("cap", ray, [(i * na + j, (i + 1) * na + j, (i + 1) * na + (j + 1) % na, i * na + (j + 1) % na) for i in range(nz - 1) for j in range(na)] + [tuple(range(na))])
    bpy.context.view_layer.objects.active = o
    x = np.maximum(lap(x[:, None], edges(o), 60)[:, 0], lap(np.minimum(x, np.median(x) * 1.12)[:, None], edges(o), 12)[:, 0]) + .009 * u
    x = mid + ray * x[:, None]
    setco(o, x)
    n = normals(o)
    x += n * ((fbm(x * P.stature, 22, 3, 5) - .5) * .009 * u + (fbm(x * P.stature * [1, 1, .35], 60, 2, 6) - .5) * .004 * u)[:, None]
    setco(o, x)
    wave = lambda p: 1 + .05 * math.sin(7 * math.atan2(p[2] - mid[2], p[0]) + 1)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().y < mid[1] and window(f.calc_center_median()) < .80 * wave(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < chin[2] - .05 * hs], context="FACES")
    bmesh.ops.delete(bm, geom=[q for q in bm.verts if not q.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    count = {}
    for p in o.data.polygons:
        for e in p.edge_keys:
            count[e] = count.get(e, 0) + 1
    rim = np.array([e for e in count if count[e] == 1])
    setco(o, lap(co(o), rim, 12))
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    low = o.copy()
    low.data = o.data.copy()
    bpy.context.collection.objects.link(low)
    q = low.modifiers.new("d", "DECIMATE")
    q.ratio, q.use_collapse_triangulate = min(1, 2200 / (2 * len(low.data.polygons))), True
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.modifier_apply(modifier="d")
    q = o.modifiers.new("s", "SUBSURF")
    q.levels = q.render_levels = 1
    put(o, "cap", "linen", True)
    put(low, "cap", "linen", False)

    # the bundle: cloth wound round and round, held by two crossing bands
    top, long = chin[2] + .020 * hs, S["length"] * u
    cy = mid[1] + .012 * u
    t_ = [0, .05, .14, .30, .55, .80, .95, 1]
    wide = np.interp(np.linspace(0, 1, 200), t_, [.062, .070, S["shoulders"], S["shoulders"] * 1.0, S["shoulders"] * .90, S["foot"] * 1.12, S["foot"] * .86, .012])
    deep = np.interp(np.linspace(0, 1, 200), t_, [.052, .058, S["depth"], S["depth"] * 1.06, S["depth"] * .94, S["depth"] * .80, S["depth"] * .55, .010])
    soft = lambda a: np.convolve(np.pad(a, 9, mode="edge"), np.hanning(19) / np.hanning(19).sum(), "valid")
    wide, deep = soft(wide) * u, soft(deep) * u

    def bundle(nz, na):
        t, a = np.meshgrid(np.linspace(0, 1, nz), np.linspace(0, 2 * np.pi, na, endpoint=False), indexing="ij")
        W, D = np.interp(t, np.linspace(0, 1, 200), wide), np.interp(t, np.linspace(0, 1, 200), deep)
        ca, sa = np.cos(a), np.sin(a)
        p = np.stack([W * np.sign(ca) * abs(ca) ** .9, cy + D * sa - .012 * u * np.sin(np.pi * t), top - long * t], -1)
        q = (p.reshape(-1, 3) * P.stature).astype(np.float32)
        z = t * S["length"]
        turn = z / .062 + a / (2 * np.pi) + .10 * np.sin(2 * a + 1) + .05 * np.sin(9 * t + 3 * a)       # the winding: every turn lies on the one before
        fr, k = turn - np.floor(turn), np.floor(turn)
        h = .0040 * (1 - fr) ** .6 + .0012 * np.sin(k * 2.4) + .0012 * np.sin(8 * a + k * 5) * fr
        for s in (1, -1):                                      # the bands, crossing in front and behind
            g = z / .115 + s * (a - np.pi / 2) / np.pi + (.13 if s > 0 else 0)
            e = abs(g - np.floor(g) - .5)
            h += .0036 * ss(.155, .125, e) * (1 if s > 0 else .8) + .0006 * np.sin(40 * e) * (e < .14)
        h *= ss(0, .06, t) * ss(1, .93, t)
        h += ((fbm(q, 38, 3, 8) - .5) * .007 + (fbm(q * np.array([1, 1, .4], np.float32), 110, 2, 9) - .5) * .003).reshape(t.shape)
        out = np.stack([ca / np.maximum(W, 1e-3), sa / np.maximum(D, 1e-3), 0 * t], -1)
        out /= np.linalg.norm(out, axis=-1, keepdims=True)
        p += out * (h * u)[..., None]
        f = [(i * na + j, i * na + (j + 1) % na, (i + 1) * na + (j + 1) % na, (i + 1) * na + j) for i in range(nz - 1) for j in range(na)]
        return obj("b", p.reshape(-1, 3), f + [tuple(range(na))[::-1], tuple((nz - 1) * na + j for j in range(na))])
    hi, lo = bundle(420, 300), bundle(80, 56)
    for o in (hi, lo):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(o.data)
        bm.free()
    put(hi, "swaddle", "linen", True)
    put(lo, "swaddle", "linen", False)
    bpy.data.objects.remove(P.arm)
    d.mkdir(parents=True, exist_ok=True)
    np.savez(d / "cloth.npz", hem=-9.0, belt=0.0)
    np.savez(d / "swaddle.npz", mid=[0, cy, top - long * .45], under=cy + deep.max())
    bpy.ops.wm.save_as_mainfile(filepath=str(d / "geo.blend"))


def export(rec: dict) -> None:
    import export as ex
    ex.textures(rec)
    d = WORK / rec["id"]
    P = Person(rec)
    Z = np.load(d / "swaddle.npz")
    for light in (False, True):
        bpy.ops.wm.open_mainfile(filepath=str(d / "all.blend"))
        lo = [o for o in bpy.data.objects if o.type == "MESH" and o.get("hi", 1) == 0]
        for o in list(bpy.data.objects):
            if o not in lo:
                bpy.data.objects.remove(o)
        for o in lo:
            bpy.context.view_layer.objects.active = o
            o.modifiers.clear()
            if light or o["part"] == "swaddle":                  # the bundle is smooth: a body that is carried has at most 16,000 triangles
                m = o.modifiers.new("d", "DECIMATE")
                m.ratio, m.use_collapse_triangulate = .25 if light else .72, True
                bpy.ops.object.modifier_apply(modifier="d")
            while len(o.data.uv_layers) > 1:
                o.data.uv_layers.remove(o.data.uv_layers[1])
            o.data.uv_layers[0].name = "uv"
            uv2 = o.data.uv_layers.new(name="UV2")
            uv2.data.foreach_set("uv", [.5 / 16, 1.0] * len(o.data.loops))
            for a in [a.name for a in o.data.attributes if a.name.startswith("own")]:
                o.data.attributes.remove(o.data.attributes[a])
            o.data.materials.clear()
            plain = f"mat_{rec['id']}_plain"                    # the name the import settings give the material by
            o.data.materials.append(bpy.data.materials.get(plain) or bpy.data.materials.new(plain))
        bpy.ops.object.select_all(action="DESELECT")
        for o in lo:
            o.select_set(True)
        bpy.context.view_layer.objects.active = lo[0]
        bpy.ops.object.join()
        o = lo[0]
        x = (co(o) - np.array([0, Z["under"], Z["mid"][2]])) * P.stature
        setco(o, np.stack([-x[:, 0], x[:, 2], -x[:, 1]], 1))     # on the back, the head toward +Y (-Z in Godot)
        o.name = o.data.name = "Body"
        out = str(ROOT / ex.STEM.format(rec["id"])) + ("_light" if light else "") + ".glb"
        bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_materials="EXPORT", export_cameras=False, export_lights=False, export_animations=False)
        print("light" if light else "detailed", sum(len(p.vertices) - 2 for p in o.data.polygons), "size", np.ptp(co(o), axis=0).round(3))
    ex.settings(rec)


if __name__ == "__main__":
    R = recipe(sys.argv[1])
    if len(sys.argv) > 2:
        {"shapes": shapes, "export": export}[sys.argv[2]](R)
    else:
        for step in (["swaddle.py", R["id"], "shapes"], ["atlas.py", R["id"]], ["paint.py", R["id"]], ["head.py", R["id"]], ["swaddle.py", R["id"], "export"]):
            subprocess.run([sys.executable, str(HERE / step[0]), *step[1:]], check=True)
