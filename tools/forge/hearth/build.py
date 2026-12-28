#!/usr/bin/env python3
"""The inn's fireplace. Inside a back and two cheeks of rough stone, burnt clean behind the flames and black with soot above, a heap of
ash, two iron dogs and the split logs that lie on them, charred through in the middle; outside rubble laid over the plain boxes of
tools/world/build_inn.gd, _hearth(), which stay as its core, and a hewn beam round the mantel.

    python3 tools/forge/hearth/build.py        writes assets/forged/props/hearth_inn.glb; then import

Metres; origin in the middle of the hearthstone, x into the wall, y up. The colour's red is the tone (0.5 = as the material is), which
master_world reads with tone_from_color. src/render/inn_dressing.gd puts it in and gives the ash its embers."""
from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import Polygon

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "forge" / "houses"))
import mesh  # noqa: E402

OUT = ROOT / "assets/forged/props/hearth_inn.glb"
HIGH, BACK, HALF_BACK, FRONT, HALF_FRONT = 1.02, .300, .585, -.385, .888     # the recess of tools/world/build_inn.gd, _hearth()
MARK = (0.0, 0.0)
rng = np.random.default_rng(71)
unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))


def soot(p) -> np.ndarray:
    """How light the stone is at a place: pale where the fire licks it, black over it and into the corners, greyer toward the room."""
    x, y, z = np.asarray(p, float).T
    ragged = mesh.fbm(z * 3.1, y * 2.3, 11, 3) * .16
    clean = np.exp(-((z / .36) ** 2)) * ss(.62, .16, y + ragged)
    black = ss(.10, .50, y + ragged - .16 * np.abs(z) / .6)
    room = ss(.02, -.34, x)
    return np.clip(.44 + .75 * clean - .34 * black * (1 - .30 * room) + .06 * room, .10, 1.5)


def smoked(p) -> np.ndarray:
    """The outside: brown-grey, with a tongue of soot that climbs from the opening over the lintel and up the breast."""
    x, y, z = np.asarray(p, float).T
    ragged = mesh.fbm(z * 2.7, y * 1.9, 12, 3) * .22
    tongue = np.exp(-(((z + ragged * .5) / (.62 - .16 * np.clip(y - 1.0, 0, 1.6))) ** 2)) * ss(.86, 1.06, y) * ss(2.75, 1.25, y + ragged)
    foot = ss(.10, -.16, y)
    return np.clip(.66 + .10 * mesh.fbm(z * 1.3, y * 1.3, 13) - .50 * tongue - .18 * foot, .12, 1.2)


def wall(s, frame, wide: float, low: float = 0.0, high: float = HIGH, dirt=soot, sizes=(.13, .33, .085, .165), proud=(.020, .052)) -> None:
    """Rubble laid in courses that wander, in front of its mortar."""
    nu, nv = 9, 9
    u, v = np.meshgrid(np.linspace(0, wide, nu), np.linspace(low, high, nv))
    g = np.column_stack([u.ravel(), v.ravel(), mesh.fbm(u.ravel() * 5, v.ravel() * 5, 3) * .006 + .012])
    i = np.arange(nu * nv).reshape(nv, nu)
    a, b, c, d = (q.ravel() for q in (i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]))
    s.add(frame, g, np.tile((0, 0, 1.0), (len(g), 1)), .55 * dirt(frame.point(g)), MARK, [np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])])
    y = low
    while y < high - .03:
        tall = rng.uniform(sizes[2], sizes[3])
        tall = high - y if high - y - tall < .6 * sizes[2] else tall
        x = -rng.uniform(0, .10)
        while x < wide:
            w = rng.uniform(sizes[0], sizes[1]) * (1.25 if tall > .8 * sizes[3] else 1.0)
            w = max(w, wide - x) if wide - x - w < .6 * sizes[0] else w
            l, r = max(x, 0) + .007, min(x + w, wide) - .007
            x += w
            if r - l < .045:
                continue
            j = lambda k=.010: rng.normal(0, k)
            lift = .010 * math.sin(l * 6 + y * 9)
            poly = Polygon([(l + j(.006), y + .008 + lift + j(.004)), (r + j(.006), y + .008 + lift + j(.004)), (r + j(), y + tall - .006 + lift + j(.006)), ((l + r) / 2, y + tall - .002 + lift + j(.007)), (l + j(), y + tall - .006 + lift + j(.006))])
            if not poly.is_valid or poly.area < .003:
                continue
            k = s.count
            mesh.stone(s, frame, poly, rng.uniform(*proud), rng, MARK, base=0.0, tone=rng.uniform(.78, 1.18), edge=.013, step=.05, tilt=.09, rough=.0055)
            done = np.concatenate(s.p)[k:]
            s.tone[-1] = s.tone[-1] * dirt(done)
        y += tall


def spun(yaw: float, tip: float, roll: float) -> np.ndarray:
    a, b, c = (np.array(((math.cos(t), -math.sin(t)), (math.sin(t), math.cos(t)))) for t in (yaw, tip, roll))
    y, x, z = np.eye(3), np.eye(3), np.eye(3)
    y[np.ix_((0, 2), (0, 2))], x[np.ix_((1, 2), (1, 2))], z[np.ix_((0, 1), (0, 1))] = a, b, c
    return y @ x @ z


def block(s, at, half, turn, n: int, rough: float, tone, square: float) -> None:
    """One rough block, n by n squares to a side, its edges the rounder the smaller `square` is. `tone` is a number or a rule of place."""
    line = np.linspace(-1, 1, n + 1)
    a, b = (q.ravel() for q in np.meshgrid(line, line, indexing="ij"))
    sides = [np.insert(np.column_stack([a, b]), axis, sign, 1) for axis in range(3) for sign in (-1.0, 1.0)]
    q, same = np.unique(np.round(np.concatenate(sides), 6), axis=0, return_inverse=True)
    i = np.arange((n + 1) ** 2).reshape(n + 1, n + 1)
    quad = np.concatenate([np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 3)])
    T = same.ravel()[np.concatenate([quad + k * (n + 1) ** 2 for k in range(6)])]
    seed = rng.uniform(0, 50)
    p = q / (np.abs(q) ** square).sum(1, keepdims=True) ** (1 / square)
    p = p * (1 + rough * mesh.fbm(q[:, 0] * 1.3 + q[:, 2] * .9 + seed, q[:, 1] * 1.4 - q[:, 2] * .7, 31)[:, None]) * half
    out = np.einsum("ij,ij->i", np.cross(p[T[:, 1]] - p[T[:, 0]], p[T[:, 2]] - p[T[:, 0]]), p[T].sum(1))
    T = np.where((out < 0)[:, None], T[:, ::-1], T)
    P = p @ np.asarray(turn).T + at
    s.add(FLAT, P, mesh.smooth_normals(P, T), tone(P) if callable(tone) else tone, MARK, [T])


def outside(s) -> None:
    """The jambs, the lintel, the step and the chimney breast. Local heights: the hearthstone's top is 0, the floor -.20, the mantel 1.35 to 1.49."""
    face = lambda s, at, way, wide, low, high, **k: wall(s, mesh.Frame(at, way, np.cross(way, (0, 1, 0))), wide, low, high, smoked, **k)
    big = dict(sizes=(.20, .44, .13, .24), proud=(.022, .058))
    for z in (-1.30, .90):
        face(s, (-.40, 0, z), (0, 0, 1), .40, -.20, 1.0, **big)
    face(s, (-.40, 0, -1.30), (0, 0, 1), 2.60, 1.0, 1.36, sizes=(.34, .62, .17, .20), proud=(.026, .044))
    face(s, (-.40, 0, -.90), (0, 0, 1), 1.80, -.20, -.004, sizes=(.36, .66, .19, .20), proud=(.020, .040))
    face(s, (.40, 0, -1.30), (-1, 0, 0), .80, -.20, 1.36, **big)
    face(s, (-.40, 0, 1.30), (1, 0, 0), .80, -.20, 1.36, **big)
    face(s, (-.17, 0, -.95), (0, 0, 1), 1.90, 1.49, 2.66, **big)
    face(s, (.39, 0, -.95), (-1, 0, 0), .56, 1.49, 2.66, **big)
    face(s, (-.17, 0, .95), (1, 0, 0), .56, 1.49, 2.66, **big)


def corners(s) -> None:
    """The stones round the opening that turn from the front into the cheeks."""
    for side in (-1, 1):
        y = 0.0
        while y < 1.0:
            tall = min(rng.uniform(.11, .20), 1.0 - y)
            tall = 1.0 - y if 1.0 - y - tall < .07 else tall
            deep, wide = rng.uniform(.050, .085), rng.uniform(.045, .085)
            at = np.array((-.385 + rng.normal(0, .006), y + tall / 2, side * (.915 + rng.normal(0, .006))))
            pale = rng.uniform(.8, 1.15)
            block(s, at, np.array((deep, tall / 2 - .005, wide)), spun(side * -.12 + rng.normal(0, .06), rng.normal(0, .03), rng.normal(0, .03)), 6, .10, lambda p: pale * np.minimum(soot(p), smoked(p) * 1.1), 9.0)
            y += tall


def beam(s) -> None:
    """The mantel: one beam squared with the axe, sagging a little, checked along its length and black over the fire."""
    n = 64
    q = np.linspace(-1, 1, n)
    path = np.column_stack([.05 + .006 * np.sin(q * 5), 1.420 - .010 * (1 - q ** 2) + .003 * np.sin(q * 11), 1.475 * q])
    wide = np.column_stack([.505 + .010 * np.sin(q * 7 + 1), .092 + .004 * np.sin(q * 9)])

    def square(th):
        return 1 / (np.abs(np.cos(th)) ** 14 + np.abs(np.sin(th)) ** 14) ** (1 / 14)

    def skin(t, th):
        adze = .012 * np.abs(math.sin(t * 58 + 3 * math.sin(t * 9))) * np.abs(np.cos(th)) + .010 * mesh.noise(th * 3, np.full(len(th), t * 30), 41)
        check = -.050 * np.exp(-((np.sin(th) - .25 - .30 * mesh.noise(t * 4.0, 1.0, 42)) / .05) ** 2) * ss(.30, .55, mesh.noise(t * 5.0, 7.0, 43) + .5) * (np.cos(th) < 0)
        return adze * .4 + check

    def tone(t, th):
        z = (2 * t - 1) * 1.475
        return np.full(len(th), 1.05 - .62 * math.exp(-(z / .75) ** 2)) + .10 * mesh.noise(th * 4, np.full(len(th), t * 9), 44)
    tube(s, path, wide, 48, tone, .006, 45, square, skin=skin)


def tube(s, path, wide, sides: int, tone, bump=0.0, seed=0, shape=None, close=True, skin=None) -> None:
    """A bar or a log: rings of `sides` points along a path; wide [n, 2] half width and half height; shape: radius by angle; skin(t, th): a
    share of the radius on top of it."""
    path, wide = np.asarray(path, float), np.broadcast_to(np.asarray(wide, float), (len(path), 2))
    way = np.gradient(path, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    up = np.tile((0, 1.0, 0), (len(path), 1))
    up[np.abs(way[:, 1]) > .8] = (1.0, 0, 0)
    a = np.cross(up, way)
    a /= np.linalg.norm(a, axis=1, keepdims=True)
    b = np.cross(way, a)
    th = 2 * np.pi * np.arange(sides) / sides
    r = np.ones(sides) if shape is None else shape(th)
    long = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    P, tn = [], []
    for k in range(len(path)):
        q = r * (1 + bump * (mesh.fbm(np.cos(th) * 1.6 + 5, np.sin(th) * 1.6 + long[k] * 9, seed) + .6 * mesh.noise(th * 5, np.full(sides, long[k] * 34), seed + 5)))
        if skin is not None:
            q = q * (1 + skin(long[k] / long[-1], th))
        P.append(path[k] + a[k] * (np.cos(th) * q * wide[k, 0])[:, None] + b[k] * (np.sin(th) * q * wide[k, 1])[:, None])
        tn.append(np.full(sides, 1.0) * (tone(long[k] / long[-1], th) if callable(tone) else tone))
    n = len(path)
    P = np.concatenate(P + ([path[:1], path[-1:]] if close else []))
    tn = np.concatenate(tn + ([[tn[0].mean() * 1.3], [tn[-1].mean() * 1.3]] if close else []))
    T = [mesh._ring(k * sides, (k + 1) * sides, sides) for k in range(n - 1)]
    if close:
        i = np.arange(sides)
        T += [np.stack([np.full(sides, n * sides), (i + 1) % sides, i], 1), np.stack([np.full(sides, n * sides + 1), (n - 1) * sides + i, (n - 1) * sides + (i + 1) % sides], 1)]
    T = np.concatenate(T)
    s.add(FLAT, P, outward(P, T, path), tn, MARK, [T])


def outward(P, T, path) -> np.ndarray:
    n = mesh.smooth_normals(P, T)
    near = path[np.linalg.norm(P[:, None] - path[None], axis=2).argmin(1)]
    return n * np.where(((P - near) * n).sum(1) < 0, -1, 1)[:, None]


FLAT = mesh.Frame((0, 0, 0), (1, 0, 0), (0, 0, 1))                        # x, y, z as they are


def split(sharp: float, turn: float):
    """The round of a log with a wedge split off."""
    def f(th):
        c = np.cos(th - turn)
        return np.minimum(1.0, sharp / np.maximum(c, 1e-3)) * (1 + .03 * np.sin(5 * th + turn))
    return f


def log(s, at, half: float, radius: float, yaw: float, tip: float, seed: int, waist: float = .0, turn: float = 1.0) -> None:
    n = 64
    q = np.linspace(-1, 1, n)
    d = unit((math.sin(yaw), math.sin(tip), math.cos(yaw) * math.cos(tip)))
    path = np.asarray(at, float) + q[:, None] * half * d + np.column_stack([.012 * np.sin(q * 3 + seed), .008 * np.cos(q * 4 + seed), 0 * q])
    r = radius * (1 - waist * np.exp(-((q - .08) / .30) ** 2)) * (1 - .05 * q)

    def tone(t, th):
        m = abs(2 * t - 1.08)
        burnt = ss(.88, .52, m + .12 * np.sin(3 * th + seed + t * 20))
        ash = ss(.55, .95, np.sin(th)) * burnt * ss(-.1, .5, mesh.noise(th * 4, np.full(len(th), t * 26), seed + 9))
        return (1.0 * (1 - burnt) + .20 * burnt) + .95 * ash

    def skin(t, th):
        """Bark in long furrows on the round side, long splinters on the split face; where it burnt, blocks of charcoal with gaps round them."""
        m = abs(2 * t - 1.08)
        burnt = ss(.80, .45, m)
        bark = ss(.45, .10, np.cos(th - turn))
        run = th * 7.5 + 1.6 * mesh.noise(th * 2.2, np.full(len(th), t * 5.0), seed + 21)
        furrow = -.075 * (1 - np.abs(np.sin(run))) ** 3 * bark
        splinter = .030 * (mesh.noise(th * 13, np.full(len(th), t * 2.2), seed + 31) - .5) * (1 - bark)
        gap = np.maximum((1 - np.abs(np.sin(th * 4 + seed))) ** 5, np.full(len(th), (1 - abs(math.sin(t * 44 + seed))) ** 4))
        return (furrow + splinter) * (1 - burnt) - .085 * gap * burnt
    tube(s, path, np.column_stack([r, r * .94]), 40, tone, .060, seed, split(.62, turn), skin=skin)


def ash(s, coal) -> None:
    """The heap: a low, uneven bed between the dogs that thins out over the stone, with lumps of charcoal in it."""
    nx, nz = 27, 61
    X, Z = np.meshgrid(np.linspace(-.375, .285, nx), np.linspace(-.80, .80, nz), indexing="ij")
    x, z = X.ravel(), Z.ravel()
    f = np.exp(-((x + .01) / .19) ** 2) * ss(.78, .30, np.abs(z)) + .20 * ss(.80, .55, np.abs(z)) * ss(-.37, -.20, x)
    y = .118 * f * (1 + .30 * mesh.fbm(x * 9, z * 9, 21)) + .010 * mesh.fbm(x * 30, z * 30, 22) * ss(0, .2, f) - .006
    P = np.column_stack([x, y, z])
    i = np.arange(nx * nz).reshape(nx, nz)
    a, b, c, d = (q.ravel() for q in (i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]))
    T = np.concatenate([np.stack([a, c, b], 1), np.stack([a, d, c], 1)])
    n = mesh.smooth_normals(P, T)
    n *= np.where(n[:, 1:2] < 0, -1, 1)
    s.add(FLAT, P, n, 1.0, MARK, [T])
    for _ in range(38):                                                        # lumps of charcoal and burnt ends, most of them close to the logs
        u, w = rng.normal(-.03, .12), np.clip(rng.normal(0, .27), -.62, .62)
        k = np.argmin((x - u) ** 2 + (z - w) ** 2)
        size = rng.uniform(.010, .030) * (1.25 if abs(w) < .3 else .8)
        half = size * np.array((1, rng.uniform(.5, .8), rng.uniform(.55, .95)))
        block(coal, P[k] + np.array((0, half[1] * rng.uniform(.1, .7), 0)), half, spun(rng.uniform(0, 6.28), rng.normal(0, .3), rng.normal(0, .3)), 4, .22, rng.uniform(.30, .62), 7.0)


def dog(s, z: float) -> None:
    """A smith's firedog: a bar on feet, its front end drawn up and curled over."""
    r = .0105
    bar = np.array([(.205, .012, z), (.200, .070, z), (.185, .108, z), (.10, .112, z), (-.08, .108, z), (-.235, .112, z)])
    tube(s, dense(bar), (r, r * 1.15), 8, .9, .05, 1)
    t = np.linspace(0, 1, 9)
    post = np.column_stack([-.245 - .006 * np.sin(t * 3), .02 + .30 * t, np.full(9, z)])
    a = np.linspace(0, 4.6, 14)
    curl = np.column_stack([-.245 - .030 + .030 * np.cos(a) * (1 - .10 * a), .32 + .030 * np.sin(a) * (1 - .10 * a), np.full(14, z)])
    tube(s, np.concatenate([post[:-1], curl]), np.column_stack([np.r_[np.full(8, r * 1.15), np.linspace(r * 1.1, r * .45, 14)]] * 2), 8, 1.0, .04, 2)
    for side in (-1, 1):
        tube(s, dense(np.array([(-.245, .075, z), (-.250, .060, z + side * .045), (-.258, .004, z + side * .085)])), (r, r), 7, .9, .04, 3)


def dense(path, step: float = .03) -> np.ndarray:
    l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    q = np.linspace(0, l[-1], max(3, int(l[-1] / step)))
    return np.stack([np.interp(q, l, path[:, k]) for k in range(3)], 1)


def glb(path: Path, surfaces: list) -> dict:
    blob, views, acc, prims, mats = b"", [], [], [], []

    def put(a, kind, comp, target=34962, **more):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        raw = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        acc.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind, **more})
        blob += raw
        return len(acc) - 1
    count = {}
    for s in surfaces:
        p, n, tone, _, _, _, idx = s.arrays()
        T = idx[0]
        used = np.unique(T)
        at = np.full(len(p), -1)
        at[used] = np.arange(len(used))
        p, n, tone, T = p[used].astype("<f4"), n[used].astype("<f4"), tone[used], at[T]
        c = np.repeat((np.clip(tone / 2, 0, 1) * 255).round().astype(np.uint8)[:, None], 4, 1)
        c[:, 3] = 255
        mats.append({"name": s.material})
        prims.append({"material": len(mats) - 1, "indices": put(T.astype("<u4").ravel(), "SCALAR", 5125, 34963), "attributes": {
            "POSITION": put(p, "VEC3", 5126, min=p.min(0).tolist(), max=p.max(0).tolist()), "NORMAL": put(n, "VEC3", 5126), "COLOR_0": put(c, "VEC4", 5121, normalized=True),
            "TEXCOORD_0": put(np.column_stack([p[:, 2], p[:, 1]]).astype("<f4"), "VEC2", 5126)}})
        count[s.material] = len(T)
    blob += b"\0" * (-len(blob) % 4)
    head = json.dumps({"asset": {"version": "2.0", "generator": "tools/forge/hearth/build.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": path.stem, "mesh": 0}],
                       "meshes": [{"name": path.stem, "primitives": prims}], "materials": mats, "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    return count


def main() -> None:
    stone, bed, wood, iron = (mesh.Surface(n) for n in ("hearth_stone", "hearth_ash", "hearth_wood", "hearth_iron"))
    mantel = mesh.Surface("hearth_beam")
    wall(stone, mesh.Frame((BACK, 0, -HALF_BACK), (0, 0, 1), (-1, 0, 0)), 2 * HALF_BACK)
    long = math.hypot(BACK - FRONT, HALF_FRONT - HALF_BACK)
    for side in (-1, 1):
        way = np.array((BACK - FRONT, 0, -side * (HALF_FRONT - HALF_BACK))) * -side / long
        start = (FRONT, 0, side * HALF_FRONT) if side < 0 else (BACK, 0, side * HALF_BACK)
        wall(stone, mesh.Frame(start, way, np.cross(way, (0, 1, 0))), long)
    outside(stone)
    corners(stone)
    beam(mantel)
    ash(bed, wood)
    for z in (-.31, .30):
        dog(iron, z)
    log(wood, (.095, .196, .01), .50, .078, .05, .01, 3, .10, 2.4)
    log(wood, (-.085, .184, -.03), .46, .064, -.09, -.012, 8, .22, .6)
    log(wood, (.020, .300, .05), .40, .056, .26, .055, 14, .42, 1.6)
    print(glb(OUT, [stone, bed, wood, iron, mantel]), OUT.stat().st_size)


if __name__ == "__main__":
    main()
