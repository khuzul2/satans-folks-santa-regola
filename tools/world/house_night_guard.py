"""MOOD-7: the five better houses (inn, smithy, rectory, baker, priest's house) keep their approved night: they age by day only.
Compares the night views of tools/capture/house_cams.json taken on main with the same views of a branch, area by area, and
fails when the mean brightness of one area moves by more than 3 %. Areas lie on walls, gables, chimneys and roofs, clear of
flames and of the thatched houses behind.

Run after a change to shaders/inc/house_age.gdshaderinc, its materials or the bake's marks:
  python tools/world/house_night_guard.py <main_dir> <branch_dir> [night_moon]   two folders with <view>__night_lantern.png
                                                                                  (or, for the moonlit night, <view>__night_moon.png)
Exit code 0 within the limit, 1 beyond it, 2 when a picture is missing or the sizes differ.
"""
import sys
from pathlib import Path

from PIL import Image, ImageStat

LIMIT = 0.03
MIN_LEVEL = 2.0  # of 255: below this a share of the mean says nothing
# view -> area -> left, top, right, bottom (shares of the picture)
AREAS = {
    "inn_front": {"roof": (0.33, 0.20, 0.60, 0.33), "plaster": (0.38, 0.36, 0.45, 0.46), "band": (0.33, 0.47, 0.54, 0.50),
                  "stone": (0.32, 0.62, 0.44, 0.67)},
    "inn_roof": {"roof": (0.37, 0.41, 0.63, 0.52), "plaster": (0.42, 0.56, 0.47, 0.64), "stone": (0.34, 0.82, 0.46, 0.88)},
    "smithy": {"chimney": (0.421, 0.25, 0.438, 0.29), "gable": (0.46, 0.27, 0.57, 0.43), "roof_edge": (0.40, 0.34, 0.45, 0.42)},
    "rectory": {"gable": (0.40, 0.08, 0.61, 0.24), "plaster": (0.57, 0.33, 0.64, 0.40), "stone": (0.35, 0.51, 0.42, 0.68)},
    "baker": {"gable": (0.42, 0.12, 0.60, 0.40), "roof_edge": (0.34, 0.30, 0.42, 0.42), "wall": (0.38, 0.62, 0.46, 0.68)},
    "priest_house": {"gable": (0.44, 0.22, 0.57, 0.38), "wall": (0.40, 0.49, 0.46, 0.64), "roof_edge": (0.37, 0.24, 0.45, 0.42)},
}


def mean(picture: Image.Image, box: tuple[float, float, float, float]) -> float:
    w, h = picture.size
    crop = (int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h))
    return ImageStat.Stat(picture.crop(crop)).mean[0]


def main(args: list[str]) -> int:
    night = args.pop() if len(args) == 3 else "night_lantern"
    if len(args) != 2:
        print(__doc__)
        return 2
    beyond = count = 0
    for view, areas in AREAS.items():
        name = f"{view}__{night}.png"
        before, after = (Path(folder) / name for folder in args)
        if not before.exists() or not after.exists():
            print("missing:", name)
            return 2
        a = Image.open(before).convert("L")
        b = Image.open(after).convert("L")
        if a.size != b.size:
            print("sizes differ:", name)
            return 2
        cells = []
        for area, box in areas.items():
            was, now = mean(a, box), mean(b, box)
            change = now / max(was, MIN_LEVEL) - 1.0
            fail = abs(change) > LIMIT
            beyond += fail
            count += 1
            cells.append(f"{area} {was:.1f} > {now:.1f} {change:+.1%}{' FAIL' if fail else ''}")
        print(f"{view:13s}", " | ".join(cells))
    print(f"{count} areas, {beyond} beyond {LIMIT:.0%}")
    return 1 if beyond else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
