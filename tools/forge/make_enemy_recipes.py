#!/usr/bin/env python3
"""Writes the night-ambush enemy recipes of task P3-E into content_src/characters/ (plain Python, idempotent).

    python tools/forge/make_enemy_recipes.py [--content <dir holding characters/ and materials/>]

A file is rewritten only when what it says changes, so hand-compacted lines stay as they are. tools/validate/test_recipes.py holds the two together.

Existing ambush recipes (en_struck, en_shade, en_demon, en_brigand, en_revived) are patched in place; every variant is a deep merge of a
base recipe and its overrides (dicts merge, lists and scalars replace; a value of None deletes the key). The result is what forge_segment_body.py
and bake_body_albedo.py read, so this file is the readable record of what makes each creature different.
"""
from __future__ import annotations

import argparse
import copy
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
CONTENT = ROOT / "content_src"


def merge(a: dict, b: dict) -> dict:
    out = copy.deepcopy(a)
    for k, v in b.items():
        if v is None:
            out.pop(k, None)
        elif isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = merge(out[k], v)
        else:
            out[k] = copy.deepcopy(v)
    return out


def read(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def write_if_changed(path: Path, data: dict) -> None:
    """Writes nothing when the file already says the same (1, 1.0 and true count as different), however it is laid out."""
    if path.exists() and json.dumps(read(path), sort_keys=True) == json.dumps(data, sort_keys=True):
        return
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("wrote", path.stem)


from enemy_specs import COLLARS, DRESS, FACES, MATERIALS, SPECS  # noqa: E402  (the per-creature overrides live in their own file)


def patch_materials(content: Path) -> None:
    """master_skin entries for every body in MATERIALS: {id: {"like": id whose per-id parameters it starts from, "params": {...}, "eyes": {colour, energy}}}."""
    path = content / "materials" / "skin_materials.json"
    cfg = read(path)
    b = cfg["bodies"]
    for cid, m in MATERIALS.items():
        if cid not in b["ids"]:
            b["ids"].append(cid)
        per = copy.deepcopy(b["per_id"].get(m.get("like", ""), {})) if m.get("like") else {}
        per = merge(per, m.get("params", {}))
        if per:
            b["per_id"][cid] = per
        if m.get("eyes"):
            b["eyes"][cid] = m["eyes"]
    write_if_changed(path, cfg)


def main() -> None:
    ap = argparse.ArgumentParser(description="writes the enemy recipes and their skin materials")
    ap.add_argument("--content", type=Path, default=CONTENT, help="the content_src folder to read and write")
    content: Path = ap.parse_args().content
    patch_materials(content)
    folder = content / "characters"
    recipes: dict[str, dict] = {}                          # built in memory, written once at the end

    def load(cid: str) -> dict:
        return copy.deepcopy(recipes[cid]) if cid in recipes else read(folder / f"{cid}.json")

    def save(cid: str, rec: dict) -> None:
        rec["id"] = cid
        recipes[cid] = rec

    for cid, base, over in SPECS:
        rec = merge(load(base or cid), over)
        rec["tri_budget"] = 3950                          # architecture.md / art-direction.md 5.3 step 8: 4,000 including clothes
        save(cid, rec)
    for cid, f in FACES.items():                          # after every merge: a variant never inherits its base's deformity
        rec = load(cid)
        for k in ("freak", "gaze"):
            rec.pop(k, None)
            if f.get(k):
                rec[k] = copy.deepcopy(f[k])
        base = {k: v for k, v in (rec.get("face") or {}).items() if k not in ("mouth_w", "mouth_skew", "grin")}
        rec["face"] = {**base, **f.get("face", {})}
        if cid in COLLARS:
            rec["pieces"] = [p for p in rec.get("pieces") or [] if p["type"] != "collar"] + [{"type": "collar", "key": COLLARS[cid], "size": "m"}]
        rec.pop("dress", None)
        if cid in DRESS:
            rec["dress"] = copy.deepcopy(DRESS[cid])
        save(cid, rec)
    for cid, rec in recipes.items():
        write_if_changed(folder / f"{cid}.json", rec)


if __name__ == "__main__":
    main()
