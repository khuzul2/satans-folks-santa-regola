"""Builds the weapons the player holds: python3 tools/forge/weapons/weapons.py [look] <id ...>
Writes for each assets/forged/held/<id>.glb with its report, the maps in assets/forged/textures/tex_held_<id> and two materials that read them: metal and grip
(master_world lets blood gather on what its `metallic` calls metal). Needs `pip install bpy scipy pillow`. `look` also saves /tmp/weapons/<id>.blend."""
import sys
from pathlib import Path

import bpy
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "lantern"))
sys.path.insert(0, str(HERE))
import finish  # noqa: E402
import offhand  # noqa: E402
import ranged  # noqa: E402
import wrought  # noqa: E402
from lantern import HELD, ROOT, lay_out, maps, save, thing  # noqa: E402

TEXTURES, MATERIALS = ROOT / "assets/forged/textures", ROOT / "assets/forged/materials/held"
METAL = {"blade", "iron"}
# id: side of the sheet, markers, what the metal's material has besides the usual
THINGS = {
    "knife": (2048, {"grip_main": [0.0, 0.0, 0.0]}, {"blood_held_reach": 0.8}),
    "throwing_knife": (2048, {"grip_main": [0.0, 0.0, 0.0]}, {"blood_held_reach": 0.8}),
    "handaxe": (2048, {"grip_main": [0.0, 0.0, 0.0]}, {"blood_held_from_edge": 1.0, "vm_env_gain": 0.16}),
    "club": (2048, {"grip_main": [0.0, 0.0, 0.0]}, {}),
    "arming_sword": (2048, {"grip_main": [0.0, 0.0, 0.0]}, {"blood_held_reach": 0.88}),
    "pitchfork": (2048, {"grip_main": [0.0, 0.0, 0.0], "grip_off": [0.0, 0.1705, 0.0]}, {}),
    "bow": (2048, {"grip_main": [0.0, 0.0, 0.0], "grip_off": [0.0, 0.0, 0.1], "string_top": [0.0, 0.484, 0.1], "string_bottom": [0.0, -0.484, 0.1]}, {}),
    "arrow": (1024, {"grip_main": [0.0, 0.0, 0.0]}, {}),
    "crossbow": (2048, {"grip_main": [0.0, 0.0, 0.0], "grip_off": [-0.0096, -0.0463, -0.1971]}, {}),
    "bolt": (1024, {"grip_main": [0.0, 0.0, 0.0]}, {}),
    "torch": (2048, {"grip_main": [0.0, 0.0, 0.0], "flame": [0.0003, 0.4701, 0.0645]}, {}),
    "buckler": (2048, {"grip_main": [0.0, 0.0, 0.0]}, {}),
}
SHAPES = {i: getattr(m, i) for m in (wrought, ranged, offhand) for i in THINGS if hasattr(m, i)}
PAINT = {i: getattr(finish, i) for i in THINGS if hasattr(finish, i)} | ranged.PAINT | offhand.PAINT
USUAL = {"puddle_amount": 0.0, "macro_variation": 0.0, "roughness": 1.0, "normal_scale": 1.0, "grime_amount": 0.0, "rough_floor": 0.0}
OF_METAL = {"tint": "Color(0.64, 0.64, 0.66, 1)", "saturation": 0.35, "metallic": 1.0, "specular": 0.5, "roughness_min": 0.30, "vm_env_gain": 0.13}
OF_GRIP = {"tint": "Color(0.56, 0.55, 0.54, 1)", "saturation": 0.35, "metallic": 0.0, "specular": 0.22, "roughness_min": 0.55}


def material(name: str, folder: str, metal: bool, more: dict) -> str:
    """A .tres on the weapon's own maps."""
    files = {"albedo": "albedo.webp", "roughness": "roughness.webp", "normal": "normal.webp", "ao": "ao.webp"}
    if metal:
        files["metallic"] = "metallic.webp"
    out = [f'[gd_resource type="ShaderMaterial" load_steps={len(files) + 3} format=3]', "", '[ext_resource type="Shader" path="res://shaders/master_world.gdshader" id="1"]',
           '[ext_resource type="Texture2D" path="res://assets/forged/textures/tex_hatch/hatch.webp" id="2"]']
    out += [f'[ext_resource type="Texture2D" path="res://assets/forged/textures/{folder}/{f}" id="{i}"]' for i, f in enumerate(files.values(), 3)]
    out += ["", "[resource]", f'resource_name = "{name}"', 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")']
    out += [f'shader_parameter/{k}_tex = ExtResource("{i}")' for i, k in enumerate(files, 3)]
    values = {**USUAL, **(OF_METAL if metal else OF_GRIP), **(more if metal else {})}
    out += [f"shader_parameter/{k} = {v}" for k, v in values.items()]
    return "\n".join(out) + "\n"


def settings(name: str, folder: Path, kinds: list) -> None:
    """How Godot is to read them: the model's two slots from the .tres files, the maps compressed and with mipmaps (without, they shimmer)."""
    p = HELD / f"{name}.glb.import"
    old = p.read_text(encoding="utf-8")
    a, b = old.index("_subresources="), old.index("gltf/naming_version")
    slots = ",\n".join('"held_%s_%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (name, k, f, f)
                       for k in kinds for f in [f"res://assets/forged/materials/held/mat_held_{name}_{k}.tres"])
    p.write_text(old[:a] + '_subresources={\n"materials": {\n' + slots + "\n}\n}\n" + old[b:], encoding="utf-8", newline="\n")
    for f in ("albedo", "normal", "roughness", "metallic", "ao"):
        q = folder / f"{f}.webp.import"
        if not q.exists():
            like = (TEXTURES / "tex_lantern" / {"albedo": "iron_albedo.webp", "normal": "iron_normal.webp"}.get(f, "iron_roughness.png")).with_suffix(".webp.import" if f in ("albedo", "normal") else ".png.import")
            q.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + like.read_text(encoding="utf-8")[like.read_text(encoding="utf-8").index("[params]"):], encoding="utf-8", newline="\n")


def look(name: str, things: list, folder: Path) -> None:
    for o in things:
        m = o.data.materials[0]
        m.use_nodes = True
        t, s = m.node_tree, m.node_tree.nodes["Principled BSDF"]

        def pic(f: str, data: bool):
            i = t.nodes.new("ShaderNodeTexImage")
            i.image = bpy.data.images.load(str(folder / f))
            i.image.colorspace_settings.name = "Non-Color" if data else "sRGB"
            return i.outputs[0]
        t.links.new(pic("albedo.webp", False), s.inputs["Base Color"])
        nm = t.nodes.new("ShaderNodeNormalMap")
        t.links.new(pic("normal.webp", True), nm.inputs["Color"])
        t.links.new(nm.outputs[0], s.inputs["Normal"])
        t.links.new(pic("roughness.webp", True), s.inputs["Roughness"])
        if m.name.endswith("metal"):
            t.links.new(pic("metallic.webp", True), s.inputs["Metallic"])
    Path("/tmp/weapons").mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=f"/tmp/weapons/{name}.blend")


def build(name: str, to_look: bool) -> None:
    side, marks, more = THINGS[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rows = SHAPES[name]().rows
    rows.sort(key=lambda r: r[1] not in METAL)
    parts = lay_out(rows, side)
    n = sum(k in METAL for _, k, _ in rows)
    m = maps(parts, side, [(q.v, q.f) for q, _, _ in parts], PAINT[name](), 0.03)
    folder = TEXTURES / f"tex_held_{name}"
    folder.mkdir(parents=True, exist_ok=True)
    for f, key in (("albedo", "A"), ("normal", "N"), ("roughness", "R"), ("metallic", "M"), ("ao", "O")):
        p = Image.fromarray(m[key][::-1])
        if key == "O" and side > 1024:
            p = p.resize((side // 2, side // 2), Image.BOX)
        p.save(folder / f"{f}.webp", quality=95 if key in "AN" else 90, method=4)
    things = []
    for kind, metal, own, called in (("metal", True, parts[:n], name), ("grip", False, parts[n:], "Grip")):
        if not own:
            continue
        (MATERIALS / f"mat_held_{name}_{kind}.tres").write_text(material(f"held_{name}_{kind}", folder.name, metal, more), encoding="utf-8", newline="\n")
        things.append(thing(called, own, bpy.data.materials.new(f"held_{name}_{kind}")))
    save(name, things, marks, None, "tools/forge/weapons/weapons.py")
    settings(name, folder, ["grip", "metal"] if n else ["grip"])
    if to_look:
        look(name, things, folder)


if __name__ == "__main__":
    ids = [a for a in sys.argv[1:] if a != "look"] or list(THINGS)
    for i in ids:
        build(i, "look" in sys.argv[1:])
