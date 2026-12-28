"""The boulders and the small stones of the woods: scanned mossy rocks made light, all on one sheet.

    python3 tools/forge/forest/rocks.py [--shapes]          (needs bpy, numpy, Pillow; about 4 minutes; --shapes leaves the pictures as they are)

Fetches the Poly Haven scans rock_moss_set_01 and _02 (CC0) as wood.py does, cuts off what lies in the ground, bakes the stone and its moss onto
the light shapes and writes assets/forged/textures/tex_forest_rock and assets/forged/nature/forest-boulder-*.glb and forest-stone-1.glb.
Metres; the origin is the middle of the foot at ground level, a boulder reaches HIDDEN below it. The recipe scales boulders by 0.9 to 2.4.
"""
import math
import os
import sys

import bpy
import bmesh          # only there once bpy is
import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wood  # noqa: E402
from wood import scans, skin  # noqa: E402

HIDDEN = 0.55                      # so much of a boulder lies in the ground on the level; on a slope the scatter lets it in further
WIDEST, HIGHEST = 0.93, 0.36       # the ground lies where a rock has this share of its greatest girth, at most so far up its height
SPREAD = 0.10                      # and below that its flanks go on outward by this much for each metre: no rock stands on a narrow foot
# piece: scan, part of it, triangles kept, longest side in metres, yaw
BOULDERS = {
    "boulder-1a": ("rock_moss_set_01", "rock01", 3000, 3.1, 0.0),
    "boulder-1b": ("rock_moss_set_02", "rock10", 2600, 2.7, 0.7),
    "boulder-2a": ("rock_moss_set_01", "rock04", 3000, 3.0, 0.0),
    "boulder-2b": ("rock_moss_set_01", "rock02", 2800, 2.9, 1.9),
    "boulder-3a": ("rock_moss_set_01", "rock05", 3000, 3.1, 0.0),
    "boulder-3b": ("rock_moss_set_02", "rock13", 2600, 2.6, 2.6),
}
STONES = {"stone-1": ("rock_moss_set_02", "rock08", 260, 0.42, 0.0)}
PIECES = {**BOULDERS, **STONES}
TONE = 0.60
MOST_TILT = math.radians(38)        # of the relief against the light shape
SLIVER_TILT = math.radians(42)
COLOUR_KEPT = {"rock_moss_set_01": 0.38, "rock_moss_set_02": 0.62}      # the first ones are of a redder stone


def one_picture(source):
    """These scans bring their roughness alone; the bake reads it from a picture that also holds occlusion and metal."""
    home = os.path.join(scans.CACHE, "models", source, "textures")
    if not any("_arm" in f for f in os.listdir(home)):
        rough = Image.open(os.path.join(home, next(f for f in os.listdir(home) if "_rough" in f))).convert("L")
        Image.merge("RGB", (Image.new("L", rough.size, 255), rough, Image.new("L", rough.size, 0))).save(os.path.join(home, source + "_arm_own.png"))


def take(name):
    """The scan of a piece, standing as it lies in the woods, without what the ground hides."""
    source, part, _, long, yaw = PIECES[name]
    home = os.path.join(scans.CACHE, "models", source)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(home, source + ".gltf"))
    new = [o for o in bpy.data.objects if o not in before]
    for o in [o for o in new if o.type != "MESH" or not o.name.split(".")[0].endswith(part)]:
        bpy.data.objects.remove(o)
    o = next(o for o in bpy.data.objects if o not in before)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.name = name + " scan"
    o.data.materials.clear()
    o.data.materials.append(skin(name, os.path.join(home, "textures"), TONE, COLOUR_KEPT[source]))
    o.data.uv_layers[0].name = "src"
    p = np.array([v.co for v in o.data.vertices])
    c, s = math.cos(yaw), math.sin(yaw)
    p[:, :2] = p[:, :2] @ np.array([[c, s], [-s, c]])
    lo, hi = p.min(0), p.max(0)
    p = (p - ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2])) * (long / max(hi - lo))
    p = bedded(p) if name in BOULDERS else p - (0, 0, 0.28 * p[:, 2].max())
    o.data.vertices.foreach_set("co", p.ravel())
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    return o


def girth(p, sides=32):
    """How far the points reach from the middle to each side, evened out over the neighbouring sides."""
    side = ((np.arctan2(p[:, 1], p[:, 0]) / (2 * np.pi)) % 1.0 * sides).astype(int) % sides
    far = np.zeros(sides)
    np.maximum.at(far, side, np.hypot(p[:, 0], p[:, 1]))
    return (np.roll(far, 1) + 2 * far + np.roll(far, -1)) / 4


def bedded(p):
    """The rock let into the ground up to where it is about widest, its flanks going on downward below that."""
    top = p[:, 2].max()
    levels = np.linspace(HIGHEST, 0.0, 19) * top
    size = [np.mean(girth(p[p[:, 2] > level]) ** 2) for level in levels]
    ground = next(level for level, now in zip(levels, size) if now >= WIDEST * size[-1])
    q = p - (0, 0, ground)
    deep = -q[:, 2].min()
    low = q[:, 2] < 0
    q[low, 2] *= max(1.0, HIDDEN / max(deep, 0.05))
    far = girth(p[p[:, 2] >= ground - 0.05])
    at = (np.arctan2(q[:, 1], q[:, 0]) / (2 * np.pi)) % 1.0 * len(far) - 0.5
    wanted = np.interp(at, np.arange(-1, len(far) + 1), np.r_[far[-1], far, far[0]]) * 0.96 - SPREAD * q[:, 2]
    now = np.hypot(q[:, 0], q[:, 1])
    grow = np.where(low & (now > 0.45 * wanted), np.maximum(1.0, wanted / np.maximum(now, 1e-3)), 1.0)
    ease = np.clip(-q[:, 2] / 0.15, 0, 1)
    q[:, :2] *= (1 + (grow - 1) * ease)[:, None]
    print("ground at %.2f of %.2f m" % (ground, top))
    return q


def bottomless(o):
    """Takes away the faces nobody can see: the underside, deep in the ground."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    gone = [f for f in bm.faces if max(v.co.z for v in f.verts) < -HIDDEN or (f.normal.z < -0.45 and max(v.co.z for v in f.verts) < -0.2)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(o.data)
    bm.free()


def calm(lights):
    """Takes the glitter out of the relief: a sliver of the light shape that lies across the scan's surface gets a normal far to the side, and
    under a pale sky it stands on the dark rock like a white shard. No relief leans over by more than MOST_TILT, and such slivers are flat."""
    path = os.path.join(wood.SHEET, "normal.webp")
    relief = np.asarray(Image.open(path).convert("RGB")).astype(np.float32) / 127.5 - 1.0
    size = relief.shape[0]
    relief[..., 2] = np.maximum(relief[..., 2], 0.0)
    side = np.hypot(relief[..., 0], relief[..., 1])
    tilt = np.arctan2(side, relief[..., 2])
    flat = Image.new("L", (size, size), 0)
    pen = ImageDraw.Draw(flat)
    slivers = 0
    for light in lights:
        uv = np.empty(len(light.data.loops) * 2, np.float32)
        light.data.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2) * (1, -1) * size + (0, size)
        for face in light.data.polygons:
            corners = uv[list(face.loop_indices)]
            (x0, y0), (x1, y1) = np.clip(corners.min(0), 0, size - 1).astype(int), np.clip(corners.max(0), 0, size - 1).astype(int)
            middle = corners.mean(0)
            inside = [np.clip((middle + (c - middle) * 0.5).astype(int), 0, size - 1) for c in corners]
            lean = np.mean([tilt[y, x] for x, y in inside] + [tilt[int(np.clip(middle[1], 0, size - 1)), int(np.clip(middle[0], 0, size - 1))]])
            if lean > SLIVER_TILT or (x1 - x0) * (y1 - y0) < 9:
                pen.polygon([tuple(c) for c in corners], fill=255, outline=255, width=3)
                slivers += 1
    keep = np.minimum(1.0, MOST_TILT / np.maximum(tilt, 1e-3)) * (np.asarray(flat) == 0)
    turn = np.tan(tilt.clip(0, 1.5) * keep) / np.maximum(side, 1e-4)
    out = np.dstack([relief[..., 0] * turn, relief[..., 1] * turn, np.ones_like(side)])
    out /= np.linalg.norm(out, axis=2, keepdims=True)
    Image.fromarray(((out + 1.0) * 127.5).round().astype(np.uint8)).save(path, quality=94, method=6)
    print("slivers made flat: %d; relief held back on %.1f %% of the sheet" % (slivers, 100 * np.mean(tilt > MOST_TILT)))


def main():
    for source in sorted({v[0] for v in PIECES.values()}):
        scans.model(source)
        one_picture(source)
    wood.PIECES = {name: (*v[:3], 0.9 if name in BOULDERS else 2.2, TONE, COLOUR_KEPT[v[0]]) for name, v in PIECES.items()}
    wood.REACH = {name: 0.06 if name in BOULDERS else 0.01 for name in PIECES}
    wood.SHEET = os.path.join(wood.ROOT, "assets/forged/textures/tex_forest_rock")
    wood.MATERIAL = "mat_forest_rock"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pairs = []
    for name in PIECES:
        scan = take(name)
        if name in BOULDERS:
            bottomless(scan)
        pairs.append((scan, wood.lighten(scan, name)))
    wood.pack([light for _, light in pairs])
    if "--shapes" not in sys.argv:
        wood.bake(pairs)
        calm([light for _, light in pairs])
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(scans.CACHE, "forest_rock.blend"))
    for _, light in pairs:
        wood.write("forest-" + light.name, wood.corners(light))


if __name__ == "__main__":
    main()
