"""The wolf that looks wrong: the dark shape in the mist (MOOD-14, game-design 8.7, Shadow 1 and 2).

Run: python tools/gd.py forge tools/forge/forge_mist_beast.py content_src/models/creatures/cr_mist_beast.json
Seen only as a black outline at 35 m and more, so the outline is all there is: a gaunt wolf on four legs with a hump, the head carried low, a ragged
mane, torn ears laid sideways, forelegs far too long with long claws, thin hind legs and a stump of a tail. No textures, one material slot.
Blender faces +Y (Godot -Z), metres, origin on the ground between the feet. Deterministic.
Clips: Stand (breathing, loop), Step (heavy steps on the spot for the turn, loop). Empties: eye_l, eye_r, deep under the brow, on the bone Head.
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import creature_common as cc  # noqa: E402

MAT = "cr_mist_beast"
FPS = 24


def bones() -> dict:
    b = {
        "Root": ((0, 0, 0), (0, 0.2, 0), None),
        "hips": ((0, -0.66, 1.06), (0, -0.40, 1.14), "Root"),
        "Torso": ((0, -0.40, 1.14), (0, -0.02, 1.30), "hips"),
        "Torso2": ((0, -0.02, 1.30), (0, 0.36, 1.36), "Torso"),
        "Neck": ((0, 0.36, 1.36), (0, 0.68, 1.16), "Torso2"),
        "Head": ((0, 0.68, 1.16), (0, 1.12, 0.90), "Neck"),
        "Jaw": ((0, 0.74, 1.06), (0, 1.04, 0.82), "Head"),
        "Tail": ((0, -0.78, 1.04), (0, -0.98, 0.86), "hips"),
    }
    for s, x in (("L", 1.0), ("R", -1.0)):
        b["UpperArm." + s] = ((0.19 * x, 0.30, 1.24), (0.33 * x, 0.12, 0.76), "Torso2")
        b["LowerArm." + s] = ((0.33 * x, 0.12, 0.76), (0.27 * x, 0.36, 0.20), "UpperArm." + s)
        b["Hand." + s] = ((0.27 * x, 0.36, 0.20), (0.27 * x, 0.56, 0.03), "LowerArm." + s)
        b["UpperLeg." + s] = ((0.13 * x, -0.62, 1.02), (0.19 * x, -0.42, 0.62), "hips")
        b["LowerLeg." + s] = ((0.19 * x, -0.42, 0.62), (0.17 * x, -0.86, 0.34), "UpperLeg." + s)
        b["Foot." + s] = ((0.17 * x, -0.86, 0.34), (0.18 * x, -0.70, 0.03), "LowerLeg." + s)
    return b


def tube(p: cc.Parts, path: list, segs: int = 8) -> None:
    """path: (centre, half width across, half depth, bone). A closed skin round a bent line."""
    rings, faces, verts = [], [], []
    for i, (c, w, d, bone) in enumerate(path):
        c = Vector(c)
        t = (Vector(path[min(i + 1, len(path) - 1)][0]) - Vector(path[max(i - 1, 0)][0])).normalized()
        side = Vector((1.0, 0.0, 0.0))
        side = (side - t * side.dot(t)).normalized()
        up = side.cross(t).normalized()
        ring = [p.bm.verts.new(c + side * w * math.cos(2 * math.pi * k / segs) + up * d * math.sin(2 * math.pi * k / segs)) for k in range(segs)]
        p._finish_part(ring, [], bone, MAT)
        rings.append(ring)
        verts += ring
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            j = (k + 1) % segs
            faces.append(p.bm.faces.new((a[k], a[j], b[j], b[k])))
    faces.append(p.bm.faces.new(list(reversed(rings[0]))))
    faces.append(p.bm.faces.new(rings[-1]))
    p._finish_part([], faces, path[0][3], MAT)


def lock(p: cc.Parts, at: Vector, way: Vector, length: float, width: float, bone: str) -> None:
    """One matted strand: a thin closed spike that starts inside the body."""
    way = way.normalized()
    p.cone(at - way * 0.05, at + way * length, width, 0.0004, bone, MAT, segs=3, cap=True)


def build_body(rng: random.Random) -> cc.Parts:
    p = cc.Parts()
    # trunk: high hump over the shoulders, hollow belly, narrow haunches
    tube(p, [((0, -0.84, 1.00), 0.05, 0.06, "hips"), ((0, -0.74, 1.02), 0.13, 0.15, "hips"), ((0, -0.56, 1.08), 0.15, 0.17, "hips"),
             ((0, -0.34, 1.19), 0.12, 0.13, "Torso"), ((0, -0.12, 1.27), 0.16, 0.19, "Torso"), ((0, 0.10, 1.32), 0.21, 0.27, "Torso2"),
             ((0, 0.28, 1.33), 0.22, 0.28, "Torso2"), ((0, 0.44, 1.28), 0.18, 0.23, "Neck"), ((0, 0.60, 1.18), 0.14, 0.17, "Neck"),
             ((0, 0.72, 1.10), 0.10, 0.12, "Head")], 10)
    # skull and a long, open muzzle carried under the line of the back
    tube(p, [((0, 0.66, 1.16), 0.08, 0.08, "Head"), ((0, 0.74, 1.13), 0.120, 0.125, "Head"), ((0, 0.83, 1.08), 0.110, 0.112, "Head"),
             ((0, 0.90, 1.02), 0.070, 0.070, "Head"), ((0, 0.99, 0.96), 0.056, 0.054, "Head"), ((0, 1.05, 0.915), 0.040, 0.038, "Head")], 8)
    tube(p, [((0, 0.75, 1.02), 0.075, 0.055, "Jaw"), ((0, 0.86, 0.90), 0.052, 0.034, "Jaw"), ((0, 0.945, 0.815), 0.032, 0.022, "Jaw")], 6)
    for x in (-1.0, 1.0):
        p.cone((0.030 * x, 1.02, 0.91), (0.028 * x, 1.005, 0.835), 0.012, 0.0004, "Head", MAT, 3, True)
        p.cone((0.022 * x, 0.93, 0.83), (0.024 * x, 0.95, 0.89), 0.010, 0.0004, "Jaw", MAT, 3, True)
        # torn ears, laid out sideways and back, hardly out of the mane
        p.cone((0.08 * x, 0.70, 1.19), (0.265 * x, 0.60, 1.275 - 0.05 * (x > 0)), 0.042, 0.0004, "Head", MAT, 4, True)
        p.cone((0.09 * x, 0.69, 1.17), (0.175 * x, 0.63, 1.165), 0.026, 0.0004, "Head", MAT, 3, True)
    b = bones()
    for s, x in (("L", 1.0), ("R", -1.0)):
        sh, el = (Vector(v) for v in b["UpperArm." + s][:2])
        wr = Vector(b["LowerArm." + s][1])
        kn = Vector(b["Hand." + s][1])
        tube(p, [(sh + Vector((-0.02 * x, 0.02, 0.10)), 0.09, 0.12, "UpperArm." + s), (sh.lerp(el, 0.25), 0.088, 0.125, "UpperArm." + s),
                 (sh.lerp(el, 0.7), 0.066, 0.080, "UpperArm." + s), (el, 0.060, 0.070, "LowerArm." + s), (el.lerp(wr, 0.30), 0.062, 0.072, "LowerArm." + s),
                 (el.lerp(wr, 0.75), 0.044, 0.048, "LowerArm." + s), (wr, 0.044, 0.044, "Hand." + s), (kn + Vector((0, -0.05, 0.05)), 0.060, 0.030, "Hand." + s),
                 (kn + Vector((0, 0.02, 0.02)), 0.050, 0.020, "Hand." + s)], 7)
        for k in range(4):                                                 # fingers on the ground, each with a long claw
            u = (k - 1.5) / 1.5
            base = kn + Vector((0.045 * u, -0.01, 0.025))
            mid = base + Vector((0.035 * u, 0.085 - 0.02 * abs(u), 0.030))
            tip = mid + Vector((0.020 * u, 0.120 - 0.02 * abs(u), -0.048))
            p.cone(base, mid, 0.017, 0.013, "Hand." + s, MAT, 4, True)
            p.cone(mid - (mid - base) * 0.1, tip, 0.014, 0.0004, "Hand." + s, MAT, 4, True)
        hp, kne = (Vector(v) for v in b["UpperLeg." + s][:2])
        ho = Vector(b["LowerLeg." + s][1])
        ft = Vector(b["Foot." + s][1])
        tube(p, [(hp + Vector((-0.02 * x, 0.0, 0.06)), 0.07, 0.12, "UpperLeg." + s), (hp.lerp(kne, 0.35), 0.066, 0.105, "UpperLeg." + s), (kne, 0.042, 0.052, "LowerLeg." + s),
                 (kne.lerp(ho, 0.5), 0.032, 0.040, "LowerLeg." + s), (ho, 0.028, 0.034, "Foot." + s), (ho.lerp(ft, 0.7), 0.026, 0.028, "Foot." + s),
                 (ft + Vector((0, 0.03, 0.005)), 0.040, 0.022, "Foot." + s)], 6)
        for k in (-1.0, 0.0, 1.0):
            a = ft + Vector((0.022 * k, 0.03, 0.01))
            p.cone(a, a + Vector((0.015 * k, 0.095, -0.028)), 0.012, 0.0004, "Foot." + s, MAT, 3, True)
        # matted hair hangs from the forelegs and the thighs
        for i in range(17):
            t = i / 16.0
            q = sh.lerp(el, t * 2.0) if t < 0.5 else el.lerp(wr, (t - 0.5) * 1.7)
            bone = "UpperArm." + s if t < 0.5 else "LowerArm." + s
            out = Vector((x * rng.uniform(0.0, 0.7), rng.uniform(-1.0, -0.1), 0.0)).normalized()
            lock(p, q + out * 0.045, out * 0.55 + Vector((0, -0.1, -1.0)), rng.uniform(0.12, 0.30) * (1.0 - 0.35 * t), 0.026, bone)
        for i in range(7):
            q = hp.lerp(kne, i / 6.0)
            lock(p, q + Vector((0.03 * x, -0.07, 0)), Vector((x * 0.2, -0.6, -1.0)), rng.uniform(0.08, 0.17), 0.018, "UpperLeg." + s)
    # tail: a ragged stump
    tube(p, [((0, -0.76, 1.05), 0.035, 0.035, "Tail"), ((0, -0.88, 0.96), 0.028, 0.028, "Tail"), ((0, -0.96, 0.86), 0.014, 0.014, "Tail")], 5)
    for i in range(7):
        lock(p, Vector((rng.uniform(-0.02, 0.02), -0.80 - 0.02 * i, 1.02 - 0.022 * i)), Vector((rng.uniform(-0.4, 0.4), -0.5, -1.0)), rng.uniform(0.08, 0.16), 0.014, "Tail")
    # the mane: long on the hump and round the neck, it swallows the ears; thin and patchy over the spine, hanging below the throat
    spine = [(-0.70, 1.17, "hips", 0.05), (-0.45, 1.27, "Torso", 0.05), (-0.20, 1.44, "Torso", 0.09), (0.05, 1.58, "Torso2", 0.24), (0.22, 1.61, "Torso2", 0.31),
             (0.38, 1.54, "Torso2", 0.33), (0.52, 1.42, "Neck", 0.31), (0.64, 1.32, "Neck", 0.25), (0.74, 1.24, "Head", 0.17)]
    for (y0, z0, bone, l0), (y1, z1, _b, l1) in zip(spine, spine[1:]):
        for i in range(16 if l0 > 0.1 else 6):
            t = rng.random()
            y, z, ln = y0 + (y1 - y0) * t, z0 + (z1 - z0) * t, l0 + (l1 - l0) * t
            x = rng.uniform(-0.09, 0.09)
            lock(p, Vector((x, y, z - 0.01 - abs(x) * 0.35)), Vector((x * 5.0, -1.0, rng.uniform(0.10, 0.95))), ln * rng.uniform(0.5, 1.25), 0.034, bone)
    for i in range(110):                                                    # the ruff: side and throat of the neck
        a = math.radians(rng.uniform(25.0, 335.0) + 90.0)
        t = rng.random()
        c = Vector((0.0, 0.26 + 0.44 * t, 1.34 - 0.23 * t))
        r = Vector((math.cos(a) * (0.21 - 0.08 * t), 0.0, math.sin(a) * (0.25 - 0.11 * t)))
        bone = "Torso2" if t < 0.3 else ("Neck" if t < 0.85 else "Head")
        lock(p, c + r * 0.95, r.normalized() * rng.uniform(0.5, 1.0) + Vector((0.0, -0.45, -0.60)), rng.uniform(0.16, 0.38), 0.032, bone)
    for i in range(15):                                                    # belly and chest, in strings
        t = i / 14.0
        y = 0.34 - 0.80 * t
        z = 1.08 + 0.06 * t - 0.02 * math.sin(9 * t)
        lock(p, Vector((rng.uniform(-0.08, 0.08), y, z)), Vector((rng.uniform(-0.2, 0.2), -0.25, -1.0)), rng.uniform(0.07, 0.24) * (1.0 - 0.5 * t), 0.018, "Torso2" if t < 0.4 else "Torso")
    return p


def stand(t: float, q: cc.Poser) -> None:
    a = 2.0 * math.pi * t
    br = 0.5 - 0.5 * math.cos(a)
    q.pose("Torso2", (-1.8 * br, 0, 0), (0, 0, 0.014 * br))
    q.pose("Torso", (-0.8 * br, 0, 0))
    q.pose("Neck", (-2.0 * br, 0, 2.5 * math.sin(a)))
    q.pose("Head", (2.6 * br, 1.5 * math.sin(a + 0.8), 3.5 * math.sin(a)))
    q.pose("Jaw", (-3.0 * br, 0, 0))
    for s in ("L", "R"):                                                   # the hands stay where they are
        q.pose("UpperArm." + s, (1.8 * br, 0, 0))
    q.pose("Tail", (2.0 * math.sin(a), 0, 3.0 * math.sin(a)))


def step(t: float, q: cc.Poser) -> None:
    """On the spot: one diagonal pair after the other is lifted and put down hard."""
    def lift(u: float) -> float:
        u %= 1.0
        return math.sin(math.pi * u / 0.5) ** 2 if u < 0.5 else 0.0
    sway = math.sin(2.0 * math.pi * t)
    q.pose("hips", (0, 2.5 * sway, 0), (0.012 * sway, 0, -0.012 * abs(sway)))
    q.pose("Torso2", (1.5 * abs(sway), -4.0 * sway, 0), (0, 0, -0.010 * abs(sway)))
    q.pose("Neck", (3.0 * abs(sway), 0, -3.0 * sway))
    q.pose("Head", (-2.0 * abs(sway), 2.0 * sway, -3.0 * sway))
    for s, ph in (("L", 0.0), ("R", 0.5)):
        k = lift(t + ph)
        q.pose("UpperArm." + s, (26.0 * k, 0, 0))
        q.pose("LowerArm." + s, (22.0 * k, 0, 0))
        q.pose("Hand." + s, (-62.0 * k, 0, 0))
        k = lift(t + ph + 0.5)
        q.pose("UpperLeg." + s, (18.0 * k, 0, 0))
        q.pose("LowerLeg." + s, (-26.0 * k, 0, 0))
        q.pose("Foot." + s, (14.0 * k, 0, 0))


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:]
    path = Path(args[0])
    import json
    rec = json.loads((path if path.is_absolute() else cc.ROOT / path).read_text(encoding="utf-8"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cc.make_material(MAT, rec["colour"], 1.0)
    b = bones()
    parts = build_body(random.Random(int(rec["seed"])))
    obj = parts.build(rec["mesh_name"], list(b))
    arm = cc.make_armature("Armature", b)
    cc.bind(obj, arm)
    cc.prepare_for_skin(obj)
    eyes = {}
    for s, x in (("l", 1.0), ("r", -1.0)):
        at = Vector((0.058 * x, 0.868, 1.105))
        e = bpy.data.objects.new("eye_" + s, None)
        bpy.context.collection.objects.link(e)
        e.parent, e.parent_type, e.parent_bone = arm, "BONE", "Head"
        bpy.context.view_layer.update()
        e.matrix_world.translation = at
        eyes["eye_" + s] = cc.to_godot(at)
    q = cc.Poser(arm, FPS)
    acts = [q.clip("Stand", int(3.5 * FPS), stand), q.clip("Step", FPS, step)]
    q.reset_all()
    cc.assign_action(arm, acts[0])
    tris = cc.triangle_count(obj)
    if tris > int(rec["budget_triangles"]):
        raise RuntimeError(f"{rec['id']} has {tris} triangles, budget {rec['budget_triangles']}")
    lo, hi = cc.mesh_bounds_world(obj)
    out = cc.OUT_DIR / (rec["id"] + ".glb")
    cc.export_glb(out)
    cc.write_json(out.with_suffix(".json"), {"id": rec["id"], "triangles": tris, "bones": list(b), "clips": {"Stand": "loop, 3.5 s", "Step": "loop, 1 s"}, "eyes_godot": eyes,
                                             "size_m": [round(c, 3) for c in hi - lo], "low_m": round(lo.z, 4), "faces": "Godot -Z", "material_slots": [MAT]})
    cc.log(f"{rec['id']}: tris={tris} size={[round(c, 2) for c in hi - lo]} low={lo.z:.3f}")


if __name__ == "__main__":
    main()
