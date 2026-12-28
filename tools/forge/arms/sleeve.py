"""The sleeves of the player's own arms: a coarse wool coat that is a little too long, so it lies in folds, its end turned back once, and the grimy
linen of a shirt below it. The wool is simulated as cloth on the left arm in the rest pose of the first-person skeleton and mirrored for the right.

All places are in the skeleton's model metres (Blender axes, the arm points along -y); the game shows the arms 1.25 times as large.
Rows run along the arm from the shoulder (0) to the hand, columns round it.
"""
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "people"))
from base import baked, co, obj, ss  # noqa: E402
from noise3 import fbm, value  # noqa: E402

ROUND, LONG = 72, 120                  # columns and rows of the simulated wool
SPARE = 1.24                           # cloth for every metre of arm: what the folds are made of
START, END = 0.035, 0.957              # shares of the way from shoulder to wrist the wool covers
FRAMES = 50
ARM = [(0.0, 0.046), (0.30, 0.044), (0.48, 0.037), (0.58, 0.040), (0.70, 0.036), (0.90, 0.026), (1.0, 0.024), (1.1, 0.026)]          # the arm inside
WOOL = [(0.0, 0.064), (0.30, 0.061), (0.50, 0.056), (0.70, 0.048), (0.90, 0.037), (1.0, 0.0335)]
CUFF = 0.040                           # how far the end is turned back


def bend(t: np.ndarray, H: dict, s: str) -> tuple:
    """Places and directions along shoulder, elbow and wrist at the shares `t`, the corner at the elbow rounded."""
    S, E, W = (H[f"{b}_{s}"] for b in ("upperarm", "lowerarm", "hand"))
    a, b = np.linalg.norm(E - S), np.linalg.norm(W - E)
    fine = np.linspace(-0.05, 1.12, 400)
    d = fine * (a + b)
    p = np.where(d[:, None] < a, S + (E - S) * (d / a)[:, None], E + (W - E) * ((d - a) / b)[:, None])
    for _ in range(60):
        p[1:-1] = (p[:-2] + 2 * p[1:-1] + p[2:]) / 4
    q = np.gradient(p, axis=0)
    at = np.stack([np.interp(t, fine, p[:, k]) for k in range(3)], 1)
    to = np.stack([np.interp(t, fine, q[:, k]) for k in range(3)], 1)
    return at, to / np.linalg.norm(to, axis=1)[:, None]


def frame(to: np.ndarray) -> tuple:
    """Two directions across the arm: up (the back of the hand) and its side."""
    up = np.array([0, 0, 1.0]) - to * to[:, 2:3]
    up /= np.linalg.norm(up, axis=1)[:, None]
    return up, np.cross(up, to)


def tube(t: np.ndarray, r: np.ndarray, H: dict, s: str, n: int = ROUND) -> np.ndarray:
    """(rows, columns, 3); the column 0 lies below the arm, where the seam runs. `r`: rows or rows x columns."""
    at, to = bend(t, H, s)
    up, side = frame(to)
    a = 2 * np.pi * np.arange(n) / n
    r = np.broadcast_to(np.asarray(r).reshape(len(t), -1), (len(t), n))[..., None]
    return at[:, None] + r * (-np.cos(a)[None, :, None] * up[:, None] + np.sin(a)[None, :, None] * side[:, None])


def quads(rows: int, n: int = ROUND) -> list:
    return [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(rows - 1) for i in range(n)]


def simulate(H: dict) -> np.ndarray:
    """The wool of the left arm after it fell: (LONG, ROUND, 3)."""
    s = "l"
    t = np.linspace(START, END, LONG)
    # the arm itself
    ta = np.linspace(-0.03, 1.08, 60)
    body = obj("arm_inside", tube(ta, np.interp(ta, *zip(*ARM)), H, s, 48).reshape(-1, 3), quads(60, 48))
    body.modifiers.new("c", "COLLISION")
    body.collision.thickness_outer = 0.0022
    body.collision.cloth_friction = 18
    # the cloth: its rest shape is longer than the arm, and it starts pushed together in shallow waves
    r = np.interp(t, *zip(*WOOL))
    a = np.arange(ROUND) / ROUND
    q = np.stack([np.repeat(t[:, None], ROUND, 1) * 9, np.cos(2 * np.pi * a)[None] * 0.9 + 0 * t[:, None], np.sin(2 * np.pi * a)[None] * 0.9 + 0 * t[:, None]], -1)
    waves = fbm(q.reshape(-1, 3).astype(np.float32), 1.0, 3, 5).reshape(LONG, ROUND) - 0.5
    v = tube(t, r[:, None] * (1 + 0.30 * waves), H, s)
    o = obj("wool", v.reshape(-1, 3), quads(LONG))
    o.shape_key_add(name="Basis")
    k = o.shape_key_add(name="rest")
    k.value = 0.0
    at, _ = bend(t, H, s)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(at, axis=0), axis=1))]) * SPARE
    flat = np.stack([np.repeat((r * 1.02)[:, None], ROUND, 1) * np.sin(2 * np.pi * a), np.repeat(-run[:, None], ROUND, 1), -np.repeat((r * 1.02)[:, None], ROUND, 1) * np.cos(2 * np.pi * a)], -1)
    k.data.foreach_set("co", flat.reshape(-1).astype(np.float32))
    pins = o.vertex_groups.new(name="pin")
    for row, w in ((0, 1.0), (1, 1.0), (2, 0.6), (LONG - 1, 1.0), (LONG - 2, 1.0), (LONG - 3, 0.7), (LONG - 4, 0.3)):
        pins.add(list(range(row * ROUND, (row + 1) * ROUND)), w, "REPLACE")
    m = o.modifiers.new("cloth", "CLOTH")
    c = m.settings
    c.quality, c.mass, c.air_damping = 7, 0.35, 2.0
    c.tension_stiffness = c.compression_stiffness = 25
    c.shear_stiffness, c.bending_stiffness, c.bending_damping = 6, 0.35, 0.6
    c.rest_shape_key = k
    c.vertex_group_mass, c.pin_stiffness = "pin", 1.0
    c.effector_weights.gravity = 0.45
    m.collision_settings.collision_quality = 3
    m.collision_settings.distance_min = 0.0022
    m.collision_settings.use_self_collision = True
    m.collision_settings.self_distance_min = 0.0024
    m.point_cache.frame_end = FRAMES
    sc = bpy.context.scene
    sc.frame_end = FRAMES
    for f in range(1, FRAMES + 1):
        sc.frame_set(f)
    out = baked(o).reshape(LONG, ROUND, 3)
    bpy.data.objects.remove(o)
    bpy.data.objects.remove(body)
    return out


# ---- the turned-back end and the shirt below it
def polar(v: np.ndarray, H: dict, s: str) -> tuple:
    """Of points near the arm: share of the way to the wrist, angle (as in `tube`) and distance from the arm's line."""
    t = np.linspace(0.3, 1.12, 700)
    at, to = bend(t, H, s)
    k = np.argmin(((v[:, None] - at[None]) ** 2).sum(-1), 1) if len(v) < 20000 else None
    up, side = frame(to)
    d = v - at[k]
    a, b = -(d * up[k]).sum(1), (d * side[k]).sum(1)
    return t[k], np.arctan2(b, a) % (2 * np.pi), np.hypot(a, b)


def round_profile(v: np.ndarray, H: dict, s: str, t: np.ndarray, n: int, q: float) -> np.ndarray:
    """How far the skin `v` reaches from the arm's line, at the shares `t` and `n` angles (the `q` share of what lies near)."""
    T, A, R = polar(v, H, s)
    out = np.zeros((len(t), n))
    for i, x in enumerate(t):
        for j in range(n):
            da = abs((A - 2 * np.pi * j / n + np.pi) % (2 * np.pi) - np.pi)
            near = (abs(T - x) < 0.02) & (da < 0.35)
            out[i, j] = np.quantile(R[near], q) if near.any() else np.nan
    bad = np.isnan(out)
    out[bad] = np.nanmean(out)
    return out


def ring_smooth(r: np.ndarray, n: int, rows: int = 0) -> np.ndarray:
    for _ in range(n):
        r = (np.roll(r, 1, 1) + 2 * r + np.roll(r, -1, 1)) / 4
    for _ in range(rows):
        r = np.concatenate([r[:1], (r[:-2] + 2 * r[1:-1] + r[2:]) / 4, r[-1:]])
    return r


def wave(n: int, f: float, seed: int, turns: float = 1.0) -> np.ndarray:
    a = 2 * np.pi * np.arange(n) / n
    p = np.stack([np.cos(a), np.sin(a), 0 * a], 1).astype(np.float32) * turns
    return fbm(p, f, 3, seed) * 2 - 1


def cuff(wool: np.ndarray, H: dict, s: str = "l") -> tuple:
    """(places, share of the way to the wrist by row, length by row): from inside the sleeve round its end and back over it."""
    n = wool.shape[1]
    S, E, W = (H[f"{b}_{s}"] for b in ("upperarm", "lowerarm", "hand"))
    whole = np.linalg.norm(E - S) + np.linalg.norm(W - E)
    span = CUFF / whole
    T, _, R = polar(wool[-34:].reshape(-1, 3), H, s)
    T, R = T.reshape(34, n), R.reshape(34, n)
    end = END
    grid = np.linspace(end - 1.35 * span, end, 24)
    lay = np.stack([np.interp(grid, np.maximum.accumulate(T[:, j]), R[:, j]) for j in range(n)], 1)      # the sleeve's own surface
    over = lay.copy()
    for k in (1, 2, 3, 4):
        over = np.maximum(over, np.maximum(np.roll(lay, k, 1), np.roll(lay, -k, 1)) - 0.0004 * k)
    over = np.maximum.accumulate(over[::-1], 0)[::-1] * 0.5 + over * 0.5
    over = ring_smooth(over, 14, 6)
    back = span * (1 + 0.07 * wave(n, 1.6, 91) + 0.05 * wave(n, 5, 92))                                          # its edge is not straight
    at = lambda sheet, t: np.array([np.interp(t[j], grid, sheet[:, j]) for j in range(n)])
    rows, share = [], []

    def add(t, r):
        t = np.broadcast_to(t, (n,)).astype(float)
        c, to = bend(t, H, s)
        up, side = frame(to)
        a = 2 * np.pi * np.arange(n) / n
        rows.append(c + r[:, None] * (-np.cos(a)[:, None] * up + np.sin(a)[:, None] * side))
        share.append(t)
    thick = 0.0024
    for u in np.linspace(0.90, 0.10, 6):
        add(end - u * span, at(ring_smooth(lay, 4), np.full(n, end - u * span)) - 0.0030)
    r0, r1 = at(ring_smooth(lay, 6), np.full(n, end)) - 0.0030, at(over, np.full(n, end)) + 0.0036
    for g in np.linspace(0, np.pi, 6):
        add(end + 0.0032 / whole * np.sin(g), (r0 + r1) / 2 - np.cos(g) * (r1 - r0) / 2)
    ripple = np.stack([wave(n, 2.2, 93 + k) for k in range(2)])
    for u in np.linspace(0.07, 1.0, 13):
        t = end - u * back
        lift = 0.0036 + 0.0030 * u ** 2 + (0.0010 * ripple[0] + 0.0016 * u * ripple[1])
        add(t, at(over, t) + np.maximum(lift, 0.0026) + 0.0012 * np.exp(-((u - 0.90) / 0.05) ** 2))          # (a hem, sewn down)
    t = end - 1.012 * back
    add(t, at(over, t) + 0.0036)
    add(end - 0.985 * back, at(over, t) + 0.0040 - thick)
    add(end - 0.80 * back, at(lay, t) - 0.0004)
    v = np.stack(rows)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(v, axis=0), axis=2).mean(1))])
    return v, np.stack(share), run


def linen(skin: np.ndarray, H: dict, n: int, s: str = "l") -> tuple:
    """The shirt's end round the wrist: gathered, soft, a little longer than the coat."""
    S, E, W = (H[f"{b}_{s}"] for b in ("upperarm", "lowerarm", "hand"))
    whole = np.linalg.norm(E - S) + np.linalg.norm(W - E)
    a = 2 * np.pi * np.arange(n) / n
    pleat = 0.5 + 0.5 * np.sin(11 * a + 5.0 * wave(n, 1.4, 71)) * np.clip(0.35 + 1.3 * abs(wave(n, 1.6, 72)), 0, 1)
    out = END + (0.0165 + 0.0022 * wave(n, 3.0, 73) + 0.0016 * wave(n, 9.0, 74)) / whole
    inn = END - 0.034 / whole
    shares = np.linspace(0, 1, 13)
    prof = round_profile(skin, H, s, np.linspace(inn, END + 0.02 / whole, 9), 24, 0.95)
    prof = ring_smooth(np.stack([np.interp(np.arange(n) / n, np.arange(25) / 24, np.append(p, p[0])) for p in prof]), 10, 2)
    rows, share = [], []

    def add(t, r):
        c, to = bend(t, H, s)
        up, side = frame(to)
        rows.append(c + r[:, None] * (-np.cos(a)[:, None] * up + np.sin(a)[:, None] * side))
        share.append(t)
    grid = np.linspace(inn, END + 0.02 / whole, 9)
    base = lambda t: np.array([np.interp(t[j], grid, prof[:, j]) for j in range(n)])
    for u in shares:
        t = inn + u * (out - inn)
        puff = 0.0062 * np.sin(np.pi * np.clip(u * 0.95, 0, 1)) ** 0.6 + 0.0022
        fold = 0.0030 * pleat * (1.0 - 0.45 * np.exp(-((u - 0.55) / 0.2) ** 2))
        add(t, base(t) + puff + fold + 0.0010 * u * wave(n, 3.0, 75))
    r = rows_r(rows[-1], out, H, s)
    add(out + 0.0005 / whole, r - 0.0007)
    add(out - 0.0004 / whole, r - 0.0014)
    add(out - 0.0100 / whole, np.maximum(r - 0.0026, base(out - 0.010 / whole) + 0.0006))
    v = np.stack(rows)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(v, axis=0), axis=2).mean(1))])
    return v, np.stack(share), run


def rows_r(row: np.ndarray, t: np.ndarray, H: dict, s: str) -> np.ndarray:
    c, _ = bend(t, H, s)
    return np.linalg.norm(row - c, axis=1)
