#!/usr/bin/env python3
"""p3c_sheet.py - the wound life bar sheet from p3c_capture shots (Pillow).

Usage: python tools/capture/p3c_sheet.py <dir 1080p> <dir 720p> <out.png>
Rows: unhurt, glancing, minor, major, grievous at full / half / near-empty (lower-left crops), then the tier-loss moment, bandaging,
the refusal, then whole frames at 1080p and 720p.
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw

CROP_W, CROP_H = 940, 400
TIERS = ["unhurt", "glancing", "minor", "major", "grievous"]
LEVELS = ["full", "half", "near"]
BG = (24, 24, 26)


def crop(path: Path) -> Image.Image:
    im = Image.open(path).convert("RGB")
    return im.crop((0, im.height - CROP_H * im.height // 1080, CROP_W * im.width // 1920, im.height)).resize((CROP_W, CROP_H))


def main() -> int:
    d1080, d720, out = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
    cells: list[tuple[str, Image.Image]] = []
    for t in TIERS:
        for l in LEVELS:
            cells.append((f"{t} {l}", crop(d1080 / f"t_{t}_{l}.png")))
    for name, label in [("20_tier_lost_flare", "tier lost (0.3 s)"), ("21_bandaging_grievous", "bandaging, grievous"),
                        ("22_bandaging_minor", "bandaging, minor"), ("23_no_bandage_refused", "H with no bandage")]:
        cells.append((label, crop(d1080 / f"{name}.png")))
    cols = 3
    rows = (len(cells) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (CROP_W + 8) + 8, rows * (CROP_H + 34) + 8 + 2 * 820), BG)
    dr = ImageDraw.Draw(sheet)
    for i, (label, im) in enumerate(cells):
        x, y = 8 + (i % cols) * (CROP_W + 8), 8 + (i // cols) * (CROP_H + 34)
        dr.text((x, y + 4), label, fill=(225, 225, 220))
        sheet.paste(im, (x, y + 24))
    y = 8 + rows * (CROP_H + 34)
    # whole frames, two per row
    frames = [(d1080, "t_major_half", "yard 1080p, Major"), (d1080, "21_bandaging_grievous", "yard 1080p, bandaging"),
              (d720, "t_minor_half", "yard 720p, Minor"), (d720, "20_tier_lost_flare", "yard 720p, tier lost")]
    fw = (sheet.width - 24) // 2
    for j, (d, name, label) in enumerate(frames):
        im = Image.open(d / f"{name}.png").convert("RGB")
        im = im.resize((fw, round(fw * im.height / im.width)))
        x, yy = 8 + (j % 2) * (fw + 8), y + (j // 2) * 820
        dr.text((x, yy), label, fill=(225, 225, 220))
        sheet.paste(im, (x, yy + 18))
    sheet = sheet.crop((0, 0, sheet.width, y + 2 * 820 + 8))
    sheet.save(out)
    print(out, sheet.size)
    return 0


if __name__ == "__main__":
    sys.exit(main())
