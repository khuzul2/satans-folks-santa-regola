"""PM1-R2-I: inn-only materials, derived from the shared kit materials (same textures, no new image files).
Aged grey soot-darkened wood, dry-straw ochre and trodden straw, stained wool, sack cloth.
Usage: python tools/forge/build_inn_materials.py   (deterministic; rewrites assets/forged/materials/mat_inn_*.tres)"""
import re
from pathlib import Path

from build_kit_materials import age

ROOT = Path(__file__).resolve().parents[2]
MAT = ROOT / "assets" / "forged" / "materials"

# name -> (base material, {parameter: value text})
SPECS = {
    "mat_inn_wood_aged": ("mat_timber", {
        "tint": "Color(0.2900, 0.2900, 0.3000, 1)", "saturation": "0.06", "normal_scale": "1.25",
        "grime_amount": "1.0", "rough_floor": "0.85", "soot_amount": "0.7", "macro_variation": "0.45",
        **age(0.7, 0.6, 0.6)}),
    "mat_inn_planks_aged": ("mat_planks", {
        "tint": "Color(0.3000, 0.3000, 0.3100, 1)", "saturation": "0.06", "normal_scale": "1.25",
        "grime_amount": "1.0", "rough_floor": "0.85", "soot_amount": "0.55", "macro_variation": "0.45"}),
    # PM1-R4-F: yellowed, smoke-stained, damp-footed plaster (tools/forge/forge_inn_plaster.py, 6 m tile, aligned to the baked inn)
    "mat_inn_plaster": ("mat_plaster", {
        "tint": "Color(1.0000, 0.9700, 0.9200, 1)", "saturation": "0.92", "normal_scale": "1.1", "tile_metres": "6.0",
        "grime_amount": "0.45", "rough_floor": "0.85", "macro_variation": "0.25", "hatch_strength": "0.2",
        **age(1.0, 1.1, 0.8), "age_worn": "0.85"}),
    # the chimney breast and hearth stone: black with smoke
    "mat_inn_hearth_stone": ("mat_ruin_stone", {
        "tint": "Color(0.2600, 0.2500, 0.2400, 1)", "saturation": "0.4", "grime_amount": "1.0", "soot_amount": "1.0",
        "rough_floor": "0.9", "macro_variation": "0.35"}),
    "mat_inn_iron": ("mat_iron", {
        "tint": "Color(0.3600, 0.3200, 0.2800, 1)", "saturation": "0.35", "metallic": "0.3", "roughness_min": "0.65",
        "grime_amount": "1.0", "rough_floor": "0.75", "soot_amount": "0.4"}),
    "mat_inn_wool": ("mat_cloth", {
        "tint": "Color(0.4400, 0.4100, 0.3700, 1)", "saturation": "0.35", "tile_metres": "0.45",
        "grime_amount": "1.0", "rough_floor": "0.95", "soot_amount": "0.25", "macro_variation": "0.35", "normal_scale": "1.2"}),
    "mat_inn_sack": ("mat_cloth", {
        "tint": "Color(0.5000, 0.4500, 0.3600, 1)", "saturation": "0.4", "tile_metres": "0.35",
        "grime_amount": "0.9", "rough_floor": "0.95", "macro_variation": "0.3", "normal_scale": "1.3"}),
}
HAY = {
    "mat_inn_straw": "Color(0.5600, 0.4400, 0.2200, 1)",          # dry straw ochre
    "mat_inn_straw_trodden": "Color(0.3000, 0.2300, 0.1300, 1)",  # trodden and damp
    "mat_inn_straw_tick": "Color(0.3600, 0.2800, 0.1600, 1)",     # the mattress tick: older, duller
}


# PM1-R3-F: the aged wood sets (tools/forge/forge_inn_aging.py) replace the shared kit textures in these two materials
AGED_TEX = {"mat_inn_wood_aged": ("tex_timber", "tex_inn_timber"), "mat_inn_planks_aged": ("tex_planks", "tex_inn_planks"),
            "mat_inn_plaster": ("tex_snow", "tex_inn_plaster")}


def set_param(text: str, key: str, value: str) -> str:
    pat = re.compile(r"^(shader_parameter/%s = ).*$" % re.escape(key), re.M)
    if pat.search(text):
        return pat.sub(lambda m: m.group(1) + value, text)
    return text.rstrip("\n") + "\nshader_parameter/%s = %s\n" % (key, value)


def main() -> None:
    report = {}
    for name, (base, params) in SPECS.items():
        text = (MAT / (base + ".tres")).read_text(encoding="utf-8")
        text = text.replace('resource_name = "%s"' % base, 'resource_name = "%s"' % name)
        # only what says so here ages: the inn's furniture and hearth do not take it over from the kit material
        text = re.sub(r"^shader_parameter/age_.*\n?", "", text, flags=re.M)
        for k, v in params.items():
            text = set_param(text, k, v)
        text = set_param(text, "porosity", "0.0")          # indoors nothing soaks up the rain
        if name in AGED_TEX:
            text = text.replace("textures/%s/" % AGED_TEX[name][0], "textures/%s/" % AGED_TEX[name][1])
        (MAT / (name + ".tres")).write_text(text, encoding="utf-8", newline="\n")
        report[name] = base
    for name, tint in HAY.items():
        text = (MAT / "mat_hay.tres").read_text(encoding="utf-8")
        text = text.replace('resource_name = "mat_hay"', 'resource_name = "%s"' % name)
        text = set_param(text, "tint", tint)
        text = set_param(text, "macro_variation", "0.25")
        text = set_param(text, "porosity", "0.0")
        text = set_param(text, "grime_amount", "0.35")
        text = set_param(text, "rough_floor", "0.9")
        (MAT / (name + ".tres")).write_text(text, encoding="utf-8", newline="\n")
        report[name] = "mat_hay"
    print("[inn materials] wrote", len(report))


if __name__ == "__main__":
    main()
