"""The journal's small pictures, in the same hand as the map: `python3 tools/forge/journal/map/marks.py [--sheet <picture>]`.

Writes assets/forged/journal/mark_<name>.png (brown-black ink on nothing, 100 pixels to the centimetre) and marks.json with their sizes:
six black suns, each drawn worse than the one before; the cross of the dead; a divider; the mouth of the cave; and one picture for each of
the five Truths: a folded page (names), a three-link chain (chain), a jug (dose), a bird's foot in wax (letters), an open mouth (voices)."""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import drawings as D
import places
import quill

OUT = Path(__file__).resolve().parents[4] / "assets" / "forged" / "journal"
PPC = 100.0


def ring(x, y, rx, ry, n=16, a0=0.0, a1=math.tau, wob=0.0, r=None) -> list:
    return [(x + math.cos(a0 + (a1 - a0) * k / n) * rx * (1.0 + (r.gauss(0.0, wob) if r else 0.0)), y + math.sin(a0 + (a1 - a0) * k / n) * ry * (1.0 + (r.gauss(0.0, wob) if r else 0.0))) for k in range(n + 1)]


def sun(level: int):
    def draw(q: quill.Quill) -> None:
        r = q.r
        x, y = 1.5, 1.5
        worse = (level - 1) / 5.0
        body = 0.44 + 0.07 * worse + 0.02 * r.random()
        n = (8, 9, 10, 12, 13, 15)[level - 1]
        turn = r.uniform(0.0, 0.5)
        for k in range(n):                                            # rays: a straight blade, then a flame, as the woodcuts have them
            a = turn + math.tau * (k + r.gauss(0.0, 0.03 + 0.10 * worse)) / n
            u, v = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
            far = body + (0.36 + 0.34 * worse) * r.uniform(1.0 - 0.10 - 0.25 * worse, 1.05 + 0.18 * worse)
            c = np.array([x, y])
            wide = 0.085 * (1.0 + 0.3 * worse)
            if k % 2 == 0:
                tip = c + u * far
                l, rt = c + u * (body + 0.05) - v * wide, c + u * (body + 0.05) + v * wide
                q.line([tuple(l), tuple((l + tip) / 2), tuple(tip)], 0.036, (0.8, 1.0, 0.6), shake=0.5)
                q.line([tuple(tip), tuple((rt + tip) / 2), tuple(rt)], 0.044, (0.7, 1.0, 0.9), shake=0.5)
                q.black([tuple(l * 0.35 + rt * 0.65), tuple(tip), tuple(rt)], math.degrees(a), 0.034)
                if level >= 4:
                    q.black([tuple(l), tuple(tip), tuple(rt)], math.degrees(a), 0.040)
            else:
                pts = [c + u * (body + 0.06 + (far - body - 0.06) * f) + v * math.sin(f * 6.6) * 0.050 for f in (0.0, 0.25, 0.5, 0.75, 1.0)]
                q.line([tuple(p) for p in pts], 0.062 + 0.02 * worse, (1.2, 0.95, 0.15), shake=0.6, flat=0.4)
        q.line(ring(x, y, body, body, 14, 0.4, 0.4 + math.tau * 1.04, 0.015 + 0.03 * worse, r), 0.050, shake=0.7)
        turns = 5 + int(3 * worse)                                    # the black: round and round, then across
        for layer in range(2 + (level >= 3) + (level >= 5)):
            s = [(x + math.cos(t) * body * (0.96 - 0.92 * t / (turns * math.tau)), y + math.sin(t) * body * (0.96 - 0.92 * t / (turns * math.tau))) for t in np.arange(0.0, turns * math.tau, 0.55)]
            q.line([(px + r.gauss(0, 0.008), py + r.gauss(0, 0.008)) for px, py in s], 0.082, (1.0, 1.05, 1.0), shake=0.4, flat=0.7)
        q.hatch(ring(x, y, body * 0.97, body * 0.97, 18), 62.0 + 9.0 * level, 0.060, 0.050, short=0.05, both=True)
        if level >= 3:                                                # he goes over it again
            q.line(ring(x + 0.015, y - 0.01, body * 1.05, body * 1.04, 14, 2.0, 2.0 + math.tau * 0.8, 0.03, r), 0.040, shake=1.0)
        if level >= 4:
            for _ in range(4 + 5 * (level - 3)):                      # and out over the edge
                a = r.uniform(0.0, math.tau)
                b = a + r.uniform(1.6, 3.6)
                p0, p1 = (x + math.cos(a) * body * 1.02, y + math.sin(a) * body * 1.02), (x + math.cos(b) * body * r.uniform(1.0, 1.35), y + math.sin(b) * body * r.uniform(1.0, 1.35))
                q.line([p0, ((p0[0] + p1[0]) / 2 + r.gauss(0, 0.05), (p0[1] + p1[1]) / 2 + r.gauss(0, 0.05)), p1], 0.040, (0.9, 1.0, 0.3), shake=0.9)
        if level >= 5:
            q.blot(x + 0.62, y + 0.70, 0.16, 5, (62.0, 0.22))
            q.hatch(ring(x, y, body * 1.12, body * 1.12, 18), 12.0, 0.085, 0.045, short=0.30, both=True)
        if level == 6:
            q.hatch(ring(x, y, body * 1.45, body * 1.38, 18), 118.0, 0.10, 0.044, short=0.45, both=True)
            q.hatch(ring(x, y, body * 1.30, body * 1.42, 18), 38.0, 0.11, 0.042, short=0.45, both=True)
            q.blot(x - 0.80, y - 0.62, 0.11, 6)
            q.line([(x - 0.35, y + 0.42), (x - 0.40, y + 0.86), (x - 0.37, y + 1.22)], 0.060, (1.0, 0.8, 0.7), shake=0.4, flat=1.0)      # it runs
            q.dot(x - 0.37, y + 1.24, 0.085)
    return draw


def dead(q: quill.Quill) -> None:
    q.line([(0.50, 0.12), (0.515, 0.55), (0.49, 1.10)], 0.085, (1.0, 1.0, 0.8), shake=0.6, flat=0.5)
    q.line([(0.20, 0.42), (0.52, 0.405), (0.82, 0.43)], 0.080, (0.9, 1.0, 0.8), shake=0.6, flat=0.5)
    q.line([(0.22, 1.12), (0.50, 1.02), (0.80, 1.13)], 0.040, (0.4, 1.0, 0.4), shake=0.5)
    q.line([(0.32, 1.17), (0.62, 1.16)], 0.028, (0.5, 0.9, 0.3), shake=0.4)


def divider(q: quill.Quill) -> None:
    """A bramble laid across the page."""
    r = q.r
    y = 0.42
    pts = [(0.15 + 0.62 * k, y + 0.055 * math.sin(k * 1.35) + r.gauss(0.0, 0.012)) for k in range(13)]
    q.line(pts, 0.050, (0.3, 1.0, 0.3), shake=1.0)
    p = quill.spline(pts, 0.02)
    for k in range(17):
        f = 0.05 + 0.90 * (k + r.uniform(0.2, 0.8)) / 17
        i = int(f * (len(p) - 1))
        s = -1.0 if k % 2 else 1.0
        q.line([(p[i][0], p[i][1]), (p[i][0] + 0.035, p[i][1] + s * 0.06), (p[i][0] + 0.02, p[i][1] + s * 0.13)], 0.034, (1.2, 0.8, 0.15), shake=0.2)
    for f, s in ((0.16, -1), (0.33, 1), (0.50, -1), (0.67, 1), (0.84, -1)):
        i = int(f * (len(p) - 1))
        a, b = p[i][0], p[i][1]
        leaf = [(a, b), (a + 0.05, b + s * 0.15), (a + 0.17, b + s * 0.24), (a + 0.32, b + s * 0.27), (a + 0.24, b + s * 0.14), (a + 0.12, b + s * 0.04), (a, b)]
        q.line(leaf, 0.034, shake=0.4)
        q.line([(a, b), (a + 0.15, b + s * 0.13), (a + 0.28, b + s * 0.24)], 0.024, shake=0.3)
        q.hatch(leaf[:4], 20.0 * s, 0.045, 0.022)


def cave(q: quill.Quill) -> None:
    q.shift = (2.0, 2.45)
    q.weight = 1.35
    places.cave(q)


def wax(q: quill.Quill) -> None:
    """A seal with a bird's foot in it."""
    r = q.r
    x, y = 1.6, 1.5
    q.line(ring(x, y, 1.12, 1.04, 13, 0.6, 0.6 + math.tau, 0.045, r), 0.070, shake=0.8)
    q.line(ring(x - 0.01, y, 0.84, 0.80, 15, 2.2, 2.2 + math.tau * 0.97, 0.012, r), 0.046, shake=0.7)
    for f in np.arange(0.0, 1.0, 0.026):                              # the rim, dark on its lower right side
        a = -0.75 + f * 2.9
        s = math.sin(math.pi * f)
        q.line([(x + math.cos(a) * 0.86, y + math.sin(a) * 0.82), (x + math.cos(a + 0.05) * (0.92 + 0.16 * s), y + math.sin(a + 0.05) * (0.88 + 0.13 * s))], 0.034, (1.0, 1.0, 0.5), shake=0.3)
    for f in np.arange(0.0, 1.0, 0.045):                              # and inside, where the stamp went in, on the upper left
        a = 2.45 + f * 2.2
        q.line([(x + math.cos(a) * 0.82, y + math.sin(a) * 0.78), (x + math.cos(a) * (0.82 - 0.17 * math.sin(math.pi * f)), y + math.sin(a) * (0.78 - 0.17 * math.sin(math.pi * f)))], 0.030, (1.0, 0.9, 0.3), shake=0.3)
    heel = (x + 0.02, y + 0.22)
    for tip, bend, w in (((x - 0.50, y - 0.34), -0.05, 0.105), ((x + 0.03, y - 0.60), 0.03, 0.115), ((x + 0.53, y - 0.30), 0.06, 0.105), ((x - 0.05, y + 0.62), 0.03, 0.090)):
        mid = ((heel[0] + tip[0]) / 2 + bend, (heel[1] + tip[1]) / 2)
        for o in (-0.018, 0.018):
            q.line([(heel[0] + o, heel[1]), (mid[0] + o, mid[1]), tip], w, (1.1, 0.9, 0.55), shake=0.5, flat=0.7)
        d = math.atan2(tip[1] - mid[1], tip[0] - mid[0])
        for f in (0.35, 0.65):                                        # the joints
            q.dot(heel[0] + (tip[0] - heel[0]) * f + bend * 0.8, heel[1] + (tip[1] - heel[1]) * f, 0.125)
        q.line([tip, (tip[0] + math.cos(d) * 0.10, tip[1] + math.sin(d) * 0.10), (tip[0] + math.cos(d + 0.5) * 0.20, tip[1] + math.sin(d + 0.5) * 0.20)], 0.062, (1.0, 0.8, 0.1), shake=0.2, flat=0.5)
    q.dot(heel[0], heel[1], 0.20)
    q.line([(x + 0.96, y + 0.56), (x + 1.16, y + 0.86), (x + 1.10, y + 1.10), (x + 0.94, y + 1.02), (x + 0.80, y + 0.74)], 0.052, shake=0.5)      # the wax ran
    q.hatch([(x + 0.96, y + 0.66), (x + 1.13, y + 0.88), (x + 1.08, y + 1.06), (x + 0.98, y + 1.0)], 70.0, 0.05, 0.026)


def link(q: quill.Quill, x: float, y: float, a: float, long: float, wide: float, thick: float) -> None:
    """One forged link, seen from the side: two rings, the iron between them dark below."""
    c, s = math.cos(a), math.sin(a)

    def oval(rx, ry, a0=0.0, a1=math.tau, n=22):
        out = []
        for k in range(n + 1):
            t = a0 + (a1 - a0) * k / n
            ex = math.copysign(abs(math.cos(t)) ** 0.75, math.cos(t)) * rx
            ey = math.copysign(abs(math.sin(t)) ** 0.75, math.sin(t)) * ry
            out.append((x + ex * c - ey * s, y + ex * s + ey * c))
        return out

    outer, inner = oval(long, wide), oval(long - thick, wide - thick)
    im = [(px + q.shift[0], py + q.shift[1]) for px, py in outer] + [(px + q.shift[0], py + q.shift[1]) for px, py in inner[::-1]]
    q.s.wipe(im)
    q.line(outer, 0.052, shake=0.6)
    q.line(inner, 0.044, shake=0.6)
    n = 58
    for k in range(n):                                                # hatching across the iron, on the side away from the light
        t = math.tau * (k + q.r.uniform(-0.2, 0.2)) / n
        o, i = oval(long - 0.01, wide - 0.01, t, t + 0.01, 1)[0], oval(long - thick, wide - thick, t, t + 0.01, 1)[0]
        lit = (o[0] - x) * 0.55 + (o[1] - y) * 0.85
        f = 0.90 if lit > 0.12 * long else 0.45 if lit > -0.10 * long else 0.0
        if f > 0.0:
            q.line([o, (o[0] + (i[0] - o[0]) * f * 0.5, o[1] + (i[1] - o[1]) * f * 0.5), (o[0] + (i[0] - o[0]) * f, o[1] + (i[1] - o[1]) * f)], 0.032, (1.0, 1.0, 0.5), shake=0.3, blob=0.02)


def chain(q: quill.Quill) -> None:
    link(q, 0.98, 0.95, 0.52, 0.74, 0.42, 0.17)
    link(q, 2.72, 2.02, 0.62, 0.74, 0.42, 0.17)
    # the middle one stands on edge and goes through both
    a = 0.56
    c, s = math.cos(a), math.sin(a)
    x, y = 1.85, 1.49
    bar = [(x + px * c - py * s, y + px * s + py * c) for px, py in ((-0.66, -0.095), (-0.72, 0.0), (-0.66, 0.095), (0.66, 0.095), (0.72, 0.0), (0.66, -0.095))]
    q.s.wipe(bar)
    q.line(bar + [bar[0]], 0.050, shake=0.4)
    q.hatch([(x + px * c - py * s, y + px * s + py * c) for px, py in ((-0.62, 0.0), (0.62, 0.0), (0.64, 0.09), (-0.64, 0.09))], math.degrees(a) + 80.0, 0.050, 0.030)
    q.line([(x - 0.55 * c + 0.02, y - 0.55 * s + 0.0), (x + 0.5 * c, y + 0.5 * s)], 0.024, shake=0.4)
    for px, py, w in ((3.45, 2.72, 0.22), (3.62, 2.60, 0.14), (0.25, 0.42, 0.12)):       # filings
        q.tick(px, py, q.r.uniform(20, 70), w, 0.030)


def jug(q: quill.Quill) -> None:
    x = 1.35
    left = [(x - 0.30, 0.42), (x - 0.27, 0.72), (x - 0.42, 1.00), (x - 0.72, 1.42), (x - 0.74, 1.92), (x - 0.50, 2.42), (x - 0.42, 2.52)]
    right = [(x + 0.32, 0.42), (x + 0.28, 0.72), (x + 0.44, 1.00), (x + 0.75, 1.42), (x + 0.76, 1.92), (x + 0.52, 2.42), (x + 0.44, 2.52)]
    handle = [(x + 0.31, 0.60), (x + 0.72, 0.50), (x + 1.04, 0.82), (x + 1.02, 1.24), (x + 0.72, 1.46)]
    inner = [(x + 0.33, 0.74), (x + 0.66, 0.66), (x + 0.87, 0.88), (x + 0.86, 1.14), (x + 0.64, 1.30)]
    q.line(handle, 0.052, shake=0.6)
    q.line(inner, 0.042, shake=0.6)
    for k in range(13):
        f = k / 12.0
        a, b = quill.spline(handle, 0.02), quill.spline(inner, 0.02)
        p, s = a[int(f * (len(a) - 1))], b[int(f * (len(b) - 1))]
        if f > 0.25:
            q.line([tuple(p), tuple(p + (s - p) * 0.75)], 0.030, (1.0, 1.0, 0.5), shake=0.3)
    q.s.wipe(quill.spline(left, 0.05).tolist() + quill.spline(right, 0.05).tolist()[::-1])
    q.line(left, 0.050, (0.8, 1.0, 0.9), shake=0.8)
    q.line(right, 0.066, (0.9, 1.1, 0.9), shake=0.8)
    q.line([(x - 0.44, 2.52), (x, 2.60), (x + 0.46, 2.52)], 0.052, shake=0.5)
    lip = [(x - 0.40, 0.36), (x - 0.10, 0.27), (x + 0.30, 0.28), (x + 0.37, 0.36), (x + 0.10, 0.46), (x - 0.26, 0.46), (x - 0.50, 0.32), (x - 0.40, 0.36)]
    q.s.wipe(lip)
    q.black([(x - 0.33, 0.37), (x - 0.08, 0.31), (x + 0.24, 0.32), (x + 0.30, 0.37), (x + 0.08, 0.42), (x - 0.22, 0.42)], 4.0, 0.044)
    q.line(lip, 0.046, shake=0.3)
    for y0, bow in ((0.76, 0.035), (0.84, 0.035)):                    # the potter's grooves
        q.line([(x - 0.27, y0), (x, y0 + bow), (x + 0.29, y0)], 0.030, shake=0.4)
    # the dark side follows the belly
    r = quill.spline(right, 0.02)
    for k in range(13):
        top, low = int((0.16 + 0.010 * k) * (len(r) - 1)), int((0.97 - 0.022 * k) * (len(r) - 1))
        run = r[top:low:8].copy()
        run[:, 0] = x + (run[:, 0] - x) * (0.95 - 0.055 * k)
        if len(run) > 3:
            cut = q.r.uniform(0.0, 0.35 if k > 5 else 0.12)
            i0, i1 = int(len(run) * cut), int(len(run) * (1.0 - q.r.uniform(0.0, 0.10 + 0.03 * k)))
            if i1 - i0 > 3:
                q.line(run[i0:i1], 0.040 - 0.0012 * k, (0.8, 1.0, 0.4), shake=0.7)
    q.hatch([(x + 0.30, 1.30), (x + 0.70, 1.46), (x + 0.72, 1.92), (x + 0.48, 2.40), (x + 0.20, 2.42)], 18.0, 0.080, 0.030, short=0.25)
    for a, b in ((1.32, 0.18), (1.62, 0.26), (1.98, 0.16)):
        q.line([(x - 0.60, a), (x - 0.58, a + b)], 0.026, (0.5, 0.9, 0.3), shake=0.5)
    q.line([(x - 0.95, 2.60), (x, 2.68), (x + 1.10, 2.58)], 0.040, (0.3, 1.0, 0.3), shake=0.9)
    q.hatch([(x + 0.20, 2.62), (x + 1.20, 2.58), (x + 1.35, 2.72), (x + 0.40, 2.76)], 4.0, 0.045, 0.030, short=0.4)
    q.line([(x - 0.50, 0.36), (x - 0.53, 0.60), (x - 0.51, 0.78)], 0.036, (0.9, 0.8, 0.6), shake=0.3)      # what ran over the lip
    q.dot(x - 0.51, 0.85, 0.07)


def page(q: quill.Quill) -> None:
    """Cut out along one side, folded in four, unfolded again."""
    r = q.r
    a, b, c, d = (0.42, 0.52), (2.62, 0.30), (2.86, 2.72), (0.60, 2.92)
    cut = [a]
    for f, o in ((0.30, 0.0), (0.315, 0.045), (0.62, 0.035), (0.635, -0.02), (0.86, -0.02)):      # one long cut, the blade set on again twice
        cut.append((a[0] + (d[0] - a[0]) * f + o, a[1] + (d[1] - a[1]) * f))
    for p0, p1 in zip(cut, cut[1:] + [d]):
        q.line([p0, p1], 0.040, (1.0, 1.0, 1.0), shake=0.25)
    q.edges([a, b, c, d], 0.050, skip=(3,), over=0.02)

    def on(u, v):
        t = (a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u)
        s = (d[0] + (c[0] - d[0]) * u, d[1] + (c[1] - d[1]) * u)
        return (t[0] + (s[0] - t[0]) * v, t[1] + (s[1] - t[1]) * v)

    q.line([on(0.51, 0.0), on(0.495, 0.5), on(0.51, 1.0)], 0.032, shake=0.6)
    q.line([on(0.0, 0.49), on(0.5, 0.505), on(1.0, 0.49)], 0.032, shake=0.6)
    q.hatch([on(0.51, 0.0), on(0.565, 0.0), on(0.55, 0.49), on(0.50, 0.49)], 88.0, 0.052, 0.026, short=0.25)
    q.hatch([on(0.51, 0.51), on(1.0, 0.50), on(1.0, 0.565), on(0.52, 0.55)], 2.0, 0.052, 0.026, short=0.25)
    q.hatch([on(0.91, 0.60), on(1.0, 0.58), on(1.0, 1.0), on(0.93, 1.0)], 86.0, 0.055, 0.026, short=0.25)
    for col in (0, 1):                                                # names, one under the other, each with a small cross
        for k in range(8):
            v = 0.085 + 0.100 * k + (0.125 if k > 3 else 0.0)
            u = 0.10 + 0.54 * col
            end = u + (r.uniform(0.18, 0.32) if col == 0 else r.uniform(0.13, 0.24))
            pts, t, n = [], u, 0
            while t < end:
                p = on(t, v)
                pts.append((p[0], p[1] + (0.030 if n % 2 else -0.022) * r.uniform(0.5, 1.3)))
                t += r.uniform(0.012, 0.024)
                n += 1
            q.line(pts, 0.027, (1.0, 1.0, 0.7), shake=0.1, blob=0.04)
            p = on(u - 0.045, v)
            q.line([(p[0], p[1] - 0.055), (p[0], p[1] + 0.045)], 0.026, shake=0.2)
            q.line([(p[0] - 0.032, p[1] - 0.018), (p[0] + 0.032, p[1] - 0.018)], 0.026, shake=0.2)
    q.line([(0.95, 3.02), (1.9, 2.98), (3.0, 2.84), (3.02, 2.2)], 0.034, (0.3, 1.0, 0.3), shake=0.7)
    q.hatch([(2.90, 1.2), (3.02, 1.25), (3.06, 2.84), (2.90, 2.80)], 87.0, 0.045, 0.028, short=0.3)


def mouth(q: quill.Quill) -> None:
    """Somebody says what he has not said in thirty years. No lips to speak of, and the teeth of an old man."""
    r = q.r
    x, y = 1.75, 2.0
    hole = [(x - 0.70, y - 0.30), (x - 0.50, y - 0.66), (x - 0.18, y - 0.80), (x + 0.14, y - 0.81), (x + 0.48, y - 0.68), (x + 0.71, y - 0.32), (x + 0.68, y + 0.24), (x + 0.48, y + 0.72), (x + 0.16, y + 0.94), (x - 0.18, y + 0.93), (x - 0.50, y + 0.70), (x - 0.69, y + 0.22)]
    loop = quill.spline(hole + [hole[0]], 0.04).tolist()
    q.black(loop, 87.0, 0.062)
    q.black(loop, 101.0, 0.058)
    up = [(x - 0.52, y - 0.60), (x - 0.38, y - 0.69), (x - 0.20, y - 0.755), (x + 0.0, y - 0.77), (x + 0.19, y - 0.76), (x + 0.36, y - 0.70), (x + 0.52, y - 0.61)]
    for k, L in ((0, 0.16), (1, 0.27), (2, 0.31), (3, 0.0), (4, 0.24), (5, 0.12)):       # two are gone or nearly
        (ax, ay), (bx, by) = up[k], up[k + 1]
        if L == 0.0:
            continue
        lean = r.gauss(0.0, 0.018)
        t = [(ax + 0.014, ay), (bx - 0.014, by), (bx - 0.030 + lean, by + L * r.uniform(0.78, 1.0)), ((ax + bx) / 2 + lean, (ay + by) / 2 + L * 1.05), (ax + 0.030 + lean, ay + L * r.uniform(0.80, 1.0))]
        q.s.wipe(t)
        q.line(t[1:] + [t[0]], 0.032, shake=0.4)
        q.hatch(t, 86.0, 0.045, 0.022, keep=0.6, short=0.4)
    low = [(x - 0.36, y + 0.72), (x - 0.20, y + 0.83), (x - 0.02, y + 0.86), (x + 0.16, y + 0.85), (x + 0.33, y + 0.75)]
    for k in (0, 1, 3):
        (ax, ay), (bx, by) = low[k], low[k + 1]
        t = [(ax + 0.012, ay), (ax + 0.030, ay - 0.17 * r.uniform(0.7, 1.2)), (bx - 0.028, by - 0.17 * r.uniform(0.7, 1.2)), (bx - 0.012, by)]
        q.s.wipe(t)
        q.line(t, 0.030, shake=0.4)
    tongue = [(x - 0.36, y + 0.60), (x - 0.30, y + 0.36), (x - 0.06, y + 0.27), (x + 0.02, y + 0.31), (x + 0.12, y + 0.27), (x + 0.32, y + 0.38), (x + 0.36, y + 0.60), (x + 0.02, y + 0.66)]
    q.s.wipe(quill.spline(tongue + [tongue[0]], 0.04).tolist())
    q.line(tongue + [tongue[0]], 0.036, shake=0.5)
    q.line([(x + 0.02, y + 0.33), (x - 0.01, y + 0.62)], 0.032, shake=0.5)
    q.hatch([(x + 0.10, y + 0.29), (x + 0.32, y + 0.40), (x + 0.34, y + 0.60), (x + 0.06, y + 0.64)], 70.0, 0.050, 0.028)
    q.hatch([(x - 0.33, y + 0.42), (x - 0.12, y + 0.32), (x - 0.10, y + 0.62), (x - 0.34, y + 0.60)], 98.0, 0.085, 0.024, keep=0.6, short=0.3)
    # what is left of the lips
    q.line(hole[:6], 0.050, (0.8, 1.0, 0.8), shake=0.6)
    q.line(hole[5:] + hole[:1], 0.056, (0.8, 1.1, 0.8), shake=0.6)
    q.line([(x - 0.80, y - 0.30), (x - 0.58, y - 0.76), (x - 0.18, y - 0.95), (x + 0.02, y - 0.90), (x + 0.20, y - 0.95), (x + 0.58, y - 0.77), (x + 0.82, y - 0.30)], 0.042, (0.4, 1.0, 0.4), shake=0.8)
    q.line([(x - 0.52, y + 0.88), (x - 0.18, y + 1.12), (x + 0.20, y + 1.12), (x + 0.56, y + 0.86)], 0.050, (0.4, 1.0, 0.4), shake=0.8)
    for k in range(17):
        f = (k + r.uniform(0.2, 0.8)) / 17.0
        px, g = x - 0.58 + 1.16 * f, abs(f - 0.5) * 2.0
        q.line([(px, y - 0.93 + 0.17 * g ** 2), (px * 0.98 + x * 0.02, y - 0.82 + 0.17 * g ** 2)], 0.028, (1.0, 0.9, 0.3), shake=0.4)
        q.line([(px, y + 1.10 - 0.22 * g ** 2), (px * 0.98 + x * 0.02, y + 0.97 - 0.22 * g ** 2)], 0.032, (1.0, 0.9, 0.3), shake=0.4)
    # the nose above, the folds beside it, the chin under it
    for s in (-1, 1):
        q.line([(x + s * 0.10, y - 1.22), (x + s * 0.22, y - 1.30), (x + s * 0.34, y - 1.24), (x + s * 0.38, y - 1.38), (x + s * 0.30, y - 1.52)], 0.044, (0.7, 1.0, 0.4), shake=0.5)
        q.line([(x + s * 0.12, y - 1.245), (x + s * 0.27, y - 1.255)], 0.070, (0.8, 1.1, 0.6), shake=0.2)
        for k in range(3):
            o = 0.13 * k
            q.line([(x + s * (0.50 + o * 1.1), y - 1.30 + o * 0.9), (x + s * (0.92 + o), y - 0.72 + o * 0.8), (x + s * (1.06 + o), y + 0.02 + o), (x + s * (0.98 + o * 0.8), y + 0.62 + o * 0.7)][k // 2:], 0.052 - 0.010 * k, (0.7, 1.0, 0.2), shake=1.0)
        for k in range(6):
            yy = y - 0.30 + 0.20 * k
            q.line([(x + s * 0.84, yy), (x + s * 0.95, yy + 0.035)], 0.028, (1.0, 0.8, 0.3), shake=0.4)
    q.line([(x - 0.10, y - 0.98), (x - 0.07, y - 1.16)], 0.028, (0.5, 0.9, 0.4), shake=0.4)
    q.line([(x + 0.11, y - 0.98), (x + 0.08, y - 1.16)], 0.032, (0.5, 0.9, 0.4), shake=0.4)
    q.hatch([(x + 0.30, y + 1.04), (x + 0.82, y + 0.62), (x + 0.74, y + 1.12), (x + 0.36, y + 1.36)], 128.0, 0.070, 0.032, short=0.3)
    q.line([(x - 0.42, y + 1.34), (x, y + 1.47), (x + 0.44, y + 1.33)], 0.046, (0.3, 1.0, 0.3), shake=0.8)
    for _ in range(26):                                               # not shaved
        px, py = x + r.uniform(-0.75, 0.75), y + r.uniform(1.12, 1.42)
        if (px - x) ** 2 / 0.66 + (py - y - 0.9) ** 2 / 0.34 < 1.0:
            q.tick(px, py, 90.0 + (x - px) * 30.0 + r.gauss(0, 12), 0.06, 0.024)


MARKS = {"sun_%d" % n: (sun(n), 3.0, 3.0) for n in range(1, 7)}
MARKS.update({"cross": (dead, 1.0, 1.3), "divider": (divider, 7.75, 0.85), "cave": (cave, 4.0, 2.9), "bird_foot": (wax, 3.1, 2.9), "chain": (chain, 3.9, 3.0),
              "jug": (jug, 2.9, 2.95), "folded_page": (page, 3.3, 3.3), "open_mouth": (mouth, 3.5, 3.7)})


def build() -> dict:
    out = {}
    for i, (name, (draw, w, h)) in enumerate(MARKS.items()):
        s = quill.Sheet(w, h, PPC)
        q = quill.Quill(s, 90 + i * 17)
        q.weight = 1.12
        draw(q)
        out[name] = s.ink
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet", type=Path)
    args = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    marks = build()
    table = {}
    for name, ink in marks.items():
        Image.fromarray(quill.tint(ink), "RGBA").save(OUT / ("mark_%s.png" % name), optimize=True)
        table[name] = {"file": "mark_%s.png" % name, "cm": [round(ink.shape[1] / PPC, 2), round(ink.shape[0] / PPC, 2)]}
    (OUT / "marks.json").write_text(json.dumps({"_comment": "Written by tools/forge/journal/map/marks.py: ink pictures for the journal's pages and the size in cm they were drawn at.", "marks": table}, indent=1) + "\n", encoding="utf-8", newline="\n")
    print("[MARKS] done files=%d kB=%d" % (len(marks), sum((OUT / t["file"]).stat().st_size for t in table.values()) // 1024))
    if args.sheet:
        cells = list(marks.items())
        W, H = 1640, 2400
        bg = np.full((H, W, 3), (212.0, 193.0, 156.0))
        x = y = 10
        row = 0
        for name, ink in cells:
            h, w = ink.shape
            if x + w > W - 10:
                x, y, row = 10, y + row + 10, 0
            t = quill.tint(ink).astype(float)
            a = t[..., 3:] / 255.0
            bg[y:y + h, x:x + w] = bg[y:y + h, x:x + w] * (1 - a) + t[..., :3] * a
            x += w + 20
            row = max(row, h)
        Image.fromarray(bg[: y + row + 10].astype(np.uint8)).save(args.sheet)


if __name__ == "__main__":
    main()
