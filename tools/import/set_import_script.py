#!/usr/bin/env python3
"""set_import_script.py (M0-13): point the .import file of every kit glb at tools/import/apply_remap.gd.

Idempotent. Packs: the allowed kit packs of art-direction 4.2 that M0-13 converts, plus assets/forged/nature.
Usage: python tools/import/set_import_script.py [--check]   (--check exits 1 when a file would change)
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SCRIPT = "res://tools/import/apply_remap.gd"
PACKS = ["quaternius-medieval-village-megakit", "quaternius-fantasy-props-megakit", "quaternius-stylized-nature-megakit",
         "quaternius-modular-ruins", "quaternius-medieval-village", "kenney-graveyard-kit"]
LINE = re.compile(r'^import_script/path=".*"$', re.M)


def main() -> int:
    check = "--check" in sys.argv
    dirs = [ROOT / "assets" / "library" / p for p in PACKS] + [ROOT / "assets" / "forged" / "nature", ROOT / "assets" / "forged" / "kits"]
    changed = 0
    for d in dirs:
        for f in sorted(d.rglob("*.glb.import")):
            text = f.read_text(encoding="utf-8")
            new = LINE.sub('import_script/path="%s"' % SCRIPT, text)
            if new != text:
                changed += 1
                if not check:
                    f.write_text(new, encoding="utf-8", newline="\n")
    print("%s %d .import files" % ("would change" if check else "changed", changed))
    return 1 if (check and changed) else 0


if __name__ == "__main__":
    sys.exit(main())
