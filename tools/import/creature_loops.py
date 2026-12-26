"""Sets the per-clip loop mode of the forged creatures in their .glb.import (M2-16). Run after forge_creatures.py and one
`python tools/gd.py import` (which writes the .import files), then import again.

    python tools/import/creature_loops.py            (every assets/forged/creatures/*.json)
"""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def main() -> int:
    n = 0
    for rep in sorted((ROOT / "assets" / "forged" / "creatures").glob("*.json")):
        data = json.loads(rep.read_text(encoding="utf-8"))
        if data.get("kind") == "hoofed":                     # goat and sheep: tools/import/hoofed_scenes.py
            continue
        imp = rep.with_suffix(".glb.import")
        if not imp.exists() or "clips" not in data:
            print(f"skip {rep.name}: no .import yet")
            continue
        sub = {"animations": {name: {"settings/loop_mode": 1 if c["loop"] else 0} for name, c in sorted(data["clips"].items())}}
        text = imp.read_text(encoding="utf-8")
        new = re.sub(r"^_subresources=.*$", "_subresources=" + json.dumps(sub, separators=(",", ":")), text, flags=re.M)
        if new != text:
            imp.write_text(new, encoding="utf-8", newline="\n")
            n += 1
    print(f"creature_loops: updated {n} file(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
