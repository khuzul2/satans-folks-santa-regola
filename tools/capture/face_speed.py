"""Measures what a face that moves costs (tools/capture/face_speed.gd) on this machine's graphics card. About 4 minutes, a window of 2560x1440.

    python tools/capture/face_speed.py [--before origin/main] [--id en_folk_priest] [--out captures/face_speed] [more --key=value for face_speed.gd]

Takes the body as it was in `--before` from git, imports it under another name for the comparison, runs the scene and prints the medians of all
rounds. The copy is removed at the end. On Windows the game's process is exempted from power throttling, or a hidden window reads ten times too slow.
GODOT_BIN as for tools/gd.py."""
import argparse
import ctypes
import json
import re
import shutil
import statistics
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
COPY = "zz_face_before"


def godot() -> str:
    import os
    if os.environ.get("GODOT_BIN"):
        return os.environ["GODOT_BIN"]
    from gd import godot_bin                     # Windows only
    return godot_bin()


def old_body(before: str, who: str) -> str:
    folder = f"assets/forged/characters/{who}"
    to = ROOT / "assets/forged/characters" / COPY
    to.mkdir(exist_ok=True)
    glb = subprocess.run(["git", "cat-file", "--filters", f"{before}:{folder}/{who}.glb"], cwd=ROOT, capture_output=True, check=True).stdout
    if not glb.startswith(b"glTF"):              # a clone set to leave the pointers
        glb = subprocess.run(["git", "lfs", "smudge"], cwd=ROOT, input=glb, capture_output=True).stdout
    if not glb.startswith(b"glTF"):
        sys.exit("git gave only the LFS pointer: git lfs fetch origin " + before)
    (to / f"{COPY}.glb").write_bytes(glb)
    settings = (ROOT / folder / f"{who}.glb.import").read_text(encoding="utf-8")
    settings = re.sub(r"\[deps\].*?(?=\[params\])", "", settings, flags=re.S)
    settings = re.sub(r'^(uid|path)=.*\n', "", settings, flags=re.M)
    (to / f"{COPY}.glb.import").write_text(settings, encoding="utf-8")
    return f"res://assets/forged/characters/{COPY}/{COPY}.glb"


def full_speed(proc: subprocess.Popen) -> bool:
    """Windows slows a process whose window is hidden; this one is taken out of that."""
    if sys.platform != "win32":
        return True

    class State(ctypes.Structure):
        _fields_ = [("version", ctypes.c_ulong), ("control", ctypes.c_ulong), ("state", ctypes.c_ulong)]
    state = State(1, 1 | 4, 0)                   # execution speed and timer resolution: controlled by us, not throttled
    call = ctypes.WinDLL("kernel32", use_last_error=True).SetProcessInformation
    call.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p, ctypes.c_ulong]
    return bool(call(int(proc._handle), 4, ctypes.byref(state), ctypes.sizeof(state)))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--before", default="origin/main")
    ap.add_argument("--id", default="en_folk_priest")
    ap.add_argument("--out", default="captures/face_speed")
    a, more = ap.parse_known_args()
    out = (ROOT / a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    exe = godot()
    try:
        old = old_body(a.before, a.id)
        subprocess.run([exe, "--headless", "--path", str(ROOT), "--import"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=900)
        with open(out / "godot.log", "w") as log:
            proc = subprocess.Popen([exe, "--path", str(ROOT), "--audio-driver", "Dummy", "res://tools/capture/face_speed.tscn", "--",
                                     f"--id={a.id}", f"--old={old}", f"--out={(out / 'face_speed.json').as_posix()}", f"--picture={out.as_posix()}",
                                     *more], stdout=log, stderr=log)
            print("throttling lifted:", full_speed(proc))
            proc.wait(timeout=900)
    finally:
        shutil.rmtree(ROOT / "assets/forged/characters" / COPY, ignore_errors=True)
        for f in (ROOT / ".godot/imported").glob(f"{COPY}.glb-*"):
            f.unlink()
    r = json.loads((out / "face_speed.json").read_text())
    print(r["gpu"], r["size"])
    print(f"{'crowd':>10} {'frame':>8} {'cpu':>8} {'gpu':>8}   rounds (frame)")
    for k, v in r["found"].items():
        print(f"{k:>10} " + " ".join(f"{statistics.median(v[c]):8.3f}" for c in ("frame", "cpu", "gpu")), "  ", v["frame"], v["triangles"], v["video_mb"])


if __name__ == "__main__":
    main()
