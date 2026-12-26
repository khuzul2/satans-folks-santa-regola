"""The living of the Dance of Death (tools/forge/paint_dance.py): heads, hands and the clothes of the thirteen, the child.
Everybody walks to the left (-x), so a head usually looks there (mirror=True)."""
import math

import numpy as np

from dance_brush import SOOT, curve, ellipse, frame, grey, reach, tube, turned

SKIN = 206
SKIN_D = 160
WHITE = 226
WHITE_D = 172
BLACK = 34
BLACK_L = 62


def hand(f, at, angle, kind="open", side=1, size=1.0, fill=SKIN, dark=SKIN_D):
    """A hand from the wrist `at` along `angle`; side +1: the thumb on the left of that direction."""
    A = lambda a: np.array([math.cos(math.radians(a)), math.sin(math.radians(a))])
    ax, ay = A(angle), A(angle + 90) * side
    L = lambda x, y: tuple(np.array(at) + size * (ax * x + ay * y))
    if kind == "fist":
        f.shape([L(-0.8, -1.9), L(-0.6, 2.0), L(2.2, 3.0), L(5.0, 2.7), L(6.0, 0.8), L(5.8, -1.8), L(4.2, -3.0), L(1.6, -2.8)], fill, w=0.85, shade=dark, shade_by=(0.7, 0.5))
        for y in (1.2, -0.3, -1.7):
            f.stroke([L(5.7, y), L(3.4, y - 0.1)], 0.6, taper=(0, 0.5))
        f.shape([tube([L(0.6, 2.2), L(3.0, 1.7), L(3.7, -0.9)], [1.9, 1.9, 1.5])], fill, w=0.7, smooth=False)
        return
    kinds = {
        "open": [(-20, 6, 6), (-7, 4, 4), (5, -2, -4), (18, -8, -8)],
        "splay": [(-32, 12, 12), (-12, 8, 8), (9, -2, -6), (30, -10, -12)],
        "point": [(-16, -84, -80), (-6, -84, -80), (3, -84, -80), (6, 0, -2)],
        "hold": [(-12, -40, -42), (-4, -42, -44), (4, -46, -46), (12, -48, -48)],
        "limp": [(-12, -24, -26), (-4, -24, -26), (4, -22, -26), (12, -20, -22)],
        "flat": [(-5, 2, 2), (-2, 1, 1), (1, 0, 0), (4, 0, 0)],
    }[kind]
    for i, (k, j1, j2) in enumerate(kinds):
        a = angle + side * k
        pts = [np.array(L(2.4, 1.05 * (i - 1.5)))]
        for length, turn in ((2.3, 0.0), (2.4, j1), (1.9, j2)):
            a += side * turn
            pts.append(pts[-1] + size * length * A(a))
        f.shape([tube([tuple(p) for p in pts], [1.9 * size, 1.75 * size, 1.6 * size, 1.2 * size], step=0.4)], fill, w=0.62, smooth=False)
    spread = 52 if kind in ("open", "splay") else 26
    a = angle + side * spread
    p0 = np.array(L(0.6, 1.6))
    p1 = p0 + size * 2.4 * A(a)
    p2 = p1 + size * 2.1 * A(a - side * (14 if spread > 30 else 34))
    f.shape([tube([tuple(p0), tuple(p1), tuple(p2)], [2.1 * size, 1.9 * size, 1.3 * size], step=0.4)], fill, w=0.7, smooth=False)
    palm = [L(-1.2, -1.7), L(-1.0, 1.8), L(1.6, 2.4), L(4.0, 2.2), L(4.3, 0), L(4.0, -2.4), L(1.4, -2.3)]
    f.shape(palm, fill, w=0.7)
    f.shape([L(0.4, -1.5), L(0.6, 1.5), L(3.6, 1.6), L(4.9, 1.2), L(4.9, -1.4), L(3.4, -1.7)], fill, w=0)
    f.stroke([L(1.0, 1.5), L(2.4, 0.4), L(2.2, -1.2)], 0.4, color=110)


# ------------------------------------------------------------------------------------------------ heads

FACE34 = [(-0.30, 0.86), (-0.05, 0.99), (0.20, 0.92), (0.325, 0.76), (0.345, 0.60), (0.315, 0.535), (0.35, 0.43), (0.315, 0.27), (0.245, 0.08), (0.15, 0.005),
          (0.05, 0.02), (-0.09, 0.12), (-0.215, 0.29), (-0.27, 0.45), (-0.38, 0.62)]
PROF = [(-0.42, 0.86), (-0.16, 1.0), (0.12, 0.97), (0.295, 0.82), (0.315, 0.66), (0.30, 0.565), (0.36, 0.47), (0.425, 0.365), (0.385, 0.325), (0.315, 0.31),
        (0.345, 0.25), (0.315, 0.205), (0.335, 0.165), (0.295, 0.12), (0.325, 0.05), (0.26, -0.02), (0.14, 0.0), (0.0, 0.09), (-0.11, 0.24), (-0.20, 0.42), (-0.42, 0.55)]


class Head:
    """A head whose chin point is `at`. Lay hair and hats over it with self.T (unit head: 0 chin, 1 crown, looking to +x)."""

    def __init__(self, f, at, size=15.5, angle=0.0, kind="34", mirror=True, skin=SKIN, dark=SKIN_D):
        self.f, self.at, self.size, self.angle, self.kind, self.mirror, self.skin, self.dark = f, at, size, angle, kind, mirror, skin, dark

    def T(self, pts):
        return turned(pts, self.at, self.angle * (1 if self.mirror else -1) * -1 if False else self.angle, self.size, self.mirror)

    def shape(self, pts, fill, **kw):
        return self.f.shape(self.T(pts), fill, **kw)

    def line(self, pts, w=0.7, **kw):
        self.f.stroke(self.T(pts), w, **kw)

    def face(self, mouth="flat", brow=0.0, gaunt=0.0, old=0.0, wide=1.0, look=0.03, stubble=0.0, ear=True, jowl=0.0):
        f = self.f
        base = FACE34 if self.kind == "34" else PROF
        pts = []
        for x, y in base:
            if gaunt and 0.15 < y < 0.45:
                x -= 0.035 * gaunt * (1 if x > 0 else -1)
            if jowl and y < 0.4:
                x += 0.05 * jowl * (1 if x > 0 else -1.2)
            pts.append((x, y))
        self.shape(pts, self.skin, w=0.9, shade=self.dark, shade_by=(1.4, 0.5))
        lean = 1.0 if not jowl else 0.45
        if self.kind == "34":      # what lies under the skin: cheekbone, eye pits, the pinched nose
            patches = (([(-0.20, 0.42), (-0.05, 0.36), (0.05, 0.24), (0.03, 0.10), (-0.08, 0.12), (-0.20, 0.27)], 0.42 * lean), ([(-0.27, 0.78), (-0.15, 0.74), (-0.12, 0.56), (-0.24, 0.50)], 0.30),
                       ([(0.125, 0.56), (0.185, 0.50), (0.20, 0.35), (0.135, 0.33)], 0.30), ([(0.09, 0.305), (0.24, 0.30), (0.22, 0.24), (0.11, 0.245)], 0.32), ([(0.09, 0.155), (0.23, 0.155), (0.21, 0.095), (0.12, 0.09)], 0.28),
                       ([(0.27, 0.36), (0.32, 0.38), (0.29, 0.20), (0.24, 0.17)], 0.25 * lean))
        else:
            patches = (([(-0.02, 0.44), (0.14, 0.38), (0.22, 0.24), (0.14, 0.10), (0.02, 0.22)], 0.42 * lean), ([(-0.02, 0.80), (0.12, 0.76), (0.12, 0.58), (0.0, 0.54)], 0.28),
                       ([(0.27, 0.32), (0.34, 0.31), (0.33, 0.25), (0.26, 0.24)], 0.30), ([(0.24, 0.13), (0.31, 0.13), (0.29, 0.08), (0.22, 0.08)], 0.30))
        for q, a in patches:
            self.f.soft(self.T(q), 26, a, 0.55)
        if self.kind == "34":
            self._features34(mouth, brow, gaunt, old, wide, look)
            if ear:
                self.shape([(-0.27, 0.56), (-0.21, 0.55), (-0.195, 0.44), (-0.235, 0.36), (-0.275, 0.42)], self.skin, w=0.6)
                self.line([(-0.255, 0.52), (-0.225, 0.47), (-0.245, 0.41)], 0.35)
        else:
            self._features_prof(mouth, brow, gaunt, old, wide, look)
            if ear:
                self.shape([(-0.16, 0.58), (-0.06, 0.60), (-0.03, 0.50), (-0.08, 0.37), (-0.14, 0.37), (-0.17, 0.48)], self.skin, w=0.65)
                self.line([(-0.12, 0.55), (-0.07, 0.53), (-0.09, 0.43)], 0.4)
        if stubble:
            r = np.random.default_rng(5)
            for _ in range(int(60 * stubble)):
                x, y = r.uniform(-0.15, 0.27), r.uniform(0.04, 0.22)
                p = self.T([(x, y)])[0]
                f.dot(p[0], p[1], 0.14, 90)

    def _eye(self, x, y, w, h, look, brow, side):
        """A tired eye deep in its socket, half shut."""
        self.f.soft(self.T([(x - w * 1.5, y + h * 1.6), (x, y + h * 2.4), (x + w * 1.5, y + h * 1.4), (x + w * 1.2, y - h * 1.6), (x, y - h * 2.0), (x - w * 1.3, y - h * 1.2)]), 30, 0.34, 0.45)
        w, h = w * 0.80, h * 0.78
        self.shape([(x - w, y - 0.005), (x - w * 0.4, y + h * 0.8), (x + w * 0.45, y + h * 0.75), (x + w, y), (x + w * 0.3, y - h * 0.75), (x - w * 0.5, y - h * 0.7)], min(self.skin + 14, 232), w=0)
        p = self.T([(x + look, y + h * 0.25)])[0]
        self.f.dot(p[0], p[1], h * 0.62 * self.size, SOOT)
        self.line([(x - w * 1.2, y - 0.014), (x - w * 0.4, y + h * 0.8), (x + w * 0.45, y + h * 0.75), (x + w * 1.15, y - 0.008)], 0.60, taper=(0.3, 0.2))
        self.line([(x - w * 0.8, y - h * 0.7), (x, y - h * 1.3), (x + w * 0.9, y - h * 0.7)], 0.34)

    def _features34(self, mouth, brow, gaunt, old, wide, look):
        d = look
        self._eye(0.025, 0.515, 0.085, 0.040 * wide, d, brow, 1)
        self._eye(0.255, 0.520, 0.055, 0.038 * wide, d * 0.8, brow, -1)
        self.line([(-0.09, 0.60 - brow), (0.01, 0.645), (0.12, 0.60 + brow)], 0.62, taper=(0.5, 0.2))
        self.line([(0.215, 0.60 + brow), (0.27, 0.64), (0.33, 0.605 - brow)], 0.55, taper=(0.2, 0.5))
        self.line([(0.15, 0.575), (0.185, 0.50), (0.235, 0.395), (0.265, 0.345), (0.235, 0.315), (0.185, 0.318)], 0.6, taper=(0.4, 0.1))
        self.line([(0.145, 0.375), (0.125, 0.335), (0.155, 0.318)], 0.55)
        self._mouth(0.165, 0.205, 0.095, mouth)
        if gaunt:
            self.line([(-0.07, 0.40), (-0.02, 0.31), (0.03, 0.17)], 0.55 * gaunt, color=70)
            self.line([(0.31, 0.38), (0.285, 0.29), (0.27, 0.20)], 0.45 * gaunt, color=70)
            self.shape([(-0.10, 0.36), (-0.02, 0.33), (0.03, 0.18), (-0.03, 0.16), (-0.12, 0.26)], (self.dark + self.skin) // 2, w=0)
        self.line([(0.115, 0.33), (0.07, 0.27), (0.062, 0.21)], 0.45)
        self.line([(-0.045, 0.455), (0.03, 0.435), (0.09, 0.46)], 0.35, color=90)
        if old:
            for y in (0.70, 0.755, 0.81):
                self.line([(-0.02, y), (0.10, y + 0.02), (0.24, y - 0.01)], 0.38 * old, color=80)
            self.line([(-0.11, 0.53), (-0.16, 0.56)], 0.35)
            self.line([(-0.11, 0.51), (-0.17, 0.50)], 0.35)
            self.line([(0.02, 0.24), (0.0, 0.14)], 0.4)
        self.line([(0.12, 0.085), (0.17, 0.10), (0.215, 0.085)], 0.4, color=90)

    def _features_prof(self, mouth, brow, gaunt, old, wide, look):
        self.shape([(0.13, 0.515), (0.20, 0.555 + 0.01 * wide), (0.262, 0.53), (0.25, 0.49), (0.18, 0.485)], min(self.skin + 14, 232), w=0)
        p = self.T([(0.222, 0.52)])[0]
        self.f.dot(p[0], p[1], 0.024 * self.size, SOOT)
        self.line([(0.11, 0.505), (0.19, 0.555 + 0.01 * wide), (0.27, 0.53)], 0.75)
        self.line([(0.15, 0.49), (0.21, 0.475), (0.25, 0.49)], 0.4)
        self.line([(0.10, 0.60 - brow), (0.20, 0.635), (0.305, 0.60 + brow)], 0.7, taper=(0.5, 0.2))
        self.line([(0.365, 0.375), (0.33, 0.365), (0.325, 0.33)], 0.55)
        self.line([(0.29, 0.35), (0.235, 0.28), (0.235, 0.21)], 0.5)
        y = 0.205
        if mouth in ("open", "cry"):
            self.shape([(0.335, 0.235), (0.27, 0.235), (0.225, 0.19), (0.26, 0.145), (0.33, 0.155)], SOOT, w=0.4)
        else:
            up = {"sad": -0.035, "grin": 0.05, "flat": 0.0}[mouth]
            self.line([(0.335, y), (0.28, y + 0.004), (0.215, y + up)], 0.8, taper=(0.1, 0.4))
        if gaunt:
            self.shape([(0.02, 0.42), (0.13, 0.36), (0.18, 0.20), (0.10, 0.16), (0.02, 0.26)], (self.dark + self.skin) // 2, w=0)
            self.line([(0.04, 0.43), (0.14, 0.37), (0.17, 0.24)], 0.55 * gaunt, color=70)
        if old:
            for q in (0.70, 0.76, 0.82):
                self.line([(0.08, q), (0.18, q + 0.015), (0.27, q - 0.01)], 0.38 * old, color=80)
            self.line([(0.09, 0.51), (0.04, 0.54)], 0.35)
            self.line([(0.09, 0.49), (0.03, 0.48)], 0.35)

    def _mouth(self, x, y, w, mouth):
        if mouth in ("open", "cry"):
            h = 0.075 if mouth == "cry" else 0.05
            self.shape([(x - w * 0.75, y + 0.01), (x, y + h * 0.7), (x + w * 0.75, y + 0.01), (x + w * 0.5, y - h * 0.9), (x, y - h * 1.2), (x - w * 0.5, y - h * 0.9)], SOOT, w=0.4)
            return
        up = {"sad": -0.045, "grin": 0.045, "flat": -0.006}[mouth]
        self.line([(x - w, y + up), (x - w * 0.45, y + 0.004), (x, y - 0.006), (x + w * 0.45, y + 0.004), (x + w, y + up * 0.9)], 0.8, taper=0.2)
        self.line([(x - w * 0.4, y - 0.045), (x, y - 0.058), (x + w * 0.4, y - 0.045)], 0.45, color=70)

    def locks(self, roots, fill, w=0.55, width=0.07, line=SOOT):
        """Locks of hair or beard: each a list of points, broad at its root, ending in a tip."""
        for r in roots:
            pts = self.T(r)
            k = len(pts)
            ws = [self.size * width * (0.8 if i == 0 else 1.0 if i < k - 1 else 0.15) for i in range(k)]
            self.f.shape([tube(pts, ws, step=0.4)], fill, w=w, line=line, smooth=False)


# ------------------------------------------------------------------------------------------------ parts of dress

def shoe(f, ankle, way=-1, angle=0.0, fill=BLACK, size=1.0, light=BLACK_L, long=0.0, high=0.0):
    p = [(-3.6, -4.0), (-3.7, -1.0), (-2.6, 2.0 + high), (2.4, 2.0 + high), (3.2, 0.2), (6.6, -1.3), (9.6 + long, -2.2), (10.0 + long, -3.9), (5.0, -4.2), (0.5, -4.0)]
    f.shape(turned([(x * way, y) for x, y in p], ankle, angle, size), fill, w=0.95, light=light, light_by=(0.5, 0.7))


def bare_foot(f, ankle, way=-1, angle=0.0, size=1.0):
    p = [(-3.3, -4.0), (-3.4, -1.4), (-2.1, 1.6), (2.0, 1.6), (3.0, 0.0), (6.4, -1.8), (9.2, -2.6), (10.0, -3.6), (8.4, -4.2), (4.6, -4.0), (2.4, -3.3), (0.2, -4.0)]
    T = lambda q: turned([(x * way, y) for x, y in q], ankle, angle, size)
    f.shape(T(p), SKIN, w=0.9, shade=SKIN_D, shade_by=(0.3, 0.7))
    for x in (7.0, 7.9, 8.8):
        f.stroke(T([(x, -2.4 - (x - 7) * 0.3), (x + 0.3, -3.7)]), 0.4, taper=0)
    f.dot(*T([(-0.4, -0.6)])[0][:2], 0.45, 120)


def leg(f, hip, ankle, bend, fill, dark, way=-1, l1=25.0, l2=23.5, thick=1.0, w=1.0):
    """A leg in hose, or bare: thigh, knee and the swell of the calf behind."""
    knee, a = reach(hip, ankle, l1, l2, bend)
    g, s = frame(hip, knee), frame(knee, a)
    back = 1.0 if way < 0 else -1.0       # the calf is behind the shin
    d = np.array(a) - knee
    n = np.array([-d[1], d[0]])
    sgn = 1.0 if n[0] * back > 0 else -1.0
    pts = [tuple(hip), tuple(g(0.5, 0.0)), tuple(g(0.9)), tuple(knee), tuple(s(0.12, 0.2 * sgn)), tuple(s(0.36, 1.0 * sgn)), tuple(s(0.7, 0.4 * sgn)), tuple(a)]
    ws = [11.0 * thick, 9.4 * thick, 7.2 * thick, 7.0 * thick, 6.4 * thick, 7.7 * thick, 5.0 * thick, 4.0 * thick]
    path = f.limb(pts, ws, fill, shade=dark, shade_by=(1.7, 0.2), w=w)
    f.stroke([tuple(s(-0.05, -2.2 * sgn)), tuple(s(0.03, -0.9 * sgn)), tuple(s(-0.02, 1.0 * sgn))], 0.5)
    return knee, a, path


def sleeve(f, shoulder, wrist, bend, fill, dark, widths=(8.0, 7.6, 7.0, 6.2, 4.6), l1=17.0, l2=14.5, w=1.0, folds=True):
    elbow, h = reach(shoulder, wrist, l1, l2, bend)
    g, s = frame(shoulder, elbow), frame(elbow, h)
    f.limb([tuple(shoulder), tuple(g(0.5)), tuple(elbow), tuple(s(0.5)), tuple(h)], widths, fill, shade=dark, shade_by=(1.1, 0.8), w=w)
    if folds:
        into = (np.array(shoulder) + h) * 0.5 - elbow
        size = float(np.linalg.norm(into))
        if size > 1.5:
            into = into / size
            along = np.array([-into[1], into[0]])
            root = elbow + into * widths[2] * 0.42
            for k, l in ((-1.0, 0.5), (0.0, 0.62), (1.0, 0.45)):
                f.stroke([tuple(root - into * 0.8 + along * k * 1.7), tuple(root - into * widths[2] * l * 0.5 + along * k * 1.9), tuple(root - into * widths[2] * l + along * k * 3.0)], 0.5, taper=(0.25, 0.7))
    return elbow, h


def folds(f, lines, w=0.7, color=SOOT, alpha=1.0, taper=(0.15, 0.55)):
    """Folds of cloth. On black cloth (a light colour is asked for) only a dull ridge shows."""
    for l in lines:
        if color == SOOT or color < 60:
            f.fold(l, w)
        else:
            f.fold(l, 0.0, 0.7)
            f.stroke(l, w * 1.5, 100, 0.35, taper)


def neck(f, a, b, w=7.0, skin=SKIN):
    f.limb([a, b], [w * 1.15, w], skin, w=0.85, shade=SKIN_D, shade_by=(2.0, -0.6))


# ------------------------------------------------------------------------------------------------ the thirteen

def inquisitor(f):
    """Vigilio: very tall, dark plate, white tabard with a black cross, a wide hat; the warrant with its seal held up."""
    leg_plate(f, (4.5, 50), (8.5, 4), -1)
    leg_plate(f, (-4, 50), (-6.5, 4), -1)
    e, h = sleeve(f, (12.0, 78), (22.8, 91), -1, 58, 36, (8.4, 7.4, 6.8, 6.4, 5.4), l1=14, l2=13.5, folds=False)
    plate_lines(f, (12.0, 78), e, h)
    f.shape([(-9.5, 81), (-4, 84.5), (4, 84.5), (10, 81), (11.5, 72), (9.5, 62), (12.5, 44), (15.0, 29.5), (7, 27.8), (1, 28.8), (-6, 27.2), (-13.0, 29.0), (-11.5, 44), (-9.0, 62), (-11.5, 72)],
            WHITE, shade=WHITE_D, shade_by=(2.8, 0.5))
    f.shape([[(-2.2, 80.5, 1), (2.2, 80.5, 1), (2.6, 33.5, 1), (-2.4, 33.0, 1)], [(-9.6, 71.5, 1), (10.0, 72.0, 1), (9.6, 67.4, 1), (-9.2, 67.0, 1)]], BLACK, w=0.5)
    folds(f, [[(-8.5, 60), (-9.5, 46), (-10.5, 31)], [(-5.5, 58), (-6.5, 44), (-6.6, 30)], [(6.0, 58), (7.5, 45), (8.6, 30)], [(9.0, 60), (10.4, 46), (12.2, 32)]])
    f.shape([(-9.6, 63.2), (0, 61.6), (10, 63.2), (10, 60.4), (0, 58.8), (-9.6, 60.4)], BLACK, w=0.7)
    for x, m in ((-11.5, 1), (12, -1)):
        f.shape([(x - 5.5, 79), (x - 3, 84.0), (x + 2.5, 84.4), (x + 5.5, 79.5), (x + 4.6, 75), (x - 4.6, 75)], 64, light=120, light_by=(1.2, -0.6))
        folds(f, [[(x - 4.6, 78.6), (x, 80.4), (x + 4.8, 78.6)]], 0.5)
    e, h = sleeve(f, (-12.0, 77.5), (-18.5, 52), 1, 58, 36, (8.4, 7.4, 6.8, 6.4, 5.4), folds=False)
    plate_lines(f, (-12.0, 77.5), e, h)
    hand(f, h, 232, "splay", -1, 1.0, 70, 40)
    # the gorget and the head
    f.shape([(-5.2, 81.6), (-4.4, 87.2), (4.2, 87.2), (5.4, 81.6), (0, 80.2)], 64, light=120, light_by=(1.0, 0.0))
    d = Head(f, (-1.0, 85.4), 16.0, 3)
    d.face("flat", -0.02, gaunt=1.0, old=0.6, look=-0.02)
    d.locks([[(0.10, 0.10), (0.13, -0.05), (0.16, -0.20)], [(0.17, 0.10), (0.20, -0.04), (0.18, -0.22)], [(0.22, 0.12), (0.25, 0.0), (0.20, -0.17)]], 78, 0.5)
    d.locks([[(0.165, 0.275), (0.08, 0.255), (0.02, 0.17)], [(0.18, 0.275), (0.25, 0.255), (0.29, 0.18)]], 78, 0.45, 0.055)
    d.shape([(-0.33, 0.70), (-0.24, 1.06), (-0.14, 1.20), (0.06, 1.22), (0.20, 1.16), (0.30, 0.98), (0.36, 0.72), (0.0, 0.66)], 40, light=88, light_by=(1.0, 0.0))
    d.shape([(-1.02, 0.64), (-0.70, 0.80), (-0.32, 0.77), (0.02, 0.72), (0.36, 0.77), (0.72, 0.83), (1.02, 0.72), (0.74, 0.63), (0.36, 0.62), (0.0, 0.60), (-0.36, 0.61), (-0.74, 0.58)], 34, light=84, light_by=(0.0, -0.7))
    d.line([(-0.31, 0.79), (0.0, 0.745), (0.34, 0.79)], 1.0, color=150)
    # the warrant
    sheet = [(15.0, 95.5, 1), (30.5, 97.0, 1), (29.6, 107), (30.6, 116.6, 1), (15.8, 115.0, 1), (15.8, 105)]
    f.shape(sheet, 238, shade=190, shade_by=(1.4, 0.8), w=0.9)
    for i in range(5):
        f.stroke([(17.8, 112.2 - i * 2.7), (22, 112.8 - i * 2.7), (28.0 - (i % 2) * 2, 113.2 - i * 2.7)], 0.55, color=60, taper=0.05)
    f.stroke([(23, 97), (23.6, 92.5)], 1.1)
    f.shape([ellipse(23.8, 90.2, 2.8, 2.9)], 60, w=0.8, smooth=False)
    f.stroke([(23.8, 91.6), (23.8, 88.8)], 0.6, color=170, taper=0)
    f.stroke([(22.6, 90.6), (25.0, 90.6)], 0.6, color=170, taper=0)
    hand(f, (22.4, 91), 88, "fist", 1, 1.0, 70, 40)
    return {"breast": (0, 74), "hand": (-17.4, 53.0), "top": 106}


def leg_plate(f, hip, ankle, bend):
    knee, a, _ = leg(f, hip, ankle, bend, 58, 34, -1, thick=1.0)
    f.shape([ellipse(knee[0] - 0.6, knee[1], 4.2, 4.6)], 74, light=130, light_by=(1.0, -0.6), smooth=False)
    s = frame(knee, a)
    f.stroke([tuple(s(0.2, -1.6)), tuple(s(0.55, -1.5)), tuple(s(0.9, -0.8))], 0.9, color=128)
    shoe(f, tuple(a), -1, 0, 50, 1.0, 104)


def plate_lines(f, sh, e, h):
    g, s = frame(sh, e), frame(e, h)
    f.shape([ellipse(e[0], e[1], 3.9, 3.9)], 74, light=130, light_by=(0.9, -0.5), smooth=False, w=0.8)
    for q, t in ((g, 0.55), (g, 0.75), (s, 0.45)):
        f.stroke([tuple(q(t, 3.2)), tuple(q(t + 0.04, 0)), tuple(q(t, -3.2))], 0.5, color=16, taper=0)
    f.stroke([tuple(s(0.3, 1.4)), tuple(s(0.6, 1.3)), tuple(s(0.85, 1.0))], 0.8, color=128)
    f.limb([tuple(s(0.80)), tuple(s(1.02))], [6.4, 7.4], 74, w=0.8, light=130, light_by=(0.8, -0.4))


def baron(f):
    """The Baron as a lord: gown with a broad fur collar, chain, feathered beret, sword; his arms are too long."""
    # the gown hangs open behind the legs
    f.shape([(-10, 80), (0, 84), (11, 80), (15.5, 66), (17, 48), (19.5, 25), (10, 22.5), (0, 24), (-9, 22.0), (-17.0, 25), (-15.5, 48), (-14.5, 66)], BLACK, light=66, light_by=(1.4, 0.2))
    folds(f, [[(13, 60), (14.5, 44), (16, 27)], [(-13.4, 58), (-14, 42), (-14.4, 27)]], 0.7, 96)
    leg(f, (4, 50), (9.0, 4), 1, 196, 140, 1)
    leg(f, (-4, 50), (-6.0, 4), -1, 196, 140, -1)
    for x, y in ((-6.6, 23.0), (6.9, 23.0)):
        f.shape([(x - 4.4, y + 1.4), (x + 4.2, y + 1.4), (x + 4.2, y - 1.0), (x - 4.4, y - 1.0)], BLACK, w=0.5)
    shoe(f, (9.0, 4), 1, 0, BLACK, 1.0, long=0.6)
    shoe(f, (-6.0, 4), -1, 0, BLACK, 1.0, long=0.6)
    # sword behind the thigh
    f.limb([(10.5, 59), (24.5, 30)], [2.6, 1.7], 60, w=0.8)
    # slashed trunk hose and doublet
    f.shape([(-8.6, 60), (0, 61.5), (8.6, 60), (11.4, 51), (8.4, 43.5), (2.0, 43.8), (0, 47.5), (-2.2, 43.8), (-8.6, 43.5), (-11.4, 51)], 96, shade=62, shade_by=(1.6, 0.5))
    for x in (-8.4, -5.4, -2.6, 2.8, 5.6, 8.4):
        f.limb([(x * 0.86, 59.0), (x * 1.08, 51.5), (x * 0.9, 45.2)], [1.0, 2.3, 0.9], 208, w=0.5)
    f.shape([(-8.6, 82), (0, 83.5), (8.6, 82), (9.4, 72), (8.0, 61.5), (0, 58.6), (-8.0, 61.5), (-9.4, 72)], 92, shade=60, shade_by=(1.6, 0.4))
    for y in (76, 71, 66):
        for x in (-4.6, 4.6):
            f.limb([(x - 1.1, y + 1.4), (x + 1.1, y - 1.6)], [0.9, 1.0], 214, w=0.45)
    f.stroke([(0, 82), (0, 60)], 0.6)
    # the fur collar, broad over the shoulders and down the front
    left = [(-3.2, 85.5), (-9.5, 84.0), (-15.0, 78.5), (-14.4, 70), (-12.5, 58), (-13.5, 40), (-14.5, 24.5), (-10.0, 23.4), (-9.0, 40), (-8.0, 58), (-7.6, 70), (-5.0, 78)]
    f.shape(left, 200, shade=150, shade_by=(1.0, 0.4))
    f.shape([(-x, y) for x, y in left], 200, shade=150, shade_by=(1.4, 0.4))
    r = np.random.default_rng(12)
    for s in (-1, 1):
        for t in np.linspace(0.04, 0.97, 17):
            y = 83 - t * 58
            x = np.interp(y, [24, 40, 58, 70, 78, 84], [12.2, 11.2, 10.2, 10.6, 9.6, 6.6]) + r.uniform(-1.6, 1.6)
            f.stroke([(s * x, y), (s * (x + r.uniform(-0.6, 0.6)), y - 2.3)], 0.75, taper=(0.1, 0.6))
    # chain with a badge
    pts = curve([(-8.0, 82), (-5.5, 74.5), (0, 71.5), (5.5, 74.5), (8.0, 82)], step=2.3)
    for p in pts:
        f.dot(p[0], p[1], 1.25, SOOT)
        f.dot(p[0], p[1], 0.75, 222)
    f.shape([ellipse(0, 69.0, 2.5, 2.7)], 222, w=0.8, smooth=False)
    f.stroke([(0, 70.4), (0, 67.6)], 0.6)
    # sleeves: puffed above, long and narrow below
    for s, tgt, bd in ((1, (16.0, 55.5), 1), (-1, (-19.5, 101.0), -1)):
        e, h = sleeve(f, (s * 13.6, 77), tgt, bd * s if s > 0 else 1, 72, 44, (7.0, 7.2, 6.6, 5.8, 4.4), l1=18.5, l2=17.5, folds=False)
        g = frame((s * 13.6, 79), e)
        f.limb([tuple(g(-0.1)), tuple(g(0.25)), tuple(g(0.62))], [8.0, 13.0, 8.0], BLACK, light=74, light_by=(1.1, -0.5))
        for q in (-3.2, 0, 3.2):
            f.limb([tuple(g(0.0, q * 0.6)), tuple(g(0.28, q)), tuple(g(0.54, q * 0.6))], [0.5, 1.5, 0.5], 212, w=0.45)
        u = frame(e, h)
        f.limb([tuple(u(0.94)), tuple(u(1.04))], [6.2, 6.6], WHITE, w=0.7)
        if s > 0:
            hand(f, h, -62, "hold", -1, 1.12, 214, 168)
        else:
            hand(f, h, 118, "limp", 1, 1.15, 214, 168)
        hold = h
    f.limb([(8.0, 57.6), (13.6, 61.4)], [1.5, 1.5], 190, w=0.7)       # the cross guard
    # head
    neck(f, (0, 82), (0, 88), 6.8, 214)
    f.shape([(-5.4, 84.2), (-3.0, 87.8), (0, 86.4), (3.2, 87.8), (5.6, 84.2), (0, 82.4)], WHITE, w=0.75)
    d = Head(f, (-0.6, 85.8), 15.8, 2, skin=218, dark=168)
    d.shape([(-0.44, 0.72), (-0.42, 0.40), (-0.35, 0.18), (-0.20, 0.16), (-0.16, 0.50), (-0.2, 0.75)], 44, light=80, light_by=(0.8, 0))
    d.face("grin", 0.02, gaunt=1.0, old=0.0, look=0.0, ear=False)
    d.line([(-0.04, 0.47), (0.03, 0.445), (0.10, 0.47)], 0.8, color=110)
    d.shape([(0.09, 0.115), (0.17, 0.14), (0.24, 0.11), (0.20, -0.05), (0.15, -0.10), (0.11, -0.03)], 44, w=0.6)
    d.locks([[(0.165, 0.27), (0.09, 0.26), (0.03, 0.235)], [(0.18, 0.27), (0.24, 0.26), (0.29, 0.24)]], 44, 0.35, 0.04)
    d.shape([(-0.50, 0.84), (-0.40, 1.06), (-0.10, 1.16), (0.22, 1.10), (0.46, 0.92), (0.44, 0.76), (0.20, 0.80), (-0.12, 0.78), (-0.40, 0.72)], BLACK, light=80, light_by=(1.0, -0.4))
    d.shape([(-0.42, 0.80), (-0.10, 0.86), (0.22, 0.87), (0.44, 0.83), (0.42, 0.75), (0.20, 0.78), (-0.12, 0.76), (-0.40, 0.70)], 60, w=0.7)
    plume = d.T([(-0.18, 0.96), (-0.46, 1.22), (-0.82, 1.30), (-1.14, 1.10)])
    f.shape([tube(plume, [1.0, 5.0, 5.2, 0.8])], WHITE, shade=WHITE_D, shade_by=(0.6, 0.8), smooth=False)
    f.stroke(plume, 0.6)
    q = curve(plume, step=1.7)
    for i in range(3, len(q) - 2):
        t = q[i + 1] - q[i - 1]
        t = t / np.linalg.norm(t)
        for s in (-1, 1):
            nn = np.array([-t[1], t[0]]) * s
            f.stroke([tuple(q[i]), tuple(q[i] + nn * 2.0 + t * 1.0)], 0.35, taper=(0, 0.7))
    return {"breast": (0, 75), "hand": (-20.5, 101.5), "top": 104}


def priest(f):
    """Tall and gaunt, a black cassock with a white collar strip, tonsured; he holds a crucifix against his partner."""
    f.shape([(-9.5, 80), (-3.4, 84.6), (3.4, 84.6), (9.8, 80), (10.4, 70), (8.4, 60), (11.0, 40), (14.5, 14), (16.5, 2.6), (8, 1.0), (0, 2.2), (-8, 0.8), (-15.0, 2.4), (-12.5, 16), (-9.5, 40), (-8.0, 60), (-10.2, 70)],
            BLACK, light=70, light_by=(1.5, 0.2))
    folds(f, [[(-6.0, 56), (-7.6, 36), (-11.0, 5)], [(-2.0, 56), (-3.0, 34), (-4.6, 4)], [(3.4, 55), (4.6, 32), (4.4, 5)], [(6.6, 57), (9.2, 34), (12.4, 6)], [(-6.4, 76), (-5.0, 68), (-5.6, 62)]], 0.85, 98)
    for y in np.arange(78, 8, -4.2):
        f.dot(-0.3, y, 0.62, 150)
    f.shape([(-8.6, 62.0), (0, 60.4), (8.8, 62.0), (8.8, 58.4), (0, 56.8), (-8.6, 58.4)], 52, w=0.6, light=96, light_by=(0.1, -0.6))
    f.limb([(4.8, 60), (5.8, 48), (5.0, 35)], [3.0, 3.6, 4.2], 52, w=0.6, light=96, light_by=(0.6, 0))
    shoe(f, (-6.5, 3.2), -1, 0, 24, 0.8)
    shoe(f, (5.5, 3.2), -1, 0, 24, 0.8)
    e, h = sleeve(f, (-9.6, 77), (-16.0, 54), 1, 44, 28, (8.0, 7.6, 7.4, 8.4, 9.4), folds=False)
    u = frame(e, h)
    f.limb([tuple(u(0.9)), tuple(u(1.08))], [4.6, 4.2], WHITE, w=0.6)
    hand(f, tuple(u(1.06)), 250, "splay", -1, 1.05)
    e, h = sleeve(f, (10.0, 77), (13.5, 95), -1, 44, 28, (8.0, 7.6, 7.2, 7.8, 8.6), folds=False)
    u = frame(e, h)
    f.limb([tuple(u(0.9)), tuple(u(1.08))], [4.6, 4.2], WHITE, w=0.6)
    # the crucifix
    f.limb([(12.2, 96), (15.0, 119)], [2.4, 2.4], 214, w=0.85)
    f.limb([(8.2, 112.2), (19.6, 110.8)], [2.3, 2.3], 214, w=0.85)
    f.limb([(14.3, 112.0), (13.8, 107.0), (13.5, 102.5)], [2.0, 1.8, 0.9], 120, w=0.5)
    f.limb([(10.0, 112.6), (14.2, 110.6), (18.4, 111.8)], [0.8, 1.0, 0.8], 120, w=0.4)
    f.dot(14.2, 113.6, 1.2, 90)
    hand(f, tuple(u(1.06)), 84, "fist", 1, 0.95)
    # collar and head
    neck(f, (0, 82), (-0.4, 89), 6.2)
    f.shape([(-4.0, 83.6), (-3.4, 86.6), (0, 85.6), (3.4, 86.6), (4.0, 83.6), (0, 82.4)], 240, w=0.75)
    f.shape([(-1.5, 83.4, 1), (1.3, 83.4, 1), (1.0, 78.4, 1), (-1.2, 78.4, 1)], 240, w=0.5)
    d = Head(f, (-1.2, 86.6), 15.8, 6, "prof")
    d.face("sad", 0.025, gaunt=1.1, old=1.0)
    d.shape([(-0.45, 0.60), (-0.46, 0.80), (-0.36, 0.90), (-0.10, 0.86), (0.12, 0.84), (0.27, 0.80), (0.24, 0.72), (0.06, 0.74), (-0.04, 0.66), (-0.07, 0.60), (-0.16, 0.60), (-0.20, 0.44), (-0.34, 0.46)], 70, w=0.75, light=120, light_by=(0.8, -0.3))
    for x in (-0.36, -0.28, -0.20, -0.10, 0.0, 0.10):
        d.line([(x, 0.86 - abs(x) * 0.02), (x - 0.02, 0.72 if x > -0.1 else 0.56)], 0.4, color=24)
    return {"breast": (0, 72), "hand": (-16.6, 52.0), "top": 103}


def captain(f):
    """Brucius: morion, breastplate, striped trunk hose, sash, halberd; he braces his legs against the pull."""
    f.limb([(18.5, 2), (17.2, 60), (16.0, 112)], [2.3, 2.3, 2.1], 178, w=0.85)
    # halberd head
    f.shape([(15.0, 112, 1), (17.4, 112, 1), (17.1, 121), (15.7, 135, 1), (14.8, 121)], 214, w=0.85, shade=150, shade_by=(0.6, 0))
    f.shape([(15.2, 120.5, 1), (9.5, 124.5, 1), (5.6, 117), (8.6, 109.5, 1), (15.4, 114, 1)], 214, w=0.95, shade=150, shade_by=(0.4, 0.8))
    f.shape([(17.0, 119, 1), (22.6, 116.2), (24.8, 111.6, 1), (17.0, 114.5, 1)], 214, w=0.9)
    leg(f, (5.5, 50), (14.0, 5), -1, 180, 128, -1, thick=1.05)
    leg(f, (-5, 50), (-12.5, 4), -1, 66, 40, -1, thick=1.05)
    shoe(f, (14.0, 5), -1, 0, BLACK, 1.0)
    shoe(f, (-12.5, 4), -1, 0, BLACK, 1.0)
    for x0, x1, m in ((-10.5, -14.0, -1), (10.8, 13.8, 1)):
        body = [(m * 1.0, 60), (m * 9.8, 60.5), (m * 15.0, 52), (m * 14.2, 42), (m * 8.0, 37.5), (m * 2.0, 42)]
        p = f.shape(body, 206, shade=150, shade_by=(1.5, 0.6))
        f.clip(p)
        for q in (3.4, 7.4, 11.4, 15.2):
            f.limb([(m * (q * 0.78), 61), (m * q * 1.04, 50), (m * (q * 0.74 + 1.0), 37)], [1.4, 2.6, 1.6], BLACK, w=0.0)
        f.unclip()
        f.shape(body, None)
    f.shape([(-2.6, 58), (2.6, 58), (3.0, 48), (0.2, 44.5), (-2.8, 48)], 120, w=0.8, shade=84, shade_by=(0.9, 0.4))
    # rapier
    f.limb([(-9, 58), (-3, 48), (6, 30)], [2.0, 1.8, 1.2], 70, w=0.75)
    # breastplate with its ridge and tassets
    f.shape([(-10.4, 80), (-4.2, 83.6), (4.2, 83.6), (10.6, 80), (11.8, 72), (9.2, 62.5), (0, 57.6), (-9.6, 62.5), (-11.6, 72)], 128, shade=74, shade_by=(3.2, 0.8), light=206, light_by=(1.8, -0.5))
    f.stroke([(-0.6, 83), (-1.2, 72), (0, 58)], 0.8)
    f.stroke([(-6.4, 78), (-7.4, 71), (-5.8, 64)], 1.5, color=226, taper=0.4)
    f.stroke([(-8.2, 63.4), (0, 59.4), (8.0, 63.4)], 0.7)
    # sash
    f.limb([(10.0, 81), (2.0, 72), (-9.4, 62)], [4.2, 4.6, 4.0], WHITE, shade=WHITE_D, shade_by=(0.2, 1.0))
    folds(f, [[(9.0, 80.6), (1.5, 72.6), (-8.4, 63)], [(8.6, 78.6), (2.5, 71.4), (-7.4, 61.6)]], 0.45)
    # sleeves, striped as well
    e, h = sleeve(f, (12.4, 77), (18.4, 56.0), 1, 190, 136, (9.0, 9.6, 8.2, 6.4, 5.0), l1=16.5, l2=14.5)
    g = frame((12.4, 77), e)
    for q in (-2.8, 0, 2.8):
        f.stroke([tuple(g(0.1, q * 0.7)), tuple(g(0.5, q * 1.2)), tuple(g(0.95, q * 0.8))], 1.1, color=BLACK)
    hand(f, (18.6, 54.6), 100, "fist", 1, 1.05)
    e, h = sleeve(f, (-11.6, 77.5), (-32.0, 62), 1, 190, 136, (9.0, 9.6, 8.2, 6.4, 5.0))
    g = frame((-11.6, 77.5), e)
    for q in (-2.8, 0, 2.8):
        f.stroke([tuple(g(0.1, q * 0.7)), tuple(g(0.5, q * 1.2)), tuple(g(0.95, q * 0.8))], 1.1, color=BLACK)
    hand(f, h, 205, "splay", -1, 1.05)
    neck(f, (0, 82), (0, 88), 7.4)
    f.shape([(-6.0, 83.0), (-5.0, 87.4), (-2, 85.6), (0.5, 87.4), (3, 85.6), (5.2, 87.2), (6.0, 83.0), (0, 81.4)], WHITE, w=0.75)
    d = Head(f, (0.2, 85.6), 15.4, -4)
    d.face("open", -0.035, wide=1.25, look=0.03, ear=True)
    d.locks([[(0.17, 0.262), (0.05, 0.25), (-0.06, 0.30)], [(0.18, 0.262), (0.28, 0.25), (0.36, 0.31)]], 40, 0.5, 0.075)
    d.shape([(0.10, 0.08), (0.17, 0.10), (0.24, 0.07), (0.20, -0.07), (0.14, -0.08)], 40, w=0.5)
    # morion: a high comb, a brim that turns up before and behind
    d.shape([(-0.36, 0.70), (-0.34, 0.94), (-0.12, 1.10), (0.12, 1.10), (0.32, 0.94), (0.37, 0.72), (0.0, 0.68)], 122, shade=72, shade_by=(1.8, 0.4), light=204, light_by=(1.0, -0.4))
    d.shape([(-0.27, 1.0), (-0.12, 1.22), (0.08, 1.27), (0.26, 1.14), (0.30, 0.98), (0.10, 1.10), (-0.08, 1.10)], 150, w=0.85, shade=84, shade_by=(0.8, 0.4))
    d.shape([(-0.68, 0.92), (-0.46, 0.74), (0.0, 0.665), (0.46, 0.74), (0.76, 0.96), (0.52, 0.64), (0.02, 0.575), (-0.46, 0.62)], 150, shade=84, shade_by=(0.6, 0.6))
    return {"breast": (-1, 73), "hand": (-29.5, 63.6), "top": 106}


def housekeeper(f):
    """Headscarf, long grey skirt under a white apron, the great key ring held away from him who pulls."""
    skirt = [(-7.4, 61), (0, 62), (7.6, 61), (11.5, 50), (15.5, 30), (19.5, 5), (14, 2.6), (7, 4.0), (0, 2.4), (-7, 4.0), (-13, 2.4), (-17.5, 5), (-13.5, 30), (-11.0, 50)]
    shoe(f, (-9.5, 4.2), -1, 0, BLACK, 0.8)
    shoe(f, (4.5, 4.2), -1, 0, BLACK, 0.8)
    f.shape(skirt, 128, shade=84, shade_by=(2.6, 0.5))
    folds(f, [[(8.0, 54), (11.5, 32), (15.0, 6)], [(-8.4, 54), (-11.4, 34), (-14.2, 6)], [(9.4, 48), (13.4, 28), (17.4, 8)]], 0.85)
    f.shape([(-6.4, 60), (0, 61), (6.4, 60), (8.6, 46), (10.0, 28), (10.6, 14), (4, 12.2), (-1, 13.6), (-6, 12.0), (-10.4, 14), (-9.4, 28), (-8.0, 46)], WHITE, shade=WHITE_D, shade_by=(1.8, 0.6), w=0.9)
    folds(f, [[(-4.4, 57), (-6.0, 40), (-7.0, 16)], [(-0.6, 57), (-0.8, 38), (-1.4, 17)], [(3.4, 57), (5.0, 40), (5.4, 15)]], 0.7)
    f.stroke([(-9.8, 27), (0, 25.4), (9.8, 27)], 0.4, color=120)
    # bodice laced over the shift
    f.shape([(-9.0, 80), (-4, 83.4), (4, 83.4), (9.2, 80), (9.8, 72), (7.4, 61), (0, 59.6), (-7.2, 61), (-9.6, 72)], 58, shade=36, shade_by=(1.6, 0.4))
    f.shape([(-5.0, 83.6), (0, 84.4), (5.0, 83.6), (3.6, 76), (1.8, 66), (0, 64), (-1.8, 66), (-3.6, 76)], WHITE, w=0.7)
    for y in (66, 69.5, 73, 76.5):
        k = 1.9 + (y - 66) * 0.2
        f.stroke([(-k, y), (k, y + 2.4)], 0.55, taper=0)
        f.stroke([(k, y), (-k, y + 2.4)], 0.55, taper=0)
    f.shape([(-7.6, 62.6), (0, 61.0), (7.8, 62.6), (7.8, 60.2), (0, 58.6), (-7.6, 60.2)], WHITE, w=0.7)
    # arms: white shift sleeves pushed up
    e, h = sleeve(f, (-10.2, 77), (-20.0, 84.5), 1, WHITE, WHITE_D, (7.4, 9.0, 8.6, 5.0, 4.2))
    u = frame(e, h)
    f.limb([tuple(u(0.42)), tuple(u(1.0))], [5.0, 3.9], SKIN, w=0.85, shade=SKIN_D, shade_by=(0.4, 0.7))
    f.limb([tuple(u(0.34)), tuple(u(0.48))], [7.0, 6.6], WHITE, w=0.75)
    hand(f, h, 128, "splay", -1, 0.95)
    e, h = sleeve(f, (10.4, 77), (18.5, 89), -1, WHITE, WHITE_D, (7.4, 9.0, 8.6, 5.0, 4.2), l1=15.5, l2=14)
    u = frame(e, h)
    f.limb([tuple(u(0.42)), tuple(u(1.0))], [5.0, 3.9], SKIN, w=0.85, shade=SKIN_D, shade_by=(0.4, 0.7))
    f.limb([tuple(u(0.34)), tuple(u(0.48))], [7.0, 6.6], WHITE, w=0.75)
    # keys
    c = (18.0, 99.5)
    for a, l in ((-128, 10.5), (-96, 12.0), (-62, 11.0), (-30, 9.0)):
        d = np.array([math.cos(math.radians(a)), math.sin(math.radians(a))])
        n = np.array([-d[1], d[0]])
        p0 = np.array(c) + d * 5.2
        p1 = p0 + d * l
        bit = [tuple(p1 - d * 0.4), tuple(p1 - d * 0.4 + n * 3.4), tuple(p1 - d * 3.0 + n * 3.4), tuple(p1 - d * 3.0)]
        f.shape([tube([tuple(p0), tuple(p1)], [1.5, 1.5]), np.array(bit)], 232, w=0.7, smooth=False)
        f.shape([ellipse(p0[0], p0[1], 1.9, 1.9)], 232, w=0.7, smooth=False)
        f.dot(p0[0], p0[1], 0.7, SOOT)
    ring = ellipse(c[0], c[1], 5.0, 5.0)
    f._stroke_px(f.px(ring), 2.5, SOOT, 1.0, True, None)
    f._stroke_px(f.px(ring), 1.2, 232, 1.0, True, None)
    hand(f, (18.6, 89.0), 92, "fist", 1, 0.95)
    # head under a white scarf, knotted at the nape
    neck(f, (0, 82), (0, 88), 6.0)
    d = Head(f, (-0.6, 85.6), 15.2, 7)
    d.shape([(-0.42, 0.34), (-0.52, 0.10), (-0.62, -0.18), (-0.48, -0.12), (-0.38, -0.24), (-0.28, 0.02), (-0.24, 0.30)], WHITE, w=0.8, shade=WHITE_D, shade_by=(0.6, 0.6))
    d.face("open", 0.045, wide=1.35, look=0.03, ear=False)
    d.shape([(0.02, 0.985), (0.24, 0.90), (0.34, 0.74), (0.18, 0.80), (-0.06, 0.72), (-0.17, 0.52), (-0.20, 0.28), (-0.30, 0.20), (-0.42, 0.36), (-0.50, 0.62), (-0.44, 0.88), (-0.22, 1.05)],
            WHITE, shade=WHITE_D, shade_by=(1.4, 0.5))
    d.line([(0.10, 0.94), (-0.14, 0.86), (-0.32, 0.62), (-0.36, 0.36)], 0.6)
    d.line([(-0.06, 1.0), (-0.30, 0.86), (-0.42, 0.60)], 0.5)
    d.line([(0.20, 0.815), (0.02, 0.765), (-0.09, 0.66)], 0.8, color=78)
    return {"breast": (0, 74), "hand": (-15.5, 74.0), "top": 102}


def innkeeper(f):
    """Broad, sleeves rolled, a stained apron over the belly, a tankard that spills."""
    leg(f, (6.5, 46), (9.5, 4), -1, 92, 58, -1, l1=22, l2=21.5, thick=1.15)
    leg(f, (-6.0, 46), (-9.5, 4), -1, 92, 58, -1, l1=22, l2=21.5, thick=1.15)
    shoe(f, (9.5, 4), -1, 0, BLACK, 1.05)
    shoe(f, (-9.5, 4), -1, 0, BLACK, 1.05)
    f.shape([(-12.5, 79), (-5, 83), (5, 83), (12.8, 79), (16.4, 66), (17.6, 53), (15.4, 40), (14.5, 31), (6, 29.4), (-4, 30.2), (-13.6, 31), (-15.6, 40), (-18.0, 53), (-16.2, 66)], 96, shade=60, shade_by=(2.2, 0.4))
    f.shape([(-8.4, 78), (0, 79.4), (8.4, 78), (11.4, 66), (14.0, 54), (13.2, 38), (12.2, 24.0), (4, 21.6), (-5, 23.2), (-12.8, 21.8), (-14.0, 38), (-15.6, 54), (-11.8, 66)], WHITE, shade=WHITE_D, shade_by=(3.2, 1.0))
    folds(f, [[(-10.6, 48), (-10.4, 36), (-9.8, 25)], [(-3.4, 45), (-3.0, 34), (-3.4, 25)], [(4.6, 46), (5.4, 34), (4.8, 24)], [(9.8, 50), (10.2, 38), (9.6, 26)]], 0.75)
    f.stroke([(-15.2, 51.5), (-6, 47.6), (4, 47.4), (13.8, 51.5)], 1.1)
    f.stroke([(-11.6, 57), (-14, 53.5), (-12.6, 50.4)], 0.5)
    for x, y, r in ((-5, 62, 2.2), (-1.6, 58.4, 1.3), (5.6, 65, 1.6), (3.6, 40, 2.6), (-7, 35, 1.7), (7.6, 57.0, 1.1)):
        f.shape([ellipse(x, y, r, r * 0.7, 25)], 168, w=0, smooth=False)
    f.stroke([(-8.0, 78), (-6.0, 83.0)], 1.6)
    f.stroke([(8.0, 78), (6.0, 83.0)], 1.6)
    # near arm: rolled sleeve and thick forearm
    for sh, tgt, bend, ang, kind, side in (((-14.0, 75), (-21.0, 51), 1, 236, "splay", -1), ((14.4, 75), (21.0, 91), -1, 88, "fist", 1)):
        e, h = sleeve(f, sh, tgt, bend, SKIN, SKIN_D, (10.0, 9.6, 8.4, 7.6, 5.0), l1=15.0, l2=14.0, folds=False)
        g = frame(sh, e)
        f.limb([tuple(g(-0.12)), tuple(g(0.4)), tuple(g(0.78))], [9.6, 12.4, 10.8], 214, shade=160, shade_by=(1.2, 0.8))
        f.limb([tuple(g(0.70, -5.0)), tuple(g(0.76, 0)), tuple(g(0.70, 5.0))], [3.4, 3.8, 3.4], 214, w=0.85, shade=160, shade_by=(0.4, 0.8))
        for q in (-2.6, 0.2, 2.8):
            f.stroke([tuple(g(0.1, q)), tuple(g(0.5, q * 1.25))], 0.5)
        u = frame(e, h)
        for t, q in ((0.35, 1.0), (0.5, 0.4), (0.62, 1.2)):
            f.stroke([tuple(u(t, q)), tuple(u(t + 0.09, q - 0.5))], 0.35, color=90)
        if kind == "fist":
            # the tankard, tipped, its beer flying
            T = lambda q: turned(q, (21.4, 93.4), 16)
            f.shape(T([(3.4, -2.4), (8.6, -2.0), (9.0, 6.0), (3.6, 6.6), (3.6, 4.4), (6.6, 4.2), (6.4, 0.2), (3.4, -0.2)]), 150, w=0.8)
            f.shape(T([(-4.4, -4.4, 1), (4.6, -4.4, 1), (4.2, 9.4, 1), (-4.0, 9.4, 1)]), 158, shade=104, shade_by=(1.8, 0.2), w=0.95)
            for y in (-2.0, 6.8):
                f.stroke(T([(-4.4, y), (0, y - 0.6), (4.4, y)]), 0.8)
            f.shape(T([(-4.6, 9.2), (0, 10.8), (4.6, 9.2), (0, 7.8)]), 40, w=0.8)
            f.shape(T([(-4.6, 9.4), (-1.6, 10.6), (-5.0, 13.4), (-10.6, 11.6), (-13.4, 4.4), (-14.6, -4.0), (-12.0, 2.0), (-9.4, 7.4), (-7.0, 9.6)]), 60, w=0.75, light=130, light_by=(0.5, -0.4))
        hand(f, h, ang, kind, side, 1.12)
    neck(f, (0, 81), (0, 87), 9.0)
    f.shape([(-6.8, 82.6), (-5.4, 85.8), (0, 83.4), (5.4, 85.8), (6.8, 82.6), (0, 79.6)], 214, w=0.75)
    d = Head(f, (0.2, 84.0), 16.4, 8)
    d.face("grin", 0.03, wide=0.9, look=-0.02, jowl=1.6, stubble=1.0)
    d.shape([(-0.10, 0.10), (0.06, -0.02), (0.20, 0.02), (0.24, 0.06), (0.10, 0.08)], SKIN_D, w=0)
    d.line([(-0.10, 0.10), (0.06, -0.005), (0.22, 0.05)], 0.6)
    d.line([(0.115, 0.36), (0.02, 0.30), (0.02, 0.19)], 0.6)
    d.shape([(-0.42, 0.66), (-0.42, 0.90), (-0.20, 1.02), (-0.08, 0.98), (-0.20, 0.84), (-0.24, 0.60), (-0.33, 0.48)], 66, w=0.75)
    d.shape([(0.29, 0.76), (0.22, 0.90), (0.06, 1.0), (0.18, 0.86), (0.24, 0.72)], 66, w=0.6)
    d.line([(-0.18, 1.02), (0.02, 1.06), (0.18, 1.0)], 0.5, color=90)
    return {"breast": (0, 72), "hand": (-20.4, 53.0), "top": 101}


def blacksmith(f):
    """Bald, thick arms, a leather apron; the hammer is up, and it will not help him."""
    leg(f, (5.5, 49), (12.0, 4), -1, 116, 78, -1, thick=1.12)
    leg(f, (-5.5, 49), (-10.0, 4), -1, 116, 78, -1, thick=1.12)
    shoe(f, (12.0, 4), -1, 0, BLACK, 1.08, high=5)
    shoe(f, (-10.0, 4), -1, 0, BLACK, 1.08, high=5)
    f.shape([(-14.0, 80), (-5, 84), (5, 84), (14.2, 80), (14.0, 71), (9.6, 59), (9.4, 49), (0, 47), (-9.4, 49), (-9.6, 59), (-13.8, 71)], SKIN, shade=SKIN_D, shade_by=(2.4, 0.4))
    f.stroke([(-10.5, 76.0), (-6.0, 72.4), (-0.6, 74.0)], 0.7)
    f.stroke([(10.5, 76.0), (6.4, 72.4), (0.6, 74.0)], 0.7)
    f.shape([(-7.6, 73.5, 1), (0, 71.6), (7.8, 73.5, 1), (10.0, 62), (11.4, 50), (13.6, 26.5), (6, 24.0), (-1, 25.6), (-7, 23.8), (-13.0, 26.5), (-11.2, 50), (-9.8, 62)], 62, light=106, light_by=(1.4, 0.0), shade=40, shade_by=(1.6, 0.4), w=1.1)
    f.stroke([(-7.4, 73.4), (-4.6, 83.6)], 1.7)
    f.stroke([(7.6, 73.4), (4.8, 83.6)], 1.7)
    folds(f, [[(-6.0, 48), (-7.4, 38), (-8.2, 28)], [(-0.4, 46), (0, 36), (-0.8, 28)], [(6.0, 48), (8.0, 37), (8.4, 28)]], 0.8, 26)
    f.shape([(-10.2, 55.4), (0, 53.2), (10.4, 55.4), (10.6, 52.0), (0, 49.8), (-10.4, 52.0)], 40, w=0.7, light=100, light_by=(0.1, -0.6))
    for x, y in ((-3.6, 66), (3.4, 40), (-5.6, 33), (5.8, 61.0)):
        f.stroke([(x, y), (x + 1.6, y - 2.0)], 0.6, color=112)
    # tongs in the belt
    f.stroke([(4.4, 57), (6.6, 44), (5.8, 36)], 1.7)
    f.stroke([(4.4, 57), (6.6, 44), (5.8, 36)], 0.7, color=176)
    f.stroke([(7.6, 57), (5.4, 44), (7.2, 36)], 1.7)
    f.stroke([(7.6, 57), (5.4, 44), (7.2, 36)], 0.7, color=176)
    # hammer over the head
    T = lambda q: turned(q, (18.0, 103.0), 24)
    f.shape(T([(-1.2, -7, 1), (1.2, -7, 1), (1.1, 16, 1), (-1.1, 16, 1)]), 176, w=0.9)
    f.shape(T([(-8.6, 13.6, 1), (-7.2, 12.6, 1), (6.0, 12.8, 1), (9.6, 15.8, 1), (6.2, 19.6, 1), (-7.2, 19.8, 1), (-8.6, 18.8, 1)]), 96, w=1.05, light=170, light_by=(0.4, -1.0), shade=56, shade_by=(0.8, 0.8))
    f.stroke(T([(-5.6, 13.0), (-5.6, 19.4)]), 0.6, taper=0)
    for sh, tgt, bend, ang, kind, side in (((13.6, 76.5), (18.6, 101.5), -1, 112, "fist", 1), ((-13.6, 76.0), (-33.0, 56.0), 1, 208, "splay", -1)):
        e, h = sleeve(f, sh, tgt, bend, SKIN, SKIN_D, (11.4, 11.4, 9.0, 8.8, 5.4), l1=16.0, l2=15.0, folds=False)
        g, u = frame(sh, e), frame(e, h)
        f.stroke([tuple(g(0.25, 2.2 * bend)), tuple(g(0.55, 3.2 * bend)), tuple(g(0.85, 1.8 * bend))], 0.65)
        f.stroke([tuple(g(0.0, -3.0 * bend)), tuple(g(0.28, -1.2 * bend)), tuple(g(0.3, 1.8 * bend))], 0.65)
        f.stroke([tuple(u(0.1, -1.4 * bend)), tuple(u(0.4, -1.8 * bend)), tuple(u(0.72, -0.8 * bend))], 0.55)
        f.limb([tuple(u(0.80)), tuple(u(0.98))], [7.2, 6.6], BLACK, w=0.7, light=90, light_by=(0.6, -0.4))
        hand(f, h, ang, kind, side, 1.15)
    neck(f, (0, 81), (0.4, 88), 10.4)
    d = Head(f, (0.8, 85.0), 15.6, -2)
    d.face("open", -0.05, wide=1.1, look=0.03, jowl=0.6)
    beard = [(-0.22, 0.42), (-0.17, 0.24), (-0.02, 0.22), (0.05, 0.285), (0.17, 0.275), (0.29, 0.285), (0.325, 0.22), (0.30, 0.02), (0.20, -0.17), (0.08, -0.20), (-0.08, -0.10), (-0.21, 0.12)]
    d.shape(beard, 52, light=92, light_by=(0.8, 0.2))
    d.shape([(0.10, 0.215), (0.165, 0.24), (0.235, 0.215), (0.215, 0.135), (0.165, 0.115), (0.115, 0.135)], SOOT, w=0.4)
    for x in (-0.12, -0.02, 0.08, 0.18, 0.26):
        d.line([(x, 0.13), (x + 0.02, -0.02), (x + 0.02 - 0.03 * (x > 0.1), -0.13)], 0.45, color=112)
    d.line([(-0.30, 0.86), (-0.22, 0.93), (-0.12, 0.965)], 1.0, color=236)
    return {"breast": (0, 69), "hand": (-30.0, 58.0), "top": 101}


def sacristan(f):
    """Timonio: a short white surplice over the black cassock, bowl-cut hair; he rings the hand bell himself."""
    f.shape([(-9.0, 78), (0, 82), (9.0, 78), (10.0, 58), (12.0, 34), (14.4, 3.6), (7, 2.0), (0, 3.2), (-7, 1.8), (-13.6, 3.6), (-11.4, 34), (-9.6, 58)], BLACK, light=70, light_by=(1.3, 0.2))
    folds(f, [[(-6.0, 34), (-8.0, 18), (-9.8, 5)], [(-0.4, 34), (-1.0, 18), (-1.0, 5)], [(6.0, 34), (7.4, 18), (9.0, 5)]], 0.85, 98)
    shoe(f, (-6.5, 3.4), -1, 0, 22, 0.78)
    shoe(f, (5.5, 3.4), -1, 0, 22, 0.78)
    f.shape([(-9.4, 80), (-4.6, 84), (4.6, 84), (9.6, 80), (11.2, 68), (12.8, 50), (15.0, 37), (10.6, 35.2), (6.2, 37.2), (1.6, 35.0), (-3.2, 37.0), (-7.8, 35.0), (-14.0, 37), (-12.2, 50), (-11.0, 68)], WHITE, shade=WHITE_D, shade_by=(2.2, 0.4))
    folds(f, [[(-7.0, 72), (-8.6, 54), (-10.0, 38)], [(-3.6, 70), (-4.4, 52), (-5.2, 38)], [(1.0, 72), (0.6, 54), (1.0, 38)], [(5.0, 70), (6.0, 52), (6.4, 39)], [(8.0, 70), (9.8, 52), (11.2, 38)]], 0.7)
    r = np.random.default_rng(4)
    for x in np.arange(-13, 14.5, 1.9):
        f.dot(x, 38.6 + r.uniform(-0.3, 0.3) - abs(x) * 0.02, 0.5, 120)
    f.shape([(-4.8, 84), (0, 80.6), (4.8, 84), (3.4, 79.4), (0, 77.4), (-3.4, 79.4)], BLACK, w=0.6)
    for sh, tgt, bend, ang, kind, side in (((-9.8, 77), (-17.0, 51.0), 1, 236, "limp", -1), ((10.0, 77), (17.5, 96), -1, 86, "fist", 1)):
        e, h = sleeve(f, sh, tgt, bend, BLACK, BLACK, (6.0, 5.6, 5.4, 5.0, 4.6), folds=False)
        g, u = frame(sh, e), frame(e, h)
        f.limb([tuple(sh), tuple(g(0.55)), tuple(e), tuple(u(0.38))], [7.6, 9.0, 10.6, 13.0], WHITE, shade=WHITE_D, shade_by=(1.4, 1.0))
        folds(f, [[tuple(g(0.2, 1.4)), tuple(g(0.7, 2.0)), tuple(u(0.3, 3.4))], [tuple(g(0.3, -1.4)), tuple(g(0.8, -1.6)), tuple(u(0.32, -3.0))]], 0.55)
        if kind == "fist":
            T = lambda q: turned(q, (18.0, 98.5), -26)
            f.shape(T([(-1.2, -4.5), (1.2, -4.5), (1.4, 6.0), (-1.4, 6.0)]), 176, w=0.85)
            f.shape(T([(-2.2, 6.0), (-3.4, 9.6), (-4.4, 14.6), (-7.0, 18.6), (-6.6, 20.0), (0, 21.0), (6.6, 20.0), (7.0, 18.6), (4.4, 14.6), (3.4, 9.6), (2.2, 6.0), (0, 5.0)]), 168, w=1.0, shade=104, shade_by=(1.8, 0.4), light=226, light_by=(1.0, -0.2))
            f.shape(T([(-6.7, 19.3), (0, 18.0), (6.7, 19.3), (0, 21.4)]), PIT_, w=0.8)
            f.shape([ellipse(*T([(1.8, 21.6)])[0][:2], 1.5, 1.7)], 168, w=0.7, smooth=False)
            f.stroke(T([(-4.6, 14.8), (0, 13.8), (4.6, 14.8)]), 0.6)
        hand(f, h, ang, kind, side, 0.98)
    neck(f, (0, 81), (-0.2, 88), 6.0)
    f.shape([(-3.9, 83.4), (-3.4, 86.2), (0, 85.0), (3.4, 86.2), (3.9, 83.4), (0, 82.0)], BLACK, w=0.6)
    d = Head(f, (-0.6, 85.8), 15.2, -8)
    d.shape([(-0.42, 0.86), (-0.45, 0.60), (-0.40, 0.42), (-0.24, 0.36), (-0.1, 0.6)], 88, w=0.8)
    d.face("flat", 0.03, gaunt=0.6, wide=1.2, look=-0.035, ear=False)
    hair = [(-0.12, 1.04), (0.18, 1.0), (0.35, 0.82), (0.365, 0.665), (0.20, 0.675), (0.02, 0.66), (-0.12, 0.635), (-0.17, 0.42), (-0.30, 0.39), (-0.44, 0.46), (-0.47, 0.70), (-0.38, 0.94)]
    d.shape(hair, 88, light=132, light_by=(0.9, -0.5))
    for q in ([(-0.05, 1.0), (0.10, 0.88), (0.14, 0.69)], [(-0.05, 1.0), (0.22, 0.88), (0.28, 0.69)], [(-0.08, 1.0), (-0.04, 0.84), (-0.02, 0.68)], [(-0.12, 1.0), (-0.22, 0.80), (-0.24, 0.42)], [(-0.16, 0.98), (-0.34, 0.76), (-0.36, 0.44)]):
        d.line(q, 0.5)
    return {"breast": (0, 71), "hand": (-16.2, 54.0), "top": 102}


PIT_ = 26


def baker(f):
    """Round and pale with flour, a soft cap, the peel over his shoulder with loaves that never rose."""
    # the peel and its flat loaves
    f.limb([(7.0, 58), (24.0, 101)], [2.2, 2.2], 184, w=0.85)
    T = lambda q: turned(q, (24.6, 102.0), -21.5)
    f.shape(T([(-1.4, -2), (1.4, -2), (6.6, 3.0), (7.4, 10), (6.4, 21), (0, 22.4), (-6.4, 21), (-7.4, 10), (-6.6, 3.0)]), 196, w=1.0, shade=142, shade_by=(1.4, 0.4))
    for y in (7.4, 15.4):
        f.shape(T([(-5.0, y - 1.6), (0, y - 3.0), (5.0, y - 1.6), (5.4, y + 0.9), (0, y + 2.4), (-5.4, y + 0.9)]), 118, w=0.85, shade=78, shade_by=(0.6, 0.8), light=158, light_by=(0.5, -0.6))
        for x in (-2.4, 0, 2.4):
            f.stroke(T([(x - 0.8, y - 1.2), (x + 0.8, y + 1.0)]), 0.5)
    leg(f, (6.0, 46), (8.6, 4), -1, 214, 168, -1, l1=22, l2=21.5, thick=1.1)
    leg(f, (-6.0, 46), (-10.0, 4), -1, 214, 168, -1, l1=22, l2=21.5, thick=1.1)
    shoe(f, (8.6, 4), -1, 0, 126, 1.0, light=170)
    shoe(f, (-10.0, 4), -1, 0, 126, 1.0, light=170)
    f.shape([(-11.4, 78.5), (-5, 82.6), (5, 82.6), (11.6, 78.5), (15.4, 66), (16.4, 54), (14.6, 42), (16.0, 32.5), (8, 30.0), (0, 31.4), (-8, 30.0), (-15.4, 32.5), (-14.4, 42), (-16.4, 54), (-15.0, 66)], 222, shade=170, shade_by=(3.4, 0.8))
    f.shape([(-14.6, 52.5), (-6, 49.0), (5, 48.8), (14.8, 52.5), (15.6, 38), (14.6, 21.5), (6, 19.6), (-3, 21.2), (-10, 19.4), (-14.8, 21.5), (-15.4, 38)], 242, w=0.95, shade=190, shade_by=(2.2, 0.6))
    folds(f, [[(-9.4, 46), (-10.6, 34), (-10.0, 23)], [(-2.0, 45), (-1.6, 34), (-2.2, 24)], [(5.4, 45), (6.6, 34), (6.4, 23)], [(10.8, 47), (11.6, 34), (11.0, 24)]], 0.65)
    f.stroke([(-15.0, 53.0), (-6, 49.4), (5, 49.2), (15.0, 53.0)], 1.5)
    f.shape([(10.6, 51.4), (15.8, 48.6), (15.2, 43.6), (12.0, 47.4)], 242, w=0.7)
    f.stroke([(0, 82), (0.6, 66), (0, 50)], 0.6)
    for y in (76, 70, 64, 58):
        f.dot(1.8, y, 0.7, 90)
    f.stroke([(-9, 62), (-12.4, 57.5), (-11.4, 54.0)], 0.5)
    f.stroke([(-8.5, 77), (-9.6, 70), (-7.6, 66)], 0.55)
    for sh, tgt, bend, ang, kind, side in (((12.4, 75), (12.2, 72.8), 1, 60, "fist", 1), ((-12.4, 75), (-19.0, 98.0), -1, 110, "splay", -1)):
        if kind == "fist":
            tgt = (10.8, 67.5)
            e, h = sleeve(f, sh, (14.0, 64.0), 1, 222, 170, (9.4, 10.6, 9.4, 7.0, 5.6), l1=14.0, l2=12.0)
            hand(f, (11.6, 68.0), 130, "fist", -1, 1.05, 224, 176)
            continue
        e, h = sleeve(f, sh, tgt, bend, 222, 170, (9.4, 10.6, 9.4, 7.0, 5.0), l1=15.5, l2=14.0)
        hand(f, h, ang, kind, side, 1.08, 224, 176)
    neck(f, (0, 80.5), (0, 87), 8.4, 222)
    f.shape([(-6.0, 82.0), (-4.6, 85.6), (0, 83.0), (4.8, 85.6), (6.2, 82.0), (0, 79.4)], 242, w=0.75)
    d = Head(f, (-0.4, 83.8), 16.0, 2, skin=226, dark=182)
    d.face("cry", 0.05, wide=1.35, look=0.03, jowl=1.4)
    d.line([(0.115, 0.36), (0.03, 0.30), (0.02, 0.18)], 0.6)
    d.shape([(-0.22, 0.60), (-0.17, 0.36), (-0.10, 0.10), (-0.18, 0.16), (-0.30, 0.34), (-0.38, 0.60)], 240, w=0.75, shade=186, shade_by=(0.6, 0.4))
    d.shape([(-0.42, 0.62), (-0.50, 0.84), (-0.34, 1.04), (-0.02, 1.10), (0.24, 1.0), (0.37, 0.80), (0.20, 0.765), (-0.04, 0.735), (-0.19, 0.60), (-0.24, 0.44), (-0.36, 0.46)], 240, shade=186, shade_by=(1.6, 0.6))
    folds(f, [d.T([(0.02, 1.07), (-0.10, 0.92), (-0.12, 0.72)]), d.T([(-0.12, 1.06), (-0.28, 0.86), (-0.28, 0.56)]), d.T([(0.12, 1.03), (0.12, 0.90), (0.10, 0.79)])], 0.6)
    d.line([(0.36, 0.835), (0.16, 0.80), (-0.06, 0.775), (-0.22, 0.63)], 0.5, color=90)
    return {"breast": (-1, 71), "hand": (-18.6, 96.0), "top": 103}


def herbalist(f):
    """Old and stooped under layered shawls, a pouch at the belt, a bundle of herbs in the crook of her arm, a stick."""
    f.limb([(16.5, 1), (17.6, 30), (16.6, 62)], [2.2, 2.6, 2.8], 150, w=0.95)
    f.stroke([(17.0, 20), (18.0, 27), (17.2, 34)], 0.5)
    shoe(f, (-9.0, 4), -1, 0, BLACK, 0.8)
    shoe(f, (4.5, 4), -1, 0, BLACK, 0.8)
    f.shape([(-10, 52), (0, 55), (10.0, 52), (14.0, 32), (16.4, 5), (9, 3), (2, 4.6), (-5, 2.8), (-12, 4.8), (-15.4, 5), (-13.0, 30)], 84, shade=52, shade_by=(2.6, 0.4))
    folds(f, [[(-7, 44), (-9.4, 24), (-11.0, 6)], [(-1.4, 40), (-2.0, 22), (-3.0, 6)], [(5.0, 42), (6.8, 22), (7.4, 6)], [(9.6, 42), (12.2, 22), (13.8, 7)]], 0.9)
    f.shape([(2.0, 27, 1), (10.5, 26, 1), (10.2, 17.4, 1), (2.4, 18.2, 1)], 134, w=0.7)
    for x in (3, 5.6, 8.2, 10.2):
        f.stroke([(x, 27.0), (x + 0.2, 25.0)], 0.5, taper=0)
        f.stroke([(x, 19.2), (x + 0.1, 17.2)], 0.5, taper=0)
    # the round back, the under shawl, the over shawl crossed on the breast
    f.shape([(-8.0, 72), (0, 78), (9.6, 78), (16.4, 70), (18.4, 56), (17.6, 42), (12.0, 36.0), (4, 40), (-4, 36.4), (-11.6, 42), (-12.6, 56), (-11.0, 66)], 176, shade=122, shade_by=(3.0, 0.6))
    r = np.random.default_rng(8)
    edge = curve([(-11.6, 42), (-4, 36.4), (4, 40), (12.0, 36.0), (17.6, 42)], step=1.5)
    for p in edge:
        f.stroke([tuple(p), (p[0] + r.uniform(-0.5, 0.5), p[1] - 3.4)], 0.6, taper=(0, 0.5))
    folds(f, [[(12.6, 68), (13.8, 56), (13.0, 42)], [(8.6, 62), (9.4, 52), (8.0, 42)], [(-9.4, 60), (-9.2, 50), (-8.0, 42)]], 0.7)
    f.shape([(-9.0, 71), (-3, 78), (6, 80.5), (14.4, 74), (17.6, 64), (15.6, 57.0), (8.6, 59.6), (1.6, 56.0), (-4.6, 49.6), (-11.0, 52.0), (-12.4, 62)], BLACK, light=72, light_by=(1.2, -0.6))
    folds(f, [[(12.4, 72), (10.4, 65), (2.6, 58.6)], [(7.6, 77), (3.6, 68), (-3.6, 54.4)], [(1.6, 78), (-2.4, 70), (-8.0, 56)]], 0.85, 104)
    f.shape([(-6.8, 46.0), (-1.2, 46.6), (0.2, 41), (-1.2, 36.0), (-4.4, 34.8), (-7.6, 37), (-8.2, 42)], 140, w=0.85, shade=96, shade_by=(1.4, 0.4))
    f.stroke([(-7.2, 43.0), (-3.6, 41.0), (-0.6, 43.4)], 0.7)
    f.stroke([(-3.6, 41.0), (-3.6, 38.2)], 0.7)
    # herbs in the bent arm
    for a, l, kind in ((62, 27, 0), (74, 30, 1), (86, 29, 0), (98, 31, 1), (110, 27, 0), (121, 22, 1)):
        c0 = np.array([7.5, 55.0])
        d = np.array([math.cos(math.radians(a)), math.sin(math.radians(a))])
        n = np.array([-d[1], d[0]])
        tip = c0 + d * l
        f.stroke([tuple(c0), tuple(c0 + d * l * 0.5 + n * 0.8), tuple(tip)], 1.7, SOOT, taper=0)
        f.stroke([tuple(c0), tuple(c0 + d * l * 0.5 + n * 0.8), tuple(tip)], 0.7, 170, taper=0)
        for t in np.arange(0.52, 1.0, 0.13 if kind else 0.16):
            p = c0 + d * l * t
            for s in (-1, 1):
                if kind:
                    q = p + n * s * 1.7
                    f.shape([ellipse(q[0], q[1], 1.15, 1.15)], 214, w=0.5, smooth=False)
                else:
                    q = p + (n * s * 1.7 + d * 1.2)
                    f.shape([ellipse(q[0], q[1], 2.1, 0.95, a - s * 40)], 150, w=0.5, smooth=False)
        f.shape([ellipse(tip[0], tip[1], 1.4, 1.1, a)], 226 if kind else 150, w=0.5, smooth=False)
    e, h = sleeve(f, (13.2, 70), (15.4, 57.5), 1, 176, 122, (8.6, 9.4, 9.0, 7.0, 5.0), l1=13.0, l2=12.0)
    hand(f, (16.0, 57.4), 150, "fist", -1, 0.92, 196, 146)
    f.limb([(3.0, 57.6), (12.4, 58.4)], [2.0, 2.0], 214, w=0.6)
    e, h = sleeve(f, (-9.0, 69), (-18.5, 47), 1, 176, 122, (8.0, 9.0, 8.6, 6.6, 5.0), l1=14.5, l2=13.0)
    hand(f, h, 236, "limp", -1, 0.95, 196, 146)
    # head thrust forward, hooked nose, the shawl drawn over it
    d = Head(f, (-7.0, 71.6), 15.0, 14, "prof", skin=196, dark=146)
    neck(f, (-1.0, 74), (-5.0, 78), 6.4, 196)
    d.face("sad", 0.0, gaunt=1.0, old=1.3, ear=False)
    d.shape([(0.28, 0.56), (0.36, 0.50), (0.465, 0.35), (0.445, 0.285), (0.33, 0.315), (0.29, 0.42)], 196, w=0)
    d.line([(0.295, 0.565), (0.375, 0.50), (0.475, 0.345), (0.44, 0.275), (0.33, 0.31)], 0.85)
    for q in ([(0.20, 0.42), (0.14, 0.34), (0.12, 0.24)], [(0.30, 0.15), (0.24, 0.13)], [(0.13, 0.47), (0.07, 0.42), (0.05, 0.34)]):
        d.line(q, 0.45)
    d.shape([(0.18, 1.03), (0.31, 0.88), (0.29, 0.72), (0.12, 0.74), (0.02, 0.58), (-0.02, 0.34), (-0.02, 0.08), (-0.14, -0.12), (-0.40, -0.18), (-0.56, 0.10), (-0.60, 0.56), (-0.46, 0.90), (-0.16, 1.10)],
            176, shade=122, shade_by=(2.0, 0.4))
    folds(f, [d.T([(0.20, 0.94), (-0.08, 0.80), (-0.18, 0.44), (-0.16, 0.0)]), d.T([(0.06, 1.0), (-0.26, 0.82), (-0.36, 0.44), (-0.34, 0.0)])], 0.65)
    d.locks([[(0.26, 0.74), (0.16, 0.66), (0.10, 0.52), (0.12, 0.40)]], 214, 0.45, 0.05)
    return {"breast": (-1, 63), "hand": (-17.8, 48.8), "top": 87}


def hunter(f):
    """Lean, a hood with a long tail, the quiver on his back, a bow, a hare at the belt."""
    # quiver, bow behind him
    T = lambda q: turned(q, (9.0, 62), -24)
    for x, l in ((-2.2, 37), (-0.6, 39.5), (1.2, 38), (2.6, 36)):
        f.stroke(T([(x, 24), (x, l)]), 1.4, taper=0)
        f.stroke(T([(x, 24), (x, l)]), 0.6, 210, taper=0)
        f.shape(T([(x - 1.7, l - 5.4), (x - 1.5, l), (x, l + 0.8), (x + 1.5, l), (x + 1.7, l - 5.4), (x, l - 6.4)]), 230, w=0.55)
    f.shape(T([(-4.0, 27, 1), (4.0, 27, 1), (3.4, 0, 1), (-3.0, 0, 1)]), 96, light=150, light_by=(0.9, 0), w=1.0)
    f.stroke(T([(-3.8, 23.4), (3.8, 23.4)]), 0.9)
    bow = [(17.0, 28), (23.6, 42), (22.4, 57), (20.6, 64), (22.6, 71), (24.4, 86), (18.6, 101)]
    f.stroke([(17.0, 28), (18.6, 101)], 0.55, 226, taper=0)
    f.limb(bow, [1.0, 2.2, 2.6, 2.9, 2.6, 2.2, 1.0], 190, w=0.85)
    leg(f, (4.6, 50), (12.0, 7), -1, 134, 90, -1, thick=0.94)
    leg(f, (-4.6, 50), (-10.0, 4), -1, 134, 90, -1, thick=0.94)
    for a, k in (((12.0, 7), -14), ((-10.0, 4), 0)):
        shoe(f, a, -1, k, 60, 1.0, light=110, high=7.5)
        f.stroke(turned([(-2.4, 6.4), (2.4, 5.2)], a, k), 0.6)
        f.stroke(turned([(-2.4, 3.6), (2.4, 2.4)], a, k), 0.6)
    f.shape([(-8.6, 78), (0, 81), (8.8, 78), (9.0, 68), (7.4, 59), (11.2, 44), (12.4, 36.0, 1), (8.4, 38.4), (5.2, 34.2, 1), (1.4, 38.0), (-2.4, 33.8, 1), (-6.0, 38.0), (-11.4, 35.6, 1), (-10.4, 45), (-7.2, 59), (-8.8, 68)],
            104, shade=66, shade_by=(2.2, 0.4))
    folds(f, [[(-4.6, 56), (-6.8, 46), (-7.6, 39)], [(0.6, 55), (0.8, 46), (0.4, 39)], [(4.6, 56), (7.2, 46), (8.2, 40)]], 0.7)
    f.shape([(-7.6, 61), (0, 59.4), (7.8, 61), (7.8, 57.8), (0, 56.2), (-7.6, 57.8)], BLACK, w=0.65)
    f.stroke([(-8.0, 72.4), (1.0, 66), (8.0, 58.6)], 2.0)
    # the hare, hung by its hind feet
    f.shape([(5.0, 57.6), (7.2, 57.4), (8.4, 50), (11.6, 45), (11.0, 38), (8.6, 34.4), (10.2, 29), (9.0, 24.6), (7.6, 28.6), (6.4, 32.0), (3.0, 35), (2.0, 41), (3.8, 47), (5.4, 52)], 212, shade=160, shade_by=(1.4, 0.4), w=0.95)
    f.shape([(6.2, 32.4), (4.4, 28.6), (4.4, 22.6), (6.8, 26.0), (8.0, 30.6)], 212, w=0.75)
    f.dot(6.2, 34.0, 0.65)
    f.stroke([(4.2, 40), (3.4, 36), (4.8, 31.8)], 0.5)
    for x, y in ((6, 46), (8, 42), (6.6, 39)):
        f.stroke([(x, y), (x + 0.8, y - 2)], 0.45, color=120)
    # arms
    e, h = sleeve(f, (10.2, 75.5), (20.6, 63.0), 1, 150, 104, (7.6, 7.0, 6.4, 5.6, 4.6), l1=15.0, l2=13.5)
    hand(f, (19.4, 62.8), 30, "fist", -1, 1.0)
    e, h = sleeve(f, (-10.2, 75.5), (-18.5, 53.0), 1, 150, 104, (7.6, 7.0, 6.4, 5.6, 4.6))
    u = frame(e, h)
    f.limb([tuple(u(0.45)), tuple(u(0.98))], [7.2, 6.0], 60, w=0.75, light=104, light_by=(0.5, -0.5))
    hand(f, h, 240, "open", -1, 1.02)
    # hood with a cape and a liripipe
    d = Head(f, (-0.4, 84.6), 15.0, 4)
    f.limb(d.T([(-0.36, 0.86), (-0.66, 0.72), (-0.80, 0.30), (-0.74, -0.22)]), [6.4, 4.4, 3.2, 1.6], 128, shade=84, shade_by=(1.2, 0.2))
    f.shape([(-6.0, 87), (0, 84.5), (6.4, 87), (10.8, 80), (14.4, 71.4, 1), (10.4, 72.6), (7.0, 68.2, 1), (3.2, 71.2), (-0.8, 66.8, 1), (-4.0, 71.0), (-8.0, 68.4, 1), (-10.4, 72.6), (-14.2, 71.6, 1), (-10.6, 80)], 128, shade=84, shade_by=(2.0, 0.6))
    folds(f, [[(-4.6, 84), (-7.0, 78), (-8.4, 73)], [(1.0, 83), (1.0, 76), (0.2, 71)], [(5.6, 84), (8.6, 78), (9.8, 74.4)]], 0.6)
    d.face("flat", -0.03, gaunt=0.7, stubble=0.8, look=-0.035, ear=False)
    d.shape([(0.10, 1.10), (0.34, 0.92), (0.41, 0.66), (0.365, 0.66), (0.24, 0.80), (0.02, 0.84), (-0.16, 0.66), (-0.19, 0.38), (-0.10, 0.12), (0.08, -0.05), (0.22, -0.01), (0.26, -0.14), (0.0, -0.22), (-0.32, -0.08), (-0.47, 0.30), (-0.48, 0.72), (-0.30, 1.02), (-0.08, 1.12)],
            128, shade=84, shade_by=(1.8, 0.4))
    d.line([(0.30, 0.90), (0.04, 0.95), (-0.24, 0.72), (-0.30, 0.34), (-0.16, 0.0)], 0.55)
    return {"breast": (0, 74), "hand": (-17.8, 55.0), "top": 101}


def carter(f):
    """Sven: a broad straw hat, a short travelling cloak, high boots, the whip whose lash has been turned on him."""
    leg(f, (5.0, 50), (10.5, 4), -1, 154, 108, -1, thick=1.05)
    leg(f, (-5.0, 50), (-12.0, 6), -1, 154, 108, -1, thick=1.05)
    for a, k, hip in (((10.5, 4), 0, (5.0, 50)), ((-12.0, 6), 10, (-5.0, 50))):
        knee, an = reach(hip, a, 25.0, 23.5, -1)
        s = frame(an, knee)
        f.limb([tuple(s(0.0)), tuple(s(0.4, 0.7)), tuple(s(0.86, 0.4))], [6.0, 8.6, 9.0], 52, w=1.0, light=100, light_by=(1.1, 0.0))
        f.limb([tuple(s(0.80, 0.3)), tuple(s(1.0, 0.2))], [10.4, 11.4], 84, w=0.9, light=130, light_by=(1.0, 0.0))
        shoe(f, tuple(an), -1, k, 52, 1.08, light=100)
    # short cloak behind
    f.shape([(-9, 82), (0, 85), (10, 82), (16.0, 72), (18.5, 58), (20.0, 42), (13, 39.6), (6, 42), (-4, 41), (-10, 44)], 70, shade=44, shade_by=(2.0, 0.4))
    folds(f, [[(13.4, 72), (15.0, 58), (16.0, 43)], [(10.6, 66), (11.4, 54), (11.0, 43)]], 0.75, 118)
    f.shape([(-10.0, 80), (-3.6, 83.6), (3.6, 83.6), (9.4, 80), (10.0, 70), (8.4, 60), (11.4, 46), (11.0, 40), (4, 38.4), (-3, 39.8), (-11.0, 38.6), (-11.0, 46), (-8.6, 60), (-10.4, 70)], 198, shade=146, shade_by=(2.2, 0.4))
    folds(f, [[(-5.0, 58), (-6.6, 48), (-7.0, 41)], [(0.8, 57), (0.8, 48), (0.4, 41)], [(5.2, 58), (7.0, 48), (7.4, 42)], [(-5.0, 78), (-4.0, 70), (-5.0, 64)]], 0.7)
    f.shape([(-8.8, 61.4), (0, 59.8), (8.8, 61.4), (8.8, 57.6), (0, 56.0), (-8.8, 57.6)], 58, w=0.7)
    f.shape([(-2.0, 61.4, 1), (2.2, 61.4, 1), (2.2, 56.2, 1), (-2.0, 56.2, 1)], 220, w=0.6)
    f.shape([(4.0, 58.0), (8.6, 58.4), (9.4, 52), (6.6, 49.0), (3.6, 52)], 96, w=0.75)
    f.stroke([(-3.2, 82.6), (0, 78), (0.2, 70)], 0.6)
    f.shape([(3.0, 84), (10.6, 81.6), (15.6, 73), (16.0, 63.5), (11.0, 66.0), (7.4, 74)], 70, w=0.95, shade=44, shade_by=(1.2, 0.4))
    f.stroke([(3.0, 83.4), (-4.4, 81.4)], 1.4)
    # the whip hand high; the lash goes over to his partner
    f.limb([(16.4, 88), (24.0, 113)], [2.0, 1.3], 176, w=0.8)
    f.stroke([(24.0, 113), (20.0, 121), (8.0, 121.5), (-8.0, 116), (-19.0, 104), (-23.6, 88), (-22.4, 68)], 1.7, SOOT, taper=0)
    f.stroke([(24.0, 113), (20.0, 121), (8.0, 121.5), (-8.0, 116), (-19.0, 104), (-23.6, 88), (-22.4, 68)], 0.75, 214, taper=0)
    e, h = sleeve(f, (11.6, 76.5), (17.2, 90.5), -1, 198, 146, (8.6, 9.2, 8.6, 7.0, 5.0), l1=15.0, l2=14.0)
    hand(f, (17.0, 90.0), 76, "fist", 1, 1.05)
    e, h = sleeve(f, (-11.0, 76.5), (-25.0, 64.0), 1, 198, 146, (8.6, 9.2, 8.6, 7.0, 5.0))
    u = frame(e, h)
    for t in (0.72, 0.80, 0.88):
        f.stroke([tuple(u(t, 3.2)), tuple(u(t + 0.03, 0)), tuple(u(t, -3.2))], 1.5, SOOT, taper=0)
        f.stroke([tuple(u(t, 3.0)), tuple(u(t + 0.03, 0)), tuple(u(t, -3.0))], 0.7, 214, taper=0)
    hand(f, h, 196, "open", -1, 1.08)
    neck(f, (0, 81.5), (0, 88), 7.8)
    f.shape([(-6.4, 82.0), (-6.6, 86.4), (0, 84.6), (6.6, 86.4), (6.8, 82.0), (0, 79.0)], 96, w=0.85, shade=62, shade_by=(1.4, 0.4))
    d = Head(f, (-0.4, 85.2), 15.6, 0)
    d.shape([(-0.42, 0.72), (-0.46, 0.40), (-0.42, 0.12), (-0.28, 0.06), (-0.18, 0.30), (-0.2, 0.7)], 150, w=0.8, shade=104, shade_by=(1.0, 0.2))
    d.face("open", 0.04, wide=1.2, look=0.03, ear=False, stubble=0.7)
    d.locks([[(0.17, 0.265), (0.05, 0.235), (0.0, 0.12), (0.03, -0.01)], [(0.18, 0.265), (0.29, 0.235), (0.32, 0.12), (0.29, 0.0)]], 168, 0.55, 0.095)
    for q in ([(-0.38, 0.6), (-0.40, 0.36), (-0.34, 0.12)], [(-0.30, 0.6), (-0.30, 0.36), (-0.26, 0.12)]):
        d.line(q, 0.45)
    d.shape([(-0.36, 0.76), (-0.31, 1.02), (-0.12, 1.16), (0.12, 1.15), (0.30, 1.0), (0.36, 0.78), (0, 0.70)], 208, shade=150, shade_by=(1.8, 0.4))
    d.shape([(-0.98, 0.60), (-0.80, 0.80), (-0.40, 0.86), (0.0, 0.80), (0.40, 0.87), (0.78, 0.82), (0.96, 0.62), (0.66, 0.68), (0.32, 0.70), (0.0, 0.665), (-0.34, 0.69), (-0.68, 0.66)], 208, shade=150, shade_by=(0.4, 1.2))
    d.line([(-0.345, 0.86), (0.0, 0.81), (0.345, 0.87)], 1.3, color=52)
    for q in ([(-0.72, 0.755), (-0.50, 0.80)], [(-0.80, 0.70), (-0.52, 0.735)], [(0.50, 0.81), (0.74, 0.76)], [(0.52, 0.745), (0.80, 0.70)], [(-0.18, 1.08), (-0.24, 0.92)], [(0.0, 1.12), (0.0, 0.88)], [(0.18, 1.08), (0.23, 0.93)]):
        d.line(q, 0.4, color=96)
    return {"breast": (0, 73), "hand": (-22.4, 65.4), "top": 104}


def madman(f):
    """Questema: starved, barefoot, in rags, marked by the plague; he alone dances."""
    knee, a, _ = leg(f, (4.6, 50), (12.5, 9), 1, SKIN, SKIN_D, 1, thick=0.68)
    bare_foot(f, tuple(a), 1, -24, 0.98)
    knee, a, _ = leg(f, (-4.4, 50), (-3.0, 4), -1, SKIN, SKIN_D, -1, thick=0.70)
    bare_foot(f, tuple(a), -1, 0, 0.98)
    for t in (0.3, 0.62):
        x, y = frame(knee, a)(t, 0.3 - t)
        f.shape([ellipse(x, y, 0.85, 0.7, 20)], 120, w=0.45, smooth=False)
    # ribs and belly first, then the torn shirt over one shoulder
    f.shape([(-9.0, 79), (-3, 83), (3, 83), (9.0, 79), (8.6, 70), (5.6, 60), (6.6, 50), (0, 47), (-6.8, 50), (-5.6, 60), (-8.8, 70)], SKIN, shade=SKIN_D, shade_by=(1.8, 0.4))
    for i in range(4):
        y = 72 - i * 2.9
        f.stroke([(-7.6 + i * 0.5, y + 1.0), (-4.8, y - 1.0), (-1.4, y + 0.6)], 0.6)
        f.stroke([(7.4 - i * 0.5, y + 1.0), (4.8, y - 1.0), (1.4, y + 0.6)], 0.6)
    f.stroke([(-7.6, 78.6), (-3.4, 77.8), (-0.8, 79.4)], 0.65)
    f.stroke([(7.6, 78.6), (3.4, 77.8), (0.8, 79.4)], 0.65)
    f.dot(0, 55.0, 0.6)
    f.shape([(-9.8, 80.4), (-5.4, 83.4), (-2.6, 80.0), (1.0, 72.4), (5.6, 66), (8.6, 63.4, 1), (6.4, 59.6), (8.4, 55), (10.0, 46), (12.4, 36.4, 1), (9.4, 39.0), (8.2, 32.0, 1), (5.2, 38.4), (2.6, 30.2, 1), (0.6, 37.6), (-2.4, 33.0, 1), (-4.4, 38.6), (-8.4, 31.4, 1), (-8.8, 38.8), (-12.0, 37.0, 1), (-9.4, 47), (-6.8, 59), (-9.4, 70)],
            150, shade=104, shade_by=(2.0, 0.5))
    folds(f, [[(-6.6, 78), (-4.6, 68), (-5.4, 58)], [(-2.8, 74), (-0.6, 64), (-1.6, 52), (-2.4, 40)], [(4.0, 60), (5.8, 50), (6.0, 40)], [(-5.6, 56), (-7.2, 46), (-7.6, 39)]], 0.7)
    f.shape([(-4.4, 52), (-1.4, 53), (-0.8, 47.0), (-3.6, 46)], SKIN, w=0.6)
    f.stroke([(-7.6, 60.0), (0, 58.4), (7.0, 60.4)], 1.7)
    f.stroke([(-7.6, 60.0), (0, 58.4), (7.0, 60.4)], 0.7, 200)
    f.stroke([(4.4, 59.4), (6.4, 54), (5.4, 49)], 1.2)
    for sh, tgt, bend, ang, kind, side in (((9.6, 77.5), (20.5, 99), -1, 74, "splay", 1), ((-9.6, 77.0), (-19.0, 101.0), -1, 108, "splay", -1)):
        e, h = sleeve(f, sh, tgt, bend, SKIN, SKIN_D, (6.4, 5.6, 5.0, 4.8, 3.5), l1=17.0, l2=15.5, folds=False)
        g, u = frame(sh, e), frame(e, h)
        f.stroke([tuple(u(0.1, 0.8)), tuple(u(0.6, 0.6))], 0.45)
        for t, s in ((0.5, 0.8), (0.3, -0.8)):
            q = u(t, s)
            f.shape([ellipse(q[0], q[1], 0.85, 0.7, 20)], 120, w=0.4, smooth=False)
        if side < 0:
            f.shape([tuple(g(-0.15, 3.6)), tuple(g(0.35, 4.2)), tuple(g(0.62, 4.0)) + (1,), tuple(g(0.5, 1.4)), tuple(g(0.72, -0.8)) + (1,), tuple(g(0.46, -2.2)), tuple(g(0.55, -4.2)) + (1,), tuple(g(-0.1, -3.8))], 150, shade=104, shade_by=(0.9, 0.7), w=0.9)
        hand(f, h, ang, kind, side, 1.05)
    neck(f, (0, 81.5), (-0.6, 88), 5.6)
    f.stroke([(-1.8, 87), (-1.2, 83)], 0.5)
    d = Head(f, (-1.0, 86.0), 15.4, -12)
    r = np.random.default_rng(21)
    back = []
    for a in np.concatenate([np.linspace(48, 222, 24), np.linspace(70, 215, 18)]):
        a += r.uniform(-6, 6)
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        l = 0.24 + r.uniform(0.0, 0.34)
        k = np.array([-0.08 + ca * 0.30, 0.62 + sa * 0.33])
        m = k + np.array([ca, sa]) * l * 0.45 + (0, 0.02)
        e = m + np.array([ca, sa]) * l * 0.35 + (r.uniform(-0.05, 0.05), -0.05 - l * 0.22)
        t = e + (ca * 0.05 + r.uniform(-0.07, 0.04), -0.10 - l * 0.35)
        back.append([tuple(k), tuple(m), tuple(e), tuple(t)])
    d.shape([(-0.42, 0.40), (-0.44, 0.74), (-0.30, 0.98), (-0.02, 1.06), (0.22, 0.98), (0.30, 0.80), (0.0, 0.5), (-0.2, 0.3)], 150, w=0.6)
    d.locks(back, 176, 0.5, 0.075)
    d.face("open", 0.055, gaunt=1.2, old=0.9, wide=1.7, look=-0.012, ear=False)
    d.locks([[(0.10, 1.00), (-0.06, 0.92), (-0.17, 0.72), (-0.20, 0.46)], [(0.04, 1.02), (-0.16, 0.90), (-0.28, 0.66), (-0.28, 0.34)], [(0.14, 1.00), (0.02, 0.90), (-0.06, 0.76), (-0.11, 0.60)],
             [(0.16, 1.00), (0.24, 0.92), (0.31, 0.80), (0.39, 0.72)], [(0.12, 1.01), (0.13, 0.92), (0.08, 0.80)], [(-0.02, 1.03), (-0.22, 0.90), (-0.37, 0.64), (-0.38, 0.26)]], 176, 0.5, 0.07)
    beard = [[(0.02 + 0.055 * i, 0.10 + (0.03 if i in (0, 5) else 0)), (0.0 + 0.055 * i, -0.08), (-0.02 + 0.06 * i + r.uniform(-0.03, 0.03), -0.26 - 0.05 * (i % 2))] for i in range(6)]
    d.locks(beard + [[(-0.10, 0.22), (-0.12, 0.04), (-0.08, -0.12)]], 186, 0.55, 0.10)
    d.locks([[(0.155, 0.272), (0.06, 0.24), (0.02, 0.12)], [(0.18, 0.272), (0.27, 0.24), (0.30, 0.14)]], 186, 0.5, 0.075)
    for q in ((-0.10, 0.36), (0.27, 0.72), (0.06, 0.78)):
        p = d.T([q])[0]
        f.shape([ellipse(p[0], p[1], 0.75, 0.6)], 130, w=0.4, smooth=False)
    return {"breast": (0, 73), "hand": (-18.6, 99.0), "top": 103}


def child(f):
    """A small child in a long shirt, trusting, a wooden bird on a stick in its fist. Large head, short limbs (own scale: 100 = its height)."""
    for x in (-8.0, 7.0):
        f.limb([(x * 0.8, 32), (x, 17), (x, 6)], [9.0, 8.4, 6.4], SKIN, shade=SKIN_D, shade_by=(1.4, 0.2), w=1.4)
        bare_foot(f, (x, 5.4), -1, 0, 1.25)
    f.shape([(-10.5, 72), (0, 76), (10.5, 72), (13.5, 54), (18.0, 27), (9, 23.6), (0, 26), (-8, 23.4), (-17.5, 27), (-13.5, 54)], WHITE, shade=WHITE_D, shade_by=(3.2, 0.6), w=1.6)
    folds(f, [[(-5.6, 62), (-8.6, 44), (-10.4, 28)], [(0.4, 62), (0, 44), (-0.8, 29)], [(6.4, 62), (9.6, 44), (11.0, 28)]], 1.0)
    f.stroke([(-9.0, 68), (0, 66.4), (9.2, 68)], 0.9)
    e, h = sleeve(f, (-11.5, 69), (-22.0, 56), 1, WHITE, WHITE_D, (11.0, 11.6, 11.0, 9.4, 8.4), l1=14, l2=11, w=1.5)
    hand(f, h, 206, "open", -1, 1.1)
    e, h = sleeve(f, (11.5, 69), (17.5, 62), 1, WHITE, WHITE_D, (11.0, 11.6, 11.0, 9.4, 8.4), l1=13, l2=11, w=1.5)
    f.limb([(16.6, 52), (21.5, 86)], [2.6, 2.4], 184, w=1.1)
    f.shape([(12.0, 88), (17, 85.4), (24, 86), (31, 91.4), (36.0, 91.0, 1), (32, 95), (25.6, 95.4), (19.0, 95.6), (15.0, 98.4), (11.0, 96.0), (6.4, 94.4, 1), (11.0, 92.4)], 226, w=1.4, shade=170, shade_by=(0.6, 1.4))
    f.stroke([(19, 91), (25, 89.6), (30, 93)], 1.0)
    f.dot(13.4, 95.0, 0.9)
    hand(f, (17.6, 62.4), 82, "fist", 1, 1.05)
    neck(f, (0, 72), (0, 78), 9.0)
    d = Head(f, (-0.6, 74.0), 25.5, -13)
    hair = [(-0.40, 0.92), (-0.12, 1.06), (0.20, 1.0), (0.37, 0.80), (0.36, 0.68), (0.26, 0.73), (0.08, 0.72), (-0.10, 0.70), (-0.17, 0.46), (-0.22, 0.24), (-0.40, 0.22), (-0.49, 0.50)]
    d.shape([(-0.30, 0.86), (-0.05, 1.0), (0.20, 0.93), (0.335, 0.74), (0.35, 0.56), (0.325, 0.48), (0.365, 0.36), (0.345, 0.20), (0.25, 0.06), (0.13, 0.005), (0.0, 0.035), (-0.15, 0.13), (-0.25, 0.30), (-0.28, 0.48)], SKIN + 8, w=1.4, shade=SKIN_D + 8, shade_by=(1.8, 0.8))
    d._eye(0.005, 0.40, 0.085, 0.062, 0.028, 0, 1)
    d._eye(0.255, 0.405, 0.06, 0.060, 0.022, 0, -1)
    d.line([(-0.09, 0.535), (0.01, 0.565), (0.09, 0.545)], 0.8, color=60, taper=0.4)
    d.line([(0.21, 0.555), (0.27, 0.570), (0.325, 0.54)], 0.7, color=60, taper=0.4)
    d.line([(0.215, 0.315), (0.248, 0.275), (0.222, 0.245), (0.18, 0.252)], 0.95, taper=(0.4, 0.1))
    d.line([(0.10, 0.155), (0.155, 0.165), (0.185, 0.155), (0.24, 0.17)], 1.0, taper=0.25)
    d.line([(0.14, 0.115), (0.19, 0.11)], 0.6, color=90)
    d.line([(-0.10, 0.25), (-0.06, 0.20), (-0.06, 0.15)], 0.5, color=120)
    d.shape(hair, 158, shade=112, shade_by=(1.8, 0.6), w=1.5)
    for q in ([(-0.02, 1.0), (0.12, 0.90), (0.14, 0.75)], [(-0.06, 1.0), (-0.12, 0.84), (-0.08, 0.72)], [(-0.12, 0.98), (-0.30, 0.74), (-0.30, 0.28)], [(0.02, 1.0), (0.24, 0.90), (0.30, 0.76)]):
        d.line(q, 0.9)
    return {"breast": (0, 58), "hand": (-24.0, 55.0), "top": 100}


def devil(f):
    """The devil at the tail of the dance: goat legs, bat's wings, the head of a beast, the open book of the seven sins held up to who stands before the wall."""
    # wings
    for s in (-1, 1):
        w = [(s * 7, 80), (s * 11, 98), (s * 16, 116), (s * 18.5, 121, 1), (s * 22.5, 106), (s * 24.4, 90), (s * 23.6, 76, 1), (s * 20.4, 82), (s * 18.0, 72, 1), (s * 14.4, 77), (s * 11.0, 68, 1), (s * 9, 72)]
        f.shape(w, 60, w=1.2, light=104, light_by=(0.8, -0.4))
        for q in ([(s * 18.5, 120), (s * 20.8, 98), (s * 23.0, 78)], [(s * 18.2, 119), (s * 16.4, 96), (s * 17.8, 75)], [(s * 17.6, 118), (s * 12.4, 94), (s * 11.4, 71)]):
            f.stroke(q, 1.5, SOOT, taper=(0, 0.2))
            f.stroke(q, 0.6, 128, taper=(0, 0.3))
    # tail
    f.stroke([(4, 46), (13, 38), (17.5, 27), (14.5, 16), (18.0, 10.0)], 2.6, SOOT, taper=0)
    f.stroke([(4, 46), (13, 38), (17.5, 27), (14.5, 16), (18.0, 10.0)], 1.2, 96, taper=0)
    f.shape([(16.4, 11.4, 1), (15.4, 6.0, 1), (22.6, 3.8, 1), (21.0, 11.6, 1)], 96, w=0.9)
    # shaggy goat legs: thigh forward, the hock back, the cloven hoof
    for hip, kn, hk, hoof in (((5.0, 48), (13.0, 33), (9.0, 17), (13.5, 4)), ((-5.0, 48), (-13.0, 34), (-6.6, 18), (-11.0, 4))):
        f.limb([hk, hoof], [5.6, 4.4], 78, w=1.0, light=124, light_by=(0.8, 0))
        f.limb([hip, tuple((np.array(hip) + kn) * 0.5), kn, tuple((np.array(kn) + hk) * 0.5), hk], [13.0, 13.4, 10.6, 7.8, 5.4], 78, light=124, light_by=(1.3, 0.1), w=1.1)
        r = np.random.default_rng(int(abs(kn[0]) * 10))
        g, k = frame(hip, kn), frame(kn, hk)
        for q, half in ((g, 5.4), (k, 3.6)):
            for t in np.linspace(0.05, 1.0, 7):
                for s in (-0.8, -0.3, 0.2, 0.7):
                    p = q(t + r.uniform(-0.05, 0.05), s * half)
                    f.stroke([tuple(p), (p[0] + r.uniform(-1.0, 1.0), p[1] - 3.2)], 0.65, color=int(r.choice([18, 18, 140])), taper=(0.0, 0.6))
        x, y = hoof
        f.shape([(x - 2.6, y + 1.6), (x + 2.4, y + 1.6), (x + 3.4, y - 3.9, 1), (x - 0.4, y - 3.9, 1), (x - 1.0, y - 1.2), (x - 1.8, y - 3.9, 1), (x - 6.4, y - 3.9, 1)], 30, w=0.8, light=104, light_by=(0.6, 0.0))
    # a starved body, ribs under a shaggy hide
    f.shape([(-11.0, 80), (-4, 84), (4, 84), (11.5, 80), (11.2, 70), (8.6, 60), (9.8, 49), (5, 43.5), (0, 42.4), (-5, 43.5), (-9.6, 49), (-8.4, 60), (-11.4, 70)], 104, shade=66, shade_by=(2.8, 0.4), light=146, light_by=(1.2, 0.0), w=1.1)
    for i in range(5):
        y = 75.0 - i * 3.3
        for s in (-1, 1):
            f.fold([(s * 1.4, y), (s * 5.0, y - 2.2), (s * (9.2 - i * 0.5), y + 0.4)], 0.6)
    f.soft([(-6, 57), (0, 60), (6, 57), (5, 47), (0, 44), (-5, 47)], 20, 0.42, 2.0)
    r = np.random.default_rng(66)
    for _ in range(120):
        x, y = r.uniform(-10, 10), r.uniform(44, 81)
        if abs(x) > 8.4 or y < 60 or r.random() < 0.2:
            f.stroke([(x, y), (x + r.uniform(-0.8, 0.8), y - 1.8), (x + r.uniform(-1.4, 1.4), y - r.uniform(2.6, 4.4))], r.uniform(0.35, 0.75), color=int(r.choice([18, 18, 40, 132])), taper=(0.0, 0.6))
    # the head of a beast: horns, goat's ears, a long muzzle with the tongue out
    neck(f, (0, 80), (0.6, 90), 9.0, 104)
    d = Head(f, (0.4, 84.5), 15.5, 6, mirror=True, skin=112, dark=72)
    for k, pts in ((1, [(-0.16, 0.92), (-0.40, 1.22), (-0.66, 1.58), (-0.46, 2.0)]), (-1, [(0.12, 0.96), (0.26, 1.30), (0.50, 1.66), (0.40, 2.08)])):
        q = d.T(pts)
        f.shape([tube(q, [5.0, 4.2, 2.8, 0.6])], 176, shade=120, shade_by=(0.9, 0.4), smooth=False)
        m = curve(q, step=2.0)
        for i in range(1, len(m) - 3):
            t = m[i + 1] - m[i]
            t = t / np.linalg.norm(t)
            n = np.array([-t[1], t[0]]) * (2.0 - 1.5 * i / len(m))
            if r.random() < 0.8:
                f.stroke([tuple(m[i] - n), tuple(m[i] + t * 0.7), tuple(m[i] + n)], 0.5, taper=0)
    d.shape([(-0.24, 0.66), (-0.50, 0.70), (-0.82, 0.48), (-0.52, 0.46), (-0.24, 0.48)], 104, w=0.8)
    d.shape([(0.36, 0.40), (0.62, 0.36), (0.60, 0.16), (0.30, 0.14), (0.16, 0.26)], 30, w=0)
    d.shape([(0.50, 0.24), (0.66, 0.16), (0.70, -0.02), (0.63, -0.12), (0.57, 0.02), (0.48, 0.14)], 150, w=0.5)
    d.shape([(0.02, 0.36), (0.24, 0.22), (0.44, 0.17), (0.62, 0.17), (0.60, 0.06), (0.40, 0.0), (0.16, 0.0), (-0.04, 0.10)], 104, w=0.8, shade=66, shade_by=(0.8, 0.8))
    d.shape([(-0.30, 0.22), (-0.34, 0.62), (-0.24, 0.90), (0.0, 1.0), (0.18, 0.90), (0.30, 0.72), (0.52, 0.60), (0.74, 0.50), (0.78, 0.38), (0.70, 0.30), (0.46, 0.31), (0.26, 0.32), (0.10, 0.24), (-0.08, 0.10)], 112, w=1.0, shade=70, shade_by=(1.6, 0.8))
    d.shape([(0.09, 0.63), (0.17, 0.70), (0.25, 0.63), (0.17, 0.58)], 168, w=0.6)
    f.dot(*d.T([(0.18, 0.635)])[0][:2], 0.6)
    d.line([(0.02, 0.70), (0.16, 0.76), (0.30, 0.66)], 0.9)
    d.line([(0.70, 0.45), (0.66, 0.41)], 0.8, taper=0)
    for x in (0.34, 0.45, 0.56, 0.66):
        d.shape([(x - 0.022, 0.315, 1), (x + 0.022, 0.315, 1), (x + 0.004, 0.23, 1)], 190, w=0)
    d.locks([[(0.08, 0.05), (0.06, -0.12), (0.0, -0.28)], [(0.17, 0.03), (0.16, -0.16), (0.12, -0.36)], [(0.26, 0.03), (0.28, -0.10), (0.24, -0.24)]], 60, 0.5, 0.11)
    face = f.metres(d.T([(0.22, 0.52)])[0])
    return {"breast": (0, 73), "hand": (0, 0), "top": 122, "face": face}


SIGNS = 7


def devils_book(f, at=(-1.0, 27.0)):
    """The open book, its two pages to the onlooker: seven lines, each with a small sign; then the claws that hold it."""
    x, y = at
    cover = [(x - 17.6, y - 2.0, 1), (x - 1.0, y - 5.0, 1), (x + 1.0, y - 5.0, 1), (x + 17.6, y - 2.0, 1), (x + 18.0, y + 22.0, 1), (x + 1.0, y + 19.0, 1), (x - 1.0, y + 19.0, 1), (x - 18.0, y + 22.0, 1)]
    f.shape(cover, 34, w=1.2)
    for s in (-1, 1):
        page = [(x + s * 0.2, y - 3.4, 1), (x + s * 8, y - 0.6), (x + s * 16.2, y - 0.8, 1), (x + s * 16.6, y + 20.4, 1), (x + s * 8, y + 20.8), (x + s * 0.2, y + 17.4, 1)]
        f.shape(page, 240, w=0.9, shade=190, shade_by=(1.2 if s < 0 else 0.6, 0.4))
    f.stroke([(x, y + 17.4), (x, y - 3.4)], 1.2, taper=0)
    rows = [(-1, 0), (-1, 1), (-1, 2), (-1, 3), (1, 0), (1, 1), (1, 2)]
    for i, (s, k) in enumerate(rows):
        cy = y + 16.8 - k * 5.0 + (0.0 if s < 0 else -1.6)
        cx = x - 10.2 if s < 0 else x + 3.8
        _sign(f, i, cx, cy)
        x0, x1 = (cx + 3.2, x - 1.4) if s < 0 else (cx + 3.2, x + 13.4)
        f.stroke([(x0, cy + 0.8), ((x0 + x1) / 2, cy + 1.2), (x1, cy + 0.6)], 0.75, color=40, taper=0.05)
        f.stroke([(x0, cy - 1.2), ((x0 + x1) / 2, cy - 0.8), (x1 - 2.0, cy - 1.3)], 0.75, color=40, taper=0.05)


def _sign(f, i, x, y):
    """Seven small signs, one a sin: crown, purse, mirror, flame, bowl, eye, shut bed."""
    L = lambda q: [(x + a * 1.12, y + b * 1.12) + tuple(c) for a, b, *c in q]
    if i == 0:
        f.shape(L([(-2, -1.6, 1), (2, -1.6, 1), (2.3, 1.8, 1), (0.9, 0.2, 1), (0, 2.2, 1), (-0.9, 0.2, 1), (-2.3, 1.8, 1)]), 40, w=0.3)
    elif i == 1:
        f.shape(L([(-1.0, 1.6), (1.0, 1.6), (0.8, 0.8), (2.0, -1.0), (0, -2.0), (-2.0, -1.0), (-0.8, 0.8)]), 40, w=0.3)
    elif i == 2:
        f.shape([ellipse(x, y + 0.6, 1.6, 1.7)], None, w=0.8, smooth=False)
        f.stroke(L([(0, -1.0), (0, -2.4)]), 0.9, taper=0)
    elif i == 3:
        f.shape(L([(0, 2.4, 1), (1.6, 0), (0.8, -1.9), (-0.9, -1.9), (-1.5, -0.2), (-0.5, 0.4)]), 40, w=0.3)
    elif i == 4:
        f.shape(L([(-2.2, 0.6, 1), (2.2, 0.6, 1), (1.2, -1.6), (-1.2, -1.6)]), 40, w=0.3)
        f.stroke(L([(-0.6, 1.2), (0.0, 2.0), (-0.2, 2.6)]), 0.5)
    elif i == 5:
        f.shape(L([(-2.3, 0), (0, 1.5), (2.3, 0), (0, -1.5)]), None, w=0.6)
        f.dot(x, y, 0.8, 40)
    else:
        f.shape(L([(-2.2, -1.6, 1), (2.2, -1.6, 1), (2.2, 0.2, 1), (-1.0, 0.2, 1), (-1.0, 1.6, 1), (-2.2, 1.6, 1)]), 40, w=0.3)


def devils_arms(f, at=(-1.0, 27.0)):
    x, y = at
    for sh, tgt, bend, s in (((12.6, 76), (x + 18.2, y + 8), 1, 1), ((-12.6, 76), (x - 18.2, y + 8), -1, -1)):
        e, h = sleeve(f, sh, tgt, bend, 118, 76, (8.6, 8.6, 6.8, 6.4, 4.8), l1=20.0, l2=20.0, folds=False)
        u = frame(e, h)
        for t in (0.15, 0.35, 0.55):
            f.stroke([tuple(u(t, 2.0)), tuple(u(t + 0.1, 0.6))], 0.6)
        base = np.array([x + s * 18.0, y + 4.5])
        f.shape([ellipse(base[0] + s * 0.6, base[1] + 0.6, 2.8, 4.2, s * 14)], 118, w=0.9, smooth=False)
        for k in range(4):
            a = base + (0, 3.4 - k * 2.3)
            b = a + (-s * 3.2, -0.8)
            f.shape([tube([tuple(a), tuple((a + b) / 2 + (0, 0.6)), tuple(b)], [2.3, 2.1, 1.5])], 118, w=0.7, smooth=False)
            f.shape([tuple(b + (0, 0.9)), tuple(b + (0, -0.9)), tuple(b + (-s * 1.8, -1.0)) + (1,)], 30, w=0.4)
