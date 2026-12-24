"""MOOD-6: the approved nights stay approved. Compares night views taken without the falling drops (night_capture
--nodrops, views of tools/capture/rain_cams.json) on main with the same views of a branch, and fails when the mean
brightness moves by more than 5 % on the whole ground area or 10 % on the path, brighter or darker.

Run before merging a change to the ground, the weather or the night light:
  python tools/world/night_guard.py <main_dir> <branch_dir>   two folders with <view>__<weather>_night.png
  python tools/world/night_guard.py <dir>                     one folder with nodrops_<view>__<weather>_night_before.png
                                                              and ..._after.png
Exit code 0 within the limits, 1 beyond them, 2 when there is nothing to compare or the pictures differ in size.
"""
import sys
from pathlib import Path

from PIL import Image, ImageStat

# name, left, top, right, bottom (shares of the picture), limit on the change of the mean
AREAS = (
    ("all", 0.25, 0.53, 1.0, 0.97, 0.05),
    ("path", 0.3125, 0.60, 0.71875, 1.0, 0.10),
)
# every view the guard judges, each under both night weathers: one missing or one too many fails the run
VIEWS = ("cross", "gate", "inn", "lane", "lane_east", "paving_far", "paving_north", "road", "road_far", "square")
EXPECTED = frozenset(f"{view}__{weather}_night" for view in VIEWS for weather in ("overcast", "rain"))
MIN_LEVEL = 0.5  # of 255: below this a share of the mean says nothing


def pairs(args: list[str]) -> list[tuple[Path, Path]]:
    first = Path(args[0])
    if len(args) == 1:
        found = [(p, p.with_name(p.name.replace("_before.png", "_after.png")))
                 for p in sorted(first.glob("nodrops_*_night_before.png"))]
    else:
        found = [(p, Path(args[1]) / p.name) for p in sorted(first.glob("*_night.png"))]
    return found


def mean(picture: Image.Image, box: tuple[float, float, float, float]) -> float:
    w, h = picture.size
    crop = (int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h))
    return ImageStat.Stat(picture.crop(crop)).mean[0]


def main(args: list[str]) -> int:
    if len(args) not in (1, 2):
        print(__doc__)
        return 2
    found = pairs(args)
    if not found:
        print("no night pairs in", " ".join(args))
        return 2
    names = {before.stem.removeprefix("nodrops_").removesuffix("_before") for before, _ in found}
    if names != EXPECTED:
        print("missing views:", " ".join(sorted(EXPECTED - names)) or "-")
        print("unexpected views:", " ".join(sorted(names - EXPECTED)) or "-")
        return 2
    beyond = 0
    for before, after in found:
        if not after.exists():
            print("missing:", after.name)
            return 2
        a = Image.open(before).convert("L")
        b = Image.open(after).convert("L")
        if a.size != b.size:
            print("sizes differ:", before.name)
            return 2
        cells = []
        for name, left, top, right, bottom, limit in AREAS:
            was = mean(a, (left, top, right, bottom))
            now = mean(b, (left, top, right, bottom))
            change = now / max(was, MIN_LEVEL) - 1.0
            fail = abs(change) > limit
            beyond += fail
            cells.append(f"{name} {was:5.1f} > {now:5.1f} {change:+5.0%}{' FAIL' if fail else ''}")
        print(f"{before.stem:44s}", " | ".join(cells))
    print(f"{len(found)} pairs, {beyond} areas beyond the limits")
    return 1 if beyond else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
