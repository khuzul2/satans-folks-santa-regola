"""The arms as the game loads them: fp_arms.glb on the unchanged first-person skeleton, and the maps of their one material."""
import json

import bpy
import numpy as np

import press
from hand import FINGERS, skeleton, skin_of
from arms import OUT, WORK, lighter, nail_plates, pieces, seam

ORDER = ("hand", "linen", "cuff", "wool")


def other_side(v: np.ndarray, w: np.ndarray, bones: list, H: dict) -> np.ndarray:
    """The left cloth mirrored onto the right arm, whose joints lie a few millimetres elsewhere."""
    flip = np.array([-1.0, 1, 1])
    off = np.array([H[f"{b}_r"] - H[f"{b}_l"] * flip for b in bones])
    return v * flip + w @ off


def four(w: np.ndarray) -> np.ndarray:
    """The four strongest bones of every vertex, as the game skins them."""
    top = np.sort(w, axis=1)[:, -4:-3]
    w = np.where((w >= top) & (w > 0.004), w, 0)
    return w / w.sum(1)[:, None]


def one_side(made: list, side: str, bones: list) -> tuple:
    mine = [(q, w) for s, _, q, w in made if s == side]
    k, edges = 0, []
    for q, _ in mine:
        edges += [q.f[:, [i, (i + 1) % 4]] + k for i in range(4)]
        k += len(q.v)
    w = np.concatenate([w for _, w in mine])
    return np.concatenate([q.v for q, _ in mine]), {b: w[:, j] for j, b in enumerate(bones)}, np.unique(np.sort(np.concatenate(edges), axis=1), axis=0)


def run() -> None:
    arm, old, H = skeleton()
    skin = skin_of(old)
    old_name = old.name
    keep = [b.name for b in arm.data.bones]
    P, bones, _, h = pieces(H, skin)                     # (clears the scene: the skeleton is read again below)
    low = lighter(P)
    right = h.fit(H, "r", skin)
    fine = P["hand"]
    fine.v = right
    right = fine.finer(1).v
    arm, old, _ = skeleton()
    made = []
    for side in "lr":
        for name in ORDER:
            m = low[name]
            w = m.more["w"]
            v = m.v if side == "l" else right if name == "hand" else other_side(m.v, w, bones, H)
            f, u = m.f, m.uv
            if side == "r":
                f, u = f[:, ::-1], u[:, ::-1]
            made.append((side, seam(m, name), type(m)(v, f, u), four(w)))
            print(name, side, 2 * len(f), "triangles")
    given = press.outside({s: one_side(made, s, bones) for s in "lr"}, H)
    V, F, U, W, N = [], [], [], [], []
    k, at = 0, {"l": 0, "r": 0}
    for side, weld, q, w in made:
        q.v = given[side][at[side]:at[side] + len(q.v)]
        at[side] += len(q.v)
        N.append(q.normals(weld))
        V.append(q.v)
        F.append(q.f + k)
        U.append(q.uv)
        W.append((side, w))
        k += len(q.v)
    me = bpy.data.meshes.new(old_name)
    F, U, V, N = (np.concatenate(a) for a in (F, U, V, N))
    me.from_pydata(V.tolist(), [], F.tolist())
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", U.reshape(-1))
    # the mesh contract of a skinned body (shaders/README.md): one segment, no wear. Without it no blood sticks to the hands
    me.uv_layers.new(name="segment").data.foreach_set("uv", np.tile([0.5 / 16, 1.0], len(F) * 4))
    me.polygons.foreach_set("use_smooth", [True] * len(F))
    me.normals_split_custom_set_from_vertices(N.tolist())
    mat = bpy.data.materials.new("arms")
    me.materials.append(mat)
    o = bpy.data.objects.new(old_name, me)
    bpy.context.scene.collection.objects.link(o)
    at = 0
    groups = {f"{b}_{s}": o.vertex_groups.new(name=f"{b}_{s}") for s in "lr" for b in bones}
    for side, w in W:
        for j, b in enumerate(bones):
            for i in np.nonzero(w[:, j])[0]:
                groups[f"{b}_{side}"].add([int(at + i)], float(w[i, j]), "REPLACE")
        at += len(w)
    parent = old.parent
    matrix = old.matrix_world.copy()
    bpy.data.objects.remove(old)
    o.parent = parent
    o.matrix_world = matrix
    o.name = old_name
    o.modifiers.new("Armature", "ARMATURE").object = arm
    for q in list(bpy.data.objects):
        if q.type not in ("MESH", "ARMATURE") and q is not parent:
            bpy.data.objects.remove(q)
    path = OUT / "fp_arms.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_materials="EXPORT", export_tangents=True, export_animations=False,
                              export_cameras=False, export_lights=False, export_extras=False, export_def_bones=False, export_leaf_bone=False)
    tris = 2 * len(F)
    assert keep == [b.name for b in arm.data.bones]
    maps()
    rep = json.loads((OUT / "fp_arms.json").read_text(encoding="utf-8"))
    g = np.stack([V[:, 0], V[:, 2], -V[:, 1]], 1)
    rep.update({"bounds": {"max": g.max(0).round(4).tolist(), "min": g.min(0).round(4).tolist(), "size": np.ptp(g, 0).round(4).tolist()}, "budget_triangles": 60000, "bytes": path.stat().st_size,
                "kind": "forged", "materials": ["arms"], "triangles": tris, "textures": {"size": 4096}, "hand_size_of_life": round(h.size * 1.25, 3),
                "source": "tools/forge/arms/arms.py: hands from the MakeHuman base mesh (CC0), sleeves simulated as cloth; skeleton and rest pose of First Person arms by DJMaesen, CC BY 4.0"})
    rep.pop("hand_scale_assumed", None)
    (OUT / "fp_arms.json").write_text(json.dumps(rep, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print("arms", tris, "triangles", path.stat().st_size, "bytes")


def maps() -> None:
    from PIL import Image
    d = np.load(WORK / "tex.npz")
    S = d["A"].shape[0]
    half = lambda a: a.reshape(S // 2, 2, S // 2, 2, *a.shape[2:]).mean((1, 3)).astype(np.uint8)      # noqa: E731
    Image.fromarray(d["A"][::-1]).save(OUT / "fp_arms_albedo.webp", quality=95, method=2)
    Image.fromarray(d["N"][::-1]).save(OUT / "fp_arms_normal.webp", quality=95, method=2)
    for n, a in (("rough", d["R"]), ("ao", d["O"]), ("mask", d["M"])):
        Image.fromarray(half(a)[::-1]).save(OUT / f"fp_arms_{n}.png", optimize=True)
