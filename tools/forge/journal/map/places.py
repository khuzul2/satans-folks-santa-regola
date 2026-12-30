"""One little drawing for every place of the map, twice: as somebody draws it who stood there (`seen`), and as he imagines it when he
has only been told (`told`: thin, in broken lines, and often wrong). Every drawing stands with the middle of its foot at (0, 0)."""
from __future__ import annotations

import math

import drawings as D
import quill
import stones

SPAN = (5.0, 4.2, 2.5, 3.2)        # a drawing's sheet in cm, and where its foot stands on it


# -- seen ---------------------------------------------------------------------------------------------------------

def arrival(q):
    """The road climbs out of the fog between two trees."""
    r = q.r
    D.fir(q, -0.52, 0.10, 0.98, 0)
    D.fir(q, -0.96, 0.20, 0.74, 2)
    D.fir(q, 0.92, 0.18, 0.70, 0)
    D.bare_tree(q, 0.55, 0.14, 0.98, -0.20)
    D.tuft(q, -0.24, 0.20, 0.10)
    D.tuft(q, 0.30, 0.24, 0.09)
    for k in range(9):                                               # fog: the pen goes over the page and says nothing
        y = 0.34 + 0.055 * k + r.gauss(0.0, 0.012)
        x = -1.35 + r.uniform(-0.25, 0.5) + (0.12 * k if k > 5 else 0.0)
        while x < 1.35 - (0.12 * k if k > 5 else 0.0):
            L = r.uniform(0.35, 1.1)
            q.line([(x, y), (x + L * 0.3, y - 0.022), (x + L * 0.65, y + 0.018), (x + L, y - 0.006)], 0.024, (0.4, 0.9, 0.3), shake=0.5, blob=0.0)
            x += L + r.uniform(0.08, 0.4)


def crossroads(q):
    D.bare_tree(q, 0.52, -0.06, 1.02, -0.12)
    q.line([(0.44, -1.13), (0.50, -1.19), (0.57, -1.15), (0.50, -1.10), (0.44, -1.13)], 0.04, shake=0.2)      # somebody sits in it
    q.line([(0.56, -1.14), (0.63, -1.08)], 0.03, shake=0.2)
    market_cross(q, -0.10, 0.0, 1.16)
    D.ground(q, -0.55, 0.85, 0.06)
    D.tuft(q, 0.30, 0.10, 0.11)


def market_cross(q, x, y, h):
    """The pillar on its steps."""
    b = h * 0.23
    q.s.wipe([(x - b * 1.5 + q.shift[0], y + q.shift[1]), (x - b * 0.7 + q.shift[0], y - b + q.shift[1]), (x - 0.05 + q.shift[0], y - h + q.shift[1]), (x + 0.05 + q.shift[0], y - h + q.shift[1]),
              (x + b * 0.7 + q.shift[0], y - b + q.shift[1]), (x + b * 1.5 + q.shift[0], y + q.shift[1])])
    for k in range(3):
        w = b * (1.45 - 0.42 * k)
        yy = y - b * k / 3.0
        q.edges([(x - w, yy), (x - w, yy - b / 3.0), (x + w, yy - b / 3.0), (x + w, yy)], 0.032, over=0.012, skip=(3,) if k else ())
        q.hatch([(x + w * 0.45, yy - b / 3.0), (x + w, yy - b / 3.0), (x + w, yy), (x + w * 0.45, yy)], 88.0, 0.05, 0.022)
    s = 0.042 * h
    q.line([(x - s, y - b), (x - s * 0.8, y - h * 0.72)], 0.032, shake=0.4)
    q.line([(x + s, y - b), (x + s * 0.8, y - h * 0.72)], 0.046, shake=0.4)
    q.hatch([(x, y - b), (x + s, y - b), (x + s, y - h * 0.72), (x, y - h * 0.72)], 60.0, 0.055, 0.020)
    D.cross(q, x, y - h * 0.70, h * 0.30, 0.066)


def gate(q):
    r = q.r
    for s in (-1, 1):                                                # hewn posts, wedged with stones
        x = 0.52 * s
        q.s.wipe([(x - 0.07 + q.shift[0], q.shift[1]), (x - 0.07 + q.shift[0], -0.92 + q.shift[1]), (x + 0.07 + q.shift[0], -0.92 + q.shift[1]), (x + 0.07 + q.shift[0], q.shift[1])])
        q.edges([(x - 0.065, 0.0), (x - 0.055, -0.90), (x + 0.055, -0.90), (x + 0.065, 0.0)], 0.036, closed=False, over=0.02)
        q.hatch([(x + 0.0, -0.9), (x + 0.055, -0.9), (x + 0.065, 0.0), (x + 0.01, 0.0)], 84.0, 0.03, 0.022, short=0.3)
        for k in range(4):
            sx = x + (-0.14 + 0.09 * k)
            q.line([(sx - 0.05, 0.02), (sx - 0.02, -0.06 - 0.03 * r.random()), (sx + 0.04, -0.05), (sx + 0.05, 0.02)], 0.030, shake=0.3)
        q.line([(x - s * 0.04, -0.60), (x - s * 0.20, -0.86)], 0.050, shake=0.4)
    q.line([(-0.74, -0.90), (0.0, -0.865), (0.76, -0.93)], 0.052, (1.0, 1.0, 1.0), shake=0.7, flat=0.5)      # the beam sags
    q.line([(-0.70, -0.97), (0.0, -0.935), (0.72, -1.0)], 0.036, shake=0.7)
    q.s.wipe([(-0.86 + q.shift[0], -0.99 + q.shift[1]), (-0.70 + q.shift[0], -1.26 + q.shift[1]), (0.72 + q.shift[0], -1.29 + q.shift[1]), (0.88 + q.shift[0], -1.02 + q.shift[1])])
    slab = [(-0.86, -0.99), (-0.70, -1.26), (0.72, -1.29), (0.88, -1.02)]
    q.edges(slab, 0.040)
    q.hatch(slab, 96.0, 0.085, 0.024, short=0.25, first=0.7)
    q.line([(-0.79, -1.12), (0.0, -1.10), (0.80, -1.15)], 0.022, shake=0.5)
    q.line([(0.16, -0.88), (0.17, -0.74)], 0.024, shake=0.2)         # the lantern
    q.edges([(0.10, -0.74), (0.24, -0.74), (0.22, -0.55), (0.12, -0.55)], 0.032, over=0.01)
    q.line([(0.17, -0.70), (0.17, -0.60)], 0.036, shake=0.2)
    D.fence(q, [(-1.18, 0.02), (-0.66, 0.0)], 0.24, 0.10)
    D.fence(q, [(0.68, 0.0), (1.14, 0.04)], 0.24, 0.10)


def inn(q):
    c = D.cottage(q, 0.0, 0.0, 2.05, 1.62, 1, smoke=0.62, chim=0.62, windows=0, wall=0.44)
    for x in (0.28, 0.58, 0.86):                                     # the one light there was
        D.window(q, x, -0.44, 0.15, 0.17, lit=True)
    D.window(q, -0.68, -0.24, 0.12, 0.17, lit=True)
    D.window(q, 0.62, -0.13, 0.15, 0.17, lit=True)
    q.line([(-0.24, -0.62), (-0.42, -0.70), (-0.60, -0.71)], 0.042, shake=0.4)      # the sign on its arm
    q.line([(-0.52, -0.70), (-0.52, -0.63)], 0.022, shake=0.2)
    q.edges([(-0.62, -0.63), (-0.42, -0.63), (-0.43, -0.41), (-0.61, -0.41)], 0.034, over=0.012)
    q.dot(-0.52, -0.55, 0.075)                                       # a Moor's head, or what the rain left of it
    q.line([(-0.575, -0.45), (-0.52, -0.49), (-0.465, -0.45)], 0.030, shake=0.2)
    q.edges([(0.95, 0.10), (1.28, 0.08)], 0.040, closed=False)       # a bench
    q.line([(1.00, 0.10), (1.00, 0.19)], 0.030, shake=0.2)
    q.line([(1.23, 0.09), (1.23, 0.18)], 0.030, shake=0.2)
    return c


def square(q):
    well(q, -0.42, 0.08, 0.88)
    market_cross(q, 0.42, 0.0, 1.30)
    for x, y in ((-0.95, 0.10), (0.02, 0.17), (0.86, 0.12)):
        q.tick(x, y, r_pm(q, 4.0), 0.16, 0.022)


def r_pm(q, a):
    return q.r.uniform(-a, a)


def well(q, x, y, h):
    w = h * 0.36
    q.line([(x - w, y - h * 0.34), (x, y - h * 0.41), (x + w, y - h * 0.34)], 0.030, shake=0.3)
    q.line([(x - w, y - h * 0.34), (x, y - h * 0.27), (x + w, y - h * 0.34)], 0.036, shake=0.3)
    q.black([(x - w * 0.8, y - h * 0.34), (x, y - h * 0.385), (x + w * 0.8, y - h * 0.34), (x, y - h * 0.295)], 6.0, 0.03)
    q.line([(x - w, y - h * 0.34), (x - w * 0.94, y - 0.02), (x, y + 0.045), (x + w * 0.94, y - 0.02), (x + w, y - h * 0.34)], 0.038, shake=0.4)
    for k in range(5):
        a = -0.75 + 0.36 * k
        q.line([(x + w * a, y - h * 0.27 + abs(a) * 0.03), (x + w * a, y - 0.01)], 0.021, (0.9, 0.7, 0.4), shake=0.3)
    q.line([(x - w * 0.9, y - h * 0.15), (x, y - h * 0.08), (x + w * 0.9, y - h * 0.15)], 0.021, shake=0.4)
    for s in (-1, 1):
        q.line([(x + s * w * 0.86, y - h * 0.36), (x + s * w * 0.82, y - h * 0.76)], 0.036, shake=0.3)
    roof = [(x - w * 1.35, y - h * 0.72), (x - w * 0.75, y - h), (x + w * 0.85, y - h * 1.01), (x + w * 1.4, y - h * 0.73)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in roof])
    q.edges(roof, 0.036, over=0.02)
    q.hatch(roof, 98.0, 0.07, 0.023, short=0.25)
    q.line([(x, y - h * 0.72), (x, y - h * 0.52)], 0.020, shake=0.2)
    q.edges([(x - 0.035, y - h * 0.52), (x + 0.035, y - h * 0.52), (x + 0.025, y - h * 0.44), (x - 0.025, y - h * 0.44)], 0.024, over=0.0)


def church(q):
    # the nave, its door to the reader
    x0, x1, eave, ridge = -0.02, 1.02, -0.74, -1.40
    c = (x0 + x1) / 2
    tx, tw, th = -0.36, 0.30, 1.92                                   # the tower stands at its left
    q.s.wipe([(p + q.shift[0], s + q.shift[1]) for p, s in [(x0, 0), (x0 - 0.07, eave), (c, ridge), (x1 + 0.07, eave), (x1, 0)]])
    q.edges([(x0, 0.0), (x0, eave)], 0.034, closed=False)
    q.edges([(x1, 0.0), (x1, eave)], 0.048, closed=False)
    q.line([(x0 - 0.09, eave + 0.05), (c, ridge)], 0.040, shake=0.5)
    q.line([(c, ridge), (x1 + 0.09, eave + 0.05)], 0.050, shake=0.5)
    q.line([(x0 + 0.03, eave + 0.05), (c, ridge + 0.10)], 0.022, shake=0.5)
    q.line([(c, ridge + 0.10), (x1 - 0.03, eave + 0.05)], 0.022, shake=0.5)
    D.cross(q, c, ridge + 0.01, 0.20, 0.036)
    D.door(q, c, 0.0, 0.27, 0.46, arch=True)
    q.line([(c - 0.21, -0.02), (c - 0.21, -0.38), (c, -0.60), (c + 0.21, -0.38), (c + 0.21, -0.02)], 0.024, shake=0.4)
    q.line([(c + 0.105 * math.cos(a * math.tau / 10), -0.86 + 0.105 * math.sin(a * math.tau / 10)) for a in range(11)], 0.032, shake=0.2)
    q.line([(c - 0.09, -0.86), (c + 0.09, -0.86)], 0.022, shake=0.1)
    q.line([(c, -0.95), (c, -0.77)], 0.022, shake=0.1)
    q.hatch([(x1 - 0.22, eave - 0.10), (x1, eave), (x1, 0.0), (x1 - 0.17, 0.0)], 88.0, 0.055, 0.023, keep=0.95)
    # the tower: rubble, two arches where the bells hang, a steep cap
    a, b = tx - tw, tx + tw
    cap = [(a - 0.06, -th), (tx, -th - 0.62), (b + 0.06, -th)]
    q.s.wipe([(p + q.shift[0], s + q.shift[1]) for p, s in [(a, 0), (a, -th), (b, -th), (b, 0)]])
    q.s.wipe([(p + q.shift[0], s + q.shift[1]) for p, s in cap])
    q.edges([(a, 0.02), (a + 0.02, -th)], 0.038, closed=False)
    q.edges([(b, 0.02), (b - 0.01, -th)], 0.050, closed=False)
    q.line([(a - 0.07, -th), (b + 0.07, -th)], 0.042, shake=0.4)
    q.line([(a - 0.07, -th), (tx - 0.03, -th - 0.30), (tx, -th - 0.63)], 0.038, shake=0.4)
    q.line([(tx, -th - 0.63), (tx + 0.05, -th - 0.30), (b + 0.07, -th)], 0.050, shake=0.4)
    q.hatch([(tx, -th - 0.60), (b + 0.05, -th), (tx + 0.01, -th)], 66.0, 0.052, 0.024)
    D.cross(q, tx, -th - 0.60, 0.24, 0.034)
    for s in (-1, 1):
        D.window(q, tx + s * 0.105, -th + 0.44, 0.14, 0.32, arch=True)
    q.line([(a, -th + 0.52), (tx, -th + 0.535), (b, -th + 0.51)], 0.026, shake=0.4)
    q.line([(a, -0.92), (tx, -0.90), (b, -0.925)], 0.026, shake=0.4)
    D.window(q, tx, -0.52, 0.07, 0.17)
    q.hatch([(tx + 0.13, -th + 0.53), (b, -th + 0.53), (b, -0.94), (tx + 0.10, -0.94)], 87.0, 0.050, 0.023, keep=0.95)
    q.hatch([(tx + 0.10, -0.90), (b, -0.90), (b, 0.0), (tx + 0.12, 0.0)], 87.0, 0.052, 0.023, keep=0.95)
    for _ in range(9):                                               # its stones, where one bothers to draw them
        sx, sy = q.r.uniform(a + 0.04, tx + 0.02), q.r.uniform(-1.32, -0.08)
        q.line([(sx, sy), (sx + 0.07, sy + 0.004)], 0.021, shake=0.2)
    D.ground(q, a - 0.22, x1 + 0.30, 0.03)
    for x, h, lean in ((-1.02, 0.25, -0.10), (1.28, 0.27, 0.14), (1.50, 0.21, -0.12)):
        D.cross(q, x, 0.10, h, 0.034, lean)
        q.line([(x - 0.08, 0.11), (x, 0.085), (x + 0.09, 0.115)], 0.024, shake=0.3)


def rectory(q):
    D.cottage(q, 0.0, 0.0, 1.55, 1.62, -1, "shingle", chim=0.25, smoke=0.0, windows=2, wall=0.50, gable=0.42)
    for x in (-0.60, -0.32, -0.05):
        D.window(q, x, -0.56, 0.09, 0.15)
    D.window(q, 0.44, -0.86, 0.10, 0.17, arch=True)
    D.window(q, 0.44, -0.40, 0.10, 0.16)


def priest_house(q):
    D.cottage(q, 0.0, 0.0, 1.38, 1.18, 1, "shingle", chim=0.78, smoke=0.42, windows=1)
    D.cross(q, -0.46, -0.46, 0.22, 0.034)
    D.window(q, -0.44, -0.16, 0.10, 0.14)


def housekeeper(q):
    D.cottage(q, -0.18, 0.0, 1.25, 1.08, -1, chim=0.3, smoke=0.36)
    r = q.r                                                          # linen on the line
    q.line([(0.50, 0.06), (0.52, -0.46)], 0.032, shake=0.3)
    q.line([(1.22, 0.10), (1.20, -0.42)], 0.032, shake=0.3)
    q.line([(0.52, -0.43), (0.86, -0.36), (1.20, -0.40)], 0.022, shake=0.2)
    for a, b, d in ((0.57, 0.84, 0.30), (0.90, 1.14, 0.24)):
        q.line([(a, -0.40), (a + 0.01, -0.40 + d)], 0.026, shake=0.4)
        q.line([(b, -0.375), (b - 0.01, -0.37 + d)], 0.032, shake=0.4)
        q.line([(a + 0.01, -0.40 + d), ((a + b) / 2, -0.35 + d), (b - 0.01, -0.37 + d)], 0.030, shake=0.4)
        q.tick((a + b) / 2 + 0.04, -0.33, 92.0, d * 0.6, 0.020)


def baker(q):
    D.cottage(q, -0.12, 0.0, 1.35, 1.12, 1, windows=1)
    # the oven's dome leans on the wall
    cx, w, h = 0.86, 0.36, 0.44
    dome = [(cx - w, 0.05)] + [(cx - math.cos(a * math.pi / 8) * w, -0.12 - math.sin(a * math.pi / 8) * h * 0.72) for a in range(9)] + [(cx + w, 0.05)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in dome])
    q.line(dome, 0.044, shake=0.5)
    D.door(q, cx - 0.04, 0.03, 0.22, 0.20, arch=True)
    q.hatch([(cx + 0.12, -0.38), (cx + w, -0.12), (cx + w, 0.05), (cx + 0.15, 0.05)], 78.0, 0.055, 0.022)
    D.chimney(q, cx + 0.06, -0.38, 0.13, 0.20, 0.70)
    q.line([(0.28, 0.16), (0.98, 0.20)], 0.026, shake=0.4)           # the peel, two flat loaves on it
    q.line([(0.98, 0.15), (1.26, 0.16), (1.27, 0.25), (0.98, 0.25), (0.98, 0.15)], 0.028, shake=0.3)
    for x in (1.06, 1.17):
        q.line([(x - 0.05, 0.185), (x, 0.155), (x + 0.05, 0.185)], 0.030, shake=0.2)


def smith(q):
    # an open shed: two posts, a low roof, the fire inside
    r = q.r
    roof = [(-0.92, -0.62), (-0.66, -1.08), (0.60, -1.12), (0.90, -0.66)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in roof + [(0.80, 0.0), (-0.82, 0.0)]])
    D.thatch(q, roof[0], roof[1], roof[2], roof[3])
    q.black([(-0.74, -0.56), (0.06, -0.56), (0.05, -0.06), (-0.74, -0.04)], 82.0, 0.040)
    for x in (-0.80, 0.12, 0.80):
        q.s.wipe([(x - 0.03 + q.shift[0], q.shift[1]), (x - 0.03 + q.shift[0], -0.58 + q.shift[1]), (x + 0.03 + q.shift[0], -0.58 + q.shift[1]), (x + 0.03 + q.shift[0], q.shift[1])])
        q.line([(x - 0.03, 0.02), (x - 0.03, -0.60)], 0.032, shake=0.3)
        q.line([(x + 0.035, 0.02), (x + 0.03, -0.60)], 0.040, shake=0.3)
    # the hearth's hood in the dark side, left white
    q.s.wipe([(-0.58 + q.shift[0], -0.18 + q.shift[1]), (-0.50 + q.shift[0], -0.30 + q.shift[1]), (-0.20 + q.shift[0], -0.30 + q.shift[1]), (-0.12 + q.shift[0], -0.18 + q.shift[1])])
    for a in (-0.46, -0.36, -0.26):
        q.line([(a, -0.18), (a + 0.02, -0.25), (a + 0.005, -0.31)], 0.026, shake=0.2)
    q.hatch([(0.16, -0.56), (0.76, -0.58), (0.77, 0.0), (0.16, 0.0)], 0.0, 0.105, 0.021, short=0.25)      # boards
    q.line([(0.34, -0.58), (0.35, -0.02)], 0.022, shake=0.3)
    q.line([(0.56, -0.58), (0.55, -0.02)], 0.022, shake=0.3)
    D.chimney(q, 0.34, -1.02, 0.20, 0.34, 0.86)
    # the anvil on its block before the shed
    ax, ay = 0.46, 0.27
    anvil = [(ax - 0.27, ay - 0.27), (ax + 0.20, ay - 0.27), (ax + 0.18, ay - 0.19), (ax + 0.07, ay - 0.16), (ax + 0.08, ay - 0.10), (ax - 0.08, ay - 0.10), (ax - 0.07, ay - 0.16), (ax - 0.14, ay - 0.20)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in anvil])
    q.black(anvil, 8.0, 0.034)
    q.edges(anvil, 0.026, over=0.0)
    q.edges([(ax - 0.11, ay - 0.10), (ax - 0.12, ay + 0.06), (ax + 0.13, ay + 0.06), (ax + 0.11, ay - 0.10)], 0.030, closed=True, over=0.01)
    D.ground(q, -0.95, 1.02, 0.05)


def herbalist(q):
    D.cottage(q, -0.30, -0.10, 1.18, 1.10, 1, windows=1, chim=0.7, smoke=0.40)
    r = q.r
    for x in (-0.60, -0.48, -0.36):                                  # bundles under the eaves
        q.line([(x, -0.46), (x + 0.005, -0.36)], 0.040, (0.6, 1.0, 1.2), shake=0.2)
    D.fence(q, [(-0.72, 0.34), (0.10, 0.38), (0.92, 0.34), (1.08, 0.06)], 0.17, 0.085)
    for x, y, h, kind in ((-0.52, 0.16, 0.24, 0), (-0.20, 0.18, 0.20, 1), (0.10, 0.19, 0.30, 2), (0.42, 0.16, 0.26, 0), (0.70, 0.14, 0.34, 1), (0.92, 0.10, 0.22, 2)):
        q.line([(x, y), (x + 0.015, y - h * 0.5), (x + r.gauss(0.0, 0.02), y - h)], 0.028, shake=0.4)
        if kind == 0:                                                # leaves in pairs
            for f in (0.35, 0.6, 0.85):
                q.tick(x, y - h * f, -30.0, 0.085, 0.030)
                q.tick(x, y - h * f, -150.0, 0.085, 0.026)
        elif kind == 1:                                              # an umbel
            for a in (-150.0, -120.0, -90.0, -60.0, -30.0):
                q.tick(x, y - h * 0.82, a, 0.09, 0.021)
                q.dot(x + 0.10 * math.cos(math.radians(a)), y - h * 0.82 + 0.10 * math.sin(math.radians(a)), 0.030)
        else:                                                        # a poppy's head
            q.dot(x, y - h, 0.075)
            q.tick(x, y - h * 0.4, -20.0, 0.11, 0.030, 0.2)
            q.tick(x, y - h * 0.3, -165.0, 0.10, 0.028, -0.2)


def hunter(q):
    # logs laid across one another, antlers over the door, a hide on its frame
    r = q.r
    x0, x1, eave, ridge = -0.70, 0.40, -0.44, -0.92
    c = (x0 + x1) / 2
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in [(x0, 0), (x0 - 0.12, eave), (c, ridge), (x1 + 0.12, eave), (x1, 0)]])
    for k in range(5):
        y = -0.03 - 0.095 * k
        q.line([(x0 - r.uniform(0.02, 0.07), y), (c, y + r.gauss(0, 0.008)), (x1 + r.uniform(0.02, 0.07), y)], 0.030 if k % 2 else 0.036, shake=0.6)
        q.dot(x0 - 0.05, y - 0.045, 0.045)
        q.dot(x1 + 0.055, y - 0.045, 0.050)
    q.line([(x0 - 0.17, eave + 0.07), (c, ridge)], 0.046, shake=0.5)
    q.line([(c, ridge), (x1 + 0.17, eave + 0.07)], 0.058, shake=0.5)
    q.line([(x0 - 0.05, eave + 0.04), (c, ridge + 0.09)], 0.024, shake=0.5)
    q.line([(c, ridge + 0.09), (x1 + 0.05, eave + 0.04)], 0.024, shake=0.5)
    q.hatch([(c, ridge + 0.1), (x1, eave), (x0, eave)], 90.0, 0.085, 0.021, short=0.2)
    q.s.wipe([(c - 0.14 + q.shift[0], q.shift[1]), (c - 0.14 + q.shift[0], -0.42 + q.shift[1]), (c + 0.14 + q.shift[0], -0.42 + q.shift[1]), (c + 0.14 + q.shift[0], q.shift[1])])
    D.door(q, c, 0.0, 0.24, 0.40)
    for s in (-1, 1):                                                # antlers
        q.line([(c + s * 0.015, -0.50), (c + s * 0.12, -0.60), (c + s * 0.17, -0.76)], 0.036, shake=0.3)
        q.line([(c + s * 0.08, -0.565), (c + s * 0.06, -0.67)], 0.026, shake=0.2)
        q.line([(c + s * 0.14, -0.64), (c + s * 0.23, -0.68)], 0.026, shake=0.2)
    fx = 0.94
    q.edges([(fx - 0.27, 0.06), (fx - 0.24, -0.62)], 0.034, closed=False)
    q.edges([(fx + 0.27, 0.08), (fx + 0.24, -0.60)], 0.036, closed=False)
    q.edges([(fx - 0.32, -0.56), (fx + 0.32, -0.55)], 0.032, closed=False)
    q.edges([(fx - 0.32, 0.0), (fx + 0.32, 0.0)], 0.030, closed=False)
    hide = [(fx - 0.15, -0.50), (fx - 0.05, -0.44), (fx + 0.05, -0.44), (fx + 0.16, -0.50), (fx + 0.12, -0.33), (fx + 0.13, -0.18), (fx + 0.18, -0.05), (fx + 0.05, -0.11), (fx, -0.02), (fx - 0.05, -0.11), (fx - 0.17, -0.05), (fx - 0.12, -0.20), (fx - 0.11, -0.34), (fx - 0.15, -0.50)]
    q.line(hide, 0.034, shake=0.4)
    q.hatch(hide, 80.0, 0.050, 0.022, short=0.3)
    D.ground(q, -1.0, 1.35, 0.06)


def chain(q, x0, y0, x1, y1, sag, links, w=0.030, big=0.055):
    """Links seen in turn from the side and from the edge."""
    for k in range(links):
        f = (k + 0.5) / links
        x, y = x0 + (x1 - x0) * f, y0 + (y1 - y0) * f + sag * 4 * f * (1 - f)
        g = (k + 0.9) / links
        a = math.atan2((y1 - y0) / links + sag * 4 * (g * (1 - g) - f * (1 - f)) * 2.0, (x1 - x0) / links)
        L = math.hypot(x1 - x0, y1 - y0) / links * 0.72
        if k % 2 == 0:
            q.line([(x + math.cos(t) * L * math.cos(a) - math.sin(t) * big * math.sin(a), y + math.cos(t) * L * math.sin(a) + math.sin(t) * big * math.cos(a)) for t in [i * math.tau / 8 for i in range(9)]], w, (1, 1, 1), shake=0.15, blob=0.0)
        else:
            q.line([(x - math.cos(a) * L * 0.8, y - math.sin(a) * L * 0.8), (x + math.cos(a) * L * 0.8, y + math.sin(a) * L * 0.8)], w * 1.5, (1, 1, 1), shake=0.1, blob=0.0)


def cave(q):
    r = q.r
    rock = [(-1.22, 0.06), (-1.10, -0.46), (-0.86, -0.70), (-0.74, -1.16), (-0.36, -1.44), (0.02, -1.62), (0.30, -1.46), (0.66, -1.34), (0.80, -0.92), (1.10, -0.66), (1.24, 0.05)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in rock])
    q.line(rock[:6], 0.042, (0.5, 1.0, 1.0), shake=0.9)
    q.line(rock[5:], 0.060, (1.0, 1.15, 0.6), shake=0.9)
    mouth = [(-0.50, 0.04), (-0.54, -0.38), (-0.36, -0.76), (-0.04, -0.94), (0.28, -0.80), (0.47, -0.42), (0.46, 0.04)]
    q.line(mouth, 0.056, (1.0, 1.1, 1.0), shake=0.8)
    inner = [(x * 0.93, y * 0.95) for x, y in mouth]
    q.black(inner, 82.0, 0.056)
    q.black(inner, 97.0, 0.050)
    for (a, b) in (((-0.60, -0.50), (-0.88, -0.56)), ((-0.46, -0.86), (-0.66, -1.06)), ((-0.12, -1.04), (-0.20, -1.32)), ((0.22, -1.0), (0.30, -1.28)), ((0.46, -0.74), (0.70, -0.92)), ((0.56, -0.40), (0.88, -0.50)), ((0.54, -0.12), (0.86, -0.12)), ((-0.62, -0.18), (-0.92, -0.16))):
        q.line([a, ((a[0] + b[0]) / 2 + r.gauss(0, 0.03), (a[1] + b[1]) / 2 + r.gauss(0, 0.03)), b], 0.034, (1.0, 0.8, 0.3), shake=0.6)
    q.hatch([(0.52, -0.80), (0.72, -1.10), (0.80, -0.92), (1.10, -0.66), (1.22, 0.0), (0.56, 0.0)], 74.0, 0.080, 0.026, short=0.3)
    q.hatch([(0.30, -1.46), (0.66, -1.34), (0.76, -1.0), (0.42, -0.90)], 64.0, 0.080, 0.025, short=0.3)
    # three chains, left white in the dark
    for y0, y1, sag in ((-0.62, -0.50), (-0.44, -0.52), (-0.20, -0.26)) and ((-0.66, -0.56, 0.10), (-0.36, -0.46, 0.09), (-0.14, -0.20, 0.07)):
        pts = [(-0.60 + 1.18 * f, y0 + (y1 - y0) * f + sag * 4 * f * (1 - f)) for f in [k / 10 for k in range(11)]]
        band = [(x + q.shift[0], y - 0.062 + q.shift[1]) for x, y in pts] + [(x + q.shift[0], y + 0.062 + q.shift[1]) for x, y in pts[::-1]]
        q.s.wipe(band)
        chain(q, -0.60, y0, 0.58, y1, sag, 11, 0.028, 0.045)
    for x, y, s in ((-0.86, 0.14, 0.16), (-0.62, 0.20, 0.10), (0.74, 0.17, 0.18), (0.98, 0.20, 0.10)):
        q.line([(x - s, y), (x - s * 0.7, y - s * 0.8), (x + s * 0.2, y - s), (x + s, y - s * 0.3), (x + s, y)], 0.034, shake=0.4)
        q.hatch([(x + s * 0.2, y - s), (x + s, y - s * 0.3), (x + s, y), (x + s * 0.3, y)], 76.0, 0.045, 0.021)
    D.ground(q, -1.3, 1.4, 0.10)


def madman(q):
    """Poles against a leaning tree, brushwood on them, and what hangs from it."""
    r = q.r
    D.bare_tree(q, 0.44, 0.0, 1.42, -0.20)
    tent = [(-0.98, 0.06), (-0.60, -0.62), (0.02, -1.02), (0.26, -0.98), (0.52, -0.50), (0.60, 0.04)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in tent])
    for a, m, b in (((-1.04, 0.08), (-0.55, -0.60), (0.20, -1.26)), ((-0.62, 0.08), (-0.20, -0.62), (0.10, -1.10)), ((0.62, 0.05), (0.46, -0.52), (0.06, -1.18)),
                    ((0.34, 0.08), (0.24, -0.50), (0.24, -1.30)), ((0.80, -0.02), (0.58, -0.62), (0.32, -1.08))):
        q.line([a, m, b], 0.050, (1.0, 0.95, 0.5), shake=1.2, flat=0.4)
    for k in range(11):                                              # brushwood laid across, every bough another way
        f = (k + 0.5) / 11.0
        x = -0.92 + 0.98 * f
        y = 0.02 - 0.96 * f ** 1.15
        q.line([(x - 0.10 * r.random(), y + r.gauss(0, 0.02)), (x + 0.22, y + 0.05 + r.gauss(0, 0.03)), (x + 0.42 + 0.14 * r.random() - 0.22 * f, y + 0.12 + r.gauss(0, 0.05))], 0.030, (0.8, 1.0, 0.3), shake=0.9)
        if k % 2 == 0:
            q.line([(x + 0.12, y - 0.05), (x + 0.24, y + 0.16)], 0.026, (0.8, 1.0, 0.3), shake=0.9)
    q.hatch([(0.24, -0.96), (0.52, -0.50), (0.60, 0.02), (0.26, 0.04), (0.16, -0.5)], -20.0, 0.060, 0.028, short=0.35, fan=24.0)
    q.black([(-0.16, 0.06), (-0.10, -0.40), (0.06, -0.60), (0.18, -0.36), (0.22, 0.06)], 86.0, 0.046)
    for x, y, L in ((0.72, -0.94, 0.22), (0.62, -0.72, 0.30), (-0.32, -1.06, 0.0)):
        if L > 0.0:                                                  # bones on strings
            q.line([(x, y), (x + 0.01, y + L)], 0.019, shake=0.3)
            q.line([(x - 0.045, y + L + 0.02), (x + 0.055, y + L + 0.05)], 0.036, shake=0.2)
            for s in (-1, 1):
                q.dot(x + 0.005 + s * 0.055, y + L + 0.035 + s * 0.012, 0.042)
    # the skull on its stake
    q.line([(-1.14, 0.08), (-1.12, -0.42)], 0.034, shake=0.4)
    q.line([(-1.20, -0.45), (-1.24, -0.56), (-1.13, -0.66), (-1.02, -0.57), (-1.06, -0.45), (-1.10, -0.41), (-1.16, -0.41), (-1.20, -0.45)], 0.032, shake=0.2)
    q.dot(-1.165, -0.54, 0.048)
    q.dot(-1.085, -0.54, 0.048)
    D.ground(q, -1.05, 0.98, 0.07)


def manor(q):
    def tower(x, w, h, cap):
        a, b = x - w / 2, x + w / 2
        q.s.wipe([(p + q.shift[0], s + q.shift[1]) for p, s in [(a, 0), (a - 0.05, -h), (x, -h - cap), (b + 0.05, -h), (b, 0)]])
        q.edges([(a, 0.02), (a, -h)], 0.036, closed=False)
        q.edges([(b, 0.02), (b, -h)], 0.050, closed=False)
        q.line([(a - 0.06, -h), (b + 0.06, -h)], 0.040, shake=0.4)
        q.line([(a - 0.06, -h), (x - 0.02, -h - cap * 0.55), (x, -h - cap)], 0.036, shake=0.4)
        q.line([(x, -h - cap), (x + 0.05, -h - cap * 0.5), (b + 0.06, -h)], 0.050, shake=0.4)
        q.hatch([(x, -h - cap), (b + 0.05, -h), (x, -h)], 68.0, 0.050, 0.024)
        q.hatch([(x + w * 0.18, -h), (b, -h), (b, 0.0), (x + w * 0.16, 0.0)], 88.0, 0.050, 0.023)
        for f in (0.80, 0.50, 0.22):
            if h * f > 0.2:
                D.window(q, x - w * 0.10, -h * f, w * 0.20, 0.14)
        q.line([(x, -h - cap), (x + 0.005, -h - cap - 0.13)], 0.024, shake=0.2)

    # the great house behind: a stepped gable and a long roof
    roof = [(-0.52, -0.92), (-0.30, -1.48), (0.72, -1.50), (0.92, -0.94)]
    q.s.wipe([(p + q.shift[0], s + q.shift[1]) for p, s in roof + [(0.92, 0.0), (-0.52, 0.0)]])
    q.edges(roof, 0.042, over=0.02)
    q.hatch(roof, 80.0, 0.085, 0.024, short=0.3, first=1.0)
    for x in (-0.12, 0.28, 0.62):
        D.chimney(q, x, -1.44, 0.12, 0.24, 0.0)
    q.edges([(0.90, 0.0), (0.90, -0.92)], 0.046, closed=False)
    for x in (-0.30, 0.0, 0.30, 0.60):
        D.window(q, x, -0.58, 0.11, 0.19, arch=True)
    for x in (-0.30, 0.60):
        D.window(q, x, -0.18, 0.10, 0.17)
    D.door(q, 0.16, 0.0, 0.30, 0.42, arch=True)
    tower(-0.78, 0.52, 1.56, 0.62)
    tower(1.06, 0.42, 1.18, 0.50)
    # the yard's wall
    q.line([(-1.42, 0.16), (-0.6, 0.22), (-0.10, 0.20)], 0.040, shake=0.7)
    q.line([(0.42, 0.20), (1.0, 0.22), (1.62, 0.13)], 0.040, shake=0.7)
    q.line([(-1.40, 0.06), (-1.05, 0.08)], 0.030, shake=0.5)
    q.line([(1.28, 0.07), (1.58, 0.04)], 0.030, shake=0.5)
    for x in [-1.36 + 0.15 * k for k in range(9)] + [0.50 + 0.15 * k for k in range(8)]:
        q.tick(x, 0.10 + 0.02 * r_pm(q, 1.0), 88.0, 0.08, 0.022)


def barracks(q):
    D.cottage(q, 0.06, 0.0, 1.95, 1.02, 1, "shingle", windows=2, wall=0.42, gable=0.26)
    q.line([(-1.12, 0.10), (-1.10, -1.34)], 0.042, shake=0.4)        # the Lord's colours
    flag = [(-1.10, -1.32), (-0.80, -1.27), (-0.52, -1.33), (-0.60, -1.18), (-0.50, -1.06), (-0.80, -1.03), (-1.10, -1.08)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in flag])
    q.line(flag, 0.034, shake=0.4)
    q.hatch([(-1.10, -1.24), (-0.55, -1.24), (-0.55, -1.13), (-1.10, -1.14)], 4.0, 0.040, 0.026)
    for k in range(4):                                               # spears against the wall
        x = 0.62 + 0.075 * k
        q.line([(x + 0.10, 0.04), (x + 0.02, -0.68)], 0.024, shake=0.3)
        q.line([(x - 0.005, -0.66), (x + 0.012, -0.78), (x + 0.045, -0.67)], 0.028, shake=0.1)
    for k in range(9):                                               # sharpened stakes
        x = -1.05 + 0.115 * k
        q.line([(x - 0.035, 0.30), (x - 0.035, 0.06), (x, -0.02), (x + 0.035, 0.06), (x + 0.035, 0.30)], 0.026, shake=0.3)
    q.line([(-1.12, 0.20), (-0.5, 0.215), (0.0, 0.20)], 0.024, shake=0.5)


def crypt(q):
    r = q.r
    D.hill(q, 0.02, 0.05, 2.0, 0.86, 0.1)
    front = [(-0.40, 0.04), (-0.40, -0.48), (0.0, -0.80), (0.40, -0.48), (0.40, 0.04)]
    q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in front])
    q.edges([front[0], front[1]], 0.038, closed=False)
    q.edges([front[3], front[4]], 0.050, closed=False)
    q.line([(-0.48, -0.46), (0.0, -0.82), ], 0.044, shake=0.4)
    q.line([(0.0, -0.82), (0.48, -0.46)], 0.050, shake=0.4)
    q.line([(-0.46, -0.45), (0.46, -0.45)], 0.034, shake=0.4)
    D.cross(q, 0.0, -0.50, 0.19, 0.030)
    D.door(q, 0.0, 0.02, 0.32, 0.38, arch=True)
    q.hatch([(0.22, -0.43), (0.40, -0.43), (0.40, 0.02), (0.22, 0.02)], 88.0, 0.045, 0.022)
    for y0, wide, w in ((0.10, 0.86, 0.034), (0.02, 0.80, 0.028)):   # brambles over the lower half: one long tangle, then its thorns
        pts = []
        x = -wide
        while x < wide:
            a = r.uniform(0.10, 0.17)
            top = y0 - r.uniform(0.12, 0.34)
            pts += [(x, y0 + r.uniform(-0.03, 0.05)), (x + a * 0.2, top), (x + a * 1.3, top + r.uniform(-0.02, 0.10)), (x + a * 1.1, y0 + r.uniform(-0.04, 0.04)), (x + a * 0.45, y0 - r.uniform(0.02, 0.12))]
            x += a
        q.line(pts, w, (1.0, 1.0, 0.4), shake=0.5)
        for p in pts[1::2]:
            q.tick(p[0], p[1], r.uniform(0.0, 360.0), 0.05, 0.024)


def waterfall(q):
    r = q.r
    left = [(-0.96, 0.10), (-0.98, -0.62), (-0.86, -1.24), (-0.60, -1.66), (-0.34, -1.72), (-0.16, -1.44), (-0.20, -0.80), (-0.26, 0.0)]
    right = [(0.24, 0.0), (0.16, -0.76), (0.12, -1.38), (0.34, -1.64), (0.70, -1.54), (0.94, -1.10), (1.02, -0.46), (1.08, 0.12)]
    for shape in (left, right):
        q.s.wipe([(a + q.shift[0], b + q.shift[1]) for a, b in quill.spline(shape, 0.06).tolist()])
    q.line(left, 0.042, (0.6, 1.05, 0.9), shake=0.9)
    q.line(right, 0.050, (0.9, 1.1, 0.6), shake=0.9)
    q.hatch([(-0.44, -1.66), (-0.18, -1.44), (-0.21, -0.80), (-0.27, 0.0), (-0.46, 0.0)], 88.0, 0.070, 0.026, short=0.25)
    q.hatch([(0.66, -1.50), (0.94, -1.10), (1.02, -0.46), (1.06, 0.05), (0.66, 0.05)], 86.0, 0.075, 0.026, short=0.25)
    for x, y, L in ((-0.80, -1.10, 0.5), (-0.70, -0.52, 0.42), (-0.60, -1.40, 0.3), (0.34, -1.30, 0.45), (0.42, -0.70, 0.5), (0.52, -0.2, 0.2)):
        q.tick(x, y, 86.0 + r_pm(q, 8.0), L, 0.028, 0.06)
    for x, y in ((-0.86, -0.70), (-0.70, -0.92), (0.36, -0.86), (0.48, -1.12)):
        q.line([(x, y), (x + 0.12, y - 0.02), (x + 0.22, y + 0.02)], 0.026, shake=0.4)
    n = 7                                                            # the water: long pulls that never lift
    for k in range(n):
        f = (k + 0.5) / n - 0.5
        q.line([(f * 0.20 - 0.02, -1.42 + abs(f) * 0.10), (f * 0.26 - 0.01, -0.9), (f * 0.36, -0.40), (f * 0.46, -0.04 + 0.03 * r.random())], 0.022 if k % 2 else 0.027, (0.6, 1.0, 0.5), shake=0.5, blob=0.0)
    for k in range(6):                                               # spray, then the pool
        a = -160.0 + 28.0 * k
        q.line([(0.16 * math.cos(math.radians(a)), 0.06 + 0.10 * math.sin(math.radians(a))), (0.26 * math.cos(math.radians(a)), 0.03 + 0.17 * math.sin(math.radians(a))), (0.33 * math.cos(math.radians(a)), 0.09 + 0.16 * math.sin(math.radians(a)))], 0.022, (0.8, 0.8, 0.3), shake=0.2)
    for y, w in ((0.12, 0.40), (0.19, 0.52), (0.26, 0.38)):
        q.line([(-w, y), (-w * 0.3, y + 0.02), (w * 0.3, y - 0.012), (w, y + 0.01)], 0.026, (0.4, 1.0, 0.4), shake=0.5)
    D.fir(q, -0.84, -1.30, 0.42, 0)
    D.fir(q, -0.60, -1.62, 0.40, 0)
    D.fir(q, 0.72, -1.50, 0.42, 0)
    D.fir(q, 0.93, -1.12, 0.38, 2)


# -- told ---------------------------------------------------------------------------------------------------------

def _hut(q, w, h, wall=0.45):
    q.line([(-w / 2, 0.0), (-w / 2, -h * wall)], 0.034)
    q.line([(w / 2, 0.0), (w / 2, -h * wall)], 0.034)
    q.line([(-w / 2 - 0.08, -h * wall + 0.04), (0.0, -h), (w / 2 + 0.08, -h * wall + 0.04)], 0.036)
    q.line([(-w / 2 - 0.10, 0.02), (w / 2 + 0.12, 0.0)], 0.030)


def told_plain(q):
    _hut(q, 0.95, 0.92)
    q.line([(-0.10, 0.0), (-0.10, -0.26), (0.10, -0.26), (0.10, 0.0)], 0.026)


def told_smith(q):
    _hut(q, 1.05, 0.95)
    q.line([(-0.26, -0.30), (0.24, -0.30), (0.06, -0.18), (0.10, -0.04), (-0.12, -0.04), (-0.08, -0.18), (-0.26, -0.30)], 0.032)      # an anvil
    q.line([(0.28, -0.72), (0.27, -1.10), (0.42, -1.10), (0.42, -0.62)], 0.030)


def told_herbalist(q):
    _hut(q, 0.9, 0.9)
    q.line([(0.62, 0.02), (0.56, -0.16), (0.66, -0.32), (0.64, -0.42), (0.84, -0.42), (0.82, -0.32), (0.92, -0.16), (0.86, 0.02), (0.62, 0.02)], 0.032)     # the jug
    q.line([(0.90, -0.18), (1.03, -0.26), (0.84, -0.36)], 0.026)


def told_hunter(q):
    for a, b in (((-0.55, 0.0), (0.06, -0.92)), ((0.55, 0.0), (-0.06, -0.92)), ((-0.60, 0.01), (0.62, 0.0))):
        q.line([a, b], 0.036)
    for s in (-1, 1):
        q.line([(s * 0.03, -0.34), (s * 0.16, -0.46), (s * 0.20, -0.62)], 0.030)
        q.line([(s * 0.13, -0.43), (s * 0.27, -0.47)], 0.026)


def told_cave(q):
    q.line([(-0.62, 0.0), (-0.66, -0.52), (-0.36, -0.98), (0.04, -1.10), (0.42, -0.94), (0.66, -0.50), (0.60, 0.0)], 0.040)
    for y in (-0.70, -0.44, -0.18):
        q.line([(-0.58, y), (0.0, y + 0.13), (0.58, y - 0.02)], 0.034)
    q.line([(-0.80, 0.03), (0.82, 0.02)], 0.030)


def told_manor(q):
    q.line([(-0.92, 0.0), (-0.92, -1.10), (-0.66, -1.56), (-0.40, -1.10), (-0.40, 0.0)], 0.036)
    q.line([(-0.40, -0.70), (0.80, -0.70), (0.80, 0.0)], 0.036)
    q.line([(-0.40, -0.72), (-0.20, -1.08), (0.62, -1.08), (0.82, -0.70)], 0.034)
    q.line([(0.10, 0.0), (0.10, -0.30), (0.22, -0.40), (0.34, -0.30), (0.34, 0.0)], 0.028)
    q.line([(-1.05, 0.02), (0.95, 0.0)], 0.030)


def told_barracks(q):
    _hut(q, 1.30, 0.80)
    q.line([(-0.92, 0.04), (-0.92, -1.10)], 0.032)
    q.line([(-0.92, -1.10), (-0.52, -1.02), (-0.92, -0.88)], 0.032)


def told_crypt(q):
    q.line([(-0.42, 0.0), (-0.30, -0.62), (-0.16, -0.76), (0.16, -0.76), (0.30, -0.62), (0.42, 0.0), (-0.42, 0.0)], 0.036)        # a coffin's lid
    q.line([(0.0, -0.60), (0.0, -0.20)], 0.030)
    q.line([(-0.13, -0.46), (0.13, -0.46)], 0.030)


SEEN = {
    "poi_arrival": arrival, "poi_crossroads": crossroads, "poi_gate": gate, "poi_inn": inn, "poi_square": square, "poi_church": church,
    "poi_rectory": rectory, "poi_priest_house": priest_house, "poi_smith": smith, "poi_baker": baker, "poi_herbalist": herbalist,
    "poi_housekeeper": housekeeper, "poi_hunter": hunter, "poi_plague_cave": cave, "poi_madman": madman, "poi_manor": manor,
    "poi_barracks": barracks, "poi_miclet_crypt": crypt, "poi_waterfall": waterfall,
}
TOLD = {"poi_smith": told_smith, "poi_herbalist": told_herbalist, "poi_hunter": told_hunter, "poi_plague_cave": told_cave, "poi_manor": told_manor,
        "poi_barracks": told_barracks, "poi_miclet_crypt": told_crypt}
STONE_CM = {"stone_zampa_da_gal": 0.86, "stone_manarot": 0.98, "stone_schena_da_mul": 0.62, "stone_calcarot": 1.02, "stone_pontirol": 0.84}


def sheet(name: str, told: bool, ppc: float, size: float = 1.0) -> quill.Sheet:
    """The drawing of `name` on a sheet of its own, `size` times as large."""
    s = quill.Sheet(SPAN[0], SPAN[1], ppc * size)
    q = quill.Quill(s, sum(ord(c) * (i + 3) for i, c in enumerate(name)) + (7000 if told else 0))
    q.shift = (SPAN[2], SPAN[3])
    q.weight = 1.36
    if told:
        q.weight, q.pale, q.dash = 1.08, 0.64, (0.105, 0.060)
        q.load = 0.5
        TOLD.get(name, told_plain)(q)
    elif name in STONE_CM:
        stones.draw(q, name, 0.0, 0.0, STONE_CM[name])
    else:
        SEEN[name](q)
    return s
