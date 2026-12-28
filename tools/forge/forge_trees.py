"""forge_trees.py (M0-13): tree LODs and billboard cards, run INSIDE Blender (python tools/gd.py forge ...).

Recipe (written by tools/forge/build_trees.py): content_src/models/trees.json
  per tree: LOD1/LOD2 by the Decimate modifier (collapse, ratio from the recipe; deterministic) exported to
  assets/forged/nature/<tree>_lod1.glb / _lod2.glb (no embedded images: materials keep their library names and are remapped at import),
  two side renders (front, side; unlit emission of the SHARED look: foliage texture x tint, bark flat) into <raw>/<tree>_a.png and _b.png,
  and a crossed-card glb assets/forged/nature/<tree>_bb.glb whose UVs address the tree's cells in the atlas that
  tools/forge/build_trees.py packs from the renders (layout: recipe 'atlas').
Writes <raw>/report.json with triangles per level, bounds and card size.
Usage: blender --background --factory-startup --python forge_trees.py -- recipe.json
"""
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from stored import stored  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def clear() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(path: str) -> list:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def meshes() -> list:
    return [o for o in bpy.data.objects if o.type == "MESH"]


def tris(objs: list) -> int:
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for o in objs:
        me = o.evaluated_get(dg).to_mesh()
        n += sum(len(p.vertices) - 2 for p in me.polygons)
        o.evaluated_get(dg).to_mesh_clear()
    return n


def bounds(objs: list):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    return lo, hi


def export(path: str) -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_image_format="NONE", export_yup=True, export_cameras=False, export_lights=False)


def make_lod(src: str, ratio: float, out: str) -> int:
    clear()
    import_glb(src)
    objs = meshes()
    for o in objs:
        bpy.context.view_layer.objects.active = o
        m = o.modifiers.new("lod", "DECIMATE")
        m.decimate_type = "COLLAPSE"
        m.ratio = ratio
        m.use_collapse_triangulate = True
    n = tris(objs)
    export(out)
    return n


def emission_material(name: str, spec: dict) -> bpy.types.Material:
    mat = bpy.data.materials.new(name + "_bb")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emi = nt.nodes.new("ShaderNodeEmission")
    tint = spec["tint"]
    if spec["type"] == "flat":
        emi.inputs["Color"].default_value = (spec["color"][0], spec["color"][1], spec["color"][2], 1.0)
        nt.links.new(emi.outputs["Emission"], out.inputs["Surface"])
        return mat
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(stored(os.path.join(ROOT, spec["image"])))
    img.image.colorspace_settings.name = "sRGB"
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    mul.inputs[7].default_value = (tint[0], tint[1], tint[2], 1.0)
    nt.links.new(img.outputs["Color"], mul.inputs[6])
    nt.links.new(mul.outputs[2], emi.inputs["Color"])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(img.outputs["Alpha"], mix.inputs[0])
    nt.links.new(tr.outputs["BSDF"], mix.inputs[1])
    nt.links.new(emi.outputs["Emission"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    return mat


def render_views(tree: dict, recipe: dict, raw: str) -> dict:
    clear()
    import_glb(os.path.join(ROOT, tree["src"]))
    objs = meshes()
    mats = recipe["materials"]
    for o in objs:
        for i, slot in enumerate(o.material_slots):
            base = slot.material.name.split(".")[0]
            slot.material = emission_material(base, mats[base])
    lo, hi = bounds(objs)
    size = hi - lo
    cw, ch = recipe["cell"]
    w = max(size.x, size.y)
    h = size.z
    ppm = min(cw / (w * 1.04), ch / (h * 1.04))
    card_w, card_h = cw / ppm, ch / ppm
    cx, cy = (lo.x + hi.x) / 2, (lo.y + hi.y) / 2
    z0 = lo.z
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.cycles.seed = 1
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = cw, ch
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.render.filter_size = 1.0
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = card_h
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    zc = z0 + card_h / 2
    views = {"a": ((cx, cy - 60, zc), (math.radians(90), 0, 0)), "b": ((cx + 60, cy, zc), (math.radians(90), 0, math.radians(90)))}
    for key, (loc, rot) in views.items():
        cam.location = loc
        cam.rotation_euler = rot
        sc.render.filepath = os.path.join(raw, "%s_%s.png" % (tree["id"], key))
        bpy.ops.render.render(write_still=True)
    return {"center": [cx, cy], "base_z": z0, "card": [card_w, card_h], "bounds": [list(lo), list(hi)]}


def make_card(tree: dict, info: dict, recipe: dict, out: str) -> None:
    clear()
    atlas_w, atlas_h = recipe["atlas"]
    cw, ch = recipe["cell"]
    cols = atlas_w // cw
    cx, cy = info["center"]
    cwm, chm = info["card"]
    z0 = info["base_z"]
    me = bpy.data.meshes.new("Billboard")
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    for key, cell in (("a", tree["cell_a"]), ("b", tree["cell_b"])):
        col, row = cell % cols, cell // cols
        u0, u1 = col * cw / atlas_w, (col + 1) * cw / atlas_w
        vt, vb = 1.0 - row * ch / atlas_h, 1.0 - (row + 1) * ch / atlas_h
        if key == "a":
            pts = [(cx - cwm / 2, cy, z0), (cx + cwm / 2, cy, z0), (cx + cwm / 2, cy, z0 + chm), (cx - cwm / 2, cy, z0 + chm)]
        else:
            pts = [(cx, cy - cwm / 2, z0), (cx, cy + cwm / 2, z0), (cx, cy + cwm / 2, z0 + chm), (cx, cy - cwm / 2, z0 + chm)]
        uvs = [(u0, vb), (u1, vb), (u1, vt), (u0, vt)]
        vs = [bm.verts.new(p) for p in pts]
        f = bm.faces.new(vs)
        for loop, uv in zip(f.loops, uvs):
            loop[uvl].uv = uv
    bm.to_mesh(me)
    bm.free()
    mat = bpy.data.materials.new("Billboard")
    me.materials.append(mat)
    ob = bpy.data.objects.new(tree["id"] + "_bb", me)
    bpy.context.scene.collection.objects.link(ob)
    export(out)


def main() -> None:
    recipe = json.load(open(sys.argv[sys.argv.index("--") + 1]))
    raw = os.path.join(ROOT, recipe["raw_dir"])
    out_dir = os.path.join(ROOT, recipe["out_dir"])
    os.makedirs(raw, exist_ok=True)
    os.makedirs(out_dir, exist_ok=True)
    report = {}
    for tree in recipe["trees"]:
        src = os.path.join(ROOT, tree["src"])
        entry = {"lod_tris": {}}
        clear()
        import_glb(src)
        entry["lod_tris"]["lod0"] = tris(meshes())
        for lvl, ratio in enumerate(recipe["lod_ratios"], start=1):
            out = os.path.join(out_dir, "%s_lod%d.glb" % (tree["id"], lvl))
            if tree.get("own_lods"):                             # forged with its levels: only counted
                clear()
                import_glb(out)
                entry["lod_tris"]["lod%d" % lvl] = tris(meshes())
            else:
                entry["lod_tris"]["lod%d" % lvl] = make_lod(src, ratio, out)
        info = render_views(tree, recipe, raw)
        make_card(tree, info, recipe, os.path.join(out_dir, "%s_bb.glb" % tree["id"]))
        entry.update(info)
        report[tree["id"]] = entry
        print("[forge_trees] %s %s" % (tree["id"], entry["lod_tris"]))
    json.dump(report, open(os.path.join(raw, "report.json"), "w"), indent=1, sort_keys=True)


main()
