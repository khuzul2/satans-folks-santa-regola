"""Cycles previews on the processor, for the maker's eye only."""
import math

import bpy
from mathutils import Vector


def shots(pre, cams, samples=24, world=0.35, key=70, warm=(1, 0.9, 0.8), top=1.8):
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples, s.cycles.use_denoising, s.cycles.max_bounces = samples, True, 3
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[1].default_value = world
    for n, p, e, c, sz in (("k", (-1.6, -1.6, 2.3), key, warm, 0.5), ("r", (1.8, 1.2, 2.2), key * 0.5, (0.7, 0.8, 1), 0.6)):
        li = bpy.data.lights.new(n, "AREA")
        li.energy, li.size, li.color = e, sz, c
        q = bpy.data.objects.new(n, li)
        q.location = p
        q.rotation_euler = (Vector((0, 0, 1.5)) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(q)
    c = bpy.data.cameras.new("c")
    o = bpy.data.objects.new("c", c)
    bpy.context.collection.objects.link(o)
    s.camera = o
    c.clip_start = 0.01
    s.view_settings.view_transform = "Standard"
    files = []
    for n, p, t, lens, res in cams:
        o.location = p
        o.rotation_euler = (Vector(t) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
        c.lens = lens
        s.render.resolution_x, s.render.resolution_y = res
        s.render.filepath = f"{pre}_{n}.png"
        bpy.ops.render.render(write_still=True)
        files.append(s.render.filepath)
    return files


def sheet(files, out):
    from PIL import Image
    im = [Image.open(f).convert("RGB") for f in files]
    s = Image.new("RGB", (sum(i.width for i in im), max(i.height for i in im)))
    x = 0
    for i in im:
        s.paste(i, (x, 0))
        x += i.width
    s.save(out)


def body(pre, top=1.8, **kw):
    m = top * 0.52
    f = shots(pre, [("f", (-0.6, -3.9, m + 0.1), (0, 0, m), 50, (560, 800)), ("b", (1.4, 3.6, m + 0.2), (0, 0, m), 50, (560, 800)),
                    ("s", (3.9, -0.4, m + 0.1), (0, 0, m), 50, (560, 800)), ("n", (-0.45, -1.3, top - 0.12), (0, 0, top - 0.27), 50, (720, 800))], **kw)
    sheet(f, pre + ".png")
