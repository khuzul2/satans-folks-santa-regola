"""Quick Cycles previews on the processor: view.py <scene function> ... (for the maker's eyes only)."""
from __future__ import annotations

import math
import sys

import bpy
import numpy as np
from mathutils import Vector


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def add_mesh(name, V, F, mat=None, smooth=True, loc=(0, 0, 0), rot=0.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata([], [], [])
    me.vertices.add(len(V))
    me.vertices.foreach_set("co", np.asarray(V, np.float32).ravel())
    F = np.asarray(F, np.int32)
    me.loops.add(F.size)
    me.loops.foreach_set("vertex_index", F.ravel())
    me.polygons.add(len(F))
    me.polygons.foreach_set("loop_start", np.arange(len(F), dtype=np.int32) * F.shape[1])
    me.update(calc_edges=True)
    me.polygons.foreach_set("use_smooth", np.full(len(F), smooth))
    ob = bpy.data.objects.new(name, me)
    ob.location, ob.rotation_euler = loc, (0, 0, rot)
    bpy.context.collection.objects.link(ob)
    if mat:
        me.materials.append(mat)
    return ob


def clay(name="clay", col=(0.35, 0.33, 0.31), rough=0.8, spec=0.3):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    return m


def stage(res=(1200, 900), samples=24, sun=3.0, sky=0.5, ground=True):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.66, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = sky
    s = bpy.data.lights.new("sun", "SUN")
    s.energy, s.angle = sun, math.radians(6)
    so = bpy.data.objects.new("sun", s)
    so.rotation_euler = (math.radians(48), math.radians(12), math.radians(60))
    bpy.context.collection.objects.link(so)
    if ground:
        g = add_mesh("ground", [(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [(0, 1, 2, 3)], clay("gr", (0.18, 0.17, 0.16), 1.0, 0.0), False)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    bpy.context.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, eye, at, path, lens=70, ortho=None):
    cam.location = eye
    d = Vector(at) - Vector(eye)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    if ortho:
        cam.data.type, cam.data.ortho_scale = "ORTHO", ortho
    else:
        cam.data.type, cam.data.lens = "PERSP", lens
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
