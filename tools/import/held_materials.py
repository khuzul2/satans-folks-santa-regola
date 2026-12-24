#!/usr/bin/env python3
"""held_materials.py (M2-U): dark, pitted, slightly wet metal and greasy wood for every held item (art-direction.md 8).

Usage: python tools/import/held_materials.py [--check]
Writes assets/forged/materials/held/mat_held_{steel,rust,wood}.tres (master_world, object-space triplanar because the things move) and
sets the external-material remap of the three glTF slots (held_iron, held_rust, held_timber) in every assets/forged/held/*.glb.import that
has them, so the weapon looks the same in the hand, on the ground, in a scene and on a display. The remapped materials carry another
name than the glTF slot, so the first-person rig's kit lookup (FpRig.MATERIALS, keyed on the slot name) leaves them alone and these are what
is seen. The hand lantern keeps its kit (it is not a weapon). Tints are solved from the painted albedo sets so that the final albedo is the
target colour in `TARGETS` (steel 0.18-0.22, rust and wood dark, saturation under 15 % since P3-X3: the picture is black and white). Idempotent; --check exits 1 on a change.
"""
from __future__ import annotations

import importlib.util
import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent.parent
HELD = ROOT / "assets" / "forged" / "held"
OUT = ROOT / "assets" / "forged" / "materials" / "held"
TEX = ROOT / "assets" / "forged" / "textures"
SHADER = "res://shaders/master_world.gdshader"
HATCH = "res://assets/forged/textures/tex_hatch/hatch.png"
SKIP = {"hand_lantern"}
KIT = "res://assets/forged/materials/held/%s.tres"
# P3-X: models whose slots do not take the shared material (tools/forge/build_held_materials.py writes these; it reads this table too)
PER_ITEM = {
    "club": {"held_timber": "mat_held_club"},                      # mat_held_wood is also on the knife, the arrow, the torch, the bell and the watchman's staff
    "handaxe": {"held_blade": "mat_held_axe"},                    # its wide head has its own dark steel (build_held_materials.py)
    "pitchfork": {"held_forged": "mat_held_fork", "held_ash": "mat_held_shaft"},
    "knife": {"held_pewter": "mat_held_forged", "held_blade": "mat_held_knife"},      # P3-X3: iron rivets, the kit's brass read as yellow dots
    "crossbow": {"held_leather": "mat_held_strap"},
    "buckler": {"held_timber": "mat_held_boards", "held_leather": "mat_held_leather", "held_iron": "mat_held_forged"},
}

# slot -> (material file, painted set, target albedo sRGB, shader parameters)
MATS = {
    "held_iron": ("mat_held_steel", "tex_iron", (0.22, 0.214, 0.198), {
        "saturation": 0.9, "metallic": 0.72, "specular": 0.8, "roughness": 1.25, "roughness_min": 0.45, "normal_scale": 0.9,
        "grime_amount": 0.6, "rough_floor": 0.0, "porosity": 0.5, "tile_metres": 0.3}),
    "held_rust": ("mat_held_rust", "tex_rust", (0.263, 0.248, 0.232), {
        "saturation": 0.9, "metallic": 0.1, "specular": 0.3, "roughness": 1.4, "roughness_min": 0.6, "normal_scale": 1.0,
        "grime_amount": 0.6, "rough_floor": 0.4, "porosity": 0.7, "tile_metres": 0.3}),
    "held_timber": ("mat_held_wood", "tex_timber", (0.164, 0.156, 0.146), {
        "saturation": 0.9, "metallic": 0.0, "specular": 0.45, "roughness": 0.8, "roughness_min": 0.3, "normal_scale": 0.8,
        "grime_amount": 0.8, "rough_floor": 0.35, "porosity": 0.6, "tile_metres": 0.45}),
}


def to_lin(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 0), 1 / 2.4) - 0.055)


def solve_tint(tex_set: str, target: tuple[float, float, float], sat: float) -> np.ndarray:
    """sRGB tint so that mix(luma, texture_mean * tint, sat) equals the target (texture mean over the painted albedo)."""
    im = np.asarray(Image.open(TEX / tex_set / "albedo.png").convert("RGB"), dtype=np.float64) / 255.0
    tex = to_lin(im).reshape(-1, 3).mean(axis=0)
    t = to_lin(np.array(target))
    lum = np.array([0.2126, 0.7152, 0.0722])
    lt = float((t * lum).sum())
    pre = lt + (t - lt) / sat                       # undo the saturation mix
    return np.clip(to_srgb(np.maximum(pre, 1e-4) / tex), 0.0, 1.0)


def tres(name: str, set_name: str, tint: np.ndarray, params: dict) -> str:
    files = ["albedo", "roughness", "normal", "ao"] + (["metallic"] if params["metallic"] > 0.5 else [])
    ext = [("Shader", SHADER), ("Texture2D", HATCH)] + [("Texture2D", "res://assets/forged/textures/%s/%s.png" % (set_name, f)) for f in files]
    lines = ['[gd_resource type="ShaderMaterial" load_steps=%d format=3]' % (len(ext) + 1), ""]
    for i, (typ, path) in enumerate(ext, 1):
        lines.append('[ext_resource type="%s" path="%s" id="%d"]' % (typ, path, i))
    lines += ["", "[resource]", 'resource_name = "%s"' % name, 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")']
    for i, f in enumerate(files, 3):
        lines.append('shader_parameter/%s_tex = ExtResource("%d")' % (f, i))
    lines.append("shader_parameter/tint = Color(%.4f, %.4f, %.4f, 1)" % tuple(tint))
    lines += ["shader_parameter/use_triplanar = true", "shader_parameter/triplanar_object_space = true",
              "shader_parameter/blend_sharpness = 4.0", "shader_parameter/puddle_amount = 0.0"]
    for k in sorted(params):
        v = params[k]
        lines.append("shader_parameter/%s = %s" % (k, num(v)))
    return "\n".join(lines) + "\n"


def repoint(text: str, mapping: dict[str, str]) -> str:
    """A slot that is already remapped takes the path of `mapping` (remap_text only adds slots)."""
    for slot, path in mapping.items():
        block = re.search(r'"%s": \{[^}]*\}' % slot, text)
        if block:
            text = text.replace(block.group(0), re.sub(r"res://[^\"]+", path, block.group(0)), 1)
    return text


def num(v: object) -> str:
    """A decimal point always, as skin_materials.num: Godot loses an int on a float uniform in duplicate()."""
    if isinstance(v, str):
        return v
    s = ("%.3f" % float(v)).rstrip("0")
    return s + "0" if s.endswith(".") else s


def load_remap():
    spec = importlib.util.spec_from_file_location("skin_materials", ROOT / "tools" / "import" / "skin_materials.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.remap_text


def main() -> int:
    check = "--check" in sys.argv
    remap_text = load_remap()
    out: dict[Path, str] = {}
    report: dict = {}
    for slot, (name, tset, target, params) in MATS.items():
        tint = solve_tint(tset, target, params["saturation"])
        out[OUT / (name + ".tres")] = tres(name, tset, tint, params)
        report[name] = {"slot": slot, "tint": [round(float(x), 4) for x in tint], "target_albedo_srgb": list(target)}
    for jpath in sorted(HELD.glob("*.json")):
        item = json.loads(jpath.read_text(encoding="utf-8"))
        if jpath.stem in SKIP:
            continue
        own = {**{s: m[0] for s, m in MATS.items()}, **PER_ITEM.get(jpath.stem, {})}
        mapping = {s: KIT % own[s] for s in item.get("materials", []) if s in own}
        if not mapping:
            continue
        imp = HELD / (jpath.stem + ".glb.import")
        out[imp] = remap_text(repoint(imp.read_text(encoding="utf-8"), mapping), mapping)
    out[OUT / "report.json"] = json.dumps(report, indent=2, sort_keys=True) + "\n"
    changed = 0
    for path, text in sorted(out.items()):
        if not path.exists() or path.read_text(encoding="utf-8") != text:
            changed += 1
            if not check:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(text, encoding="utf-8", newline="\n")
    print("held_materials: %d files, %d %s" % (len(out), changed, "would change" if check else "written"))
    return 1 if (check and changed) else 0


if __name__ == "__main__":
    sys.exit(main())
