#!/usr/bin/env python3
"""contact_sheet.py - compose all PNGs of a capture folder into one labelled sheet (Pillow).

Usage: python tools/capture/contact_sheet.py <folder> [--out sheet.png] [--cols 4] [--thumb 480]
Labels: file name, plus GPU ms / draw calls from report.json when the folder has one.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

LABEL_H = 34
PAD = 8
BACKGROUND = (24, 24, 26)
TEXT = (225, 225, 220)


def load_stats(folder: Path) -> dict[str, dict]:
    report = folder / "report.json"
    if not report.is_file():
        return {}
    try:
        data = json.loads(report.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return {s.get("file", ""): s for s in data.get("shots", []) if s.get("file")}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("folder", type=Path)
    ap.add_argument("--out", type=Path, default=None, help="default: <folder>/contact_sheet.png")
    ap.add_argument("--cols", type=int, default=4)
    ap.add_argument("--thumb", type=int, default=480, help="thumbnail width in px")
    a = ap.parse_args()

    out = a.out or (a.folder / "contact_sheet.png")
    files = sorted(p for p in a.folder.glob("*.png") if p.resolve() != out.resolve())
    if not files:
        print(f"no PNG files in {a.folder}", file=sys.stderr)
        return 1
    stats = load_stats(a.folder)
    font = ImageFont.load_default(size=15)

    tiles: list[tuple[Image.Image, str]] = []
    for p in files:
        im = Image.open(p).convert("RGB")
        h = max(1, round(a.thumb * im.height / im.width))
        label = p.name
        s = stats.get(p.name)
        if s:
            label += f"   gpu {s.get('gpu_ms', 0):.2f} ms  draws {s.get('draw_calls', 0)}  luma {s.get('mean_luma', 0):.2f}"
        tiles.append((im.resize((a.thumb, h), Image.LANCZOS), label))

    cols = max(1, min(a.cols, len(tiles)))
    rows = (len(tiles) + cols - 1) // cols
    cell_h = max(t.height for t, _ in tiles) + LABEL_H
    sheet = Image.new("RGB", (cols * (a.thumb + PAD) + PAD, rows * (cell_h + PAD) + PAD), BACKGROUND)
    draw = ImageDraw.Draw(sheet)
    for i, (tile, label) in enumerate(tiles):
        x = PAD + (i % cols) * (a.thumb + PAD)
        y = PAD + (i // cols) * (cell_h + PAD)
        sheet.paste(tile, (x, y))
        draw.text((x + 2, y + tile.height + 8), label, fill=TEXT, font=font)
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    print(f"wrote {out} ({len(tiles)} tiles)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
