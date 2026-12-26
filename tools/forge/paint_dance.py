"""The Dance of Death on the church's outside wall (game-design.md 12.4, art-direction.md 7, LORE-2).

    python tools/forge/paint_dance.py [--preview=DIR]

Draws the whole band with the brush of dance_brush.py (skia), ages it (numpy) and writes to assets/forged/textures/tex_dance/:
albedo.png, normal.png, roughness.png (4096 x 896 over 9.6 x 2.1 m), dance.json (where each figure's breast is, for the arrows),
edge.json (the broken outline of the plaster, for tools/world/author_village.gd) and report.json.
Everything is drawn from numbers in this script and its three helpers; no picture is read, copied or traced. Same input, same output.
Needs numpy, scipy, Pillow, skia-python (pip).
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dance_death as dead  # noqa: E402
import dance_people as people  # noqa: E402
from dance_brush import SOOT, Figure, Wall, curve, ellipse, turned  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "forged", "textures", "tex_dance")
WIDTH, HEIGHT = 9.6, 2.1
SIZE = (4096, 896)
OVER = 2                        # drawn this many times larger
ORIGIN = [4.07, 1.2, -1.1]      # the lower left corner as seen from the graveyard, in the frame of poi_church
SEED = 1564
GROUND = 0.405                  # the feet stand here
GROUND_EDGE = 0.50              # the ground's far edge, behind the feet
FIELD_TOP = 1.885
SCALE = 1.13                    # metres of a grown figure

# id, who, u, scale, lean, sway, offset of the partner (units)
ROW = [
    ("npc_inquisitor", people.inquisitor, 1.45, 1.09, 1.0, 0.0, -25.5),
    ("npc_miclet", people.baron, 2.05, 1.02, 0.0, 0.8, -28.0),
    ("npc_priest", people.priest, 2.57, 1.05, 1.5, -0.6, -25.0),
    ("npc_captain", people.captain, 3.18, 0.96, 3.0, 1.0, -25.5),
    ("npc_housekeeper", people.housekeeper, 3.80, 0.92, 2.0, -1.5, -26.0),
    ("npc_innkeeper", people.innkeeper, 4.33, 0.98, -1.0, 1.0, -27.0),
    ("npc_blacksmith", people.blacksmith, 4.96, 1.02, 2.5, 1.0, -28.5),
    ("npc_sacristan", people.sacristan, 5.50, 0.94, -1.5, 1.0, -24.0),
    ("npc_baker", people.baker, 6.02, 0.93, 2.0, 0.0, -26.5),
    ("npc_herbalist", people.herbalist, 6.65, 1.0, 0.0, 0.0, -26.0),
    ("npc_hunter", people.hunter, 7.19, 1.04, -1.0, 1.0, -24.5),
    ("npc_carter", people.carter, 7.75, 0.97, 2.0, 0.0, -25.0),
    ("npc_madman", people.madman, 8.36, 0.95, 0.0, 1.5, -25.5),
]
CHILD_U, CHILD_SCALE = 8.86, 0.63
DEVIL_U, DEVIL_SCALE = 9.24, 1.08


def living(v):
    """The clothes and skins of the living were painted dull: the dead alone are pale."""
    return float(np.interp(v, [0, 20, 60, 120, 200, 245], [30, 34, 58, 106, 164, 190]))


def deadly(v):
    return float(np.interp(v, [0, 44, 120, 158, 206, 232, 245], [44, 58, 112, 156, 206, 226, 234]))


# ------------------------------------------------------------------------------------------------ the partners

def _cap(f):
    """The priest's own square cap, borrowed."""
    d = lambda q: turned(q, (-2.0, 80.0), 8, 16.0, False)
    f.shape(d([(-0.44, 0.78, 1), (-0.52, 1.16, 1), (-0.02, 1.32, 1), (0.46, 1.14, 1), (0.36, 0.78, 1), (0.0, 0.74)]), 36, w=0.9, light=86, light_by=(0.9, -0.3))
    f.stroke(d([(-0.50, 1.14), (0.0, 1.06), (0.44, 1.12)]), 0.6, 110)
    f.stroke(d([(0.0, 1.06), (-0.01, 0.78)]), 0.5, 110)


def _crown(f, at, angle, mirror=False):
    d = lambda q: turned(q, at, angle, 16.0, mirror)
    f.shape(d([(-0.44, 0.76, 1), (-0.58, 1.20, 1), (-0.30, 0.98, 1), (-0.22, 1.32, 1), (0.0, 1.00, 1), (0.16, 1.32, 1), (0.24, 0.98, 1), (0.50, 1.18, 1), (0.40, 0.76, 1), (0.0, 0.72)]), 226, w=0.9, shade=168, shade_by=(1.0, 0.3))
    f.stroke(d([(-0.43, 0.86), (0.0, 0.82), (0.40, 0.86)]), 0.6)
    for x in (-0.24, 0.0, 0.22):
        p = d([(x, 0.79 + abs(x) * 0.1)])[0]
        f.dot(p[0], p[1], 0.55)


def _shroud(f, pts, folds=(), fill=218):
    f.shape(pts, fill, w=0.95, shade=162, shade_by=(1.4, 0.5))
    for l in folds:
        f.stroke(l, 0.6, taper=(0.2, 0.5))


def partner(i, f, hand):
    """The dead one who leads figure i; `hand` is the place where he takes hold, in his own units."""
    hx, hy = hand
    S = dead.skeleton
    if i == 0:      # bows to the Inquisitor, the other hand sweeps a feathered hat
        def hat(g):
            T = lambda q: turned(q, (-22.0, 47.0), -28)
            g.shape(T([(-9.5, 0), (-4, 2.6), (4, 2.6), (9.5, 0.4), (4, -1.6), (-4, -1.8)]), 176, w=0.9, shade=126, shade_by=(0, 0.8))
            g.shape(T([(-4.4, 1.6), (-3.4, 7.0), (2.6, 7.6), (4.4, 1.8)]), 176, w=0.9, shade=126, shade_by=(0.9, 0.3))
            g.limb(T([(3.6, 3.0), (8.0, 8.0), (14.5, 7.0)]), [1.0, 3.6, 0.7], 220, w=0.7)
        S(f, dict(P=(-7, 47), N=(5, 72.0), turn=0.5, tilt=-14, curve=-2.0, head=dict(at=(9.5, 74.5), angle=-24, jaw=0.15, brow=0.02), legs=[((10, 4), 1, 1, 0), ((-15, 9), 1, 1, -30)],
                  arms=[((hx, hy), "down", "hold", -40, 1), ((-20.0, 53.5), "down", "hold", 236, -1)]), last=hat)
    elif i == 1:    # crowned, struts beside the Baron, his hand held high
        S(f, dict(P=(0, 47), N=(-3.0, 76.0), turn=-0.3, tilt=4, curve=2.0, rise=(1.5, 0), head=dict(at=(-2.5, 80.5), angle=6, jaw=0.07, brow=-0.02), legs=[((-7, 8), -1, -1, 24), ((3, 4), -1, -1, 0)],
                  arms=[((hx, hy), "down", "hold", 80, -1), ((-12.5, 50.0), 1, "hold", -40, 1)]), last=lambda g: _crown(g, (-2.5, 80.5), 6))
    elif i == 2:    # in the priest's cap, preaches with a raised finger
        S(f, dict(P=(0, 50), N=(-2, 77.5), turn=-0.2, tilt=3, curve=1.0, head=dict(at=(-2.0, 80.0), angle=8, jaw=0.10, brow=0.03), legs=[((5, 4), -1, -1, 0), ((-13, 18), -1, -1, 24)],
                  arms=[((hx, hy), "down", "hold", -50, 1), ((-16.0, 88.0), "down", "point", 100, -1)]), last=_cap)
    elif i == 3:    # hauls the captain along with both hands, heels in the ground
        S(f, dict(P=(-3, 42), N=(-9, 69.0), turn=0.3, tilt=10, curve=-1.5, rise=(-1.0, 0), head=dict(at=(-10.0, 73.0), angle=14, jaw=0.2, brow=-0.05), legs=[((16, 4), 1, 1, 0), ((-10, 4), 1, 1, 0)],
                  arms=[((hx + 1.0, hy), "down", "grip", 20, 1), ((hx - 5.0, hy + 0.5), "down", "grip", 30, 1)]))
    elif i == 4:    # peers into the housekeeper's face, an arm about her waist
        S(f, dict(P=(-3, 49.5), N=(1, 77.5), turn=0.6, tilt=-5, curve=-1.5, head=dict(at=(2.5, 81.5), angle=-4, kind="prof", jaw=0.13, brow=0.03), legs=[((6, 7), 1, 1, -22), ((-7, 7), 1, 1, -22)],
                  arms=[((25.0, 57.0), "down", "open", 12, 1), ((hx - 1.0, hy), -1, "grip", 40, 1)], back=("arm1",)))
    elif i == 5:    # drinks the innkeeper's wine: it runs out through the ribs
        def cup(g):
            T = lambda q: turned(q, (-6.5, 83.0), 58)
            g.shape(T([(-3.6, 5.6, 1), (3.6, 5.6, 1), (2.6, 0.4), (0.7, -1.0), (0.7, -4.0), (2.6, -5.4, 1), (-2.6, -5.4, 1), (-0.7, -4.0), (-0.7, -1.0), (-2.6, 0.4)]), 206, w=0.9, shade=148, shade_by=(0.9, 0.3))
            for x, y in ((-1.4, 62.0), (1.2, 57.0), (-0.2, 52.0), (2.2, 48.0), (-1.6, 46.0)):
                g.shape([(x, y + 1.7), (x + 0.9, y - 0.3), (x, y - 1.2), (x - 0.9, y - 0.3)], 50, w=0.4)
        S(f, dict(P=(2, 48), N=(3.0, 75.5), turn=-0.2, tilt=-8, curve=3.0, head=dict(at=(4.0, 80.0), angle=30, kind="prof", mirror=True, jaw=0.34, brow=0.02), legs=[((13, 4), 1, 1, 0), ((-12, 4), -1, -1, 0)],
                  arms=[((hx, hy), "down", "hold", -50, 1), ((-9.5, 78.0), "down", "grip", 66, -1)]), last=cup)
    elif i == 6:    # sits into the pull, a foot against the smith's shin
        S(f, dict(P=(-2, 33), N=(-7, 60.5), turn=0.4, tilt=14, curve=-2.0, head=dict(at=(-7.0, 65.0), angle=18, jaw=0.22, brow=-0.05), legs=[((18.5, 20), 1, 1, 42), ((-12, 4), 1, -1, 0)],
                  arms=[((hx + 1.0, hy - 0.5), "down", "grip", 30, 1), ((hx - 5.0, hy - 1.0), "down", "grip", 40, 1)], legs_under=False))
    elif i == 7:    # leaps, and points the way
        S(f, dict(P=(1, 54), N=(-1.5, 81.0), turn=-0.4, tilt=6, curve=2.0, rise=(0, 2.0), head=dict(at=(-1.5, 85.5), angle=-4, kind="34", jaw=0.24, brow=0.03), legs=[((13, 20), 1, 1, -40), ((-13, 17), -1, -1, 40)],
                  arms=[((hx, hy), "down", "hold", -60, 1), ((-19.5, 66.0), "down", "point", 176, -1)]))
    elif i == 8:    # eats one of the baker's flat loaves
        def loaf(g):
            T = lambda q: turned(q, (-9.0, 80.8), 24)
            g.shape(T([(-6.0, -1.4), (0, -2.4), (5.4, -1.6), (6.6, 0.2), (3.4, 1.0), (4.2, 2.2), (0, 2.6), (-5.6, 1.8), (-6.8, 0.2)]), 120, w=0.9, light=168, light_by=(0.4, -0.7), shade=80, shade_by=(0.3, 0.7))
            for x in (-3.6, -1.0, 1.4):
                g.stroke(T([(x - 0.6, -1.4), (x + 0.6, 1.4)]), 0.5)
        S(f, dict(P=(1, 49.5), N=(-1, 77.0), turn=-0.5, tilt=5, curve=1.5, head=dict(at=(-0.5, 81.5), angle=2, kind="prof", mirror=True, jaw=0.26, brow=0.03), legs=[((-5, 7), -1, -1, 24), ((3, 4), 1, -1, 0)],
                  arms=[((hx, hy), -1, "hold", 80, -1), ((-13.0, 74.5), "down", "hold", 70, -1)]), last=loaf)
    elif i == 9:    # goes stooped as the old woman does, in a shroud for a shawl, with a stick of his own: a thigh bone
        def shawl(g):
            pass
        def before(g):
            _shroud(g, [(-19.5, 75.0), (-17.0, 82.0), (-9.5, 86.2), (-1.5, 83.0), (4.5, 74.0), (10.5, 62.0), (12.5, 48.0), (14.0, 32.0, 1), (9.6, 36.0), (6.4, 30.0, 1), (4.6, 44.0), (2.0, 58.0), (-3.0, 68.0), (-6.0, 69.0), (-4.0, 74.0), (-6.4, 81.0), (-12.0, 82.4), (-17.0, 78.0)],
                    ([(-10, 84.6), (-3.0, 79.0), (3.0, 66.0), (7.0, 50.0)], [(-2, 80.0), (4.6, 68.0), (9.6, 54.0), (11.0, 40.0)], [(3.6, 60.0), (6.6, 48.0), (7.2, 38.0)]))
        def stick(g):
            dead.long_bone(g, (-20.5, 2.0), (-19.0, 48.0), 3.6)
        S(f, dict(P=(4, 47.0), N=(-6.0, 70.0), turn=-0.6, tilt=14, curve=3.5, head=dict(at=(-10.5, 68.0), angle=8, kind="prof", mirror=True, jaw=0.12, brow=-0.03), legs=[((12, 6), -1, -1, 14), ((-6, 4), -1, -1, 0)],
                  arms=[((hx, hy), "down", "hold", -40, 1), ((-18.6, 47.0), 1, "grip", 236, -1)], back=("arm0",)), last=lambda g: (before(g), stick(g), dead.hand(g, (-17.6, 48.6), 214, "grip", -1, 1.05)))
        dead.two_bones(f, (4.0, 57.0), hand, 2.8, side=1)
        dead.hand(f, hand, -40, "hold", 1, 1.05)
    elif i == 10:   # crouches by the hunter and sets the man's own arrow to his breast
        def arrow(g):
            a, b = np.array([-7.0, 60.0]), np.array([18.0, 73.5])
            g.stroke([tuple(a), tuple(b)], 1.8, SOOT, taper=0)
            g.stroke([tuple(a), tuple(b)], 0.8, 214, taper=0)
            T = lambda q: turned(q, b, 28)
            g.shape(T([(-1.6, 1.7, 1), (4.4, 0, 1), (-1.6, -1.7, 1), (-0.4, 0, 1)]), 60, w=0.6)
            T2 = lambda q: turned(q, a, 28)
            g.shape(T2([(-1.0, 1.6, 1), (4.6, 1.8, 1), (6.0, 0, 1), (4.6, -1.8, 1), (-1.0, -1.6, 1), (0.6, 0, 1)]), 226, w=0.6)
            dead.hand(g, (-3.4, 58.0), 60, "grip", -1, 1.05)
        S(f, dict(P=(-3, 41), N=(-4.0, 69.5), turn=0.4, tilt=-6, curve=-2.0, head=dict(at=(-3.0, 74.0), angle=-10, jaw=0.06, brow=-0.05), legs=[((9, 4), 1, 1, 0), ((-13, 8), 1, 1, -30)],
                  arms=[((hx, hy), "down", "hold", -40, 1), ((-4.0, 57.4), -1, "grip", 60, -1)]), last=arrow)
    elif i == 11:   # draws the carter by his own whip, the lash over the shoulder like a carthorse's rope
        def rope(g):
            path = [(hx, hy), (hx * 0.5 + 6.0, hy + 5.0), (4.0, 78.5), (-4.0, 74.0), (-8.0, 64.0), (-9.6, 55.0), (-13.0, 42.0), (-11.0, 30.0)]
            g.stroke(path, 2.1, SOOT, taper=0)
            g.stroke(path, 1.0, 214, taper=0)
            dead.hand(g, (-6.0, 61.5), 200, "grip", -1, 1.05)
            dead.hand(g, (-7.4, 52.0), 200, "grip", 1, 1.05)
        S(f, dict(P=(3, 46), N=(-7.0, 72.0), turn=-0.6, tilt=12, curve=2.0, head=dict(at=(-10.5, 75.5), angle=12, kind="prof", mirror=True, jaw=0.15, brow=-0.04), legs=[((18, 9), -1, -1, 34), ((-12, 4), -1, -1, 0)],
                  arms=[((-7.4, 52.0), "down", "grip", 200, 1), ((-6.0, 61.5), "down", "grip", 200, -1)]), last=rope)
    else:           # dances with the madman, hand in hand, leg thrown up
        S(f, dict(P=(1, 48.5), N=(-2.0, 76.5), turn=0.2, tilt=8, curve=2.5, rise=(0, 1.5), head=dict(at=(-1.5, 81.0), angle=12, jaw=0.26, brow=0.04), legs=[((2, 4), 1, 1, 0), ((-20, 24), -1, -1, 6)],
                  arms=[((hx, hy), -1, "hold", 80, -1), ((-13.5, 53.0), 1, "hold", -30, 1)]))


def musicians(wall):
    # the trumpeter's body stands at the left edge, half behind the piper
    f = Figure(wall, 0.72, GROUND + 0.02, 1.08, seed=702, slack=0.8, tone=deadly)

    def horn(g):
        a, b = np.array([4.6, 88.4]), np.array([38.0, 113.5])
        g.limb([tuple(a), tuple((a + b) / 2), tuple(b)], [1.6, 2.0, 2.4], 206, w=0.9, shade=150, shade_by=(0.2, 0.7))
        T = lambda q: turned(q, b, 37)
        g.shape(T([(-2.0, 1.3), (4, 1.9), (9, 4.0), (12.4, 7.4, 1), (13.4, 0), (12.4, -7.4, 1), (9, -4.0), (4, -1.9), (-2.0, -1.3)]), 206, w=0.95, shade=150, shade_by=(0.4, 1.2))
        g.shape([ellipse(*T([(12.6, 0)])[0][:2], 2.0, 7.4, 37)], 40, w=0.8, smooth=False)
        for t in (0.3, 0.62):
            p = a + (b - a) * t
            g.shape([ellipse(p[0], p[1], 1.6, 2.0, 37)], 206, w=0.7, smooth=False)
        # a black banner hangs from it
        p, q = a + (b - a) * 0.52, a + (b - a) * 0.95
        flag = [tuple(p) + (1,), tuple(q) + (1,), (q[0] + 0.6, q[1] - 11), (q[0] - 0.6, q[1] - 21.0, 1), (q[0] - 5.0, q[1] - 17.6, 1), (q[0] - 8.6, q[1] - 24.0, 1), (p[0] + 1.0, p[1] - 14.0, 1), (p[0] - 0.6, p[1] - 7)]
        g.shape(flag, 38, w=0.9, light=84, light_by=(0.8, 0))
        dead.skull(g, ((p[0] + q[0]) / 2 - 0.4, (p[1] + q[1]) / 2 - 15.4), 6, 8.6, jaw=0.05, teeth=False, line=0.5)
        dead.hand(g, tuple(a + (b - a) * 0.16 + (0.6, -1.6)), 44, "grip", -1, 1.0)
        dead.hand(g, tuple(a + (b - a) * 0.40 + (0.6, -1.6)), 44, "grip", -1, 1.0)
    dead.skeleton(f, dict(P=(-3, 50), N=(-4, 77.5), turn=0.4, tilt=-3, curve=-2.0, rise=(1, 0), head=dict(at=(-3.4, 82.0), angle=20, kind="prof", jaw=0.05, brow=0.02), legs=[((9, 4), 1, 1, 0), ((-7, 4), 1, 1, 0)],
                          arms=[((18.0, 96.6), "down", "grip", 44, -1), ((10.0, 90.6), "down", "grip", 44, -1)], back=("arm1",)), last=horn)
    # the piper, seated
    f = Figure(wall, 0.36, GROUND - 0.01, 1.08, seed=701, slack=0.8, tone=deadly)
    f.shape([(-16, 0, 1), (13, 0, 1), (13, 25, 1), (-16, 25, 1)], 120, w=1.1, shade=80, shade_by=(2.4, 0.6))
    f.shape([(-18, 25, 1), (15, 25, 1), (15, 29, 1), (-18, 29, 1)], 150, w=1.1, shade=100, shade_by=(1.2, 0.8))
    f.shape([(-4.0, 20.5, 1), (0.8, 20.5, 1), (0.8, 4.5, 1), (-4.0, 4.5, 1)], 84, w=0.8)
    f.stroke([(-1.6, 18.5), (-1.6, 7.0)], 1.3, 214, taper=0)
    f.stroke([(-3.5, 14.8), (0.3, 14.8)], 1.3, 214, taper=0)

    def pipes(g):
        for a, b, w in (((-9, 70), (-24.0, 99.0), 2.6), ((-7, 72), (-15.0, 106.0), 2.6), ((-4, 73), (-5.0, 104.0), 2.3)):
            a, b = np.array(a, float), np.array(b, float)
            g.limb([tuple(a), tuple(b)], [w * 0.8, w], 198, w=0.85, shade=142, shade_by=(0.7, 0.2))
            for t in (0.42, 0.7, 0.97):
                p = a + (b - a) * t
                d = (b - a) / np.linalg.norm(b - a)
                g.limb([tuple(p - d * 1.0), tuple(p + d * 1.0)], [w * 1.7, w * 1.7], 60, w=0.6)
        g.shape([(-13.6, 71), (-6, 73.4), (3, 69.5), (10.4, 62.0), (11.2, 53.0), (4.4, 47.0), (-5.0, 47.6), (-12.6, 54.0), (-15.6, 63)], 92, w=1.15, shade=58, shade_by=(2.4, 0.8), light=140, light_by=(1.2, -0.6))
        g.stroke([(-9, 68), (-2, 65), (5, 58)], 0.7)
        g.stroke([(-12, 62), (-5, 60), (1, 54)], 0.7)
        g.limb([(3.0, 69.0), (5.4, 76.0), (6.6, 80.4)], [2.2, 1.8, 1.3], 214, w=0.8)
        g.limb([(9.4, 58.5), (15.0, 48.0), (19.0, 38.5)], [2.0, 2.2, 3.6], 214, w=0.85)
        for t in (0.35, 0.5, 0.65):
            g.dot(9.4 + 9.6 * t, 58.5 - 20.0 * t, 0.5)
        dead.hand(g, (9.0, 53.6), -28, "hold", 1, 1.0)
        dead.hand(g, (12.6, 46.0), -20, "hold", 1, 1.0)
    dead.skeleton(f, dict(P=(-3, 37), N=(-3, 65), turn=0.3, tilt=0, curve=-2.0, head=dict(at=(-0.6, 74.5), angle=-10, kind="34", jaw=0.1, brow=0.04), legs=[((18, 4), 1, 1, 0), ((6, 4), 1, 1, 0)],
                          arms=[((11.4, 47.0), "down", "hold", -20, 1), ((8.0, 54.6), "down", "hold", -28, 1)], legs_under=False), before_arms=None, last=pipes)


def child_partner(f, hand):
    hx, hy = hand

    def pin(g):
        g.stroke([(-15.0, 60), (-19.0, 98)], 2.0, SOOT, taper=0)
        g.stroke([(-15.0, 60), (-19.0, 98)], 0.9, 214, taper=0)
        c = (-19.4, 100.0)
        for k in range(4):
            T = lambda q: turned(q, c, k * 90 + 20)
            g.shape(T([(0, 0, 1), (10.5, 0.0, 1), (8.0, 7.0, 1)]), 224 if k % 2 else 60, w=0.9)
        g.dot(*c, 1.1)
        dead.hand(g, (-15.6, 64.0), 96, "grip", -1, 1.2)
    dead.skeleton(f, dict(P=(-1, 47), N=(2.0, 73.5), turn=0.5, tilt=-8, curve=-2.5, hand_size=1.2, head=dict(at=(5.0, 76.5), angle=-20, size=20.0, jaw=0.07, brow=0.05), legs=[((8, 4), 1, 1, 0), ((-10, 10), 1, 1, -30)],
                          arms=[((hx, hy), "down", "hold", 10, 1), ((-15.6, 64.0), 1, "grip", 96, -1)]), last=pin)


# ------------------------------------------------------------------------------------------------ the picture

def to_units(f, mx, my):
    """The place in a figure's own units that comes to lie at mx, my: the hand strays, so it is found by going back and forth."""
    q = np.array([(mx - f.x) * f.wall.px / f.k, (my - f.ground) * f.wall.px / f.k])
    want = q.copy()
    for _ in range(12):
        x, y = f.metres(q)
        q = q + want - ((x - f.x) * f.wall.px / f.k, (y - f.ground) * f.wall.px / f.k)
    return float(q[0]), float(q[1])


def paint_figures():
    """The living on one sheet, the dead who stand before them on another; the places of the breasts, and what else the weather must know."""
    folk, dead_ = (Wall(WIDTH, HEIGHT, SIZE[0] * OVER / WIDTH) for _ in range(2))
    marks, partners, figs = [], [], []
    for i, (name, who, u, tall, lean, sway, off) in enumerate(ROW):
        f = Figure(folk, u, GROUND + 0.016 * ((i * 7) % 5 - 2) / 2, SCALE * tall, seed=100 + i, lean=lean, sway=sway, tone=living)
        figs.append((f, who, name, off))
    dev = Figure(folk, DEVIL_U, GROUND + 0.005, SCALE * DEVIL_SCALE, seed=300, tone=living)
    dm = people.devil(dev)
    book = (-1.0, 25.0)
    # from the tail to the head, so that whoever goes before stands in front
    for i in range(len(figs) - 1, -1, -1):
        f, who, name, off = figs[i]
        m = who(f)
        bx, by = f.metres(m["breast"])
        marks.insert(0, {"id": name, "u_m": round(bx, 3), "v_m": round(by, 3), "height_m": round(m["top"] / 100.0 * SCALE * ROW[i][3], 3)})
        partners.append((i, f, m, off))
    r = np.random.default_rng(SEED + 1)
    for i, f, m, off in partners:
        g = Figure(dead_, f.x + off / 100.0 * SCALE, GROUND + 0.012 * ((i * 5) % 3 - 1), SCALE * 0.93 * r.uniform(0.95, 1.05), seed=200 + i, slack=0.8, tone=deadly)
        partner(i, g, to_units(g, *f.metres(m["hand"])))
    c = Figure(folk, CHILD_U, GROUND - 0.015, CHILD_SCALE, seed=301, tone=living)
    cm = people.child(c)
    s = Figure(dead_, CHILD_U - 0.245, GROUND - 0.01, CHILD_SCALE * 0.98, seed=302, tone=deadly)
    child_partner(s, to_units(s, *c.metres(cm["hand"])))
    bx, by = c.metres(cm["breast"])
    marks.append({"id": "child", "u_m": round(bx, 3), "v_m": round(by, 3), "height_m": round(CHILD_SCALE, 3)})
    people.devils_book(dev, book)
    people.devils_arms(dev, book)
    bx, by = dev.metres(dm["breast"])
    marks.append({"id": "devil", "u_m": round(bx, 3), "v_m": round(by, 3), "height_m": round(dm["top"] / 100.0 * SCALE * DEVIL_SCALE, 3)})
    musicians(dead_)
    return [folk, dead_], marks, {"devil": dm["face"]}


def letter(f, r, x, row, h, value, w):
    """One letter of a practised but hasty black hand: a few upright strokes with their feet. No letter is meant. Returns its width."""
    kind, legs_ = int(r.integers(0, 8)), int(r.choice([1, 1, 2, 2, 3]))
    gap, lean = h * r.uniform(0.27, 0.38), h * r.uniform(0.0, 0.14)
    for k in range(legs_):
        top = h * r.uniform(0.92, 1.08) + (h * r.uniform(0.4, 0.7) if kind == 0 and k == 0 else 0.0)
        low = -h * r.uniform(0.3, 0.55) if kind == 1 and k == legs_ - 1 else h * r.uniform(-0.05, 0.05)
        x0 = x + k * gap
        f.stroke([(x0 - h * 0.09, row + top * 0.93), (x0 + lean * 0.8, row + top), (x0 + lean * 0.5, row + (top + low) / 2), (x0 + r.uniform(-0.1, 0.1), row + low), (x0 + h * 0.16, row + low + h * 0.10)],
                 w * r.uniform(0.75, 1.2), value, taper=(0.1, 0.15))
    if kind in (2, 3, 4):
        y = row + h * r.uniform(0.45, 0.95)
        f.stroke([(x, y), (x + max(gap * (legs_ - 1), h * 0.25), y + h * 0.10)], w * 0.55, value, taper=0.1)
    return gap * (legs_ - 1) + h * r.uniform(0.32, 0.46)


def verses(f, r, x0, x1):
    """Two or three crowded lines under one pair of dancers, begun with a large letter; the last one runs out."""
    h = r.uniform(3.0, 3.7)
    lines = 3 if r.random() < 0.3 else 2
    h = h * (0.78 if lines == 3 else 1.0)
    top = r.uniform(26.2, 27.4) if lines == 2 else 27.8
    slope = r.uniform(-0.012, 0.012)
    for i in range(lines):
        x, row = x0 + r.uniform(0.8, 2.4), top - i * h * r.uniform(1.75, 1.95)
        end = x1 - r.uniform(0.5, 4.0) - (r.uniform(4, 18) if i == lines - 1 else 0)
        if i == 0:
            f.stroke([(x + 2.6, row + 3.6), (x + 0.6, row + 3.4), (x + 0.2, row + 0.8), (x + 1.5, row - 1.2), (x + 3.0, row - 0.4)], 1.4, 34, taper=(0.1, 0.4))
            f.stroke([(x + 1.6, row + 4.2), (x + 1.7, row - 0.8)], 0.9, 34, taper=0.1)
            x += 4.4
        while x < end:
            for _ in range(int(r.integers(2, 9))):
                if x > end:
                    break
                x += letter(f, r, x, row + (x - x0) * slope + r.normal(0, 0.09), h, int(r.uniform(18, 58)), 0.62)
            x += r.uniform(0.9, 2.2)


def paint_ground():
    """What lies behind the figures: the dark field, the ground they walk on, the verses, the borders, all by a free hand."""
    wall = Wall(WIDTH, HEIGHT, SIZE[0] * OVER / WIDTH)
    f = Figure(wall, 0.0, 0.0, 1.0, seed=77, slack=0.5)      # units: centimetres
    r = np.random.default_rng(SEED)
    W, box = WIDTH * 100, lambda a, b, y0, y1: [(a, y0, 1), (b, y0, 1), (b, y1, 1), (a, y1, 1)]

    def band(y0, y1, value, wave=0.5):
        x = np.arange(-6.0, W + 7, 22.0)
        up, low = [(q, y1 + r.normal(0, wave)) for q in x], [(q, y0 + r.normal(0, wave)) for q in x[::-1]]
        f.shape([up[0] + (1,)] + up[1:-1] + [up[-1] + (1,), low[0] + (1,)] + low[1:-1] + [low[-1] + (1,)], value, w=0, flat=True)

    def rule(y, w, value, wave=0.25):
        f.stroke([(q, y + r.normal(0, wave)) for q in np.arange(-6.0, W + 7, 31.0)], w, value, taper=0)
    f.shape(box(-6, W + 6, -6, HEIGHT * 100 + 6), 178, w=0, flat=True)
    band(GROUND_EDGE * 100 - 3, FIELD_TOP * 100, 78)
    for _ in range(1100):             # the field was brushed in with a broad brush, criss-cross, in more than one go
        x, y, a, l = r.uniform(0, W), r.uniform(GROUND_EDGE * 100, FIELD_TOP * 100 - 4), r.choice([1.1, 1.9, 1.5]) + r.normal(0, 0.22), r.uniform(9, 38)
        c, s = math.cos(a) * l / 2, math.sin(a) * l / 2
        y = np.clip(y, GROUND_EDGE * 100 + abs(s) + 1, FIELD_TOP * 100 - abs(s) - 1)
        q = curve([(x - c, y - s), (x + r.normal(0, 0.6), y + r.normal(0, 0.6)), (x + c, y + s)])
        f._ribbon(wall.canvas, f.px(q), np.interp(np.linspace(0, 1, len(q)), [0, 0.15, 0.8, 1], [0.3, 1, 0.9, 0.2]) * r.uniform(0.7, 2.9) * f.k, f._paint(float(r.uniform(50, 118)), float(r.uniform(0.18, 0.50))))
    # the ground: a pale trodden strip with a wavy far edge, stones, tufts, a bone or two
    edge = [(q, GROUND_EDGE * 100 + r.uniform(-1.8, 2.2)) for q in np.arange(-6, W + 7, 19)]
    f.shape([edge[0] + (1,)] + edge[1:-1] + [edge[-1] + (1,), (W + 6, 33.0, 1), (-6, 33.0, 1)], 128, w=0.5)
    for _ in range(420):
        x, y, l = r.uniform(0, W), r.uniform(33.5, 48.5), r.uniform(5, 22)
        q = curve([(x, y), (x + l * 0.5, y + r.normal(0, 0.5)), (x + l, y + r.normal(0, 0.6))])
        f._ribbon(wall.canvas, f.px(q), np.interp(np.linspace(0, 1, len(q)), [0, 0.2, 0.8, 1], [0.1, 1, 0.8, 0.1]) * r.uniform(0.25, 0.9) * f.k, f._on(f._paint(float(r.choice([92, 108, 140, 152])), float(r.uniform(0.25, 0.6)))))
    for _ in range(46):
        x, y, k = r.uniform(8, W - 8), r.uniform(35, 46), r.uniform(0.6, 2.8)
        f.shape([(x - k, y), (x - k * 0.4, y + k * 0.7), (x + k * 0.6, y + k * 0.6), (x + k, y), (x, y - k * 0.3)], int(r.integers(98, 158)), w=0.3)
    for _ in range(34):              # weeds stand in clumps, not everywhere
        cx, cy = r.uniform(8, W - 8), r.uniform(36, 50)
        for _ in range(int(r.integers(3, 11))):
            x, a, h = cx + r.normal(0, 1.6), r.normal(0, 0.45), r.uniform(1.6, 5.6)
            f.stroke([(x, cy), (x + a * h * 0.4, cy + h * 0.6), (x + a * h, cy + h)], 0.45, int(r.choice([26, 40, 70])), taper=(0, 0.8))
    # the verses, each under its own pair, parted by a line or by nothing
    band(14.6, 32.8, 176)
    rule(33.1, 0.9, 40)
    stops = [2.0] + [u * 100 + r.uniform(-34, -22) for _, _, u, *_ in ROW] + [CHILD_U * 100 - 34, W - 3]
    for x0, x1 in zip(stops, stops[1:]):
        verses(f, r, x0 + 1.0, x1 - 1.0)
        if r.random() < 0.7:
            f.stroke([(x1, 32.4), (x1 + r.normal(0, 0.4), 24), (x1 + r.normal(0, 0.5), 15.4)], 0.55, 60, taper=0.05)
    rule(14.4, 0.8, 40)
    # borders: above a scroll of leaves on a dark band, below a chain of lozenges; the hand gets bored on the way
    lo, hi = FIELD_TOP * 100 + 1.2, 207.0
    band(lo, hi, 62)
    rule(lo - 0.6, 1.0, 186)
    rule(hi + 0.4, 0.9, 180)
    x, up, mid = 1.0, 1, (lo + hi) / 2
    while x < W + 4:
        step, tall = r.uniform(12.0, 20.0), r.uniform(3.4, 5.6)
        g = float(r.uniform(132, 168))
        f.stroke([(x, mid + r.normal(0, 0.3)), (x + step * 0.26, mid + up * tall), (x + step * 0.70, mid + up * tall * 0.9), (x + step, mid + r.normal(0, 0.3))], 0.9, g, taper=0.05)
        c = (x + step * r.uniform(0.46, 0.56), mid - up * r.uniform(0.2, 1.6))
        f.stroke([(x + step * 0.28, mid + up * tall * 0.9), (x + step * 0.30, mid), c], 0.7, g, taper=(0, 0.3))
        for k in range(int(r.integers(3, 6))):       # leaves: one pressed stroke each
            t = math.radians(k * 72 + r.uniform(-24, 24) + 90 * up)
            l = r.uniform(2.0, 3.8)
            f.stroke([c, (c[0] + l * 0.6 * math.cos(t), c[1] + l * 0.6 * math.sin(t)), (c[0] + l * math.cos(t + 0.3), c[1] + l * math.sin(t + 0.3))], r.uniform(1.0, 2.0), g * r.uniform(0.85, 1.08), taper=(0.3, 0.7))
        for q in (0.08, 0.86):
            p, l = (x + step * q, mid + up * tall * 0.55), r.uniform(2.4, 4.2)
            t = math.radians(r.uniform(35, 75)) * (1 if q > 0.5 else 2)
            f.stroke([p, (p[0] + l * 0.6 * math.cos(t), p[1] + up * l * 0.6 * math.sin(t)), (p[0] + l * math.cos(t * 0.7), p[1] + up * l * math.sin(t * 0.7))], r.uniform(0.9, 1.7), g * 0.92, taper=(0.2, 0.8))
        x += step
        up = -up
    band(2.6, 13.6, 58)
    x = 4.0
    while x < W + 6:
        a, h, c = r.uniform(3.6, 5.2), r.uniform(3.0, 4.2), 8.2 + r.normal(0, 0.4)
        g = float(r.uniform(118, 160))
        f.shape([(x - a, c + r.normal(0, 0.4), 1), (x + r.normal(0, 0.5), c + h, 1), (x + a, c + r.normal(0, 0.4), 1), (x + r.normal(0, 0.5), c - h, 1)], g, w=0)
        if r.random() < 0.75:
            f.shape([(x - a * 0.45, c, 1), (x, c + h * 0.45, 1), (x + a * 0.45, c, 1), (x, c - h * 0.45, 1)], 74, w=0)
        x += 2 * a + r.uniform(0.2, 2.4)
    return wall


def main():
    preview = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--preview=")), None)
    os.makedirs(OUT, exist_ok=True)
    walls, marks, faces = paint_figures()
    walls = [paint_ground()] + walls
    sheets = [(w.array(0), w.array(1)) for w in walls]
    if preview:
        os.makedirs(preview, exist_ok=True)
        clean = np.zeros(sheets[0][0].shape[:2] + (3,), np.float32)
        for pair in sheets:
            for s in pair:
                a = s[..., 3:4] / 255.0
                clean = clean * (1 - a) + s[..., :3] * a
        Image.fromarray(clean.astype(np.uint8)).resize(SIZE, Image.LANCZOS).save(os.path.join(preview, "clean.png"))
    with open(os.path.join(OUT, "dance.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"panel": {"width_m": WIDTH, "height_m": HEIGHT, "origin": ORIGIN, "right": [0, 0, -1], "normal": [1, 0, 0]}, "figures": marks}, fh, indent=1)
        fh.write("\n")
    if "--clean" in sys.argv:
        return
    import dance_age
    dance_age.finish(sheets, marks, faces, OUT, SIZE, WIDTH, HEIGHT, SEED, preview)


if __name__ == "__main__":
    main()
