"""Held items (art-direction.md 8; implementation-plan M0-14). Run through the forge:

    python tools/gd.py forge tools/forge/forge_held.py content_src/models/held          (every recipe in the folder)
    python tools/gd.py forge tools/forge/forge_held.py content_src/models/held/relic.json

Recipe kinds:
  sculpt   a builder of held_sculpt.py, with a kit material per face.
  made     a deterministic scripted build (route 2) from `builder` and `params`.
The weapons, the torch and the buckler are forged in tools/forge/weapons, the lantern in tools/forge/lantern.
Writes assets/forged/held/<id>.glb and <id>.json (triangles, bounds, markers, length against the AD 8 target).
Blender 5.3. Origin of every item is at the main grip; its tip up (+Y in Godot).
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import held_sculpt as hs  # noqa: E402

fc.TEX_SIZE = 256                  # a held item is 0.1 to 1.7 m: 256 px per half metre tile is enough


# ------------------------------------------------------------------------------------------------ sculpt (P3-I)
# Flat glTF fallback colours of the sculpted items' material classes (class -> colour, roughness, metallic, emission, double sided). The game replaces
# every one of these by a kit shader material (FpRig.MATERIALS), whose textures are the CC0 tex_* sets; the flat colour only matters outside the game.
SCULPT_FLAT = {
    "forged": ("#26242A", 0.62, 0.70, None, False), "timber": ("#6B5136", 0.80, 0.0, None, False),
}


_orig_material = fc.material


def sculpt_material(cls: str) -> bpy.types.Material:
    if cls in SCULPT_FLAT:
        fc.FLAT[cls] = SCULPT_FLAT[cls]
        return fc.flat_material(cls)
    return _orig_material(cls)


def build_sculpt(rec: dict) -> dict:
    fc.material = sculpt_material                         # set_materials looks it up by name at call time
    fc._painted_cache.clear()
    builder = hs.BUILDERS[rec["builder"]]
    sc, markers = builder(rec.get("params", {}))
    obj, per_poly = sc.to_object(rec["id"])
    fc.set_materials(obj, per_poly)
    fc.box_uv(obj)
    fc.material = _orig_material
    mk = {k: Vector((v.x, -v.z, v.y)) for k, v in markers.items()}   # Godot -> Blender for finish_item
    rep = {"kind": "made", "builder": "held_sculpt." + rec["builder"], "ad_row": rec["ad_row"], "budget_triangles": rec["budget_triangles"],
           "source": rec.get("source", "made: Blender script tools/forge/held_sculpt.py (CC0, no third-party geometry)")}
    return finish(obj, rec, mk, rep)


def finish(obj: bpy.types.Object, rec: dict, markers: dict, rep: dict) -> dict:
    obj.name = rec["id"]
    out = fc.finish_item(obj, fc.HELD_OUT, rec["id"], markers, rep)
    target = rec.get("target_length_m")
    if target:
        err = (out["length_m"] - target) / target * 100.0
        out["target_length_m"] = target
        out["length_error_pct"] = round(err, 2)
        out["tolerance_pct"] = 3.0
        out["length_ok"] = abs(err) <= 3.0
        fc.write_report(fc.HELD_OUT / (rec["id"] + ".json"), out)
        fc.log(f"{rec['id']}: target {target} m, error {err:+.2f}%")
    return out


# --------------------------------------------------------------------------------------------- made items

def build_garlic_braid(p: dict) -> tuple[fc.Builder, dict]:
    """A plaited stem with bulbs, hung from a loop. Z up, loop at the top; grip at the loop."""
    b = fc.Builder()
    n = int(p["bulbs"])
    top = float(p["length"])
    step = (top - 0.12) / n
    b.cylinder("cloth", 0.006, 0.006, top, (0, 0, top / 2), segments=4, caps=False)            # twine / dried stem
    for i in range(n):
        z = top - 0.09 - i * step
        side = 1.0 if i % 2 == 0 else -1.0
        r = p["bulb_radius"] * (1.0 - 0.03 * i)
        b.sphere("garlic", r, (side * r * 0.6, 0.0, z), segments=6, rings=4, squash=(1.0, 1.0, 0.85))
        b.cylinder("garlic", 0.0035, 0.0035, r * 0.9, (side * r * 0.6, 0.0, z + r * 0.95), segments=4, caps=False)  # neck
    for i in range(2):                                                                         # dry stalks above the knot
        a = math.pi * i
        b.cylinder("herb_dry", 0.002, 0.005, 0.06, (0.01 * math.cos(a), 0.0, top + 0.012), segments=3, caps=False)
    b.box("cloth", (0.05, 0.006, 0.006), (0, 0, top + 0.045))                                   # hanging loop
    b.box("cloth", (0.006, 0.006, 0.04), (0.025, 0, top + 0.025))
    return b, {"grip_main": Vector((0, 0, top + 0.03))}


def build_relic(p: dict) -> tuple[fc.Builder, dict]:
    """A small reliquary: a foot, a gabled casket with bands and a little cross on the ridge. Z up, grip at the waist."""
    b = fc.Builder()
    w, d, h = p["width"], p["depth"], p["height"]
    b.box("pewter", (w * 1.12, d * 1.18, 0.012), (0, 0, 0.006))                      # foot plate
    b.box("pewter", (w * 0.85, d * 0.95, 0.014), (0, 0, 0.019))
    b.box("rust", (w, d, h), (0, 0, 0.026 + h / 2))                                  # casket body
    zr = 0.026 + h
    gable = [(-w / 2 - 0.004, 0.0), (w / 2 + 0.004, 0.0), (w / 2 - 0.006, p["roof"]), (-w / 2 + 0.006, p["roof"])]
    b.poly_prism("pewter", gable, d + 0.008, plane="xz", pos=(0, 0, zr))             # gabled lid
    for sx in (-1, 1):                                                               # two bands round the casket
        b.box("pewter", (0.008, d + 0.01, h + 0.004), (sx * w * 0.3, 0, 0.026 + h / 2))
    b.box("stain", (w * 0.45, 0.003, h * 0.42), (0, d / 2 + 0.0015, 0.026 + h * 0.5))   # window of the saint
    b.box("pewter", (0.008, 0.008, 0.044), (0, 0, zr + p["roof"] + 0.022))           # cross on the ridge
    b.box("pewter", (0.028, 0.008, 0.008), (0, 0, zr + p["roof"] + 0.03))
    return b, {"grip_main": Vector((0, 0, 0.026 + h * 0.5))}


def build_bandage_roll(p: dict) -> tuple[fc.Builder, dict]:
    """A roll of cloth on its side (axis along X), a loose tail, a stained turn. Origin at the centre of the roll."""
    b = fc.Builder()
    r, wd = p["radius"], p["width"]
    b.cylinder("bandage", r, r, wd, (0, 0, 0), axis="x", segments=28)
    b.cylinder("stain", r * 1.015, r * 1.015, wd * 0.18, (wd * 0.28, 0, 0), axis="x", segments=28)
    b.cylinder("cloth", r * 0.28, r * 0.28, wd * 1.02, (0, 0, 0), axis="x", segments=12)   # rolled-up core shows at the ends
    t = p["tail"]
    b.quad("bandage", (-wd / 2, -r, 0.0), (wd / 2, -r, 0.0), (wd / 2, -r - t * 0.7, -r * 0.85), (-wd / 2, -r - t * 0.7, -r * 0.85))
    b.quad("bandage", (-wd / 2, -r - t * 0.7, -r * 0.85), (wd / 2, -r - t * 0.7, -r * 0.85), (wd / 2, -r - t, -r * 0.93), (-wd / 2, -r - t, -r * 0.93))
    return b, {"grip_main": Vector((0, 0, 0))}


def build_watchman_staff(p: dict) -> tuple[fc.Builder, dict]:
    """A 1.7 m ash staff: iron-shod foot, a collar, an iron head with a hook for the lantern. Z up, foot at z=0."""
    b = fc.Builder()
    L = p["length"]
    b.cylinder("timber", 0.016, 0.018, L - 0.1, (0, 0, (L - 0.1) / 2 + 0.05), segments=8)      # shaft
    b.cylinder("iron", 0.012, 0.019, 0.06, (0, 0, 0.03), segments=8)                            # ferrule
    b.cylinder("iron", 0.021, 0.021, 0.025, (0, 0, L - 0.16), segments=8)                       # collar
    b.cylinder("iron", 0.021, 0.016, 0.07, (0, 0, L - 0.095), segments=8)                       # socket
    b.cylinder("iron", 0.0, 0.016, 0.045, (0, 0, L - 0.035), segments=8)                        # tip (a short spike)
    hook_z = L - 0.19
    b.box("iron", (0.012, 0.012, 0.16), (0.075, 0, hook_z + 0.03), (0, 0, 0))                  # hook arm out to +X
    b.box("iron", (0.1, 0.012, 0.012), (0.03, 0, hook_z - 0.05))
    b.box("iron", (0.012, 0.012, 0.07), (0.075, 0, hook_z + 0.1), (0, 0.5, 0))
    b.box("rust", (0.022, 0.022, 0.1), (0, 0, p["grip_z"]), (0, 0, 0))                          # leather-bound grip band (worn)
    return b, {"grip_main": Vector((0, 0, p["grip_z"])), "grip_off": Vector((0, 0, p["grip_z"] + p["off_dz"]))}


def build_hand_bell(p: dict) -> tuple[fc.Builder, dict]:
    """A watchman's hand bell: 0.12 m from the top of the handle to the lip. Z up; grip at the handle."""
    b = fc.Builder()
    H = p["height"]
    lip = 0.0
    prof = [(p["lip_radius"], lip), (p["lip_radius"] * 0.9, 0.012), (p["lip_radius"] * 0.72, 0.034),
            (p["lip_radius"] * 0.5, 0.058), (p["lip_radius"] * 0.34, 0.072), (0.0, 0.074)]
    b.lathe("pewter", prof, segments=10, pos=(0, 0, 0.0))
    b.lathe("pewter", [(p["lip_radius"] * 0.9 - 0.004, 0.0), (p["lip_radius"] * 0.72 - 0.004, 0.034), (0.0, 0.07)],
            segments=10, pos=(0, 0, 0.0))                                                       # inner wall (hollow)
    b.sphere("iron", 0.011, (0, 0, 0.012), segments=6, rings=4)                                 # clapper
    b.cylinder("iron", 0.0025, 0.0025, 0.05, (0, 0, 0.04), segments=4)                          # clapper rod
    b.cylinder("timber", 0.011, 0.014, H - 0.074, (0, 0, 0.074 + (H - 0.074) / 2), segments=8)  # turned handle
    return b, {"grip_main": Vector((0, 0, 0.074 + (H - 0.074) * 0.5))}


BUILDERS = {"garlic_braid": build_garlic_braid, "relic": build_relic, "bandage_roll": build_bandage_roll,
            "watchman_staff": build_watchman_staff, "hand_bell": build_hand_bell}


def build_made(rec: dict) -> dict:
    b, markers = BUILDERS[rec["builder"]](rec["params"])
    obj = b.to_object(rec["id"])
    origin = markers["grip_main"].copy()
    fc.mesh_transform(obj, Matrix.Translation(-origin))
    markers = {k: v - origin for k, v in markers.items()}
    rep = {"kind": "made", "builder": rec["builder"], "params": rec["params"], "ad_row": rec["ad_row"],
           "budget_triangles": rec["budget_triangles"]}
    return finish(obj, rec, markers, rep)


def main() -> None:
    args = fc.recipe_args()
    if not args:
        raise SystemExit("usage: forge_held.py <recipe.json | folder>")
    target = Path(args[0])
    if not target.is_absolute():
        target = fc.ROOT / target
    recipes = sorted(target.glob("*.json")) if target.is_dir() else [target]
    for path in recipes:
        rec = fc.load_json(path)
        fc.reset_scene()
        fc.log("recipe " + path.name)
        if rec["kind"] == "sculpt":
            build_sculpt(rec)
        else:
            build_made(rec)
    fc.log("done recipes=%d" % len(recipes))


main()
