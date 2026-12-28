"""Checks a finished body in clip poses, without Godot. Needs <work>/poses.json (clip_poses.tscn) and the person's work files.

`python3 check.py <id> [light]`: per clip pose the share of leg vertices that can be seen through the skirt, with the bones alone and with
the blend shapes.
`python3 check.py <id> cloak [light]`: per clip pose how many square centimetres of leg, shoe or skirt are seen in front of the cloak that should
cover them, from behind and half from each side.
`python3 check.py <id> look <out.png> '<json shots>' [parts] [flat] [plain] [light] [columns]`: a fast look in Cycles. A shot is
[clip, share of the clip, yaw_deg, view_height_m, centre_z_m, centre_x_m, elevation_rad], from yaw on optional; clip "" is the rest pose.
`parts` colours the parts, `flat` shows the painted colour alone without light, `plain` leaves the skirt's blend shapes off,
`fear`, `pain`, `scream`, `blink`, `say_open:0.6`, `say_wide`, `say_round` or `snarl` moves the face, `sway_back:0.8` (also `sway_fore`, `sway_left`, `sway_right`) lets what hangs swing.
"""
import json
import math
import sys
import tempfile
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import look
from base import WORK, Person, recipe, wearer
from poses import angles7, clip_poses, fk, glb, glb_path, pose_at, rbf, rest_heads, weights
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from stored import stored  # noqa: E402

DIRS = [Vector((np.cos(a) * np.cos(e), np.sin(e), np.sin(a) * np.cos(e))) for a in np.arange(0, 2 * np.pi, np.pi / 6) for e in (.05, .4)]
PART_COLOURS = [(.75, .7, .6), (.2, .5, .2), (.8, .1, .08), (.15, .25, .6), (.7, .6, .2), (.3, .1, .4), (.3, .1, .4), (.1, .6, .6),
                (.6, .3, .1), (.5, .5, .5), (.9, .4, .7)]
FACES = ("fear", "pain", "scream", "blink", "say_open", "say_wide", "say_round", "snarl")   # face.py


def skin_matrices(G: dict, M: dict) -> np.ndarray:
    return np.einsum("vk,vkij->vij", G["w"], np.stack([M[b] for b in G["bones"]])[G["j"]])


def skinned(T: np.ndarray, x: np.ndarray) -> np.ndarray:
    return np.einsum("vij,vj->vi", T, np.c_[x, np.ones(len(x))])


def part_of_triangles(pid: str, G: dict) -> np.ndarray:
    """The part of each triangle (index into parts.json, -1 none), read from the id bake at its middle."""
    idm = np.load(WORK / wearer(recipe(pid)) / "b_id.npy", mmap_mode="r")
    S = idm.shape[0]
    px = np.clip((G["uv"][G["f"]].mean(1) * S).astype(int), 0, S - 1)
    return np.array([round(float(idm[S - 1 - y, x, 0]) * 64) for x, y in px]) - 1


def seen(pid: str, light: bool) -> None:
    Person(recipe(pid))                                     # a broken recipe stops here, not half way
    G = glb(glb_path(pid, light))
    names = split_shapes(G)[0]
    print("vertices", len(G["v"]), "triangles", len(G["f"]), "shapes", names)
    P, C = rbf(names)
    head = rest_heads(G)
    d = WORK / wearer(recipe(pid))
    cloth_z = np.load(d / "cloth.npz")
    top, hem = float(cloth_z["belt"]), float(cloth_z["hem"])
    parts = json.loads((d / "parts.json").read_text(encoding="utf-8"))["parts"]
    pt = part_of_triangles(pid, G)
    if pt.max() >= len(parts) or (pt >= 0).mean() < .7:
        print("part ids look wrong", pt.max(), (pt >= 0).mean())
    skin = [parts.index(n) for n in parts if n == "body" or n[:4] in ("shoe", "wrap")]
    V, F, Y = G["v"], G["f"], G["v"][:, 1]
    isleg = np.isin(pt, skin)
    cloth = F[(~isleg) & (pt >= 0)]
    lv = np.zeros(len(V), bool)
    lv[F[isleg].ravel()] = True
    legs = np.nonzero(lv & (Y < top) & (Y > hem + min(.28, .35 * (top - hem))) & (abs(V[:, 0]) < .4))[0]
    legs = np.random.default_rng(1).choice(legs, min(1200, len(legs)), replace=False)
    for q in clip_poses():
        if q["clip"].startswith("mestema") and "well" not in names:
            continue                                        # that seat is one man's own
        M = fk(G, q["m"])
        a = angles7(M, head)
        w = weights(a, P, C)
        T = skin_matrices(G, M)
        res = []
        for use in (0, 1):
            y = skinned(T, V + (sum(k * G["shapes"][n] for k, n in zip(w, names)) if use else 0))
            t = BVHTree.FromPolygons([tuple(p) for p in y], [tuple(f) for f in cloth])
            n = 0
            for i in legs:
                p = Vector(y[i])
                if any(t.ray_cast(p + r * .002, r, 3.0)[0] is None for r in DIRS):
                    n += 1
            res.append(round(100 * n / len(legs), 1))
        on = {n: round(float(k), 2) for n, k in zip(names, w) if k > .01}
        print(f"{q['clip']:22s}{q['t']:.2f}  {a.round().astype(int).tolist()}  w {on}  legs seen %: bones {res[0]} shapes {res[1]}")


def before_the_cloak(pid: str, light: bool) -> None:
    import drape
    import sway
    rec, step = recipe(pid), .02
    h = sway.Hang(rec, glb_path(pid, light), *sway.places(rec))
    f, cloak, below = h.G["f"], np.isin(h.kind, ("wrap", "fleece")), drape.under(h)
    skirt = [n for n in h.G["shapes"] if n in drape.LEG_SHAPES]
    P, C = rbf(skirt)
    outer = f[cloak[f].all(1)]
    for q in drape.own_poses(rec):
        s = drape.Pose(h, q, skirt, P, C)
        y = s.y.tolist()
        both, alone = BVHTree.FromPolygons(y, np.concatenate([outer, below]).tolist()), BVHTree.FromPolygons(y, outer.tolist())
        lo, hi = s.y[cloak].min(0), s.y[cloak].max(0)
        seen = []
        for a in np.radians([180, 130, 230]) + s.ahead:
            d, side, n = Vector((np.sin(a), 0, np.cos(a))), Vector((np.cos(a), 0, -np.sin(a))), 0
            for v in np.arange(lo[1], hi[1] - .25, step):
                for u in np.arange(-.6, .6, step):
                    hit = both.ray_cast(Vector(((lo[0] + hi[0]) / 2, v, (lo[2] + hi[2]) / 2)) + side * u + d * 1.5, -d, 3.0)
                    if hit[0] is not None and hit[2] >= len(outer):
                        behind = alone.ray_cast(hit[0] - d * .001, -d, .22)
                        n += behind[0] is not None and abs(behind[1].dot(d)) > .2
            seen.append(n * step * step * 1e4)
        print("%-28s behind %4.0f  half left %4.0f  half right %4.0f cm2" % (s.name, *seen))


def normals(G: dict, y: np.ndarray) -> np.ndarray:
    """Vertex normals of the posed mesh. Vertices that a texture seam split count as one, so that no seam shows as an edge."""
    a = G["f"]
    face = np.cross(y[a[:, 1]] - y[a[:, 0]], y[a[:, 2]] - y[a[:, 0]])
    _, one = np.unique(np.round(np.c_[G["v"] * 2e4, G["n"] * 20]), axis=0, return_inverse=True)
    n = np.zeros((one.max() + 1, 3))
    for k in range(3):
        np.add.at(n, one.ravel()[a[:, k]], face)
    n = n[one.ravel()]
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def material(pid: str, flat: bool = False) -> "bpy.types.Material":
    stem = str(glb_path(wearer(recipe(pid))))[:-4]
    m = bpy.data.materials.new("t")
    m.use_nodes = True
    N = m.node_tree
    b = N.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = .9
    im = N.nodes.new("ShaderNodeTexImage")
    im.image = bpy.data.images.load(stem + "_albedo.webp")
    N.links.new(im.outputs[1], b.inputs["Alpha"])
    if flat:
        b.inputs["Base Color"].default_value = (0, 0, 0, 1)
        b.inputs["Specular IOR Level"].default_value = 0
        b.inputs["Emission Strength"].default_value = 1
        N.links.new(im.outputs[0], b.inputs["Emission Color"])
        return m
    N.links.new(im.outputs[0], b.inputs["Base Color"])
    nm = N.nodes.new("ShaderNodeTexImage")
    nm.image = bpy.data.images.load(stem + "_normal.webp")
    nm.image.colorspace_settings.name = "Non-Color"
    nn = N.nodes.new("ShaderNodeNormalMap")
    N.links.new(nm.outputs[0], nn.inputs["Color"])
    N.links.new(nn.outputs[0], b.inputs["Normal"])
    if recipe(pid).get("skin", {}).get("beast"):          # fire in the cracks
        ro = N.nodes.new("ShaderNodeTexImage")
        ro.image = bpy.data.images.load(stored(stem + "_rough.png"))
        ro.image.colorspace_settings.name = "Non-Color"
        ch = N.nodes.new("ShaderNodeSeparateColor")
        gain = N.nodes.new("ShaderNodeMath")
        gain.operation = "MULTIPLY"
        gain.inputs[1].default_value = 1.6
        N.links.new(ro.outputs[0], ch.inputs[0])
        N.links.new(ch.outputs[2], gain.inputs[0])
        N.links.new(im.outputs[0], b.inputs["Emission Color"])
        N.links.new(gain.outputs[0], b.inputs["Emission Strength"])
    return m


def split_shapes(G: dict) -> tuple:
    """The names of the skirt's blend shapes and of the others: the face's (face.py) and the swing (sway.py)."""
    other = lambda n: n in FACES or n.startswith("sway_")
    return [n for n in G["shapes"] if not other(n)], [n for n in G["shapes"] if other(n)]


def view(pid: str, out: str, shots: list, opt: list) -> None:
    from PIL import Image
    light = "light" in opt
    cols = next((int(o) for o in opt if o.isdigit()), 4)
    G = glb(glb_path(pid, light))
    head, stature = rest_heads(G), Person(recipe(pid)).stature
    poses = clip_poses()
    F, V = G["f"], G["v"]
    skirt, moves = split_shapes(G)
    P, C = rbf(skirt) if skirt else (None, None)
    files = []
    tmp = tempfile.TemporaryDirectory(prefix="look_")
    for k, s in enumerate(shots):
        much = {o.split(":")[0]: float((o + ":1").split(":")[1]) for o in opt}
        y = V + sum(G["shapes"][n] * much[n] for n in moves if n in much)
        if s[0]:
            M = fk(G, pose_at(poses, s[0], s[1])["m"])
            x = y.copy()
            if skirt and "plain" not in opt:
                for a, n in zip(weights(angles7(M, head), P, C), skirt):
                    x += a * G["shapes"][n]
            y = skinned(skin_matrices(G, M), x)
        y = np.c_[y[:, 0], -y[:, 2], y[:, 1]] * stature
        bpy.ops.wm.read_factory_settings(use_empty=True)
        me = bpy.data.meshes.new("b")
        me.from_pydata(y.tolist(), [], F.tolist())
        bpy.context.collection.objects.link(bpy.data.objects.new("b", me))
        me.polygons.foreach_set("use_smooth", [True] * len(F))
        me.normals_split_custom_set_from_vertices(normals(G, y).tolist())
        uv = me.uv_layers.new(name="uv")
        u = G["uv"][F.ravel()]
        uv.data.foreach_set("uv", np.c_[u[:, 0], 1 - u[:, 1]].ravel())
        if "parts" in opt:
            pt = part_of_triangles(pid, G) + 1
            for i, col in enumerate(PART_COLOURS):
                m = bpy.data.materials.new(str(i))
                m.use_nodes = True
                b = m.node_tree.nodes["Principled BSDF"]
                b.inputs["Base Color"].default_value = (*col, 1)
                b.inputs["Roughness"].default_value = .9
                me.materials.append(m)
            me.polygons.foreach_set("material_index", np.where(pt > 0, (pt - 1) % len(PART_COLOURS), len(PART_COLOURS) - 1))
        else:
            me.materials.append(material(pid, "flat" in opt))
        yaw = math.radians(s[2])
        H = s[3] if len(s) > 3 else 1.8
        cz = s[4] if len(s) > 4 else .8
        cx = s[5] if len(s) > 5 else 0
        dist = H / 2 / (18 / 28) * 1.23 * .82
        el = math.radians(s[6]) if len(s) > 6 else .06
        c0 = (y.min(0) + y.max(0)) / 2
        at = (c0[0] * (H > 1) + cx, c0[1] * (H > 1), cz)
        eye = (at[0] + dist * math.sin(yaw) * math.cos(el), at[1] - dist * math.cos(yaw) * math.cos(el), at[2] + dist * math.sin(el))
        files += look.shots(f"{tmp.name}/{k}", [("a", eye, at, 28, (520, 640))], samples=8)
    im = [Image.open(f).convert("RGB") for f in files]
    w, h = im[0].size
    sheet = Image.new("RGB", (w * min(cols, len(im)), h * ((len(im) + cols - 1) // cols)))
    for i, a in enumerate(im):
        sheet.paste(a, (i % cols * w, i // cols * h))
    sheet.save(out)
    tmp.cleanup()


if __name__ == "__main__":
    if len(sys.argv) > 4 and sys.argv[2] == "look":
        view(sys.argv[1], sys.argv[3], json.loads(sys.argv[4]), sys.argv[5:])
    elif "cloak" in sys.argv:
        before_the_cloak(sys.argv[1], "light" in sys.argv)
    else:
        seen(sys.argv[1], "light" in sys.argv[2:])
