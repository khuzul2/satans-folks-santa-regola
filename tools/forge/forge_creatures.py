"""Forged creatures of art-direction.md 6 (M2-16): wolf, village dog (3 coats), hen, crow.

    python tools/gd.py forge tools/forge/forge_creatures.py content_src/models/creatures          (every recipe)
    python tools/gd.py forge tools/forge/forge_creatures.py content_src/models/creatures/wolf.json

Quadrupeds (kind "quadruped") restyle a library rig from quaternius-animated-animals: turn it to face +Y (Godot -Z), scale it so
the withers reach `withers_m`, bake rotation and scale into the mesh, bones and clips, gaunt the ribs, recolour, and keep the clips named
in `clips`. Birds (kind "hen", "crow") are built here from primitives with a small skeleton and keyed clips.
Writes assets/forged/creatures/<id>.glb + <id>.json and scenes/props/creatures/<id>.clips.json (names, lengths, loops, hit windows).
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import creature_common as cc  # noqa: E402


def recipes() -> list[Path]:
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    target = Path(args[0]) if args else cc.ROOT / "content_src" / "models" / "creatures"
    if not target.is_absolute():
        target = cc.ROOT / target
    return sorted(target.glob("*.json")) if target.is_dir() else [target]


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ================================================================================================== quadrupeds
def loop_fcurve_scale(act: bpy.types.Action, s: float) -> None:
    for fc in cc.fcurves_of(act):
        if fc.data_path.endswith(".location") or fc.data_path.endswith("location"):
            for k in fc.keyframe_points:
                k.co.y *= s
                k.handle_left.y *= s
                k.handle_right.y *= s
            fc.update()


def build_quadruped(r: dict) -> dict:
    reset()
    src = cc.ROOT / r["source"]
    bpy.ops.import_scene.gltf(filepath=str(src))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    body = next(o for o in meshes if len(o.material_slots) > 0)
    for o in meshes:
        if o is not body:
            bpy.data.objects.remove(o)                             # helper icosphere (bone shape)
    if arm.animation_data:
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)

    # --- measure the withers in the rest pose (library units): highest point just behind the front shoulder joint
    lo_y, hi_y = r["withers_band_y"]
    zs = [v.co.z for v in body.data.vertices if lo_y <= v.co.y <= hi_y and abs(v.co.x) < 0.45]
    withers_src = max(zs)
    s = r["withers_m"] / withers_src
    cc.log(f"{r['id']}: withers in source {withers_src:.3f}, scale {s:.4f}")

    # --- gaunter ribs: pull the torso in, drop the belly line, in rest pose (weights follow)
    g = r.get("gaunt")
    if g:
        names = {vg.index: vg.name for vg in body.vertex_groups}
        for v in body.data.vertices:
            w = sum(x.weight for x in v.groups if names[x.group] in g["groups"])
            if w <= 0.0:
                continue
            w = min(w, 1.0)
            v.co.x *= 1.0 - g["waist"] * w
            if v.co.z < g["belly_z"]:
                v.co.z = g["belly_z"] + (v.co.z - g["belly_z"]) * (1.0 - g["tuck"] * w)

    # --- face +Y, scale, bake into mesh + armature + clips
    bpy.context.view_layer.update()
    mw = body.matrix_world.copy()
    body.parent = None
    body.data.transform(mw)
    body.matrix_world = Matrix.Identity(4)
    arm.rotation_mode = "XYZ"
    arm.rotation_euler = (0.0, 0.0, math.pi)
    arm.scale = (s, s, s)
    body.data.transform(Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Scale(s, 4))
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for act in bpy.data.actions:
        loop_fcurve_scale(act, s)
    body.parent = arm
    body.matrix_parent_inverse = Matrix.Identity(4)

    # --- the feet go on the ground: lift the whole creature so the lowest rest vertex is z = 0 (Body bone carries the offset)
    lo, hi = cc.mesh_bounds_world(body)
    lift = -lo.z
    cc.log(f"{r['id']}: lift {lift:.4f}")
    body.data.transform(Matrix.Translation((0, 0, lift)))
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones:
        eb.translate(Vector((0, 0, lift)))
    bpy.ops.object.mode_set(mode="OBJECT")

    # --- materials
    for slot in body.material_slots:
        spec = r["materials"].get(slot.material.name)
        if spec is None:
            raise RuntimeError("unmapped material " + slot.material.name)
        slot.material = cc.make_material(spec["name"], spec["colour"], spec.get("rough", 0.9))

    # --- clips: keep the mapped ones, rename, drop the rest
    keep = r["clips"]
    for act in list(bpy.data.actions):
        if act.name in keep:
            act.name = keep[act.name]["name"]
        else:
            bpy.data.actions.remove(act)
    fps = bpy.context.scene.render.fps
    clips: dict[str, dict] = {}
    for src_name, spec in keep.items():
        act = bpy.data.actions[spec["name"]]
        act.use_fake_user = True
        length = int(act.frame_range[1]) / fps
        clips[spec["name"]] = {"length_s": round(length, 4), "loop": spec["loop"], "source_clip": src_name, "frames": int(act.frame_range[1])}
        act["loop"] = spec["loop"]

    # --- bite hit window from the head bone's forward travel in the attack clip
    ev = r.get("hit_window")
    if ev:
        act = bpy.data.actions[ev["clip"]]
        n = int(act.frame_range[1])
        frames = list(range(0, n + 1))
        pts = cc.eval_world(arm, act, ev["bone"], frames, tail=True)
        ys = [p.y for p in pts]
        cc.log("head y " + " ".join(f"{y:.2f}" for y in ys) + " | z " + " ".join(f"{p.z:.2f}" for p in pts))
        ymin, ymax = min(ys), max(ys)
        peak = ys.index(ymax)
        pmin = min(ys[:peak + 1])
        thr = pmin + ev["fraction"] * (ymax - pmin)
        first = next(i for i in range(peak + 1) if ys[i] >= thr)
        last = min(peak + 1, n)
        windup_s = first / fps
        active_s = (last - first) / fps
        clips[ev["clip"]]["hit"] = {"windup_s": round(windup_s, 3), "active_s": round(active_s, 3),
                                    "peak_s": round(peak / fps, 3), "recover_s": round(clips[ev["clip"]]["length_s"] - last / fps, 3),
                                    "reach_m": round(ymax - ys[0], 3), "bone": ev["bone"], "rule": f"from the frame the head thrust passes {ev['fraction']} of its travel (min before peak to peak) until one frame after the peak"}
        cc.log(f"{r['id']}: bite windup {windup_s:.3f} s active {active_s:.3f} s peak {peak / fps:.3f} s reach {ymax - ys[0]:.2f} m")
        bpy.context.scene.frame_set(0)

    # --- start from the rest pose, clean, export
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
    arm.name = "Armature"
    body.name = r["mesh_name"]
    return finish(r, body, arm, clips, {"withers_m": r["withers_m"], "scale_applied": round(s, 5), "source": r["source"]})


# ================================================================================================== hen
HEN = {
    "Body": ((0.0, -0.02, 0.20), (0.0, 0.05, 0.27), None),
    "Head": ((0.0, 0.11, 0.285), (0.0, 0.17, 0.36), "Body"),
    "Tail": ((0.0, -0.11, 0.25), (0.0, -0.20, 0.34), "Body"),
    "Wing.L": ((0.085, 0.03, 0.26), (0.095, -0.07, 0.24), "Body"),
    "Wing.R": ((-0.085, 0.03, 0.26), (-0.095, -0.07, 0.24), "Body"),
    "Leg.L": ((0.045, 0.0, 0.15), (0.045, 0.0, 0.0), "Body"),
    "Leg.R": ((-0.045, 0.0, 0.15), (-0.045, 0.0, 0.0), "Body"),
}


def build_hen(r: dict) -> dict:
    reset()
    p = r["palette"]
    for name, spec in {"cr_hen_feather": (p["feather"], 0.95, False), "cr_hen_dark": (p["dark"], 0.95, False),
                       "cr_hen_comb": (p["comb"], 0.7, True), "cr_hen_beak": (p["beak"], 0.6, False),
                       "cr_hen_leg": (p["leg"], 0.8, False), "cr_hen_eye": (p["eye"], 0.3, False),
                       "cr_hen_wing": (p["wing"], 0.95, True)}.items():
        cc.make_material(name, spec[0], spec[1], spec[2])
    P = cc.Parts()
    P.ellipsoid((0, -0.01, 0.205), (0.090, 0.140, 0.100), "Body", "cr_hen_feather", 8, 5, (math.radians(-12), 0, 0))
    P.ellipsoid((0, 0.075, 0.245), (0.065, 0.070, 0.085), "Body", "cr_hen_feather", 6, 4)          # breast
    P.cone((0, 0.09, 0.27), (0, 0.145, 0.345), 0.045, 0.028, "Head", "cr_hen_feather", 5)           # neck
    P.ellipsoid((0, 0.16, 0.365), (0.030, 0.040, 0.033), "Head", "cr_hen_feather", 6, 4)            # head
    P.cone((0, 0.195, 0.362), (0, 0.235, 0.352), 0.014, 0.003, "Head", "cr_hen_beak", 4)            # beak
    P.poly([(0, 0.145, 0.392), (0, 0.17, 0.392), (0, 0.178, 0.412), (0, 0.164, 0.402), (0, 0.152, 0.416), (0, 0.140, 0.40)], "Head", "cr_hen_comb")
    P.poly([(0, 0.198, 0.350), (0, 0.208, 0.322), (0, 0.186, 0.340)], "Head", "cr_hen_comb")       # wattle
    for sx in (0.029, -0.029):
        P.ellipsoid((sx, 0.172, 0.370), (0.004, 0.005, 0.005), "Head", "cr_hen_eye", 4, 3)
    for k, (dx, ang) in enumerate(((-0.025, 18), (0.0, 0), (0.025, -18))):                           # tail feathers
        a = math.radians(ang)
        base = Vector((dx * 0.5, -0.115, 0.225))
        tip = Vector((dx * 0.5 + 0.09 * math.sin(a), -0.205, 0.345 + (0.02 if k == 1 else 0.0)))
        mid = base.lerp(tip, 0.5)
        P.poly([base + Vector((-0.02, 0, 0)), base + Vector((0.02, 0, 0)), mid + Vector((0.035, 0, 0)), tip, mid + Vector((-0.035, 0, 0))], "Tail", "cr_hen_dark")
    for sx, nm in ((1.0, "Wing.L"), (-1.0, "Wing.R")):                                               # wings: flat blades along the flank
        root = Vector((0.085 * sx, 0.055, 0.265))
        pts = [root, root + Vector((0.012 * sx, -0.05, 0.015)), root + Vector((0.02 * sx, -0.115, -0.005)),
               root + Vector((0.016 * sx, -0.145, -0.05)), root + Vector((0.012 * sx, -0.07, -0.085)), root + Vector((0.005 * sx, 0.0, -0.06))]
        P.poly(pts if sx > 0 else pts[::-1], nm, "cr_hen_wing")
    for sx, nm in ((1.0, "Leg.L"), (-1.0, "Leg.R")):
        P.cone((0.045 * sx, 0.0, 0.0), (0.045 * sx, 0.0, 0.15), 0.012, 0.007, nm, "cr_hen_leg", 4)
        P.poly([(0.045 * sx, 0.0, 0.004), (0.045 * sx - 0.02, 0.05, 0.004), (0.045 * sx + 0.02, 0.05, 0.004)], nm, "cr_hen_leg")
        P.poly([(0.045 * sx, 0.0, 0.004), (0.045 * sx + 0.02, 0.05, 0.004), (0.045 * sx - 0.02, 0.05, 0.004)], nm, "cr_hen_leg")
    mesh = P.build(r["mesh_name"], list(HEN))
    arm = cc.make_armature("Armature", HEN)
    cc.bind(mesh, arm)
    ps = cc.Poser(arm, 24)
    S = math.sin
    TAU = math.tau

    def idle(t, p):
        p.pose("Body", move=(0, 0, 0.004 * S(TAU * t)))
        p.pose("Head", (4 * S(TAU * t * 2), 10 * S(TAU * t), 0), (0, 0.004 * S(TAU * t), 0))
        p.pose("Tail", (3 * S(TAU * t), 0, 0))

    def peck(t, p):
        u = (t * 2.0) % 1.0                                   # two pecks per loop
        dip = max(0.0, S(math.pi * min(u / 0.45, 1.0))) if u < 0.45 else 0.0
        p.pose("Body", (28 * dip, 0, 0), (0, 0.02 * dip, -0.035 * dip))
        p.pose("Head", (35 * dip, 0, 0), (0, 0.03 * dip, 0))
        p.pose("Tail", (-12 * dip, 0, 0))
        p.pose("Leg.L", (-8 * dip, 0, 0))
        p.pose("Leg.R", (-8 * dip, 0, 0))

    def walk(t, p):
        a = S(TAU * t)
        b = S(TAU * t + math.pi)
        p.pose("Body", (0, 3 * a, 0), (0, 0, 0.006 * abs(S(TAU * t * 2))))
        p.pose("Head", (0, 0, 0), (0, 0.025 * S(TAU * t + 0.6), 0))
        p.pose("Leg.L", (38 * a, 0, 0), (0, 0, max(0.0, 0.02 * S(TAU * t + math.pi / 2))))
        p.pose("Leg.R", (38 * b, 0, 0), (0, 0, max(0.0, 0.02 * S(TAU * t - math.pi / 2))))
        p.pose("Tail", (4 * S(TAU * t * 2), 0, 0))

    def flutter(t, p):
        f = S(TAU * t * 3)                                    # three beats per loop
        p.pose("Body", (-14, 0, 0), (0, 0, 0.05 + 0.025 * f))
        p.pose("Head", (10, 0, 0))
        p.pose("Wing.L", (0, -(55 + 35 * f), 55))
        p.pose("Wing.R", (0, (55 + 35 * f), -55))
        p.pose("Tail", (-25 + 8 * f, 0, 0))
        p.pose("Leg.L", (30, 0, 0))
        p.pose("Leg.R", (30, 0, 0))

    for name, frames, fn, loop in (("Idle", 48, idle, True), ("Peck", 36, peck, True), ("Walk", 17, walk, True), ("Flutter", 14, flutter, True)):
        ps.clip(name, frames, fn, loop)
    return finish_bird(r, mesh, arm, ps, {"height_m": 0.4})


# ================================================================================================== crow
CROW = {
    "Body": ((0.0, -0.02, 0.19), (0.0, 0.05, 0.25), None),
    "Head": ((0.0, 0.085, 0.265), (0.0, 0.14, 0.30), "Body"),
    "Tail": ((0.0, -0.10, 0.20), (0.0, -0.20, 0.17), "Body"),
    "Wing1.L": ((0.05, 0.04, 0.245), (0.055, -0.05, 0.235), "Body"),
    "Wing2.L": ((0.055, -0.05, 0.235), (0.055, -0.15, 0.20), "Wing1.L"),
    "Wing1.R": ((-0.05, 0.04, 0.245), (-0.055, -0.05, 0.235), "Body"),
    "Wing2.R": ((-0.055, -0.05, 0.235), (-0.055, -0.15, 0.20), "Wing1.R"),
    "Leg.L": ((0.025, 0.0, 0.17), (0.025, 0.0, 0.0), "Body"),
    "Leg.R": ((-0.025, 0.0, 0.17), (-0.025, 0.0, 0.0), "Body"),
}


def build_crow(r: dict) -> dict:
    reset()
    p = r["palette"]
    for name, spec in {"cr_crow_feather": (p["feather"], 0.55, False), "cr_crow_wing": (p["wing"], 0.55, True),
                       "cr_crow_beak": (p["beak"], 0.5, False), "cr_crow_leg": (p["leg"], 0.7, False)}.items():
        cc.make_material(name, spec[0], spec[1], spec[2])
    P = cc.Parts()
    P.ellipsoid((0, 0.0, 0.205), (0.055, 0.120, 0.060), "Body", "cr_crow_feather", 7, 4, (math.radians(22), 0, 0))
    P.ellipsoid((0, 0.115, 0.275), (0.036, 0.042, 0.038), "Head", "cr_crow_feather", 6, 3)
    P.cone((0, 0.145, 0.282), (0, 0.205, 0.268), 0.016, 0.003, "Head", "cr_crow_beak", 4)
    P.poly([(0.016, -0.09, 0.215), (-0.016, -0.09, 0.215), (-0.03, -0.20, 0.175), (0.0, -0.215, 0.172), (0.03, -0.20, 0.175)], "Tail", "cr_crow_wing")
    for sx, w1, w2 in ((1.0, "Wing1.L", "Wing2.L"), (-1.0, "Wing1.R", "Wing2.R")):
        a = [(0.045 * sx, 0.07, 0.25), (0.058 * sx, -0.05, 0.245), (0.07 * sx, -0.06, 0.205), (0.052 * sx, 0.04, 0.20)]
        P.poly(a if sx > 0 else a[::-1], w1, "cr_crow_wing")
        b = [(0.058 * sx, -0.05, 0.245), (0.062 * sx, -0.15, 0.215), (0.052 * sx, -0.21, 0.185), (0.066 * sx, -0.12, 0.19), (0.07 * sx, -0.06, 0.205)]
        P.poly(b if sx > 0 else b[::-1], w2, "cr_crow_wing")
    for sx, nm in ((1.0, "Leg.L"), (-1.0, "Leg.R")):
        P.cone((0.025 * sx, 0.0, 0.0), (0.025 * sx, 0.0, 0.17), 0.008, 0.005, nm, "cr_crow_leg", 4)
        P.poly([(0.025 * sx, 0.0, 0.003), (0.025 * sx - 0.013, 0.04, 0.003), (0.025 * sx + 0.013, 0.04, 0.003)], nm, "cr_crow_leg")
        P.poly([(0.025 * sx, 0.0, 0.003), (0.025 * sx + 0.013, 0.04, 0.003), (0.025 * sx - 0.013, 0.04, 0.003)], nm, "cr_crow_leg")
    mesh = P.build(r["mesh_name"], list(CROW))
    arm = cc.make_armature("Armature", CROW)
    cc.bind(mesh, arm)
    ps = cc.Poser(arm, 24)
    S = math.sin
    TAU = math.tau

    def spread(p, amount: float, flap: float, fold: float = 0.0) -> None:
        """amount 0 folded .. 1 fully out; flap in degrees about the forward axis (positive lifts the tips)."""
        yaw = 80.0 * amount
        p.pose("Wing1.L", (0, -flap, yaw))
        p.pose("Wing1.R", (0, flap, -yaw))
        p.pose("Wing2.L", (0, -flap * 0.6 - 10 * fold, yaw * 0.12))
        p.pose("Wing2.R", (0, flap * 0.6 + 10 * fold, -yaw * 0.12))

    def idle(t, p):
        p.pose("Body", (2 * S(TAU * t), 0, 0), (0, 0, 0.003 * S(TAU * t)))
        yaw = 35 * S(TAU * t) * (1 if t < 0.5 else 1)
        p.pose("Head", (6 * S(TAU * t * 2), 0, yaw))
        p.pose("Tail", (6 * S(TAU * t * 2 + 1.0), 0, 0))

    def hop(t, p):
        h = max(0.0, S(math.pi * min(t / 0.7, 1.0))) if t < 0.7 else 0.0
        crouch = S(math.pi * min(t / 0.2, 1.0)) if t < 0.2 else 0.0
        p.pose("Body", (-18 * h + 10 * crouch, 0, 0), (0, 0.10 * h, 0.07 * h - 0.025 * crouch))
        p.pose("Head", (12 * h, 0, 0))
        p.pose("Tail", (14 * h, 0, 0))
        p.pose("Leg.L", (-30 * h + 15 * crouch, 0, 0))
        p.pose("Leg.R", (-30 * h + 15 * crouch, 0, 0))
        spread(p, 0.25 * h, 8 * h)

    def takeoff(t, p):
        crouch = S(math.pi * min(t / 0.25, 1.0)) if t < 0.25 else 0.0
        rise = max(0.0, (t - 0.2) / 0.8)
        beat = S(TAU * max(0.0, t - 0.2) * 2.2)
        amount = min(1.0, max(0.0, (t - 0.12) / 0.2))
        p.pose("Body", (-25 * min(rise * 2, 1) + 12 * crouch, 0, 0), (0, 0.10 * rise, 0.30 * rise - 0.03 * crouch))
        p.pose("Head", (18 * min(rise * 2, 1), 0, 0))
        p.pose("Tail", (-18 * min(rise * 2, 1), 0, 0))
        p.pose("Leg.L", (75 * min(rise * 2, 1) + 20 * crouch, 0, 0))
        p.pose("Leg.R", (75 * min(rise * 2, 1) + 20 * crouch, 0, 0))
        spread(p, amount, 55 * beat * amount + 15 * amount)

    def fly(t, p):
        beat = S(TAU * t)
        p.pose("Body", (-8, 0, 0), (0, 0, 0.30 + 0.025 * S(TAU * t + 1.2)))
        p.pose("Head", (8, 0, 0))
        p.pose("Tail", (-6 + 4 * S(TAU * t), 0, 0))
        p.pose("Leg.L", (80, 0, 0))
        p.pose("Leg.R", (80, 0, 0))
        spread(p, 1.0, 45 * beat + 5, fold=max(0.0, -beat))

    for name, frames, fn, loop in (("Idle", 36, idle, True), ("Hop", 12, hop, False), ("Takeoff", 24, takeoff, False), ("Fly", 12, fly, True)):
        ps.clip(name, frames, fn, loop)
    return finish_bird(r, mesh, arm, ps, {"length_m_target": 0.45})


# ================================================================================================== finish
def finish_bird(r: dict, mesh, arm, ps, extra: dict) -> dict:
    fps = ps.fps
    clips = {}
    for act in bpy.data.actions:
        act.use_fake_user = True
        clips[act.name] = {"length_s": round(act.frame_range[1] / fps, 4), "loop": bool(act.get("loop", True)),
                           "frames": int(act.frame_range[1])}
    arm.animation_data.action = None
    ps.reset_all()
    return finish(r, mesh, arm, clips, extra)


def finish(r: dict, mesh, arm, clips: dict, extra: dict) -> dict:
    extra = dict(extra)
    extra["skin_prep"] = cc.prepare_for_skin(mesh)
    lo, hi = cc.mesh_bounds_world(mesh)
    for act in bpy.data.actions:
        act.name = act.name                                      # keep names exact (no |armature suffix)
    glb = cc.OUT_DIR / (r["id"] + ".glb")
    cc.export_glb(glb)
    tris = cc.triangle_count(mesh)
    rep = {
        "id": r["id"], "triangles": tris, "budget_triangles": r.get("budget_triangles"), "bones": len(arm.data.bones),
        "bounds": {"min": [round(lo.x,4), round(lo.z,4), round(-hi.y,4)], "max": [round(hi.x,4), round(hi.z,4), round(-lo.y,4)], "size": [round(abs(hi.x - lo.x), 4), round(hi.z - lo.z, 4), round(hi.y - lo.y, 4)]},
        "materials": [m.name for m in mesh.data.materials], "clips": clips, "units": "metres, Y up, forward -Z (Godot), origin at the feet",
        "file": glb.relative_to(cc.ROOT).as_posix(), "bytes": glb.stat().st_size, "ad_row": r["ad_row"], "fps": bpy.context.scene.render.fps,
        "material_note": "slots cr_* are replaced by master_skin materials in the .glb.import remap (content_src/materials/skin_materials.json); UV2 = segment 0 + wear mask",
    }
    rep.update(extra)
    cc.write_json(cc.OUT_DIR / (r["id"] + ".json"), rep)
    cc.write_json(cc.SCENE_DIR / (r["scene_id"] + ".clips.json"), {"id": r["scene_id"], "model": rep["file"], "fps": rep["fps"], "clips": clips,
                                                                    "note": "hit.windup_s/active_s feed AttackDef windup_s/active_s; times from clip start"})
    cc.log(f"{r['id']}: tris={tris} bones={len(arm.data.bones)} size={rep['bounds']['size']} clips={list(clips)} bytes={rep['bytes']}")
    return rep


def main() -> None:
    for path in recipes():
        r = cc.json.loads(path.read_text(encoding="utf-8"))
        kind = r["kind"]
        if kind == "hoofed":
            continue  # forge_hoofed.py builds the goat and the sheep
        {"quadruped": build_quadruped, "hen": build_hen, "crow": build_crow}[kind](r)


main()
