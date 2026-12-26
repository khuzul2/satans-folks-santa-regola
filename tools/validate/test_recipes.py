#!/usr/bin/env python3
"""The enemy recipe writer must yield the recipes in the repository (P3-79): run it on a copy of them and compare, byte for byte.
No Godot, no Blender. Run: python -I tools/validate/test_recipes.py"""
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WRITER = ROOT / "tools/forge/make_enemy_recipes.py"
CONTENT = ROOT / "content_src"
PROBE = "characters/en_thrall.json"  # one recipe spoiled on purpose: a writer that does nothing must not pass


def run_writer(content: Path) -> None:
    # no -I here: the writer imports enemy_specs from its own folder
    subprocess.run([sys.executable, "-E", "-B", str(WRITER), "--content", str(content)], check=True, capture_output=True, timeout=60)


def snapshot(content: Path) -> dict[str, bytes]:
    return {p.relative_to(content).as_posix(): p.read_bytes() for p in sorted(content.rglob("*.json"))}


def main() -> int:
    failed: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        copy = Path(tmp)
        for name in ("characters", "materials"):
            shutil.copytree(CONTENT / name, copy / name)
        before = snapshot(copy)
        run_writer(copy)
        after = snapshot(copy)
        failed += [f"{k}: the writer changes it (fix tools/forge/enemy_specs.py, or commit what it wrote)"
                   for k in sorted(before.keys() | after.keys()) if before.get(k) != after.get(k)]
        if not failed:
            probe = copy / PROBE
            truth = json.loads(before[PROBE])
            probe.write_text(json.dumps(dict(truth, seed=-1)), encoding="utf-8")
            run_writer(copy)
            if json.loads(probe.read_bytes()) != truth:
                failed.append(f"{PROBE}: a spoiled copy was not put back")
    for line in failed:
        print("[RECIPES] fail", line)
    print(f"[RECIPES] done failed={len(failed)}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
