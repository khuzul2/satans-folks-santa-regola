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

import bpy  # first: it provides bmesh and mathutils when Blender runs as a Python module
import bmesh
import mathutils
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import garment_kit as gk  # noqa: E402
import gear_moves as gv  # noqa: E402
import gown_moves as gm  # noqa: E402
import face_forms as ff  # noqa: E402
import ambush_forms as af  # noqa: E402
import enemy_forms as ef  # noqa: E402
import hair_forms as hf  # noqa: E402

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
    shutil.copyfile(("\\\\?\\" if os.name == "nt" else "") + os.path.normpath(str(src)), tmp)     # long paths on Windows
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
    before = sum(len(p.vertices) - 2 for p in body.data.polygons)
    ratio = collapse(body, mod, target, 0.05, 0.6)
    body.vertex_groups.remove(body.vertex_groups["_keep"])
    mod2 = body.modifiers.new("Armature", "ARMATURE")
    mod2.object = arm
    return {"source_triangles": before, "ratio": round(ratio, 4), "after_decimate": fc.triangle_count(body)}


def collapse(body: bpy.types.Object, mod: bpy.types.Modifier, target: int, lo_r: float, hi_r: float) -> float:
    """Bisects the ratio of the Decimate modifier to the target and applies it."""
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
    return lo_r


WRIST_HOLD_M = 0.03    # so much of the forearm stays with the hand: the relaxing and the cut at the wrist look at it


def decimate_trunk_and_legs(body: bpy.types.Object, arm: bpy.types.Object, target: int, fr: Frame, wrist_hold: float = WRIST_HOLD_M) -> dict:
    """Further collapse of trunk, arms and legs alone: every vertex of a face that reaches above the neck plane or past a wrist stays,
    so an approved face and the fingers never pay for new clothes."""
    for m in list(body.modifiers):
        body.modifiers.remove(m)
    co = [v.co for v in body.data.vertices]
    held = {i for p in body.data.polygons if any(co[i].z > fr.z_neck or (abs(co[i].x) > fr.x_wrist - wrist_hold and co[i].z > fr.z_arm_min) for i in p.vertices) for i in p.vertices}
    free = body.vertex_groups.new(name="_free")
    free.add([v.index for v in body.data.vertices if v.index not in held], 1.0, "REPLACE")      # an edge with a vertex of weight 0 is never collapsed
    mod = body.modifiers.new("Decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.use_collapse_triangulate = True
    mod.vertex_group = "_free"
    mod.vertex_group_factor = 1.0
    ratio = collapse(body, mod, target, 0.2, 1.0)
    body.vertex_groups.remove(body.vertex_groups["_free"])
    mod2 = body.modifiers.new("Armature", "ARMATURE")
    mod2.object = arm
    return {"body_ratio": round(ratio, 4), "vertices_held": len(held), "after_decimate": fc.triangle_count(body)}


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
        self.arm_axis = ((b["upperarm_l"].head_local.z + b["hand_l"].head_local.z) / 2.0, (b["upperarm_l"].head_local.y + b["hand_l"].head_local.y) / 2.0)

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


def seg_of_head_u(fr: Frame, z: float, head_h: float) -> float:
    return (z - fr.z_neck) / head_h


def beard_zone(p: Vector, u: float) -> bool:
    """Beard region of a male head (same rule in bake_body_albedo.py): jaw, chin and cheeks, a gap at the mouth."""
    ax = abs(p.x)
    if p.y > 0.015 or ax > 0.082:
        return False
    if u > 0.22 + 0.16 * gk.smooth(0.025, 0.075, ax):
        return False
    return not (ax < 0.03 and 0.235 < u < 0.30)


def wimple_oval(p: Vector, u: float) -> float:
    return (p.x / 0.066) ** 2 + ((u - 0.40) / 0.36) ** 2


def head_rule(kind: str, p: Vector, u: float, hs: dict) -> tuple[str, float, float, Vector]:
    """Head dress by type: (colour key, offset, wear, position shift). Face texels stay skin. A beard overrides bare skin only."""
    res = _head_rule(kind, p, u, hs)
    if hs.get("beard") and res[0] == "skin" and beard_zone(p, u):
        return ("hair", 0.009 + 0.006 * gk.n3(p, hs["seed"] + 2.0, 45.0, 45.0, 30.0) + 0.006 * gk.smooth(0.12, 0.0, u), 0.35, Vector())
    return res


def _head_rule(kind: str, p: Vector, u: float, hs: dict) -> tuple[str, float, float, Vector]:
    skin = ("skin", 0.0, 0.1, Vector())
    y = p.y
    ax = abs(p.x)
    side_back = (ax > 0.07 and u > 0.30 and y > -0.045)
    if kind == "hair":
        if u > 0.80 or (y > 0.012 and u > 0.40) or (ax > 0.07 and u > 0.60 and y > -0.03):
            tuft = 0.005 * gk.n3(p, hs["seed"], 38.0)
            return ("hair", 0.007 + tuft + 0.005 * gk.smooth(0.8, 1.0, u), 0.35, Vector())
        return skin
    if kind == "cap":
        if u > 0.72:
            return ("cap", 0.012 + 0.006 * gk.smooth(0.82, 1.0, u), 0.40, Vector())
        if (y > 0.012 and u > 0.40) or side_back and u > 0.55:
            return ("hair", 0.006 + 0.004 * gk.n3(p, hs["seed"], 40.0), 0.35, Vector())
        return skin
    if kind == "coif":
        if u > 0.68 or (y > -0.005 and u > 0.03) or (ax > 0.075 and u > 0.25 and y > -0.045):
            return ("coif", 0.013 + 0.004 * gk.n3(p, hs["seed"], 30.0), 0.30, Vector())
        return skin
    if kind == "hood":
        if u > 0.62 or (y > -0.03 and u > 0.02) or (ax > 0.07 and u > 0.22 and y > -0.06):
            rim = gk.smooth(-0.02, -0.075, y) * 0.5
            peak = gk.smooth(0.78, 1.0, u) * gk.smooth(-0.02, 0.09, y)
            sh = Vector((0.0, 0.05 * peak, 0.085 * peak))
            return ("hood", 0.026 + 0.009 * rim + 0.012 * peak, 0.30 if u < 0.3 else 0.15, sh)
        return skin
    if kind == "wimple":
        front = y < -0.03
        ov = wimple_oval(p, u)
        if front and 1.0 <= ov < 1.26 and u > 0.50:        # a line of hair showing at the edge of the linen
            return ("hair", 0.010, 0.30, Vector())
        if not (front and ov < 1.0):
            fold = 0.007 * gk.n3(p, hs["seed"] + 1.0, 14.0, 14.0, 3.5)           # vertical folds
            return ("wimple", 0.022 + 0.014 * gk.smooth(0.80, 1.0, u) + 0.006 * gk.smooth(0.55, 0.7, u) + fold, 0.30, Vector())
        return skin
    return skin


def slim_body(bm: bmesh.types.BMesh, fr: Frame, rec: dict) -> None:
    """Less muscle under the cloth: narrows the chest and shoulders, thins the arms around their axis. Segment planes stay where
    the skeleton puts them (the arms from the elbow out are not moved, only thinned)."""
    sl = rec.get("slim")
    if not sl:
        return
    sx = float(sl.get("torso_x", 1.0))
    sy = float(sl.get("torso_y", 1.0))
    af = float(sl.get("arm", 1.0))
    trunk = [v for v in bm.verts if fr.z_waist - 0.05 < v.co.z < fr.z_neck and abs(v.co.x) < fr.x_shoulder + 0.02]
    cy = sum(v.co.y for v in trunk) / max(1, len(trunk))
    ax0 = fr.x_shoulder
    arm_axis_z = fr.arm_axis[0]
    arm_axis_y = fr.arm_axis[1]
    for v in bm.verts:
        p = v.co
        ax = abs(p.x)
        sgn = 1.0 if p.x >= 0 else -1.0
        tw = gk.smooth(fr.z_waist - 0.15, fr.z_waist + 0.06, p.z) * (1.0 - gk.smooth(fr.z_neck - 0.10, fr.z_neck + 0.01, p.z))
        if tw > 0.0:
            sxz = 1.0 - (1.0 - sx) * tw
            delta = (1.0 - sxz) * ax0
            if ax <= ax0:
                nx = ax * sxz
            else:
                nx = ax - delta * (1.0 - gk.smooth(ax0, ax0 + 0.07, ax))
            if ax < ax0:                                 # arm roots keep their own centre line
                p.y = cy + (p.y - cy) * (1.0 - (1.0 - sy) * tw)
            p.x = sgn * nx
        # arms: radial thinning about the arm axis from the shoulder to just above the wrist
        if af < 1.0 and ax > ax0 - 0.04:
            dz = p.z - arm_axis_z
            dy = p.y - arm_axis_y
            dist = math.hypot(dz, dy)
            near = 1.0 - gk.smooth(0.085, 0.135, dist)
            ramp = gk.smooth(ax0 - 0.04, ax0 + 0.05, ax) * (1.0 - gk.smooth(fr.x_wrist - 0.07, fr.x_wrist + 0.01, ax))
            f = 1.0 - (1.0 - af) * near * ramp
            p.z = arm_axis_z + dz * f
            p.y = arm_axis_y + dy * f
    bm.normal_update()


def dress(bm: bmesh.types.BMesh, fr: Frame, rec: dict) -> dict:
    """Smooths the muscle, then sets colour, wear and the garment offset of every body vertex (one surface: the body is the cloth).
    Returns measures the extras and the report need."""
    col = {k: hex_linear(v) for k, v in rec["colours"].items()}
    cl = bm.verts.layers.float_color["Col"]
    wl = bm.verts.layers.float["wear"]
    seed = float(rec.get("seed", 1))
    style = rec["style"]
    tn = rec["tunic"]
    lg = rec["legs"]
    head = rec["head"]
    bm.verts.ensure_lookup_table()
    soft = [v for v in bm.verts if fr.z_ankle + 0.04 < v.co.z < fr.z_neck and not (abs(v.co.x) > fr.x_wrist - 0.02 and v.co.z > fr.z_arm_min)]
    for _ in range(3):
        bmesh.ops.smooth_vert(bm, verts=soft, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    # a loose garment hides the heroic muscle: torso and arms get a harder smoothing (limbs below the knee keep their shape)
    trunk = [v for v in bm.verts if fr.z_waist - 0.12 < v.co.z < fr.z_neck - 0.03]
    for _ in range(int(rec["tunic"].get("trunk_smooth", 6))):
        bmesh.ops.smooth_vert(bm, verts=trunk, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    slim_body(bm, fr, rec)
    bm.normal_update()
    head_z = [v.co.z for v in bm.verts if v.co.z > fr.z_neck]
    head_top = max(head_z)
    head_h = head_top - fr.z_neck
    belt = float(tn["belt_z"])
    t_off = float(tn["offset_m"])
    s_off = float(tn["sleeve_offset_m"])
    blouse = float(tn.get("blouse_m", 0.0))
    fold_m = float(tn.get("fold_m", 0.01))
    cuff_x = fr.x_wrist - float(tn.get("cuff_back_m", 0.075))
    roll = float(tn.get("cuff_roll_m", 0.01))
    cuff_len = float(tn.get("cuff_len_m", 0.05))        # a long cuff is a tight undersleeve that comes out of a wide one
    shoe_top = float(lg["shoe_top_z"])
    toe = float(lg.get("toe_m", 0.03))
    crotch = fr.z_hip + 0.05
    hs = {"seed": seed, "beard": bool(head.get("beard"))}
    new_pos: dict[int, Vector] = {}
    for v in bm.verts:
        p = v.co.copy()
        s = fr.seg(p)
        ax = abs(p.x)
        n = v.normal.copy()
        key = "skin"
        off = 0.0
        w = 0.10
        shift = Vector()
        if s == 1:
            u = (p.z - fr.z_neck) / head_h
            key, off, w, shift = head_rule(head["type"], p, u, hs)
        elif s == 0:
            key = "tunic"
            off = t_off
            w = 0.22
            if p.z > fr.z_neck - 0.05 and ax < 0.10:    # shirt collar showing at the neck
                key = "shirt" if style != "gambeson" else "tunic"
                off = t_off * (0.55 if style != "gambeson" else 1.25)
                w = 0.35
            else:
                bl = blouse * gk.smooth(belt + 0.0, belt + 0.06, p.z) * (1.0 - gk.smooth(belt + 0.10, belt + 0.26, p.z))
                off += bl
                off += fold_m * gk.n3(p, seed, 7.0, 7.0, 2.2) * gk.smooth(fr.z_neck - 0.15, belt + 0.1, p.z)
                if style == "gambeson":
                    ph = p.z / 0.062 + 0.45 * gk.n3(p, seed + 9.0, 6.0, 6.0, 3.0) + 0.12 * math.sin(p.z * 31.0 + seed)
                    qd = 0.5 + 0.5 * math.sin(ph * 2.0 * math.pi)
                    off += 0.005 * qd * gk.smooth(belt, belt + 0.12, p.z)
                if rec.get("head", {}).get("type") == "wimple" and p.z > fr.z_neck - 0.07:
                    key = "wimple"
                    off = t_off * 0.9 + 0.008
                if style == "gambeson" and abs(p.x) < 0.14 and rec.get("tabard") and p.z < fr.z_neck - 0.16:
                    key = "tabard"
                    off += 0.006
        elif s == 2:
            key = "tunic" if p.z > belt - 0.03 else "hose"
            off = t_off * 0.55 if p.z < belt else t_off
            w = 0.2
            if style == "gambeson" and rec.get("tabard") and abs(p.x) < 0.14 and p.z > belt - 0.03:
                key = "tabard"
        elif s in (3, 6):
            key = "sleeve"
            off = s_off
            w = 0.2
            off += 0.35 * fold_m * gk.n3(p, seed + 4.0, 9.0, 9.0, 9.0)
        elif s in (4, 7):
            if ax < cuff_x - cuff_len:
                key = "sleeve"
                off = s_off * 0.85
                w = 0.2
                off += 0.35 * fold_m * gk.n3(p, seed + 4.0, 9.0, 9.0, 9.0)
            elif ax < cuff_x:
                key = "cuff"
                off = s_off * 0.85 + roll
                w = 0.6
            else:
                key = "skin"
                if ax < cuff_x + 0.03:
                    w = 0.4
        elif s in (5, 8):
            key = "skin"
        else:                                           # legs
            if p.z < shoe_top:
                key = "shoes"
                off = 0.011 + 0.003 * max(0.0, (shoe_top - p.z) / shoe_top)
                w = 0.65 if p.z < 0.035 else 0.4
                cx = 0.114 if p.x > 0 else -0.114
                t = gk.smooth(-0.03, -0.13, p.y)
                shift = Vector(((cx - p.x) * 0.30 * t, -toe * t, -p.z * 0.30 * t))
            elif p.z < float(lg["wrap_top_z"]) and s in (10, 12):
                key = "wrap"
                off = 0.009
                w = 0.30
            else:
                key = "hose"
                off = 0.007
                w = 0.22
        v_col = col.get(key) or col["skin"]
        if style == "kirtle" and key == "tunic":
            key = "tunic"
        v[cl] = v_col
        v[wl] = w
        new_pos[v.index] = p + (n.normalized() * off if n.length > 1e-6 else Vector()) + shift
    for v in bm.verts:
        pos = new_pos[v.index]
        side = 1.0 if v.co.x > 0 else -1.0
        if fr.seg(Vector((side * 1.0, 0, v.co.z))) in (9, 11, 10, 12) and pos.x * side < 0.012:
            pos.x = side * 0.012          # padding must not push the thighs through each other
        v.co = pos
    bm.normal_update()
    return {"head_top": head_top, "head_h": head_h, "crotch": crotch}


# ------------------------------------------------------------------------------------------------ extras

def build_extras(kit: gk.Kit, fr: Frame, rec: dict, dm: dict) -> dict:
    """Skirt, belt, pouch, scabbard, apron, tabard panels, hood cape, cap brim, wimple lappet: lofts with a forced segment id."""
    col = {k: hex_linear(v) for k, v in rec["colours"].items()}
    tn = rec["tunic"]
    style = rec["style"]
    seed = float(rec.get("seed", 1))
    belt = float(tn["belt_z"])
    hem = float(tn["hem_z"])
    crotch = dm["crotch"]
    head = rec["head"]
    head_top = dm["head_top"]
    head_h = dm["head_h"]
    notes: dict = {}

    def skirt_point(z_top: float, z_hem: float, t: float, th: float, hem_z_col: float, base: float, flare: float, fold: float, k: float,
                    phase: float) -> Vector:
        z = z_top + (hem_z_col - z_top) * t
        cx, cy, ax, ay = kit.section(z)
        f = 1.04 + 0.28 * gk.smooth(crotch + 0.04, crotch - 0.05, z)
        ax = max(ax * f, 0.15)
        ay = max(ay * f, 0.10)
        if tn.get("hang"):                                 # wool hangs from the hips: it never turns in again under them
            for zz in (z_top - 0.12, crotch + 0.04, crotch - 0.03):
                if z < zz:
                    _cx, _cy, hx, hy = kit.section(zz)
                    ax, ay = max(ax, hx * 1.04), max(ay, hy * 1.04)
        r = base + flare * t ** 1.4 + fold * math.sin(k * th + phase + 1.2 * gk.n3(Vector((th, seed, z)), seed, 1.3)) * t ** 0.8
        return Vector((cx + (ax + r) * math.cos(th), cy + (ay + r) * math.sin(th), z))

    def skirt_weights(z_top: float, z_hem: float):
        def fn(p: Vector, k: int, i: int) -> dict:
            _cx, cy, _ax, _ay = kit.section(max(p.z, crotch))
            return gm.weights(tuple(p), cy, z_top, z_hem, fr.z_knee, tn)
        return fn

    # ---- skirt (tunic skirt, kirtle skirt, gambeson skirt)
    z_top = belt + 0.02 if style != "kirtle" else fr.z_waist - 0.02
    n_cols = int(tn.get("skirt_cols", 36))
    rings_n = int(tn.get("skirt_rings", 5))
    base = float(tn.get("skirt_base_m", 0.026))
    top = float(tn.get("skirt_top_m", base))              # the waist ring alone: a skirt with room for the thighs still closes at the belt
    flare = float(tn.get("skirt_flare_m", 0.045))
    foldm = float(tn.get("skirt_fold_m", 0.018))
    rag = float(tn.get("skirt_ragged_m", 0.03))
    hems = []
    for i in range(n_cols):
        th = 2.0 * math.pi * i / n_cols
        # three octaves of wear plus a per-thread jitter: long slow droop, short tears, fine fraying
        h = hem + rag * (0.7 * gk.n3(Vector((th * 1.7, seed, 0.3)), seed, 1.0) + 0.45 * gk.n3(Vector((th * 5.3, seed, 0.9)), seed, 1.0)
                         + 0.30 * gk.n3(Vector((th * 13.0, seed, 1.7)), seed, 1.0))
        h += rag * 0.5 * (math.modf(abs(math.sin(i * 12.9898 + seed * 78.233)) * 43758.5453)[0] - 0.5)
        tear = gk.n3(Vector((th, seed * 0.7, 1.1)), seed, 2.1)
        if tear > 0.42:
            h -= rag * (0.6 + 2.0 * (tear - 0.42))      # a torn lappet, deeper the more the noise peaks
        elif tear < -0.5:
            h += rag * 0.5 * (-0.5 - tear) * 4.0          # a bitten-off bit: the hem rides up
        hems.append(h)
    skirt_rings = []
    for k in range(rings_n + 1):
        t = k / rings_n
        skirt_rings.append([skirt_point(z_top, hem, t, 2.0 * math.pi * i / n_cols, hems[i], base if k else top, flare, foldm, float(tn.get("skirt_folds", 4.0)), seed) for i in range(n_cols)])
    skirt_col = col[tn.get("skirt_key", "tunic")]
    kit.loft(skirt_rings, 2, lambda k, i: skirt_col if k < rings_n else skirt_col, lambda k, i: 0.18 + 0.55 * (k / rings_n) ** 2,
             "skirt", weights=skirt_weights(z_top, hem), uv_z=(hem - 0.1, z_top))
    kit.gown = {"rings": skirt_rings, "weights": skirt_weights(z_top, hem), "top": z_top}
    seat_in = bool(tn.get("seat_in", "stride_heel_m" in tn))
    if seat_in:                                                # a runner leans: the seat under the gown is drawn in, or it comes through at the back
        seat = [(v, kit.section(v.co.z)[1]) for v in kit.body_verts if crotch - 0.04 < v.co.z < belt - 0.03 and abs(v.co.x) < 0.25]
        for v, cy in seat:
            if v.co.y > cy:
                v.co.y -= (v.co.y - cy) * 0.30 * gk.smooth(belt - 0.03, belt - 0.08, v.co.z)
    notes["skirt_tris"] = 2 * n_cols * rings_n

    # ---- belt
    cx, cy, ax, ay = kit.section(belt)
    tight = float(tn.get("belt_tight_m", 0.0))             # a thin waist: the belt closer to the body
    ax, ay = ax - tight, ay - tight
    bz0, bz1 = belt + 0.026, belt - 0.026
    nb = 18
    belt_rings = [kit.ellipse_ring(bz0, cx, cy, ax + 0.012, ay + 0.012, nb), kit.ellipse_ring(bz0 - 0.004, cx, cy, ax + 0.034, ay + 0.034, nb),
                  kit.ellipse_ring(bz1 + 0.004, cx, cy, ax + 0.034, ay + 0.034, nb), kit.ellipse_ring(bz1, cx, cy, ax + 0.012, ay + 0.012, nb)]
    # on a gown the belt moves with the gown's top, or it comes through the cloth when a runner leans
    kit.loft(belt_rings, 2, col["belt"], 0.35, "belt", weights=(lambda _p, _k, _i: {"pelvis": 1.0}) if seat_in else None)
    kit.gown["belt"] = belt_rings[1:3]
    # buckle: a small bright-ish box at the front
    kit.stiffen(kit.box(Vector((cx, cy - ay - 0.040, belt)), Vector((0.035, 0.012, 0.042)), Matrix.Identity(3), 2, col.get("buckle", col["belt"]), 0.5))
    if rec.get("belt", {}).get("pouch"):
        kit.stiffen(kit.box(Vector((-(ax + 0.030), cy - 0.045, belt - 0.075)), Vector((0.05, 0.085, 0.10)), Matrix.Rotation(math.radians(-6), 3, "Y"), 2,
                            col.get("pouch", col["belt"]), 0.5))
    if rec.get("belt", {}).get("scabbard"):
        sheath = kit.box(Vector((ax + 0.055, cy + 0.03, belt - 0.30)), Vector((0.034, 0.030, 0.58)), Matrix.Rotation(math.radians(-14), 3, "X"), 2,
                         col.get("scabbard", col["belt"]), 0.45)
        sheath += kit.box(Vector((ax + 0.055, cy + 0.075, belt - 0.02)), Vector((0.05, 0.05, 0.05)), Matrix.Identity(3), 2, col.get("scabbard", col["belt"]), 0.45)
        kit.stiffen(sheath, only=gv.SCABBARD_BONES)

    # ---- apron (front panel over the skirt)
    ap = rec.get("apron")
    if ap:
        a_top = z_top - 0.005
        a_hem = hem + float(ap.get("above_hem_m", 0.07))
        over_gown = "stride_pull" in tn
        cols_n = 17
        span = math.radians(float(ap.get("half_angle_deg", 52))) * 2.0
        start = -math.pi / 2 - span / 2
        rings = []
        for k in range(5):
            t = k / 4
            ring = []
            for i in range(cols_n):
                th = start + span * i / (cols_n - 1)
                z_h = a_hem + 0.012 * gk.n3(Vector((th * 2, seed, 0.5)), seed, 1.0) + 0.010 * gk.n3(Vector((th * 9, seed, 0.5)), seed, 1.0) + 0.006 * (math.modf(abs(math.sin(i * 7.31 + seed)) * 991.7)[0] - 0.5)
                ring.append(skirt_point(a_top, a_hem, t, th, z_h, base + 0.016, flare * 0.9, foldm * 0.8, 4.0, seed) + Vector((0, 0, 0)))
            rings.append(ring)
        if over_gown:                                          # laid on the gown's own faces, 26 mm out: no fold of it comes through
            half = max(2, round(span / (4.0 * math.pi / n_cols) * 2.0))
            mid = round(1.5 * n_cols) * 1.0                    # the column at the front (three quarters round), in half columns

            def on_gown(level: float, c: float) -> Vector:
                k0 = min(int(level * rings_n), rings_n - 1)
                kf = level * rings_n - k0
                i0 = math.floor(c)
                cf = c - i0
                p = [skirt_rings[k][i % n_cols] for k in (k0, k0 + 1) for i in (i0, i0 + 1)]
                q = (p[0] * (1.0 - cf) + p[1] * cf) * (1.0 - kf) + (p[2] * (1.0 - cf) + p[3] * cf) * kf
                gx, gy, _ax, _ay = kit.section(max(q.z, crotch))
                out = Vector((q.x - gx, q.y - gy, 0.0)).normalized()
                return q + out * 0.026

            rings = []
            low = (z_top - a_hem) / (z_top - hem)
            for level in [k / rings_n for k in range(rings_n) if k / rings_n < low - 0.05] + [low]:
                ring = []
                for h in range(-half, half + 1):
                    worn = 0.05 * gk.n3(Vector((h * 0.9, seed, 0.5)), seed, 1.0) if level == low else 0.0
                    ring.append(on_gown(gk.clamp01(level + worn), (mid + h) / 2.0))
                rings.append(ring)
        kit.loft(rings, 2, col["apron"], lambda k, i: 0.30 + 0.4 * (k / (len(rings) - 1)) ** 2, "panel", wrap=False, weights=skirt_weights(z_top, hem) if over_gown else skirt_weights(a_top, a_hem),
                 uv_z=(a_hem, a_top))
        notes["apron"] = True

    # ---- tabard panels (watchman): front and back
    tb = rec.get("tabard")
    if tb:
        t_hem = float(tb["hem_z"])
        for centre in (-math.pi / 2, math.pi / 2):
            cols_n = 9
            span = math.radians(float(tb.get("half_angle_deg", 40))) * 2.0
            start = centre - span / 2
            rings = []
            for k in range(6):
                t = k / 5
                ring = []
                for i in range(cols_n):
                    th = start + span * i / (cols_n - 1)
                    z_h = t_hem + 0.02 * gk.n3(Vector((th * 2.3, seed + (centre > 0), 0.5)), seed, 1.0)
                    ring.append(skirt_point(belt + 0.03, t_hem, t, th, z_h, base + 0.020, flare * 0.7, foldm * 0.7, 3.0, seed))
                rings.append(ring)
            kit.loft(rings, 2, col["tabard"], lambda k, i: 0.28 + 0.5 * (k / 5) ** 2, "panel", wrap=False,
                     weights=skirt_weights(belt + 0.03, t_hem), uv_z=(t_hem, belt + 0.03))
        notes["tabard"] = True

    # ---- headwear extras
    ht = head["type"]
    if ht == "cap":
        zb = fr.z_neck + 0.70 * head_h
        cx, cy, ax, ay = kit.section(zb, band=0.012)
        r0 = 0.016
        rings = [kit.ellipse_ring(zb + 0.004, cx, cy, ax + r0, ay + r0, 16), kit.ellipse_ring(zb - 0.016, cx, cy, ax + r0 + 0.034, ay + r0 + 0.040, 16),
                 kit.ellipse_ring(zb - 0.026, cx, cy, ax + r0 + 0.036, ay + r0 + 0.042, 16)]
        kit.loft(rings, 1, col["cap"], 0.45, "head", double=True)
    if ht in ("hood",) and not head.get("no_cape"):
        zt = fr.z_neck + 0.03
        cx, cy, ax, ay = kit.section(zt, band=0.02)
        z1, z2 = fr.z_neck - 0.055, fr.z_neck - 0.125
        s1 = kit.section(z1, band=0.02, xmax=0.20)
        n_c = 18
        hood_hem = []
        for i in range(n_c):
            th = 2.0 * math.pi * i / n_c
            hood_hem.append(z2 - 0.02 * (0.5 + 0.5 * gk.n3(Vector((th * 2.0, seed, 0.2)), seed, 1.0)) - (0.03 if gk.n3(Vector((th, seed, 2.0)), seed, 1.7) > 0.45 else 0.0))
        rings = [kit.ellipse_ring(zt, cx, cy, ax + 0.03, ay + 0.03, n_c),
                 kit.ellipse_ring(z1, cx, cy + 0.0, max(s1[2], 0.14) + 0.06, s1[3] + 0.05, n_c),
                 [Vector((cx + (0.245 + 0.015 * gk.n3(Vector((i, 0, 0)), seed, 1.9)) * math.cos(2 * math.pi * i / n_c), cy + 0.150 * math.sin(2 * math.pi * i / n_c),
                          hood_hem[i])) for i in range(n_c)]]
        kit.loft(rings, 1, col["cape"], lambda k, i: 0.3 + 0.35 * k / 2, "head")
        notes["cape"] = True
    if ht == "wimple":
        n_c = 9
        span = math.radians(150)
        start = math.pi / 2 - span / 2
        z_a = fr.z_neck + 0.06
        z_b = fr.z_neck - 0.14
        rings = []
        for k in range(5):
            t = k / 4
            z = z_a + (z_b - z_a) * t
            cx, cy, ax, ay = kit.section(min(z, fr.z_neck + 0.03), band=0.02, xmax=0.18)
            rad = 0.028 + 0.025 * t
            ring = []
            for i in range(n_c):
                th = start + span * i / (n_c - 1)
                hem_j = 0.012 * gk.n3(Vector((th * 3.0, seed, 0.3)), seed, 1.0) * t
                ring.append(Vector((cx + (ax + rad + 0.05 * t) * math.cos(th), cy + (ay + rad + 0.01) * math.sin(th) + 0.012 * t, z + hem_j)))
            rings.append(ring)
        kit.loft(rings, 1, col["wimple"], lambda k, i: 0.3 + 0.3 * k / 4, "head", wrap=False, uv_z=(z_b, z_a))
        notes["lappet"] = True
    return notes

# -------------------------------------------------------------------------------------------- slice and caps

def bisect_all(bm: bmesh.types.BMesh, fr: Frame) -> None:
    force = bm.faces.layers.int["force1"]
    for co, no in fr.planes():
        fl = [f for f in bm.faces if f[force] == 0]
        ed = {e for f in fl for e in f.edges}
        vs = {v for f in fl for v in f.verts}
        geom = list(vs) + list(ed) + fl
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


FLIP_DOT = 0.5                          # a triangle under the skirt may not turn further than this when a vertex goes


def _moved_uvs(v: bmesh.types.BMVert, u: bmesh.types.BMVert, layers: list) -> dict | None:
    """Texture places for the loops of v when it goes to u: each side of the edge between them brings its own (the edge may be a seam).
    None when a loop of v lies on neither side."""
    sides = []
    for f in v.link_faces:
        if u in f.verts:
            sides.append(tuple([next(lo for lo in f.loops if lo.vert is w)[ly].uv.copy() for ly in layers] for w in (v, u)))
    out = {}
    for lo in v.link_loops:
        to = next((new for old, new in sides if all((lo[ly].uv - uv).length < 1e-6 for ly, uv in zip(layers, old))), None)
        if to is None:
            return None
        out[lo] = to
    return out


def thin_under_skirt(bm: bmesh.types.BMesh, fr: Frame, excess: int) -> int:
    """Hips and thighs, hidden by the skirt, pay what a body is over its budget: vertex after vertex, the flattest first, goes to a neighbour. Everything
    the skirt does not hide stays: a new collapse of the body would move trunk and clothes (P3-56)."""
    force = bm.faces.layers.int["force1"]
    layers = [bm.loops.layers.uv[k] for k in range(len(bm.loops.layers.uv))]
    bm.normal_update()
    bm.verts.index_update()
    gone = 0
    while gone < excess:
        best = None
        for v in bm.verts:
            if not v.link_faces or any(f[force] or len(f.verts) != 3 for f in v.link_faces) \
                    or any(len(e.link_faces) != 2 or not fr.z_knee < e.other_vert(v).co.z < fr.z_waist for e in v.link_edges):
                continue
            around = {e.other_vert(v) for e in v.link_edges}
            for u in sorted(around, key=lambda o: o.index):
                if len({e.other_vert(u) for e in u.link_edges} & around) != 2:
                    continue
                uvs = _moved_uvs(v, u, layers)
                if uvs is None:
                    continue
                cost = 0.0
                for f in v.link_faces:
                    if u in f.verts:
                        continue
                    a, b, c = (u.co if w is v else w.co for w in f.verts)
                    n = (b - a).cross(c - a)
                    if n.length < 1e-9 or n.normalized().dot(f.normal) < FLIP_DOT:
                        cost = math.inf
                        break
                    cost = max(cost, abs((v.co - a).dot(n.normalized())))
                if cost < math.inf and (best is None or cost < best[0]):
                    best = (cost, v, u, uvs)
        if best is None:
            raise RuntimeError(f"hips and thighs pay {gone} of {excess} triangles")
        _, v, u, uvs = best
        for lo, places in uvs.items():
            for ly, uv in zip(layers, places):
                lo[ly].uv = uv
        before = len(bm.faces)
        bmesh.ops.weld_verts(bm, targetmap={v: u})
        gone += before - len(bm.faces)
        bm.normal_update()
        bm.verts.index_update()
    return gone


def build_segments(body: bpy.types.Object, bm: bmesh.types.BMesh, fr: Frame, rec: dict) -> dict:
    bm.verts.ensure_lookup_table()
    col_layer = bm.verts.layers.float_color["Col"]
    wear_layer = bm.verts.layers.float["wear"]
    force_layer = bm.faces.layers.int["force1"]
    thin_under_skirt(bm, fr, int(rec.get("under_skirt_tris", 0)))
    bisect_all(bm, fr)
    seg_layer = bm.faces.layers.int.new("seg")
    for f in bm.faces:
        forced = f[force_layer]
        f[seg_layer] = forced - 1 if forced > 0 else fr.seg(f.calc_center_median())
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
            dbg = [(round(e.verts[0].co.x, 2), round(e.verts[0].co.y, 2), round(e.verts[0].co.z, 2), e.link_faces[0][force_layer], e.link_faces[1][force_layer]) for e in edges[:60]]
            fc.log("DEBUG edges " + str(dbg))
            raise RuntimeError(f"cut {a}-{b}: ring of {len(ring)} verts from {len(edges)} edges (not one closed loop)")
        centre_pos = sum((v.co for v in ring), Vector()) / len(ring)
        seg_centre = {}
        for seg in (a, b):
            sv = [lo.vert.co for f in bm.faces if f[seg_layer] == seg and f[force_layer] == 0 for lo in f.loops]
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


def make_material(body: bpy.types.Object, mid: str, has_eyes: bool = False) -> None:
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
    if has_eyes:
        eye = bpy.data.materials.new(f"mat_{mid}_eyes")
        eye.use_nodes = True
        body.data.materials.append(eye)
        ca = body.data.color_attributes["Col"]
        for p in body.data.polygons:
            if all(abs(ca.data[body.data.loops[li].vertex_index].color[2] - af.EYE_SENTINEL[2]) < 0.0008 and ca.data[body.data.loops[li].vertex_index].color[0] < 0.0005
                   for li in p.loop_indices):
                p.material_index = 1
    body.data.attributes.active_color_name = "Col"
    body.data.color_attributes.active_color = body.data.color_attributes["Col"]


def later_shoulder(bm: bmesh.types.BMesh, arm: bpy.types.Object, gi: dict) -> None:
    """The blend from the trunk to the upper arm starts at the joint (gear_moves.shoulder)."""
    dv = bm.verts.layers.deform.active
    at = np.array([tuple(v.co) for v in bm.verts])
    for side, sign in (("l", 1.0), ("r", -1.0)):
        slot = [gi["spine_03"], gi["clavicle_" + side], gi["upperarm_" + side]]
        have = np.array([[v[dv].get(g, 0.0) for g in slot] for v in bm.verts])
        new = gv.shoulder(have, at, np.array(arm.data.bones["upperarm_" + side].head_local), sign, 1.0)
        for i in np.flatnonzero(np.abs(new - have).max(axis=1) > 1e-6):
            for g, w in zip(slot, new[i]):
                bm.verts[i][dv][g] = float(w)


def limit_weights(body: bpy.types.Object) -> None:
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="BONE_DEFORM", lock_active=False)


FINGER_RADII_M = {"index": (0.0095, 0.007), "middle": (0.0098, 0.0072), "ring": (0.0092, 0.0068), "pinky": (0.0082, 0.006), "thumb": (0.0118, 0.0085)}
FINGER_ROOT_M = 0.009                   # the base ring lies this far behind the knuckle, inside the palm
FINGER_HEEL_M = 0.022                   # welded: the finger closes in a point this far back in the palm; an open base ring stood out as a thorn over a closed fist
FINGER_END = 0.92                       # the blunt tip, of the way from the last joint to the leaf bone
WRIST_PINKY_MAX = 0.10                  # little-finger weight left at and behind the wrist: more dents the forearm in a grip


def _fold_stubs(bm: bmesh.types.BMesh, skin: list, deform, gi: dict, side: str, chains: dict, weld: bool) -> None:
    """What the collapse left of the old fingers lies inside the new ones and pokes out when they bend (its weights mix two or
    three fingers): each such vertex beyond a knuckle goes back to it and stays with the hand. Welded, a stub closes in one point
    on the joint, inside the root of the new finger: its hidden triangles pay for the finger, and trunk and clothes keep theirs (P3-56)."""
    stubs: dict = {}
    of_group = {gi[n]: finger for finger, (names, _) in chains.items() for n in names + [f"{finger}_04_leaf_{side}"] if n in gi}   # not thumb_01
    for v in skin:
        shares: dict = {}
        for g, w in v[deform].items():
            if g in of_group:
                shares[of_group[g]] = shares.get(of_group[g], 0.0) + w
        if sum(shares.values()) <= 0.5:
            continue
        finger = max(shares, key=shares.get)
        _, joints = chains[finger]
        axis = (joints[1] - joints[0]).normalized()
        past = (v.co - joints[0]).dot(axis)
        if past <= 0.0:
            continue
        v.co -= axis * past
        v.co = joints[0].lerp(v.co, 0.5)
        v[deform].clear()
        v[deform][gi[f"hand_{side}"]] = 1.0
        stubs.setdefault(finger, []).append(v)
    if not weld:
        return
    for finger, verts in stubs.items():
        verts[0].co = chains[finger][1][0]
        if finger == "thumb":                          # its first joint here rides on the metacarpal, not on the hand
            verts[0][deform].clear()
            verts[0][deform][gi[f"thumb_01_{side}"]] = 1.0
        bmesh.ops.weld_verts(bm, targetmap={v: verts[0] for v in verts[1:]})


def blunt_fingers(bm: bmesh.types.BMesh, arm: bpy.types.Object, gi: dict, fr: Frame, weld: bool = False) -> None:
    """The collapse ends the fingers in short spikes. Each gets one four-sided finger from just behind the knuckle to nearly the leaf bone,
    tapering to a pointed cap; the spikes are folded back. Bones and rest pose are untouched (VIS-29). Clothes already built are left alone."""
    force = bm.faces.layers.int["force1"]
    skin = [v for v in bm.verts if v.link_faces and all(f[force] == 0 for f in v.link_faces)]
    deform = bm.verts.layers.deform.verify()
    uv0 = bm.loops.layers.uv.verify()
    pinky = [gi[n] for n in ("pinky_01_l", "pinky_02_l", "pinky_03_l", "pinky_01_r", "pinky_02_r", "pinky_03_r") if n in gi]
    for v in skin:
        if abs(v.co.x) > fr.x_wrist + 0.01 or abs(v.co.x) < fr.x_wrist - 0.12:
            continue
        w = v[deform]
        cut = False
        for g in pinky:
            if g in w and w[g] > WRIST_PINKY_MAX:
                w[g] = WRIST_PINKY_MAX
                cut = True
        if cut:
            total = sum(w.values())
            for g in list(w.keys()):
                w[g] = w[g] / total
    for side in ("l", "r"):
        chains: dict = {}
        for finger in FINGER_RADII_M:
            first = 2 if finger == "thumb" else 1          # the thumb's first bone runs inside the palm
            names = [f"{finger}_0{n}_{side}" for n in range(first, 4)]
            joints = [arm.data.bones[n].head_local.copy() for n in names]
            joints.append(joints[-1].lerp(arm.data.bones[f"{finger}_04_leaf_{side}"].head_local, FINGER_END))
            chains[finger] = (names, joints)
        _fold_stubs(bm, [v for v in skin if v.is_valid], deform, gi, side, chains, weld)
        for finger, (names, joints) in chains.items():
            base, tip = FINGER_RADII_M[finger]
            near = min((v for v in skin if v.is_valid), key=lambda v: (v.co - joints[0]).length_squared)
            face = near.link_faces[0]
            at_uv = sum((lo[uv0].uv for lo in face.loops), mathutils.Vector((0.0, 0.0))) / len(face.loops)
            root = joints[0] if weld else joints[0] - (joints[1] - joints[0]).normalized() * FINGER_ROOT_M
            count = len(names) + 1                                          # rings: the base, one a joint, the tip
            end = joints[-1] - (joints[-1] - joints[-2]).normalized() * tip   # the pointed cap rounds the tip
            points = [root] + joints[1:-1] + [end]
            radii = [base * 1.15] + [base * 0.95, base * 0.5 + tip * 0.6][-(count - 2):] + [tip]   # thicker joints: the blend pinches them
            under = f"{finger}_01_{side}" if finger == "thumb" else f"hand_{side}"
            weights = [{under: 0.5, names[0]: 0.5}] + [{a: 0.5, b: 0.5} for a, b in zip(names, names[1:])] + [{names[-1]: 1.0}]

            def vert(co: mathutils.Vector, share_of: dict) -> bmesh.types.BMVert:
                v = bm.verts.new(co, near)
                v[deform].clear()
                for name, share in share_of.items():
                    v[deform][gi[name]] = share
                return v

            rings = []
            for k in range(count):
                along = (points[min(k + 1, count - 1)] - points[max(k - 1, 0)]).normalized()   # half way round a bent joint
                u = along.orthogonal().normalized() if k == 0 else (u - along * u.dot(along)).normalized()
                w_dir = along.cross(u)
                rings.append([vert(points[k] + (u * math.cos(a) + w_dir * math.sin(a)) * radii[k], weights[k])
                              for a in (math.tau * (i + 0.5) / 4.0 for i in range(4))])
            apex = vert(joints[-1], weights[-1])
            faces = []
            for i in range(4):
                j = (i + 1) % 4
                faces += [bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i])) for k in range(count - 1)]
                faces.append(bm.faces.new((rings[-1][i], rings[-1][j], apex)))
            if weld:
                back = arm.data.bones[under].head_local - joints[0]
                deep = min(0.8 * back.length, 0.034 if finger == "thumb" else FINGER_HEEL_M)
                heel = vert(joints[0] + back.normalized() * deep, {under: 1.0})
                faces += [bm.faces.new((rings[0][(i + 1) % 4], rings[0][i], heel)) for i in range(4)]
            for f in faces:
                f.smooth = True
                for n, lo in enumerate(f.loops):       # a small patch of the hand's own skin, never a zero-area one
                    a = math.tau * n / len(f.loops)
                    lo[uv0].uv = at_uv + mathutils.Vector((math.cos(a), math.sin(a))) * 0.0015
    bm.normal_update()


def main() -> None:
    args = fc.recipe_args()
    rec = fc.load_json(Path(args[0]) if os.path.isabs(args[0]) else fc.ROOT / args[0])
    rec = hf.dressed(rec)
    budget = int(rec.get("tri_budget", 0))
    rec = dict(rec)
    tris = 0
    face = int(rec.get("head_target_triangles", 0))   # an approved face: head and hands always come from this target, whatever the clothes cost
    if face:
        rec["target_triangles"] = min(face, int(rec["target_triangles"]))
    for attempt in range(14):          # P3-E: some decimation targets leave a head or crotch that cannot be cut cleanly; the next target (a little lower) does
        try:
            tris = run(rec)
        except RuntimeError as err:
            if "panel lane full" in str(err):
                rec["pack_k"] = float(rec.get("pack_k", 1.0)) * 0.9
                fc.log(f"{rec['id']}: extras overflow the atlas lane, rectangles now x{rec['pack_k']:.2f}")
                continue
            fc.log(f"{rec['id']}: target {rec['target_triangles']} failed ({str(err)[:60]}), trying {int(rec['target_triangles']) - 37}")
            rec["target_triangles"] = int(rec["target_triangles"]) - (17 if face else 37)
            continue
        if rec.get("under_skirt_pays") and tris > budget:
            rec["under_skirt_tris"] = int(rec.get("under_skirt_tris", 0)) + tris - budget
            fc.log(f"{rec['id']}: {tris} over the budget {budget}, hips and thighs pay {rec['under_skirt_tris']}")
            continue
        if face and budget and tris > budget:
            rec["target_triangles"] = int(rec["target_triangles"]) - max(12, int(0.88 * (tris - budget)))      # a body triangle takes a little of its cut and lining with it
            fc.log(f"{rec['id']}: {tris} over the budget {budget}, trunk and legs pay: body target now {rec['target_triangles']}")
            continue
        if budget and tris > budget:   # dressed creatures give the body what the extras and caps leave of the budget
            fc.log(f"{rec['id']}: {tris} over the budget {budget}, body target now {int(rec['target_triangles']) - (tris - budget) - 40}")
            rec["target_triangles"] = int(rec["target_triangles"]) - (tris - budget) - 40
            continue
        return
    raise RuntimeError("no decimation target worked for " + rec["id"])


def run(rec: dict) -> int:
    cid = rec["id"]
    arm, body = import_body(rec["body"])
    bones_before = [b.name for b in arm.data.bones]
    clean_mesh(body)
    crotch = find_crotch_z(body)
    fr = Frame(arm, crotch)
    head_target = int(rec.get("head_target_triangles", rec["target_triangles"]))
    dec = decimate(body, arm, head_target)
    if int(rec["target_triangles"]) < head_target:
        dec.update(decimate_trunk_and_legs(body, arm, int(rec["target_triangles"]), fr, float(rec.get("wrist_hold_m", WRIST_HOLD_M))))
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.layers.float_color.new("Col")
    bm.verts.layers.float.new("wear")
    bm.faces.layers.int.new("force1")
    uv0 = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for lo in f.loops:
            lo[uv0].uv = (lo[uv0].uv[0], lo[uv0].uv[1] * gk.BODY_V)     # the strip above holds the extras (garment_kit.LANES)
    gi = {g.name: g.index for g in body.vertex_groups}
    dm = dress(bm, fr, rec)
    if rec.get("blunt_fingers") is True:
        blunt_fingers(bm, arm, gi, fr)   # after dress: its trunk smoothing takes the hands' height too and grinds thin fingers away
    deform_notes = {}
    if rec.get("deform") or rec.get("mask") or rec.get("shape"):
        deform_notes = af.deform(bm, fr, rec, dm) if rec.get("deform") or rec.get("mask") else {}
        if rec.get("shape"):
            deform_notes.update(ef.shape(bm, fr, rec, dm))
        tops = [v.co.z for v in bm.verts if v.co.z > fr.z_neck]
        dm["head_top"] = max(tops)
        dm["head_h"] = dm["head_top"] - fr.z_neck
    deform_notes.update(ff.freak(bm, fr, rec, dm, arm.data.bones["Head"].head_local.z))
    tops = [v.co.z for v in bm.verts if v.co.z > fr.z_neck]
    dm["head_top"] = max(tops)
    dm["head_h"] = dm["head_top"] - fr.z_neck
    af.dress_head_mask(bm, fr, rec, dm)
    fr.z_hip = min(v.co.z for v in bm.verts if abs(v.co.x) < 0.006 and 0.45 < v.co.z < 1.0) - 0.05   # the crotch moves with the padding
    bm.verts.ensure_lookup_table()
    if gv.wants_shoulder(rec):                    # before the clothes, which copy their weights from the body
        later_shoulder(bm, arm, gi)
    kit = gk.Kit(bm, fr, rec, gi, float(rec.get("seed", 1)))
    notes = build_extras(kit, fr, rec, dm)
    notes.update(deform_notes)
    for nm, fn in (("horn_tris", af.add_horns), ("claw_tris", af.add_claws), ("eye_tris", af.add_eyes)):
        n_t = fn(kit, fr, rec, dm)
        if n_t:
            notes[nm] = n_t
    for blk in ("tatters", "rags"):
        n_t = af.add_strips(kit, fr, rec, dm, blk)
        if n_t:
            notes[blk + "_tris"] = n_t
    piece_notes = ef.build(kit, fr, rec, dm)
    if piece_notes:
        notes["pieces"] = piece_notes
    if rec.get("blunt_fingers") == "welded":
        blunt_fingers(bm, arm, gi, fr, True)     # after the clothes: hoods and hair are cast on the mesh, and a new one moves their rims
    if rec["tunic"].get("thigh_in"):             # after the clothes, which are measured on the legs as they were
        skin = [v for v in kit.body_verts if v.is_valid]
        for v, co in zip(skin, gm.drawn_in([tuple(v.co) for v in skin], crotch, float(rec["tunic"]["hem_z"]), float(rec["tunic"]["thigh_in"]))):
            v.co = co
    report_extra = build_segments(body, bm, fr, rec)
    bm.free()
    make_material(body, cid, bool(rec.get("eyes")) or bool(rec.get("flame")))
    limit_weights(body)
    body.name = "Body"
    body.data.name = cid
    assert [b.name for b in arm.data.bones] == bones_before and len(bones_before) == SKELETON_BONES
    assert len(body.data.uv_layers) == 2
    arm.name = "Armature"          # the library clips address Armature/Skeleton3D:<bone>
    if rec.get("armature_scale"):  # a bigger creature: the Armature node scales, the clips still play (bone tracks are local)
        k = rec["armature_scale"]
        arm.scale = tuple(float(x) for x in k) if isinstance(k, list) else (float(k),) * 3     # [width, depth, height] stretches the whole body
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
           "head": {"z_neck": round(fr.z_neck, 4), "z_top": round(dm["head_top"], 4), "height": round(dm["head_h"], 4), "face": ff.report(rec, dm)},
           "extras": notes, "extra_triangles": kit.extra_tris,
           "atlas": {"body_v": gk.BODY_V, "strip_v": [gk.STRIP_V0, gk.STRIP_V1], "lanes": gk.LANES},
           "segments": SEGMENT_NAMES, "uv2": "x=(segment+0.5)/16; y 0..0.9 wear, y=1+(partner+0.5)/16 cap; Blender stores 1-y",
           "materials": [m.name for m in body.data.materials], "file": glb.relative_to(fc.ROOT).as_posix(),
           "bytes": glb.stat().st_size, "garments": f"style {rec['style']}: inline offset and tint (tunic, sleeves with rolled cuffs, hose, wraps, turnshoes, head {rec['head']['type']}) "
           "plus lofted extras (skirt, belt, pouch or scabbard, apron or tabard, cape, brim) with forced segment ids",
           "units": "metres, Y up, skeleton rest pose of the library body (faces +Z like the library)"}
    rep.update(report_extra)
    fc.write_report(out / (cid + ".json"), rep)
    fc.log(f"{cid}: tris={tris} (target {rec['target_triangles']}, source {dec['source_triangles']}) extras={kit.extra_tris} caps={len(rep['caps'])} bytes={rep['bytes']}")
    return tris


main()
