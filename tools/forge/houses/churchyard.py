"""What stands in the churchyard: the fence with its open gate, the old stones, the pillar with the light of the dead, and the wooden crosses. It stands where
the kit's pieces stood (tools/world/author_village.gd, _churchyard; content_src/world/graves.json) and keeps their collision."""
import json
import os

import numpy as np

import grave_crosses
import gravestones
from grave_crosses import leaning, pole
from layout import AGE_PLAIN
from masonry import rect
from mesh import Frame, beam, noise, post, stone

GRAVES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../content_src/world/graves.json")
UP = np.array([0.0, 1.0, 0.0])
OUT = np.array([0.0, 0.0, 1.0])
PLAIN = (AGE_PLAIN, 0.0)
SIDE, FRONT, BACK = 13.325, 12.325, -10.0             # the line of the fence
GATE = 2.02                                           # half of the opening before the great doors
LEAF_OPEN = 12.0                                      # degrees past the right angle; as GATE_LEAF_TURN in author_village.gd
COLUMN_AT, COLUMN_YAW = (-7.0, 0.0, 6.0), 8.0


def placed(x, z, yaw, scale=1.0, y=0.0):
    a = np.radians(yaw)
    return Frame((x, y, z), scale * np.array([np.cos(a), 0, -np.sin(a)]), scale * np.array([np.sin(a), 0, np.cos(a)]), up=scale * UP)


def runs():
    """The lengths of the fence: its frame (u along it, n outward) and how long it is."""
    x, z = np.array([1.0, 0, 0]), np.array([0, 0, 1.0])
    return [(Frame((-SIDE, 0, BACK), z, -x), FRONT - BACK), (Frame((-SIDE, 0, FRONT), x, z), SIDE - GATE), (Frame((GATE, 0, FRONT), x, z), SIDE - GATE), (Frame((SIDE, 0, FRONT), -z, x), FRONT - BACK)]


# ---------------------------------------------------------------------------------------------------------------- a fence of split larch

def pale(f, frame, u, low, high, wide, thick, lean, n, tone, detail=1):
    """A split board with a hacked point, grey and furrowed: its front, its back and its edges."""
    rng = f.rng
    a, b = 0.5 * wide * rng.uniform(0.9, 1.1), 0.5 * wide * rng.uniform(0.82, 1.05)
    point = rng.uniform(-0.6, 0.6) * b
    fall = rng.uniform(0.6, 1.5) * wide
    mid = 0.5 * (low + high)
    ring = np.array([(-a, low), (a, low), (a + rng.normal(0, 0.005), mid), (b, high - fall * rng.uniform(0.6, 1.1)), (point, high), (-b, high - fall * rng.uniform(0.6, 1.1)), (-a + rng.normal(0, 0.005), mid)])
    warp = rng.normal(0, 0.012)
    turn = rng.normal(0, 0.10)
    at = lambda q, side: np.column_stack([u + q[:, 0] + (q[:, 1] - low) * lean, q[:, 1], n + side * 0.5 * thick + warp * ((q[:, 1] - low) / (high - low)) ** 2 + q[:, 0] * turn])
    tile, shift = 0.8, rng.uniform(0, 1, 2)
    m = len(ring)
    front, back = at(ring, 1), at(ring, -1)
    face = np.array([[0, 1, 2], [0, 2, 6], [6, 2, 3], [6, 3, 5], [5, 3, 4]])
    few = np.array([[0, 1, 3], [0, 3, 5], [5, 3, 4]])
    pts, nor, uvs, tan, fine, mids = [front, back], [np.tile(OUT, (m, 1)), np.tile(-OUT, (m, 1))], [shift + ring / tile, shift + 0.37 + ring / tile], [np.tile([1.0, 0, 0], (m, 1)), np.tile([-1.0, 0, 0], (m, 1))], [face, face + m], [few, few + m]
    count = 2 * m
    for i in range(1, m):
        j = (i + 1) % m
        d = ring[j] - ring[i]
        out = np.array([d[1], -d[0], 0]) / np.linalg.norm(d)
        pts.append(np.stack([front[i], front[j], back[j], back[i]]))
        nor.append(np.tile(out, (4, 1)))
        long = ring[[i, j, j, i], 1] / tile
        uvs.append(np.column_stack([shift[0] + np.array([0, 0, thick, thick]) / tile, shift[1] + long]))
        tan.append(np.tile([0, 0, 1.0], (4, 1)))
        fine.append(np.array([[0, 1, 2], [0, 2, 3]]) + count)
        count += 4
    f.wood.add(frame, np.concatenate(pts), np.concatenate(nor), tone * np.concatenate([np.ones(2 * m), np.full(count - 2 * m, 0.8)]), PLAIN,
               [np.concatenate(fine), np.concatenate(mids), few], np.concatenate(uvs), np.concatenate(tan))


def wooden_run(f, frame, length):
    rng = f.rng
    count = max(2, int(round(length / 2.05)))
    at = np.linspace(0.0, length, count + 1)
    at[1:-1] += rng.uniform(-0.14, 0.14, count - 1)
    heads = []
    for u in at:
        lean = rng.normal(0, 0.035, 2)
        high = rng.uniform(1.12, 1.30)
        post_tone = float(rng.uniform(0.62, 0.9))
        beam(f.wood, frame, (u - 0.3 * lean[0], -0.35, -0.02 - 0.3 * lean[1]), (u + high * lean[0], high, -0.02 + high * lean[1]), rng.uniform(0.11, 0.14), rng.uniform(0.10, 0.13), OUT, rng, PLAIN, chamfer=0.022,
             seg=0.35, rough=0.006, bow=0.012, tone=post_tone, caps=True, whole=True, tip=rng.uniform(-0.6, 0.6))
        heads.append((u, lean))
    fallen = int(rng.integers(0, count))
    for i in range(count):
        (u0, l0), (u1, l1) = heads[i], heads[i + 1]
        for v in (0.30, 0.86):
            drop = rng.normal(0, 0.025, 2)
            slack = -0.42 if i == fallen and v > 0.5 else 0.0                    # one rail has come off its post
            beam(f.wood, frame, (u0 - 0.09 + v * l0[0], v + drop[0], 0.055 + v * l0[1]), (u1 + 0.09 + v * l1[0], v + drop[1] + slack, 0.055 + v * l1[1] + (0.05 if slack else 0.0)), rng.uniform(0.075, 0.095), 0.045, OUT,
                 rng, PLAIN, chamfer=0.012, seg=0.5, rough=0.004, bow=0.02, tone=float(rng.uniform(0.68, 0.95)), caps=True, whole=True)
    u, seed = 0.09, int(rng.integers(1 << 28))
    while u < length - 0.05:
        wide = rng.uniform(0.068, 0.118)
        bay = int(np.clip(np.searchsorted(at, u) - 1, 0, count - 1))
        s = (u - at[bay]) / (at[bay + 1] - at[bay])
        out = 0.055 + 0.6 * ((1 - s) * heads[bay][1][1] + s * heads[bay + 1][1][1])
        lost = rng.random() < 0.075 or (bay == fallen and 0.55 < s < 0.9 and rng.random() < 0.6)
        if not lost:
            high = 1.10 + 0.10 * noise(np.array(u * 0.6), np.array(0.5), seed) + rng.normal(0, 0.035)
            low = rng.uniform(0.0, 0.07)
            lean = rng.normal(0, 0.022)
            if rng.random() < 0.05:
                lean += rng.choice([-1, 1]) * rng.uniform(0.10, 0.22)
            if rng.random() < 0.06:
                high -= rng.uniform(0.18, 0.5)                                    # rotted off
            tone = float(np.exp(rng.normal(-0.22, 0.17)))
            pale(f, frame, u + 0.5 * wide, low, high, wide, rng.uniform(0.018, 0.028), lean, out + 0.036, tone * (1.35 if rng.random() < 0.05 else 1.0))
        u += wide + rng.uniform(0.032, 0.072)


def wooden_gate(f):
    """Two stout posts and the leaves that stand open into the yard, one of them off its upper hinge."""
    rng = f.rng
    for way in (-1, 1):
        base = Frame((way * GATE, 0, FRONT), (1, 0, 0), (0, 0, 1))
        lean = rng.normal(0, 0.015)
        beam(f.wood, base, (0, -0.4, 0), (lean, 1.86, 0), 0.20, 0.19, OUT, rng, PLAIN, chamfer=0.028, seg=0.3, rough=0.007, bow=0.014, tone=0.8, caps=True, whole=True, tip=0.0)
        beam(f.wood, base, (lean - 0.17, 1.88, 0), (lean + 0.17, 1.89, 0), 0.055, 0.29, OUT, rng, PLAIN, chamfer=0.012, seg=0.3, rough=0.005, tone=0.9, caps=True, whole=True)       # a cap board
        a = np.radians(way * LEAF_OPEN)
        along = np.array([np.sin(a), 0, -np.cos(a)])
        sag = 0.030 if way > 0 else 0.075
        leaf = Frame((way * (GATE + 0.03), 0, FRONT - 0.13), along - UP * sag, np.cross(along, UP), up=UP + along * sag)
        for v in (0.26, 0.92):
            beam(f.wood, leaf, (0.0, v, 0), (1.62, v, 0), 0.095, 0.04, OUT, rng, PLAIN, chamfer=0.008, tone=0.85, caps=True, whole=True)
        beam(f.wood, leaf, (0.10, 0.30, 0.002), (1.52, 0.88, 0.002), 0.085, 0.034, OUT, rng, PLAIN, chamfer=0.007, tone=0.8, caps=True, whole=True)
        for v in (0.26, 0.92):
            beam(f.iron, leaf, (-0.12, v, 0.026), (0.46, v, 0.026), 0.04, 0.007, OUT, rng, PLAIN, chamfer=0.002, seg=0.3, rough=0.0008, bow=0.002, caps=True)
        u = 0.02
        while u < 1.55:
            wide = rng.uniform(0.075, 0.11)
            if not (way > 0 and 0.62 < u < 0.74):
                pale(f, leaf, u + 0.5 * wide, 0.12, 1.10 + 0.10 * np.sin(np.pi * u / 1.6) + rng.normal(0, 0.02), wide, 0.022, rng.normal(0, 0.006), -0.033, float(np.exp(rng.normal(-0.15, 0.14))))
            u += wide + rng.uniform(0.03, 0.05)


# ---------------------------------------------------------------------------------------------------------------- a fence of forged bars

def spear(f, frame, foot, head, half, rng, leaf=True):
    """A square bar drawn out to a flat leaf and a point by the smith."""
    foot, head = np.asarray(foot, float), np.asarray(head, float)
    d = (head - foot) / np.linalg.norm(head - foot)
    side = np.cross(d, OUT)
    side /= np.linalg.norm(side)
    front = np.cross(side, d)
    long = np.linalg.norm(head - foot)
    bend = rng.normal(0, 0.006)
    rings = [(0.0, half, half), (0.5 * long, half * 1.02, half), (long - 0.135, half * 0.95, half * 0.95), (long - 0.118, half * 0.62, half * 0.62), (long - 0.075, half * 2.35, half * 0.52), (long, 0.0012, 0.0012)]
    if not leaf:
        rings = [rings[0], rings[1], (long - 0.03, half, half), (long, half * 0.35, half * 0.3)]
    pts, nor, levels = [], [], [[], [], []]
    w = [np.array([(-1, 1), (1, 1)]), np.array([(1, 1), (1, -1)]), np.array([(1, -1), (-1, -1)]), np.array([(-1, -1), (-1, 1)])]
    k = 0
    for q, way in zip(w, (front, side, -front, -side)):
        ends = {0: list(range(len(rings))), 1: [0, len(rings) - 2, len(rings) - 1], 2: [0, len(rings) - 1] if way is not side else []}
        for y, a, b in rings:
            s = y / long
            c = foot + d * y + side * bend * np.sin(np.pi * s)
            pts.append(c + side * (q[:, 0] * a)[:, None] + front * (q[:, 1] * b)[:, None])
            nor.append(np.tile(way, (2, 1)))
        for level in range(3):
            for i, j in zip(ends[level][:-1], ends[level][1:]):
                levels[level].append(np.array([[2 * i, 2 * i + 1, 2 * j + 1], [2 * i, 2 * j + 1, 2 * j]]) + k)
        k += 2 * len(rings)
    f.iron.add(frame, np.concatenate(pts), np.concatenate(nor), 1.0, PLAIN, [np.concatenate(t) for t in levels])


def kerb(f, frame, length):
    """Rough stones in a row, half sunk, on which the bars stand."""
    rng = f.rng
    flat = Frame(frame.o, frame.m[0], frame.m[1], up=-frame.m[2])
    u = 0.0
    tops = []
    while u < length - 0.02:
        run = min(rng.uniform(0.42, 0.95), length - u)
        if length - u - run < 0.25:
            run = length - u
        top = 0.125 + rng.normal(0, 0.014)
        half = 0.125 + rng.uniform(-0.012, 0.02)
        piece = rect(u + 0.005, -half, u + run - 0.005, half)
        stone(f.stone, flat, piece, top + 0.25, rng, PLAIN, base=-0.25, tone=float(np.exp(rng.uniform(-0.35, 0.05))), edge=0.026, step=0.16, tilt=0.025, lift=-0.25, rough=0.009)
        tops.append((u, u + run, top))
        u += run
    return tops


def iron_run(f, frame, length):
    rng = f.rng
    kerb(f, frame, length)
    count = max(2, int(round(length / 2.2)))
    at = np.linspace(0.0, length, count + 1)
    slack = rng.normal(0, 0.012, count + 1)
    over = rng.normal(0, 0.020, count + 1)
    for u, o in zip(at, over):
        spear(f, frame, (u, 0.02, 0), (u, 1.33, o * 1.3), 0.0155, rng)
        beam(f.iron, frame, (u, 0.05, -0.02), (u, 0.72, -0.30 + 0.27), 0.024, 0.012, -OUT, rng, PLAIN, chamfer=0.003, seg=0.4, rough=0.001, bow=0.004, caps=True, whole=True)
    for i in range(count):
        for v in (0.27, 0.99):
            beam(f.iron, frame, (at[i], v + slack[i], over[i] * v), (at[i + 1], v + slack[i + 1], over[i + 1] * v), 0.034, 0.011, OUT, rng, PLAIN, chamfer=0.002, seg=0.5, rough=0.0012, bow=0.006, caps=False, whole=True)
    u = 0.135
    while u < length - 0.05:
        i = int(np.clip(np.searchsorted(at, u) - 1, 0, count - 1))
        s = (u - at[i]) / (at[i + 1] - at[i])
        near = min(abs(u - at[i]), abs(u - at[i + 1]))
        r = rng.random()
        if near > 0.05 and r > 0.045:
            o = (1 - s) * over[i] + s * over[i + 1]
            high = 1.19 + rng.normal(0, 0.012)
            lean = rng.normal(0, 0.006)
            if r < 0.095:                                                       # bent by a cart, or by hands
                lean += rng.choice([-1, 1]) * rng.uniform(0.05, 0.13)
                o += rng.uniform(-0.09, 0.09)
            elif r < 0.115:
                high = rng.uniform(1.02, 1.05)
            spear(f, frame, (u, 0.06, 0), (u + lean, high, o * 1.2), 0.0082, rng, leaf=high > 1.1)
        u += rng.uniform(0.128, 0.142)


def iron_gate(f):
    """Two pillars of dressed stone with worn caps, and the leaves standing open into the yard."""
    rng = f.rng
    for way in (-1, 1):
        base = Frame((way * (GATE + 0.10), 0, FRONT), (1, 0, 0), (0, 1, 0), up=(0, 0, -1))
        y = -0.3
        for k, high in enumerate((0.62, 0.40, 0.44, 0.38)):
            half = 0.215 if k else 0.235
            c, s = np.cos(rng.normal(0, 0.02)), np.sin(rng.normal(0, 0.02))
            turned = Frame(base.o + UP * y, (c, 0, s), (0, 1, 0), up=(s, 0, -c))
            stone(f.stone, turned, rect(-half, -half, half, half), high - 0.006, rng, PLAIN, base=0.0, tone=float(np.exp(rng.uniform(-0.3, 0.05))), edge=0.022, step=0.10, tilt=0.008, rough=0.008)
            y += high
        level = Frame(np.array([way * (GATE + 0.10), 0.0, FRONT]), (1, 0, 0), (0, 0, 1))
        post(f.stone, level, [(y - 0.01, 0.245), (y + 0.075, 0.270), (y + 0.13, 0.262), (y + 0.33, 0.035)], 4, rng, PLAIN, tone=0.9, soft=0.07, rough=0.009, chips=0.07, step=0.04)
        a = np.radians(way * LEAF_OPEN)
        along = np.array([np.sin(a), 0, -np.cos(a)])
        sag = 0.012 if way > 0 else 0.040
        leaf = Frame((way * (GATE + 0.05), 0, FRONT - 0.25), along - UP * sag, np.cross(along, UP), up=UP + along * sag)
        for v in (0.17, 0.62, 1.10):
            beam(f.iron, leaf, (-0.06, v, 0), (1.58, v, 0), 0.036, 0.013, OUT, rng, PLAIN, chamfer=0.002, seg=0.5, rough=0.001, bow=0.004, caps=True, whole=True)
        for u in (0.0, 1.56):
            beam(f.iron, leaf, (u, 0.08, 0), (u, 1.32, 0), 0.032, 0.026, OUT, rng, PLAIN, chamfer=0.004, seg=0.5, rough=0.001, bow=0.002, caps=True, whole=True)
        for k in range(1, 12):
            u = 1.56 * k / 12
            spear(f, leaf, (u, 0.10, 0), (u + rng.normal(0, 0.006), 1.24 + 0.16 * np.sin(np.pi * u / 1.56), 0), 0.0082, rng)


# ---------------------------------------------------------------------------------------------------------------- graves

def graves(f):
    with open(GRAVES) as file:
        yard = json.load(file)["graves"]
    for i, g in enumerate(yard):
        rng = np.random.default_rng(5200 + i)
        scale = g.get("scale", 1.0)
        frame = placed(g["x"], g["z"], g["yaw"], scale)
        piece = g["piece"]
        if piece.startswith("grave_cross_"):
            h, kind = grave_crosses.KINDS[piece[-1]]
            grave_crosses.cross(f.wood, f.iron, frame, kind, h, rng, PLAIN)
            continue
        sunk = leaning(placed(g["x"], g["z"], g["yaw"], scale, -0.03), rng, (0.10, 0.09))
        gravestones.lay(f.stone, sunk, piece, PLAIN, float(rng.uniform(0.82, 1.0)))
        if piece == "gravestone-broken":                                        # what came down lies beside it, half sunk
            x, z = frame.m[0], frame.m[2]
            a = np.radians(38.0)
            along, up = np.cos(a) * x + np.sin(a) * z, np.sin(a) * x - np.cos(a) * z
            out = np.array([0.10, 0.98, 0.12])
            along = along - out * (along @ out) / (out @ out)
            up = np.cross(out, along)
            gravestones.lay(f.stone, Frame(frame.o + 0.72 * x + 0.30 * z - 0.72 * up + 0.03 * UP, along, out, up=up), "fallen", PLAIN, 0.8)


def build(f, fence="wood"):
    for frame, length in runs():
        (wooden_run if fence == "wood" else iron_run)(f, frame, length)
    (wooden_gate if fence == "wood" else iron_gate)(f)
    graves(f)
    column = placed(COLUMN_AT[0], COLUMN_AT[2], COLUMN_YAW)
    gravestones.lay(f.stone, column, "cross-column", PLAIN)
    gravestones.lay(f.stone, column, "stub", PLAIN, 1.7)
    return [f.stone, f.wood, f.iron]
