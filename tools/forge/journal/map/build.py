"""Draws the journal's map (M3-17): `python3 tools/forge/journal/map/build.py [--sheet <folder>]`. numpy and Pillow, no Blender, half a minute.

Writes to assets/forged/journal/:
  map_land_ink.png       the whole land, both pages, 8 bits: how much ink lies where
  map_land_reveal.png    the same page at half the size, two channels: which region of the map a stroke belongs to, and when it is drawn (1..255)
  map_places.png         every place and stone, `seen` and `told`, two channels: when a stroke is drawn (1..255) and its ink
  map.json               where everything stands (cm), which places show which region, the names' places and keys
With --sheet: the pages as they look at 1080p, and every drawing by itself, as pictures to look at.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import places
import quill
import valley

OUT = valley.ROOT / "assets" / "forged" / "journal"
ATLAS_W = 1536
GAP = 6                              # empty pixels round every drawing in the atlas
MAX_REGIONS = 127                    # REGIONS - 1 of journal_map_land.gdshader


def drawing(name: str, told: bool, ppc: float, size: float) -> dict:
    s = places.sheet(name, told, ppc, size)
    foot = (places.SPAN[2] * size * ppc, places.SPAN[3] * size * ppc)
    region, moment = s.moments({"all": 1})
    ys, xs = np.nonzero(s.ink > 0.01)
    x0, y0, x1, y1 = xs.min() - 2, ys.min() - 2, xs.max() + 3, ys.max() + 3
    if x0 < 0 or y0 < 0 or x1 > s.w or y1 > s.h:
        raise SystemExit("%s: the drawing leaves its sheet" % name)
    cut = (slice(y0, y1), slice(x0, x1))
    body = np.maximum(s.body.astype(np.float32), s.ink > 0.3)
    return {"ink": s.ink[cut], "moment": np.where(region[cut] > 0, moment[cut], 1.0), "off": (x0 - foot[0], y0 - foot[1]), "body": body, "whole": (s.w, s.h), "foot": foot}


def eight(v: np.ndarray, low: int = 0) -> np.ndarray:
    return np.clip(np.round(low + v * (255 - low)), low, 255).astype(np.uint8)


def pack(boxes: dict) -> tuple:
    """Rows of falling height. Returns the atlas' height and every box' corner."""
    x = y = GAP
    row = 0
    at = {}
    for key in sorted(boxes, key=lambda k: (-boxes[k][1], k)):
        w, h = boxes[key]
        if x + w + GAP > ATLAS_W:
            x, y, row = GAP, y + row + GAP, 0
        at[key] = (x, y)
        x += w + GAP
        row = max(row, h)
    return y + row + GAP, at


def build() -> dict:
    layout = json.loads((valley.HERE / "layout.json").read_text(encoding="utf-8"))
    ppc = float(layout["ppc"])
    land = valley.Valley(layout)
    seen, told, bodies = {}, {}, {}
    journal = {p["id"]: p for p in valley.read(valley.ROOT / "content_src" / "journal.json")["places"]}
    for key, spot in land.spots.items():
        d = drawing(spot["draws"], False, ppc, spot["size"])
        x, y = int(round(spot["at"][0] * ppc - d["foot"][0])), int(round(spot["at"][1] * ppc - d["foot"][1]))
        bodies[key] = (d["body"], x, y)
        seen[spot["draws"]] = d
        if "told" in journal.get(key, {}):
            told[key] = drawing(key, True, ppc, spot["size"])
    sheet = quill.Sheet(land.page.w, land.page.h, ppc)
    land.draw(sheet, bodies)
    # strokes that were wiped away altogether leave no region behind
    used = {sheet.strokes[i][0] for i in np.unique(sheet.sid) if i > 0}
    names = [n for n in land.regions.table if n in used]
    if len(names) > MAX_REGIONS:
        raise SystemExit("%d regions: more than the shader holds" % len(names))
    index = {n: i + 1 for i, n in enumerate(names)}
    for i, s in enumerate(sheet.strokes):
        if s is not None and s[0] not in index:
            sheet.strokes[i] = None
    region, moment = sheet.moments(index)
    boxes = {("seen", k): d["ink"].shape[::-1] for k, d in seen.items()}
    boxes.update({("told", k): d["ink"].shape[::-1] for k, d in told.items()})
    height, at = pack(boxes)
    atlas = np.zeros((height, ATLAS_W, 2), np.uint8)
    atlas[..., 0] = 255
    for (kind, name), (x, y) in at.items():
        d = (seen if kind == "seen" else told)[name]
        h, w = d["ink"].shape
        atlas[y:y + h, x:x + w, 0] = eight(d["moment"], 1)
        atlas[y:y + h, x:x + w, 1] = eight(d["ink"])

    def entry(kind: str, name: str) -> dict:
        d = (seen if kind == "seen" else told)[name]
        x, y = at[(kind, name)]
        h, w = d["ink"].shape
        return {"src": [x, y, w, h], "off": [round(d["off"][0] / ppc, 4), round(d["off"][1] / ppc, 4)]}

    spots = {}
    for key, s in land.spots.items():
        lx, ly, align, wrap = s["label"]
        e = {"id": s["draws"], "world": s["world"], "foot": [round(float(v), 4) for v in s["at"]], "seen": entry("seen", s["draws"]),
             "name": {"key": land.name_key(s["draws"]), "text": s["text"], "at": [lx, ly], "align": align, "wrap": wrap, "cm": s["name_cm"], "lines": len(s["lines"])}}
        if key in told:
            e["told"] = entry("told", key)
        spots[key] = e
    rules = [{"any": land.regions.table[n]["any"], "all": land.regions.table[n]["all"], "way": n.startswith("way_")} for n in names]
    data = {"_comment": "Written by tools/forge/journal/map/build.py; read by src/ui/journal_map.gd. Lengths in cm on the double page, src in pixels of map_places.png. regions[i] is the region with the number i + 1 of map_land_reveal.png.",
            "page_cm": layout["page_cm"], "ppc": layout["ppc"], "spots": spots, "regions": rules}
    ink8 = eight(sheet.ink)
    half = np.dstack([region, eight(moment, 1)])[::2, ::2]
    return {"data": data, "ink": ink8, "reveal": half, "atlas": atlas, "land": land, "strokes": len(sheet.strokes) - 1, "names": names}


def save(res: dict) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(res["ink"], "L").save(OUT / "map_land_ink.png", optimize=True)
    Image.fromarray(res["reveal"], "LA").save(OUT / "map_land_reveal.png", optimize=True)
    Image.fromarray(res["atlas"], "LA").save(OUT / "map_places.png", optimize=True)
    text = json.dumps(res["data"], ensure_ascii=False, separators=(",", ":"))
    text = text.replace('"spots":{', '"spots":{\n').replace('},"poi_', '},\n"poi_').replace('},"stone_', '},\n"stone_').replace('"regions":[', '\n"regions":[\n').replace('},{"any"', '},\n{"any"')
    (OUT / "map.json").write_text(text + "\n", encoding="utf-8", newline="\n")


# -- pictures to look at ------------------------------------------------------------------------------------------

def parchment(w: int, h: int, seed: int = 3) -> np.ndarray:
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w))
    for cells, amp in ((3, 1.0), (7, 0.7), (18, 0.45), (60, 0.25), (200, 0.12)):
        n = np.asarray(Image.fromarray(rng.random((max(2, cells * h // w + 1), cells + 1)).astype(np.float32)).resize((w, h), Image.Resampling.BICUBIC))
        out += (n - 0.5) * amp
    y, x = np.mgrid[0:h, 0:w]
    edge = np.minimum.reduce([x, w - x, y, h - y]) / (0.10 * h)
    fold = np.exp(-np.abs(x - w / 2) / (0.030 * w))
    v = 1.0 + 0.055 * out - 0.16 * np.exp(-edge * 2.2) - 0.20 * fold
    return np.clip(np.array([212.0, 193.0, 156.0]) * v[..., None], 0, 255)


def shown(rules: list, seen: set) -> list:
    return [(any(a in seen for a in r["any"]) if r["any"] else bool(r["all"]) and all(a in seen for a in r["all"])) for r in rules]


def picture(res: dict, seen: set, told: set, pontirol: int, high: int) -> Image.Image:
    """The double page as the shader puts it together, `high` pixels high."""
    data, ppc = res["data"], res["data"]["ppc"]
    on = np.array([False] + shown(data["regions"], seen | ({"stone_pontirol"} if pontirol >= 0 else set())))
    mask = on[res["reveal"][..., 0]].repeat(2, 0).repeat(2, 1)[: res["ink"].shape[0], : res["ink"].shape[1]]
    ink = res["ink"] / 255.0 * mask
    dr = []
    for key, s in data["spots"].items():
        if s["id"] == "stone_pontirol":
            if key != "stone_pontirol_%d" % pontirol:
                continue
            kind = "seen"
        elif s["id"] in seen:
            kind = "seen"
        elif s["id"] in told and "told" in s:
            kind = "told"
        else:
            continue
        e = s[kind]
        x, y, w, h = e["src"]
        px, py = int(round((s["foot"][0] + e["off"][0]) * ppc)), int(round((s["foot"][1] + e["off"][1]) * ppc))
        x0, y0 = max(0, -px), max(0, -py)
        x1, y1 = min(w, ink.shape[1] - px), min(h, ink.shape[0] - py)
        part = res["atlas"][y + y0:y + y1, x + x0:x + x1, 1] / 255.0
        ink[py + y0:py + y1, px + x0:px + x1] = np.maximum(ink[py + y0:py + y1, px + x0:px + x1], part)
        dr.append((s, kind))
    wide = round(high * ink.shape[1] / ink.shape[0])
    bg = parchment(wide * 2, high * 2)
    small = np.asarray(Image.fromarray(ink.astype(np.float32)).resize((wide * 2, high * 2), Image.Resampling.BOX if high * 2 <= ink.shape[0] else Image.Resampling.BICUBIC))
    rgba = quill.tint(np.clip(small, 0, 1)).astype(np.float64)
    a = rgba[..., 3:] / 255.0
    im = Image.fromarray((bg * (1 - a) + rgba[..., :3] * a).astype(np.uint8))
    d = ImageDraw.Draw(im, "RGBA")
    k = high * 2 / data["page_cm"][1]
    for s, kind in dr:
        n = s["name"]
        font = ImageFont.truetype(str(valley.FONT), n["cm"] * k)
        spot = res["land"].spots[next(q for q, v in data["spots"].items() if v is s)]
        for i, line in enumerate(spot["lines"]):
            d.text(((s["foot"][0] + n["at"][0]) * k, (s["foot"][1] + n["at"][1] + i * n["cm"] * 0.98) * k), line, font=font, fill=(34, 24, 18, 235 if kind == "seen" else 120), anchor={"l": "ls", "r": "rs", "c": "ms"}[n["align"]])
    return im.resize((wide, high), Image.Resampling.BOX)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet", type=Path)
    args = ap.parse_args()
    res = build()
    save(res)
    for name in ("map_land_ink.png", "map_land_reveal.png", "map_places.png", "map.json"):
        print("[MAP] %s %d kB" % (name, (OUT / name).stat().st_size // 1024))
    print("[MAP] done strokes=%d regions=%d places=%d atlas=%dx%d" % (res["strokes"], len(res["names"]), len(res["data"]["spots"]), res["atlas"].shape[1], res["atlas"].shape[0]))
    if args.sheet:
        args.sheet.mkdir(parents=True, exist_ok=True)
        ids = {s["id"] for s in res["data"]["spots"].values()} - {"stone_pontirol"}
        half = {"poi_arrival", "poi_inn", "poi_gate", "poi_crossroads", "poi_square", "poi_church", "poi_priest_house", "poi_baker", "poi_smith", "stone_zampa_da_gal", "stone_schena_da_mul"}
        for name, seen, told, p in (("1_start", {"poi_arrival", "poi_inn"}, set(), -1), ("2_half", half, {"poi_herbalist", "poi_plague_cave", "poi_hunter"}, 2), ("3_all_seen", ids, set(), 1),
                                    ("4_told", {"poi_arrival", "poi_inn"}, {k for k, s in res["data"]["spots"].items() if "told" in s}, -1)):
            picture(res, seen, told, p, 1050).save(args.sheet / (name + ".png"))


if __name__ == "__main__":
    main()
