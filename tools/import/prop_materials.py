#!/usr/bin/env python3
"""VIS-1: the iron slots of the forged props wear the shared world iron, not the raw material inside their .glb; MOOD-7: the slots
of the mood pieces (tools/forge/forge_mood.py) wear their world materials, and so do those of the Dream's church (forge_dream_church.py).

Sets the external-material remap in assets/forged/props/<id>.glb.import (the mechanism of tools/import/held_materials.py), so it
lives in the import settings: neither tools/forge/forge_props.py nor tools/forge/make_held_scenes.py rewrites it. Run it after
forging a new prop with an iron slot, then `python tools/gd.py import` and rebake the places that hold the prop.
Usage: python tools/import/prop_materials.py [--check]
"""
from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
PROPS = ROOT / "assets" / "forged" / "props"
IRON = "res://assets/forged/materials/mat_iron.tres"
# glTF material names of the recipes that are iron objects. held_rust on a prop is the worn part of an iron one (brazier feet,
# chain links, pillory padlock): mat_rust reads bright orange there.
IRON_SLOTS = ("held_iron", "held_rust")
MATS = "res://assets/forged/materials/%s.tres"
SLOTS = {**{s: IRON for s in IRON_SLOTS}, "mood_thatch": MATS % "mat_thatch", "mood_timber": MATS % "mat_timber", "grave_wood": MATS % "mat_house_wood",
         "mood_stone": MATS % "mat_church_stone", "mood_soil": MATS % "mat_ground_mud", "mood_pit": MATS % "mat_grave_pit", "mood_hide": MATS % "mat_hide",
         "mood_rubble": MATS % "mat_ruin_stone", "mood_slab": MATS % "mat_slate_roof", "mood_iron": IRON,
         "mood_glow": "res://scenes/world/buildings/window_glow.tres",
         "mood_belfry": "res://scenes/world/buildings/belfry_glow.tres",
         "stone_rock": MATS % "mat_tonalite", "stone_moss": MATS % "mat_stone_moss",      # tools/forge/forge_named_stones.py
         "dream_stone": MATS % "mat_dream_stone", "dream_ashlar": MATS % "mat_dream_ashlar", "dream_wood": MATS % "mat_inn_wood_aged",
         "burial_earth": MATS % "mat_grave_earth", "burial_stone": MATS % "mat_grave_stone",      # tools/forge/forge_graves.py
         "mat_shroud": MATS % "mat_shroud", "mat_shroud_cord": MATS % "mat_shroud_cord",          # tools/forge/forge_wrapped_dead.py
         "burial_wood": MATS % "held/mat_held_wood", "burial_iron": MATS % "held/mat_held_rust"}

# Heaps and mounds of earth: the mud that no rain stands on (on an up-facing side of a prop, mat_ground_mud laid its puddle).
GRAVE_EARTH = ("open_grave", "grave_mound_", "grave_cross_")


def load_remap():
    spec = importlib.util.spec_from_file_location("skin_materials", ROOT / "tools" / "import" / "skin_materials.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.remap_text


def glb_material_names(path: Path) -> set[str]:
    data = path.read_bytes()
    length = int.from_bytes(data[12:16], "little")
    return {m.get("name", "") for m in json.loads(data[20:20 + length]).get("materials", [])}


def main() -> int:
    check = "--check" in sys.argv
    remap_text = load_remap()
    found = changed = 0
    for glb in sorted(PROPS.rglob("*.glb")):
        slots = [s for s in SLOTS if s in glb_material_names(glb)]
        if not slots:
            continue
        found += 1
        imp = glb.with_name(glb.name + ".import")
        old = imp.read_text(encoding="utf-8")
        wanted = {s: SLOTS[s] for s in slots}
        if "mood_soil" in wanted and glb.stem.startswith(GRAVE_EARTH):
            wanted["mood_soil"] = MATS % "mat_grave_soil"
        if "mood_stone" in wanted and glb.stem.startswith("dry_wall_"):     # field stone, not the church's dressed stone
            wanted["mood_stone"] = MATS % "mat_rock"
        new = remap_text(old, wanted)
        # remap_text takes a path that is already there as done: one slot mapped must not hide a second one that is missing
        missing = [s for s in slots if '"%s"' % s not in new]
        if missing:
            raise RuntimeError("%s: no remap for %s, edit the import file by hand" % (imp.name, missing))
        if new != old:
            changed += 1
            if not check:
                imp.write_text(new, encoding="utf-8", newline="\n")
    print("prop_materials: %d props with shared slots, %d %s" % (found, changed, "would change" if check else "written"))
    return 1 if (check and changed) else 0


if __name__ == "__main__":
    sys.exit(main())
