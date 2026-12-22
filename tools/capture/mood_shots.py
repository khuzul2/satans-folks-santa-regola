#!/usr/bin/env python3
"""The mood pictures and their numbers (MOOD-1, 4, 5), in one command:

    python tools/capture/mood_shots.py --out DIR --label r3 [--modes views,read,motion]

Saves DIR/<shot>_<label>.png, DIR/metrics_<label>.json, and, when DIR holds both base (main) and the label, the sheets
DIR/sheet_*_LABEL.jpg and DIR/metrics.md (main and each round). Numbers per frame, from the displayed pixels: mean saturation (HSV), brightest part
(99th percentile of luminance), median luminance, and the median of the lower 38% (the ground)."""
import argparse
import json
import pathlib
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
RAW = ROOT / "captures" / "mood_raw"
SHEETS = {
    "sheet_square_road": ["square__day_clear", "square__day_rain", "square__dawn_fog", "square__dusk",
                          "road__day_clear", "road__day_rain", "road__dawn_fog", "road__dusk"],
    "sheet_night": ["square__night_lantern", "square__night_dark", "road__night_lantern", "road__night_dark",
                    "cross__night_lantern", "cross__night_dark", "inn__inn_night"],
    "sheet_blood_fire": ["read_blood__day_clear", "read_blood__night_lantern", "read_cede_wound__day_clear",
                         "read_cede_wound__night_lantern", "read_ire__day_clear", "dried__day_clear", "dried__dusk",
                         "dried__night_lantern", "inn__inn_night"],
    "sheet_cross": ["cross__day_clear", "cross__day_rain", "cross__dawn_fog", "cross__dusk"],
    "sheet_people": ["people__day_clear", "people__day_lantern", "people__night_lantern"],
    "sheet_close": ["close_villager__day_lantern", "close_villager__night_lantern", "close_watchman__day_lantern",
                    "close_watchman__night_lantern"],
    "sheet_enemies": ["read_enemies__day_clear", "read_enemies__night_lantern"],
}


def metrics(path: pathlib.Path) -> dict:
    a = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0
    hi = a.max(axis=2)
    sat = np.where(hi > 0.0, (hi - a.min(axis=2)) / np.maximum(hi, 1e-6), 0.0)
    y = 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]
    low = y[int(y.shape[0] * 0.62):]
    return {"sat": float(sat.mean()), "p99": float(np.percentile(y, 99)), "median": float(np.median(y)),
            "ground": float(np.median(low))}


def capture(out: pathlib.Path, label: str, modes: str, only: str, size: str) -> None:
    if RAW.exists():
        shutil.rmtree(RAW)
    cmd = [sys.executable, str(ROOT / "tools" / "gd.py"), "--timeout", "1500", "capture", "mood_capture",
           "--out", str(RAW), "--mode=" + modes]
    if size:
        cmd.append("--size=" + size)
    if only:
        cmd.append("--only=" + only)
    if subprocess.run(cmd, cwd=ROOT).returncode != 0:
        raise SystemExit("capture failed")
    out.mkdir(parents=True, exist_ok=True)
    for png in RAW.glob("*.png"):
        shutil.copy2(png, out / f"{png.stem}_{label}.png")


def write_metrics(out: pathlib.Path, label: str) -> None:
    path = out / f"metrics_{label}.json"
    found = json.loads(path.read_text()) if path.exists() else {}
    for png in sorted(out.glob(f"*_{label}.png")):
        name = png.stem[: -len(label) - 1]
        if not name.startswith("motion_"):
            found[name] = metrics(png)
    path.write_text(json.dumps(found, indent=1, sort_keys=True))


def pair_sheet(out: pathlib.Path, names: list, dest: pathlib.Path, label: str, width: int = 800) -> None:
    rows = []
    for n in names:
        b, a = out / f"{n}_base.png", out / f"{n}_{label}.png"
        if not (b.exists() and a.exists()):
            continue
        ims = [Image.open(p).convert("RGB") for p in (b, a)]
        h = round(ims[0].height * width / ims[0].width)
        row = Image.new("RGB", (width * 2 + 6, h + 22), (16, 16, 18))
        for i, im in enumerate(ims):
            row.paste(im.resize((width, h), Image.LANCZOS), (i * (width + 6), 22))
        d = ImageDraw.Draw(row)
        d.text((6, 5), f"{n}  before (main)", fill=(230, 225, 205))
        d.text((width + 12, 5), f"{n}  {label}", fill=(230, 225, 205))
        rows.append(row)
    if not rows:
        return
    sheet = Image.new("RGB", (rows[0].width, sum(r.height for r in rows)), (16, 16, 18))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height
    sheet.save(dest, quality=90)


def motion_sheet(out: pathlib.Path, label: str) -> None:
    for cond in ("day_clear", "night_lantern"):
        frames = sorted(out.glob(f"motion_{cond}_*_{label}.png"))
        if not frames:
            continue
        ims = [Image.open(p).convert("RGB") for p in frames]
        w, h = 400, round(ims[0].height * 400 / ims[0].width)
        cols = 4
        sheet = Image.new("RGB", (w * cols, h * ((len(ims) + cols - 1) // cols)))
        for i, im in enumerate(ims):
            sheet.paste(im.resize((w, h), Image.LANCZOS), ((i % cols) * w, (i // cols) * h))
        sheet.save(out / f"motion_{cond}_{label}.jpg", quality=90)
        ims[0].save(out / f"motion_{cond}_{label}.gif", save_all=True, append_images=ims[1:], duration=83, loop=0)


def table(out: pathlib.Path) -> None:
    """Four columns: main now (base), rounds 2 to 4."""
    paths = [out / f"metrics_{n}.json" for n in ("base", "r2", "r3", "r4")]
    if not (paths[0].exists() and paths[3].exists()):
        return
    base, second, third, fourth = [json.loads(p.read_text()) if p.exists() else {} for p in paths]
    lines = ["Each cell: before (main) / round 2 / round 3 / round 4.", "",
             "| view | saturation | brightest (p99) | median | ground median |", "|---|---|---|---|---|"]
    for name in sorted(fourth):
        cells = [" / ".join(f"{m[name][k]:.3f}" if name in m else "-" for m in (base, second, third, fourth))
                 for k in ("sat", "p99", "median", "ground")]
        lines.append("| " + " | ".join([name] + cells) + " |")
    (out / "metrics.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", required=True)
    ap.add_argument("--label", default="r4", choices=["base", "r2", "r3", "r4"])
    ap.add_argument("--modes", default="views,read,motion")
    ap.add_argument("--only", default="", help="comma list of shot name prefixes (views only)")
    ap.add_argument("--size", default="", help="picture size such as 1920x1080 (default 1600x900)")
    ap.add_argument("--no-capture", action="store_true", help="numbers and sheets from the pictures already there")
    args = ap.parse_args()
    out = pathlib.Path(args.out).resolve()
    if not args.no_capture:
        capture(out, args.label, args.modes, args.only, args.size)
    write_metrics(out, args.label)
    motion_sheet(out, args.label)
    for name, names in SHEETS.items():
        if args.label != "base":
            pair_sheet(out, names, out / f"{name}_{args.label}.jpg", args.label)
    table(out)


if __name__ == "__main__":
    main()
