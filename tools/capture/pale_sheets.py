#!/usr/bin/env python3
"""LOOK-9: measures and lays out the pictures of tools/capture/pale_detail_capture.
Usage: pale_sheets.py RAW_DIR OUT_DIR. Per view: displayed brightness (0..1, Rec.709 luma of the PNG) of the body without the
detail, of the detail with it (pixels of the body that the overlay changed), and one contact sheet per type (crops, before | after)."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

CROP = (120, 150)   # around the figure, in frame pixels


def load(p):
    return np.asarray(Image.open(p).convert("RGB"), np.float32) / 255.0


def luma(a):
    return a @ np.array([0.2126, 0.7152, 0.0722], np.float32)


def main():
    raw, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    screen = {}
    for f in sorted(raw.glob("screen_*.json")):
        screen.update(json.loads(f.read_text()))
    sheets = {}
    for label, (x, top, foot, level) in sorted(screen.items()):
        need = [raw / f"{label}_{k}.png" for k in ("none", "before", "after", "mask", "part")]
        if not all(p.exists() for p in need):
            continue
        none, before, after, mask, part = [load(p) for p in need]
        body = np.abs(mask - none).max(axis=2) > 0.04
        diff = luma(after) - luma(before)
        detail = body & (part[..., 1] - before[..., 1] > 0.12) & (part[..., 1] > part[..., 0] + 0.08)
        h = max(foot - top, 1.0)
        rect = np.zeros(body.shape, bool)
        rect[max(int(top - 0.2 * h), 0):int(foot + 0.1 * h), max(int(x - h), 0):int(x + h)] = True
        body &= rect
        detail &= rect
        rest = body & ~detail
        def med(img, m, q=50):
            return float(np.percentile(luma(img)[m], q)) if m.any() else float("nan")
        print(f"{label:28s} level={level:.2f} detail_px={int(detail.sum()):5d} detail={med(after, detail):.3f} p90={med(after, detail, 90):.3f}"
              f" (was {med(before, detail):.3f}) body={med(after, rest):.3f} around={med(none, body):.3f}"
              f" changed_px_outside_body={int(((np.abs(diff) > 0.03) & ~body).sum())}")
        ch = int(min(max(h * 1.25, 90), 540))
        cw = int(ch * CROP[0] / CROP[1])
        cx, cy = int(x), int((top + foot) / 2)
        box = (max(cx - cw // 2, 0), max(cy - ch // 2, 0))
        box = (box[0], box[1], box[0] + cw, box[1] + ch)
        pair = Image.new("RGB", (800, 500), (60, 0, 0))
        for i, k in enumerate(("before", "after")):
            pair.paste(Image.open(raw / f"{label}_{k}.png").convert("RGB").crop(box).resize((398, 498), Image.LANCZOS), (i * 402, 0))
        ImageDraw.Draw(pair).text((6, 4), f"{label}   before | after", fill=(200, 200, 120))
        kind = "veil" if "veil" in label else "_".join(label.split("_")[:2])
        sheets.setdefault(kind, []).append((label, pair))
    for kind, pairs in sheets.items():
        order = lambda p: (("lit" in p[0]) * 2 + ("windup" in p[0]) * 3, "fog" in p[0], int(p[0].rsplit("_", 1)[1][:-1]))
        pairs.sort(key=order)
        cols = 2
        rows = (len(pairs) + 1) // cols
        sheet = Image.new("RGB", (800 * cols + 8, 504 * rows), (90, 90, 40))
        for i, (_, im) in enumerate(pairs):
            sheet.paste(im, ((i % cols) * 808, (i // cols) * 504))
        sheet.save(out / f"{kind}.png")
        print("sheet", out / f"{kind}.png")


if __name__ == "__main__":
    main()
