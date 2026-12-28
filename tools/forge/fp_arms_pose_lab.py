"""Pose lab (P3-U): builds the forge's rig headless, solves the hand poses of fp_arms_poses.py and renders them with their test cylinders.

Run: blender --background --factory-startup --python tools/forge/fp_arms_pose_lab.py -- [pose ...] [--out DIR] [--side r]
"""
from __future__ import annotations

import importlib.util
import math
import os
import sys
from pathlib import Path

os.environ["FP_ARMS_NO_MAIN"] = "1"
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import fp_arms_poses as P  # noqa: E402


def load_forge():
    spec = importlib.util.spec_from_file_location("fa", HERE / "forge_fp_arms_artist.py")
    fa = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(fa)
    return fa


def build_rig(fa):
    src = fa.read_source()
    sides = {p: fa.Side(src, p) for p in ("L_", "R_")}
    co = fa.deform(src, sides)
    arm = fa.build_armature(src, sides)
    obj = fa.make_mesh(src, co, arm)
    return arm, obj


def texture(obj, root: Path):
    path = root / "content_src/models/arms/fp_skin_albedo.png"           # there only after forge_fp_arms_artist.py ran on this machine
    if not path.exists():
        return
    mat = obj.data.materials[0]
    img = bpy.data.images.load(str(path))
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    nt.links.new(tex.outputs["Color"], bs.inputs["Base Color"])


def pose_mesh(arm, obj, hand: "P.Hand", poses: dict, bones_rot: dict):
    """Applies bones_rot {bone: (cumulative delta 3x3, new origin)} as pose-bone matrices on the armature."""
    bpy.context.view_layer.objects.active = arm
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for name, (D, o) in bones_rot.items():
        rb, ro = hand.rest[name]
        M = np.eye(4)
        M[:3, :3] = D @ rb
        M[:3, 3] = o
        arm.pose.bones[name].matrix = Matrix(M.tolist())
        bpy.context.view_layer.update()


def make_cyl(cyl: "P.Cyl", name="testcyl"):
    bpy.ops.mesh.primitive_cylinder_add(radius=cyl.r, depth=2 * cyl.h, vertices=48)
    o = bpy.context.active_object
    o.name = name
    z = cyl.d
    x = P.unit(np.cross([0.0, 0.0, 1.0], z)) if abs(z[2]) < 0.99 else np.array([1.0, 0.0, 0.0])
    y = np.cross(z, x)
    M = np.eye(4)
    M[:3, 0], M[:3, 1], M[:3, 2], M[:3, 3] = x, y, z, cyl.c
    o.matrix_world = Matrix(M.tolist())
    mat = bpy.data.materials.new("cylmat")
    mat.diffuse_color = (0.2, 0.55, 0.95, 1.0)
    o.data.materials.append(mat)
    return o


def setup_render(w=900, h=700):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.display.shading.show_cavity = False
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.55, 0.55, 0.58)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 70
    return cam


def shot(cam, path: Path, centre: np.ndarray, direction: np.ndarray, up=(0, 0, 1), dist=0.42):
    d = P.unit(np.asarray(direction, float))
    cam.location = Vector(centre + d * dist)
    cam.rotation_euler = (-Vector(d)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def bones_for(hand: "P.Hand", poses: dict) -> dict:
    bones = {}
    for c, ds in poses.items():
        for k, (D, o) in enumerate(hand.chain_world(c, ds)):
            bones[hand.chain_bones[c][k]] = (D, o)
    return bones


def render_pose(arm, obj, hand: "P.Hand", sol: dict, outdir: Path, tag: str):
    for o in [o for o in bpy.data.objects if o.name.startswith("testcyl")]:
        bpy.data.objects.remove(o)
    pose_mesh(arm, obj, hand, sol["poses"], bones_for(hand, sol["poses"]))
    cyl = sol["cyl"]
    ctr = cyl.c if cyl is not None else P.palm_centre(hand)
    if cyl is not None:
        make_cyl(cyl)
    cam = bpy.context.scene.camera
    d = cyl.d if cyl is not None else hand.f
    views = {"palm": hand.n + hand.f * 0.2, "knuckle": -hand.n * 0.6 - hand.f * 0.4, "thumb": hand.g, "pinky": -hand.g, "axis": d, "back": -hand.n}
    sgn = 1.0
    for nm, v in views.items():
        shot(cam, outdir / f"{tag}_{nm}.png", ctr, np.asarray(v) * sgn, dist=0.30)


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(argv[argv.index("--out") + 1]) if "--out" in argv else Path(os.environ.get("P3U_OUT", r"C:\dev\sfsr-review\p3u\blender"))
    out.mkdir(parents=True, exist_ok=True)
    names = [a for i, a in enumerate(argv) if not a.startswith("--") and argv[max(i - 1, 0)] != "--out"]
    side = "r"
    if "--side" in argv:
        side = argv[argv.index("--side") + 1]
        names = [n for n in names if n != side]
    root = HERE.parents[1]
    fa = load_forge()
    arm, obj = build_rig(fa)
    texture(obj, root)
    setup_render()
    hand = P.Hand(arm, obj, side)
    for name in names:
        j, sol = P.solve_json(hand, name)
        if sol is None:
            sol = P.solve_named(hand, name)
        print("SOLVED", name, side, sol["extra"], sol["pen_mm"])
        for k, v in sol["reports"].items():
            print("   ", k, v)
        if "--norender" not in argv:
            render_pose(arm, obj, hand, sol, out, f"{name}_{side}")


if __name__ == "__main__" or "--python" in sys.argv:
    if os.environ.get("P3U_LAB_RUN", "1") == "1":
        main()
