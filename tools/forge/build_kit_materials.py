#!/usr/bin/env python3
"""build_kit_materials.py (M0-13): shared kit materials, deterministic.

1. Extracts the alpha-cutout foliage textures of the library kits (the only textures that cannot be replaced by a
   tiling painted set, because the leaf shapes live in them) ONCE each into assets/forged/textures/foliage/,
   desaturated to the AD 3 default (0.55) with alpha kept. No kit file keeps its own copy at run time: the import
   remap (tools/import/apply_remap.gd) swaps every kit material for the shared ones below.
2. Writes assets/forged/materials/mat_*.tres. Every material is ONE file. M1-01 replaces a material by rewriting that one
   file as a ShaderMaterial (same path, `shaders/master_world.gdshader`, uniforms named as in AD 3); nothing else changes.
   StandardMaterial3D stand-ins: painted albedo/normal/roughness/ao(/metallic) from assets/forged/textures/<set>/,
   triplanar in WORLD space for fixed things (the library packs have trim-sheet or flat-colour UVs).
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

# name: dict(tex=<painted set>|None, tint=(r,g,b), tile=metres per texture tile, metallic, rough (when no texture), extra)
TILED = {
    "mat_timber":       dict(tex="tex_timber",       tint=(0.62, 0.55, 0.48), tile=1.5),
    "mat_planks":       dict(tex="tex_planks",       tint=(0.80, 0.74, 0.68), tile=1.5),
    "mat_plaster":      dict(tex="tex_snow",         tint=(0.66, 0.62, 0.55), tile=2.0),
    "mat_slate_roof":   dict(tex="tex_ruin_stone",   tint=(0.34, 0.40, 0.47), tile=1.6, normal_scale=0.45),
    "mat_ruin_stone":   dict(tex="tex_ruin_stone",   tint=(0.80, 0.80, 0.74), tile=2.5),
    "mat_church_stone": dict(tex="tex_church_stone", tint=(0.88, 0.87, 0.82), tile=2.5),
    "mat_brick":        dict(tex="tex_church_stone", tint=(0.74, 0.60, 0.55), tile=2.0),
    "mat_iron":         dict(tex="tex_iron",         tint=(0.30, 0.32, 0.36), tile=1.0, metallic=0.55),
    "mat_rust":         dict(tex="tex_rust",         tint=(0.72, 0.56, 0.44), tile=1.0, metallic=0.2),
    "mat_cloth":        dict(tex="tex_cloth",        tint=(1.30, 1.05, 0.85), tile=0.8),
    "mat_rock":         dict(tex="tex_rock_moss",    tint=(0.80, 0.85, 0.80), tile=3.0),
    "mat_bark":         dict(tex="tex_timber",       tint=(0.40, 0.33, 0.27), tile=0.6),
    "mat_ground_cobble": dict(tex="tex_cobble",      tint=(0.62, 0.62, 0.60), tile=3.0),
    "mat_ground_mud":   dict(tex="tex_mud",          tint=(0.75, 0.70, 0.66), tile=4.0),
    "mat_bark_dead":    dict(tex="tex_timber",       tint=(0.52, 0.47, 0.42), tile=0.6),
}
# alpha-cutout foliage: source material name -> (shared material, tint)
FOLIAGE_MATS = {
    "mat_pine":         dict(src="Leaves_Pine",        tint=(0.27, 0.38, 0.28)),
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
    "mat_hay":      dict(color=(0.48, 0.42, 0.24), rough=1.0),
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


def tiled_tres(name: str, d: dict) -> str:
    s = d["tex"]
    ext = []
    body = []

    def add(slot: str, tex: str) -> str:
        i = len(ext) + 1
        ext.append('[ext_resource type="Texture2D" path="%s/%s/%s.png" id="%d_%s"]' % (TEX, s, tex, i, tex))
        return 'ExtResource("%d_%s")' % (i, tex)

    body.append('resource_name = "%s"' % name)
    body.append("albedo_color = " + col(d["tint"]))
    body.append("albedo_texture = " + add("albedo", "albedo"))
    metal = d.get("metallic")
    if metal is not None:
        body.append("metallic = %.2f" % metal)
        body.append("metallic_texture = " + add("metallic", "metallic"))
        body.append("metallic_texture_channel = 0")
    body.append("roughness_texture = " + add("roughness", "roughness"))
    body.append("roughness_texture_channel = 0")
    body.append("normal_enabled = true")
    if "normal_scale" in d:
        body.append("normal_scale = %.2f" % d["normal_scale"])
    body.append("normal_texture = " + add("normal", "normal"))
    body.append("ao_enabled = true")
    body.append("ao_texture = " + add("ao", "ao"))
    body.append("ao_texture_channel = 0")
    k = 1.0 / d["tile"]
    body.append("uv1_scale = Vector3(%.4f, %.4f, %.4f)" % (k, k, k))
    body.append("uv1_triplanar = true")
    body.append("uv1_triplanar_sharpness = 4.0")
    body.append("uv1_world_triplanar = true")
    body.append("texture_filter = 5")
    return header(ext) + "\n" + "\n".join(body) + "\n"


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
    return header(ext) + "\n" + "\n".join(body) + "\n"


def flat_tres(name: str, d: dict) -> str:
    body = ['resource_name = "%s"' % name, "albedo_color = " + col(d["color"]), "roughness = %.2f" % d["rough"]]
    if "metallic" in d:
        body.append("metallic = %.2f" % d["metallic"])
    if "emission" in d:
        body += ["emission_enabled = true", "emission = " + col(d["emission"]), "emission_energy_multiplier = %.2f" % d["emission_energy"]]
    return header([]) + "\n" + "\n".join(body) + "\n"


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
