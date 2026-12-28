#!/usr/bin/env python3
"""Contact sheets for the paint filter. Writes captures/m0-08/before_after.png (per set: source albedo,
painted albedo, source normal, painted normal, labelled) and tiled_2x2.png (2x2 tiling of three sets
for a seam check) and hatch.png preview."""
import json, os, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from stored import stored  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "forged", "textures")
CAP = os.path.join(ROOT, "captures", "m0-08")
T = 256
LAB = 18


def load(p, s=T):
    return Image.open(stored(p)).convert("RGB").resize((s, s), Image.LANCZOS)


def main():
    os.makedirs(CAP, exist_ok=True)
    rep = json.load(open(os.path.join(OUT, "report.json")))
    names = [n for n in rep["sets"] if n != "tex_hatch"]
    cols = ["albedo src", "albedo painted", "normal src", "normal painted"]
    W = 4 * T + 120
    sheet = Image.new("RGB", (W, LAB + len(names) * T), (24, 24, 24))
    d = ImageDraw.Draw(sheet)
    for i, c in enumerate(cols):
        d.text((120 + i * T + 4, 3), c, fill=(255, 255, 255))
    for r, n in enumerate(names):
        s = rep["sets"][n]
        y = LAB + r * T
        d.text((4, y + 4), n, fill=(255, 255, 0))
        d.text((4, y + 18), s["material"], fill=(200, 200, 200))
        ims = [os.path.join(ROOT, s["sources"]["albedo"]), os.path.join(OUT, n, "albedo.png"),
               os.path.join(ROOT, s["sources"]["normal"]), os.path.join(OUT, n, "normal.png")]
        for c, p in enumerate(ims):
            sheet.paste(load(p), (120 + c * T, y))
    sheet.save(os.path.join(CAP, "before_after.png"))
    # tiled 2x2 seam check
    pick = ["tex_cobble", "tex_planks", "tex_mud_leaves", "tex_rock_moss", "tex_church_stone", "tex_snow"]
    S = 384
    t = Image.new("RGB", (len(pick) * S, S))
    for i, n in enumerate(pick):
        im = load(os.path.join(OUT, n, "albedo.png"), S // 2)
        for a in (0, 1):
            for b in (0, 1):
                t.paste(im, (i * S + a * S // 2, b * S // 2))
    t = t.resize((t.width, t.height))
    t.save(os.path.join(CAP, "tiled_2x2.png"))
    # tile the painted-albedo of 3 sets 2x2 full-res crop for close look
    h = Image.open(stored(os.path.join(OUT, "tex_hatch", "hatch.png")))
    ch = [h.getchannel(i).resize((384, 384)) for i in range(4)]
    hs = Image.new("L", (4 * 384, 384))
    for i, c in enumerate(ch):
        hs.paste(c, (i * 384, 0))
    hs.save(os.path.join(CAP, "hatch.png"))


if __name__ == "__main__":
    main()
