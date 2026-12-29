"""A floor of worn slabs laid in courses on trodden earth, for any room (the nave has its own, nave.py)."""
import numpy as np
import shapely
from shapely.geometry import Polygon

import layout
from masonry import rect
from mesh import Frame, noise, sheet, stone

PLAIN = (layout.AGE_PLAIN, 0.0)
UP, X, Z = np.array([0.0, 1.0, 0]), np.array([1.0, 0, 0]), np.array([0, 0, 1.0])


def flags(f, room, top, worn=(), deep=(0.42, 0.74), wide=(0.45, 1.05), gone=0.06, tone=(0.46, 0.82), earth=0.24, kerb=None):
    """`room`: (x0, z0, x1, z1), its courses run along x. `worn`: (x, z, radius), where feet and work have hollowed and rubbed it pale; `gone`: the share
    of slabs that are missing, trodden earth in their place; `kerb`: how far a last course of long stones reaches down at its open side, z1."""
    rng, seed = f.rng, int(f.rng.integers(1 << 28))
    x0, z0, x1, z1 = room
    flat = Frame((0, top, 0), X, UP, up=-Z)                       # u = x, v = -z
    whole = rect(x0, -z1, x1, -z0)
    marks = lambda mid: ([0] * len(mid), lambda key, p: PLAIN)
    rub = lambda u, v: np.clip(sum((np.exp(-((u - x) ** 2 + (-v - z) ** 2) / (r * r)) for x, z, r in worn), 0 * u), 0, 1)
    sheet(f.stone, flat, whole, lambda u, v: -0.020 + 0.009 * noise(u * 3, v * 3, seed), lambda u, v: earth * (1 + 0.3 * noise(u * 5, v * 5, seed + 1) + 0.25 * rub(u, v)),
          marks, rng, step=0.3)
    v = -z1
    while v < -z0 - 0.12:
        row = min(rng.uniform(*deep), -z0 - v)
        first = kerb is not None and v == -z1
        if first:
            row = 0.33
        u = x0 - rng.uniform(0, 0.4)
        while u < x1:
            w = rng.uniform(*wide) * (1.35 if first else 1.0)
            a, b = max(u, x0), min(u + w, x1)
            u += w
            if b - a < 0.16:
                continue
            jog = rng.normal(0, 0.009, 4)
            g = 0.007 + abs(rng.normal(0, 0.004))
            poly = Polygon([(a + g, v + g + jog[0]), (b - g, v + g + jog[1]), (b - g + jog[2], v + row - g), (a + g + jog[3], v + row - g)])
            mid = np.array([0.5 * (a + b), v + 0.5 * row])
            if first:
                stone(f.stone, flat, poly, 0.012 + rng.uniform(-0.006, 0.004), rng, PLAIN, base=-kerb, tone=float(rng.uniform(*tone)), edge=0.03, step=0.14, tilt=0.008, rough=0.004)
                continue
            if rng.random() < gone and rub(*mid) < 0.5:
                continue
            pieces = [poly]
            if rng.random() < 0.24:                               # cracked, sometimes in three
                q0, q1 = a + (b - a) * rng.uniform(0.2, 0.8, 2)
                cuts = [((q0, v - 1.0), (q1, v + row + 1.0))]
                if rng.random() < 0.4:
                    cuts.append(((a - 1.0, v + row * rng.uniform(0.3, 0.7)), (0.5 * (q0 + q1), v + 0.5 * row)))
                for c0, c1 in cuts:
                    line = shapely.LineString([c0, c1]).buffer(0.004)
                    pieces = [p for q in pieces for p in shapely.get_parts(q.difference(line)) if p.area > 0.015]
            sunk = -0.008 * (rng.random() < 0.15)
            for p in pieces:
                c = p.centroid
                r = float(rub(c.x, c.y))
                stone(f.stone, flat, p, 0.0070 + rng.uniform(-0.003, 0.003) + sunk - 0.003 * r, rng, PLAIN, base=-0.03, tone=float(rng.uniform(*tone)) * (1 + 0.22 * r), edge=0.012,
                      step=0.2, tilt=0.005, rough=0.0022, hollow=len(p.exterior.coords) > 6)
        v += row


def smithy(f):
    """Slabs before the forge and out to the yard, black with charcoal dust, rubbed bare round the anvil."""
    flags(f, (-2.95, -6.95, 2.95, -0.72), 0.100, worn=((0.6, -3.9, 0.9), (-1.0, -4.9, 0.8), (0.2, -1.6, 1.3), (2.0, -4.6, 0.7)), tone=(0.34, 0.66), earth=0.17, kerb=0.45)
