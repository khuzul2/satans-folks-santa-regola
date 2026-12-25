"""The clips of MOOD-17 "living fire": films each view of fire_clips.json with fire_clip_capture (muted, a fixed time step,
numbered PNG frames), encodes them to H.264 and, with a second tree, puts before and after side by side. Runs Godot itself
(tools/gd.py is Windows only), on Linux without a GPU too: under xvfb-run with Mesa's software drivers.
  xvfb-run -a -s "-screen 0 1920x1080x24" python3 tools/capture/fire_clips.py --godot BIN --out DIR [--before TREE]
      [--only a,b] [--size 1920x1080] [--fps 30] [--seconds 9] [--keep-frames] [--import] [--timeout SEC] [--work DIR]
TREE is a checkout of the game; --after defaults to the one this file is in. A tree without the capture files gets
copies for the run, taken away again afterwards. A tree never opened needs --import once."""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOOL_FILES = ("fire_clip_capture.gd", "fire_clip_capture.tscn", "fire_clips.json")
SCENE = "res://tools/capture/fire_clip_capture.tscn"
DONE = "[CAPTURE] done"
RAW = "frames.rgb"         # every frame of a clip, RGB8, one after the other (about 1.7 GB at 1080p, gone after the encode)
QUIT_FRAMES = 30000      # a safety net only: the capture quits by itself
# Film grain dithers the dark gradients; aq-mode 3 gives the dark flats their bits; the rate cap keeps a clip under 12 MB.
ENCODE = ["-c:v", "libx264", "-preset", "slow", "-crf", "18", "-maxrate", "9M", "-bufsize", "18M", "-tune", "film",
          "-x264-params", "aq-mode=3", "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "bt709",
          "-colorspace", "bt709", "-color_range", "tv", "-movflags", "+faststart", "-an"]
TO_YUV = "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"


def ffmpeg(args: list[str]) -> None:
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


def godot(tree: Path, a: argparse.Namespace, args: list[str]) -> tuple[bool, str]:
    """One engine run, silent. Returns whether it ended well, and what it printed."""
    argv = [a.godot, "--path", str(tree), "--audio-driver", "Dummy", *args]
    try:
        run = subprocess.run(argv, capture_output=True, text=True, errors="replace", timeout=a.timeout or None)
    except subprocess.TimeoutExpired:
        return False, f"timed out after {a.timeout} s"
    text = run.stdout + run.stderr
    return run.returncode == 0 and "SCRIPT ERROR" not in text and "Parse Error" not in text, text


def clear_frames(folder: Path) -> None:
    for png in folder.glob("f[0-9][0-9][0-9][0-9].png"):
        png.unlink()
    (folder / RAW).unlink(missing_ok=True)


def film(tree: Path, side: str, name: str, a: argparse.Namespace, frames: Path, mp4: Path) -> bool:
    frames.mkdir(parents=True, exist_ok=True)
    clear_frames(frames)
    window = ["--position", "-20000,-20000"] if sys.platform == "win32" else []      # never a window in anyone's way
    user = [f"--out={frames}", f"--only={name}", f"--size={a.size}", f"--fps={a.fps}", "--flame-live"]
    if not a.keep_frames:
        user.append("--raw")
    if a.seconds:
        user.append(f"--seconds={a.seconds}")
    ok, text = godot(tree, a, [*window, "--resolution", a.size, "--fixed-fps", str(a.fps), "--disable-vsync",
                               "--quit-after", str(QUIT_FRAMES), SCENE, "--", *user])
    (mp4.parent / f"{name}__{side}.log").write_text(text, encoding="utf-8")
    if not ok or DONE not in text:
        if not a.keep_frames:
            clear_frames(frames)      # a failed clip leaves no frames on the disk either
        print(f"[fire_clips] {name} ({side}): the capture failed, see {name}__{side}.log")
        return False
    source = (["-framerate", str(a.fps), "-i", str(frames / "f%04d.png")] if a.keep_frames else
              ["-f", "rawvideo", "-pix_fmt", "rgb24", "-s", a.size, "-framerate", str(a.fps), "-i", str(frames / RAW)])
    ffmpeg([*source, "-vf", TO_YUV, *ENCODE, str(mp4)])
    if not a.keep_frames:
        clear_frames(frames)      # before the next capture: the disk is small
    print(f"[fire_clips] {mp4.name}: {mp4.stat().st_size / 1e6:.1f} MB")
    return True


OLD_CLOCK = "Time.get_ticks_msec() * 0.001 * tuning.hearth_flicker_hz"
STEPPED_CLOCK = "float(Engine.get_process_frames()) / {fps}.0 * tuning.hearth_flicker_hz"


def step_old_clock(tree: Path, fps: int) -> tuple[Path, bytes] | None:
    """A tree from before MOOD-17 flickers its hearth by the wall clock, which runs on while a frame is drawn and saved:
    for the run it counts frames instead. Returns what to write back."""
    script = tree / "src" / "render" / "inn_dressing.gd"
    original = script.read_bytes()
    if OLD_CLOCK.encode() not in original:
        return None
    script.write_bytes(original.replace(OLD_CLOCK.encode(), STEPPED_CLOCK.format(fps=fps).encode()))
    return script, original


def side_by_side(before: Path, after: Path, size: str, mp4: Path) -> None:
    width, height = (int(v) for v in size.split("x"))
    half = f"scale={width // 4 * 2}:{height // 4 * 2}:flags=lanczos"
    ffmpeg(["-i", str(before), "-i", str(after), "-filter_complex", f"[0:v]{half}[a];[1:v]{half}[b];[a][b]hstack", *ENCODE,
            str(mp4)])


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", required=True)
    ap.add_argument("--before", default="")
    ap.add_argument("--after", default=str(HERE.parents[1]))
    ap.add_argument("--only", default="")
    ap.add_argument("--work", default="", help="where the frames lie until they are encoded (kept there with --keep-frames)")
    ap.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    ap.add_argument("--size", default="1920x1080")
    ap.add_argument("--fps", type=int, default=30)
    ap.add_argument("--seconds", type=float, default=0.0, help="all clips this long (default: the view's, 9 s)")
    ap.add_argument("--timeout", type=float, default=0.0, help="per engine run; 0 = none (software rendering is slow)")
    ap.add_argument("--keep-frames", action="store_true", help="the numbered PNGs stay under --work (default DIR/frames)")
    ap.add_argument("--import", dest="do_import", action="store_true", help="import each tree first")
    a = ap.parse_args()
    names = [c["name"] for c in json.loads((HERE / "fire_clips.json").read_text(encoding="utf-8"))["clips"]]
    if a.only:
        names = [n for n in names if n in a.only.split(",")]
    out = Path(a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    sides = [("before", Path(a.before).resolve())] if a.before else []
    sides.append(("after", Path(a.after).resolve()))
    failed = 0
    keep = Path(a.work or out / "frames").resolve()
    with tempfile.TemporaryDirectory(dir=a.work or None) as temp:
        work = keep if a.keep_frames else Path(temp)
        for side, tree in sides:
            folder = tree / "tools" / "capture"
            folder.mkdir(parents=True, exist_ok=True)
            copied = [folder / f for f in TOOL_FILES if not (folder / f).exists()]
            for target in copied:
                shutil.copyfile(HERE / target.name, target)
            clock = step_old_clock(tree, a.fps)
            try:
                if a.do_import:
                    ok, text = godot(tree, a, ["--headless", "--import"])
                    (out / f"import__{side}.log").write_text(text, encoding="utf-8")
                    if not ok:
                        print(f"[fire_clips] the import of {side} reported errors, see import__{side}.log")
                for name in names:
                    failed += not film(tree, side, name, a, work / side / name, out / f"{name}__{side}.mp4")
            finally:
                if clock:
                    clock[0].write_bytes(clock[1])
                for target in copied:
                    target.unlink(missing_ok=True)
                    target.with_name(target.name + ".uid").unlink(missing_ok=True)
    if a.before:
        for name in names:
            before, after = out / f"{name}__before.mp4", out / f"{name}__after.mp4"
            if before.exists() and after.exists():
                side_by_side(before, after, a.size, out / f"{name}__before_left_after_right.mp4")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
