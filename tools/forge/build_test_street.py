#!/usr/bin/env python3
"""build_test_street.py (M0-13): writes scenes/arenas/test_street.tscn and content_src/models/test_street_cameras.json.

A short street of 6 megakit houses (2 x 3 modules of 2 m, walls, doors, windows, shutters, roofs, gables), props, 3 pines,
2 dead trees, rocks and a ruin wall segment on flat ground. Module nodes are flat children of the root, in the group
`kit_module` with metadata/module = wall|floor|roof, so tests/integration/forge/test_kits.gd can check the 2 m grid.
Deterministic. Usage: python tools/forge/build_test_street.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
LIB = ROOT / "assets" / "library"
MV = "quaternius-medieval-village-megakit"
FP = "quaternius-fantasy-props-megakit"
MR = "quaternius-modular-ruins"
NM = "quaternius-stylized-nature-megakit"
GK = "kenney-graveyard-kit"
VI = "quaternius-medieval-village"
WALL_H = 3.12
ROOF_Y = 3.12 + 0.516 - 0.04


def glb(pack: str, piece: str) -> str:
    hits = sorted((LIB / pack).rglob("*_%s_%s_unrigged.glb" % (pack, piece)))
    if not hits:
        hits = sorted((ROOT / "assets/forged/kits" / pack).glob(piece + ".glb"))
    if len(hits) != 1:
        raise SystemExit("piece not found or ambiguous: %s %s %s" % (pack, piece, hits))
    return "res://" + str(hits[0].relative_to(ROOT)).replace("\\", "/")


class Scene:
    def __init__(self) -> None:
        self.ext: dict[str, str] = {}
        self.ids: dict[str, str] = {}
        self.nodes: list[str] = []
        self.used: set[str] = set()

    def res(self, path: str, kind: str = "PackedScene") -> str:
        if path not in self.ids:
            self.ids[path] = "%d_%s" % (len(self.ids) + 1, Path(path).stem[:12].replace("-", "_").replace(" ", "_"))
            self.ext[path] = '[ext_resource type="%s" path="%s" id="%s"]' % (kind, path, self.ids[path])
        return self.ids[path]

    def name(self, base: str) -> str:
        n, i = base, 2
        while n in self.used:
            n = "%s_%d" % (base, i)
            i += 1
        self.used.add(n)
        return n

    def inst(self, path: str, base: str, pos, yaw_deg: float = 0.0, module: str | None = None, scale: float = 1.0) -> None:
        c, s = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))
        t = (c * scale, 0, s * scale, 0, scale, 0, -s * scale, 0, c * scale, pos[0], pos[1], pos[2])
        txt = "Transform3D(%s)" % ", ".join("%.4f" % v if abs(v) > 1e-9 else "0" for v in t)
        head = '[node name="%s" parent="." instance=ExtResource("%s")%s]' % (
            self.name(base), self.res(path), ' groups=["kit_module"]' if module else "")
        lines = [head, "transform = " + txt]
        if module:
            lines.append('metadata/module = "%s"' % module)
        self.nodes.append("\n".join(lines))


def rot(p, yaw_deg):
    c, s = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))
    return (c * p[0] + s * p[2], p[1], -s * p[0] + c * p[2])


HOUSES = [  # origin x, origin z, side (+1 north: faces +Z, -1 south: faces -Z), style, front pieces, side pieces, back pieces
    (-10, -4, 1, "plaster", ["door-flat", "window-wide-flat"], ["window-wide-round", "straight", "window-thin-round"], ["straight", "window-wide-flat"], "flat"),
    (-4, -4, 1, "brick", ["window-wide-round", "door-round"], ["straight", "window-wide-round", "straight"], ["window-wide-round", "straight"], "round"),
    (2, -4, 1, "plaster", ["window-wide-flat", "door-round"], ["straight", "window-thin-round", "straight"], ["straight", "straight"], "round"),
    (-8, 4, -1, "brick", ["door-flat", "window-wide-flat"], ["window-wide-flat", "straight", "window-wide-flat"], ["straight", "window-wide-flat"], "flat"),
    (-2, 4, -1, "plaster", ["window-wide-round", "door-round"], ["window-thin-round", "straight", "straight"], ["window-wide-flat", "straight"], "round"),
    (4, 4, -1, "brick", ["door-round", "window-wide-round"], ["straight", "window-wide-round", "straight"], ["straight", "window-wide-flat"], "round"),
]


def wall_piece(style: str, kind: str) -> str:
    if style == "brick":
        return "wall-uneven-brick-" + kind if kind != "straight" else "wall-uneven-brick-straight"
    return "wall-plaster-" + kind


def build_house(sc: Scene, idx: int, ox: float, oz: float, side: int, style: str, front, sides, back, deco: str) -> None:
    yaw = 0.0 if side > 0 else 180.0
    org = (ox, 0.0, oz)

    def put(path, base, local, lyaw, module=None):
        w = rot(local, yaw)
        sc.inst(path, "H%d_%s" % (idx, base), (org[0] + w[0], local[1], org[2] + w[2]), yaw + lyaw, module)

    # floor: 2 x 3 cells, centres at odd coordinates
    for cx in (1, 3):
        for cz in (-1, -3, -5):
            put(glb(MV, "floor-wood-dark" if style == "plaster" else "floor-uneven-brick"), "floor", (cx, 0.0, cz), 0, "floor")
    # walls (outward = local +Z for yaw 0): front z=0, back z=-6 (turned 180), right x=4 (+90), left x=0 (-90)
    for i, k in enumerate(front):
        put(glb(MV, wall_piece(style, k)), "front", (1 + 2 * i, 0.0, 0.0), 0, "wall")
    for i, k in enumerate(back):
        put(glb(MV, wall_piece(style, k)), "back", (3 - 2 * i, 0.0, -6.0), 180, "wall")
    for i, k in enumerate(sides):
        put(glb(MV, wall_piece(style, k)), "right", (4.0, 0.0, -1 - 2 * i), 90, "wall")
        put(glb(MV, wall_piece(style, k)), "left", (0.0, 0.0, -5 + 2 * i), -90, "wall")
    # doors and windows fill the openings of the wall pieces that have them
    frame = "wood-dark" if style == "plaster" else "brick"

    def fill(kind: str, local, lyaw: float, front_side: bool) -> None:
        if kind.startswith("door"):
            shape = "flat" if "flat" in kind else "round"
            put(glb(MV, "door-frame-%s-%s" % (shape, frame)), "doorframe", local, lyaw)
            hinge = rot((-0.56, 0.0, 0.0), lyaw)
            put(glb(MV, "door-%s-%s" % (door_no, shape)), "door", (local[0] + hinge[0], 0.0, local[2] + hinge[2]), lyaw)
        elif kind.startswith("window"):
            win = kind.replace("window-", "window-") + "1"
            put(glb(MV, win), "window", local, lyaw)
            if front_side:
                shape = "wide-flat" if "wide-flat" in kind else ("wide-round" if "wide-round" in kind else "thin-round")
                put(glb(MV, "window-shutters-%s-%s" % (shape.replace("thin-flat", "thin-flat"), "open" if idx % 2 else "closed")), "shutter", local, lyaw)

    door_no = [1, 2, 4, 8][idx % 4] if idx % 2 == 0 else 1
    for i, k in enumerate(front):
        fill(k, (1 + 2 * i, 0.0, 0.0), 0, True)
    for i, k in enumerate(back):
        fill(k, (3 - 2 * i, 0.0, -6.0), 180, False)
    for i, k in enumerate(sides):
        fill(k, (4.0, 0.0, -1 - 2 * i), 90, False)
        fill(k, (0.0, 0.0, -5 + 2 * i), -90, False)
    # corners
    for cx, cz in ((0, 0), (4, 0), (0, -6), (4, -6)):
        put(glb(MV, "corner-exterior-wood" if style == "plaster" else "corner-exterior-brick"), "corner", (cx, 0.0, cz), 0)
    # roof (ridge along local Z) and gables
    put(glb(MV, "roof-round-tiles-4x6"), "roof", (2.0, ROOF_Y, -3.0), 0, "roof")
    put(glb(MV, "roof-front-brick4"), "gable_f", (2.0, WALL_H - 0.02, 0.0), 0)
    put(glb(MV, "roof-front-brick4"), "gable_b", (2.0, WALL_H - 0.02, -6.0), 180)
    if idx in (1, 5):  # porch awning above the front door
        door_i = [i for i, k in enumerate(front) if k.startswith("door")][0]
        put(glb(MV, "overhang-roof-plaster"), "awning", (1 + 2 * door_i, 2.45, 1.0), 0)


def main() -> None:
    sc = Scene()
    # ground: mud everywhere, a cobble strip along the street
    mud = sc.res("res://assets/forged/materials/mat_ground_mud.tres", "Material")
    cob = sc.res("res://assets/forged/materials/mat_ground_cobble.tres", "Material")
    for i, h in enumerate(HOUSES):
        build_house(sc, i + 1, *h[:3], h[3], h[4], h[5], h[6], h[7])
    # props along the street
    sc.inst(glb(VI, "well"), "well", (-14.0, 0.0, 0.0), 0)
    sc.inst(glb(VI, "market-stand-1"), "market", (12.0, 0.0, -3.0), 180)
    sc.inst(glb(MV, "prop-wagon"), "wagon", (13.0, 0.0, 3.0), 160)
    for i, p in enumerate([(-6.5, 0, -3.5), (-5.5, 0, -3.6), (4.4, 0, -3.5)]):
        sc.inst(glb(FP, "barrel"), "barrel", p, 20.0 * i)
    sc.inst(glb(FP, "crate-wooden"), "crate", (6.7, 0.0, -3.6), 10)
    sc.inst(glb(FP, "stall-cart-empty"), "cart", (0.0, 0.0, 1.6), 75)
    sc.inst(glb(GK, "hay-bale"), "hay", (-0.8, 0.0, 3.4), 0, scale=1.6)
    sc.inst(glb(GK, "cross-column"), "cross", (9.0, 0.0, 0.0), 0)
    sc.inst(glb(FP, "bucket-wooden-1"), "bucket", (-13.0, 0.0, 1.0), 0)
    # ruin wall segment closing the street to the east
    for i, piece in enumerate(["wall", "wall-broken", "wall-hole"]):
        sc.inst(glb(MR, piece), "ruin_" + piece, (18.0, 0.0, -3.0 + 2 * i), 90, "wall")
    sc.inst(glb(MR, "wall-arch-round"), "ruin_arch", (18.0, 0.0, 6.0), 90)
    sc.inst(glb(MR, "column-round"), "ruin_column", (18.0, 0.0, 3.0), 0)
    # trees and rocks behind the houses
    nat = "res://scenes/props/nature/%s.tscn"
    for i, (t, p) in enumerate([("pine-1", (-12, 0, -20)), ("pine-3", (-3, 0, -22)), ("pine-5", (5, 0, -19)),
                                ("dead-tree-2", (9, 0, -17)), ("dead-tree-4", (-17, 0, 12))]):
        sc.inst(nat % t, t, p, 37.0 * i)
    for i, (r, p) in enumerate([("rock-medium-1", (-8, 0, -14.5)), ("rock-medium-2", (1, 0, -13.5)), ("rock-medium-3", (12, 0, 9))]):
        sc.inst(glb(NM, r), r, p, 50.0 * i)
    # assemble
    ids = list(sc.ext.values())
    out = ['[gd_scene load_steps=%d format=3]\n' % (len(ids) + 5)]
    out += ids
    out.append('\n[sub_resource type="BoxShape3D" id="Ground"]\nsize = Vector3(200, 1, 200)\n')
    out.append('[sub_resource type="BoxMesh" id="MudMesh"]\nsize = Vector3(200, 0.2, 200)\n')
    out.append('[sub_resource type="BoxMesh" id="CobbleMesh"]\nsize = Vector3(60, 0.06, 7)\n')
    out.append('[node name="TestStreet" type="Node3D"]\n')
    out.append('[node name="Ground" type="StaticBody3D" parent="."]\ncollision_layer = 1\ncollision_mask = 0\n')
    out.append('[node name="Shape" type="CollisionShape3D" parent="Ground"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.5, 0)\nshape = SubResource("Ground")\n')
    out.append('[node name="Mud" type="MeshInstance3D" parent="Ground"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.1, 0)\nmesh = SubResource("MudMesh")\nsurface_material_override/0 = ExtResource("%s")\n' % mud)
    out.append('[node name="Cobble" type="MeshInstance3D" parent="Ground"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.03, 0)\nmesh = SubResource("CobbleMesh")\nsurface_material_override/0 = ExtResource("%s")\n' % cob)
    out += [n + "\n" for n in sc.nodes]
    (ROOT / "scenes/arenas").mkdir(parents=True, exist_ok=True)
    (ROOT / "scenes/arenas/test_street.tscn").write_text("\n".join(out), newline="\n")
    cams = [
        {"name": "street_day_west", "position": [-18, 1.7, 0.5], "look_at": [0, 2.0, 0], "hour": 12, "fov": 70},
        {"name": "street_day_east", "position": [14, 1.7, 0.5], "look_at": [-6, 2.0, 0], "hour": 12, "fov": 70},
        {"name": "houses_north_dusk", "position": [-6, 1.7, 3.5], "look_at": [-4, 2.5, -4], "hour": 19, "fov": 65},
        {"name": "houses_south_morning", "position": [2, 1.7, -3.5], "look_at": [0, 2.5, 4], "hour": 9, "fov": 65},
        {"name": "back_trees_day", "position": [-8, 1.7, -11.0], "look_at": [-5, 4.5, -20], "hour": 12, "fov": 70},
        {"name": "ruin_night", "position": [8, 1.7, 0.5], "look_at": [18, 2, 0], "hour": 23, "fov": 70},
        {"name": "street_night", "position": [-18, 1.7, 0.5], "look_at": [0, 2.0, 0], "hour": 23, "fov": 70},
        {"name": "roofs_overview", "position": [-24, 9, 14], "look_at": [-2, 2, -2], "hour": 12, "fov": 55},
    ]
    (ROOT / "content_src/models/test_street_cameras.json").write_text(json.dumps(cams, indent=1) + "\n")
    print("scene: %d nodes, %d ext resources" % (len(sc.nodes), len(ids)))




def lod_sheet() -> None:
    """scenes/arenas/tree_lod_sheet.tscn: 8 rows (pines at LOD0, LOD1, LOD2, billboard; then dead trees), 5 trees each; cameras json."""
    sc = Scene()
    kinds = ["pine", "dead-tree"]
    levels = [("lod0", None), ("lod1", "lod1"), ("lod2", "lod2"), ("billboard", "bb")]
    cams = []
    row = 0
    for kind in kinds:
        for lname, suffix in levels:
            z = -row * 70.0
            for i in range(1, 6):
                t = "%s-%d" % (kind, i)
                path = glb(NM, t) if suffix is None else "res://assets/forged/nature/%s_%s.glb" % (t, suffix)
                sc.inst(path, "%s_%s" % (t, lname), ((i - 3) * 9.0, 0.0, z), 0)
            cams.append({"name": "%s_%s" % (kind, lname), "position": [0, 6.0, z + 34], "look_at": [0, 5.0, z], "hour": 12, "fov": 50})
            row += 1
    mud = sc.res("res://assets/forged/materials/mat_ground_mud.tres", "Material")
    ids = list(sc.ext.values())
    out = ['[gd_scene load_steps=%d format=3]\n' % (len(ids) + 3)] + ids
    out.append('\n[sub_resource type="BoxMesh" id="G"]\nsize = Vector3(80, 0.2, 700)\n')
    out.append('[node name="TreeLodSheet" type="Node3D"]\n')
    out.append('[node name="Ground" type="MeshInstance3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.1, -245)\nmesh = SubResource("G")\nsurface_material_override/0 = ExtResource("%s")\n' % mud)
    out += [n + "\n" for n in sc.nodes]
    (ROOT / "scenes/arenas/tree_lod_sheet.tscn").write_text("\n".join(out), newline="\n")
    (ROOT / "content_src/models/tree_lod_cameras.json").write_text(json.dumps(cams, indent=1) + "\n")


if __name__ == "__main__":
    main()
    lod_sheet()
