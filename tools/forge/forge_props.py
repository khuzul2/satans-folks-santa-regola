"""Forged props of art-direction.md 7 (M0-14), each under 600 triangles, deterministic, painted materials.

    python tools/gd.py forge tools/forge/forge_props.py content_src/models/props          (every recipe)
    python tools/gd.py forge tools/forge/forge_props.py content_src/models/props/pillory.json

Origin on the ground at the middle of the footprint; hanging things (hanging_bundles, hanging_chains) have it at the
point they hang from. Z is up in Blender, which is Y up in the exported .glb. Writes assets/forged/props/<id>.glb + .json.
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402


def half_disc_notch(xc: float, r: float, z_edge: float, down: bool, steps: int) -> list[tuple[float, float]]:
    """Points of a half-circle notch cut into an edge at z_edge, travelling from +x to -x."""
    pts = [(xc + r, z_edge)]
    for k in range(1, steps):
        a = math.pi * k / steps
        dz = -r * math.sin(a) if not down else r * math.sin(a)
        pts.append((xc + r * math.cos(a), z_edge + dz))
    pts.append((xc - r, z_edge))
    return pts


def build_washbasin(p: dict) -> tuple[fc.Builder, dict]:
    b = fc.Builder()
    h = p["height"]
    for i in range(3):                                           # three splayed legs
        a = math.tau * i / 3.0 + 0.5
        x, y = 0.15 * math.cos(a), 0.15 * math.sin(a)
        b.box("timber", (0.045, 0.045, h - 0.05), (x, y, (h - 0.05) / 2), (0.0, 0.0, a))
    b.cylinder("timber", 0.165, 0.165, 0.025, (0, 0, 0.30), segments=9)        # lower shelf ring
    b.cylinder("timber", 0.19, 0.19, 0.03, (0, 0, h - 0.07), segments=9)        # cradle for the bowl
    r = p["bowl_radius"]
    zr = h
    b.lathe("pewter", [(0.0, zr - 0.13), (r * 0.5, zr - 0.115), (r * 0.8, zr - 0.07), (r, zr - 0.012), (r * 1.04, zr),
                       (r * 0.96, zr), (r * 0.76, zr - 0.06), (r * 0.46, zr - 0.1), (0.0, zr - 0.11)], segments=10)
    b.cylinder("water", r * 0.86, r * 0.86, 0.004, (0, 0, zr - 0.04), segments=10)    # grey water, a thin disc
    b.box("pewter", (0.05, 0.03, 0.12), (r + 0.02, 0, zr - 0.02), (0, 0.5, 0))         # lug for a towel
    return b, {}


def build_pillory(p: dict) -> tuple[fc.Builder, dict]:
    b = fc.Builder()
    hw = p["board_half_width"]
    zl = p["board_z"]
    bh = p["board_height"]
    b.box("planks", (hw * 2 + 0.5, 0.9, 0.25), (0, 0, 0.125))                    # platform
    for sx in (-1, 1):
        b.box("timber", (0.11, 0.11, p["post_height"]), (sx * (hw + 0.07), 0, 0.25 + p["post_height"] / 2))   # uprights
        b.box("iron", (0.13, 0.13, 0.04), (sx * (hw + 0.07), 0, 0.25 + zl + bh))    # iron band at the joint
    lower = [(-hw, 0.0), (hw, 0.0), (hw, bh)]
    lower += half_disc_notch(0.3, 0.05, bh, False, 4)
    lower += half_disc_notch(0.0, 0.09, bh, False, 6)
    lower += half_disc_notch(-0.3, 0.05, bh, False, 4)
    lower += [(-hw, bh)]
    upper = [(-hw, bh), (hw, bh), (hw, 0.0)] + half_disc_notch(0.3, 0.05, 0.0, True, 4) \
        + half_disc_notch(0.0, 0.09, 0.0, True, 6) + half_disc_notch(-0.3, 0.05, 0.0, True, 4) + [(-hw, 0.0)]
    b.poly_prism("timber", lower, 0.07, plane="xz", pos=(0, 0, 0.25 + zl))
    b.poly_prism("timber", upper, 0.07, plane="xz", pos=(0, 0, 0.25 + zl + bh))
    b.box("iron", (0.07, 0.1, 0.16), (hw - 0.02, 0.0, 0.25 + zl + bh))                # hasp
    b.box("rust", (0.04, 0.05, 0.05), (hw - 0.02, 0.06, 0.25 + zl + bh))             # padlock
    for sx in (-1, 1):                                                                # pointed post tops (no cap beam: it would read as a guillotine)
        b.cylinder("timber", 0.0, 0.055, 0.1, (sx * (hw + 0.07), 0, 0.25 + p["post_height"] + 0.05), segments=4)
    b.box("stain", (0.2, 0.01, 0.1), (0.0, 0.46, 0.25 + 0.02))                       # old stains on the platform edge
    return b, {}


def build_mandrake(p: dict) -> tuple[fc.Builder, dict]:
    b = fc.Builder()
    b.cylinder("soil", 0.17, 0.07, 0.05, (0, 0, 0.025), segments=8)                 # mound it sits on
    b.lathe("root", [(0.0, 0.04), (0.055, 0.06), (0.07, 0.12), (0.06, 0.19), (0.04, 0.24), (0.0, 0.245)], segments=7)  # torso
    b.sphere("root", 0.05, (0, 0, 0.285), segments=7, rings=4)                        # head
    for sx in (-1, 1):
        b.cylinder("root", 0.028, 0.012, 0.13, (sx * 0.05, 0.015, 0.075), segments=5, caps=False)   # legs forking from the base
        b.cylinder("root", 0.02, 0.008, 0.12, (sx * 0.095, 0.0, 0.17), segments=4, caps=False, axis="x")  # arms
        b.box("ink", (0.014, 0.008, 0.01), (sx * 0.02, 0.046, 0.295))                 # eye pits
        for t in range(2):                                                            # hair-root tendrils into the soil
            b.cylinder("root", 0.006, 0.002, 0.08, (sx * (0.08 + t * 0.04), 0.06 * (t - 0.5), 0.03), segments=3, caps=False)
    b.box("ink", (0.02, 0.008, 0.008), (0, 0.047, 0.268))                              # mouth
    rng = random.Random(p["seed"])
    n = p["leaves"]
    for i in range(n):
        a = math.tau * i / n + rng.uniform(-0.2, 0.2)
        L = rng.uniform(0.17, 0.25)
        w = 0.035
        base = Vector((0.02 * math.cos(a), 0.02 * math.sin(a), 0.325))
        dirv = Vector((math.cos(a), math.sin(a), 0.0))
        up = Vector((0, 0, 1))
        side = Vector((-math.sin(a), math.cos(a), 0.0))
        mid = base + dirv * L * 0.55 + up * L * 0.45
        tip = base + dirv * L + up * L * 0.05
        b.quad("herb", base - side * 0.008, base + side * 0.008, mid + side * w, mid - side * w)
        b.tri("herb", mid - side * w, mid + side * w, tip)
    return b, {}


def build_herb_rows(p: dict) -> tuple[fc.Builder, dict]:
    b = fc.Builder()
    rng = random.Random(p["seed"])
    L = p["length"]
    for row, y in enumerate((-p["row_gap"] / 2, p["row_gap"] / 2)):
        # ridge: a trapezoid in the (y, z) plane, extruded along x
        b.poly_prism("soil", [(y - 0.3, 0.0), (y + 0.3, 0.0), (y + 0.2, 0.15), (y - 0.2, 0.15)], L, plane="yz")
        n = p["tufts_per_row"]
        for i in range(n):
            x = -L / 2 + L * (i + 0.5) / n
            cls = "herb" if (i + row) % 3 else "herb_dry"
            h = rng.uniform(0.2, 0.32)
            for k in range(5):
                a = math.tau * k / 5 + rng.uniform(-0.3, 0.3)
                d = Vector((math.cos(a), math.sin(a), 0.0))
                side = Vector((-d.y, d.x, 0.0))
                base = Vector((x, y, 0.15)) + d * 0.02
                tip = base + d * rng.uniform(0.06, 0.12) + Vector((0, 0, h * rng.uniform(0.7, 1.0)))
                w = 0.022
                b.quad(cls, base - side * w, base + side * w, tip + side * 0.004, tip - side * 0.004)
        for sx in (-L / 2 + 0.05, L / 2 - 0.05):                                         # stakes with a bit of string
            b.cylinder("timber", 0.008, 0.008, 0.4, (sx, y + 0.34, 0.2), segments=4, caps=False)
    b.box("planks", (0.2, 0.012, 0.1), (-L / 2 + 0.05, -p["row_gap"] / 2 - 0.37, 0.28), (0.0, 0.0, 0.1))   # a label board
    return b, {}


def build_hanging_bundles(p: dict) -> tuple[fc.Builder, dict]:
    """A rail with herb bundles hung upside down. Origin at the middle of the rail's top face (the hanging point)."""
    b = fc.Builder()
    L = p["length"]
    b.box("timber", (L, 0.05, 0.05), (0, 0, -0.025))
    rng = random.Random(p["seed"])
    n = p["bundles"]
    for i in range(n):
        x = -L / 2 + L * (i + 0.5) / n
        drop = rng.uniform(0.07, 0.12)
        hh = p["bundle_length"] * rng.uniform(0.85, 1.1)
        cls = "herb" if i % 3 else "herb_dry"
        b.cylinder("cloth", 0.004, 0.004, drop, (x, 0, -0.05 - drop / 2), segments=3, caps=False)            # cord
        zc = -0.05 - drop - hh / 2
        b.cylinder(cls, 0.075, 0.013, hh, (x, 0, zc), segments=6, caps=False)                                 # the bunch, head down
        b.cylinder("herb_dry", 0.02, 0.012, 0.025, (x, 0, -0.05 - drop - 0.01), segments=4)                    # the knot
        for k in range(3):                                                                                     # leaf tips hanging out
            a = math.tau * k / 3 + i
            d = Vector((math.cos(a), math.sin(a), 0.0))
            side = Vector((-d.y, d.x, 0.0))
            base = Vector((x, 0, zc - hh * 0.15)) + d * 0.045
            tip = base + d * 0.04 + Vector((0, 0, -0.1))
            b.tri(cls, base - side * 0.02, base + side * 0.02, tip)
    return b, {}


def build_hanging_chains(p: dict) -> tuple[fc.Builder, dict]:
    """One strand of chain hanging from a staple. Origin at the staple (the hanging point)."""
    b = fc.Builder()
    n = p["links"]
    pitch = p["pitch"]
    b.box("iron", (0.07, 0.03, 0.03), (0, 0, 0.0))                                   # staple plate
    z = -0.03
    for i in range(n):
        # a link is a diamond ring of four thin triangular bars; every second link is turned 90 degrees
        w = 0.028 if i % 2 == 0 else 0.016
        yaw = 0.0 if i % 2 == 0 else math.pi / 2
        c = Vector((0, 0, z - pitch / 2))
        d = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        pts = [c + Vector((0, 0, pitch * 0.55)), c + d * w, c - Vector((0, 0, pitch * 0.55)), c - d * w]
        for k in range(4):
            b.bar("iron" if i % 3 else "rust", tuple(pts[k]), tuple(pts[(k + 1) % 4]), 0.0055, segments=3, caps=False)
        z -= pitch * 0.78
    b.cylinder("iron", 0.012, 0.012, 0.06, (0, 0, z - 0.02), segments=4)             # hook at the end
    b.box("iron", (0.04, 0.012, 0.012), (0.014, 0, z - 0.05), (0, 0, 0))
    return b, {}


def build_brazier(p: dict) -> tuple[fc.Builder, dict]:
    b = fc.Builder()
    h = p["height"]
    r = p["bowl_radius"]
    for i in range(3):                                                                 # splayed tripod legs
        a = math.tau * i / 3.0
        top = Vector((0.6 * r * math.cos(a), 0.6 * r * math.sin(a), h - 0.12))
        foot = Vector((r * 0.95 * math.cos(a), r * 0.95 * math.sin(a), 0.0))
        b.bar("iron", tuple(foot), tuple(top), 0.02, segments=4)
        b.cylinder("rust", 0.03, 0.03, 0.02, (foot.x, foot.y, 0.01), segments=5)
    b.cylinder("iron", 0.55 * r, 0.55 * r, 0.02, (0, 0, h * 0.4), segments=9)            # lower ring tying the legs
    zr = h
    b.lathe("iron", [(0.0, zr - 0.2), (r * 0.5, zr - 0.18), (r * 0.9, zr - 0.09), (r, zr), (r * 0.92, zr),
                     (r * 0.82, zr - 0.08), (r * 0.42, zr - 0.15), (0.0, zr - 0.16)], segments=10)
    b.cylinder("ember", r * 0.8, r * 0.8, 0.04, (0, 0, zr - 0.05), segments=10)           # coals, glowing
    for k in range(4):
        a = 0.7 + k * 1.2
        b.sphere("ink", 0.035, (0.45 * r * math.cos(a), 0.45 * r * math.sin(a), zr - 0.02), segments=5, rings=3)
    for sx in (-1, 1):                                                                   # ring handles
        b.box("iron", (0.1, 0.02, 0.02), (sx * (r + 0.04), 0, zr - 0.05))
    return b, {}


BUILDERS = {"washbasin": build_washbasin, "pillory": build_pillory, "mandrake": build_mandrake,
            "herb_rows": build_herb_rows, "hanging_bundles": build_hanging_bundles,
            "hanging_chains": build_hanging_chains, "brazier": build_brazier}


def build(rec: dict) -> None:
    b, markers = BUILDERS[rec["builder"]](rec["params"])
    obj = b.to_object(rec["id"])
    rep = {"kind": "made", "builder": rec["builder"], "params": rec["params"], "ad_row": rec["ad_row"],
           "budget_triangles": rec["budget_triangles"], "origin": rec["origin"]}
    out = fc.finish_item(obj, fc.PROPS_OUT, rec["id"], markers, rep)
    if out["triangles"] > rec["budget_triangles"]:
        raise RuntimeError("%s has %d triangles, budget %d" % (rec["id"], out["triangles"], rec["budget_triangles"]))


def main() -> None:
    args = fc.recipe_args()
    target = Path(args[0])
    if not target.is_absolute():
        target = fc.ROOT / target
    recipes = sorted(target.glob("*.json")) if target.is_dir() else [target]
    for path in recipes:
        rec = fc.load_json(path)
        fc.reset_scene()
        fc.log("recipe " + path.name)
        build(rec)
    fc.log("done recipes=%d" % len(recipes))


main()
