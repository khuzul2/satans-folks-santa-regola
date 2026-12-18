#!/usr/bin/env python3
"""Builds the wayside cross of the crossroads (PM1-A1): mesh (Blender) -> unique textures (numpy/PIL) -> .glb + report.

    python tools/forge/build_wayside_cross.py

Writes assets/forged/props/wayside_cross.glb + .json and assets/forged/props/wayside_cross/{stone,iron}_{albedo,normal,rough,ao,metal}.png.
Blender: %BLENDER% or the default Blender 5.3 install. Deterministic.
"""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FORGE = ROOT / "tools" / "forge"
BLENDER = os.environ.get("BLENDER", r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe")


def run(argv: list[str]) -> None:
    print("[build]", " ".join(Path(a).name if os.sep in a else a for a in argv[:4]))
    subprocess.run(argv, check=True)


def main() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="wayside_"))
    paint = ROOT / "assets" / "forged" / "props" / "wayside_cross"
    blender = [BLENDER, "--background", "--factory-startup", "--python", str(FORGE / "forge_wayside_cross.py"), "--"]
    run(blender + ["mesh", str(tmp)])
    run([sys.executable, "-I", str(FORGE / "paint_wayside_cross.py"), str(tmp), str(paint)])
    run(blender + ["export", str(tmp), str(paint)])


if __name__ == "__main__":
    main()
