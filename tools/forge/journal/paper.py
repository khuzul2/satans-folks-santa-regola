"""The paper of the player's journal: python3 tools/forge/journal/paper.py
Rag paper of the 1560s, made sheet by sheet on a wire mould and carried through damp, soot and tallow for a year. Four pages share one sheet of 2048 (two left hand
ones above each other on the left half, two right hand ones on the right), so that leaves can change under the writing. Writes assets/forged/textures/tex_held_page:
albedo.webp, normal.webp and surface.webp (r roughness, g how much light comes through, b how thirsty the paper is for ink)."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, map_coordinates

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent / "people"))
from noise3 import cells, fbm, value  # noqa: E402

N = 1024                                          # pixels of one page, each way
W, H = 140.0, 200.0                               # millimetres
MM = np.array([W / N, H / N])
OUT = ROOT / "assets/forged/textures/tex_held_page"


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(c: str) -> np.ndarray:
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


class Page:
    """One page as arrays; x runs from the outer edge to the gutter whichever hand it is for, y from the head down, in millimetres."""

    def __init__(self, seed: int, left: bool, twin: int) -> None:
        self.left, self.seed = left, seed
        a = (np.arange(N) + 0.5) / N
        x, self.y = np.meshgrid(a * W, a * H)
        self.x = x if left else W - x                                        # from the outer edge
        self.rng = np.random.default_rng(1000 + seed)
        self.sheet = 40.0 * twin                                             # both hands of one opening share their stains: damp goes through a book
        self.h = np.zeros((N, N), np.float32)                                # micrometres
        self.rough = np.full((N, N), 0.90, np.float32)
        self.through = np.full((N, N), 0.5, np.float32)
        self.thirst = np.full((N, N), 0.5, np.float32)
        self.col = np.zeros((N, N, 3), np.float32)

    def fbm(self, f: float, o: int = 3, own: bool = True, x=None, y=None) -> np.ndarray:
        """Noise with `f` features to the millimetre. `own` False: the same on the page that lies opposite."""
        x, y = self.x if x is None else x, self.y if y is None else y
        q = np.stack([x, y, 0 * x + (self.seed * 17.3 if own else self.sheet)], -1).reshape(-1, 3).astype(np.float32)
        return fbm(q, f, o, 11 if own else 5).reshape(N, N)

    def mix(self, c, m) -> None:
        self.col += ((rgb(c) if isinstance(c, str) else c) - self.col) * m[..., None]

    def mul(self, m) -> None:
        self.col *= m[..., None]

    # ------------------------------------------------------------------------------------------- the sheet as it left the mill

    def mill(self) -> None:
        cloud, mid, fine = self.fbm(0.045, 4), self.fbm(0.30, 4), self.fbm(2.4, 3)
        self.col[:] = rgb("#a38c63") + (rgb("#bca77d") - rgb("#a38c63")) * sm(0.25, 0.75, 0.6 * cloud + 0.4 * mid)[..., None]
        self.mul(0.94 + 0.12 * fine)
        # the wires of the mould: laid lines a millimetre apart, chain lines an inch apart with a shadow of thicker pulp along them
        bend = 0.8 * (self.fbm(0.02, 2) - 0.5)
        laid = np.sin(2 * np.pi * (self.x + bend) / 0.92)
        chain = (self.y + 1.5 * bend + 7.0 * (self.seed % 3)) % 25.5
        d = np.minimum(chain, 25.5 - chain)
        line = np.exp(-(d / 0.28) ** 2)
        beside = np.exp(-((d - 1.8) / 1.6) ** 2)
        some = 0.45 + 0.75 * sm(0.3, 0.7, cloud)
        self.h += 5.0 * laid * some - 9.0 * line + 5.0 * beside + 26.0 * (self.fbm(0.8, 4) - 0.5) + 10.0 * (fine - 0.5)
        self.through += 0.14 * laid * some + 0.28 * line - 0.10 * beside + 0.9 * (cloud - 0.5) + 0.5 * (mid - 0.5)
        self.mul(1 + 0.018 * laid * some + 0.025 * line)
        self.thirst += 0.9 * (self.fbm(1.3, 3) - 0.5)

    def fibres(self) -> None:
        """Threads of linen and hemp that were never beaten small, chaff and flecks of colour from the rags."""
        k = 2
        light, dark = (Image.new("L", (N * k, N * k), 0) for _ in range(2))
        a, b = ImageDraw.Draw(light), ImageDraw.Draw(dark)
        r = self.rng
        px = k / MM
        for i in range(2600):
            p, w, n = r.uniform(0, (W, H)), r.uniform(0, 2 * np.pi), r.integers(4, 9)
            way, turn, step = [p], r.normal(0, 0.35), r.uniform(0.18, 0.5)
            for _ in range(n):
                w += turn + r.normal(0, 0.25)
                way.append(way[-1] + step * np.array([np.cos(w), np.sin(w)]))
            pts = [tuple(q * px) for q in way]
            (a if i % 3 else b).line(pts, fill=int(r.uniform(50, 190)), width=1 if i % 9 else 2)
        for _ in range(110):                                                 # chaff
            p, w, ln = r.uniform(0, (W, H)), r.uniform(0, np.pi), r.uniform(0.3, 1.6)
            e = p + ln * np.array([np.cos(w), np.sin(w)])
            b.line([tuple(p * px), tuple(e * px)], fill=int(r.uniform(150, 255)), width=int(r.integers(2, 4)))
        get = lambda im: np.asarray(im.resize((N, N), Image.BOX), np.float32) / 255              # noqa: E731
        up, down = get(light), get(dark)
        self.h += 22.0 * gaussian_filter(up, 0.6) + 14.0 * gaussian_filter(down, 0.6)
        self.mix("#d2c096", 0.45 * up)
        self.mix("#5a4429", 0.60 * down)
        self.through -= 0.5 * down

    # ------------------------------------------------------------------------------------------- what happened to it since

    def years(self) -> None:
        x, y = self.x, self.y
        edge = np.minimum(np.minimum(x, y), H - y)
        n = self.fbm(0.10, 4)
        soot = np.exp(-(edge + 7.0 * (n - 0.45)).clip(0) / 6.5)
        self.mix("#4d3b26", 0.62 * soot)
        rim = np.exp(-(edge + 1.6 * (self.fbm(0.5, 3) - 0.5)).clip(0) / 0.9)
        self.mix("#2a1e13", 0.62 * rim)
        # damp that crept in at the tail and once from the head, a line of dirt where each tide stopped
        s = 14.0 * (self.fbm(0.035, 4, False) - 0.5) + 2.2 * (self.fbm(0.35, 3, False) - 0.5)
        for d, much in ((np.hypot((x - 4) * 0.80, (y - 206) * 1.0) - 62 + 2.2 * s, 1.0), (np.hypot((x - 20) * 0.9, (y - 212) * 1.2) - 47 + 1.6 * s, 0.7),
                        (np.hypot((x - 138) * 1.4, (y + 8) * 0.75) - 41 + 1.9 * s, 0.8)):
            self.mul(1 - 0.13 * much * sm(1.5, -9.0, d))
            self.mix("#7b5f39", 0.16 * much * sm(1.0, -14.0, d))
            tide = np.exp(-(np.where(d > 0, d / 0.45, d / 2.3)) ** 2) * (0.45 + 0.9 * sm(0.3, 0.7, self.fbm(0.16, 3, False)))
            self.mix("#5c4122", 0.50 * much * np.clip(tide, 0, 1))
            self.h += 16.0 * much * np.sin(d * 0.55) * sm(4.0, -6.0, d) * sm(-34, -10, d)            # it dried in ripples
            self.thirst += 0.22 * much * sm(1.0, -5.0, d)
        # foxing: rust-brown specks in families, each with a paler halo
        r = self.rng
        spots, halo = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
        for _ in range(9):
            c, spread, m = r.uniform((8, 8), (W - 8, H - 8)), r.uniform(4, 16), r.integers(4, 15)
            for p in c + r.normal(0, spread, (m, 2)):
                q = r.uniform(0.18, 0.85) ** 1.4
                i, j = (p / MM).astype(int)
                x0, x1, y0, y1 = max(i - 40, 0), min(i + 41, N), max(j - 30, 0), min(j + 31, N)
                if x0 >= x1 or y0 >= y1:
                    continue
                X, Y = np.meshgrid(np.arange(x0, x1) * MM[0], np.arange(y0, y1) * MM[1])
                d = np.hypot(X - p[0], Y - p[1])
                spots[y0:y1, x0:x1] = np.maximum(spots[y0:y1, x0:x1], sm(q, q * 0.45, d) * r.uniform(0.5, 1))
                halo[y0:y1, x0:x1] = np.maximum(halo[y0:y1, x0:x1], np.exp(-(d / (2.4 * q + 0.3)) ** 2) * 0.6)
        self.mix("#7a5630", 0.42 * halo)
        self.mix("#5a3517", 0.60 * spots)

    def use(self) -> None:
        """Thumbs, tallow, a corner turned down too often."""
        x, y = self.x, self.y
        r = self.rng
        thumb = np.exp(-(((x - 38) / 30) ** 2 + ((y - 193) / 15) ** 2)) + 0.75 * np.exp(-(((x - 5) / 11) ** 2 + ((y - 168) / 30) ** 2))
        grease = np.clip(thumb * (0.35 + 1.0 * self.fbm(0.22, 4)), 0, 1)
        self.mix("#4a3822", 0.50 * grease)
        self.rough -= 0.12 * grease
        self.through += 0.25 * grease
        q = self.fbm(0.9, 2)
        for cx, cy, a, much in ((r.uniform(10, 20), r.uniform(150, 166), 0.5, 0.30), (r.uniform(48, 60), r.uniform(184, 190), -0.2, 0.17)):         # a thumb, sooty and smeared
            u, v = (x - cx) * np.cos(a) + (y - cy) * np.sin(a), (y - cy) * np.cos(a) - (x - cx) * np.sin(a)
            d = np.hypot(u / 6.6, v / 9.0) + 0.5 * (self.fbm(0.3, 3) - 0.5)
            loop = np.sin(2 * np.pi * (np.hypot(u * 1.15, (v - 9.0) * 0.62) + 0.9 * self.fbm(0.18, 2) + 0.12 * q) / 0.62)
            on = sm(1.0, 0.45, d) * sm(0.40, 0.62, self.fbm(0.42, 4))
            self.mix("#33261a", much * on * (0.35 + 0.65 * sm(-0.3, 0.6, loop)))
        for _ in range(self.seed % 2):                                   # tallow: the paper goes glassy round a crust
            cx, cy, s = r.uniform(20, 120), r.uniform(18, 150), r.uniform(1.6, 3.4)
            d = np.hypot(x - cx, (y - cy) * r.uniform(0.6, 0.9)) + 2.6 * (self.fbm(0.30, 4) - 0.5)
            glass, crust = sm(1.65 * s, 1.35 * s, d), sm(s, 0.75 * s, d)
            self.mul(1 - 0.10 * glass)
            self.mix("#6e5532", 0.16 * glass)
            self.mix("#b29f76", 0.28 * crust * (0.6 + 0.6 * q))
            self.h += 110.0 * crust * (0.7 + 0.6 * q)
            self.rough -= 0.20 * glass * (1 - crust) + 0.30 * crust
            self.through += 0.35 * glass
            self.thirst -= 0.30 * glass
        # creases: the corner, a fold across the leaf, small hacks along the fore-edge
        def fold(px, py, a, wide, deep, reach=1e9):
            u, v = (x - px) * np.cos(a) + (y - py) * np.sin(a), (y - py) * np.cos(a) - (x - px) * np.sin(a)
            v = v + 0.35 * (self.fbm(0.25, 2) - 0.5)
            on = sm(reach, reach * 0.8, abs(u))
            ridge = np.exp(-(v / wide) ** 2) * on
            self.h += deep * (ridge - 0.5 * np.exp(-((v - 2 * wide) / (2 * wide)) ** 2) * on)
            self.mix("#4b3821", 0.42 * np.exp(-(v / (0.45 * wide)) ** 2) * on)
            self.mix("#cbb88f", 0.20 * np.exp(-((v + 0.9 * wide) / (0.6 * wide)) ** 2) * on)
        fold(0, H - 24, 0.86, 0.30, 70.0, 60.0)
        fold(0, H - 15, 0.70, 0.22, 40.0, 40.0)
        if self.seed % 2:
            fold(W * 0.5, r.uniform(90, 120), r.normal(0, 0.03), 0.45, 45.0)
        else:
            fold(r.uniform(60, 80), H * 0.5, np.pi / 2 + r.normal(0, 0.02), 0.40, 36.0)
        for _ in range(5):
            fold(r.uniform(-1, 3), r.uniform(20, 170), r.normal(0, 0.6), 0.18, 30.0, r.uniform(4, 11))
        # the ghost of what was written on the leaf before: ink that came through
        line = 7.6
        k, f = np.floor((y - 20) / line), ((y - 20) / line) % 1.0
        row = np.exp(-((f - 0.55) / 0.16) ** 2) * (k >= 0) * (y < H - 26)
        q = np.stack([x * 1.25, k * 3.7, 0 * x + self.seed], -1).reshape(-1, 3).astype(np.float32)
        word = sm(0.42, 0.55, value(q, 0.42, 3).reshape(N, N)) * sm(0.45, 0.62, value(q * np.array([1, 1, 1], np.float32), 1.35, 4).reshape(N, N))
        inside = sm(12, 15, x) * sm(W - 17, W - 21, x)
        self.mix("#59452a", 0.11 * gaussian_filter(row * word * inside, 1.4) * (0.4 + 0.9 * self.fbm(0.05, 2)))

    def holes(self) -> None:
        """A worm went straight through the book once, near the head."""
        for cx, cy, s in ((106.0, 31.0, 0.62), (112.0, 37.5, 0.48), (22.0, 9.0, 0.55)):
            d = np.hypot(self.x - cx, self.y - cy) + 0.16 * (self.fbm(2.0, 2, False) - 0.5)
            self.mix("#160e08", 0.92 * sm(s, s * 0.7, d))
            self.mix("#5d4526", 0.22 * np.exp(-((d - s * 1.2) / 0.3) ** 2))
            self.h -= 90.0 * sm(s, s * 0.7, d)

    def normal(self) -> np.ndarray:
        h = gaussian_filter(self.h, 0.55) / 1000.0
        gx, gy = np.gradient(h, MM[0], axis=1), np.gradient(h, MM[1], axis=0)
        n = np.stack([-1.5 * gx, 1.5 * gy, np.ones_like(gx)], -1)              # green runs up the page
        return n / np.linalg.norm(n, axis=-1, keepdims=True)


def make(seed: int, left: bool, twin: int) -> tuple:
    p = Page(seed, left, twin)
    p.mill()
    p.fibres()
    p.years()
    p.use()
    p.holes()
    s = np.stack([p.rough, p.through, p.thirst], -1).clip(0, 1)
    return p.col.clip(0, 1), p.normal() * 0.5 + 0.5, s


def run() -> None:
    sheets = [np.zeros((2 * N, 2 * N, 3), np.float32) for _ in range(3)]
    for k, (left, row) in enumerate(((True, 0), (False, 0), (True, 1), (False, 1))):
        for sheet, part in zip(sheets, make(k + 1, left, row + 1)):
            sheet[row * N:(row + 1) * N, (0 if left else N):(N if left else 2 * N)] = part
        print("page", k + 1)
    OUT.mkdir(parents=True, exist_ok=True)
    for name, a, q in (("albedo", sheets[0], 94), ("normal", sheets[1], 92), ("surface", sheets[2], 88)):
        im = Image.fromarray((a * 255 + 0.5).astype(np.uint8))
        if name == "surface":
            im = im.resize((N, N), Image.BOX)
        im.save(OUT / f"{name}.webp", quality=q, method=4)
        print(name, (OUT / f"{name}.webp").stat().st_size)


if __name__ == "__main__":
    run()
