#!/usr/bin/env python3
"""Writes the kit materials of the sculpted first-person weapons (P3-I): assets/forged/materials/held/mat_held_<class>.tres.

Plain Python, deterministic. Every material is the master_world shader with a CC0 texture set already in the project (tex_iron = ambientCG
Metal032, tex_cloth = ambientCG Fabric030, tex_rust = Poly Haven rusty_metal_02) or a set of tools/forge/paint_held_textures.py (ash, leather), sampled in
object-space triplanar so a swung weapon does not swim the grain. Class names are the glTF material names of the models (held_<class>).
Usage: python tools/forge/build_held_materials.py
"""
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "materials" / "held"

ASH = {"tint": "Color(1.0, 1.0, 1.0, 1)", "saturation": 1.0, "metallic": 0.0, "specular": 0.15, "roughness": 1.0, "roughness_min": 0.75,
       "normal_scale": 0.7, "grime_amount": 0.3, "rough_floor": 0.3, "tile_metres": 0.30, "value_gain": 0.55}
WORN = {"tex_worn_pitchfork", "tex_worn_knife"}                       # painted along the edges of one model, in its own UV (paint_worn_edges.py); the rest of the set is tex_iron
NO_METAL = {"tex_darkwood", "tex_cloth", "tex_ash", "tex_ash_long", "tex_leather"}     # sets without a metallic map
ALONG_Z = {"crossbow", "bolt"}                                        # held models whose wood lies along Z

# class -> (texture set or None, shader parameters)
MATS = {
    # worn dark-grey steel: a tight highlight and dark grime in the pits; it must be lit by the lantern, never glow by itself
    "blade": ("tex_iron", {"tint": "Color(0.20, 0.21, 0.24, 1)", "saturation": 0.25, "metallic": 0.75, "specular": 0.9, "roughness": 1.0, "roughness_min": 0.30, "vm_env_gain": 0.33,
                           "normal_scale": 0.55, "grime_amount": 0.55, "rough_floor": 0.0, "tile_metres": 0.30}),
    # blackened forged iron: furniture of the weapons (guards, sockets, nails, tines): darker and rougher than the blade
    "forged": ("tex_iron", {"tint": "Color(0.11, 0.105, 0.10, 1)", "saturation": 0.4, "metallic": 0.7, "specular": 0.6, "roughness": 1.0, "roughness_min": 0.48, "vm_env_gain": 0.20,
                            "normal_scale": 0.8, "grime_amount": 0.7, "rough_floor": 0.0, "tile_metres": 0.35}),
    # the hand axe's head: a wide flat plate. In the blade steel it took the studio reflection over all of it and read as a pale
    # card; dark forged cheeks, with the ground edge alone bright, and blood that gathers from that edge (blood.gdshaderinc)
    "axe": ("tex_iron", {"tint": "Color(0.13, 0.13, 0.14, 1)", "saturation": 0.3, "metallic": 0.7, "specular": 0.6, "roughness": 1.0, "roughness_min": 0.45, "vm_env_gain": 0.14,
                         "normal_scale": 0.9, "grime_amount": 0.7, "rough_floor": 0.0, "tile_metres": 0.16, "honed_from_x": 0.163, "blood_held_from_edge": 1.0}),
    # the pitchfork's iron with its edges rubbed bare: the fork is carried with the lantern lowered, and only light edges show its outline at night
    "fork": ("tex_worn_pitchfork", {"tint": "Color(1.0, 1.0, 1.0, 1)", "saturation": 0.4, "metallic": 0.7, "specular": 0.6, "roughness": 1.0, "roughness_min": 0.48, "vm_env_gain": 0.20,
                                    "normal_scale": 0.8, "grime_amount": 0.35, "rough_floor": 0.0}),
    # its shaft: the ash, a tone lighter for the same reason
    "shaft": ("tex_ash", {**ASH, "value_gain": 1.05}),
    # the kitchen knife: the blade steel with a whetted edge
    "knife": ("tex_worn_knife", {"tint": "Color(1.0, 1.0, 1.0, 1)", "saturation": 0.25, "metallic": 0.75, "specular": 0.9, "roughness": 1.0, "roughness_min": 0.30, "vm_env_gain": 0.36,
                                 "normal_scale": 0.55, "grime_amount": 0.40, "rough_floor": 0.0}),
    # aged grey ash, matt: any sky shine on a round haft reads as a steel tube. The colour is in the painted set (paint_held_textures.py)
    "ash": ("tex_ash", ASH),
    # the same with the grain along Z, for pieces that lie along Z (ALONG_Z)
    "ash_long": ("tex_ash_long", {**ASH, "value_gain": 0.8}),
    # the club: a dark, knotty, dirty branch, the grain along it (Y); as matt as the ash. A copy of its own: mat_held_wood is shared (PER_ITEM in held_materials.py)
    "club": ("tex_darkwood", {**ASH, "tint": "Color(1.0, 0.99, 0.97, 1)", "specular": 0.1, "normal_scale": 1.0, "grime_amount": 0.4, "value_gain": 1.15}),
    # the buckler's boards, front and back: the same wood, drier
    "boards": ("tex_darkwood", {**ASH, "tint": "Color(1.0, 0.99, 0.97, 1)", "specular": 0.1, "normal_scale": 0.9, "grime_amount": 0.4, "value_gain": 1.3, "tile_metres": 0.42}),
    # the panes of a lantern that is out: sooty horn, no glow
    "pane_dark": (None, {"tint": "Color(0.064, 0.061, 0.056, 1)", "saturation": 1.0, "metallic": 0.0, "specular": 0.25, "roughness": 0.6, "roughness_min": 0.45,
                         "grime_amount": 0.7, "rough_floor": 0.2}),
    # worn dark hide: creased, darkened by grease, paler where it is rubbed; matt
    "leather": ("tex_leather", {"tint": "Color(1.0, 1.0, 1.0, 1)", "saturation": 1.0, "metallic": 0.0, "specular": 0.15, "roughness": 1.0, "roughness_min": 0.75,
                                "normal_scale": 0.7, "grime_amount": 0.25, "rough_floor": 0.3, "tile_metres": 0.14, "value_gain": 1.3}),
    # the crossbow's binding: darker than its stock, or the two melt into one shape at night
    "strap": ("tex_leather", {"tint": "Color(1.0, 1.0, 1.0, 1)", "saturation": 1.0, "metallic": 0.0, "specular": 0.15, "roughness": 1.0, "roughness_min": 0.75,
                              "normal_scale": 0.7, "grime_amount": 0.25, "rough_floor": 0.3, "tile_metres": 0.14, "value_gain": 0.65}),
    # horn (nocks, nut): dark, glossy
    "horn": (None, {"tint": "Color(0.155, 0.147, 0.136, 1)", "saturation": 1.0, "metallic": 0.0, "specular": 0.7, "roughness": 0.45, "roughness_min": 0.25,
                    "grime_amount": 0.2, "rough_floor": 0.0}),
    # tow and pitch of a torch head
    "tow": ("tex_cloth", {"tint": "Color(0.255, 0.245, 0.228, 1)", "saturation": 0.6, "metallic": 0.0, "specular": 0.15, "roughness": 1.0, "roughness_min": 0.8,
                          "normal_scale": 1.0, "grime_amount": 0.6, "rough_floor": 0.4, "tile_metres": 0.25}),
}


def tres(cls: str, tex: str | None, params: dict) -> str:
    ext = ['[ext_resource type="Shader" path="res://shaders/master_world.gdshader" id="1"]',
           '[ext_resource type="Texture2D" path="res://assets/forged/textures/tex_hatch/hatch.png" id="2"]']
    body = ['shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")']
    if tex:
        for i, (slot, f) in enumerate([("albedo_tex", "albedo"), ("roughness_tex", "roughness"), ("normal_tex", "normal"), ("ao_tex", "ao"),
                                       ("metallic_tex", "metallic")]):
            if f == "metallic" and tex in NO_METAL:
                continue
            ext.append('[ext_resource type="Texture2D" path="res://assets/forged/textures/%s/%s.png" id="%d"]' % ("tex_iron" if tex in WORN and f not in ("albedo", "metallic") else tex, f, 3 + i))
            body.append('shader_parameter/%s = ExtResource("%d")' % (slot, 3 + i))
        if tex not in WORN:
            body += ["shader_parameter/use_triplanar = true", "shader_parameter/triplanar_object_space = true", "shader_parameter/blend_sharpness = 4.0"]
    body += ["shader_parameter/puddle_amount = 0.0", "shader_parameter/macro_variation = 0.1"]
    for k, v in params.items():
        body.append("shader_parameter/%s = %s" % (k, v if isinstance(v, str) else repr(v)))
    head = "[gd_resource type=\"ShaderMaterial\" load_steps=%d format=3]\n\n" % (len(ext) + 1)
    return head + "\n".join(ext) + "\n\n[resource]\nresource_name = \"mat_held_%s\"\n" % cls + "\n".join(body) + "\n"


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for cls, (tex, params) in MATS.items():
        (OUT / ("mat_held_%s.tres" % cls)).write_text(tres(cls, tex, params), encoding="utf-8", newline="\n")
    print("wrote %d materials to %s" % (len(MATS), OUT))


if __name__ == "__main__":
    main()


def remap_imports() -> None:
    """The external-material remap of the new slots in every sculpted held .glb.import (same mechanism as tools/import/held_materials.py)."""
    import importlib.util
    import json
    import re
    root = Path(__file__).resolve().parents[2]
    spec = importlib.util.spec_from_file_location("held_materials", root / "tools" / "import" / "held_materials.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    held = root / "assets" / "forged" / "held"
    own = {"held_blade": "mat_held_blade", "held_forged": "mat_held_forged", "held_ash": "mat_held_ash", "held_leather": "mat_held_leather",
           "held_horn": "mat_held_horn", "held_tow": "mat_held_tow", "held_timber": "mat_held_wood", "held_rust": "mat_held_rust",
           "held_iron": "mat_held_steel"}
    for jpath in sorted(held.glob("*.json")):
        item = json.loads(jpath.read_text(encoding="utf-8"))
        if "sculpt" not in str(item.get("source", "")):
            continue
        mine = {**own, **mod.PER_ITEM.get(jpath.stem, {})}
        mapping = {s: "res://assets/forged/materials/held/%s.tres" % mine[s] for s in item.get("materials", []) if s in mine}
        if jpath.stem in ALONG_Z and "held_ash" in mapping:
            mapping["held_ash"] = mapping["held_ash"].replace("mat_held_ash", "mat_held_ash_long")
        imp = held / (jpath.stem + ".glb.import")
        if mapping and imp.exists():
            block = '_subresources={\n"materials": {\n' + ",\n".join(
                '"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (s, r, r)
                for s, r in sorted(mapping.items())) + "\n}\n}"
            text = re.sub(r"_subresources=\{.*\}", lambda m: block, imp.read_text(encoding="utf-8"), count=1, flags=re.S)
            imp.write_text(text, encoding="utf-8", newline="\n")


remap_imports()
