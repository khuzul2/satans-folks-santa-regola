"""Lets a flat hide fall over what lies under it (Blender's cloth) and hands back where its corners come to rest."""
from __future__ import annotations

import time

import bpy
import numpy as np

FRAMES = 110
HEAVY = 0.40                               # the solver's weight of a corner: with the stiffness below a hide falls in few, wide folds


def blender(p):
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1)


def godot(p):
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)


def thing(name: str, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in verts], [], [tuple(map(int, f)) for f in faces])
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def fall(start: np.ndarray, tris: np.ndarray, under: list[np.ndarray], stiff: float, flat: np.ndarray) -> np.ndarray:
    """`start` (n, 3) the hide above the things `under` (triangles), in Godot's axes; returns it at rest. `flat` is the
    hide's true size, which it stretches back to while it falls."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, FRAMES
    for i, t in enumerate(under):
        v, back = np.unique(np.round(blender(t.reshape(-1, 3)), 5), axis=0, return_inverse=True)
        f = back.reshape(-1, 3)
        f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
        a = v[f] - v.mean(0)
        if (np.cross(a[:, 0], a[:, 1]) * a[:, 2]).sum() < 0:
            f = f[:, ::-1]                               # Godot winds the other way round, and cloth only stays on the outside of a thing
        o = thing(f"under{i}", v, f)
        o.modifiers.new("col", "COLLISION")
        o.collision.thickness_outer = .010
        o.collision.cloth_friction = 30
    o = thing("hide", blender(start), tris)
    o.shape_key_add(name="falling", from_mix=False)
    true = o.shape_key_add(name="flat", from_mix=False)
    true.value = 0
    true.data.foreach_set("co", blender(flat).astype(np.float32).ravel())
    m = o.modifiers.new("cloth", "CLOTH")
    s = m.settings
    s.quality, s.mass = 8, HEAVY
    s.tension_stiffness = s.compression_stiffness = 28
    s.shear_stiffness, s.bending_stiffness = 14, stiff
    s.tension_damping = s.compression_damping = 10
    s.rest_shape_key = true
    s.bending_damping, s.air_damping = 3, 2.0
    c = m.collision_settings
    c.distance_min, c.use_self_collision, c.self_distance_min, c.collision_quality = .008, True, .010, 3
    m.point_cache.frame_end = FRAMES
    t0 = time.time()
    for f in range(1, FRAMES + 1):
        scene.frame_set(f)
    q = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = np.empty(len(q.vertices) * 3)
    q.vertices.foreach_get("co", out)
    print("fell in", round(time.time() - t0, 1), "s", flush=True)
    return godot(out.reshape(-1, 3))
