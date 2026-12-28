"""Works out the bounced light of a room with Blender's Cycles (pip install bpy): for every point of a grid, in six
directions, what arrives there from the walls when a lamp burns, and what the sky gives through windows and doors.

python3 bake_room.py recipes/<room>.json <folder of room_geometry> <out.bin> [samples]

The recipe names the building's scene, the grid's box and cells (game axes, metres, frame of the building's root; the
box keeps inside the walls), the main flame ("hearth") and the other lamps. out.bin holds half floats, RGBA, x fastest,
then direction * cells_y + y (+x -x +y -y +z -z), then z: R hearth, G lamps, B sky, A openness. pack_room.gd turns it
into the game's resource. The lamps' own direct light is left out: the game's lamps give that.
"""
import json
import math
import os
import sys
import time

import bpy
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from stored import stored  # noqa: E402

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
LUMA = np.array([0.2126, 0.7152, 0.0722])
DIRS = np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)], float)
PROBE_R = 0.012          # half a probe square; it stands this far off its point
OPEN_M = 2.0             # openness: how far a wall still counts as near
SOLID = 0.02             # a point less open than this lies inside a wall
OUTSIDE = 0.5            # a point that sees this much sky straight above lies outside, over the roof
# What a surface gives back, linear. Textures alone say too much: soot, grime and age come from the shader.
ALBEDO = {
    "mat_inn_planks_aged": (0.085, 0.068, 0.05), "mat_planks": (0.10, 0.075, 0.05), "mat_planks_worn": (0.10, 0.075, 0.05),
    "mat_inn_wood_aged": (0.06, 0.047, 0.035), "mat_timber": (0.09, 0.07, 0.05), "mat_timber_worn": (0.09, 0.07, 0.05),
    "mat_inn_plaster": (0.30, 0.25, 0.18), "mat_plaster": (0.34, 0.31, 0.26), "mat_plaster_worn": (0.28, 0.25, 0.20),
    "mat_church_stone": (0.22, 0.20, 0.17), "mat_ruin_stone": (0.16, 0.15, 0.13), "mat_inn_hearth_stone": (0.10, 0.085, 0.07),
}
# Panes, flames and glows are no walls: light goes through them.
NO_WALL = ("glow", "flame", "lantern", "mirror", "glass")


def linear(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def texture_mean(path, known={}):
    if path not in known:
        im = Image.open(stored(os.path.join(REPO, path.replace("res://", "")))).convert("RGB").resize((256, 256), Image.BOX)
        known[path] = linear(np.asarray(im) / 255.0).reshape(-1, 3).mean(0)
    return known[path]


def colour(entry):
    if entry.get("mat") in ALBEDO:
        return ALBEDO[entry["mat"]]
    if not entry.get("albedo_tex"):
        return (0.10, 0.09, 0.08)
    c = texture_mean(entry["albedo_tex"]) * linear(np.clip(entry.get("tint") or [1, 1, 1], 0, 1))
    grey = c @ LUMA
    sat = entry.get("saturation")
    return np.clip(grey + (c - grey) * (1.0 if sat is None else sat), 0, 1)


def to_blender(v):
    return np.stack([v[..., 0], -v[..., 2], v[..., 1]], -1)


def material(name, col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    tree = m.node_tree
    tree.nodes.clear()
    diffuse = tree.nodes.new("ShaderNodeBsdfDiffuse")
    diffuse.inputs[0].default_value = (*[float(x) for x in col], 1)
    tree.links.new(diffuse.outputs[0], tree.nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return m


def build_walls(folder, recipe):
    geo = json.load(open(os.path.join(folder, "geo.json")))
    raw = open(os.path.join(folder, "geo.bin"), "rb").read()
    mats = {}
    for e in geo["surfaces"]:
        words = (e["node"] + " " + (e.get("mat") or "")).lower()
        if any(w in words for w in NO_WALL) or any(w in e["node"] for w in recipe.get("skip", [])):
            continue
        t = np.frombuffer(raw, np.float32, e["bytes"] // 4, e["at"]).reshape(-1, 3, 3)
        n = len(t)
        me = bpy.data.meshes.new(e["node"])
        me.vertices.add(3 * n)
        me.vertices.foreach_set("co", to_blender(t.reshape(-1, 3)).astype(np.float32).ravel())
        me.loops.add(3 * n)
        me.loops.foreach_set("vertex_index", np.arange(3 * n, dtype=np.int32))
        me.polygons.add(n)
        me.polygons.foreach_set("loop_start", np.arange(0, 3 * n, 3, dtype=np.int32))
        me.update()
        me.validate()
        key = e.get("mat") or e["node"]
        if key not in mats:
            mats[key] = material(key, colour(e))
        me.materials.append(mats[key])
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(e["node"], me))
    if "ground" in recipe:                       # the earth under the house: without it daylight comes in from below
        me = bpy.data.meshes.new("ground")
        me.from_pydata([(x, y, recipe["ground"]) for x, y in ((-60, -60), (60, -60), (60, 60), (-60, 60))], [], [(0, 1, 2, 3)])
        me.materials.append(material("ground", (0.05, 0.045, 0.04)))
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("ground", me))
    return {lamp["node"]: lamp for lamp in geo["lamps"]}


class Probes:
    """Six small squares per grid point, seen by the bake and by nothing else."""

    def __init__(self, recipe):
        lo, hi = np.array(recipe["box"], float)
        self.cells = recipe["grid"]
        axes = [np.linspace(lo[i], hi[i], self.cells[i]) for i in range(3)]
        points = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
        self.count = len(points) * 6
        self.side = int(math.ceil(math.sqrt(self.count)))
        corners, uv = [], []
        for i, p in enumerate(points):
            for j, d in enumerate(DIRS):
                u = np.roll(d, 1)
                w = np.cross(d, u)
                x, y = (i * 6 + j) % self.side, (i * 6 + j) // self.side
                for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    corners.append(p + d * PROBE_R + (u * s + w * t) * PROBE_R * 0.9)
                    uv.append(((x + 0.5 + s * 0.75) / self.side, (y + 0.5 + t * 0.75) / self.side))
        me = bpy.data.meshes.new("probes")
        me.from_pydata(to_blender(np.array(corners)).tolist(), [], np.arange(4 * self.count).reshape(-1, 4).tolist())
        me.uv_layers.new(name="u").data.foreach_set("uv", np.array(uv, np.float32).ravel())
        normals = np.empty(self.count * 3)
        me.polygons.foreach_get("normal", normals)
        wanted = np.tile(to_blender(DIRS), (len(points), 1))
        for f in np.nonzero((normals.reshape(-1, 3) * wanted).sum(1) < 0)[0]:
            me.polygons[int(f)].flip()
        ob = bpy.data.objects.new("probes", me)
        bpy.context.scene.collection.objects.link(ob)
        for ray in ("diffuse", "glossy", "shadow", "transmission", "volume_scatter"):
            setattr(ob, "visible_" + ray, False)
        mat = material("probe", (1, 1, 1))
        me.materials.append(mat)
        self.image = bpy.data.images.new("bake", self.side, self.side, float_buffer=True, alpha=False)
        self.image.colorspace_settings.name = "Non-Color"
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = self.image
        mat.node_tree.nodes.active = node
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)

    def bake(self, kind, direct=False):
        settings = bpy.context.scene.render.bake
        settings.use_pass_direct, settings.use_pass_indirect, settings.use_pass_color, settings.margin = direct, True, False, 0
        began = time.time()
        bpy.ops.object.bake(type=kind)
        pixels = np.empty(self.side * self.side * 4, np.float32)
        self.image.pixels.foreach_get(pixels)
        got = pixels.reshape(-1, 4)[: self.count, :3].reshape(*self.cells, 6, 3)
        print("[ROOM] %s %.0f s, mean %.4f" % (kind, time.time() - began, got.mean()), flush=True)
        return got


def add_lamp(at, share):
    """A lamp whose light falls off like the game's (about 1 / distance), of energy `share`."""
    light = bpy.data.lights.new("lamp", "POINT")
    light.shadow_soft_size = 0.12
    light.energy = 4 * math.pi ** 2 * share
    light.use_nodes = True
    tree = light.node_tree
    fall = tree.nodes.new("ShaderNodeLightFalloff")
    fall.inputs["Strength"].default_value = 1.0
    fall.inputs["Smooth"].default_value = 0.0
    tree.links.new(fall.outputs["Linear"], tree.nodes["Emission"].inputs["Strength"])
    ob = bpy.data.objects.new("lamp", light)
    ob.location = to_blender(np.array(at, float))
    bpy.context.scene.collection.objects.link(ob)
    return ob


def fill_solid(cells, solid):
    """Points inside walls or over the roof take the mean of their open neighbours, so that nothing dark is mixed in at the walls."""
    known = ~solid
    cells[solid] = 0
    while not known.all():
        total, count = np.zeros_like(cells), np.zeros(known.shape)
        for axis in range(3):
            for step in (1, -1):
                k, c = np.roll(known, step, axis).copy(), np.roll(cells, step, axis)
                edge = [slice(None)] * 3
                edge[axis] = 0 if step == 1 else -1
                k[tuple(edge)] = False
                total += c * k[..., None, None]
                count += k
        new = ~known & (count > 0)
        cells[new] = total[new] / count[new][:, None, None]
        known |= new


def main():
    recipe, folder, out = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles = scene.cycles
    cycles.device, cycles.samples = "CPU", int(sys.argv[4]) if len(sys.argv) > 4 else 512
    cycles.use_denoising = cycles.use_adaptive_sampling = cycles.caustics_reflective = cycles.caustics_refractive = False
    cycles.max_bounces = cycles.diffuse_bounces = 6
    cycles.sample_clamp_indirect = 0
    world = scene.world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    sky = world.node_tree.nodes["Background"].inputs
    sky[0].default_value, sky[1].default_value = (1, 1, 1, 1), 0
    lamps = build_walls(folder, recipe)
    probes = Probes(recipe)

    def lit_by(names):
        mean = sum(lamps[n]["energy"] for n in names) / max(len(names), 1)
        lights = [add_lamp(lamps[n]["at"], lamps[n]["energy"] / mean) for n in names]
        got = probes.bake("DIFFUSE") @ LUMA * math.pi if names else np.zeros((*recipe["grid"], 6))
        for ob in lights:
            bpy.data.objects.remove(ob)
        return got

    hearth = lit_by([recipe["hearth"]] if recipe.get("hearth") else [])
    others = lit_by(recipe.get("lamps", []))
    sky[1].default_value = 1.0
    window = probes.bake("DIFFUSE", direct=True) @ LUMA
    sky[1].default_value = 0
    world.light_settings.distance = OPEN_M
    openness = probes.bake("AO").mean(-1)
    cells = np.stack([hearth, others, window, openness], -1)
    solid = (openness.mean(3) < SOLID) | (window[..., 2] > OUTSIDE)
    fill_solid(cells, solid)
    nx, ny, nz = recipe["grid"]
    cells.transpose(2, 3, 1, 0, 4).reshape(nz, 6 * ny, nx, 4).astype("<f2").tofile(out)
    print("[ROOM] %s: %.0f %% of the points lie in walls or outside, means %s" % (out, solid.mean() * 100, cells.mean((0, 1, 2, 3)).round(3)))


main()
