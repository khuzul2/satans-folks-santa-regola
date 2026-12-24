"""The clips of MOOD-17 "living fire": films each view of fire_clips.json with fire_clip_capture (1920x1080, fixed 30 fps,
muted, under the capture lock of tools/gd.py), encodes it to H.264 and, with a second tree, puts before and after side
by side.
  python tools/capture/fire_clips.py --out DIR [--before TREE] [--after TREE] [--only a,b] [--work DIR]
TREE is a checkout with an imported project; --after defaults to the one this file is in. A tree without the capture
files gets copies for the run, taken away again afterwards."""
import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOOL_FILES = ("fire_clip_capture.gd", "fire_clip_capture.tscn", "fire_clips.json")
FPS = 30
# Film grain dithers the dark gradients; aq-mode 3 gives the dark flats their bits; the rate cap keeps a clip under 12 MB.
ENCODE = ["-c:v", "libx264", "-preset", "slow", "-crf", "18", "-maxrate", "9M", "-bufsize", "18M", "-tune", "film",
          "-x264-params", "aq-mode=3", "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "bt709",
          "-colorspace", "bt709", "-color_range", "tv", "-movflags", "+faststart", "-an"]
TO_YUV = "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"


def ffmpeg(args: list[str]) -> None:
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


def film(tree: Path, name: str, frames: Path, mp4: Path) -> bool:
    frames.mkdir(parents=True, exist_ok=True)
    run = subprocess.run([sys.executable, "tools/gd.py", "--timeout", "1200", "capture", "fire_clip_capture", "--out",
                          str(frames), f"--fixed-fps={FPS}", f"--only={name}", "--flame-live"], cwd=tree)
    if run.returncode != 0:
        print(f"[fire_clips] {name}: the capture failed in {tree.name}")
        return False
    ffmpeg(["-framerate", str(FPS), "-i", str(frames / "f%04d.png"), "-vf", TO_YUV, *ENCODE, str(mp4)])
    for png in frames.glob("f[0-9][0-9][0-9][0-9].png"):
        png.unlink()
    print(f"[fire_clips] {mp4.name}: {mp4.stat().st_size / 1e6:.1f} MB")
    return True


OLD_CLOCK = "Time.get_ticks_msec() * 0.001 * tuning.hearth_flicker_hz"
STEPPED_CLOCK = f"float(Engine.get_process_frames()) / {FPS}.0 * tuning.hearth_flicker_hz"


def step_old_clock(tree: Path) -> tuple[Path, bytes] | None:
    """A tree from before MOOD-17 flickers its hearth by the wall clock, which runs on while a frame is saved: for the run
    it counts frames instead. Returns what to write back."""
    script = tree / "src" / "render" / "inn_dressing.gd"
    original = script.read_bytes()
    if OLD_CLOCK.encode() not in original:
        return None
    script.write_bytes(original.replace(OLD_CLOCK.encode(), STEPPED_CLOCK.encode()))
    return script, original


def side_by_side(before: Path, after: Path, mp4: Path) -> None:
    half = "scale=960:540:flags=lanczos"
    ffmpeg(["-i", str(before), "-i", str(after), "-filter_complex", f"[0:v]{half}[a];[1:v]{half}[b];[a][b]hstack", *ENCODE,
            str(mp4)])


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", required=True)
    ap.add_argument("--before", default="")
    ap.add_argument("--after", default=str(HERE.parents[1]))
    ap.add_argument("--only", default="")
    ap.add_argument("--work", default="", help="where the frames lie until they are encoded")
    a = ap.parse_args()
    names = [c["name"] for c in json.loads((HERE / "fire_clips.json").read_text(encoding="utf-8"))["clips"]]
    if a.only:
        names = [n for n in names if n in a.only.split(",")]
    out = Path(a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    sides = [("before", Path(a.before).resolve())] if a.before else []
    sides.append(("after", Path(a.after).resolve()))
    failed = 0
    with tempfile.TemporaryDirectory(dir=a.work or None) as work:
        for side, tree in sides:
            folder = tree / "tools" / "capture"
            copied = [folder / f for f in TOOL_FILES if not (folder / f).exists()]
            for target in copied:
                shutil.copyfile(HERE / target.name, target)
            clock = step_old_clock(tree)
            try:
                for name in names:
                    failed += not film(tree, name, Path(work) / side / name, out / f"{name}__{side}.mp4")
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
                side_by_side(before, after, out / f"{name}__before_left_after_right.mp4")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
