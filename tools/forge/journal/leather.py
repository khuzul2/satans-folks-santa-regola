"""How the binding looks a hand away: dark calf gone brown at its edges, blind lines, cut leaves, thongs. Painters take the texels of one kind (`t`, arms/colour.py)."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "arms"))
sys.path.insert(0, str(HERE))
import book  # noqa: E402
from colour import cells, fbm, lerp, rgb, sm, value  # noqa: E402

TAU = 2 * np.pi


def f32(*a) -> np.ndarray:
    return np.stack([np.asarray(q, np.float32) for q in a], 1)


def on_board(P: np.ndarray) -> tuple:
    """(metres from the hinge, height over the board's inner face, metres down the board, which half)."""
    side = np.where(P[:, 0] < 0, -1.0, 1.0)
    q = book.turned(P * np.stack([side, 0 * side + 1, 0 * side + 1], 1), -book.OPEN)
    return q[:, 0] - book.HX, q[:, 1], P[:, 2], side


def calf(t, seed: int, worn: np.ndarray) -> np.ndarray:
    """The leather itself. `worn` 0..1: where hands, tables and satchel rubbed the dark off. Returns how bare it is."""
    Q = t.Q
    big, mid, fine = fbm(Q, 24, 4, seed), fbm(Q, 110, 4, seed + 1), fbm(Q, 520, 3, seed + 2)
    t.col[:] = lerp(rgb("#23170f"), rgb("#4a321e"), sm(0.25, 0.75, 0.55 * big + 0.45 * mid)[:, None]) * (0.86 + 0.28 * fine)[:, None]
    t.rough[:] = 0.60 + 0.14 * mid
    d1, d2 = cells(Q, np.full(3, 1050.0), seed + 3)                       # the grain: pores between little cushions
    cushion = sm(0.02, 0.30, d2 - d1)
    t.h += 0.000075 * cushion + 0.00028 * (mid - 0.5)
    t.mul(0.86 + 0.14 * cushion)
    # dry cracks and scratches
    e1, e2 = cells(Q + 0.0022 * (fbm(Q, 170, 3, seed + 4)[:, None] - 0.5), np.full(3, 330.0), seed + 5)
    crack = sm(0.075, 0.0, e2 - e1) * sm(0.52, 0.68, 0.7 * big + 0.3 * mid + 0.22 * worn)
    t.h -= 0.00022 * crack
    t.mul(1 - 0.55 * crack)
    bare = np.clip(sm(0.30, 0.72, worn + 0.65 * (fbm(Q, 150, 4, seed + 6) - 0.5) + 0.35 * (big - 0.5)), 0, 1)
    t.mix("#6b4a2e", 0.62 * bare)
    t.mix("#8a6a48", 0.45 * sm(0.72, 1.0, bare * (0.55 + 0.75 * fine)))
    t.rough[:] = lerp(t.rough, 0.78, bare)
    return bare


def scratches(t, x, y, seed: int, many: int, box: tuple) -> None:
    rng = np.random.default_rng(seed)
    for k in range(many):
        cx, cy, a, long_ = rng.uniform(box[0], box[1]), rng.uniform(box[2], box[3]), rng.uniform(0, np.pi), rng.uniform(0.010, 0.060)
        u, v = (x - cx) * np.cos(a) + (y - cy) * np.sin(a), -(x - cx) * np.sin(a) + (y - cy) * np.cos(a)
        v = v + rng.uniform(-3, 3) * u * u + 0.0007 * (value(t.Q, 160, seed + 40 + k) - 0.5)
        on = sm(0.00042, 0.00012, abs(v)) * sm(long_ / 2, long_ / 2 - 0.006, abs(u)) * sm(0.30, 0.55, value(t.Q, 240, seed + 80 + k))
        t.h -= 0.00012 * on
        t.mix("#7d5c3c", 0.55 * on)


def damp(t, d: np.ndarray, much: float) -> None:
    """A water stain, `d` < 0 inside: darker, with a line of dirt where it dried, a bloom of mould along it."""
    t.mul(1 - 0.30 * much * sm(0.004, -0.010, d))
    t.mix("#100b08", 0.50 * much * np.exp(-((d + 0.0006) / 0.0011) ** 2))
    t.mix("#6f6a5c", 0.30 * much * np.exp(-((d - 0.0035) / 0.0035) ** 2) * sm(0.52, 0.68, fbm(t.Q, 420, 3, 77)))


def tooling(t, u, z, on) -> None:
    """Lines pressed in with a hot iron: a frame of three fillets, a second one inside, a lattice in it with a small flower where the lines cross."""
    a, b = u - 0.0755, z
    hw, hh = 0.0580, 0.0905
    wob = 0.0004 * (value(t.Q, 70, 91) - 0.5)
    line = np.zeros(t.n, np.float32)

    def frame(w: float, h: float, thick: float) -> np.ndarray:
        d = np.maximum(abs(a) - w, abs(b) - h) + wob
        return np.exp(-(d / thick) ** 2)
    for k, thick in ((0.0, 0.00034), (0.0018, 0.00052), (0.0036, 0.00034)):
        line = np.maximum(line, frame(hw - k, hh - k, thick))
    line = np.maximum(line, frame(hw - 0.0215, hh - 0.0215, 0.00040))
    line = np.maximum(line, frame(hw - 0.0232, hh - 0.0232, 0.00034))
    inside = sm(0.0, 0.0008, np.minimum(hw - 0.0232 - abs(a), hh - 0.0232 - abs(b)))
    p, q = (a / 0.0232 + b / 0.0338), (a / 0.0232 - b / 0.0338)
    for w in (p, q):
        f = abs((w + 0.5) % 1.0 - 0.5) * 0.0190
        line = np.maximum(line, np.exp(-((f + 0.6 * wob) / 0.00036) ** 2) * inside)
    cp, cq = np.floor(p) + 0.5, np.floor(q) + 0.5                       # the middle of each lozenge
    ca, cb = (cp + cq) / 2 * 0.0232, (cp - cq) / 2 * 0.0338
    r, w = np.hypot(a - ca, b - cb), np.arctan2(b - cb, a - ca)
    petal = 0.0031 * (0.62 + 0.38 * abs(np.cos(2 * w)))
    flower = np.maximum(sm(petal, petal - 0.0005, r) * sm(0.0007, 0.0012, r), sm(0.0006, 0.0003, r)) * inside * sm(0.004, 0.006, np.minimum(hw - 0.0232 - abs(ca), hh - 0.0232 - abs(cb)))
    for sa in (-1, 1):                                                       # a stamp in each corner between the frames
        for sb in (-1, 1):
            r, w = np.hypot(a - sa * (hw - 0.0125), b - sb * (hh - 0.0125)), np.arctan2(b - sb * (hh - 0.0125), a - sa * (hw - 0.0125))
            petal = 0.0056 * (0.55 + 0.45 * abs(np.cos(2 * w)))
            flower = np.maximum(flower, sm(petal, petal - 0.0006, r) * sm(0.0010, 0.0016, r))
    faint = on * (0.35 + 0.65 * sm(0.30, 0.55, fbm(t.Q, 34, 3, 92)))           # rubbed flat in places
    t.h -= (0.00034 * line + 0.00026 * flower) * faint
    t.mul(1 - (0.46 * line + 0.34 * flower) * faint)
    t.rough[:] = lerp(t.rough, 0.50, 0.6 * faint * np.maximum(line, flower))


def board(t) -> None:
    u, v, z, side = on_board(t.P)
    Q = t.Q
    outer = sm(-0.0012, -0.0028, v)
    inset = np.minimum(book.BW + 0.0012 - u, book.BH / 2 - abs(z))
    corner = np.exp(-(np.hypot(u - book.BW, abs(z) - book.BH / 2) / 0.016) ** 2)
    middle = np.exp(-(np.hypot((u - 0.08) / 0.06, z / 0.09)) ** 4)
    worn = 0.55 * sm(0.0055, 0.0005, inset) + 0.85 * corner + 0.42 * outer * middle * fbm(Q, 26, 3, 101) + 0.35 * t.edge
    bare = calf(t, 100, worn)
    front = outer * (side < 0)                                         # the board under the reader's left hand is the front cover
    tooling(t, u, z, outer * (0.75 + 0.25 * (side < 0)))
    scratches(t, u + 0.4 * (side < 0), z, 120, 26, (0.01, 0.56, -0.09, 0.09))
    # a stain that came up from the lower fore-edge of the front, another over the back
    n = 0.030 * (fbm(Q, 32, 4, 131) - 0.5)
    damp(t, np.where(side < 0, np.hypot(u - 0.150, (z - 0.105) * 0.9) - 0.062, np.hypot((u - 0.02) * 0.7, z + 0.09) - 0.050) + n, 1.0)
    # corners worn through to the pasteboard, its layers of waste paper open like a fan
    through = sm(0.55, 0.80, corner * 1.25 + 0.55 * (fbm(Q, 260, 3, 111) - 0.5) + 0.25 * bare - 0.1)
    layer = 0.5 + 0.5 * np.sin(TAU * (v / 0.00062 + 0.7 * fbm(Q, 90, 2, 112)))
    t.col += (lerp(rgb("#4a3d2b"), rgb("#7d6d52"), (0.6 * layer + 0.4 * fbm(Q, 600, 2, 113))[:, None]) - t.col) * (0.95 * through)[:, None]
    t.h += (0.00016 * layer - 0.0004) * through
    t.rough[:] = lerp(t.rough, 0.95, through)
    t.mix("#130d09", 0.65 * np.exp(-((through - 0.35) / 0.16) ** 2) * (corner > 0.25))
    # inside, past the leather turned in, the paper pasted over the board
    paste = sm(0.0125, 0.0132, inset + 0.0015 * (fbm(Q, 120, 3, 114) - 0.5)) * sm(-0.0012, -0.0005, v)
    t.col += (lerp(rgb("#6f5d41"), rgb("#94815c"), fbm(Q, 80, 4, 115)[:, None]) - t.col) * (0.92 * paste)[:, None]
    t.rough[:] = lerp(t.rough, 0.93, paste)
    # soot and grease lie where nobody rubs, mud on the lower edge
    t.mix("#0d0a08", 0.50 * sm(0.55, 0.75, fbm(Q, 48, 4, 116)) * (1 - bare))
    t.mix("#40352a", 0.55 * sm(0.50, 0.72, fbm(Q, 210, 4, 117) + 0.25 * sm(0.085, 0.105, z)) * sm(0.055, 0.105, z) * (1 - 0.6 * front))
    t.mul(0.45 + 0.55 * sm(0.1, 0.8, t.ao))


def spine(t) -> None:
    P, Q, z = t.P, t.Q, t.P[:, 2]
    band = sum(np.exp(-((z - b) / 0.0030) ** 2) for b in book.BANDS)
    end = sm(0.0100, 0.0010, book.BH / 2 - abs(z))
    back = sm(-0.0045, -0.0085, P[:, 1])
    bare = calf(t, 100, 0.75 * band * back + 0.85 * end + 0.22 * back * fbm(Q, 40, 3, 215))
    foot = sum(np.exp(-((abs(z - b) - 0.0062) / 0.0009) ** 2) for b in book.BANDS)
    t.mix("#0c0907", 0.70 * foot)                                      # dirt at the foot of the bands
    t.h -= 0.00020 * foot
    joint = np.exp(-((abs(P[:, 0]) - book.HX - 0.0022) / 0.0016) ** 2)
    split = joint * sm(0.46, 0.60, fbm(Q, 70, 3, 211))
    t.h -= 0.0003 * split
    t.mix("#7a5a3b", 0.45 * joint * (1 - split))
    t.mix("#100b08", 0.70 * split * sm(0.4, 0.6, fbm(Q, 380, 2, 212)))
    # the leather at the head was pulled off the shelf once too often: torn, the lining shows
    torn = sm(0.0060, 0.0030, book.BH / 2 + z + 0.0060 * (fbm(Q, 140, 3, 213) - 0.5) + 0.004 * sm(0.0, 0.014, abs(P[:, 0] - 0.005)))
    t.mix("#8d7c5e", 0.65 * torn)
    t.rough[:] = lerp(t.rough, 0.95, torn)
    t.mix("#2e241a", 0.35 * bare * sm(0.5, 0.7, fbm(Q, 300, 3, 214)))
    t.mul(1 - 0.78 * sm(book.HX - 0.0002, book.HX + 0.0012, abs(P[:, 0])) * sm(-0.0088, -0.0060, P[:, 1]))          # no hand gets into the joint: it stays black
    t.mul(0.45 + 0.55 * sm(0.1, 0.8, t.ao))


def leaves(t, share: np.ndarray, along: np.ndarray, sheets: float = 74.0) -> None:
    """The cut edges of the leaves: `share` from the board up, `along` metres along them."""
    Q = t.Q
    a = f32(along * 26, share * 3.1, 0 * along + t.N[:, 0] * 2)
    k = share * sheets + 1.6 * (fbm(a, 1.0, 3, 301) - 0.5) + 0.5 * (value(f32(along * 260, share * 20, 0 * share), 1.0, 302) - 0.5)
    n, f = np.floor(k), k % 1.0
    tone = value(f32(n, 0 * n, 0 * n), 0.77, 303)
    gap = np.exp(-((np.minimum(f, 1 - f)) / 0.16) ** 2)
    wide = value(f32(n, 0 * n + 3, along * 14), 0.61, 304)
    t.col[:] = lerp(rgb("#7a6545"), rgb("#b8a27a"), (0.55 * tone + 0.45 * fbm(Q, 130, 3, 305))[:, None])
    t.mul(1 - gap * (0.30 + 0.62 * sm(0.45, 0.8, wide)))
    t.h += -0.00042 * gap * (0.4 + wide) + 0.00030 * (tone - 0.5)
    gathering = np.exp(-((((k / 12.0) % 1.0) - 0.5) / 0.045) ** 2)            # between the gatherings the dirt got in deeper
    t.mul(1 - 0.45 * gathering)
    dirt = sm(0.42, 0.72, fbm(Q, 36, 4, 306))
    t.mix("#2c2116", 0.55 * dirt)
    t.mix("#21180f", 0.40 * sm(0.80, 1.0, share) * dirt)                       # thumbs
    wet = sm(0.004, -0.008, np.hypot(np.where(t.P[:, 0] < 0, t.P[:, 0] + 0.14, t.P[:, 0] - 0.16), t.P[:, 2] - 0.1) - 0.055 + 0.03 * (fbm(Q, 40, 3, 307) - 0.5))
    t.mul(1 - 0.26 * wet)
    t.rough[:] = 0.94
    t.mul(0.40 + 0.60 * sm(0.05, 0.7, t.ao))


def edge(t) -> None:
    leaves(t, t.a, t.b)


def lip(t) -> None:
    Q = t.Q
    t.col[:] = lerp(rgb("#86704c"), rgb("#bda880"), fbm(Q, 90, 4, 321)[:, None]) * (0.85 + 0.3 * fbm(Q, 600, 2, 322))[:, None]
    t.mix("#33261a", 0.50 * sm(0.45, 0.7, fbm(Q, 60, 4, 323)) + 0.35 * t.edge)
    t.rough[:] = 0.94
    t.mul(0.30 + 0.70 * sm(0.1, 0.8, t.ao))


def folds(t) -> None:
    """The backs of the gatherings, their glue brown and cracked."""
    x = t.P[:, 0]
    f = abs(((x / 0.0048) % 1.0) - 0.5) * 2
    t.col[:] = lerp(rgb("#4b3a25"), rgb("#8b7650"), (0.6 * sm(0.0, 0.7, f) + 0.4 * fbm(t.Q, 300, 3, 331))[:, None])
    t.h += 0.0005 * sm(0.0, 0.6, f)
    t.mul(1 - 0.65 * sm(0.30, 0.0, f))
    t.mix("#2a1c10", 0.55 * sm(0.45, 0.65, fbm(t.Q, 120, 3, 332)))
    t.rough[:] = 0.9
    t.mul(0.35 + 0.65 * sm(0.1, 0.8, t.ao))


def thread(t) -> None:
    """A headband of linen thread, once blue and white, sewn over a cord."""
    k = (t.P[:, 0] + 0.35 * t.P[:, 1]) / 0.00115
    n, f = np.floor(k), abs((k % 1.0) - 0.5) * 2
    two = np.where((n // 3) % 2 > 0, 1.0, 0.0)
    t.col[:] = lerp(rgb("#7a6b4e"), rgb("#39403f"), two[:, None]) * (0.8 + 0.4 * value(f32(n, 0 * n, 0 * n), 0.7, 341))[:, None]
    t.h += 0.0003 * np.sqrt(np.clip(1 - f ** 2, 0, 1))
    t.mul(1 - 0.6 * sm(0.72, 1.0, f))
    t.mix("#241b12", 0.45 * sm(0.4, 0.65, fbm(t.Q, 160, 3, 342)))
    t.rough[:] = 0.92
    t.mul(0.35 + 0.65 * sm(0.1, 0.8, t.ao))


def tie(t) -> None:
    calf(t, 400, 0.45 + 0.9 * t.edge)
    crease = sm(0.10, 0.0, abs(value(f32(t.b * 380, t.a, 0 * t.a), 1.0, 401) - 0.5)) * sm(0.45, 0.6, value(t.Q, 160, 402))
    t.h -= 0.00016 * crease
    t.mul(1 - 0.35 * crease)
    t.mul(0.55 + 0.45 * sm(0.1, 0.8, t.ao))


PAINT = {"board": board, "spine": spine, "edge": edge, "lip": lip, "folds": folds, "thread": thread, "tie": tie}
