#!/usr/bin/env python3
"""Turns Poly Haven's fir saplings (CC0, polyhaven.com/a/fir_sapling_medium, 2.3 million triangles) into what tools/forge/build_firs.py needs:

  assets/forged/textures/tex_fir_boughs/albedo.webp   seven real branches, each pulled straight and seen from above and from the side, with alpha
  content_src/models/fir_skeleton.json                the trunks and branch lines of the three trees, and where each branch picture lies

    python tools/forge/fir_source.py <folder with m.gltf, its .bin, textures/ and twigs_alpha.png at 2k>

The source (about 90 MB) is not in the repository; its results are. Runs where `import bpy` works (pip install bpy scipy), about a minute.
Every needle belongs to the branch it grows on: needle -> nearest twig -> the branch or twig that one starts from.
The source's needles are ten centimetres long, four times life, which shows right in front of the face. So every few of them
become a shoot of the same direction, set with fine needles, and the twigs get such needles too (`shoots`). These are a little longer than
life: at true size (2.4 cm) they run together from a few metres on, and the outlines go soft.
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
SIZE, PPM, PAD = (4096, 2048), 535, 8            # atlas pixels, pixels per metre of branch, pixels between two pictures
BOUGHS = [(0, 35), (0, 33), (0, 52), (0, 75), (0, 16), (0, 32), (1, 24)]                      # (tree, branch) of each pair of pictures
ROWS = {"top_px": [(0, 1, 5), (2, 6, 4, 3)], "side_px": [(0, 1, 3), (2, 4, 6, 5)]}             # how they lie in the atlas, by their place in BOUGHS
SHADE, SHADE_REACH = 0.36, 0.07                  # how dark a needle deep inside the branch gets, and how far that is felt (m)
NEEDLE, WIDE = 0.036, 1.1                        # length of a needle (m), and how much wider than the source's in proportion
THIN = 0.5                                       # the source's wood is as thick as a thumb: the long needles no longer hide that
ROOT_DARK, TIP_LIGHT, UNEVEN = 0.45, 1.2, 0.25    # the light on a needle from foot to tip, and how much one differs from the next: seen from two steps this keeps them apart
EVERY, SHOOT, PER_M = 9, (0.9, 1.4), 215         # every how many of the source's needles becomes a shoot, how long against the needle, and needles on a metre
AROUND, OLD = 0.35, 1.4                          # on stem and twigs: the share of needles combed to the sides, and how much closer they stand than on a shoot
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


def straight(pos: np.ndarray, line: np.ndarray, held: np.ndarray | None = None) -> np.ndarray:
    """The branch pulled straight: along it, to its side, above it. `held`: for each place the point that carries it, so that a twig moves as one."""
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
    at = pos if held is None else held
    i = cKDTree(p).query(at, workers=-1)[1]
    d = pos - p[i]
    return np.stack([t[i] + (d * along[i]).sum(1), (d * side[i]).sum(1), (d * over[i]).sum(1)], 1)


def twig_lines(pos: np.ndarray, piece: np.ndarray, small: np.ndarray) -> np.ndarray:
    """120 points along each twig, from its foot; the source has it as rings of six vertices and a tip."""
    out = []
    for k in np.unique(piece[~small]):
        v = pos[piece == k]
        out.append(dense(np.concatenate([v[:len(v) // 6 * 6].reshape(-1, 6, 3).mean(1), v[len(v) // 6 * 6:][-1:]]), 120))
    return np.array(out)


def carried(pos: np.ndarray, piece: np.ndarray, small: np.ndarray, line: np.ndarray) -> np.ndarray:
    """For each vertex the point of the branch's own wood that carries its twig, over the twigs between."""
    lines = twig_lines(pos, piece, small)
    foot, todo = np.zeros((len(lines), 3)), list(range(len(lines)))
    pts, own = dense(line, 300), np.full(300, -1)
    while todo:                                                             # the nearest first: a twig on a twig is held where that one is
        d, i = cKDTree(pts).query(lines[todo, 0])
        k = todo.pop(int(d.argmin()))
        at = int(i[d.argmin()])
        foot[k] = pts[at] if own[at] < 0 else foot[own[at]]
        pts, own = np.concatenate([pts, lines[k]]), np.r_[own, np.full(120, k)]
    names = np.unique(piece[~small])
    out = foot[np.searchsorted(names, np.where(small, names[0], piece))]
    mid = np.stack([np.bincount(piece, pos[:, i]) / np.bincount(piece) for i in range(3)], 1)[piece[small]]
    out[small] = foot[cKDTree(lines.reshape(-1, 3)).query(mid)[1] // 120]
    return out


def shoots(q: np.ndarray, tri: np.ndarray, uv: np.ndarray, piece: np.ndarray, small: np.ndarray, length_of: float, rng: np.random.Generator) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """The branch with fine needles. q is pulled straight: along the branch, to its side, up. Returns places, triangles, picture places and light."""
    order = np.argsort(piece[small], kind="stable")
    own = np.where(small)[0][order].reshape(-1, 10)                         # a needle: ten vertices, the same way round in all of them
    lines = twig_lines(q, piece, small)
    d, near = cKDTree(lines.reshape(-1, 3)).query(q[own].reshape(-1, 3))
    d, near = d.reshape(-1, 10), near.reshape(-1, 10)
    n, foot = np.arange(len(own)), d.argmin(1)
    base, on, at_line = q[own][n, foot], near[n, foot] // 120, near[n, foot] % 120
    way = q[own][n, np.linalg.norm(q[own] - base[:, None], axis=2).argmax(1)] - base
    length = np.linalg.norm(way, axis=1)
    # model needles, straight along x from their foot, one unit long: a dozen of the source's own with their pictures, whose greens differ
    models = np.argsort(length)[(np.linspace(0.3, 0.7, 12) * len(length)).astype(int)]
    model, back = [], np.full(len(q), -1)
    for i in models:
        rel, ex = q[own[i]] - base[i], way[i] / length[i]
        ey = np.linalg.svd(rel - (rel @ ex)[:, None] * ex)[2][0]
        model.append(np.stack([rel @ ex, (rel @ ey - np.median(rel @ ey)) * WIDE, (rel @ np.cross(ex, ey)) * 0.5], 1) / length[i])
    model = np.array(model)
    back[own[models[0]]] = np.arange(10)
    model_tri = back[tri[(back[tri] >= 0).all(1)]]
    twig = np.where(~small)[0]
    q = q.copy()
    for k in np.unique(piece[twig]):
        v = np.where(piece == k)[0]
        v = v[:len(v) // 6 * 6].reshape(-1, 6)
        q[v] = q[v].mean(1, keepdims=True) + (q[v] - q[v].mean(1, keepdims=True)) * THIN
    back[:] = -1
    back[twig] = np.arange(len(twig))
    out_p, out_t, out_uv, out_l, count = [q[twig]], [back[tri[(back[tri] >= 0).all(1)]]], [uv[twig]], [np.ones(len(twig))], len(twig)
    bark = uv[twig[len(twig) // 2]]

    def add_on(p: np.ndarray, t: np.ndarray, c: np.ndarray, light: np.ndarray) -> None:
        nonlocal count
        out_p.append(p)
        out_t.append(t + count)
        out_uv.append(c)
        out_l.append(light)
        count += len(p)

    def clothe(line: np.ndarray, start: float, thick: tuple[float, float] | None) -> None:
        """Needles along a line, combed to both sides with some on top; with `thick` also the wood it needs, from foot to tip."""
        run = np.gradient(line, axis=0)
        run /= np.linalg.norm(run, axis=1)[:, None]
        side = np.cross(run, [0.0, 0.0, 1.0])
        side /= np.linalg.norm(side, axis=1)[:, None] + 1e-9
        up = np.cross(side, run)
        t = np.linspace(0, 1, len(line))
        if thick:
            a = np.arange(3) * math.tau / 3
            r = np.linspace(*thick, len(line))[:, None, None]
            i, j = (np.arange(len(line) - 1)[:, None] * 3 + np.arange(3)).ravel(), (np.arange(len(line) - 1)[:, None] * 3 + (np.arange(3) + 1) % 3).ravel()
            add_on((line[:, None] + r * (np.cos(a)[None, :, None] * side[:, None] + np.sin(a)[None, :, None] * up[:, None])).reshape(-1, 3),
                   np.concatenate([np.stack([i, j, j + 3], 1), np.stack([i, j + 3, i + 3], 1)]), np.tile(bark, (3 * len(line), 1)), np.ones(3 * len(line)))
        m = max(int(np.linalg.norm(np.diff(line, axis=0), axis=1).sum() * PER_M * (1 if thick else OLD) * (1 - start)), 8)
        at = start + (1 - start) * (np.arange(m) + rng.uniform(0, 1, m)) / m
        f, s, u, where = (np.stack([np.interp(at, t, v[:, j]) for j in range(3)], 1) for v in (run, side, up, line))
        flat, lowest = (0.72, 60) if thick else (AROUND, 150)                                       # on old wood they stand all round and hide it from the side too
        turn = np.where(rng.random(m) < flat, rng.normal(math.radians(82), 0.22, m), rng.uniform(0, math.radians(lowest), m)) * np.where(np.arange(m) % 2, 1, -1)
        lean = np.radians(rng.normal(58, 7, m)) * (1 - 0.55 * np.clip((at - 0.8) / 0.2, 0, 1))      # toward the tip they lean forward
        x = np.cos(lean)[:, None] * f + np.sin(lean)[:, None] * (np.sin(turn)[:, None] * s + np.cos(turn)[:, None] * u)
        y = np.cross(u, x)                                                                          # their broad side looks up
        y /= np.linalg.norm(y, axis=1)[:, None] + 1e-9
        size = NEEDLE * rng.uniform(0.82, 1.1, m) * np.clip(0.6 + (at - start) * 3, 0, 1) * np.clip(1.25 - 0.45 * at, 0, 1)
        kind = rng.integers(len(models), size=m)
        g = model[kind] * size[:, None, None]
        p = where[:, None] + g[..., :1] * x[:, None] + g[..., 1:2] * y[:, None] + g[..., 2:] * np.cross(x, y)[:, None]
        light = np.exp(rng.normal(0, UNEVEN, m))[:, None] * (ROOT_DARK + (TIP_LIGHT - ROOT_DARK) * np.clip(model[kind, :, 0], 0, 1))
        add_on(p.reshape(-1, 3), (model_tri[None] + np.arange(m)[:, None, None] * 10).reshape(-1, 3), uv[own[models[kind]]].reshape(-1, 2), light.ravel())

    def shoot(at: np.ndarray, to: np.ndarray, l: float) -> None:
        to = to * np.array([1.0, 1.0, 0.55]) + rng.normal(0, 0.10, 3)       # the sprays of a fir lie flat
        bend = np.array([0.25, 0.0, -0.10]) + rng.normal(0, 0.06, 3)        # its tip turns outward along the branch and sinks a little
        t = np.linspace(0, 1, 6)[:, None]
        clothe(at + (to / np.linalg.norm(to) * t + bend * t * t * 0.5) * l, 0.04, (0.0016, 0.0007))

    first = min(line[0, 0] for line in lines)                               # the branch's own wood, from where its first twig stands
    stem = np.stack([np.linspace(first, length_of, 60), np.zeros(60), np.zeros(60)], 1)
    clothe(stem, 0.0, None)
    for j, x in enumerate(np.arange(first + 0.03, length_of, 0.05)):
        shoot(np.array([x, 0.0, 0.0]), np.array([0.6, 1.0 if j % 2 else -1.0, rng.uniform(0.0, 0.5)]) / 1.2, rng.uniform(0.07, 0.13))
    for k, line in enumerate(lines):
        clothe(line, 0.12, None)                                            # old wood near the foot of a twig is bare
        i = np.where((on == k) & (length > 0.03))[0]
        left = np.cross(line[-1] - line[0], [0.0, 0.0, 1.0])
        for j, half in enumerate((i[way[i] @ left > 0], i[way[i] @ left <= 0])):            # each side of the twig in even steps
            half = half[np.argsort(at_line[half], kind="stable")]
            for i in half[j * EVERY // 2::EVERY]:
                shoot(line[at_line[i]], way[i] / length[i], length[i] * rng.uniform(*SHOOT))
    return np.concatenate(out_p), np.concatenate(out_t), np.concatenate(out_uv), np.concatenate(out_l)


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
    lit, own = new("ShaderNodeMix"), new("ShaderNodeVertexColor")
    own.layer_name, lit.data_type, lit.blend_type, lit.inputs[0].default_value = "light", "RGBA", "MULTIPLY", 1.0
    link(mul.outputs[2], lit.inputs[6])
    link(own.outputs["Color"], lit.inputs[7])
    link(lit.outputs[2], emit.inputs["Color"])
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


def add(pos: np.ndarray, tri: np.ndarray, uv: np.ndarray, mat: bpy.types.Material, light: np.ndarray | None = None) -> bpy.types.Object:
    me = bpy.data.meshes.new("m")
    me.from_pydata(pos.tolist(), [], tri.tolist())
    q = uv[tri.ravel()].copy()
    q[:, 1] = 1 - q[:, 1]
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", q.astype(np.float32).ravel())
    grey = np.ones((len(pos), 4), np.float32)
    if light is not None:
        grey[:, :3] = light[:, None]
    me.color_attributes.new(name="light", type="FLOAT_COLOR", domain="POINT").data.foreach_set("color", grey.ravel())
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
    boughs, jobs = [], []
    for ti, k in BOUGHS:
        t, b = trees[ti], trees[ti]["lines"][k]
        u, tri = compact(t["twigs"], t["own"][t["twigs"]["label"][t["twigs"]["tri"][:, 0]]] == k)
        piece = np.unique(t["twigs"]["label"][u], return_inverse=True)[1].ravel()
        small = np.bincount(piece)[piece] < 13
        pos = t["twigs"]["pos"][u]
        q, tri, uv, light = shoots(straight(pos, b["line"], carried(pos, piece, small, b["line"])), tri, t["twigs"]["uv"][u], piece, small, b["len"], np.random.default_rng(1000 * ti + k))
        wu, wtri = compact(t["branches"], t["branches"]["label"][t["branches"]["tri"][:, 0]] == b["island"])
        end, half = float(q[:, 0].max()) + 0.01, float(np.abs(q[:, 1]).max()) + 0.01
        boughs.append({"length": round(b["len"], 4), "end": round(end, 4), "half": round(half, 4), "low": round(float(q[:, 2].min()) - 0.01, 4),
                       "high": round(float(q[:, 2].max()) + 0.01, 4), "leaves_from": round(float(np.quantile(q[:, 0], 0.005)), 4)})
        jobs.append(((q, tri, uv, leaf, light), (straight(t["branches"]["pos"][wu], b["line"]) * np.array([1.0, THIN, THIN]), wtri, t["branches"]["uv"][wu], wood)))
    y = 0
    for view, rows in ROWS.items():                                         # lay everything out before the slow part
        for row in rows:
            x, tallest = 0, 0
            for i in row:
                g = boughs[i]
                w, h = round(g["end"] * PPM), round((2 * g["half"] if view == "top_px" else g["high"] - g["low"]) * PPM)
                g[view] = [x, y, w, h]
                x, tallest = x + w + PAD, max(tallest, h + PAD)
            y += tallest
            print("row ends at x %d, y %d" % (x - PAD, y - PAD))
            if x - PAD > SIZE[0] or y - PAD > SIZE[1]:
                raise SystemExit("the pictures do not fit into %d x %d" % SIZE)
    atlas = Image.new("RGBA", SIZE, (0, 0, 0, 0))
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
