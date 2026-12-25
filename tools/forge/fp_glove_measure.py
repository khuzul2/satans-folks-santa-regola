#!/usr/bin/env python3
"""Colour of the player's gloves and fingertips beside the people's skin and leather, on the finished picture (P3-45).

Reads the shots of tools/capture/fp_glove_capture.gd and their `_id` twins. For every region: V (0-1), hue (degrees) and saturation of the mean
colour of its pixels, and the same of its brightest fifth (the parts the light reaches).
Usage: python tools/forge/fp_glove_measure.py <dir with the shots> [<start of the names>]
"""
from __future__ import annotations

import colorsys
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

REGIONS = {"glove": (0, 0, 1), "fingers": (1, 0, 0), "sleeve": (0, 1, 0), "face": (1, 0, 1), "hands": (1, 1, 0), "leather": (0, 1, 1)}
MIN_PIXELS = 150


def regions(path: Path) -> dict[str, np.ndarray]:
    a = np.asarray(Image.open(path).convert("RGB")).astype(np.int32)
    on = a > 60
    out = {}
    for name, bits in REGIONS.items():
        m = np.logical_and.reduce([on[..., i] == bool(bits[i]) for i in range(3)])
        out[name] = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3))) > 0
    return out


def tone(px: np.ndarray) -> str:
    h, s, v = colorsys.rgb_to_hsv(*(px.mean(0) / 255.0))
    return "V %.3f hue %3.0f sat %.3f" % (v, h * 360.0, s)


def main() -> None:
    folder = Path(sys.argv[1])
    start = sys.argv[2] if len(sys.argv) > 2 else ""
    for twin in sorted(folder.glob(start + "*_id.png")):
        stem = twin.stem[:-3]
        parts = regions(twin)
        for shot in sorted(folder.glob(stem + "*.png")):
            if shot == twin:
                continue
            pic = np.asarray(Image.open(shot).convert("RGB")).astype(np.float64)
            print(shot.stem)
            for name, m in parts.items():
                if m.sum() < MIN_PIXELS:
                    continue
                px = pic[m]
                top = px[px.max(1) >= np.percentile(px.max(1), 80)]
                print("  %-8s %s | brightest fifth %s | %d px" % (name, tone(px), tone(top), m.sum()))


if __name__ == "__main__":
    main()
