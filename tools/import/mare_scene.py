#!/usr/bin/env python3
"""mare_scene.py: material, import settings and scene of the carter's mare that tools/forge/forge_horse.py makes.

Usage: python tools/import/mare_scene.py
Run after forge_horse.py and one Godot import (it writes the .import files this script then sets), and import once more. Writes
  assets/forged/materials/creatures/mat_en_mare_skin.tres     film_skin with her five sheets; hide, hair and rope share it
  _subresources of en_mare.glb.import                         loop flags, the material, the distances at which her levels of detail show
  the parameters of her sheets' .import                       mipmaps and texture compression
  scenes/props/creatures/en_mare.tscn
Idempotent.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tools" / "forge" / "beasts"), str(ROOT / "tools" / "import")]
import hookup  # noqa: E402
import hoofed_scenes  # noqa: E402

HOME = "assets/forged/creatures/en_mare/en_mare"
SHEETS = {"albedo_tex": "_albedo", "roughness_tex": "_rough", "normal_tex": "_normal", "ao_tex": "_ao", "mask_tex": "_mask"}
MATERIAL = "assets/forged/materials/creatures/mat_en_mare_skin.tres"
LEVELS = {"ranges_m": [9.0, 24.0], "margins_m": [0.0, 0.0]}                    # with margins no level shows after a jump to a place inside one


def material() -> str:
    ext = [("Shader", "shaders/film_skin.gdshader"), ("Texture2D", "assets/forged/textures/tex_hatch/hatch.webp")]
    ext += [("Texture2D", f"{HOME}{end}.webp") for end in SHEETS.values()]
    lines = [f'[gd_resource type="ShaderMaterial" load_steps={len(ext) + 1} format=3]', ""]
    lines += [f'[ext_resource type="{t}" path="res://{p}" id="{i}"]' for i, (t, p) in enumerate(ext, 1)]
    lines += ["", "[resource]", 'resource_name = "mat_en_mare_skin"', 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")', "shader_parameter/hair_cards = false"]
    lines += [f'shader_parameter/{k} = ExtResource("{i}")' for i, k in enumerate(SHEETS, 3)]
    lines += [f"shader_parameter/{k} = {float(v)}" for k, v in hookup.PARAMS.items()]
    return "\n".join(lines) + "\n"


def main() -> None:
    hookup.save(ROOT / MATERIAL, material())
    late = []
    for end in SHEETS.values():
        f = ROOT / f"{HOME}{end}.webp.import"
        if not f.exists():
            late.append(f.name)
            continue
        text = f.read_text(encoding="utf-8")
        for key, value in hookup.TEXTURE.items():
            text = re.sub(rf"^{re.escape(key)}=.*$", f"{key}={value}", text, flags=re.M)
        f.write_text(text, encoding="utf-8", newline="\n")
    f = ROOT / f"{HOME}.glb.import"
    if f.exists():
        rep = json.loads((ROOT / "scenes/props/creatures/en_mare.clips.json").read_text(encoding="utf-8")) | {"levels": [0, 1, 2]}
        slots = {k: "res://" + MATERIAL for k in ("cr_mare", "cr_mare_hair")}
        f.write_text(hoofed_scenes.glb_import(f.read_text(encoding="utf-8"), rep, LEVELS, slots), encoding="utf-8", newline="\n")
    else:
        late.append(f.name)
    hookup.save(ROOT / "scenes/props/creatures/en_mare.tscn", f"""[gd_scene load_steps=2 format=3]

[ext_resource type="PackedScene" path="res://{HOME}.glb" id="1_mesh"]

[node name="en_mare" type="Node3D"]

[node name="Model" parent="." instance=ExtResource("1_mesh")]
""")
    if late:
        print("import the project, then run this again for", ", ".join(late))


if __name__ == "__main__":
    main()
