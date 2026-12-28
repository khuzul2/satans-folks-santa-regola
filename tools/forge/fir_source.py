#!/usr/bin/env python3
"""Turns Poly Haven's fir saplings (CC0, polyhaven.com/a/fir_sapling_medium, 2.3 million triangles) into what tools/forge/build_firs.py needs:

  assets/forged/textures/tex_fir_boughs/albedo.webp    nine real branches, each pulled straight and seen from above and from the side, with alpha
  content_src/models/fir_skeleton.json                the trunks and branch lines of the three trees, and where each branch picture lies

    python tools/forge/fir_source.py <folder with m.gltf, its .bin, textures/ and twigs_alpha.png at 2k>

The source (about 90 MB) is not in the repository; its results are. Runs where `import bpy` works (pip install bpy scipy), about a minute.
Every needle belongs to the branch it grows on: needle -> nearest twig -> the branch or twig that one starts from.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[2]
OUT_TEX = ROOT / "assets/forged/textures/tex_fir_boughs/albedo.webp"
OUT_JSON = ROOT / "content_src/models/fir_skeleton.json"
UP = np.array([0.0, 1.0, 0.0])
SIZE, PPM, PAD = 2048, 350, 8                    # atlas pixels, pixels per metre of branch, pixels between two pictures
ROWS = [[(0, 35), (0, 0)], [(0, 33), (0, 52), (0, 75)], [(0, 16), (0, 32), (1, 24)]]     # (tree, branch) of each picture
SHADE, SHADE_REACH = 0.36, 0.12                  # how dark a needle deep inside the branch gets, and how far that is felt (m)
THICK = 1.10                                     # needles a touch wider than life: at true width they fall through the alpha cut
MEAN = np.array([0.0540, 0.0660, 0.0405])        # linear mean of the needles, as in tex_pine_needles: the materials' tints are made for it
KEEP = 0.70                                      # share of the scan's own colour differences that stays
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class Source:
    def __init__(self, folder: Path) -> None:
        self.folder = folder
        self.j = json.loads((folder / "m.gltf").read_text())
        self.b = np.memmap(folder / self.j["buffers"][0]["uri"], dtype=np.uint8, mode="r")

    def read(self, i: int) -> np.ndarray:
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        n = NC[a["type"]]
        return np.array(np.frombuffer(self.b, CT[a["componentType"]], a["count"] * n, v.get("byteOffset", 0) + a.get("byteOffset", 0))).reshape(a["count"], n)

    def part(self, tree: int, kind: str) -> dict:
        for p in self.j["meshes"][tree]["primitives"]:
            if self.j["materials"][p["material"]]["name"].endswith(kind):
                pos, uv, tri = self.read(p["attributes"]["POSITION"]), self.read(p["attributes"]["TEXCOORD_0"]), self.read(p["indices"]).reshape(-1, 3)
                u, inv = np.unique(np.round(pos, 5), axis=0, return_inverse=True)
                f = inv.ravel()[tri]
                e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]]])
                n, label = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(u), len(u))), False)
                return {"pos": pos, "uv": uv, "tri": tri, "n": n, "label": label[inv.ravel()]}
        raise KeyError(kind)


def dense(line: np.ndarray, n: int) -> np.ndarray:
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    t = np.linspace(0, s[-1], n)
    return np.stack([np.interp(t, s, line[:, i]) for i in range(3)], 1)


def skeleton(branches: dict) -> tuple[np.ndarray, list[dict]]:
    """Trunk as rows x, y, z, radius; branches as rings of five vertices, from the trunk outward."""
    pos, label = branches["pos"], branches["label"]
    trunk_id = int(np.bincount(label).argmax())
    tv = pos[label == trunk_id]
    trunk = []
    edges = np.linspace(tv[:, 1].min(), tv[:, 1].max(), 40)
    for a, b in zip(edges[:-1], edges[1:]):
        q = tv[(tv[:, 1] >= a - 1e-6) & (tv[:, 1] <= b + 1e-6)]
        if len(q) > 4:
            c = (q.min(0) + q.max(0)) / 2
            trunk.append([*c, float(np.median(np.hypot(q[:, 0] - c[0], q[:, 2] - c[2])))])
    trunk = np.array(trunk)
    out = []
    for k in range(branches["n"]):
        if k == trunk_id:
            continue
        rings = pos[label == k].reshape(-1, 5, 3)
        line = rings[:, :4].mean(1)
        off = [np.hypot(p[0] - np.interp(p[1], trunk[:, 1], trunk[:, 0]), p[2] - np.interp(p[1], trunk[:, 1], trunk[:, 2])) for p in (line[0], line[-1])]
        out.append({"line": line if off[0] <= off[1] else line[::-1], "island": k})
        out[-1]["len"] = float(np.linalg.norm(np.diff(line, axis=0), axis=1).sum())
    return trunk, out


def owners(twigs: dict, trunk: np.ndarray, branches: list[dict]) -> np.ndarray:
    """Branch of every island of the twig mesh; len(branches) stands for the leader."""
    label = twigs["label"]
    size = np.bincount(label)
    order, start = np.argsort(label, kind="stable"), np.r_[0, np.cumsum(size)]
    pts = np.concatenate([dense(b["line"], 80) for b in branches] + [dense(trunk[:, :3], 300)])
    own = np.r_[np.repeat(np.arange(len(branches)), 80), np.full(300, len(branches))]
    todo, got = [int(k) for k in np.where(size > 12)[0]], {}
    for reach in (0.02,) * 6 + (0.1,) * 2:                                  # a twig starts on a branch or on a twig that has one
        tree, new = cKDTree(pts), []
        for k in todo:
            d, i = tree.query(twigs["pos"][order[start[k]:start[k + 1]]])
            if d.min() < reach:
                got[k] = int(own[i[d.argmin()]])
                new.append(k)
        todo = [k for k in todo if k not in got]
        for k in new:
            q = twigs["pos"][order[start[k]:start[k + 1]]]
            pts, own = np.r_[pts, q], np.r_[own, np.full(len(q), got[k])]
    tube = np.isin(label, list(got))
    d, i = cKDTree(twigs["pos"][tube]).query(twigs["pos"], workers=-1)
    to = np.array([got[k] for k in label[tube]])
    best = np.full(twigs["n"], np.inf)
    np.minimum.at(best, label, d)
    hit = np.where(d <= best[label] + 1e-9)[0]
    out = np.zeros(twigs["n"], int)
    out[label[hit]] = to[i[hit]]
    for k, v in got.items():
        out[k] = v
    return out


def straight(pos: np.ndarray, line: np.ndarray, whole: np.ndarray | None = None) -> np.ndarray:
    """The branch pulled straight: along it, to its side, above it. `whole` numbers the pieces that move as one (needles)."""
    p = dense(line, 160)
    k = np.hanning(41)
    k /= k.sum()
    ext = np.pad(p, ((20, 20), (0, 0)), mode="reflect", reflect_type="odd")
    soft = np.stack([np.convolve(ext[:, i], k, "valid") for i in range(3)], 1)
    t = np.linspace(0, np.linalg.norm(np.diff(line, axis=0), axis=1).sum(), 160)
    along = np.gradient(soft, axis=0)
    along /= np.linalg.norm(along, axis=1)[:, None]
    side = np.cross(along, UP)
    side /= np.linalg.norm(side, axis=1)[:, None]
    over = np.cross(side, along)
    at = pos
    if whole is not None:
        cnt = np.bincount(whole)
        at = np.stack([np.bincount(whole, pos[:, i]) / cnt for i in range(3)], 1)[whole]
    i = cKDTree(p).query(at, workers=-1)[1]
    d = pos - p[i]
    return np.stack([t[i] + (d * along[i]).sum(1), (d * side[i]).sum(1), (d * over[i]).sum(1)], 1)


def thicken(q: np.ndarray, whole: np.ndarray) -> np.ndarray:
    cnt = np.bincount(whole)
    mid = np.stack([np.bincount(whole, q[:, i]) / cnt for i in range(3)], 1)
    rel = q - mid[whole]
    far = np.zeros(len(cnt), int)
    order = np.argsort(np.linalg.norm(rel, axis=1), kind="stable")
    far[whole[order]] = order
    way = rel[far]
    way /= np.linalg.norm(way, axis=1)[:, None] + 1e-9
    lengthwise = (rel * way[whole]).sum(1)[:, None] * way[whole]
    return np.where((cnt[whole] < 13)[:, None], mid[whole] + lengthwise + (rel - lengthwise) * THICK, q)


def material(name: str, picture: Path, alpha: Path | None) -> bpy.types.Material:
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    new, link = nt.nodes.new, nt.links.new
    out, emit, tex = new("ShaderNodeOutputMaterial"), new("ShaderNodeEmission"), new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(picture))
    ao, rng, mul = new("ShaderNodeAmbientOcclusion"), new("ShaderNodeMapRange"), new("ShaderNodeMix")
    ao.samples, ao.inputs["Distance"].default_value, rng.inputs["To Min"].default_value = 8, SHADE_REACH, SHADE
    mul.data_type, mul.blend_type, mul.inputs[0].default_value = "RGBA", "MULTIPLY", 1.0
    link(ao.outputs["AO"], rng.inputs["Value"])
    link(tex.outputs["Color"], mul.inputs[6])
    link(rng.outputs[0], mul.inputs[7])
    link(mul.outputs[2], emit.inputs["Color"])
    if alpha is None:
        link(emit.outputs[0], out.inputs[0])
        return m
    cut, clear, mix = new("ShaderNodeTexImage"), new("ShaderNodeBsdfTransparent"), new("ShaderNodeMixShader")
    cut.image = bpy.data.images.load(str(alpha))
    cut.image.colorspace_settings.name = "Non-Color"
    link(cut.outputs["Color"], mix.inputs[0])
    link(clear.outputs[0], mix.inputs[1])
    link(emit.outputs[0], mix.inputs[2])
    link(mix.outputs[0], out.inputs[0])
    return m


def add(pos: np.ndarray, tri: np.ndarray, uv: np.ndarray, mat: bpy.types.Material) -> bpy.types.Object:
    me = bpy.data.meshes.new("m")
    me.from_pydata(pos.tolist(), [], tri.tolist())
    q = uv[tri.ravel()].copy()
    q[:, 1] = 1 - q[:, 1]
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", q.astype(np.float32).ravel())
    me.materials.append(mat)
    ob = bpy.data.objects.new("m", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def compact(part: dict, keep: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    u, inv = np.unique(part["tri"][keep], return_inverse=True)
    return u, inv.reshape(-1, 3)


def scene() -> tuple[bpy.types.Scene, bpy.types.Object]:
    sc = bpy.context.scene
    sc.render.engine, sc.cycles.device, sc.cycles.samples = "CYCLES", "CPU", 32
    sc.cycles.use_denoising, sc.cycles.seed, sc.cycles.transparent_max_bounces = False, 1, 32
    sc.render.film_transparent, sc.render.filter_size = True, 1.0
    sc.view_settings.view_transform, sc.render.image_settings.color_mode = "Standard", "RGBA"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc, cam


def shoot(sc: bpy.types.Scene, cam: bpy.types.Object, size: tuple[int, int], at: tuple, turn: tuple, path: Path) -> Image.Image:
    sc.render.resolution_x, sc.render.resolution_y = size
    cam.data.ortho_scale, cam.location, cam.rotation_euler = max(size) / PPM, at, turn
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    return Image.open(path).convert("RGBA").copy()


def recolour(atlas: np.ndarray) -> np.ndarray:
    """Mean and spread of the needles to those of our painted boughs; transparent texels take the mean, so that far mips do not go black."""
    rgb, a = atlas[..., :3].astype(np.float32) / 255, atlas[..., 3].astype(np.float32) / 255
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    leaf = (a > 0.5) & (rgb[..., 1] > rgb[..., 0])
    mean = lin[leaf].mean(0)
    grey = (lin / mean).mean(-1, keepdims=True)
    lin = MEAN * (grey * (1 - KEEP) + lin / mean * KEEP)
    lin = np.where((a > 0.02)[..., None], lin, MEAN * 0.8)
    out = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.clip(lin, 0, 1) ** (1 / 2.4) - 0.055)
    return (np.dstack([out, a]) * 255 + 0.5).astype(np.uint8)


def main() -> None:
    src = Source(Path(sys.argv[1]))
    tmp = Path(sys.argv[1]) / "shots"
    tmp.mkdir(exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc, cam = scene()
    tex = src.folder / "textures/fir_sapling_medium_"
    leaf = material("leaf", Path("%stwigs_diff_2k.jpg" % tex), src.folder / "twigs_alpha.png")
    wood = material("wood", Path("%sbranches_diff_2k.jpg" % tex), None)
    trees = []
    for i in range(len(src.j["meshes"])):
        twigs, branches = src.part(i, "twigs"), src.part(i, "branches")
        trunk, lines = skeleton(branches)
        trees.append({"twigs": twigs, "branches": branches, "trunk": trunk, "lines": lines, "own": owners(twigs, trunk, lines)})
    boughs, jobs, y = [], [], 0
    for row in ROWS:                                                        # lay everything out before the slow part
        x, tallest = 0, 0
        for ti, k in row:
            t, b = trees[ti], trees[ti]["lines"][k]
            u, tri = compact(t["twigs"], t["own"][t["twigs"]["label"][t["twigs"]["tri"][:, 0]]] == k)
            piece = np.unique(t["twigs"]["label"][u], return_inverse=True)[1].ravel()
            small = np.bincount(piece)[piece] < 13
            q = np.where(small[:, None], straight(t["twigs"]["pos"][u], b["line"], piece), straight(t["twigs"]["pos"][u], b["line"]))
            pulled = [np.linalg.norm(at[tri] - at[np.roll(tri, 1, axis=1)], axis=2).max(1) for at in (q, t["twigs"]["pos"][u])]
            tri = tri[pulled[0] < 1.5 * pulled[1] + 0.005]                  # far out in a bend a twig would be drawn into a thread
            q = thicken(q, piece)
            wu, wtri = compact(t["branches"], t["branches"]["label"][t["branches"]["tri"][:, 0]] == b["island"])
            end, half = float(q[:, 0].max()) + 0.01, float(np.abs(q[:, 1]).max()) + 0.01
            low, high = float(q[:, 2].min()) - 0.01, float(q[:, 2].max()) + 0.01
            w, h_top, h_side = (round(v * PPM) for v in (end, 2 * half, high - low))
            boughs.append({"length": round(b["len"], 4), "end": round(end, 4), "half": round(half, 4), "low": round(low, 4), "high": round(high, 4),
                           "leaves_from": round(float(np.quantile(q[:, 0], 0.005)), 4), "top_px": [x, y, w, h_top], "side_px": [x, y + h_top + PAD, w, h_side]})
            jobs.append(((q, tri, t["twigs"]["uv"][u], leaf), (straight(t["branches"]["pos"][wu], b["line"]), wtri, t["branches"]["uv"][wu], wood)))
            x += w + PAD
            tallest = max(tallest, h_top + h_side + 2 * PAD)
        print("row ends at x %d, y %d" % (x - PAD, y + tallest - PAD))
        if x - PAD > SIZE or y + tallest - PAD > SIZE:
            raise SystemExit("the pictures do not fit into %d" % SIZE)
        y += tallest
    atlas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    for g, parts in zip(boughs, jobs):
        obs = [add(*p) for p in parts]
        mid = g["end"] / 2
        top = shoot(sc, cam, tuple(g["top_px"][2:]), (mid, 0, 10), (0, 0, 0), tmp / "top.png")
        side = shoot(sc, cam, tuple(g["side_px"][2:]), (mid, -10, (g["low"] + g["high"]) / 2), (math.pi / 2, 0, 0), tmp / "side.png")
        for o in obs:
            bpy.data.objects.remove(o)
        atlas.paste(top, tuple(g["top_px"][:2]))
        atlas.paste(side, tuple(g["side_px"][:2]))
    out = recolour(np.asarray(atlas))
    OUT_TEX.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out, "RGBA").save(OUT_TEX.with_suffix(".png"))
    rows = [{"trunk": np.round(t["trunk"], 4).tolist(), "branches": [np.round(dense(b["line"], 7), 4).tolist() for b in t["lines"]]} for t in trees]
    OUT_JSON.write_text(json.dumps({"_comment": "Written by tools/forge/fir_source.py from Poly Haven's fir_sapling_medium (CC0). Metres, Y up. trunk: x, y, z, radius; "
                                    "branches: points from the trunk outward; boughs: the pictures in tex_fir_boughs, in pixels, and what they span in metres.",
                                    "atlas": SIZE, "boughs": boughs, "trees": rows}) + "\n", newline="\n")
    print("cover %.3f" % (out[..., 3] > 107).mean())


main()
