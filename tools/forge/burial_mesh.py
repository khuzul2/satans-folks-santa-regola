"""Meshes of the burial props (forge_wrapped_dead.py, forge_graves.py): parts with a tone and shapes to blend, noise, how open a point lies to the
sky, export. Space: Godot's, metres."""
from __future__ import annotations

from pathlib import Path

import numpy as np

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def unit(v) -> np.ndarray:
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def to_blender(p) -> np.ndarray:
    p = np.asarray(p, float)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1)


def from_blender(p) -> np.ndarray:
    p = np.asarray(p, float)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)


class Parts:
    """Vertices with a colour (its red is the tone, .5 as it is), faces with uv and a material."""

    def __init__(self) -> None:
        self.v, self.c, self.f, self.uv, self.mat, self.shapes = [], [], [], [], [], {}

    def add(self, v, c, faces, uv, mat: str, shapes: dict | None = None, broken: bool = False) -> None:
        """`shapes`: name -> the same vertices moved. A part without one of them keeps still in it. `broken`: every face is flat."""
        if broken:
            ids = [i for f in faces for i in f]
            v, c = np.asarray(v)[ids], np.broadcast_to(c, len(v))[ids]
            shapes = {k: np.asarray(q)[ids] for k, q in (shapes or {}).items()}
            k = np.cumsum([0] + [len(f) for f in faces])
            faces = [tuple(range(a, b)) for a, b in zip(k, k[1:])]
        n = len(self.v)
        for name, q in (shapes or {}).items():
            self.shapes.setdefault(name, []).append((n, np.asarray(q, float)))
        self.v += [tuple(map(float, q)) for q in v]
        self.c += [float(q) for q in np.broadcast_to(c, len(v))]
        for k, f in enumerate(faces):
            self.f.append(tuple(n + int(i) for i in f))
            self.uv.append([tuple(map(float, q)) for q in uv[k]] if uv is not None else [(0.0, 0.0)] * len(f))
            self.mat.append(mat)

    def tube(self, path: np.ndarray, r: float, sides: int, tone: float, mat: str, closed: bool, tile: float = .05) -> None:
        n = len(path)
        step = np.roll(path, -1, 0) - np.roll(path, 1, 0) if closed else np.gradient(path, axis=0)
        t = step / np.maximum(np.linalg.norm(step, axis=1, keepdims=True), 1e-9)
        far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
        side = np.cross(t, np.where(np.abs(t[:, :1]) < .9, [[1.0, 0, 0]], [[0, 1.0, 0]]))
        side /= np.linalg.norm(side, axis=1, keepdims=True)
        for i in range(1, n):                                  # carried along, so that the tube does not twist
            q = side[i - 1] - t[i] * (side[i - 1] @ t[i])
            side[i] = q / np.linalg.norm(q)
        up = np.cross(t, side)
        a = 2 * np.pi * np.arange(sides) / sides
        v = path[:, None] + r * (np.cos(a)[None, :, None] * side[:, None] + np.sin(a)[None, :, None] * up[:, None])
        faces, uv = [], []
        for i in range(n if closed else n - 1):
            for k in range(sides):
                j, l = (i + 1) % n, (k + 1) % sides
                x0, x1 = far[i] / tile, (far[i + 1] if i + 1 < n else far[-1] + r) / tile
                faces.append((i * sides + k, i * sides + l, j * sides + l, j * sides + k))
                uv.append([(x0, k / sides), (x0, (k + 1) / sides), (x1, (k + 1) / sides), (x1, k / sides)])
        self.add(v.reshape(-1, 3), tone, faces, uv, mat)

    def to_object(self, name: str):
        me = bpy.data.meshes.new(name)
        me.from_pydata(to_blender(self.v).tolist(), [], self.f)
        names = sorted(set(self.mat))
        for m in names:
            me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        me.polygons.foreach_set("material_index", [names.index(m) for m in self.mat])
        me.polygons.foreach_set("use_smooth", [True] * len(self.f))
        layer = me.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", np.array([c for f in self.uv for c in f], np.float32).ravel())
        tone = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        tone.data.foreach_set("color", np.array([[c, c, c, 1] for c in self.c], np.float32).ravel())
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        if self.shapes:
            ob.shape_key_add(name="Basis")
        for name, moved in self.shapes.items():
            q = np.array(self.v)
            for n, at in moved:
                q[n:n + len(at)] = at
            key = ob.shape_key_add(name=name, from_mix=False)
            key.data.foreach_set("co", to_blender(q).ravel().astype(np.float32))
            key.value = 0.0
        return ob


def shade(v: np.ndarray, n: np.ndarray, faces, rays: int = 48, reach: float = .12) -> np.ndarray:
    """0 dark .. 1: how open each point lies within `reach`."""
    tree = BVHTree.FromPolygons(v.tolist(), [list(map(int, f)) for f in faces])
    k = np.arange(rays) + .5
    z, a = 1 - k / rays, np.pi * (1 + 5 ** .5) * k
    ring = np.sqrt(1 - z * z)
    local = np.stack([ring * np.cos(a), ring * np.sin(a), z], 1)
    out = np.zeros(len(v))
    for i in range(len(v)):
        w = n[i]
        u = unit(np.cross(w, (1.0, 0, 0) if abs(w[0]) < .8 else (0, 1.0, 0)))
        o = Vector(v[i] + w * .002)
        away = local @ np.stack([u, np.cross(w, u), w])
        got = [tree.ray_cast(o, Vector(d), reach)[3] for d in away]
        out[i] = np.mean([1.0 if g is None else g / reach for g in got])
    return out


def grid_faces(rows: int, cols: int, ring: bool = False) -> list:
    """Of a grid of points, row by row; `ring`: the last column joins the first."""
    return [(i * cols + q, i * cols + (q + 1) % cols, (i + 1) * cols + (q + 1) % cols, (i + 1) * cols + q) for i in range(rows - 1) for q in range(cols if ring else cols - 1)]


def noise(p: np.ndarray, seed: int) -> np.ndarray:
    """Smooth noise of points (n x 2 or 3), about -1 .. 1, one bump a unit."""
    p = np.asarray(p, float)
    i = np.floor(p).astype(np.int64)
    f = p - i
    f = f * f * (3 - 2 * f)
    k = p.shape[-1]
    out = np.zeros(p.shape[:-1])
    for corner in range(2 ** k):
        bit = np.array([(corner >> q) & 1 for q in range(k)])
        q = i + bit
        h = q[..., 0] * 374761393 + q[..., 1] * 668265263 + (q[..., 2] * 1274126177 if k > 2 else 0) + seed * 982451653
        h = (h ^ (h >> 13)) * 1274126177 & 0xffffffff
        out += np.prod(np.where(bit == 1, f, 1 - f), -1) * (((h ^ (h >> 16)) & 0xffff) / 32767.5 - 1)
    return out


def fbm(p: np.ndarray, seed: int, octaves: int = 3) -> np.ndarray:
    return sum(noise(np.asarray(p) * 2 ** o + 17.3 * o, seed + o) * .5 ** o for o in range(octaves))


def export(path: Path, objects: list) -> None:
    for q in bpy.context.scene.objects:
        q.select_set(q in objects)
    bpy.context.view_layer.objects.active = objects[0]
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True, export_apply=False, export_morph=True, export_morph_normal=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="EXPORT", export_tangents=False, export_animations=False, export_extras=False)
