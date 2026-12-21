"""First-person forearms and hands (art-direction.md 5.2, 5.5; P2-F): an adult male labourer's forearms and hands from the MakeHuman
base mesh (MPFB add-on, CC0 mesh), with a rough wool sleeve ending mid-forearm, skinned to the 65-bone library skeleton.

Run: python tools/gd.py forge tools/forge/forge_fp_hands.py content_src/models/held/fp_arms.recipe.json
(the recipe argument is only used for the name; pass any existing json). Writes assets/forged/fp_arms/ (the .glb, the
skin texture set and the .json report). Blender 5.3 with the MPFB extension installed (extensions.blender.org, "MPFB" 2.0.18).

Method, in order:
 1. The skeleton (all 65 bones, library order, rest pose) is taken from the library body; its mesh is thrown away.
 2. MPFB builds a male human, adds its own game rig and weights, and the arm bones are posed to the library T-pose: forearm along +X,
    palm down, each finger and the thumb pointing along the library bones. The evaluated mesh is then the posed hand.
 3. Forearm and hand are cut out, fitted to the library joints (the hand about the wrist, scaled by HAND_SCALE = CombatFeel.hand_scale, the
    forearm to the library forearm length), subdivided once, and skinned: MPFB weights are renamed onto the library bones.
 4. The game scales the hand bone by hand_scale. A skinned vertex with total weight w on hand and finger bones is scaled by
    (1 - w (1 - hand_scale)) about the wrist, so the bind positions are the designed positions divided by that: in game the mesh has
    exactly the designed shape (a real 0.19 m hand), in the file it is larger.
 5. A wool sleeve tube (rolled cuff, folds) is built round the skin from just behind the elbow to mid-forearm, weighted wholly on the lower arm.
 6. The left side is mirrored to the right. UVs by smart project; textures painted by fp_hands_paint.py (skin) and the project's cloth set (sleeve).
"""
from __future__ import annotations

import math
import os
import shutil
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import fp_glove as glove  # noqa: E402
import fp_glove_paint as glove_paint  # noqa: E402
import fp_hands_paint as paint  # noqa: E402

SOURCE = "quaternius-universal-base-characters/superhero-male-full-body_rigged"
MPFB_MODULE = "bl_ext.user_default.mpfb"
HAND_SCALE = 0.82                 # P3-K: was 0.69 (a doll's hand narrower than the grips); must equal CombatFeel.hand_scale (asserted by tests/unit/forge/test_held_items.gd)
FOREARM_SCALE = 0.74              # P3-A: was 0.95, a thigh in a sleeve beside a real-sized hand; P3-K: 0.74 -> 0.86 with the hand (0.69 -> 0.82)
HAND_FIT_JOINT = "middle"         # fingers are fitted so that this finger's knuckle and tip land on the library's
TWIST_RAMP_M = 0.09               # P3-K: the bare forearm behind the wrist turns into the hand over this length (a twist bone: a hand rolled on the haft pinched the wrist into a dark crease)
TWIST_AHEAD_M = 0.03             # ... and on into the back of the hand
SKIN_CUT_FRAC = 0.28              # skin starts this far down the forearm (inside the sleeve)
SLEEVE_END_FRAC = 0.76            # the cuff ends this far down the forearm: "mid-forearm"
SLEEVE_START_BEHIND = 0.015       # skeleton metres behind the elbow joint
SLEEVE_RINGS = 22
SLEEVE_UPPER_RINGS = 12
SLEEVE_BEHIND_SHOULDER = -0.10    # P3-I: the open top of the sleeve ends this far IN FRONT of the shoulder joint (it was 0.10 behind it: the viewmodel remap drew that open flap at the screen corner)
SLEEVE_SEGMENTS = 28
CUFF_TAPER_RINGS = 7              # P2-J: the last rings of the sleeve close onto the wrist
BODY = "SuperHero"
MACRO = {"gender": 1.0, "age": 0.62, "muscle": 0.60, "weight": 0.50, "proportions": 0.5, "height": 0.5}
TARGETS = {                       # MPFB targets: a labourer's thick fingers and forearms
    "l-hand-fingers-diameter-incr": 0.35, "r-hand-fingers-diameter-incr": 0.35,
    "l-lowerarm-muscle-incr": 0.45, "r-lowerarm-muscle-incr": 0.45,
    "l-lowerarm-fat-decr": 0.3, "r-lowerarm-fat-decr": 0.3,
}
FINGERS = {"index": 2, "middle": 3, "ring": 4, "pinky": 5}
TRI_BUDGET = 20000
SKIN_TRIS_PER_ARM = 7000
SLEEVE_TILE_M = 0.09             # one wool tile of the project's cloth set, skeleton metres
SKIN_DIR = fc.ARMS_OUT


# ------------------------------------------------------------------------------------------------ the library skeleton

def import_library_skeleton() -> tuple[bpy.types.Object, dict[str, Vector]]:
    pack, name = SOURCE.split("/")
    src = next(fc.LIB_DIR.glob(f"{pack}/models/*/{pack}/*_{name}.glb"))
    tmp = fc._tmp_dir / "body.glb"                      # the library path is longer than Windows' 260 characters
    shutil.copyfile("\\\\?\\" + os.path.normpath(str(src)), tmp)
    bpy.ops.import_scene.gltf(filepath=str(tmp))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o is not arm:
            bpy.data.objects.remove(o)
    heads = {b.name: Vector(b.head_local) for b in arm.data.bones}
    return arm, heads


# ------------------------------------------------------------------------------------------------ MPFB: build and pose

def build_human() -> tuple[bpy.types.Object, bpy.types.Object]:
    bpy.ops.preferences.addon_enable(module=MPFB_MODULE)
    from bl_ext.user_default.mpfb.services.humanservice import HumanService     # noqa: PLC0415
    from bl_ext.user_default.mpfb.services.targetservice import TargetService   # noqa: PLC0415
    macro = TargetService.get_default_macro_info_dict()
    macro.update(MACRO)
    human = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                      feet_on_ground=False, scale=0.1, macro_detail_dict=macro)
    for tname, weight in TARGETS.items():
        path = TargetService.target_full_path(tname)
        assert path, f"MPFB target {tname} not found"
        TargetService.load_target(human, path, weight=weight)
    TargetService.bake_targets(human)                 # the rig is fitted to the mesh data, not to the shape-key mix
    rig = HumanService.add_builtin_rig(human, "default_no_toes", import_weights=True)
    bpy.context.view_layer.update()
    return human, rig


def _frame(x: Vector, across: Vector) -> Matrix:
    x = x.normalized()
    y = (across - x * across.dot(x)).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


def pose_to_library(rig: bpy.types.Object, lh: dict[str, Vector]) -> dict:
    """Poses the MPFB left arm bone by bone onto the library skeleton in the game's hand-scaled state: every joint head lands on the
    library joint (hand joints on wrist + (joint - wrist) * HAND_SCALE), each bone is stretched along itself to reach the next joint
    and scaled across by the forearm or hand factor. The mesh then deforms with MPFB's own weights, 1:1 onto the library bones."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    pbs = rig.pose.bones
    bpy.context.view_layer.update()
    wl = lh["hand_l"]

    def dz(name: str) -> Vector:
        """designed (game-space) position of a library joint"""
        return wl + (lh[name] - wl) * HAND_SCALE

    wm = pbs["wrist.L"].head.copy()
    mcp_m = (pbs["finger3-1.L"].head - wm).length
    tip_m = (pbs["finger3-3.L"].tail - wm).length
    s_w = 0.5 * (((lh["middle_01_l"] - wl).length * HAND_SCALE) / mcp_m + ((lh["middle_04_leaf_l"] - wl).length * HAND_SCALE) / tip_m)
    log = {}

    def place(b: bpy.types.PoseBone, head: Vector | None, tail: Vector, across: float) -> None:
        cur = b.matrix.to_3x3().normalized()
        y = cur @ Vector((0.0, 1.0, 0.0))
        d = tail - (head if head is not None else b.matrix.translation)
        rot = y.rotation_difference(d.normalized()).to_matrix() @ cur
        scale = Matrix.Diagonal((across, d.length / b.length, across)).to_3x3()
        h = head if head is not None else b.matrix.translation.copy()
        b.matrix = Matrix.Translation(h) @ (rot @ scale).to_4x4()
        bpy.context.view_layer.update()
        log[b.name] = (b.matrix.translation - h).length

    mid = (lh["lowerarm_l"] + wl) * 0.5
    place(pbs["lowerarm01.L"], lh["lowerarm_l"], mid, FOREARM_SCALE)
    place(pbs["lowerarm02.L"], mid, wl, FOREARM_SCALE)
    # the wrist: roll its frame onto the library hand frame, then put it at the library wrist
    x_lib = (lh["middle_01_l"] - wl).normalized()
    across_lib = lh["pinky_01_l"] - lh["index_01_l"]
    x_m = pbs["finger3-1.L"].matrix.translation - pbs["wrist.L"].matrix.translation
    across_m = pbs["finger5-1.L"].matrix.translation - pbs["finger2-1.L"].matrix.translation
    w = pbs["wrist.L"]
    m = w.matrix.copy()
    hd = m.translation.copy()
    rot = (_frame(x_lib, across_lib) @ _frame(x_m, across_m).inverted()).to_4x4()
    w.matrix = Matrix.Translation(hd) @ rot @ Matrix.Translation(-hd) @ m
    bpy.context.view_layer.update()
    place(w, wl, wl + (w.matrix.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized() * w.length * s_w, s_w)
    for name, n in FINGERS.items():
        mc = pbs[f"metacarpal{n - 1}.L"]
        place(mc, None, dz(f"{name}_01_l"), s_w)
        for k in (1, 2, 3):
            nxt = dz(f"{name}_0{k + 1}_l") if k < 3 else dz(f"{name}_04_leaf_l")
            place(pbs[f"finger{n}-{k}.L"], dz(f"{name}_0{k}_l"), nxt, s_w)
    for k in (1, 2, 3):
        nxt = dz(f"thumb_0{k + 1}_l") if k < 3 else dz("thumb_04_leaf_l")
        place(pbs[f"finger1-{k}.L"], dz(f"thumb_0{k}_l"), nxt, s_w)
    heads = {b.name: b.matrix.translation.copy() for b in pbs}
    tails = {b.name: (b.matrix @ Vector((0.0, b.length, 0.0))) for b in pbs}
    bpy.ops.object.mode_set(mode="OBJECT")
    bad = {k: round(v, 4) for k, v in log.items() if v > 0.002}
    fc.log(f"pose: s_w={s_w:.3f} head misses over 2 mm: {bad}")
    return {"heads": heads, "tails": tails, "s_w": s_w}


# ------------------------------------------------------------------------------------------------ weights, cut and fit

def lib_group_of(mpfb: str) -> str | None:
    """MPFB left-side vertex group -> library bone (None: not part of the forearm and hand)."""
    if not mpfb.endswith(".L"):
        return None
    base = mpfb[:-2]
    if base in ("lowerarm01", "lowerarm02"):
        return "lowerarm_l"
    if base in ("wrist",) or base.startswith("metacarpal"):
        return "hand_l"
    if base.startswith("finger"):
        digit, joint = base[6], base[8]
        if digit == "1":
            return f"thumb_0{joint}_l"
        name = {2: "index", 3: "middle", 4: "ring", 5: "pinky"}[int(digit)]
        return f"{name}_0{joint}_l"
    return None


def smoothstep(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def extract_left_arm(human: bpy.types.Object, lh: dict[str, Vector], posed: dict) -> dict:
    """Evaluated posed human -> game-space numpy arrays of the kept forearm+hand: verts, polys, weights (lib names), nail mask."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = human.evaluated_get(dg).to_mesh()
    P = np.array([tuple(v.co) for v in me.vertices], dtype=np.float64)
    nverts = len(P)
    names = {g.index: g.name for g in human.vertex_groups}
    body_idx = human.vertex_groups["body"].index
    nail_idx = human.vertex_groups["fingernails"].index
    W = [dict() for _ in range(nverts)]
    in_body = np.zeros(nverts, bool)
    nail = np.zeros(nverts)
    left = np.zeros(nverts)
    for v in human.data.vertices:
        for g in v.groups:
            nm = names[g.group]
            if g.group == body_idx and g.weight > 0.5:
                in_body[v.index] = True
            elif g.group == nail_idx:
                nail[v.index] = g.weight
            else:
                lib = lib_group_of(nm)
                if lib is not None:
                    W[v.index][lib] = W[v.index].get(lib, 0.0) + g.weight
                    left[v.index] += g.weight
    heads = posed["heads"]
    wm = heads["wrist.L"]
    elbow = heads["lowerarm01.L"]
    fore_len = (wm - elbow).length
    # forearm axis is +X after the pose
    x0 = elbow.x + SKIN_CUT_FRAC * fore_len
    keep = in_body & (left > 0.5) & (P[:, 0] >= x0)
    # fit into skeleton space: hand about the wrist, forearm to the library forearm length
    G = P.copy()                                                       # already in game space: the bones carry the fit
    faces = [tuple(p.vertices) for p in me.polygons]
    human.evaluated_get(dg).to_mesh_clear()
    return {"G": G, "faces": faces, "keep": keep, "W": W, "nail": nail}


# ------------------------------------------------------------------------------------------------ build the skin object

def make_skin_object(data: dict) -> bpy.types.Object:
    keep = data["keep"]
    remap = {}
    verts = []
    for i in np.nonzero(keep)[0]:
        remap[int(i)] = len(verts)
        verts.append(tuple(data["G"][i]))
    faces = [tuple(remap[v] for v in f) for f in data["faces"] if all(v in remap for v in f)]
    me = bpy.data.meshes.new("FPSkinL")
    me.from_pydata(verts, [], faces)
    me.update()
    obj = bpy.data.objects.new("FPSkinL", me)
    bpy.context.scene.collection.objects.link(obj)
    kept_ids = np.nonzero(keep)[0]
    groups: dict[str, bpy.types.VertexGroup] = {}
    for new_i, old_i in enumerate(kept_ids):
        for lib, w in data["W"][old_i].items():
            if w > 0.002:
                if lib not in groups:
                    groups[lib] = obj.vertex_groups.new(name=lib)
                groups[lib].add([new_i], w, "REPLACE")
    ng = obj.vertex_groups.new(name="nails")
    for new_i, old_i in enumerate(kept_ids):
        if data["nail"][old_i] > 0.01:
            ng.add([new_i], float(data["nail"][old_i]), "REPLACE")
    return obj


def subdivide(obj: bpy.types.Object) -> None:
    """One Catmull-Clark level for round fingers, then decimated to SKIN_TRIS_PER_ARM, sparing the fingers and nails."""
    for p in obj.data.polygons:
        p.use_smooth = True
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("sub", "SUBSURF")
    mod.levels = 1
    mod.render_levels = 1
    mod.quality = 4
    bpy.ops.object.modifier_apply(modifier="sub")
    protect = obj.vertex_groups.new(name="protect")
    names = {g.index: g.name for g in obj.vertex_groups}
    for v in obj.data.vertices:
        wf = sum(g.weight for g in v.groups if names[g.group].split("_")[0] in ("index", "middle", "ring", "pinky", "thumb"))
        if wf > 0.5:
            protect.add([v.index], 1.0, "REPLACE")
    dec = obj.modifiers.new("dec", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = min(1.0, SKIN_TRIS_PER_ARM / float(sum(len(p.vertices) - 2 for p in obj.data.polygons)))
    dec.vertex_group = "protect"
    dec.vertex_group_factor = 1.0
    dec.use_collapse_triangulate = False
    bpy.ops.object.modifier_apply(modifier="dec")
    obj.vertex_groups.remove(obj.vertex_groups["protect"])


# ------------------------------------------------------------------------------------------------ sleeve

def smoothstep_scalar(x: float) -> float:
    x = min(1.0, max(0.0, x))
    return x * x * (3.0 - 2.0 * x)


def build_sleeve(skin: bpy.types.Object, lh: dict[str, Vector]) -> bpy.types.Object:
    """A wool sleeve tube round the skin forearm, rolled at the cuff, with folds. Left arm, skeleton space."""
    e = lh["lowerarm_l"]
    w = lh["hand_l"]
    axis = (w - e).normalized()
    length = (w - e).length
    pts = np.array([tuple(v.co) for v in skin.data.vertices])
    rel = pts - np.array(e)
    along = rel @ np.array(axis)
    radial_vec = rel - np.outer(along, np.array(axis))
    ang = np.arctan2(radial_vec[:, 2], radial_vec[:, 1])
    rad = np.linalg.norm(radial_vec, axis=1)
    # radial extent of the skin per angle bin and distance along the arm, smoothed
    t_end = SLEEVE_END_FRAC * length
    t_start = -SLEEVE_START_BEHIND
    ring_t = np.linspace(t_start, t_end, SLEEVE_RINGS)
    bins = SLEEVE_SEGMENTS
    skin_rad = np.zeros((SLEEVE_RINGS, bins))
    centre = np.zeros((SLEEVE_RINGS, 2))
    coarse = 12                                                         # sampling bins: the decimated skin is sparse
    for ri, t in enumerate(ring_t):
        sel = np.abs(along - min(max(t, SKIN_CUT_FRAC * length + 0.015), t_end + 0.01)) < 0.02
        centre[ri] = radial_vec[sel][:, [1, 2]].mean(axis=0)
        cv = radial_vec[sel][:, [1, 2]] - centre[ri]
        c_ang = np.arctan2(cv[:, 1], cv[:, 0])
        c_rad = np.linalg.norm(cv, axis=1)
        prof = np.zeros(coarse)
        for bi in range(coarse):
            a0 = -math.pi + 2 * math.pi * bi / coarse
            m = (c_ang >= a0) & (c_ang < a0 + 2 * math.pi / coarse)
            prof[bi] = c_rad[m].max() if m.any() else c_rad.max()
        for bi in range(bins):                                          # periodic linear interpolation to the ring resolution
            f = bi * coarse / bins
            i0 = int(f) % coarse
            skin_rad[ri, bi] = prof[i0] * (1 - (f - int(f))) + prof[(i0 + 1) % coarse] * (f - int(f))
    for _ in range(3):
        skin_rad = (np.roll(skin_rad, 1, axis=1) + skin_rad * 2 + np.roll(skin_rad, -1, axis=1)) / 4.0
    for _ in range(4):
        up = np.vstack([skin_rad[1:], skin_rad[-1:]])
        dn = np.vstack([skin_rad[:1], skin_rad[:-1]])
        skin_rad = (up + skin_rad * 2 + dn) / 4.0
    centre = np.stack([np.convolve(np.pad(centre[:, k], 2, mode="edge"), np.ones(5) / 5, mode="valid") for k in (0, 1)], axis=1)
    # the upper arm: the same tube carried back along the arm past the shoulder (open end behind the camera), a little fuller
    upper_len = (lh["lowerarm_l"] - lh["upperarm_l"]).length + SLEEVE_BEHIND_SHOULDER
    up_t = np.linspace(-upper_len, t_start, SLEEVE_UPPER_RINGS, endpoint=False)
    swell = 1.0 + 0.10 * (1.0 - (up_t - up_t[0]) / (up_t[-1] - up_t[0] + 1e-9)) ** 0.7        # fuller towards the shoulder
    ring_t = np.concatenate([up_t, ring_t])
    skin_rad = np.vstack([skin_rad[:1] * swell[:, None], skin_rad])
    centre = np.vstack([np.repeat(centre[:1], SLEEVE_UPPER_RINGS, axis=0), centre])
    rng = np.random.default_rng(31415)
    phase = rng.uniform(0, 2 * math.pi, 6)
    verts = []
    uvs_cyl = []
    profile = []                       # (t, extra radius, ring index into skin_rad, inner flag)
    wall = 0.0028                      # wool thickness plus slack over the skin, skeleton metres
    n_main = SLEEVE_RINGS + SLEEVE_UPPER_RINGS
    # P2-J: the sleeve hugs the wrist: over the last CUFF_TAPER_RINGS rings the slack of 14 % closes to the skin and the wool thins, so no
    # hollow shows between the cuff and the wrist; the roll at the end is a small lip of the same tube, closed on the skin behind it.
    for ri in range(n_main):
        k = (ri - (n_main - CUFF_TAPER_RINGS)) / float(CUFF_TAPER_RINGS - 1)
        close = smoothstep_scalar(k) if k > 0.0 else 0.0
        profile.append((ring_t[ri], wall * (1.0 - 0.45 * close), ri, 1.08 + (1.0 - 1.08) * close, 1.0 - 0.85 * close))
    last = n_main - 1
    # P3-K: no rolled lip (it stood off the arm as a hard flat band): the wool thins to a soft edge that lies on the skin; the edge is
    # ragged (it ends at a different place round the arm) and the sleeve overlaps the skin by far more than 2 cm (the skin starts at SKIN_CUT_FRAC).
    for k in range(1, 4):
        f = k / 3.0
        profile.append((ring_t[last] + 0.0035 * f, wall * 0.55 * (1.0 - 0.8 * f) + 0.0004, last, 1.0, 0.25 * (1.0 - f)))
    rings = len(profile)
    folds = 0.0
    for pi, (t, extra, ri, scale, fold_k) in enumerate(profile):
        along_frac = min(1.0, max(0.0, (t - t_start) / (t_end - t_start)))
        for si in range(bins):
            a = -math.pi + 2 * math.pi * (si + 0.5) / bins
            base = skin_rad[ri, si] * scale
            # folds are always outward of the skin: slack cloth, a long slow crumple that does not read as teeth
            # P3-O: real folds: long drape creases that spiral a little along the arm, a second set crossing them, and short diagonal wrinkles that bunch near
            # the cuff and the elbow (the sleeve is a smooth tube no longer)
            bunch = 0.55 + 0.45 * max(smoothstep_scalar((along_frac - 0.55) / 0.45), smoothstep_scalar((0.25 - along_frac) / 0.25))
            fold = (0.0042 * (0.5 + 0.5 * math.sin(a * 3 + phase[0] + 9.0 * t))
                    + 0.0030 * (0.5 + 0.5 * math.sin(a * 2 - phase[1] - 13.0 * t))
                    + 0.0026 * bunch * (0.5 + 0.5 * math.sin(a * 5 + phase[5] + 62.0 * t)))
            sag = 0.0030 * (0.5 + 0.5 * math.sin(a + phase[3]))
            flare = 0.004 * (1.0 - along_frac) ** 2
            r = base + extra + (fold * (0.6 + 0.7 * along_frac) + sag + flare) * fold_k
            c = centre[ri]
            py = c[0] + r * math.cos(a)
            pz = c[1] + r * math.sin(a)
            if pi >= n_main:                       # the soft edge is ragged: it ends further or less far along the arm round the circumference
                t = t + 0.0035 * ((pi - n_main + 1) / 3.0) * (math.sin(a * 3 + phase[2]) * 0.6 + math.sin(a * 5 + phase[4]) * 0.4)
            verts.append(Vector(e) + axis * t + Vector((0.0, 1.0, 0.0)) * py + Vector((0.0, 0.0, 1.0)) * pz)
            uvs_cyl.append((si / bins, pi))
    faces = []
    for pi in range(rings - 1):
        for si in range(bins):
            a = pi * bins + si
            b = pi * bins + (si + 1) % bins
            faces.append((a, b, (pi + 1) * bins + (si + 1) % bins, (pi + 1) * bins + si))
    me = bpy.data.meshes.new("FPSleeveL")
    me.from_pydata([tuple(p) for p in verts], [], faces)
    me.update()
    obj = bpy.data.objects.new("FPSleeveL", me)
    bpy.context.scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    return obj


def orient_outward(obj: bpy.types.Object) -> None:
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def plain_material(name: str, colour: str, roughness: float) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    r, g, b = fc._hex(colour)
    bsdf.inputs["Base Color"].default_value = (fc._srgb_to_linear(r), fc._srgb_to_linear(g), fc._srgb_to_linear(b), 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def smart_uv(obj: bpy.types.Object) -> None:
    """Two sheets: the back of the hand and forearm (face normal up in the T-pose) and the palm side, cut along the silhouette. Each
    sheet is unwrapped flat, so every finger is a strip and the paint (crease lines, nails) meets no seam on the visible sides."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    for e in bm.edges:
        if len(e.link_faces) == 2:
            e.seam = (e.link_faces[0].normal.z > 0.0) != (e.link_faces[1].normal.z > 0.0)
    bm.to_mesh(obj.data)
    bm.free()
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.004)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.006, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def weights_of(obj: bpy.types.Object, limit: int = 4) -> list[dict[str, float]]:
    """Per-vertex weights by group name, the strongest `limit`, normalised (glTF carries four joints)."""
    names = {g.index: g.name for g in obj.vertex_groups}
    out: list[dict[str, float]] = []
    for v in obj.data.vertices:
        d = {names[g.group]: g.weight for g in v.groups if names[g.group] not in ("nails", "bracer", "wrap") and g.weight > 0.01}
        top = dict(sorted(d.items(), key=lambda kv: -kv[1])[:limit])
        tot = sum(top.values()) or 1.0
        out.append({k: w / tot for k, w in top.items()})
    return out


def nail_weights(obj: bpy.types.Object) -> np.ndarray:
    gi = obj.vertex_groups["nails"].index
    out = np.zeros(len(obj.data.vertices))
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group == gi:
                out[v.index] = g.weight
    return out


def tag_weights(obj: bpy.types.Object, tag: str) -> np.ndarray:
    gi = obj.vertex_groups[tag].index
    out = np.zeros(len(obj.data.vertices))
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group == gi:
                out[v.index] = g.weight
    return out


def twist_ramp(co: np.ndarray, faces: list, weights: list[dict[str, float]], lh: dict[str, Vector]) -> list[dict[str, float]]:
    """P3-K: the bare forearm behind the wrist takes a growing share of the hand bone (a twist bone): the roll between the forearm and a hand
    closed on a haft is spread over TWIST_RAMP_M instead of pinching the wrist ring (a dark crease at the wrist seam)."""
    wl = np.array([lh["hand_l"].x, lh["hand_l"].y, lh["hand_l"].z])
    axis = np.array(lh["hand_l"] - lh["lowerarm_l"])
    axis /= np.linalg.norm(axis)
    out = []
    changed = 0
    for i, w in enumerate(weights):
        d = float((co[i] - wl) @ axis)
        fingers = sum(v for k, v in w.items() if not (k.startswith("lowerarm") or k.startswith("hand")))
        if fingers < 0.01 and -TWIST_RAMP_M < d < TWIST_AHEAD_M:
            t = min(max((d + TWIST_RAMP_M) / (TWIST_RAMP_M + TWIST_AHEAD_M), 0.0), 1.0)
            h = t * t * (3.0 - 2.0 * t)                # a smooth share of the hand bone, from the bare forearm to just past the wrist: no edge takes the whole twist
            out.append({"hand_l": h, "lowerarm_l": 1.0 - h} if h < 0.999 else {"hand_l": 1.0})
            changed += 1
        else:
            out.append(w)
    # neighbours in the zone take the same share of the hand bone within a few millimetres: MPFB's own weights jump by a third between two
    # vertices 4 mm apart at the base of the hand, and a hand rolled on a haft turned that into spikes (a 4x stretched edge)
    nbr: dict[int, set] = {}
    for f in faces:
        for a in f:
            nbr.setdefault(a, set()).update(b for b in f if b != a)
    zone = []
    hand_w = np.zeros(len(out))
    for i, w in enumerate(out):
        d = float((co[i] - wl) @ axis)
        mix = {k: v for k, v in w.items() if k in ("hand_l", "lowerarm_l")}
        other = sum(v for k, v in w.items() if k not in ("hand_l", "lowerarm_l"))
        if other < 0.06 and d < 0.06 and mix:
            zone.append(i)
            hand_w[i] = mix.get("hand_l", 0.0) / max(sum(mix.values()), 1e-6)
    zs = set(zone)
    for _ in range(24):
        nxt = hand_w.copy()
        for i in zone:
            ns = [hand_w[j] for j in nbr.get(i, ()) if j in zs]
            if ns:
                nxt[i] = 0.5 * hand_w[i] + 0.5 * (sum(ns) / len(ns))
        hand_w = nxt
    for i in zone:
        h = float(min(max(hand_w[i], 0.0), 1.0))
        out[i] = {"hand_l": h, "lowerarm_l": 1.0 - h} if 0.001 < h < 0.999 else ({"hand_l": 1.0} if h >= 0.999 else {"lowerarm_l": 1.0})
    def hw(i: int) -> float:
        return out[i].get("hand_l", 0.0)
    worst = max(((abs(hw(a) - hw(b)), a, b) for a in nbr for b in nbr[a] if a < b and (a in zs or b in zs)), default=(0.0, 0, 0))
    fc.log(f"twist ramp: {changed} skin vertices, {len(zone)} smoothed; worst hand-weight step across an edge {worst[0]:.3f} at vertices {worst[1]}-{worst[2]} d={float((co[worst[1]] - wl) @ axis):.3f}")
    return out


def mesh_arrays(obj: bpy.types.Object) -> dict:
    me = obj.data
    uv = me.uv_layers.active.data if me.uv_layers.active else None
    return {
        "co": np.array([tuple(v.co) for v in me.vertices], dtype=np.float64),
        "faces": [tuple(p.vertices) for p in me.polygons],
        "loop_uv": [[tuple(uv[li].uv) for li in p.loop_indices] for p in me.polygons] if uv else None,
    }


def sleeve_uv(obj: bpy.types.Object, e: Vector, axis: Vector) -> list[list[tuple[float, float]]]:
    """Cylindrical UVs in wool tiles: u round the arm, v along the arc length of the profile (cuff roll included)."""
    me = obj.data
    co = np.array([tuple(v.co) for v in me.vertices])
    n = len(co) // SLEEVE_SEGMENTS
    ring = co.reshape(n, SLEEVE_SEGMENTS, 3)
    centre = ring.mean(axis=1)
    arc = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(centre, axis=0), axis=1) + np.abs(
        np.linalg.norm(ring[1:] - centre[1:, None, :], axis=2).mean(axis=1) - np.linalg.norm(ring[:-1] - centre[:-1, None, :], axis=2).mean(axis=1)))])
    circ = float(np.linalg.norm(ring[0] - centre[0, None, :], axis=1).mean()) * 2.0 * math.pi
    out = []
    for p in me.polygons:
        loops = []
        for vi in p.vertices:
            pi, si = divmod(vi, SLEEVE_SEGMENTS)
            first = p.vertices[0] % SLEEVE_SEGMENTS
            if si < first - SLEEVE_SEGMENTS // 2:
                si += SLEEVE_SEGMENTS
            elif si > first + SLEEVE_SEGMENTS // 2:
                si -= SLEEVE_SEGMENTS
            loops.append((si / SLEEVE_SEGMENTS * circ / SLEEVE_TILE_M, arc[pi] / SLEEVE_TILE_M))
        out.append(loops)
    return out


def build_final(skin_l: dict, sleeve_l: dict, lh: dict[str, Vector], hs: float) -> bpy.types.Object:
    """One mesh, two surfaces (skin, sleeve), both arms. skin_l / sleeve_l: arrays in game-space, weights, uvs."""
    wl = np.array([lh["hand_l"].x, lh["hand_l"].y, lh["hand_l"].z])
    me = bpy.data.meshes.new("FPArms")
    verts: list[tuple[float, float, float]] = []
    faces: list[tuple[int, ...]] = []
    mat_idx: list[int] = []
    loop_uv: list[tuple[float, float]] = []
    weights: list[dict[str, float]] = []

    def add(part: dict, material: int, mirror: bool) -> None:
        base = len(verts)
        co = part["co"].copy()
        for i, w in enumerate(part["weights"]):
            wh = sum(v for k, v in w.items() if not k.startswith("lowerarm"))
            f = 1.0 - wh * (1.0 - hs)
            if part.get("bind", True):
                co[i] = wl + (co[i] - wl) / f                     # the game scales the hand bone by hs: pre-divide
        for c in co:
            verts.append((-c[0], c[1], c[2]) if mirror else (c[0], c[1], c[2]))
        for w in part["weights"]:
            weights.append({(k[:-2] + "_r" if mirror else k): v for k, v in w.items()})
        for fi, f in enumerate(part["faces"]):
            idx = tuple(base + v for v in f)
            uvs = part["loop_uv"][fi]
            if mirror != (material == 1):                          # build_sleeve winds the sleeve inside out: flip it, and the mirror flips every part once more
                idx = idx[::-1]
                uvs = uvs[::-1]
            faces.append(idx)
            mat_idx.append(material)
            loop_uv.extend(uvs)

    for mirror in (False, True):
        add(skin_l, 0, mirror)
        add(sleeve_l, 1, mirror)
    me.from_pydata(verts, [], faces)
    me.update()
    uv0 = me.uv_layers.new(name="UVMap")
    uv2 = me.uv_layers.new(name="UV2")
    for li, uv in enumerate(loop_uv):
        uv0.data[li].uv = uv
        uv2.data[li].uv = (0.5 / 16.0, 0.8)                       # segment 0, a little wear; Blender's exporter writes 1 - v (= 0.2)
    for p, m in zip(me.polygons, mat_idx):
        p.material_index = m
        p.use_smooth = True
    obj = bpy.data.objects.new("FPArms", me)
    bpy.context.scene.collection.objects.link(obj)
    groups: dict[str, bpy.types.VertexGroup] = {}
    for vi, w in enumerate(weights):
        for k, v in w.items():
            if k not in groups:
                groups[k] = obj.vertex_groups.new(name=k)
            groups[k].add([vi], v, "REPLACE")
    return obj


def main() -> None:
    fc.reset_scene()
    arm, lh = import_library_skeleton()
    bones_before = [b.name for b in arm.data.bones]
    human, rig = build_human()
    posed = pose_to_library(rig, lh)
    data = extract_left_arm(human, lh, posed)
    skin = make_skin_object(data)
    subdivide(skin)
    pre = np.array([tuple(v.co) for v in skin.data.vertices])
    glove_info = glove.inflate_glove(skin, lh, HAND_SCALE)
    sleeve = build_sleeve(skin, lh)
    orient_outward(sleeve)
    straps = glove.build_straps(sleeve, skin, lh, SLEEVE_SEGMENTS)
    smart_uv(skin)
    skin_arr = mesh_arrays(skin)
    skin_arr["weights"] = twist_ramp(skin_arr["co"], skin_arr["faces"], weights_of(skin), lh)
    skin_arr["nails"] = nail_weights(skin)
    skin_arr["bracer"] = tag_weights(skin, "bracer")
    skin_arr["wrap"] = tag_weights(skin, "wrap")
    hand_v = np.array([tuple(v.co) for v in skin.data.vertices])[: len(pre)]
    sl_arr = mesh_arrays(sleeve)
    sl_arr["loop_uv"] = sleeve_uv(sleeve, lh["lowerarm_l"], (lh["hand_l"] - lh["lowerarm_l"]).normalized())
    axis = (lh["hand_l"] - lh["lowerarm_l"]).normalized()
    sl_w: list[dict[str, float]] = []
    for co in sl_arr["co"]:
        t = float((Vector(co) - lh["lowerarm_l"]).dot(axis))
        lower = float(smoothstep(-0.045, 0.02, np.array([t]))[0])           # the elbow: the sleeve bends with the arm over a few centimetres
        sl_w.append({"lowerarm_l": lower, "upperarm_l": 1.0 - lower} if lower < 0.999 else {"lowerarm_l": 1.0})
    sl_arr["weights"] = sl_w
    sl_arr["bind"] = False
    wl_np = np.array(lh["hand_l"])
    width_before = float(np.ptp(pre[:, 1][np.linalg.norm(pre - wl_np, axis=1) < 0.12]))
    width_after = float(np.ptp(hand_v[:, 1][np.linalg.norm(hand_v - wl_np, axis=1) < 0.12]))
    thick_before = float(np.ptp(pre[:, 2][np.linalg.norm(pre - wl_np, axis=1) < 0.12]))
    thick_after = float(np.ptp(hand_v[:, 2][np.linalg.norm(hand_v - wl_np, axis=1) < 0.12]))
    glove_info.update({"hand_width_before_m": round(width_before, 4), "hand_width_after_m": round(width_after, 4),
                       "hand_thickness_before_m": round(thick_before, 4), "hand_thickness_after_m": round(thick_after, 4)})
    fc.log(f"glove: {glove_info}")
    tex = glove_paint.paint_glove(skin_arr, lh, HAND_SCALE, SKIN_DIR, straps)
    final = build_final(skin_arr, sl_arr, lh, HAND_SCALE)
    for o in (human, rig, skin, sleeve):
        bpy.data.objects.remove(o)
    final.data.materials.append(plain_material("held_skin", "#8C6A58", 0.75))
    final.data.materials.append(plain_material("held_cloth", "#4A4035", 0.95))
    final.parent = arm
    mod = final.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    final.matrix_parent_inverse = arm.matrix_world.inverted()
    bones_after = [b.name for b in arm.data.bones]
    assert bones_before == bones_after and len(bones_after) == 65, "skeleton changed"
    lo, hi = fc.bounds(final)
    tris = fc.triangle_count(final)
    assert tris <= TRI_BUDGET, f"{tris} triangles over the budget {TRI_BUDGET}"
    fc.ARMS_OUT.mkdir(parents=True, exist_ok=True)
    glb = fc.ARMS_OUT / "fp_arms.glb"
    arm.data.bones["neck_01"].name = "_neck_01"        # keep the library's bone order through the exporter (see forge_arms history)
    fc.export_glb(glb)
    fc.rename_in_glb(glb, {"_neck_01": "neck_01"})
    rep = {"id": "fp_arms", "kind": "mpfb_forearms_hands", "source": SOURCE + " (skeleton only); MPFB 2.0.18 base mesh",
           "humanoid": True, "bones": len(bones_after), "bone_order_unchanged": True, "triangles": tris,
           "budget_triangles": TRI_BUDGET, "hand_scale_assumed": HAND_SCALE, "textures": tex,
           "bounds": fc.bounds_godot(lo, hi), "materials": ["held_skin", "held_cloth"], "glove": glove_info,
           "file": glb.relative_to(fc.ROOT).as_posix(), "bytes": glb.stat().st_size,
           "units": "metres, Y up, forward -Z (Godot); skeleton rest pose of the library body; hand vertices are pre-divided by the "
                    "game's hand_scale bone scale (see header)"}
    fc.write_report(fc.ARMS_OUT / "fp_arms.json", rep)
    fc.log(f"fp_arms: tris={tris} bones={rep['bones']} bytes={rep['bytes']}")


main()
