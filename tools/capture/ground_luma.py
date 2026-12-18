"""Ground luminance (mean sRGB of the lower 38% of the frame, 0..1) per PNG; optional before/after table.
Usage: python tools/capture/ground_luma.py DIR [DIR_AFTER] [--md out.md]"""
import sys, glob, os, json
from PIL import Image
import numpy as np

def luma(path):
    a = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0
    h = a.shape[0]
    g = a[int(h * 0.62):]
    return float((0.2126 * g[..., 0] + 0.7152 * g[..., 1] + 0.0722 * g[..., 2]).mean())

def table(d):
    return {os.path.basename(p)[5:-4]: luma(p) for p in sorted(glob.glob(os.path.join(d, "tour_*.png")))}

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    before = table(args[0])
    if len(args) == 1:
        print(json.dumps(before, indent=1)); sys.exit()
    after = table(args[1])
    rows = ["| shot | before | after |", "|---|---|---|"]
    for k, v in before.items():
        rows.append("| %s | %.1f%% | %.1f%% |" % (k, v * 100, after.get(k, float("nan")) * 100))
    out = "\n".join(rows)
    print(out)
    if "--md" in sys.argv:
        open(sys.argv[sys.argv.index("--md") + 1], "w").write(out + "\n")
