#!/usr/bin/env python3
"""Tones of the hands and held things in the game's picture (P3-X3), from the shots of tools/capture/fp_tones.gd and their masks.

For every shot and every material class: mean brightness (Rec. 709 of the displayed picture, 0-255), its ratio to the surroundings (a ring of
40 px of the shot round everything the hands hold), and the share of coloured pixels (hue 8 to 65,
saturation over 0.25, value over 12 of 255). The masks may come from another run of the same staging: --masks=<dir>.
Usage: python tools/forge/fp_tones_measure.py <dir with the shots> [<second dir, printed beside it>]
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HUES = {"steel": 5.0, "wood": 120.0, "leather": 220.0, "iron": 180.0, "arm": 295.0, "other": 60.0}
RING_PX = 20              # at half size
MIN_PIXELS = 60


def hsv(a: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    a = a.astype(np.float64)
    hi, lo = a.max(2), a.min(2)
    span = np.maximum(hi - lo, 1e-6)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    hue = np.where(hi == r, ((g - b) / span) % 6.0, np.where(hi == g, (b - r) / span + 2.0, (r - g) / span + 4.0)) * 60.0
    return hue, (hi - lo) / np.maximum(hi, 1e-6), hi


def classes(mask_path: Path) -> dict[str, np.ndarray]:
    im = Image.open(mask_path).convert("RGB").reduce(2).filter(ImageFilter.MedianFilter(3))
    hue, sat, val = hsv(np.asarray(im))
    solid = (sat > 0.3) & (val > 30)
    names = list(HUES)
    dist = np.stack([np.abs((hue - HUES[n] + 180.0) % 360.0 - 180.0) for n in names])
    near = dist.argmin(0)
    return {n: solid & (near == i) for i, n in enumerate(names)}


def erode(m: np.ndarray, px: int) -> np.ndarray:
    return np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(px))) > 0


def measure(shot: Path, masks: Path | None) -> dict[str, tuple[float, float, float]]:
    pic = np.asarray(Image.open(shot).convert("RGB").reduce(2)).astype(np.float64)
    luma = pic @ np.array([0.2126, 0.7152, 0.0722])
    hue, sat, val = hsv(pic)
    parts = classes((masks or shot.parent) / (shot.stem + "_mask.png"))
    held = np.logical_or.reduce(list(parts.values()))
    wide = np.asarray(Image.fromarray((held * 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(RING_PX))) > 0
    around = float(luma[wide & ~held].mean())
    out = {"around": (around, 1.0, 0.0)}
    for name, m in parts.items():
        core = erode(m, 3)
        if core.sum() >= MIN_PIXELS:
            v = float(luma[core].mean())
            out[name] = (v, v / max(around, 0.5), 100.0 * float(((sat > 0.25) & (val > 12) & (hue > 8) & (hue < 65))[core].mean()))
    return out


def main() -> None:
    dirs = [Path(d) for d in sys.argv[1:] if not d.startswith("--")][:2]
    masks = next((Path(a[8:]) for a in sys.argv if a.startswith("--masks=")), None)
    for shot in sorted(dirs[0].glob("*.png")):
        if shot.stem.endswith("_mask"):
            continue
        rows = [measure(d / shot.name, masks) for d in dirs if (d / shot.name).exists()]
        cells = []
        for name in rows[0]:
            cells.append("%s " % name + " > ".join("%.1f (x%.1f, %.0f%%)" % r[name] if name != "around" else "%.1f" % r[name][0] for r in rows if name in r))
        print("%-24s %s" % (shot.stem, " | ".join(cells)))


if __name__ == "__main__":
    main()
