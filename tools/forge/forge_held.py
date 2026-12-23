"""Held items (art-direction.md 8; implementation-plan M0-14). Run through the forge:

    python tools/gd.py forge tools/forge/forge_held.py content_src/models/held          (every recipe in the folder)
    python tools/gd.py forge tools/forge/forge_held.py content_src/models/held/knife.json

Recipe kinds:
  library  imports one library .glb, applies the AD 8 scale (the only place it is applied), re-materials the faces
           with the painted sets, rotates, moves the origin to `grip_main`, adds the marker empties, exports.
  made     a deterministic scripted build (route 2) from `builder` and `params`.
Writes assets/forged/held/<id>.glb and <id>.json (triangles, bounds, markers, length against the AD 8 target).
Blender 5.3. Origin of every item is at the main grip; blade/tip up (+Y in Godot), crossbow and shield face -Z.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import held_sculpt as hs  # noqa: E402

fc.TEX_SIZE = 256                  # a held item is 0.1 to 1.7 m: 256 px per half metre tile is enough


# ------------------------------------------------------------------------------------- face classification

def classify_by_material(obj: bpy.types.Object, rules: list[list[str]], default: str) -> list[str]:
    names = [s.material.name.lower() if s.material else "" for s in obj.material_slots]
    out = []
    for poly in obj.data.polygons:
        n = names[poly.material_index]
        cls = default
        for key, c in rules:
            if key in n:
                cls = c
                break
        out.append(cls)
    return out


def classify_by_palette(obj: bpy.types.Object, table: dict[str, str], default: str) -> list[str]:
    """Samples the (single) base-colour texture at each face's UV centre; key = RGB in 32-steps, e.g. '128,96,64'."""
    mat = obj.material_slots[0].material
    tex = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE").image
    w, h = tex.size
    px = np.empty(w * h * 4, dtype=np.float32)
    tex.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    uv = obj.data.uv_layers.active.data
    out = []
    for poly in obj.data.polygons:
        u = sum(uv[li].uv[0] for li in poly.loop_indices) / len(poly.loop_indices)
        v = sum(uv[li].uv[1] for li in poly.loop_indices) / len(poly.loop_indices)
        c = px[min(h - 1, max(0, int(v * h))), min(w - 1, max(0, int(u * w)))][:3]
        key = ",".join(str(int(x * 255) // 32 * 32) for x in c)
        out.append(table.get(key, default))
    return out


# ------------------------------------------------------------------------------------------------ sculpt (P3-I)
# Flat glTF fallback colours of the sculpted weapons' material classes (class -> colour, roughness, metallic, emission, double sided). The game replaces
# every one of these by a kit shader material (FpRig.MATERIALS), whose textures are the CC0 tex_* sets; the flat colour only matters outside the game.
SCULPT_FLAT = {
    "blade": ("#5F6368", 0.45, 0.85, None, False), "forged": ("#26242A", 0.62, 0.70, None, False), "ash": ("#A29478", 0.75, 0.0, None, False),
    "leather": ("#4A2F1C", 0.70, 0.0, None, False), "horn": ("#3A2C1E", 0.40, 0.0, None, False), "tow": ("#5A4A36", 0.95, 0.0, None, False),
    "pane": ("#C98A3C", 0.30, 0.0, ("#C98A3C", 0.8), True), "timber": ("#6B5136", 0.80, 0.0, None, False), "rust": ("#6B3E22", 0.85, 0.5, None, False),
}


_orig_material = fc.material


def sculpt_material(cls: str) -> bpy.types.Material:
    if cls in SCULPT_FLAT:
        fc.FLAT[cls] = SCULPT_FLAT[cls]
        return fc.flat_material(cls)
    return _orig_material(cls)


def split_class(obj: bpy.types.Object, cls: str, node_name: str) -> bpy.types.Object:
    """Moves every face of material held_<cls> into a second mesh object `node_name`; returns the object that keeps the rest."""
    idx = [i for i, m in enumerate(obj.data.materials) if m.name == "held_" + cls]
    other = obj.copy()
    other.data = obj.data.copy()
    other.name = node_name
    bpy.context.scene.collection.objects.link(other)
    for ob, keep_cls in ((obj, False), (other, True)):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        kill = [f for f in bm.faces if (f.material_index in idx) != keep_cls]
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
    return obj


def build_sculpt(rec: dict) -> dict:
    fc.material = sculpt_material                         # set_materials looks it up by name at call time
    fc._painted_cache.clear()
    builder = hs.BUILDERS[rec["builder"]]
    sc, markers = builder(rec.get("params", {}))
    obj, per_poly = sc.to_object(rec["id"])
    fc.set_materials(obj, per_poly)
    fc.box_uv(obj)
    fc.material = _orig_material
    if rec.get("split_class"):                   # a class that becomes its own node (the lantern's horn panes: the game puts it on a render layer of its own)
        obj = split_class(obj, rec["split_class"], rec.get("split_name", "Panes"))
    mk = {k: Vector((v.x, -v.z, v.y)) for k, v in markers.items()}   # Godot -> Blender for finish_item
    rep = {"kind": "made", "builder": "held_sculpt." + rec["builder"], "ad_row": rec["ad_row"], "budget_triangles": rec["budget_triangles"],
           "source": rec.get("source", "made: Blender script tools/forge/held_sculpt.py (CC0, no third-party geometry)")}
    if "flame" in markers and rec["id"] == "torch":
        rep["length_excludes_flame_mesh"] = True
        lo, hi = fc.bounds(obj)
        rep["body_length_m"] = round(float(max(hi[i] - lo[i] for i in range(3))), 4)
    return finish(obj, rec, mk, rep)


# ------------------------------------------------------------------------------------------------ library

def build_library(rec: dict) -> dict:
    pack, name = rec["source"].split("/")
    path = next(fc.LIB_DIR.glob(f"{pack}/models/*/{pack}/*_{name}_unrigged.glb"))
    obj = fc.import_glb(path)
    lo, hi = fc.bounds(obj)
    src_dims = [round(hi[i] - lo[i], 4) for i in range(3)]
    cls_rules = rec["classes"]
    if "palette" in cls_rules:
        per_poly = classify_by_palette(obj, cls_rules["palette"], cls_rules["default"])
    else:
        per_poly = classify_by_material(obj, cls_rules["by_material"], cls_rules["default"])
    if rec.get("drop_polys"):                                     # e.g. the wall bracket of a sconce-style torch
        per_poly = drop_polys(obj, per_poly, rec["drop_polys"]["axis"], rec["drop_polys"]["above"], rec["drop_polys"].get("whole_parts", False))
    s = float(rec["scale"])
    flame_top = slice_point(obj, rec.get("axis", 2), 0.97) if rec.get("flame_mesh") else None   # head of a torch, source units
    rot = Matrix.Identity(4)
    for axis, deg in rec.get("rotate", []):
        rot = Matrix.Rotation(math.radians(deg), 4, axis) @ rot
    xf = rot @ Matrix.Scale(s, 4)
    fc.mesh_transform(obj, xf)
    markers = {}
    for key, frac in rec.get("grip_slice", {}).items():          # {"grip_main": 0.2, ...}: fraction along the long axis
        markers[key] = xf @ slice_point(obj, rec.get("axis", 2), frac)
    for key in ("grip_main", "grip_off", "flame"):
        if rec.get(key) is not None:
            markers[key] = xf @ Vector(rec[key])
    if rec.get("bar_grip"):                                      # P3-V: a grip bar made here, in the middle of the back of a shield, at the grip marker
        bar, bar_cls = hs.shield_bar(**rec["bar_grip"]).to_object(rec["id"] + "_bar")
        bar.data.transform(Matrix.Translation(markers["grip_main"]))
        obj, per_poly = join_parts(obj, per_poly, bar, bar_cls)
    if rec.get("back"):                                          # P3-X: boards and a strap on the back of a shield, and its boss
        per_poly = open_back(obj, per_poly, markers["grip_main"], *rec["open_back"])
        back, back_cls = hs.shield_back(**rec["back"]).to_object(rec["id"] + "_back")
        back.data.transform(Matrix.Translation(markers["grip_main"]))
        obj, per_poly = join_parts(obj, per_poly, back, back_cls)
    extra = rec.get("flame_mesh")
    if "leather" in per_poly:                                    # the painted sets have no leather: a flat fallback, the game's kit material replaces it
        fc.material = lambda cls: sculpt_material(cls) if cls == "leather" else _orig_material(cls)
    fc.set_materials(obj, per_poly)
    fc.material = _orig_material
    if extra:
        lo2, hi2 = fc.bounds(obj)
        body_length = round(max(hi2[i] - lo2[i] for i in range(3)), 4)          # the AD length is the item without its flame
        fp = xf @ flame_top
        pos = Vector((fp.x, fp.y, hi2.z - extra["height"] * s * 0.55))
        if not extra.get("no_geometry"):          # M2-U: the torch flame is particles (scenes/props/held/torch_flame.gd), only the marker stays
            obj = add_flame(obj, pos, extra["radius"] * s, extra["height"] * s)
        markers["flame"] = pos + Vector((0, 0, extra["height"] * s * 0.45))
    fc.box_uv(obj)
    origin = markers["grip_main"].copy()
    fc.mesh_transform(obj, Matrix.Translation(-origin))
    markers = {k: v - origin for k, v in markers.items()}
    rep = {"kind": "library", "source": f"{pack}/{name}", "scale": s, "source_dims": src_dims,
           "ad_row": rec["ad_row"], "budget_triangles": rec.get("budget_triangles")}
    if extra:
        rep["length_excludes_flame_mesh"] = True
        rep["body_length_m"] = body_length
    return finish(obj, rec, markers, rep)


def open_back(obj: bpy.types.Object, per_poly: list[str], grip: Vector, radius: float, near: float, far: float) -> list[str]:
    """Takes out the iron faces that look back at the hand within `radius` of the grip's axis, `near` to `far` in front of the grip."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    kill = [f for f, c in zip(bm.faces, per_poly) if c == "iron" and f.normal.y < -0.9
            and all(math.hypot(v.co.x - grip.x, v.co.z - grip.z) < radius and near < v.co.y - grip.y < far for v in f.verts)]
    gone = {f.index for f in kill}
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    return [c for i, c in enumerate(per_poly) if i not in gone]


def join_parts(a: bpy.types.Object, a_cls: list[str], b: bpy.types.Object, b_cls: list[str]) -> tuple[bpy.types.Object, list[str]]:
    """Object b added to a (its polygons come after a's)."""
    bpy.ops.object.select_all(action="DESELECT")
    a.select_set(True)
    b.select_set(True)
    bpy.context.view_layer.objects.active = a
    bpy.ops.object.join()
    return a, a_cls + b_cls


def drop_polys(obj: bpy.types.Object, per_poly: list[str], axis: int, above: float, whole_parts: bool = False) -> list[str]:
    """Deletes the polygons whose centre is above `above` on `axis` (source units); returns the filtered class list."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    kill = [f for f in bm.faces if f.calc_center_median()[axis] > above]
    if whole_parts:                                               # and everything joined to them (faces that share a corner position)
        at: dict[tuple, list] = {}
        for f in bm.faces:
            for v in f.verts:
                at.setdefault(tuple(round(c, 4) for c in v.co), []).append(f)
        seen, todo = set(kill), list(kill)
        while todo:
            for v in todo.pop().verts:
                for g in at[tuple(round(c, 4) for c in v.co)]:
                    if g not in seen:
                        seen.add(g)
                        todo.append(g)
        kill = [f for f in bm.faces if f in seen]
    gone = set(kill)
    keep = [c for f, c in zip(bm.faces, per_poly) if f not in gone]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    return keep


def slice_point(obj: bpy.types.Object, axis: int, frac: float) -> Vector:
    """Point on the long axis at `frac` of its extent; the other two coordinates are the mean of the vertices in that slice."""
    co = np.empty(len(obj.data.vertices) * 3, dtype=np.float32)
    obj.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    lo, hi = float(co[:, axis].min()), float(co[:, axis].max())
    z0 = lo + frac * (hi - lo)
    sel = co[np.abs(co[:, axis] - z0) <= 0.02 * (hi - lo)]
    if len(sel) == 0:
        sel = co
    m = sel.mean(axis=0)
    m[axis] = z0
    return Vector(m)


def add_flame(obj: bpy.types.Object, pos: Vector, radius: float, height: float) -> bpy.types.Object:
    b = fc.Builder()
    b.lathe("flame", [(0.0, 0.0), (radius * 0.9, height * 0.18), (radius, height * 0.4), (radius * 0.55, height * 0.75),
                      (0.0, height)], segments=5, pos=tuple(pos))
    flame = b.to_object("flame")
    bpy.ops.object.select_all(action="DESELECT")
    flame.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def finish(obj: bpy.types.Object, rec: dict, markers: dict, rep: dict) -> dict:
    obj.name = rec["id"]
    out = fc.finish_item(obj, fc.HELD_OUT, rec["id"], markers, rep)
    target = rec.get("target_length_m")
    if target:
        if out.get("length_excludes_flame_mesh"):
            out["length_m"] = out["body_length_m"]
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


def build_self_bow(p: dict) -> tuple[fc.Builder, dict]:
    """A plain hunting self bow, 1 m stave, limbs swept back toward the archer (-Y here, +Z in Godot). Z up, grip at the origin.
    The string is not modelled: the game draws it from the markers string_top / string_bottom and moves it with the draw."""
    b = fc.Builder()
    half = p["length"] / 2.0
    sweep = p["sweep"]                       # how far the tips sit behind the grip (m)
    n = 7
    pts = []
    for i in range(n + 1):
        z = -half + 2.0 * half * i / n
        k = abs(z) / half
        pts.append((0.0, -sweep * k * k, z))
    for i in range(n):
        a, c = pts[i], pts[i + 1]
        ka, kc = abs(a[2]) / half, abs(c[2]) / half
        ra = 0.0125 - 0.0065 * min(ka, 1.0)
        rc = 0.0125 - 0.0065 * min(kc, 1.0)
        # radius1 is at the first point
        b.bar("timber", a, c, rc, segments=5, radius1=ra)
    b.cylinder("rust", 0.0185, 0.0185, 0.12, (0.0, 0.0, 0.0), axis="z", segments=6)          # leather grip wrap
    b.box("rust", (0.008, 0.05, 0.03), (0.012, 0.012, 0.045))                                # arrow shelf
    for sz in (-1, 1):                                                                       # horn nocks at the tips
        b.cylinder("iron", 0.0075, 0.0055, 0.025, (0.0, pts[0 if sz < 0 else n][1], sz * (half + 0.004)), axis="z", segments=5)
    tip_y = -sweep
    return b, {"grip_main": Vector((0, 0, 0)), "grip_off": Vector((0, tip_y, 0)),
               "string_top": Vector((0, tip_y, half)), "string_bottom": Vector((0, tip_y, -half))}


def build_arrow(p: dict) -> tuple[fc.Builder, dict]:
    """A 0.7 m arrow flying along +Y here (-Z in Godot): nock end at the origin (the fingers), head at +Y."""
    b = fc.Builder()
    L = p["length"]
    head = p["head"]
    b.cylinder("timber", 0.0035, 0.0035, L - head, (0, (L - head) / 2 + 0.01, 0), axis="y", segments=4)       # shaft
    b.cylinder("iron", 0.0, 0.0075, head, (0, L - head / 2, 0), axis="y", segments=4)                          # broadhead (tip at +Y)
    b.cylinder("rust", 0.0055, 0.0055, 0.014, (0, 0.007, 0), axis="y", segments=4)                             # horn nock
    for k in range(3):
        th = math.radians(90.0 + 120.0 * k)
        r = 0.0085
        b.box("bandage", (0.017, p["vane"], 0.0016), (r * math.cos(th), 0.03 + p["vane"] / 2, r * math.sin(th)), (0.0, -th, 0.0))
    return b, {"grip_main": Vector((0, 0.0, 0))}


BUILDERS = {"self_bow": build_self_bow, "arrow": build_arrow, "garlic_braid": build_garlic_braid, "relic": build_relic, "bandage_roll": build_bandage_roll,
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
        elif rec["kind"] == "library":
            build_library(rec)
        else:
            build_made(rec)
    fc.log("done recipes=%d" % len(recipes))


main()
