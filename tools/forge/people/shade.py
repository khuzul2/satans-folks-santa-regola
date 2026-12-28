"""Step 6: how open to the light each place of a body is in the poses people are seen in. Writes <work>/shade.npz, for paint.py.

atlas.py bakes the shading in the T-pose, with the finest folds. But there a raised arm runs through the cape that was sewn on hanging arms, and a
skirt covers a thigh that a stride lays bare: such places came out black, with hard edges. So the bare mesh is exported once, put into
some poses, and the shade of its vertices is baked there and in the T-pose. Where the T-pose is much the darker, paint.py takes the poses'.
"""
import subprocess
import sys
import time

import bpy
import numpy as np

from base import HERE, WORK, Person, recipe
from check import part_of_triangles, skin_matrices, skinned
from poses import angles7, clip_poses, fk, glb, glb_path, pose_at, rbf, rest_heads, weights

SEEN = (("Idle", 0.3), ("Walk", 0.0), ("Walk", 0.3), ("Walk", 0.5), ("Walk", 0.75))
REACH = 0.35                                               # metres; what is farther away the game shades by itself


def bake(points: np.ndarray, faces: np.ndarray) -> np.ndarray:
    """Per vertex the share of the sky it sees, 0-1."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("b")
    me.from_pydata(points.tolist(), [], faces.tolist())
    me.polygons.foreach_set("use_smooth", [True] * len(faces))
    o = bpy.data.objects.new("b", me)
    bpy.context.collection.objects.link(o)
    a = me.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
    me.color_attributes.active_color = a
    me.materials.append(bpy.data.materials.new("m"))
    s = bpy.context.scene
    s.world = bpy.data.worlds.new("w")
    s.world.light_settings.distance = REACH
    s.render.engine = "CYCLES"
    s.cycles.samples = 48
    s.cycles.use_denoising = False
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    out = np.empty(len(points) * 4, np.float32)
    me.color_attributes["ao"].data.foreach_get("color", out)
    return out.reshape(-1, 4)[:, 0]


def main(pid: str) -> None:
    P = Person(recipe(pid))
    if subprocess.call([sys.executable, str(HERE / "export.py"), pid, "mesh"], cwd=HERE):
        raise SystemExit("the mesh could not be exported")
    t0 = time.time()
    G = glb(glb_path(pid))
    part = part_of_triangles(pid, G)                       # -1: hair and eyes, which shade nothing here
    f = G["f"][part >= 0]
    of = np.full(len(G["v"]), -1)
    of[f.ravel()] = np.repeat(part[part >= 0], 3)
    use = np.nonzero(of >= 0)[0]
    new = np.full(len(of), -1)
    new[use] = np.arange(len(use))
    f = new[f]
    upright = lambda y: np.c_[y[:, 0], -y[:, 2], y[:, 1]][use]             # (a finished body is in real metres already)
    head, names = rest_heads(G), list(G["shapes"])
    K = rbf(names) if names else None
    flat, seen = bake(upright(G["v"]), f), []
    for clip, t in SEEN:
        M = fk(G, pose_at(clip_poses(), clip, t)["m"])
        x = G["v"] + (sum(k * G["shapes"][n] for k, n in zip(weights(angles7(M, head), *K), names)) if names else 0)
        seen.append(bake(upright(skinned(skin_matrices(G, M), x)), f))
    np.savez(WORK / pid / "shade.npz", pos=upright(G["v"]) / P.stature, n=upright(G["n"]), part=of[use],
             flat=flat, seen=np.mean(seen, 0))
    dark = np.mean(seen, 0) - flat > 0.35
    print("vertices", len(use), "much darker in the T-pose", int(dark.sum()), "in", round(time.time() - t0, 1), "s")


if __name__ == "__main__":
    main(sys.argv[1])
