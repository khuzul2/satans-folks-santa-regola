"""Hooks a finished body into the game: scenes/actors/<id>.tscn, its entry in the asset manifest and its light body's line in
ExactCuts.gear_tris. Nobody wears the body by this: archetypes and schedules are not touched.

`python3 hookup.py <id> [id ...]`, after make.py; needs <work>/<id>/ (parts.json, b_id.npy). Writing again replaces what it wrote before.
gear_tris lists, per rigid piece that takes no wounds, the number of its triangles: the slicer's loose pieces (triangles joined through
vertices at the same place) of the light body that are belt, what hangs from it or armour, by the id bake.
A recipe with "actor" (an actor's id) is that one person's own body: the scene says so (`own_body`), and content_src/village/people.json has to
name it as his "scene".
"""
import json
import re
import sys

import numpy as np

from base import HERE, ROOT, WORK, recipe, wearer
from poses import glb, glb_path
sys.path.insert(0, str(HERE.parent))
from stored import stored  # noqa: E402

SCENE_OF = "en_villager_film"
MANIFEST = ROOT / "content_src/assets/manifest/forge.json"
EXACT_CUTS = ROOT / "src/combat/exact/exact_cuts.gd"
WELD_PER_M = 20000.0                       # MeshSlicer.WELD_PER_M
GEAR_PARTS = ("belt", "tail", "gear", "rope")
ENDS = (".glb", "_light.glb", "_albedo.webp", "_normal.webp", "_rough.png", "_ao.png", "_mask.png")


def node_name(pid: str) -> str:
    return "".join(w.capitalize() for w in pid.split("_"))


def infant(pid: str) -> bool:
    return pid == "en_infant"


def scene(pid: str) -> None:
    text = (ROOT / f"scenes/actors/{SCENE_OF}.tscn").read_text(encoding="utf-8")
    text = text.replace(SCENE_OF, pid).replace(f'name="{node_name(SCENE_OF)}"', f'name="{node_name(pid)}"')
    who = recipe(pid).get("actor")
    if who:
        text = text.replace('actor_def_id = &"en_villager"', f'actor_def_id = &"{who}"').replace('archetype_id = &"arch_villager"', 'archetype_id = &"arch_villager"\nown_body = true')
    (ROOT / f"scenes/actors/{pid}.tscn").write_text(text, encoding="utf-8", newline="\n")
    print(f"scenes/actors/{pid}.tscn")


def manifest(pid: str) -> None:
    rec = recipe(pid)
    mats = [f"assets/forged/materials/characters/mat_{pid}{'_' + n if n else ''}_skin.tres" for n in ("", *rec.get("dyes", {}))]
    face = wearer(rec) != pid                               # another face: the material and the textures are the wearer's
    files = [f"assets/forged/characters/{pid}/{pid}{end}" for end in (ENDS[:2] if face else ENDS)] + ([] if face else mats)
    files = [stored(ROOT / f).relative_to(ROOT).as_posix() for f in files]
    missing = [f for f in files if not (ROOT / f).exists()]
    if missing:
        raise SystemExit(f"{pid}: not exported yet, no {', '.join(missing)}")
    if infant(pid):
        script, purpose = "swaddle", "Film-quality infant, asleep in swaddling (not used by anyone yet): one still mesh without bones"
    else:
        script = "export"
        purpose = (f"Film-quality {'body of ' + rec['actor'] if rec.get('actor') else 'villager (not worn by anyone yet)'}: 65 bones with their own lengths, 13 segments, "
                   + ("stump caps" if rec.get("caps", True) else "no stump caps (a child)") + " and UV2 as en_villager")
    entry = {"id": pid, "source": "made", "source_licence": "CC0", "script": f"tools/forge/people/{script}.py", "purpose": purpose,
             "recipe": f"python3 tools/forge/people/{'swaddle' if infant(pid) else 'make'}.py {pid}",
             "source_material": "MakeHuman base mesh, targets and game_engine weights from github.com/makehumancommunity/mpfb2 (CC0); "
                                "clothes simulated in Blender; textures procedural (seeded numpy noise)",
             "files": files}
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    entries = data["entries"]
    at = next((i for i, e in enumerate(entries) if e["id"] == pid), None)
    if at is None:
        after = max(i for i, e in enumerate(entries) if e["id"] == SCENE_OF or e.get("script", "").startswith("tools/forge/people/"))
        entries.insert(after + 1, entry)
    else:                                      # what was added by hand stays: the purpose, and dyes that are materials of their own
        entry["purpose"] = entries[at]["purpose"]
        entry["files"] += [f for f in entries[at]["files"] if f not in entry["files"] and (ROOT / f).exists()]
        entries[at] = entry
    MANIFEST.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print(f"{MANIFEST.relative_to(ROOT)}: {pid}")


def gear_counts(pid: str) -> list:
    G = glb(glb_path(pid, True))
    _, weld = np.unique(np.round(G["v"] * WELD_PER_M).astype(np.int64), axis=0, return_inverse=True)
    F = weld.ravel()[G["f"]]
    parent = list(range(int(F.max()) + 1))

    def find(i: int) -> int:
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a, b, c in F.tolist():
        parent[find(b)] = find(a)
        parent[find(c)] = find(a)
    comp = np.array([find(a) for a in F[:, 0].tolist()])
    baked = WORK / wearer(recipe(pid))
    names = json.loads((baked / "parts.json").read_text(encoding="utf-8"))["parts"]
    idm = np.load(baked / "b_id.npy", mmap_mode="r")
    S = idm.shape[0]
    px = np.clip((G["uv"][G["f"]].mean(1) * S).astype(int), 0, S - 1)
    part = np.array([round(float(idm[S - 1 - y, x, 0]) * 64) for x, y in px]) - 1
    gear = np.isin(part, [i for i, n in enumerate(names) if n.split("_")[0] in GEAR_PARTS])
    sizes = {int(c): int((comp == c).sum()) for c in np.unique(comp)}
    picked = [c for c in sizes if gear[comp == c].mean() > .5]
    out = sorted({sizes[c] for c in picked}, reverse=True)       # the game asks whether a count is listed, not how often
    twins = sorted({sizes[c] for c in sizes if c not in picked and sizes[c] in out})
    if twins:                                               # a splinter of a few triangles may as well take a wound
        out = [n for n in out if n not in twins or n >= 40]
        if any(n >= 40 for n in twins):
            print(f"{pid}: WARNING: other pieces also have {twins} triangles and would count as gear")
    if not out and any(n.split("_")[0] in GEAR_PARTS for n in names):
        raise SystemExit(f"{pid}: the recipe has a belt but no loose piece is one")
    return out


def gear_tris(pid: str) -> None:
    counts = gear_counts(pid)
    key = f'&"{pid}_light":'
    line = f"\t{key} PackedInt32Array([{', '.join(map(str, counts))}]),"
    line = line.ljust(76) + " # belt and what hangs from it"
    text = EXACT_CUTS.read_text(encoding="utf-8")
    old = re.search(rf"^\t{re.escape(key)}.*$", text, re.M)
    if old:
        text = text[:old.start()] + line + text[old.end():]
    else:
        start = text.index("@export var gear_tris:")
        end = text.index("\n}\n", start)
        text = text[:end] + "\n" + line + text[end:]
    EXACT_CUTS.write_text(text, encoding="utf-8", newline="\n")
    print(f"{EXACT_CUTS.relative_to(ROOT)}: {pid}_light {counts}")


if __name__ == "__main__":
    if not sys.argv[1:]:
        raise SystemExit(__doc__)
    for pid in sys.argv[1:]:
        manifest(pid)                                       # first: it stops on a body that is not exported
        if infant(pid):
            continue                                        # a still thing in a cradle or in arms: no actor, no cuts
        scene(pid)
        gear_tris(pid)
