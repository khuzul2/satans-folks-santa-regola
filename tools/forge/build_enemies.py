#!/usr/bin/env python3
"""Builds the night-ambush enemy bodies (task P3-E): forge, then bake, for each id, three Blender slots at a time.

    python tools/forge/build_enemies.py en_brigand en_brigand_b      (no ids: every recipe named in enemy_specs.py)
Afterwards: python tools/gd.py import; python tools/import/skin_materials.py; python tools/gd.py import.
"""
from __future__ import annotations

import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))


def one(cid: str) -> tuple[str, int, str]:
    out = []
    code = 0
    for script in ("forge_segment_body.py", "bake_body_albedo.py"):
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "gd.py"), "forge", f"tools/forge/{script}", f"content_src/characters/{cid}.json"],
                           cwd=ROOT, capture_output=True, text=True)
        lines = [ln.strip() for ln in (r.stdout + r.stderr).splitlines() if "[forge]" in ln or "Error" in ln or "reason" in ln]
        out += lines[-4:]
        if r.returncode != 0:
            code = r.returncode
            break
    return cid, code, " | ".join(out)


def main() -> None:
    ids = sys.argv[1:]
    if not ids:
        from enemy_specs import SPECS
        ids = [s[0] for s in SPECS]
    with ThreadPoolExecutor(3) as ex:
        for cid, code, msg in ex.map(one, ids):
            print(("OK   " if code == 0 else "FAIL ") + cid + "  " + msg)


if __name__ == "__main__":
    main()
