"""The five named stones of the valley: a cock's foot, a mule's back, a heel, an axe and a standing messenger, each a boulder that
people swear is a devil turned to stone (LORE-1; game-design.md 3, art-direction.md 7).

    python tools/gd.py forge tools/forge/forge_named_stones.py content_src/models/named_stones.json              (all five)
    python tools/gd.py forge tools/forge/forge_named_stones.py content_src/models/named_stones.json stone_ponti  (ids that start so)

Writes assets/forged/props/named_stones/<id>.glb + .json. Deterministic. Metres; Z up in Blender is Y up in the .glb; north (+Y in
Blender) is Godot's -Z. Origin on the ground in the middle of the foot; the foot goes 0.7 m or more below it. Then run
tools/import/prop_materials.py, which puts mat_tonalite and mat_stone_moss on the two slots, and import. The moss grows on the side
that looks north where the stone stands: turn a stone in content_src/world/named_stones.json, and it has to be forged again.

How a stone is made: convex blocks give the outline, rock_sdf.py breaks and weathers them, the dense surface is reduced to the
triangle target (the reduction keeps planes and edges, so broken faces stay flat), edges are marked sharp where the rock is fresh
and left soft where it is weathered, and the moss of the north side is cut in along its own border as a second slot.
The report's `solids` are the convex pieces for the collision, as points in Godot axes.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
import bmesh  # after bpy: the bpy module of pip only offers bmesh once it is loaded
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import rock_sdf as rs  # noqa: E402

OUT = fc.PROPS_OUT / "named_stones"
STEP = 0.015                                # metres between the points of the sculpting grid
SLOTS = {"stone_rock": "#5A5A57", "stone_moss": "#3A4434"}
WARP = [[0.95, 0.050], [0.34, 0.011]]       # how far from true the blocks' faces run: [metres from hump to hump, metres]
PLACES = fc.ROOT / "content_src" / "world" / "named_stones.json"
FOOT_Z = -0.12                              # below this the rock is in the earth
SOLID_POINTS = 190                          # collision points of one stone, all pieces together


# ------------------------------------------------------------------------------------------------- sculpting

def limb_hulls(b: dict, seed: list[int]) -> list[np.ndarray]:
    rng = np.random.default_rng(seed)
    st = np.array(b["stations"], dtype=np.float64)
    rings = []
    for i in range(len(st)):
        t = st[min(i + 1, len(st) - 1), :3] - st[max(i - 1, 0), :3]
        rings.append(rs.ring(st[i, :3], t, st[i, 3], st[i, 4], b.get("sides", 6), b.get("turn", 0.0), rng, b.get("rough", 0.1)))
    return [np.concatenate((rings[i], rings[i + 1])) for i in range(len(rings) - 1)]


def slab_hull(b: dict) -> list[np.ndarray]:
    """A block that is seen from the south as `outline` (x, z): `thick` metres deep to either side of its middle `y`, less by a third
    along the outline, so that it is no board."""
    o = np.array(b["outline"], dtype=np.float64)
    mid = o.mean(axis=0)
    y, t = b.get("y", 0.0), b["thick"]
    lean = b.get("lean", 0.0)                                   # the southern face is this much smaller than the northern one
    rows = []
    for share, deep in ((1.0, 0.45), (0.66, 1.0)):
        for side in (-1.0, 1.0):
            q = mid + (o - mid) * share * (1.0 + 0.5 * lean * side * deep)
            rows.append(np.column_stack((q[:, 0], np.full(len(q), y + side * deep * t), q[:, 1])))
    return [np.concatenate(rows)]


def block_hulls(rec: dict) -> dict[str, list[np.ndarray]]:
    out: dict[str, list[np.ndarray]] = {}
    for k, b in enumerate(rec["blocks"]):
        if "stations" in b:
            out[b["name"]] = limb_hulls(b, [rec["seed"], 500 + k])
        elif "outline" in b:
            out[b["name"]] = slab_hull(b)
        elif "points" in b:
            out[b["name"]] = [np.array(b["points"], dtype=np.float64)]
    size = np.array(rec.get("scale", (1.0, 1.0, 1.0)))          # stretches the blocks, not the breaks and layers in them
    return {name: [h * size for h in hulls] for name, hulls in out.items()}


def block_out(rec: dict, step: float) -> rs.Field:
    """The outline: convex blocks, hollows, and the breaks that are part of it."""
    fld = rs.Field(rec["box"][0], rec["box"][1], step, rec["seed"], rec.get("warp", WARP))
    hulls = block_hulls(rec)
    size = np.array(rec.get("scale", (1.0, 1.0, 1.0)))
    for k, b in enumerate(rec["blocks"]):
        rng = np.random.default_rng([rec["seed"], 600 + k])
        if b["kind"] == "break":
            fld.split_off(np.array(b["at"]) * size, np.array(b["n"]) / size, b["r"])
            continue
        for h in hulls[b["name"]]:
            half = len(h) // 2
            axis = rs.unit(h[half:].mean(axis=0) - h[:half].mean(axis=0)) if "stations" in b else None
            if b["kind"] == "hollow":
                fld.cut(h, b.get("edge", 0.05), b.get("blend", 0.05))
            else:
                fld.add(h, b.get("edge", 0.02), b.get("blend", 0.03), rs.broken_faces(h, b.get("cuts", 9), b.get("bite", 0.12), rng, axis))
    return fld


def break_edges(fld: rs.Field, c: dict, key: int) -> None:
    fld.chips(c["count"], c["size"], c["share"], key, c.get("bulge", 0.01), c.get("tilt", 0.2), c.get("low", 0.0), c.get("z", (-0.1, 9.0)))


def sculpt(rec: dict, step: float) -> tuple[rs.Field, np.ndarray, np.ndarray]:
    """The whole stone as a field; and the fields of the moss (above 0: moss) and of how weathered the surface is (0 to 1)."""
    fld = block_out(rec, step)
    fld.settle()
    for r in rec.get("rounds", []):
        fld.round_off(r["at"], r["reach"], r["radius"])
    fld.joints(rec["joints"], 1)
    for i, s in enumerate(rec["sheets"]):
        fld.sheets(s, 100 + i)
    fld.even()
    for i, f in enumerate(rec["faces"]):
        break_edges(fld, f, 200 + i)
    w = rec["weather"]
    fld.weather(w["radius"], w["base"], w["top"], w["z"][0], w["z"][1])
    for i, f in enumerate(rec["chips"]):
        break_edges(fld, f, 300 + i)
    fld.wear()
    fld.skin(rec.get("skin", 0.006), 0.17, 400)
    soft = fld.blur(0.10)
    up = fld.up(soft)
    worn = (rs.smoothstep(0.1, 0.8, up) * rs.smoothstep(w["z"][0], w["z"][1], fld.x[2])).astype(np.float32)
    moss = moss_field(fld, rec["moss"], soft, up, north_of(rec["id"]))
    fld.f -= rec["moss"]["thick"] * rs.smoothstep(-0.04, 0.10, moss).astype(np.float32)
    return fld, moss, worn


def north_of(stone: str) -> tuple[float, float]:
    """Where north is for a stone as it stands in the valley, in Blender's x and y. Pontirol has four places and hardly turns between
    them: his is the model's own north."""
    places = next(s["places"] for s in fc.load_json(PLACES)["stones"] if s["id"] == stone)
    yaw = math.radians(places[0]["yaw"]) if len(places) == 1 else 0.0
    return math.sin(yaw), math.cos(yaw)


def moss_field(fld: rs.Field, m: dict, soft: np.ndarray, up: np.ndarray, to_north: tuple[float, float]) -> np.ndarray:
    """Moss sits on the side that never sees the sun, on what faces the sky there and in the hollows; it thins out upward."""
    g = np.gradient(soft, fld.step)
    size = np.maximum(np.sqrt(g[0] ** 2 + g[1] ** 2 + g[2] ** 2), 1e-4)
    north = (np.float32(to_north[0]) * g[0] + np.float32(to_north[1]) * g[1]) / size
    hollow = np.clip((fld.f - soft) * -12.0, -0.3, 0.4)            # negative on ridges, positive in creases
    lean = 0.95 * north + 0.38 * np.maximum(up, 0.0) - 0.55 * np.maximum(-up, 0.0)
    spots = 0.55 * fld.noise(0.75, 410) + 0.28 * fld.noise(0.28, 411) + 0.14 * fld.noise(0.12, 412)
    return (lean - m["need"] + m["spots"] * spots - hollow * 0.5 - m["thin"] * np.maximum(fld.x[2] - m["from"], 0.0)).astype(np.float32)


# --------------------------------------------------------------------------------------------- mesh work

def reduce(v: np.ndarray, quads: np.ndarray, target: int) -> tuple[np.ndarray, np.ndarray]:
    """Drops loose crumbs, then collapses edges until about `target` triangles are left. Flat faces give up theirs first."""
    me = bpy.data.meshes.new("dense")
    me.from_pydata(v.tolist(), [], quads.tolist())
    obj = bpy.data.objects.new("dense", me)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("reduce", "DECIMATE")
    mod.ratio = target / (2.0 * len(quads))
    mod.use_collapse_triangulate = True
    done = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    done.calc_loop_triangles()
    nv = np.empty(len(done.vertices) * 3, dtype=np.float32)
    done.vertices.foreach_get("co", nv)
    nt = np.empty(len(done.loop_triangles) * 3, dtype=np.int32)
    done.loop_triangles.foreach_get("vertices", nt)
    bpy.data.objects.remove(obj)
    return nv.reshape(-1, 3).astype(np.float64), nt.reshape(-1, 3)


def rooted_parts(v: np.ndarray, faces: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Only what stands in the earth: a chip that was cut free all round would hang in the air."""
    label = np.arange(len(v))
    while True:
        low = label[faces].min(axis=1)
        new = label.copy()
        for k in range(faces.shape[1]):
            np.minimum.at(new, faces[:, k], low)
        new = new[new]
        if np.array_equal(new, label):
            break
        label = new
    lowest = np.full(len(v), 9.0)
    np.minimum.at(lowest, label, v[:, 2])
    keep = lowest[label[faces[:, 0]]] < -0.30
    used = np.unique(faces[keep])
    index = np.full(len(v), -1)
    index[used] = np.arange(len(used))
    return v[used], index[faces[keep]]


def cut_along(v: np.ndarray, tris: np.ndarray, m: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Cuts the triangles where `m` (one value per vertex) crosses 0. Returns vertices, triangles, and per triangle whether m > 0."""
    m = np.where(np.abs(m) < 0.02, 0.0, m)                      # a border that runs past a vertex goes through it: no slivers
    verts = [p for p in v]
    made: dict[tuple[int, int], int] = {}

    def between(a: int, b: int) -> int:
        key = (min(a, b), max(a, b))
        if key not in made:
            t = m[a] / (m[a] - m[b])
            verts.append(v[a] + (v[b] - v[a]) * t)
            made[key] = len(verts) - 1
        return made[key]

    out, side = [], []
    for t in tris:
        s = [0 if m[i] == 0.0 else (1 if m[i] > 0.0 else -1) for i in t]
        if min(s) >= 0 or max(s) <= 0:
            out.append(tuple(t))
            side.append(max(s) > 0)
            continue
        for want in (1, -1):
            poly = []
            for k in range(3):
                a, b = int(t[k]), int(t[(k + 1) % 3])
                if s[k] * want >= 0:
                    poly.append(a)
                if s[k] * s[(k + 1) % 3] < 0:
                    poly.append(between(a, b))
            for k in range(1, len(poly) - 1):
                out.append((poly[0], poly[k], poly[k + 1]))
                side.append(want > 0)
    return np.array(verts), np.array(out), np.array(side)


def tidy(v: np.ndarray, tris: np.ndarray, side: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Takes out folded pairs: two triangles on the same three points, which the reduction can leave behind."""
    names, count = np.unique(np.sort(tris, axis=1), axis=0, return_counts=True)
    double = {tuple(n) for n in names[count > 1]}
    keep = np.array([len(set(t)) == 3 and tuple(sorted(t)) not in double for t in tris.tolist()])
    used = np.unique(tris[keep])
    index = np.full(len(v), -1)
    index[used] = np.arange(len(used))
    return v[used], index[tris[keep]], side[keep]


def drop_spots(tris: np.ndarray, side: np.ndarray, v: np.ndarray, least: float) -> np.ndarray:
    """Turns patches of moss (or of bare rock within it) smaller than `least` square metres over to what lies round them."""
    area = np.linalg.norm(np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]]), axis=1) / 2.0
    side = side.copy()
    edges: dict[tuple[int, int], list[int]] = {}
    for i, t in enumerate(tris):
        for k in range(3):
            a, b = int(t[k]), int(t[(k + 1) % 3])
            edges.setdefault((min(a, b), max(a, b)), []).append(i)
    near: list[list[int]] = [[] for _ in tris]
    for pair in edges.values():
        for i in pair:
            near[i].extend(j for j in pair if j != i)
    for value in (True, False):
        seen = np.zeros(len(tris), dtype=bool)
        for start in range(len(tris)):
            if seen[start] or side[start] != value:
                continue
            patch, todo = [], [start]
            seen[start] = True
            while todo:
                i = todo.pop()
                patch.append(i)
                for j in near[i]:
                    if not seen[j] and side[j] == value:
                        seen[j] = True
                        todo.append(j)
            if area[patch].sum() < least:
                side[patch] = not value
    return side


def scree(rec: dict, body: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Broken pieces of the same rock round the foot, each reaching well into the earth so that none hangs over a slope."""
    s = rec["scree"]
    rng = np.random.default_rng([rec["seed"], 700])
    low = body[(body[:, 2] > -0.10) & (body[:, 2] < 0.35)]
    verts, tris = [], []
    base = 0
    for i in range(s["count"]):
        a = math.radians(rng.uniform(*s["sides"][i % len(s["sides"])]))          # degrees from east, against the clock
        d = np.array((math.cos(a), math.sin(a)))
        across = np.abs(low[:, 0] * -d[1] + low[:, 1] * d[0]) < 0.25
        ahead = low[:, :2] @ d
        reach = float(ahead[across & (ahead > 0)].max()) if (across & (ahead > 0)).any() else 0.6
        r = s["size"][0] + (s["size"][1] - s["size"][0]) * rng.random() ** 2.2
        at = d * (reach + r * rng.uniform(0.0, 0.9) + s["spread"] * rng.random() ** 2.0)
        n = int(rng.integers(9, 13))
        p = rng.normal(size=(n, 3))
        p = p / np.linalg.norm(p, axis=1)[:, None] * rng.uniform(0.86, 1.0, size=(n, 1))
        p *= np.array((rng.uniform(0.8, 1.25), rng.uniform(0.6, 0.95), rng.uniform(0.45, 0.75))) * r
        turn, tilt = rng.uniform(0, math.tau), rng.uniform(-0.45, 0.45)
        rz = np.array(((math.cos(turn), -math.sin(turn), 0), (math.sin(turn), math.cos(turn), 0), (0, 0, 1)))
        rx = np.array(((1, 0, 0), (0, math.cos(tilt), -math.sin(tilt)), (0, math.sin(tilt), math.cos(tilt))))
        p = p @ rx.T @ rz.T
        p[:, 2] += r * rng.uniform(0.02, 0.28)
        p[:, 2] = np.where(p[:, 2] < -0.02, np.minimum(p[:, 2] * 2.0, -0.10) - 0.55 * r - 0.10, p[:, 2])
        p[:, :2] += at
        q, t = hull_mesh(p)
        q, t, _ = tidy(q, t, np.zeros(len(t), dtype=bool))
        verts.append(q)
        tris.append(t + base)
        base += len(q)
    return np.concatenate(verts), np.concatenate(tris)


def hull_mesh(points: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Triangles of a convex hull, in an order that depends on the points alone."""
    planes = rs.hull_planes(points)
    tris = []
    used: list[int] = []
    for n in planes:
        on = [i for i in range(len(points)) if abs(points[i] @ n[:3] - n[3]) < 1e-3]
        c = points[on].mean(axis=0)
        u = rs.unit(points[on[0]] - c)
        w = np.cross(n[:3], u)
        on.sort(key=lambda i: math.atan2((points[i] - c) @ w, (points[i] - c) @ u))
        for k in range(1, len(on) - 1):
            tris.append((on[0], on[k], on[k + 1]))
        used += on
    keep = sorted(set(used))
    return points[keep], np.array([[keep.index(i) for i in t] for t in tris])


def slot(name: str) -> bpy.types.Material:
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*[fc._srgb_to_linear(c) for c in fc._hex(SLOTS[name])], 1.0)
    b.inputs["Roughness"].default_value = 0.95
    m.use_backface_culling = True
    return m


def to_object(name: str, v: np.ndarray, tris: np.ndarray, moss: np.ndarray, worn: np.ndarray, hard: np.ndarray) -> bpy.types.Object:
    """`worn` per vertex: 0 fresh rock, whose edges are cut hard from a small angle on, 1 weathered rock, which shades round.
    `hard` per triangle: scree, hard at every edge."""
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], tris.tolist())
    for s in sorted(SLOTS):
        me.materials.append(slot(s))
    names = sorted(SLOTS)
    index = np.where(moss, names.index("stone_moss"), names.index("stone_rock")).astype(np.int32)
    me.polygons.foreach_set("material_index", index)
    me.update()
    uv = me.uv_layers.new(name="UVMap")                             # one sheet without a seam: the materials are triplanar
    for loop, corner in zip(me.loops, uv.data):
        p = v[loop.vertex_index]
        corner.uv = ((p[0] + 0.5 * p[1]) / 3.0, (p[2] + 0.2 * p[1]) / 3.0)
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) != 2:
            e.smooth = False
            continue
        k = 0.5 * (worn[e.verts[0].index] + worn[e.verts[1].index])
        if moss[e.link_faces[0].index] and moss[e.link_faces[1].index]:
            k = 1.0
        limit = math.radians(24.0 + 14.0 * k)
        e.smooth = not (hard[e.link_faces[0].index] or e.calc_face_angle(0.0) > limit)
    bm.to_mesh(me)
    bm.free()
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("flat faces keep their light", "WEIGHTED_NORMAL")
    mod.mode = "FACE_AREA"
    mod.weight = 60
    mod.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


# ------------------------------------------------------------------------------------------- collision, report

def solids(rec: dict, body: np.ndarray, shift: np.ndarray) -> tuple[list[np.ndarray], float]:
    """Convex pieces round the finished surface: every vertex goes to the piece whose blocks lie nearest. Also the greatest
    distance by which the surface sticks out of them."""
    hulls = block_hulls(rec)
    dist = []
    for piece in rec["solids"]:
        d = np.full(len(body), 99.0)
        for name in piece:
            for h in hulls[name]:
                p = rs.hull_planes(h + shift)
                d = np.minimum(d, (body @ p[:, :3].T - p[:, 3]).max(axis=1))
        dist.append(d)
    near = np.argmin(np.stack(dist), axis=0)
    out = [rs.hull_vertices(body[near == i], SOLID_POINTS // len(rec["solids"])) for i in range(len(rec["solids"]))]
    gap = np.full(len(body), 99.0)
    for h in out:
        p = rs.hull_planes(h)
        gap = np.minimum(gap, (body @ p[:, :3].T - p[:, 3]).max(axis=1))
    return out, float(max(gap.max(), 0.0))


def build(rec: dict, step: float = STEP, export: bool = True) -> bpy.types.Object:
    fld, moss, worn = sculpt(rec, step)
    dense = rooted_parts(*fld.mesh())
    goal = rec["triangles"] - 20 * rec["scree"]["count"]
    want = goal
    for _ in range(3):                                          # the border of the moss costs triangles too: ask again for fewer
        v, tris = reduce(*dense, want)
        m = fld.sample(moss, v)
        m[v[:, 2] < FOOT_Z] = -1.0
        v, tris, mossy = cut_along(v, tris, m)
        mossy = drop_spots(tris, mossy, v, 0.12)
        v, tris, mossy = tidy(v, tris, mossy)
        if len(tris) <= goal * 1.03:
            break
        want = int(want * goal / len(tris))
    k = fld.sample(worn, v)
    at_ground = v[(v[:, 2] > -0.12) & (v[:, 2] < 0.12), :2]
    shift = np.append(-(at_ground.min(axis=0) + at_ground.max(axis=0)) / 2.0, 0.0)
    v = v + shift
    sv, st = scree(rec, v)
    all_v = np.concatenate((v, sv))
    all_t = np.concatenate((tris, st + len(v)))
    flag = np.zeros(len(all_t), dtype=bool)
    flag[len(tris):] = True
    obj = to_object(rec["id"], all_v, all_t, np.concatenate((mossy, np.zeros(len(st), dtype=bool))),
                    np.concatenate((k, np.zeros(len(sv)))), flag)
    if not export:
        return obj
    pieces, gap = solids(rec, v, shift)
    foot = v[(v[:, 2] > -0.6) & (v[:, 2] < 0.3), :2]
    above = v[v[:, 2] >= 0.0]
    to_north = north_of(rec["id"])
    report = {
        "kind": "made", "builder": "named_stone", "ad_row": "Named stones", "name": rec["name"], "seed": rec["seed"],
        "budget_triangles": 9000, "origin": "ground, middle of the foot", "moss_side": [round(to_north[0], 3), 0.0, round(-to_north[1], 3)],
        "footprint_radius_m": round(float(np.linalg.norm(foot, axis=1).max()), 3),
        "footprint_with_scree_m": round(float(np.linalg.norm(sv[:, :2], axis=1).max()), 3),
        "height_m": round(float(above[:, 2].max()), 3), "foot_depth_m": round(float(-v[:, 2].min()), 3),
        "moss_share": round(float(mossy.mean()), 3),
        "solids": [[fc.to_godot(p) for p in _vectors(h)] for h in pieces],
        "solid_points": int(sum(len(h) for h in pieces)), "solids_gap_m": round(gap, 3),
    }
    fc.finish_item(obj, OUT, rec["id"], {}, report)
    if report["triangles"] > report["budget_triangles"] or report["solid_points"] >= 200:
        raise RuntimeError("%s: %d triangles, %d collision points" % (rec["id"], report["triangles"], report["solid_points"]))
    fc.log("%s: height %.2f, foot radius %.2f, moss %.0f%%, solids stick out %.3f" % (
        rec["id"], report["height_m"], report["footprint_radius_m"], 100 * report["moss_share"], gap))
    return obj


def _vectors(points: np.ndarray) -> list:
    from mathutils import Vector
    return [Vector(p) for p in points]


def main() -> None:
    args = fc.recipe_args()
    path = Path(args[0])
    recipes = fc.load_json(path if path.is_absolute() else fc.ROOT / path)["items"]
    if len(args) > 1:
        recipes = [r for r in recipes if r["id"].startswith(args[1])]
    for rec in recipes:
        fc.reset_scene()
        build(rec)
    fc.log("done recipes=%d" % len(recipes))


if __name__ == "__main__":
    main()
