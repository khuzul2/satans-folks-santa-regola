#!/usr/bin/env python3
"""dog_scenes.py: materials, import settings and scenes of the village dog that tools/forge/dogs makes, one body in three coats.

Usage: python tools/import/dog_scenes.py
Run after tools/forge/dogs/dog.py and one Godot import (it writes the .import files this script then sets), and import once more. Writes
  assets/forged/materials/creatures/mat_en_dog_film[_dark|_pied].tres   film_skin with the dog's sheets, the coats differ in one of them
  _subresources of en_dog_film.glb.import                               loop flags, the material, the distances of the levels of detail
  scenes/props/creatures/en_dog_film[_dark|_pied].tscn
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

ID = "en_dog_film"
HOME = f"assets/forged/creatures/{ID}/{ID}"
COATS = ("", "_dark", "_pied")
LEVELS = {"ranges_m": [5.0, 15.0], "margins_m": [0.0, 0.0]}                    # with margins no level shows after a jump to a place inside one


def material(coat: str) -> str:
    out = f"assets/forged/materials/creatures/mat_{ID}{coat}.tres"
    ext = [("Shader", "shaders/film_skin.gdshader"), ("Texture2D", "assets/forged/textures/tex_hatch/hatch.webp")]
    ends = {"albedo_tex": f"_albedo{coat}", "roughness_tex": "_rough", "normal_tex": "_normal", "ao_tex": "_ao", "mask_tex": "_mask"}
    ext += [("Texture2D", f"{HOME}{end}.webp") for end in ends.values()]
    lines = [f'[gd_resource type="ShaderMaterial" load_steps={len(ext) + 1} format=3]', ""]
    lines += [f'[ext_resource type="{t}" path="res://{p}" id="{i}"]' for i, (t, p) in enumerate(ext, 1)]
    lines += ["", "[resource]", f'resource_name = "mat_{ID}{coat}"', 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")', "shader_parameter/hair_cards = false"]
    lines += [f'shader_parameter/{k} = ExtResource("{i}")' for i, k in enumerate(ends, 3)]
    lines += [f"shader_parameter/{k} = {float(v)}" for k, v in sorted(hookup.PARAMS.items())]
    hookup.save(ROOT / out, "\n".join(lines) + "\n")
    return out


def scene(coat: str) -> None:
    own = f'\n[ext_resource type="Material" path="res://assets/forged/materials/creatures/mat_{ID}{coat}.tres" id="2_coat"]' if coat else ""
    text = f"""[gd_scene load_steps={3 if coat else 2} format=3]

[ext_resource type="PackedScene" path="res://{HOME}.glb" id="1_mesh"]{own}

[node name="{ID}{coat}" type="Node3D"]

[node name="Model" parent="." instance=ExtResource("1_mesh")]
"""
    if coat:
        for i in range(3):
            text += f'\n[node name="{ID}_lod{i}" parent="Model/Armature/Skeleton3D" index="{i}"]\nsurface_material_override/0 = ExtResource("2_coat")\n'
        text += '\n[editable path="Model"]\n'
    hookup.save(ROOT / f"scenes/props/creatures/{ID}{coat}.tscn", text)


def main() -> None:
    late = []
    for coat in COATS:
        material(coat)
        scene(coat)
    for end in ("_albedo", "_albedo_dark", "_albedo_pied", "_rough", "_normal", "_ao", "_mask"):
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
        rep = json.loads((ROOT / f"scenes/props/creatures/{ID}.clips.json").read_text(encoding="utf-8"))
        mats = {f"mat_{ID}": f"res://assets/forged/materials/creatures/mat_{ID}.tres"}
        f.write_text(hoofed_scenes.glb_import(f.read_text(encoding="utf-8"), rep, LEVELS, mats), encoding="utf-8", newline="\n")
    else:
        late.append(f.name)
    if late:
        print("import the project, then run this again for", ", ".join(late))


if __name__ == "__main__":
    main()
