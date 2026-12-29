"""Hooks a finished animal into the game: its material, the import settings of its files, its entry in the asset manifest and
scenes/props/creatures/en_<kind>.tscn, which then shows the film body instead of the old one. The old body's clips are in the new
.glb already; its .json report says which of them loop.

`python3 hookup.py wolf`, after animal.py; import the project afterwards.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/forge"))
from stored import stored  # noqa: E402
FILM = "assets/forged/creatures/en_{k}_film/en_{k}_film"
SHEETS = {"albedo_tex": "_albedo.webp", "roughness_tex": "_rough.png", "normal_tex": "_normal.webp", "ao_tex": "_ao.png", "mask_tex": "_mask.png"}
PARAMS = {"ao_strength": 0.7, "day_cloth": 0.0, "day_warmth": 0.0, "hatch_scale": 0.3, "normal_scale": 1.0, "porosity": 0.85, "roughness": 1.0,
          "saturation": 0.9, "specular": 0.2, "sss_strength": 0.05, "sss_wrap": 0.5, "value_gain": 1.0, "wear_amount": 0.0}
TEXTURE = {"compress/mode": "2", "compress/high_quality": "true", "mipmaps/generate": "true", "detect_3d/compress_to": "0"}
MANIFEST = ROOT / "content_src/assets/manifest/forge_creatures.json"


def save(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")
    print(path.relative_to(ROOT))


def sheet(kind: str, end: str) -> str:
    """The file of that ending as it is stored now."""
    return stored(ROOT / (FILM.format(k=kind) + end)).relative_to(ROOT).as_posix()


def material(kind: str) -> str:
    out = f"assets/forged/materials/creatures/mat_en_{kind}_film_skin.tres"
    ext = [("Shader", "shaders/film_skin.gdshader"), ("Texture2D", "assets/forged/textures/tex_hatch/hatch.webp")]
    ext += [("Texture2D", sheet(kind, end)) for end in SHEETS.values()]
    lines = [f'[gd_resource type="ShaderMaterial" load_steps={len(ext) + 1} format=3]', ""]
    lines += [f'[ext_resource type="{t}" path="res://{p}" id="{i}"]' for i, (t, p) in enumerate(ext, 1)]
    lines += ["", "[resource]", f'resource_name = "mat_en_{kind}_film_skin"', 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")', "shader_parameter/hair_cards = false"]
    lines += [f'shader_parameter/{k} = ExtResource("{i}")' for i, k in enumerate(SHEETS, 3)]
    lines += [f"shader_parameter/{k} = {float(v)}" for k, v in PARAMS.items()]
    save(ROOT / out, "\n".join(lines) + "\n")
    return out


def settings(kind: str, mat: str) -> list:
    """Sets the import settings in the .import files; the ones Godot has not written yet are named."""
    missing = []
    for end in SHEETS.values():
        f = stored(ROOT / (FILM.format(k=kind) + end + ".import"))
        if not f.exists():
            missing.append(f.name)
            continue
        text = f.read_text(encoding="utf-8")
        for key, value in TEXTURE.items():
            text = re.sub(rf"^{re.escape(key)}=.*$", f"{key}={value}", text, flags=re.M)
        f.write_text(text, encoding="utf-8", newline="\n")
    f = ROOT / (FILM.format(k=kind) + ".glb.import")
    if not f.exists():
        return missing + [f.name]
    clips = json.loads((ROOT / f"assets/forged/creatures/en_{kind}.json").read_text(encoding="utf-8"))["clips"]
    sub = {"animations": {n: {"settings/loop_mode": 1 if c["loop"] else 0} for n, c in sorted(clips.items())},
           "materials": {f"mat_en_{kind}_film_plain": {"use_external/enabled": True, "use_external/fallback_path": f"res://{mat}", "use_external/path": f"res://{mat}"}}}
    text = f.read_text(encoding="utf-8")
    at = text.index("_subresources=")
    end = re.search(r"^gltf/", text[at:], re.M)
    f.write_text(text[:at] + "_subresources=" + json.dumps(sub, separators=(",", ":")) + "\n" + text[at + end.start():], encoding="utf-8", newline="\n")
    return missing


def manifest(kind: str, mat: str) -> None:
    pid = f"en_{kind}_film"
    entry = {"id": pid, "source": "made", "source_licence": "CC0", "script": "tools/forge/beasts/animal.py",
             "purpose": f"Film-quality {kind}: sculpted as a distance field, painted coat and fur cards, jaw and lips that move; skeleton and clips of en_{kind}",
             "recipe": f"python3 tools/forge/beasts/animal.py {kind}, then tools/forge/beasts/hookup.py {kind}",
             "source_material": f"skeleton and clips: en_{kind} in this manifest; the form and the textures are procedural (seeded numpy noise)",
             "files": [sheet(kind, end) for end in (".glb", *SHEETS.values())] + [mat]}
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    rest = [e for e in data["entries"] if e["id"] != pid]
    after = max(i for i, e in enumerate(rest) if e["id"].startswith(f"en_{kind}"))
    data["entries"] = rest[:after + 1] + [entry] + rest[after + 1:]
    save(MANIFEST, json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def scene(kind: str) -> None:
    f = ROOT / f"scenes/props/creatures/en_{kind}.tscn"
    save(f, f.read_text(encoding="utf-8").replace(f"res://assets/forged/creatures/en_{kind}.glb", f"res://{FILM.format(k=kind)}.glb"))


if __name__ == "__main__":
    for k in sys.argv[1:]:
        m = material(k)
        late = settings(k, m)
        manifest(k, m)
        scene(k)
        if late:
            print("import the project, then run this again for", ", ".join(late))
