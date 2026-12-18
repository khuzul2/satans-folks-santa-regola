"""First-person arms (art-direction.md 5.2, 5.5; M0-14): forearms and hands cut from the library body, skinned, with the
65-bone skeleton intact. Run: python tools/gd.py forge tools/forge/forge_arms.py content_src/models/held/fp_arms.recipe.json
(the recipe argument is only used for the source name; pass any existing json).
Writes assets/forged/fp_arms/fp_arms.glb and fp_arms.json. Blender 5.3.

Cut rule: a vertex stays when the sum of its weights on lowerarm_*, hand_* and every finger bone is above `keep_weight`;
faces that lose a vertex are deleted, so the open end is a clean ring near the elbow (sleeves cover it later).
"""
from __future__ import annotations

import os
import shutil
import sys
from pathlib import Path

import bmesh
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402

SOURCE = "quaternius-universal-base-characters/superhero-male-full-body_rigged"
KEEP_PREFIX = ("lowerarm_", "hand_", "index_", "middle_", "pinky_", "ring_", "thumb_")
KEEP_WEIGHT = 0.5


def main() -> None:
    fc.reset_scene()
    pack, name = SOURCE.split("/")
    src = next(fc.LIB_DIR.glob(f"{pack}/models/*/{pack}/*_{name}.glb"))
    tmp = fc._tmp_dir / "body.glb"                      # the library path is longer than Windows' 260 characters
    shutil.copyfile("\\\\?\\" + os.path.normpath(str(src)), tmp)
    bpy.ops.import_scene.gltf(filepath=str(tmp))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("SuperHero"))
    for o in list(bpy.data.objects):
        if o not in (arm, body):
            bpy.data.objects.remove(o)
    bones_before = [b.name for b in arm.data.bones]
    keep_groups = {g.index for g in body.vertex_groups if g.name.startswith(KEEP_PREFIX)}
    total_before = fc.triangle_count(body)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    dvert = bm.verts.layers.deform.active
    drop = []
    for v in bm.verts:
        w = sum(wt for gi, wt in v[dvert].items() if gi in keep_groups)
        if w <= KEEP_WEIGHT:
            drop.append(v)
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    body.name = "FPArms"
    body.data.name = "FPArms"
    body.data.materials.clear()
    body.data.materials.append(fc.flat_material("skin"))
    body.data.update()
    bones_after = [b.name for b in arm.data.bones]
    assert bones_before == bones_after and len(bones_after) == 65, "skeleton changed"
    lo, hi = fc.bounds(body)
    fc.ARMS_OUT.mkdir(parents=True, exist_ok=True)
    glb = fc.ARMS_OUT / "fp_arms.glb"
    # The exporter writes bone children in alphabetical order, the library has neck_01 before clavicle_l. A leading
    # underscore sorts first; the name is put back inside the .glb afterwards, so the Godot bone order is the library's.
    arm.data.bones["neck_01"].name = "_neck_01"
    fc.export_glb(glb)
    fc.rename_in_glb(glb, {"_neck_01": "neck_01"})
    rep = {"id": "fp_arms", "kind": "library_cut", "source": SOURCE, "humanoid": True, "bones": len(bones_after),
           "bone_order_unchanged": True, "triangles": fc.triangle_count(body), "triangles_source_body": total_before,
           "budget_triangles": 6000, "keep_rule": f"sum of weights on {', '.join(KEEP_PREFIX)}* > {KEEP_WEIGHT}",
           "bounds": fc.bounds_godot(lo, hi), "materials": [m.name for m in body.data.materials],
           "file": glb.relative_to(fc.ROOT).as_posix(), "bytes": glb.stat().st_size,
           "units": "metres, Y up, forward -Z (Godot); skeleton rest pose of the library body"}
    fc.write_report(fc.ARMS_OUT / "fp_arms.json", rep)
    fc.log(f"fp_arms: tris={rep['triangles']} (body {total_before}) bones={rep['bones']} bytes={rep['bytes']}")


main()
