"""Pose clips the animation library lacks (art-direction.md 5.4; task M2-17). Blender 5.3, headless, deterministic.

Run: python tools/gd.py forge tools/forge/pose_clips.py content_src/characters/poses/<any>.json
(the argument only selects the folder: every *.json beside it is built; pass any of them.)
Writes assets/forged/characters/pose_clips.glb (animations only, on the 65-bone skeleton under Armature/) and
pose_clips.json (length, loop flag, key times per clip). tools/import/anim_library.gd merges them into the shared library.

Pose file format (content_src/characters/poses/<clip>.json):
  {"clip": "Cower", "length": 2.0, "loop": true, "sym": true,
   "keys": [{"t": 0.0, "pelvis_offset": [0, 0, -0.3],
             "bones": {"spine_01": [rx, ry, rz], "upperarm_l": [...]}}, ...]}
Rotations are degrees, Euler XYZ, expressed in CHARACTER axes (X to the character's left, Y backwards, Z up) and applied at the
bone's joint on top of everything the parent already does (so a forearm rotation adds to the upper arm's). With "sym": true a bone
ending in _l that has no _r partner in the same key gives the mirrored rotation (rx, -ry, -rz) to the _r bone.
Examples (left arm in the T-pose points +X): swing it down = +ry, forward (toward -Y) = -rz. Right arm: down = -ry, forward = +rz.
Thigh forward = -rx. Every key lists only the bones that move; the clip keys all 65 bones (rest where unlisted).
"""
from __future__ import annotations

import json
import math
import os
import shutil
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402

OUT = fc.ROOT / "assets" / "forged" / "characters"
FPS = 30


def import_armature() -> bpy.types.Object:
    fc.reset_scene()
    src = next(fc.LIB_DIR.glob("quaternius-universal-base-characters/models/*/quaternius-universal-base-characters/*superhero-male-full-body_rigged.glb"))
    tmp = fc._tmp_dir / "body.glb"
    shutil.copyfile("\\\\?\\" + os.path.normpath(str(src)), tmp)
    bpy.ops.import_scene.gltf(filepath=str(tmp))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o is not arm:
            bpy.data.objects.remove(o)
    arm.name = "Armature"
    return arm


def mirrored(name: str) -> str:
    return name[:-2] + "_r" if name.endswith("_l") else name


def key_bones(key: dict, sym: bool) -> dict[str, Euler]:
    out: dict[str, Euler] = {}
    for bone, e in key.get("bones", {}).items():
        out[bone] = Euler([math.radians(a) for a in e], "XYZ")
    if sym:
        for bone, e in list(out.items()):
            if bone.endswith("_l") and mirrored(bone) not in key.get("bones", {}):
                out[mirrored(bone)] = Euler((e.x, -e.y, -e.z), "XYZ")
    return out


def apply_pose(arm: bpy.types.Object, deltas: dict[str, Euler], pelvis_offset: list[float]) -> None:
    """Top-down: every bone gets (its own delta) @ (the parent's accumulated delta), all in character axes."""
    total: dict[str, Matrix] = {}
    for b in arm.data.bones:                                   # bones are stored parent-first
        pb = arm.pose.bones[b.name]
        parent_total = total[b.parent.name] if b.parent else Matrix.Identity(3)
        d = deltas.get(b.name)
        mine = d.to_matrix() if d is not None else Matrix.Identity(3)
        tot = mine @ parent_total
        total[b.name] = tot
        brest = b.matrix_local.to_3x3()
        prest = b.parent.matrix_local.to_3x3() if b.parent else Matrix.Identity(3)
        rest_local = prest.inverted() @ brest
        des_arm = tot @ brest                                   # desired armature-space orientation
        par_pose = parent_total @ prest                         # the parent's posed orientation
        local_pose = par_pose.inverted() @ des_arm
        basis = rest_local.inverted() @ local_pose
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = basis.to_quaternion()
        pb.location = (0.0, 0.0, 0.0)
    off = Vector(pelvis_offset)
    if off.length > 0:
        pel = arm.pose.bones["pelvis"]
        pel.location = pel.bone.matrix_local.to_3x3().inverted() @ off


def build_clip(arm: bpy.types.Object, spec: dict) -> dict:
    name = spec["clip"]
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    sym = bool(spec.get("sym", False))
    times = []
    for key in spec["keys"]:
        frame = 1 + round(key["t"] * FPS)
        apply_pose(arm, key_bones(key, sym), key.get("pelvis_offset", [0, 0, 0]))
        for pb in arm.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=frame, group=pb.name)
        arm.pose.bones["pelvis"].keyframe_insert("location", frame=frame, group="pelvis")
        times.append(key["t"])
    for fcu in act.fcurves if hasattr(act, "fcurves") else []:
        for kp in fcu.keyframe_points:
            kp.interpolation = "BEZIER"
    arm.animation_data.action = None
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, act)
    return {"length": spec["length"], "loop": bool(spec.get("loop", False)), "key_times": times, "bones_keyed": len(arm.pose.bones)}


def main() -> None:
    args = fc.recipe_args()
    folder = (Path(args[0]) if os.path.isabs(args[0]) else fc.ROOT / args[0]).parent
    arm = import_armature()
    specs = [fc.load_json(p) for p in sorted(folder.glob("*.json"))]
    report: dict = {"clips": {}, "skeleton_bones": len(arm.data.bones), "fps": FPS}
    bpy.context.view_layer.objects.active = arm
    for spec in specs:
        report["clips"][spec["clip"]] = build_clip(arm, spec)
        arm.pose.bones["pelvis"].location = (0, 0, 0)
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = FPS * 4
    bpy.context.scene.render.fps = FPS
    OUT.mkdir(parents=True, exist_ok=True)
    glb = OUT / "pose_clips.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", export_yup=True, use_selection=False,
                              export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
                              export_materials="NONE", export_cameras=False, export_lights=False)
    report["file"] = glb.relative_to(fc.ROOT).as_posix()
    fc.write_report(OUT / "pose_clips.json", report)
    fc.log(f"pose_clips: {len(specs)} clips {sorted(report['clips'])}")


main()
