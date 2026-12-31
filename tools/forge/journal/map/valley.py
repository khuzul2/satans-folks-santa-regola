"""The land of the map: hills, cliffs, forest, water and ways, taken from the game's own data and put on the page by a hand that knows where
north is and little about measuring. What it draws belongs to regions; a region comes with the places that were seen (`Regions`)."""
from __future__ import annotations

import importlib.util
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import ImageFont

import drawings as D
import places
import quill

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
WORLD = ROOT / "content_src" / "world"
FONT = ROOT / "assets" / "ui" / "fonts" / "ebgaramond" / "EBGaramond-Italic[wght].ttf"
TREES = ("pine", "dead-tree", "gnarled-tree")
CELL = 0.1                          # cm of the fields below


def read(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def monotone(knots) -> tuple:
    """Fritsch-Carlson: a curve through the knots that never turns back. Returns (x, y, slope)."""
    k = np.asarray(knots, float)
    x, y = k[:, 0], k[:, 1]
    d = np.diff(y) / np.diff(x)
    m = np.concatenate([[d[0]], (d[:-1] + d[1:]) / 2.0, [d[-1]]])
    for i in range(len(d)):
        a, b = m[i] / d[i], m[i + 1] / d[i]
        s = a * a + b * b
        if s > 9.0:
            t = 3.0 / math.sqrt(s)
            m[i], m[i + 1] = t * a * d[i], t * b * d[i]
    return x, y, m


def follow(curve: tuple, v) -> np.ndarray:
    x, y, m = curve
    v = np.clip(np.asarray(v, float), x[0], x[-1])
    i = np.clip(np.searchsorted(x, v) - 1, 0, len(x) - 2)
    h = x[i + 1] - x[i]
    t = (v - x[i]) / h
    return (2 * t ** 3 - 3 * t ** 2 + 1) * y[i] + (t ** 3 - 2 * t ** 2 + t) * h * m[i] + (-2 * t ** 3 + 3 * t ** 2) * y[i + 1] + (t ** 3 - t ** 2) * h * m[i + 1]


class Page:
    """World metres to page centimetres and back."""

    def __init__(self, layout: dict) -> None:
        self.layout = layout
        self.w, self.h = layout["page_cm"][0] * 2.0, layout["page_cm"][1]
        self.fold = layout["page_cm"][0]
        self.cx, self.cz = monotone(layout["x_knots"]), monotone(layout["z_knots"])

    def at(self, x, z) -> np.ndarray:
        return np.stack([follow(self.cx, x), follow(self.cz, z)], -1)

    def back(self, px, py) -> tuple:
        gx, gz = np.linspace(-512, 512, 4097), np.linspace(-512, 512, 4097)
        return np.interp(px, follow(self.cx, gx), gx), np.interp(py, follow(self.cz, gz), gz)


class Regions:
    """name -> what shows it. `any`: one of these places seen is enough. `all`: every one of these must be seen."""

    def __init__(self) -> None:
        self.table: dict = {}

    def add(self, name: str, any_of=(), all_of=()) -> str:
        if name not in self.table:
            self.table[name] = {"index": len(self.table) + 1, "any": list(any_of), "all": list(all_of)}
        return name

    def index(self) -> dict:
        return {k: v["index"] for k, v in self.table.items()}


class Valley:
    def __init__(self, layout: dict, seed: int = 1564) -> None:
        self.layout = layout
        self.page = Page(layout)
        self.r = random.Random(seed)
        self.pois = {p["id"]: p for p in read(WORLD / "pois.json")["pois"]}
        self.roads = {p["id"]: p for p in read(WORLD / "roads.json")["roads"]}
        self.stones = {s["id"]: s for s in read(WORLD / "named_stones.json")["stones"]}
        self.journal = {p["id"]: p for p in read(ROOT / "content_src" / "journal.json")["places"]}
        self.names = {k: p.get("short", p["name"]) for k, p in self.journal.items()}
        self.regions = Regions()
        spec = importlib.util.spec_from_file_location("height_base", WORLD / "height_base.py")
        self.base = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.base)
        self.spots = self._spots()
        self._fields()

    # -- where things stand -----------------------------------------------------------------------------------------
    def _spots(self) -> dict:
        """Every drawing of the map: its foot on the page, its size, the box of its name."""
        out = {}
        font = ImageFont.truetype(str(FONT), 100)
        for pid, spec in self.layout["places"].items():
            p = self.pois[pid]
            out[pid] = self._spot(pid, p["x"], p["z"], spec, self.names[pid], font)
        for sid, specs in self.layout["stones"].items():
            s = self.stones[sid]
            for k, spec in enumerate(specs):
                key = sid if len(specs) == 1 else "%s_%d" % (sid, k)
                out[key] = self._spot(sid, s["places"][k]["x"], s["places"][k]["z"], spec, s["name"], font)
        return out

    def _spot(self, name: str, x: float, z: float, spec: dict, text: str, font) -> dict:
        at = self.page.at(x, z) + np.array(spec["nudge"])
        lx, ly, align, wrap = spec["label"]
        size = self.layout["stone_name_cm" if name.startswith("stone_") else "name_cm"]
        lines, cur = [], ""
        for word in text.split(" "):
            t = (cur + " " + word).strip()
            if cur and font.getlength(t) * size / 100.0 > wrap:
                lines.append(cur)
                cur = word
            else:
                cur = t
        lines.append(cur)
        wide = max(font.getlength(t) for t in lines) * size / 100.0
        x0 = at[0] + lx - (0.0 if align == "l" else wide if align == "r" else wide / 2.0)
        return {"draws": name, "world": [x, z], "at": at, "size": spec.get("size", 1.0), "text": text, "lines": lines, "name_cm": size, "label": spec["label"],
                "box": (x0, at[1] + ly - size * 0.72, x0 + wide, at[1] + ly + size * 0.22 + (len(lines) - 1) * size * 0.98)}

    def _fields(self) -> None:
        """On a raster of the page: how far a spot lies from the valley's open floor, how high the land is, how thick the forest."""
        p = self.page
        gx = np.arange(CELL / 2, p.w, CELL)
        gy = np.arange(CELL / 2, p.h, CELL)
        wx, wz = p.back(gx, gy)
        X, Z = np.meshgrid(wx, wz)
        dist = self.base.floor_distance(X, Z)
        # Where the world isn't built yet, the ways and places of game-design.md 3 keep a floor of their own.
        for path in self.layout["paths"]:
            pts = path["points"]
            for a, b in zip(pts[:-1], pts[1:]):
                dist = np.minimum(dist, self.base.seg_sd(X, Z, a[0], a[1], b[0], b[1], 14.0, 14.0))
        for pid in self.layout["places"]:
            q = self.pois[pid]
            if np.hypot(q["x"], q["z"]) > 130.0 and pid != "poi_waterfall":
                dist = np.minimum(dist, np.hypot(X - q["x"], Z - q["z"]) - 34.0)
        self.off = dist
        h = np.fromfile(WORLD / "out" / "height.r32", "<f4").reshape(1025, 1025)
        self.high = self.base.sample_bilinear(h, X, Z)
        veg = read(WORLD / "out" / "vegetation.json")
        grid = np.zeros((66, 66))
        names = veg["species"]
        stride = 6
        for cell in veg["cells"]:
            kinds = [int(k) for k in cell["d"][::stride]]
            grid[int(cell["cz"]) + 33, int(cell["cx"]) + 33] = sum(1 for k in kinds if names[k].startswith(TREES))
        ci, cj = np.floor(X / 16.0).astype(int) + 33, np.floor(Z / 16.0).astype(int) + 33
        real = grid[np.clip(cj, 0, 65), np.clip(ci, 0, 65)] / 8.0
        built = np.zeros_like(X, bool)
        for (x0, z0, x1, z1) in self.base.BUILT_RECTS:
            built |= (X >= x0) & (X < x1) & (Z >= z0) & (Z < z1)
        guess = np.clip((dist + 6.0) / 30.0, 0.0, 1.0)
        self.trees = np.where(built, np.clip(real, 0.0, 1.2), guess)

    def field(self, f: np.ndarray, x: float, y: float) -> float:
        return float(f[min(f.shape[0] - 1, max(0, int(y / CELL))), min(f.shape[1] - 1, max(0, int(x / CELL)))])

    # -- who shows what ----------------------------------------------------------------------------------------------
    def anchors(self) -> list:
        """(place, x, y, reach): a small reach counts as farther away than it is."""
        out = []
        for key, s in self.spots.items():
            if s["draws"] == "stone_pontirol":
                continue
            reach = 0.55 if key.startswith("stone_") else 0.75 if key == "poi_arrival" else 1.0
            out.append((key, float(s["at"][0]), float(s["at"][1]) - 0.3, reach))
        return out

    def owner(self, x: float, y: float, far: float = 3.1) -> tuple:
        """(region of what stands here, region of its shading). Far from everything two places must be seen before it is drawn; near the border to
        the next place a hill stays without its shading until that one has been seen too: so the edge of what is known is unfinished, not cut."""
        ds = sorted((math.hypot(x - ax, (y - ay) * 1.15) / reach, key) for key, ax, ay, reach in self._anchors)
        (d0, a), (d1, b) = ds[0], ds[1]
        pair = "+".join(sorted((a, b)))
        if d0 > far:
            self.regions.add(pair, (), (a, b))
            return pair, pair
        self.regions.add(a, (a,))
        if d1 - d0 < 1.3:
            self.regions.add(pair, (), (a, b))
            return a, pair
        return a, a

    # -- drawing -----------------------------------------------------------------------------------------------------
    def draw(self, sheet: quill.Sheet, bodies: dict) -> None:
        """`bodies`: spot -> (mask, x_px, y_px) of the drawings that will lie on top; the land stops at them."""
        self.sheet = sheet
        self._anchors = self.anchors()
        q = quill.Quill(sheet, 415)
        q.weight = 1.36
        ppc = sheet.ppc
        self.taken = np.zeros((int(self.page.h / CELL) + 1, int(self.page.w / CELL) + 1), bool)
        for key, (mask, x, y) in bodies.items():
            ys, xs = np.nonzero(mask > 0.5)
            if len(xs):
                self.taken[np.clip((ys + y) / ppc / CELL, 0, self.taken.shape[0] - 1).astype(int), np.clip((xs + x) / ppc / CELL, 0, self.taken.shape[1] - 1).astype(int)] = True
        for s in self.spots.values():
            x0, y0, x1, y1 = s["box"]
            self.taken[max(0, int((y0 - 0.04) / CELL)):int((y1 + 0.08) / CELL) + 1, max(0, int((x0 - 0.08) / CELL)):int((x1 + 0.08) / CELL) + 1] = True
        rx, ry, rr = self.layout["rose"]
        self.taken[max(0, int((ry - rr * 1.5) / CELL)):int((ry + rr * 1.1) / CELL), int((rx - rr * 1.1) / CELL):int((rx + rr * 1.1) / CELL)] = True
        ways = self._ways()
        streams = self._streams()
        self.lines = np.zeros_like(self.taken)
        for pts, wide in [(w["pts"], w["wide"]) for w in ways] + [(s["pts"], s["wide"]) for s in streams]:
            p = quill.spline(pts, 0.05)
            n = max(1, int(round((wide / 2.0 + 0.04) / CELL)))
            for px, py in p:
                i, j = int(px / CELL), int(py / CELL)
                self.lines[max(0, j - n):j + n + 1, max(0, i - n):i + n + 1] = True
        items = self._hills() + self._firs() + self._huts()
        items.sort(key=lambda it: it[0])
        for _, act in items:
            act(q)
        self._ground(q)
        for s in streams:
            q.region, q.phase = self._stream_region(s), 1.0
            for k, (part, region) in enumerate(self._cut(s["pts"], s["wide"], s["id"])):
                q.region = region
                D.water(q, part, s["wide"], 3, 0.35 if k == 0 and s["id"] == "east" else 1.0)
        for w in ways:                                                # the road goes over the water: planks, no ford
            q.region, q.phase = w["region"], 0.0
            self._clear_way(w, streams, q)
            D.road(q, w["pts"], w["wide"], w["kind"])
        self._marks(q)
        for key, (mask, x, y) in bodies.items():
            sheet.wipe_mask(mask, x, y)

    def _free(self, x0: float, y0: float, x1: float, y1: float, lines: bool = True, allow: float = 0.0) -> bool:
        a = slice(max(0, int(y0 / CELL)), max(1, int(y1 / CELL) + 1))
        b = slice(max(0, int(x0 / CELL)), max(1, int(x1 / CELL) + 1))
        t = self.taken[a, b] | (self.lines[a, b] if lines else False)
        return t.size == 0 or float(t.mean()) <= allow

    def _hits(self, x: float, y: float, w: float, h: float) -> bool:
        """Does a hump there touch a drawing, a name, a way or the water?"""
        for k in range(8):
            f = (k + 0.5) / 8.0
            half = w * 0.5 * (0.10 + 0.95 * f)
            j = min(self.taken.shape[0] - 1, max(0, int((y - h * (1.0 - f)) / CELL)))
            i0, i1 = max(0, int((x - half) / CELL)), min(self.taken.shape[1], int((x + half) / CELL) + 1)
            if self.taken[j, i0:i1].any() or self.lines[j, i0:i1].any():
                return True
        return False

    def _hills(self) -> list:
        r = self.r
        want = []
        for _ in range(14000):
            x, y = r.uniform(0.5, self.page.w - 0.5), r.uniform(1.3, self.page.h - 0.35)
            d = self.field(self.off, x, y)
            if d < 16.0:
                continue
            want.append((self.field(self.high, x, y) / 60.0 + r.gauss(0.0, 0.5), x, y, d))
        want.sort(reverse=True)
        out, kept = [], []
        for e, x, y, d in want:
            t = min(1.0, max(0.0, (d - 16.0) / 150.0))
            up = 0.80 + 0.5 * min(1.0, max(0.0, self.field(self.high, x, y) / 230.0))
            h = (0.42 + 1.15 * t ** 0.8) * up * r.choice((0.62, 0.75, 0.9, 1.0, 1.0, 1.15, 1.3, 1.6))
            h = min(h, y - r.uniform(0.35, 0.75), 2.7)
            w = h * r.uniform(0.95, 1.65) + 0.5
            wild = min(1.0, max(0.05, 0.10 + 1.0 * t + r.gauss(0.0, 0.10)))
            if h < 0.35 or x - w / 2 < 0.15 or x + w / 2 > self.page.w - 0.15:
                continue
            if self._hits(x, y, w, h):
                continue
            who = self.owner(x, y - h * 0.3)[0]
            ok = True
            for kx, ky, kw, kh, kwho in kept:
                if abs(x - kx) < 0.31 * (w + kw) and abs(y - ky) < 0.27 * (h + kh) + 0.08:
                    if ((x - kx) / (0.31 * (w + kw))) ** 2 + ((y - ky) / (0.27 * (h + kh) + 0.08)) ** 2 < 1.0:
                        ok = False
                        break
                # Hills of two regions never stand before one another: the front one would leave a bite in the other before it is drawn itself.
                if kwho != who and abs(x - kx) < 0.47 * (w + kw) and y - h < ky and ky - kh < y:
                    ok = False
                    break
            if not ok:
                continue
            if abs(x - self.page.fold) < 0.5 and r.random() < 0.6:
                continue
            kept.append((x, y, w, h, who))
            out.append((y, self._hill(x, y, w, h, wild, t)))
        self.kept = kept
        return out

    def _hill(self, x, y, w, h, wild, t):
        r = self.r
        own, shade = self.owner(x, y - h * 0.3)
        rim = min(x, self.page.w - x, y - h + 0.5, self.page.h - y + 0.9)
        bare = r.random() < (0.55 if rim < 1.0 else 0.06 + 0.10 * t)
        deep = r.choice((0.6, 0.8, 1.0, 1.0, 1.15))

        def act(q):
            q.region, q.phase = own, 2.0
            D.hill(q, x, y, w, h, wild, shade, bare, True, deep)
        return act

    def _firs(self) -> list:
        r = self.r
        out, kept = [], []
        lat = self.base
        for _ in range(16000):
            x, y = r.uniform(0.4, self.page.w - 0.4), r.uniform(1.6, self.page.h - 0.25)
            d = self.field(self.off, x, y)
            thick = self.field(self.trees, x, y)
            if d > 95.0:
                thick *= max(0.0, 1.0 - (d - 95.0) / 60.0) * 0.7
            clump = float(lat.value_noise(77, np.array([x]), np.array([y * 1.3]), 1.7)[0]) * 0.65 + float(lat.value_noise(78, np.array([x]), np.array([y]), 0.6)[0]) * 0.35
            if thick * max(0.0, (clump - 0.44) * 5.5) + 0.016 * thick < r.random():
                continue
            h = r.uniform(0.44, 0.74) * (1.0 + 0.5 * max(0.0, clump - 0.6)) * (1.0 if d < 60.0 else 0.85)
            if not self._free(x - 0.12, y - h * 0.9, x + 0.12, y, True, 0.0):
                continue
            if any(abs(x - kx) < 0.21 and abs(y - ky) < 0.12 for kx, ky, _ in kept) or any(abs(x - kx) < 0.11 and abs(y - ky) < 0.26 for kx, ky, _ in kept):
                continue
            under = {k[4] for k in self.kept if abs(x - k[0]) < k[2] * 0.5 + 0.2 and k[1] - k[3] - 0.05 < y and y - h < k[1] + 0.05}
            if len(under) > 1:
                continue
            who = under.pop() if under else self.owner(x, y)[0]
            if any(kw != who and abs(x - kx) < 0.42 and abs(y - ky) < 0.75 for kx, ky, kw in kept):
                continue
            kept.append((x, y, who))
            out.append((y, self._fir(x, y, h, clump > 0.60, who)))
        self.firs = kept
        return out

    def _fir(self, x, y, h, deep, own):
        dead = self.r.random() < 0.045

        def act(q):
            q.region, q.phase = own, 3.0
            if dead:
                D.bare_tree(q, x, y, h * 1.1, q.r.uniform(-0.2, 0.2))
            else:
                D.fir(q, x, y, h)
                if deep and q.r.random() < 0.75:                      # in the thick of it the ground is black
                    for k in range(q.r.choice((2, 3, 4))):
                        q.line([(x - 0.12 + 0.08 * k, y - 0.05 + q.r.gauss(0.0, 0.015)), (x + 0.0 + 0.08 * k, y + 0.055)], 0.030, (1.0, 1.0, 0.5), shake=0.3)
        return act

    def _huts(self) -> list:
        """The houses that have no name on the map: smaller, quicker, wherever there is room beside their true spot."""
        out = []
        for pid, p in sorted(self.pois.items()):
            if not (pid.startswith("poi_house_") or pid.startswith("poi_square_row_")):
                continue
            at = self.page.at(p["x"], p["z"])
            best = None
            for k in range(60):
                a, far = k * 2.4, 0.012 * k
                x, y = at[0] + math.cos(a) * far * 1.4, at[1] + math.sin(a) * far
                if self._free(x - 0.46, y - 0.60, x + 0.46, y + 0.04, True, 0.04):
                    best = (x, y)
                    break
            if best is None:
                continue
            self.taken[int((best[1] - 0.62) / CELL):int((best[1] + 0.06) / CELL) + 1, int((best[0] - 0.46) / CELL):int((best[0] + 0.46) / CELL) + 1] = True
            out.append((best[1], self._hut(best[0], best[1], 1 if p["x"] < 0 else -1)))
        return out

    def _hut(self, x, y, side):
        own, _ = self.owner(x, y)

        def act(q):
            q.region, q.phase = own, 1.5
            keep, q.weight = q.weight, q.weight * 0.86
            D.cottage(q, x, y, q.r.uniform(0.74, 0.88), q.r.uniform(0.54, 0.66), side, windows=0)
            q.weight = keep
        return act

    def _ways(self) -> list:
        at = self.page.at
        inside = ["poi_square", "poi_church", "poi_rectory", "poi_priest_house", "poi_smith", "poi_baker", "poi_herbalist", "poi_housekeeper"]
        north = ["poi_plague_cave", "poi_hunter", "poi_madman"]
        east = ["poi_manor", "poi_barracks", "poi_miclet_crypt"]
        every = list(self.layout["places"])
        out = []

        def way(name, pts, any_of, wide, kind):
            self.regions.add("way_" + name, any_of)
            out.append({"id": name, "pts": pts, "region": "way_" + name, "wide": wide, "kind": kind})

        south = [at(*p) for p in self.roads["south_road"]["points"]]
        g = 7                                                         # the point at z 160: up to there and to the inn's lane the first evening went
        out_of = [tuple(p) for p in south[:g + 1]] + [tuple(at(0, 118)), tuple(at(0, 103))]
        way("south", out_of, every, 0.30, "road")
        way("up", [tuple(at(0, 100)), tuple(at(0, 70)), tuple(at(1, 45)), tuple(at(0, 14))], [p for p in every if p not in ("poi_arrival", "poi_inn", "poi_gate", "poi_crossroads", "poi_waterfall") + tuple(east)], 0.28, "road")
        way("inn", [tuple(at(1, 103)), tuple(at(8, 101)), tuple(self.spots["poi_inn"]["at"] + np.array([-0.35, 0.10]))], every, 0.20, "lane")
        way("east", [tuple(at(*p)) for p in self.roads["track_se"]["points"]], ["stone_calcarot"] + east, 0.22, "lane")
        way("west", [tuple(at(-3, 198))] + [tuple(at(*p)) for p in self.roads["track_west"]["points"][1:]], ["stone_schena_da_mul"], 0.20, "lane")
        for name, who, stop in (("lane_smith", "poi_smith", (-0.45, 0.12)), ("lane_herbalist", "poi_herbalist", (0.75, 0.05)), ("lane_baker", "poi_baker", (0.15, 0.1)),
                                ("lane_housekeeper", "poi_housekeeper", (0.55, 0.1)), ("lane_church", "poi_church", (0.35, 0.05)),
                                ("lane_priest", "poi_priest_house", (0.35, 0.08)), ("lane_rectory", "poi_rectory", (-0.40, 0.08))):
            pts = [tuple(at(*p)) for p in self.roads[name]["points"]]
            pts[-1] = tuple(self.spots[who]["at"] + np.array(stop))
            if name == "lane_smith":
                pts.insert(0, tuple(at(6, 14)))
            way(name[5:], pts, [who], 0.17, "lane")
        reach = {"path_north": north, "path_hunter": ["poi_hunter"], "path_madman": ["poi_madman"], "path_manor": east, "path_barracks": ["poi_barracks"], "path_crypt": ["poi_miclet_crypt"]}
        for p in self.layout["paths"]:
            way(p["id"][5:], [tuple(at(*c)) for c in p["points"]], reach[p["id"]], 0.08, "path")
        return out

    def name_key(self, who: str) -> str:
        """As tools/validate/journal_build.gd names the texts of `places`; the stones have no text there."""
        return "JOURNAL_PLACE_" + who.removeprefix("poi_").upper() + ("_SHORT" if "short" in self.journal.get(who, {}) else "")

    def _streams(self) -> list:
        """The two gullies of height_base.py, the western one fed by the fall as in the valley itself."""
        at = self.page.at
        fall = self.spots["poi_waterfall"]["at"]
        west = [(-120, -100), (-114, -40), (-108, 40), (-112, 120), (-104, 178), (-108, 214)]
        east = [(236, -205), (206, -168), (200, -128), (168, -20), (150, 70), (154, 150), (150, 232), (162, 300), (150, 380)]
        return [{"id": "west", "pts": [(fall[0] + 0.42, fall[1] + 0.20), (fall[0] + 0.95, fall[1] + 0.42), (fall[0] + 1.35, fall[1] + 0.95)] + [tuple(at(*p)) for p in west[2:]], "wide": 0.27},
                {"id": "east", "pts": [tuple(at(*p)) for p in east], "wide": 0.34}]

    def _stream_region(self, s: dict) -> str:
        return self.owner(*s["pts"][0])[0]

    def _cut(self, pts, wide, name) -> list:
        """A stream in reaches, each with the place that lies nearest to it."""
        p = quill.spline(pts, 0.05)
        out, cur, last = [], [tuple(p[0])], None
        for a in p:
            ds = sorted((math.hypot(a[0] - ax, a[1] - ay) / reach, key) for key, ax, ay, reach in self._anchors)
            who = ds[0][1]
            if last is not None and who != last and len(cur) > 18:
                out.append((cur[::6] + [cur[-1]], last))
                cur = [cur[-1]]
                last = who
            elif last is None:
                last = who
            cur.append(tuple(a))
        out.append((cur[::6] + [cur[-1]], last))
        for _, who in out:
            self.regions.add(who, (who,))
        return out

    def _clear_way(self, w: dict, streams: list, q) -> None:
        if w["kind"] == "path":
            return
        p = quill.spline(w["pts"], 0.06)
        d = np.gradient(p, axis=0)
        n = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-9)[:, None]
        half = w["wide"] / 2.0 + 0.02
        for i in range(len(p) - 1):
            self.sheet.wipe([tuple(p[i] + n[i] * half), tuple(p[i + 1] + n[i + 1] * half), tuple(p[i + 1] - n[i + 1] * half), tuple(p[i] - n[i] * half)])
        for s in streams:
            t = quill.spline(s["pts"], 0.05)
            dd = np.hypot(p[:, None, 0] - t[None, :, 0], p[:, None, 1] - t[None, :, 1])
            i, j = np.unravel_index(int(dd.argmin()), dd.shape)
            if dd[i, j] < 0.08:                                       # planks
                for k in range(-3, 4):
                    c = p[min(max(i + k, 0), len(p) - 1)]
                    m = n[min(max(i + k, 0), len(p) - 1)]
                    q.line([tuple(c + m * half * 1.05), tuple(c - m * half * 1.05)], 0.030, shake=0.3)

    def _ground(self, q) -> None:
        """Grass, stones, a furrow: only where the page would be blank, and not everywhere."""
        r = self.r
        n = 0
        while n < 190:
            x, y = r.uniform(0.6, self.page.w - 0.6), r.uniform(3.0, self.page.h - 0.4)
            n += 1
            d = self.field(self.off, x, y)
            if d > 22.0 or not self._free(x - 0.12, y - 0.14, x + 0.12, y + 0.04, True, 0.0) or r.random() < 0.35:
                continue
            q.region, q.phase = self.owner(x, y)[0], 4.0
            if r.random() < 0.75:
                D.tuft(q, x, y, r.uniform(0.07, 0.12))
            else:
                q.line([(x - r.uniform(0.05, 0.12), y), (x + r.uniform(0.05, 0.14), y + r.gauss(0.0, 0.01))], 0.022, (0.8, 0.8, 0.3), shake=0.4)

    def _marks(self, q) -> None:
        """What a hand in a hurry leaves: a house in the wrong place, a way that led nowhere, blots, and what one would rather not have drawn."""
        r = q.r
        for m in self.layout["marks"]:
            x, y = m["at"]
            q.region = self.regions.add(m["with"], (m["with"],)) if not m["with"].startswith("way_") else m["with"]
            q.phase = 5.0
            kind = m["kind"]
            if kind == "wrong_house":
                q.edges([(x - 0.36, y), (x - 0.36, y - 0.30), (x + 0.34, y - 0.31), (x + 0.36, y)], 0.032)
                q.line([(x - 0.42, y - 0.28), (x - 0.16, y - 0.60), (x + 0.20, y - 0.62), (x + 0.42, y - 0.30)], 0.034)
                q.strike(x, y - 0.30, 1.15, 0.66, 4)
                q.line([(x - 0.62, y - 0.02), (x, y - 0.30), (x + 0.66, y - 0.62)], 0.050, (1.0, 1.0, 0.4), shake=0.8)
            elif kind == "wrong_way":
                D.road(q, [(x, y), (x + 0.6, y + 0.20), (x + 1.2, y + 0.16), (x + 1.7, y + 0.42)], 0.08, "path")
                for k in range(3):
                    cx, cy = x + 0.55 + 0.26 * k, y + 0.17
                    q.line([(cx - 0.10, cy + 0.17), (cx + 0.12, cy - 0.17)], 0.040, (1.0, 1.0, 0.6), shake=0.5)
            elif kind == "blot":
                q.blot(x, y, m["d"], m.get("drops", 6), m.get("tail"))
                if m.get("wiped"):                                    # the side of the hand went through it while it was wet
                    keep, q.pale = q.pale, 0.20
                    for k in range(7):
                        o = (k - 3) * 0.055
                        q.line([(x + 0.05, y + o * 0.7), (x + 0.5 + r.random() * 0.2, y + o - 0.05), (x + 0.8 + r.random() * 0.7, y + o - 0.16)], 0.085, (1.0, 0.7, 0.2), shake=0.4, flat=1.0, blob=0.0)
                    q.pale = keep
            elif kind == "graves":
                for k in range(m["n"]):
                    gx, gy = x + 0.21 * k + r.gauss(0.0, 0.03), y + (0.11 if k % 2 else 0.0) + r.gauss(0.0, 0.02)
                    D.cross(q, gx, gy, r.uniform(0.17, 0.24), 0.032, r.uniform(-0.25, 0.25))
            elif kind == "ravens":
                for k in range(m["n"]):
                    bx, by, s = x + r.gauss(0.0, 0.55), y + r.gauss(0.0, 0.20), r.uniform(0.10, 0.16)
                    q.line([(bx - s, by - s * 0.35), (bx - s * 0.45, by - s * 0.55), (bx, by), (bx + s * 0.5, by - s * 0.6), (bx + s, by - s * 0.3)], 0.034, (0.4, 1.1, 0.4), shake=0.2)
            elif kind == "dark":                                       # wood one doesn't look into: scratched black
                w, h = m["size"]
                for layer, ang in enumerate((82.0, 100.0)):
                    q.hatch([(x - w / 2, y), (x - w * 0.42, y - h * 0.6), (x - w * 0.1, y - h), (x + w * 0.3, y - h * 0.8), (x + w / 2, y - h * 0.1), (x + w * 0.2, y + h * 0.1)], ang, 0.075, 0.030, short=0.35, both=True)
        rx, ry, rr = self.layout["rose"]
        q.region, q.phase = self.regions.add("poi_arrival", ("poi_arrival",)), 0.5
        rose(q, rx, ry, rr)


def rose(q: quill.Quill, x: float, y: float, s: float) -> None:
    """North, so that one can hold the book the right way round."""
    for k in range(4):
        a = math.radians(45.0 + 90.0 * k)
        L = s * 0.40
        q.line([(x + math.cos(a) * s * 0.12, y + math.sin(a) * s * 0.12), (x + math.cos(a) * L, y + math.sin(a) * L)], 0.026, (1.0, 0.8, 0.3), shake=0.4)
    for k in range(4):                                                # four blades, one half of each black
        a = math.radians(-90.0 + 90.0 * k)
        L = s * (0.98 if k == 0 else 0.70)
        u, n = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
        c = np.array([x, y])
        tip, l, rt = c + u * L, c + u * s * 0.13 - n * s * 0.115, c + u * s * 0.13 + n * s * 0.115
        q.edges([tuple(c), tuple(l), tuple(tip), tuple(rt)], 0.030, over=0.02)
        q.line([tuple(c), tuple(tip)], 0.024, shake=0.3)
        q.black([tuple(c), tuple(tip), tuple(rt)], math.degrees(a) + 8.0, 0.032)
    q.line([(x + math.cos(t * math.tau / 12) * s * 0.47, y + math.sin(t * math.tau / 12) * s * 0.46) for t in range(13)], 0.024, (0.8, 1.0, 0.6), shake=0.8)
    top = y - s * 1.02                                                # the lily over the north
    q.line([(x, top + 0.02), (x, top - 0.30)], 0.040, (1.0, 1.1, 0.4), shake=0.2)
    for m in (-1, 1):
        q.line([(x, top - 0.02), (x + m * 0.10, top - 0.14), (x + m * 0.15, top - 0.10), (x + m * 0.12, top - 0.05)], 0.032, (1.0, 1.0, 0.6), shake=0.2)
    q.line([(x - 0.09, top + 0.0), (x + 0.09, top + 0.0)], 0.032, shake=0.2)
