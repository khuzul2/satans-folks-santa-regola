"""The wall paintings inside the church, come to light again where the whitewash over them has flaked off.

    python tools/forge/paint_nave.py [--preview=DIR]

On the long wall the people of the valley kill the bishop who broke their idol, with stones and stale bread; beside it, by a later and
poorer hand, the assembly votes. Somebody has scratched out every face but the bishop's and that of the one man who keeps his hand down,
and somebody has limed over what they vote on. At the altar stand Santa Regola, who never was given a face, and Saint Michael, whose
devil alone was left his. Drawn with the brush of the Dance of Death (dance_brush.py, dance_people.py), then aged. Writes
assets/forged/textures/tex_nave_saints/ (albedo, normal, roughness) and content_src/houses/nave_painting.json, where the pictures
hang and how far they are uncovered, for tools/forge/houses/nave.py. No picture is read or copied. Same input, same output."""
import contextlib
import json
import math
import os
import sys

import numpy as np
import skia
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dance_people as people  # noqa: E402
from dance_age import crack_lines, on_sheet, pen  # noqa: E402
from dance_brush import Figure, Wall, curve, ellipse, frame, tube, turned  # noqa: E402
from dance_people import SKIN, SKIN_D, Head, folds, leg, neck, shoe, sleeve  # noqa: E402
from dance_wash import dabs, flow, hairs, noise, smooth  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "forged", "textures", "tex_nave_saints")
PLACES = os.path.join(ROOT, "content_src", "houses", "nave_painting.json")
PX = 4096 / 9.2                 # pixels per metre
HIGH = 1024 / PX                # all pictures are as high as the sheet
LONG = 9.2
PANEL = 512 / PX
OVER = 2
SHEET = (5120, 1024)            # the long wall, then the two saints
GROUND = 0.56
LIME = 170.0
# what the pigments have become: how they tint a grey
PIGMENT = {"lime": (1.04, 1.00, 0.93), "skin": (1.13, 0.99, 0.86), "red": (1.42, 0.86, 0.72), "ochre": (1.24, 1.01, 0.66), "green": (0.90, 1.04, 0.88), "blue": (0.84, 0.99, 1.08),
           "earth": (1.16, 0.98, 0.80), "blood": (1.85, 0.62, 0.52), "grey": (1.0, 1.0, 0.98)}


class Sheet(Wall):
    """A wall that also remembers with which earth every place was painted."""

    def __init__(self, width_m, height_m):
        super().__init__(width_m, height_m, PX * OVER)
        self.dye = skia.Surface(self.w, self.h)
        self.dye.getCanvas().clear(skia.ColorTRANSPARENT)


class Painted(Figure):
    """A figure whose washes are laid in a pigment."""

    pigment = "grey"

    @contextlib.contextmanager
    def dyed(self, name):
        old, self.pigment = self.pigment, name
        yield
        self.pigment = old

    def shape(self, polys, fill, *more, **how):
        path = super().shape(polys, fill, *more, **how)
        if fill is not None:
            r, g, b = (int(110 * v) for v in PIGMENT[self.pigment])
            self.wall.dye.getCanvas().drawPath(path, skia.Paint(AntiAlias=True, Color=skia.Color(r, g, b, 255)))
        return path

    def stroke(self, points, w=None, color=20, alpha=1.0, taper=0.25, closed=False, smooth=True):
        super().stroke(points, w, color, alpha, taper, closed, smooth)
        value = color[0] if isinstance(color, tuple) else color
        if value >= 100:       # a pale line is a wash too
            p = self.px(curve(points, closed) if smooth else np.asarray(points, float))
            line = skia.Path()
            line.addPoly([skia.Point(float(x), float(y)) for x, y in p], closed)
            r, g, b = (int(110 * v) for v in PIGMENT[self.pigment])
            brush = skia.Paint(AntiAlias=True, Color=skia.Color(r, g, b, 255))
            brush.setStyle(skia.Paint.kStroke_Style)
            brush.setStrokeWidth(float((w or self.line) * self.k))
            self.wall.dye.getCanvas().drawPath(line, brush)


def hand(f, *at, **how):
    with f.dyed("skin"):
        people.hand(f, *at, **how)


# ------------------------------------------------------------------------------------------------ the people of the valley

def hat(d, kind, value, pigment):
    """What a head of the valley wears, over the hair."""
    f = d.f
    with f.dyed(pigment):
        if kind == "cap":
            d.shape([(-0.40, 0.66), (-0.42, 0.90), (-0.22, 1.10), (0.10, 1.13), (0.32, 0.98), (0.36, 0.80), (0.10, 0.84), (-0.14, 0.78)], value, w=0.9)
            d.line([(-0.38, 0.76), (-0.10, 0.88), (0.34, 0.86)], 0.6)
        elif kind == "hood":
            d.shape([(-0.62, 0.30), (-0.56, 0.86), (-0.30, 1.12), (0.10, 1.14), (0.36, 0.94), (0.40, 0.72), (0.27, 0.86), (0.02, 0.90), (-0.16, 0.74), (-0.24, 0.40), (-0.18, 0.06), (-0.50, -0.16)], value, w=0.95)
            d.line([(-0.40, 0.98), (-0.44, 0.60), (-0.36, 0.10)], 0.6)
        elif kind == "brim":
            d.shape([(-0.36, 0.80), (-0.34, 1.12), (-0.05, 1.24), (0.24, 1.14), (0.30, 0.84)], value, w=0.9)
            d.shape([(-0.70, 0.76), (-0.30, 0.90), (0.20, 0.90), (0.66, 0.74), (0.24, 0.79), (-0.26, 0.78)], value, w=0.95)
        elif kind == "veil":
            d.shape([(-0.60, -0.16), (-0.56, 0.62), (-0.38, 0.98), (0.0, 1.10), (0.32, 0.96), (0.40, 0.74), (0.30, 0.82), (0.06, 0.86), (-0.12, 0.72), (-0.22, 0.44), (-0.14, 0.10), (-0.02, -0.06), (-0.24, -0.28)], value, w=0.9)
            d.line([(-0.36, 0.86), (-0.42, 0.40), (-0.34, -0.10)], 0.6)
            d.line([(-0.24, 0.80), (-0.30, 0.44), (-0.22, 0.0)], 0.45)


def head(f, at, spec, look=0.03):
    """A face with its hair and hat; says where the face is, in metres of the wall."""
    d = Head(f, at, 15.5, spec.get("tilt", 0), spec.get("view", "34"))
    if spec["hat"] in ("cap", "brim", "none"):
        with f.dyed("earth"):
            d.shape([(-0.42, 0.88), (-0.52, 0.50), (-0.46, 0.16), (-0.24, 0.14), (-0.16, 0.50), (-0.10, 0.86)], spec.get("hair", 74), w=0.8)
    with f.dyed("skin"):
        d.face(spec.get("mouth", "flat"), spec.get("brow", 0.0), gaunt=spec.get("gaunt", 0.4), old=spec.get("old", 0.0), look=look)
    if spec.get("beard"):
        with f.dyed("earth"):
            long_ = spec["beard"]
            d.shape([(-0.20, 0.26), (0.02, 0.16), (0.16, 0.12), (0.29, 0.18), (0.25, -0.05 - 0.1 * long_), (0.12, -0.12 - 0.22 * long_), (-0.04, -0.03 - 0.1 * long_)], spec.get("hair", 74), w=0.8)
            for x in (0.02, 0.10, 0.18):
                d.line([(x, 0.10), (x + 0.01, -0.02 - 0.12 * long_)], 0.4, color=40)
    if spec["hat"] == "none":
        with f.dyed("earth"):
            d.shape([(-0.44, 0.62), (-0.42, 0.92), (-0.14, 1.06), (0.16, 1.04), (0.30, 0.86), (0.10, 0.88), (-0.10, 0.76), (-0.20, 0.56), (-0.32, 0.44)], spec.get("hair", 74), w=0.8)
    else:
        hat(d, spec["hat"], spec["hat_value"], spec.get("hat_dye", "earth"))
    return f.metres(d.T([(0.05, 0.45)])[0][:2])


def missile(f, at, loaf, size=1.0):
    """A stone, or a round loaf with its cross."""
    x, y = at
    r = 4.4 * size
    if loaf:
        with f.dyed("ochre"):
            f.shape([(x - r * 1.25, y), (x - r * 0.7, y + r * 0.8), (x + r * 0.6, y + r * 0.85), (x + r * 1.3, y), (x + r * 0.6, y - r * 0.75), (x - r * 0.7, y - r * 0.7)], 150, w=0.8, shade=104, shade_by=(0.8, 0.8))
            f.stroke([(x - r * 0.8, y + r * 0.1), (x + r * 0.8, y + r * 0.2)], 0.5)
            f.stroke([(x, y + r * 0.7), (x + r * 0.05, y - r * 0.5)], 0.5)
    else:
        f.shape([(x - r, y - r * 0.2, 1), (x - r * 0.5, y + r * 0.8), (x + r * 0.5, y + r * 0.7, 1), (x + r, y), (x + r * 0.4, y - r * 0.8, 1), (x - r * 0.6, y - r * 0.8)], 122, w=0.85, shade=76, shade_by=(0.9, 0.8))


def villager(f, spec):
    """A man or woman of the valley who looks to the left; `arm` up: the hand is raised; throw: drawn back with a stone or a loaf; down."""
    arm, cloth, dark = spec["arm"], spec["cloth"], spec["cloth"] * 0.62
    stride = 1 if arm == "throw" else 0
    if spec.get("gown"):
        with f.dyed("earth"):
            shoe(f, (-6, 3.4), -1, 0, 50, 0.85)
        with f.dyed(spec["dye"]):
            f.shape([(-9.0, 80), (-3.4, 84.4), (3.4, 84.4), (9.0, 80), (9.6, 69), (6.8, 59), (12, 36), (16, 3.2), (6, 1.6), (-5, 2.4), (-14, 2.6), (-11, 36), (-6.8, 59), (-9.6, 69)], cloth, shade=dark)
            folds(f, [[(-4.4, 57), (-6.6, 34), (-9.6, 5)], [(-1.0, 57), (-1.8, 32), (-2.8, 4)], [(2.6, 57), (4.0, 34), (5.2, 4)], [(5.0, 58), (8.4, 34), (11.6, 5)]], 0.8)
        with f.dyed("lime"):
            f.shape([(-5.4, 58), (5.0, 58), (7.6, 30), (8.2, 16), (0, 14.4), (-8.0, 16), (-7.6, 32)], 186, w=0.7, shade=140)
            folds(f, [[(-2.4, 56), (-3.4, 36), (-3.8, 17)], [(2.0, 56), (3.2, 34), (3.6, 17)]], 0.6)
    else:
        with f.dyed(spec.get("hose_dye", "earth")):
            for x, foot in ((4.0, (6.0 + 5 * stride, 4.4)), (-4.0, (-5.0 - 8 * stride, 4.0))):
                leg(f, (x * (1 + 0.5 * stride), 50), foot, 1 if x < 0 or not stride else -1, spec["hose"], spec["hose"] * 0.62, l1=24.6, l2=22.4)
        with f.dyed("earth"):
            for foot in ((6.0 + 5 * stride, 4.4), (-5.0 - 8 * stride, 4.0)):
                shoe(f, foot, -1, 0, 46, 0.92)
        with f.dyed(spec["dye"]):
            f.shape([(-9.6, 80), (-3.6, 84.6), (3.6, 84.6), (9.6, 80), (10.4, 68), (8.0, 58), (11.4, 42), (12.6, 30.5), (4.5, 28.6), (-4.0, 30.2), (-12.2, 29.4), (-11.0, 42), (-8.0, 58), (-10.4, 68)], cloth, shade=dark)
            folds(f, [[(-5.0, 55), (-6.6, 43), (-8.4, 32)], [(-1.4, 55), (-1.8, 42), (-2.4, 31)], [(2.6, 55), (3.6, 42), (4.4, 31)], [(5.6, 56), (7.4, 43), (9.4, 32)], [(-5.6, 77), (-4.4, 69), (-5.0, 63)]], 0.75)
        with f.dyed("earth"):
            f.limb([(-8.3, 57.6), (0, 56.2), (8.3, 57.6)], [2.4, 2.6, 2.4], 48, w=0.6)
    widths = (8.2, 7.8, 7.0, 6.0, 5.0)
    if arm == "throw":
        with f.dyed(spec["dye"]):
            e, h = sleeve(f, (9.0, 77), (23.0, 92), "down", cloth, dark, widths)
        u = frame(e, h)
        missile(f, tuple(u(1.66, 1.6)), spec.get("loaf", False), 1.25)
        hand(f, tuple(u(1.02)), math.degrees(math.atan2(*(np.array(h) - e)[::-1])), "hold", 1, 1.08)
        with f.dyed(spec["dye"]):
            e, h = sleeve(f, (-9.0, 77), (-25.0, 74), "down", cloth, dark, widths)
        hand(f, tuple(frame(e, h)(1.03)), 172, "splay", -1, 1.05)
    else:
        with f.dyed(spec["dye"]):
            e, h = sleeve(f, (9.2, 77), (7.0, 51) if arm == "up" else (2.4, 55), 1, cloth, dark, widths)
        hand(f, tuple(frame(e, h)(1.03)), 262 if arm == "up" else 190, "limp", 1, 1.0)
        with f.dyed(spec["dye"]):
            if arm == "up":
                reach_ = spec.get("reach", (-14.0, 105.5))
                e, h = sleeve(f, (-8.8, 77), reach_, 1, cloth, dark, widths)
                hand(f, tuple(frame(e, h)(1.03)), 93 + spec.get("turn", 0), spec.get("palm", "open"), spec.get("thumb", -1), 1.16)
            else:
                e, h = sleeve(f, (-9.2, 77), (-2.6, 53), -1, cloth, dark, widths)
                hand(f, tuple(frame(e, h)(1.03)), 340, "limp", -1, 1.0)
    with f.dyed("skin"):
        neck(f, (0, 82), (-0.8, 90))
    with f.dyed(spec["dye"]):
        f.shape([(-5.6, 82.4), (-3.4, 86.4), (0, 85.0), (3.6, 86.4), (5.6, 82.4), (0, 80.6)], cloth * 0.86, w=0.7)
    return head(f, (-1.4, 87.0), spec, spec.get("look", 0.03))


def nimbus(f, at, r=12.6, plain=False):
    """A gilded disc, its rays scored into the wet lime, the gold gone to ochre."""
    x, y = at
    with f.dyed("ochre"):
        f.shape([ellipse(x, y, r, r)], 176, w=1.1, smooth=False, shade=140, shade_by=(1.0, 1.0))
        f.stroke([tuple(p) for p in ellipse(x, y, r * 0.86, r * 0.86)], 0.45, closed=True, taper=None, color=70)
    if not plain:
        for i in range(26):
            a = 2 * math.pi * i / 26 + 0.05
            f.stroke([(x + math.cos(a) * r * 0.62, y + math.sin(a) * r * 0.62), (x + math.cos(a) * r * 0.84, y + math.sin(a) * r * 0.84)], 0.35, color=84, taper=0)


def bishop(f):
    """Vigilius under the stones: mitre, crozier, a red chasuble over the white alb, blood from his brow; he looks out at whoever looks in."""
    nimbus(f, (0, 95.5), 14.0)
    with f.dyed("earth"):      # the crook, held upright
        f.limb([(17.6, 2.0), (17.2, 60.0), (16.6, 112.0)], [2.3, 2.3, 2.3], 120, w=0.8)
        curl = [(16.6, 111.0), (16.4, 119.0), (19.6, 125.0), (25.0, 124.0), (26.0, 118.6), (22.6, 115.8), (20.2, 118.2), (21.6, 120.6)]
    with f.dyed("ochre"):
        f.limb(curl, [2.6, 2.6, 2.6, 2.5, 2.3, 2.0, 1.7, 1.0], 170, w=0.8)
        f.shape([(14.2, 108.6), (16.4, 111.6), (19.2, 108.6), (16.6, 106.0)], 160, w=0.7)
    with f.dyed("lime"):
        f.shape([(-10, 60), (10, 60), (13.5, 24), (15.5, 3.0), (6, 1.4), (-4, 2.4), (-14.5, 2.0), (-12.5, 24)], 206, shade=146)
        folds(f, [[(-7.0, 40), (-8.6, 22), (-10.2, 4)], [(-3.0, 40), (-3.6, 22), (-4.4, 4)], [(1.4, 40), (1.8, 22), (2.0, 4)], [(6.0, 40), (7.6, 22), (9.8, 4)]], 0.8)
        for x, p in ((-15.6, 60.5), (15.8, 62.0)):
            f.limb([(x * 0.62, 76), (x * 1.02, 67), (x, p)], [8.0, 8.4, 7.0], 200, w=0.8)
    with f.dyed("ochre"):
        f.shape([(-14.6, 9.2, 1), (15.0, 9.2, 1), (15.3, 5.4, 1), (-14.9, 5.2, 1)], 150, w=0.5)
    with f.dyed("red"):
        f.shape([(-10.4, 79), (-3.6, 84.6), (3.6, 84.6), (10.4, 79), (15.0, 66), (15.6, 56), (10.8, 50), (9.6, 34), (0.4, 24.5), (-9.4, 34), (-10.6, 50), (-15.4, 56), (-14.8, 66)], 104, shade=58)
        folds(f, [[(-8.6, 72), (-9.4, 60), (-7.4, 46)], [(8.6, 72), (9.6, 60), (7.6, 46)], [(-5.6, 46), (-3.4, 36), (-0.4, 30)], [(5.8, 46), (3.8, 37), (1.0, 32)]], 0.8)
    with f.dyed("ochre"):      # the forked cross of the vestment
        f.limb([(0, 66), (0, 26.6)], [3.6, 3.6], 178, w=0.7)
        for s in (-1, 1):
            f.limb([(0, 65), (s * 7.4, 81.4)], [3.4, 3.4], 178, w=0.7)
        for y in (32, 40, 48, 56):
            f.shape([(-1.1, y, 1), (0, y + 1.8, 1), (1.1, y, 1), (0, y - 1.8, 1)], 92, w=0)
    hand(f, (16.4, 62.6), 100, "fist", 1, 1.05)
    with f.dyed("lime"):
        e, h = sleeve(f, (-11.6, 73), (-17.0, 92), 1, 200, 146, (8.4, 8.0, 7.4, 7.6, 8.0))
    hand(f, tuple(frame(e, h)(1.03)), 92, "open", -1, 1.14)
    with f.dyed("skin"):
        neck(f, (0, 82), (0, 89), 7.2)
    with f.dyed("lime"):
        f.shape([(-7.2, 82.6), (-4.0, 87.2), (0, 85.4), (4.0, 87.2), (7.2, 82.6), (0, 79.4)], 214, w=0.8)
    d = Head(f, (0.8, 86.4), 16.6, 0, "34")
    with f.dyed("skin"):
        d.face("flat", -0.02, gaunt=0.8, old=1.0, wide=1.25, look=-0.008)
    with f.dyed("lime"):
        d.shape([(-0.24, 0.30), (0.02, 0.17), (0.16, 0.125), (0.31, 0.20), (0.29, -0.10), (0.16, -0.36), (0.06, -0.40), (-0.08, -0.16)], 208, w=0.85, shade=150)
        for x in (0.0, 0.09, 0.18):
            d.line([(x, 0.10), (x + 0.03, -0.10), (x + 0.02, -0.30)], 0.45, color=70)
        d.shape([(-0.42, 0.76, 1), (-0.46, 1.10), (-0.05, 1.86, 1), (0.36, 1.12), (0.37, 0.78, 1), (0.0, 0.86)], 214, w=1.0, shade=156)
    with f.dyed("ochre"):
        d.shape([(-0.43, 0.78, 1), (-0.44, 0.94, 1), (0.0, 1.02), (0.365, 0.95, 1), (0.37, 0.79, 1), (0.0, 0.86)], 168, w=0.7)
        d.shape([(-0.11, 0.98, 1), (-0.09, 1.66, 1), (0.0, 1.68, 1), (0.04, 0.99, 1)], 168, w=0.6)
    with f.dyed("blood"):
        for q, w in (([(0.14, 0.86), (0.12, 0.72), (0.16, 0.60), (0.12, 0.44), (0.13, 0.30)], (1.5, 1.7, 1.2, 1.0, 0.5)), ([(0.25, 0.86), (0.27, 0.74), (0.31, 0.58), (0.30, 0.44)], (1.3, 1.2, 0.9, 0.4)), ([(-0.02, 0.86), (-0.06, 0.74), (-0.05, 0.62)], (1.1, 0.9, 0.4))):
            f.shape([tube(d.T(q), w)], 66, w=0, smooth=False)
        for x, y, r in ((1.6, 78, 1.0), (3.6, 73.5, 0.8), (-0.8, 70.4, 0.7)):
            f.shape([ellipse(x, y, r, r * 1.7)], 60, w=0, smooth=False)


def idol(f):
    """What he broke: a god with three faces, down from his block."""
    with f.dyed("grey"):
        f.shape([(-14, 0, 1), (14, 0, 1), (12.6, 15, 1), (-12.4, 15.6, 1)], 138, shade=86)
        f.stroke([(-12.6, 11.6), (12.8, 11.0)], 0.6)
        f.shape([(-6.6, 15.4, 1), (-7.2, 23), (-4.6, 26.4, 1), (-2.4, 23.4, 1), (-0.6, 15.4, 1)], 150, shade=92)      # its feet still stand there
        f.shape([(1.2, 15.4, 1), (1.0, 20.6), (3.4, 24.8, 1), (6.4, 21.4, 1), (7.0, 15.4, 1)], 150, shade=92)
        body = lambda q: turned(q, (24.0, 5.6), -74, 1.0)
        f.shape(body([(-8.0, -14, 1), (-9.4, 6), (-10.2, 21), (-4.0, 27), (4.4, 27.4), (10.0, 21), (9.0, 6), (7.0, -11, 1), (2.0, -15, 1), (-3.6, -11, 1)]), 146, shade=86)
        for q in ([(-6.4, 18), (0, 13.6), (6.4, 18.4)], [(-7.0, 9.0), (0, 6.2), (7.2, 9.6)], [(-3.8, 2), (-4.2, -8)], [(3.2, 3), (3.4, -9)]):
            f.stroke(body(q), 0.7)
    at = (-21.0, 1.6)
    for x, kind, mirror in ((-3.4, "prof", True), (4.4, "prof", False), (0.6, "34", True)):
        d = Head(f, (at[0] + x, at[1] + (0 if kind == "34" else 1.2)), 15.0, 14, kind, mirror, skin=152, dark=96)
        d.face("grin" if kind == "34" else "flat", 0.03, ear=False)
        d.shape([(-0.42, 0.70), (-0.38, 1.00), (-0.06, 1.12), (0.24, 1.02), (0.34, 0.80), (0.0, 0.86)], 128, w=0.8)


# ------------------------------------------------------------------------------------------------ the two saints of the altar

LETTERS = {"S": [[(.5, .86), (.25, 1), (.03, .8), (.25, .52), (.5, .26), (.25, 0), (.0, .14)]], "R": [[(0, 0), (0, 1)], [(0, 1), (.45, .84), (.06, .52), (.5, 0)]], "E": [[(.45, 1), (0, 1), (0, 0), (.46, 0)], [(0, .52), (.34, .52)]],
           "G": [[(.5, .84), (.24, 1), (0, .5), (.24, 0), (.5, .16), (.5, .46), (.3, .46)]], "V": [[(0, 1), (.27, 0), (.54, 1)]], "L": [[(0, 1), (0, 0), (.42, .02)]], "A": [[(0, 0), (.28, 1), (.56, 0)], [(.1, .38), (.46, .38)]],
           "M": [[(0, 0), (.06, 1), (.33, .4), (.6, 1), (.66, 0)]], "I": [[(.05, 0), (.05, 1)]], "C": [[(.48, .84), (.24, 1), (0, .5), (.24, 0), (.48, .16)]], "H": [[(0, 0), (0, 1)], [(.48, 0), (.48, 1)], [(0, .52), (.48, .52)]]}


def writing(f, x, y, size, text, value=40, w=0.9):
    """Capitals by a hand that knew them; returns where they end."""
    for ch in text:
        if ch == " ":
            x += size * 0.5
            continue
        for s in LETTERS[ch]:
            f.stroke([(x + a * size, y + b * size) for a, b in s], w, value, taper=0.08, smooth=len(s) > 4)
        x += size * (0.36 if ch == "I" else 0.86 if ch == "M" else 0.74)
    return x


def niche(wall, name, seed):
    """The painted frame of a single saint: a dark field under a pointed arch, a band with the name."""
    f = Painted(wall, 0.0, 0.0, 1.0, seed=seed, slack=0.4)
    w, h = PANEL * 100, HIGH * 100
    with f.dyed("lime"):
        f.shape([(-4, -4, 1), (w + 4, -4, 1), (w + 4, h + 4, 1), (-4, h + 4, 1)], 176, w=0, flat=True)
    with f.dyed("red"):
        f.shape([(5, 6, 1), (w - 5, 6, 1), (w - 5, h - 6, 1), (5, h - 6, 1)], 108, w=1.0, flat=True)
    side = [(12, 38, 1), (w - 12, 38, 1), (w - 12, 168, 1), (w - 15, 186), (w * 0.72, 206), (w * 0.5, 218, 1), (w * 0.28, 206), (15, 186), (12, 168, 1)]
    with f.dyed("blue"):
        f.shape(side, 66, w=1.6, flat=True)
        for x, y in np.random.default_rng(seed).uniform((16, 60), (w - 16, 196), (46, 2)):      # stars, once gold
            for a in (0, 60, 120):
                c, s = math.cos(math.radians(a)) * 1.5, math.sin(math.radians(a)) * 1.5
                f.stroke([(x - c, y - s), (x + c, y + s)], 0.6, 168, taper=0.3)
    with f.dyed("green"):
        f.shape([(12, 38, 1), (w - 12, 38, 1), (w - 12, 54), (w * 0.6, 57), (w * 0.3, 53), (12, 56)], 112, w=0.6, flat=True)
    with f.dyed("lime"):
        f.shape([(10, 14, 1), (w - 10, 14, 1), (w - 10, 32, 1), (10, 32, 1)], 188, w=0.9, flat=True)
    wide = sum(0.5 if c == " " else 0.36 if c == "I" else 0.86 if c == "M" else 0.74 for c in name) * 9.5
    writing(f, (w - wide) / 2, 18.4, 9.5, name, w=2.1)


def regola(f):
    """Santa Regola. She has her hand up like the rest of them, and the painter never gave her a face."""
    nimbus(f, (0, 94.5), 14.6)
    with f.dyed("red"):
        f.shape([(-9, 80), (9, 80), (9.6, 68), (8.4, 58), (12.4, 30), (15, 3.0), (5, 1.4), (-5, 2.4), (-14, 2.2), (-11.6, 30), (-8.4, 58), (-9.6, 68)], 112, shade=60)
        folds(f, [[(-4.6, 56), (-6.4, 32), (-8.6, 5)], [(-0.8, 56), (-1.2, 32), (-1.8, 4)], [(3.0, 56), (4.4, 32), (6.0, 5)]], 0.85)
        e, h = sleeve(f, (-9.0, 76), (-15.6, 100.5), 1, 112, 60, (8.6, 8.4, 7.8, 7.4, 8.2))
    hand(f, tuple(frame(e, h)(1.03)), 92, "flat", -1, 1.22)
    with f.dyed("blue"):      # the mantle, open in front, drawn over the arm that holds the book
        f.shape([(-11.4, 77), (-6.4, 83.6), (-4.6, 74), (-6.6, 60), (-9.4, 34), (-12.6, 3.4), (-20.0, 2.6), (-16.8, 34), (-13.4, 60)], 78, shade=44)
        f.shape([(5.0, 84), (11.6, 78), (15.6, 64), (18.4, 40), (21.0, 3.0), (12.4, 3.6), (9.4, 30), (6.8, 50), (5.6, 66)], 78, shade=44)
        folds(f, [[(10.4, 72), (12.6, 48), (15.4, 6)], [(8.4, 62), (10.6, 40), (13.4, 8)], [(-9.6, 70), (-12.4, 42), (-15.8, 6)]], 0.8, 118)
    with f.dyed("ochre"):
        book = lambda q: turned(q, (6.4, 60.0), 8)
        f.shape(book([(-6.0, -7.6, 1), (6.4, -7.6, 1), (6.4, 7.8, 1), (-6.0, 7.8, 1)]), 138, w=1.0, shade=88)
        for q in ([(-3.8, 7.6), (-3.8, -7.4)], [(0.2, 4.6), (0.2, -4.4)], [(-3.0, 0.2), (3.6, 0.2)]):
            f.stroke(book(q), 0.6)
    hand(f, (12.4, 52.6), 146, "hold", -1, 1.1)
    with f.dyed("skin"):
        d = Head(f, (0.4, 86.0), 16.4, 0, "34")
        d.shape([(-0.30, 0.86), (0.0, 1.0), (0.30, 0.86), (0.34, 0.56), (0.27, 0.22), (0.13, 0.02), (-0.09, 0.02), (-0.25, 0.22), (-0.33, 0.56)], 196, w=0.8, shade=164, shade_by=(1.8, 0.6))
    with f.dyed("lime"):
        d.shape([(-0.62, -0.30), (-0.58, 0.62), (-0.36, 1.02), (0.0, 1.13), (0.36, 1.02), (0.58, 0.62), (0.60, -0.30), (0.36, -0.42), (0.30, -0.10), (0.33, 0.50), (0.24, 0.80), (0.0, 0.90), (-0.24, 0.80), (-0.33, 0.50), (-0.30, -0.10), (-0.36, -0.42)], 212, w=0.95, shade=150)
        d.shape([(-0.32, 0.24), (-0.14, 0.02), (0.0, -0.02), (0.15, 0.02), (0.32, 0.24), (0.34, -0.20), (0.0, -0.34), (-0.34, -0.20)], 204, w=0.8, shade=156)
        for x in (-0.46, 0.46):
            d.line([(x * 0.8, 0.86), (x, 0.44), (x * 0.96, -0.20)], 0.6)
        for x in (-0.16, 0.02, 0.18):
            d.line([(x, 0.0), (x * 1.1, -0.24)], 0.45)


def michael(f):
    """The archangel with his balance."""
    for s in (-1, 1):
        with f.dyed("ochre" if s < 0 else "earth"):
            wing = [(s * 5, 78), (s * 12, 94), (s * 20, 101), (s * 25, 92), (s * 25.6, 66), (s * 21.4, 34), (s * 17.0, 46), (s * 12, 58), (s * 7, 64)]
            f.shape(wing, 150, w=1.0, shade=92)
            for k in range(6):
                a = 0.12 + k * 0.15
                f.stroke([(s * (10 + 13.4 * a), 84 + 12 * a - 18 * a * a), (s * (13 + 9.4 * a), 66 - 4 * a), (s * (13.6 + 9.0 * a), 56 - 20 * a)], 0.6)
    nimbus(f, (0, 94.5), 13.4)
    with f.dyed("earth"):
        for x, foot in ((4.0, (6.6, 5)), (-4.0, (-5.6, 4.4))):
            leg(f, (x, 49), foot, 1 if x < 0 else -1, 150, 96, l1=23.4, l2=21.6)
            shoe(f, foot, -1 if x < 0 else 1, 0, 90, 0.9)
    with f.dyed("lime"):
        f.shape([(-8.8, 60), (8.8, 60), (12.4, 36), (13.4, 24), (4, 21.6), (-4, 23.4), (-13, 22.4), (-11.8, 36)], 196, shade=136)
        folds(f, [[(-4.6, 54), (-6.4, 38), (-8.6, 25)], [(-0.8, 54), (-1.2, 38), (-1.4, 24)], [(3.2, 54), (4.8, 38), (6.4, 24)]], 0.75)
    with f.dyed("red"):
        f.shape([(-9.8, 79.6), (-3.6, 84.4), (3.6, 84.4), (9.8, 79.6), (10.2, 68), (8.6, 57), (9.0, 47), (4.6, 44, 1), (0, 48), (-4.6, 44, 1), (-9.0, 47), (-8.6, 57), (-10.2, 68)], 116, shade=62)
        for y in (74, 67, 60, 53):
            f.stroke([(-8.6, y), (0, y - 2.4), (8.6, y)], 0.55)
        e, h = sleeve(f, (9.2, 77), (17.0, 100), -1, 116, 62)
    with f.dyed("grey"):      # the sword over his head
        f.shape([(17.4, 99, 1), (19.8, 99.6, 1), (1.6, 124.8, 1), (-1.6, 127.4, 1), (-0.4, 123.4, 1)], 196, w=0.8)
        f.limb([(14.2, 100.2), (22.0, 103.4)], [1.9, 1.9], 120, w=0.6)
    hand(f, tuple(frame(e, h)(1.02)), 80, "fist", 1, 1.05)
    with f.dyed("red"):
        e, h = sleeve(f, (-9.2, 77), (-19.0, 66), -1, 116, 62)
    with f.dyed("earth"):      # the balance: what is in one pan weighs nothing, on the other somebody hangs
        f.limb([(-32.0, 56.6), (-19.6, 60.4), (-7.4, 64.6)], [1.3, 1.7, 1.3], 90, w=0.6)
        f.stroke([(-19.6, 66), (-19.6, 60.4)], 0.7)
        for x, y, drop in ((-7.4, 64.6, 17), (-32.0, 56.6, 22)):
            for d_ in (-4.0, 0.0, 4.0):
                f.stroke([(x, y), (x + d_, y - drop)], 0.4)
            f.shape([(x - 5.0, y - drop, 1), (x + 5.0, y - drop, 1), (x + 2.8, y - drop - 2.8), (x - 2.8, y - drop - 2.8)], 128, w=0.8)
    hand(f, tuple(frame(e, h)(1.02)), 236, "fist", 1, 0.95)
    with f.dyed("skin"):
        neck(f, (0, 82), (-0.4, 89))
    with f.dyed("ochre"):
        d = Head(f, (-0.6, 86.6), 15.8, 0, "34")
        d.shape([(-0.30, 1.0), (-0.52, 0.70), (-0.50, 0.24), (-0.30, 0.06), (-0.18, 0.40), (0.24, 0.30), (0.40, 0.42), (0.44, 0.78), (0.22, 1.04), (0.0, 1.08)], 150, w=0.8, shade=100)
    with f.dyed("skin"):
        d.face("flat", 0.0, look=-0.01, ear=False)
    with f.dyed("ochre"):
        d.shape([(-0.36, 0.52), (-0.34, 0.92), (-0.02, 1.06), (0.28, 0.98), (0.38, 0.66), (0.26, 0.84), (0.05, 0.90), (-0.16, 0.80)], 150, w=0.8, shade=100)
    return f.metres((0.0, 94.0))


# ------------------------------------------------------------------------------------------------ the long wall

FOLK = {
    "a": dict(cloth=128, dye="green", hose=108, hat="cap", hat_value=70, beard=0.6),
    "b": dict(cloth=112, dye="red", hose=132, hat="hood", hat_value=96, hat_dye="red", gaunt=0.9, old=0.8),
    "c": dict(cloth=150, dye="ochre", hose=92, hat="brim", hat_value=132, hat_dye="ochre", hair=60),
    "d": dict(cloth=92, dye="blue", hose=120, hat="veil", hat_value=204, hat_dye="lime", gown=True, old=1.0),
    "e": dict(cloth=138, dye="earth", hose=100, hat="none", hair=88, beard=1.2, old=1.0),
    "g": dict(cloth=104, dye="grey", hose=140, hat="cap", hat_value=110, hat_dye="red", hair=52),
    "h": dict(cloth=158, dye="lime", hose=100, hat="hood", hat_value=110, hat_dye="green", beard=0.3),
    "i": dict(cloth=120, dye="ochre", hose=84, hat="veil", hat_value=196, hat_dye="lime", gown=True, gaunt=0.7),
    "j": dict(cloth=96, dye="earth", hose=128, hat="brim", hat_value=78, beard=0.9, old=0.6),
}
# who votes: x, how far up the wall, who, reach of the raised arm, its hand
VOTE_BACK = [(1.98, "j", (-12.0, 106.0), "open"), (2.40, "b", (-15.5, 104.5), "splay"), (2.84, "h", (-11.0, 107.0), "flat"), (3.30, "a", (-15.0, 105.0), "open"), (3.74, "e", (-12.4, 106.4), "open"), (4.12, "g", (-13.0, 105.0), "splay")]
VOTE_FRONT = [(1.80, "e", (-15.0, 104.0), "open"), (2.20, "d", (-13.0, 105.0), "flat"), (2.63, "g", (-16.0, 103.6), "splay"), (3.08, "c", None, ""), (3.52, "i", (-12.6, 105.8), "open"), (3.95, "a", (-14.6, 104.6), "open")]
THROW_LEFT = [(5.02, "g", False), (5.50, "h", True), (5.98, "b", False)]
THROW_RIGHT = [(8.94, "j", True), (8.54, "i", False), (8.14, "a", True)]
BISHOP_X, IDOL_X = 6.86, 7.52
DOOR = (0.86, 0.62)             # the middle of what was limed over, and half its breadth
HOLES = [(9.05, 0.16, 0.34, 0.20), (4.62, 0.10, 0.30, 0.16), (0.10, 1.9, 0.20, 0.30), (6.32, 2.24, 0.34, 0.12), (1.55, 0.05, 0.30, 0.12)]      # down to the stones: x, y, reach


def ground(wall):
    """The field behind both stories, the borders, the painted hanging under them, and a column between the two."""
    f = Painted(wall, 0.0, 0.0, 1.0, seed=71, slack=0.5)
    r = np.random.default_rng(1582)
    w = LONG * 100
    box = lambda a, b, y0, y1: [(a, y0, 1), (b, y0, 1), (b, y1, 1), (a, y1, 1)]
    with f.dyed("lime"):
        f.shape(box(-6, w + 6, -6, HIGH * 100 + 6), 178, w=0, flat=True)
    with f.dyed("blue"):
        f.shape(box(-6, w + 6, 92, 208), 74, w=0, flat=True)
    with f.dyed("green"):      # the mountains of the valley, each a wash, behind the older story only
        for base, value in ((0, 104), (1, 92)):
            x, pts = 462.0, [(456, 88, 1)]
            while x < w + 20:
                pts += [(x, 118 + 10 * base + r.uniform(-4, 6)), (x + r.uniform(18, 30), 150 - 16 * base + r.uniform(-8, 14))]
                x += r.uniform(52, 78)
            f.shape(pts + [(w + 8, 112), (w + 8, 88, 1)], value, w=0.8, flat=True)
        f.shape([(-6, 98), (120, 101), (300, 97), (460, 99), (640, 96), (820, 100), (w + 6, 97), (w + 6, 46, 1), (-6, 46, 1)], 118, w=0.6, flat=True)
        for x in np.sort(r.uniform(470, w - 6, 13)):      # firs like combs
            y, h = r.uniform(94, 104), r.uniform(16, 30)
            f.stroke([(x, y), (x + r.normal(0, 0.6), y + h)], 0.9, 40)
            for k in np.arange(0.15, 0.95, 0.13):
                s = (1 - k) * h * 0.30
                f.stroke([(x - s, y + h * k - 1.6), (x, y + h * k), (x + s, y + h * k - 1.8)], 0.8, 48, taper=0.3)
    for _ in range(80):
        x, y = r.uniform(0, w), r.uniform(48, 90)
        f.stroke([(x, y), (x + r.normal(0, 1.4), y + r.uniform(2, 5))], 0.5, 60, taper=(0, 0.8))
    # the hanging: a cloth painted along the foot of the wall, on rings
    with f.dyed("lime"):
        f.shape(box(-6, w + 6, -6, 33), 186, w=0, flat=True)
        x = -4.0
        while x < w + 8:
            s = r.uniform(58, 72)
            f.shape([(x, 33, 1), (x + s * 0.25, 30.0), (x + s * 0.5, 29.0), (x + s * 0.75, 30.0), (x + s, 33, 1), (x + s, -3, 1), (x, -3, 1)], 196, w=0.7, hatch=False, flat=True)
            for q, l in ((0.05, 0), (0.95, 0), (0.12, 3), (0.88, 3), (0.24, 8), (0.76, 8), (0.40, 14), (0.60, 15)):
                f.fold([(x + s * (0.5 + (q - 0.5) * 1.06), 31.5 - 0.1 * l), (x + s * q, 20 - 0.4 * l), (x + s * (0.5 + (q - 0.5) * 0.92), 2 + l)], 0.75)
            for q in (0.0, 0.5):
                f.fold([(x + s * (q + 0.04), 31.4), (x + s * (q + 0.25), 25.5 - 3 * q), (x + s * (q + 0.46), 31.4 - 1.6)], 0.6, 0.7)
            with f.dyed("red"):
                for y in (6.0, 8.6):
                    f.stroke([(x + 1, y), (x + s * 0.5, y - 1.6), (x + s - 1, y)], 0.9, 120, taper=0)
            x += s
    with f.dyed("red"):
        f.shape(box(-6, w + 6, 33.5, 36.5), 104, w=0, flat=True)
        f.shape(box(-6, w + 6, 208, 224), 100, w=0, flat=True)
    with f.dyed("lime"):
        f.shape(box(-6, w + 6, 36.5, 46), 190, w=0, flat=True)
        for y, k in ((207.4, 1.0), (224.6, 1.0), (46.2, 0.6)):
            f.stroke([(q, y + r.normal(0, 0.25)) for q in np.arange(-6, w + 7, 31.0)], k, 190, taper=0)
        x = 6.0
        while x < w:      # quatrefoils along the upper border
            c = 216 + r.normal(0, 0.3)
            for a in range(4):
                p = (x + 2.9 * math.cos(a * math.pi / 2), c + 2.9 * math.sin(a * math.pi / 2))
                f.shape([ellipse(*p, 2.6, 2.6)], 168, w=0, smooth=False, flat=True)
            f.dot(x, c, 1.3, 40)
            f.stroke([(x + 8.6, c - 5.5), (x + 8.6, c + 5.5)], 0.9, 160, taper=0.1)
            x += 17.2 + r.normal(0, 0.4)
    import paint_dance
    x = 5.0
    while x < w - 6:           # a line of text under each story, by a black hand; no word of it is meant
        for _ in range(int(r.integers(2, 9))):
            x += paint_dance.letter(f, r, x, 38.6 + r.normal(0, 0.1), 3.9, int(r.uniform(20, 50)), 0.65)
        x += r.uniform(1.4, 2.6)
    with f.dyed("ochre"):
        f.shape(box(453, 465, 46, 207), 158, w=1.0, shade=104, shade_by=(3.0, 0.0))
        for y in np.arange(50, 204, 9.0):
            f.stroke([(453.6, y), (459, y + 3.6), (464.6, y + 7)], 0.8, 70, taper=0.1)


def cave(f):
    """What they vote on: a mouth in the rock, shut with timber and three chains."""
    with f.dyed("grey"):
        f.shape([(-52, 0, 1), (-50, 60), (-38, 96), (-10, 108), (18, 104), (42, 84), (50, 50), (54, 0, 1)], 118, w=1.2, shade=72)
        for q in ([(-44, 20), (-38, 52), (-30, 82)], [(44, 18), (40, 50), (30, 80)], [(-20, 100), (-6, 92), (14, 97)], [(-46, 40), (-36, 38)], [(46, 34), (38, 30)]):
            f.stroke(q, 0.9)
    f.shape([(-28, 0, 1), (-30, 44), (-18, 74), (0, 82), (20, 74), (30, 44), (29, 0, 1)], 34, w=1.3, flat=True)
    with f.dyed("earth"):
        for i, x in enumerate((-22, -13, -4, 5, 14, 23)):
            top = 70 - 0.032 * x * x - (4 if i % 2 else 0)
            f.shape([(x - 4.2, 0, 1), (x - 4.0, top, 1), (x + 4.0, top + 2, 1), (x + 4.2, 0, 1)], 104, w=0.9, shade=66)
        for y in (18, 52):
            f.shape([(-30, y - 3, 1), (30, y - 1, 1), (30, y + 5, 1), (-30, y + 3, 1)], 92, w=1.0, shade=58)
    with f.dyed("grey"):
        for a, b in (((-34, 62), (33, 24)), ((-34, 26), (34, 60)), ((-36, 38), (36, 40))):
            t = np.linspace(0, 1, 16)
            for k, s in enumerate(t):
                p = (a[0] + (b[0] - a[0]) * s, a[1] + (b[1] - a[1]) * s - 5 * math.sin(math.pi * s))
                f.stroke([tuple(q) for q in ellipse(*p, 2.5, 1.3 if k % 2 else 1.9, 25 * (1 if b[1] > a[1] else -1))], 0.8, 30, closed=True, taper=None)
    for x, y in ((-9, 33), (10, 30)):      # between the boards, from within
        with f.dyed("skin"):
            for k in range(3):
                f.limb([(x + k * 1.5 - 1.5, y - 0.6), (x + k * 1.6 - 1.5, y + 3.8)], [1.3, 1.0], 170, w=0.45)


def long_wall():
    wall = Sheet(LONG, HIGH)
    ground(wall)
    faces, kept = [], []      # where they were; x, y, reach of what has been spared
    size = 1.28
    cave(Painted(wall, DOOR[0], 0.50, 1.36, seed=400))
    for i, (x, who, reach_, palm) in enumerate(VOTE_BACK):
        spec = dict(FOLK[who], arm="up", reach=reach_, palm=palm, turn=(i * 7) % 11 - 5)
        faces.append(villager(Painted(wall, x, GROUND + 0.15, size * (0.96 + 0.02 * (i % 3)), seed=410 + i, lean=0.6), spec))
    for i, (x, who, reach_, palm) in enumerate(VOTE_FRONT):
        if reach_ is None:    # one did not
            kept.append((*villager(Painted(wall, x, GROUND - 0.03, size * 1.01, seed=430 + i, flip=True), dict(FOLK[who], arm="down", look=-0.02, mouth="sad", brow=0.03, gaunt=1.0, old=0.7)), 0.13))
            continue
        spec = dict(FOLK[who], arm="up", reach=reach_, palm=palm, turn=(i * 5) % 9 - 4)
        faces.append(villager(Painted(wall, x, GROUND - 0.02 * (i % 2), size * (0.98 + 0.02 * (i % 3)), seed=430 + i, lean=-0.5), spec))
    b = Painted(wall, BISHOP_X, GROUND + 0.02, 1.33, seed=471, slack=0.35)
    bishop(b)
    kept.append((*b.metres((0.0, 95.0)), 0.26))
    for i, (x, who, loaf) in enumerate(THROW_LEFT + THROW_RIGHT):
        spec = dict(FOLK[who], arm="throw", loaf=loaf, mouth="cry" if i % 2 else "open", brow=0.05)
        faces.append(villager(Painted(wall, x, GROUND - 0.02 * (i % 2) - 0.02, size * (0.97 + 0.02 * (i % 3)), seed=450 + i, flip=i < 3, lean=2.0), spec))
    idol(Painted(wall, IDOL_X, GROUND - 0.07, 1.30, seed=470))
    air = Painted(wall, BISHOP_X, GROUND, 1.33, seed=490)
    for k, at in enumerate(((-32, 104), (-25, 88), (27, 101), (36, 112), (-40, 116), (30, 74))):
        missile(air, at, k % 2 == 0, 0.95)
    for k, at in enumerate(((-18, -1), (-27, 2), (-10, -4), (-36, -3), (74, -4))):
        missile(air, at, k % 3 == 0, 0.95)
    return wall, faces, kept


def saint(name, who, seed):
    wall = Sheet(PANEL, HIGH)
    niche(wall, name, seed)
    f = Painted(wall, PANEL / 2, 0.44, 1.34, seed=seed + 1, slack=0.4)
    faces, kept = [], [(PANEL / 2, 0.23, 0.30)]
    if who is michael:
        faces.append(who(f))
        devil = Painted(wall, 0.27, 0.40, 0.66, seed=seed + 2)
        with devil.dyed("red"):
            kept.append((*devil.metres(people.devil(devil)["face"]), 0.20))
            people.devils_arms(devil, (-1.0, 25.0))
    else:
        who(f)
        kept.append((*f.metres((0.0, 94.0)), 0.24))
    return wall, faces, kept


# ------------------------------------------------------------------------------------------------ what became of it

def gouges(rng, h, w, faces):
    """Two sheets, 0 to 1: single cuts of a knife over each face, and where the paint and the smooth coat under it are gone for that."""
    def cuts(c):
        for i, (u, v) in enumerate(faces):
            much = (60, 34, 90, 46)[i % 4]
            lean = rng.choice([0.9, 2.2])
            for _ in range(much):
                a, l, r, b = lean + rng.normal(0, 0.28), rng.uniform(0.025, 0.115), abs(rng.normal(0, 0.038)), rng.uniform(0, 6.3)
                x, y = (u + r * math.cos(b)) * PX, h - (v + r * 1.15 * math.sin(b)) * PX
                dx, dy = math.cos(a) * l / 2 * PX, -math.sin(a) * l / 2 * PX
                bend = rng.normal(0, 2.5, 2)
                p = pen(rng.choice([1.6, 2.6, 4.2, 6.0]), rng.uniform(0.7, 1.0), 0.4)
                c.drawLine(float(x - dx), float(y - dy), float(x + bend[0]), float(y + bend[1]), p)
                c.drawLine(float(x + bend[0]), float(y + bend[1]), float(x + dx), float(y + dy), p)
    vv, uu = np.meshgrid((h - 0.5 - np.arange(h, dtype=np.float32)) / PX, (np.arange(w, dtype=np.float32) + 0.5) / PX, indexing="ij")
    rough = noise(rng, h, w, 24, 4, 0.66)
    gone = np.zeros((h, w), np.float32)
    for i, (u, v) in enumerate(faces):
        r = (0.040, 0.020, 0.062, 0.030)[i % 4]
        gone = np.maximum(gone, smooth(1.12, 0.94, np.hypot((uu - u) / r, (vv - v) / (r * 1.25)) + 0.80 * rough))
    return on_sheet(h, w, cuts), gone


def age(wall, faces, kept, limed, seed):
    """Colour (0 to 255), height (metres), roughness of a picture after four hundred years under lime and thirty without it."""
    h, w = wall.h // OVER, wall.w // OVER
    rng = np.random.default_rng(seed)
    small = lambda a: a.reshape(h, OVER, w, OVER).mean(axis=(1, 3))
    layer = []
    for s in (wall.array(0), wall.array(1)):
        al = s[..., 3] / 255.0
        m = small(al)
        layer.append((small(s[..., :3].mean(axis=2) * al) / np.maximum(m, 1e-4), m))
    dye = wall.dye.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType)
    dye = np.stack([small(dye[..., i].astype(np.float32)) for i in range(3)], -1) / 110.0
    (tone, cover), (ink, inked) = layer
    vv, uu = np.meshgrid((h - 0.5 - np.arange(h, dtype=np.float32)) / PX, (np.arange(w, dtype=np.float32) + 0.5) / PX, indexing="ij")
    n = lambda cell, octaves=4, gain=0.5, **how: noise(rng, h, w, cell, octaves, gain, **how)
    cloud, fine, sand, worn, lumps = n(380, 5), n(7, 3), n(3.2, 2), n(240, 5, 0.6), n(11, 3, 0.6)
    lime = LIME + 13 * cloud + 5 * fine + 6 * lumps
    way = flow(rng, tone, np.clip(ndimage.gaussian_filter(inked, 3) * 2, 0, 1))
    hair = hairs(rng, way)
    painted = 0.5 * dabs(np.random.default_rng(seed + 1), tone, way, np.ones((h, w), np.float32) * 0.8) + 0.5 * tone
    grain = 0.5 + 0.5 * np.clip(0.5 * n(5, 2) + 0.5 * n(20, 4, 0.6) + 0.2 * hair + 0.25 * sand, -1, 1)
    low, edge = smooth(0.55, 0.05, vv + 0.18 * worn), np.minimum(np.minimum(uu, w / PX - uu), np.minimum(vv, h / PX - vv))
    spared = np.zeros((h, w), np.float32)
    for u, v, reach_ in kept:
        spared = np.maximum(spared, smooth(1.25, 0.75, np.hypot(uu - u, vv - v) / reach_ + 0.25 * worn))
    left = 0.86 - 0.46 * smooth(-0.1, 0.9, worn) - 0.50 * low + 0.45 * spared
    # ---- colour, then the drawing, which outlasts it
    keep = smooth(-0.12, 0.22, left - 0.55 * grain - 0.10)
    a = cover * np.clip(0.90 + 0.05 * hair - 0.08 * sand, 0.2, 1.0) * (0.22 + 0.74 * keep)
    value = lime * (1 - a) + painted * a
    g = inked * np.clip(0.86 + 0.12 * hair - 0.08 * sand, 0.1, 1.0) * (0.55 + 0.45 * keep)
    value = value * (1 - g) + (ink * 0.92 + 8) * g
    colour = a * (1 - 0.5 * g)
    # ---- dry paint gone in scales, down to the pale coat
    flake = np.maximum(smooth(0.0, 0.05, n(70, 6, 0.70) + 0.45 * worn + 0.45 * low - 0.52), 0.8 * smooth(0.0, 0.08, n(18, 4, 0.7) + 0.5 * worn + 0.3 * low - 0.82)) * (1 - spared)
    # ---- the whitewash that never came off: in clouds towards the edges, and brushed on thick over what nobody was to see
    scale = n(130, 7, 0.72) + 0.95 * smooth(0.34, 0.02, edge + 0.06 * worn)
    white = np.maximum(0.90 * smooth(0.0, 0.035, scale - 0.80), 0.45 * smooth(0.0, 0.30, scale - 0.52)) * (0.75 + 0.25 * smooth(-0.6, 0.6, n(16, 3))) * (1 - 0.9 * spared)
    if limed is not None:
        cx, half = limed
        stroke_ = n(26, 3, stretch=(5.0, 0.55))
        over = smooth(0.10, -0.06, np.abs(uu - cx) - half + 0.10 * n(60, 4) + 0.05 * stroke_) * smooth(1.94, 1.80, vv + 0.08 * n(50, 4)) * smooth(0.36, 0.44, vv)
        over = over * np.clip(0.80 + 0.13 * stroke_ + 0.07 * n(60, 4), 0, 0.84) * (1 - 0.85 * smooth(0.24, 0.30, n(54, 6, 0.66) + 0.3 * n(170, 3)))
        white = np.maximum(white, over)
    chalk = 196 + 9 * cloud + 6 * lumps
    cut, gone = gouges(rng, h, w, faces) if faces else (np.zeros((h, w), np.float32),) * 2
    for cover_, what in ((0.86 * flake, lime + 6), (white, chalk), (0.75 * smooth(0.0, 0.5, gone), lime + 10), (0.90 * cut, lime + 14 - 26 * n(9, 2))):
        value = value * (1 - cover_) + what * cover_
        colour = colour * (1 - cover_)
    pit = smooth(0.55, 0.95, gone + 0.35 * n(12, 3)) * (gone > 0.2)
    value = value * (1 - pit) + (118 + 14 * fine + 10 * sand) * pit      # where the knife went through to the coarse coat
    # ---- water, smoke, cracks, dirt
    run = smooth(0.35, 1.0, noise(rng, 1, w, 46, 4, 0.6)[0][None, :] + 0.25 * n(200, 3)) * smooth(0.2, 1.6, vv + 0.5 * noise(rng, 1, w, 70, 2)[0][None, :])
    value *= 1 - 0.40 * run * (0.8 + 0.4 * n(14, 3, stretch=(6.0, 0.6)))
    value *= (1 - 0.30 * smooth(0.55, 0.0, h / PX - vv + 0.3 * worn)) * (1 - 0.34 * low * smooth(-0.3, 0.7, n(50, 4, 0.6)))
    veil = 0.20 + 0.34 * smooth(-0.1, 0.9, n(300, 4))
    value += (146 - value) * veil * (0.5 + 0.6 * grain)
    colour = colour * (1 - 0.7 * veil)
    crack = crack_lines(rng, h, w, PX) if w > 2000 else np.zeros((h, w), np.float32)
    value *= (1 - 0.50 * crack) * (1 + 0.12 * cloud + 0.06 * lumps + 0.04 * sand)
    bugs = smooth(1.0, 1.24, n(6, 2) + 0.25 * worn)
    value = np.clip(value * (1 - 0.34 * bugs), 14, 214)
    base = np.array(PIGMENT["lime"])
    tint = base + (np.where(dye > 0.05, dye, 1.0) - base) * np.clip(0.78 * colour, 0, 1)[..., None]
    albedo = np.clip(value[..., None] * tint, 0, 255)
    height = 0.0024 * n(240, 3) + 0.0004 * lumps + 0.00016 * fine + 0.00006 * hair * a + 0.0010 * white - 0.0008 * flake - 0.0010 * crack - 0.0012 * cut - 0.0050 * ndimage.gaussian_filter(pit, 1.0) + 0.0012 * pit * n(16, 3)
    rough = np.clip(0.92 + 0.04 * cloud + 0.03 * white + 0.05 * pit - 0.05 * a, 0.7, 1.0)
    return albedo, height, rough


def outline(width, holes, seed):
    """How far the whitewash has come off: the ragged polygons, corner by corner in metres."""
    import shapely
    from shapely.geometry import Polygon
    from shapely.ops import unary_union
    rng = np.random.default_rng(seed)
    step, wob = 0.045, lambda count, cell: noise(rng, 1, max(count, 4), cell, 4, 0.62)[0]

    def side(a, b, inward):
        k = max(4, int(np.hypot(*np.subtract(b, a)) / step))
        t = np.linspace(0, 1, k, endpoint=False)[:, None]
        off = np.clip(0.055 + 0.055 * wob(k, 16) + 0.020 * wob(k, 3), 0.012, 0.2)[:, None]
        return np.array(a) + (np.array(b) - a) * t + np.array(inward) * off
    c = [(0, 0), (width, 0), (width, HIGH), (0, HIGH)]
    ring = np.concatenate([side(c[i], c[(i + 1) % 4], n) for i, n in enumerate(((0, 1), (-1, 0), (0, -1), (1, 0)))])
    shown = Polygon(ring).buffer(0)
    gone = []
    for x, y, ru, rv in holes:
        t = np.linspace(0, 2 * np.pi, 44, endpoint=False)
        k = 1 + 0.28 * noise(rng, 1, 44, 9, 4, 0.6)[0]
        gone.append(Polygon(np.stack([x + ru * k * np.cos(t), y + rv * k * np.sin(t)], 1)).buffer(0))
    gone = unary_union(gone) if gone else Polygon()
    parts = lambda g: [[[round(px, 4), round(py, 4)] for px, py in p.exterior.coords[:-1]] for p in shapely.get_parts(g) if p.geom_type == "Polygon" and p.area > 0.004]
    return parts(shown), parts(gone)


def main():
    preview = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--preview=")), None)
    pictures = [("right", 3.08, 1.06, LONG, long_wall, DOOR, HOLES, 1564), ("back", 0.40, 0.98, PANEL, lambda: saint("S REGVLA", regola, 501), None, [], 1565), ("back", 5.35, 0.98, PANEL, lambda: saint("S MICHAEL", michael, 541), None, [], 1566)]
    colour, height, rough, places, at = [], [], [], [], 0
    for wall_name, u, v, wide, draw, limed, holes, seed in pictures:
        wall, faces, kept = draw()
        if preview:
            clean = np.full((wall.h, wall.w, 3), 178.0, np.float32)
            dye = wall.dye.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType)[..., :3].astype(np.float32) / 110.0
            for which in (0, 1):
                s = wall.array(which)
                al = s[..., 3:4] / 255.0
                clean = clean * (1 - al) + s[..., :3] * al * (np.where(dye > 0.05, dye, 1.0) if which == 0 else 1.0)
            Image.fromarray(np.clip(clean, 0, 255).astype(np.uint8)).resize((wall.w // 4, wall.h // 4), Image.LANCZOS).save(os.path.join(preview, "clean_%d.png" % at))
        if "--clean" not in sys.argv:
            for all_, one in zip((colour, height, rough), age(wall, faces, kept, limed, seed)):
                all_.append(one)
        shown, gone = outline(wide, holes, seed + 9)
        places.append({"wall": wall_name, "at_m": [u, v], "size_m": [round(wide, 4), round(HIGH, 4)], "uv": [at / SHEET[0], round(wide * PX) / SHEET[0]], "shown_m": shown, "fallen_m": gone})
        at += round(wide * PX)
    if "--clean" in sys.argv:
        return
    os.makedirs(OUT, exist_ok=True)
    colour = np.concatenate(colour, 1).round().astype(np.uint8)
    Image.fromarray(colour).save(os.path.join(OUT, "albedo.png"), optimize=True)
    gy, gx = np.gradient(ndimage.gaussian_filter(np.concatenate(height, 1), 0.6), 1.0 / PX)
    normal = np.stack([-gx, gy, np.ones_like(gx)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    Image.fromarray(((normal * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(os.path.join(OUT, "normal.png"), optimize=True)
    r = Image.fromarray((np.concatenate(rough, 1) * 255).round().astype(np.uint8))
    r.resize((r.width // 2, r.height // 2), Image.BOX).save(os.path.join(OUT, "roughness.png"), optimize=True)
    with open(PLACES, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(places, fh, separators=(",", ":"))
        fh.write("\n")
    if preview:
        Image.fromarray(colour).save(os.path.join(preview, "aged.png"))


if __name__ == "__main__":
    main()
