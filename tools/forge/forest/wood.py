"""What lies in the forest: two fallen trunks, a rotten stump, a heap of dead branches and single ones, made light from scans.

    python3 tools/forge/forest/wood.py [--shapes]          (needs bpy, numpy, Pillow; about 3 minutes; --shapes leaves the pictures as they are)

Fetches the Poly Haven scans (CC0) into the cache of tools/forge/props/scans.py, takes most of their triangles away, bakes what the
scans show of bark, cracks and moss onto the light shapes and writes assets/forged/textures/tex_forest_wood and assets/forged/nature/forest-*.glb.
All share that one sheet and the material mat_forest_wood. Lengths in metres; X along a trunk, its thick end first; Z up here, Y up in the glb.
"""
import json
import math
import os
import struct
import sys

import bpy
import bmesh          # only there once bpy is
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../props"))
import scans  # noqa: E402
from pieces import rounded, skin, weld  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "../../.."))
SHEET = os.path.join(ROOT, "assets/forged/textures/tex_forest_wood")
NATURE = os.path.join(ROOT, "assets/forged/nature")
SIZE = 2048
MATERIAL = "mat_forest_wood"
# piece: scan, part of it, triangles kept, share of the sheet beside the others, tone, colour kept
PIECES = {
    "trunk_a": ("dead_tree_trunk", None, 1500, 0.8, 0.62, 0.55),
    "trunk_b": ("dead_tree_trunk_02", None, 2200, 0.62, 0.62, 0.5),
    "stump": ("tree_stump_01", None, 1700, 0.8, 0.6, 0.6),
    "branch_a": ("dry_branches_medium_01", "_a", 420, 1.0, 0.62, 0.5),
    "branch_b": ("dry_branches_medium_01", "_b", 260, 1.0, 0.62, 0.5),
    "branch_c": ("dry_branches_medium_01", "_c", 240, 1.0, 0.62, 0.5),
}
REACH = {"trunk_a": 0.03, "trunk_b": 0.05, "stump": 0.05}      # how far the bake looks from the light shape for the scan


def take(name):
    """The scan of a piece, its middle at the origin and its foot at 0; a trunk or branch lies along X."""
    source, part, _, _, tone, keep = PIECES[name]
    home = os.path.join(scans.CACHE, "models", source)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(home, source + ".gltf"))
    new = [o for o in bpy.data.objects if o not in before]
    for o in [o for o in new if o.type != "MESH" or (part and not o.name.split(".")[0].endswith(part))]:
        bpy.data.objects.remove(o)
    o = next(o for o in bpy.data.objects if o not in before)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.name = name + " scan"
    o.data.materials.clear()
    o.data.materials.append(skin(name, os.path.join(home, "textures"), tone, keep))
    o.data.uv_layers[0].name = "src"
    p = np.array([v.co for v in o.data.vertices])
    if name != "stump":
        flat = p[:, :2] - p[:, :2].mean(0)
        way = np.linalg.svd(flat[:: max(1, len(flat) // 4000)], full_matrices=False)[2][0]
        turn = np.array([[way[0], way[1]], [-way[1], way[0]]])
        p[:, :2] = flat @ turn.T
        ends = [np.ptp(p[np.argsort(p[:, 0])[side], 1:], axis=0).sum() for side in (slice(0, len(p) // 10), slice(-(len(p) // 10), None))]
        if ends[0] < ends[1]:
            p[:, :2] *= -1
    lo, hi = p.min(0), p.max(0)
    p -= ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2])
    o.data.vertices.foreach_set("co", p.ravel())
    if name == "stump":
        cut(o)
    return o


def cut(o, wide=0.60):
    """Leaves only the wood and a skirt of the ground round it, whose rim goes into the soil."""
    p = np.array([v.co for v in o.data.vertices])
    heart = np.median(p[p[:, 2] > 0.75 * p[:, 2].max(), :2], axis=0)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if math.hypot(v.co.x - heart[0], v.co.y - heart[1]) > wide], context="VERTS")
    for v in bm.verts:
        r = math.hypot(v.co.x - heart[0], v.co.y - heart[1])
        v.co.x -= heart[0]
        v.co.y -= heart[1]
        v.co.z -= 0.16 * max(0.0, (r - 0.36) / (wide - 0.36)) ** 1.6
    bm.to_mesh(o.data)
    bm.free()


def lighten(scan, name):
    """A copy with few triangles and places of its own on the sheet."""
    o = scan.copy()
    o.data = scan.data.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    o.data.uv_layers.remove(o.data.uv_layers["src"])
    for a in [a.name for a in o.data.color_attributes]:
        o.data.color_attributes.remove(o.data.color_attributes[a])
    weld(o, 1e-4)
    less = o.modifiers.new("light", "DECIMATE")
    less.ratio = PIECES[name][2] / len(o.data.polygons)
    less.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="light")
    o.data.shade_smooth()
    o.data.uv_layers.new(name="sheet")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(72), island_margin=0.0, area_weight=0.4, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(o.data.loops) * 2, "f4")
    o.data.uv_layers["sheet"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    a = uv.reshape(-1, 3, 2)
    d, e = a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]
    flat = 0.5 * np.abs(d[:, 0] * e[:, 1] - d[:, 1] * e[:, 0]).sum()
    solid = sum(f.area for f in o.data.polygons)
    o.data.uv_layers["sheet"].data.foreach_set("uv", (uv * math.sqrt(solid / flat) * PIECES[name][3] + 40.0 * list(PIECES).index(name)).ravel())
    print("%s: %d triangles of %d, %.2f m2" % (name, len(o.data.polygons), len(scan.data.polygons), solid), flush=True)
    return o


def pack(lights):
    bpy.ops.object.select_all(action="DESELECT")
    for o in lights:
        o.select_set(True)
    bpy.context.view_layer.objects.active = lights[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=0.0014, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(pairs):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 4
    scene.cycles.use_denoising = False
    blank = bpy.data.materials.new("blank")
    blank.use_nodes = True
    target = blank.node_tree.nodes.new("ShaderNodeTexImage")
    blank.node_tree.nodes.active = target
    for _, light in pairs:
        light.data.materials.clear()
        light.data.materials.append(blank)
    out = {}
    for what in ("albedo", "arm", "normal"):
        image = bpy.data.images.new(what, SIZE, SIZE, alpha=False)
        image.colorspace_settings.name = "sRGB" if what == "albedo" else "Non-Color"
        target.image = image
        for k, (scan, light) in enumerate(pairs):
            tree = scan.data.materials[0].node_tree
            tree.links.new(tree.nodes[what].outputs[0], tree.nodes["out"].inputs["Surface"])
            for other, own in pairs:
                other.hide_render = other is not scan
                own.hide_render = own is not light
            bpy.ops.object.select_all(action="DESELECT")
            scan.select_set(True)
            light.select_set(True)
            bpy.context.view_layer.objects.active = light
            reach = REACH.get(light.name, 0.012)
            bpy.ops.object.bake(type="NORMAL" if what == "normal" else "EMIT", use_selected_to_active=True, cage_extrusion=reach, max_ray_distance=reach * 3, margin=8, use_clear=k == 0)
        a = np.empty(SIZE * SIZE * 4, "f4")
        image.pixels.foreach_get(a)
        out[what] = (np.clip(a.reshape(SIZE, SIZE, 4)[::-1, :, :3], 0, 1) * 255 + 0.5).astype("u1")
        print("baked", what, flush=True)
    os.makedirs(SHEET, exist_ok=True)
    Image.fromarray(out["albedo"]).save(os.path.join(SHEET, "albedo.webp"), quality=93, method=6)
    Image.fromarray(out["normal"]).save(os.path.join(SHEET, "normal.webp"), quality=94, method=6)
    half = (SIZE // 2, SIZE // 2)
    for k, name in enumerate(("ao", "roughness")):
        Image.fromarray(out["arm"][..., k]).resize(half, Image.BOX).save(os.path.join(SHEET, name + ".png"))


def corners(o):
    """A light piece as arrays, three corners a triangle: places, normals, places on the sheet; Y up."""
    mesh = o.data
    n = len(mesh.loops)
    at, vert, uv = np.empty(len(mesh.vertices) * 3, "f4"), np.empty(n, "i4"), np.empty(n * 2, "f4")
    mesh.vertices.foreach_get("co", at)
    mesh.loops.foreach_get("vertex_index", vert)
    mesh.uv_layers["sheet"].data.foreach_get("uv", uv)
    at = at.reshape(-1, 3)
    p = np.stack([at[:, 0], at[:, 2], -at[:, 1]], 1)[vert]
    uv = uv.reshape(-1, 2).copy()
    uv[:, 1] = 1 - uv[:, 1]
    return p, rounded(p, vert, 80.0), uv


def turned(piece, yaw=0.0, pitch=0.0, roll=0.0, size=1.0, at=(0, 0, 0)):
    p, q, uv = piece
    cy, sy, cp, sp, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll)
    m = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[cp, -sp, 0], [sp, cp, 0], [0, 0, 1]]) @ np.array([[1, 0, 0], [0, cr, -sr], [0, sr, cr]])
    return (p * size) @ m.T + np.array(at), q @ m.T, uv


def heap(pieces, seed, many, wide, sizes):
    """Dead branches thrown on each other: each lies on what is there already."""
    rng = np.random.default_rng(seed)
    out, floor = [], np.zeros((24, 24))
    for k in range(many):
        piece = pieces[["branch_a", "branch_b", "branch_c"][rng.choice(3, p=[0.55, 0.3, 0.15])]]
        x, z = rng.normal(0, wide, 2)
        p, q, uv = turned(piece, rng.uniform(0, math.tau), rng.normal(0.04, 0.10), rng.uniform(0, math.tau), rng.uniform(*sizes))
        p = p - np.array([0, p[:, 1].min(), 0]) + np.array([x, 0, z])
        i = np.clip(((p[:, [0, 2]] / 2.6 + 0.5) * 24).astype(int), 0, 23)
        lift = max(0.0, np.percentile(floor[i[:, 0], i[:, 1]] - p[:, 1], 88)) * 0.75 - 0.02
        p[:, 1] += lift
        np.maximum.at(floor, (i[:, 0], i[:, 1]), p[:, 1])
        out.append((p, q, uv))
    return joined(out)


def joined(parts):
    return tuple(np.concatenate([part[k] for part in parts]) for k in range(3))


def things(pieces):
    """What the game shows. A trunk lies a hand deep in the soil, with stubs and thrown-off branches about it."""
    a, b = pieces["trunk_a"], pieces["trunk_b"]
    long_a = joined([turned(a, size=1.32, at=(0, -0.05, 0)), turned(pieces["branch_a"], 0.9, 0.55, 0.4, 0.8, (0.35, 0.18, -0.25)),
                     turned(pieces["branch_c"], 2.3, 0.7, 0.0, 0.7, (-0.6, 0.22, 0.12)), turned(pieces["branch_b"], 0.35, 0.0, 1.0, 1.1, (0.6, 0.0, 0.62))])
    long_b = joined([turned(b, size=0.98, at=(0, -0.12, 0)), turned(pieces["branch_b"], -0.7, 0.05, 2.0, 1.0, (-0.8, 0.0, -0.75))])
    return {"forest-log-1": long_a, "forest-log-2": long_b, "forest-stump": turned(pieces["stump"], size=1.0, at=(0, -0.05, 0)),
            "forest-branches-1": heap(pieces, 3, 8, 0.36, (0.8, 1.35)), "forest-branches-2": heap(pieces, 8, 6, 0.5, (0.9, 1.5))}


def write(name, thing):
    p, q, uv = thing
    keys = np.concatenate([np.round(p * 1e4), np.round(q * 200), np.round(uv * 1e5)], 1).astype(np.int64)
    _, first, index = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    index = index.reshape(-1)
    blob, views, accs = bytearray(), [], []
    arrays = (("POSITION", p[first].astype("<f4"), "VEC3"), ("NORMAL", q[first].astype("<f4"), "VEC3"), ("TEXCOORD_0", uv[first].astype("<f4"), "VEC2"),
              (None, index.astype("<u4" if len(first) > 65535 else "<u2"), "SCALAR"))
    for key, data, kind in arrays:
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": 34962 if key else 34963})
        acc = {"bufferView": len(views) - 1, "componentType": {"f": 5126, "u": 5123 if data.itemsize == 2 else 5125}[data.dtype.kind], "count": len(data), "type": kind}
        if key == "POSITION":
            acc.update(min=data.min(0).tolist(), max=data.max(0).tolist())
        accs.append(acc)
        blob.extend(data.tobytes())
    while len(blob) % 4:
        blob.append(0)
    doc = {"asset": {"version": "2.0", "generator": "tools/forge/forest/wood.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
           "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
           "materials": [{"name": MATERIAL}], "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    with open(os.path.join(NATURE, name + ".glb"), "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    print("%s: %d triangles, %s m, %d kB" % (name, len(p) // 3, np.round(np.ptp(p, axis=0), 2), len(blob) // 1024), flush=True)


def main():
    for source in sorted({v[0] for v in PIECES.values()}):
        scans.model(source)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pairs = []
    for name in PIECES:
        scan = take(name)
        pairs.append((scan, lighten(scan, name)))
    pack([light for _, light in pairs])
    if "--shapes" not in sys.argv:
        bake(pairs)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(scans.CACHE, "forest_wood.blend"))
    pieces = {light.name: corners(light) for _, light in pairs}
    for name, thing in things(pieces).items():
        write(name, thing)


if __name__ == "__main__":
    main()
