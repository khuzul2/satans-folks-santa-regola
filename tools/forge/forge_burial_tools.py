"""The gravediggers' spade and the hand bier.

    python tools/gd.py forge tools/forge/forge_burial_tools.py content_src/models/burial/burial_tools.json
    (or, with bpy from pip: python3 tools/forge/forge_burial_tools.py -- content_src/models/burial/burial_tools.json [ids...])

Writes assets/forged/props/burial/<id>.glb and <id>.json. Space: Godot's, metres.
Spade: ash shaft with a cross grip, the blade hewn from the same board, a shoe of iron nailed round its edge. Origin: the middle of the cross grip;
the shaft runs down -Y, the blade's hollow side faces +Z, its edge is at y -TIP. Meshes `Spade` and `Load` (the earth on the blade).
Bier: two poles, slats let in and pegged, four short feet. Origin: on the ground under its middle, along Z.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
from burial_mesh import Parts, export, fbm, noise  # noqa: E402
from forge_graves import ICO_F, clod, lump  # noqa: E402

OUT = fc.ROOT / "assets/forged/props/burial"
WOOD, IRON, EARTH = "burial_wood", "burial_iron", "burial_earth"


def pole(m: Parts, a, b, r0: float, r1: float, seed: int, mat: str = WOOD, sides: int = 8, cuts: int = 7, flat: float = 1.0, wander: float = .006, tone: float = .5) -> None:
    """A stick as a drawknife leaves it: not quite straight, faceted, its ends cut."""
    a, b = np.array(a, float), np.array(b, float)
    along = (b - a) / np.linalg.norm(b - a)
    u = np.cross(along, [0, 0, 1.0] if abs(along[2]) < .9 else [1.0, 0, 0])
    u /= np.linalg.norm(u)
    w = np.cross(along, u)
    t = np.linspace(0, 1, cuts + 1)
    far = t * np.linalg.norm(b - a)
    mid = a + np.outer(t, b - a) + wander * (np.outer(noise(np.c_[far / .35, 0 * far], seed), u) + np.outer(noise(np.c_[far / .35, 0 * far + 4], seed), w)) * np.sin(np.pi * t)[:, None] ** .5
    ang = 2 * np.pi * np.arange(sides) / sides + .2
    v = []
    for i in range(cuts + 1):
        r = (r0 + (r1 - r0) * t[i]) * (1 + .07 * noise(np.c_[np.cos(ang) * 2, np.sin(ang) * 2 + far[i] / .12], seed + 3))
        v.append(mid[i] + np.outer(np.cos(ang) * r, u) + np.outer(np.sin(ang) * r * flat, w))
    f = [(i * sides + q, i * sides + (q + 1) % sides, (i + 1) * sides + (q + 1) % sides, (i + 1) * sides + q) for i in range(cuts) for q in range(sides)]
    f = f + [tuple(range(sides))[::-1], tuple(cuts * sides + q for q in range(sides))]
    m.add(np.concatenate(v), tone, f, None, mat)


def spade(p: dict) -> dict:
    m = Parts()
    pole(m, (0, 0, 0), (0, -p["shoulder"] - .02, 0), .0150, .0185, 3, cuts=8, wander=.005)
    pole(m, (-.062, .002, 0), (.062, -.002, 0), .0155, .0150, 9, sides=7, cuts=3, wander=.002)
    top, tip, wide = -p["shoulder"], -p["tip"], p["wide"] / 2
    ys = np.concatenate([[top + .055, top + .025, top + .004], np.linspace(top - .012, tip + .06, 7), [tip + .035, tip + .015, tip + .004, tip]])
    half = np.interp(-ys, [-top - .055, -top - .025, -top, -top + .02, -tip - .08, -tip - .035, -tip - .012, -tip], [.019, .030, .062, wide, wide * .98, wide * .93, wide * .78, wide * .60])
    thick = np.interp(-ys, [-top - .055, -top + .03, -tip - .05, -tip], [.0165, .0125, .0065, .0012])
    cols = np.array([-1, -.86, -.55, -.2, .2, .55, .86, 1.0])
    hollow = np.interp(-ys, [-top - .02, -top + .08, -tip], [0, .008, .006])

    def shell(grow: float) -> tuple[np.ndarray, np.ndarray]:
        X = half[:, None] * cols[None] + np.sign(cols)[None] * grow * (np.abs(cols) > .99)
        Y = np.repeat(ys[:, None], len(cols), 1) - np.where(np.arange(len(ys)) == len(ys) - 1, grow, 0)[:, None]
        bow = -hollow[:, None] * (1 - cols[None] ** 2) + .010 * np.clip((top - ys[:, None]) / .34, 0, 1) ** 2
        rim_ = np.where(np.abs(cols) > .99, .45, 1.0)[None]
        rough = .0012 * noise(np.stack([X / .03, Y / .06], -1), 21)
        front = np.stack([X, Y, bow + thick[:, None] * rim_ + grow + rough], -1)
        back = np.stack([X, Y, bow - thick[:, None] * rim_ - grow + rough], -1)
        return front, back

    n = len(cols)
    faces = [(i * n + q, i * n + q + 1, (i + 1) * n + q + 1, (i + 1) * n + q) for i in range(len(ys) - 1) for q in range(n - 1)]
    front, back = shell(0)
    turn = lambda f: [t[::-1] for t in f]
    edge = [(i * n, (i + 1) * n) for i in range(len(ys) - 1)]
    N = len(ys) * n
    rims = [(a, b, N + b, N + a) for a, b in edge] + [(N + a + n - 1, N + b + n - 1, b + n - 1, a + n - 1) for a, b in edge] + [(q + 1, q, N + q, N + q + 1) for q in range(n - 1)]
    m.add(np.r_[front.reshape(-1, 3), back.reshape(-1, 3)], .5, turn(faces) + [tuple(N + i for i in t) for t in faces] + rims, None, WOOD)
    f2, b2 = shell(.0022)                                       # the shoe: along both sides and round the edge, on both faces
    shoe = lambda i, q: ys[i] < p["shoe_from"] and (q == 0 or q == n - 2 or ys[i + 1] < tip + .062)
    kept = [(i * n + q, i * n + q + 1, (i + 1) * n + q + 1, (i + 1) * n + q) for i in range(len(ys) - 1) for q in range(n - 1) if shoe(i, q)]
    low = [(a, b, N + b, N + a) for a, b in edge if ys[a // n] < p["shoe_from"]] + [(N + a + n - 1, N + b + n - 1, b + n - 1, a + n - 1) for a, b in edge if ys[a // n] < p["shoe_from"]]
    m.add(np.r_[f2.reshape(-1, 3), b2.reshape(-1, 3)], .5, turn(kept) + [tuple(N + i for i in t) for t in kept] + low, None, IRON)
    rng = np.random.default_rng(p["seed"])
    for x in (-1, 1):                                           # its nails
        for y in (p["shoe_from"] - .02, tip + .075):
            m.add(lump(rng, .0055, .5)[:, [0, 2, 1]] + [x * wide * .84, y, .012 + .004], .5, ICO_F, None, IRON)
    earth = Parts()
    for x, y, z, s in ((0, tip + .10, .035, .072), (-.035, tip + .19, .040, .066), (.042, tip + .17, .032, .058), (.0, tip + .25, .034, .05), (-.05, tip + .08, .026, .042), (.055, tip + .085, .026, .040), (.0, tip + .15, .072, .046), (.02, tip + .03, .018, .03)):
        v, f = clod(rng, s, .8)
        earth.add(v + [x, y, z], .5 * rng.uniform(.75, 1.1), f, None, EARTH)
    return {"Spade": m, "Load": earth}


def bier(p: dict) -> dict:
    m = Parts()
    rng = np.random.default_rng(p["seed"])
    x, high, long = p["poles_apart"] / 2, p["deck"] - .036, p["long"] / 2
    for s in (-1, 1):
        pole(m, (s * x, high - .030, -long), (s * x * 1.01, high - .034, long), .031, .029, 31 + s, sides=8, cuts=12, wander=.016)
        for z in (-1, 1):
            pole(m, (s * x * 1.0, high - .02, z * p["feet_at"]), (s * x * 1.10, -.01, z * (p["feet_at"] + .03)), .024, .020, 40 + s + 3 * z, sides=6, cuts=2, wander=.004)
    for i in range(p["slats"]):
        z = (i / (p["slats"] - 1) - .5) * p["deck_long"] + rng.uniform(-.02, .02)
        w, t = rng.uniform(.045, .062), rng.uniform(.010, .014)
        turn, over = rng.uniform(-.03, .03), p["deck_wide"] / 2 + rng.uniform(-.03, .03)
        xs = np.linspace(-over, over, 7)
        sag = -.010 * (1 - (xs / over) ** 2) + rng.uniform(-.004, .004)
        ring = np.array([[-w, -t], [w, -t], [w * .94, t], [-w * .94, t]])
        v = np.concatenate([np.stack([np.full(4, q), high + t + s_ + ring[:, 1] + .002 * rng.normal(size=4), z + turn * q + ring[:, 0] + .003 * rng.normal(size=4)], 1) for q, s_ in zip(xs, sag)])
        f = [(a * 4 + k, a * 4 + (k + 1) % 4, a * 4 + 4 + (k + 1) % 4, a * 4 + 4 + k) for a in range(6) for k in range(4)] + [(3, 2, 1, 0), (24, 25, 26, 27)]
        c = v.mean(0)
        a0 = v[list(f[0])]
        if np.cross(a0[1] - a0[0], a0[2] - a0[0]) @ (a0.mean(0) - [a0[:, 0].mean(), c[1], c[2]]) < 0:
            f = [q[::-1] for q in f]
        m.add(v, .5, f, None, WOOD)
        for s in (-1, 1):
            m.add(lump(rng, .009, .6) + [s * x, high + 2 * t - .001, z + turn * s * x], .5, ICO_F, None, WOOD)
    return {"Bier": m}


def main() -> None:
    args = [a for a in fc.recipe_args() if not a.startswith("--")]
    path = Path(args[0]) if Path(args[0]).is_absolute() else fc.ROOT / args[0]
    for rec in fc.load_json(path)["items"]:
        if args[1:] and rec["id"] not in args[1:]:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        made = {"spade": spade, "bier": bier}[rec["builder"]](rec["params"])
        objs = [m.to_object(name) for name, m in made.items()]
        for ob in objs:                                         # hewn: an edge stays an edge
            ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
            ob.data.set_sharp_from_angle(angle=.7)
        out = OUT / (rec["id"] + ".glb")
        export(out, objs)
        parts = {n: {"triangles": sum(len(f) - 2 for f in m.f), "low": np.round(np.min(m.v, 0), 3).tolist(), "high": np.round(np.max(m.v, 0), 3).tolist()} for n, m in made.items()}
        tris = sum(q["triangles"] for q in parts.values())
        fc.log("%s: %d triangles, %d bytes" % (rec["id"], tris, out.stat().st_size))
        if tris > rec["budget_triangles"]:
            raise RuntimeError("%s has %d triangles, budget %d" % (rec["id"], tris, rec["budget_triangles"]))
        fc.write_report(OUT / (rec["id"] + ".json"), {"id": rec["id"], "kind": "made", "units": "metres, Y up (Godot)", "triangles": tris, "budget_triangles": rec["budget_triangles"], "parts": parts, "params": rec["params"], "bytes": out.stat().st_size})


if __name__ == "__main__":
    main()
