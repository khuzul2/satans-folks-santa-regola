"""P3-E: manifest entries for the enemy bodies and the per-type clip sets (idempotent)."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAN = ROOT / "content_src" / "assets" / "manifest" / "forge.json"
sys_path = str(ROOT / "tools" / "forge")
import sys
sys.path.insert(0, sys_path)

PURPOSE = {
    "en_struck_b": "Struck variant b: swollen right arm, bandaged limbs",
    "en_struck_c": "Struck variant c: crooked and hairless, lash of growths",
    "en_elite_struck": "Plague lead (elite): a big body with growths on the shoulders and back",
    "en_shade_b": "Shade variant b: even taller, ragged wisps, ember eyes",
    "en_demon_b": "Demon variant b: digitigrade, heavy pauldron-shoulders, ember eyes",
    "en_brigand_b": "Brigand variant b: iron cap and club",
    "en_brigand_c": "Brigand variant c: hood and bow",
    "en_elite_brigand": "Brigand captain (elite): helm, cloak, mismatched plate",
    "en_revived_b": "Revived variant b: grave-dirt shroud",
    "en_revived_c": "Revived variant c: bandages and sunken face",
    "en_elite_revived": "Rotten priest (elite): rotten vestments, tall mitre hood",
    "en_straw_man": "Night-ambush scarecrow of straw and sackcloth on a crude cross frame",
    "en_penitent": "Hooded flagellant, bare back with lash welts, whip",
    "en_cross_bearer": "Penitent carrying a large wooden cross",
    "en_sister": "One of three tall veiled sisters, pale, long dark dress, a three-hooked sign",
    "en_thrall": "Entranced villager, slack posture",
}
SETS = ["struck", "shade", "demon", "brigand", "revived", "straw_man", "penitent", "cross_bearer", "sister", "thrall"]


def main() -> None:
    d = json.load(open(MAN, encoding="utf-8"))
    have = {e.get("id") for e in d["entries"]}
    for i in PURPOSE:
        if i in have:
            continue
        base = ROOT / "assets" / "forged" / "characters" / i
        files = sorted(str(p.relative_to(ROOT)).replace("\\", "/") for p in base.iterdir() if p.suffix in (".glb", ".json", ".png", ".webp"))
        files.append(f"content_src/characters/{i}.json")
        mats = ROOT / "assets" / "forged" / "materials" / "characters"
        files += sorted(str(p.relative_to(ROOT)).replace("\\", "/") for p in mats.glob(f"mat_{i}_*.tres"))
        d["entries"].append({
            "id": i, "source": "made", "source_licence": "CC0", "script": "tools/forge/forge_segment_body.py",
            "purpose": "P3-E enemy body. " + PURPOSE[i] + ". 13 segments with stump caps, UV2 per architecture 6.4, master_skin slot (plus an emissive slot for eyes or flame), under 4000 triangles, origin at the feet, facing -Z",
            "recipe": f"python tools/forge/make_enemy_recipes.py; python tools/forge/build_enemies.py {i}; python tools/import/skin_materials.py",
            "source_material": "library: quaternius-universal-base-characters (CC0) body, decimated, deformed and dressed by script (tools/forge/enemy_forms.py, ambush_forms.py); textures painted procedurally (ambush_paint.py); no other library piece, no download",
            "files": files})
    for s in SETS:
        i = f"clips_{s}"
        if i in have:
            continue
        files = [f"assets/forged/characters/clips/{s}_clips.{x}" for x in ("glb", "json", "res")]
        d["entries"].append({
            "id": i, "source": "made", "source_licence": "CC0", "script": "tools/forge/enemy_clips.py",
            "purpose": f"P3-E keyframed clip set of the {s.replace('_', ' ')} enemy (idle, walk, attacks, hit, death) on the villager skeleton",
            "recipe": f"python tools/gd.py forge tools/forge/enemy_clips.py {s}; python tools/gd.py import; python tools/gd.py tool res://tools/import/enemy_clip_libraries.tscn",
            "source_material": "poses authored in tools/forge/enemy_poses.py (plain formulas, no mocap, no download)",
            "files": files})
    for e in d["entries"]:                              # VIS-29: the class mask the bake writes beside each body's textures
        files = e.get("files", [])
        for f in [f for f in files if f.startswith("assets/forged/characters/") and f.endswith("_bake.json")]:
            mask = f[:-len("_bake.json")] + "_mask.png"
            mask = stored(ROOT / mask).relative_to(ROOT).as_posix()
            if mask not in files and (ROOT / mask).exists():
                files.append(mask)
    json.dump(d, open(MAN, "w", encoding="utf-8", newline="\n"), indent=2, ensure_ascii=False)
    open(MAN, "a", encoding="utf-8").write("\n")


main()
