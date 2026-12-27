#!/usr/bin/env python3
"""LORE-3: the import settings of the Nardis Waterfall (assets/forged/world/nardis/*.glb.import).

The rock wears mat_nardis_rock.tres (the shader of the backdrop ring round it), the water its stand-in material; no smaller
levels of detail, because Godot would thin the ribbons and the slab edges out at exactly the distance they are seen from.
Run it after tools/forge/forge_nardis.py made the .glb files anew and Godot has imported them once, then import again.
Usage: python tools/import/nardis_materials.py [--check]
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from skin_materials import remap_text  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent.parent
FOLDER = ROOT / "assets" / "forged" / "world" / "nardis"
MATS = "res://assets/forged/materials/%s.tres"
SLOTS = {"nardis_cliff": {"nardis_rock": MATS % "mat_nardis_rock"}, "nardis_water": {"nardis_water": MATS % "mat_nardis_water"}}
SETTINGS = {"meshes/ensure_tangents=true": "meshes/ensure_tangents=false", "meshes/generate_lods=true": "meshes/generate_lods=false",
            "meshes/create_shadow_meshes=true": "meshes/create_shadow_meshes=false"}


def main() -> int:
    check = "--check" in sys.argv
    changed = 0
    for name, slots in SLOTS.items():
        path = FOLDER / (name + ".glb.import")
        old = path.read_text(encoding="utf-8")
        new = remap_text(old, slots)
        for was, wanted in SETTINGS.items():
            new = new.replace(was, wanted)
        if new != old:
            changed += 1
            if not check:
                path.write_text(new, encoding="utf-8", newline="\n")
    print("nardis_materials: %d %s" % (changed, "would change" if check else "written"))
    return 1 if (check and changed) else 0


if __name__ == "__main__":
    sys.exit(main())
