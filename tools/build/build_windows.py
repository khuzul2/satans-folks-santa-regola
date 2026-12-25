"""Builds the playable Windows release into builds/windows/.

    python tools/build/build_windows.py [--smoke SECONDS] [--yard SECONDS]

1. Exports the "Windows Desktop" preset (export_presets.cfg) to builds/windows/SantaRegola.exe + .pck.
2. Packs the .gdignore'd world data into builds/windows/world_data.pck (mounted by src/autoload/data_pack.gd).
3. Copies CREDITS.md next to the exe (the CC BY credit of the first-person arms).
4. Optionally runs the build for a few seconds and fails on SCRIPT ERROR or push_error lines.
   --yard SECONDS runs the build with the user arg `--yard`: it enters the combat yard from the valley, starts the mixed brawl, swings a
   bot for 20 s, returns to the valley and quits by itself (src/meta/yard_smoke.gd); the log must hold `[YARD] smoke_ok` and no errors.
Needs the Godot 4.8 export templates installed. The engine path is the one tools/gd.py uses.
"""
from __future__ import annotations

import argparse
import atexit
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import gd  # noqa: E402

OUT = ROOT / "builds" / "windows"
EXE = OUT / "SantaRegola.exe"
BAD = re.compile(r"SCRIPT ERROR|^ERROR: (?!.*(leaked at exit|Unreferenced static string|Pages in use exist at exit))")


def run(args: list[str]) -> None:
    print("[build]", " ".join(args[1:]))
    if subprocess.run(args, cwd=ROOT).returncode != 0:
        sys.exit(f"[build] FAILED: {' '.join(args[1:])}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--smoke", type=int, default=0, help="run the build this many seconds and scan its log")
    ap.add_argument("--yard", type=int, default=0, help="run the yard smoke (enter, mixed brawl, bot swings 20 s, leave) for at most this many seconds")
    ap.add_argument("--visible", action="store_true", help="show the smoke run's window (default: off-screen, unfocusable)")
    a = ap.parse_args()
    godot = os.environ.get("GODOT", str(gd.GODOT_DEFAULT))
    OUT.mkdir(parents=True, exist_ok=True)
    run([godot, "--headless", "--path", str(ROOT), "--export-release", "Windows Desktop", str(EXE)])
    run([godot, "--headless", "--path", str(ROOT), "--script", "res://tools/build/pack_world_data.gd", "--", str(OUT / "world_data.pck")])
    shutil.copy2(ROOT / "CREDITS.md", OUT / "CREDITS.md")      # CC BY 4.0 credit for the first-person arms (P3-R): ships next to the exe
    print("[build] CREDITS.md copied next to the exe")
    if a.smoke or a.yard:      # the game draws: never beside a capture (a graphics driver timeout ended a yard run on 23 December)
        held = gd.acquire(["capture"], os.getpid(), "build_windows smoke", 900)
        if held is None:
            sys.exit("[build] smoke FAILED: could not get the capture lock")
        atexit.register(gd.release, held)
    if a.smoke:
        log = OUT / "smoke.log"
        argv = [str(EXE), "--log-file", str(log), "--audio-driver", "Dummy"]  # smoke runs are silent
        if not a.visible:
            argv[1:1] = ["--position", gd.BACKGROUND_POS]
            argv += ["--", gd.BACKGROUND_ARG]
        proc = subprocess.Popen(argv, cwd=OUT)
        try:
            proc.wait(timeout=a.smoke)
        except subprocess.TimeoutExpired:
            subprocess.run(["taskkill", "/PID", str(proc.pid)], capture_output=True)  # WM_CLOSE: log flushes
            try:
                proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                proc.kill()
        text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
        if "[GAME] new_game" not in text:
            sys.exit(f"[build] smoke FAILED: the game did not start ({log})")
        bad = [l for l in text.splitlines() if BAD.search(l)]
        for l in bad[:20]:
            print("[smoke]", l)
        if bad:
            sys.exit(f"[build] smoke FAILED: {len(bad)} error lines in {log}")
        print("[build] smoke ok")
    if a.yard:
        log = OUT / "smoke_yard.log"
        argv = [str(EXE), "--log-file", str(log), "--audio-driver", "Dummy"]  # silent too
        if not a.visible:
            argv[1:1] = ["--position", gd.BACKGROUND_POS]
        argv += ["--"] + ([] if a.visible else [gd.BACKGROUND_ARG]) + ["--yard"]
        proc = subprocess.Popen(argv, cwd=OUT)
        try:
            proc.wait(timeout=a.yard)
        except subprocess.TimeoutExpired:
            subprocess.run(["taskkill", "/PID", str(proc.pid)], capture_output=True)
            try:
                proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                proc.kill()
        text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
        bad = [l for l in text.splitlines() if BAD.search(l)]
        for l in bad[:20]:
            print("[yard]", l)
        if bad:
            sys.exit(f"[build] yard smoke FAILED: {len(bad)} error lines in {log}")
        if "[YARD] smoke_ok" not in text:
            sys.exit(f"[build] yard smoke FAILED: no smoke_ok line, exit code {proc.returncode} ({log})")
        print("[build] yard smoke ok")
    print(f"[build] done: {EXE}")


if __name__ == "__main__":
    main()
