"""Segmented villager body (art-direction.md 5.3 steps 4-6, 8; architecture.md 6.4; tasks M1-06 and the M2 enemy bodies).

Run: python tools/gd.py forge tools/forge/forge_segment_body.py content_src/characters/en_villager.json
Blender 5.3, headless, deterministic. Writes assets/forged/characters/<id>/<id>.glb and <id>.json.

What it does, in order:
  1. imports the library base body (male or female), keeps the 65-bone skeleton and the body mesh only
     (no eyes, eyebrows, hair, stray Icosphere: faces and hair belong to M1-04);
  2. welds and decimates it by collapse to the recipe's triangle target, protecting head and hands;
  3. dresses it plainly: smooths the heroic muscle, then pushes the vertices of garment regions out along their
     normal (tunic with flared hem, sleeves, hose, thicker boots, optional hood) and tints them with vertex colour.
     This is a one-surface body, not separate shells: nothing shows through because there is no body under the cloth;
  4. bisects the mesh on 12 fixed planes (neck, waist, shoulders, elbows, wrists, hips, knees) and assigns each face
     one of the 13 segments of art-direction.md 5.3;
  5. adds a closed stump cap (a small fan, own vertices, flat shaded) on both sides of every cut;
  6. writes segment ids, wear mask and cap markers to UV2 exactly as architecture.md 6.4 (inside Godot:
     x = (segment + 0.5) / 16, y in 0..0.9 wear, y = 1 + (partner + 0.5) / 16 for a cap; Blender gets 1 - y).

Bone order: the exporter sorts bone children alphabetically; the leading-underscore trick of forge_arms.py keeps the
library order.
"""
from __future__ import annotations

import math
import os
import shutil
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402

OUT_DIR = fc.ROOT / "assets" / "forged" / "characters"
SEGMENT_NAMES = ["torso", "head", "pelvis", "upper_arm_l", "lower_arm_l", "hand_l", "upper_arm_r", "lower_arm_r",
                 "hand_r", "upper_leg_l", "lower_leg_l", "upper_leg_r", "lower_leg_r"]
# (segment, partner) pairs: every cut is listed once, parent first
CUTS = [(0, 1), (0, 3), (0, 6), (3, 4), (4, 5), (6, 7), (7, 8), (0, 2), (2, 9), (2, 11), (9, 10), (11, 12)]
CAP_DOME_M = 0.008
CAP_MAX_RING = 12
SKELETON_BONES = 65


def hex_linear(c: str) -> tuple[float, float, float, float]:
    r, g, b = fc._hex(c)
    return (fc._srgb_to_linear(r), fc._srgb_to_linear(g), fc._srgb_to_linear(b), 1.0)


# ------------------------------------------------------------------------------------------------ import

def import_body(sex: str) -> tuple[bpy.types.Object, bpy.types.Object]:
    fc.reset_scene()
    pattern = f"quaternius-universal-base-characters/models/*/quaternius-universal-base-characters/*superhero-{sex}-full-body_rigged.glb"
    src = next(fc.LIB_DIR.glob(pattern))
    tmp = fc._tmp_dir / "body.glb"                  # the library path is longer than Windows' 260 characters
    shutil.copyfile("\\\\?\\" + os.path.normpath(str(src)), tmp)
    bpy.ops.import_scene.gltf(filepath=str(tmp))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.lower().startswith("superhero"))
    for o in list(bpy.data.objects):
        if o not in (arm, body):
            bpy.data.objects.remove(o)
    assert len(arm.data.bones) == SKELETON_BONES, "unexpected skeleton"
    body.name = "Body"
    body.data.name = "Body"
    return arm, body


def clean_mesh(body: bpy.types.Object) -> None:
    me = body.data
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[len(me.uv_layers) - 1])
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
    me.materials.clear()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.update()


def eval_tris(obj: bpy.types.Object) -> int:
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    m = ev.to_mesh()
    n = sum(len(p.vertices) - 2 for p in m.polygons)
    ev.to_mesh_clear()
    return n


def decimate(body: bpy.types.Object, arm: bpy.types.Object, target: int) -> dict:
    """Collapse decimation, head and hands protected through a vertex group. Bisects the ratio to the target."""
    for m in list(body.modifiers):
        body.modifiers.remove(m)
    keep = body.vertex_groups.new(name="_keep")
    head_like = [g.index for g in body.vertex_groups if g.name in ("Head", "neck_01") or g.name.startswith(
        ("hand_", "index_", "middle_", "pinky_", "ring_", "thumb_"))]
    protect = {"Head": 0.05}
    for v in body.data.vertices:
        w = 0.0
        for g in v.groups:
            name = body.vertex_groups[g.group].name
            if name in protect:
                w = max(w, protect[name] * g.weight)
            elif name.startswith(("hand_", "index_", "middle_", "pinky_", "ring_", "thumb_")):
                w = max(w, 0.0 * g.weight)
        if w > 0.05:
            keep.add([v.index], w, "REPLACE")
    mod = body.modifiers.new("Decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.use_collapse_triangulate = True
    mod.vertex_group = "_keep"
    mod.vertex_group_factor = 1.0
    mod.invert_vertex_group = True
    lo_r, hi_r = 0.05, 0.6
    before = sum(len(p.vertices) - 2 for p in body.data.polygons)
    for _ in range(9):
        mid = (lo_r + hi_r) / 2
        mod.ratio = mid
        n = eval_tris(body)
        if n > target:
            hi_r = mid
        else:
            lo_r = mid
    mod.ratio = lo_r
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    body.vertex_groups.remove(body.vertex_groups["_keep"])
    mod2 = body.modifiers.new("Armature", "ARMATURE")
    mod2.object = arm
    return {"source_triangles": before, "ratio": round(lo_r, 4), "after_decimate": fc.triangle_count(body)}


# ------------------------------------------------------------------------------------------------ geometry

class Frame:
    """Fixed planes taken from the library skeleton's rest pose (T-pose, Z up, left = +X, face toward -Y in Blender)."""

    def __init__(self, arm: bpy.types.Object, crotch_z: float) -> None:
        b = arm.data.bones
        self.z_neck = (b["neck_01"].head_local.z + b["Head"].head_local.z) / 2.0
        self.z_waist = b["spine_01"].head_local.z
        self.x_shoulder = b["upperarm_l"].head_local.x + 0.025
        self.x_elbow = b["lowerarm_l"].head_local.x
        self.x_wrist = b["hand_l"].head_local.x
        self.z_knee = b["calf_l"].head_local.z
        self.z_hip = crotch_z - 0.05
        self.z_arm_min = self.z_waist + 0.1
        self.z_head_top = b["Head"].tail_local.z
        self.z_ankle = b["foot_l"].head_local.z

    def seg(self, p: Vector) -> int:
        x, z = p.x, p.z
        ax = abs(x)
        left = x > 0.0
        if z >= self.z_neck:
            return 1
        if ax >= self.x_shoulder and z > self.z_arm_min:
            if ax < self.x_elbow:
                return 3 if left else 6
            if ax < self.x_wrist:
                return 4 if left else 7
            return 5 if left else 8
        if z >= self.z_waist:
            return 0
        if z >= self.z_hip:
            return 2
        if z >= self.z_knee:
            return 9 if left else 11
        return 10 if left else 12

    def planes(self) -> list[tuple[Vector, Vector]]:
        return [
            (Vector((0, 0, self.z_neck)), Vector((0, 0, 1))),
            (Vector((0, 0, self.z_waist)), Vector((0, 0, 1))),
            (Vector((self.x_shoulder, 0, 0)), Vector((1, 0, 0))), (Vector((-self.x_shoulder, 0, 0)), Vector((1, 0, 0))),
            (Vector((self.x_elbow, 0, 0)), Vector((1, 0, 0))), (Vector((-self.x_elbow, 0, 0)), Vector((1, 0, 0))),
            (Vector((self.x_wrist, 0, 0)), Vector((1, 0, 0))), (Vector((-self.x_wrist, 0, 0)), Vector((1, 0, 0))),
            (Vector((0, 0, self.z_hip)), Vector((0, 0, 1))),
            (Vector((0, 0, self.z_knee)), Vector((0, 0, 1))),
        ]


def find_crotch_z(body: bpy.types.Object) -> float:
    zs = sorted(v.co.z for v in body.data.vertices if abs(v.co.x) < 0.006 and 0.45 < v.co.z < 1.0)
    return zs[0]


def dress(body: bpy.types.Object, fr: Frame, rec: dict) -> dict[int, tuple[float, float, float, float]]:
    """Smooths the muscle, offsets garment regions along the normal and returns per-vertex colour and wear."""
    col = {k: hex_linear(v) for k, v in rec["colours"].items()}
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    # 1. soften the heroic muscle on torso and limbs (not the head, hands, feet)
    soft = [v for v in bm.verts if fr.z_ankle + 0.04 < v.co.z < fr.z_neck and not (abs(v.co.x) > fr.x_wrist - 0.02 and v.co.z > fr.z_arm_min)]
    for _ in range(3):
        bmesh.ops.smooth_vert(bm, verts=soft, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()
    hem = float(rec["tunic_hem_z"])
    boot = float(rec["boot_top_z"])
    t_off = float(rec.get("tunic_offset_m", 0.014))
    hood = rec.get("hood")
    colour: dict[int, tuple] = {}
    wear: dict[int, float] = {}
    offs: dict[int, Vector] = {}
    cy = 0.04
    for v in bm.verts:
        p = v.co.copy()
        s = fr.seg(p)
        ax = abs(p.x)
        n = v.normal.copy()
        c = col["skin"]
        off = 0.0
        w = 0.1
        if s == 1:
            if hood is not None and (p.z > fr.z_head_top - 0.065 or p.y > 0.01) and p.z > fr.z_neck + 0.01:
                c = col["hood"]
                off = float(hood["offset_m"])
                w = 0.3 if p.z < fr.z_neck + 0.05 else 0.1
            elif hood is not None and p.z < fr.z_neck + 0.035 and p.y > -0.02:
                c = col["hood"]
                off = float(hood["offset_m"]) * 0.6
        elif s in (0, 3, 6):
            c = col["tunic"]
            off = t_off
        elif s in (4, 7):
            if ax < fr.x_wrist - 0.05:
                c = col["sleeve"]
                off = t_off * 0.7
                if ax > fr.x_wrist - 0.09:
                    w = 0.55
        elif s == 2:
            c = col["tunic"] if p.z > hem - 0.0 or p.z > fr.z_hip else col["hose"]
            off = t_off
        elif s in (9, 11, 10, 12):
            if p.z > hem:
                c = col["tunic"]
                off = t_off
            elif p.z < boot:
                c = col["boots"]
                off = 0.013 + 0.006 * max(0.0, (boot - p.z) / boot)
                if p.z < 0.06:
                    w = 0.6
                if p.z > boot - 0.04:
                    w = 0.5
            else:
                c = col["hose"]
                off = 0.007
            if abs(p.z - hem) < 0.04:
                w = 0.55
        colour[v.index] = c
        wear[v.index] = w
        if s in (2, 9, 11) and hem < p.z < hem + 0.28:
            # flared tunic skirt: widest at the hem, pushed outward only where the normal already points away from the axis
            radial = Vector((p.x, p.y - cy, 0.0))
            if radial.length > 1e-4:
                radial.normalize()
                out = max(0.0, n.x * radial.x + n.y * radial.y)
                t = 1.0 - (p.z - hem) / 0.28
                n = n + radial * out
                off += 0.045 * out * t ** 1.5
        offs[v.index] = n.normalized() * off if n.length > 1e-6 else Vector()
    for v in bm.verts:
        side = 1.0 if v.co.x > 0 else -1.0
        v.co += offs[v.index]
        if fr.seg(Vector((side * 1.0, 0, v.co.z - offs[v.index].z))) in (9, 11, 10, 12) and v.co.x * side < 0.012:
            v.co.x = side * 0.012          # padding must not push the thighs through each other
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    return {k: (colour[k], wear[k]) for k in colour}  # type: ignore[return-value]


# -------------------------------------------------------------------------------------------- slice and caps

def bisect_all(bm: bmesh.types.BMesh, fr: Frame) -> None:
    for co, no in fr.planes():
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-6, clear_inner=False, clear_outer=False)
    bm.verts.ensure_lookup_table()


def order_ring(edges: list) -> list:
    adj: dict = {}
    for e in edges:
        a, b = e.verts
        adj.setdefault(a, []).append(b)
        adj.setdefault(b, []).append(a)
    start = edges[0].verts[0]
    ring = [start]
    prev, cur = None, start
    while True:
        nxt = [n for n in adj[cur] if n is not prev]
        if not nxt:
            break
        n = nxt[0]
        if n is start or n in ring:
            break
        ring.append(n)
        prev, cur = cur, n
    return ring


def build_segments(body: bpy.types.Object, fr: Frame, colours: dict, rec: dict) -> dict:
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    col_layer = bm.verts.layers.float_color.new("Col")
    # carry the dress colours over the bisect: store them on the vertices before they are split
    for v in bm.verts:
        v[col_layer] = colours[v.index][0]
    wear_layer = bm.verts.layers.float.new("wear")
    for v in bm.verts:
        v[wear_layer] = colours[v.index][1]
    bisect_all(bm, fr)
    seg_layer = bm.faces.layers.int.new("seg")
    for f in bm.faces:
        f[seg_layer] = fr.seg(f.calc_center_median())
    # cut edges, grouped by pair
    pairs: dict[tuple[int, int], list] = {}
    for e in bm.edges:
        if len(e.link_faces) == 2:
            a, b = e.link_faces[0][seg_layer], e.link_faces[1][seg_layer]
            if a != b:
                pairs.setdefault((min(a, b), max(a, b)), []).append(e)
    expected = {(min(a, b), max(a, b)) for a, b in CUTS}
    if set(pairs) != expected:
        raise RuntimeError(f"cut pairs differ: got {sorted(pairs)} expected {sorted(expected)}")
    dvert = bm.verts.layers.deform.active
    uv0 = bm.loops.layers.uv.verify()
    uv2 = bm.loops.layers.uv.new("UV2")
    # first pass: per-loop UV2 for the walls
    for f in bm.faces:
        s = f[seg_layer]
        for lo in f.loops:
            wv = lo.vert[wear_layer]
            u = (s + 0.5) / 16.0
            vv = max(0.0, min(0.9, wv))
            lo[uv2].uv = (u, 1.0 - vv)
    uv_of_vert: dict = {}
    for f in bm.faces:
        for lo in f.loops:
            uv_of_vert.setdefault(lo.vert, lo[uv0].uv.copy())
    caps: list[dict] = []
    cap_flat = []
    for (a, b), edges in sorted(pairs.items()):
        ring = order_ring(edges)
        if len(ring) != len(edges):
            raise RuntimeError(f"cut {a}-{b}: ring of {len(ring)} verts from {len(edges)} edges (not one closed loop)")
        centre_pos = sum((v.co for v in ring), Vector()) / len(ring)
        seg_centre = {}
        for seg in (a, b):
            sv = [lo.vert.co for f in bm.faces if f[seg_layer] == seg for lo in f.loops]
            seg_centre[seg] = sum(sv, Vector()) / len(sv)
        for own, partner in ((a, b), (b, a)):
            d = seg_centre[partner] - seg_centre[own]
            if abs(d.z) > abs(d.x):                    # horizontal planes (neck, waist, hips, knees) or vertical ones (arms)
                plane_dir = Vector((0.0, 0.0, 1.0 if d.z > 0 else -1.0))
            else:
                plane_dir = Vector((1.0 if d.x > 0 else -1.0, 0.0, 0.0))
            ring_o = list(ring)
            area = Vector()
            for i in range(len(ring_o)):
                area += (ring_o[i].co - centre_pos).cross(ring_o[(i + 1) % len(ring_o)].co - centre_pos)
            if area.dot(plane_dir) < 0:
                ring_o.reverse()
            step = max(1, math.ceil(len(ring_o) / CAP_MAX_RING))      # chords of a 12-gon sit 2 mm inside the stump: invisible
            ring_o = ring_o[::step]
            new = [bm.verts.new(v.co) for v in ring_o]
            cen = bm.verts.new(centre_pos + plane_dir * CAP_DOME_M)
            acc: dict[int, float] = {}
            for v, nv in zip(ring_o, new):
                nv[dvert].clear()
                for g, w in v[dvert].items():
                    nv[dvert][g] = w
                    acc[g] = acc.get(g, 0.0) + w / len(ring)
                nv[col_layer] = (0.24, 0.07, 0.06, 1.0)
            for g, w in acc.items():
                cen[dvert][g] = w
            cen[col_layer] = (0.24, 0.07, 0.06, 1.0)
            for i in range(len(new)):
                j = (i + 1) % len(new)
                f = bm.faces.new((new[i], new[j], cen))
                f[seg_layer] = own
                f.smooth = False
                for lo in f.loops:
                    src = ring_o[new.index(lo.vert)] if lo.vert in new else ring_o[0]
                    lo[uv0].uv = uv_of_vert.get(src, (0.0, 0.0))
                    lo[uv2].uv = ((own + 0.5) / 16.0, 1.0 - (1.0 + (partner + 0.5) / 16.0))
            caps.append({"segment": own, "partner": partner, "ring_vertices": len(ring), "cap_vertices": len(ring_o), "triangles": len(ring_o)})
    bm.normal_update()
    bm.to_mesh(body.data)
    # face smoothing: walls smooth, caps flat (done above through f.smooth)
    seg_counts = {}
    for f in bm.faces:
        seg_counts[f[seg_layer]] = seg_counts.get(f[seg_layer], 0) + len(f.verts) - 2
    bm.free()
    body.data.update()
    return {"caps": caps, "triangles_per_segment": {SEGMENT_NAMES[k]: seg_counts[k] for k in sorted(seg_counts)}}


def make_material(body: bpy.types.Object, mid: str) -> None:
    """One plain slot. master_skin will replace it; COLOR_0 carries the dress tint for the proof renders."""
    mat = bpy.data.materials.new(f"mat_{mid}_plain")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    body.data.materials.clear()
    body.data.materials.append(mat)
    for p in body.data.polygons:
        p.material_index = 0
    body.data.attributes.active_color_name = "Col"
    body.data.color_attributes.active_color = body.data.color_attributes["Col"]


def limit_weights(body: bpy.types.Object) -> None:
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="BONE_DEFORM", lock_active=False)


def main() -> None:
    args = fc.recipe_args()
    rec = fc.load_json(Path(args[0]) if os.path.isabs(args[0]) else fc.ROOT / args[0])
    cid = rec["id"]
    arm, body = import_body(rec["body"])
    bones_before = [b.name for b in arm.data.bones]
    clean_mesh(body)
    crotch = find_crotch_z(body)
    fr = Frame(arm, crotch)
    dec = decimate(body, arm, int(rec["target_triangles"]))
    cols = dress(body, fr, rec)
    fr.z_hip = find_crotch_z(body) - 0.05                 # the crotch moves with the padding: cut below where it ended up
    report_extra = build_segments(body, fr, cols, rec)
    make_material(body, cid)
    for m in list(body.modifiers):
        pass
    limit_weights(body)
    body.name = "Body"
    body.data.name = cid
    assert [b.name for b in arm.data.bones] == bones_before and len(bones_before) == SKELETON_BONES
    assert len(body.data.uv_layers) == 2
    arm.name = "Armature"          # the library clips address Armature/Skeleton3D:<bone>
    out = OUT_DIR / cid
    out.mkdir(parents=True, exist_ok=True)
    glb = out / (cid + ".glb")
    arm.data.bones["neck_01"].name = "_neck_01"
    fc.export_glb(glb)
    fc.rename_in_glb(glb, {"_neck_01": "neck_01"})
    lo, hi = fc.bounds(body)
    tris = fc.triangle_count(body)
    rep = {"id": cid, "kind": "library_derived", "source": f"quaternius-universal-base-characters/superhero-{rec['body']}-full-body_rigged",
           "recipe": f"content_src/characters/{cid}.json", "bones": len(bones_before), "bone_order_unchanged": True,
           "triangles": tris, "budget_triangles": 4000, "decimate": dec, "bounds": fc.bounds_godot(lo, hi),
           "planes": {"z_neck": round(fr.z_neck, 4), "z_waist": round(fr.z_waist, 4), "x_shoulder": round(fr.x_shoulder, 4),
                      "x_elbow": round(fr.x_elbow, 4), "x_wrist": round(fr.x_wrist, 4), "z_hip": round(fr.z_hip, 4),
                      "z_knee": round(fr.z_knee, 4), "crotch_z": round(crotch, 4)},
           "segments": SEGMENT_NAMES, "uv2": "x=(segment+0.5)/16; y 0..0.9 wear, y=1+(partner+0.5)/16 cap; Blender stores 1-y",
           "materials": [m.name for m in body.data.materials], "file": glb.relative_to(fc.ROOT).as_posix(),
           "bytes": glb.stat().st_size, "garments": "surface offset and vertex tint (tunic, sleeves, hose, boots"
           + (", hood" if rec.get("hood") else "") + "); eyes, brows and hair left to M1-04",
           "units": "metres, Y up, skeleton rest pose of the library body (faces +Z like the library)"}
    rep.update(report_extra)
    fc.write_report(out / (cid + ".json"), rep)
    fc.log(f"{cid}: tris={tris} (target {rec['target_triangles']}, source {dec['source_triangles']}) caps={len(rep['caps'])} bytes={rep['bytes']}")


main()
