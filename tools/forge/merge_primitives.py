"""merge_primitives.py (M0-13), run INSIDE Blender (python tools/gd.py forge tools/forge/merge_primitives.py <recipe>).

Godot refuses meshes with more than 256 surfaces. Two modular-ruins pieces (support-center 305, support-left 294) have one
primitive per brick. This joins every mesh object of the glb into one, which Blender collapses to one slot per material, and
exports it (images are not embedded: the flat-colour materials are remapped at import). Same geometry, same triangle count.
Recipe: {"library": "<dir or $ASSET_LIBRARY>", "pieces": [{"src": "<path under library>", "out": "<repo-relative glb>"}], "report": "<repo-relative json>"}
"""
import json
import os
import sys

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def main() -> None:
    recipe = json.load(open(sys.argv[sys.argv.index("--") + 1]))
    lib = os.environ.get("ASSET_LIBRARY", recipe.get("library", r"C:\dev\_assets_for_games"))
    report = {}
    for piece in recipe["pieces"]:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=os.path.join(lib, piece["src"]))
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        before = sum(len(m.data.polygons) for m in meshes)
        prims_before = sum(len(m.data.materials) for m in meshes)
        bpy.ops.object.select_all(action="DESELECT")
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
        joined = bpy.context.view_layer.objects.active
        for o in list(bpy.data.objects):
            if o is not joined:
                bpy.data.objects.remove(o)
        joined.name = os.path.basename(piece["out"]).replace(".glb", "")
        # drop unused slots and merge identical-material slots
        bpy.ops.object.material_slot_remove_unused()
        out = os.path.join(ROOT, piece["out"])
        os.makedirs(os.path.dirname(out), exist_ok=True)
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
                                  export_image_format="NONE", export_yup=True)
        mats = [s.material.name for s in joined.material_slots if s.material]
        report[piece["out"]] = {"polygons_before": before, "polygons_after": len(joined.data.polygons),
                                "slots_before": prims_before, "slots_after": len(mats), "materials": sorted(set(mats))}
        print("[merge_primitives]", piece["out"], report[piece["out"]])
    json.dump(report, open(os.path.join(ROOT, recipe["report"]), "w"), indent=1, sort_keys=True)


main()
