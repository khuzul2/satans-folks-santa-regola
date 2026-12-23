#!/usr/bin/env python3
"""Bakes the textures and the class mask of every forged person again (bake_body_albedo.py), one Blender at a time at low
priority, then imports and runs the people tests. Reads the committed .glb files and forges none.

Usage: python tools/forge/bake_all_bodies.py [en_villager ...]     (no names: all of content_src/characters)
Stops at the first failure. To pause, create captures/logs/bake_pause: the running body finishes, then it stops. A body
listed in captures/logs/bake_done.txt is skipped, so the same command goes on where it stopped; delete that file to bake
all again.
"""
from __future__ import annotations

import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PAUSE = ROOT / "captures" / "logs" / "bake_pause"
DONE = ROOT / "captures" / "logs" / "bake_done.txt"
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
    DONE.parent.mkdir(parents=True, exist_ok=True)
    done = set(DONE.read_text(encoding="utf-8").split()) if DONE.exists() else set()
    for n, cid in enumerate(ids, 1):
        if cid in done:
            continue
        if PAUSE.exists():
            print("[BAKE] paused before %d/%d %s" % (n, len(ids), cid))
            return
        run("%d/%d %s" % (n, len(ids), cid), ["tools/gd.py", "--timeout", "1800", "forge", "tools/forge/bake_body_albedo.py",
                                              "content_src/characters/%s.json" % cid])
        with DONE.open("a", encoding="utf-8") as f:
            f.write(cid + "\n")
    run("manifest", ["tools/forge/manifest_enemies.py"])
    run("import", ["tools/gd.py", "--timeout", "1800", "import"])
    run("tests", ["tools/gd.py", "--timeout", "900", "test", "unit", "--filter", "people_day"])
    print("[BAKE] done bodies=%d" % len(ids))


main()
