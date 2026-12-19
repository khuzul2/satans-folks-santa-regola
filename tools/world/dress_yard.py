"""M2-T: one-off editor of scenes/arenas/combat_arena.tscn and training_post.tscn (world materials, dressing, wall torches).
Run from the repo root: python tools/world/dress_yard.py   (idempotent: works from the cde8a3e (main before M2-T) copy of both scenes)."""
import math, re, subprocess

ARENA = "scenes/arenas/combat_arena.tscn"
POST = "scenes/arenas/training_post.tscn"
MATS = "res://assets/forged/materials/"


def head(path):
    return subprocess.check_output(["git", "show", "cde8a3e:" + path], text=True).replace("\r\n", "\n")


def world_mat(mat, sub_id, prefix, overrides):
    """A ShaderMaterial sub_resource copied from a world .tres (same shader, textures, grime), with a few overrides."""
    text = open("assets/forged/materials/" + mat + ".tres", encoding="utf-8").read().replace("\r\n", "\n")
    exts, params = [], []
    for line in text.split("\n"):
        m = re.match(r'\[ext_resource type="(\w+)" path="([^"]+)" id="([^"]+)"\]', line)
        if m:
            exts.append((m.group(1), m.group(2), prefix + m.group(3)))
        m = re.match(r"shader = ExtResource\(\"([^\"]+)\"\)", line)
        p = re.match(r"(shader_parameter/(\w+)) = (.*)", line)
        if m:
            params.append('shader = ExtResource("%s")' % (prefix + m.group(1)))
        elif p:
            if p.group(2) in overrides:
                continue
            val = re.sub(r'ExtResource\("([^"]+)"\)', lambda q: 'ExtResource("%s")' % (prefix + q.group(1)), p.group(3))
            params.append("%s = %s" % (p.group(1), val))
    for k, v in overrides.items():
        params.append("shader_parameter/%s = %s" % (k, v))
    ext_lines = ['[ext_resource type="%s" path="%s" id="%s"]' % e for e in exts]
    sub = '[sub_resource type="ShaderMaterial" id="%s"]\n%s\n' % (sub_id, "\n".join(params))
    return ext_lines, sub


def basis_tilt(n, deg):
    """Basis (9 floats, column-major as Transform3D wants) tipping +Y towards n (a unit horizontal vector)."""
    ax = (-n[2], 0.0, n[0])   # y x n
    ax = (-n[2] * 1.0, 0.0, n[0] * 1.0)
    # y x n = (1*n2 - 0*n1, 0*n0 - 0*n2, 0*n1 - 1*n0) = (n2, 0, -n0)
    ax = (n[2], 0.0, -n[0])
    t = math.radians(deg)
    c, s = math.cos(t), math.sin(t)
    x, y, z = ax

    def rot(v):
        d = x * v[0] + y * v[1] + z * v[2]
        cr = (y * v[2] - z * v[1], z * v[0] - x * v[2], x * v[1] - y * v[0])
        return tuple(v[i] * c + cr[i] * s + (x, y, z)[i] * d * (1 - c) for i in range(3))
    cols = [rot((1, 0, 0)), rot((0, 1, 0)), rot((0, 0, 1))]
    return [round(v, 5) for col in cols for v in col]


def yaw_basis(deg):
    t = math.radians(deg)
    c, s = math.cos(t), math.sin(t)
    return [round(v, 5) for v in (c, 0, -s, 0, 1, 0, s, 0, c)]


def xf(b, p):
    return "Transform3D(%s, %s, %s, %s)" % (", ".join(str(v) for v in b), *[round(q, 4) for q in p])


# ------------------------------------------------------------------------------------------ training post
def build_post():
    t = head(POST)
    ex1, timber = world_mat("mat_timber", "Sacking", "s_", {"tint": "Color(0.55, 0.51, 0.47, 1)", "saturation": "0.85", "tile_metres": "0.6"})
    t = re.sub(r'\[sub_resource type="StandardMaterial3D" id="Wood"\]\n.*?\n\n', "", t, flags=re.S)
    t = re.sub(r'\[sub_resource type="StandardMaterial3D" id="Straw"\]\n.*?\n\n', "", t, flags=re.S)
    exts = ['[ext_resource type="Material" path="%smat_timber.tres" id="wood"]' % MATS] + ex1
    t = t.replace('[ext_resource type="Script" path="res://src/combat/hit_zone.gd" id="2"]\n',
                  '[ext_resource type="Script" path="res://src/combat/hit_zone.gd" id="2"]\n' + "\n".join(exts) + "\n", 1)
    t = t.replace('SubResource("Wood")', 'ExtResource("wood")').replace('SubResource("Straw")', 'SubResource("Sacking")')
    t = t.replace('[sub_resource type="CylinderShape3D" id="Col"]', timber + "\n" + '[sub_resource type="CylinderShape3D" id="Col"]', 1)
    open(POST, "w", encoding="utf-8", newline="\n").write(t)


# ------------------------------------------------------------------------------------------ arena
DRESS = "res://scenes/world/props/dressing/"
# name, scene, position (x, z), yaw deg, collision box (half-size x, height, half-size z, centre offset x, z) or None
DRESSING = [
    ("Cart", "cart_broken", (-9.0, -13.1), 4, (1.0, 0.9, 0.55, 0.0, 0.0)),
    ("Boards", "boards_leaning", (-1.0, -13.75), 0, (0.4, 1.4, 0.17, 0.0, 0.0)),
    ("LogPile", "log_pile", (7.5, -13.6), 90, None),
    ("LowWallE", "low_wall", (16.8, -13.3), 0, (1.1, 0.6, 0.26, 0.0, 0.0)),
    ("Sacks", "sacks", (-18.8, 4.5), 90, (0.45, 1.0, 0.5, 0.0, 0.0)),
    ("SackOne", "sack_one", (-18.9, -6.8), 90, (0.23, 0.65, 0.22, 0.0, 0.0)),
    ("Firewood", "firewood_stack_big", (-19.0, -2.5), 90, (1.15, 1.25, 0.3, 0.0, 0.0)),
    ("Hurdle", "hurdle", (-19.0, 11.0), 90, (1.0, 1.0, 0.05, 0.0, 0.0)),
    ("Midden", "midden", (-17.0, 14.0), 20, None),
    ("Rubble", "rubble", (-18.0, 0.6), 30, None),
    ("Trough", "trough", (18.8, 6.0), 90, (0.95, 0.8, 0.3, 0.0, 0.0)),
    ("Wheelbarrow", "wheelbarrow", (18.4, -11.0), 70, (0.7, 0.7, 0.35, 0.0, 0.0)),
    ("Planks", "plank_stack", (18.7, -2.5), 90, (1.0, 0.32, 0.17, 0.0, 0.0)),
]
# name, wall inner-face point (x, z), height of the grip, inward normal
TORCHES = [
    ("TorchWest", (-19.4, 5.0), 2.0, (1.0, 0.0, 0.0)),
    ("TorchEast", (19.4, -2.0), 2.0, (-1.0, 0.0, 0.0)),
    ("TorchBack", (3.0, -14.0), 2.0, (0.0, 0.0, 1.0)),
    ("TorchWestFront", (-19.4, 13.0), 2.0, (1.0, 0.0, 0.0)),
    ("TorchEastFront", (19.4, 12.0), 2.0, (-1.0, 0.0, 0.0)),
]


def build_arena():
    t = head(ARENA)
    ext, cobble = world_mat("mat_ground_cobble", "Cobble", "c_", {"tile_metres": "2.0", "tint": "Color(0.55, 0.53, 0.5, 1)"})
    ext2, plaster = world_mat("mat_ruin_stone", "Plaster", "r_", {"tile_metres": "2.0", "tint": "Color(0.74, 0.71, 0.66, 1)"})
    seen, exts = set(), []
    for l in ext + ext2:
        key = l.split("id=")[1]
        if key not in seen:
            seen.add(key)
            exts.append(l)
    exts += ['[ext_resource type="Material" path="%smat_timber.tres" id="m_timber"]' % MATS,
             '[ext_resource type="Material" path="%smat_ground_mud.tres" id="m_mud"]' % MATS,
             '[ext_resource type="Material" path="%smat_iron.tres" id="m_iron"]' % MATS,
             '[ext_resource type="PackedScene" path="res://assets/forged/held/torch.glb" id="torch_mesh"]',
             '[ext_resource type="Script" path="res://scenes/props/held/held_flame.gd" id="flame"]',
             '[ext_resource type="PackedScene" path="%spuddle_mud.tscn" id="puddle"]' % DRESS]
    for _, scene, _, _, _ in DRESSING:
        line = '[ext_resource type="PackedScene" path="%s%s.tscn" id="d_%s"]' % (DRESS, scene, scene)
        if line not in exts:
            exts.append(line)
    # materials out, ours in
    t = re.sub(r'\[sub_resource type="StandardMaterial3D" id="Cobble"\].*?id="S0"\]', "@@MATS@@\n[sub_resource type=\"BoxShape3D\" id=\"S0\"]", t, flags=re.S)
    t = t.replace("@@MATS@@", cobble + "\n" + plaster)
    t = t.replace('SubResource("Mud")', 'ExtResource("m_mud")').replace('SubResource("Wood")', 'ExtResource("m_timber")')
    anchor = '[ext_resource type="PackedScene" path="res://scenes/arenas/training_post.tscn" id="3"]\n'
    t = t.replace(anchor, anchor + "\n".join(exts) + "\n", 1)
    # bracket and shapes
    subs = ['[sub_resource type="BoxMesh" id="BracketArm"]\nmaterial = ExtResource("m_iron")\nsize = Vector3(0.06, 0.05, 0.34)\n',
            '[sub_resource type="BoxMesh" id="BracketBand"]\nmaterial = ExtResource("m_iron")\nsize = Vector3(0.14, 0.05, 0.14)\n',
            '[sub_resource type="BoxMesh" id="BracketPlate"]\nmaterial = ExtResource("m_iron")\nsize = Vector3(0.22, 0.3, 0.04)\n']
    shapes = ['[sub_resource type="BoxShape3D" id="SFront"]\nsize = Vector3(40, 4, 0.6)\n',
              '[sub_resource type="BoxMesh" id="MFront"]\nmaterial = SubResource("Plaster")\nsize = Vector3(40, 4, 0.6)\n']
    nodes = ['\n[node name="FrontWall" type="StaticBody3D" parent="Boxes"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 2, 19.7)\ncollision_layer = 1\ncollision_mask = 0\nmetadata/surface = "STONE"\n',
             '[node name="Shape" type="CollisionShape3D" parent="Boxes/FrontWall"]\nshape = SubResource("SFront")\n',
             '[node name="Mesh" type="MeshInstance3D" parent="Boxes/FrontWall"]\nmesh = SubResource("MFront")\n',
             '[node name="MoonFill" type="DirectionalLight3D" parent="."]\ntransform = Transform3D(0.866, 0.25, -0.433, 0, 0.866, 0.5, 0.5, -0.433, 0.75, 0, 12, 0)\nlight_color = Color(0.55, 0.66, 0.92, 1)\nlight_energy = 0.65\nshadow_enabled = true\nshadow_blur = 2.0\ndirectional_shadow_max_distance = 50.0\n',
             '\n[node name="Dressing" type="Node3D" parent="."]\n']
    for name, scene, (x, z), yaw, box in DRESSING:
        nodes.append('[node name="%s" parent="Dressing" instance=ExtResource("d_%s")]\ntransform = %s\n' % (name, scene, xf(yaw_basis(yaw), (x, 0.0, z))))
        if box:
            hx, h, hz, ox, oz = box
            sid = "DShape_" + name
            shapes.append('[sub_resource type="BoxShape3D" id="%s"]\nsize = Vector3(%s, %s, %s)\n' % (sid, hx * 2, h, hz * 2))
            nodes.append('[node name="%sBody" type="StaticBody3D" parent="Dressing"]\ntransform = %s\ncollision_layer = 1\ncollision_mask = 0\nmetadata/surface = "WOOD"\n' % (name, xf(yaw_basis(yaw), (x, h * 0.5, z))))
            nodes.append('[node name="Shape" type="CollisionShape3D" parent="Dressing/%sBody"]\nshape = SubResource("%s")\n' % (name, sid))
    # mud decals around the patch (patch centre (-7, 3), 7 x 6)
    nodes.append('[node name="MudEdge" type="Node3D" parent="."]\n')
    decals = [(-10.4, 3.0, 90, 2.0), (-3.6, 2.2, 80, 1.8), (-7.0, 6.1, 0, 2.6), (-7.0, -0.1, 180, 2.4), (-10.2, 5.7, 40, 1.4), (-3.9, -0.1, 130, 1.4),
              (-10.1, 0.3, 20, 1.2), (-3.8, 5.8, 70, 1.2)]
    for i, (x, z, yaw, sc) in enumerate(decals):
        b = [v * sc for v in yaw_basis(yaw)]
        b[1] = b[4] = b[7] = 0.0
        b = [round(v, 4) for v in (b[0], 0, b[2], 0, sc, 0, b[6], 0, b[8])]
        nodes.append('[node name="Mud%d" parent="MudEdge" instance=ExtResource("puddle")]\ntransform = %s\n' % (i, xf(b, (x, 0.012, z))))
    # wall torches
    nodes.append('[node name="WallTorches" type="Node3D" parent="."]\n')
    for name, (wx, wz), h, n in TORCHES:
        tilt = basis_tilt(n, 18.0)
        pos = (wx + n[0] * 0.26, h, wz + n[2] * 0.26)
        nodes.append('[node name="%s" type="Node3D" parent="WallTorches"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s, %s, %s)\n' % (name, round(wx, 3), 0.0, round(wz, 3)))
        nodes.append('[node name="Plate" type="MeshInstance3D" parent="WallTorches/%s"]\ntransform = %s\nmesh = SubResource("BracketPlate")\n' % (name, xf(yaw_basis(math.degrees(math.atan2(n[0], n[2]))), (n[0] * 0.02, h, n[2] * 0.02))))
        nodes.append('[node name="Arm" type="MeshInstance3D" parent="WallTorches/%s"]\ntransform = %s\nmesh = SubResource("BracketArm")\n' % (name, xf(yaw_basis(math.degrees(math.atan2(n[0], n[2]))), (n[0] * 0.17, h - 0.1, n[2] * 0.17))))
        nodes.append('[node name="Band" type="MeshInstance3D" parent="WallTorches/%s"]\ntransform = %s\nmesh = SubResource("BracketBand")\n' % (name, xf(yaw_basis(0), (n[0] * 0.3, h - 0.1, n[2] * 0.3))))
        nodes.append('[node name="Torch" type="Node3D" parent="WallTorches/%s"]\ntransform = %s\n' % (name, xf(tilt, (n[0] * 0.3, h - 0.1, n[2] * 0.3))))
        nodes.append('[node name="Mesh" parent="WallTorches/%s/Torch" instance=ExtResource("torch_mesh")]\n' % name)
        nodes.append('[node name="Light" type="OmniLight3D" parent="WallTorches/%s/Torch" groups=["lamp"]]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.0, 0.62, 0.0)\n'
                     'light_color = Color(0.8509804, 0.5411765, 0.22745098, 1)\nlight_energy = 6.0\nomni_range = 7.0\nomni_attenuation = 1.6\n'
                     'script = ExtResource("flame")\nbase_energy = 6.0\nflicker_depth = 0.35\nflicker_hz = 7.0\n' % name)
    # subs before the first node, nodes before PlayerSpawn
    t = t.replace('[node name="CombatArena"', "\n".join(subs + shapes) + "\n" + '[node name="CombatArena"', 1)
    t = t.replace('[node name="PlayerSpawn"', "\n".join(nodes) + '\n[node name="PlayerSpawn"', 1)
    open(ARENA, "w", encoding="utf-8", newline="\n").write(t)


if __name__ == "__main__":
    build_post()
    build_arena()
