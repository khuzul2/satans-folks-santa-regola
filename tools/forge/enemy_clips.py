"""Builds the per-creature pose clip sets of task P3-E (Blender 5.3, headless, deterministic).

Run: python tools/gd.py forge tools/forge/enemy_clips.py <set>      (set = struck, shade, demon, brigand, revived, straw_man, penitent, cross_bearer, sister, thrall;
                                                                      no argument or "all": every set)
Writes assets/forged/characters/clips/<set>_clips.glb (animations only, on the 65-bone skeleton under Armature/) and <set>_clips.json
(length, loop, key times, hit window, footstep times per clip). tools/import/enemy_clip_libraries.gd turns each into an AnimationLibrary with markers.
The clips themselves are formulas and key lists in tools/forge/enemy_poses.py; the pose maths is the one of tools/forge/pose_clips.py (character axes,
top-down accumulation), with an Euler order per bone so that an upper arm is hung and then swung.
"""
from __future__ import annotations

import math
import os
import shutil
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import enemy_poses as ep  # noqa: E402
import enemy_variety as ev  # noqa: E402

# P3-M: the sets whose walks and attacks were rewritten so that no two types move alike (enemy_variety.py)
VARIED = {"struck": ev.struck, "brigand": ev.brigand, "revived": ev.revived, "thrall": ev.thrall, "penitent": lambda b: ev.penitent(b, False),
          "cross_bearer": lambda b: ev.penitent(b, True), "sister": ev.sister}

OUT = fc.ROOT / "assets" / "forged" / "characters" / "clips"
FPS = 30
FPS_OF = {"shade": 60}                    # sets with moves too fast for a key every 1/30 s: they jerk from key to key (animation/fps in the .glb.import too)


def import_armature() -> bpy.types.Object:
    fc.reset_scene()
    src = next(fc.LIB_DIR.glob("quaternius-universal-base-characters/models/*/quaternius-universal-base-characters/*superhero-male-full-body_rigged.glb"))
    tmp = fc._tmp_dir / "body.glb"
    shutil.copyfile(("\\\\?\\" if os.name == "nt" else "") + os.path.normpath(str(src)), tmp)     # long paths on Windows
    bpy.ops.import_scene.gltf(filepath=str(tmp))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o is not arm:
            bpy.data.objects.remove(o)
    arm.name = "Armature"
    return arm


def euler(bone: str, e: list) -> Euler:
    return Euler([math.radians(a) for a in e], ep.ORDERS.get(bone, "XYZ"))


def apply_pose(arm: bpy.types.Object, deltas: dict, pelvis_offset: list) -> None:
    total: dict = {}
    for b in arm.data.bones:
        pb = arm.pose.bones[b.name]
        parent_total = total[b.parent.name] if b.parent else Matrix.Identity(3)
        d = deltas.get(b.name)
        mine = d.to_matrix() if d is not None else Matrix.Identity(3)
        tot = mine @ parent_total
        total[b.name] = tot
        brest = b.matrix_local.to_3x3()
        prest = b.parent.matrix_local.to_3x3() if b.parent else Matrix.Identity(3)
        rest_local = prest.inverted() @ brest
        des_arm = tot @ brest
        par_pose = parent_total @ prest
        local_pose = par_pose.inverted() @ des_arm
        basis = rest_local.inverted() @ local_pose
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = basis.to_quaternion()
        pb.location = (0.0, 0.0, 0.0)
    off = Vector(pelvis_offset)
    if off.length > 0:
        pel = arm.pose.bones["pelvis"]
        pel.location = pel.bone.matrix_local.to_3x3().inverted() @ off


def build_clip(arm: bpy.types.Object, spec: dict, fps: int) -> dict:
    name = spec["clip"]
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    times = []
    for k in spec["keys"]:
        frame = 1 + round(k["t"] * fps)
        deltas = {b: euler(b, e) for b, e in k.get("bones", {}).items()}
        apply_pose(arm, deltas, k.get("pelvis_offset", [0, 0, 0]))
        for pb in arm.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=frame, group=pb.name)
        arm.pose.bones["pelvis"].keyframe_insert("location", frame=frame, group="pelvis")
        times.append(k["t"])
    arm.animation_data.action = None
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, act)
    info = {"length": spec["length"], "loop": bool(spec.get("loop", False)), "key_times": times}
    if "hit" in spec:
        info["hit"] = spec["hit"]
    if "steps" in spec:
        info["steps"] = spec["steps"]
    return info


def main() -> None:
    args = fc.recipe_args()
    want = args[0] if args else "all"
    sets = list(ep.SETS) if want == "all" else [want]
    OUT.mkdir(parents=True, exist_ok=True)
    for sname in sets:
        arm, fps = import_armature(), FPS_OF.get(sname, FPS)
        bpy.context.view_layer.objects.active = arm
        report: dict = {"set": sname, "clips": {}, "skeleton_bones": len(arm.data.bones), "fps": fps}
        clip_list = ep.SETS[sname]()
        if sname in VARIED:
            clip_list = VARIED[sname](clip_list)
        for spec in clip_list:
            report["clips"][spec["clip"]] = build_clip(arm, spec, fps)
            arm.pose.bones["pelvis"].location = (0, 0, 0)
        for pb in arm.pose.bones:
            pb.rotation_quaternion = (1, 0, 0, 0)
        bpy.context.scene.frame_start = 1
        bpy.context.scene.frame_end = fps * 4
        bpy.context.scene.render.fps = fps
        glb = OUT / f"{sname}_clips.glb"
        bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", export_yup=True, use_selection=False, export_animations=True,
                                  export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_materials="NONE", export_cameras=False, export_lights=False)
        report["file"] = glb.relative_to(fc.ROOT).as_posix()
        fc.write_report(OUT / f"{sname}_clips.json", report)
        fc.log(f"enemy_clips {sname}: {len(report['clips'])} clips")


main()
