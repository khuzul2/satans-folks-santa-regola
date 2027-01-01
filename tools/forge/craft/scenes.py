"""Writes what the code loads: scenes/props/craft/*.tscn with the names of studio/craft/plan.md section 4 and the materials of the parts that code changes
(assets/forged/materials/craft). Run it after craft.py: python3 tools/forge/craft/scenes.py"""
import json
import re
from pathlib import Path

import shapes as sh

ROOT = Path(__file__).resolve().parents[3]
SCENES, MATERIALS = ROOT / "scenes/props/craft", ROOT / "assets/forged/materials/craft"
MODEL = "res://assets/forged/craft/%s.glb"
MAT = "res://assets/forged/materials/craft/mat_craft_%s.tres"


def shader_material(name: str, shader: str, values: dict = {}, maps: dict = {}) -> None:
    out = [f'[gd_resource type="ShaderMaterial" load_steps={len(maps) + 2} format=3]', "", f'[ext_resource type="Shader" path="res://shaders/{shader}.gdshader" id="1"]']
    out += [f'[ext_resource type="Texture2D" path="{p}" id="{i}"]' for i, p in enumerate(maps.values(), 2)]
    out += ["", "[resource]", f'resource_name = "mat_craft_{name}"', 'shader = ExtResource("1")'] + [f'shader_parameter/{k} = ExtResource("{i}")' for i, k in enumerate(maps, 2)]
    out += [f"shader_parameter/{k} = {v}" for k, v in values.items()]
    MATERIALS.mkdir(parents=True, exist_ok=True)
    (MATERIALS / f"mat_craft_{name}.tres").write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")


def materials() -> None:
    fluids = json.loads((ROOT / "assets/forged/craft/fluids.json").read_text(encoding="utf-8"))
    vessel = lambda k: {"profile": "PackedFloat32Array(%s)" % ", ".join(map(str, fluids[k]["profile"])), "foot": fluids[k]["foot"], "height": fluids[k]["height"]}        # noqa: E731
    shader_material("grist", "craft_grist", {"fineness": 0.0, "tint": "Color(0.42, 0.38, 0.22, 1)"})
    shader_material("coals", "craft_coals", {"glow": 0.25})
    shader_material("pan_liquid", "craft_liquid", {"fill": 0.62, "simmer": 0.0, "tint": "Color(0.42, 0.34, 0.18, 1)", "value": 0.25, **vessel("craft_pan_liquid")})
    shader_material("vial_liquid", "craft_liquid", {"fill": 0.0, "simmer": 0.0, "tint": "Color(0.42, 0.34, 0.18, 1)", "in_glass": 1.0, "value": 0.30, **vessel("craft_vial_liquid")})
    shader_material("pot_fill", "craft_liquid", {"fill": 0.0, "simmer": 0.0, "tint": "Color(0.46, 0.42, 0.28, 1)", "paste": 1.0, "value": 0.55, **vessel("craft_pot_fill")})
    f = fluids["craft_vial_liquid"]
    shader_material("glass", "craft_glass", {"line_y": round(f["foot"] + f["height"] * sh.LINE, 5)})
    sheet = "res://assets/forged/textures/tex_craft_candle/%s.webp"
    shader_material("tallow", "craft_tallow", {"lit": 0.0}, {"albedo_tex": sheet % "albedo", "normal_tex": sheet % "normal", "roughness_tex": sheet % "roughness", "ao_tex": sheet % "ao"})
    herbs = {"leaf_tex": "res://assets/forged/textures/tex_craft_herbs/albedo.webp", "normal_tex": "res://assets/forged/textures/tex_craft_herbs/normal.webp"}
    shader_material("herbs", "craft_plant", {}, herbs)
    shader_material("dew", "craft_dew")
    mud = "res://assets/forged/textures/tex_ground_mud/%s.webp"
    shader_material("earth", "craft_earth", {}, {"albedo_tex": mud % "albedo", "normal_tex": mud % "normal", "relief_tex": mud % "relief"})
    shader_material("ring", "craft_ring", {"drawn": 1.0})


class Scene:
    """An own scene over a model: nodes of the model get a material of their own, further nodes are added."""

    def __init__(self, name: str, root: str, model: str = None) -> None:
        self.name, self.root, self.ext, self.sub, self.nodes = name, root, [], [], []
        self.own = []
        self.model = self.add("PackedScene", MODEL % model) if model else None

    def add(self, kind: str, path: str) -> str:
        if (kind, path) not in self.ext:
            self.ext.append((kind, path))
        return f"{self.ext.index((kind, path)) + 1}"

    def changing(self, node: str, material: str, values: dict, shader: str) -> None:
        """`material` copied into the scene, one for every instance, so that code may set it."""
        text = (MATERIALS / f"mat_craft_{material}.tres").read_text(encoding="utf-8")
        rows = [r for r in text[text.index("shader = "):].splitlines()[1:] if r]
        maps = {}
        for r in text.splitlines():
            if r.startswith("[ext_resource") and "Texture2D" in r:
                maps[r.split('id="')[1].split('"')[0]] = r.split('path="')[1].split('"')[0]
        body = [f'shader = ExtResource("{self.add("Shader", f"res://shaders/{shader}.gdshader")}")']
        for r in rows:
            body.append(re.sub(r'ExtResource\("(\w+)"\)', lambda m: f'ExtResource("{self.add("Texture2D", maps[m[1]])}")', r))
        self.sub.append(("ShaderMaterial", f"{node}Own", ["resource_local_to_scene = true"] + body))
        self.over(node, [f'material_override = SubResource("{node}Own")'])

    def over(self, node: str, rows: list, parent: str = ".") -> None:
        self.nodes.append((f'[node name="{node}" parent="{parent}"]', rows))

    def node(self, name: str, kind: str, rows: list = (), parent: str = ".") -> None:
        self.nodes.append((f'[node name="{name}" type="{kind}" parent="{parent}"]', list(rows)))

    def write(self, rows: list = ()) -> None:
        out = [f"[gd_scene load_steps={len(self.ext) + len(self.sub) + 1} format=3]", ""]
        head = [f'[ext_resource type="{k}" path="{p}" id="{i}"]' for i, (k, p) in enumerate(self.ext, 1)]
        out += head + [""]
        for kind, i, body in self.sub:
            out += [f'[sub_resource type="{kind}" id="{i}"]'] + body + [""]
        out += [f'[node name="{self.root}" instance=ExtResource("{self.model}")]' if self.model else f'[node name="{self.root}" type="Node3D"]'] + list(rows) + [""]
        for h, body in self.nodes:
            out += [h] + body + [""]
        SCENES.mkdir(parents=True, exist_ok=True)
        path = SCENES / f"{self.name}.tscn"
        if path.exists():                                                  # keep the uid the editor gave it
            first = path.read_text(encoding="utf-8").splitlines()[0]
            if 'uid="' in first:
                out[0] = out[0][:-1] + ' uid="' + first.split('uid="')[1].split('"')[0] + '"]'
        path.write_text("\n".join(out[:-1]) + "\n", encoding="utf-8", newline="\n")


def bench() -> None:
    s = Scene("mortar", "Mortar", "mortar")
    s.changing("Grist", "grist", {}, "craft_grist")
    s.write()
    s = Scene("coals_dish", "CoalsDish", "coals_dish")
    s.changing("Coals", "coals", {}, "craft_coals")
    s.write()
    s = Scene("brew_pan", "BrewPan", "brew_pan")
    s.changing("Liquid", "pan_liquid", {}, "craft_liquid")
    s.write()
    s = Scene("vial", "Vial", "vial")
    s.changing("Liquid", "vial_liquid", {}, "craft_liquid")
    s.write()
    s = Scene("paste_pot", "PastePot", "paste_pot")
    s.changing("Fill", "pot_fill", {}, "craft_liquid")
    s.over("LidOn", ["visible = false"])
    s.write()
    Scene("recipe_leaf", "RecipeLeaf", "recipe_leaf").write()


def brought() -> None:
    for name, root in (("wax_cake", "WaxCake"), ("honeycomb", "Honeycomb"), ("ring_stick", "RingStick"), ("candle_spill", "CandleSpill")):
        Scene(name, root, name).write()


def plants() -> None:
    for herb in ("hemlock", "yarrow", "dew_herb"):
        s = Scene(f"plant_{herb}", "Plant" + herb.title().replace("_", ""), f"plant_{herb}")
        s.over("Cut", ["visible = false"])
        s.write()


SEAT_X = 0.36                       # root and candle from the middle of the ring: both in one look, the root in the light of the candle


def rite() -> None:
    s = Scene("corpse_candle", "CorpseCandle", "corpse_candle")
    s.changing("Tallow", "tallow", {}, "craft_tallow")
    s.write([f'script = ExtResource("{s.add("Script", "res://scenes/props/craft/corpse_candle.gd")}")'])
    Scene("mandrake_root", "MandrakeRoot", "mandrake_root").write()
    s = Scene("rite_circle", "RiteCircle")
    s.sub.append(("BoxMesh", "Over", ["size = Vector3(3.5, 0.9, 3.5)"]))
    s.sub.append(("ShaderMaterial", "RingOwn", ["resource_local_to_scene = true", "render_priority = 2", f'shader = ExtResource("{s.add("Shader", "res://shaders/craft_ring.gdshader")}")', "shader_parameter/drawn = 1.0", f"shader_parameter/seat_x = {SEAT_X}"]))
    s.node("Ring", "MeshInstance3D", ['cast_shadow = 0', 'mesh = SubResource("Over")', 'material_override = SubResource("RingOwn")'])
    s.node("Seat1", "Marker3D", [f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -{SEAT_X}, 0, 0)"])
    s.node("Seat2", "Marker3D", [f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {SEAT_X}, 0, 0)"])
    s.write()


if __name__ == "__main__":
    materials()
    bench()
    brought()
    plants()
    rite()
    print("scenes", sorted(p.name for p in SCENES.glob("*.tscn")))
