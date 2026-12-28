#!/usr/bin/env python3
"""hoofed_scenes.py: materials, import settings and scenes of the animals that tools/forge/forge_hoofed.py makes (goat, sheep).

Usage: python tools/import/hoofed_scenes.py [--check]
Run after forge_hoofed.py and one Godot import (it writes the .import files this script then sets), and import once more.
Reads the "hoofed" block of content_src/materials/skin_materials.json and assets/forged/creatures/<id>.json. Writes
  assets/forged/materials/creatures/cr_<species>_{hide,coat}_<coat>.tres    master_skin with the forged sheets
  _subresources of <id>.glb.import      loop flags, the material slots, and the distances at which the three levels of detail show
  the parameters of <id>/*.png.import   mipmaps and texture compression
  scenes/props/creatures/<scene>.tscn   one scene for every coat, horned or polled
Idempotent and deterministic; --check exits 1 when a file would change.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from skin_materials import CREAT, MAT_DIR, ROOT, SRC, tres  # noqa: E402
from stored import stored, stored_res  # noqa: E402

SCENES = ROOT / "scenes" / "props" / "creatures"


def png_import(text: str, name: str) -> str:
    want = {"compress/mode": "2", "compress/high_quality": "true" if Path(name).stem.endswith("normal") else "false", "compress/normal_map": "1" if Path(name).stem.endswith("normal") else "2",
            "mipmaps/generate": "true", "detect_3d/compress_to": "0"}
    for k, v in want.items():
        text = re.sub(r"^%s=.*$" % re.escape(k), f"{k}={v}", text, flags=re.M)
    return text


def holds(have: object, want: object) -> bool:
    """Whether everything in `want` stands in `have` (Godot writes many defaults around our settings)."""
    if isinstance(want, dict):
        return isinstance(have, dict) and all(k in have and holds(have[k], v) for k, v in want.items())
    return have == want


def glb_import(text: str, rep: dict, cfg: dict, mats: dict[str, str]) -> str:
    cid, r = rep["id"], cfg["ranges_m"]
    nodes = {}
    for i in range(len(rep["levels"])):
        d: dict[str, float | int] = {}
        if i:
            d["mesh_instance/visibility_range_begin"] = float(r[i - 1])
            d["mesh_instance/visibility_range_begin_margin"] = float(cfg["margins_m"][i - 1])
        if i < len(r):
            d["mesh_instance/visibility_range_end"] = float(r[i])
            d["mesh_instance/visibility_range_end_margin"] = float(cfg["margins_m"][i])
        nodes[f"PATH:Armature/Skeleton3D/{cid}_lod{i}"] = d
    sub = {"animations": {n: {"settings/loop_mode": 1 if c["loop"] else 0} for n, c in sorted(rep["clips"].items())},
           "materials": {k: {"use_external/enabled": True, "use_external/path": p} for k, p in sorted(mats.items())}, "nodes": nodes}
    now = re.search(r"^_subresources=(\{.*?)^gltf/", text, flags=re.M | re.S)
    if now is None:
        raise RuntimeError(f"{cid}.glb.import holds no _subresources")
    if holds(json.loads(now.group(1)), sub) and "meshes/generate_lods=false" in text:
        return text
    text = re.sub(r"^_subresources=\{.*?^gltf/", lambda _m: "_subresources=" + json.dumps(sub, separators=(",", ":")) + "\ngltf/", text, count=1, flags=re.M | re.S)
    return re.sub(r"^meshes/generate_lods=.*$", "meshes/generate_lods=false", text, flags=re.M)


def scene(sid: str, cid: str, species: str, coat: str | None, mask: int, levels: int) -> str:
    """The animal as other scenes use it. Another coat is a pair of materials on every level, a polled animal hides the horn segment."""
    ext = [("PackedScene", f"res://assets/forged/creatures/{cid}.glb", "1_mesh")]
    if coat:
        ext += [("Material", f"res://assets/forged/materials/creatures/cr_{species}_{p}_{coat}.tres", f"{i}_{p}") for i, p in ((2, "hide"), (3, "coat"))]
    out = ["[gd_scene load_steps=%d format=3]" % (len(ext) + 1), ""]
    out += ['[ext_resource type="%s" path="%s" id="%s"]' % e for e in ext]
    out += ["", f'[node name="{sid}" type="Node3D"]', "", '[node name="Model" parent="." instance=ExtResource("1_mesh")]']
    if coat or mask:
        for i in range(levels):
            out += ["", f'[node name="{cid}_lod{i}" parent="Model/Armature/Skeleton3D" index="{i}"]']
            if mask:
                out.append(f"instance_shader_parameters/severed_mask = {mask}")
            if coat:
                out += ['surface_material_override/0 = ExtResource("2_hide")', 'surface_material_override/1 = ExtResource("3_coat")']
        out += ["", '[editable path="Model"]']
    return "\n".join(out) + "\n"


def main() -> int:
    check = "--check" in sys.argv
    cfg = json.loads(SRC.read_text(encoding="utf-8"))
    h = cfg["hoofed"]
    out: dict[Path, str] = {}
    for cid, spec in h["animals"].items():
        rep = json.loads((CREAT / f"{cid}.json").read_text(encoding="utf-8"))
        species = cid.removeprefix("en_")
        base = f"res://assets/forged/creatures/{cid}/{cid}"
        for coat in rep["coats"]:
            for part in ("hide", "coat"):
                name = f"cr_{species}_{part}_{coat}"
                tex = {slot: stored_res(ROOT, f"{base}_{part}_{end}.png") for slot, end in (("albedo_tex", coat), ("normal_tex", "normal"), ("ao_tex", "ao"))}
                if part == "hide":
                    tex["roughness_tex"] = stored_res(ROOT, f"{base}_hide_rough.png")
                params = dict(h[part])
                params.update(spec.get(part, {}))
                out[MAT_DIR / "creatures" / f"{name}.tres"] = tres(name, cfg["shader"], cfg["hatch"], tex, params, None)
        first = rep["coats"][0]
        mats = {f"cr_{species}_{p}": f"res://assets/forged/materials/creatures/cr_{species}_{p}_{first}.tres" for p in ("hide", "coat")}
        imp = CREAT / f"{cid}.glb.import"
        out[imp] = glb_import(imp.read_text(encoding="utf-8"), rep, h, mats)
        for p in sorted([*(CREAT / cid).glob("*.png"), *(CREAT / cid).glob("*.webp")]):
            q = stored(p.with_name(p.name + ".import"))      # a .png written again beside its .webp has one .import for both
            out[q] = png_import(q.read_text(encoding="utf-8"), p.name)
        for sid, (coat, horns) in spec["scenes"].items():
            out[SCENES / f"{sid}.tscn"] = scene(sid, cid, species, None if coat == first else coat, 0 if horns else 1 << rep["horn_segment"], len(rep["levels"]))
    changed = [p for p, t in sorted(out.items()) if not p.exists() or p.read_text(encoding="utf-8") != t]
    if not check:
        for p in changed:
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(out[p], encoding="utf-8", newline="\n")
    print("hoofed_scenes: %d files, %d %s" % (len(out), len(changed), "would change" if check else "written"))
    return 1 if (check and changed) else 0


if __name__ == "__main__":
    sys.exit(main())
