#!/usr/bin/env python3
"""Two light ferns out of Poly Haven's fern_02 (CC0, polyhaven.com/a/fern_02).

    python tools/forge/fern_source.py <folder with fern_02.gltf, its .bin, textures/ at 1k and alpha.png>

Writes assets/forged/nature/fern-wood-1.glb and -2.glb (about 400 triangles instead of 2,300, the fronds' outline is in the picture) and
assets/forged/textures/tex_fern/albedo.webp. The source is not in the repository. Runs where `import bpy` works.
Size: SPREAD metres across at scale 1. Vertex colour for shaders/grass_fern.gdshader: red the tone of the frond, green its own number,
blue how far out it is, 0 in the crown to 1 at the tips.
"""
from __future__ import annotations

import sys
from pathlib import Path

import bpy
import bmesh
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CLUMPS = {"fern_02_b": ("fern-wood-1", 0.17), "fern_02_c": ("fern-wood-2", 0.18)}      # source -> our id, share of its triangles
SPREAD = 1.35


def fronds(bm: bmesh.types.BMesh) -> list[list]:
    seen, out = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        seen.add(v)
        group, todo = [], [v]
        while todo:
            q = todo.pop()
            group.append(q)
            for e in q.link_edges:
                w = e.other_vert(q)
                if w not in seen:
                    seen.add(w)
                    todo.append(w)
        out.append(group)
    return out


def main() -> None:
    folder = Path(sys.argv[1])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(folder / "fern_02.gltf"))
    for name, (out, share) in CLUMPS.items():
        ob = bpy.data.objects[name]
        ob.location = (0, 0, 0)
        for kind in ("WELD", "DECIMATE"):
            mod = ob.modifiers.new(kind, kind)
            if kind == "WELD":
                mod.merge_threshold = 1e-5
            else:
                mod.ratio, mod.use_collapse_triangulate = share, True
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bm = bmesh.new()
        bm.from_mesh(me)
        lo = [min(v.co[i] for v in bm.verts) for i in range(3)]
        hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
        size = SPREAD / max(hi[0] - lo[0], hi[1] - lo[1])
        reach = max(v.co.xy.length for v in bm.verts)
        layer = bm.verts.layers.float_color.new("Color")
        for i, group in enumerate(fronds(bm)):
            for v in group:
                v[layer] = (0.7 + 0.5 * ((i * 0.618) % 1.0) * 0.6, (i * 0.377) % 1.0, min(v.co.length / reach, 1.0), 1.0)
        for v in bm.verts:
            v.co *= size
        bm.to_mesh(me)
        bm.free()
        me.materials.clear()
        me.materials.append(bpy.data.materials.new("Fern_Wood"))
        new = bpy.data.objects.new(out, me)
        bpy.context.scene.collection.objects.link(new)
        bpy.ops.object.select_all(action="DESELECT")
        new.select_set(True)
        bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets/forged/nature" / (out + ".glb")), export_format="GLB", use_selection=True, export_image_format="NONE",
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=False)
        print("[fern] %s %d triangles, height %.2f" % (out, len(me.polygons), (hi[2] - lo[2]) * size))
    alpha = Image.open(folder / "alpha.png").convert("L")
    leaf = Image.open(folder / "textures/fern_02_diff_1k.jpg").convert("RGB")
    a = np.asarray(alpha.resize(leaf.size, Image.LANCZOS))
    rgb = np.asarray(leaf).copy()
    rgb[a < 6] = rgb[a > 128].mean(0)                                               # far mips keep the leaf's colour at the rim
    path = ROOT / "assets/forged/textures/tex_fern/albedo.webp"
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.dstack([rgb, a]), "RGBA").save(path.with_suffix(".png"))


main()
