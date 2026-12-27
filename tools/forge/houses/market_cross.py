"""The cross in the village square: three rings of worn steps, a socket, an eight-sided shaft held by iron bands and a head with one arm broken off.
It stands where the kit's cross stood (author_village.gd, MARKET_CROSS) and keeps that one's collision (scenes/props/forged/market_cross.tscn)."""
import numpy as np
from shapely import affinity
from shapely.geometry import Polygon

from layout import AGE_PLAIN
from masonry import rect
from mesh import Frame, block, post, stone

AT, YAW, SCALE = (-5.8, 0.0, -1.4), 24.0, 0.93
UP = np.array([0.0, 1.0, 0.0])
PLAIN = (AGE_PLAIN, 0.0)
# Rings of steps, from the ground up: distance of a side from the middle, its top, corners.
STEPS = ((1.72, 0.205, 8), (1.23, 0.468, 8), (0.80, 0.715, 4))


def build(f):
    turn = np.radians(YAW)
    x, z = np.array([np.cos(turn), 0, -np.sin(turn)]), np.array([np.sin(turn), 0, np.cos(turn)])
    flat = Frame(np.array(AT), SCALE * x, SCALE * UP, up=-SCALE * z)
    low = -0.35
    for k, (r, top, sides) in enumerate(STEPS):
        post(f.stone, Frame(flat.o, flat.m[0], -flat.m[1], up=flat.m[2]), [(-0.3, r - 0.12), (top - 0.07, r - 0.12)], 16, f.rng, PLAIN, tone=0.35, step=0.3)      # no daylight through the joints
        ring(f, flat, r, 0.0 if k == len(STEPS) - 1 else STEPS[k + 1][0] - 0.12, low, top, sides, 0.2 * k)
        low = top - 0.1
    lean = np.radians(2.4)
    axis = np.cos(lean) * UP + np.sin(lean) * x
    side = np.cross(axis, z)
    shaft = Frame(np.array(AT), SCALE * side, SCALE * z, up=SCALE * axis)
    level = Frame(np.array(AT), SCALE * x, SCALE * z, up=SCALE * UP)
    post(f.stone, level, [(0.68, 0.43), (0.99, 0.41), (1.07, 0.35), (1.15, 0.31)], 4, f.rng, PLAIN, tone=0.9, turn=0.2, soft=0.08, rough=0.009, chips=0.09, step=0.035)
    top = 3.52
    post(f.stone, shaft, [(1.0, 0.27), (1.24, 0.27), (1.34, 0.232), (top, 0.178)], 8, f.rng, PLAIN, tone=1.0, turn=0.2, soft=0.06, rough=0.004, chips=0.05, step=0.035)
    for y in (1.62, 3.06):
        w = np.interp(y, [1.34, top], [0.232, 0.178]) + 0.014
        post(f.iron, shaft, [(y, w), (y + 0.052, w - 0.001)], 8, f.rng, PLAIN, tone=0.85, turn=0.2, soft=0.06, rough=0.001, chips=0.0, step=0.03, level_top=False)
    post(f.stone, shaft, [(top - 0.02, 0.19), (top + 0.05, 0.255), (top + 0.13, 0.262), (top + 0.18, 0.2)], 8, f.rng, PLAIN, tone=0.92, turn=0.2, soft=0.08, rough=0.004, chips=0.05, step=0.025)
    c, s = np.cos(0.2), np.sin(0.2)
    face = Frame(shaft.point([0, 0, 0]), c * shaft.m[0] - s * shaft.m[2], c * shaft.m[2] + s * shaft.m[0], up=shaft.m[1])
    h = top + 0.13
    # The head is one stone: its arms widen towards their ends, the right one broke off long ago.
    head = Polygon([(-0.15, h), (0.15, h), (0.115, h + 0.40), (0.24, h + 0.375), (0.285, h + 0.44), (0.262, h + 0.53), (0.30, h + 0.60), (0.22, h + 0.655), (0.115, h + 0.63), (0.15, h + 0.98), (-0.15, h + 0.98),
                    (-0.115, h + 0.63), (-0.52, h + 0.67), (-0.52, h + 0.36), (-0.115, h + 0.40)])
    block(f.stone, face, head, 0.115, f.rng, PLAIN, tone=0.95, edge=0.02, step=0.07, rough=0.007, hollow=True)
    for way in (1, -1):                                               # a smaller cross cut in relief on both faces
        look = face if way > 0 else Frame(face.o, -face.m[0], -face.m[2], up=face.m[1])
        for part in (rect(-0.028, h + 0.16, 0.028, h + 0.84), rect(-0.4, h + 0.485, 0.18, h + 0.54) if way > 0 else rect(-0.18, h + 0.485, 0.4, h + 0.54)):
            stone(f.stone, look, part, 0.135, f.rng, PLAIN, base=0.1, tone=1.0, edge=0.008, step=0.09, tilt=0.0, rough=0.003)
    # The arm that fell lies on the lowest step.
    a = 0.9
    along = np.cos(a) * x - np.sin(a) * z
    arm = Frame(np.array(AT) + SCALE * (0.62 * x + 1.33 * z + 0.29 * UP), SCALE * along, SCALE * np.cross(along, UP), up=SCALE * UP)
    block(f.stone, arm, Polygon([(-0.17, -0.09), (0.16, -0.10), (0.16, 0.08), (-0.12, 0.09), (-0.20, 0.02)]), 0.115, f.rng, PLAIN, tone=0.9, edge=0.025, rough=0.008)
    return [f.stone, f.iron]


def ring(f, flat, out, inner, low, top, sides, turn):
    """One ring of steps: long stones along every side, their ends cut to meet at the corners, trodden down unevenly."""
    rng = f.rng
    half = np.tan(np.pi / sides)
    for i in range(sides):
        a = turn + 2 * np.pi * (i + 0.5) / sides
        whole = Polygon([(-out * half, out), (-inner * half, inner), (inner * half, inner), (out * half, out)] if inner else [(-out * half, out), (0, 0), (out * half, out)])
        parts = 1 if out * half < 0.6 or rng.random() < 0.4 else 2
        cut = rng.uniform(-0.18, 0.18) * out * half
        for k in range(parts):
            strip = rect(-9 if k == 0 else cut, -9, cut if k == 0 and parts == 2 else 9, 9)
            piece = whole.intersection(strip).buffer(-0.007, join_style="mitre")
            piece = affinity.rotate(affinity.translate(piece, 0, rng.normal(0, 0.012)), np.degrees(a) + rng.normal(0, 0.3), origin=(0, 0))
            stone(f.stone, flat, piece, top - low + rng.normal(0, 0.008), rng, PLAIN, base=low, tone=float(np.exp(rng.uniform(-0.25, 0.12))), edge=0.034, step=0.12, tilt=0.02, lift=low, rough=0.009)
