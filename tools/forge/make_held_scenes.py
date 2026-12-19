#!/usr/bin/env python3
"""Writes the Godot wrappers of the forged held items and props (M0-14) from their JSON reports. Plain Python.

  scenes/props/held/<id>.tscn    RigidBody3D (layer 5 debris, collides with the world) + the .glb + Marker3D per marker
                                 + a box CollisionShape3D fitted to the bounds; lantern and torch get a HeldFlame OmniLight3D
  scenes/props/forged/<id>.tscn  StaticBody3D with the same pieces (props stand on the ground)
  scenes/props/held/lineup.tscn  every held item in two rows, a 1 m ruler
  scenes/props/forged/lineup.tscn  every forged prop in a row, a 1 m ruler
Usage: python tools/forge/make_held_scenes.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HELD = ROOT / "assets" / "forged" / "held"
PROPS = ROOT / "assets" / "forged" / "props"
MASS = {"knife": 0.3, "throwing_knife": 0.2, "handaxe": 1.2, "arming_sword": 1.2, "buckler": 1.5, "pitchfork": 2.0,
        "club": 1.5, "crossbow": 3.0, "bolt": 0.1, "hand_lantern": 0.8, "torch": 0.6, "garlic_braid": 0.2, "relic": 0.5,
        "bandage_roll": 0.1, "watchman_staff": 1.5, "hand_bell": 0.4}
LAMPS = {"hand_lantern": ("9.0", "1.0", "0.0", "0.0"), "torch": ("7.0", "1.6", "0.35", "7.0")}   # range m, energy, flicker depth, hz
LINE_ROT = {"crossbow": 90.0, "bolt": 90.0, "buckler": 180.0, "club": 0.0}                            # turn flat items to the camera
HELD_ORDER = ["knife", "throwing_knife", "handaxe", "arming_sword", "club", "buckler", "pitchfork", "crossbow", "bolt",
              "hand_lantern", "torch", "garlic_braid", "relic", "bandage_roll", "watchman_staff", "hand_bell"]


FLAME_TEX = "res://assets/library/kenney-particle-pack/2d_assets/vfx/particles/kenney-particle-pack/vector_vfx-particle_kenney-particle-pack_flame-05_single.png"
# M2-U: the torch flame is particles, not a mesh. CPU particles (no GPU state to keep in sync with a dropped or held node), additive and
# unshaded, the Kenney flame sprite tinted by the colour ramp (tallow amber, AD 2.1/10), billboarded; scale and alpha die away along the life.
TORCH_SUBRES = [
    '[sub_resource type="Gradient" id="FlameRamp"]', "offsets = PackedFloat32Array(0, 0.18, 0.6, 1)",
    "colors = PackedColorArray(0.85, 0.5, 0.18, 0, 0.95, 0.58, 0.2, 0.85, 0.7, 0.28, 0.08, 0.55, 0.25, 0.08, 0.04, 0)", "",
    '[sub_resource type="Curve" id="FlameScale"]', "_data = [Vector2(0, 0.55), 0.0, 0.0, 0, 0, Vector2(0.3, 1), 0.0, 0.0, 0, 0, Vector2(1, 0.25), 0.0, 0.0, 0, 0]",
    "point_count = 3", "",
    '[sub_resource type="StandardMaterial3D" id="FlameMat"]', "transparency = 1", "blend_mode = 1", "shading_mode = 0",
    "vertex_color_use_as_albedo = true", "albedo_color = Color(1, 0.7, 0.32, 1)", 'albedo_texture = ExtResource("4_ftex")',
    "billboard_mode = 3", "billboard_keep_scale = true", "no_depth_test = false", "disable_receive_shadows = true", "",
    '[sub_resource type="QuadMesh" id="FlameQuad"]', 'material = SubResource("FlameMat")', "size = Vector2(0.30, 0.46)", "center_offset = Vector3(0, 0.12, 0)", "",
]


def torch_flame_node(flame_pos) -> list[str]:
    return ['[node name="Flame" type="CPUParticles3D" parent="Mesh"]', "position = " + vec(flame_pos), "cast_shadow = 0",
            "amount = 10", "lifetime = 0.55", "local_coords = true", "draw_order = 2", 'mesh = SubResource("FlameQuad")',
            "direction = Vector3(0, 1, 0)", "spread = 14.0", "gravity = Vector3(0, 0.35, 0)", "initial_velocity_min = 0.06",
            "initial_velocity_max = 0.16", "angle_min = -12.0", "angle_max = 12.0", "scale_amount_min = 0.7", "scale_amount_max = 1.15",
            'scale_amount_curve = SubResource("FlameScale")', 'color_ramp = SubResource("FlameRamp")',
            "emission_shape = 1", "emission_sphere_radius = 0.018", 'script = ExtResource("3_tflame")', ""]


def f(x: float) -> str:
    return ("%.4f" % x).rstrip("0").rstrip(".") if "." in ("%.4f" % x) else "%.4f" % x


def vec(v) -> str:
    return "Vector3(%s, %s, %s)" % (f(v[0]), f(v[1]), f(v[2]))


def node_name(item: str) -> str:
    return "".join(p.capitalize() for p in item.split("_"))


def item_scene(item: str, rep: dict, folder: str, body: str) -> str:
    b = rep["bounds"]
    size = [max(s, 0.01) for s in b["size"]]
    centre = [(b["min"][i] + b["max"][i]) / 2.0 for i in range(3)]
    lamp = LAMPS.get(item)
    ext = [("PackedScene", "res://" + rep["file"], "1_mesh")]
    if lamp:
        ext.append(("Script", "res://scenes/props/held/held_flame.gd", "2_flame"))
    if item == "torch":
        ext += [("Script", "res://scenes/props/held/torch_flame.gd", "3_tflame"),
                ("Texture2D", FLAME_TEX, "4_ftex")]
    lines = ["[gd_scene format=3]", ""]
    for t, p, i in ext:
        lines.append('[ext_resource type="%s" path="%s" id="%s"]' % (t, p, i))
    lines += ["", '[sub_resource type="BoxShape3D" id="Box"]', "size = " + vec(size), ""]
    if item == "torch":
        lines += TORCH_SUBRES
    if body == "RigidBody3D":
        lines += ['[node name="%s" type="RigidBody3D"]' % node_name(item), "collision_layer = 16", "collision_mask = 1",
                  "mass = %s" % f(MASS.get(item, 1.0)), ""]
    else:
        lines += ['[node name="%s" type="StaticBody3D"]' % node_name(item), "collision_layer = 1", "collision_mask = 0", ""]
    lines += ['[node name="Mesh" parent="." instance=ExtResource("1_mesh")]', ""]
    if item == "torch":
        lines += torch_flame_node(rep["markers"]["flame"])
    lines += ['[node name="Shape" type="CollisionShape3D" parent="."]', "position = " + vec(centre), 'shape = SubResource("Box")', ""]
    for name, pos in sorted(rep["markers"].items()):
        lines += ['[node name="%s" type="Marker3D" parent="."]' % name, "position = " + vec(pos), ""]
    if lamp:
        pos = rep["markers"]["flame"]
        lines += ['[node name="Light" type="OmniLight3D" parent="." groups=["lamp"]]', "position = " + vec(pos),
                  "light_color = Color(0.8509804, 0.5411765, 0.22745098, 1)", "light_energy = " + lamp[1],
                  "omni_range = " + lamp[0], "omni_attenuation = 1.6",
                  'script = ExtResource("2_flame")', "base_energy = " + lamp[1], "flicker_depth = " + lamp[2],
                  "flicker_hz = " + lamp[3], ""]
    return "\n".join(lines)


def lineup_scene(items: list[tuple[str, dict, str]], folder: str, cols: int, spacing: float, row_gap: float,
                 ruler: bool = True) -> str:
    lines = ["[gd_scene format=3]", ""]
    for i, (item, rep, scene) in enumerate(items):
        lines.append('[ext_resource type="PackedScene" path="%s" id="%d_s"]' % (scene, i))
    lines += ["", '[sub_resource type="BoxMesh" id="RulerSeg"]', "size = Vector3(0.1, 0.03, 0.03)", "",
              '[node name="Lineup" type="Node3D"]', ""]
    for i, (item, rep, scene) in enumerate(items):
        r, c = divmod(i, cols)
        b = rep["bounds"]
        rot = LINE_ROT.get(item, 0.0) if folder == "held" else 0.0
        y = -b["min"][1] + 0.001
        pos = (c * spacing, y, -r * row_gap)
        lines += ['[node name="%s" parent="." instance=ExtResource("%d_s")]' % (node_name(item), i),
                  "transform = Transform3D(%s, 0, %s, 0, 1, 0, %s, 0, %s, %s, %s, %s)" % (
                      f(math.cos(math.radians(rot))), f(math.sin(math.radians(rot))),
                      f(-math.sin(math.radians(rot))), f(math.cos(math.radians(rot))),
                      f(pos[0]), f(pos[1]), f(pos[2])),
                  "freeze = true" if folder == "held" else "", ""]
    if not ruler:
        return "\n".join(lines)
    # a 1 m ruler in front of the first row, ten alternating segments
    lines += ['[node name="Ruler1m" type="Node3D" parent="."]', "position = Vector3(%s, 0, 0.6)" % f(-0.5), ""]
    for k in range(10):
        lines += ['[node name="Seg%d" type="MeshInstance3D" parent="Ruler1m"]' % k,
                  "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s, 0.015, 0)" % f(0.05 + 0.1 * k),
                  'mesh = SubResource("RulerSeg")', ""]
    return "\n".join(l for l in lines if l is not None)


def main() -> None:
    held: list[tuple[str, dict, str]] = []
    for item in HELD_ORDER:
        rep = json.loads((HELD / (item + ".json")).read_text(encoding="utf-8"))
        scene = "res://scenes/props/held/%s.tscn" % item
        (ROOT / "scenes/props/held" / (item + ".tscn")).write_text(item_scene(item, rep, "held", "RigidBody3D"), encoding="utf-8", newline="\n")
        held.append((item, rep, scene))
    (ROOT / "scenes/props/held/display").mkdir(exist_ok=True)
    for item, rep, scene in held:      # one item raised off the ground and turned to the camera, for turntables
        (ROOT / "scenes/props/held/display" / (item + ".tscn")).write_text(
            lineup_scene([(item, rep, scene)], "held", 1, 1.0, 1.0, ruler=False), encoding="utf-8", newline="\n")
    groups = {"a_blades": ["knife", "throwing_knife", "handaxe", "arming_sword"],
              "b_long": ["club", "buckler", "pitchfork", "watchman_staff"],
              "c_ranged_light": ["crossbow", "bolt", "hand_lantern", "torch"],
              "d_small": ["garlic_braid", "relic", "bandage_roll", "hand_bell"]}
    for gname, ids in groups.items():      # four-item lineups, big enough to judge on a contact sheet
        sel = [t for t in held if t[0] in ids]
        (ROOT / "scenes/props/held" / ("lineup_%s.tscn" % gname)).write_text(
            lineup_scene(sel, "held", 4, 0.55, 1.0, ruler=False), encoding="utf-8", newline="\n")
    (ROOT / "scenes/props/held/lineup.tscn").write_text(lineup_scene(held, "held", 8, 0.62, 1.1), encoding="utf-8", newline="\n")
    props: list[tuple[str, dict, str]] = []
    if PROPS.is_dir():
        for p in sorted(PROPS.glob("*.json")):
            rep = json.loads(p.read_text(encoding="utf-8"))
            scene = "res://scenes/props/forged/%s.tscn" % p.stem
            (ROOT / "scenes/props/forged" / (p.stem + ".tscn")).write_text(item_scene(p.stem, rep, "forged", "StaticBody3D"), encoding="utf-8", newline="\n")
            props.append((p.stem, rep, scene))
        (ROOT / "scenes/props/forged/display").mkdir(exist_ok=True)
        for item, rep, scene in props:
            (ROOT / "scenes/props/forged/display" / (item + ".tscn")).write_text(
                lineup_scene([(item, rep, scene)], "forged", 1, 1.0, 1.0, ruler=False), encoding="utf-8", newline="\n")
        if props:
            (ROOT / "scenes/props/forged/lineup.tscn").write_text(lineup_scene(props, "forged", 6, 2.6, 3.0), encoding="utf-8", newline="\n")
    arms = json.loads((ROOT / "assets/forged/fp_arms/fp_arms.json").read_text(encoding="utf-8"))
    (ROOT / "scenes/props/held/fp_arms.tscn").write_text(
        '[gd_scene format=3]\n\n[ext_resource type="PackedScene" path="res://%s" id="1_arms"]\n\n'
        '[node name="FpArms" type="Node3D"]\n\n[node name="Rig" parent="." instance=ExtResource("1_arms")]\n' % arms["file"],
        encoding="utf-8", newline="\n")
    print("scenes written: held=%d props=%d" % (len(held), len(props)))


if __name__ == "__main__":
    main()
