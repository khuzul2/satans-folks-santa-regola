#!/usr/bin/env python3
"""skin_materials.py (M2-E): master_skin materials for the forged bodies and creatures, and the import remap that assigns them.

Usage: python tools/import/skin_materials.py [--check]
Reads content_src/materials/skin_materials.json and the creature recipes in content_src/models/creatures. Writes
  assets/forged/materials/characters/mat_<id>_skin.tres     (albedo_tex + roughness_tex baked by tools/forge/bake_body_albedo.py)
  assets/forged/materials/creatures/<cr_name>.tres          (tint = the recipe colour, fur / feather / horn / eye parameters)
and sets _subresources in assets/forged/{characters/<id>/<id>,creatures/<id>}.glb.import so the .glb keeps its slot name
(mat_<id>_plain, cr_*) and Godot swaps in the external material; the baked maps beside a body get mipmaps and BC7. Idempotent and deterministic; --check exits 1 when a file would change.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools/forge"))
from stored import stored, stored_res  # noqa: E402
SRC = ROOT / "content_src" / "materials" / "skin_materials.json"
MAT_DIR = ROOT / "assets" / "forged" / "materials"
CHARS = ROOT / "assets" / "forged" / "characters"
CREAT = ROOT / "assets" / "forged" / "creatures"


def color(hexs: str) -> str:
    h = hexs.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return "Color(%.4f, %.4f, %.4f, 1)" % (r, g, b)


def num(v: object) -> str:
    """Always with a decimal point: Godot reads "1" as an int, and duplicate() drops an int on a float uniform, from the
    original too (a tinted body took day_cloth and day_warmth from every villager)."""
    if isinstance(v, bool):
        return "true" if v else "false"
    s = ("%.3f" % float(v)).rstrip("0")
    return s + "0" if s.endswith(".") else s


def tres(name: str, shader: str, hatch: str, textures: dict[str, str], params: dict, tint: str | None) -> str:
    ext = [("Shader", shader), ("Texture2D", hatch)] + [("Texture2D", p) for p in textures.values()]
    lines = ["[gd_resource type=\"ShaderMaterial\" load_steps=%d format=3]" % (len(ext) + 1), ""]
    for i, (typ, path) in enumerate(ext, 1):
        lines.append('[ext_resource type="%s" path="%s" id="%d"]' % (typ, path, i))
    lines += ["", "[resource]", 'resource_name = "%s"' % name, 'shader = ExtResource("1")', 'shader_parameter/tex_hatch = ExtResource("2")']
    for i, key in enumerate(textures, 3):
        lines.append('shader_parameter/%s = ExtResource("%d")' % (key, i))
    if tint:
        lines.append("shader_parameter/tint = " + tint)
    for k in sorted(params):
        v = params[k]
        lines.append("shader_parameter/%s = %s" % (k, color(v) if isinstance(v, str) else num(v)))
    return "\n".join(lines) + "\n"


def eye_tres(name: str, colour: str, energy: float) -> str:
    c = color(colour)
    return ("[gd_resource type=\"StandardMaterial3D\" format=3]\n\n[resource]\nresource_name = \"%s\"\nshading_mode = 0\nalbedo_color = %s\n"
            "emission_enabled = true\nemission = %s\nemission_energy_multiplier = %s\n" % (name, c, c, num(energy)))


def remap_text(old: str, mapping: dict[str, str]) -> str:
    """Adds the external-material remap to _subresources without touching what is already there (creature imports hold animation settings)."""
    if all(('"%s"' % p) in old for p in mapping.values()):
        return old
    body = ",\n".join('"%s": {\n"use_external/enabled": true,\n"use_external/path": "%s"\n}' % (k, mapping[k]) for k in sorted(mapping))
    block = '"materials": {\n%s\n}' % body
    if "_subresources={}" in old:
        return old.replace("_subresources={}", "_subresources={\n%s\n}" % block, 1)
    if '\n"materials": {' in old:                       # P3-E: a slot is added to an existing remap (a flame on a body that had only its skin)
        missing = [k for k in sorted(mapping) if ('"%s"' % k) not in old]
        if not missing:
            raise RuntimeError("a materials remap exists but differs: edit the import file by hand")
        extra = ",\n".join('"%s": {\n"use_external/enabled": true,\n"use_external/path": "%s"\n}' % (k, mapping[k]) for k in missing)
        return old.replace('"materials": {\n', '"materials": {\n%s,\n' % extra, 1)
    if "_subresources={\n" not in old:
        raise RuntimeError("no _subresources in import file")
    return old.replace("_subresources={\n", "_subresources={\n%s,\n" % block, 1)


def texture_text(old: str, kind: str) -> str:
    """The import settings of a baked body map: mipmaps (the shader asks for them; without, cloth and mail shimmer from 5 m on) and BC7, as the
    class mask has had, so painted faces stay free of blocks."""
    for key, value in {"compress/mode": "2", "compress/high_quality": "true", "mipmaps/generate": "true", "detect_3d/compress_to": "0"}.items():
        old, n = re.subn(r"^%s=.*$" % re.escape(key), "%s=%s" % (key, value), old, flags=re.M)
        if n != 1:
            raise RuntimeError("no %s in the import file of a %s map" % (key, kind))
    return old


def main() -> int:
    check = "--check" in sys.argv
    cfg = json.loads(SRC.read_text(encoding="utf-8"))
    out: dict[Path, str] = {}
    shader, hatch = cfg["shader"], cfg["hatch"]
    # bodies
    b = cfg["bodies"]
    for cid in b["ids"]:
        params = dict(b["params"])
        for group in b.get("day_groups", []):           # VIS-29: what the day shows of a person (master_skin, people_day)
            if cid in group["ids"]:
                params.update(group["params"])
        params.update(b.get("per_id", {}).get(cid, {}))
        rel = "res://assets/forged/materials/characters/mat_%s_skin.tres" % cid
        tex = {"albedo_tex": stored_res(ROOT, "res://assets/forged/characters/%s/%s_albedo.png" % (cid, cid)),
               "roughness_tex": stored_res(ROOT, "res://assets/forged/characters/%s/%s_rough.png" % (cid, cid)),
               "normal_tex": stored_res(ROOT, "res://assets/forged/characters/%s/%s_normal.png" % (cid, cid)),
               "mask_tex": stored_res(ROOT, "res://assets/forged/characters/%s/%s_mask.png" % (cid, cid))}
        out[MAT_DIR / "characters" / ("mat_%s_skin.tres" % cid)] = tres("mat_%s_skin" % cid, shader, hatch, tex, params, None)
        for kind in ("albedo", "rough", "normal"):
            timp = stored(CHARS / cid / ("%s_%s.png.import" % (cid, kind)))
            out[timp] = texture_text(timp.read_text(encoding="utf-8"), kind)
        imp = CHARS / cid / (cid + ".glb.import")
        mapping = {b["glb_material_template"].format(id=cid): rel}
        eye = b.get("eyes", {}).get(cid)
        if eye:                                         # P2-E: glowing eyes are a second material slot, unshaded and emissive
            erel = "res://assets/forged/materials/characters/mat_%s_eyes.tres" % cid
            mapping["mat_%s_eyes" % cid] = erel
            out[MAT_DIR / "characters" / ("mat_%s_eyes.tres" % cid)] = eye_tres("mat_%s_eyes" % cid, eye["colour"], float(eye["energy"]))
        out[imp] = remap_text(imp.read_text(encoding="utf-8"), mapping)
    # creatures
    c = cfg["creatures"]
    for rid in c["recipes"]:
        r = json.loads((ROOT / "content_src" / "models" / "creatures" / (rid + ".json")).read_text(encoding="utf-8"))
        mats: dict[str, tuple[str, float]] = {}
        if "palette" in r:
            kind = r["kind"]
            for key, col in r["palette"].items():
                nm = "cr_%s_%s" % (kind, key)
                mats[nm] = (col, c["bird_rough"][nm])
        else:
            for spec in r["materials"].values():
                mats[spec["name"]] = (spec["colour"], spec.get("rough", 0.9))
        mapping: dict[str, str] = {}
        for nm, (col, rough) in sorted(mats.items()):
            tail = nm.split("_")[-1]
            if nm.endswith("_eye_white"):
                tail = "eye_white"
            cls = c["class_of"].get(tail)
            if cls is None:
                raise RuntimeError("no class for " + nm)
            params = dict(c["classes"][cls])
            params["roughness"] = float(rough)
            if tail in c.get("no_blood_tails", []):
                params["blood_mask_scale"] = 0.0   # beaks and eyes never take blood (a glint on them looks wrong)
            path = MAT_DIR / "creatures" / (nm + ".tres")
            text = tres(nm, shader, hatch, {}, params, color(col))
            if path in out and out[path] != text:
                raise RuntimeError("material %s differs between recipes" % nm)
            out[path] = text
            mapping[nm] = "res://assets/forged/materials/creatures/%s.tres" % nm
        imp = CREAT / (rid + ".glb.import")
        out[imp] = remap_text(imp.read_text(encoding="utf-8"), mapping)
    changed = 0
    for path, text in sorted(out.items()):
        if not path.exists() or path.read_text(encoding="utf-8") != text:
            changed += 1
            if not check:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(text, encoding="utf-8", newline="\n")
    print("skin_materials: %d files, %d %s" % (len(out), changed, "would change" if check else "written"))
    return 1 if (check and changed) else 0


if __name__ == "__main__":
    sys.exit(main())
