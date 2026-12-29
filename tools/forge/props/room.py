"""What stands in a poor house's room, of the village things' pieces (props.py puts it together and writes it): bed, table, bench, chest,
shelf, hearth, the beams over it. tools/world/house_rooms.gd sets them and keeps the boxes that stop a walker as they were."""
import math

import numpy as np

from props import slow, stained, turn

BED = (1.05, 2.0)
TABLE = (0.72, 0.76, 1.5)
HEARTH = (1.5, 1.15, 0.7)


def tick_top(lumps):
    """The height of a sack of straw that has been slept in, over (n, 2) places in -1..1: full at the edges, hollow where he lies."""
    def top(p):
        x, z = np.abs(p[:, 0]), np.abs(p[:, 1])
        full = (1 - np.clip(x, 0, 1) ** 5) ** 0.5 * (1 - np.clip(z, 0, 1) ** 8) ** 0.5
        lie = np.exp(-(p[:, 0] / 0.45) ** 2 - ((p[:, 1] - 0.05) / 0.75) ** 4)
        return 0.335 + full * (0.165 - 0.05 * lie + 0.018 * lumps(p * 1.3))
    return top


def bed(t):
    """Posts, boards and a straw tick that has lost its shape, a blanket thrown back, a sack of chaff for the head at -Z."""
    w, l = BED
    for x in (-1, 1):
        t.bar((x * (w / 2 - 0.045), 0.34, 0), turn(0, 0, t.rng.normal(0, 0.8)), (0.036, 0.19, l - 0.12), t.tone(0.44, 0.05))
        for z, high in ((-1, 0.84), (1, 0.52)):
            t.bar((x * (w / 2 - 0.04), high / 2, z * (l / 2 - 0.045)), turn(t.rng.normal(0, 0.6), 0, t.rng.normal(0, 0.6)), (0.085, high, 0.085), t.tone(0.42, 0.05))
    t.box((0, 0.57, -l / 2 + 0.05), (w - 0.1, 0.42, 0.03), across=0.19, tone=None)
    t.box((0, 0.36, l / 2 - 0.05), (w - 0.1, 0.2, 0.03), across=0.4)
    t.box((0, 0.3, 0), (w - 0.1, 0.022, l - 0.12), across=0.24)
    top = tick_top(slow(t.rng, 9, 3.4))
    half = np.array([w / 2 - 0.075, l / 2 - 0.09])

    def tick(p):
        q = np.sign(p) * np.abs(p) ** 0.86                     # more cloth at the edges, where it turns down
        return np.stack([q[:, 0] * half[0], top(q), q[:, 1] * half[1]], 1)
    t.drape("canvas", tick, stained(t, 0.5))
    for _ in range(46):                                      # straw that has worked itself out at the seams
        side, z = t.rng.choice([-1, 1]), t.rng.uniform(-0.95, 0.95) * half[1]
        at = np.array([side * half[0] * t.rng.uniform(0.9, 1.04), 0.4 + t.rng.uniform(-0.03, 0.05), z])
        t.stalk(at, (side * t.rng.uniform(0.1, 1), t.rng.uniform(-0.5, 0.3), t.rng.normal(0, 0.8)), (0.2 * side, 1, 0), t.rng.uniform(0.07, 0.17), bend=t.rng.normal(0, 0.12))
    fold, fine, slip = slow(t.rng, 7, 2.6), slow(t.rng, 7, 7.0), t.rng.uniform(-0.05, 0.05)
    out = 1 if t.rng.random() < 0.5 else -1

    def blanket(p):
        """Hangs further down on one side; its upper end is thrown back over itself."""
        along, across = (p[:, 0] + 1) / 2, p[:, 1]
        z0, z1 = -0.26 + 0.1 * across * out + slip, l / 2 - 0.06
        back = np.clip(0.16 - along, 0, 1) / 0.16             # the part that is turned over
        z = np.where(along < 0.16, z0 + (0.16 - along) * 1.15, z0 + (along - 0.16) / 0.84 * (z1 - z0))
        reach = across * (w / 2 + 0.17) + 0.09 * out
        edge = w / 2 + 0.012
        x = np.clip(reach, -edge, edge)
        down = np.maximum(np.abs(reach) - edge, 0)
        on = np.stack([np.clip(x / half[0], -1, 1), np.clip(z / half[1], -1, 1)], 1)
        y = np.maximum(top(on), 0.405) + 0.016 + 0.02 * np.clip(back * 3, 0, 1) + 0.012 * np.abs(fine(p)) + 0.016 * np.maximum(fold(p), 0)
        y = y - down - 0.02 * (np.abs(x) > edge - 0.02)
        x = x + np.sign(reach) * np.clip(down / 0.05, 0, 1) * (0.012 + 0.014 * np.sin(z * 15 + slip * 60))
        return np.stack([x, y, z], 1)
    rough = stained(t, 0.27)
    t.drape("canvas", blanket, lambda p: np.clip(rough(p), 0.1, 0.36))
    t.put("sack_2", (0.33, 0.52, -l / 2 + 0.29), turn(0, 4, 0) @ turn(0, 0, 90), 0.47, (0.62, 1.02, 0.95))


def trestle(t, z, wide, high, tone=0.43):
    """A pair of splayed legs under a rail."""
    for x in (-1, 1):
        t.bar((x * wide * 0.4, high / 2, z), turn(0, 0, 7 * x), (0.062, high * 1.01, 0.062), t.tone(tone, 0.05))
    t.bar((0, high - 0.035, z), np.eye(3), (wide * 0.94, 0.07, 0.055), t.tone(tone, 0.05))
    t.bar((0, high * 0.3, z), np.eye(3), (wide * 0.82, 0.055, 0.03), t.tone(tone, 0.05))


def table(long):
    def make(t):
        """Three thick boards, one a little short, on two trestles with a rail between them."""
        w, h, _ = TABLE
        at = -w / 2
        for k, wide in enumerate(t.rng.permutation([0.21, 0.25, 0.26])):
            short = t.rng.uniform(0, 0.05)
            t.bar((at + wide / 2, h - 0.024 + t.rng.normal(0, 0.002), t.rng.uniform(-0.5, 0.5) * short), turn(0, t.rng.normal(0, 0.25), t.rng.normal(0, 0.4)),
                  (wide - 0.007, 0.044, long - short), t.tone(0.47, 0.05), "plank")
            at += wide
        z = long / 2 - 0.2 * long / TABLE[2]
        for s in (-1, 1):
            trestle(t, z * s, w, h - 0.05)
        t.bar((0, 0.26, 0), np.eye(3), (0.03, 0.07, 2 * z + 0.12), t.tone(0.42, 0.05))
        for x in (-0.22, 0.02, 0.25):
            for s in (-1, 1):
                t.nail((x + t.rng.normal(0, 0.01), h - 0.001, s * z), (0, 1, 0))
    return make


def bench(t):
    """A board on two boards set on edge, 1.2 m long along Z."""
    t.bar((0, 0.44, 0), turn(0, 0, t.rng.normal(0, 0.6)), (0.27, 0.042, 1.2), t.tone(0.47, 0.05), "plank")
    for s in (-1, 1):
        t.bar((0, 0.215, 0.43 * s), turn(5 * s, 0, 0), (0.24, 0.42, 0.036), t.tone(0.43, 0.05), "board")
    t.bar((0, 0.3, 0), np.eye(3), (0.03, 0.08, 0.84), t.tone(0.42, 0.05))


def chest(t):
    """A chest of boards on its corner posts, 0.94 along X, its lid a hand's breadth thick with battens; front at +Z."""
    w, h, d = 0.9, 0.46, 0.46
    for x in (-1, 1):
        for z in (-1, 1):
            t.bar((x * (w / 2 - 0.03), h / 2, z * (d / 2 - 0.03)), np.eye(3), (0.06, h, 0.06), t.tone(0.42, 0.04))
        t.box((x * (w / 2 - 0.02), h / 2 + 0.03, 0), (d - 0.1, h - 0.1, 0.022), (0, 90 * x, 0), across=0.18)
    for z in (-1, 1):
        t.box((0, h / 2 + 0.03, z * (d / 2 - 0.02)), (w - 0.08, h - 0.08, 0.024), (0, 90 - 90 * z, 0), across=0.18, nails=True)
    lid = turn(t.rng.uniform(-1.2, 0), 0, 0)
    t.box((0, h + 0.022, 0), (w + 0.05, 0.034, d + 0.05), (0, 0, 0), across=0.24)
    for x in (-0.3, 0.3):
        t.bar((x, h + 0.047, 0), lid, (0.06, 0.018, d + 0.04), t.tone(0.4, 0.04), "board")
        for z in (-0.17, 0.0, 0.17):
            t.nail((x, h + 0.056, z), (0, 1, 0))
        t.bar((x, h - 0.035, d / 2 + 0.002), np.eye(3), (0.045, 0.13, 0.01), 0.24, "board")
    t.bar((0, h - 0.02, d / 2 + 0.004), np.eye(3), (0.09, 0.11, 0.012), 0.22, "board")


def shelf(t):
    """A board on two cleats, 1.15 m along X, its back at Z 0; crocks and bowls on it, a crook of rope and a bundle of sticks from its pegs."""
    t.bar((0, 0.0, 0.13), turn(t.rng.uniform(0, 1.5), 0, t.rng.normal(0, 0.7)), (1.15, 0.034, 0.25), t.tone(0.46, 0.04), "plank")
    t.bar((0, -0.09, 0.012), np.eye(3), (1.05, 0.075, 0.024), t.tone(0.42, 0.04), "board")
    for x in (-0.4, 0.42):
        t.bar((x, -0.15, 0.025), np.eye(3), (0.045, 0.3, 0.045), t.tone(0.42, 0.04))
        t.bar((x, -0.13, 0.11), turn(38, 0, 0), (0.036, 0.29, 0.036), t.tone(0.42, 0.04))
    on = 0.018
    t.put("crock", (-0.41, on, 0.13), turn(0, t.rng.uniform(0, 360), 0), 0.46, (0.62,) * 3)
    t.put("crock", (-0.21, on, 0.12), turn(0, t.rng.uniform(0, 360), 0), 0.36, (0.45, 0.4, 0.45))
    t.put("pot", (0.06, on, 0.13), turn(0, t.rng.uniform(0, 360), 0), 0.42, (0.5,) * 3)
    for k in range(3):
        t.put("bowl", (0.33 + t.rng.normal(0, 0.006), on + 0.03 * k, 0.13), turn(0, t.rng.uniform(0, 360), t.rng.normal(0, 2)), t.tone(0.46, 0.06), (0.95 - 0.06 * k,) * 3)
    for x in (-0.18, 0.12, 0.3):
        t.bar((x, -0.095, 0.055), turn(78, 0, 0), (0.016, 0.085, 0.016), 0.45)
    for k in range(34):                                      # a bundle of dried stalks, heads down
        a, r = t.rng.uniform(0, 2 * math.pi), 0.022 * math.sqrt(t.rng.random())
        way = np.array([math.cos(a) * r * 5.5, -1, math.sin(a) * r * 5.5])
        t.stalk(np.array([0.12 + math.cos(a) * r * 1.6, -0.25, 0.075 + math.sin(a) * r * 1.6]), way, (math.cos(a), 0.1, math.sin(a) + 0.3), t.rng.uniform(0.26, 0.36), t.tone(0.4, 0.1), wide=0.0034)


def course(t, y, high, x0, x1, z0, z1, tone=0.42, rough=0.012):
    """One course of stones filling a block from x0 to x1 and z0 to z1: broad faces outwards, joints never quite closed."""
    rng = t.rng
    x = x0
    while x < x1 - 0.03:
        wide = min(rng.uniform(0.17, 0.33), x1 - x)
        if x1 - x - wide < 0.1:
            wide = x1 - x
        z = z0
        while z < z1 - 0.03:
            deep = min(rng.uniform(0.2, 0.34), z1 - z)
            if z1 - z - deep < 0.12:
                deep = z1 - z
            name = "stone_%d" % rng.integers(4)
            own = np.ptp(PIECE(t, name), axis=0)
            spin = turn(rng.normal(0, 2), rng.choice([0, 180]) + rng.normal(0, 2.5), rng.normal(0, 2))
            t.put(name, (x + wide / 2 + rng.normal(0, rough / 2), y + high / 2, z + deep / 2 + rng.normal(0, rough)), spin, t.tone(tone, 0.05),
                  np.array([wide, high, deep]) * rng.uniform(1.03, 1.12) / own)
            z += deep
        x += wide


def PIECE(t, name):
    return type(t).__init__.__globals__["PIECE"][name][0]


def hearth(t):
    """A raised hearth between two piers under an oak lintel, its back at Z 0, the fire at (0, 0.29, 0.38); the hood above is masonry of the house."""
    w, h, d = HEARTH
    course(t, 0.0, 0.12, -w / 2, w / 2, 0.0, d + 0.25)
    course(t, 0.115, 0.115, -w / 2, w / 2, 0.0, d + 0.25)
    y = 0.225
    while y < h - 0.02:
        high = min(t.rng.uniform(0.12, 0.19), h - y)
        high = h - y if h - y - high < 0.07 else high
        for x in (-1, 1):
            a, b = sorted((x * w / 2, x * (w / 2 - 0.25)))
            course(t, y, high, a, b, 0.0, d, 0.40)
        course(t, y, high, -w / 2 + 0.24, w / 2 - 0.24, 0.0, 0.1, 0.2)      # the fireback, black with soot
        y += high
    t.bar((0, h + 0.075, d - 0.06), turn(0, 0, t.rng.normal(0, 0.5)), (w + 0.16, 0.17, 0.2), 0.36, "post")
    t.bar((0, h + 0.075, 0.27), np.eye(3), (w + 0.04, 0.15, 0.5), 0.34, "plank")
    t.put("mound", (0, 0.215, 0.4), None, 0.22, (0.34, 0.075, 0.25))
    for k, (x, y, z, yaw, tilt) in enumerate(((-0.1, 0.27, 0.33, 12, 0), (0.09, 0.27, 0.47, -9, 0), (0.0, 0.36, 0.41, 62, 6))):
        t.put("split_%d" % k, (x, y, z), turn(0, yaw, tilt), 0.24 if k < 2 else 0.33, (0.95, 0.85, 0.85))
    for s in (-1, 1):                                        # wood laid ready to dry beside the fire
        for k in range(3 if s > 0 else 0):
            t.put("split_%d" % (3 + k % 3), (s * (w / 2 - 0.13), 0.285 + 0.1 * (k // 2), d + 0.03 + 0.12 * (k % 2)), turn(0, t.rng.normal(0, 6), 0), t.tone(0.5, 0.05), (0.8, 0.75, 0.75))


def beam(long):
    def make(t):
        """A joist under the boards, along X, its upper side at Y 0: hewn, no two sides quite straight."""
        n = max(1, round(long / 2.0))
        for k in range(n):
            t.bar(((k + 0.5) * long / n - long / 2, -0.085 + t.rng.normal(0, 0.003), t.rng.normal(0, 0.006)), turn(t.rng.normal(0, 1), t.rng.normal(0, 0.25), t.rng.normal(0, 0.2)),
                  (long / n + 0.05, 0.17, 0.15), 0.36 + t.rng.normal(0, 0.02), "plank")
    return make


ROOM = {"room_beam_4": beam(3.6), "room_beam_6": beam(5.6), "room_beam_8": beam(7.6), "room_beam_10": beam(9.6), "room_bed": bed, "room_table": table(1.5), "room_table_small": table(0.95), "room_bench": bench, "room_chest": chest, "room_shelf": shelf, "room_hearth": hearth}
