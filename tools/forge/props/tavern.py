"""What stands in the inn: long tables, benches, the cupboard, shelves, the wash table, candlesticks, tankards, trenchers, jars and flasks, the cauldron, the strongbox;
with them the last small things of the village that came from a kit (rubble, a bare anvil). Boards and staves are props.py's pieces, iron is yard.py's. Everything keeps the
place and the size of what stood there before, so that what lies on a table still does. Written by props.py, which reads this file."""
import math

import numpy as np

import props
from garden import more, sheet_of, value
from props import rod, turn
from smithy import anvil, core
from yard import IRON, MATS, bar, plate, smooth

WAX = "tavern_wax"
WARE = "tavern_ware"                 # salt-glazed clay and dark glass: its tone is the piece's own
MATERIALS = {WAX: MATS % "mat_nave_wax", WARE: MATS % "mat_tavern_ware"}


def lathe(t, own, profile, at=(0, 0, 0), basis=None, tone=0.5, around=24, wobble=0.0, seed=1.0, streak=0.0):
    """Turned on a wheel: `profile` are (radius, height, tone) from the foot up the outside, over the lip and down the inside."""
    profile = [(q[0], q[1], q[2] if len(q) > 2 else 1.0) for q in profile]
    r, y, k = (np.array(q, float) for q in zip(*profile))
    r = np.maximum(r, 0.0003)                                              # a point has no direction to face
    a = np.linspace(0, 2 * math.pi, around + 1)
    c, s = np.cos(a), np.sin(a)
    far = r[:, None] * (1 + wobble * (value(c[None] * 1.7 + seed, s[None] * 1.7 + y[:, None] * 9, seed) + 0.4 * value(c[None] * 5 + seed, s[None] * 5 + y[:, None] * 30, seed + 2)))
    grid = np.stack([far * c, np.repeat(y[:, None], around + 1, 1), far * s], 2)
    shade = tone * k[:, None] * (1 + streak * value(c[None] * 6 + 3 * seed, s[None] * 6 + y[:, None] * 4, seed + 5))
    p, n, uv, rgb = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.repeat(shade[..., None], 3, 2))
    first = np.argmax(np.diff(y) > 1e-6)                                   # where it goes up the outside, its face looks away from the axis
    probe = np.cross(grid[first + 1, 0] - grid[first, 0], grid[first, 1] - grid[first, 0])
    flat = np.cross(p[1::3] - p[0::3], p[2::3] - p[0::3])
    near = np.linalg.norm(p[0::3] - grid[first, 0], axis=1).argmin()
    if (flat[near] @ probe) * (probe @ np.array([c[0], 0, s[0]])) < 0:
        order = np.arange(len(p)).reshape(-1, 3)[:, ::-1].ravel()
        p, uv, rgb, n = p[order], uv[order], rgb[order], -n[order]
    basis = np.eye(3) if basis is None else np.asarray(basis, float)
    more(t, own, p @ basis.T + np.asarray(at, float), n @ basis.T, uv, rgb)


# ---------------------------------------------------------------------------------------------------------------- boards
def trestle_end(t, x, wide, high, tone=0.40):
    """Two splayed legs with a rail on their heads and one low down; the table lies along X."""
    for s in (-1, 1):
        t.bar((x, 0.5 * high, s * 0.36 * wide), turn(-s * 11, 0, 0), (0.085, high * 1.03, 0.095), t.tone(tone, 0.03), "post")
    t.bar((x, high - 0.045, 0), np.eye(3), (0.10, 0.09, wide * 0.90), t.tone(tone, 0.03), "post")
    t.bar((x, 0.20, 0), np.eye(3), (0.05, 0.095, wide * 0.82), t.tone(tone, 0.03), "post")


def tavern_table(t):
    """Four oak boards on two trestles, a rail between them pegged through: 2.85 m along X, its top at 0.8125."""
    rng, top, thick = t.rng, 0.8125, 0.056
    at = -0.54
    for k, wide in enumerate((0.29, 0.245, 0.285, 0.26)):
        long = 2.84 - rng.uniform(0, 0.05)
        t.bar((rng.uniform(-0.5, 0.5) * (2.84 - long), top - 0.5 * thick - rng.uniform(0, 0.003), at + 0.5 * wide), turn(rng.normal(0, 0.25), 0, 0), (long, thick, wide - 0.005), t.tone(0.47, 0.035), "plank")
        at += wide
    for s in (-1, 1):
        trestle_end(t, 1.02 * s, 1.0, top - thick)
        t.bar((1.02 * s + 0.082 * s, 0.205, 0), turn(0, 0, 4 * s), (0.022, 0.15, 0.035), 0.44)                       # the wedge that holds the rail
        for z in (-0.40, -0.14, 0.13, 0.40):
            t.nail((1.02 * s + rng.normal(0, 0.012), top - 0.001, z + rng.normal(0, 0.012)), (0, 1, 0))
    t.bar((0, 0.205, 0), np.eye(3), (2.30, 0.085, 0.045), t.tone(0.40, 0.03), "plank")


def tavern_bench(t):
    """A split trunk's slab on four splayed legs driven through it: 2.75 m along X, one sits at 0.525."""
    rng, top = t.rng, 0.526
    t.bar((0, top - 0.036, 0.0), turn(0, rng.normal(0, 0.3), rng.normal(0, 0.15)), (2.75, 0.070, 0.33), t.tone(0.46, 0.03), "plank")
    for x in (-1, 1):
        for z in (-1, 1):
            foot, head = np.array([1.16 * x, 0.0, 0.215 * z]), np.array([1.02 * x, top + 0.002, 0.085 * z])
            way = head - foot
            rod(t, [foot, foot + 0.3 * way, foot + 0.86 * way, head], [0.034, 0.036, 0.029, 0.026], t.tone(0.40, 0.03), sides=7)


def strap(t, at, long, way, high=0.030, thick=0.0035, tone=0.42):
    """A strap hinge on a door that looks to +Z: from its eye at `at` along X to a split and rolled end."""
    at = np.asarray(at, float)
    bar(t, [at + (0, -0.5 * high - 0.006, 0.004), at + (0, 0.5 * high + 0.006, 0.004)], 0.0085, sides=8, square=2, tone=tone)
    x = np.linspace(0, 1, 6)
    bar(t, at + np.stack([way * long * x, 0 * x, 0 * x + 0.002], 1), np.linspace(0.5 * high, 0.26 * high, 6), thick, side=(0, 1, 0), sides=6, square=6, tone=tone)
    for s in (-1, 1):
        curl = [(way * long, 0, 0.002), (way * (long + 0.030), 0.016 * s, 0.003), (way * (long + 0.046), 0.034 * s, 0.004), (way * (long + 0.034), 0.046 * s, 0.005), (way * (long + 0.022), 0.036 * s, 0.005)]
        bar(t, at + smooth(curl, 9), np.linspace(0.0085, 0.004, 9), 0.0028, sides=5, square=3, tone=tone)
    for k in (0.12, 0.5, 0.86):
        t.nail(at + (way * long * k, 0, thick + 0.001), (0, 0, 1))


def ring_pull(t, at, r=0.028, tone=0.5):
    at = np.asarray(at, float)
    plate(t, [(0.021 * math.cos(q), 0.021 * math.sin(q)) for q in np.arange(8) * math.pi / 4], 0.003, at + (0, 0, 0.0015), (1, 0, 0), (0, 1, 0), tone=0.42, bevel=0.0008)
    bar(t, [at + (0, 0, 0.0), at + (0, 0, 0.012)], 0.006, sides=6, square=2.5, tone=tone)
    q = np.arange(16) * 2 * math.pi / 16
    bar(t, at + np.stack([r * np.sin(q), -r + r * np.cos(q) + 0.002, 0.010 + 0.004 * (1 - np.cos(q)) * 0.5], 1), 0.0034, sides=6, square=2, closed=True, tone=tone)


def tavern_cabinet(t):
    """The host's cupboard, 1.36 m wide, its back at −Z: crocks behind the open front above, two doors on strap hinges below, one not quite shut."""
    rng, w, h, d = t.rng, 1.34, 0.985, 0.345
    for x in (-1, 1):
        for z in (-1, 1):
            t.bar((x * (0.5 * w - 0.035), 0.5 * h, z * (0.5 * d - 0.03)), turn(0, 0, rng.normal(0, 0.3)), (0.07, h, 0.06), t.tone(0.41, 0.03), "post")
        t.box((x * (0.5 * w - 0.03), 0.5 * h + 0.03, 0), (d - 0.10, h - 0.12, 0.022), (0, 90 * x, 0), across=0.15)
    t.box((0, 0.5 * h + 0.02, -0.5 * d + 0.012), (w - 0.10, h - 0.10, 0.020), (0, 0, 0), across=0.2)
    for y, thick, tone in ((h - 0.012, 0.036, 0.47), (0.600, 0.030, 0.44), (0.110, 0.030, 0.38)):
        for z, wide in ((-0.085, 0.175), (0.088, 0.165)):
            t.bar((0, y, z), turn(rng.normal(0, 0.3), 0, 0), (w + (0.05 if y > 0.9 else -0.09), thick, wide), t.tone(tone, 0.03), "plank")
    face = 0.5 * d - 0.020
    t.bar((0, 0.352, face), np.eye(3), (0.055, 0.47, 0.040), t.tone(0.40, 0.03), "post")
    t.bar((0, 0.108, face + 0.003), np.eye(3), (w - 0.12, 0.05, 0.036), t.tone(0.40, 0.03), "plank")
    t.bar((0, 0.592, face + 0.003), np.eye(3), (w - 0.12, 0.045, 0.036), t.tone(0.40, 0.03), "plank")
    for s, ajar in ((-1, 0.0), (1, 9.0)):
        hinge = np.array([s * 0.585, 0.352, face + 0.014])
        swing = turn(0, s * ajar, 0)
        for k, wide in enumerate((0.185, 0.19, 0.17)):
            x = -s * (0.004 + [0.0925, 0.280, 0.460][k])
            t.bar(hinge + swing @ np.array([x, rng.normal(0, 0.002), 0]), swing, (wide - 0.004, 0.425, 0.022), t.tone(0.45, 0.04), "board")
        own = len(t.parts), {k: len(v) for k, v in t.more.items()}
        for y in (-0.145, 0.150):
            strap(t, (0, y, 0.0135), 0.36, -s)
        ring_pull(t, (-s * 0.49, 0.02, 0.0125))
        turned(t, own, swing, hinge)
    on = 0.616
    t.put("crock", (-0.47, on, -0.01), turn(0, 40, 0), 0.44, (0.80, 0.68, 0.80))
    t.put("crock", (-0.22, on, -0.03), turn(0, 190, 0), 0.36, (0.62, 0.55, 0.62))
    t.put("pot", (0.03, on, 0.0), turn(0, 300, 0), 0.42, (0.62,) * 3)
    for k in range(5):
        t.put("bowl", (0.28 + rng.normal(0, 0.005), on + 0.027 * k, 0.0), turn(rng.normal(0, 1.5), rng.uniform(0, 360), 0), t.tone(0.44, 0.05), (1.05 - 0.04 * k,) * 3)
    jug(t, (0.49, on, 0.01), 0.24, 0.42, turn(0, 200, 0))
    trencher_at(t, (-0.40, h + 0.008, 0.02), turn(0, 20, 0), 0.115, 0.44)
    trencher_at(t, (-0.39, h + 0.024, 0.01), turn(1.5, 80, 0), 0.115, 0.50)
    trencher_at(t, (-0.405, h + 0.041, 0.02), turn(-1, 150, 2), 0.110, 0.46)
    jug(t, (0.36, h + 0.006, -0.02), 0.27, 0.36, turn(0, 160, 0))


def turned(t, own, swing, hinge):
    """Turns what has been made since `own` about the hinge and sets it there."""
    first, kinds = own
    for i in range(first, len(t.parts)):
        p, n, uv, tone = t.parts[i]
        t.parts[i] = (p @ swing.T + hinge, n @ swing.T, uv, tone)
    for kind, parts in t.more.items():
        for i in range(kinds.get(kind, 0), len(parts)):
            p, n, uv, rgb = parts[i]
            parts[i] = (p @ swing.T + hinge, n @ swing.T, uv, rgb)


SHELVES = (0.09, 0.545, 1.000, 1.470, 1.940)


def tavern_shelves(t):
    """The store's rack, 1.46 m wide and 2.4 m high, its back at −Z: five boards between four posts, what an inn puts away on them. The third board lies at 1.0."""
    rng, w, h, d = t.rng, 1.44, 2.42, 0.41
    for x in (-1, 1):
        for z in (-1, 1):
            t.bar((x * (0.5 * w - 0.04), 0.5 * h, z * (0.5 * d - 0.035)), turn(rng.normal(0, 0.2), 0, rng.normal(0, 0.2)), (0.075, h - rng.uniform(0, 0.05), 0.065), t.tone(0.41, 0.03), "post")
        for y in SHELVES:
            t.bar((x * (0.5 * w - 0.04), y - 0.045, 0), np.eye(3), (0.05, 0.055, d - 0.08), t.tone(0.39, 0.03), "post")
    t.bar((0, 1.72, -0.5 * d + 0.02), turn(0, 0, 38), (1.62, 0.085, 0.024), t.tone(0.42, 0.03), "plank")               # the brace behind
    for y in SHELVES:
        for z, wide in ((-0.098, 0.20), (0.103, 0.195)):
            t.bar((rng.normal(0, 0.006), y - 0.015, z), turn(rng.normal(0, 0.3), 0, rng.normal(0, 0.25)), (w - 0.03, 0.030, wide - 0.005), t.tone(0.46, 0.035), "plank")
    low, second, third, fourth, top = SHELVES
    t.put("sack_1", (-0.36, low, 0.0), turn(0, 20, 0), 0.46, (0.62, 0.50, 0.55))
    t.put("basket", (0.33, low, 0.0), turn(0, 8, 0), 0.44, (0.95, 1.0, 0.85))
    for k in range(9):
        t.put("root", (0.33 + rng.uniform(-0.16, 0.16), low + 0.12 + rng.uniform(0, 0.04), rng.uniform(-0.08, 0.08)), turn(rng.uniform(60, 110), rng.uniform(0, 360), 0), t.tone(0.45, 0.06))
    t.put("crock", (-0.52, second, 0.0), turn(0, 80, 0), 0.40, (0.95, 0.82, 0.95))
    t.put("crock", (-0.17, second, -0.02), turn(0, 10, 0), 0.46, (0.85, 0.72, 0.85))
    t.put("pot", (0.19, second, 0.02), turn(0, 120, 0), 0.38, (0.82,) * 3)
    t.put("tub", (0.52, second, 0.0), turn(0, 45, 0), 0.42, (0.50, 0.55, 0.50))
    for k in range(3):                                                     # blankets folded one on the other
        folded(t, (-0.42, third + 0.036 * k, 0.0), 0.46 - 0.02 * k, 0.30, 0.036, (0.40, 0.52, 0.34)[k], rng.normal(0, 2.5))
    jug(t, (-0.06, fourth, 0.03), 0.30, 0.40, turn(0, 215, 0))
    jug(t, (0.14, fourth, -0.05), 0.25, 0.32, turn(0, 100, 0))
    t.put("bowl", (0.42, fourth, 0.02), turn(0, 30, 0), 0.42, (1.5, 1.3, 1.5))
    t.put("bowl", (0.42, fourth + 0.045, 0.02), turn(2, 130, 0), 0.48, (1.4, 1.2, 1.4))
    t.put("crock", (-0.45, fourth, 0.0), turn(0, 250, 0), 0.34, (0.75, 0.66, 0.75))
    t.put("basket", (-0.36, top, 0.0), turn(0, -12, 0), 0.40, (0.90, 1.1, 0.85))
    folded(t, (0.36, top, 0.0), 0.44, 0.30, 0.045, 0.36, 5)


def folded(t, at, wide, deep, high, tone, yaw):
    """A blanket folded into a flat packet: a rounded, slightly sunken cushion with the fold in front."""
    x, z = np.meshgrid(np.linspace(-1, 1, 11), np.linspace(-1, 1, 9))
    full = (1 - np.abs(x) ** 9) * (1 - np.abs(z) ** 7)
    upper = high * (0.55 + 0.45 * full ** 0.5) + 0.004 * value(x * 3 + yaw, z * 3, 2.0)
    basis = turn(0, yaw, 0)
    p, _, uv = props.PIECE["canvas"]
    flat = p[:, [0, 2]] / (np.ptp(p[:, [0, 2]], axis=0) / 2)
    q = np.sign(flat) * np.abs(flat) ** 0.8
    top = high * (0.42 + 0.58 * np.clip((1 - np.abs(q[:, 0]) ** 9) * (1 - np.abs(q[:, 1]) ** 7), 0, 1) ** 0.4) + 0.0035 * value(q[:, 0] * 3 + yaw, q[:, 1] * 3, 2.0)
    edge = np.maximum(np.abs(q[:, 0]), np.abs(q[:, 1])) > 0.985
    top = np.where(edge, 0.0, top)
    place = np.stack([q[:, 0] * 0.5 * wide, top, q[:, 1] * 0.5 * deep], 1)
    tri = place.reshape(-1, 3, 3)
    flip = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])[:, 1] < 0
    order = np.arange(len(place)).reshape(-1, 3)
    order[flip] = order[flip][:, ::-1]
    order = order.ravel()
    normal = np.stack([np.sign(q[:, 0]) * np.abs(q[:, 0]) ** 8, np.full(len(q), 0.6), np.sign(q[:, 1]) * np.abs(q[:, 1]) ** 6], 1)
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)
    t.parts.append((place[order] @ basis.T + np.asarray(at, float), normal[order] @ basis.T, uv[order], np.full(len(place), tone)))


def work_table(t):
    """A heavy table in the guest's room, 2.0 m along X, its top at 0.8946; a board below carries a tub and folded linen. Its front is +Z."""
    rng, top, thick = t.rng, 0.8946, 0.050
    at = -0.505
    for wide in (0.26, 0.24, 0.27, 0.235):
        long = 2.0 - rng.uniform(0, 0.04)
        t.bar((rng.uniform(-0.5, 0.5) * (2.0 - long), top - 0.5 * thick - rng.uniform(0, 0.003), at + 0.5 * wide), turn(rng.normal(0, 0.25), 0, 0), (long, thick, wide - 0.005), t.tone(0.46, 0.035), "plank")
        at += wide
    for x in (-1, 1):
        for z in (-1, 1):
            t.bar((0.88 * x, 0.5 * (top - thick), 0.40 * z), turn(0, 0, rng.normal(0, 0.3)), (0.095, top - thick, 0.095), t.tone(0.40, 0.03), "post")
        t.bar((0.88 * x, top - thick - 0.06, 0), np.eye(3), (0.045, 0.11, 0.74), t.tone(0.40, 0.03), "plank")
        t.bar((0.88 * x, 0.20, 0), np.eye(3), (0.045, 0.08, 0.74), t.tone(0.40, 0.03), "plank")
        for z in (-0.38, -0.12, 0.13, 0.38):
            t.nail((0.88 * x + rng.normal(0, 0.01), top - 0.001, z + rng.normal(0, 0.01)), (0, 1, 0))
    for z in (-1, 1):
        t.bar((0, top - thick - 0.06, 0.40 * z), np.eye(3), (1.68, 0.105, 0.040), t.tone(0.41, 0.03), "plank")
    for z, wide in ((-0.25, 0.23), (0.0, 0.25), (0.25, 0.235)):
        t.bar((rng.normal(0, 0.01), 0.255, z), turn(rng.normal(0, 0.3), 0, 0), (1.82, 0.028, wide - 0.006), t.tone(0.42, 0.04), "plank")
    t.put("tub", (-0.48, 0.270, 0.02), turn(0, 25, 0), 0.42, (0.80, 0.75, 0.80))
    folded(t, (0.42, 0.270, 0.02), 0.50, 0.36, 0.045, 0.50, 3)
    folded(t, (0.43, 0.313, 0.01), 0.46, 0.34, 0.040, 0.42, -4)


# ---------------------------------------------------------------------------------------------------------------- light
def candle(t, foot, wick, r=0.0165, seed=1.0, drips=5):
    """Tallow from `foot` up to where its wick ends at `wick`: burnt hollow on top, run down on one side."""
    foot, wick = np.asarray(foot, float), np.asarray(wick, float)
    high = wick[1] - foot[1] - 0.010
    a = np.linspace(0, 2 * math.pi, 19)
    low = 0.010 * np.clip(np.cos(a - seed), 0, 1) ** 2                      # the rim is lower where it ran
    v = np.array([0.0, 0.03, 0.10, 0.3, 0.55, 0.78, 0.92, 0.985, 1.0])
    run = sum((0.0042 + 0.002 * math.sin(3 * seed + k)) * np.exp(-((np.angle(np.exp(1j * (a - seed - 1.3 * k * (-1) ** k)))) / 0.20) ** 2)[None]
              * np.clip((v[:, None] - (0.05 + 0.16 * ((k * 0.61 + seed) % 1.0) * 3)) / 0.05, 0, 1) for k in range(drips))
    far = r * (1.10 - 0.12 * v[:, None]) + run + 0.0008 * value(np.cos(a)[None] * 3 + seed, v[:, None] * 7 + np.sin(a)[None] * 3, seed)
    y = v[:, None] * (high - low[None])
    outer = np.stack([far * np.cos(a), y, far * np.sin(a)], 2)
    inner = [np.stack([k * far[-1] * np.cos(a), high - low * k - deep, k * far[-1] * np.sin(a)], 1) for k, deep in ((0.90, 0.0005), (0.72, 0.0045), (0.35, 0.0075), (0.0, 0.0085))]
    lean = np.array([wick[0] - foot[0], 0, wick[2] - foot[2]])
    grid = np.concatenate([outer, np.array(inner)])
    grid = grid + foot + lean * (grid[..., 1:2] / max(high, 1e-6))
    tone = np.full(grid.shape[:2], 0.5) + 0.03 * value(np.cos(a)[None] * 4, np.arange(len(grid))[:, None] * 0.7, seed)
    p, n, uv, c = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.repeat(tone[..., None], 3, 2))
    out = p - (foot + lean * 0.5) * (1, 0, 1) - np.array([0, 1, 0]) * p[:, 1:2]
    side = p[:, 1] < foot[1] + high * 0.75
    if np.sum((n * out)[side]) < 0:
        n = -n
    tri = p.reshape(-1, 3, 3)
    bad = np.einsum("ij,ij->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), n.reshape(-1, 3, 3).sum(1)) < 0
    order = np.arange(len(p)).reshape(-1, 3)
    order[bad] = order[bad][:, ::-1]
    order = order.ravel()
    more(t, WAX, p[order], n[order], uv[order], c[order])
    top = foot + lean + (0, high - 0.010, 0)
    bar(t, [top, 0.5 * (top + wick) + (0.0004, 0, 0.0003), wick], [0.0013, 0.0012, 0.0010], own=WAX, sides=5, square=2, tone=0.03)


def pan(t, at, r, high=0.024, inner=0.019):
    """The dish that catches the tallow, with a socket on it."""
    x, y, z = at
    lathe(t, IRON, [(0.0, -0.004, 0.8), (0.4 * r, -0.004, 0.8), (0.85 * r, 0.0, 0.9), (r, 0.0065, 1.1), (r - 0.002, 0.0085, 1.2), (0.84 * r, 0.0025, 0.9), (inner + 0.004, 0.0015, 0.8)], at, tone=0.46, around=18, wobble=0.02, seed=x * 9 + 2)
    lathe(t, IRON, [(inner + 0.0035, 0.0, 0.9), (inner + 0.0025, 0.5 * high, 1.0), (inner + 0.0045, high, 1.2), (inner + 0.001, high + 0.0008, 1.2), (inner - 0.0008, 0.5 * high, 0.7), (0.0, 0.004, 0.5)], at, tone=0.46, around=16, wobble=0.015, seed=x * 5 + 4)


def candle_triple(t):
    """Hammered iron: a twisted stem on three bent feet, an arm to either side, three tallow candles at three heights. The wicks end where they always did."""
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        d = np.array([math.cos(a), 0, math.sin(a)])
        leg = [np.array([0, 0.066, 0]) + d * 0.004, np.array([0, 0.060, 0]) + d * 0.022, np.array([0, 0.036, 0]) + d * 0.046, np.array([0, 0.007, 0]) + d * 0.066, np.array([0, 0.0045, 0]) + d * 0.084]
        bar(t, smooth(leg, 9), np.r_[np.linspace(0.0075, 0.0058, 7), 0.0085, 0.0090], np.r_[np.linspace(0.0045, 0.004, 7), 0.0036, 0.003], side=np.cross(d, (0, 1, 0)), sides=6, square=4)
    y = np.linspace(0.052, 0.352, 34)
    q = 2 * math.pi * 2.6 * np.clip((y - 0.10) / 0.17, 0, 1)
    ring = []
    for i, (h, turn_) in enumerate(zip(y, q)):                               # a square bar, twisted between two plain ends
        a = np.arange(9) * 2 * math.pi / 8 + turn_
        far = (np.abs(np.cos(a - turn_)) ** 5 + np.abs(np.sin(a - turn_)) ** 5) ** (-1 / 5) * (0.0068 + 0.0035 * math.exp(-((h - 0.075) / 0.010) ** 2) + 0.0030 * math.exp(-((h - 0.300) / 0.010) ** 2))
        ring.append(np.stack([far * np.cos(a) + 0.0029 * (h - 0.05) / 0.3, np.full(9, h), far * np.sin(a)], 1))
    grid = np.array(ring)
    p, n, uv, c = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.full(grid.shape, 0.48))
    from yard import outward
    more(t, IRON, *outward(p, n, uv, c, np.c_[0.0015 + 0 * p[:, 0], p[:, 1], 0 * p[:, 0]]))
    for s, (wx, wy, wz) in ((-1, (-0.170, 0.340, 0.001)), (1, (0.173, 0.339, 0.002))):
        base = np.array([wx, wy - 0.066, wz])
        arm = [(0.004 * s, 0.195, 0), (0.045 * s, 0.168, 0), (0.100 * s, 0.178, 0), (0.150 * s, 0.212, 0), (base[0], base[1] - 0.004, base[2])]
        bar(t, smooth(arm, 16), np.linspace(0.0055, 0.0045, 16), np.linspace(0.0050, 0.0042, 16), side=(0, 0, 1), sides=6, square=4)
        curl = [(0.052 * s, 0.170, 0), (0.050 * s, 0.140, 0), (0.030 * s, 0.128, 0), (0.018 * s, 0.142, 0), (0.026 * s, 0.153, 0)]
        bar(t, smooth(curl, 12), np.linspace(0.0045, 0.0022, 12), np.linspace(0.0040, 0.0020, 12), side=(0, 0, 1), sides=6, square=3)
        pan(t, base, 0.041)
        candle(t, base + (0, 0.004, 0), (wx, wy, wz), 0.0155, seed=2.0 + s, drips=4)
        for k in range(3):                                                   # tallow that ran over the dish and froze
            a = 1.1 * k + s
            p0 = base + (0.0405 * math.cos(a), 0.005, 0.0405 * math.sin(a))
            bar(t, [p0, p0 + (0.002 * math.cos(a), -0.008, 0.002 * math.sin(a)), p0 + (0.0015 * math.cos(a), -0.012 - 0.012 * k, 0.0015 * math.sin(a))], [0.0040, 0.0030, 0.0018], own=WAX, sides=6, square=2)
    middle = np.array([0.0029, 0.3578, 0.001])
    pan(t, middle - (0, 0.004, 0), 0.046, 0.026, 0.021)
    candle(t, middle, middle + (-0.0009, 0.0998, 0.00025), 0.0185, seed=0.7, drips=6)


def candle_stick(t):
    """The one to carry: a dish of iron with a socket on a short foot, a ring for the finger at −X."""
    lathe(t, IRON, [(0.0, 0.004, 0.7), (0.070, 0.003, 0.8), (0.078, 0.006, 1.0), (0.086, 0.021, 1.2), (0.0835, 0.0225, 1.3), (0.075, 0.0085, 0.9), (0.020, 0.0075, 0.8), (0.0105, 0.016, 1.0), (0.0085, 0.060, 1.0), (0.012, 0.075, 1.1), (0.0085, 0.088, 1.0),
                    (0.016, 0.104, 1.0), (0.029, 0.112, 1.0), (0.0315, 0.148, 1.15), (0.033, 0.154, 1.3), (0.029, 0.1545, 1.3), (0.027, 0.146, 0.8), (0.024, 0.118, 0.5), (0.0, 0.1165, 0.4)], tone=0.46, around=24, wobble=0.012, seed=3.0)
    loop = [(-0.080, 0.016, 0), (-0.104, 0.030, 0), (-0.128, 0.050, 0), (-0.130, 0.078, 0), (-0.108, 0.092, 0), (-0.086, 0.080, 0), (-0.082, 0.060, 0), (-0.094, 0.048, 0)]
    bar(t, smooth(loop, 22), np.linspace(0.0085, 0.0050, 22), np.linspace(0.0032, 0.0024, 22), side=(0, 0, 1), sides=6, square=4)
    for k in range(4):                                                       # old tallow in the dish
        a = 1.7 * k + 0.4
        lathe(t, WAX, [(0.013 + 0.004 * (k % 2), 0.0085, 1.0), (0.011, 0.0115, 1.0), (0.004, 0.0130, 1.0), (0.0, 0.0132, 1.0)], (0.048 * math.cos(a), 0, 0.048 * math.sin(a)), around=10, wobble=0.12, seed=k + 1.0)


def candle_end(t):
    """A thick candle burnt down to a hand's breadth, stuck in its own tallow."""
    lathe(t, WAX, [(0.047, 0.001, 0.95), (0.044, 0.006, 1.0), (0.034, 0.0115, 1.0), (0.0, 0.013, 1.0)], around=20, wobble=0.10, seed=5.0)
    candle(t, (0, 0.006, 0), (0.0005, 0.1325, 0.0), 0.0265, seed=1.9, drips=8)


# ---------------------------------------------------------------------------------------------------------------- the table
def tankard(t):
    """Eleven staves of ash held by two hoops, a handle cut from one piece at +X, the bottom let in: a mouthful of stale ale stays in it."""
    rng, high, foot, lip = t.rng, 0.172, 0.064, 0.052
    count = 11
    for k in range(count):
        a = 2 * math.pi * k / count
        out = np.array([math.cos(a), 0, math.sin(a)])
        lean = math.atan2(foot - lip, high)
        r = 0.5 * (foot + lip) - 0.0045
        along = np.array([-math.sin(lean) * out[0], math.cos(lean), -math.sin(lean) * out[2]])
        side = np.cross(along, out)
        side /= np.linalg.norm(side)
        face = np.cross(side, along)
        wide = 2 * math.pi * 0.5 * (foot + lip) / count
        t.bar(out * r + (0, 0.5 * high + rng.uniform(-0.0015, 0.0015), 0), np.stack([side, along, face], 1), (wide * 0.985, high, 0.0088), t.tone(0.45, 0.045), "board")
    lathe(t, WARE, [(0.0, 0.118, 0.5), (0.050, 0.118, 0.5)][::-1], tone=0.10, around=16)
    for y in (0.034, 0.128):
        r = foot + (lip - foot) * y / high + 0.0034
        q = np.arange(22) * 2 * math.pi / 22
        bar(t, np.stack([r * np.cos(q), np.full(22, y) + 0.0008 * np.sin(2 * q), r * np.sin(q)], 1), 0.0062, 0.0013, side=(0, 1, 0), sides=6, square=4, closed=True, tone=0.46)
    for at, size, lean in (((0.082, 0.146, 0), (0.062, 0.019, 0.019), -6), ((0.107, 0.099, 0), (0.019, 0.112, 0.021), 4), ((0.084, 0.052, 0), (0.054, 0.018, 0.019), 9)):
        t.bar(at, turn(0, 0, lean), size, 0.42, "post")


def trencher_at(t, at, basis, r, tone):
    """A turned plate of maple: shallow, its rim worn, darker where the meat lay."""
    p, n, uv = props.PIECE["bowl"]
    parts = len(t.parts)
    t.put("bowl", at, basis, tone, (r / 0.08, 0.018 / 0.09, r / 0.08))
    return t.parts[parts:]


def trencher(t):
    trencher_at(t, (0, 0.0, 0), turn(0, 40, 0), 0.165, 0.50)


def jug(t, at, high, tone, basis=None):
    """A jug of salt-glazed clay with a bellied body, rings at the neck, a pulled handle at +X."""
    h = high
    basis = np.eye(3) if basis is None else basis
    lathe(t, WARE, [(0.0, 0.004, 0.7), (0.20 * h, 0.0, 0.7), (0.215 * h, 0.02 * h, 0.8), (0.20 * h, 0.05 * h, 0.9), (0.27 * h, 0.18 * h, 1.0), (0.315 * h, 0.34 * h, 1.05), (0.30 * h, 0.50 * h, 1.1), (0.235 * h, 0.64 * h, 1.0), (0.175 * h, 0.74 * h, 0.9),
                    (0.180 * h, 0.76 * h, 0.8), (0.168 * h, 0.78 * h, 0.95), (0.165 * h, 0.88 * h, 1.0), (0.180 * h, 0.965 * h, 1.05), (0.195 * h, 0.985 * h, 1.15), (0.185 * h, h, 1.2), (0.165 * h, 0.985 * h, 1.0), (0.150 * h, 0.90 * h, 0.5), (0.14 * h, 0.70 * h, 0.25), (0.0, 0.62 * h, 0.12)],
          at, basis, tone, around=26, wobble=0.018, seed=10 * high, streak=0.16)
    path = [(0.172 * h, 0.93 * h, 0), (0.30 * h, 0.945 * h, 0), (0.375 * h, 0.80 * h, 0), (0.365 * h, 0.62 * h, 0), (0.275 * h, 0.50 * h, 0)]
    line = smooth(path, 13) @ np.asarray(basis, float).T + np.asarray(at, float)
    bar(t, line, np.r_[np.linspace(0.062, 0.042, 12), 0.056] * h, np.r_[np.linspace(0.030, 0.026, 12), 0.022] * h, own=WARE, side=np.asarray(basis, float)[:, 2], sides=8, square=2.3, tone=tone * 0.95)


def stoppered(t, high, tone=0.30, at=0.0):
    """The cork of a flask with a rag round it."""
    t.bar((0, high + 0.006, 0), np.eye(3), (0.019, 0.034, 0.019), 0.44, "post")


def flask(t):
    """A flask of dark forest glass, its neck drawn long, stopped with a peg."""
    lathe(t, WARE, [(0.0, 0.012, 0.5), (0.030, 0.003, 0.6), (0.048, 0.001, 0.7), (0.0545, 0.012, 0.9), (0.056, 0.060, 1.0), (0.0555, 0.130, 1.05), (0.050, 0.172, 1.1), (0.034, 0.208, 1.0), (0.0205, 0.240, 0.95), (0.0165, 0.290, 1.0), (0.0160, 0.322, 1.0), (0.0195, 0.326, 1.3),
                    (0.0195, 0.334, 1.3), (0.0155, 0.337, 1.2), (0.0120, 0.330, 0.5), (0.0, 0.320, 0.3)], tone=0.26, around=22, wobble=0.014, seed=2.0, streak=0.20)
    t.bar((0, 0.343, 0), turn(2, 20, 3), (0.021, 0.040, 0.021), 0.42, "post")


def salve_jar(t):
    """A squat jar of salve, a cloth tied over it."""
    lathe(t, WARE, [(0.0, 0.003, 0.7), (0.036, 0.0, 0.8), (0.043, 0.006, 0.9), (0.052, 0.030, 1.0), (0.0555, 0.055, 1.05), (0.052, 0.080, 1.05), (0.040, 0.094, 0.9), (0.041, 0.098, 0.8), (0.0, 0.099, 0.6)], tone=0.40, around=22, wobble=0.015, seed=4.0, streak=0.18)
    a = np.linspace(0, 2 * math.pi, 40)
    fold = 1 + 0.10 * np.cos(9 * a) + 0.05 * np.cos(5 * a + 1)
    rows = [(0.0, 0.119, 0), (0.020, 0.119, 0), (0.036, 0.116, 0.1), (0.0425, 0.109, 0.3), (0.0435, 0.101, 0.2), (0.050, 0.092, 0.9), (0.055, 0.084, 1.4)]
    grid = np.array([np.stack([r * (1 + (fold - 1) * k) * np.cos(a), np.full(40, y) - 0.004 * k * np.cos(9 * a + 1), r * (1 + (fold - 1) * k) * np.sin(a)], 1) for r, y, k in rows])
    grid[:, -1] = grid[:, 0]
    p, n, uv, c = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.full(grid.shape, 0.5), np.array([0, 1.0, 0]))
    for face in (1, -1):
        order = np.arange(len(p)).reshape(-1, 3)[:, ::face].ravel()
        more(t, LINEN, p[order] + n[order] * 0.0004 * face, n[order] * face, uv[order], c[order])
    q = np.arange(20) * 2 * math.pi / 20
    rod(t, np.r_[np.stack([0.0440 * np.cos(q), np.full(20, 0.1005), 0.0440 * np.sin(q)], 1), [[0.0440, 0.1005, 0]]], [0.0017] * 21, 0.45, sides=5)


LINEN = "garden_linen"


def drug_jar(t):
    """The healer's jar with the drawn-in waist, a wooden lid on it."""
    lathe(t, WARE, [(0.0, 0.004, 0.7), (0.046, 0.0, 0.8), (0.0535, 0.008, 1.0), (0.056, 0.022, 1.05), (0.046, 0.040, 1.0), (0.0435, 0.110, 1.1), (0.0450, 0.176, 1.1), (0.0560, 0.196, 1.05), (0.0575, 0.206, 1.0), (0.043, 0.218, 0.9), (0.0425, 0.228, 0.95), (0.050, 0.234, 1.2), (0.048, 0.238, 1.2), (0.0, 0.238, 0.6)],
          tone=0.58, around=24, wobble=0.012, seed=6.0, streak=0.16)
    t.put("bowl", (0, 0.256, 0), turn(180, 0, 0), 0.44, (0.66, 0.24, 0.66))
    t.bar((0, 0.254, 0), turn(0, 20, 0), (0.018, 0.014, 0.018), 0.40, "post")


def phials(t):
    """Three small phials stopped with wax."""
    for x, z, h, r, tone in ((-0.080, 0.002, 0.128, 0.0245, 0.24), (-0.004, -0.004, 0.110, 0.0270, 0.36), (0.074, 0.004, 0.138, 0.0235, 0.20)):
        lathe(t, WARE, [(0.0, 0.003, 0.6), (0.7 * r, 0.0, 0.7), (r, 0.006, 0.9), (1.02 * r, 0.30 * h, 1.0), (0.92 * r, 0.52 * h, 1.1), (0.42 * r, 0.70 * h, 1.0), (0.36 * r, 0.86 * h, 1.0), (0.50 * r, 0.90 * h, 1.3), (0.48 * r, 0.93 * h, 1.2), (0.0, 0.93 * h, 0.6)], (x, 0, z), tone=tone, around=16, wobble=0.02, seed=40 * r, streak=0.2)
        lathe(t, WAX, [(0.54 * r, 0.875 * h, 0.55), (0.56 * r, 0.93 * h, 0.55), (0.40 * r, 0.985 * h, 0.55), (0.0, h, 0.55)], (x, 0, z), around=12, wobble=0.06, seed=60 * r)


# ---------------------------------------------------------------------------------------------------------------- iron
def cauldron(t):
    """Cast iron on three feet, 0.94 m across: thick rim, two casting rings, a lug on either side with a ring in it, soup burnt on inside."""
    lathe(t, IRON, [(0.0, 0.150, 0.7), (0.14, 0.158, 0.7), (0.26, 0.200, 0.75), (0.355, 0.280, 0.8), (0.415, 0.385, 0.9), (0.432, 0.470, 0.95), (0.4445, 0.478, 1.2), (0.4445, 0.490, 1.2), (0.432, 0.498, 0.9), (0.425, 0.590, 1.0), (0.4315, 0.596, 1.2), (0.4310, 0.606, 1.2), (0.418, 0.612, 0.9),
                    (0.405, 0.690, 1.0), (0.410, 0.738, 1.1), (0.445, 0.772, 1.2), (0.470, 0.792, 1.4), (0.466, 0.811, 1.5), (0.440, 0.813, 1.4), (0.408, 0.780, 0.9), (0.385, 0.735, 0.7), (0.380, 0.690, 0.6), (0.402, 0.590, 0.45), (0.405, 0.470, 0.35), (0.385, 0.385, 0.3), (0.325, 0.290, 0.25), (0.24, 0.225, 0.2), (0.0, 0.185, 0.2)],
          tone=0.36, around=44, wobble=0.006, seed=1.0, streak=0.12)
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 2
        d = np.array([math.cos(a), 0, math.sin(a)])
        bar(t, [d * 0.235 + (0, 0.235, 0), d * 0.285 + (0, 0.170, 0), d * 0.322 + (0, 0.080, 0), d * 0.340 + (0, 0.012, 0), d * 0.343 + (0, 0.002, 0)], [0.050, 0.041, 0.031, 0.029, 0.033], sides=10, square=2.2, tone=0.32)
    for s in (-1, 1):
        lug = [(0.428 * s, 0.700, -0.045), (0.468 * s, 0.706, -0.034), (0.484 * s, 0.708, 0.0), (0.468 * s, 0.706, 0.034), (0.428 * s, 0.700, 0.045)]
        bar(t, smooth(lug, 11), 0.0125, sides=8, square=2.2, tone=0.36)
        q = np.arange(22) * 2 * math.pi / 22
        bar(t, np.stack([0.484 * s + 0.006 * s * np.cos(q) + s * 0.004, 0.650 + 0.062 * np.cos(q), 0.060 * np.sin(q)], 1), 0.0072, sides=7, square=2, closed=True, tone=0.46)


def ironbound(w, h, d, straps, locks):
    """A chest of oak boards under straps of iron, its front at +Z: hasps and locks, a ring at each end. `straps` and `locks` are where they lie along X."""
    def make(t):
        chest_of(t, w, h, d, straps, locks)
    return make


def chest_of(t, w, h, d, straps, locks):
    rng = t.rng
    core(t, (-0.5 * w + 0.03, 0.03, -0.5 * d + 0.03), (0.5 * w - 0.03, h - 0.02, 0.5 * d - 0.03), 0.02)
    for z in (-1, 1):
        t.box((0, 0.5 * h + 0.01, z * (0.5 * d - 0.017)), (w - 0.01, h - 0.04, 0.034), (0, 90 - 90 * z, 0), across=0.19)
    for x in (-1, 1):
        t.box((x * (0.5 * w - 0.017), 0.5 * h + 0.01, 0), (d - 0.07, h - 0.04, 0.034), (0, 90 * x, 0), across=0.19)
    a = np.linspace(-0.5, 0.5, 6)
    rise = lambda z: h + 0.020 + 0.085 * (1 - (2 * z / d) ** 2)
    for z0, z1 in zip(a[:-1] * (d + 0.03), a[1:] * (d + 0.03)):              # a lid of narrow boards, slightly arched
        mid = 0.5 * (z0 + z1)
        lean = math.degrees(math.atan2(rise(z0 * 0.95) - rise(z1 * 0.95), z1 - z0))
        t.bar((0, 0.5 * (rise(z0 * 0.95) + rise(z1 * 0.95)), mid), turn(lean, 0, 0), (w + 0.03, 0.036, (z1 - z0) / math.cos(math.radians(lean)) - 0.003), t.tone(0.43, 0.035), "plank")
    for x in straps:
        z = np.linspace(-0.5, 0.5, 9) * (d + 0.035)
        over = np.stack([np.full(9, x), np.array([rise(q * 0.95) for q in z]) + 0.0265, z], 1)
        front = 0.5 * d + 0.010
        path = np.r_[[[x, h - 0.02, -front - 0.018]], over, [[x, h - 0.02, front + 0.018]]]
        bar(t, path, 0.024, 0.0030, side=(1, 0, 0), sides=6, square=6, tone=0.42)
        for s in (-1, 1):
            bar(t, [(x, h - 0.03, s * front), (x, 0.5 * h, s * front), (x, 0.012, s * front)], 0.024, 0.0030, side=(1, 0, 0), sides=6, square=6, tone=0.42)
            for y in np.linspace(0.10, 0.80, 4) * h:
                t.nail((x + rng.normal(0, 0.002), y, s * (front + 0.003)), (0, 0, s))
    for y in (0.055, h - 0.055):                                             # bands round the body
        for s in (-1, 1):
            bar(t, [(-0.5 * w - 0.003, y, s * (0.5 * d + 0.0135)), (0, y, s * (0.5 * d + 0.0135)), (0.5 * w + 0.003, y, s * (0.5 * d + 0.0135))], 0.021, 0.0028, side=(0, 1, 0), sides=6, square=6, tone=0.40)
            bar(t, [(s * (0.5 * w + 0.009), y, -0.5 * d - 0.013), (s * (0.5 * w + 0.009), y, 0), (s * (0.5 * w + 0.009), y, 0.5 * d + 0.013)], 0.021, 0.0028, side=(0, 1, 0), sides=6, square=6, tone=0.40)
    front = 0.5 * d + 0.020
    for x in locks:                                                          # locks with their hasps
        plate(t, [(-0.055, -0.065), (0.055, -0.065), (0.062, 0.0), (0.055, 0.065), (-0.055, 0.065), (-0.062, 0.0)], 0.005, (x, h - 0.135, front), (1, 0, 0), (0, 1, 0), tone=0.46, bevel=0.0015)
        plate(t, [(-0.004, -0.014), (0.004, -0.014), (0.005, 0.004), (0.0, 0.012), (-0.005, 0.004)], 0.001, (x, h - 0.145, front + 0.003), (1, 0, 0), (0, 1, 0), tone=0.02, bevel=0.0002)
        bar(t, [(x, h + 0.02, front + 0.012), (x, h - 0.04, front + 0.010), (x, h - 0.105, front + 0.008)], [0.017, 0.015, 0.019], 0.0035, side=(1, 0, 0), sides=6, square=5, tone=0.5)
    for s in (-1, 1):
        q = np.linspace(-0.5 * math.pi, 0.5 * math.pi, 11)
        x = s * (0.5 * w + 0.012)
        bar(t, np.stack([np.full(11, x) + s * 0.012 * np.cos(q), h - 0.20 - 0.075 * np.cos(q), 0.085 * np.sin(q)], 1), 0.0070, sides=7, square=2.2, tone=0.5)
        for z in (-0.085, 0.085):
            bar(t, [(x - s * 0.012, h - 0.20, z), (x + s * 0.010, h - 0.20, z)], 0.0125, sides=7, square=2.2, tone=0.42)


def tavern_stool(t):
    """A thick round of elm on three splayed legs that come through it: high, for the fire. One sits at 0.585."""
    rng, top = t.rng, 0.585
    for k, wide in enumerate((0.135, 0.140, 0.125)):                        # hewn from three widths and rounded: boards cut to the circle
        z = (-0.1325, 0.0, 0.1325)[k]
        half = math.sqrt(0.205 ** 2 - max(abs(z) - 0.030, 0) ** 2)
        t.bar((rng.normal(0, 0.003), top - 0.026, z), turn(0, rng.normal(0, 0.8), 0), (2 * half, 0.052, wide - 0.003), t.tone(0.46, 0.03), "board")
    t.bar((0, top - 0.064, 0), turn(0, 90, 0), (0.34, 0.026, 0.055), 0.40, "board")
    for k in range(3):
        q = 2 * math.pi * k / 3 + 0.35
        d = np.array([math.cos(q), 0, math.sin(q)])
        foot, head = d * 0.205, d * 0.105 + (0, top + 0.001, 0)
        rod(t, [foot, foot + 0.35 * (head - foot), foot + 0.85 * (head - foot), head], [0.024, 0.026, 0.021, 0.019], t.tone(0.40, 0.03), sides=7)
    for k in range(3):                                                       # rungs
        q0, q1 = 2 * math.pi * k / 3 + 0.35, 2 * math.pi * (k + 1) / 3 + 0.35
        y = 0.20 + 0.03 * k
        r = 0.205 - 0.100 * y / top
        rod(t, [np.array([r * math.cos(q0), y, r * math.sin(q0)]), np.array([r * math.cos(q1), y + 0.004, r * math.sin(q1)])], [0.0115, 0.0115], 0.42, sides=6)


def guest_bed(t):
    """The rented bed, 1.25 by 2.1 m, its head at −Z: posts, side boards, a headboard of five unequal ones, slats at 0.305 that show between the straw."""
    rng, w, l = t.rng, 1.25, 2.10
    for x in (-1, 1):
        t.bar((x * (0.5 * w - 0.030), 0.375, 0), turn(0, 0, rng.normal(0, 0.6)), (0.050, 0.175, l - 0.08), t.tone(0.42, 0.03), "plank")
        for z, high in ((-1, 0.66), (1, 0.50)):
            t.bar((x * (0.5 * w - 0.042), 0.5 * high, z * (0.5 * l - 0.045)), turn(rng.normal(0, 0.8), 0, rng.normal(0, 0.8)), (0.095, high, 0.095), t.tone(0.40, 0.03), "post")
        for z in (-0.85, 0.86):
            t.nail((x * (0.5 * w - 0.004), 0.39, z), (x, 0, 0))
    at = -0.5 * w + 0.09
    for k, wide in enumerate((0.215, 0.225, 0.20, 0.235, 0.20)):
        high = 0.32 + 0.10 * rng.uniform(0, 1)
        t.bar((at + 0.5 * wide, 0.24 + 0.5 * high, -0.5 * l + 0.035), turn(0, 0, rng.normal(0, 1.0)), (wide - 0.006, high, 0.030), t.tone(0.45, 0.04), "board")
        at += wide
    t.bar((0, 0.56, -0.5 * l + 0.062), turn(0, 0, 0.7), (w - 0.12, 0.075, 0.026), t.tone(0.42, 0.03), "plank")
    t.bar((0, 0.28, 0.5 * l - 0.035), turn(0, 0, -0.4), (w - 0.10, 0.185, 0.045), t.tone(0.43, 0.03), "plank")
    for k in range(7):
        t.bar((rng.normal(0, 0.01), 0.294, -0.5 * l + 0.17 + 0.29 * k), turn(0, rng.normal(0, 2.0), rng.normal(0, 0.3)), (w - 0.07, 0.022, 0.235 - 0.03 * rng.uniform(0, 1)), t.tone(0.45, 0.04), "plank")
    for x in (-0.28, 0.30):
        t.bar((x, 0.255, 0), np.eye(3), (0.055, 0.055, l - 0.12), 0.38, "post")
    t.bar((0.78, 0.018, 0.5), turn(0, 25, 0), (0.045, 0.024, 0.46), 0.42, "board")        # a split-off end on the floor


def wash_stand(t):
    """A shallow bowl let into a stand on three legs, a shelf below with the ewer; the towel over its side. The wall is at −Z."""
    rng, top = t.rng, 0.80
    for x, z in ((-0.20, 0.13), (0.24, 0.14), (0.02, -0.18)):
        foot, head = np.array([1.14 * x, 0.0, 1.14 * z]), np.array([x, top - 0.02, z])
        rod(t, [foot, foot + 0.4 * (head - foot), head], [0.022, 0.0235, 0.021], t.tone(0.41, 0.03), sides=8)
    q = np.arange(23) * 2 * math.pi / 22
    ring = np.stack([0.03 + 0.232 * np.cos(q), np.full(23, top - 0.034), 0.232 * np.sin(q)], 1)
    rod(t, ring, [0.021] * 23, 0.43, sides=8)
    for z, wide in ((-0.10, 0.12), (0.02, 0.115), (0.135, 0.11)):
        half = 0.215 - 0.5 * abs(z - 0.02)
        t.bar((0.03, 0.235, z), turn(0, rng.normal(0, 0.8), 0), (2 * half, 0.024, wide - 0.004), t.tone(0.44, 0.03), "board")
    lathe(t, WARE, [(0.0, top - 0.085, 0.7), (0.10, top - 0.082, 0.7), (0.175, top - 0.050, 0.8), (0.215, top - 0.004, 0.95), (0.262, top + 0.022, 1.1), (0.268, top + 0.030, 1.2), (0.258, top + 0.032, 1.2), (0.208, top + 0.010, 1.0), (0.165, top - 0.036, 0.85), (0.095, top - 0.066, 0.7), (0.0, top - 0.070, 0.65)],
          (0.03, 0, 0), None, 0.62, around=34, wobble=0.012, seed=8.0, streak=0.12)
    jug(t, (0.05, 0.247, 0.02), 0.29, 0.46, turn(0, 35, 0))


def mirror_frame(t):
    """An oak frame for a glass 0.66 by 1.16 m that looks to +Z: mitred by eye, pegged at its corners, a worn moulding inside it."""
    rng, w, h, wide = t.rng, 0.66, 1.16, 0.085
    for s in (-1, 1):
        t.bar((s * 0.5 * (w + wide - 0.02), 0, -0.006), turn(0, 0, rng.normal(0, 0.15)), (wide, h + 2 * wide, 0.036), t.tone(0.40, 0.02), "plank")
        t.bar((0, s * 0.5 * (h + wide - 0.02), -0.004), turn(0, 0, rng.normal(0, 0.15)), (w + 2 * wide + 0.03, wide, 0.040), t.tone(0.40, 0.02), "plank")
        t.bar((s * (0.5 * w - 0.004), 0, 0.017), np.eye(3), (0.020, h, 0.014), 0.44, "post")
        t.bar((0, s * (0.5 * h - 0.004), 0.017), np.eye(3), (w, 0.020, 0.014), 0.44, "post")
        for k in (-1, 1):
            t.bar((s * 0.5 * (w + wide - 0.02), k * 0.5 * (h + wide - 0.02), 0.018), turn(0, 0, 40), (0.013, 0.013, 0.014), 0.36, "post")
    t.bar((0, 0, -0.022), np.eye(3), (w + 0.05, h + 0.05, 0.006), 0.2, "board")


def anvil_bare(t):
    """An anvil that has been put down."""
    anvil(t, 0.0)


def rubble(t):
    """Broken wall: stones as they fell, splinters and dust between them; 1.25 m across."""
    rng = t.rng
    for k in range(17):
        a, far = rng.uniform(0, 2 * math.pi), (0.20 if k > 12 else 0.50) * math.sqrt(rng.uniform(0, 1))
        size = rng.uniform(0.10, 0.27) * (1.12 - 0.7 * far)
        name = "stone_%d" % rng.integers(4)
        own = np.ptp(props.PIECE[name][0], axis=0)
        shape = np.array([size, size * rng.uniform(0.45, 0.72), size * rng.uniform(0.6, 0.95)])
        t.put(name, (1.12 * far * math.cos(a), shape[1] * (0.30 + 0.35 * (k > 12)) + (0.05 if k > 12 else 0), far * math.sin(a)), turn(rng.normal(0, 16), rng.uniform(0, 360), rng.normal(0, 16)), t.tone(0.42, 0.06), shape / own)
    for k in range(60):
        a, far = rng.uniform(0, 2 * math.pi), 0.62 * math.sqrt(rng.uniform(0, 1))
        size = rng.uniform(0.018, 0.055)
        name = "stone_%d" % rng.integers(4)
        own = np.ptp(props.PIECE[name][0], axis=0)
        if k % 4 == 0:
            t.put(name, (far * math.cos(a), 0.3 * size, far * math.sin(a)), turn(rng.normal(0, 30), rng.uniform(0, 360), 0), t.tone(0.44, 0.07), size * np.array([1, 0.6, 0.8]) / own)


TAVERN = {"tavern_table": tavern_table, "tavern_bench": tavern_bench, "tavern_cabinet": tavern_cabinet, "tavern_shelves": tavern_shelves, "work_table": work_table, "candle_triple": candle_triple,
          "candle_stick": candle_stick, "candle_end": candle_end, "tankard": tankard, "trencher": trencher, "flask": flask, "salve_jar": salve_jar, "drug_jar": drug_jar, "phials": phials, "cauldron": cauldron,
          "strongbox": ironbound(0.85, 0.60, 0.60, (-0.36, -0.12, 0.12, 0.36), (-0.24, 0.24)), "anvil_bare": anvil_bare, "rubble": rubble, "tavern_stool": tavern_stool,
          "guest_bed": guest_bed, "guest_chest": ironbound(1.12, 0.62, 0.70, (-0.47, -0.16, 0.16, 0.47), (0.0,)), "wash_stand": wash_stand, "mirror_frame": mirror_frame}
