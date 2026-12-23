#!/usr/bin/env python3
"""Bakes the textures and the class mask of every forged person again (bake_body_albedo.py), one Blender at a time at low
priority, then imports and runs the people tests. Reads the committed .glb files and forges none.

Usage: python tools/forge/bake_all_bodies.py [en_villager ...]     (no names: all of content_src/characters)
Stops at the first failure.
"""
from __future__ import annotations

import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# inherited by the Blender and Godot started below
LOW = {"creationflags": subprocess.BELOW_NORMAL_PRIORITY_CLASS} if sys.platform == "win32" else {}


def run(label: str, args: list[str]) -> None:
    start = time.monotonic()
    done = subprocess.run([sys.executable, *args], cwd=ROOT, capture_output=True, text=True, errors="replace", **LOW)
    print("[BAKE] %s %s %.0fs" % (label, "ok" if done.returncode == 0 else "FAIL", time.monotonic() - start), flush=True)
    if done.returncode != 0:
        print((done.stdout + done.stderr)[-3000:])
        sys.exit(done.returncode)


def main() -> None:
    ids = sys.argv[1:] or sorted(p.stem for p in (ROOT / "content_src" / "characters").glob("en_*.json"))
    for n, cid in enumerate(ids, 1):
        run("%d/%d %s" % (n, len(ids), cid), ["tools/gd.py", "--timeout", "1800", "forge", "tools/forge/bake_body_albedo.py",
                                              "content_src/characters/%s.json" % cid])
    run("manifest", ["tools/forge/manifest_enemies.py"])
    run("import", ["tools/gd.py", "--timeout", "1800", "import"])
    run("tests", ["tools/gd.py", "--timeout", "900", "test", "unit", "--filter", "people_day"])
    print("[BAKE] done bodies=%d" % len(ids))


main()
