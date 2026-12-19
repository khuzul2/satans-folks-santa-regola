#!/usr/bin/env python3
"""Writes scenes/arenas/combat_arena.tscn (M2-03): a grey-box night yard to prove melee in.
A wall, stairs up to a platform with a sheer edge, a mud patch, a dark nook, cover, five training posts and the player
spawn. The script on the root (src/combat/combat_arena.gd) lights it for night, spawns the player and arms the loadout.
Run: python tools/player/gen_combat_arena.py   (then python tools/gd.py import)"""
import pathlib

OUT = pathlib.Path(__file__).resolve().parents[2] / "scenes" / "arenas" / "combat_arena.tscn"
boxes = []   # (name, material, centre, size, surface)
posts = []   # (name, x, z, yaw_deg)


def box(name, mat, cx, cy, cz, sx, sy, sz, surface="STONE"):
    boxes.append((name, mat, (cx, cy, cz), (sx, sy, sz), surface))


def block_top(name, mat, x, width, top, z_front, z_back, surface="STONE"):
    box(name, mat, x, top / 2.0, (z_front + z_back) / 2.0, width, top, z_front - z_back, surface)


box("Ground", "Cobble", 0, -0.5, 0, 40, 1.0, 40)
box("MudPatch", "Mud", -7, 0.01, 3, 7, 0.02, 6, "MUD")
box("BackWall", "Plaster", 0, 2.0, -14.3, 40, 4.0, 0.6)
box("WestWall", "Plaster", -19.7, 2.0, 0, 0.6, 4.0, 40)
box("EastWall", "Plaster", 19.7, 2.0, 0, 0.6, 4.0, 40)
box("LowWall", "Plaster", -3.0, 0.55, -10.5, 6.0, 1.1, 0.4)
# Stairs: eight 0.2 m risers, 0.55 m treads, climbing towards -z to a platform with a sheer 1.6 m edge on its west side.
for i in range(8):
    block_top("Stair_%d" % i, "Plaster", 11.2, 2.4, 0.2 * (i + 1), 2.0 - 0.55 * i, -12.0)
block_top("Platform", "Plaster", 12.0, 8.0, 1.6, -2.4, -14.0)
# A dark nook in the south-west corner, and cover.
box("NookWallE", "Plaster", -12.0, 1.5, -11.5, 0.4, 3.0, 5.0)
box("NookWallS", "Plaster", -15.5, 1.5, -9.0, 7.0, 3.0, 0.4)
box("NookCrate", "Wood", -16.5, 0.4, -12.5, 0.8, 0.8, 0.8)
box("CrateA", "Wood", 5.0, 0.4, 2.0, 0.9, 0.8, 0.9)
box("CrateB", "Wood", 6.0, 0.9, 2.2, 0.9, 0.8, 0.9)
box("Barrel", "Wood", -1.5, 0.45, 5.5, 0.7, 0.9, 0.7)
for i, x in enumerate([-6, -3, 0, 3, 6]):
    posts.append(("Post%d" % (i + 1), x, -6.0, 0.0))
posts.append(("PostNear", 2.5, -1.5, 0.0))


def fmt(v):
    return ("%.4f" % v).rstrip("0").rstrip(".") if v != int(v) else str(int(v))


mats = {
    "Cobble": (0.20, 0.20, 0.19), "Mud": (0.17, 0.12, 0.08), "Plaster": (0.30, 0.28, 0.25), "Wood": (0.27, 0.19, 0.12),
}
L = ["[gd_scene load_steps=40 format=3]", "",
     '[ext_resource type="Script" path="res://src/combat/combat_arena.gd" id="1"]',
     '[ext_resource type="PackedScene" path="res://scenes/world/environment.tscn" id="2"]',
     '[ext_resource type="PackedScene" path="res://scenes/arenas/training_post.tscn" id="3"]', ""]
for name, c in mats.items():
    L += ['[sub_resource type="StandardMaterial3D" id="%s"]' % name, "albedo_color = Color(%s, %s, %s, 1)" % tuple(fmt(v) for v in c),
          "roughness = 0.95", ""]
for i, (name, mat, c, sz, surf) in enumerate(boxes):
    L += ['[sub_resource type="BoxShape3D" id="S%d"]' % i, "size = Vector3(%s, %s, %s)" % tuple(fmt(v) for v in sz), "",
          '[sub_resource type="BoxMesh" id="M%d"]' % i, 'material = SubResource("%s")' % mat,
          "size = Vector3(%s, %s, %s)" % tuple(fmt(v) for v in sz), ""]
L += ['[node name="CombatArena" type="Node3D"]', 'script = ExtResource("1")', "",
      '[node name="Environment" parent="." instance=ExtResource("2")]', "",
      '[node name="Boxes" type="Node3D" parent="."]', ""]
for i, (name, mat, c, sz, surf) in enumerate(boxes):
    L += ['[node name="%s" type="StaticBody3D" parent="Boxes"]' % name,
          "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s)" % ", ".join(fmt(v) for v in c),
          "collision_layer = 1", "collision_mask = 0", 'metadata/surface = "%s"' % surf, "",
          '[node name="Shape" type="CollisionShape3D" parent="Boxes/%s"]' % name, 'shape = SubResource("S%d")' % i, "",
          '[node name="Mesh" type="MeshInstance3D" parent="Boxes/%s"]' % name, 'mesh = SubResource("M%d")' % i, ""]
L += ['[node name="Posts" type="Node3D" parent="."]', ""]
for name, x, z, yaw in posts:
    L += ['[node name="%s" parent="Posts" instance=ExtResource("3")]' % name,
          "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s, 0, %s)" % (fmt(x), fmt(z)), ""]
L += ['[node name="PlayerSpawn" type="Marker3D" parent="."]',
      "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.05, 9)", ""]
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text("\n".join(L), encoding="utf-8", newline="\n")
print("wrote", OUT)
