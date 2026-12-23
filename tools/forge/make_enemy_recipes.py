#!/usr/bin/env python3
"""Writes the night-ambush enemy recipes of task P3-E into content_src/characters/ (plain Python, idempotent).

    python tools/forge/make_enemy_recipes.py

Existing ambush recipes (en_struck, en_shade, en_demon, en_brigand, en_revived) are patched in place; every variant is a deep merge of a
base recipe and its overrides (dicts merge, lists and scalars replace; a value of None deletes the key). The result is what forge_segment_body.py
and bake_body_albedo.py read, so this file is the readable record of what makes each creature different.
"""
from __future__ import annotations

import copy
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
DIR = ROOT / "content_src" / "characters"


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


def load(cid: str) -> dict:
    return json.loads((DIR / f"{cid}.json").read_text())


def save(cid: str, rec: dict) -> None:
    rec["id"] = cid
    (DIR / f"{cid}.json").write_text(json.dumps(rec, indent=2) + "\n")
    print("wrote", cid)


from enemy_specs import COLLARS, DRESS, FACES, MATERIALS, SPECS  # noqa: E402  (the per-creature overrides live in their own file)


def patch_materials() -> None:
    """master_skin entries for every body in MATERIALS: {id: {"like": id whose per-id parameters it starts from, "params": {...}, "eyes": {colour, energy}}}."""
    path = ROOT / "content_src" / "materials" / "skin_materials.json"
    cfg = json.loads(path.read_text())
    b = cfg["bodies"]
    for cid, m in MATERIALS.items():
        if cid not in b["ids"]:
            b["ids"].append(cid)
        per = copy.deepcopy(b["per_id"].get(m.get("like", ""), {})) if m.get("like") else {}
        per.update(m.get("params", {}))
        if per:
            b["per_id"][cid] = per
        if m.get("eyes"):
            b["eyes"][cid] = m["eyes"]
    path.write_text(json.dumps(cfg, indent=2) + "\n")


def main() -> None:
    patch_materials()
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


if __name__ == "__main__":
    main()
