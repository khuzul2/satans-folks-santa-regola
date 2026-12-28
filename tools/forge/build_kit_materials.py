#!/usr/bin/env python3
"""build_kit_materials.py (M0-13): shared kit materials, deterministic.

1. Extracts the alpha-cutout foliage textures of the library kits (the only textures that cannot be replaced by a
   tiling painted set, because the leaf shapes live in them) ONCE each into assets/forged/textures/foliage/,
   desaturated to the AD 3 default (0.55) with alpha kept. No kit file keeps its own copy at run time: the import
   remap (tools/import/apply_remap.gd) swaps every kit material for the shared ones below.
2. Writes assets/forged/materials/mat_*.tres. Every material is ONE file. PM1-R1: the tiled and flat materials are ShaderMaterials on
   `shaders/master_world.gdshader` (uniforms named as in AD 3): painted albedo/normal/roughness/ao(/metallic) from
   assets/forged/textures/<set>/, triplanar in WORLD space for fixed things (the library packs have trim-sheet or
   flat-colour UVs). Anything that moves needs a duplicate with `triplanar_object_space = true`.
   The alpha-cutout foliage cards stay StandardMaterial3D (two-sided scissor; the master shader is cull_back opaque).
Usage: python tools/forge/build_kit_materials.py
"""
from __future__ import annotations

import colorsys
import hashlib
import io
import json
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent.parent
TEX = "res://assets/forged/textures"
OUT = ROOT / "assets" / "forged" / "materials"
FOLIAGE = ROOT / "assets" / "forged" / "textures" / "foliage"
LIB = ROOT / "assets" / "library"
SAT = 0.55  # AD 3 default saturation, baked into the extracted foliage

# MOOD-7: how the houses age (shaders/inc/house_age.gdshaderinc). The inn carries no marks: a box in its own frame, tied to its place,
# says what is outside. Every material that the inn shares with other places needs all three lines; build_inn_materials.py uses them too.
AGE_INN = {"age_box": "Vector4(-5.95, -7.95, 3.95, -0.05)", "age_box_openings": "Vector4i(959, 266, 132, 170)", "age_box_at": "Vector2(18, 92)"}


def age(amount: float, damp: float, soot: float | None = None, lift: float = 0.0, moss: float = 0.0, inn: bool = True) -> dict:
    out = dict(AGE_INN) if inn else {}
    out.update({"age_amount": str(amount), "age_damp_metres": str(damp)})
    if soot is not None:
        out["age_soot"] = str(soot)
    if lift:
        out["age_day_lift"] = str(lift)
    if moss:
        out["age_moss"] = str(moss)
    return out


# name: dict(tex=<painted set>|None, tint=(r,g,b), tile=metres per texture tile, metallic, rough (when no texture), extra)
TILED = {
    "mat_timber":       dict(tex="tex_timber",       tint=(0.62, 0.55, 0.48), tile=1.5,
                             extra={"grime_amount": "0.8", "rough_floor": "0.65", "puddle_amount": "0.0", **age(0.8, 0.8, 0.75, lift=0.95)}),
    "mat_planks":       dict(tex="tex_planks",       tint=(0.80, 0.74, 0.68), tile=1.5,
                             extra={"grime_amount": "0.85", "rough_floor": "0.7", "puddle_amount": "0.0", "porosity": "0.0", **age(0.85, 0.6, 0.6, lift=0.95)}),
    "mat_plaster":      dict(tex="tex_snow",         tint=(0.90, 0.86, 0.78), tile=2.0,
                             extra={"grime_amount": "0.55", "rough_floor": "0.7", "puddle_amount": "0.0", **age(1.0, 1.1, 0.8, inn=False)}),
    # plaster and wood of the better houses, swapped in by tools/world/bake_buildings.gd (MOOD-7)
    "mat_plaster_worn": dict(tex="tex_snow",         tint=(0.90, 0.86, 0.78), tile=2.0,
                             extra={"grime_amount": "0.55", "rough_floor": "0.7", "puddle_amount": "0.0", **age(1.0, 1.1, 0.8, inn=False), "age_worn": "1.0"}),
    "mat_timber_worn":  dict(tex="tex_timber",       tint=(0.62, 0.55, 0.48), tile=1.5,
                             extra={"grime_amount": "0.8", "rough_floor": "0.65", "puddle_amount": "0.0", **age(0.8, 0.8, 0.75, lift=0.95, inn=False), "age_worn": "1.0"}),
    "mat_planks_worn":  dict(tex="tex_planks",       tint=(0.80, 0.74, 0.68), tile=1.5,
                             extra={"grime_amount": "0.85", "rough_floor": "0.7", "puddle_amount": "0.0", "porosity": "0.0", **age(0.85, 0.6, 0.6, lift=0.95, inn=False), "age_worn": "1.0"}),
    "mat_slate_roof":   dict(tex="tex_ruin_stone",   tint=(0.50, 0.52, 0.57), tile=1.6, normal_scale=0.35, specular=0.12, roughness_min=0.78, sat=1.0,
                             extra=age(0.7, 0.0, moss=0.8)),
    "mat_ruin_stone":   dict(tex="tex_ruin_stone",   tint=(0.80, 0.80, 0.74), tile=2.5,
                             extra={"puddle_amount": "0.0", **age(0.75, 0.9, 0.8, lift=0.95)}),
    "mat_church_stone": dict(tex="tex_church_stone", tint=(0.88, 0.87, 0.82), tile=2.5,
                             extra={"puddle_amount": "0.0", **age(0.7, 0.9, 0.8, lift=0.95)}),
    "mat_brick":        dict(tex="tex_church_stone", tint=(0.74, 0.60, 0.55), tile=2.0,
                             extra={"puddle_amount": "0.0", **age(0.7, 0.9, 0.8, lift=0.95)}),
    # tex_iron itself is bluish (mean 123, 134, 144): the low saturation cancels it, the tint leaves a dark, slightly warm iron
    "mat_iron":         dict(tex="tex_iron",         tint=(0.60, 0.56, 0.52), tile=1.0, metallic=0.55, sat=0.25, roughness_min=0.35,
                             extra={"grime_amount": "0.35", "rough_floor": "0.0", "puddle_amount": "0.0", "age_amount": "1.0"}),
    "mat_rust":         dict(tex="tex_rust",         tint=(1.0, 0.82, 0.62), tile=1.0, metallic=0.2, sat=1.5, roughness_min=0.55),
    "mat_cloth":        dict(tex="tex_cloth",        tint=(1.30, 1.05, 0.85), tile=0.8),
    "mat_rock":         dict(tex="tex_rock_moss",    tint=(0.52, 0.52, 0.50), tile=3.0, sat=0.40),
    "mat_bark":         dict(tex="tex_timber",       tint=(0.40, 0.33, 0.27), tile=0.6),
    "mat_ground_cobble": dict(tex="tex_cobble",      tint=(0.43, 0.43, 0.42), tile=3.0, roughness_min=0.7),
    "mat_ground_mud":   dict(tex="tex_mud",          tint=(0.75, 0.70, 0.66), tile=4.0),
    "mat_bark_dead":    dict(tex="tex_timber",       tint=(0.52, 0.47, 0.42), tile=0.6),
}
# alpha-cutout foliage: source material name -> (shared material, tint)
FOLIAGE_MATS = {
    "mat_pine":         dict(src="Leaves_Pine",        tint=(0.27, 0.38, 0.28), glow=True),
    "mat_leaves":       dict(src="Leaves",             tint=(0.42, 0.50, 0.36)),
    "mat_leaves_tree":  dict(src="Leaves_NormalTree",  tint=(0.38, 0.46, 0.32)),
    "mat_leaves_twist": dict(src="Leaves_TwistedTree", tint=(0.34, 0.42, 0.30)),
    "mat_flowers":      dict(src="Flowers",            tint=(0.85, 0.80, 0.78)),
    "mat_vine":         dict(src="MI_Vine",            tint=(0.40, 0.48, 0.34)),
    "mat_ivy_ruins":    dict(src="Texture_Leaves",     tint=(0.40, 0.48, 0.34)),
    "mat_leaf_ruins":   dict(src="Leaf_Texture",       tint=(0.40, 0.48, 0.34)),
}
FLAT = {  # no texture: flat colour (small things where a tiling set would only add noise)
    "mat_grass":    dict(color=(0.24, 0.29, 0.17), rough=0.95),
    "mat_moss":     dict(color=(0.19, 0.25, 0.14), rough=1.0),
    "mat_mushroom": dict(color=(0.42, 0.34, 0.28), rough=0.9),
    "mat_hay":      dict(color=(0.38, 0.29, 0.15), rough=1.0),
    "mat_paper":    dict(color=(0.50, 0.46, 0.37), rough=0.95),
    "mat_bone":     dict(color=(0.55, 0.50, 0.40), rough=0.8),
    "mat_clay":     dict(color=(0.36, 0.26, 0.17), rough=0.9),
    "mat_black":    dict(color=(0.04, 0.04, 0.045), rough=0.8),
    "mat_brass":    dict(color=(0.42, 0.34, 0.18), rough=0.5, metallic=0.6),
    "mat_glass":    dict(color=(0.04, 0.06, 0.08), rough=0.08),
    "mat_ember":    dict(color=(0.30, 0.09, 0.02), rough=0.6, emission=(0.6, 0.18, 0.03), emission_energy=1.0),
    "mat_wax":      dict(color=(0.5, 0.45, 0.3), rough=0.7),
}


def col(c) -> str:
    return "Color(%.4f, %.4f, %.4f, 1)" % tuple(c)


SHADER = "res://shaders/master_world.gdshader"
HATCH = "res://assets/forged/textures/tex_hatch/hatch.webp"


def shader_tres(name: str, ext: list, params: list) -> str:
    lines = ['[gd_resource type="ShaderMaterial" load_steps=%d format=3]' % (len(ext) + 1), ""]
    lines += ext
    lines += ["", "[resource]", 'resource_name = "%s"' % name, 'shader = ExtResource("1_shader")'] + params
    return "\n".join(lines) + "\n"


def base_ext() -> list:
    return ['[ext_resource type="Shader" path="%s" id="1_shader"]' % SHADER,
            '[ext_resource type="Texture2D" path="%s" id="2_hatch"]' % HATCH]


def vec3(v) -> str:
    return "Vector3(%.4f, %.4f, %.4f)" % tuple(v)


def tiled_tres(name: str, d: dict) -> str:
    s = d["tex"]
    ext = base_ext()
    params = ['shader_parameter/tex_hatch = ExtResource("2_hatch")']
    maps = [("albedo", "albedo_tex")]
    if d.get("metallic") is not None:
        maps.append(("metallic", "metallic_tex"))
    maps += [("roughness", "roughness_tex"), ("normal", "normal_tex"), ("ao", "ao_tex")]
    for i, (f, uniform) in enumerate(maps):
        rid = "%d_%s" % (i + 3, f)
        ext.append('[ext_resource type="Texture2D" path="%s/%s/%s.png" id="%s"]' % (TEX, s, f, rid))
        params.append('shader_parameter/%s = ExtResource("%s")' % (uniform, rid))
    params.append("shader_parameter/tint = " + col(d["tint"]))
    params.append("shader_parameter/saturation = %.2f" % d.get("sat", 1.05))
    if d.get("metallic") is not None:
        params.append("shader_parameter/metallic = %.2f" % d["metallic"])
    params.append("shader_parameter/specular = %.2f" % d.get("specular", 0.35))
    if "roughness_min" in d:
        params.append("shader_parameter/roughness_min = %.2f" % d["roughness_min"])
    params.append("shader_parameter/normal_scale = %.2f" % d.get("normal_scale", 0.8))
    params.append("shader_parameter/use_triplanar = true")
    params.append("shader_parameter/triplanar_object_space = false")
    params.append("shader_parameter/tile_metres = %.2f" % d["tile"])
    params.append("shader_parameter/blend_sharpness = 4.0")
    params += ["shader_parameter/%s = %s" % kv for kv in d.get("extra", {}).items()]
    return shader_tres(name, ext, params)


def header(ext: list) -> str:
    return "[gd_resource type=\"StandardMaterial3D\" load_steps=%d format=3]\n\n%s\n\n[resource]" % (len(ext) + 1, "\n".join(ext))


def foliage_tres(name: str, d: dict) -> str:
    ext = ['[ext_resource type="Texture2D" path="%s/foliage/%s.png" id="1_a"]' % (TEX, d["src"])]
    body = [
        'resource_name = "%s"' % name,
        "transparency = 2", "alpha_scissor_threshold = 0.5", "cull_mode = 2",
        "albedo_color = " + col(d["tint"]), 'albedo_texture = ExtResource("1_a")',
        "roughness = 0.9", "texture_filter = 5",
    ]
    if d.get("glow"):   # VIS-31: black as authored; LeafGreen lights it by day
        body += ["emission_enabled = true", "emission = Color(0, 0, 0, 1)", "emission_operator = 1",
                 'emission_texture = ExtResource("1_a")']
    return header(ext) + "\n" + "\n".join(body) + "\n"


def flat_tres(name: str, d: dict) -> str:
    params = ['shader_parameter/tex_hatch = ExtResource("2_hatch")',
              "shader_parameter/tint = " + col(d["color"]),
              "shader_parameter/saturation = 1.0",
              "shader_parameter/roughness = %.2f" % d["rough"],
              "shader_parameter/specular = %.2f" % (0.5 if d.get("metallic") is None else 0.5),
              "shader_parameter/macro_variation = 0.1"]
    if "metallic" in d:
        params.append("shader_parameter/metallic = %.2f" % d["metallic"])
    if "emission" in d:
        params.append("shader_parameter/emission_color = " + col(d["emission"]))
        params.append("shader_parameter/emission_energy = %.2f" % d["emission_energy"])
    return shader_tres(name, base_ext(), params)


def glb_parts(p: Path):
    data = p.read_bytes()
    off, j, b = 12, None, None
    while off < len(data):
        n, t = struct.unpack_from("<II", data, off)
        if t == 0x4E4F534A:
            j = json.loads(data[off + 8: off + 8 + n])
        elif t == 0x004E4942:
            b = data[off + 8: off + 8 + n]
        off += 8 + n
    return j, b


def extract_foliage() -> dict:
    need = {d["src"] for d in FOLIAGE_MATS.values()}
    done: dict = {}
    FOLIAGE.mkdir(parents=True, exist_ok=True)
    for pack in sorted(p for p in LIB.iterdir() if p.name.startswith("quaternius-") and "character" not in p.name and "animation" not in p.name):
        for g in sorted(pack.rglob("*.glb")):
            j, b = glb_parts(g)
            for m in j.get("materials", []):
                n = m.get("name")
                tex = m.get("pbrMetallicRoughness", {}).get("baseColorTexture")
                if n not in need or n in done or not tex:
                    continue
                img = j["images"][j["textures"][tex["index"]]["source"]]
                bv = j["bufferViews"][img["bufferView"]]
                raw = b[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]]
                im = Image.open(io.BytesIO(raw)).convert("RGBA")
                if max(im.size) > 1024:
                    im.thumbnail((1024, 1024), Image.LANCZOS)
                px = im.load()
                for y in range(im.height):
                    for x in range(im.width):
                        r, g_, bl, a = px[x, y]
                        h, s, v = colorsys.rgb_to_hsv(r / 255, g_ / 255, bl / 255)
                        r2, g2, b2 = colorsys.hsv_to_rgb(h, s * SAT, v)
                        px[x, y] = (round(r2 * 255), round(g2 * 255), round(b2 * 255), a)
                im.save(FOLIAGE / (n + ".png"), optimize=False)
                done[n] = {"from": str(g.relative_to(ROOT)).replace("\\", "/"), "size": list(im.size),
                           "source_sha256": hashlib.sha256(raw).hexdigest()}
    missing = need - set(done)
    if missing:
        raise SystemExit("foliage textures not found: %s" % sorted(missing))
    return done


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    fol = extract_foliage()
    names = []
    for n, d in TILED.items():
        (OUT / (n + ".tres")).write_text(tiled_tres(n, d), newline="\n")
        names.append(n)
    for n, d in FOLIAGE_MATS.items():
        (OUT / (n + ".tres")).write_text(foliage_tres(n, d), newline="\n")
        names.append(n)
    for n, d in FLAT.items():
        (OUT / (n + ".tres")).write_text(flat_tres(n, d), newline="\n")
        names.append(n)
    (OUT / "report.json").write_text(json.dumps({"materials": sorted(names), "foliage_textures": fol, "saturation_baked": SAT}, indent=1, sort_keys=True) + "\n")
    print("wrote %d materials, %d foliage textures" % (len(names), len(fol)))


if __name__ == "__main__":
    main()
