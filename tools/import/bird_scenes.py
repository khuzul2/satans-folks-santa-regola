#!/usr/bin/env python3
"""bird_scenes.py: materials, import settings and scenes of the birds that tools/forge/birds makes.

Usage: python tools/import/bird_scenes.py [en_raven ...]
Run after tools/forge/birds/bird.py and one Godot import (it writes the .import files this script then sets), and import once more. Writes
  assets/forged/materials/creatures/mat_<id>.tres     film_skin with the bird's four sheets, darker and lighter feathers from the vertices
  _subresources of <id>.glb.import                    loop flags, the material, the distances at which the levels of detail show
  the parameters of the sheets' .import               mipmaps and texture compression
  scenes/props/creatures/<id>.tscn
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

BIRDS = ("en_raven", "en_hen_film")
SHEETS = {"albedo_tex": "_albedo", "roughness_tex": "_rough", "normal_tex": "_normal", "ao_tex": "_ao"}
LEVELS = {"ranges_m": [5.0, 16.0], "margins_m": [0.0, 0.0]}                    # with margins no level shows after a jump to a place inside one
PARAMS = hookup.PARAMS | {"value_gain": 1.25, "specular": 0.28, "sss_strength": 0.0, "saturation": 1.0}


def material(cid: str, own: dict) -> str:
    home = f"assets/forged/creatures/{cid}/{cid}"
    ext = [("Shader", "shaders/film_skin.gdshader"), ("Texture2D", "assets/forged/textures/tex_hatch/hatch.webp")]
    ext += [("Texture2D", f"{home}{end}.webp") for end in SHEETS.values()]
    lines = [f'[gd_resource type="ShaderMaterial" load_steps={len(ext) + 1} format=3]', ""]
    lines += [f'[ext_resource type="{t}" path="res://{p}" id="{i}"]' for i, (t, p) in enumerate(ext, 1)]
    lines += ["", "[resource]", f'resource_name = "mat_{cid}"', 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")', "shader_parameter/hair_cards = false"]
    lines += [f'shader_parameter/{k} = ExtResource("{i}")' for i, k in enumerate(SHEETS, 3)]
    lines += ["shader_parameter/use_vertex_tint = true"]
    lines += [f"shader_parameter/{k} = {float(v)}" for k, v in sorted((PARAMS | own).items())]
    return "\n".join(lines) + "\n"


def main() -> None:
    late = []
    for cid in sys.argv[1:] or BIRDS:
        home = f"assets/forged/creatures/{cid}/{cid}"
        mat = f"assets/forged/materials/creatures/mat_{cid}.tres"
        recipe = json.loads((ROOT / "content_src" / "models" / "creatures" / f"{cid}.json").read_text(encoding="utf-8"))
        hookup.save(ROOT / mat, material(cid, recipe.get("material", {})))
        for end in SHEETS.values():
            f = ROOT / f"{home}{end}.webp.import"
            if not f.exists():
                late.append(f.name)
                continue
            text = f.read_text(encoding="utf-8")
            for key, value in hookup.TEXTURE.items():
                text = re.sub(rf"^{re.escape(key)}=.*$", f"{key}={value}", text, flags=re.M)
            f.write_text(text, encoding="utf-8", newline="\n")
        f = ROOT / f"{home}.glb.import"
        if f.exists():
            rep = json.loads((ROOT / f"scenes/props/creatures/{cid}.clips.json").read_text(encoding="utf-8")) | {"levels": [0, 1, 2]}
            f.write_text(hoofed_scenes.glb_import(f.read_text(encoding="utf-8"), rep, recipe.get("levels", LEVELS), {f"mat_{cid}": f"res://{mat}"}), encoding="utf-8", newline="\n")
        else:
            late.append(f.name)
        hookup.save(ROOT / f"scenes/props/creatures/{cid}.tscn", f"""[gd_scene load_steps=2 format=3]

[ext_resource type="PackedScene" path="res://{home}.glb" id="1_mesh"]

[node name="{cid}" type="Node3D"]

[node name="Model" parent="." instance=ExtResource("1_mesh")]
""")
    if late:
        print("import the project, then run this again for", ", ".join(late))


if __name__ == "__main__":
    main()
