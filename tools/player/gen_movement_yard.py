#!/usr/bin/env python3
"""Writes scenes/arenas/movement_yard.tscn (M2-01). Grey-box lanes along -Z, one per movement test.
Run: python tools/player/gen_movement_yard.py   (then python tools/gd.py import)"""
import math
import pathlib

OUT = pathlib.Path(__file__).resolve().parents[2] / "scenes" / "arenas" / "movement_yard.tscn"

boxes = []   # (name, center, size, basis_rows or None, surface)
lanes = []   # (name, start)


def box(name, cx, cy, cz, sx, sy, sz, basis=None, surface=None):
    boxes.append((name, (cx, cy, cz), (sx, sy, sz), basis, surface))


def block_top(name, x, width, top, z_front, z_back):
    """A solid block from y=0 to `top`, from z_front (near) to z_back (far, more negative)."""
    box(name, x, top / 2.0, (z_front + z_back) / 2.0, width, top, z_front - z_back)


box("Ground", 0, -0.5, -50, 200, 1.0, 200)
lanes.append(("Run", (0, 0, 0)))

# Stairs of 0.2 m risers (5), 0.6 m treads.
for i in range(5):
    block_top("Stair020_%d" % i, 6, 3, 0.2 * (i + 1), -4 - 0.6 * i, -11)
lanes.append(("Stairs020", (6, 0, 0)))
# Stairs of 0.35 m risers (3), 0.7 m treads.
for i in range(3):
    block_top("Stair035_%d" % i, 12, 3, 0.35 * (i + 1), -4 - 0.7 * i, -10.5)
lanes.append(("Stairs035", (12, 0, 0)))
# One 0.45 m step that must not be climbed by stepping.
block_top("Step045", 18, 3, 0.45, -4, -10)
lanes.append(("Step045", (18, 0, 0)))
# Mantle boxes, front face at z=-3.
block_top("Mantle080", 24, 3, 0.8, -3, -6)
lanes.append(("Mantle080", (24, 0, 0)))
block_top("Mantle120", 28, 3, 1.2, -3, -6)
lanes.append(("Mantle120", (28, 0, 0)))
block_top("Mantle150", 32, 3, 1.5, -3, -6)
lanes.append(("Mantle150", (32, 0, 0)))
# Low ceiling: underside at 1.3 m, from z=-4 to -12.
box("Ceiling130", 36, 1.55, -8, 3, 0.5, 8)
lanes.append(("Ceiling", (36, 0, 0)))


def ramp(name, x, deg, length=8.0, thickness=0.5, z0=-4.0):
    th = math.radians(deg)
    c, s = math.cos(th), math.sin(th)
    # surface starts at (y=0, z=z0) and climbs toward -z; box centre sits half a thickness below it
    cy = s * length / 2.0 - c * thickness / 2.0
    cz = z0 - c * length / 2.0 - s * thickness / 2.0
    basis = (1, 0, 0, 0, c, -s, 0, s, c)
    box(name, x, cy, cz, 3, thickness, length, basis)
    lanes.append((name, (x, 0, 0)))


ramp("Slope40", 44, 40)
ramp("Slope50", 50, 50)
# Platform for the coyote test: top at 1.0 m, edge at z=-8.
box("Platform", 56, 0.5, -5, 6, 1.0, 6)
lanes.append(("Platform", (56, 1.0, -3)))
# A stone pad (surface meta) 2 cm above the mud.
box("StonePad", -6, 0.01, -6, 4, 0.02, 4, None, "STONE")
lanes.append(("StonePad", (-6, 0.02, -5)))


def fmt(v):
    return ("%.4f" % v).rstrip("0").rstrip(".") if v != int(v) else str(int(v))


lines = []
lines.append("[gd_scene format=3]")
lines.append("")
lines.append('[sub_resource type="StandardMaterial3D" id="Grey"]')
lines.append("albedo_color = Color(0.55, 0.55, 0.52, 1)")
lines.append("")
for i, (name, c, sz, basis, surf) in enumerate(boxes):
    lines.append('[sub_resource type="BoxShape3D" id="S%d"]' % i)
    lines.append("size = Vector3(%s, %s, %s)" % tuple(fmt(v) for v in sz))
    lines.append("")
    lines.append('[sub_resource type="BoxMesh" id="M%d"]' % i)
    lines.append('material = SubResource("Grey")')
    lines.append("size = Vector3(%s, %s, %s)" % tuple(fmt(v) for v in sz))
    lines.append("")
lines.append('[node name="MovementYard" type="Node3D"]')
lines.append("")
lines.append('[node name="Sun" type="DirectionalLight3D" parent="."]')
lines.append("transform = Transform3D(0.866, -0.25, 0.433, 0, 0.866, 0.5, -0.5, -0.433, 0.75, 0, 20, 0)")
lines.append("")
lines.append('[node name="Boxes" type="Node3D" parent="."]')
lines.append("")
for i, (name, c, sz, basis, surf) in enumerate(boxes):
    b = basis if basis else (1, 0, 0, 0, 1, 0, 0, 0, 1)
    lines.append('[node name="%s" type="StaticBody3D" parent="Boxes"]' % name)
    lines.append("transform = Transform3D(%s, %s)" % (", ".join(fmt(v) for v in b), ", ".join(fmt(v) for v in c)))
    lines.append("collision_layer = 1")
    lines.append("collision_mask = 0")
    if surf:
        lines.append('metadata/surface = "%s"' % surf)
    lines.append("")
    lines.append('[node name="Shape" type="CollisionShape3D" parent="Boxes/%s"]' % name)
    lines.append('shape = SubResource("S%d")' % i)
    lines.append("")
    lines.append('[node name="Mesh" type="MeshInstance3D" parent="Boxes/%s"]' % name)
    lines.append('mesh = SubResource("M%d")' % i)
    lines.append("")
lines.append('[node name="Lanes" type="Node3D" parent="."]')
lines.append("")
for name, p in lanes:
    lines.append('[node name="%s" type="Marker3D" parent="Lanes"]' % name)
    lines.append("transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s, %s, %s)" % tuple(fmt(v) for v in p))
    lines.append("")
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text("\n".join(lines), encoding="utf-8", newline="\n")
print("wrote", OUT)
