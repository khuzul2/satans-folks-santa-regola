"""Shared Blender helpers for forge_creatures.py (M2-16; art-direction.md 6, architecture.md 13).

Not run by itself. Blender 5.3 Python only. Everything is deterministic.

Conventions: Blender Z up, creature faces +Y (the glTF exporter makes that Godot -Z), origin on the ground at the middle of
the feet. Forged files are in metres. Materials in the glb are flat PBR slots named cr_*; Godot replaces them with master_skin through the import remap
(content_src/materials/skin_materials.json, tools/import/skin_materials.py). prepare_for_skin() makes the meshes fit master_skin.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector, Euler, Quaternion

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "forged" / "creatures"
SCENE_DIR = ROOT / "scenes" / "props" / "creatures"


def log(msg: str) -> None:
    print("[forge] " + msg, flush=True)


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(h: str) -> tuple[float, float, float, float]:
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b), 1.0)


def make_material(name: str, colour: str, rough: float = 0.9, double: bool = False) -> bpy.types.Material:
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = hex_rgba(colour)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    for key in ("Specular IOR Level", "Specular"):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = 0.15
            break
    mat.use_backface_culling = not double
    return mat


# ------------------------------------------------------------------------------------------------ actions
def prepare_for_skin(mesh_obj: bpy.types.Object) -> dict:
    """Make a creature mesh fit master_skin (architecture.md 6.4, shaders/master_skin.gdshader).

    master_skin is opaque and culls back faces, so single-sided materials (wings, comb: use_backface_culling False) get a reversed
    duplicate of every face. UV2 is written in Godot terms (the exporter flips V, so Blender stores 1 - y): x = 0.5 / 16 (segment 0,
    never hidden), y = a wear and blood mask 0..0.9 that is high on legs, belly and the lower body and low on the back.
    """
    me = mesh_obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    double_idx = {i for i, m in enumerate(me.materials) if m is not None and not m.use_backface_culling}
    flip = [f for f in bm.faces if f.material_index in double_idx]
    if flip:
        res = bmesh.ops.duplicate(bm, geom=flip)
        dup = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
        bmesh.ops.reverse_faces(bm, faces=dup)
        for f in dup:
            f.smooth = False
        for f in flip:
            f.smooth = False
    bm.normal_update()
    lo_z = min(v.co.z for v in bm.verts)
    hi_z = max(v.co.z for v in bm.verts)
    span = max(hi_z - lo_z, 1e-6)
    uv0 = bm.loops.layers.uv.verify()
    uv2 = bm.loops.layers.uv.get("UV2") or bm.loops.layers.uv.new("UV2")
    for f in bm.faces:
        for lo in f.loops:
            c = lo.vert.co
            h = (c.z - lo_z) / span
            wob = 0.5 + 0.5 * math.sin(c.x * 61.0 + c.y * 47.0 + c.z * 83.0)
            y = max(0.0, min(0.9, 0.10 + 0.62 * (1.0 - h) ** 1.4 + 0.14 * wob))
            lo[uv2].uv = (0.5 / 16.0, 1.0 - y)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return {"double_sided_faces_duplicated": len(flip), "uv_layers": [u.name for u in me.uv_layers]}


def fcurves_of(act: bpy.types.Action) -> list:
    if hasattr(act, "fcurves"):
        return list(act.fcurves)
    out = []
    for layer in act.layers:
        for strip in layer.strips:
            for cb in strip.channelbags:
                out += list(cb.fcurves)
    return out


def assign_action(arm: bpy.types.Object, act: bpy.types.Action) -> None:
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    try:
        if act.slots:
            arm.animation_data.action_slot = act.slots[0]
    except (AttributeError, TypeError):
        pass


def triangle_count(obj: bpy.types.Object) -> int:
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def mesh_bounds_world(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    mw = obj.matrix_world
    vs = [mw @ v.co for v in obj.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return lo, hi


def to_godot(v: Vector) -> list[float]:
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, sort_keys=True)
        f.write("\n")


def export_glb(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_image_format="AUTO", export_yup=True, export_apply=False,
        use_selection=False, export_materials="EXPORT", export_cameras=False, export_lights=False, export_extras=False,
        export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
        export_optimize_animation_size=True, export_skins=True, export_def_bones=False)


# ------------------------------------------------------------------------------------------------ meshes
class Parts:
    """Builds one skinned mesh from primitives; every vertex of a part is bound 100 % to one bone."""

    def __init__(self) -> None:
        self.bm = bmesh.new()
        self.group: dict[int, str] = {}           # vertex index (at the end) -> bone name, filled in finish
        self._tags: list[tuple[bmesh.types.BMVert, str]] = []
        self.mats: list[str] = []

    def _mat_index(self, name: str) -> int:
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def _finish_part(self, geom_verts: list, geom_faces: list, bone: str, mat: str) -> None:
        mi = self._mat_index(mat)
        for f in geom_faces:
            f.material_index = mi
        for v in geom_verts:
            self._tags.append((v, bone))

    def ellipsoid(self, centre: tuple, radii: tuple, bone: str, mat: str, segs: int = 8, rings: int = 5,
                  rot: tuple = (0.0, 0.0, 0.0)) -> None:
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=1.0)
        verts = res["verts"]
        m = (Matrix.Translation(centre) @ Euler(rot).to_matrix().to_4x4()
             @ Matrix.Diagonal(Vector((radii[0], radii[1], radii[2], 1.0))))
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        self._finish_part(verts, faces, bone, mat)

    def cone(self, base: tuple, tip: tuple, r1: float, r2: float, bone: str, mat: str, segs: int = 5, cap: bool = False) -> None:
        a, b = Vector(base), Vector(tip)
        d = b - a
        length = d.length
        res = bmesh.ops.create_cone(self.bm, cap_ends=cap, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=length)
        verts = res["verts"]
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation((a + b) / 2) @ rot, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        self._finish_part(verts, faces, bone, mat)

    def poly(self, pts: list[tuple], bone: str, mat: str) -> None:
        """A flat polygon (counter-clockwise seen from the side the face is meant to show; double-sided materials hide the rest)."""
        verts = [self.bm.verts.new(p) for p in pts]
        face = self.bm.faces.new(verts)
        self._finish_part(verts, [face], bone, mat)

    def build(self, name: str, bones: list[str]) -> bpy.types.Object:
        # merge doubles only inside one part is not needed: parts do not share vertices
        self.bm.verts.ensure_lookup_table()
        index_of = {v: i for i, v in enumerate(self.bm.verts)}
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        for b in bones:
            obj.vertex_groups.new(name=b)
        groups = {g.name: g for g in obj.vertex_groups}
        for v, bone in self._tags:
            groups[bone].add([index_of[v]], 1.0, "REPLACE")
        for m in self.mats:
            mesh.materials.append(bpy.data.materials[m])
        for p in mesh.polygons:
            p.use_smooth = False
        self.bm.free()
        return obj


def make_armature(name: str, bones: dict[str, tuple]) -> bpy.types.Object:
    """bones: name -> (head, tail, parent or None). Heads/tails in armature (= world) space, roll 0."""
    arm_data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for bname, (head, tail, parent) in bones.items():
        eb = arm_data.edit_bones.new(bname)
        eb.head, eb.tail = Vector(head), Vector(tail)
        eb.roll = 0.0
        if parent:
            eb.parent = made[parent]
        made[bname] = eb
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def bind(mesh_obj: bpy.types.Object, arm: bpy.types.Object) -> None:
    mesh_obj.parent = arm
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm


class Poser:
    """Keys bones with rotations/offsets given in WORLD axes (Blender: +Y forward, +Z up, +X the creature's left)."""

    def __init__(self, arm: bpy.types.Object, fps: int) -> None:
        self.arm = arm
        self.fps = fps
        bpy.context.scene.render.fps = fps
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
        self.rest = {pb.name: pb.bone.matrix_local.to_3x3() for pb in arm.pose.bones}

    def new_action(self, name: str, length_frames: int) -> bpy.types.Action:
        act = bpy.data.actions.new(name)
        assign_action(self.arm, act)
        self.length = length_frames
        for pb in self.arm.pose.bones:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
        return act

    def pose(self, bone: str, rot: tuple = (0.0, 0.0, 0.0), move: tuple = (0.0, 0.0, 0.0)) -> None:
        """rot: world-axis Euler degrees (X pitch, Y roll, Z yaw), applied about the bone head; move: world metres."""
        m = self.rest[bone]
        rw = Euler((math.radians(rot[0]), math.radians(rot[1]), math.radians(rot[2])), "XYZ").to_matrix()
        pb = self.arm.pose.bones[bone]
        pb.rotation_quaternion = (m.inverted() @ rw @ m).to_quaternion()
        pb.location = m.inverted() @ Vector(move)

    def key(self, frame: int) -> None:
        for pb in self.arm.pose.bones:
            pb.keyframe_insert("location", frame=frame)
            pb.keyframe_insert("rotation_quaternion", frame=frame)

    def reset_all(self) -> None:
        for pb in self.arm.pose.bones:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)

    def clip(self, name: str, frames: int, fn, loop: bool = True) -> bpy.types.Action:
        """fn(t, p): t in [0,1) over the clip (for a loop the last key repeats frame 0); sets poses with self.pose."""
        act = self.new_action(name, frames)
        last = frames
        for f in range(0, last + 1):
            t = f / frames
            self.reset_all()
            fn(t if not (loop and f == last) else 0.0, self)
            self.key(f)
        act["loop"] = loop
        return act


def eval_world(arm: bpy.types.Object, act: bpy.types.Action, bone: str, frames: list[int], tail: bool = False) -> list[Vector]:
    assign_action(arm, act)
    out = []
    for f in frames:
        bpy.context.scene.frame_set(f)
        pb = arm.pose.bones[bone]
        out.append(arm.matrix_world @ (pb.tail if tail else pb.head))
    return out
